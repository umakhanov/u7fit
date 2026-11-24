import SwiftUI

// MARK: - Traffic light (UK FSA thresholds per 100 g)

enum Level {
    case low, medium, high

    var color: Color {
        switch self {
        case .low: return Theme.good
        case .medium: return Theme.fat
        case .high: return Theme.bad
        }
    }

    var title: String {
        switch self {
        case .low: return "мало"
        case .medium: return "средне"
        case .high: return "много"
        }
    }

    static func of(_ v: Double?, low: Double, high: Double) -> Level? {
        guard let v else { return nil }
        if v <= low { return .low }
        if v > high { return .high }
        return .medium
    }
}

struct NutriScoreBadge: View {
    var grade: String
    private let letters = ["a", "b", "c", "d", "e"]
    private let colors: [Color] = [Color(hex: 0x038141), Color(hex: 0x85BB2F), Color(hex: 0xFECB02), Color(hex: 0xEE8100), Color(hex: 0xE63E11)]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NUTRI-SCORE").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.text2)
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { i in
                    let active = letters[i] == grade
                    Text(letters[i].uppercased())
                        .font(.system(size: active ? 17 : 12, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: active ? 30 : 20, height: active ? 34 : 24)
                        .background(RoundedRectangle(cornerRadius: active ? 8 : 5).fill(colors[i].opacity(active ? 1 : 0.55)))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.text : Color.clear, lineWidth: 2))
                }
            }
        }
    }
}

struct NovaBadge: View {
    var nova: Int
    private var info: (String, Color) {
        switch nova {
        case 1: return ("Необработанный", Theme.good)
        case 2: return ("Кулинарный ингредиент", Color(hex: 0x85BB2F))
        case 3: return ("Обработанный", Theme.fat)
        default: return ("Ультраобработанный", Theme.bad)
        }
    }
    var body: some View {
        HStack(spacing: 8) {
            Text("\(nova)")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 32, height: 34)
                .background(RoundedRectangle(cornerRadius: 8).fill(info.1))
            VStack(alignment: .leading, spacing: 1) {
                Text("NOVA").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.text2)
                Text(info.0).font(.caption.weight(.semibold)).lineLimit(2)
            }
        }
    }
}

struct ProductImage: View {
    var url: String?
    var size: CGFloat = 170
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white)
            if let s = url, !s.isEmpty, let u = URL(string: s) {
                AsyncImage(url: u, transaction: Transaction(animation: .easeOut)) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().scaledToFit().padding(12)
                    case .failure:
                        placeholder
                    default:
                        ProgressView().tint(Theme.accent)
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            Theme.accentGradient
            Image(systemName: "barcode.viewfinder").font(.system(size: size * 0.35, weight: .semibold)).foregroundStyle(Theme.onAccent)
        }
    }
}

// MARK: - Product

struct ProductView: View {
    @EnvironmentObject var store: Store
    var product: ScannedProduct
    @Binding var meal: MealType
    var date: Date
    var onDone: () -> Void

    enum PortionKind: String { case pack, serving, grams }

    @State private var kind: PortionKind = .pack
    @State private var packGrams: Double = 0
    @State private var customGrams: Double = 100
    @State private var count: Double = 1
    @State private var loaded = false
    @State private var editing = false

    private var unitGrams: Double {
        switch kind {
        case .pack: return packGrams
        case .serving: return product.serving ?? 0
        case .grams: return customGrams
        }
    }
    /// Total eaten weight = one unit × count.
    private var grams: Double { unitGrams * count }
    private var k: Double { grams / 100 }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                portionCard
                if let warn = warnings, !warn.isEmpty { warningsRow(warn) }
                nutritionTable
                if (product.nutriscore ?? "").isEmpty == false || (product.nova ?? 0) > 0 { scoresCard }
                mealCard
                sourceFooter
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .background(
            ZStack {
                Theme.bg
                Circle().fill(Theme.accent.opacity(0.3)).frame(width: 300).blur(radius: 120).offset(y: -330)
            }
            .ignoresSafeArea()
        )
        .safeAreaInset(edge: .bottom) {
            GradientButton(title: grams > 0 ? "Добавить · \(fmt(product.kcal.map { $0 * k } ?? 0)) ккал" : "Укажи вес упаковки",
                           icon: grams > 0 ? "plus" : "shippingbox") { add() }
                .opacity(grams > 0 ? 1 : 0.55)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .background(LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .center).ignoresSafeArea())
        }
        .keyboardDoneButton()
        .navigationTitle("Товар")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Изменить") { editing = true }
            }
        }
        .navigationDestination(isPresented: $editing) {
            ManualBarcodeView(code: product.code, partial: product, meal: $meal, date: date, onDone: onDone)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            packGrams = product.packGrams ?? 0
            if packGrams > 0 {
                kind = .pack
            } else if let sv = product.serving, sv > 0 {
                kind = .serving
            } else {
                kind = .pack
            }
        }
    }

    // MARK: Parts

    private var header: some View {
        VStack(spacing: 12) {
            ProductImage(url: product.image)
                .padding(.top, 8)
            VStack(spacing: 4) {
                Text(product.displayName)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                let sub = [product.brand, product.quantity].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                if !sub.isEmpty {
                    Text(sub).font(.subheadline).foregroundStyle(Theme.text2)
                }
                Label(product.code, systemImage: "barcode")
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.text3)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var portionCard: some View {
        Card(padding: 18) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Сколько съел").font(.headline)

                // 1. Unit
                HStack(spacing: 8) {
                    unitChip(.pack, title: "Упаковка", sub: packGrams > 0 ? "\(fmt(packGrams)) г" : "указать вес")
                    if let sv = product.serving, sv > 0 {
                        unitChip(.serving, title: "Порция", sub: "\(fmt(sv)) г")
                    }
                    unitChip(.grams, title: "Свой вес", sub: "в граммах")
                }

                if kind == .pack && (product.packGrams ?? 0) <= 0 {
                    HStack {
                        Image(systemName: "shippingbox.fill").foregroundStyle(Theme.kcal)
                        Text("Вес упаковки")
                        Spacer()
                        DecimalField(placeholder: "напр. 500", value: $packGrams)
                            .multilineTextAlignment(.trailing)
                            .font(.headline)
                            .frame(maxWidth: 120)
                        Text("г").foregroundStyle(Theme.text2)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
                    Text("Посмотри на упаковке (например «500 г»). Запомню для этого штрих-кода.")
                        .font(.caption).foregroundStyle(Theme.text3)
                }
                if kind == .grams {
                    HStack {
                        Image(systemName: "scalemass.fill").foregroundStyle(Theme.accent)
                        Text("Вес")
                        Spacer()
                        DecimalField(placeholder: "100", value: $customGrams)
                            .multilineTextAlignment(.trailing)
                            .font(.headline)
                            .frame(maxWidth: 120)
                        Text("г").foregroundStyle(Theme.text2)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
                }

                // 2. Count
                QuantityStepper(count: $count, unitName: kind == .grams ? "раз" : (kind == .pack ? "уп." : "порц."))

                // 3. Result
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(count == 1 ? "Итого" : "\(fmt(count, 1)) × \(fmt(unitGrams)) г")
                            .font(.caption).foregroundStyle(Theme.text2)
                        Text("\(fmt(grams)) г").font(.title3.weight(.heavy))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(fmt((product.kcal ?? 0) * k))
                            .font(.system(size: 38, weight: .bold))
                            .foregroundStyle(Theme.accentGradient)
                            .contentTransition(.numericText())
                            .animation(.spring(), value: grams)
                        Text("ккал").font(.caption).foregroundStyle(Theme.text2)
                    }
                }

                HStack(spacing: 10) {
                    macroRing("Белки", (product.protein ?? 0) * k, store.proteinGoal, Theme.protein)
                    macroRing("Жиры", (product.fat ?? 0) * k, store.fatGoal, Theme.fat)
                    macroRing("Углев.", (product.carbs ?? 0) * k, store.carbsGoal, Theme.carbs)
                    macroRing("Сахар", (product.sugar ?? 0) * k, 50, Theme.accent2)
                }

                let pct = store.calorieGoal > 0 ? (product.kcal ?? 0) * k / store.calorieGoal * 100 : 0
                Text("Это \(fmt(pct))% твоей дневной нормы калорий")
                    .font(.caption).foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func unitChip(_ value: PortionKind, title: String, sub: String) -> some View {
        let active = kind == value
        return Button {
            haptic()
            withAnimation(.spring(response: 0.3)) { kind = value }
        } label: {
            VStack(spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(sub).font(.caption2).opacity(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(active ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.card2))
            )
            .foregroundStyle(active ? Theme.onAccent : Theme.text2)
        }
        .buttonStyle(.plain)
    }

    private func macroRing(_ title: String, _ v: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RingView(progress: goal > 0 ? v / goal : 0, colors: [color.opacity(0.6), color], lineWidth: 6)
                Text(fmt(v, v < 10 ? 1 : 0)).font(.system(size: 13, weight: .bold))
            }
            .frame(width: 54, height: 54)
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }

    private var warnings: [(String, Level)]? {
        var out: [(String, Level)] = []
        if let l = Level.of(product.sugar, low: 5, high: 22.5), l != .medium { out.append(("Сахар: \(l.title)", l)) }
        if let l = Level.of(product.fat, low: 3, high: 17.5), l != .medium { out.append(("Жиры: \(l.title)", l)) }
        if let l = Level.of(product.satFat, low: 1.5, high: 5), l == .high { out.append(("Насыщ. жиры: много", l)) }
        if let l = Level.of(product.salt, low: 0.3, high: 1.5), l != .medium { out.append(("Соль: \(l.title)", l)) }
        if let p = product.protein, p >= 20 { out.append(("Много белка", .low)) }
        if let f = product.fiber, f >= 6 { out.append(("Много клетчатки", .low)) }
        return out
    }

    private func warningsRow(_ items: [(String, Level)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items.indices, id: \.self) { i in
                    HStack(spacing: 6) {
                        Circle().fill(items[i].1.color).frame(width: 8, height: 8)
                        Text(items[i].0).font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Capsule().fill(items[i].1.color.opacity(0.14)))
                }
            }
        }
    }

    private var nutritionTable: some View {
        Card {
            VStack(spacing: 0) {
                HStack {
                    Text("Пищевая ценность").font(.headline)
                    Spacer()
                    Text("100 г").font(.caption.weight(.bold)).foregroundStyle(Theme.text2).frame(width: 64, alignment: .trailing)
                    Text("\(fmt(grams)) г").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                        .lineLimit(1).minimumScaleFactor(0.7).frame(width: 70, alignment: .trailing)
                }
                .padding(.bottom, 10)
                row("Калории", product.kcal, "ккал", bold: true)
                row("Белки", product.protein, "г", dot: Theme.protein)
                row("Жиры", product.fat, "г", dot: Theme.fat, level: Level.of(product.fat, low: 3, high: 17.5))
                row("в т.ч. насыщенные", product.satFat, "г", sub: true, level: Level.of(product.satFat, low: 1.5, high: 5))
                row("Углеводы", product.carbs, "г", dot: Theme.carbs)
                row("в т.ч. сахар", product.sugar, "г", sub: true, level: Level.of(product.sugar, low: 5, high: 22.5))
                row("Клетчатка", product.fiber, "г")
                row("Соль", product.salt, "г", level: Level.of(product.salt, low: 0.3, high: 1.5), last: true)
            }
        }
    }

    private func row(_ title: String, _ v: Double?, _ unit: String, bold: Bool = false, sub: Bool = false,
                     dot: Color? = nil, level: Level? = nil, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
                Text(title)
                    .font(sub ? .footnote : (bold ? .subheadline.weight(.bold) : .subheadline))
                    .foregroundStyle(sub ? Theme.text2 : Theme.text)
                    .padding(.leading, sub ? 14 : 0)
                if let level {
                    Text(level.title).font(.system(size: 10, weight: .bold))
                        .foregroundStyle(level.color)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(level.color.opacity(0.15)))
                }
                Spacer()
                Text(v.map { fmt($0, 1) } ?? "—")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.text2)
                    .frame(width: 64, alignment: .trailing)
                Text(v.map { fmt($0 * k, unit == "ккал" ? 0 : 1) } ?? "—")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 70, alignment: .trailing)
            }
            .padding(.vertical, 9)
            if !last { Divider().overlay(Theme.stroke) }
        }
    }

    private var scoresCard: some View {
        Card {
            HStack(alignment: .center, spacing: 18) {
                if let g = product.nutriscore, !g.isEmpty { NutriScoreBadge(grade: g) }
                if let n = product.nova, n > 0 { NovaBadge(nova: n) }
                Spacer(minLength: 0)
            }
        }
    }

    private var mealCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Приём пищи").font(.headline)
                Picker("Приём пищи", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(DF.dayTitle(date)).font(.caption).foregroundStyle(Theme.text2)
            }
        }
    }

    private var sourceFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.good)
            Text("Источник: \(product.source ?? "база товаров"). Если данные отличаются от упаковки — нажми «Изменить».")
                .font(.caption).foregroundStyle(Theme.text3)
        }
        .padding(.horizontal, 4)
    }

    private func add() {
        guard grams > 0 else { return }
        store.addFood(product.asFoodItem, grams: grams, meal: meal, day: date)
        if kind == .pack && (product.packGrams ?? 0) <= 0 && packGrams > 0 {
            // Learn the pack weight for this barcode (locally and on the server).
            var learned = product
            learned.quantity = "\(fmtPlain(packGrams)) g"
            let st = store
            Task { await st.saveBarcodeProduct(learned) }
        } else {
            store.rememberScan(product)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onDone()
    }
}

// MARK: - Manual entry for an unknown / incomplete barcode

struct ManualBarcodeView: View {
    @EnvironmentObject var store: Store
    var code: String
    var partial: ScannedProduct?
    @Binding var meal: MealType
    var date: Date
    var onDone: () -> Void

    @State private var name = ""
    @State private var brand = ""
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var fat: Double = 0
    @State private var satFat: Double = 0
    @State private var carbs: Double = 0
    @State private var sugar: Double = 0
    @State private var fiber: Double = 0
    @State private var salt: Double = 0
    @State private var serving: Double = 0
    @State private var pack: Double = 0
    @State private var grams: Double = 100
    @State private var loaded = false
    @State private var saving = false
    @State private var showCamera = false
    @State private var reading = false
    @State private var readError: String? = nil
    @State private var readOK = false

    private var isEdit: Bool { partial?.complete == true }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && grams > 0 }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ProductImage(url: partial?.image, size: 70)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isEdit ? "Исправить данные" : (partial == nil ? "Товар не найден" : "Нет КБЖУ в базе"))
                            .font(.headline)
                        Text(isEdit
                             ? "Твои данные сохранятся и будут подставляться по этому штрих-коду."
                             : "Перепиши значения с упаковки один раз — дальше этот штрих-код будет находиться сразу.")
                            .font(.caption).foregroundStyle(Theme.text2)
                        Label(code, systemImage: "barcode").font(.caption2.monospaced()).foregroundStyle(Theme.text3)
                    }
                }
                .listRowBackground(Color.clear)
            }

            Section {
                Button {
                    haptic(.medium)
                    readError = nil
                    showCamera = true
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accent).frame(width: 46, height: 46)
                            if reading { ProgressView().tint(Theme.onAccent) }
                            else { Image(systemName: "text.viewfinder").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.onAccent) }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(reading ? "Читаю этикетку…" : (readOK ? "Сфоткать заново" : "Сфоткать этикетку"))
                                .font(.headline).foregroundStyle(Theme.text)
                            Text(readOK ? "Данные заполнены — проверь цифры ниже" : "ИИ сам перепишет название и КБЖУ с упаковки")
                                .font(.caption).foregroundStyle(readOK ? Theme.good : Theme.text2)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
                .disabled(reading)
                if let readError {
                    Text(readError).font(.caption).foregroundStyle(Theme.bad)
                }
            } footer: {
                Text("Сфоткай таблицу «Пищевая ценность» поближе, чтобы цифры были чёткими.")
            }
            .listRowBackground(Theme.card)

            Section(header: FormHeader("Товар")) {
                TextField("Название", text: $name).font(.body.weight(.semibold))
                TextField("Бренд (необязательно)", text: $brand)
                FieldRow(title: "Вес упаковки", value: $pack, unit: "г")
                FieldRow(title: "Порция (если указана)", value: $serving, unit: "г")
            }
            .listRowBackground(Theme.card)

            Section {
                FieldRow(title: "Калории", value: $kcal, unit: "ккал")
                FieldRow(title: "Белки", value: $protein, unit: "г")
                FieldRow(title: "Жиры", value: $fat, unit: "г")
                FieldRow(title: "   насыщенные", value: $satFat, unit: "г")
                FieldRow(title: "Углеводы", value: $carbs, unit: "г")
                FieldRow(title: "   сахар", value: $sugar, unit: "г")
                FieldRow(title: "Клетчатка", value: $fiber, unit: "г")
                FieldRow(title: "Соль", value: $salt, unit: "г")
                if kcal == 0 && (protein + fat + carbs) > 0 {
                    Button("Посчитать калории из БЖУ") { kcal = (protein * 4 + fat * 9 + carbs * 4).rounded() }
                        .font(.subheadline)
                }
            } header: {
                FormHeader("На 100 г (как на упаковке)")
            } footer: {
                Text("На упаковке обычно есть таблица «Пищевая ценность на 100 г». Сахар, клетчатку и соль можно не заполнять.")
            }
            .listRowBackground(Theme.card)

            Section(header: FormHeader("Сколько съел")) {
                FieldRow(title: "Вес", value: $grams, unit: "г")
                if pack > 0 {
                    HStack(spacing: 8) {
                        ForEach([0.5, 1.0, 2.0, 3.0], id: \.self) { n in
                            Button(n == 0.5 ? "½ уп." : "\(Int(n)) уп.") { haptic(); grams = pack * n }
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 32)
                                .background(Capsule().fill(abs(grams - pack * n) < 0.01 ? Theme.accent : Theme.card2))
                                .foregroundStyle(abs(grams - pack * n) < 0.01 ? Theme.onAccent : Theme.text)
                                .buttonStyle(.plain)
                        }
                    }
                }
                Picker("Приём пищи", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
                HStack {
                    Text("Итого").foregroundStyle(Theme.text2)
                    Spacer()
                    Text("\(fmt(kcal * grams / 100)) ккал").font(.headline).foregroundStyle(Theme.kcal)
                }
            }
            .listRowBackground(Theme.card)

            Section {
                GradientButton(title: saving ? "Сохраняю…" : "Сохранить и добавить", icon: "checkmark") { save() }
                    .disabled(!canSave || saving)
                    .opacity(canSave ? 1 : 0.5)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
        .darkForm()
        .keyboardDoneButton()
        .navigationTitle(isEdit ? "Изменить товар" : "Новый товар")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear(perform: load)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in
                if let img { readLabel(img) }
            }
            .ignoresSafeArea()
        }
    }

    private func readLabel(_ img: UIImage) {
        guard let jpeg = AIFoodView.compress(img) else { return }
        reading = true
        Task {
            do {
                let r = try await store.readLabel(imageJPEG: jpeg)
                await MainActor.run {
                    if !r.name.isEmpty && (name.isEmpty || name.hasPrefix("Товар ")) { name = r.name }
                    if !r.brand.isEmpty && brand.isEmpty { brand = r.brand }
                    if r.kcal > 0 { kcal = r.kcal }
                    if r.protein > 0 || r.kcal > 0 { protein = r.protein; fat = r.fat; carbs = r.carbs }
                    if r.satFat > 0 { satFat = r.satFat }
                    if r.sugar > 0 { sugar = r.sugar }
                    if r.fiber > 0 { fiber = r.fiber }
                    if r.salt > 0 { salt = r.salt }
                    if r.pack > 0 { pack = r.pack; grams = r.pack }
                    if r.serving > 0 { serving = r.serving; if r.pack == 0 { grams = r.serving } }
                    readOK = true
                    reading = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            } catch {
                await MainActor.run {
                    readError = error.localizedDescription
                    reading = false
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let p = partial else { return }
        name = p.name ?? ""
        brand = p.brand ?? ""
        kcal = p.kcal ?? 0
        protein = p.protein ?? 0
        fat = p.fat ?? 0
        satFat = p.satFat ?? 0
        carbs = p.carbs ?? 0
        sugar = p.sugar ?? 0
        fiber = p.fiber ?? 0
        salt = p.salt ?? 0
        serving = p.serving ?? 0
        pack = p.packGrams ?? 0
        if pack > 0 { grams = pack } else if serving > 0 { grams = serving }
    }

    private func save() {
        guard canSave, !saving else { return }
        saving = true
        var p = partial ?? ScannedProduct(code: code)
        p.name = name.trimmingCharacters(in: .whitespaces)
        p.brand = brand.trimmingCharacters(in: .whitespaces)
        p.kcal = kcal
        p.protein = protein
        p.fat = fat
        p.satFat = satFat > 0 ? satFat : nil
        p.carbs = carbs
        p.sugar = sugar > 0 ? sugar : nil
        p.fiber = fiber > 0 ? fiber : nil
        p.salt = salt > 0 ? salt : nil
        p.serving = serving > 0 ? serving : nil
        if pack > 0 { p.quantity = "\(fmtPlain(pack)) g" }
        p.source = "Моя база"
        p.complete = true
        let product = p
        store.addFood(product.asFoodItem, grams: grams, meal: meal, day: date)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let st = store
        Task { await st.saveBarcodeProduct(product) }
        onDone()
    }
}
