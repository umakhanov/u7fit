import SwiftUI
import Charts

struct WorkoutsView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var showCoach = false
    @State private var openID: UUID? = nil
    @State private var limit = 15

    private var grouped: [(Date, [Workout])] {
        let dict = Dictionary(grouping: store.db.workouts) { $0.date.startOfDay }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    PageHeader(title: "Тренировки", subtitle: "Неделя \(weekNumber)") {
                        HeaderButton(icon: "plus", filled: true) { showAdd = true }
                    }
                    coachCard
                    stats
                    RecoveryCard()
                    history
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .tabBarRoom()
            .background(AppBackground())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { openID != nil }, set: { if !$0 { openID = nil } })) {
                if let id = openID { WorkoutDetailView(id: id) }
            }
            .sheet(isPresented: $showAdd) { EditWorkoutSheet(workout: nil).environmentObject(store) }
            .fullScreenCover(isPresented: $showCoach) { CoachView().environmentObject(store) }
        }
    }

    private var weekNumber: Int { Calendar(identifier: .iso8601).component(.weekOfYear, from: Date()) }

    private var coachCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(.white.opacity(0.18)).frame(width: 54, height: 54)
                FlanteLogo(size: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Тренер").font(.headline).foregroundStyle(Theme.onAccent)
                Text("«Жим лёжа 3×12 по 100» — запишу и посчитаю. Спроси про технику или программу.")
                    .font(.caption).foregroundStyle(Theme.onAccent.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right").font(.headline).foregroundStyle(Theme.onAccent.opacity(0.85))
        }
        .padding(16)
        .background(
            ZStack {
                Theme.accentGradient
                Circle().fill(Theme.accent2.opacity(0.35)).frame(width: 180).blur(radius: 40).offset(x: 130, y: -40)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.35), radius: 16, y: 8)
        .contentShape(Rectangle())
        .onTapGesture {
            haptic(.medium)
            showCoach = true
        }
    }

    private struct DayMin: Identifiable {
        let id = UUID()
        let label: String
        let minutes: Double
    }

    private var stats: some View {
        let week = store.weekWorkouts
        let days: [DayMin] = (0..<7).reversed().map { i in
            let d = Date().adding(days: -i)
            return DayMin(label: DF.string(d, "EE"), minutes: store.workouts(on: d).reduce(0) { $0 + $1.durationMin })
        }
        let hasData = days.contains { $0.minutes > 0 }
        return Card(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Последние 7 дней").font(.headline).foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    stat("\(week.count)", "трен.", "dumbbell.fill")
                    stat(fmt(week.reduce(0) { $0 + $1.durationMin }), "мин", "clock.fill")
                    stat(fmt(week.reduce(0) { $0 + $1.calories }), "ккал", "flame.fill")
                    stat("\(store.workoutStreakDays)", "серия", "bolt.fill")
                }
                if hasData {
                    Chart(days) { d in
                        BarMark(x: .value("День", d.label), y: .value("мин", d.minutes), width: .ratio(0.5))
                            .foregroundStyle(Theme.glowGradient)
                            .cornerRadius(5)
                    }
                    .chartYAxis(.hidden)
                    .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.text3) } }
                    .frame(height: 90)
                } else {
                    HStack(spacing: 6) {
                        ForEach(days) { d in
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 6).fill(Theme.card2).frame(height: 28)
                                Text(d.label).font(.caption2).foregroundStyle(Theme.text3)
                            }
                        }
                    }
                    Text("Запиши первую тренировку — здесь появится график.").font(.caption).foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func stat(_ value: String, _ title: String, _ icon: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accent)
            Text(value).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text)
            Text(title).font(.caption2).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card2.opacity(0.55)))
    }

    @ViewBuilder
    private var history: some View {
        SectionLabel(title: "История", trailing: store.db.workouts.isEmpty ? nil : "\(store.db.workouts.count) всего")
            .padding(.top, 4)
        if store.db.workouts.isEmpty {
            Card(padding: 22) {
                VStack(spacing: 12) {
                    Image(systemName: "dumbbell.fill").font(.system(size: 34)).foregroundStyle(Theme.accentGradient)
                    Text("Пока нет тренировок").font(.headline).foregroundStyle(Theme.text)
                    Text("Нажми «+» или напиши тренеру — упражнения, подходы и вес запишутся сами.")
                        .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                    GradientButton(title: "Записать тренировку", icon: "plus") { showAdd = true }
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            ForEach(grouped.prefix(limit), id: \.0) { day, list in
                VStack(alignment: .leading, spacing: 8) {
                    Text(DF.dayTitle(day) + (Calendar.current.isDateInToday(day) || Calendar.current.isDateInYesterday(day) ? "" : DF.string(day, ", EEEE")))
                        .font(.caption.weight(.bold)).foregroundStyle(Theme.text3)
                        .padding(.leading, 4)
                    ForEach(list) { w in
                        Button { openID = w.id } label: {
                            Card(padding: 14) {
                                HStack {
                                    WorkoutRow(workout: w)
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.text3)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button { WorkoutSession.shared.start(w, store: store) } label: { Label("Начать снова", systemImage: "play.fill") }
                            Button(role: .destructive) { withAnimation { store.deleteWorkout(w.id) } } label: { Label("Удалить", systemImage: "trash") }
                        }
                    }
                }
            }
            if grouped.count > limit {
                Button("Показать ещё") { withAnimation { limit += 15 } }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
    }
}

struct WorkoutRow: View {
    var workout: Workout
    var body: some View {
        HStack(spacing: 12) {
            IconBadge(system: workout.type.icon, color: workout.type.color, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 10) {
                    Label(fmt(workout.durationMin) + " мин", systemImage: "clock")
                    Label(fmt(workout.calories) + " ккал", systemImage: "flame")
                    if !workout.exercises.isEmpty {
                        Label("\(workout.exercises.count)", systemImage: "list.bullet")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.text2)
                .labelStyle(CompactLabel())
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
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
                        }
                        .frame(maxWidth: .infinity)
                    }

                    ForEach(w.exercises) { ex in
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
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
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Изменить") { editing = true }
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

    private func bigStat(_ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(size: 22, weight: .heavy, design: .rounded))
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
    @State private var duration: Double = 60
    @State private var calories: Double = 0
    @State private var autoCalories = true
    @State private var exercises: [ExerciseEntry] = []
    @State private var note = ""
    @State private var showPicker = false
    @State private var loaded = false

    private var estimated: Double { store.estimateCalories(type: type, minutes: duration) }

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
                    FieldRow(title: "Длительность", value: $duration, unit: "мин", integer: true)
                    Toggle("Считать калории сам", isOn: $autoCalories)
                    if autoCalories {
                        HStack {
                            Text("Сожжено ≈")
                            Spacer()
                            Text("\(fmt(estimated)) ккал").font(.body.weight(.semibold)).foregroundStyle(Theme.kcal)
                        }
                    } else {
                        FieldRow(title: "Сожжено", value: $calories, unit: "ккал", integer: true)
                    }
                }
                .listRowBackground(Theme.card)

                ForEach($exercises) { $ex in
                    Section {
                        TextField("Упражнение", text: $ex.name).font(.headline)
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

                Section {
                    Button { showPicker = true } label: {
                        Label("Добавить упражнения из каталога", systemImage: "plus.circle.fill")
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
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let w = workout else { return }
        type = w.type; title = w.title; date = w.date; duration = w.durationMin
        calories = w.calories; exercises = w.exercises; note = w.note
        autoCalories = abs(w.calories - store.estimateCalories(type: w.type, minutes: w.durationMin)) < 1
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
                        durationMin: duration, calories: autoCalories ? estimated : calories,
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
