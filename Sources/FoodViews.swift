import SwiftUI

struct FoodView: View {
    @EnvironmentObject var store: Store
    @State private var date = Date()
    @State private var addMeal: MealType? = nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DateNavigator(date: $date)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    summary
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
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
        }
    }

    private var summary: some View {
        let t = store.totals(on: date)
        let burned = store.burned(on: date)
        let goal = store.calorieGoal
        return Card {
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    ZStack {
                        RingView(progress: t.kcal / max(goal + burned, 1), colors: [Theme.kcal, Theme.accent2], lineWidth: 11)
                        VStack(spacing: 0) {
                            Text(fmt(t.kcal)).font(.system(size: 22, weight: .heavy, design: .rounded))
                            Text("ккал").font(.caption2).foregroundStyle(Theme.text2)
                        }
                    }
                    .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 6) {
                        row("Цель", fmt(goal))
                        row("Тренировки", "+\(fmt(burned))")
                        let left = goal + burned - t.kcal
                        row(left >= 0 ? "Осталось" : "Перебор", fmt(abs(left)), color: left >= 0 ? Theme.good : Theme.bad)
                    }
                }
                HStack(spacing: 14) {
                    MacroBar(title: "Белки", value: t.protein, goal: store.proteinGoal, color: Theme.protein)
                    MacroBar(title: "Жиры", value: t.fat, goal: store.fatGoal, color: Theme.fat)
                    MacroBar(title: "Углеводы", value: t.carbs, goal: store.carbsGoal, color: Theme.carbs)
                }
            }
        }
    }

    private func row(_ title: String, _ value: String, color: Color = .white) -> some View {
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
        } header: {
            HStack(spacing: 8) {
                Image(systemName: meal.icon).foregroundStyle(meal.color)
                Text(meal.title).font(.headline).foregroundStyle(.white).textCase(nil)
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
                Text(entry.name).font(.subheadline.weight(.semibold)).lineLimit(1)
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

    private var library: [FoodItem] { filter(store.db.library) }
    private var presets: [FoodItem] { filter(Presets.foods) }
    private var recent: [FoodItem] { query.isEmpty ? store.recentFoods : [] }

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
    @State private var loaded = false

    var body: some View {
        let k = grams / 100
        Form {
            Section {
                VStack(spacing: 6) {
                    Text(item.name).font(.title2.bold()).multilineTextAlignment(.center)
                    Text("\(fmt(item.kcal * k)) ккал")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.accentGradient)
                        .contentTransition(.numericText())
                        .animation(.spring(), value: grams)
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
                FieldRow(title: "Вес порции", value: $grams, unit: "г")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach([50.0, 100, 150, 200, 250, 300, 400], id: \.self) { g in
                            Button("\(Int(g)) г") { haptic(); grams = g }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Capsule().fill(grams == g ? Theme.accent : Theme.card2))
                                .foregroundStyle(.white)
                                .buttonStyle(.plain)
                        }
                    }
                }
                Picker("Приём пищи", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
            }
            .listRowBackground(Theme.card)

            Section {
                GradientButton(title: "Добавить в дневник", icon: "checkmark") {
                    guard grams > 0 else { return }
                    store.addFood(item, grams: grams, meal: meal, day: date)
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
                            carbs: carbs * to100, defaultGrams: grams)
        if saveToLibrary { store.saveToLibrary(item) }
        store.addFood(item, grams: grams, meal: meal, day: date)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onDone()
    }
}
