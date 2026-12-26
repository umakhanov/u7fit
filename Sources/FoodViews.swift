import SwiftUI

// MARK: - Food diary

struct FoodView: View {
    @EnvironmentObject var store: Store
    @Environment(\.tabBarSpace) private var tabSpace
    @State private var date = Date()
    @State private var addMeal: MealType? = nil
    @State private var editing: FoodEntry? = nil
    @State private var showScanner = false
    @State private var showAI = false
    @State private var showDetails = false
    @State private var showNorm = false
    @State private var deleted: FoodEntry? = nil
    @State private var toastToken = UUID()

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    PageHeader(title: L("Питание"), subtitle: DF.dayTitle(date)) {
                        HStack(spacing: S.s) {
                            HeaderButton(icon: "barcode.viewfinder") { showScanner = true }
                            HeaderButton(icon: "plus", filled: true) { addMeal = MealType.byTime(date) }
                        }
                    }
                    WeekStrip(date: $date)
                    summary
                    if Calendar.current.isDateInToday(date) {
                        NextMealCard(date: date, onScan: { showScanner = true }, onAdd: { addMeal = MealType.byTime() })
                    }
                    dayAsYesterday
                    VStack(spacing: 12) {
                        ForEach(MealType.allCases) { meal in
                            MealCard(meal: meal, date: date,
                                     onAdd: { addMeal = meal },
                                     onOpen: { editing = $0 },
                                     onDelete: delete)
                        }
                        if !store.entries(on: date).isEmpty {
                            Label(L("Удерживай блюдо — добавить в другой день, ещё порцию или в «Мои блюда»"), systemImage: "hand.tap")
                                .font(F.caption).foregroundStyle(Theme.text3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                    }
                    WaterCard(date: date)
                    details
                }
                .appearIn(0)
                .padding(.horizontal, S.page)
                .padding(.bottom, S.l)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let d = deleted {
                    Toast(text: LF("«{0}» удалено", "\(d.name)"), action: L("Вернуть")) {
                        haptic()
                        withAnimation(.spring(response: 0.35)) { store.restoreFood(d); deleted = nil }
                    }
                    .padding(.bottom, tabSpace + 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(item: $addMeal) { meal in
                AddFoodSheet(date: date, meal: meal).environmentObject(store)
            }
            .sheet(item: $editing) { e in
                EntryEditSheet(entry: e) { delete(e) }.environmentObject(store)
            }
            .sheet(isPresented: $showNorm) { NormSheet(date: date).environmentObject(store) }
            .fullScreenCover(isPresented: $showScanner) {
                ScanFlowView(date: date, meal: MealType.byTime()) { showScanner = false }
                    .environmentObject(store)
            }
            .fullScreenCover(isPresented: $showAI) {
                AIFoodView(date: date, meal: MealType.byTime()) { showAI = false }
                    .environmentObject(store)
            }
        }
    }

    private func delete(_ e: FoodEntry) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        withAnimation(.spring(response: 0.35)) {
            store.deleteFood(e.id)
            deleted = e
        }
        let token = UUID()
        toastToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if toastToken == token { withAnimation { deleted = nil } }
        }
    }

    /// One tap to log everything eaten yesterday, while today is still empty.
    @ViewBuilder private var dayAsYesterday: some View {
        let prev = date.adding(days: -1)
        let items = store.entries(on: date).isEmpty ? store.entries(on: prev) : []
        if !items.isEmpty {
            Button {
                haptic(.medium)
                withAnimation(Motion.snappy) { for m in MealType.allCases { store.copyMeal(m, from: prev, to: date) } }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
                    Text(L("Весь день как вчера")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Text(LF("{0} ккал", fmt(items.reduce(0) { $0 + $1.kcal }))).font(F.sub).foregroundStyle(Theme.text2)
                }
                .padding(.horizontal, S.m).frame(minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke))
            }
            .buttonStyle(PressStyle())
        }
    }

    // MARK: Summary

    private func foodStat(_ title: String, _ v: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(title, color: Theme.text3)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(fmt(v)).font(F.number(24)).foregroundStyle(color).contentTransition(.numericText())
                Text(L("ккал")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text3)
            }
        }
    }

    private var summary: some View {
        let t = store.totals(on: date)
        let burned = store.burned(on: date)
        let goal = store.calorieGoal
        let left = store.allowance(on: date) - t.kcal
        let progress = t.kcal / max(left + t.kcal, 1)
        return Card(padding: S.m + 4) {
            VStack(alignment: .leading, spacing: S.l) {
                HStack(alignment: .center, spacing: 22) {
                    ZStack {
                        RingView(progress: progress, colors: [left >= 0 ? Theme.accent : Theme.bad], lineWidth: 13)
                        VStack(spacing: 0) {
                            Eyebrow(left >= 0 ? L("Ещё") : L("Сверх"), color: left >= 0 ? Theme.text3 : Theme.bad)
                            Text(fmt(abs(left))).font(F.number(32))
                                .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                                .contentTransition(.numericText())
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Eyebrow(L("ккал"), color: Theme.text3)
                        }
                        .padding(.horizontal, 18)
                    }
                    .frame(width: 136, height: 136)
                    VStack(alignment: .leading, spacing: 12) {
                        foodStat(L("Съедено"), t.kcal, Theme.text)
                        foodStat(L("Сожжено"), burned, Theme.kcal)
                        foodStat(L("Можно всего"), store.allowance(on: date), Theme.text2)
                    }
                    Spacer(minLength: 0)
                }
                Button { haptic(); showNorm = true } label: {
                    HStack {
                        Text(store.bonus(on: date) > 0 ? LF("{0} норма + {1} за активность", fmt(goal), fmt(store.bonus(on: date))) : LF("{0} норма", fmt(goal)))
                            .font(F.sub).foregroundStyle(Theme.text2)
                        Spacer()
                        Text(L("Почему столько")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                HStack(spacing: S.m) {
                    MacroBar(title: L("Белки"), value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                    MacroBar(title: L("Жиры"), value: t.fat, goal: store.fatGoal, color: Theme.fat)
                    MacroBar(title: L("Углеводы"), value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
                }
            }
        }
    }

    private func line(_ title: String, _ v: Double) -> some View {
        HStack(spacing: 8) {
            Text(title).font(F.caption).foregroundStyle(Theme.text3)
            Text(fmt(v)).font(F.number(14)).foregroundStyle(Theme.text).frame(minWidth: 44, alignment: .trailing)
        }
    }

    // MARK: Details

    private var details: some View {
        let t = store.totals(on: date)
        let workouts = store.burned(on: date)
        let isToday = Calendar.current.isDateInToday(date)
        let dayFraction = isToday ? Date().timeIntervalSince(Date().startOfDay) / 86400 : 1
        let spent = (store.tdee * dayFraction + workouts).rounded()
        let balance = t.kcal - spent
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                Button { withAnimation(.spring(response: 0.35)) { showDetails.toggle() } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Баланс дня")).font(F.headline).foregroundStyle(Theme.text)
                            Text(LF("{0} {1} ккал {2}", "\(balance <= 0 ? L("Дефицит") : L("Профицит"))", "\(fmt(abs(balance)))", "\(isToday ? LF("на {0}", "\(DF.string(Date(), "HH:mm"))") : L("за день"))"))
                                .font(F.sub).foregroundStyle(balance <= 0 ? Theme.good : Theme.fat)
                        }
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                            .rotationEffect(.degrees(showDetails ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showDetails {
                    VStack(spacing: 12) {
                        microRow(L("Клетчатка"), t.fiber, 30, goodWhenHigh: true)
                        microRow(L("Сахар"), t.sugar, 50)
                        microRow(L("Соль"), t.salt, 5)
                    }
                    Text(LF("Потрачено ≈ {0} ккал: обмен веществ с учётом времени дня, шаги и тренировки.", "\(fmt(spent))"))
                        .font(F.caption).foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func microRow(_ title: String, _ v: Double, _ limit: Double, goodWhenHigh: Bool = false) -> some View {
        let over = v > limit && !goodWhenHigh
        return VStack(spacing: 6) {
            HStack {
                Text(title).font(F.sub).foregroundStyle(Theme.text2)
                Spacer()
                Text(LF("{0} / {1} г", "\(fmt(v, 1))", "\(fmt(limit))")).font(F.caption.monospacedDigit()).foregroundStyle(over ? Theme.bad : Theme.text3)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card2)
                    Capsule().fill(over ? Theme.bad : Theme.accent)
                        .frame(width: max(4, geo.size.width * CGFloat(min(v / limit, 1))))
                }
            }
            .frame(height: 5)
        }
    }
}

// MARK: - Meal card

struct MealCard: View {
    @EnvironmentObject var store: Store
    var meal: MealType
    var date: Date
    var onAdd: () -> Void
    var onOpen: (FoodEntry) -> Void = { _ in }
    var onDelete: (FoodEntry) -> Void = { _ in }
    @State private var copy: CopyRequest? = nil
    @State private var savedName: String? = nil

    var body: some View {
        let items = store.entries(on: date, meal: meal)
        let kcal = items.reduce(0) { $0 + $1.kcal }
        let yesterday = items.isEmpty ? store.entries(on: date.adding(days: -1), meal: meal) : []
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: meal.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(meal.color)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(meal.color.opacity(0.14)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(meal.title).font(F.headline).foregroundStyle(Theme.text)
                    Text(items.isEmpty ? L("Пусто") : LF("{0} ккал", "\(fmt(kcal))")).font(F.sub).foregroundStyle(Theme.text2)
                }
                Spacer()
                if !items.isEmpty {
                    Menu {
                        Button {
                            copy = CopyRequest(entries: items, meal: meal, title: LF("{0} целиком", "\(meal.title)"))
                        } label: { Label(L("Добавить весь приём в другой день"), systemImage: "doc.on.doc") }
                        if !Calendar.current.isDateInToday(date) {
                            Button {
                                haptic(.medium)
                                withAnimation { store.copyEntries(items, to: Date(), meal: meal) }
                            } label: { Label(L("Повторить сегодня"), systemImage: "arrow.uturn.forward") }
                        }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.card2))
                            .foregroundStyle(Theme.text)
                    }
                }
                Button {
                    haptic()
                    onAdd()
                } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.card2))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(PressStyle())
            }
            .padding(.horizontal, S.m).padding(.vertical, 14)

            if !items.isEmpty {
                ForEach(items) { e in
                    RowDivider()
                    SwipeToDelete(onDelete: { onDelete(e) }) {
                        FoodRow(entry: e, onExact: { onOpen(e) })
                            .contentShape(Rectangle())
                            .onTapGesture { onOpen(e) }
                    }
                    .contextMenu {
                        if !Calendar.current.isDateInToday(date) {
                            Button {
                                withAnimation { store.copyEntries([e], to: Date(), meal: e.meal) }
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } label: { Label(L("Добавить и сегодня"), systemImage: "arrow.uturn.forward") }
                        } else {
                            Button {
                                withAnimation { store.copyEntries([e], to: date, meal: e.meal) }
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } label: { Label(L("Добавить ещё порцию"), systemImage: "plus.square.on.square") }
                        }
                        Button { copy = CopyRequest(entries: [e], meal: e.meal, title: e.name) } label: {
                            Label(L("Добавить в другой день…"), systemImage: "calendar.badge.plus")
                        }
                        Button {
                            store.saveEntryAsDish(e)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        } label: { Label(L("Сохранить в «Мои блюда»"), systemImage: "star") }
                        Divider()
                        Button { onOpen(e) } label: { Label(L("Изменить"), systemImage: "pencil") }
                        Button(role: .destructive) { onDelete(e) } label: { Label(L("Удалить"), systemImage: "trash") }
                    }
                }
            } else if !yesterday.isEmpty {
                RowDivider()
                Button {
                    haptic(.medium)
                    withAnimation { store.copyMeal(meal, from: date.adding(days: -1), to: date) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 13, weight: .semibold))
                        Text(L("Повторить как вчера")).font(F.sub.weight(.medium))
                        Spacer()
                        Text(LF("{0} ккал", "\(fmt(yesterday.reduce(0) { $0 + $1.kcal }))")).font(F.sub).foregroundStyle(Theme.text3)
                    }
                    .foregroundStyle(Theme.text2)
                    .padding(.horizontal, S.m).padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        .sheet(item: $copy) { r in CopyFoodSheet(request: r).environmentObject(store) }
    }
}

/// One eaten item: name and grams on the left, kcal on the right.
struct FoodRow: View {
    var entry: FoodEntry
    var onExact: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if entry.barcode != nil {
                        Image(systemName: "barcode").font(.system(size: 11)).foregroundStyle(Theme.text3)
                    }
                    Text(entry.name).font(F.body.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                }
                HStack(spacing: 7) {
                    if let onExact { GramsMenu(entry: entry, onExact: onExact) } else { Text(LF("{0} г", fmt(entry.grams, 1))).font(F.caption).foregroundStyle(Theme.text3) }
                    Text(LF("Б {0} · Ж {1} · У {2}", fmt(entry.protein, 1), fmt(entry.fat, 1), fmt(entry.carbs, 1)))
                        .font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(fmt(entry.kcal)).font(F.number(16)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, S.m).padding(.vertical, 12)
        .background(Theme.card)
    }
}

/// Swipe a row left to reveal a red «Удалить» button; a long swipe deletes at once.
struct SwipeToDelete<Content: View>: View {
    var onDelete: () -> Void
    @ViewBuilder var content: Content
    @State private var offset: CGFloat = 0
    @State private var horizontal: Bool? = nil
    private let reveal: CGFloat = 88

    var body: some View {
        ZStack(alignment: .trailing) {
            Theme.bad
                .overlay(alignment: .trailing) {
                    Button {
                        withAnimation(.spring(response: 0.3)) { offset = 0 }
                        onDelete()
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "trash.fill").font(.system(size: 15, weight: .semibold))
                            Text(L("Удалить")).font(F.caption)
                        }
                        .foregroundStyle(.white)
                        .frame(width: reveal)
                        .frame(maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .opacity(offset < 0 ? 1 : 0)
            content
                .offset(x: offset)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14)
                        .onChanged { v in
                            if horizontal == nil { horizontal = abs(v.translation.width) > abs(v.translation.height) }
                            guard horizontal == true else { return }
                            let base: CGFloat = offset <= -reveal + 1 ? -reveal : 0
                            offset = min(0, base + v.translation.width)
                        }
                        .onEnded { v in
                            defer { horizontal = nil }
                            guard horizontal == true else { return }
                            if offset < -220 {
                                withAnimation(.spring(response: 0.3)) { offset = 0 }
                                onDelete()
                            } else {
                                withAnimation(.spring(response: 0.3)) { offset = offset < -reveal / 2 ? -reveal : 0 }
                                if offset != 0 { haptic() }
                            }
                        }
                )
        }
        .clipped()
    }
}

// MARK: - Edit an eaten item

struct EntryEditSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var entry: FoodEntry
    var onDelete: () -> Void

    var body: some View {
        let e = entry
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(e.name).font(F.title).foregroundStyle(Theme.text)
                        if let b = e.brand, !b.isEmpty { Text(b).font(F.sub).foregroundStyle(Theme.text2) }
                    }
                    NutritionHero(kcal: e.kcal, protein: e.protein, fat: e.fat, carbs: e.carbs)
                    Card {
                        VStack(alignment: .leading, spacing: S.m) {
                            HStack {
                                Text(L("Съел, г")).font(F.body)
                                Spacer()
                                DecimalField(value: $entry.grams, integer: true)
                                    .multilineTextAlignment(.trailing)
                                    .font(F.number(20))
                                    .frame(width: 110)
                            }
                            GramChips(grams: $entry.grams)
                        }
                    }
                    VStack(alignment: .leading, spacing: S.s) {
                        Text(L("Приём пищи")).font(F.sub).foregroundStyle(Theme.text2)
                        MealChips(meal: $entry.meal)
                    }
                    Button(role: .destructive) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onDelete() }
                    } label: {
                        Text(L("Удалить из дневника")).font(F.headline).foregroundStyle(Theme.bad)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.plain)
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: L("Сохранить"), enabled: entry.grams > 0) {
                    store.updateFood(entry)
                    dismiss()
                }
                .padding(.horizontal, S.page).padding(.vertical, S.s)
                .background(Theme.bg)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } } }
            .keyboardDoneButton()
        }
        .presentationDetents([.large])
    }
}

// MARK: - Shared food pieces

/// Big kcal number with three macro tiles.
struct NutritionHero: View {
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(fmt(kcal)).font(F.number(40)).contentTransition(.numericText())
                        .animation(.spring(response: 0.4), value: kcal)
                    Text(L("ккал")).font(F.sub).foregroundStyle(Theme.text2)
                }
                HStack(spacing: S.s) {
                    tile(L("Белки"), protein, Theme.protein)
                    tile(L("Жиры"), fat, Theme.fat)
                    tile(L("Углеводы"), carbs, Theme.carbs)
                }
            }
        }
    }
    private func tile(_ t: String, _ v: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(c).frame(width: 7, height: 7)
                Text(t).font(F.caption).foregroundStyle(Theme.text2)
            }
            Text(LF("{0} г", "\(fmt(v, 1))")).font(F.number(16)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
    }
}

struct MealChips: View {
    @Binding var meal: MealType
    var body: some View {
        HStack(spacing: S.s) {
            ForEach(MealType.allCases) { m in
                let on = m == meal
                Button {
                    haptic()
                    meal = m
                } label: {
                    Text(m.title).font(F.sub.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(Capsule().fill(on ? Theme.accent : Theme.card))
                        .overlay(Capsule().stroke(on ? Color.clear : Theme.stroke))
                        .foregroundStyle(on ? Theme.onAccent : Theme.text)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct GramChips: View {
    @Binding var grams: Double
    var values: [Double] = [50, 100, 150, 200, 250, 300]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(values, id: \.self) { g in
                let on = grams == g
                Button {
                    haptic()
                    grams = g
                } label: {
                    Text("\(Int(g))").font(F.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(Capsule().fill(on ? Theme.accent : Theme.card2))
                        .foregroundStyle(on ? Theme.onAccent : Theme.text)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Add food

struct AddFoodSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var date: Date
    @State var meal: MealType
    @State private var query = ""
    @State private var path = NavigationPath()
    @State private var showScanner = false
    @State private var showAI = false
    @State private var showRecipe = false
    @State private var added: Set<UUID> = []
    @FocusState private var searching: Bool

    private var library: [FoodItem] { filter(store.db.library) }
    private var presets: [FoodItem] { query.isEmpty ? [] : filter(Presets.foods) }
    private var recent: [FoodItem] { query.isEmpty ? store.recentFoods : [] }
    private var scanned: [ScannedProduct] {
        let all = (store.db.scans ?? []).filter { $0.complete == true }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return Array(all.prefix(5)) }
        return all.filter { $0.displayName.lowercased().contains(q) || ($0.brand ?? "").lowercased().contains(q) || $0.code.hasPrefix(q) }
    }

    private func filter(_ list: [FoodItem]) -> [FoodItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return list }
        return list.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    // Step 1 — where it goes
                    MealChips(meal: $meal)

                    // Step 2 — how to add
                    searchField
                    if query.isEmpty {
                        HStack(spacing: 10) {
                            method(L("Скан"), "barcode.viewfinder", L("штрихкод")) { showScanner = true }
                            method(L("Фото"), "camera", L("или текстом")) { showAI = true }
                            method(L("Вручную"), "square.and.pencil", L("своё КБЖУ")) { path.append("custom") }
                        }
                        Button {
                            haptic(); showRecipe = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "frying.pan.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.onAccent)
                                    .frame(width: 40, height: 40)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Создать своё блюдо")).font(F.headline).foregroundStyle(Theme.text)
                                    Text(L("Из продуктов — КБЖУ посчитается само, потом в одно касание")).font(F.caption).foregroundStyle(Theme.text3)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke))
                        }
                        .buttonStyle(PressStyle())
                    }

                    // Step 3 — pick a product
                    if !scanned.isEmpty {
                        section(L("Сканированные")) {
                            ForEach(Array(scanned.enumerated()), id: \.element.id) { i, p in
                                if i > 0 { RowDivider() }
                                Button { path.append(p) } label: {
                                    HStack(spacing: 12) {
                                        ProductImage(url: p.image, size: 40)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(p.displayName).font(F.body.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                                            Text(p.brand ?? L("на 100 г")).font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                                        }
                                        Spacer()
                                        Text(fmt(p.kcal ?? 0)).font(F.number(15)).foregroundStyle(Theme.text2)
                                    }
                                    .padding(.horizontal, S.m).padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if !library.isEmpty { items(L("Избранное и мои блюда"), library, mine: true) }
                    if !recent.isEmpty { items(L("Недавние"), recent) }
                    if !presets.isEmpty { items(L("База продуктов"), presets) }
                    if !query.isEmpty && library.isEmpty && presets.isEmpty && scanned.isEmpty {
                        VStack(alignment: .leading, spacing: S.m) {
                            Text(L("Ничего не нашлось")).font(F.headline)
                            Text(L("Опиши блюдо словами — посчитаю КБЖУ, или впиши его вручную.")).font(F.sub).foregroundStyle(Theme.text2)
                            HStack(spacing: 10) {
                                SecondaryButton(title: L("Вручную")) { path.append("custom") }
                                PrimaryButton(title: L("Распознать")) { showAI = true }
                            }
                        }
                    }
                }
                .padding(.horizontal, S.page)
                .padding(.top, S.s)
                .padding(.bottom, S.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle(L("Добавить еду"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .navigationDestination(for: FoodItem.self) { item in
                PortionView(item: item, meal: $meal, date: date) { dismiss() }
            }
            .navigationDestination(for: String.self) { _ in
                CustomFoodView(meal: $meal, date: date, initialName: query) { dismiss() }
            }
            .navigationDestination(for: ScannedProduct.self) { p in
                ProductView(product: p, meal: $meal, date: date) { dismiss() }
            }
            .fullScreenCover(isPresented: $showScanner) {
                ScanFlowView(date: date, meal: meal) {
                    showScanner = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { dismiss() }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showRecipe) {
                RecipeBuilderView(date: date, meal: meal) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { dismiss() }
                }
                .environmentObject(store)
            }
            .fullScreenCover(isPresented: $showAI) {
                AIFoodView(date: date, meal: meal) {
                    showAI = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { dismiss() }
                }
                .environmentObject(store)
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text3)
            TextField(L("Найти продукт"), text: $query)
                .font(F.body)
                .focused($searching)
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14).frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(searching ? Theme.accent : Theme.stroke))
    }

    private func method(_ title: String, _ icon: String, _ sub: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(F.headline).foregroundStyle(Theme.text)
                    Text(sub).font(F.caption).foregroundStyle(Theme.text3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke))
        }
        .buttonStyle(PressStyle())
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: S.s) {
            Text(title).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
            VStack(spacing: 0) { content() }
                .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        }
    }

    private func items(_ title: String, _ list: [FoodItem], mine: Bool = false) -> some View {
        section(title) {
            ForEach(Array(list.prefix(40).enumerated()), id: \.element.id) { i, item in
                if i > 0 { RowDivider() }
                HStack(spacing: 12) {
                    Button { path.append(item) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(F.body.weight(.medium)).foregroundStyle(Theme.text).lineLimit(1)
                                Text(LF("{0} г · {1} ккал · Б {2} Ж {3} У {4}", "\(fmt(item.defaultGrams))", "\(fmt(item.kcal * item.defaultGrams / 100))", "\(fmt(item.protein * item.defaultGrams / 100, 1))", "\(fmt(item.fat * item.defaultGrams / 100, 1))", "\(fmt(item.carbs * item.defaultGrams / 100, 1))"))
                                    .font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if !mine {
                        let fav = store.db.library.contains { $0.name.lowercased() == item.name.lowercased() }
                        Button {
                            haptic()
                            withAnimation(Motion.snappy) {
                                if fav { store.db.library.removeAll { $0.name.lowercased() == item.name.lowercased() } } else { store.saveToLibrary(item) }
                            }
                        } label: {
                            Image(systemName: fav ? "heart.fill" : "heart").font(.system(size: 18)).foregroundStyle(fav ? Theme.bad : Theme.text3)
                                .frame(width: 32, height: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(fav ? L("Убрать из избранного") : L("В избранное"))
                    }
                    Button {
                        guard !added.contains(item.id) else { return }
                        store.addFood(item, grams: item.defaultGrams, meal: meal, day: date)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        withAnimation(.spring()) { _ = added.insert(item.id) }
                    } label: {
                        Image(systemName: added.contains(item.id) ? "checkmark.circle.fill" : "plus.circle.fill")
                            .font(.system(size: 26)).foregroundStyle(added.contains(item.id) ? Theme.good : Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, S.m).padding(.vertical, 11)
                .contextMenu {
                    Button { path.append(item) } label: { Label(L("Выбрать вес"), systemImage: "scalemass") }
                    if mine {
                        Button(role: .destructive) { withAnimation { store.removeFromLibrary(item) } } label: {
                            Label(L("Убрать из «Мои блюда»"), systemImage: "trash")
                        }
                    } else {
                        Button { store.saveToLibrary(item) } label: { Label(L("Сохранить в «Мои блюда»"), systemImage: "star") }
                    }
                }
            }
        }
    }
}

// MARK: - Portion

struct PortionView: View {
    @EnvironmentObject var store: Store
    var item: FoodItem
    @Binding var meal: MealType
    var date: Date
    var onDone: () -> Void
    @State private var grams: Double = 100
    @State private var count: Double = 1
    @State private var loaded = false

    var body: some View {
        let k = grams * count / 100
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: S.l) {
                Text(item.name).font(F.title).foregroundStyle(Theme.text)
                NutritionHero(kcal: item.kcal * k, protein: item.protein * k, fat: item.fat * k, carbs: item.carbs * k)
                Card {
                    VStack(alignment: .leading, spacing: S.m) {
                        HStack {
                            Text(L("Порция, г")).font(F.body)
                            Spacer()
                            DecimalField(value: $grams, integer: true)
                                .multilineTextAlignment(.trailing)
                                .font(F.number(20))
                                .frame(width: 110)
                        }
                        GramChips(grams: $grams)
                        RowDivider(inset: 0)
                        QuantityStepper(count: $count, unitName: L("порц."))
                        if count != 1 {
                            Text(LF("Итого {0} г", "\(fmt(grams * count))")).font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: S.s) {
                    Text(L("Приём пищи")).font(F.sub).foregroundStyle(Theme.text2)
                    MealChips(meal: $meal)
                }
            }
            .padding(S.page)
        }
        .background(AppBackground())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: LF("Добавить · {0} ккал", "\(fmt(item.kcal * k))"), enabled: grams * count > 0) {
                store.addFood(item, grams: grams * count, meal: meal, day: date)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onDone()
            }
            .padding(.horizontal, S.page).padding(.vertical, S.s)
            .background(Theme.bg)
        }
        .keyboardDoneButton()
        .navigationTitle(L("Порция"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !loaded { grams = item.defaultGrams; loaded = true }
        }
    }
}

// MARK: - Manual product

struct CustomFoodView: View {
    @EnvironmentObject var store: Store
    @Binding var meal: MealType
    var date: Date
    var initialName: String
    var onDone: () -> Void

    @State private var name = ""
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var fat: Double = 0
    @State private var carbs: Double = 0
    @State private var sugar: Double = 0
    @State private var fiber: Double = 0
    @State private var salt: Double = 0
    @State private var showMore = false
    @State private var grams: Double = 100
    @State private var perPortion = false
    @State private var saveToLibrary = true

    private var factor: Double { perPortion ? 1 : grams / 100 }
    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && grams > 0 }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: S.l) {
                Card {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField(L("Название, например «Плов»"), text: $name).font(F.headline)
                        RowDivider(inset: 0)
                        FieldRow(title: L("Сколько съел"), value: $grams, unit: L("г"), integer: true)
                        RowDivider(inset: 0)
                        Toggle(L("КБЖУ на всю порцию"), isOn: $perPortion).font(F.body).tint(Theme.accent)
                    }
                }

                VStack(alignment: .leading, spacing: S.s) {
                    Text(perPortion ? L("На всю порцию") : L("На 100 г")).font(F.sub).foregroundStyle(Theme.text2)
                    Card {
                        VStack(spacing: 14) {
                            FieldRow(title: L("Калории"), value: $kcal, unit: L("ккал"))
                            RowDivider(inset: 0)
                            FieldRow(title: L("Белки"), value: $protein, unit: L("г"))
                            RowDivider(inset: 0)
                            FieldRow(title: L("Жиры"), value: $fat, unit: L("г"))
                            RowDivider(inset: 0)
                            FieldRow(title: L("Углеводы"), value: $carbs, unit: L("г"))
                            if showMore {
                                RowDivider(inset: 0)
                                FieldRow(title: L("Сахар"), value: $sugar, unit: L("г"))
                                RowDivider(inset: 0)
                                FieldRow(title: L("Клетчатка"), value: $fiber, unit: L("г"))
                                RowDivider(inset: 0)
                                FieldRow(title: L("Соль"), value: $salt, unit: L("г"))
                            }
                        }
                    }
                    HStack {
                        Button(showMore ? L("Скрыть сахар и соль") : L("Сахар, клетчатка, соль")) { withAnimation { showMore.toggle() } }
                        Spacer()
                        Button(L("Калории из БЖУ")) { kcal = (protein * 4 + fat * 9 + carbs * 4).rounded() }
                    }
                    .font(F.sub.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 4)
                }

                FoodWarning(kcal: kcal, protein: protein, fat: fat, carbs: carbs, fiber: fiber, scale: perPortion ? grams / 100 : 1) { kcal = $0 }
                if !perPortion { DryHint(name: name, kcal: kcal, grams: grams) { grams = $0 } }

                NutritionHero(kcal: kcal * factor, protein: protein * factor, fat: fat * factor, carbs: carbs * factor)

                VStack(alignment: .leading, spacing: S.s) {
                    Text(L("Приём пищи")).font(F.sub).foregroundStyle(Theme.text2)
                    MealChips(meal: $meal)
                }
                Toggle(L("Сохранить в «Мои блюда»"), isOn: $saveToLibrary).font(F.body).tint(Theme.accent)
            }
            .padding(S.page)
        }
        .background(AppBackground())
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: L("Добавить"), enabled: valid) { add() }
                .padding(.horizontal, S.page).padding(.vertical, S.s)
                .background(Theme.bg)
        }
        .keyboardDoneButton()
        .navigationTitle(L("Свой продукт"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if name.isEmpty { name = initialName } }
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, grams > 0 else { return }
        let to100 = perPortion ? 100 / grams : 1
        let item = FoodItem(name: n, kcal: kcal * to100, protein: protein * to100, fat: fat * to100,
                            carbs: carbs * to100, defaultGrams: grams,
                            sugar: sugar > 0 ? sugar * to100 : nil,
                            fiber: fiber > 0 ? fiber * to100 : nil,
                            salt: salt > 0 ? salt * to100 : nil)
        if saveToLibrary { store.saveToLibrary(item) }
        store.addFood(item, grams: grams, meal: meal, day: date)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onDone()
    }
}
