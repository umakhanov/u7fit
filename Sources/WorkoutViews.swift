import SwiftUI
import Charts

struct WorkoutsView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var openID: UUID? = nil
    @State private var limit = 15

    private var grouped: [(Date, [Workout])] {
        let dict = Dictionary(grouping: store.db.workouts) { $0.date.startOfDay }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.l) {
                    PageHeader(title: "Тренировки", subtitle: "Неделя \(weekNumber)") {
                        HeaderButton(icon: "plus", filled: true) { showAdd = true }
                    }
                    coachCard
                    logHowTo
                    stats
                    RecoveryCard()
                    history
                }
                .padding(.horizontal, S.page)
                .padding(.bottom, S.l)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { openID != nil }, set: { if !$0 { openID = nil } })) {
                if let id = openID { WorkoutDetailView(id: id) }
            }
            .sheet(isPresented: $showAdd) { EditWorkoutSheet(workout: nil).environmentObject(store) }
        }
    }

    private var weekNumber: Int { Calendar(identifier: .iso8601).component(.weekOfYear, from: Date()) }

    private var coachCard: some View {
        Button {
            haptic(.medium)
            AppNav.shared.showCoach = true
        } label: {
            VStack(alignment: .leading, spacing: S.m) {
                HStack {
                    Image(systemName: "bubble.left.and.text.bubble.right.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.onAccent.opacity(0.12)))
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 15, weight: .semibold))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Спросить тренера").font(F.title)
                    Text("Составит план, разберёт технику или запишет подходы из обычного текста.")
                        .font(F.sub).opacity(0.75)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
            }
            .foregroundStyle(Theme.onAccent)
            .padding(S.m + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.accent))
        }
        .buttonStyle(PressStyle())
    }

    private var logHowTo: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Сделал тренировку? Запиши одним из способов")
                .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                .padding(.horizontal, S.m).padding(.top, 14).padding(.bottom, 6)
            Button {
                haptic()
                AppNav.shared.coachPrefill = "Сделал: "
                AppNav.shared.showCoach = true
            } label: {
                ListRow(icon: "text.bubble", tint: Theme.accent, title: "Написать словами",
                        subtitle: "«Жим лёжа 3 по 10 на 60 кг, подтягивания 4 по 8» — тренер сам разберёт и сохранит") {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
            .buttonStyle(.plain)
            RowDivider(inset: 66)
            Button { haptic(); showAdd = true } label: {
                ListRow(icon: "photo.on.rectangle", tint: Theme.accent, title: "Выбрать упражнения",
                        subtitle: "Каталог с фото: отмечаешь, что делал, и вписываешь подходы") {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
            .buttonStyle(.plain)
        }
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
    }

    private struct DayMin: Identifiable {
        var id: Date { date }
        let date: Date
        let minutes: Double
    }

    private var stats: some View {
        let week = store.weekWorkouts
        let days: [DayMin] = (0..<7).reversed().map { i in
            let d = Date().adding(days: -i).startOfDay
            return DayMin(date: d, minutes: store.workouts(on: d).reduce(0) { $0 + $1.durationMin })
        }
        let hasData = days.contains { $0.minutes > 0 }
        return Card {
            VStack(alignment: .leading, spacing: S.m) {
                Text("Последние 7 дней").font(F.headline)
                HStack(spacing: 0) {
                    stat("\(week.count)", "тренировок")
                    stat(fmt(week.reduce(0) { $0 + $1.durationMin }), "минут")
                    stat(fmt(week.reduce(0) { $0 + $1.calories }), "ккал")
                    stat("\(store.workoutStreakDays)", "дней подряд")
                }
                Chart(days) { d in
                    BarMark(x: .value("День", d.date, unit: .day), y: .value("мин", max(d.minutes, hasData ? 0 : 1)), width: .ratio(0.5))
                        .foregroundStyle(d.minutes > 0 ? Theme.accent : Theme.card2)
                        .cornerRadius(4)
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated)).foregroundStyle(Theme.text3)
                    }
                }
                .frame(height: 90)
            }
        }
    }

    private func stat(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(F.number(22)).foregroundStyle(Theme.text)
            Text(title).font(F.caption).foregroundStyle(Theme.text3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var history: some View {
        SectionLabel(title: "История", trailing: store.db.workouts.isEmpty ? nil : "\(store.db.workouts.count)")
        if store.db.workouts.isEmpty {
            Card(padding: S.l) {
                VStack(alignment: .leading, spacing: S.m) {
                    Text("Пока пусто").font(F.headline)
                    Text("Нажми «+» или напиши тренеру — упражнения, подходы и вес запишутся сами.")
                        .font(F.sub).foregroundStyle(Theme.text2)
                    PrimaryButton(title: "Записать тренировку", icon: "plus") { showAdd = true }
                }
            }
        } else {
            ForEach(grouped.prefix(limit), id: \.0) { day, list in
                VStack(alignment: .leading, spacing: S.s) {
                    Text(DF.dayTitle(day) + (Calendar.current.isDateInToday(day) || Calendar.current.isDateInYesterday(day) ? "" : DF.string(day, ", EEEE")))
                        .font(F.sub).foregroundStyle(Theme.text2)
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, w in
                            if i > 0 { RowDivider(inset: 70) }
                            Button { openID = w.id } label: {
                                HStack {
                                    WorkoutRow(workout: w)
                                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                                }
                                .padding(.horizontal, S.m).padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button { WorkoutSession.shared.start(w, store: store) } label: { Label("Начать снова", systemImage: "play.fill") }
                                Button(role: .destructive) { withAnimation { store.deleteWorkout(w.id) } } label: { Label("Удалить", systemImage: "trash") }
                            }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
                }
            }
            if grouped.count > limit {
                SecondaryButton(title: "Показать ещё") { withAnimation { limit += 15 } }
            }
        }
    }
}

struct WorkoutRow: View {
    var workout: Workout
    var body: some View {
        HStack(spacing: 14) {
            IconBadge(system: workout.type.icon, color: workout.type.color, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.displayTitle).font(F.headline).foregroundStyle(Theme.text).lineLimit(1)
                Text([fmt(workout.durationMin) + " мин", fmt(workout.calories) + " ккал",
                      workout.exercises.isEmpty ? nil : "\(workout.exercises.count) упр."].compactMap { $0 }.joined(separator: " · "))
                    .font(F.sub).foregroundStyle(Theme.text2)
            }
            Spacer(minLength: 0)
        }
    }
}

struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}

// MARK: - Detail

struct WorkoutDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        if let w = store.db.workouts.first(where: { $0.id == id }) {
            ScrollView {
                VStack(spacing: 14) {
                    Card(padding: 20) {
                        VStack(spacing: 12) {
                            IconBadge(system: w.type.icon, color: w.type.color, size: 64)
                            Text(w.displayTitle).font(.title2.bold())
                            Text(DF.string(w.date, "EEEE, d MMMM, HH:mm")).font(.subheadline).foregroundStyle(Theme.text2)
                            HStack(spacing: 0) {
                                bigStat(fmt(w.durationMin), "минут")
                                bigStat(fmt(w.calories), "ккал")
                                if w.volume > 0 { bigStat(fmt(w.volume), "кг объём") }
                                if w.setsCount > 0 { bigStat("\(w.setsCount)", "подходов") }
                            }
                            .padding(.top, 4)
                            Text(calcNote(w)).font(F.caption).foregroundStyle(Theme.text3).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    if store.looksOverestimated(w) {
                        Button {
                            haptic(.medium)
                            var x = w
                            x.durationMin = store.estimateMinutes(w.exercises)
                            x.calories = store.estimateCalories(type: w.type, minutes: x.durationMin)
                            withAnimation { store.upsertWorkout(x) }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "wand.and.stars").foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Пересчитать по подходам").font(F.headline).foregroundStyle(Theme.text)
                                    Text("\(w.setsCount) подходов — это примерно \(fmt(store.estimateMinutes(w.exercises))) мин и \(fmt(store.estimateCalories(type: w.type, minutes: store.estimateMinutes(w.exercises)))) ккал, а не \(fmt(w.durationMin)) мин")
                                        .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(S.m)
                            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.accentSoft))
                        }
                        .buttonStyle(PressStyle())
                    }

                    ForEach(w.exercises) { ex in
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    ExerciseVisual(name: ex.name, size: 46, corner: 11)
                                    Text(ex.name).font(.headline)
                                    Spacer()
                                    if ex.volume > 0 {
                                        Text("\(fmt(ex.volume)) кг").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                    }
                                }
                                ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                    HStack {
                                        Text("\(i + 1)")
                                            .font(.caption.weight(.bold))
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(Theme.card2))
                                        Text("\(fmt(s.reps)) повт.").font(.subheadline)
                                        Spacer()
                                        if s.weight > 0 {
                                            Text("\(fmt(s.weight, 1)) кг").font(.subheadline.weight(.semibold))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !w.note.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Заметка").font(.caption).foregroundStyle(Theme.text2)
                                Text(w.note)
                            }
                        }
                    }

                    Button {
                        haptic()
                        AppNav.shared.coachWorkoutID = w.id
                        AppNav.shared.coachPrefill = "Ещё сделал: "
                        AppNav.shared.showCoach = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "text.bubble").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Дописать через тренера").font(F.headline).foregroundStyle(Theme.text)
                                Text("Напиши «ещё жим 3 по 10 на 50» — добавится сюда, время и калории пересчитаются")
                                    .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                        }
                        .padding(S.m)
                        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
                    }
                    .buttonStyle(PressStyle())

                    if !w.exercises.isEmpty {
                        GradientButton(title: "Начать эту тренировку", icon: "play.fill") {
                            WorkoutSession.shared.start(w, store: store)
                        }
                    }

                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Удалить тренировку", systemImage: "trash")
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.bad.opacity(0.12)))
                    }
                    .foregroundStyle(Theme.bad)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Тренировка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Изменить") { editing = true }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $editing) { EditWorkoutSheet(workout: w).environmentObject(store) }
            .confirmationDialog("Удалить тренировку?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteWorkout(id) }
                }
            }
        } else {
            Text("Тренировка удалена").foregroundStyle(Theme.text2)
        }
    }

    private func calcNote(_ w: Workout) -> String {
        let est = store.estimateMinutes(w.exercises)
        if est > 0 && abs(w.durationMin - est) < 1 {
            return "Время ≈ \(w.setsCount) подх. × 2 мин + разминка · калории по весу \(fmt(store.currentWeight, 1)) кг"
        }
        return "Калории ≈ интенсивность × твой вес \(fmt(store.currentWeight, 1)) кг × время"
    }

    private func bigStat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 22, weight: .bold))
            Text(t).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Edit / add

struct EditWorkoutSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var workout: Workout?

    @State private var type: WorkoutType = .strength
    @State private var title = ""
    @State private var date = Date()
    @State private var duration: Double = 30
    @State private var calories: Double = 0
    @State private var autoCalories = true
    @State private var autoDuration = true
    @State private var exercises: [ExerciseEntry] = []
    @State private var note = ""
    @State private var showPicker = false
    @State private var loaded = false
    @State private var infoName: String? = nil

    private var setsCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    private var minutes: Double { autoDuration && setsCount > 0 ? store.estimateMinutes(exercises) : duration }
    private var estimated: Double { store.estimateCalories(type: type, minutes: minutes) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(WorkoutType.allCases) { t in
                                Button {
                                    haptic()
                                    withAnimation(.spring(response: 0.3)) { type = t }
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: t.icon).font(.system(size: 18, weight: .semibold))
                                        Text(t.title).font(.caption2.weight(.semibold))
                                    }
                                    .frame(width: 78, height: 64)
                                    .foregroundStyle(type == t ? .white : t.color)
                                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(type == t ? t.color : t.color.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section("Основное") {
                    TextField("Название (например, Грудь + трицепс)", text: $title)
                    DatePicker("Когда", selection: $date, in: ...Date().addingTimeInterval(86400))
                    if setsCount > 0 {
                        Toggle("Время посчитать по подходам", isOn: $autoDuration).tint(Theme.accent)
                    }
                    if autoDuration && setsCount > 0 {
                        HStack {
                            Text("Длительность ≈")
                            Spacer()
                            Text("\(fmt(minutes)) мин").font(.body.weight(.semibold))
                        }
                    } else {
                        FieldRow(title: "Длительность", value: $duration, unit: "мин", integer: true)
                    }
                    Toggle("Калории посчитать само", isOn: $autoCalories).tint(Theme.accent)
                    if autoCalories {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Сожжено ≈")
                                Spacer()
                                Text("\(fmt(estimated)) ккал").font(.body.weight(.semibold)).foregroundStyle(Theme.kcal)
                            }
                            Text(setsCount > 0 && autoDuration
                                 ? "\(setsCount) подх. × ~2 мин + 5 мин разминки, при весе \(fmt(store.currentWeight, 1)) кг"
                                 : "По времени и типу тренировки, при весе \(fmt(store.currentWeight, 1)) кг")
                                .font(F.caption).foregroundStyle(Theme.text3)
                        }
                    } else {
                        FieldRow(title: "Сожжено", value: $calories, unit: "ккал", integer: true)
                    }
                }
                .listRowBackground(Theme.card)

                ForEach($exercises) { $ex in
                    Section {
                        HStack(spacing: 12) {
                            ExerciseVisual(name: ex.name, size: 46, corner: 11)
                                .onTapGesture { if !ex.name.isEmpty { infoName = ex.name } }
                            TextField("Упражнение", text: $ex.name).font(.headline)
                        }
                        HStack(spacing: 10) {
                            Text("№").frame(width: 24)
                            Text("раз").frame(width: 60)
                            Text("").frame(width: 10)
                            Text("вес").frame(width: 70)
                            Spacer()
                        }
                        .font(F.caption).foregroundStyle(Theme.text3)
                        ForEach($ex.sets) { $s in
                            HStack(spacing: 10) {
                                Text("\((ex.sets.firstIndex(where: { $0.id == s.id }) ?? 0) + 1)")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Theme.card2))
                                DecimalField(placeholder: "повт.", value: $s.reps, integer: true)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 60)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card2))
                                Text("×").foregroundStyle(Theme.text2)
                                DecimalField(placeholder: "кг", value: $s.weight)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 70)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card2))
                                Text("кг").foregroundStyle(Theme.text2)
                                Spacer()
                            }
                        }
                        .onDelete { ex.sets.remove(atOffsets: $0) }
                        HStack {
                            Button {
                                haptic()
                                let last = ex.sets.last ?? WorkoutSet()
                                ex.sets.append(WorkoutSet(reps: last.reps, weight: last.weight))
                            } label: {
                                Label("Подход", systemImage: "plus")
                            }
                            .buttonStyle(.borderless)
                            Spacer()
                            Button(role: .destructive) {
                                let id = ex.id
                                withAnimation { exercises.removeAll { $0.id == id } }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .listRowBackground(Theme.card)
                }

                if exercises.isEmpty && (type == .strength || type == .other) {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Как записать силовую").font(F.headline)
                            Text("1. Нажми «Добавить упражнения» и отметь, что делал — у каждого есть фото.\n2. Впиши подходы: сколько раз и какой вес.\n3. Сохрани.")
                                .font(F.sub).foregroundStyle(Theme.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Лень заполнять? Напиши тренеру обычными словами: «жим лёжа 3 по 10 на 60, подтягивания 4 по 8» — он запишет сам.")
                                .font(F.caption).foregroundStyle(Theme.text3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(Theme.card)
                }

                Section {
                    Button { showPicker = true } label: {
                        Label("Добавить упражнения", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .listRowBackground(Theme.card)

                Section("Заметка") {
                    TextField("Самочувствие, рекорды…", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
                .listRowBackground(Theme.card)

                Section {
                    GradientButton(title: workout == nil ? "Сохранить тренировку" : "Сохранить изменения", icon: "checkmark") { save() }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle(workout == nil ? "Новая тренировка" : "Изменить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            }
            .sheet(isPresented: $showPicker) {
                ExerciseLibraryPicker { names in
                    withAnimation {
                        for n in names {
                            let sets = store.lastSets(for: n) ?? [WorkoutSet(reps: 10), WorkoutSet(reps: 10), WorkoutSet(reps: 10)]
                            exercises.append(ExerciseEntry(name: n, sets: sets))
                        }
                    }
                }
                .environmentObject(store)
            }
            .sheet(item: Binding(get: { infoName.map { NameBox(id: $0) } }, set: { infoName = $0?.id })) { b in
                ExerciseInfoSheet(name: b.id, group: nil)
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let w = workout else { return }
        type = w.type; title = w.title; date = w.date; duration = w.durationMin
        calories = w.calories; exercises = w.exercises; note = w.note
        let est = store.estimateMinutes(w.exercises)
        autoDuration = est > 0 && (abs(w.durationMin - est) < 1 || store.looksOverestimated(w))
        autoCalories = abs(w.calories - store.estimateCalories(type: w.type, minutes: w.durationMin)) < 2
    }

    private func save() {
        let cleaned = exercises
            .filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { ex -> ExerciseEntry in
                var e = ex
                e.sets = ex.sets.filter { $0.reps > 0 || $0.weight > 0 }
                return e
            }
        let w = Workout(id: workout?.id ?? UUID(), date: date, type: type,
                        title: title.trimmingCharacters(in: .whitespaces),
                        durationMin: minutes, calories: autoCalories ? estimated : calories,
                        exercises: cleaned, note: note)
        store.upsertWorkout(w)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void
    @State private var query = ""

    private var filtered: [String] {
        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? Presets.exercises : Presets.exercises.filter { $0.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button {
                        onPick(query.trimmingCharacters(in: .whitespaces)); dismiss()
                    } label: {
                        Label("Добавить «\(query)»", systemImage: "plus")
                    }
                    .listRowBackground(Theme.card)
                }
                ForEach(filtered, id: \.self) { name in
                    Button {
                        onPick(name); dismiss()
                    } label: {
                        Text(name).foregroundStyle(Theme.text)
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .darkForm()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Найти или вписать своё")
            .navigationTitle("Упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct NameBox: Identifiable { let id: String }
