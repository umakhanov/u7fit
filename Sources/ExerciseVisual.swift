import SwiftUI

/// Real photos of how an exercise is done (start and end position), hosted on our server.
/// Source: free-exercise-db (public domain / Unlicense).
enum ExercisePhotos {
    static let base = "https://umkh7.com/fit/ex/"
    static let map: [String: String] = [
        "Face pull": "Face_Pull",
        "Австралийские подтягивания": "Inverted_Row",
        "Алмазные отжимания": "Push-Ups_-_Close_Triceps_Position",
        "Архер-подтягивания": "Pullups",
        "Бабочка (пек-дек)": "Butterfly",
        "Бег": "Running_Treadmill",
        "Беговая дорожка": "Jogging_Treadmill",
        "Болгарские сплит-приседания": "Split_Squat_with_Dumbbells",
        "Велотренажёр": "Bicycling_Stationary",
        "Выпады": "Bodyweight_Walking_Lunge",
        "Выпады с гантелями": "Dumbbell_Lunges",
        "Выпрыгивания из приседа": "Freehand_Jump_Squat",
        "Выход силой": "Muscle_Up",
        "Гакк-приседания": "Hack_Squat",
        "Гиперэкстензия": "Hyperextensions_Back_Extensions",
        "Гребной тренажёр": "Rowing_Stationary",
        "Жим в тренажёре на грудь": "Machine_Bench_Press",
        "Жим гантелей лёжа": "Dumbbell_Bench_Press",
        "Жим гантелей на наклонной": "Incline_Dumbbell_Press",
        "Жим гантелей сидя": "Seated_Dumbbell_Press",
        "Жим лёжа": "Barbell_Bench_Press_-_Medium_Grip",
        "Жим на наклонной скамье": "Barbell_Incline_Bench_Press_-_Medium_Grip",
        "Жим ногами": "Leg_Press",
        "Жим стоя": "Standing_Military_Press",
        "Жим стоя (армейский)": "Standing_Military_Press",
        "Жим узким хватом": "Close-Grip_Barbell_Bench_Press",
        "Зашагивания на тумбу": "Dumbbell_Step_Ups",
        "Махи в наклоне": "Seated_Bent-Over_Rear_Delt_Raise",
        "Махи гантелями в стороны": "Side_Lateral_Raise",
        "Молотки": "Hammer_Curls",
        "Обратные отжимания от скамьи": "Bench_Dips",
        "Отведение ноги в кроссовере": "One-Legged_Cable_Kickback",
        "Отжимания": "Pushups",
        "Отжимания в стойке на руках": "Handstand_Push-Ups",
        "Отжимания на брусьях": "Dips_-_Chest_Version",
        "Отжимания с хлопком": "Plyo_Push-up",
        "Отжимания с широкой постановкой": "Push-Up_Wide",
        "Пайк-отжимания": "Decline_Push-Up",
        "Пистолетик": "Kettlebell_Pistol_Squat",
        "Планка": "Plank",
        "Планка на локтях": "Plank",
        "Подтягивания": "Pullups",
        "Подтягивания обратным хватом": "Chin-Up",
        "Подтягивания широким хватом": "Wide-Grip_Rear_Pull-Up",
        "Подъём гантелей на бицепс": "Dumbbell_Bicep_Curl",
        "Подъём на бицепс": "Barbell_Curl",
        "Подъём ног в висе": "Hanging_Leg_Raise",
        "Подъём ног к перекладине": "Hanging_Leg_Raise",
        "Подъём штанги на бицепс": "Barbell_Curl",
        "Подъёмы на носки": "Standing_Calf_Raises",
        "Подъёмы на носки сидя": "Seated_Calf_Raise",
        "Подъёмы на носки стоя": "Standing_Calf_Raises",
        "Приседания": "Bodyweight_Squat",
        "Приседания со штангой": "Barbell_Squat",
        "Прогулка фермера": "Farmers_Walk",
        "Прыжки на тумбу": "Front_Box_Jump",
        "Прыжок в длину": "Standing_Long_Jump",
        "Пуловер в блоке": "Straight-Arm_Pulldown",
        "Разведение ног в тренажёре": "Thigh_Abductor",
        "Разведения гантелей": "Dumbbell_Flyes",
        "Разгибание из-за головы": "Standing_Dumbbell_Triceps_Extension",
        "Разгибания на блоке": "Triceps_Pushdown",
        "Разгибания ног": "Leg_Extensions",
        "Румынская тяга": "Romanian_Deadlift",
        "Русские скручивания": "Russian_Twist",
        "Сведения в кроссовере": "Cable_Crossover",
        "Сгибания в блоке": "Cable_Preacher_Curl",
        "Сгибания запястий": "Palms-Up_Barbell_Wrist_Curl_Over_A_Bench",
        "Сгибания на скамье Скотта": "Preacher_Curl",
        "Сгибания ног": "Lying_Leg_Curls",
        "Сгибания ног лёжа": "Lying_Leg_Curls",
        "Сгибания ног сидя": "Seated_Leg_Curl",
        "Скакалка": "Rope_Jumping",
        "Скручивания": "Crunches",
        "Скручивания на блоке": "Cable_Crunch",
        "Спринт в горку": "Wind_Sprints",
        "Становая тяга": "Barbell_Deadlift",
        "Стойка на руках": "Handstand_Push-Ups",
        "Тяга Т-грифа": "T-Bar_Row_with_Handle",
        "Тяга верхнего блока": "Wide-Grip_Lat_Pulldown",
        "Тяга гантели одной рукой": "One-Arm_Dumbbell_Row",
        "Тяга к подбородку": "Upright_Barbell_Row",
        "Тяга нижнего блока": "Seated_Cable_Rows",
        "Тяга штанги в наклоне": "Bent_Over_Barbell_Row",
        "Французский жим": "Lying_Triceps_Press",
        "Фронтальные приседания": "Front_Barbell_Squat",
        "Шраги": "Barbell_Shrug",
        "Шраги с гантелями": "Dumbbell_Shrug",
        "Эллипс": "Elliptical_Trainer",
        "Ягодичный мост": "Butt_Lift_Bridge",
        "Ягодичный мост со штангой": "Barbell_Hip_Thrust"
    ]

    static func id(for name: String) -> String? {
        let n = name.trimmingCharacters(in: .whitespaces)
        if let id = map[n] { return id }
        let low = n.lowercased()
        return map.first { $0.key.lowercased() == low }?.value
            ?? map.sorted { $0.key.count > $1.key.count }.first { low.contains($0.key.lowercased()) }?.value
    }

    static func url(_ name: String, frame: Int) -> URL? {
        guard let id = id(for: name) else { return nil }
        return URL(string: base + id + "/\(frame).jpg")
    }
}

/// Exercise picture. `animate` flips between start and end position so it reads like a motion.
struct ExerciseVisual: View {
    var name: String
    var group: MuscleGroup? = nil
    var size: CGFloat = 52
    var corner: CGFloat = 14
    var animate = false

    var body: some View {
        if animate {
            // flips start/end only while the big card is on screen
            TimelineView(.periodic(from: .now, by: 0.9)) { tl in
                content(frame: Int(tl.date.timeIntervalSinceReferenceDate / 0.9) % 2)
            }
        } else {
            content(frame: 0)
        }
    }

    private func content(frame: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.white)
            if ExercisePhotos.id(for: name) != nil {
                ZStack {
                    photo(0).opacity(frame == 0 ? 1 : 0)
                    if animate { photo(1).opacity(frame == 1 ? 1 : 0) }
                }
                .animation(.easeInOut(duration: 0.35), value: frame)
            } else {
                Image(systemName: (group ?? ExerciseLibrary.group(for: name, custom: []) ?? .chest).icon)
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(Theme.text2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.card2)
            }
        }
        .frame(width: size, height: size * (animate ? 0.67 : 1))
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private func photo(_ f: Int) -> some View {
        CachedPhoto(url: ExercisePhotos.url(name, frame: f))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
    }
}

/// Full card for one exercise: moving photo, muscle group, how to log it, ask the coach.
struct ExerciseInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    var name: String
    var group: MuscleGroup?
    var onAdd: (() -> Void)? = nil

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    GeometryReader { g in
                        ExerciseVisual(name: name, group: group, size: g.size.width, corner: S.radius, animate: true)
                    }
                    .aspectRatio(1.5, contentMode: .fit)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(F.title).foregroundStyle(Theme.text)
                        if let g = group ?? ExerciseLibrary.group(for: name, custom: []) {
                            Text(g.title).font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Как записать").font(F.headline)
                            Text("Добавь упражнение и впиши подходы: сколько раз и с каким весом. Например, 3 подхода по 10 раз с 40 кг. Без веса — оставь вес пустым.")
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Или просто напиши тренеру: «\(name) 3×10 по 40 кг» — он сам всё запишет.")
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    SecondaryButton(title: "Спросить тренера про технику", icon: "bubble.left.and.text.bubble.right") {
                        AppNav.shared.coachDraft = "Как правильно делать «\(name)»? Коротко про технику и частые ошибки."
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { AppNav.shared.showCoach = true }
                    }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                if let onAdd {
                    PrimaryButton(title: "Добавить в тренировку", icon: "plus") { onAdd(); dismiss() }
                        .padding(.horizontal, S.page).padding(.vertical, S.s)
                        .background(Theme.bg)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}


// MARK: - Photo cache
// AsyncImage reloads every time a row scrolls back into view. This keeps decoded photos in memory,
// so lists of exercises scroll without flicker or repeated downloads.

final class ImageMemo {
    static let shared = ImageMemo()
    private let cache = NSCache<NSURL, UIImage>()

    init() {
        cache.countLimit = 400
        cache.totalCostLimit = 80 * 1024 * 1024
    }

    func cached(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }

    func load(_ url: URL) async -> UIImage? {
        if let i = cached(url) { return i }
        guard let (data, _) = try? await URLSession.shared.data(from: url), let img = UIImage(data: data) else { return nil }
        let ready = await img.byPreparingForDisplay() ?? img
        cache.setObject(ready, forKey: url as NSURL, cost: Int(ready.size.width * ready.size.height * ready.scale * ready.scale * 4))
        return ready
    }
}

struct CachedPhoto: View {
    var url: URL?
    @State private var image: UIImage?

    init(url: URL?) {
        self.url = url
        _image = State(initialValue: url.flatMap { ImageMemo.shared.cached($0) })
    }

    var body: some View {
        ZStack {
            Theme.card2
            if let image {
                Image(uiImage: image).resizable().scaledToFill().transition(.opacity)
            }
        }
        .task(id: url) {
            guard let url, image == nil else { return }
            let img = await ImageMemo.shared.load(url)
            withAnimation(.easeOut(duration: 0.2)) { image = img }
        }
    }
}
