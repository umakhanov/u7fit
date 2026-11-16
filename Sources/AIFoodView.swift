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
    @FocusState private var focused: Bool

    private let examples = ["3 куриных бургера и вода", "Овсянка с бананом и кофе", "Шаурма и кола 0,5", "2 яйца, тост и сок"]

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
            .navigationTitle("Умный ввод")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if phase == .result {
                        Button("Заново") { withAnimation { phase = .input } }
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
        .preferredColorScheme(.dark)
    }

    private var background: some View {
        ZStack {
            Theme.bg
            Circle().fill(Theme.accent.opacity(0.35)).frame(width: 320).blur(radius: 120).offset(x: -110, y: -320)
            Circle().fill(Theme.accent2.opacity(0.25)).frame(width: 280).blur(radius: 120).offset(x: 130, y: -260)
        }
        .ignoresSafeArea()
    }

    // MARK: Input

    private var inputView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    ZStack {
                        Circle().fill(Theme.accentGradient).frame(width: 64, height: 64)
                            .shadow(color: Theme.accent.opacity(0.6), radius: 18)
                        Image(systemName: "sparkles").font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.text)
                    }
                    Text("Сфоткай еду или напиши, что съел").font(.headline).multilineTextAlignment(.center)
                    Text("ИИ разберёт блюда, оценит порции и посчитает КБЖУ").font(.caption).foregroundStyle(Theme.text2)
                }
                .padding(.top, 8)

                photoBlock

                Card(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Например: 3 куриных бургера и вода", text: $text, axis: .vertical)
                            .lineLimit(2...6)
                            .focused($focused)
                            .font(.body)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(examples, id: \.self) { ex in
                                    Button {
                                        haptic()
                                        text = ex
                                    } label: {
                                        Text(ex).font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(Capsule().fill(Theme.card2))
                                            .foregroundStyle(Theme.text2)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Card(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Куда записать").font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                        Picker("Приём пищи", selection: $meal) {
                            ForEach(MealType.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                GradientButton(title: "Распознать", icon: "sparkles") { analyze() }
                    .opacity(canAnalyze ? 1 : 0.5)
                    .disabled(!canAnalyze)

                Text("Можно и фото, и текст вместе — например, фото тарелки и «порция побольше».")
                    .font(.caption).foregroundStyle(Theme.text3).multilineTextAlignment(.center)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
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
                    photoTile(icon: "camera.fill", title: "Сфотографировать", color: Theme.accent)
                }
                .buttonStyle(.plain)
                .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))

                PhotosPicker(selection: $pickerItem, matching: .images) {
                    photoTile(icon: "photo.on.rectangle.angled", title: "Из галереи", color: Theme.accent2)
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
        .frame(maxWidth: .infinity, minHeight: 120)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            .foregroundStyle(color.opacity(0.5)))
    }

    // MARK: Loading

    private var loadingView: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(AngularGradient(colors: [Theme.accent, Theme.accent2, Theme.kcal, Theme.accent], center: .center),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 110, height: 110)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 86, height: 86).clipShape(Circle())
                } else {
                    Image(systemName: "sparkles").font(.system(size: 36, weight: .bold)).foregroundStyle(Theme.accentGradient)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
            }
            .onDisappear { spin = false }
            VStack(spacing: 6) {
                Text("ИИ считает калории…").font(.title3.bold())
                Text("Определяю блюда и оцениваю порции").font(.subheadline).foregroundStyle(Theme.text2)
            }
        }
    }

    // MARK: Result

    private var resultView: some View {
        let chosen = items.filter { $0.included }
        let food = chosen.filter { !$0.isWater }
        let kcal = food.reduce(0) { $0 + $1.totalKcal }
        let p = food.reduce(0) { $0 + $1.protein * $1.factor }
        let f = food.reduce(0) { $0 + $1.fat * $1.factor }
        let c = food.reduce(0) { $0 + $1.carbs * $1.factor }
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                Card(padding: 18) {
                    HStack(spacing: 16) {
                        if let image {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 70, height: 70)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Итого").font(.caption).foregroundStyle(Theme.text2)
                            Text("\(fmt(kcal)) ккал")
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundStyle(Theme.accentGradient)
                                .contentTransition(.numericText())
                            HStack(spacing: 10) {
                                macroText("Б", p, Theme.protein)
                                macroText("Ж", f, Theme.fat)
                                macroText("У", c, Theme.carbs)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }

                if items.isEmpty {
                    Card {
                        VStack(spacing: 8) {
                            Image(systemName: "questionmark.circle").font(.largeTitle).foregroundStyle(Theme.text2)
                            Text(note.isEmpty ? "Не нашёл еды. Попробуй другое фото или опиши словами." : note)
                                .font(.subheadline).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                ForEach($items) { $item in
                    AIItemCard(item: $item)
                }

                if !note.isEmpty && !items.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill").foregroundStyle(Theme.accent)
                        Text(note).font(.caption).foregroundStyle(Theme.text2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }

                Card(padding: 14) {
                    Picker("Приём пищи", selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Text("Это оценка ИИ. Поправь порцию кнопками ×0,5 … ×3, если на глаз она другая.")
                    .font(.caption).foregroundStyle(Theme.text3).multilineTextAlignment(.center)
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .safeAreaInset(edge: .bottom) {
            GradientButton(title: chosen.isEmpty ? "Ничего не выбрано" : "Записать · \(fmt(kcal)) ккал", icon: "checkmark") { save() }
                .disabled(chosen.isEmpty)
                .opacity(chosen.isEmpty ? 0.5 : 1)
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
                .background(LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .center).ignoresSafeArea())
        }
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
            Button("Попробовать снова") { analyze() }
                .font(.headline)
                .padding(.horizontal, 24).padding(.vertical, 12)
                .background(Capsule().fill(Theme.accentGradient))
                .foregroundStyle(Theme.text)
            Button("Изменить запрос") { withAnimation { phase = .input } }
                .foregroundStyle(Theme.text2)
        }
        .padding(30)
    }

    // MARK: Actions

    private func analyze() {
        guard canAnalyze else { return }
        focused = false
        let jpeg = image.flatMap { Self.compress($0) }
        let query = text
        withAnimation { phase = .loading }
        Task {
            do {
                let result = try await store.recognizeFood(text: query, imageJPEG: jpeg)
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
        case "high": return ("точно", Theme.good)
        case "low": return ("примерно", Theme.fat)
        default: return ("вероятно", Theme.water)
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
                            TextField("Название", text: $item.name)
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
                        Text(fmt(item.totalKcal)).font(.system(size: 22, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("ккал").font(.caption2).foregroundStyle(Theme.text2)
                    }
                }

                if !(item.isWater && item.kcal < 1) {
                    HStack(spacing: 8) {
                        pill("Белки", item.protein * item.factor, Theme.protein)
                        pill("Жиры", item.fat * item.factor, Theme.fat)
                        pill("Углев.", item.carbs * item.factor, Theme.carbs)
                        if item.sugar > 0 { pill("Сахар", item.sugar * item.factor, Theme.accent2) }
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
                                .background(Capsule().fill(item.factor == f ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.card2)))
                                .foregroundStyle(Theme.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .opacity(item.included ? 1 : 0.45)
        }
    }

    private var portionText: String {
        let unit = item.isWater ? "мл" : "г"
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
