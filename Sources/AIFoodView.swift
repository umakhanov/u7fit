import SwiftUI
import PhotosUI
import UIKit

struct AIFoodView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var date: Date
    @State var meal: MealType
    var startWithCamera = false
    var onDone: () -> Void

    enum Phase: Equatable { case input, loading, result, error(String) }

    @State private var text = ""
    @State private var image: UIImage? = nil
    @State private var phase: Phase = .input
    @State private var items: [AIItem] = []
    @State private var note = ""
    @State private var showCamera = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var spin = false
    @State private var didAutoOpen = false
    @State private var editing: UUID? = nil
    @FocusState private var focused: Bool
    @State private var refine = ""
    @FocusState private var refineFocused: Bool

    private let photoHints = [L("Съел половину"), L("Порция примерно 300 г"), L("Без масла и соуса"), L("Домашнее блюдо"), L("Большая тарелка")]

    private let examples = [L("2 яйца, тост и кофе с молоком"), L("Тарелка борща и 2 куска хлеба"), L("150 г гречки и куриная грудка"), L("Шаурма и кола 0,5 л")]

    var body: some View {
        NavigationStack {
            ZStack {
                background
                switch phase {
                case .input: inputView
                case .loading: loadingView
                case .result: resultView
                case .error(let msg): errorView(msg)
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if phase == .result {
                        Button(L("Заново")) { withAnimation { phase = .input } }
                    }
                }
            }
            .keyboardDoneButton()
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in
                    if let img { withAnimation { image = img } }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItem) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await MainActor.run { withAnimation { image = img } }
                    }
                    await MainActor.run { pickerItem = nil }
                }
            }
            .onAppear {
                if startWithCamera && !didAutoOpen && UIImagePickerController.isSourceTypeAvailable(.camera) {
                    didAutoOpen = true
                    showCamera = true
                }
            }
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private var background: some View {
        Theme.bg.ignoresSafeArea()
    }

    // MARK: Input

    private var inputView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: S.l) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Что ты съел?")).font(F.display).foregroundStyle(Theme.text)
                    Text(L("Два способа — выбери любой. Можно и фото, и текст вместе."))
                        .font(F.body).foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, S.s)

                step(1, L("Сфотографируй тарелку"), L("Сверху, чтобы была видна вся еда. Можно взять фото из галереи."))
                photoBlock

                if image != nil {
                    step(2, L("Добавь уточнение (по желанию)"), L("Что это за блюдо, из чего, сколько съел — ИИ учтёт это вместе с фото. Можно ничего не писать."))
                } else {
                    step(2, L("Или напиши, что съел"), L("Что + сколько: штуки, граммы, тарелки, ложки, стаканы. Можно всё через запятую."))
                }
                VStack(alignment: .leading, spacing: S.s) {
                    TextField(image != nil ? L("Например: это плов с бараниной, съел половину") : L("Например: 2 яйца, 150 г гречки, кофе с молоком"), text: $text, axis: .vertical)
                        .lineLimit(2...6)
                        .focused($focused)
                        .font(F.body)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(focused ? Theme.accent : Theme.stroke))
                    Text(image != nil ? L("Быстрые уточнения — нажми, чтобы добавить:") : L("Нажми на пример, чтобы подставить:")).font(F.caption).foregroundStyle(Theme.text3)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(image != nil ? photoHints : examples, id: \.self) { ex in
                                Button {
                                    haptic()
                                    if image != nil {
                                        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                        text = t.isEmpty ? ex : (t.lowercased().contains(ex.lowercased()) ? t : t + ", " + ex.lowercased())
                                    } else {
                                        text = ex
                                    }
                                } label: {
                                    Text(ex).font(F.caption)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(Capsule().fill(Theme.card2))
                                        .foregroundStyle(Theme.text2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: S.s) {
                    Text(L("Куда записать")).font(F.sub).foregroundStyle(Theme.text2)
                    MealChips(meal: $meal)
                }

                PrimaryButton(title: image != nil ? (text.trimmingCharacters(in: .whitespaces).isEmpty ? L("Распознать по фото") : L("Распознать фото с уточнением")) : L("Распознать"), enabled: canAnalyze) { analyze() }

                Text(L("Не знаешь вес? Пиши как есть: «тарелка», «горсть», «половина пиццы» — я прикину порцию, а потом её можно поправить."))
                    .font(F.caption).foregroundStyle(Theme.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, S.page).padding(.bottom, S.l)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func step(_ n: Int, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(F.number(14)).foregroundStyle(Theme.onAccent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(F.headline).foregroundStyle(Theme.text)
                Text(sub).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var canAnalyze: Bool { image != nil || !text.trimmingCharacters(in: .whitespaces).isEmpty }

    @ViewBuilder
    private var photoBlock: some View {
        if let image {
            ZStack(alignment: .topTrailing) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 230)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.stroke))
                Button {
                    withAnimation { self.image = nil }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(.ultraThinMaterial))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(.plain)
                .padding(10)
            }
        } else {
            HStack(spacing: 12) {
                Button {
                    haptic(.medium)
                    focused = false
                    showCamera = true
                } label: {
                    photoTile(icon: "camera.fill", title: L("Сфотографировать"), color: Theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    photoTile(icon: "photo.on.rectangle.angled", title: L("Из галереи"), color: Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func photoTile(icon: String, title: String, color: Color) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26, weight: .semibold)).foregroundStyle(color)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, minHeight: 112)
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            .foregroundStyle(color.opacity(0.5)))
    }

    // MARK: Loading

    private var loadingView: some View {
        VStack(spacing: 0) {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.bottom, 4)
            }
            FoodLoadingView(title: L("Анализирую еду…"),
                            subtitle: image != nil ? (text.trimmingCharacters(in: .whitespaces).isEmpty ? L("Смотрю, что на фото, и прикидываю порции") : L("Смотрю на фото и учитываю твоё уточнение")) : L("Разбираю, что ты съел, и считаю КБЖУ"))
        }
    }

    // MARK: Result

    private var resultView: some View {
        let chosen = items.filter { $0.included }
        let food = chosen.filter { !$0.isWater }
        let kcal = food.reduce(0) { $0 + $1.totalKcal }
        let goal = max(store.calorieGoal, 1)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 14) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        Image(systemName: "text.bubble.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 64, height: 64)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.accent.opacity(0.14)))
                    }
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(items.isEmpty ? L("Не нашёл еды") : L("Вот что я нашёл"))
                        .font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.text)
                    Text(items.isEmpty
                         ? (note.isEmpty ? L("Попробуй другое фото или опиши словами.") : note)
                         : L("Сними галочку с лишнего. Нажми на блюдо, чтобы поправить вес или состав."))
                        .font(.subheadline).foregroundStyle(Theme.text2)
                }

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        AIResultRow(item: $items[idx], goal: goal) { editing = item.id }
                        if idx < items.count - 1 {
                            Rectangle().fill(Theme.stroke).frame(height: 0.5).padding(.leading, 56)
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.ink.opacity(Theme.isDark ? 0.07 : 0.05)))

                if !note.isEmpty && !items.isEmpty {
                    Text(note).font(.footnote).foregroundStyle(Theme.text3)
                }

                refineCard

                if !food.isEmpty {
                    HStack {
                        Text(L("Итого")).font(.subheadline).foregroundStyle(Theme.text2)
                        Spacer()
                        Text(LF("{0} ккал · {1}% нормы", "\(fmt(kcal))", "\(Int((kcal / goal * 100).rounded()))"))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                    .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(MealType.allCases) { m in
                            Button { meal = m } label: { Label(m.title, systemImage: meal == m ? "checkmark" : "") }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(meal.title).font(.subheadline.weight(.semibold))
                            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 16)
                        .frame(height: 56)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().stroke(Theme.ink.opacity(0.08)))
                    }
                    Button { save() } label: {
                        Text(chosen.isEmpty ? L("Ничего не выбрано") : LF("Добавить · {0}", "\(chosen.count)"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Capsule().fill(Theme.accent))
                            .foregroundStyle(Theme.onAccent)
                    }
                    .buttonStyle(.plain)
                    .disabled(chosen.isEmpty)
                    .opacity(chosen.isEmpty ? 0.5 : 1)
                }
                Button { analyze() } label: {
                    Text(L("Повторить попытку")).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 4)
            .background(Theme.bg.opacity(0.96).ignoresSafeArea())
        }
        .sheet(item: Binding(get: { editing.flatMap { id in items.firstIndex { $0.id == id } }.map { EditIndex(id: $0) } },
                             set: { if $0 == nil { editing = nil } })) { e in
            AIItemDetailSheet(item: items[e.id]) { updated in
                if let updated { items[e.id] = updated } else { items.remove(at: e.id) }
                editing = nil
            }
        }
    }

    private struct EditIndex: Identifiable { let id: Int }

    private var refineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "text.bubble").foregroundStyle(Theme.accent)
                Text(items.isEmpty ? L("Подскажи, что это") : L("Что-то не так? Уточни")).font(.headline).foregroundStyle(Theme.text)
            }
            Text(items.isEmpty ? L("Напиши, что за еда — пересчитаю вместе с фото.") : L("Например: «это не рис, а булгур», «курицы было 200 г», «соуса не было». Пересчитаю всё заново."))
                .font(.caption).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 8) {
                TextField(L("Уточнение…"), text: $refine, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($refineFocused)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2))
                Button {
                    haptic(.medium)
                    applyRefine()
                } label: {
                    Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.accent))
                        .foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.plain)
                .disabled(refine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(refine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
    }

    private func applyRefine() {
        let r = refine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !r.isEmpty else { return }
        let base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prev = items.map { "\($0.name) (\($0.portion))" }.joined(separator: ", ")
        var q = base.isEmpty ? "" : base + "\n"
        if !prev.isEmpty { q += LF("Прошлый вариант распознавания: {0}.\n", "\(prev)") }
        q += LF("Исправление от пользователя (главное): {0}", "\(r)")
        text = base.isEmpty ? r : base + ". " + r
        refine = ""
        refineFocused = false
        analyze(query: q)
    }

    private func macroText(_ l: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(c).frame(width: 6, height: 6)
            Text("\(l) \(fmt(v))").font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
        }
    }

    private func errorView(_ msg: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.bubble.fill").font(.system(size: 44)).foregroundStyle(Theme.fat)
            Text(msg).font(.headline).multilineTextAlignment(.center)
            Button(L("Попробовать снова")) { analyze() }
                .font(.headline)
                .padding(.horizontal, 24).padding(.vertical, 12)
                .background(Capsule().fill(Theme.accentGradient))
                .foregroundStyle(Theme.onAccent)
            Button(L("Изменить запрос")) { withAnimation { phase = .input } }
                .foregroundStyle(Theme.text2)
        }
        .padding(30)
    }

    // MARK: Actions

    private func analyze(query custom: String? = nil) {
        guard canAnalyze else { return }
        focused = false
        let jpeg = image.flatMap { Self.compress($0) }
        let query = custom ?? text
        withAnimation { phase = .loading }
        Task {
            do {
                let result: AIResult
                do {
                    result = try await store.recognizeFood(text: query, imageJPEG: jpeg)
                } catch {
                    // one quiet retry: the AI is often busy for a few seconds
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    result = try await store.recognizeFood(text: query, imageJPEG: jpeg)
                }
                await MainActor.run {
                    items = result.items
                    note = result.note
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    withAnimation(.spring()) { phase = .result }
                }
            } catch {
                await MainActor.run {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    withAnimation { phase = .error(error.localizedDescription) }
                }
            }
        }
    }

    private func save() {
        for item in items where item.included {
            if item.isWater && item.kcal < 1 {
                let ml = item.grams > 0 ? item.grams * item.factor : 250 * item.factor
                store.addWater(ml, day: date)
            } else {
                let grams = (item.grams > 0 ? item.grams : 100) * item.factor
                store.addFood(item.asFoodItem, grams: grams, meal: meal, day: date)
            }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        // Photo + what was eaten goes to the journal feed (FatSecret-style).
        if let image, let jpeg = Self.compress(image) {
            let food = items.filter { $0.included && !($0.isWater && $0.kcal < 1) }
            let caption = food.map { $0.name }.joined(separator: ", ")
            let total = food.reduce(0) { $0 + $1.totalKcal }
            let m = meal
            let st = store
            Task {
                if let url = try? await st.uploadPhoto(jpeg) {
                    await MainActor.run {
                        st.addPost(JournalPost(date: Date(), photoURL: url, text: caption, kcal: total, meal: m))
                    }
                }
            }
        }
        onDone()
    }

    static func compress(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 1024
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.7)
    }
}

struct AIItemCard: View {
    @Binding var item: AIItem
    private let factors: [Double] = [0.5, 1, 1.5, 2, 3]

    private var confidence: (String, Color) {
        switch item.confidence {
        case "high": return (L("точно"), Theme.good)
        case "low": return (L("примерно"), Theme.fat)
        default: return (L("вероятно"), Theme.water)
        }
    }

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    Button {
                        haptic()
                        withAnimation(.spring(response: 0.3)) { item.included.toggle() }
                    } label: {
                        Image(systemName: item.included ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(item.included ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.text3))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            if item.isWater && item.kcal < 1 {
                                Image(systemName: "drop.fill").foregroundStyle(Theme.water).font(.caption)
                            }
                            TextField(L("Название"), text: $item.name)
                                .font(.headline)
                        }
                        HStack(spacing: 6) {
                            Text(portionText).font(.caption).foregroundStyle(Theme.text2)
                            Text(confidence.0).font(.system(size: 10, weight: .bold))
                                .foregroundStyle(confidence.1)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule().fill(confidence.1.opacity(0.15)))
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(fmt(item.totalKcal)).font(.system(size: 22, weight: .bold))
                            .contentTransition(.numericText())
                        Text(L("ккал")).font(.caption2).foregroundStyle(Theme.text2)
                    }
                }

                if !(item.isWater && item.kcal < 1) {
                    HStack(spacing: 8) {
                        pill(L("Белки"), item.protein * item.factor, Theme.protein)
                        pill(L("Жиры"), item.fat * item.factor, Theme.fat)
                        pill(L("Углев."), item.carbs * item.factor, Theme.carbs)
                        if item.sugar > 0 { pill(L("Сахар"), item.sugar * item.factor, Theme.accent2) }
                    }
                }

                HStack(spacing: 6) {
                    ForEach(factors, id: \.self) { f in
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.3)) { item.factor = f }
                        } label: {
                            Text("×" + fmt(f, 1))
                                .font(.caption.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 30)
                                .background(Capsule().fill(item.factor == f ? Theme.accent : Theme.card2))
                                .foregroundStyle(item.factor == f ? Theme.onAccent : Theme.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .opacity(item.included ? 1 : 0.45)
        }
    }

    private var portionText: String {
        let unit = item.isWater ? L("мл") : L("г")
        let g = item.totalGrams > 0 ? "\(fmt(item.totalGrams)) \(unit)" : ""
        if item.factor == 1 {
            return [item.portion, g].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        return g
    }

    private func pill(_ title: String, _ v: Double, _ c: Color) -> some View {
        VStack(spacing: 1) {
            Text(fmt(v, v < 10 ? 1 : 0)).font(.subheadline.weight(.bold)).foregroundStyle(c)
            Text(title).font(.system(size: 10)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(c.opacity(0.1)))
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onPick: (UIImage?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onPick(info[.originalImage] as? UIImage)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPick(nil)
            parent.dismiss()
        }
    }
}


// MARK: - Result row (FatSecret-style checklist)

struct AIResultRow: View {
    @Binding var item: AIItem
    var goal: Double
    var onOpen: () -> Void

    private var isWater: Bool { item.isWater && item.kcal < 1 }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button {
                haptic()
                withAnimation(.spring(response: 0.25)) { item.included.toggle() }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(item.included ? Theme.accent : Color.clear)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(item.included ? Theme.accent : Theme.text3, lineWidth: 2)
                    if item.included {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.onAccent)
                    }
                }
                .frame(width: 26, height: 26)
                .padding(.top, 2)
            }
            .buttonStyle(.plain)

            Button(action: onOpen) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name).font(.headline).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                        Text(item.totalGrams > 0 ? "\(fmt(item.totalGrams)) \(item.isWater ? L("мл") : L("г"))" : item.portion)
                            .font(.subheadline).foregroundStyle(Theme.text2)
                        Text(isWater ? L("вода · пойдёт в счётчик воды")
                                     : LF("{0} ккал · {1}% нормы", "\(fmt(item.totalKcal))", "\(Int((item.totalKcal / goal * 100).rounded()))"))
                            .font(.subheadline).foregroundStyle(Theme.text2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.text3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .opacity(item.included ? 1 : 0.5)
    }
}

// MARK: - Detail / edit one recognized dish

struct AIItemDetailSheet: View {
    var onFinish: (AIItem?) -> Void   // nil = delete
    @Environment(\.dismiss) private var dismiss
    @State private var item: AIItem
    @State private var grams: Double
    @State private var kcal: Double
    @State private var protein: Double
    @State private var fat: Double
    @State private var carbs: Double
    @State private var sugar: Double
    @State private var fiber: Double
    @State private var salt: Double
    private let baseGrams: Double

    init(item: AIItem, onFinish: @escaping (AIItem?) -> Void) {
        self.onFinish = onFinish
        _item = State(initialValue: item)
        let f = item.factor
        _grams = State(initialValue: (item.grams * f).rounded())
        _kcal = State(initialValue: (item.kcal * f).rounded())
        _protein = State(initialValue: (item.protein * f * 10).rounded() / 10)
        _fat = State(initialValue: (item.fat * f * 10).rounded() / 10)
        _carbs = State(initialValue: (item.carbs * f * 10).rounded() / 10)
        _sugar = State(initialValue: (item.sugar * f * 10).rounded() / 10)
        _fiber = State(initialValue: (item.fiber * f * 10).rounded() / 10)
        _salt = State(initialValue: (item.salt * f * 100).rounded() / 100)
        baseGrams = max(item.grams * f, 1)
    }

    private var per100: Double { grams > 0 ? 100 / grams : 0 }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    TextField(L("Название"), text: $item.name)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Theme.text)

                    Card {
                        VStack(spacing: 14) {
                            HStack {
                                Text(item.isWater ? L("Объём, мл") : L("Вес порции, г")).foregroundStyle(Theme.text2)
                                Spacer()
                                DecimalField(value: Binding(get: { grams }, set: { scaleTo($0) }), integer: true)
                                    .multilineTextAlignment(.trailing)
                                    .font(.title3.weight(.bold))
                                    .frame(width: 110)
                            }
                            HStack(spacing: 8) {
                                ForEach([0.5, 0.75, 1.25, 1.5, 2], id: \.self) { k in
                                    Button { haptic(); scaleTo((grams * k).rounded()) } label: {
                                        Text("×" + fmt(k, 2))
                                            .font(.caption.weight(.bold))
                                            .frame(maxWidth: .infinity, minHeight: 32)
                                            .background(Capsule().fill(Theme.card2))
                                            .foregroundStyle(Theme.text)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Text(L("Состав порции")).font(.headline).foregroundStyle(Theme.text)
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            row(L("Калории"), L("ккал"), $kcal, Theme.accent, integer: true)
                            row(L("Белки"), L("г"), $protein, Theme.protein)
                            row(L("Жиры"), L("г"), $fat, Theme.fat)
                            row(L("Углеводы"), L("г"), $carbs, Theme.carbs)
                            row(L("Сахар"), L("г"), $sugar, Theme.text3)
                            row(L("Клетчатка"), L("г"), $fiber, Theme.text3)
                            row(L("Соль"), L("г"), $salt, Theme.text3, last: true)
                        }
                    }

                    if grams > 0 && !item.isWater {
                        Text(LF("На 100 г: {0} ккал · Б {1} · Ж {2} · У {3}", "\(fmt(kcal * per100))", "\(fmt(protein * per100, 1))", "\(fmt(fat * per100, 1))", "\(fmt(carbs * per100, 1))"))
                            .font(.footnote).foregroundStyle(Theme.text3)
                    }

                    Button(role: .destructive) {
                        onFinish(nil); dismiss()
                    } label: {
                        Text(L("Убрать из списка")).font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .foregroundStyle(Theme.bad)
                }
                .padding(20)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Готово")) { onFinish(result()); dismiss() }.fontWeight(.bold)
                }
            }
            .keyboardDoneButton()
        }
        .presentationDetents([.large])
    }

    private func row(_ title: String, _ unit: String, _ v: Binding<Double>, _ c: Color, integer: Bool = false, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Circle().fill(c).frame(width: 8, height: 8)
                Text(title).foregroundStyle(Theme.text)
                Spacer()
                DecimalField(value: v, integer: integer)
                    .multilineTextAlignment(.trailing)
                    .font(.body.weight(.semibold))
                    .frame(width: 90)
                Text(unit).font(.subheadline).foregroundStyle(Theme.text2).frame(width: 32, alignment: .leading)
            }
            .padding(.horizontal, 18).padding(.vertical, 13)
            if !last { Rectangle().fill(Theme.stroke).frame(height: 0.5).padding(.leading, 36) }
        }
    }

    /// Changing the weight scales the whole composition proportionally.
    private func scaleTo(_ g: Double) {
        guard g > 0, grams > 0 else { grams = g; return }
        let k = g / grams
        grams = g
        kcal = (kcal * k).rounded()
        protein = (protein * k * 10).rounded() / 10
        fat = (fat * k * 10).rounded() / 10
        carbs = (carbs * k * 10).rounded() / 10
        sugar = (sugar * k * 10).rounded() / 10
        fiber = (fiber * k * 10).rounded() / 10
        salt = (salt * k * 100).rounded() / 100
    }

    private func result() -> AIItem {
        var r = item
        r.factor = 1
        r.grams = grams
        r.kcal = kcal; r.protein = protein; r.fat = fat; r.carbs = carbs
        r.sugar = sugar; r.fiber = fiber; r.salt = salt
        r.included = true
        return r
    }
}
