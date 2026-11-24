import SwiftUI

// MARK: - Copy food to any day / meal

struct CopyRequest: Identifiable {
    let id = UUID()
    var entries: [FoodEntry]
    var meal: MealType
    var title: String
}

struct CopyFoodSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var request: CopyRequest
    @State private var day = Date()
    @State private var meal: MealType = .breakfast
    @State private var times: Double = 1
    @State private var loaded = false

    private var kcal: Double { request.entries.reduce(0) { $0 + $1.kcal } * times }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(request.title).font(F.title).foregroundStyle(Theme.text)
                        Text("Блюдо останется там, где было, и появится ещё и в выбранном дне.")
                            .font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(request.entries.enumerated()), id: \.element.id) { i, e in
                            if i > 0 { RowDivider() }
                            FoodRow(entry: e)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                    .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))

                    VStack(alignment: .leading, spacing: S.s) {
                        Text("В какой день").font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                        HStack(spacing: 8) {
                            dayChip("Вчера", Date().adding(days: -1))
                            dayChip("Сегодня", Date())
                            dayChip("Завтра", Date().adding(days: 1))
                        }
                        DatePicker("Другая дата", selection: $day, displayedComponents: .date)
                            .font(F.body)
                            .tint(Theme.accent)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
                    }

                    VStack(alignment: .leading, spacing: S.s) {
                        Text("В какой приём пищи").font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                        MealChips(meal: $meal)
                    }

                    if request.entries.count == 1 {
                        VStack(alignment: .leading, spacing: S.s) {
                            Text("Сколько порций").font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                            HStack(spacing: 8) {
                                ForEach([0.5, 1.0, 1.5, 2.0], id: \.self) { n in
                                    Button {
                                        haptic(); times = n
                                    } label: {
                                        Text(n == 0.5 ? "½" : (n == 1.5 ? "1½" : "\(Int(n))"))
                                            .font(F.headline)
                                            .frame(maxWidth: .infinity, minHeight: 40)
                                            .background(Capsule().fill(times == n ? Theme.accent : Theme.card))
                                            .foregroundStyle(times == n ? Theme.onAccent : Theme.text)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    PrimaryButton(title: "Добавить · \(fmt(kcal)) ккал") {
                        store.copyEntries(request.entries, to: day, meal: meal, factor: times)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                }
                .padding(.horizontal, S.page).padding(.top, S.s).padding(.bottom, S.xl)
            }
            .background(AppBackground())
            .navigationTitle("Добавить ещё раз")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                meal = request.meal
                let src = request.entries.first?.date ?? Date()
                day = Calendar.current.isDateInToday(src) ? Date() : Date()
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func dayChip(_ title: String, _ d: Date) -> some View {
        let on = Calendar.current.isDate(day, inSameDayAs: d)
        return Button {
            haptic(); day = d
        } label: {
            Text(title).font(F.sub.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Capsule().fill(on ? Theme.accent : Theme.card))
                .foregroundStyle(on ? Theme.onAccent : Theme.text)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Build your own dish from ingredients

struct RecipeBuilderView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var date: Date
    @State var meal: MealType
    var onDone: () -> Void = {}

    struct Ing: Identifiable { let id = UUID(); var item: FoodItem; var grams: Double }

    @State private var name = ""
    @State private var ings: [Ing] = []
    @State private var cooked: Double = 0
    @State private var portion: Double = 0
    @State private var addNow = true
    @State private var showPicker = false

    private var raw: Double { ings.reduce(0) { $0 + $1.grams } }
    private var finalWeight: Double { cooked > 0 ? cooked : raw }
    private func sum(_ f: (FoodItem) -> Double) -> Double { ings.reduce(0) { $0 + f($1.item) * $1.grams / 100 } }
    private var totalKcal: Double { sum { $0.kcal } }
    private func per100(_ v: Double) -> Double { finalWeight > 0 ? v / finalWeight * 100 : 0 }
    private var portionGrams: Double { portion > 0 ? portion : finalWeight }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !ings.isEmpty && finalWeight > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название, например «Мой плов»", text: $name).font(F.body.weight(.semibold))
                } footer: {
                    Text("Собери блюдо из продуктов — КБЖУ посчитается само. Потом оно будет в «Мои блюда», и его можно добавлять в любой день в одно касание.")
                }
                .listRowBackground(Theme.card)

                Section(header: FormHeader("Состав")) {
                    ForEach($ings) { $ing in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ing.item.name).font(F.body.weight(.medium)).lineLimit(1)
                                Text("\(fmt(ing.item.kcal * ing.grams / 100)) ккал").font(F.caption).foregroundStyle(Theme.text3)
                            }
                            Spacer()
                            DecimalField(value: $ing.grams).multilineTextAlignment(.trailing).frame(maxWidth: 80).font(F.headline)
                            Text("г").font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                    .onDelete { ings.remove(atOffsets: $0) }
                    Button {
                        haptic(); showPicker = true
                    } label: {
                        Label("Добавить продукт", systemImage: "plus.circle.fill").font(F.body.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    FieldRow(title: "Вес готового блюда", value: $cooked, unit: "г")
                    FieldRow(title: "Моя порция", value: $portion, unit: "г")
                } footer: {
                    Text("Если варил или жарил — взвесь готовое блюдо (без кастрюли), вес меняется. Не знаешь — оставь пустым, возьму сумму продуктов: \(fmt(raw)) г. Порция — сколько обычно ешь; пусто = всё блюдо.")
                }
                .listRowBackground(Theme.card)

                if !ings.isEmpty {
                    Section(header: FormHeader("Получилось")) {
                        HStack { Text("На 100 г"); Spacer(); Text("\(fmt(per100(totalKcal))) ккал").font(F.headline).foregroundStyle(Theme.kcal) }
                        HStack {
                            Text("Б \(fmt(per100(sum { $0.protein }), 1)) · Ж \(fmt(per100(sum { $0.fat }), 1)) · У \(fmt(per100(sum { $0.carbs }), 1))")
                                .font(F.sub).foregroundStyle(Theme.text2)
                        }
                        HStack { Text("Порция \(fmt(portionGrams)) г"); Spacer(); Text("\(fmt(per100(totalKcal) * portionGrams / 100)) ккал").font(F.headline) }
                    }
                    .listRowBackground(Theme.card)
                }

                Section {
                    Toggle("Сразу добавить порцию в дневник", isOn: $addNow).tint(Theme.accent)
                    if addNow {
                        Picker("Приём пищи", selection: $meal) { ForEach(MealType.allCases) { Text($0.title).tag($0) } }
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    GradientButton(title: "Сохранить блюдо", icon: "checkmark") { save() }
                        .disabled(!canSave).opacity(canSave ? 1 : 0.5)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle("Своё блюдо")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .sheet(isPresented: $showPicker) {
                IngredientPicker { item in
                    ings.append(Ing(item: item, grams: item.defaultGrams > 0 ? item.defaultGrams : 100))
                }
                .environmentObject(store)
            }
        }
    }

    private func save() {
        guard canSave else { return }
        let item = FoodItem(name: name.trimmingCharacters(in: .whitespaces),
                            kcal: per100(totalKcal).rounded(),
                            protein: (per100(sum { $0.protein }) * 10).rounded() / 10,
                            fat: (per100(sum { $0.fat }) * 10).rounded() / 10,
                            carbs: (per100(sum { $0.carbs }) * 10).rounded() / 10,
                            defaultGrams: portionGrams.rounded(),
                            sugar: per100(sum { $0.sugar ?? 0 }),
                            fiber: per100(sum { $0.fiber ?? 0 }),
                            salt: per100(sum { $0.salt ?? 0 }),
                            brand: "Моё блюдо")
        store.saveToLibrary(item)
        if addNow { store.addFood(item, grams: portionGrams, meal: meal, day: date) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
        onDone()
    }
}

struct IngredientPicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var onPick: (FoodItem) -> Void
    @State private var q = ""
    @State private var manual = false
    @State private var mName = ""
    @State private var mKcal: Double = 0
    @State private var mP: Double = 0
    @State private var mF: Double = 0
    @State private var mC: Double = 0

    private var all: [FoodItem] {
        var seen = Set<String>(); var out: [FoodItem] = []
        let scans = (store.db.scans ?? []).filter { $0.complete == true }.map { $0.asFoodItem }
        for i in store.db.library + store.recentFoods + scans + Presets.foods where !seen.contains(i.name.lowercased()) {
            seen.insert(i.name.lowercased()); out.append(i)
        }
        let s = q.trimmingCharacters(in: .whitespaces).lowercased()
        return s.isEmpty ? out : out.filter { $0.name.lowercased().contains(s) }
    }

    var body: some View {
        NavigationStack {
            List {
                if manual {
                    Section(header: FormHeader("Свой продукт (на 100 г)")) {
                        TextField("Название", text: $mName)
                        FieldRow(title: "Калории", value: $mKcal, unit: "ккал")
                        FieldRow(title: "Белки", value: $mP, unit: "г")
                        FieldRow(title: "Жиры", value: $mF, unit: "г")
                        FieldRow(title: "Углеводы", value: $mC, unit: "г")
                        Button("Добавить в блюдо") {
                            let k = mKcal > 0 ? mKcal : (mP * 4 + mF * 9 + mC * 4)
                            onPick(FoodItem(name: mName, kcal: k, protein: mP, fat: mF, carbs: mC))
                            dismiss()
                        }
                        .disabled(mName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .listRowBackground(Theme.card)
                } else {
                    Section {
                        Button { manual = true; mName = q } label: {
                            Label("Нет в списке — вписать своё КБЖУ", systemImage: "square.and.pencil").foregroundStyle(Theme.accent)
                        }
                    }
                    .listRowBackground(Theme.card)
                    Section {
                        ForEach(all.prefix(80)) { i in
                            Button {
                                haptic(); onPick(i); dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(i.name).foregroundStyle(Theme.text).lineLimit(1)
                                        Text("Б \(fmt(i.protein, 1)) · Ж \(fmt(i.fat, 1)) · У \(fmt(i.carbs, 1)) на 100 г").font(F.caption).foregroundStyle(Theme.text3)
                                    }
                                    Spacer()
                                    Text(fmt(i.kcal)).font(F.number(15)).foregroundStyle(Theme.text2)
                                }
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .darkForm()
            .searchable(text: $q, prompt: "Найти продукт")
            .navigationTitle("Продукт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
    }
}
