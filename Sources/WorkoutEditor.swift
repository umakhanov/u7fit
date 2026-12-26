import SwiftUI
import Charts

// Workout editor, set types, plate calculator, templates, summary and progress. The website has the same screens (train.js).

// MARK: - Kind of a set

enum SetKind: String, CaseIterable, Identifiable {
    case warm, fail, drop
    var id: String { rawValue }
    init?(_ s: WorkoutSet) { guard let k = s.kind, let v = SetKind(rawValue: k) else { return nil }; self = v }

    var title: String {
        switch self {
        case .warm: return L("Разминка")
        case .fail: return L("До отказа")
        case .drop: return L("Дроп-сет")
        }
    }
    var letter: String {
        switch self {
        case .warm: return L("Р")
        case .fail: return L("О")
        case .drop: return L("Д")
        }
    }
    var color: Color {
        switch self {
        case .warm: return Theme.fat
        case .fail: return Theme.bad
        case .drop: return Theme.protein
        }
    }
    /// Working sets are numbered 1, 2, 3… warm-ups don't take a number.
    static func number(_ sets: [WorkoutSet], _ i: Int) -> Int {
        sets.prefix(i + 1).filter { !$0.isWarm }.count
    }
}

struct SetBadge: View {
    var number: Int
    var kind: SetKind?
    var size: CGFloat = 34
    var body: some View {
        Text(kind?.letter ?? "\(number)")
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(kind?.color ?? Theme.text2)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.34, style: .continuous).fill(kind.map { $0.color.opacity(0.18) } ?? Theme.card2))
    }
}

/// How much one tap of − / + changes the weight.
enum WeightStep {
    static let all: [Double] = [1.25, 2.5, 5]
    static var value: Double {
        get { let v = UserDefaults.standard.double(forKey: "flante.weightStep"); return all.contains(v) ? v : 2.5 }
        set { UserDefaults.standard.set(newValue, forKey: "flante.weightStep") }
    }
}

// MARK: - − value +

/// One step per tap; held down it repeats faster and faster.
struct HoldButton: View {
    var icon: String
    var label: String
    var step: () -> Void
    @State private var task: Task<Void, Never>? = nil
    @State private var repeated = false

    var body: some View {
        Button {
            if !repeated { haptic(); step() }
        } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 42, height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoldStyle(onPress: press))
        .accessibilityLabel(label)
        .onDisappear { task?.cancel() }
    }

    private func press(_ down: Bool) {
        task?.cancel()
        task = nil
        guard down else { return }
        repeated = false
        task = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 380_000_000)
            var n = 0
            while !Task.isCancelled {
                repeated = true
                n += 1
                haptic(.soft)
                step()
                try? await Task.sleep(nanoseconds: UInt64(TrainLogic.holdDelay(n) * 1_000_000_000))
            }
        }
    }
}

private struct HoldStyle: ButtonStyle {
    var onPress: (Bool) -> Void
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(configuration.isPressed ? Theme.accent.opacity(0.22) : Color.clear))
            .onChange(of: configuration.isPressed) { p in onPress(p) }
    }
}

struct ValueBox: View {
    @Binding var value: Double
    var step: Double
    var placeholder: String
    var integer = false
    var wrong = false
    var label: String

    var body: some View {
        HStack(spacing: 0) {
            HoldButton(icon: "minus", label: LF("{0}: меньше", label)) { value = max(0, ((value - step) * 100).rounded() / 100) }
            DecimalField(placeholder: placeholder, value: $value, integer: integer)
                .multilineTextAlignment(.center)
                .font(.system(size: 18, weight: .bold).monospacedDigit())
                .foregroundStyle(wrong ? Theme.bad : Theme.text)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(label)
            HoldButton(icon: "plus", label: LF("{0}: больше", label)) { value = ((value + step) * 100).rounded() / 100 }
        }
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(wrong ? Theme.bad.opacity(0.16) : Theme.card2))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(wrong ? Theme.bad : Color.clear, lineWidth: 1.5))
        .animation(Motion.snappy, value: wrong)
    }
}

// MARK: - Editor

struct EditWorkoutSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var workout: Workout?

    @State private var type: WorkoutType = .strength
    @State private var title = ""
    @State private var date = Date()
    @State private var duration: Double = 30
    @State private var calories: Double = 0
    @State private var manual = false
    @State private var timed = false
    @State private var exercises: [ExerciseEntry] = []
    @State private var note = ""
    @State private var loaded = false
    @State private var step = WeightStep.value

    @State private var showPicker = false
    @State private var showOrder = false
    @State private var showDate = false
    @State private var plates: PlateTarget? = nil
    @State private var info: NameBox? = nil
    @State private var question: String? = nil
    @State private var undo: Undo? = nil

    struct PlateTarget: Identifiable { let id: UUID; var total: Double }
    struct NameBox: Identifiable { let id: String }
    struct Undo: Identifiable { let id = UUID(); var text: String; var exercises: [ExerciseEntry] }

    private var isNew: Bool { workout.map { w in !store.db.workouts.contains { $0.id == w.id } } ?? true }
    private var strength: Bool { type == .strength || type == .other }
    private var setBased: Bool { strength && exercises.contains { !$0.sets.isEmpty } }
    private var minutes: Double { setBased && !timed && !manual ? store.estimateMinutes(exercises) : duration }
    private var bodyWeight: Double { store.weight(at: date) }
    private var estimated: Double { store.estimateCalories(type: type, minutes: minutes, exercises: exercises, bodyWeight: bodyWeight) }
    private var shownKcal: Double { manual ? calories : estimated }
    private var tonnage: Double { exercises.reduce(0) { $0 + $1.volume } }
    private var changed: Bool { exercises != (workout?.exercises ?? []) }
    private var wrong: Bool { SetCheck.wrong(exercises, store: store) }
    private var draft: Workout { Workout(date: date, type: type, title: "", durationMin: minutes, calories: 0, exercises: exercises) }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    header
                    if exercises.isEmpty && strength { emptyState }
                    ForEach($exercises) { $ex in card($ex) }
                    if !exercises.isEmpty || !strength { addButton }
                    if !exercises.isEmpty { tools }
                    if manual && setBased && changed { recalc }
                    timeCard
                    if setBased && !manual {
                        Card { KcalBreakdown(exercises: exercises, minutes: minutes, bodyWeight: bodyWeight) }
                    }
                    noteField
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.s)
                .padding(.bottom, S.l)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .overlay(alignment: .bottom) { undoToast }
            .keyboardDoneButton()
            .navigationTitle(isNew ? L("Новая тренировка") : L("Тренировка"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
            }
            .sheet(isPresented: $showPicker) { picker }
            .sheet(isPresented: $showOrder) { OrderSheet(exercises: $exercises) }
            .sheet(item: $plates) { p in
                PlatesSheet(total: p.total) { kg in
                    guard let i = exercises.firstIndex(where: { $0.id == p.id }) else { return }
                    for j in exercises[i].sets.indices where !exercises[i].sets[j].isWarm { exercises[i].sets[j].weight = kg }
                }
            }
            .sheet(item: $info) { b in ExerciseInfoSheet(name: b.id, group: nil, onReplace: { new in
                if let i = exercises.firstIndex(where: { $0.name == b.id }) {
                    withAnimation(Motion.snappy) { exercises[i].name = new; exercises[i].sets = store.lastSets(for: new) ?? SetMode.starter(new) }
                }
            }).environmentObject(store) }
            .alert(L("Проверь вес"), isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } })) {
                Button(L("Да, верно")) { save() }
                Button(L("Исправить"), role: .cancel) {}
            } message: { Text(question ?? "") }
            .onAppear(perform: load)
        }
        .interactiveDismissDisabled(changed)
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    // MARK: Top

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(draft.displayTitle, text: $title)
                .font(.system(size: 28, weight: .heavy).width(.condensed))
                .foregroundStyle(Theme.text)
                .submitLabel(.done)
                .accessibilityLabel(L("Название"))
            HStack(spacing: 8) {
                Menu {
                    ForEach(WorkoutType.allCases) { t in
                        Button { haptic(); withAnimation(Motion.snappy) { type = t } } label: { Label(t.title, systemImage: t.icon) }
                    }
                } label: { chip(type.title, type.icon, tint: type.color) }
                Button { haptic(); withAnimation(Motion.snappy) { showDate.toggle() } } label: {
                    chip(DF.dayTitle(date) + ", " + DF.string(date, "HH:mm"), "clock", tint: Theme.text2)
                }
                .buttonStyle(PressStyle())
                Spacer(minLength: 0)
            }
            if showDate {
                DatePicker(L("Когда"), selection: $date, in: ...Date().addingTimeInterval(86400))
                    .font(F.sub).foregroundStyle(Theme.text2)
            }
        }
    }

    private func chip(_ text: String, _ icon: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(tint)
            Text(text).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
        }
        .padding(.horizontal, 14).frame(height: 38)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: S.m) {
            if let list = store.db.templates, !list.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(L("Начать с шаблона"))
                    TemplateStrip(list: list) { t in
                        let w = store.workout(from: t)
                        withAnimation(Motion.smooth) { title = w.title; type = w.type; exercises = w.exercises }
                    }
                }
            }
            Card(padding: S.l) {
                VStack(spacing: 14) {
                    Image(systemName: "dumbbell.fill").font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.accent)
                        .frame(width: 64, height: 64).background(Circle().fill(Theme.accentSoft))
                    VStack(spacing: 5) {
                        Text(L("Что делал сегодня?")).font(F.title).foregroundStyle(Theme.text)
                        Text(L("Выбери упражнения из базы с фото — подставлю веса с прошлого раза."))
                            .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    PrimaryButton(title: L("Добавить упражнения"), icon: "plus") { showPicker = true }
                    Text(L("Или напиши тренеру словами: «жим лёжа 3 по 10 на 60» — он запишет сам."))
                        .font(F.caption).foregroundStyle(Theme.text3).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Exercise card

    private func previous(_ ex: ExerciseEntry) -> [WorkoutSet]? {
        let ids = Set(ex.sets.map(\.id))
        return store.history(for: ex.name, limit: 2).first { h in !h.sets.contains { ids.contains($0.id) } }?.sets
    }

    private func card(_ ex: Binding<ExerciseEntry>) -> some View {
        let e = ex.wrappedValue
        let custom = store.db.customExercises ?? []
        let mode = SetMode.of(e.name, custom: custom)
        let prev = previous(e)
        let i = exercises.firstIndex { $0.id == e.id } ?? 0
        let linked = e.ss != nil && i + 1 < exercises.count && exercises[i + 1].ss == e.ss
        return VStack(alignment: .leading, spacing: 12) {
            if e.ss != nil {
                Label(L("Суперсет"), systemImage: "link").font(F.caption.weight(.bold)).foregroundStyle(Theme.accent)
            }
            HStack(spacing: 12) {
                Button { haptic(); info = NameBox(id: e.name) } label: { ExerciseVisual(name: e.name, size: 58, corner: 14) }
                    .buttonStyle(PressStyle()).disabled(e.name.isEmpty)
                VStack(alignment: .leading, spacing: 3) {
                    Text(e.name.loc).font(F.headline).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    Text(subtitle(e, mode, prev)).font(F.caption).foregroundStyle(Theme.text3).lineLimit(2)
                }
                Spacer(minLength: 0)
                menu(ex, index: i, linked: linked, mode: mode)
            }
            if !e.sets.isEmpty {
                HStack(spacing: 8) {
                    Color.clear.frame(width: 34, height: 1)
                    Text(mode == .hold ? L("секунды") : (mode == .minutes ? L("минуты") : L("повторы"))).frame(maxWidth: .infinity)
                    Text(mode != .weighted ? L("доп. вес, кг") : (SetMode.dumbbellPair(e.name) ? L("1 гантель, кг") : L("вес, кг"))).frame(maxWidth: .infinity)
                }
                .font(F.caption).foregroundStyle(Theme.text3)
                .padding(.bottom, -6)
            }
            VStack(spacing: 8) {
                ForEach(ex.sets) { s in row(ex, s, mode) }
            }
            SetIssuesView(name: e.name, sets: ex.sets)
            HStack(spacing: 8) {
                Button {
                    haptic()
                    let l = e.sets.last
                    withAnimation(Motion.snappy) {
                        ex.wrappedValue.sets.append(WorkoutSet(reps: l?.reps ?? SetMode.starter(e.name)[0].reps, weight: l?.weight ?? 0, kind: l?.isWarm == true ? nil : l?.kind))
                    }
                } label: { small(L("Подход"), "plus", accent: true) }
                if let prev {
                    Button { haptic(); withAnimation(Motion.snappy) { ex.wrappedValue.sets = prev.copied } } label: { small(L("Как прошлый раз"), "clock.arrow.circlepath", accent: false) }
                }
                Spacer(minLength: 0)
            }
            .buttonStyle(PressStyle())
            HStack(alignment: .firstTextBaseline) {
                Text(cardNote(e, linked ? exercises[i + 1].name.loc : nil)).font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                Spacer(minLength: 8)
                Text(LF("≈ {0} ккал", fmt(store.exerciseKcal(e, bodyWeight: bodyWeight)))).font(F.number(15)).foregroundStyle(Theme.kcal)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.cardFill))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).strokeBorder(e.ss != nil ? Theme.accent.opacity(0.45) : Theme.stroke, lineWidth: 1))
    }

    private func subtitle(_ e: ExerciseEntry, _ mode: SetMode, _ prev: [WorkoutSet]?) -> String {
        var p: [String] = []
        if let g = ExerciseLibrary.group(for: e.name, custom: store.db.customExercises ?? []) { p.append(g.title) }
        if let prev { p.append(LF("прошлый раз {0}", SetFormat.summary(prev, mode))) }
        return p.joined(separator: " · ")
    }

    private func cardNote(_ e: ExerciseEntry, _ next: String?) -> String {
        if let next { return LF("Сразу после — «{0}»", next) }
        if let r = e.rest { return LF("Отдых {0}", Self.restText(r)) }
        return L("Работа в упражнении")
    }

    static func restText(_ s: Double) -> String { s < 120 ? LF("{0} сек", fmt(s)) : LF("{0} мин", fmt(s / 60, 1)) }

    private func small(_ t: String, _ icon: String, accent: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
            Text(t).font(F.sub.weight(.semibold)).lineLimit(1)
        }
        .foregroundStyle(accent ? Theme.accent : Theme.text)
        .padding(.horizontal, 14).frame(height: 38)
        .background(Capsule().fill(accent ? Theme.accentSoft : Theme.card2))
    }

    private func menu(_ ex: Binding<ExerciseEntry>, index i: Int, linked: Bool, mode: SetMode) -> some View {
        let e = ex.wrappedValue
        return Menu {
            if i + 1 < exercises.count {
                Button { haptic(); link(i) } label: {
                    Label(linked ? L("Разъединить суперсет") : LF("Суперсет с «{0}»", exercises[i + 1].name.loc), systemImage: linked ? "link.badge.plus" : "link")
                }
            }
            Menu {
                Button { ex.wrappedValue.rest = nil } label: { restLabel(L("Как в общих настройках"), e.rest == nil) }
                ForEach([45.0, 60, 90, 120, 180, 240], id: \.self) { s in
                    Button { ex.wrappedValue.rest = s } label: { restLabel(Self.restText(s), e.rest == s) }
                }
            } label: { Label(L("Отдых в этом упражнении"), systemImage: "timer") }
            if mode == .weighted && SetCheck.usesBarbell(e.name) {
                Button { plates = PlateTarget(id: e.id, total: max(20, e.sets.map(\.weight).max() ?? 20)) } label: { Label(L("Какие блины повесить"), systemImage: "circle.circle") }
            }
            Button { info = NameBox(id: e.name) } label: { Label(L("Техника и прогресс"), systemImage: "chart.line.uptrend.xyaxis") }
            Button { info = NameBox(id: e.name) } label: { Label(L("Чем заменить"), systemImage: "arrow.triangle.2.circlepath") }
            Button(role: .destructive) { remove(i) } label: { Label(L("Удалить упражнение"), systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 42, height: 42).background(Circle().fill(Theme.card2))
        }
        .accessibilityLabel(L("Действия с упражнением"))
    }

    private func restLabel(_ t: String, _ on: Bool) -> some View {
        Group { if on { Label(t, systemImage: "checkmark") } else { Text(t) } }
    }

    private func row(_ ex: Binding<ExerciseEntry>, _ s: Binding<WorkoutSet>, _ mode: SetMode) -> some View {
        let set = s.wrappedValue, name = ex.wrappedValue.name
        let i = ex.wrappedValue.sets.firstIndex { $0.id == set.id } ?? 0
        return SwipeToDelete(onDelete: { removeSet(ex, set.id) }) {
            HStack(spacing: 8) {
                Menu {
                    Button { s.wrappedValue.kind = nil } label: { restLabel(L("Рабочий"), set.kind == nil) }
                    ForEach(SetKind.allCases) { k in
                        Button { haptic(); s.wrappedValue.kind = k.rawValue } label: { restLabel(k.title, set.kind == k.rawValue) }
                    }
                    Divider()
                    Button {
                        haptic()
                        withAnimation(Motion.snappy) { ex.wrappedValue.sets.insert(WorkoutSet(reps: set.reps, weight: set.weight, kind: set.kind), at: min(i + 1, ex.wrappedValue.sets.count)) }
                    } label: { Label(L("Скопировать подход"), systemImage: "plus.square.on.square") }
                    Button(role: .destructive) { removeSet(ex, set.id) } label: { Label(L("Удалить подход"), systemImage: "trash") }
                } label: {
                    SetBadge(number: SetKind.number(ex.wrappedValue.sets, i), kind: SetKind(set)).frame(height: 46)
                }
                .accessibilityLabel(LF("Подход {0}: тип", "\(i + 1)"))
                ValueBox(value: s.reps, step: mode.isTime ? 5 : 1, placeholder: "0", integer: true, wrong: !SetCheck.repsOK(mode, set.reps),
                         label: mode == .hold ? L("секунды") : (mode == .minutes ? L("минуты") : L("повторы")))
                ValueBox(value: s.weight, step: step, placeholder: mode == .weighted ? "0" : "+0", wrong: !SetCheck.weightOK(name, mode, set.weight),
                         label: L("вес, кг"))
            }
            .background(Theme.card)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Bottom part

    private var addButton: some View {
        Button { haptic(); showPicker = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 16, weight: .heavy))
                Text(exercises.isEmpty ? L("Добавить упражнения") : L("Добавить ещё упражнение")).font(F.headline)
            }
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.accent.opacity(0.1)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        }
        .buttonStyle(PressStyle())
    }

    private var tools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(WeightStep.all, id: \.self) { v in
                        Button { step = v; WeightStep.value = v } label: { restLabel(LF("{0} кг", fmt(v, 2)), step == v) }
                    }
                } label: { chip(LF("Шаг {0} кг", fmt(step, 2)), "plusminus", tint: Theme.accent) }
                if exercises.count > 1 {
                    Button { haptic(); showOrder = true } label: { chip(L("Порядок"), "arrow.up.arrow.down", tint: Theme.accent) }
                }
                Button {
                    haptic()
                    store.addTemplate(title: title.isEmpty ? draft.displayTitle : title, type: type, exercises: exercises)
                    flash(L("Сохранено в шаблоны"))
                } label: { chip(L("В шаблоны"), "bookmark", tint: Theme.accent) }
            }
            .buttonStyle(PressStyle())
        }
    }

    private var recalc: some View {
        Button { haptic(.medium); withAnimation(Motion.snappy) { manual = false; timed = true } } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 15, weight: .bold))
                Text(LF("Подходы изменились. Пересчитать: ≈ {0} ккал", fmt(store.estimateCalories(type: type, minutes: duration, exercises: exercises, bodyWeight: bodyWeight))))
                    .font(F.sub.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.accent)
            .padding(S.m)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.accentSoft))
        }
        .buttonStyle(PressStyle())
    }

    private var timeCard: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                if manual || !setBased {
                    FieldRow(title: L("Время"), value: $duration, unit: L("мин"), integer: true).padding(.horizontal, S.m).frame(minHeight: 52)
                    RowDivider()
                }
                if manual {
                    FieldRow(title: L("Сожжено"), value: $calories, unit: L("ккал"), integer: true).padding(.horizontal, S.m).frame(minHeight: 52)
                    RowDivider()
                }
                Button {
                    haptic()
                    if !manual { duration = minutes; calories = estimated }
                    withAnimation(Motion.snappy) { manual.toggle() }
                } label: {
                    Text(manual ? L("Считать самому приложению") : L("Указать время и калории вручную"))
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading).padding(.horizontal, S.m)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var noteField: some View {
        TextField(L("Заметка: самочувствие, техника…"), text: $note, axis: .vertical)
            .lineLimit(2...6).font(F.body)
            .padding(S.m)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
    }

    private var footer: some View {
        HStack(spacing: 6) {
            stat(fmt(minutes), L("мин"), Theme.text)
            if setBased { stat(fmt(tonnage), L("кг всего"), Theme.text) }
            stat(fmt(shownKcal), L("≈ ккал"), Theme.kcal)
            Button { trySave() } label: {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy))
                    Text(L("Готово").uppercased()).tracking(0.6)
                }
                .font(.system(size: 15, weight: .heavy)).foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 20).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.accent))
                .opacity(wrong ? 0.4 : 1)
            }
            .buttonStyle(PressStyle())
            .disabled(wrong)
        }
        .padding(.horizontal, S.page).padding(.vertical, 10)
        .background(Theme.bg.opacity(0.97).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
        .animation(Motion.snappy, value: shownKcal)
        .animation(Motion.snappy, value: tonnage)
    }

    private func stat(_ v: String, _ t: String, _ c: Color) -> some View {
        VStack(spacing: 0) {
            Text(v).font(F.number(22)).foregroundStyle(c).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(t).font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var undoToast: some View {
        if let u = undo {
            Toast(text: u.text, action: u.exercises.isEmpty ? nil : L("Вернуть")) {
                haptic()
                withAnimation(Motion.snappy) { exercises = u.exercises; undo = nil }
            }
            .padding(.bottom, 84)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: u.id) {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if !Task.isCancelled { withAnimation(Motion.snappy) { undo = nil } }
            }
        }
    }

    private var picker: some View {
        ExerciseLibraryPicker { names in
            withAnimation(Motion.smooth) {
                for n in names {
                    exercises.append(ExerciseEntry(name: n, sets: store.lastSets(for: n) ?? SetMode.starter(n)))
                }
            }
        }
        .environmentObject(store)
    }

    // MARK: Actions

    private func flash(_ text: String) { withAnimation(Motion.snappy) { undo = Undo(text: text, exercises: []) } }

    private func removeSet(_ ex: Binding<ExerciseEntry>, _ id: UUID) {
        haptic(.medium)
        let before = exercises
        withAnimation(Motion.snappy) {
            ex.wrappedValue.sets.removeAll { $0.id == id }
            undo = Undo(text: L("Подход удалён"), exercises: before)
        }
    }

    private func remove(_ i: Int) {
        guard exercises.indices.contains(i) else { return }
        haptic(.medium)
        let before = exercises
        withAnimation(Motion.snappy) {
            exercises.remove(at: i)
            setSS(TrainLogic.cleaned(exercises.map(\.ss)))
            undo = Undo(text: LF("«{0}» убрано", before[i].name.loc), exercises: before)
        }
    }

    private func link(_ i: Int) { withAnimation(Motion.snappy) { setSS(TrainLogic.toggled(exercises.map(\.ss), at: i)) } }
    private func setSS(_ v: [Int?]) { for k in exercises.indices where v.indices.contains(k) { exercises[k].ss = v[k] } }

    private func trySave() {
        hideKeyboard()
        if changed, let q = SetCheck.question(exercises, store: store) { UINotificationFeedbackGenerator().notificationOccurred(.warning); question = q } else { save() }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let w = workout else { return }
        type = w.type; title = w.title; date = w.date; duration = w.durationMin
        calories = w.calories; exercises = w.exercises; note = w.note
        timed = w.timed == true
        manual = w.manual == true
    }

    private func save() {
        let fresh = isNew
        var cleaned = exercises
            .filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ex -> ExerciseEntry in
                var e = ex
                e.sets = ex.sets.filter { $0.reps > 0 || $0.weight > 0 }
                return e
            }
        let ss = TrainLogic.cleaned(cleaned.map(\.ss))
        for k in cleaned.indices { cleaned[k].ss = ss[k] }
        let w = Workout(id: workout?.id ?? UUID(), date: date, type: type,
                        title: title.trimmingCharacters(in: .whitespaces),
                        durationMin: minutes, calories: shownKcal,
                        exercises: cleaned, note: note,
                        timed: timed ? true : nil, manual: manual ? true : nil, netKcal: manual ? workout?.netKcal : true)
        let records = fresh ? Strength.newRecords(in: w, history: store.db.workouts, custom: store.db.customExercises ?? []) : []
        if fresh && w.isSetBased { WorkoutSession.shared.holdResults = true }
        store.upsertWorkout(w)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
        if fresh && w.isSetBased {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                WorkoutSession.shared.holdResults = false
                WorkoutSession.shared.newRecords = records
                WorkoutSession.shared.summary = w
            }
        }
    }
}

// MARK: - Order

struct OrderSheet: View {
    @Binding var exercises: [ExerciseEntry]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(exercises) { e in
                    HStack(spacing: 12) {
                        ExerciseVisual(name: e.name, size: 42, corner: 11)
                        Text(e.name.loc).font(F.headline).foregroundStyle(Theme.text)
                    }
                    .listRowBackground(Theme.card)
                }
                .onMove { from, to in
                    haptic()
                    exercises.move(fromOffsets: from, toOffset: to)
                    let ss = TrainLogic.cleaned(exercises.map(\.ss))
                    for k in exercises.indices { exercises[k].ss = ss[k] }
                }
            }
            .darkForm()
            .environment(\.editMode, .constant(.active))
            .navigationTitle(L("Порядок"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Готово")) { dismiss() }.fontWeight(.semibold) } }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }
}

// MARK: - Plates

struct PlatesSheet: View {
    @State var total: Double
    var onUse: (Double) -> Void
    @State private var bar: Double = 20
    @Environment(\.dismiss) private var dismiss

    private func height(_ p: Double) -> CGFloat { p >= 25 ? 92 : p >= 20 ? 84 : p >= 15 ? 74 : p >= 10 ? 62 : p >= 5 ? 48 : p >= 2.5 ? 38 : 30 }
    private func color(_ p: Double) -> Color {
        p >= 25 ? Color(hex: 0xE5333A) : p >= 20 ? Color(hex: 0x3D7BFF) : p >= 15 ? Color(hex: 0xF0B33A) : p >= 10 ? Color(hex: 0x3FC48C) : p >= 5 ? Color(hex: 0x9EA3AB) : Color(hex: 0x737984)
    }
    private func text(_ side: [Double], _ left: Double) -> String {
        if left < 0 { return L("Это легче грифа") }
        if side.isEmpty { return L("Только гриф") }
        let parts = TrainLogic.plates.compactMap { p -> String? in
            let n = side.filter { $0 == p }.count
            return n == 0 ? nil : (n > 1 ? "\(n)×" : "") + fmt(p, 2)
        }
        return LF("На каждую сторону: {0}", parts.joined(separator: " + "))
    }

    var body: some View {
        let p = TrainLogic.plates(total: total, bar: bar)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    Card(padding: S.l) {
                        VStack(spacing: S.m) {
                            HStack(spacing: 14) {
                                round("minus") { total = max(bar, total - 2.5) }
                                VStack(spacing: 0) {
                                    Text(fmt(total, 2)).font(F.number(46)).foregroundStyle(Theme.text).contentTransition(.numericText())
                                    Text(L("кг вместе с грифом")).font(F.caption).foregroundStyle(Theme.text2)
                                }
                                .frame(minWidth: 140)
                                round("plus") { total = min(500, total + 2.5) }
                            }
                            HStack(spacing: 3) {
                                RoundedRectangle(cornerRadius: 3).fill(Theme.text3).frame(width: 60, height: 8)
                                RoundedRectangle(cornerRadius: 3).fill(Theme.text2).frame(width: 8, height: 24)
                                ForEach(Array(p.side.enumerated()), id: \.offset) { _, x in
                                    RoundedRectangle(cornerRadius: 4).fill(color(x)).frame(width: x >= 15 ? 15 : (x >= 5 ? 12 : 8), height: height(x))
                                }
                                RoundedRectangle(cornerRadius: 4).fill(Theme.card2).frame(height: 14)
                            }
                            .frame(height: 100)
                            Text(text(p.side, p.left)).font(F.headline).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                            if p.left > 0.01 {
                                Text(LF("Ровно не собрать: не хватает {0} кг", fmt(p.left, 2))).font(F.caption).foregroundStyle(Theme.fat)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Eyebrow(L("Гриф"))
                    HStack(spacing: 8) {
                        ForEach([20.0, 15, 10, 8], id: \.self) { b in
                            Button { haptic(); withAnimation(Motion.snappy) { bar = b; total = max(total, b) } } label: {
                                Text(LF("{0} кг", fmt(b))).font(F.sub.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 42)
                                    .foregroundStyle(bar == b ? Theme.onAccent : Theme.text)
                                    .background(Capsule().fill(bar == b ? Theme.accent : Theme.card))
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                    Text(L("20 — олимпийский, 15 — женский, 8–10 — EZ и короткие.")).font(F.caption).foregroundStyle(Theme.text3)
                    PrimaryButton(title: LF("Поставить {0} кг в подходы", fmt(total, 2)), icon: "checkmark") { onUse(total); dismiss() }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(L("Блины на гриф"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private func round(_ icon: String, _ act: @escaping () -> Void) -> some View {
        Button { haptic(); withAnimation(Motion.snappy) { act() } } label: {
            Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 54, height: 54).background(Circle().fill(Theme.card2))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Templates

extension Store {
    func addTemplate(title: String, type: WorkoutType, exercises: [ExerciseEntry]) {
        let clean = exercises.filter { !$0.name.isEmpty }.map { ExerciseEntry(name: $0.name, sets: $0.sets.copied, rest: $0.rest, ss: $0.ss) }
        guard !clean.isEmpty else { return }
        db.templates = [WorkoutTemplate(title: title, type: type, exercises: clean)] + (db.templates ?? [])
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// A new workout from a template, with the weights of the last time.
    func workout(from t: WorkoutTemplate) -> Workout {
        let list = t.exercises.map { e -> ExerciseEntry in
            var sets = e.sets.copied
            if let last = lastSets(for: e.name)?.working, !last.isEmpty {
                for j in sets.indices where !sets[j].isWarm { sets[j].weight = last[min(j, last.count - 1)].weight }
            }
            return ExerciseEntry(name: e.name, sets: sets, rest: e.rest, ss: e.ss)
        }
        return Workout(date: Date(), type: t.type, title: t.title, durationMin: estimateMinutes(list), calories: 0, exercises: list)
    }
}

struct TemplateStrip: View {
    var list: [WorkoutTemplate]
    var onPick: (WorkoutTemplate) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(list) { t in
                    Button { haptic(); onPick(t) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                ForEach(t.exercises.prefix(3)) { e in ExerciseVisual(name: e.name, size: 40, corner: 10) }
                                if t.exercises.count > 3 { Text("+\(t.exercises.count - 3)").font(F.caption).foregroundStyle(Theme.text3) }
                            }
                            Text(t.title).font(F.headline).foregroundStyle(Theme.text).lineLimit(1)
                            Text("\(t.exercises.count) \(Workout.word(t.exercises.count, L("упражнение"), L("упражнения"), L("упражнений")))")
                                .font(F.caption).foregroundStyle(Theme.text3)
                        }
                        .padding(14)
                        .frame(width: 204, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.cardFill))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.stroke))
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
    }
}

/// Templates on the workouts tab: tap → start with the timer, log as done, delete.
struct TemplatesCard: View {
    @EnvironmentObject var store: Store
    @State private var picked: WorkoutTemplate? = nil
    @State private var logging: Workout? = nil
    var body: some View {
        if let list = store.db.templates, !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(title: L("Шаблоны"), trailing: "\(list.count)")
                TemplateStrip(list: list) { picked = $0 }
            }
            .confirmationDialog(picked?.title ?? "", isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } }), titleVisibility: .visible, presenting: picked) { t in
                Button(L("Начать с таймером")) { WorkoutSession.shared.start(store.workout(from: t), store: store) }
                Button(L("Записать как сделанную")) { logging = store.workout(from: t) }
                Button(L("Удалить шаблон"), role: .destructive) { withAnimation(Motion.snappy) { store.db.templates?.removeAll { $0.id == t.id } } }
            }
            .sheet(item: $logging) { w in EditWorkoutSheet(workout: w).environmentObject(store) }
        }
    }
}

// MARK: - Summary after a workout

extension Store {
    /// The last earlier workout that shares at least half of the exercises.
    func similar(to w: Workout) -> Workout? {
        let mine = Set(w.exercises.map { KcalEngine.norm(Lang.canon($0.name)) })
        guard !mine.isEmpty else { return nil }
        return db.workouts.filter { $0.id != w.id && $0.date < w.date && !$0.exercises.isEmpty }.sorted { $0.date > $1.date }.first { x in
            let his = Set(x.exercises.map { KcalEngine.norm(Lang.canon($0.name)) })
            return mine.intersection(his).count * 2 >= max(mine.count, his.count)
        }
    }
}

struct WorkoutSummarySheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var workout: Workout
    var records: [Strength.PR]
    var rankUps: [Ranks.RankUp]
    @State private var shown = false

    private func tonnage(_ w: Workout) -> Double { w.exercises.reduce(0) { $0 + $1.volume } }
    private var muscles: [(MuscleGroup, Double)] {
        var m: [MuscleGroup: Double] = [:]
        for e in workout.exercises {
            for (g, k) in Muscles.targets(e.name, custom: store.db.customExercises ?? []) { m[g, default: 0] += Double(e.sets.working.count) * k }
        }
        return m.filter { $0.value > 0 }.sorted { $0.value > $1.value }.prefix(5).map { ($0.key, $0.value) }
    }

    var body: some View {
        let v = tonnage(workout), prev = store.similar(to: workout), list = muscles
        ScrollView(showsIndicators: false) {
            VStack(spacing: S.m) {
                ZStack {
                    Circle().fill(Theme.accentSoft).frame(width: 112, height: 112).scaleEffect(shown ? 1 : 0.4)
                    Circle().stroke(Theme.accent.opacity(0.35), lineWidth: 2).frame(width: 88, height: 88).scaleEffect(shown ? 1 : 0.6)
                    Image(systemName: records.isEmpty ? "checkmark" : "trophy.fill").font(.system(size: 38, weight: .bold)).foregroundStyle(Theme.accent)
                        .scaleEffect(shown ? 1 : 0.3)
                }
                .padding(.top, S.l)
                VStack(spacing: 4) {
                    Text(records.isEmpty ? L("Тренировка записана") : (records.count == 1 ? L("Новый рекорд") : LF("Новых рекордов: {0}", "\(records.count)")))
                        .font(.system(size: 30, weight: .heavy).width(.condensed)).foregroundStyle(Theme.text)
                    Text(workout.displayTitle).font(F.sub).foregroundStyle(Theme.text2)
                }
                Card {
                    HStack(spacing: 0) {
                        big(fmt(workout.durationMin), L("мин"), Theme.text)
                        if v > 0 { big(fmt(v), L("кг поднято"), Theme.text) }
                        else { big("\(workout.setsCount)", Workout.word(workout.setsCount, L("подход"), L("подхода"), L("подходов")), Theme.text) }
                        big("≈ " + fmt(workout.calories), L("ккал"), Theme.kcal)
                    }
                }
                if !records.isEmpty { recordsCard }
                if !rankUps.isEmpty {
                    Card { VStack(spacing: 12) { ForEach(rankUps) { RankUpRow(up: $0) } } }
                }
                if let prev {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Eyebrow(L("Против прошлой такой же"))
                                Spacer()
                                Text(DF.dayTitle(prev.date)).font(F.caption).foregroundStyle(Theme.text3)
                            }
                            if v > 0 || tonnage(prev) > 0 { compare(L("Тоннаж"), v, tonnage(prev), L("кг")) }
                            compare(L("Подходы"), Double(workout.setsCount), Double(prev.setsCount), "")
                            compare(L("Калории"), workout.calories, prev.calories, L("ккал"))
                        }
                    }
                }
                if let top = list.first?.1 {
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Eyebrow(L("Что поработало"))
                            ForEach(list, id: \.0) { g, n in
                                HStack(spacing: 10) {
                                    Text(g.title).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text).frame(width: 112, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Theme.card2)
                                            Capsule().fill(Theme.accent).frame(width: shown ? max(6, geo.size.width * CGFloat(n / top)) : 6)
                                        }
                                    }
                                    .frame(height: 6)
                                    Text(LF("{0} подх.", fmt(n, 1))).font(F.caption).foregroundStyle(Theme.text3).frame(width: 58, alignment: .trailing)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, S.page).padding(.bottom, S.l)
        }
        .background(AppBackground())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: L("Отлично"), icon: "checkmark") { dismiss() }.padding(.horizontal, S.page).padding(.bottom, 8)
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.55, dampingFraction: 0.65)) { shown = true }
        }
    }

    private var recordsCard: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(records.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { RowDivider(inset: 16) }
                    HStack(spacing: 12) {
                        Image(systemName: "trophy.fill").font(.system(size: 14)).foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name.loc).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            Text(r.title).font(F.caption).foregroundStyle(Theme.text3)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(r.valueText).font(F.number(17)).foregroundStyle(Theme.text)
                            if let d = r.deltaText { Text(d).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent) }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                }
            }
        }
    }

    private func big(_ v: String, _ t: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(v).font(F.number(30)).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.6)
            Text(t).font(F.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }

    private func compare(_ t: String, _ a: Double, _ b: Double, _ unit: String) -> some View {
        let d = (a - b).rounded()
        return HStack(spacing: 8) {
            Text(t).font(F.sub).foregroundStyle(Theme.text2)
            Spacer()
            Text("\(fmt(b)) → \(fmt(a)) \(unit)").font(F.sub).foregroundStyle(Theme.text3)
            Text((d > 0 ? "+" : "") + fmt(d)).font(F.sub.weight(.bold)).foregroundStyle(d > 0 ? Theme.good : (d < 0 ? Theme.fat : Theme.text3)).frame(minWidth: 52, alignment: .trailing)
        }
    }
}

// MARK: - Progress of one exercise

struct ExerciseProgressCard: View {
    @EnvironmentObject var store: Store
    var name: String
    struct Point: Identifiable { var id: Date { date }; let date: Date; let v: Double }

    private func points(_ mode: SetMode) -> [Point] {
        let all = store.history(for: name, limit: 999).compactMap { h -> Point? in
            let v = h.sets.working.map { s in mode == .weighted ? (Strength.e1rm(weight: s.weight, reps: s.reps) ?? s.weight) : s.reps }.max() ?? 0
            return v > 0 ? Point(date: h.date, v: v) : nil
        }
        return Array(all.prefix(20).reversed())
    }

    var body: some View {
        let mode = SetMode.of(name, custom: store.db.customExercises ?? [])
        let p = points(mode)
        if p.count > 1, let first = p.first, let last = p.last {
            let unit = mode == .weighted ? L("кг") : mode.unit
            let d = last.v - first.v, lo = p.map(\.v).min() ?? 0, hi = p.map(\.v).max() ?? 1, pad = max((hi - lo) * 0.15, 1)
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Eyebrow(L("Прогресс"))
                        Spacer()
                        Text((d >= 0 ? "+" : "") + fmt(d, 1) + " " + unit).font(F.caption.weight(.bold)).foregroundStyle(d >= 0 ? Theme.good : Theme.fat)
                    }
                    Text(fmt(last.v, 1) + " " + unit).font(F.number(28)).foregroundStyle(Theme.text)
                    Chart(p) { x in
                        AreaMark(x: .value("d", x.date), yStart: .value("a", lo - pad), yEnd: .value("v", x.v))
                            .foregroundStyle(Theme.accent.opacity(0.12))
                        LineMark(x: .value("d", x.date), y: .value("v", x.v))
                            .foregroundStyle(Theme.accent).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        PointMark(x: .value("d", x.date), y: .value("v", x.v))
                            .foregroundStyle(Theme.accent).symbolSize(x.date == last.date ? 70 : 18)
                    }
                    .chartYScale(domain: (lo - pad)...(hi + pad))
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(height: 130)
                    Text(mode == .weighted ? L("Расчётный максимум на 1 раз по лучшему подходу каждой тренировки.") : L("Лучший подход каждой тренировки."))
                        .font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
