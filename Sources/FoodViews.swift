import SwiftUI

struct FoodView: View {
    @EnvironmentObject var store: Store
    @State private var date = Date()
    @State private var addMeal: MealType? = nil
    @State private var showScanner = false
    @State private var showAI = false
    @State private var showDetails = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    PageHeader(title: "Питание", subtitle: DF.dayTitle(date)) {
                        HStack(spacing: 8) {
                            HeaderButton(icon: "barcode.viewfinder") { showScanner = true }
                            HeaderButton(icon: "sparkles") { showAI = true }
                            HeaderButton(icon: "plus", filled: true) { addMeal = MealType.byTime() }
                        }
                    }
                    WeekStrip(date: $date)
                    hero
                    if Calendar.current.isDateInToday(date) {
                        NextMealCard(date: date, onScan: { showScanner = true }, onAdd: { addMeal = MealType.byTime() })
                    }
                    SectionLabel(title: "Приёмы пищи", trailing: "\(store.entries(on: date).count) записей")
                        .padding(.top, 4)
                    ForEach(MealType.allCases) { meal in
                        MealCard(meal: meal, date: date) { addMeal = meal }
                    }
                    WaterCard(date: date)
                    details
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $addMeal) { meal in
                AddFoodSheet(date: date, meal: meal).environmentObject(store)
            }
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

    // MARK: Hero

    private var hero: some View {
        let t = store.totals(on: date)
        let workouts = store.burned(on: date)
        let goal = store.calorieGoal + workouts
        let left = goal - t.kcal
        return Card(padding: 18) {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(Theme.card2, lineWidth: 14)
                        Circle()
                            .trim(from: 0, to: CGFloat(min(max(t.kcal / max(goal, 1), 0.001), 1)))
                            .stroke(AngularGradient(colors: [Theme.accent, Theme.accent2, Theme.accent], center: .center),
                                    style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .shadow(color: Theme.accent.opacity(0.5), radius: 8)
                            .animation(.spring(response: 0.8), value: t.kcal)
                        VStack(spacing: 0) {
                            Text(fmt(abs(left))).font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                                .contentTransition(.numericText())
                            Text(left >= 0 ? "осталось" : "перебор").font(.caption).foregroundStyle(Theme.text2)
                        }
                    }
                    .frame(width: 128, height: 128)
                    VStack(alignment: .leading, spacing: 12) {
                        heroRow("fork.knife", "Съедено", t.kcal, Theme.accent)
                        heroRow("flame.fill", "Сожжено", workouts, Theme.kcal)
                        heroRow("target", "Норма", store.calorieGoal, Theme.text2)
                    }
                }
                HStack(spacing: 10) {
                    macroTile("Белки", t.protein, store.proteinGoal, Theme.protein, priority: true)
                    macroTile("Жиры", t.fat, store.fatGoal, Theme.fat)
                    macroTile("Углеводы", t.carbs, store.carbsGoal, Theme.carbs)
                }
            }
        }
    }

    private func heroRow(_ icon: String, _ title: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(c)
                .frame(width: 30, height: 30)
                .background(Circle().fill(c.opacity(0.14)))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(Theme.text2)
                Text("\(fmt(v)) ккал").font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
            }
        }
    }

    private func macroTile(_ title: String, _ v: Double, _ goal: Double, _ c: Color, priority: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                if priority && store.db.profile.goal != .maintain {
                    Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(c)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(fmt(v)).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text)
                Text("/\(fmt(goal)) г").font(.caption2).foregroundStyle(Theme.text3)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card2)
                    Capsule().fill(c).frame(width: max(5, geo.size.width * CGFloat(min(goal > 0 ? v / goal : 0, 1))))
                        .animation(.spring(), value: v)
                }
            }
            .frame(height: 5)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card2.opacity(0.55)))
    }

    // MARK: Details

    private var details: some View {
        let t = store.totals(on: date)
        let workouts = store.burned(on: date)
        let isToday = Calendar.current.isDateInToday(date)
        let dayFraction = isToday ? Date().timeIntervalSince(Date().startOfDay) / 86400 : 1
        let spent = (store.tdee * dayFraction + workouts).rounded()
        let balance = t.kcal - spent
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Button { withAnimation(.spring()) { showDetails.toggle() } } label: {
                    HStack {
                        Text("Баланс и микронутриенты").font(.headline).foregroundStyle(Theme.text)
                        Image(systemName: showDetails ? "chevron.up" : "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Theme.text3)
                    }
                }
                .buttonStyle(.plain)
                HStack(spacing: 8) {
                    Text(balance <= 0 ? "Дефицит" : "Профицит").font(.caption.weight(.heavy))
                        .foregroundStyle(balance <= 0 ? Theme.good : Theme.fat)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill((balance <= 0 ? Theme.good : Theme.fat).opacity(0.14)))
                    Text("\(balance > 0 ? "+" : "−")\(fmt(abs(balance))) ккал \(isToday ? "на \(DF.string(Date(), "HH:mm"))" : "за день")")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    Spacer()
                }
                if showDetails {
                    VStack(spacing: 10) {
                        microRow("Клетчатка", t.fiber, 30, goodWhenHigh: true)
                        microRow("Сахар", t.sugar, 50)
                        microRow("Соль", t.salt, 5)
                    }
                    Text("Потрачено ≈ \(fmt(spent)) ккал: обмен веществ с учётом времени дня + тренировки.")
                        .font(.caption2).foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func microRow(_ title: String, _ v: Double, _ limit: Double, goodWhenHigh: Bool = false) -> some View {
        let over = v > limit && !goodWhenHigh
        return VStack(spacing: 6) {
            HStack {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                Spacer()
                Text("\(fmt(v, 1)) / \(fmt(limit)) г").font(.caption.monospacedDigit()).foregroundStyle(over ? Theme.bad : Theme.text3)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card2)
                    Capsule().fill(over ? AnyShapeStyle(Theme.bad) : AnyShapeStyle(Theme.glowGradient))
                        .frame(width: max(4, geo.size.width * CGFloat(min(v / limit, 1))))
                }
            }
            .frame(height: 6)
        }
    }
}

/// One meal (breakfast/lunch/…) as a clean card.
struct MealCard: View {
    @EnvironmentObject var store: Store
    var meal: MealType
    var date: Date
    var onAdd: () -> Void

    var body: some View {
        let items = store.entries(on: date, meal: meal)
        let kcal = items.reduce(0) { $0 + $1.kcal }
        let yesterday = store.entries(on: date.adding(days: -1), meal: meal)
        return Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: meal.icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(meal.color)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(meal.color.opacity(0.15)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(meal.title).font(.headline).foregroundStyle(Theme.text)
                        Text(items.isEmpty ? "Пока пусто" : "\(fmt(kcal)) ккал · \(items.count) \(items.count == 1 ? "блюдо" : (items.count < 5 ? "блюда" : "блюд"))")
                            .font(.caption).foregroundStyle(Theme.text2)
                    }
                    Spacer()
                    Button {
                        haptic()
                        onAdd()
                    } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .heavy))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Theme.accent.opacity(0.15)))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                if !items.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                            FoodRow(entry: e)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                                .contextMenu {
                                    Button(role: .destructive) {
                                        withAnimation { store.deleteFood(e.id) }
                                    } label: { Label("Удалить", systemImage: "trash") }
                                }
                            if i < items.count - 1 { Divider().overlay(Theme.stroke) }
                        }
                    }
                    .padding(.horizontal, 4)
                } else if !yesterday.isEmpty {
                    Button {
                        haptic(.medium)
                        withAnimation { store.copyMeal(meal, from: date.adding(days: -1), to: date) }
                    } label: {
                        Label("Повторить как вчера · \(fmt(yesterday.reduce(0) { $0 + $1.kcal })) ккал", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(Theme.card2))
                            .foregroundStyle(Theme.text2)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct FoodRow: View {
    var entry: FoodEntry
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    if entry.barcode != nil {
                        Image(systemName: "barcode").font(.caption2).foregroundStyle(Theme.accent)
                    }
                    Text(entry.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                HStack(spacing: 8) {
                    Text("\(fmt(entry.grams)) г").foregroundStyle(Theme.text2)
                    macro("Б", entry.protein, Theme.protein)
                    macro("Ж", entry.fat, Theme.fat)
                    macro("У", entry.carbs, Theme.carbs)
                }
                .font(.caption)
            }
            Spacer()
            Text(fmt(entry.kcal)).font(.headline) + Text(" ккал").font(.caption).foregroundColor(Theme.text2)
        }
        .padding(.vertical, 2)
    }

    private func macro(_ l: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 2) {
            Circle().fill(c).frame(width: 5, height: 5)
            Text("\(l) \(fmt(v, 1))").foregroundStyle(Theme.text2)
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

    private var library: [FoodItem] { filter(store.db.library) }
    private var presets: [FoodItem] { filter(Presets.foods) }
    private var recent: [FoodItem] { query.isEmpty ? store.recentFoods : [] }
    private var scanned: [ScannedProduct] {
        let all = (store.db.scans ?? []).filter { $0.complete == true }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return Array(all.prefix(6)) }
        return all.filter { $0.displayName.lowercased().contains(q) || ($0.brand ?? "").lowercased().contains(q) || $0.code.hasPrefix(q) }
    }

    private func filter(_ list: [FoodItem]) -> [FoodItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty { return list }
        return list.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Picker("Приём пищи", selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    HStack(spacing: 12) {
                        Button {
                            haptic(.medium)
                            showScanner = true
                        } label: {
                            BigActionTile(icon: "barcode.viewfinder", title: "Сканер", subtitle: "штрих-код",
                                          colors: [Color(hex: 0xE5333A), Color(hex: 0x6E161A)])
                        }
                        .buttonStyle(.plain)
                        Button {
                            haptic(.medium)
                            showAI = true
                        } label: {
                            BigActionTile(icon: "sparkles", title: "Умный ввод", subtitle: "фото или текст",
                                          colors: [Color(hex: 0xFF6A4D), Color(hex: 0xB7262D)])
                        }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                Section {
                    NavigationLink(value: "custom") {
                        HStack(spacing: 12) {
                            IconBadge(system: "square.and.pencil", color: Theme.accent)
                            VStack(alignment: .leading) {
                                Text("Свой продукт / блюдо").font(.subheadline.weight(.semibold))
                                Text("Вписать название и КБЖУ вручную").font(.caption).foregroundStyle(Theme.text2)
                            }
                        }
                    }
                }
                .listRowBackground(Theme.card)

                if !scanned.isEmpty {
                    Section("Сканированные") {
                        ForEach(scanned) { p in
                            NavigationLink(value: p) {
                                HStack(spacing: 12) {
                                    ProductImage(url: p.image, size: 40)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(p.displayName).font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text([p.brand ?? "", "Б \(fmt(p.protein ?? 0, 1)) · Ж \(fmt(p.fat ?? 0, 1)) · У \(fmt(p.carbs ?? 0, 1))"]
                                            .filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(Theme.text2).lineLimit(1)
                                    }
                                    Spacer()
                                    Text(fmt(p.kcal ?? 0)).font(.subheadline.weight(.bold)).foregroundStyle(Theme.kcal)
                                }
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                if !recent.isEmpty { itemsSection("Недавние", recent) }
                if !library.isEmpty { itemsSection("Мои продукты", library) }
                if !presets.isEmpty { itemsSection("База продуктов", presets) }
            }
            .darkForm()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Поиск продукта")
            .navigationTitle("Добавить еду")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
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

    private func itemsSection(_ title: String, _ items: [FoodItem]) -> some View {
        Section(title) {
            ForEach(items) { item in
                NavigationLink(value: item) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.subheadline.weight(.semibold))
                            Text("Б \(fmt(item.protein, 1)) · Ж \(fmt(item.fat, 1)) · У \(fmt(item.carbs, 1)) на 100 г")
                                .font(.caption).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Text("\(fmt(item.kcal))").font(.subheadline.weight(.bold)).foregroundStyle(Theme.kcal)
                    }
                }
            }
        }
        .listRowBackground(Theme.card)
    }
}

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
        Form {
            Section {
                VStack(spacing: 6) {
                    Text(item.name).font(.title2.bold()).multilineTextAlignment(.center)
                    Text("\(fmt(item.kcal * k)) ккал")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.accentGradient)
                        .contentTransition(.numericText())
                        .animation(.spring(), value: grams * count)
                    HStack(spacing: 18) {
                        macroCircle("Белки", item.protein * k, Theme.protein)
                        macroCircle("Жиры", item.fat * k, Theme.fat)
                        macroCircle("Углеводы", item.carbs * k, Theme.carbs)
                    }
                    .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section("Порция") {
                FieldRow(title: "Вес одной порции", value: $grams, unit: "г")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach([50.0, 100, 150, 200, 250, 300, 400], id: \.self) { g in
                            Button("\(Int(g)) г") { haptic(); grams = g }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Capsule().fill(grams == g ? Theme.accent : Theme.card2))
                                .foregroundStyle(Theme.text)
                                .buttonStyle(.plain)
                        }
                    }
                }
                QuantityStepper(count: $count, unitName: "порц.")
                if count != 1 {
                    HStack {
                        Text("Итого").foregroundStyle(Theme.text2)
                        Spacer()
                        Text("\(fmt(count, 1)) × \(fmt(grams)) г = \(fmt(grams * count)) г").font(.subheadline.weight(.semibold))
                    }
                }
                Picker("Приём пищи", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
            }
            .listRowBackground(Theme.card)

            Section {
                GradientButton(title: "Добавить в дневник", icon: "checkmark") {
                    guard grams * count > 0 else { return }
                    store.addFood(item, grams: grams * count, meal: meal, day: date)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onDone()
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        }
        .darkForm()
        .keyboardDoneButton()
        .navigationTitle("Порция")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !loaded { grams = item.defaultGrams; loaded = true }
        }
    }

    private func macroCircle(_ title: String, _ v: Double, _ c: Color) -> some View {
        VStack(spacing: 4) {
            Text(fmt(v, 1)).font(.headline).foregroundStyle(c)
            Text(title).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(minWidth: 80)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(c.opacity(0.12)))
    }
}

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

    var body: some View {
        Form {
            Section("Продукт") {
                TextField("Название (например, Мясо)", text: $name)
                    .font(.body.weight(.semibold))
                FieldRow(title: "Сколько съел", value: $grams, unit: "г")
                Toggle("КБЖУ указано на всю порцию", isOn: $perPortion)
            }
            .listRowBackground(Theme.card)

            Section(perPortion ? "КБЖУ на всю порцию" : "КБЖУ на 100 г") {
                FieldRow(title: "Калории", value: $kcal, unit: "ккал")
                FieldRow(title: "Белки", value: $protein, unit: "г")
                FieldRow(title: "Жиры", value: $fat, unit: "г")
                FieldRow(title: "Углеводы", value: $carbs, unit: "г")
                DisclosureGroup("Сахар, клетчатка, соль", isExpanded: $showMore) {
                    FieldRow(title: "Сахар", value: $sugar, unit: "г")
                    FieldRow(title: "Клетчатка", value: $fiber, unit: "г")
                    FieldRow(title: "Соль", value: $salt, unit: "г")
                }
                .tint(Theme.text2)
                Button("Посчитать калории из БЖУ") {
                    let k = protein * 4 + fat * 9 + carbs * 4
                    kcal = k.rounded()
                }
                .font(.subheadline)
            }
            .listRowBackground(Theme.card)

            Section {
                HStack {
                    Text("Итого").foregroundStyle(Theme.text2)
                    Spacer()
                    Text("\(fmt(kcal * factor)) ккал · Б \(fmt(protein * factor, 1)) · Ж \(fmt(fat * factor, 1)) · У \(fmt(carbs * factor, 1))")
                        .font(.footnote.weight(.semibold))
                }
                Picker("Приём пищи", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Сохранить в «Мои продукты»", isOn: $saveToLibrary)
            }
            .listRowBackground(Theme.card)

            Section {
                GradientButton(title: "Добавить", icon: "checkmark") { add() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || grams <= 0)
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
        .darkForm()
        .keyboardDoneButton()
        .navigationTitle("Свой продукт")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if name.isEmpty { name = initialName } }
    }

    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, grams > 0 else { return }
        // приводим к значениям на 100 г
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

struct NutrientPill: View {
    var title: String
    var value: Double
    var limit: Double
    var unit: String
    var overIsBad: Bool

    private var color: Color {
        if overIsBad { return value > limit ? Theme.bad : (value > limit * 0.8 ? Theme.fat : Theme.good) }
        return value >= limit ? Theme.good : Theme.text2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(Theme.text2)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(fmt(value, value < 10 ? 1 : 0)).font(.subheadline.weight(.heavy)).foregroundStyle(color)
                Text("/ \(fmt(limit)) \(unit)").font(.caption2).foregroundStyle(Theme.text3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
    }
}

struct BigActionTile: View {
    var icon: String
    var title: String
    var subtitle: String
    var colors: [Color]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.2)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.text)
                Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(alignment: .topTrailing) {
            Circle().fill(.white.opacity(0.12)).frame(width: 70, height: 70).offset(x: 20, y: -20)
                .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: (colors.first ?? .clear).opacity(0.4), radius: 12, y: 6)
    }
}
