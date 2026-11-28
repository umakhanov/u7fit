import SwiftUI

enum TrainPlace: String, Codable, CaseIterable, Identifiable {
    case gym, street, bar
    var id: String { rawValue }
    var title: String {
        switch self { case .gym: return L("Зал"); case .street: return L("Своё тело"); case .bar: return L("Турник") }
    }
}

/// Sections inside the «Турник» tab: pull-ups, muscle-ups, dips, hanging abs, static holds.
/// Floor work (push-ups, handstands, planche) lives in the bodyweight tab, grouped by muscle.
enum BarKind: String, CaseIterable, Identifiable {
    case pull, mu, dips, core, stat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pull: return L("Подтягивания")
        case .mu: return L("Выходы и подъёмы")
        case .dips: return L("Брусья")
        case .core: return L("Пресс на турнике")
        case .stat: return L("Статика и висы")
        }
    }
    var short: String {
        switch self {
        case .pull: return L("Подтягивания")
        case .mu: return L("Выходы")
        case .dips: return L("Брусья")
        case .core: return L("Пресс")
        case .stat: return L("Статика")
        }
    }
    var icon: String {
        switch self {
        case .pull, .mu: return "figure.climbing"
        case .dips: return "figure.strengthtraining.functional"
        case .core: return "figure.core.training"
        case .stat: return "figure.gymnastics"
        }
    }
}

enum MuscleGroup: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, biceps, triceps, forearms, traps, abs, quads, hamstrings, glutes, calves, cardio

    var id: String { rawValue }
    var title: String {
        switch self {
        case .chest: return L("Грудь")
        case .back: return L("Спина")
        case .shoulders: return L("Плечи")
        case .biceps: return L("Бицепс")
        case .triceps: return L("Трицепс")
        case .forearms: return L("Предплечья")
        case .traps: return L("Трапеции")
        case .abs: return L("Пресс / кор")
        case .quads: return L("Квадрицепс")
        case .hamstrings: return L("Бицепс бедра")
        case .glutes: return L("Ягодицы")
        case .calves: return L("Икры")
        case .cardio: return L("Кардио / взрывные")
        }
    }
    /// For workout names: «Спина и бицепс».
    var shortTitle: String {
        switch self {
        case .abs: return L("Пресс")
        case .hamstrings: return L("Бицепс бедра")
        case .cardio: return L("Кардио")
        default: return title
        }
    }
    var icon: String {
        switch self {
        case .chest, .shoulders, .triceps: return "figure.strengthtraining.traditional"
        case .back, .traps: return "figure.rower"
        case .biceps, .forearms: return "dumbbell.fill"
        case .abs: return "figure.core.training"
        case .quads, .hamstrings, .glutes: return "figure.strengthtraining.functional"
        case .calves: return "figure.step.training"
        case .cardio: return "figure.highintensity.intervaltraining"
        }
    }
    /// Hours to full recovery.
    var recoveryHours: Double {
        switch self {
        case .quads, .hamstrings, .glutes, .back: return 72
        case .cardio: return 24
        default: return 48
        }
    }
}

struct LibExercise: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var group: MuscleGroup
    var place: TrainPlace
}

enum ExerciseLibrary {
    static let all: [LibExercise] = {
        func g(_ n: String, _ m: MuscleGroup) -> LibExercise { LibExercise(name: n, group: m, place: .gym) }
        func s(_ n: String, _ m: MuscleGroup) -> LibExercise {
            LibExercise(name: n, group: m, place: ExerciseLibrary.barKind[n] != nil ? .bar : .street)
        }
        func b(_ n: String, _ m: MuscleGroup) -> LibExercise { s(n, m) }
        return [
            g("Жим лёжа", .chest), g("Жим гантелей лёжа", .chest), g("Жим на наклонной скамье", .chest),
            g("Жим гантелей на наклонной", .chest), g("Разведения гантелей", .chest), g("Сведения в кроссовере", .chest),
            g("Жим в тренажёре на грудь", .chest), g("Бабочка (пек-дек)", .chest),
            g("Становая тяга", .back), g("Тяга штанги в наклоне", .back), g("Тяга верхнего блока", .back),
            g("Тяга нижнего блока", .back), g("Тяга гантели одной рукой", .back), g("Тяга Т-грифа", .back),
            g("Пуловер в блоке", .back), g("Гиперэкстензия", .back),
            g("Жим стоя (армейский)", .shoulders), g("Жим гантелей сидя", .shoulders), g("Махи гантелями в стороны", .shoulders),
            g("Махи в наклоне", .shoulders), g("Тяга к подбородку", .shoulders), g("Face pull", .shoulders),
            g("Подъём штанги на бицепс", .biceps), g("Подъём гантелей на бицепс", .biceps), g("Молотки", .biceps),
            g("Сгибания на скамье Скотта", .biceps), g("Сгибания в блоке", .biceps),
            g("Французский жим", .triceps), g("Разгибания на блоке", .triceps), g("Жим узким хватом", .triceps),
            g("Разгибание из-за головы", .triceps),
            g("Шраги", .traps), g("Шраги с гантелями", .traps), g("Прогулка фермера", .forearms), g("Сгибания запястий", .forearms),
            g("Приседания со штангой", .quads), g("Фронтальные приседания", .quads), g("Жим ногами", .quads),
            g("Разгибания ног", .quads), g("Гакк-приседания", .quads), g("Выпады с гантелями", .quads),
            g("Болгарские сплит-приседания", .quads),
            g("Румынская тяга", .hamstrings), g("Сгибания ног лёжа", .hamstrings), g("Сгибания ног сидя", .hamstrings),
            g("Ягодичный мост со штангой", .glutes), g("Отведение ноги в кроссовере", .glutes), g("Разведение ног в тренажёре", .glutes),
            g("Подъёмы на носки стоя", .calves), g("Подъёмы на носки сидя", .calves),
            g("Скручивания на блоке", .abs), g("Подъём ног в висе", .abs), g("Планка", .abs), g("Русские скручивания", .abs),
            g("Беговая дорожка", .cardio), g("Велотренажёр", .cardio), g("Гребной тренажёр", .cardio), g("Эллипс", .cardio),

            s("Подтягивания", .back), s("Подтягивания широким хватом", .back), s("Австралийские подтягивания", .back),
            s("Подтягивания обратным хватом", .biceps), s("Выход силой", .back), s("Архер-подтягивания", .back),
            s("Отжимания", .chest), s("Отжимания с широкой постановкой", .chest), s("Отжимания на брусьях", .chest),
            s("Отжимания с хлопком", .chest), s("Отжимания в стойке на руках", .shoulders), s("Пайк-отжимания", .shoulders),
            s("Алмазные отжимания", .triceps), s("Обратные отжимания от скамьи", .triceps),
            s("Уголок (L-sit)", .abs), s("Подъём ног к перекладине", .abs), s("Скручивания", .abs), s("Планка на локтях", .abs),
            s("Передний вис", .back), s("Планш", .shoulders), s("Человек-флаг", .abs), s("Стойка на руках", .shoulders),
            s("Приседания", .quads), s("Пистолетик", .quads), s("Выпады", .quads), s("Зашагивания на тумбу", .quads),
            s("Ягодичный мост", .glutes), s("Подъёмы на носки", .calves),
            s("Берпи", .cardio), s("Прыжки на тумбу", .cardio), s("Выпрыгивания из приседа", .cardio),
            s("Скакалка", .cardio), s("Бег", .cardio), s("Спринт в горку", .cardio), s("Прыжок в длину", .cardio),

            // more for every muscle group
            g("Жим в Смите", .chest), g("Жим в Смите на наклонной", .chest), g("Жим лёжа на наклонной вниз", .chest),
            g("Жим гантелей на наклонной вниз", .chest), g("Жим лёжа широким хватом", .chest), g("Жим гантелей хватом молот", .chest),
            g("Жим в рычажном тренажёре", .chest), g("Жим в кроссовере стоя", .chest), g("Разведения на наклонной скамье", .chest),
            g("Сведения в кроссовере на наклонной", .chest), g("Сведения в кроссовере снизу вверх", .chest), g("Пуловер с гантелью", .chest),
            g("Отжимания на брусьях с весом", .chest), s("Отжимания с ногами на возвышении", .chest), s("Отжимания с упором на скамью", .chest),
            s("Отжимания на одной руке", .chest), s("Отжимания с переходом в боковую планку", .chest), s("Отжимания на кулаках", .chest),
            g("Тяга штанги обратным хватом", .back), g("Тяга Пендлея", .back), g("Становая тяга с плинтов", .back),
            g("Тяга в рычажном тренажёре", .back), g("Верхняя тяга в рычажном тренажёре", .back), g("Тяга верхнего блока узким хватом", .back),
            g("Тяга верхнего блока широким хватом", .back), g("Тяга верхнего блока обратным хватом", .back), g("Тяга нижнего блока одной рукой", .back),
            g("Тяга гантелей лёжа на наклонной", .back), g("Пуловер на блоке с канатом", .back), g("Подтягивания в гравитроне", .back),
            g("Становая тяга сумо", .back), s("Подтягивания нейтральным хватом", .back), s("Подтягивания с весом", .back),
            s("Негативные подтягивания", .back), s("Лазание по канату", .back), s("Супермен", .back),
            g("Жим Арнольда", .shoulders), g("Жим в тренажёре на плечи", .shoulders), g("Жим в Смите сидя", .shoulders),
            g("Жим штанги сидя", .shoulders), g("Подъём гантелей перед собой", .shoulders), g("Подъём блина перед собой", .shoulders),
            g("Махи в кроссовере в сторону", .shoulders), g("Тяга нижнего блока к подбородку", .shoulders), g("Обратные разведения в пек-деке", .shoulders),
            g("Махи лёжа на заднюю дельту", .shoulders), s("Ходьба на руках", .shoulders), g("Концентрированные сгибания", .biceps),
            g("Сгибания на наклонной скамье", .biceps), g("Молотки на наклонной скамье", .biceps), g("Сгибания с EZ-грифом", .biceps),
            g("Паучьи сгибания", .biceps), g("Сгибания в кроссовере над головой", .biceps), g("Молотки на блоке с канатом", .biceps),
            g("Сгибания Зоттмана", .biceps), g("Драг-сгибания", .biceps), g("Сгибания в тренажёре", .biceps),
            g("Обратные сгибания со штангой", .biceps), s("Подтягивания узким обратным хватом", .biceps), g("Разгибания с канатом", .triceps),
            g("Разгибания с канатом из-за головы", .triceps), g("Разгибания на блоке обратным хватом", .triceps), g("Разгибания одной рукой на блоке", .triceps),
            g("Разгибание гантели в наклоне", .triceps), g("Французский жим с гантелями", .triceps), g("Французский жим с EZ-грифом", .triceps),
            g("Жим Тейта", .triceps), g("Жим узким хватом в Смите", .triceps), g("Брусья в тренажёре", .triceps),
            s("Отжимания узким хватом", .triceps), s("Разгибания на перекладине", .triceps), g("Обратные сгибания запястий", .forearms),
            g("Сгибания запястий за спиной", .forearms), g("Сгибания запястий на блоке", .forearms), g("Обратные сгибания с гантелями", .forearms),
            g("Ролик для запястий", .forearms), g("Удержание блинов", .forearms), s("Вис на перекладине", .forearms),
            s("Вис на одной руке", .forearms), g("Шраги в Смите", .traps), g("Шраги в тренажёре", .traps),
            g("Шраги на блоке", .traps), g("Шраги со штангой за спиной", .traps), g("Приседания в Смите", .quads),
            g("Гоблет-приседания", .quads), g("Приседания с гантелями", .quads), g("Приседания на ящик", .quads),
            g("Приседания Зерчера", .quads), g("Сисси-приседания", .quads), g("Выпады со штангой", .quads),
            g("Выпады со штангой в ходьбе", .quads), g("Выпады в Смите", .quads), g("Жим ногами узкой постановкой", .quads),
            g("Зашагивания на скамью с гантелями", .quads), g("Сведение ног в тренажёре", .quads), g("Трастеры с гирей", .quads),
            s("Выпады назад", .quads), s("Выпады в прыжке", .quads), s("Сплит-приседания", .quads),
            s("Приседания на одной ноге к скамье", .quads), s("Стульчик у стены", .quads), g("Становая тяга на прямых ногах", .hamstrings),
            g("Румынская тяга с гантелями", .hamstrings), g("Доброе утро", .hamstrings), g("Сгибания ног стоя", .hamstrings),
            g("Глют-хам подъём", .hamstrings), g("Становая тяга на одной ноге с гирей", .hamstrings), s("Сгибания ног на фитболе", .hamstrings),
            s("Скандинавские сгибания", .hamstrings), g("Ягодичный мост со штангой на скамье", .glutes), g("Тяга каната между ног", .glutes),
            g("Махи гирей", .glutes), g("Гиперэкстензия на ягодицы", .glutes), g("Приседания плие с гантелью", .glutes),
            s("Ягодичный мост на одной ноге", .glutes), s("Подъём таза с паузой", .glutes), s("Махи ногой назад на четвереньках", .glutes),
            s("Пожарный гидрант", .glutes), g("Подъёмы на носки в Смите", .calves), g("Подъёмы на носки в жиме ногами", .calves),
            g("Ослиные подъёмы на носки", .calves), s("Подъёмы на носки на одной ноге", .calves), s("Прыжки на носках", .calves),
            g("Скручивания на наклонной скамье", .abs), g("Обратные скручивания на скамье", .abs), g("Ролик для пресса", .abs),
            g("Скручивания в тренажёре", .abs), g("Дровосек в кроссовере", .abs), g("Тяга блока снизу вверх по диагонали", .abs),
            g("Жим Паллофа", .abs), g("Подъём ног лёжа на скамье", .abs), g("Подъём коленей на брусьях", .abs),
            s("Подъём корпуса", .abs), s("Складной нож", .abs), s("Косые скручивания", .abs),
            s("Велосипед", .abs), s("Ножницы", .abs), s("Махи ногами лёжа", .abs),
            s("Скалолаз", .abs), s("Обратные скручивания", .abs), s("Мёртвый жук", .abs),
            s("Боковая планка", .abs), s("Подъём коленей в висе", .abs), s("Дракон-флаг", .abs),
            g("Степпер", .cardio), g("Лестница-эскалатор", .cardio), g("Велотренажёр лёжа", .cardio),
            g("Толкание саней", .cardio), g("Протяжка саней", .cardio), g("Канаты", .cardio),
            s("Звёздные прыжки", .cardio), s("Прыжки лягушкой", .cardio), s("Ползание медведем", .cardio),
            s("Гусеница", .cardio), s("Джампинг-джек", .cardio), s("Бег с высоким подниманием колен", .cardio),
            s("Бой с тенью", .cardio), s("Челночный бег", .cardio), s("Бег по лестнице", .cardio),

            // турник, брусья, отжимания
            g("Подъём штанги перед собой", .shoulders),
            g("Подъём перед собой в кроссовере", .shoulders),
            g("Подъём гантелей перед собой на наклонной", .shoulders),
            g("Махи гантелями сидя", .shoulders),
            g("Разведения на заднюю дельту в кроссовере", .shoulders),
            g("Жимовой швунг", .shoulders),
            g("Тяга гантелей в наклоне двумя руками", .back),
            g("Тяга Т-грифа лёжа", .back),
            g("Сгибания с гантелями поочерёдно", .biceps),
            g("Сгибания с гантелями сидя", .biceps),
            g("Сгибания на скамье Скотта в блоке", .biceps),
            g("Сгибания с EZ-грифом узким хватом", .biceps),
            g("Жим лёжа на полу", .chest),
            g("Жим гантелей лёжа на полу", .chest),
            g("Жим гантели одной рукой лёжа", .chest),
            g("Сведения в кроссовере одной рукой", .chest),
            g("Приседания со штангой над головой", .quads),
            g("Ягодичный мост со штангой на полу", .glutes),
            g("Жим гантелей стоя", .shoulders),
            g("Жим гантелей стоя нейтральным хватом", .shoulders),
            g("Жим гантели одной рукой стоя", .shoulders),
            g("Жим в кроссовере сидя", .shoulders),
            g("Тяга гантелей к подбородку", .shoulders),
            g("Тяга к подбородку в Смите", .shoulders),
            g("Разведения лёжа на скамье на заднюю дельту", .shoulders),
            g("Махи гантелями в стороны и вперёд", .shoulders),
            g("Жим Брэдфорда", .shoulders),
            g("Кубинский жим", .shoulders),
            g("Наружная ротация в кроссовере", .shoulders),
            g("Сведения в кроссовере лёжа на скамье", .chest),
            g("Разведения гантелей на наклонной вниз", .chest),
            g("Жим в тренажёре на наклонной", .chest),
            g("Жим в кроссовере на наклонной", .chest),
            g("Жим гантелей на наклонной нейтральным хватом", .chest),
            g("Пуловер со штангой", .chest),
            s("Отжимания от скамьи", .chest),
            g("Тяга верхнего блока одной рукой", .back),
            g("Тяга верхнего блока V-рукоятью", .back),
            g("Тяга штанги в наклоне в Смите", .back),
            g("Тяга штанги лёжа на скамье", .back),
            g("Тяга каната к лицу на заднюю дельту", .back),
            g("Тяга гири в наклоне", .back),
            g("Становая тяга с дефицитом", .back),
            g("Молотки поочерёдно", .biceps),
            g("Концентрированные сгибания стоя", .biceps),
            g("Сгибания в тренажёре Скотта", .biceps),
            g("Подъём штанги на бицепс широким хватом", .biceps),
            g("Подъём штанги на бицепс узким хватом", .biceps),
            g("Сгибания одной рукой в кроссовере", .biceps),
            g("Сгибания на верхнем блоке", .biceps),
            g("Сгибания гантели на скамье Скотта", .biceps),
            g("Обратные сгибания в кроссовере", .forearms),
            g("Разгибания на блоке с V-рукоятью", .triceps),
            g("Французский жим стоя", .triceps),
            g("Разгибание гантели из-за головы одной рукой", .triceps),
            g("Разгибания в тренажёре на трицепс", .triceps),
            g("JM-жим", .triceps),
            g("Жим гантелей узким хватом", .triceps),
            g("Разгибания лёжа на блоке", .triceps),
            g("Приседания со штангой широкой стойкой", .quads),
            g("Гакк-приседания со штангой", .quads),
            g("Зашагивания на скамью со штангой", .quads),
            g("Разгибание ноги одной ногой", .quads),
            g("Приседания с гирями у груди", .quads),
            g("Приседания со штангой до скамьи", .quads),
            g("Подъёмы на носки со штангой", .calves),
            g("Подъёмы на носки с гантелями", .calves),
            g("Подъёмы на носки сидя со штангой", .calves),
            g("Сведение ног в кроссовере", .glutes),
            g("Обратная гиперэкстензия", .glutes),
            g("Ягодичный мост в Смите", .glutes),
            g("Становая тяга на прямых ногах в Смите", .hamstrings),
            g("Гуд морнинг сидя", .hamstrings),
            s("Боковые скручивания", .abs),
            g("Наклоны в стороны с гантелью", .abs),
            g("Русские скручивания в кроссовере", .abs),
            s("Подтягивание коленей сидя на скамье", .abs),
            s("Скручивания с руками за головой", .abs),
            g("Ролик со штангой с колен", .abs),
            s("Локоть к колену", .abs),
            g("Турецкий подъём с гирей", .glutes),
            g("Рывок гири", .shoulders),
            g("Толчок двух гирь", .shoulders),
            g("Взятие гири на грудь", .glutes),
            g("Жим двух гирь стоя", .shoulders),
            g("Жим Арнольда с гирей", .shoulders),
            g("Взятие штанги на грудь", .quads),
            g("Взятие на грудь с виса", .quads),
            g("Рывок штанги с виса", .shoulders),
            g("Взятие и жим", .quads),
            s("Выпрыгивания с подтягиванием коленей", .quads),
            g("Сгибания запястий стоя с гантелями", .forearms),
            b("Подтягивания узким хватом", .back),
            b("Подтягивания за голову", .back),
            b("Подтягивания к груди", .back),
            b("Подтягивания разнохватом", .back),
            b("Подтягивания «печатная машинка»", .back),
            b("Подтягивания на одной руке", .back),
            b("Подтягивания с резинкой", .back),
            b("Лопаточные подтягивания", .back),
            b("Подтягивания с уголком", .back),
            b("Подтягивания с паузой наверху", .back),
            b("Взрывные подтягивания", .back),
            b("Подтягивания с хлопком", .back),
            b("Подтягивания на полотенце", .forearms),
            b("Подтягивания на кольцах", .back),
            b("Подтягивания коммандос", .back),
            b("Подтягивания в прыжке", .back),
            b("Киппинг-подтягивания", .back),
            b("Выход силой через кач", .back),
            b("Медленный выход силой", .back),
            b("Выход силой на одну руку", .back),
            b("Выход на кольцах", .back),
            b("Подъём переворотом", .back),
            b("Подъём разгибом", .back),
            b("Выход на одну с переворотом", .back),
            b("Солнышко", .back),
            b("Брусья на грудь (наклон вперёд)", .chest),
            b("Брусья на трицепс (корпус прямо)", .triceps),
            b("Брусья на кольцах", .triceps),
            b("Брусья с отягощением", .chest),
            b("Отжимания на турнике", .triceps),
            b("Корейские отжимания", .triceps),
            b("Негативные отжимания на брусьях", .chest),
            b("Брусья с паузой внизу", .chest),
            b("Взрывные отжимания на брусьях", .chest),
            b("Подъём ног на брусьях", .abs),
            b("Уголок на брусьях", .abs),
            b("Отжимания на кольцах", .chest),
            b("Взрывные отжимания", .chest),
            b("Отжимания с колен", .chest),
            b("Отжимания с паузой внизу", .chest),
            b("Отжимания архер", .chest),
            b("Отжимания Спайдермен", .chest),
            b("Отжимания на пальцах", .chest),
            b("Отжимания с хлопком за спиной", .chest),
            b("Псевдопланш-отжимания", .shoulders),
            b("Индийские отжимания", .chest),
            b("Отжимания с отягощением", .chest),
            b("Подъём коленей в висе с поворотом", .abs),
            b("Подъём прямых ног в висе до перекладины", .abs),
            b("Дворники на турнике", .abs),
            b("Уголок в висе", .abs),
            b("Задний вис", .back),
            b("Вис на перекладине с активными лопатками", .back),
            b("Стойка на руках у стены", .shoulders),
            b("Планш с поджатыми ногами", .shoulders),
            b("Передний вис с поджатыми ногами", .back)
        ]
    }()

    /// Which «Турник» section each bar exercise lives in.
    static let barKind: [String: BarKind] = [
        "Подтягивания": .pull,
        "Подтягивания широким хватом": .pull,
        "Подтягивания обратным хватом": .pull,
        "Подтягивания нейтральным хватом": .pull,
        "Подтягивания узким обратным хватом": .pull,
        "Архер-подтягивания": .pull,
        "Подтягивания с весом": .pull,
        "Негативные подтягивания": .pull,
        "Австралийские подтягивания": .pull,
        "Выход силой": .mu,
        "Отжимания на брусьях": .dips,
        "Разгибания на перекладине": .dips,
        "Подъём ног к перекладине": .core,
        "Подъём коленей в висе": .core,
        "Уголок (L-sit)": .core,
        "Передний вис": .stat,
        "Человек-флаг": .stat,
        "Вис на перекладине": .stat,
        "Вис на одной руке": .stat,
        "Подтягивания узким хватом": .pull,
        "Подтягивания за голову": .pull,
        "Подтягивания к груди": .pull,
        "Подтягивания разнохватом": .pull,
        "Подтягивания «печатная машинка»": .pull,
        "Подтягивания на одной руке": .pull,
        "Подтягивания с резинкой": .pull,
        "Лопаточные подтягивания": .pull,
        "Подтягивания с уголком": .pull,
        "Подтягивания с паузой наверху": .pull,
        "Взрывные подтягивания": .pull,
        "Подтягивания с хлопком": .pull,
        "Подтягивания на полотенце": .pull,
        "Подтягивания на кольцах": .pull,
        "Подтягивания коммандос": .pull,
        "Подтягивания в прыжке": .pull,
        "Киппинг-подтягивания": .pull,
        "Выход силой через кач": .mu,
        "Медленный выход силой": .mu,
        "Выход силой на одну руку": .mu,
        "Выход на кольцах": .mu,
        "Подъём переворотом": .mu,
        "Подъём разгибом": .mu,
        "Выход на одну с переворотом": .mu,
        "Солнышко": .mu,
        "Брусья на грудь (наклон вперёд)": .dips,
        "Брусья на трицепс (корпус прямо)": .dips,
        "Брусья на кольцах": .dips,
        "Брусья с отягощением": .dips,
        "Отжимания на турнике": .dips,
        "Корейские отжимания": .dips,
        "Негативные отжимания на брусьях": .dips,
        "Брусья с паузой внизу": .dips,
        "Взрывные отжимания на брусьях": .dips,
        "Подъём ног на брусьях": .dips,
        "Уголок на брусьях": .dips,
        "Отжимания на кольцах": .dips,
        "Подъём коленей в висе с поворотом": .core,
        "Подъём прямых ног в висе до перекладины": .core,
        "Дворники на турнике": .core,
        "Уголок в висе": .core,
        "Задний вис": .stat,
        "Вис на перекладине с активными лопатками": .stat,
        "Передний вис с поджатыми ногами": .stat
    ]

    /// Finds the muscle group for any exercise name (library, custom, or by keywords).
    static func group(for name: String, custom: [LibExercise]) -> MuscleGroup? {
        let n = Lang.canon(name).lowercased().trimmingCharacters(in: .whitespaces)
        if let e = (custom + all).first(where: { $0.name.lowercased() == n }) { return e.group }
        let keys: [(String, MuscleGroup)] = [("жим лёж", .chest), ("жим леж", .chest), ("грудь", .chest), ("отжим", .chest), ("развед", .chest),
                                              ("тяга", .back), ("подтяг", .back), ("спин", .back),
                                              ("плеч", .shoulders), ("мах", .shoulders), ("армейск", .shoulders),
                                              ("бицепс", .biceps), ("молот", .biceps), ("трицепс", .triceps), ("француз", .triceps),
                                              ("присед", .quads), ("выпад", .quads), ("жим ног", .quads), ("разгибания ног", .quads),
                                              ("сгибания ног", .hamstrings), ("ягод", .glutes), ("носк", .calves), ("икр", .calves),
                                              ("пресс", .abs), ("скруч", .abs), ("планк", .abs), ("бег", .cardio), ("кардио", .cardio)]
        return keys.first { n.contains($0.0) }?.1
    }
}

// MARK: - Picker (multi-select, Stance-like)

struct ExerciseLibraryPicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var onAdd: ([String]) -> Void

    @State private var place: TrainPlace = .gym
    @State private var query = ""
    @State private var group: MuscleGroup? = nil
    @State private var kind: BarKind? = nil
    @State private var selected: [String] = []
    @State private var showCustom = false
    @State private var info: LibExercise? = nil
    @FocusState private var searching: Bool

    private var custom: [LibExercise] { store.db.customExercises ?? [] }
    private var cleanQuery: String { query.lowercased().trimmingCharacters(in: .whitespaces) }

    private var items: [LibExercise] {
        let q = cleanQuery
        var seen = Set<String>()
        return (custom + ExerciseLibrary.all).filter { e in
            let fits = q.isEmpty
                ? (e.place == place && (place == .bar ? (kind == nil || kindOf(e) == kind) : (group == nil || e.group == group)))
                : (e.name.lowercased().contains(q) || e.name.loc.lowercased().contains(q))
            return fits && seen.insert(e.name.lowercased()).inserted
        }
    }

    private var groupsHere: [MuscleGroup] {
        let set = Set((custom + ExerciseLibrary.all).filter { $0.place == place }.map(\.group))
        return MuscleGroup.allCases.filter { set.contains($0) }
    }

    /// Custom exercises the user added in the «Турник» tab go to pull-ups unless the name says otherwise.
    private func kindOf(_ e: LibExercise) -> BarKind {
        if let k = ExerciseLibrary.barKind[e.name] { return k }
        let n = e.name.lowercased()
        if n.contains(L("выход")) || n.contains(L("подъём перевор")) || n.contains(L("подъем перевор")) { return .mu }
        if n.contains(L("брус")) { return .dips }
        if n.contains(L("отжим")) { return .dips }
        if n.contains(L("вис")) || n.contains(L("планш")) || n.contains(L("флаг")) || n.contains(L("стойк")) { return .stat }
        if n.contains(L("ног")) || n.contains(L("колен")) || n.contains(L("уголок")) { return .core }
        return .pull
    }

    private var barSections: [BarKind] {
        let set = Set(items.filter { $0.place == .bar }.map { kindOf($0) })
        return BarKind.allCases.filter { set.contains($0) }
    }
    private var useBarSections: Bool { cleanQuery.isEmpty && place == .bar }

    private var shownGroups: [MuscleGroup] {
        let set = Set(items.map(\.group))
        return MuscleGroup.allCases.filter { set.contains($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                        if items.isEmpty {
                            Text(cleanQuery.isEmpty ? L("Здесь пока пусто") : L("Такого в базе нет — создай своё, это быстро"))
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 14).padding(.horizontal, 4)
                        }
                        if useBarSections {
                            ForEach(barSections) { k in
                                sectionHeader(icon: k.icon, title: k.title, count: items.filter { kindOf($0) == k }.count)
                                ForEach(items.filter { kindOf($0) == k }) { e in row(e) }
                            }
                        } else {
                            ForEach(shownGroups) { g in
                                groupHeader(g)
                                ForEach(items.filter { $0.group == g }) { e in row(e) }
                            }
                        }
                        createCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.bg.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { filters }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .navigationTitle(L("Упражнения"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showCustom = true } label: { Label(L("Своё"), systemImage: "plus").labelStyle(.titleAndIcon) }
                        .fontWeight(.semibold)
                }
            }
            .sheet(item: $info) { e in
                ExerciseInfoSheet(name: e.name, group: e.group) {
                    if !selected.contains(e.name) { withAnimation { selected.append(e.name) } }
                }
            }
            .sheet(isPresented: $showCustom) {
                CustomExerciseSheet(initialName: query, place: place) { e in
                    var list = store.db.customExercises ?? []
                    list.removeAll { $0.name.lowercased() == e.name.lowercased() }
                    list.insert(e, at: 0)
                    store.db.customExercises = list
                    query = ""
                    withAnimation { if !selected.contains(e.name) { selected.append(e.name) } }
                }
            }
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    // MARK: search + filters (stay pinned while the list scrolls)

    private var filters: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text3)
                TextField(L("Найти упражнение"), text: $query)
                    .foregroundStyle(Theme.text)
                    .focused($searching)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Theme.text3)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(searching ? Theme.accent.opacity(0.6) : Theme.stroke, lineWidth: 1))

            if cleanQuery.isEmpty {
                HStack(spacing: 0) {
                    ForEach(TrainPlace.allCases) { p in
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.3)) { place = p; group = nil; kind = nil }
                        } label: {
                            Text(p.title).font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(Capsule().fill(place == p ? Theme.accent : Color.clear))
                                .foregroundStyle(place == p ? Theme.onAccent : Theme.text2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(Capsule().fill(Theme.card))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if place == .bar {
                            chip(L("Все"), active: kind == nil) { kind = nil }
                            ForEach(BarKind.allCases) { k in chip(k.short, active: kind == k) { kind = k } }
                        } else {
                            chip(L("Все"), active: group == nil) { group = nil }
                            ForEach(groupsHere) { g in chip(g.title, active: group == g) { group = g } }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8).padding(.bottom, 10)
        .background(Theme.bg.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 0.5) }
    }

    private func groupHeader(_ g: MuscleGroup) -> some View {
        sectionHeader(icon: g.icon, title: g.title, count: items.filter { $0.group == g }.count)
    }

    private func sectionHeader(icon: String, title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
            Text("\(count)").font(.caption.weight(.semibold)).foregroundStyle(Theme.text3)
            Spacer()
        }
        .padding(.top, 12).padding(.horizontal, 4)
    }

    // MARK: one exercise — the whole card is the button

    private func row(_ e: LibExercise) -> some View {
        let on = selected.contains(e.name)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 12) {
            ExerciseVisual(name: e.name, group: e.group, size: 60, corner: 14)
            VStack(alignment: .leading, spacing: 4) {
                Text(e.name.loc).font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Text(custom.contains(e) ? LF("Своё · {0}", "\(e.group.title)") : e.group.title)
                    .font(F.caption).foregroundStyle(on ? Theme.accent : Theme.text3)
            }
            Spacer(minLength: 4)
            Button { info = e } label: {
                Image(systemName: "info.circle").font(.system(size: 19)).foregroundStyle(Theme.text3)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ZStack {
                Circle().fill(on ? Theme.accent : Theme.accent.opacity(0.16))
                Image(systemName: on ? "checkmark" : "plus")
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(on ? Theme.onAccent : Theme.accent)
            }
            .frame(width: 42, height: 42)
        }
        .padding(10)
        .background(shape.fill(on ? Theme.accent.opacity(0.10) : Theme.card))
        .overlay(shape.stroke(on ? Theme.accent.opacity(0.7) : Theme.stroke, lineWidth: on ? 1.5 : 1))
        .contentShape(shape)
        .onTapGesture { toggle(e.name) }
    }

    private var createCard: some View {
        Button { haptic(); showCustom = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.accent)
                    .frame(width: 60, height: 60)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.accent.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                VStack(alignment: .leading, spacing: 4) {
                    Text(items.isEmpty && !cleanQuery.isEmpty ? LF("Создать «{0}»", "\(query.trimmingCharacters(in: .whitespaces))") : L("Нет нужного? Создай своё"))
                        .font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(L("Останется в твоей базе")).font(F.caption).foregroundStyle(Theme.text3)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                    .padding(.trailing, 6)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
    }

    // MARK: what is chosen + the one button that finishes

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if selected.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                    Text(L("Нажимай на упражнения, которые делал"))
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                }
                .frame(maxWidth: .infinity, minHeight: 54)
                .liquidGlass(in: Capsule())
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(selected, id: \.self) { name in
                            Button { toggle(name) } label: {
                                HStack(spacing: 6) {
                                    Text(name.loc).font(.caption.weight(.semibold)).lineLimit(1)
                                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.text3)
                                }
                                .padding(.horizontal, 11).frame(height: 30)
                                .foregroundStyle(Theme.text)
                                .liquidGlass(in: Capsule(), interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4).padding(.horizontal, 2)
                }
                GradientButton(title: LF("Добавить {0} {1}", "\(selected.count)", "\(word(selected.count))"), icon: "checkmark") {
                    onAdd(selected)
                    dismiss()
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
        .background(alignment: .bottom) {
            // soft fade so the list melts into the glass instead of a hard edge
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func toggle(_ name: String) {
        haptic()
        withAnimation(.spring(response: 0.25)) {
            if selected.contains(name) { selected.removeAll { $0 == name } } else { selected.append(name) }
        }
    }

    private func chip(_ t: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            withAnimation(.spring(response: 0.3)) { action() }
        } label: {
            Text(t).font(.caption.weight(.semibold))
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(Capsule().fill(active ? Theme.accent : Theme.card))
                .foregroundStyle(active ? Theme.onAccent : Theme.text2)
        }
        .buttonStyle(.plain)
    }

    private func word(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return L("упражнение") }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return L("упражнения") }
        return L("упражнений")
    }
}

struct CustomExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    var initialName: String
    @State var place: TrainPlace
    var onSave: (LibExercise) -> Void
    @State private var name = ""
    @State private var group: MuscleGroup = .chest

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Название"), text: $name).font(.headline)
                } header: {
                    FormHeader(L("Название"))
                } footer: {
                    Text(L("Упражнение появится в каталоге — только у тебя."))
                }
                .listRowBackground(Theme.card)
                Section(header: FormHeader(L("Где"))) {
                    Picker(L("Где"), selection: $place) {
                        ForEach(TrainPlace.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Theme.card)
                Section(header: FormHeader(L("Рабочая группа мышц"))) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                        ForEach(MuscleGroup.allCases) { g in
                            Button { haptic(); group = g } label: {
                                Text(g.title).font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(Capsule().fill(group == g ? Theme.accent : Theme.card2))
                                    .foregroundStyle(group == g ? Theme.onAccent : Theme.text2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listRowBackground(Theme.card)
                Section {
                    GradientButton(title: L("Сохранить упражнение"), icon: "checkmark") {
                        let n = name.trimmingCharacters(in: .whitespaces)
                        guard !n.isEmpty else { return }
                        onSave(LibExercise(name: n, group: group, place: place))
                        dismiss()
                    }
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .navigationTitle(L("Новое упражнение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } } }
            .onAppear { if name.isEmpty { name = initialName } }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Recovery

struct RecoveryCard: View {
    @EnvironmentObject var store: Store

    private struct Item: Identifiable {
        var id: MuscleGroup { group }
        let group: MuscleGroup
        let percent: Double
        let last: Date?
    }

    private var items: [Item] {
        var last: [MuscleGroup: Date] = [:]
        let custom = store.db.customExercises ?? []
        for w in store.db.workouts {
            for ex in w.exercises {
                if let g = ExerciseLibrary.group(for: ex.name, custom: custom), w.date > (last[g] ?? .distantPast) {
                    last[g] = w.date
                }
            }
            if w.exercises.isEmpty, [.run, .cycling, .swim, .cardio, .walk, .martial].contains(w.type), w.date > (last[.cardio] ?? .distantPast) {
                last[.cardio] = w.date
            }
        }
        let groups: [MuscleGroup] = [.chest, .back, .shoulders, .biceps, .triceps, .abs, .quads, .hamstrings, .glutes, .calves]
        return groups.map { g in
            guard let d = last[g] else { return Item(group: g, percent: 1, last: nil) }
            let h = Date().timeIntervalSince(d) / 3600
            return Item(group: g, percent: min(1, max(0, h / g.recoveryHours)), last: d)
        }
    }

    var body: some View {
        let all = items
        let recovering = all.filter { $0.percent < 0.99 }.sorted { $0.percent < $1.percent }
        let ready = all.filter { $0.percent >= 0.99 }
        let overall = all.isEmpty ? 1 : all.reduce(0) { $0 + $1.percent } / Double(all.count)
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                Text(L("Восстановление")).font(F.headline).foregroundStyle(Theme.text)
                HStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(Theme.card2, lineWidth: 10)
                        Circle().trim(from: 0, to: CGFloat(overall))
                            .stroke(color(overall), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(Int(overall * 100))%").font(F.number(22)).foregroundStyle(Theme.text)
                            Text(L("тело")).font(.caption2).foregroundStyle(Theme.text3)
                        }
                    }
                    .frame(width: 86, height: 86)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(recovering.isEmpty ? L("Готов на все 100") : L("Можно тренировать"))
                            .font(.headline).foregroundStyle(Theme.text)
                        Text(recovering.isEmpty
                             ? L("Все группы мышц восстановлены — выбирай любую тренировку.")
                             : L("Лучше сегодня: ") + ready.prefix(4).map { $0.group.title.lowercased() }.joined(separator: ", ") + ".")
                            .font(.caption).foregroundStyle(Theme.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if !recovering.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(recovering) { it in
                            let hoursLeft = max(0, (1 - it.percent) * it.group.recoveryHours)
                            VStack(spacing: 5) {
                                HStack {
                                    Text(it.group.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                    Spacer()
                                    Text(hoursLeft < 1 ? L("почти готово") : LF("ещё {0} ч", "\(Int(hoursLeft.rounded()))"))
                                        .font(.caption.weight(.semibold)).foregroundStyle(color(it.percent))
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Theme.card2)
                                        Capsule().fill(color(it.percent))
                                            .frame(width: max(6, geo.size.width * CGFloat(it.percent)))
                                    }
                                }
                                .frame(height: 5)
                            }
                        }
                    }
                }
                if !ready.isEmpty && !recovering.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ready) { it in
                                Label(it.group.title, systemImage: "checkmark")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Capsule().fill(Theme.good.opacity(0.14)))
                                    .foregroundStyle(Theme.good)
                            }
                        }
                    }
                }
            }
        }
    }

    private func color(_ p: Double) -> Color {
        if p >= 0.99 { return Theme.good }
        if p >= 0.5 { return Theme.fat }
        return Theme.bad
    }
}
