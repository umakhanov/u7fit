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
    @State private var showPulse = false
    @State private var showWhoop = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    PageHeader(title: L("Профиль"), subtitle: L("Прогресс и журнал")) {
                        HeaderButton(icon: "gearshape.fill") { showSettings = true }
                    }
                    header
                    Card {
                        VStack(spacing: 14) {
                            PulseSettingsRow { haptic(); showPulse = true }
                            RowDivider(inset: 54)
                            WhoopRow { showWhoop = true }
                        }
                    }
                    weightProgress
                    YearMonthsCard(days: store.workoutDays)
                    if !store.records.isEmpty { recordsCard }
                    feed
                }
                .appearIn(0)
                .padding(.horizontal, S.page)
                .padding(.bottom, S.l)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { ProfileView().environmentObject(store) }
            .sheet(isPresented: $showPulse) { PulseSheet().environmentObject(store) }
            .sheet(isPresented: $showWhoop) { WhoopSheet().environmentObject(store) }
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
        Card {
            VStack(spacing: S.m) {
                HStack(spacing: S.m) {
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            AvatarView(url: store.db.profile.avatarURL, name: store.db.profile.name.isEmpty ? store.login : store.db.profile.name, size: 84)
                            ZStack {
                                Circle().fill(Theme.accent).frame(width: 26, height: 26)
                                if avatarUploading {
                                    ProgressView().scaleEffect(0.6).tint(Theme.onAccent)
                                } else {
                                    Image(systemName: "camera.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
                                }
                            }
                            .overlay(Circle().stroke(Theme.card, lineWidth: 3))
                        }
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 0) {
                        stat("\(store.db.workouts.count)", L("тренировок"))
                        stat("\((store.db.posts ?? []).count)", L("записей"))
                        stat("\(store.workoutStreakDays)", L("серия"))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.db.profile.name.isEmpty ? L("Атлет") : store.db.profile.name)
                        .font(F.title).foregroundStyle(Theme.text)
                    HStack(spacing: 6) {
                        Text("@\(store.login)").foregroundStyle(Theme.text2)
                        if let l = store.db.profile.level, let lvl = TrainingLevel(rawValue: l) {
                            Text("· \(lvl.title)").foregroundStyle(Theme.accent)
                        }
                    }
                    .font(F.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button { haptic(.medium); showPost = true } label: {
                    Label(L("Новая запись в журнал"), systemImage: "square.and.pencil")
                        .font(F.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().fill(Theme.card2))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(F.number(22)).foregroundStyle(Theme.text)
            Text(t).font(F.caption).foregroundStyle(Theme.text2)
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
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                HStack {
                    Text(L("Прогресс веса")).font(F.headline).foregroundStyle(Theme.text)
                    Spacer()
                    Button { showAddWeight = true } label: {
                        Text(L("Взвеситься")).font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.card2)
                        Capsule().fill(Theme.accent)
                            .frame(width: max(8, geo.size.width * CGFloat(done)))
                            .animation(.spring(), value: done)
                    }
                }
                .frame(height: 8)
                HStack {
                    Text(LF("{0} кг", "\(fmt(start, 1))")).foregroundStyle(Theme.text3)
                    Spacer()
                    Text(LF("{0} кг", "\(fmt(now, 1))")).font(F.number(20)).foregroundStyle(Theme.text)
                    Spacer()
                    Text(LF("{0} кг", "\(fmt(goal, 1))")).foregroundStyle(Theme.text3)
                }
                .font(F.sub)
                VStack(spacing: 0) {
                    infoRow(losing ? L("Сброшено до сих пор") : L("Набрано до сих пор"),
                            LF("{0} кг", "\(fmt(abs(delta), 1))"))
                    if let pace = store.weeklyPace {
                        infoRow(L("Темп"), LF("{0}{1} кг за неделю", "\(pace < 0 ? "−" : "+")", "\(fmt(abs(pace), 1))"))
                    }
                    infoRow(L("Ещё предстоит"), abs(goal - now) < 0.1 ? L("цель достигнута") : LF("{0} кг", "\(fmt(abs(goal - now), 1))"))
                }
                Button { showWeight = true } label: {
                    HStack {
                        Text(L("График и история")).font(F.sub.weight(.medium))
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
        .font(F.sub)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    // MARK: Records

    private var recordsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text(L("Рекорды")).font(F.headline).foregroundStyle(Theme.text)
                ForEach(Array(store.records.prefix(5).enumerated()), id: \.offset) { _, r in
                    HStack {
                        Text(r.name.loc).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        Text(r.text).font(.headline).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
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
            SectionLabel(title: L("Журнал"))
            if items.isEmpty {
                Card {
                    VStack(spacing: 8) {
                        Image(systemName: "book.closed.fill").font(.largeTitle).foregroundStyle(Theme.text3)
                        Text(L("Здесь будут твои записи: фото еды, взвешивания и тренировки."))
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
                    Text(L("Показать ещё")).font(F.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(Theme.card2))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func feedCard(_ item: FeedItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(DF.string(item.date, "d MMMM yyyy"))
                .font(F.caption)
                .foregroundStyle(Theme.text3)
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
                            if let k = p.kcal, k > 0 { Text(LF("{0} ккал", "\(fmt(k))")).foregroundStyle(Theme.text2) }
                        }
                        .font(.caption.weight(.semibold))
                    }
                    .padding(16)
                }
            case .weight(let w, let delta):
                VStack(spacing: 6) {
                    row(L("Показатель веса"), LF("{0} кг", "\(fmt(w.kg, 1))"))
                    if let delta {
                        row(delta <= 0 ? L("Сброшено до сих пор") : L("Набрано до сих пор"), LF("{0} кг", "\(fmt(abs(delta), 1))"))
                    }
                    row(L("Ещё предстоит"), LF("{0} кг", "\(fmt(abs(store.db.profile.goalWeight - w.kg), 1))"), accent: true)
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            case .workout(let w):
                HStack(spacing: 12) {
                    IconBadge(system: w.type.icon, color: w.type.color, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.displayTitle).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                        Text(w.summary)
                            .font(.caption).foregroundStyle(Theme.text2)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.bottom, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        .contextMenu {
            if case .post(let p) = item {
                Button(role: .destructive) { store.deletePost(p.id) } label: { Label(L("Удалить запись"), systemImage: "trash") }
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
            Circle().fill(Theme.card2)
            Text(initials)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(Theme.text)
            if let url, let u = URL(string: url) {
                AsyncImage(url: u) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFill()
                            .clipShape(Circle())
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().stroke(Theme.stroke, lineWidth: max(1, ring * 0.4)))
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
    private let names = [L("Янв."), L("Февр."), L("Март"), L("Апр."), L("Май"), L("Июнь"), L("Июль"), L("Авг."), L("Сент."), L("Окт."), L("Нояб."), L("Дек.")]

    var body: some View {
        let year = cal.component(.year, from: Date())
        let count = days.filter { cal.component(.year, from: $0) == year }.count
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                Text(L("Твой год")).font(F.sub).foregroundStyle(Theme.text2)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(count)").font(F.number(34)).foregroundStyle(Theme.text)
                    Text(word(count)).font(F.headline).foregroundStyle(Theme.text2)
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
        if m10 == 1 && m100 != 11 { return L("тренировка") }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return L("тренировки") }
        return L("тренировок")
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
                            Button { showCamera = true } label: { tile("camera.fill", L("Камера")) }
                                .buttonStyle(.plain)
                            PhotosPicker(selection: $pickerItem, matching: .images) { tile("photo.fill", L("Галерея")) }
                                .buttonStyle(.plain)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }
                Section(header: FormHeader(L("Подпись"))) {
                    TextField(L("Что на фото, как прошёл день…"), text: $text, axis: .vertical).lineLimit(2...5)
                    Picker(L("Приём пищи"), selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                    FieldRow(title: L("Калории (если знаешь)"), value: $kcal, unit: L("ккал"), integer: true)
                }
                .listRowBackground(Theme.card)
                if let error {
                    Text(error).foregroundStyle(Theme.bad).listRowBackground(Color.clear)
                }
                Section {
                    GradientButton(title: saving ? L("Сохраняю…") : L("Опубликовать в дневник"), icon: "checkmark") { save() }
                        .disabled(saving || (image == nil && text.trimmingCharacters(in: .whitespaces).isEmpty))
                        .opacity(image == nil && text.isEmpty ? 0.5 : 1)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle(L("Запись в дневнике"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } } }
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
