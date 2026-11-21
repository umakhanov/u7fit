import SwiftUI

enum TrainPlace: String, Codable, CaseIterable, Identifiable {
    case gym, street
    var id: String { rawValue }
    var title: String { self == .gym ? "Зал" : "Улица" }
}

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, biceps, triceps, forearms, traps, abs, quads, hamstrings, glutes, calves, cardio

    var id: String { rawValue }
    var title: String {
        switch self {
        case .chest: return "Грудь"
        case .back: return "Спина"
        case .shoulders: return "Плечи"
        case .biceps: return "Бицепс"
        case .triceps: return "Трицепс"
        case .forearms: return "Предплечья"
        case .traps: return "Трапеции"
        case .abs: return "Пресс / кор"
        case .quads: return "Квадрицепс"
        case .hamstrings: return "Бицепс бедра"
        case .glutes: return "Ягодицы"
        case .calves: return "Икры"
        case .cardio: return "Кардио / взрывные"
        }
    }
    var icon: String {
        switch self {
        case .chest, .shoulders, .triceps: return "figure.strengthtraining.traditional"
        case .back, .traps: return "figure.rower"
        case .biceps, .forearms: return "dumbbell.fill"
        case .abs: return "figure.core.training"
        case .quads, .hamstrings, .glutes: return "figure.strengthtraining.functional"
        case .calves: return "figure.step.training"
        case .cardio: return "figure.highintensity.intervaltraining"
        }
    }
    /// Hours to full recovery.
    var recoveryHours: Double {
        switch self {
        case .quads, .hamstrings, .glutes, .back: return 72
        case .cardio: return 24
        default: return 48
        }
    }
}

struct LibExercise: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var group: MuscleGroup
    var place: TrainPlace
}

enum ExerciseLibrary {
    static let all: [LibExercise] = {
        func g(_ n: String, _ m: MuscleGroup) -> LibExercise { LibExercise(name: n, group: m, place: .gym) }
        func s(_ n: String, _ m: MuscleGroup) -> LibExercise { LibExercise(name: n, group: m, place: .street) }
        return [
            g("Жим лёжа", .chest), g("Жим гантелей лёжа", .chest), g("Жим на наклонной скамье", .chest),
            g("Жим гантелей на наклонной", .chest), g("Разведения гантелей", .chest), g("Сведения в кроссовере", .chest),
            g("Жим в тренажёре на грудь", .chest), g("Бабочка (пек-дек)", .chest),
            g("Становая тяга", .back), g("Тяга штанги в наклоне", .back), g("Тяга верхнего блока", .back),
            g("Тяга нижнего блока", .back), g("Тяга гантели одной рукой", .back), g("Тяга Т-грифа", .back),
            g("Пуловер в блоке", .back), g("Гиперэкстензия", .back),
            g("Жим стоя (армейский)", .shoulders), g("Жим гантелей сидя", .shoulders), g("Махи гантелями в стороны", .shoulders),
            g("Махи в наклоне", .shoulders), g("Тяга к подбородку", .shoulders), g("Face pull", .shoulders),
            g("Подъём штанги на бицепс", .biceps), g("Подъём гантелей на бицепс", .biceps), g("Молотки", .biceps),
            g("Сгибания на скамье Скотта", .biceps), g("Сгибания в блоке", .biceps),
            g("Французский жим", .triceps), g("Разгибания на блоке", .triceps), g("Жим узким хватом", .triceps),
            g("Разгибание из-за головы", .triceps),
            g("Шраги", .traps), g("Шраги с гантелями", .traps), g("Прогулка фермера", .forearms), g("Сгибания запястий", .forearms),
            g("Приседания со штангой", .quads), g("Фронтальные приседания", .quads), g("Жим ногами", .quads),
            g("Разгибания ног", .quads), g("Гакк-приседания", .quads), g("Выпады с гантелями", .quads),
            g("Болгарские сплит-приседания", .quads),
            g("Румынская тяга", .hamstrings), g("Сгибания ног лёжа", .hamstrings), g("Сгибания ног сидя", .hamstrings),
            g("Ягодичный мост со штангой", .glutes), g("Отведение ноги в кроссовере", .glutes), g("Разведение ног в тренажёре", .glutes),
            g("Подъёмы на носки стоя", .calves), g("Подъёмы на носки сидя", .calves),
            g("Скручивания на блоке", .abs), g("Подъём ног в висе", .abs), g("Планка", .abs), g("Русские скручивания", .abs),
            g("Беговая дорожка", .cardio), g("Велотренажёр", .cardio), g("Гребной тренажёр", .cardio), g("Эллипс", .cardio),

            s("Подтягивания", .back), s("Подтягивания широким хватом", .back), s("Австралийские подтягивания", .back),
            s("Подтягивания обратным хватом", .biceps), s("Выход силой", .back), s("Архер-подтягивания", .back),
            s("Отжимания", .chest), s("Отжимания с широкой постановкой", .chest), s("Отжимания на брусьях", .chest),
            s("Отжимания с хлопком", .chest), s("Отжимания в стойке на руках", .shoulders), s("Пайк-отжимания", .shoulders),
            s("Алмазные отжимания", .triceps), s("Обратные отжимания от скамьи", .triceps),
            s("Уголок (L-sit)", .abs), s("Подъём ног к перекладине", .abs), s("Скручивания", .abs), s("Планка на локтях", .abs),
            s("Передний вис", .back), s("Планш", .shoulders), s("Человек-флаг", .abs), s("Стойка на руках", .shoulders),
            s("Приседания", .quads), s("Пистолетик", .quads), s("Выпады", .quads), s("Зашагивания на тумбу", .quads),
            s("Ягодичный мост", .glutes), s("Подъёмы на носки", .calves),
            s("Берпи", .cardio), s("Прыжки на тумбу", .cardio), s("Выпрыгивания из приседа", .cardio),
            s("Скакалка", .cardio), s("Бег", .cardio), s("Спринт в горку", .cardio), s("Прыжок в длину", .cardio)
        ]
    }()

    /// Finds the muscle group for any exercise name (library, custom, or by keywords).
    static func group(for name: String, custom: [LibExercise]) -> MuscleGroup? {
        let n = name.lowercased().trimmingCharacters(in: .whitespaces)
        if let e = (custom + all).first(where: { $0.name.lowercased() == n }) { return e.group }
        let keys: [(String, MuscleGroup)] = [("жим лёж", .chest), ("жим леж", .chest), ("грудь", .chest), ("отжим", .chest), ("развед", .chest),
                                              ("тяга", .back), ("подтяг", .back), ("спин", .back),
                                              ("плеч", .shoulders), ("мах", .shoulders), ("армейск", .shoulders),
                                              ("бицепс", .biceps), ("молот", .biceps), ("трицепс", .triceps), ("француз", .triceps),
                                              ("присед", .quads), ("выпад", .quads), ("жим ног", .quads), ("разгибания ног", .quads),
                                              ("сгибания ног", .hamstrings), ("ягод", .glutes), ("носк", .calves), ("икр", .calves),
                                              ("пресс", .abs), ("скруч", .abs), ("планк", .abs), ("бег", .cardio), ("кардио", .cardio)]
        return keys.first { n.contains($0.0) }?.1
    }
}

// MARK: - Picker (multi-select, Stance-like)

struct ExerciseLibraryPicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var onAdd: ([String]) -> Void

    @State private var place: TrainPlace = .gym
    @State private var query = ""
    @State private var group: MuscleGroup? = nil
    @State private var selected: [String] = []
    @State private var showCustom = false
    @State private var info: LibExercise? = nil

    private var custom: [LibExercise] { store.db.customExercises ?? [] }

    private var items: [LibExercise] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        return (custom + ExerciseLibrary.all).filter { e in
            (q.isEmpty ? e.place == place : true) &&
            (group == nil || e.group == group) &&
            (q.isEmpty || e.name.lowercased().contains(q))
        }
    }

    private var groupsHere: [MuscleGroup] {
        let set = Set((custom + ExerciseLibrary.all).filter { $0.place == place }.map(\.group))
        return MuscleGroup.allCases.filter { set.contains($0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    ForEach(TrainPlace.allCases) { p in
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.3)) { place = p; group = nil }
                        } label: {
                            Text(p.title).font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Capsule().fill(place == p ? Theme.accent : Color.clear))
                                .foregroundStyle(place == p ? Theme.onAccent : Theme.text2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(Capsule().fill(Theme.card))

                HStack(spacing: 10) {
                    Image(systemName: "hand.tap.fill").foregroundStyle(Theme.accent)
                    Text("Нажми «Добавить» у каждого упражнения, которое делал. Потом — зелёная кнопка внизу.")
                        .font(F.caption).foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent.opacity(0.12)))
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.text3)
                    TextField("Найти упражнение", text: $query).foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 14).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip("Все", active: group == nil) { group = nil }
                        ForEach(groupsHere) { g in chip(g.title, active: group == g) { group = g } }
                    }
                }

                List {
                    ForEach(MuscleGroup.allCases.filter { g in items.contains { $0.group == g } }) { g in
                        Section {
                            ForEach(items.filter { $0.group == g }) { e in row(e) }
                        } header: {
                            Text(g.title).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text3)
                        }
                        .listRowBackground(Theme.card)
                    }
                    Section {
                        Button { haptic(); showCustom = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "plus").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.accent)
                                    .frame(width: 56, height: 56)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent.opacity(0.14)))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(items.isEmpty && !query.isEmpty ? "Создать «\(query)»" : "Нет нужного? Создать своё")
                                        .font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                                    Text("Останется в твоей базе").font(F.caption).foregroundStyle(Theme.text3)
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.card)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .padding(.horizontal, 16)
            .background(Theme.bg.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                Group {
                    if selected.isEmpty {
                        Text("Пока ничего не выбрано")
                            .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text3)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Capsule().fill(Theme.card))
                    } else {
                        GradientButton(title: "Готово · добавить \(selected.count) \(word(selected.count))", icon: "checkmark") {
                            onAdd(selected)
                            dismiss()
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 6)
                .background(Theme.bg.opacity(0.96))
            }
            .navigationTitle("Добавить упражнения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) { Button("+ Своё") { showCustom = true }.fontWeight(.semibold) }
            }
            .sheet(item: $info) { e in
                ExerciseInfoSheet(name: e.name, group: e.group) {
                    if !selected.contains(e.name) { withAnimation { selected.append(e.name) } }
                }
            }
            .sheet(isPresented: $showCustom) {
                CustomExerciseSheet(initialName: query, place: place) { e in
                    var list = store.db.customExercises ?? []
                    list.removeAll { $0.name.lowercased() == e.name.lowercased() }
                    list.insert(e, at: 0)
                    store.db.customExercises = list
                    query = ""
                    withAnimation { selected.append(e.name) }
                }
            }
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private func row(_ e: LibExercise) -> some View {
        let on = selected.contains(e.name)
        return Button {
            haptic()
            withAnimation(.spring(response: 0.25)) {
                if on { selected.removeAll { $0 == e.name } } else { selected.append(e.name) }
            }
        } label: {
            HStack(spacing: 12) {
                ExerciseVisual(name: e.name, group: e.group, size: 56, corner: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.name).font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Button { info = e } label: {
                        Label("Как делать", systemImage: "info.circle").font(.caption.weight(.medium)).foregroundStyle(Theme.text2)
                    }
                    .buttonStyle(.borderless)
                }
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    Image(systemName: on ? "checkmark" : "plus").font(.system(size: 12, weight: .heavy))
                    Text(on ? "В списке" : "Добавить").font(.caption.weight(.bold))
                }
                .padding(.horizontal, 12).frame(height: 34)
                .foregroundStyle(on ? Theme.onAccent : Theme.accent)
                .background(Capsule().fill(on ? Theme.accent : Theme.accent.opacity(0.16)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(on ? Theme.accent.opacity(0.10) : Theme.card)
    }

    private func chip(_ t: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            withAnimation(.spring(response: 0.3)) { action() }
        } label: {
            Text(t).font(.caption.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(active ? Theme.accent : Theme.card))
                .foregroundStyle(active ? Theme.onAccent : Theme.text2)
        }
        .buttonStyle(.plain)
    }

    private func word(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "упражнение" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "упражнения" }
        return "упражнений"
    }
}

struct CustomExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    var initialName: String
    @State var place: TrainPlace
    var onSave: (LibExercise) -> Void
    @State private var name = ""
    @State private var group: MuscleGroup = .chest

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $name).font(.headline)
                } header: {
                    Text("Название")
                } footer: {
                    Text("Упражнение появится в каталоге — только у тебя.")
                }
                .listRowBackground(Theme.card)
                Section("Где") {
                    Picker("Где", selection: $place) {
                        ForEach(TrainPlace.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Theme.card)
                Section("Рабочая группа мышц") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                        ForEach(MuscleGroup.allCases) { g in
                            Button { haptic(); group = g } label: {
                                Text(g.title).font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(Capsule().fill(group == g ? Theme.accent : Theme.card2))
                                    .foregroundStyle(group == g ? Theme.onAccent : Theme.text2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Theme.card)
                Section {
                    GradientButton(title: "Сохранить упражнение", icon: "checkmark") {
                        let n = name.trimmingCharacters(in: .whitespaces)
                        guard !n.isEmpty else { return }
                        onSave(LibExercise(name: n, group: group, place: place))
                        dismiss()
                    }
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .navigationTitle("Новое упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .onAppear { if name.isEmpty { name = initialName } }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Recovery

struct RecoveryCard: View {
    @EnvironmentObject var store: Store

    private struct Item: Identifiable {
        var id: MuscleGroup { group }
        let group: MuscleGroup
        let percent: Double
        let last: Date?
    }

    private var items: [Item] {
        var last: [MuscleGroup: Date] = [:]
        let custom = store.db.customExercises ?? []
        for w in store.db.workouts {
            for ex in w.exercises {
                if let g = ExerciseLibrary.group(for: ex.name, custom: custom), w.date > (last[g] ?? .distantPast) {
                    last[g] = w.date
                }
            }
            if w.exercises.isEmpty, [.run, .cycling, .swim, .cardio, .walk, .martial].contains(w.type), w.date > (last[.cardio] ?? .distantPast) {
                last[.cardio] = w.date
            }
        }
        let groups: [MuscleGroup] = [.chest, .back, .shoulders, .biceps, .triceps, .abs, .quads, .hamstrings, .glutes, .calves]
        return groups.map { g in
            guard let d = last[g] else { return Item(group: g, percent: 1, last: nil) }
            let h = Date().timeIntervalSince(d) / 3600
            return Item(group: g, percent: min(1, max(0, h / g.recoveryHours)), last: d)
        }
    }

    var body: some View {
        let all = items
        let recovering = all.filter { $0.percent < 0.99 }.sorted { $0.percent < $1.percent }
        let ready = all.filter { $0.percent >= 0.99 }
        let overall = all.isEmpty ? 1 : all.reduce(0) { $0 + $1.percent } / Double(all.count)
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                Text("Восстановление").font(F.headline).foregroundStyle(Theme.text)
                HStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(Theme.card2, lineWidth: 10)
                        Circle().trim(from: 0, to: CGFloat(overall))
                            .stroke(color(overall), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(Int(overall * 100))%").font(F.number(22)).foregroundStyle(Theme.text)
                            Text("тело").font(.caption2).foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(width: 86, height: 86)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(recovering.isEmpty ? "Готов на все 100" : "Можно тренировать")
                            .font(.headline).foregroundStyle(Theme.text)
                        Text(recovering.isEmpty
                             ? "Все группы мышц восстановлены — выбирай любую тренировку."
                             : "Лучше сегодня: " + ready.prefix(4).map { $0.group.title.lowercased() }.joined(separator: ", ") + ".")
                            .font(.caption).foregroundStyle(Theme.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !recovering.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(recovering) { it in
                            let hoursLeft = max(0, (1 - it.percent) * it.group.recoveryHours)
                            VStack(spacing: 5) {
                                HStack {
                                    Text(it.group.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                    Spacer()
                                    Text(hoursLeft < 1 ? "почти готово" : "ещё \(Int(hoursLeft.rounded())) ч")
                                        .font(.caption.weight(.semibold)).foregroundStyle(color(it.percent))
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.card2)
                                        Capsule().fill(color(it.percent))
                                            .frame(width: max(6, geo.size.width * CGFloat(it.percent)))
                                    }
                                }
                                .frame(height: 5)
                            }
                        }
                    }
                }
                if !ready.isEmpty && !recovering.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ready) { it in
                                Label(it.group.title, systemImage: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(Theme.good.opacity(0.14)))
                                    .foregroundStyle(Theme.good)
                            }
                        }
                    }
                }
            }
        }
    }

    private func color(_ p: Double) -> Color {
        if p >= 0.99 { return Theme.good }
        if p >= 0.5 { return Theme.fat }
        return Theme.bad
    }
}
