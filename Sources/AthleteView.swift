import SwiftUI
import PhotosUI

struct AthleteView: View {
    @EnvironmentObject var store: Store
    @State private var showSettings = false
    @State private var showPost = false
    @State private var showWeight = false
    @State private var showAddWeight = false
    @State private var avatarItem: PhotosPickerItem? = nil
    @State private var avatarUploading = false
    @State private var feedLimit = 20

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    PageHeader(title: "Профиль", subtitle: "Прогресс и журнал") {
                        HeaderButton(icon: "gearshape.fill") { showSettings = true }
                    }
                    header
                    weightProgress
                    YearMonthsCard(days: store.workoutDays)
                    if !store.records.isEmpty { recordsCard }
                    feed
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { ProfileView().environmentObject(store) }
            .sheet(isPresented: $showPost) { NewPostSheet().environmentObject(store) }
            .sheet(isPresented: $showWeight) { WeightView().environmentObject(store) }
            .sheet(isPresented: $showAddWeight) { AddWeightSheet().environmentObject(store) }
            .onChange(of: avatarItem) { item in
                guard let item else { return }
                Task { await setAvatar(item) }
            }
        }
    }

    // MARK: Header (FatSecret-like profile)

    private var header: some View {
        Card(padding: 18) {
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            AvatarView(url: store.db.profile.avatarURL, name: store.db.profile.name.isEmpty ? store.login : store.db.profile.name, size: 84)
                            ZStack {
                                Circle().fill(Theme.accent).frame(width: 26, height: 26)
                                if avatarUploading {
                                    ProgressView().scaleEffect(0.6).tint(.white)
                                } else {
                                    Image(systemName: "camera.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
                                }
                            }
                            .overlay(Circle().stroke(Theme.card, lineWidth: 3))
                        }
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 0) {
                        stat("\(store.db.workouts.count)", "тренировок")
                        stat("\((store.db.posts ?? []).count)", "записей")
                        stat("\(store.workoutStreakDays)", "серия")
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.db.profile.name.isEmpty ? "Атлет" : store.db.profile.name)
                        .font(.title2.weight(.heavy)).foregroundStyle(Theme.text)
                    HStack(spacing: 6) {
                        Text("@\(store.login)").foregroundStyle(Theme.text2)
                        if let l = store.db.profile.level, let lvl = TrainingLevel(rawValue: l) {
                            Text("· \(lvl.title)").foregroundStyle(Theme.accent)
                        }
                    }
                    .font(.subheadline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button { haptic(.medium); showPost = true } label: {
                    Label("ЗАПИСЬ В ДНЕВНИКЕ", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.heavy))
                        .kerning(0.5)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(Theme.accent)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.accent, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text)
            Text(t).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Weight progress (start → now → goal)

    private var weightProgress: some View {
        let start = store.startWeight
        let now = store.currentWeight
        let goal = store.db.profile.goalWeight
        let total = abs(goal - start)
        let done = total > 0 ? min(max(abs(now - start) / total * (((goal - start) * (now - start)) >= 0 ? 1 : 0), 0), 1) : 1
        let delta = now - start
        let losing = goal < start
        return Card(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Прогресс веса").font(.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Button { showAddWeight = true } label: {
                        Label("Взвеситься", systemImage: "plus").font(.caption.weight(.bold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Capsule().fill(Theme.accent.opacity(0.15)))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.card2)
                        Capsule().fill(Theme.accentGradient)
                            .frame(width: max(14, geo.size.width * CGFloat(done)))
                            .animation(.spring(), value: done)
                    }
                }
                .frame(height: 14)
                HStack {
                    Text("\(fmt(start, 1)) кг").foregroundStyle(Theme.text3)
                    Spacer()
                    Text("\(fmt(now, 1)) кг").font(.title3.weight(.heavy)).foregroundStyle(Theme.accent)
                    Spacer()
                    Text("\(fmt(goal, 1)) кг").foregroundStyle(Theme.text3)
                }
                .font(.subheadline.weight(.semibold))
                VStack(spacing: 6) {
                    infoRow(losing ? "Сброшено до сих пор" : "Набрано до сих пор",
                            "\(fmt(abs(delta), 1)) кг")
                    if let pace = store.weeklyPace {
                        infoRow("Темп", "\(pace < 0 ? "−" : "+")\(fmt(abs(pace), 1)) кг за неделю")
                    }
                    infoRow("Ещё предстоит", abs(goal - now) < 0.1 ? "цель достигнута" : "\(fmt(abs(goal - now), 1)) кг")
                }
                Button { showWeight = true } label: {
                    HStack {
                        Text("График и история").font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                    }
                    .foregroundStyle(Theme.text2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func infoRow(_ t: String, _ v: String) -> some View {
        HStack {
            Text(t).foregroundStyle(Theme.text2)
            Spacer()
            Text(v).fontWeight(.semibold).foregroundStyle(Theme.text)
        }
        .font(.subheadline)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card2))
    }

    // MARK: Records

    private var recordsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("РЕКОРДЫ", systemImage: "trophy.fill")
                    .font(.system(size: 13, weight: .heavy)).kerning(1.5).foregroundStyle(Theme.accent)
                ForEach(Array(store.records.prefix(5).enumerated()), id: \.offset) { _, r in
                    HStack {
                        Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        Text("\(fmt(r.weight, 1)) кг").font(.headline).foregroundStyle(Theme.text)
                        Text("× \(fmt(r.reps))").font(.caption).foregroundStyle(Theme.text3)
                    }
                }
            }
        }
    }

    // MARK: Feed (FatSecret journal)

    private enum FeedItem: Identifiable {
        case post(JournalPost)
        case weight(WeightEntry, Double?)
        case workout(Workout)

        var id: String {
            switch self {
            case .post(let p): return "p" + p.id.uuidString
            case .weight(let w, _): return "w" + w.id.uuidString
            case .workout(let w): return "t" + w.id.uuidString
            }
        }
        var date: Date {
            switch self {
            case .post(let p): return p.date
            case .weight(let w, _): return w.date
            case .workout(let w): return w.date
            }
        }
    }

    private var feedItems: [FeedItem] {
        var items: [FeedItem] = (store.db.posts ?? []).map { .post($0) }
        let start = store.startWeight
        items += store.sortedWeights.map { .weight($0, $0.kg - start) }
        items += store.db.workouts.map { .workout($0) }
        return items.sorted { $0.date > $1.date }
    }

    private var feed: some View {
        let items = Array(feedItems.prefix(feedLimit))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Мой журнал").font(.title3.weight(.heavy)).foregroundStyle(Theme.text).padding(.top, 8)
            if items.isEmpty {
                Card {
                    VStack(spacing: 8) {
                        Image(systemName: "book.closed.fill").font(.largeTitle).foregroundStyle(Theme.text3)
                        Text("Здесь будут твои записи: фото еды, взвешивания и тренировки.")
                            .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            ForEach(items) { item in
                feedCard(item)
            }
            if feedItems.count > feedLimit {
                Button { withAnimation { feedLimit += 20 } } label: {
                    Text("СЛЕДУЮЩИЕ").font(.subheadline.weight(.heavy)).kerning(1)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
                        .foregroundStyle(Theme.text2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func feedCard(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(DF.string(item.date, "d MMMM yyyy").uppercased())
                .font(.system(size: 13, weight: .heavy)).kerning(0.6)
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
            switch item {
            case .post(let p):
                if let url = p.photoURL, let u = URL(string: url) {
                    AsyncImage(url: u) { phase in
                        switch phase {
                        case .success(let img): img.resizable().scaledToFill()
                        case .failure: Theme.card2.overlay(Image(systemName: "photo").foregroundStyle(Theme.text3))
                        default: Theme.card2.overlay(ProgressView())
                        }
                    }
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
                if !p.text.isEmpty || p.kcal != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        if !p.text.isEmpty { Text(p.text).font(.subheadline).foregroundStyle(Theme.text) }
                        HStack(spacing: 8) {
                            if let m = p.meal { Label(m.title, systemImage: m.icon).foregroundStyle(m.color) }
                            if let k = p.kcal, k > 0 { Text("\(fmt(k)) ккал").foregroundStyle(Theme.text2) }
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(16)
                }
            case .weight(let w, let delta):
                VStack(spacing: 6) {
                    row("Показатель веса", "\(fmt(w.kg, 1)) кг")
                    if let delta {
                        row(delta <= 0 ? "Сброшено до сих пор" : "Набрано до сих пор", "\(fmt(abs(delta), 1)) кг")
                    }
                    row("Ещё предстоит", "\(fmt(abs(store.db.profile.goalWeight - w.kg), 1)) кг", accent: true)
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            case .workout(let w):
                HStack(spacing: 12) {
                    IconBadge(system: w.type.icon, color: w.type.color, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.displayTitle).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                        Text("\(fmt(w.durationMin)) мин · \(fmt(w.calories)) ккал" + (w.exercises.isEmpty ? "" : " · \(w.exercises.count) упр."))
                            .font(.caption).foregroundStyle(Theme.text2)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contextMenu {
            if case .post(let p) = item {
                Button(role: .destructive) { store.deletePost(p.id) } label: { Label("Удалить запись", systemImage: "trash") }
            }
        }
    }

    private func row(_ t: String, _ v: String, accent: Bool = false) -> some View {
        HStack {
            Text(t).foregroundStyle(Theme.text2)
            Spacer()
            Text(v).fontWeight(.semibold).foregroundStyle(accent ? Theme.accent : Theme.text)
        }
        .font(.subheadline)
    }

    // MARK: Avatar upload

    @MainActor
    private func setAvatar(_ item: PhotosPickerItem) async {
        defer { avatarItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
              let jpeg = AvatarView.square(img, side: 400) else { return }
        avatarUploading = true
        defer { avatarUploading = false }
        if let url = try? await store.uploadPhoto(jpeg) {
            store.db.profile.avatarURL = url
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

struct AvatarView: View {
    var url: String?
    var name: String
    var size: CGFloat = 60

    var body: some View {
        let ring = max(2.5, size * 0.045)
        ZStack {
            Circle()
                .stroke(AngularGradient(colors: [Theme.accent, Theme.accent2, Theme.accent], center: .center), lineWidth: ring)
            Circle()
                .fill(
                    LinearGradient(colors: [Theme.accent.opacity(Theme.isDark ? 0.35 : 0.22), Theme.card2, Theme.accent2.opacity(0.18)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .padding(ring * 2)
            Text(initials)
                .font(.system(size: size * 0.36, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [Theme.text, Theme.accent2], startPoint: .top, endPoint: .bottom))
            if let url, let u = URL(string: url) {
                AsyncImage(url: u) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFill()
                            .clipShape(Circle())
                            .padding(ring * 2)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.accent.opacity(0.35), radius: size * 0.12)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let s = parts.compactMap { $0.first }.map { String($0) }.joined()
        return (s.isEmpty ? "F" : s).uppercased()
    }

    static func square(_ image: UIImage, side: CGFloat) -> Data? {
        let s = min(image.size.width, image.size.height)
        let crop = CGRect(x: (image.size.width - s) / 2, y: (image.size.height - s) / 2, width: s, height: s)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: -crop.minX * side / s, y: -crop.minY * side / s,
                                  width: image.size.width * side / s, height: image.size.height * side / s))
        }
        return out.jpegData(compressionQuality: 0.8)
    }
}

/// "Твой год": 12 month mini-grids, a red square for each training day.
struct YearMonthsCard: View {
    var days: Set<Date>
    private let cal = Calendar.current
    private let names = ["Янв.", "Февр.", "Март", "Апр.", "Май", "Июнь", "Июль", "Авг.", "Сент.", "Окт.", "Нояб.", "Дек."]

    var body: some View {
        let year = cal.component(.year, from: Date())
        let count = days.filter { cal.component(.year, from: $0) == year }.count
        return Card(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("ТВОЙ ГОД").font(.system(size: 13, weight: .heavy)).kerning(2).foregroundStyle(Theme.text2)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(count)").font(.system(size: 40, weight: .heavy)).foregroundStyle(Theme.text)
                    Text(word(count)).font(.headline).foregroundStyle(Theme.text)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(1...12, id: \.self) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(names[m - 1]).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text3)
                            month(year: year, month: m)
                        }
                    }
                }
            }
        }
    }

    private func month(year: Int, month: Int) -> some View {
        let first = cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let offset = (cal.component(.weekday, from: first) + 5) % 7   // Monday = 0
        let today = Date().startOfDay
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(6), spacing: 2), count: 7), spacing: 2) {
            ForEach(0..<(offset + count), id: \.self) { i in
                if i < offset {
                    Color.clear.frame(width: 6, height: 6)
                } else {
                    let d = cal.date(byAdding: .day, value: i - offset, to: first) ?? first
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(days.contains(d.startOfDay) ? Theme.accent : (d > today ? Theme.card2.opacity(0.5) : Theme.card2))
                        .frame(width: 6, height: 6)
                }
            }
        }
    }

    private func word(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "тренировка" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "тренировки" }
        return "тренировок"
    }
}

// MARK: - New journal post

struct NewPostSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage? = nil
    @State private var text = ""
    @State private var meal: MealType = MealType.byTime()
    @State private var kcal: Double = 0
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var showCamera = false
    @State private var saving = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(height: 260).frame(maxWidth: .infinity).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .listRowInsets(EdgeInsets())
                            .overlay(alignment: .topTrailing) {
                                Button { self.image = nil } label: {
                                    Image(systemName: "xmark").font(.caption.weight(.bold)).padding(9)
                                        .background(Circle().fill(.ultraThinMaterial))
                                }
                                .padding(10)
                            }
                    } else {
                        HStack(spacing: 12) {
                            Button { showCamera = true } label: { tile("camera.fill", "Камера") }
                                .buttonStyle(.plain)
                            PhotosPicker(selection: $pickerItem, matching: .images) { tile("photo.fill", "Галерея") }
                                .buttonStyle(.plain)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }
                Section("Подпись") {
                    TextField("Что на фото, как прошёл день…", text: $text, axis: .vertical).lineLimit(2...5)
                    Picker("Приём пищи", selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: "Калории (если знаешь)", value: $kcal, unit: "ккал", integer: true)
                }
                .listRowBackground(Theme.card)
                if let error {
                    Text(error).foregroundStyle(Theme.bad).listRowBackground(Color.clear)
                }
                Section {
                    GradientButton(title: saving ? "Сохраняю…" : "Опубликовать в дневник", icon: "checkmark") { save() }
                        .disabled(saving || (image == nil && text.trimmingCharacters(in: .whitespaces).isEmpty))
                        .opacity(image == nil && text.isEmpty ? 0.5 : 1)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle("Запись в дневнике")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in if let img { image = img } }.ignoresSafeArea()
            }
            .onChange(of: pickerItem) { item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                        await MainActor.run { image = img }
                    }
                }
            }
        }
    }

    private func tile(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.accent)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, minHeight: 110)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
    }

    private func save() {
        saving = true
        error = nil
        Task {
            var url: String? = nil
            if let image, let jpeg = AIFoodView.compress(image) {
                do { url = try await store.uploadPhoto(jpeg) } catch {
                    await MainActor.run { self.error = error.localizedDescription; saving = false }
                    return
                }
            }
            await MainActor.run {
                store.addPost(JournalPost(date: Date(), photoURL: url, text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                          kcal: kcal > 0 ? kcal : nil, meal: meal))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            }
        }
    }
}
