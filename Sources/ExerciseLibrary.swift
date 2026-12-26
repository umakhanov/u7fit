import SwiftUI

enum TrainPlace: String, Codable, CaseIterable, Identifiable {
    case gym, street, bar, cardio, stretch
    /// Where a person's own exercise can go (older versions of the app know only these three).
    static let own: [TrainPlace] = [.gym, .street, .bar]
    var id: String { rawValue }
    var title: String {
        switch self { case .gym: return L("Зал"); case .street: return L("Своё тело"); case .bar: return L("Турник")
        case .cardio: return L("Кардио"); case .stretch: return L("Растяжка") }
    }
}

/// Sections inside the «Турник» tab: pull-ups, muscle-ups, dips, hanging abs, static holds.
/// Floor work (push-ups, handstands, planche) lives in the bodyweight tab, grouped by muscle.
enum BarKind: String, CaseIterable, Identifiable {
    case pull, mu, dips, core, stat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pull: return L("Подтягивания")
        case .mu: return L("Выходы и подъёмы")
        case .dips: return L("Брусья")
        case .core: return L("Пресс на турнике")
        case .stat: return L("Статика и висы")
        }
    }
    var short: String {
        switch self {
        case .pull: return L("Подтягивания")
        case .mu: return L("Выходы")
        case .dips: return L("Брусья")
        case .core: return L("Пресс")
        case .stat: return L("Статика")
        }
    }
    var icon: String {
        switch self {
        case .pull, .mu: return "figure.climbing"
        case .dips: return "figure.strengthtraining.functional"
        case .core: return "figure.core.training"
        case .stat: return "figure.gymnastics"
        }
    }
}

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, biceps, triceps, forearms, traps, abs, quads, hamstrings, glutes, calves, cardio

    var id: String { rawValue }
    var title: String {
        switch self {
        case .chest: return L("Грудь")
        case .back: return L("Спина")
        case .shoulders: return L("Плечи")
        case .biceps: return L("Бицепс")
        case .triceps: return L("Трицепс")
        case .forearms: return L("Предплечья")
        case .traps: return L("Трапеции")
        case .abs: return L("Пресс / кор")
        case .quads: return L("Квадрицепс")
        case .hamstrings: return L("Бицепс бедра")
        case .glutes: return L("Ягодицы")
        case .calves: return L("Икры")
        case .cardio: return L("Кардио / взрывные")
        }
    }
    /// For workout names: «Спина и бицепс».
    var shortTitle: String {
        switch self {
        case .abs: return L("Пресс")
        case .hamstrings: return L("Бицепс бедра")
        case .cardio: return L("Кардио")
        default: return title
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

/// One row of exercises.json: the shared exercise base of the phone, the web app and the server.
struct ExerciseMeta: Decodable {
    var n: String                  // Russian name, the key everywhere
    var g: MuscleGroup
    var p: TrainPlace
    var f: String?                 // photo folder
    var q: Gear
    var l: Int                     // 1 easy … 3 hard
    var k: String?                 // section inside «Турник» and «Растяжка»
}

enum Gear: String, Decodable, CaseIterable, Identifiable {
    case body, bar, db, kb, cable, mach, band, ball, med, roll, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .body: return L("Без снаряда"); case .bar: return L("Штанга"); case .db: return L("Гантели"); case .kb: return L("Гиря")
        case .cable: return L("Блок"); case .mach: return L("Тренажёр"); case .band: return L("Резинка"); case .ball: return L("Фитбол")
        case .med: return L("Медбол"); case .roll: return L("Ролик"); case .other: return L("Другое")
        }
    }
}

/// Sections inside «Растяжка».
enum StretchKind: String, CaseIterable, Identifiable {
    case neck, arms, back, hips, legs, calves, roll
    var id: String { rawValue }
    var title: String {
        switch self {
        case .neck: return L("Шея и плечи"); case .arms: return L("Грудь и руки"); case .back: return L("Спина и корпус")
        case .hips: return L("Ягодицы и таз"); case .legs: return L("Бёдра и пах"); case .calves: return L("Икры и стопы")
        case .roll: return L("Раскатка роликом")
        }
    }
}

enum ExerciseLibrary {
    static let meta: [ExerciseMeta] = {
        guard let u = Bundle.main.url(forResource: "exercises", withExtension: "json"), let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode([ExerciseMeta].self, from: d) else { return [] }
        return m
    }()
    private static let byName: [String: ExerciseMeta] = Dictionary(meta.map { ($0.n.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
    static func info(_ name: String) -> ExerciseMeta? { byName[Lang.canon(name).lowercased().trimmingCharacters(in: .whitespaces)] }

    static let all: [LibExercise] = meta.map { LibExercise(name: $0.n, group: $0.g, place: $0.p) }

    /// Section inside «Турник» for each exercise done on a bar, dip bars or rings.
    static let barKind: [String: BarKind] = Dictionary(meta.compactMap { m in m.p == .bar ? m.k.flatMap(BarKind.init).map { (m.n, $0) } : nil }, uniquingKeysWith: { a, _ in a })

    /// Up to 8 moves for the same muscles, other gear first, never harder by more than one step.
    static func similar(to name: String) -> [ExerciseMeta] {
        guard let m = info(name) else { return [] }
        func load(_ n: String) -> [MuscleGroup: Double] { Dictionary((Muscles.table[n] ?? []).map { ($0.0, $0.1) }, uniquingKeysWith: max) }
        let a = load(m.n), mode = SetMode.of(m.n)
        func head(_ s: String) -> String { String(s.lowercased().prefix(5)) }
        let scored: [(ExerciseMeta, Double)] = meta.enumerated().compactMap { i, x in
            guard x.n != m.n, x.g == m.g, (x.p == .stretch) == (m.p == .stretch), (x.p == .cardio) == (m.p == .cardio), x.l <= m.l + 1 else { return nil }
            if m.p == .stretch && x.k != m.k { return nil }
            let b = load(x.n)
            var s = 0.0
            for g in Set(a.keys).union(b.keys) { s -= abs((a[g] ?? 0) - (b[g] ?? 0)) }
            if head(x.n) == head(m.n) { s += 0.8 }            // the same kind of movement: press for press, row for row
            if x.q != m.q { s += 0.3 }
            if SetMode.of(x.n) == mode { s += 0.2 }
            return (x, s - Double(i) / 2000)                  // well-known moves come first in the base
        }
        // at most three of one gear, so the list really offers a way out
        var out: [ExerciseMeta] = [], used: [Gear: Int] = [:]
        for (x, _) in scored.sorted(by: { $0.1 > $1.1 }) where (used[x.q] ?? 0) < (m.p == .stretch || m.p == .cardio ? 8 : 3) {
            out.append(x); used[x.q, default: 0] += 1
            if out.count == 8 { break }
        }
        return out
    }

    /// Every word of the query, in any order, in the name, its translation, the muscle or the gear.
    static func matches(_ e: LibExercise, _ words: [String]) -> Bool {
        let hay = haystack(e)
        return words.allSatisfy { hay.contains($0) }
    }
    private static var hay: [String: String] = [:]
    private static func haystack(_ e: LibExercise) -> String {
        if let h = hay[e.name] { return h }
        let h = KcalEngine.norm([e.name, e.name.loc, e.group.title, info(e.name)?.q.title ?? "", e.place.title].joined(separator: " "))
        hay[e.name] = h
        return h
    }
    static func words(_ q: String) -> [String] { KcalEngine.norm(q).split(separator: " ").map(String.init) }

    static func isStretch(_ name: String) -> Bool { info(name)?.p == .stretch }

    static func group(for name: String, custom: [LibExercise]) -> MuscleGroup? {
        let n = Lang.canon(name).lowercased().trimmingCharacters(in: .whitespaces)
        if let e = custom.first(where: { $0.name.lowercased() == n }) { return e.group }
        if let e = byName[n] { return e.g }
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
    @State private var kind: BarKind? = nil
    @State private var stretch: StretchKind? = nil
    @State private var endurance: Bool? = nil
    @State private var gear: Gear? = nil
    @State private var level: Int? = nil
    @State private var selected: [String] = []
    @State private var showCustom = false
    @State private var info: LibExercise? = nil
    @FocusState private var searching: Bool

    private var custom: [LibExercise] { store.db.customExercises ?? [] }
    private var cleanQuery: String { query.lowercased().trimmingCharacters(in: .whitespaces) }

    private var items: [LibExercise] {
        let words = ExerciseLibrary.words(query)
        var seen = Set<String>()
        return (custom + ExerciseLibrary.all).filter { e in
            let m = gear == nil && level == nil && place != .stretch ? nil : ExerciseLibrary.info(e.name)
            if let gear, m?.q != gear { return false }
            if let level, m?.l != level { return false }
            let fits: Bool
            if !words.isEmpty { fits = ExerciseLibrary.matches(e, words) }
            else if e.place != place { fits = false }
            else {
                switch place {
                case .bar: fits = kind == nil || kindOf(e) == kind
                case .stretch: fits = stretch == nil || m?.k == stretch?.rawValue
                case .cardio: fits = endurance == nil || (SetMode.of(e.name) == .minutes) == endurance
                default: fits = group == nil || e.group == group
                }
            }
            return fits && seen.insert(e.name.lowercased()).inserted
        }
    }

    private var groupsHere: [MuscleGroup] {
        let set = Set((custom + ExerciseLibrary.all).filter { $0.place == place }.map(\.group))
        return MuscleGroup.allCases.filter { set.contains($0) }
    }

    /// Custom exercises the user added in the «Турник» tab go to pull-ups unless the name says otherwise.
    private func kindOf(_ e: LibExercise) -> BarKind {
        if let k = ExerciseLibrary.barKind[e.name] { return k }
        let n = e.name.lowercased()
        if n.contains(L("выход")) || n.contains(L("подъём перевор")) || n.contains(L("подъем перевор")) { return .mu }
        if n.contains(L("брус")) { return .dips }
        if n.contains(L("отжим")) { return .dips }
        if n.contains(L("вис")) || n.contains(L("планш")) || n.contains(L("флаг")) || n.contains(L("стойк")) { return .stat }
        if n.contains(L("ног")) || n.contains(L("колен")) || n.contains(L("уголок")) { return .core }
        return .pull
    }

    private var recent: [LibExercise] {
        guard cleanQuery.isEmpty, group == nil, kind == nil, stretch == nil, endurance == nil, gear == nil, level == nil else { return [] }
        var out: [LibExercise] = [], seen = Set<String>()
        for w in store.db.workouts.sorted(by: { $0.date > $1.date }).prefix(30) {
            for ex in w.exercises {
                let n = Lang.canon(ex.name)
                guard seen.insert(n).inserted else { continue }
                if let e = custom.first(where: { $0.name == n }) ?? ExerciseLibrary.info(n).map({ LibExercise(name: $0.n, group: $0.g, place: $0.p) }), e.place == place { out.append(e) }
                if out.count == 6 { return out }
            }
        }
        return out
    }
    private var sections: [(id: String, icon: String, title: String, items: [LibExercise])] {
        let list = items
        if !cleanQuery.isEmpty || place == .gym || place == .street {
            let by = Dictionary(grouping: list, by: \.group)
            return MuscleGroup.allCases.compactMap { g in by[g].map { (g.rawValue, g.icon, g.title, $0) } }
        }
        switch place {
        case .bar:
            let by = Dictionary(grouping: list, by: kindOf)
            return BarKind.allCases.compactMap { k in by[k].map { (k.rawValue, k.icon, k.title, $0) } }
        case .stretch:
            let by = Dictionary(grouping: list) { ExerciseLibrary.info($0.name)?.k ?? "" }
            return StretchKind.allCases.compactMap { k in by[k.rawValue].map { (k.rawValue, "figure.flexibility", k.title, $0) } }
        default:
            let by = Dictionary(grouping: list) { SetMode.of($0.name) == .minutes }
            return [(true, "figure.run", L("Выносливость, минуты")), (false, "bolt.fill", L("Прыжки и рывки"))].compactMap { v in by[v.0].map { ("\(v.0)", v.1, v.2, $0) } }
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    let secs = sections, rec = recent
                    if secs.isEmpty {
                        Text(cleanQuery.isEmpty ? L("С такими фильтрами ничего нет") : L("Такого в базе нет — создай своё, это быстро"))
                            .font(F.sub).foregroundStyle(Theme.text2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 14).padding(.horizontal, 4)
                    }
                    if !rec.isEmpty {
                        sectionHeader(icon: "clock.arrow.circlepath", title: L("Недавние"), count: rec.count)
                        ForEach(rec) { e in row(e).id("r-" + e.name) }
                    }
                    ForEach(secs, id: \.id) { sec in
                        sectionHeader(icon: sec.icon, title: sec.title, count: sec.items.count)
                        ForEach(sec.items) { e in row(e) }
                    }
                    createCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.bg.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { filters }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .navigationTitle(L("Упражнения"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showCustom = true } label: { Label(L("Своё"), systemImage: "plus").labelStyle(.titleAndIcon) }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $info) { e in
                ExerciseInfoSheet(name: e.name, group: e.group) { n in
                    if !selected.contains(n) { withAnimation { selected.append(n) } }
                }
            }
            .sheet(isPresented: $showCustom) {
                CustomExerciseSheet(initialName: query, place: TrainPlace.own.contains(place) ? place : .street) { e in
                    var list = store.db.customExercises ?? []
                    list.removeAll { $0.name.lowercased() == e.name.lowercased() }
                    list.insert(e, at: 0)
                    store.db.customExercises = list
                    query = ""
                    withAnimation { if !selected.contains(e.name) { selected.append(e.name) } }
                }
            }
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    // MARK: search + filters (stay pinned while the list scrolls)

    private var filters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text3)
                TextField(LF("Найти среди {0} упражнений", "\(ExerciseLibrary.all.count)"), text: $query)
                    .foregroundStyle(Theme.text)
                    .focused($searching)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Theme.text3)
                    }
                    .buttonStyle(.plain)
                }
                filterMenu
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(searching ? Theme.accent.opacity(0.6) : Theme.stroke, lineWidth: 1))

            if cleanQuery.isEmpty {
                HStack(spacing: 0) {
                    ForEach(TrainPlace.allCases) { p in
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.3)) { place = p; group = nil; kind = nil; stretch = nil; endurance = nil; gear = nil }
                        } label: {
                            Text(p.title).font(.footnote.weight(.bold)).lineLimit(1).minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(Capsule().fill(place == p ? Theme.accent : Color.clear))
                                .foregroundStyle(place == p ? Theme.onAccent : Theme.text2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(Capsule().fill(Theme.card))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if place == .bar {
                            chip(L("Все"), active: kind == nil) { kind = nil }
                            ForEach(BarKind.allCases) { k in chip(k.short, active: kind == k) { kind = k } }
                        } else if place == .stretch {
                            chip(L("Все"), active: stretch == nil) { stretch = nil }
                            ForEach(StretchKind.allCases) { k in chip(k.title, active: stretch == k) { stretch = k } }
                        } else if place == .cardio {
                            chip(L("Все"), active: endurance == nil) { endurance = nil }
                            chip(L("Выносливость"), active: endurance == true) { endurance = true }
                            chip(L("Прыжки и рывки"), active: endurance == false) { endurance = false }
                        } else {
                            chip(L("Все"), active: group == nil) { group = nil }
                            ForEach(groupsHere) { g in chip(g.title, active: group == g) { group = g } }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8).padding(.bottom, 10)
        .background(Theme.bg.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 0.5) }
    }

    private func sectionHeader(icon: String, title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
            Text("\(count)").font(.caption.weight(.semibold)).foregroundStyle(Theme.text3)
            Spacer()
        }
        .padding(.top, 12).padding(.horizontal, 4)
    }

    private var gearsHere: [Gear] {
        let set = Set(ExerciseLibrary.meta.filter { !cleanQuery.isEmpty || $0.p == place }.map(\.q))
        return Gear.allCases.filter { set.contains($0) }
    }

    /// Gear and level: «есть только гантели», «попроще».
    private var filterMenu: some View {
        Menu {
            Picker(L("Снаряд"), selection: $gear) {
                Text(L("Любой снаряд")).tag(Gear?.none)
                ForEach(gearsHere) { Text($0.title).tag(Gear?.some($0)) }
            }
            Picker(L("Сложность"), selection: $level) {
                Text(L("Любая сложность")).tag(Int?.none)
                Text(L("Просто")).tag(Int?.some(1)); Text(L("Средне")).tag(Int?.some(2)); Text(L("Сложно")).tag(Int?.some(3))
            }
        } label: {
            let on = gear != nil || level != nil
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 15, weight: .bold))
                if let gear { Text(gear.title).font(.caption.weight(.bold)).lineLimit(1) }
            }
            .foregroundStyle(on ? Theme.onAccent : Theme.text2)
            .padding(.horizontal, 10).frame(minWidth: 38, minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Theme.accent : Theme.card2))
        }
        .accessibilityLabel(L("Фильтры: снаряд и сложность"))
    }

    // MARK: one exercise — the whole card is the button

    private func row(_ e: LibExercise) -> some View {
        let on = selected.contains(e.name)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 12) {
            ExerciseVisual(name: e.name, group: e.group, size: 60, corner: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(e.name.loc).font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(custom.contains(e) ? LF("Своё · {0}", "\(e.group.title)") : e.group.shortTitle + (ExerciseLibrary.info(e.name).map { " · " + $0.q.title } ?? ""))
                    .font(F.caption).foregroundStyle(on ? Theme.accent : Theme.text3)
            }
            Spacer(minLength: 4)
            Button { info = e } label: {
                Image(systemName: "info.circle").font(.system(size: 19)).foregroundStyle(Theme.text3)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ZStack {
                Circle().fill(on ? Theme.accent : Theme.accent.opacity(0.16))
                Image(systemName: on ? "checkmark" : "plus")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(on ? Theme.onAccent : Theme.accent)
            }
            .frame(width: 42, height: 42)
        }
        .padding(10)
        .background(shape.fill(on ? Theme.accent.opacity(0.10) : Theme.card))
        .overlay(shape.stroke(on ? Theme.accent.opacity(0.7) : Theme.stroke, lineWidth: on ? 1.5 : 1))
        .contentShape(shape)
        .onTapGesture { toggle(e.name) }
    }

    private var createCard: some View {
        Button { haptic(); showCustom = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.accent)
                    .frame(width: 60, height: 60)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                VStack(alignment: .leading, spacing: 4) {
                    Text(items.isEmpty && !cleanQuery.isEmpty ? LF("Создать «{0}»", "\(query.trimmingCharacters(in: .whitespaces))") : L("Нет нужного? Создай своё"))
                        .font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(L("Останется в твоей базе")).font(F.caption).foregroundStyle(Theme.text3)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                    .padding(.trailing, 6)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }

    // MARK: what is chosen + the one button that finishes

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if selected.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                    Text(L("Нажимай на упражнения, которые делал"))
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                }
                .frame(maxWidth: .infinity, minHeight: 54)
                .liquidGlass(in: Capsule())
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(selected, id: \.self) { name in
                            Button { toggle(name) } label: {
                                HStack(spacing: 6) {
                                    Text(name.loc).font(.caption.weight(.semibold)).lineLimit(1)
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.text3)
                                }
                                .padding(.horizontal, 11).frame(height: 30)
                                .foregroundStyle(Theme.text)
                                .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4).padding(.horizontal, 2)
                }
                GradientButton(title: LF("Добавить {0} {1}", "\(selected.count)", "\(word(selected.count))"), icon: "checkmark") {
                    onAdd(selected)
                    dismiss()
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
        .background(alignment: .bottom) {
            // soft fade so the list melts into the glass instead of a hard edge
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func toggle(_ name: String) {
        haptic()
        withAnimation(.spring(response: 0.25)) {
            if selected.contains(name) { selected.removeAll { $0 == name } } else { selected.append(name) }
        }
    }

    private func chip(_ t: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            withAnimation(.spring(response: 0.3)) { action() }
        } label: {
            Text(t).font(.caption.weight(.semibold))
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(Capsule().fill(active ? Theme.accent : Theme.card))
                .foregroundStyle(active ? Theme.onAccent : Theme.text2)
        }
        .buttonStyle(.plain)
    }

    private func word(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return L("упражнение") }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return L("упражнения") }
        return L("упражнений")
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
                    TextField(L("Название"), text: $name).font(.headline)
                } header: {
                    FormHeader(L("Название"))
                } footer: {
                    Text(L("Упражнение появится в каталоге — только у тебя."))
                }
                .listRowBackground(Theme.card)
                Section(header: FormHeader(L("Где"))) {
                    Picker(L("Где"), selection: $place) {
                        ForEach(TrainPlace.own) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Theme.card)
                Section(header: FormHeader(L("Рабочая группа мышц"))) {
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
                    GradientButton(title: L("Сохранить упражнение"), icon: "checkmark") {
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
            .navigationTitle(L("Новое упражнение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } } }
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
                if !ExerciseLibrary.isStretch(ex.name), let g = ExerciseLibrary.group(for: ex.name, custom: custom), w.date > (last[g] ?? .distantPast) {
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
                Text(L("Восстановление")).font(F.headline).foregroundStyle(Theme.text)
                HStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(Theme.card2, lineWidth: 10)
                        Circle().trim(from: 0, to: CGFloat(overall))
                            .stroke(color(overall), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(Int(overall * 100))%").font(F.number(22)).foregroundStyle(Theme.text)
                            Text(L("тело")).font(.caption2).foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(width: 86, height: 86)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(recovering.isEmpty ? L("Готов на все 100") : L("Можно тренировать"))
                            .font(.headline).foregroundStyle(Theme.text)
                        Text(recovering.isEmpty
                             ? L("Все группы мышц восстановлены — выбирай любую тренировку.")
                             : L("Лучше сегодня: ") + ready.prefix(4).map { $0.group.title.lowercased() }.joined(separator: ", ") + ".")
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
                                    Text(hoursLeft < 1 ? L("почти готово") : LF("ещё {0} ч", "\(Int(hoursLeft.rounded()))"))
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
