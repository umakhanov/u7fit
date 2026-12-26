import SwiftUI
import ActivityKit
import UserNotifications

/// A workout being performed right now: sets, rest timer, Live Activity.
@MainActor
final class WorkoutSession: ObservableObject {
    static let shared = WorkoutSession()

    @Published var active = false
    @Published var showScreen = false
    @Published var title = ""
    @Published var type: WorkoutType = .strength
    @Published var exercises: [ExerciseEntry] = []
    @Published var exIndex = 0
    @Published var setIndex = 0               // 0-based
    @Published var doneSets: Set<UUID> = []
    @Published var restEnd: Date? = nil
    @Published var startedAt = Date()
    @Published var newRecords: [Strength.PR] = []
    @Published var rankUps: [Ranks.RankUp] = []
    /// the workout just saved: its results are shown once
    @Published var summary: Workout? = nil
    /// results wait until the editor has closed
    var holdResults = false
    var hasResults: Bool { !holdResults && (summary != nil || !newRecords.isEmpty || !rankUps.isEmpty) }
    func clearResults() { summary = nil; newRecords = []; rankUps = [] }
    @Published var restTotal: Double = 90
    var restSeconds: Double = 90
    weak var store: Store?
    private var activityID: String? = nil

    // MARK: Autosave — an unfinished workout survives closing the app or a restart

    private struct Saved: Codable {
        var title: String; var type: WorkoutType; var exercises: [ExerciseEntry]
        var exIndex: Int; var setIndex: Int; var done: [UUID]; var restEnd: Date?; var startedAt: Date; var restSeconds: Double
    }
    private static let saveKey = "flante.activeWorkout"

    func persist() {
        guard active else { UserDefaults.standard.removeObject(forKey: Self.saveKey); return }
        let s = Saved(title: title, type: type, exercises: exercises, exIndex: exIndex, setIndex: setIndex,
                      done: Array(doneSets), restEnd: restEnd, startedAt: startedAt, restSeconds: restSeconds)
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: Self.saveKey) }
    }

    /// Brings back a workout that was running when the app was closed. Older than 12 hours is dropped.
    func restoreIfNeeded(store: Store) {
        guard !active, let d = UserDefaults.standard.data(forKey: Self.saveKey), let s = try? JSONDecoder().decode(Saved.self, from: d) else { return }
        guard Date().timeIntervalSince(s.startedAt) < 12 * 3600, !s.exercises.isEmpty else {
            UserDefaults.standard.removeObject(forKey: Self.saveKey); return
        }
        self.store = store
        title = s.title; type = s.type; exercises = s.exercises
        exIndex = min(s.exIndex, s.exercises.count - 1); setIndex = s.setIndex
        doneSets = Set(s.done); restSeconds = s.restSeconds; startedAt = s.startedAt
        restEnd = (s.restEnd ?? .distantPast) > Date() ? s.restEnd : nil
        active = true
        showScreen = false
        startActivity()
    }

    // MARK: Previous result

    /// The same set number from the last time this exercise was done.
    func previous(for ex: ExerciseEntry, set i: Int) -> WorkoutSet? {
        guard let store, let last = store.history(for: Lang.canon(ex.name), limit: 1).first else { return nil }
        return last.sets.indices.contains(i) ? last.sets[i] : last.sets.last
    }

    var current: ExerciseEntry? { exercises.indices.contains(exIndex) ? exercises[exIndex] : nil }
    var currentSet: WorkoutSet? {
        guard let ex = current, ex.sets.indices.contains(setIndex) else { return nil }
        return ex.sets[setIndex]
    }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    var finishedAll: Bool { doneSets.count >= totalSets && totalSets > 0 }

    // MARK: Start / finish

    func start(_ w: Workout, store: Store) {
        self.store = store
        title = w.displayTitle
        type = w.type
        exercises = w.exercises.map { ex in
            var e = ex
            e.id = UUID()
            if e.sets.isEmpty { e.sets = [WorkoutSet()] }
            e.sets = e.sets.map { var s = $0; s.id = UUID(); return s }
            return e
        }
        exIndex = 0
        setIndex = 0
        doneSets = []
        restEnd = nil
        startedAt = Date()
        active = true
        showScreen = true
        startActivity()
        persist()
    }

    func finish(save: Bool) {
        if save, let store {
            let minutes = max(1, Date().timeIntervalSince(startedAt) / 60).rounded()
            let performed = exercises.map { ex -> ExerciseEntry in
                var e = ex
                e.sets = ex.sets.filter { doneSets.contains($0.id) }
                return e
            }.filter { !$0.sets.isEmpty }
            let w = Workout(date: startedAt, type: type, title: title, durationMin: minutes,
                            calories: store.estimateCalories(type: type, minutes: minutes, exercises: performed.isEmpty ? exercises : performed),
                            exercises: performed.isEmpty ? exercises : performed, note: "", timed: true)
            let custom = store.db.customExercises ?? []
            let records = Strength.newRecords(in: w, history: store.db.workouts, custom: custom)
            let before = Ranks.report(store: store)
            store.upsertWorkout(w)
            let after = Ranks.report(store: store)
            rankUps = Ranks.changes(before: before, after: after)
            RankWatcher.shared.set(after, store: store)
            newRecords = records
            summary = w
        }
        endActivity()
        active = false
        showScreen = false
        restEnd = nil
        persist()
    }

    // MARK: Sets

    func completeSet() {
        guard active, let ex = current, ex.sets.indices.contains(setIndex) else { return }
        doneSets.insert(ex.sets[setIndex].id)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let done = exercises.map { e in e.sets.map { doneSets.contains($0.id) } }
        var straight = false
        if let n = TrainLogic.next(done: done, ss: exercises.map(\.ss), ex: exIndex, set: setIndex) {
            exIndex = n.ex; setIndex = n.set; straight = n.now
        } else {
            restEnd = nil
            updateActivity(finished: true)
            persist()
            return
        }
        if straight {   // superset: the next exercise right away
            restEnd = nil
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["flante.rest"])
        } else {
            restTotal = ex.rest ?? restSeconds
            restEnd = Date().addingTimeInterval(restTotal)
            scheduleRestEndAlert()
        }
        updateActivity()
        persist()
    }

    func skipRest() {
        restEnd = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["flante.rest"])
        updateActivity()
        persist()
    }

    func addRest(_ seconds: Double) {
        restEnd = max(Date(), restEnd ?? Date()).addingTimeInterval(seconds)
        scheduleRestEndAlert()
        updateActivity()
        persist()
    }

    func select(exercise i: Int) {
        guard exercises.indices.contains(i) else { return }
        exIndex = i
        let firstOpen = exercises[i].sets.firstIndex { !doneSets.contains($0.id) } ?? 0
        setIndex = firstOpen
        updateActivity()
        persist()
    }

    /// Done ↔ not done for any set (fix a set you ticked by mistake, or mark one you did without the timer).
    func toggleDone(exercise i: Int, set j: Int) {
        guard exercises.indices.contains(i), exercises[i].sets.indices.contains(j) else { return }
        let id = exercises[i].sets[j].id
        if doneSets.contains(id) { doneSets.remove(id) } else { doneSets.insert(id) }
        if i == exIndex { setIndex = exercises[i].sets.firstIndex { !doneSets.contains($0.id) } ?? setIndex }
        updateActivity()
        persist()
    }

    /// The machine is taken: another exercise takes this place. Sets already done stay with the old one.
    func replace(exercise i: Int, with name: String) {
        guard exercises.indices.contains(i), exercises[i].name != name else { return }
        let old = exercises[i], open = old.sets.filter { !doneSets.contains($0.id) }
        let last = store?.lastSets(for: name) ?? []
        var e = old
        e.id = UUID(); e.name = name
        let base = last.isEmpty ? SetMode.starter(name) : last
        let n = max(1, open.isEmpty ? base.count : open.count)
        e.sets = (0..<n).map { k in let s = base[min(k, base.count - 1)]; return WorkoutSet(reps: s.reps, weight: s.weight) }
        if open.count == old.sets.count {
            exercises[i] = e
            if i == exIndex { setIndex = 0 }
        } else {
            exercises[i].sets.removeAll { !doneSets.contains($0.id) }
            exercises.insert(e, at: i + 1)
            exIndex = i + 1; setIndex = 0
        }
        updateActivity()
        persist()
    }

    func addSet(exercise i: Int) {
        guard exercises.indices.contains(i) else { return }
        let last = exercises[i].sets.last ?? WorkoutSet()
        exercises[i].sets.append(WorkoutSet(reps: last.reps, weight: last.weight, kind: last.isWarm ? nil : last.kind))
        if i == exIndex, let open = exercises[i].sets.firstIndex(where: { !doneSets.contains($0.id) }) { setIndex = open }
        updateActivity()
        persist()
    }

    func removeSet(exercise i: Int, set j: Int) {
        guard exercises.indices.contains(i), exercises[i].sets.indices.contains(j), exercises[i].sets.count > 1 else { return }
        doneSets.remove(exercises[i].sets[j].id)
        exercises[i].sets.remove(at: j)
        if i == exIndex {
            setIndex = exercises[i].sets.firstIndex { !doneSets.contains($0.id) } ?? max(0, exercises[i].sets.count - 1)
        }
        updateActivity()
        persist()
    }

    func updateCurrentSet(reps: Double? = nil, weight: Double? = nil) {
        guard exercises.indices.contains(exIndex), exercises[exIndex].sets.indices.contains(setIndex) else { return }
        if let reps { exercises[exIndex].sets[setIndex].reps = reps }
        if let weight { exercises[exIndex].sets[setIndex].weight = weight }
        persist()
    }

    var nextText: String {
        guard let ex = current, let set = currentSet else { return L("Все подходы выполнены") }
        let what = SetFormat.line(set, SetMode.of(ex.name))
        if restEnd != nil {
            return LF("Дальше: {0}, подход {1} — {2}", "\(ex.name)", "\(setIndex + 1)", "\(what)")
        }
        return LF("Сейчас подход {0} — {1}", "\(setIndex + 1)", "\(what)")
    }

    private func scheduleRestEndAlert() {
        guard let end = restEnd else { return }
        let content = UNMutableNotificationContent()
        content.title = L("Отдых закончился")
        content.body = nextText
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["flante.rest"])
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "flante.rest", content: content, trigger: trigger))
    }

    // MARK: Live Activity

    private func state(finished: Bool = false) -> WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            exercise: current?.name ?? title,
            setIndex: min(setIndex + 1, max(current?.sets.count ?? 1, 1)),
            setCount: max(current?.sets.count ?? 1, 1),
            nextText: finished ? L("Все подходы выполнены — сохрани тренировку") : nextText,
            restEnd: restEnd,
            startedAt: startedAt,
            finished: finished)
    }

    private func startActivity() {
        guard #available(iOS 16.1, *) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        for a in ActivityKit.Activity<WorkoutActivityAttributes>.activities {
            Task { await a.end(dismissalPolicy: .immediate) }
        }
        let attrs = WorkoutActivityAttributes(title: title, accent: ThemeSettings.shared.accent.rawValue)
        if let a = try? ActivityKit.Activity<WorkoutActivityAttributes>.request(attributes: attrs, contentState: state(), pushType: nil) {
            activityID = a.id
        }
    }

    private func updateActivity(finished: Bool = false) {
        guard #available(iOS 16.1, *) else { return }
        let s = state(finished: finished)
        for a in ActivityKit.Activity<WorkoutActivityAttributes>.activities where activityID == nil || a.id == activityID {
            Task { await a.update(using: s) }
        }
    }

    private func endActivity() {
        guard #available(iOS 16.1, *) else { return }
        let s = state(finished: true)
        for a in ActivityKit.Activity<WorkoutActivityAttributes>.activities {
            Task { await a.end(using: s, dismissalPolicy: .immediate) }
        }
        activityID = nil
    }
}

// MARK: - Screen

struct WorkoutSessionView: View {
    @ObservedObject var session = WorkoutSession.shared
    @EnvironmentObject var store: Store
    @State private var confirmFinish = false
    @State private var editing: EditIndex? = nil
    @State private var question: String? = nil
    @State private var asked: Set<UUID> = []
    struct EditIndex: Identifiable { let id: Int }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    top
                    if let ex = session.current, let set = session.currentSet, !session.finishedAll {
                        currentCard(ex, set)
                    } else {
                        doneCard
                    }
                    exerciseList
                }
                .padding(16)
                .padding(.bottom, 20)
            }
            .background(ZStack(alignment: .top) {
                Theme.bg
                Theme.heroGradient.frame(height: 360).opacity(0.7)
            }.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { session.showScreen = false } label: { Image(systemName: "chevron.down").font(.headline) }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Завершить")) { confirmFinish = true }.fontWeight(.semibold)
                }
            }
            .sheet(item: $editing) { e in SessionExerciseSheet(index: e.id).environmentObject(store) }
            .alert(L("Проверь вес"), isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } })) {
                Button(L("Да, верно")) {
                    if let id = session.current?.id { asked.insert(id) }
                    withAnimation(.spring()) { session.completeSet() }
                }
                Button(L("Исправить"), role: .cancel) {}
            } message: { Text(question ?? "") }
            .confirmationDialog(L("Завершить тренировку?"), isPresented: $confirmFinish, titleVisibility: .visible) {
                Button(L("Сохранить и завершить")) { session.finish(save: true) }
                Button(L("Завершить без сохранения"), role: .destructive) { session.finish(save: false) }
            }
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private var top: some View {
        VStack(spacing: 6) {
            Text(session.title).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(Self.clock(Date().timeIntervalSince(session.startedAt)))
                    .font(.system(size: 54, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
            }
            Text(LF("{0} из {1} подходов", "\(session.doneSets.count)", "\(session.totalSets)")).font(.subheadline).foregroundStyle(Theme.text2)
            ProgressView(value: Double(session.doneSets.count), total: Double(max(session.totalSets, 1)))
                .tint(Theme.accent)
                .padding(.horizontal, 30)
        }
        .padding(.top, 8)
    }

    private func currentCard(_ ex: ExerciseEntry, _ set: WorkoutSet) -> some View {
        Card(padding: 20) {
            VStack(spacing: 16) {
                Button { haptic(); editing = EditIndex(id: session.exIndex) } label: {
                    HStack(spacing: 12) {
                        ExerciseVisual(name: ex.name, size: 54, corner: 13)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ex.name.loc).font(.title3.weight(.heavy)).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                            Text((SetKind(set).map { $0.title + " · " } ?? "") + (ex.ss != nil ? L("суперсет") + " · " : "") + LF("Подход {0} / {1}", "\(session.setIndex + 1)", "\(ex.sets.count)")).font(.subheadline).foregroundStyle(Theme.accent)
                        }
                        Spacer()
                        Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text2)
                            .frame(width: 34, height: 34).background(Circle().fill(Theme.card2))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if let end = session.restEnd, end > Date() {
                    restView(end)
                } else {
                    HStack(spacing: 12) {
                        let mode = SetMode.of(ex.name)
                        valueStepper(mode == .hold ? L("Секунды") : (mode == .minutes ? L("Минуты") : L("Повторения")), value: set.reps, step: mode.isTime ? 5 : 1, unit: mode == .hold ? L("с") : "") { session.updateCurrentSet(reps: $0) }
                        valueStepper(mode == .weighted ? (SetMode.dumbbellPair(ex.name) ? L("1 гантель") : L("Вес")) : L("Доп. вес"), value: set.weight, step: mode == .weighted ? WeightStep.value : 5, unit: L("кг"),
                                     zeroText: mode == .weighted ? nil : L("свой вес")) { session.updateCurrentSet(weight: $0) }
                    }
                    setInfo(ex, set)
                    SetIssuesView(name: ex.name, sets: Binding(get: { [session.currentSet ?? set] }, set: { if let s = $0.first { session.updateCurrentSet(reps: s.reps, weight: s.weight) } }))
                }
                Button {
                    let one = [ExerciseEntry(name: ex.name, sets: [set])]
                    if SetCheck.wrong(one, store: store) { UINotificationFeedbackGenerator().notificationOccurred(.error); return }
                    if let q = SetCheck.question(one, store: store), !asked.contains(ex.id) { question = q; return }
                    haptic(.heavy)
                    withAnimation(.spring()) { session.completeSet() }
                } label: {
                    Text(LF("Подход {0} выполнен", "\(session.setIndex + 1)"))
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(Capsule().fill(Theme.accentGradient))
                        .foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.plain)
                Text(session.nextText).font(.caption).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
        }
    }

    /// «В прошлый раз» and the estimated max of the set being entered.
    @ViewBuilder
    private func setInfo(_ ex: ExerciseEntry, _ set: WorkoutSet) -> some View {
        let mode = SetMode.of(ex.name)
        let prev = session.previous(for: ex, set: session.setIndex)
        let e1 = mode == .weighted ? Strength.e1rm(weight: set.weight, reps: set.reps) : nil
        if prev != nil || e1 != nil {
            HStack(spacing: 8) {
                if let prev {
                    Button {
                        haptic()
                        session.updateCurrentSet(reps: prev.reps, weight: prev.weight)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "clock.arrow.circlepath").font(.system(size: 12, weight: .bold))
                            Text(LF("В прошлый раз: {0}", "\(SetFormat.short(prev, mode))")).font(F.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .background(Capsule().fill(Theme.card2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L("Подставить прошлый результат"))
                }
                Spacer(minLength: 0)
                if let e1 {
                    Text(LF("1ПМ ≈ {0} кг", "\(fmt(e1, 1))")).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent)
                        .lineLimit(1)
                }
            }
        }
    }

    private func restView(_ end: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let left = max(0, end.timeIntervalSinceNow)
            VStack(spacing: 10) {
                ZStack {
                    RingView(progress: left / max(session.restTotal, 1), colors: [Theme.accent2, Theme.accent], lineWidth: 10)
                    VStack(spacing: 0) {
                        Text(Self.clock(left)).font(.system(size: 34, weight: .bold)).monospacedDigit()
                        Text(L("отдых")).font(.caption).foregroundStyle(Theme.text2)
                    }
                }
                .frame(width: 150, height: 150)
                HStack(spacing: 10) {
                    Button(L("+30 сек")) { session.addRest(30) }
                    Button(L("Пропустить")) { session.skipRest() }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
            }
            .onChange(of: left <= 0) { over in if over { session.skipRest() } }
        }
    }

    private func valueStepper(_ title: String, value: Double, step: Double, unit: String, zeroText: String? = nil, set: @escaping (Double) -> Void) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.caption).foregroundStyle(Theme.text2)
            HStack(spacing: 8) {
                Button { haptic(); set(max(0, value - step)) } label: {
                    Image(systemName: "minus").frame(width: 34, height: 34).background(Circle().fill(Theme.card2))
                }
                Text(value == 0 && zeroText != nil ? zeroText! : (zeroText != nil ? "+" : "") + fmt(value, 2) + (unit.isEmpty ? "" : " \(unit)"))
                    .font(value == 0 && zeroText != nil ? .subheadline.weight(.bold) : .title3.weight(.heavy))
                    .foregroundStyle(value == 0 && zeroText != nil ? Theme.text2 : Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 70)
                Button { haptic(); set(value + step) } label: {
                    Image(systemName: "plus").frame(width: 34, height: 34).background(Circle().fill(Theme.card2))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card2.opacity(0.5)))
    }

    private var doneCard: some View {
        Card(padding: 22) {
            VStack(spacing: 14) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 50)).foregroundStyle(Theme.accent)
                Text(L("Все подходы выполнены!")).font(.title2.weight(.heavy)).foregroundStyle(Theme.text)
                GradientButton(title: L("Сохранить тренировку"), icon: "checkmark") { session.finish(save: true) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var exerciseList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L("План")).font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(L("нажми, чтобы изменить")).font(.caption).foregroundStyle(Theme.text3)
            }
            ForEach(Array(session.exercises.enumerated()), id: \.element.id) { i, ex in
                let done = ex.sets.filter { session.doneSets.contains($0.id) }.count
                Button { haptic(); editing = EditIndex(id: i) } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(done == ex.sets.count ? Theme.accent : (i == session.exIndex ? Theme.accent.opacity(0.2) : Theme.card2))
                                .frame(width: 32, height: 32)
                            if done == ex.sets.count {
                                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.onAccent)
                            } else {
                                Text("\(i + 1)").font(.caption.weight(.bold)).foregroundStyle(Theme.text)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.name.loc).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                            Text(LF("{0} / {1} подходов", "\(done)", "\(ex.sets.count)") + " · " + SetFormat.summary(ex.sets, SetMode.of(ex.name)))
                                .font(.caption).foregroundStyle(Theme.text2).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text3)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(i == session.exIndex ? Theme.accent : Color.clear, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
}

/// One exercise of the running workout: photo, every set editable (did more or less than planned),
/// tick / untick sets, add or remove a set, jump to it, technique and history.
struct SessionExerciseSheet: View {
    let index: Int
    @ObservedObject var session = WorkoutSession.shared
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var showInfo = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                if session.exercises.indices.contains(index) {
                    content(session.exercises[index])
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Готово")) { session.persist(); dismiss() }.fontWeight(.semibold).disabled(wrong) }
            }
            .keyboardDoneButton()
            .sheet(isPresented: $showInfo) {
                if session.exercises.indices.contains(index) {
                    ExerciseInfoSheet(name: session.exercises[index].name, group: nil, onReplace: { n in
                        session.replace(exercise: index, with: n)
                        dismiss()
                    }).environmentObject(store)
                }
            }
            .onDisappear { session.persist() }
        }
        .interactiveDismissDisabled(wrong)
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    @ViewBuilder private func content(_ ex: ExerciseEntry) -> some View {
        let custom = store.db.customExercises ?? []
        let mode = SetMode.of(ex.name, custom: custom)
        let group = ExerciseLibrary.group(for: ex.name, custom: custom)
        VStack(alignment: .leading, spacing: S.l) {
            GeometryReader { g in
                ExerciseVisual(name: ex.name, group: group, size: g.size.width, corner: S.radius, animate: true)
            }
            .aspectRatio(1.5, contentMode: .fit)
            VStack(alignment: .leading, spacing: 6) {
                if let group { Eyebrow(group.title, color: Theme.accent) }
                Text(ex.name.loc).font(F.title).foregroundStyle(Theme.text)
                Text(L("Сделал больше или меньше, чем в плане? Поправь цифры — сохранится именно так."))
                    .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(L("Подходы"))
                    SetColumns(mode: mode, repsWidth: 66, weightWidth: 78, name: ex.name)
                    ForEach(Array(ex.sets.enumerated()), id: \.element.id) { j, s in
                        let done = session.doneSets.contains(s.id)
                        HStack(spacing: 10) {
                            Button { haptic(); session.toggleDone(exercise: index, set: j) } label: {
                                ZStack {
                                    Circle().fill(done ? Theme.accent : Theme.card2).frame(width: 26, height: 26)
                                    if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.onAccent) }
                                    else { Text("\(j + 1)").font(.caption.weight(.bold)).foregroundStyle(Theme.text) }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(done ? L("Отметить невыполненным") : L("Отметить выполненным"))
                            SetFields(mode: mode, set: binding(j), bodyWeight: store.currentWeight,
                                      wholeBody: SetMode.liftsWholeBody(ex.name), repsWidth: 66, weightWidth: 78, vPad: 8, name: ex.name)
                            Spacer(minLength: 0)
                            if ex.sets.count > 1 {
                                Button { withAnimation(Motion.snappy) { session.removeSet(exercise: index, set: j) } } label: {
                                    Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(Theme.text3)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(L("Убрать подход"))
                            }
                        }
                    }
                    Button { haptic(); withAnimation(Motion.snappy) { session.addSet(exercise: index) } } label: {
                        Label(L("Подход"), systemImage: "plus").font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    SetIssuesView(name: ex.name, sets: setsBinding)
                    Text(L("Кружок слева — отметить подход сделанным или снять отметку."))
                        .font(F.caption).foregroundStyle(Theme.text3)
                    SetModeHint(mode: mode, bodyWeight: store.currentWeight, hasWeighIn: !store.sortedWeights.isEmpty)
                    DumbbellHint(name: ex.name, mode: mode)
                }
            }
            if index != session.exIndex {
                PrimaryButton(title: L("Делать сейчас"), icon: "play.fill") {
                    session.select(exercise: index); dismiss()
                }
            }
            SecondaryButton(title: L("Техника и описание"), icon: "info.circle") { showInfo = true }
            ExerciseHistoryCard(name: ex.name)
        }
        .padding(S.page)
    }

    private var setsBinding: Binding<[WorkoutSet]> {
        Binding(get: { session.exercises.indices.contains(index) ? session.exercises[index].sets : [] },
                set: { if session.exercises.indices.contains(index) { session.exercises[index].sets = $0 } })
    }
    private var wrong: Bool { session.exercises.indices.contains(index) && SetCheck.wrong([session.exercises[index]], store: store) }

    private func binding(_ j: Int) -> Binding<WorkoutSet> {
        Binding(
            get: {
                guard session.exercises.indices.contains(index), session.exercises[index].sets.indices.contains(j) else { return WorkoutSet() }
                return session.exercises[index].sets[j]
            },
            set: { v in
                guard session.exercises.indices.contains(index), session.exercises[index].sets.indices.contains(j) else { return }
                session.exercises[index].sets[j] = v
            })
    }
}

/// Small banner shown above the tab bar while a workout is running.
struct SessionBanner: View {
    @ObservedObject var session = WorkoutSession.shared
    var body: some View {
        Button { session.showScreen = true } label: {
            HStack(spacing: 10) {
                Circle().fill(Theme.accent).frame(width: 8, height: 8)
                Text(session.current?.name ?? session.title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text).lineLimit(1)
                Text("\(session.doneSets.count)/\(session.totalSets)").font(.caption).foregroundStyle(Theme.text2)
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(WorkoutSessionView.clock(Date().timeIntervalSince(session.startedAt)))
                        .font(.subheadline.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().stroke(Theme.accent.opacity(0.5)))
            .padding(.horizontal, 14)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Training reminders (local time zone of the phone)

enum Reminders {
    static func requestAndSchedule(profile: Profile) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            if granted { schedule(profile: profile) }
        }
    }

    /// Weekly reminders on training days at the chosen time (22:00 if none). Uses the phone's time zone.
    static func schedule(profile: Profile) {
        let center = UNUserNotificationCenter.current()
        let ids = (0..<7).map { "flante.train.\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard profile.remindersOff != true else { return }
        let hour = profile.trainingHour ?? 22
        let minute = profile.trainingMinute ?? 0
        let days = (profile.trainingDays?.isEmpty == false) ? profile.trainingDays! : Array(0..<7)
        for d in days {
            var comps = DateComponents()
            comps.calendar = Calendar.current
            comps.timeZone = TimeZone.current
            comps.weekday = d == 6 ? 1 : d + 2     // 0 = Monday → 2 … 6 = Sunday → 1
            comps.hour = hour
            comps.minute = minute
            let content = UNMutableNotificationContent()
            content.title = L("Время тренировки")
            content.body = profile.name.isEmpty ? L("По плану тренировка. Открой Flante — тренер уже готов.") : LF("{0}, по плану тренировка. Открой Flante — тренер уже готов.", "\(profile.name)")
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: "flante.train.\(d)", content: content, trigger: trigger))
        }
    }
}
