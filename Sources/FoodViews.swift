import SwiftUI

struct FoodView: View {
    @EnvironmentObject var store: Store
    @State private var date = Date()
    @State private var addMeal: MealType? = nil
    @State private var showScanner = false
    @State private var showAI = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    WeekStrip(date: $date)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    summary
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    NextMealCard(date: date, onScan: { showScanner = true }, onAdd: { addMeal = MealType.byTime() })
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: 0))
                }
                .listRowSeparator(.hidden)

                ForEach(MealType.allCases) { meal in
                    mealSection(meal)
                }
            }
            .listStyle(.insetGrouped)
            .darkForm()
            .navigationTitle("Питание")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 14) {
                        Button { showScanner = true } label: {
                            Image(systemName: "barcode.viewfinder").font(.title3.weight(.semibold))
                                .foregroundStyle(Theme.accentGradient)
                        }
                        Button { showAI = true } label: {
                            Image(systemName: "sparkles").font(.title3.weight(.semibold))
                                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFF6A4D), Color(hex: 0xB7262D)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { addMeal = MealType.byTime() } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Theme.accent)
                    }
                }
            }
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

    private var summary: some View {
        let t = store.totals(on: date)
        let goal = store.calorieGoal
        let workouts = store.burned(on: date)
        let isToday = Calendar.current.isDateInToday(date)
        let dayFraction = isToday ? Date().timeIntervalSince(Date().startOfDay) / 86400 : 1
        let spent = (store.tdee * dayFraction + workouts).rounded()
        let balance = t.kcal - spent
        return Card(padding: 18) {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    ArcGauge(value: t.kcal, max: goal + workouts, label: "СЪЕДЕНО", sub: "из \(fmt(goal + workouts))", color: Theme.accent)
                    ArcGauge(value: spent, max: max(store.tdee + workouts, 1), label: "ПОТРАЧЕНО", sub: "оценка", color: Theme.text2)
                }
                .frame(height: 120)
                HStack(spacing: 8) {
                    pill(balance <= 0 ? "ДЕФИЦИТ" : "ПРОФИЦИТ", color: balance <= 0 ? Theme.good : Theme.fat)
                    pill("Баланс на \(isToday ? DF.string(Date(), "HH:mm") : "конец дня"): \(balance > 0 ? "+" : "−")\(fmt(abs(balance))) ккал", color: Theme.text2)
                }
                HStack(spacing: 14) {
                    MacroBar(title: "Белки", value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                    MacroBar(title: "Жиры", value: t.fat, goal: store.fatGoal, color: Theme.fat)
                    MacroBar(title: "Углеводы", value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("МИКРОНУТРИЕНТЫ").font(.system(size: 11, weight: .heavy)).kerning(1.2).foregroundStyle(Theme.text3)
                    microRow("Клетчатка", t.fiber, 30)
                    microRow("Сахар", t.sugar, 50)
                    microRow("Соль", t.salt, 5)
                }
                let left = goal + workouts - t.kcal
                Text(left >= 0 ? "Осталось \(fmt(left)) ккал и \(fmt(max(0, store.proteinGoal - t.protein))) г белка на сегодня."
                               : "Перебор на \(fmt(-left)) ккал.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(left >= 0 ? Theme.text : Theme.bad)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text).font(.caption.weight(.bold)).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(Theme.card2))
    }

    private func microRow(_ title: String, _ v: Double, _ limit: Double) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.caption).foregroundStyle(Theme.text2).frame(width: 74, alignment: .leading)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(0..<20, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Double(i) < v / limit * 20 ? (v > limit && title != "Клетчатка" ? Theme.bad : Theme.accent) : Theme.card2)
                            .frame(width: max(2, (geo.size.width - 38) / 20))
                    }
                }
            }
            .frame(height: 8)
            Text("\(fmt(v, 1)) / \(fmt(limit)) г").font(.caption2.monospacedDigit()).foregroundStyle(Theme.text3)
                .frame(width: 72, alignment: .trailing)
        }
    }

    private func row(_ title: String, _ value: String, color: Color = Theme.text) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(Theme.text2)
            Spacer()
            Text("\(value) ккал").font(.subheadline.weight(.bold)).foregroundStyle(color)
        }
    }

    @ViewBuilder
    private func mealSection(_ meal: MealType) -> some View {
        let items = store.entries(on: date, meal: meal)
        let kcal = items.reduce(0) { $0 + $1.kcal }
        Section {
            ForEach(items) { e in
                FoodRow(entry: e)
            }
            .onDelete { idx in
                for i in idx { store.deleteFood(items[i].id) }
            }
            Button {
                addMeal = meal
            } label: {
                Label("Добавить", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(meal.color)
            }
            let yesterday = store.entries(on: date.adding(days: -1), meal: meal)
            if items.isEmpty && !yesterday.isEmpty {
                Button {
                    haptic(.medium)
                    withAnimation { store.copyMeal(meal, from: date.adding(days: -1), to: date) }
                } label: {
                    Label("Повторить как вчера · \(fmt(yesterday.reduce(0) { $0 + $1.kcal })) ккал", systemImage: "arrow.uturn.backward.circle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text2)
                }
            }
        } header: {
            HStack(spacing: 8) {
                Image(systemName: meal.icon).foregroundStyle(meal.color)
                Text(meal.title).font(.headline).foregroundStyle(Theme.text).textCase(nil)
                Spacer()
                Text("\(fmt(kcal)) ккал").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text2).textCase(nil)
            }
        }
        .listRowBackground(Theme.card)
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
