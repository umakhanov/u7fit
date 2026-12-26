import SwiftUI

/// Real photos of how an exercise is done (start and end position), hosted on our server.
/// Source: free-exercise-db (public domain / Unlicense).
enum ExercisePhotos {
    static let base = "https://umkh7.com/fit/ex/"
    /// Exact name only: borrowing a photo by partial name showed wrong exercises.
    static func id(for name: String) -> String? { ExerciseLibrary.info(name)?.f }

    /// Small square picture for lists: about 12 KB instead of 70.
    static func thumb(_ name: String) -> URL? { id(for: name).flatMap { URL(string: base + $0 + "/t.jpg") } }

    static func url(_ name: String, frame: Int) -> URL? {
        guard let id = id(for: name) else { return nil }
        return URL(string: base + id + "/\(frame).jpg")
    }
}

/// Exercise picture. `animate` flips between start and end position so it reads like a motion.
struct ExerciseVisual: View {
    var name: String
    var group: MuscleGroup? = nil
    var size: CGFloat = 52
    var corner: CGFloat = 14
    var animate = false

    var body: some View {
        if animate {
            // flips start/end only while the big card is on screen
            TimelineView(.periodic(from: .now, by: 0.9)) { tl in
                content(frame: Int(tl.date.timeIntervalSinceReferenceDate / 0.9) % 2)
            }
        } else {
            content(frame: 0)
        }
    }

    private func content(frame: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.white)
            if !animate, let t = ExercisePhotos.thumb(name) {
                CachedPhoto(url: t).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            } else if ExercisePhotos.id(for: name) != nil {
                ZStack {
                    photo(0).opacity(frame == 0 ? 1 : 0)
                    if animate { photo(1).opacity(frame == 1 ? 1 : 0) }
                }
                .animation(.easeInOut(duration: 0.35), value: frame)
            } else {
                Image(systemName: (group ?? ExerciseLibrary.group(for: name, custom: []) ?? .chest).icon)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.card2)
            }
        }
        .frame(width: size, height: size * (animate ? 0.67 : 1))
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private func photo(_ f: Int) -> some View {
        CachedPhoto(url: ExercisePhotos.url(name, frame: f))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
    }
}

/// How to do an exercise: short steps and what to avoid. Written from the public-domain exercise base, ru + en.
struct Technique: Decodable {
    var ru: [String], en: [String], ruErr: [String], enErr: [String]
    var steps: [String] { Lang.code == "ru" ? ru : en }
    var errors: [String] { Lang.code == "ru" ? ruErr : enErr }

    private static let table: [String: Technique] = {
        guard let u = Bundle.main.url(forResource: "technique", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [:] }
        return (try? JSONDecoder().decode([String: Technique].self, from: d)) ?? [:]
    }()
    static func of(_ name: String) -> Technique? { ExerciseLibrary.info(name).flatMap { table[$0.n] } }
}

struct TechniqueCard: View {
    var name: String
    var body: some View {
        if let t = Technique.of(name) {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L("Как делать")).font(F.headline).foregroundStyle(Theme.text)
                    ForEach(Array(t.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(F.caption.weight(.bold)).foregroundStyle(Theme.onAccent)
                                .frame(width: 24, height: 24).background(Circle().fill(Theme.accent))
                            Text(s).font(F.body).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).padding(.top, 1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if !t.errors.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(L("Следи за этим"), systemImage: "exclamationmark.triangle.fill").font(F.sub.weight(.semibold)).foregroundStyle(Theme.kcal)
                            ForEach(t.errors, id: \.self) { e in
                                Text(e).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
                    }
                }
            }
        }
    }
}

/// Level, gear and the muscles that work.
struct ExerciseFacts: View {
    var name: String
    var body: some View {
        let m = ExerciseLibrary.info(name)
        let mus = Muscles.table[m?.n ?? ""] ?? []
        VStack(alignment: .leading, spacing: 8) {
            if let m {
                HStack(spacing: 8) {
                    tag(m.q.title, "dumbbell.fill")
                    tag([L("Просто"), L("Средне"), L("Сложно")][min(max(m.l, 1), 3) - 1], "chart.bar.fill")
                }
            }
            if !mus.isEmpty && m?.p != .stretch {
                let main = mus.filter { $0.1 >= 1 }.map { $0.0.shortTitle }, help = mus.filter { $0.1 < 1 }.map { $0.0.shortTitle.lowercased() }
                Text(main.joined(separator: ", ") + (help.isEmpty ? "" : LF(" · помогают: {0}", help.joined(separator: ", "))))
                    .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func tag(_ t: String, _ i: String) -> some View {
        Label(t, systemImage: i).font(F.caption.weight(.semibold)).foregroundStyle(Theme.text2)
            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(Theme.card2))
    }
}

/// «Чем заменить»: same muscles, other gear — when the machine is taken or there is no barbell.
struct SimilarExercises: View {
    var name: String
    var title: String = L("Чем заменить")
    var pick: (String) -> Void
    var body: some View {
        let list = ExerciseLibrary.similar(to: name)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(F.headline).foregroundStyle(Theme.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(list, id: \.n) { m in
                            Button { haptic(); pick(m.n) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ExerciseVisual(name: m.n, group: m.g, size: 112, corner: 16)
                                    Text(m.n.loc).font(F.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(2)
                                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                    Text(m.q.title).font(.caption2).foregroundStyle(Theme.text3)
                                }
                                .frame(width: 112, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

/// Full card for one exercise: moving photo, technique, own results, replacements, ask the coach.
struct ExerciseInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    @State var group: MuscleGroup?
    var onAdd: ((String) -> Void)? = nil
    /// Set when the sheet is opened from a workout: another exercise can take this one's place.
    var onReplace: ((String) -> Void)? = nil
    @State private var original = ""
    private let top = "top"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: S.l) {
                        GeometryReader { g in
                            ExerciseVisual(name: name, group: group, size: g.size.width, corner: S.radius, animate: true)
                        }
                        .aspectRatio(1.5, contentMode: .fit)
                        .id(top)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(name.loc).font(F.title).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                            if ExerciseLibrary.info(name) != nil {
                                ExerciseFacts(name: name)
                            } else if let g = group ?? ExerciseLibrary.group(for: name, custom: []) {
                                Text(g.title).font(F.sub).foregroundStyle(Theme.text2)
                            }
                        }
                        if onReplace != nil && name == original { similar(proxy) }
                        TechniqueCard(name: name)
                        ExerciseProgressCard(name: name)
                        ExerciseHistoryCard(name: name)
                        if onReplace == nil || name != original { similar(proxy) }
                        SecondaryButton(title: L("Спросить тренера про технику"), icon: "bubble.left.and.text.bubble.right") {
                            AppNav.shared.coachDraft = LF("Как правильно делать «{0}»? Коротко про технику и частые ошибки.", "\(name.loc)")
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { AppNav.shared.showCoach = true }
                        }
                    }
                    .padding(S.page)
                }
            }
            .onAppear { if original.isEmpty { original = name } }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                if let onReplace, name != original {
                    PrimaryButton(title: L("Заменить на это"), icon: "arrow.triangle.2.circlepath") { onReplace(name); dismiss() }
                        .padding(.horizontal, S.page).padding(.vertical, S.s)
                        .background(Theme.bg)
                } else if let onAdd {
                    PrimaryButton(title: L("Добавить в тренировку"), icon: "plus") { onAdd(name); dismiss() }
                        .padding(.horizontal, S.page).padding(.vertical, S.s)
                        .background(Theme.bg)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func similar(_ proxy: ScrollViewProxy) -> some View {
        SimilarExercises(name: name) { n in
            name = n; group = ExerciseLibrary.info(n)?.g
            withAnimation { proxy.scrollTo(top, anchor: .top) }
        }
    }
}


// MARK: - Photo cache
// AsyncImage reloads every time a row scrolls back into view. This keeps decoded photos in memory,
// so lists of exercises scroll without flicker or repeated downloads.

final class ImageMemo {
    static let shared = ImageMemo()
    private let cache = NSCache<NSURL, UIImage>()

    init() {
        cache.countLimit = 400
        cache.totalCostLimit = 80 * 1024 * 1024
    }

    func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    private var running: [URL: Task<UIImage?, Never>] = [:]
    private let lock = NSLock()

    /// One download per photo even if many rows ask at once. The download is not tied to the row,
    /// so scrolling fast never leaves an empty square: the picture lands as soon as it arrives.
    func load(_ url: URL) async -> UIImage? {
        if let i = cached(url) { return i }
        lock.lock()
        let task: Task<UIImage?, Never>
        if let t = running[url] { task = t } else {
            task = Task.detached(priority: .userInitiated) { [weak self] in
                var img: UIImage? = nil
                for attempt in 0..<3 where img == nil {
                    if attempt > 0 { try? await Task.sleep(nanoseconds: UInt64(attempt) * 700_000_000) }
                    var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
                    req.setValue("image/jpeg", forHTTPHeaderField: "Accept")
                    if let (data, resp) = try? await URLSession.shared.data(for: req),
                       (resp as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                       let raw = UIImage(data: data) {
                        img = await raw.byPreparingForDisplay() ?? raw
                    }
                }
                if let img { self?.store(img, url) }
                self?.finish(url)
                return img
            }
            running[url] = task
        }
        lock.unlock()
        return await task.value
    }

    private func store(_ img: UIImage, _ url: URL) {
        cache.setObject(img, forKey: url as NSURL, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4))
    }
    private func finish(_ url: URL) { lock.lock(); running[url] = nil; lock.unlock() }
}

struct CachedPhoto: View {
    var url: URL?
    @State private var image: UIImage?

    init(url: URL?) {
        self.url = url
        _image = State(initialValue: url.flatMap { ImageMemo.shared.cached($0) })
    }

    var body: some View {
        ZStack {
            Theme.card2
            if let image {
                Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
            }
        }
        .task(id: url) {
            guard let url, image == nil else { return }
            let img = await ImageMemo.shared.load(url)
            if let img { withAnimation(.easeOut(duration: 0.2)) { image = img } }
        }
    }
}


// MARK: - Exercise card with logging (opened from the coach's plan)

struct ExerciseLogSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var name: String
    var detail: String? = nil
    var plannedSets: Int? = nil
    var plannedReps: String? = nil
    var rest: String? = nil
    var plannedWeight: Double? = nil

    @State private var sets: [WorkoutSet] = []
    @State private var saved = false
    @State private var loaded = false
    @State private var question: String? = nil

    private var group: MuscleGroup? { ExerciseLibrary.group(for: name, custom: store.db.customExercises ?? []) }
    private var mode: SetMode { SetMode.of(name, custom: store.db.customExercises ?? []) }

    private var planLine: String? {
        guard let n = plannedSets, n > 0 else { return nil }
        var t = LF("План тренера: {0} × {1}", "\(n)", "\(plannedReps ?? "—")")
        if let w = plannedWeight, w > 0 { t += " · " + LF("{0} кг", fmt(w, 1)) }
        if let r = rest, !r.isEmpty { t += LF(" · отдых {0}", "\(r)") }
        return t
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    GeometryReader { g in
                        ExerciseVisual(name: name, group: group, size: g.size.width, corner: S.radius, animate: true)
                    }
                    .aspectRatio(1.5, contentMode: .fit)

                    VStack(alignment: .leading, spacing: 6) {
                        if let g = group { Eyebrow(g.title, color: Theme.accent) }
                        Text(name.loc).font(F.title).foregroundStyle(Theme.text)
                        if let planLine { Text(planLine).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text) }
                        if let d = detail, !d.isEmpty {
                            Text(d).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                        }
                        Text(L("На фото — начало и конец движения, они сменяют друг друга."))
                            .font(F.caption).foregroundStyle(Theme.text3)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Eyebrow(L("Записать подходы"))
                                Spacer()
                                if let last = store.lastSets(for: name), !last.isEmpty {
                                    Text(LF("в прошлый раз {0}", "\(SetFormat.summary(last, mode))"))
                                        .font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                                }
                            }
                            SetColumns(mode: mode, repsWidth: 66, weightWidth: 78, name: name)
                            ForEach($sets) { $s in
                                HStack(spacing: 10) {
                                    Text("\((sets.firstIndex(where: { $0.id == s.id }) ?? 0) + 1)").font(.caption.weight(.bold))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Theme.card2))
                                    SetFields(mode: mode, set: $s, bodyWeight: store.currentWeight,
                                              wholeBody: SetMode.liftsWholeBody(name), repsWidth: 66, weightWidth: 78, vPad: 8, name: name)
                                    Spacer(minLength: 0)
                                    Button {
                                        let id = s.id
                                        withAnimation(Motion.snappy) { sets.removeAll { $0.id == id } }
                                    } label: {
                                        Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(Theme.text3)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(L("Убрать подход"))
                                }
                            }
                            Button {
                                haptic()
                                let last = sets.last ?? WorkoutSet()
                                withAnimation(Motion.snappy) { sets.append(WorkoutSet(reps: last.reps, weight: last.weight)) }
                            } label: {
                                Label(L("Подход"), systemImage: "plus").font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            SetIssuesView(name: name, sets: $sets)
                            HStack {
                                Text(L("Работа в упражнении")).font(F.caption).foregroundStyle(Theme.text3)
                                Spacer()
                                Text(LF("≈ {0} ккал", fmt(store.exerciseKcal(ExerciseEntry(name: name, sets: sets))))).font(F.number(15)).foregroundStyle(Theme.kcal)
                                    .contentTransition(.numericText())
                            }
                            SetModeHint(mode: mode, bodyWeight: store.currentWeight, hasWeighIn: !store.sortedWeights.isEmpty)
                            DumbbellHint(name: name, mode: mode)
                        }
                    }
                    ExerciseHistoryCard(name: name)
                }
                .padding(S.page)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: saved ? L("Записано") : L("Записать в тренировку"), icon: saved ? "checkmark" : "plus",
                              enabled: !saved && sets.contains { $0.reps > 0 || $0.weight > 0 } && !SetCheck.wrong([ExerciseEntry(name: name, sets: sets)], store: store)) {
                    if let q = SetCheck.question([ExerciseEntry(name: name, sets: sets)], store: store) { question = q } else { save() }
                }
                    .padding(.horizontal, S.page).padding(.vertical, S.s)
                    .background(Theme.bg)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .keyboardDoneButton()
            .alert(L("Проверь вес"), isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } })) {
                Button(L("Да, верно")) { save() }
                Button(L("Исправить"), role: .cancel) {}
            } message: { Text(question ?? "") }
            .onAppear(perform: prefill)
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        let last = store.lastSets(for: name) ?? []
        let n = max(1, min(plannedSets ?? (last.isEmpty ? 3 : last.count), 10))
        let reps = Double(plannedReps.flatMap { r in r.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) } } ?? 0)
        sets = (0..<n).map { i in
            let prev = i < last.count ? last[i] : last.last
            return WorkoutSet(reps: reps > 0 ? reps : (prev?.reps ?? 10), weight: plannedWeight ?? prev?.weight ?? 0)
        }
    }

    /// Adds the exercise to today's strength workout, or starts one.
    private func save() {
        let done = sets.filter { $0.reps > 0 || $0.weight > 0 }
        guard !done.isEmpty else { return }
        let entry = ExerciseEntry(name: name, sets: done)
        if var w = store.db.workouts
            .filter({ Calendar.current.isDateInToday($0.date) && $0.type == .strength && $0.manual != true && $0.timed != true })
            .max(by: { $0.date < $1.date }) {
            w.exercises.append(entry)
            w.durationMin = store.estimateMinutes(w.exercises)
            w.calories = store.estimateCalories(type: .strength, minutes: w.durationMin, exercises: w.exercises)
            store.upsertWorkout(w)
        } else {
            var w = Workout(date: Date(), type: .strength, title: "", durationMin: 0, calories: 0, exercises: [entry])
            w.durationMin = store.estimateMinutes(w.exercises)
            w.calories = store.estimateCalories(type: .strength, minutes: w.durationMin, exercises: w.exercises)
            store.upsertWorkout(w)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.snappy) { saved = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { dismiss() }
    }
}
