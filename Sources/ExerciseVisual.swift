import SwiftUI

/// Real photos of how an exercise is done (start and end position), hosted on our server.
/// Source: free-exercise-db (public domain / Unlicense).
enum ExercisePhotos {
    static let base = "https://umkh7.com/fit/ex/"
    static let map: [String: String] = [
        "Face pull": "Face_Pull",
        "JM-жим": "JM_Press",
        "Австралийские подтягивания": "Inverted_Row",
        "Алмазные отжимания": "Push-Ups_-_Close_Triceps_Position",
        "Архер-подтягивания": "Pullups",
        "Бабочка (пек-дек)": "Butterfly",
        "Бег": "Running_Treadmill",
        "Беговая дорожка": "Jogging_Treadmill",
        "Боковая планка": "Side_Bridge",
        "Боковые скручивания": "Oblique_Crunches_-_On_The_Floor",
        "Болгарские сплит-приседания": "Split_Squat_with_Dumbbells",
        "Брусья в тренажёре": "Dip_Machine",
        "Брусья на грудь (наклон вперёд)": "Dips_-_Chest_Version",
        "Брусья на кольцах": "Ring_Dips",
        "Брусья на трицепс (корпус прямо)": "Dips_-_Triceps_Version",
        "Брусья с отягощением": "Parallel_Bar_Dip",
        "Брусья с паузой внизу": "Dips_-_Chest_Version",
        "Велосипед": "Air_Bike",
        "Велотренажёр": "Bicycling_Stationary",
        "Велотренажёр лёжа": "Recumbent_Bike",
        "Верхняя тяга в рычажном тренажёре": "Leverage_High_Row",
        "Взрывные отжимания": "Plyo_Push-up",
        "Взрывные отжимания на брусьях": "Dips_-_Chest_Version",
        "Взрывные подтягивания": "Pullups",
        "Взятие гири на грудь": "One-Arm_Kettlebell_Clean",
        "Взятие и жим": "Clean_and_Press",
        "Взятие на грудь с виса": "Hang_Clean",
        "Взятие штанги на грудь": "Power_Clean",
        "Вис на одной руке": "One_Handed_Hang",
        "Выпады": "Bodyweight_Walking_Lunge",
        "Выпады в Смите": "Smith_Single-Leg_Split_Squat",
        "Выпады в прыжке": "Split_Jump",
        "Выпады назад": "Dumbbell_Rear_Lunge",
        "Выпады с гантелями": "Dumbbell_Lunges",
        "Выпады со штангой": "Barbell_Lunge",
        "Выпады со штангой в ходьбе": "Barbell_Walking_Lunge",
        "Выпрыгивания из приседа": "Freehand_Jump_Squat",
        "Выпрыгивания с подтягиванием коленей": "Knee_Tuck_Jump",
        "Выход на кольцах": "Muscle_Up",
        "Выход силой": "Muscle_Up",
        "Выход силой на одну руку": "Muscle_Up",
        "Выход силой через кач": "Kipping_Muscle_Up",
        "Гакк-приседания": "Hack_Squat",
        "Гакк-приседания со штангой": "Barbell_Hack_Squat",
        "Гиперэкстензия": "Hyperextensions_Back_Extensions",
        "Гиперэкстензия на ягодицы": "Hyperextensions_Back_Extensions",
        "Глют-хам подъём": "Glute_Ham_Raise",
        "Гоблет-приседания": "Goblet_Squat",
        "Гребной тренажёр": "Rowing_Stationary",
        "Гуд морнинг сидя": "Seated_Good_Mornings",
        "Гусеница": "Inchworm",
        "Доброе утро": "Good_Morning",
        "Драг-сгибания": "Drag_Curl",
        "Дровосек в кроссовере": "Standing_Cable_Wood_Chop",
        "Жим Арнольда": "Arnold_Dumbbell_Press",
        "Жим Арнольда с гирей": "Kettlebell_Arnold_Press",
        "Жим Брэдфорда": "Standing_Bradford_Press",
        "Жим Паллофа": "Pallof_Press",
        "Жим Тейта": "Tate_Press",
        "Жим в Смите": "Smith_Machine_Bench_Press",
        "Жим в Смите на наклонной": "Smith_Machine_Incline_Bench_Press",
        "Жим в Смите сидя": "Smith_Machine_Overhead_Shoulder_Press",
        "Жим в кроссовере на наклонной": "Incline_Cable_Chest_Press",
        "Жим в кроссовере сидя": "Seated_Cable_Shoulder_Press",
        "Жим в кроссовере стоя": "Cable_Chest_Press",
        "Жим в рычажном тренажёре": "Leverage_Chest_Press",
        "Жим в тренажёре на грудь": "Machine_Bench_Press",
        "Жим в тренажёре на наклонной": "Leverage_Incline_Chest_Press",
        "Жим в тренажёре на плечи": "Machine_Shoulder_Military_Press",
        "Жим гантелей лёжа": "Dumbbell_Bench_Press",
        "Жим гантелей лёжа на полу": "Dumbbell_Floor_Press",
        "Жим гантелей на наклонной": "Incline_Dumbbell_Press",
        "Жим гантелей на наклонной вниз": "Decline_Dumbbell_Bench_Press",
        "Жим гантелей на наклонной нейтральным хватом": "Incline_Dumbbell_Bench_With_Palms_Facing_In",
        "Жим гантелей сидя": "Seated_Dumbbell_Press",
        "Жим гантелей стоя": "Standing_Dumbbell_Press",
        "Жим гантелей стоя нейтральным хватом": "Standing_Palms-In_Dumbbell_Press",
        "Жим гантелей узким хватом": "Close-Grip_Dumbbell_Press",
        "Жим гантелей хватом молот": "Dumbbell_Bench_Press_with_Neutral_Grip",
        "Жим гантели одной рукой лёжа": "One_Arm_Dumbbell_Bench_Press",
        "Жим гантели одной рукой стоя": "Dumbbell_One-Arm_Shoulder_Press",
        "Жим двух гирь стоя": "Two-Arm_Kettlebell_Military_Press",
        "Жим лёжа": "Barbell_Bench_Press_-_Medium_Grip",
        "Жим лёжа на наклонной вниз": "Decline_Barbell_Bench_Press",
        "Жим лёжа на полу": "Floor_Press",
        "Жим лёжа широким хватом": "Wide-Grip_Barbell_Bench_Press",
        "Жим на наклонной скамье": "Barbell_Incline_Bench_Press_-_Medium_Grip",
        "Жим ногами": "Leg_Press",
        "Жим ногами узкой постановкой": "Narrow_Stance_Leg_Press",
        "Жим стоя": "Standing_Military_Press",
        "Жим стоя (армейский)": "Standing_Military_Press",
        "Жим узким хватом": "Close-Grip_Barbell_Bench_Press",
        "Жим узким хватом в Смите": "Smith_Machine_Close-Grip_Bench_Press",
        "Жим штанги сидя": "Seated_Barbell_Military_Press",
        "Жимовой швунг": "Push_Press",
        "Зашагивания на скамью с гантелями": "Dumbbell_Step_Ups",
        "Зашагивания на скамью со штангой": "Barbell_Step_Ups",
        "Зашагивания на тумбу": "Dumbbell_Step_Ups",
        "Звёздные прыжки": "Star_Jump",
        "Канаты": "Battling_Ropes",
        "Киппинг-подтягивания": "Pullups",
        "Концентрированные сгибания": "Concentration_Curls",
        "Концентрированные сгибания стоя": "Standing_Concentration_Curl",
        "Косые скручивания": "Oblique_Crunches",
        "Кубинский жим": "Cuban_Press",
        "Лазание по канату": "Rope_Climb",
        "Лестница-эскалатор": "Step_Mill",
        "Локоть к колену": "Elbow_to_Knee",
        "Лопаточные подтягивания": "Scapular_Pull-Up",
        "Махи в кроссовере в сторону": "Cable_Seated_Lateral_Raise",
        "Махи в наклоне": "Seated_Bent-Over_Rear_Delt_Raise",
        "Махи гантелями в стороны": "Side_Lateral_Raise",
        "Махи гантелями в стороны и вперёд": "Side_Laterals_to_Front_Raise",
        "Махи гантелями сидя": "Seated_Side_Lateral_Raise",
        "Махи гирей": "One-Arm_Kettlebell_Swings",
        "Махи лёжа на заднюю дельту": "Dumbbell_Lying_Rear_Lateral_Raise",
        "Махи ногами лёжа": "Flutter_Kicks",
        "Махи ногой назад на четвереньках": "Glute_Kickback",
        "Медленный выход силой": "Muscle_Up",
        "Молотки": "Hammer_Curls",
        "Молотки на блоке с канатом": "Cable_Hammer_Curls_-_Rope_Attachment",
        "Молотки на наклонной скамье": "Incline_Hammer_Curls",
        "Молотки поочерёдно": "Alternate_Hammer_Curl",
        "Мёртвый жук": "Dead_Bug",
        "Наклоны в стороны с гантелью": "Dumbbell_Side_Bend",
        "Наружная ротация в кроссовере": "External_Rotation_with_Cable",
        "Негативные отжимания на брусьях": "Dips_-_Chest_Version",
        "Негативные подтягивания": "Pullups",
        "Ножницы": "Scissor_Kick",
        "Обратная гиперэкстензия": "Reverse_Hyperextension",
        "Обратные отжимания от скамьи": "Bench_Dips",
        "Обратные разведения в пек-деке": "Reverse_Machine_Flyes",
        "Обратные сгибания в кроссовере": "Reverse_Cable_Curl",
        "Обратные сгибания запястий": "Palms-Down_Wrist_Curl_Over_A_Bench",
        "Обратные сгибания с гантелями": "Standing_Dumbbell_Reverse_Curl",
        "Обратные сгибания со штангой": "Reverse_Barbell_Curl",
        "Обратные скручивания": "Reverse_Crunch",
        "Обратные скручивания на скамье": "Decline_Reverse_Crunch",
        "Ослиные подъёмы на носки": "Donkey_Calf_Raises",
        "Отведение ноги в кроссовере": "One-Legged_Cable_Kickback",
        "Отжимания": "Pushups",
        "Отжимания Спайдермен": "Pushups",
        "Отжимания архер": "Push-Up_Wide",
        "Отжимания в стойке на руках": "Handstand_Push-Ups",
        "Отжимания на брусьях": "Dips_-_Chest_Version",
        "Отжимания на брусьях с весом": "Dips_-_Chest_Version",
        "Отжимания на кольцах": "Suspended_Push-Up",
        "Отжимания на одной руке": "Single-Arm_Push-Up",
        "Отжимания на пальцах": "Pushups",
        "Отжимания от скамьи": "Incline_Push-Up_Medium",
        "Отжимания с колен": "Pushups",
        "Отжимания с ногами на возвышении": "Decline_Push-Up",
        "Отжимания с отягощением": "Pushups",
        "Отжимания с паузой внизу": "Pushups",
        "Отжимания с переходом в боковую планку": "Push_Up_to_Side_Plank",
        "Отжимания с упором на скамью": "Incline_Push-Up",
        "Отжимания с хлопком": "Plyo_Push-up",
        "Отжимания с хлопком за спиной": "Plyo_Push-up",
        "Отжимания с широкой постановкой": "Push-Up_Wide",
        "Отжимания узким хватом": "Push-Ups_-_Close_Triceps_Position",
        "Паучьи сгибания": "Spider_Curl",
        "Пистолетик": "Kettlebell_Pistol_Squat",
        "Планка": "Plank",
        "Планка на локтях": "Plank",
        "Подтягивание коленей сидя на скамье": "Seated_Flat_Bench_Leg_Pull-In",
        "Подтягивания": "Pullups",
        "Подтягивания «печатная машинка»": "Side_To_Side_Chins",
        "Подтягивания в гравитроне": "Band_Assisted_Pull-Up",
        "Подтягивания в прыжке": "Pullups",
        "Подтягивания за голову": "Wide-Grip_Rear_Pull-Up",
        "Подтягивания к груди": "Gironda_Sternum_Chins",
        "Подтягивания коммандос": "Mixed_Grip_Chin",
        "Подтягивания на кольцах": "Pullups",
        "Подтягивания на одной руке": "One_Arm_Chin-Up",
        "Подтягивания нейтральным хватом": "V-Bar_Pullup",
        "Подтягивания обратным хватом": "Chin-Up",
        "Подтягивания разнохватом": "Mixed_Grip_Chin",
        "Подтягивания с весом": "Weighted_Pull_Ups",
        "Подтягивания с паузой наверху": "Pullups",
        "Подтягивания с резинкой": "Band_Assisted_Pull-Up",
        "Подтягивания с уголком": "Pullups",
        "Подтягивания с хлопком": "Pullups",
        "Подтягивания узким обратным хватом": "Chin-Up",
        "Подтягивания узким хватом": "V-Bar_Pullup",
        "Подтягивания широким хватом": "Pullups",
        "Подъём блина перед собой": "Front_Plate_Raise",
        "Подъём гантелей на бицепс": "Dumbbell_Bicep_Curl",
        "Подъём гантелей перед собой": "Front_Dumbbell_Raise",
        "Подъём гантелей перед собой на наклонной": "Front_Incline_Dumbbell_Raise",
        "Подъём коленей в висе": "Hanging_Leg_Raise",
        "Подъём коленей в висе с поворотом": "Hanging_Leg_Raise",
        "Подъём коленей на брусьях": "Knee_Hip_Raise_On_Parallel_Bars",
        "Подъём корпуса": "Sit-Up",
        "Подъём на бицепс": "Barbell_Curl",
        "Подъём ног в висе": "Hanging_Leg_Raise",
        "Подъём ног к перекладине": "Hanging_Leg_Raise",
        "Подъём ног лёжа на скамье": "Flat_Bench_Lying_Leg_Raise",
        "Подъём ног на брусьях": "Knee_Hip_Raise_On_Parallel_Bars",
        "Подъём перед собой в кроссовере": "Front_Cable_Raise",
        "Подъём прямых ног в висе до перекладины": "Hanging_Pike",
        "Подъём таза с паузой": "Butt_Lift_Bridge",
        "Подъём штанги на бицепс": "Barbell_Curl",
        "Подъём штанги на бицепс узким хватом": "Close-Grip_Standing_Barbell_Curl",
        "Подъём штанги на бицепс широким хватом": "Wide-Grip_Standing_Barbell_Curl",
        "Подъём штанги перед собой": "Standing_Front_Barbell_Raise_Over_Head",
        "Подъёмы на носки": "Standing_Calf_Raises",
        "Подъёмы на носки в Смите": "Smith_Machine_Calf_Raise",
        "Подъёмы на носки в жиме ногами": "Calf_Press_On_The_Leg_Press_Machine",
        "Подъёмы на носки на одной ноге": "Calf_Raise_On_A_Dumbbell",
        "Подъёмы на носки с гантелями": "Standing_Dumbbell_Calf_Raise",
        "Подъёмы на носки сидя": "Seated_Calf_Raise",
        "Подъёмы на носки сидя со штангой": "Barbell_Seated_Calf_Raise",
        "Подъёмы на носки со штангой": "Standing_Barbell_Calf_Raise",
        "Подъёмы на носки стоя": "Standing_Calf_Raises",
        "Приседания": "Bodyweight_Squat",
        "Приседания Зерчера": "Zercher_Squats",
        "Приседания в Смите": "Smith_Machine_Squat",
        "Приседания на одной ноге к скамье": "Single-Leg_High_Box_Squat",
        "Приседания на ящик": "Box_Squat",
        "Приседания плие с гантелью": "Plie_Dumbbell_Squat",
        "Приседания с гантелями": "Dumbbell_Squat",
        "Приседания с гирями у груди": "Front_Squats_With_Two_Kettlebells",
        "Приседания со штангой": "Barbell_Squat",
        "Приседания со штангой до скамьи": "Barbell_Squat_To_A_Bench",
        "Приседания со штангой над головой": "Overhead_Squat",
        "Приседания со штангой широкой стойкой": "Wide_Stance_Barbell_Squat",
        "Прогулка фермера": "Farmers_Walk",
        "Протяжка саней": "Sled_Drag_-_Harness",
        "Прыжки лягушкой": "Frog_Hops",
        "Прыжки на тумбу": "Front_Box_Jump",
        "Прыжок в длину": "Standing_Long_Jump",
        "Пуловер в блоке": "Straight-Arm_Pulldown",
        "Пуловер на блоке с канатом": "Rope_Straight-Arm_Pulldown",
        "Пуловер с гантелью": "Straight-Arm_Dumbbell_Pullover",
        "Пуловер со штангой": "Bent-Arm_Barbell_Pullover",
        "Разведение ног в тренажёре": "Thigh_Abductor",
        "Разведения гантелей": "Dumbbell_Flyes",
        "Разведения гантелей на наклонной вниз": "Decline_Dumbbell_Flyes",
        "Разведения лёжа на скамье на заднюю дельту": "Reverse_Flyes",
        "Разведения на заднюю дельту в кроссовере": "Cable_Rear_Delt_Fly",
        "Разведения на наклонной скамье": "Incline_Dumbbell_Flyes",
        "Разгибание гантели в наклоне": "Tricep_Dumbbell_Kickback",
        "Разгибание гантели из-за головы одной рукой": "Standing_One-Arm_Dumbbell_Triceps_Extension",
        "Разгибание из-за головы": "Standing_Dumbbell_Triceps_Extension",
        "Разгибание ноги одной ногой": "Single-Leg_Leg_Extension",
        "Разгибания в тренажёре на трицепс": "Machine_Triceps_Extension",
        "Разгибания лёжа на блоке": "Cable_Lying_Triceps_Extension",
        "Разгибания на блоке": "Triceps_Pushdown",
        "Разгибания на блоке обратным хватом": "Reverse_Grip_Triceps_Pushdown",
        "Разгибания на блоке с V-рукоятью": "Triceps_Pushdown_-_V-Bar_Attachment",
        "Разгибания на перекладине": "Body_Tricep_Press",
        "Разгибания ног": "Leg_Extensions",
        "Разгибания одной рукой на блоке": "Cable_One_Arm_Tricep_Extension",
        "Разгибания с канатом": "Triceps_Pushdown_-_Rope_Attachment",
        "Разгибания с канатом из-за головы": "Cable_Rope_Overhead_Triceps_Extension",
        "Ролик для запястий": "Wrist_Roller",
        "Ролик для пресса": "Ab_Roller",
        "Ролик со штангой с колен": "Barbell_Ab_Rollout_-_On_Knees",
        "Румынская тяга": "Romanian_Deadlift",
        "Румынская тяга с гантелями": "Stiff-Legged_Dumbbell_Deadlift",
        "Русские скручивания": "Russian_Twist",
        "Русские скручивания в кроссовере": "Cable_Russian_Twists",
        "Рывок гири": "One-Arm_Kettlebell_Snatch",
        "Рывок штанги с виса": "Hang_Snatch",
        "Сведение ног в кроссовере": "Cable_Hip_Adduction",
        "Сведение ног в тренажёре": "Thigh_Adductor",
        "Сведения в кроссовере": "Cable_Crossover",
        "Сведения в кроссовере лёжа на скамье": "Flat_Bench_Cable_Flyes",
        "Сведения в кроссовере на наклонной": "Incline_Cable_Flye",
        "Сведения в кроссовере одной рукой": "Single-Arm_Cable_Crossover",
        "Сведения в кроссовере снизу вверх": "Low_Cable_Crossover",
        "Сгибания Зоттмана": "Zottman_Curl",
        "Сгибания в блоке": "Standing_Biceps_Cable_Curl",
        "Сгибания в кроссовере над головой": "Overhead_Cable_Curl",
        "Сгибания в тренажёре": "Machine_Bicep_Curl",
        "Сгибания в тренажёре Скотта": "Machine_Preacher_Curls",
        "Сгибания гантели на скамье Скотта": "One_Arm_Dumbbell_Preacher_Curl",
        "Сгибания запястий": "Palms-Up_Barbell_Wrist_Curl_Over_A_Bench",
        "Сгибания запястий стоя с гантелями": "Seated_Dumbbell_Palms-Up_Wrist_Curl",
        "Сгибания запястий за спиной": "Standing_Palms-Up_Barbell_Behind_The_Back_Wrist_Curl",
        "Сгибания запястий на блоке": "Cable_Wrist_Curl",
        "Сгибания на верхнем блоке": "High_Cable_Curls",
        "Сгибания на наклонной скамье": "Incline_Dumbbell_Curl",
        "Сгибания на скамье Скотта": "Preacher_Curl",
        "Сгибания на скамье Скотта в блоке": "Cable_Preacher_Curl",
        "Сгибания ног": "Lying_Leg_Curls",
        "Сгибания ног лёжа": "Lying_Leg_Curls",
        "Сгибания ног на фитболе": "Ball_Leg_Curl",
        "Сгибания ног сидя": "Seated_Leg_Curl",
        "Сгибания ног стоя": "Standing_Leg_Curl",
        "Сгибания одной рукой в кроссовере": "Standing_One-Arm_Cable_Curl",
        "Сгибания с EZ-грифом": "EZ-Bar_Curl",
        "Сгибания с EZ-грифом узким хватом": "Close-Grip_EZ_Bar_Curl",
        "Сгибания с гантелями поочерёдно": "Dumbbell_Alternate_Bicep_Curl",
        "Сгибания с гантелями сидя": "Seated_Dumbbell_Curl",
        "Сисси-приседания": "Weighted_Sissy_Squat",
        "Скакалка": "Rope_Jumping",
        "Скалолаз": "Mountain_Climbers",
        "Скандинавские сгибания": "Natural_Glute_Ham_Raise",
        "Складной нож": "Jackknife_Sit-Up",
        "Скручивания": "Crunches",
        "Скручивания в тренажёре": "Ab_Crunch_Machine",
        "Скручивания на блоке": "Cable_Crunch",
        "Скручивания на наклонной скамье": "Decline_Crunch",
        "Скручивания с руками за головой": "Crunch_-_Hands_Overhead",
        "Сплит-приседания": "Split_Squats",
        "Спринт в горку": "Wind_Sprints",
        "Становая тяга": "Barbell_Deadlift",
        "Становая тяга на одной ноге с гирей": "Kettlebell_One-Legged_Deadlift",
        "Становая тяга на прямых ногах": "Stiff-Legged_Barbell_Deadlift",
        "Становая тяга на прямых ногах в Смите": "Smith_Machine_Stiff-Legged_Deadlift",
        "Становая тяга с дефицитом": "Deficit_Deadlift",
        "Становая тяга с плинтов": "Rack_Pulls",
        "Становая тяга сумо": "Sumo_Deadlift",
        "Степпер": "Stairmaster",
        "Стойка на руках": "Handstand_Push-Ups",
        "Стойка на руках у стены": "Handstand_Push-Ups",
        "Супермен": "Superman",
        "Толкание саней": "Sled_Push",
        "Толчок двух гирь": "Two-Arm_Kettlebell_Jerk",
        "Трастеры с гирей": "Kettlebell_Thruster",
        "Турецкий подъём с гирей": "Kettlebell_Turkish_Get-Up_Squat_style",
        "Тяга Пендлея": "Bent_Over_Barbell_Row",
        "Тяга Т-грифа": "T-Bar_Row_with_Handle",
        "Тяга Т-грифа лёжа": "Lying_T-Bar_Row",
        "Тяга блока снизу вверх по диагонали": "Standing_Cable_Lift",
        "Тяга в рычажном тренажёре": "Leverage_Iso_Row",
        "Тяга верхнего блока": "Wide-Grip_Lat_Pulldown",
        "Тяга верхнего блока V-рукоятью": "V-Bar_Pulldown",
        "Тяга верхнего блока обратным хватом": "Underhand_Cable_Pulldowns",
        "Тяга верхнего блока одной рукой": "One_Arm_Lat_Pulldown",
        "Тяга верхнего блока узким хватом": "Close-Grip_Front_Lat_Pulldown",
        "Тяга верхнего блока широким хватом": "Wide-Grip_Lat_Pulldown",
        "Тяга гантелей в наклоне двумя руками": "Bent_Over_Two-Dumbbell_Row",
        "Тяга гантелей к подбородку": "Standing_Dumbbell_Upright_Row",
        "Тяга гантелей лёжа на наклонной": "Dumbbell_Incline_Row",
        "Тяга гантели одной рукой": "One-Arm_Dumbbell_Row",
        "Тяга гири в наклоне": "One-Arm_Kettlebell_Row",
        "Тяга к подбородку": "Upright_Barbell_Row",
        "Тяга к подбородку в Смите": "Smith_Machine_Upright_Row",
        "Тяга каната к лицу на заднюю дельту": "Cable_Rope_Rear-Delt_Rows",
        "Тяга каната между ног": "Pull_Through",
        "Тяга нижнего блока": "Seated_Cable_Rows",
        "Тяга нижнего блока к подбородку": "Upright_Cable_Row",
        "Тяга нижнего блока одной рукой": "Seated_One-arm_Cable_Pulley_Rows",
        "Тяга штанги в наклоне": "Bent_Over_Barbell_Row",
        "Тяга штанги в наклоне в Смите": "Smith_Machine_Bent_Over_Row",
        "Тяга штанги лёжа на скамье": "Lying_Cambered_Barbell_Row",
        "Тяга штанги обратным хватом": "Reverse_Grip_Bent-Over_Rows",
        "Уголок на брусьях": "Knee_Hip_Raise_On_Parallel_Bars",
        "Удержание блинов": "Plate_Pinch",
        "Французский жим": "Lying_Triceps_Press",
        "Французский жим с EZ-грифом": "EZ-Bar_Skullcrusher",
        "Французский жим с гантелями": "Lying_Dumbbell_Tricep_Extension",
        "Французский жим стоя": "Standing_Overhead_Barbell_Triceps_Extension",
        "Фронтальные приседания": "Front_Barbell_Squat",
        "Шраги": "Barbell_Shrug",
        "Шраги в Смите": "Smith_Machine_Behind_the_Back_Shrug",
        "Шраги в тренажёре": "Leverage_Shrug",
        "Шраги на блоке": "Cable_Shrugs",
        "Шраги с гантелями": "Dumbbell_Shrug",
        "Шраги со штангой за спиной": "Barbell_Shrug_Behind_The_Back",
        "Эллипс": "Elliptical_Trainer",
        "Ягодичный мост": "Butt_Lift_Bridge",
        "Ягодичный мост в Смите": "Smith_Machine_Hip_Raise",
        "Ягодичный мост на одной ноге": "Single_Leg_Glute_Bridge",
        "Ягодичный мост со штангой": "Barbell_Hip_Thrust",
        "Ягодичный мост со штангой на полу": "Barbell_Glute_Bridge",
        "Ягодичный мост со штангой на скамье": "Barbell_Hip_Thrust"
    ]

    static func id(for name: String) -> String? {
        let n = Lang.canon(name).trimmingCharacters(in: .whitespaces)
        if let id = map[n] { return id }
        // exact name only: borrowing a photo by partial name showed wrong exercises (e.g. «Челночный бег» → treadmill)
        let low = n.lowercased()
        return map.first { $0.key.lowercased() == low }?.value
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
                        Text(name.loc).font(F.title).foregroundStyle(Theme.text)
                        if let g = group ?? ExerciseLibrary.group(for: name, custom: []) {
                            Text(g.title).font(F.sub).foregroundStyle(Theme.text2)
                        }
                    }
                    ExerciseProgressCard(name: name)
                    ExerciseHistoryCard(name: name)
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Как записать")).font(F.headline)
                            Text(L("Добавь упражнение и впиши подходы: сколько раз и с каким весом. Например, 3 подхода по 10 раз с 40 кг. Без веса — оставь вес пустым."))
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(LF("Или просто напиши тренеру: «{0} 3×10 по 40 кг» — он сам всё запишет.", "\(name)"))
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    SecondaryButton(title: L("Спросить тренера про технику"), icon: "bubble.left.and.text.bubble.right") {
                        AppNav.shared.coachDraft = LF("Как правильно делать «{0}»? Коротко про технику и частые ошибки.", "\(name)")
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { AppNav.shared.showCoach = true }
                    }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                if let onAdd {
                    PrimaryButton(title: L("Добавить в тренировку"), icon: "plus") { onAdd(); dismiss() }
                        .padding(.horizontal, S.page).padding(.vertical, S.s)
                        .background(Theme.bg)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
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

    private var running: [URL: Task<UIImage?, Never>] = [:]
    private let lock = NSLock()

    /// One download per photo even if many rows ask at once. The download is not tied to the row,
    /// so scrolling fast never leaves an empty square: the picture lands as soon as it arrives.
    func load(_ url: URL) async -> UIImage? {
        if let i = cached(url) { return i }
        lock.lock()
        let task: Task<UIImage?, Never>
        if let t = running[url] { task = t } else {
            task = Task.detached(priority: .userInitiated) { [weak self] in
                var img: UIImage? = nil
                for attempt in 0..<3 where img == nil {
                    if attempt > 0 { try? await Task.sleep(nanoseconds: UInt64(attempt) * 700_000_000) }
                    var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
                    req.setValue("image/jpeg", forHTTPHeaderField: "Accept")
                    if let (data, resp) = try? await URLSession.shared.data(for: req),
                       (resp as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                       let raw = UIImage(data: data) {
                        img = await raw.byPreparingForDisplay() ?? raw
                    }
                }
                if let img { self?.store(img, url) }
                self?.finish(url)
                return img
            }
            running[url] = task
        }
        lock.unlock()
        return await task.value
    }

    private func store(_ img: UIImage, _ url: URL) {
        cache.setObject(img, forKey: url as NSURL, cost: Int(img.size.width * img.size.height * img.scale * img.scale * 4))
    }
    private func finish(_ url: URL) { lock.lock(); running[url] = nil; lock.unlock() }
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
            if let img { withAnimation(.easeOut(duration: 0.2)) { image = img } }
        }
    }
}


// MARK: - Exercise card with logging (opened from the coach's plan)

struct ExerciseLogSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var name: String
    var detail: String? = nil
    var plannedSets: Int? = nil
    var plannedReps: String? = nil
    var rest: String? = nil

    @State private var sets: [WorkoutSet] = []
    @State private var saved = false
    @State private var loaded = false
    @State private var question: String? = nil

    private var group: MuscleGroup? { ExerciseLibrary.group(for: name, custom: store.db.customExercises ?? []) }
    private var mode: SetMode { SetMode.of(name, custom: store.db.customExercises ?? []) }

    private var planLine: String? {
        guard let n = plannedSets, n > 0 else { return nil }
        var t = LF("План тренера: {0} × {1}", "\(n)", "\(plannedReps ?? "—")")
        if let r = rest, !r.isEmpty { t += LF(" · отдых {0}", "\(r)") }
        return t
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    GeometryReader { g in
                        ExerciseVisual(name: name, group: group, size: g.size.width, corner: S.radius, animate: true)
                    }
                    .aspectRatio(1.5, contentMode: .fit)

                    VStack(alignment: .leading, spacing: 6) {
                        if let g = group { Eyebrow(g.title, color: Theme.accent) }
                        Text(name.loc).font(F.title).foregroundStyle(Theme.text)
                        if let planLine { Text(planLine).font(F.sub.weight(.semibold)).foregroundStyle(Theme.text) }
                        if let d = detail, !d.isEmpty {
                            Text(d).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                        }
                        Text(L("На фото — начало и конец движения, они сменяют друг друга."))
                            .font(F.caption).foregroundStyle(Theme.text3)
                    }

                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Eyebrow(L("Записать подходы"))
                                Spacer()
                                if let last = store.lastSets(for: name), !last.isEmpty {
                                    Text(LF("в прошлый раз {0}", "\(SetFormat.summary(last, mode))"))
                                        .font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                                }
                            }
                            SetColumns(mode: mode, repsWidth: 66, weightWidth: 78, name: name)
                            ForEach($sets) { $s in
                                HStack(spacing: 10) {
                                    Text("\((sets.firstIndex(where: { $0.id == s.id }) ?? 0) + 1)").font(.caption.weight(.bold))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Theme.card2))
                                    SetFields(mode: mode, set: $s, bodyWeight: store.currentWeight,
                                              wholeBody: SetMode.liftsWholeBody(name), repsWidth: 66, weightWidth: 78, vPad: 8, name: name)
                                    Spacer(minLength: 0)
                                    Button {
                                        let id = s.id
                                        withAnimation(Motion.snappy) { sets.removeAll { $0.id == id } }
                                    } label: {
                                        Image(systemName: "minus.circle").font(.system(size: 18)).foregroundStyle(Theme.text3)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(L("Убрать подход"))
                                }
                            }
                            Button {
                                haptic()
                                let last = sets.last ?? WorkoutSet()
                                withAnimation(Motion.snappy) { sets.append(WorkoutSet(reps: last.reps, weight: last.weight)) }
                            } label: {
                                Label(L("Подход"), systemImage: "plus").font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            SetIssuesView(name: name, sets: $sets)
                            HStack {
                                Text(L("Работа в упражнении")).font(F.caption).foregroundStyle(Theme.text3)
                                Spacer()
                                Text(LF("≈ {0} ккал", fmt(store.exerciseKcal(ExerciseEntry(name: name, sets: sets))))).font(F.number(15)).foregroundStyle(Theme.kcal)
                                    .contentTransition(.numericText())
                            }
                            SetModeHint(mode: mode, bodyWeight: store.currentWeight, hasWeighIn: !store.sortedWeights.isEmpty)
                            DumbbellHint(name: name, mode: mode)
                        }
                    }
                    ExerciseHistoryCard(name: name)
                }
                .padding(S.page)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: saved ? L("Записано") : L("Записать в тренировку"), icon: saved ? "checkmark" : "plus",
                              enabled: !saved && sets.contains { $0.reps > 0 || $0.weight > 0 } && !SetCheck.wrong([ExerciseEntry(name: name, sets: sets)], store: store)) {
                    if let q = SetCheck.question([ExerciseEntry(name: name, sets: sets)], store: store) { question = q } else { save() }
                }
                    .padding(.horizontal, S.page).padding(.vertical, S.s)
                    .background(Theme.bg)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .keyboardDoneButton()
            .alert(L("Проверь вес"), isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } })) {
                Button(L("Да, верно")) { save() }
                Button(L("Исправить"), role: .cancel) {}
            } message: { Text(question ?? "") }
            .onAppear(perform: prefill)
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        let last = store.lastSets(for: name) ?? []
        let n = max(1, min(plannedSets ?? (last.isEmpty ? 3 : last.count), 10))
        let reps = Double(plannedReps.flatMap { r in r.split(whereSeparator: { !$0.isNumber }).first.flatMap { Int($0) } } ?? 0)
        sets = (0..<n).map { i in
            let prev = i < last.count ? last[i] : last.last
            return WorkoutSet(reps: reps > 0 ? reps : (prev?.reps ?? 10), weight: prev?.weight ?? 0)
        }
    }

    /// Adds the exercise to today's strength workout, or starts one.
    private func save() {
        let done = sets.filter { $0.reps > 0 || $0.weight > 0 }
        guard !done.isEmpty else { return }
        let entry = ExerciseEntry(name: name, sets: done)
        if var w = store.db.workouts
            .filter({ Calendar.current.isDateInToday($0.date) && $0.type == .strength && $0.manual != true && $0.timed != true })
            .max(by: { $0.date < $1.date }) {
            w.exercises.append(entry)
            w.durationMin = store.estimateMinutes(w.exercises)
            w.calories = store.estimateCalories(type: .strength, minutes: w.durationMin, exercises: w.exercises)
            store.upsertWorkout(w)
        } else {
            var w = Workout(date: Date(), type: .strength, title: "", durationMin: 0, calories: 0, exercises: [entry])
            w.durationMin = store.estimateMinutes(w.exercises)
            w.calories = store.estimateCalories(type: .strength, minutes: w.durationMin, exercises: w.exercises)
            store.upsertWorkout(w)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.snappy) { saved = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { dismiss() }
    }
}
