import SwiftUI
import Charts

struct WorkoutsView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var showCoach = false

    private var grouped: [(Date, [Workout])] {
        let dict = Dictionary(grouping: store.db.workouts) { $0.date.startOfDay }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    coachCard
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    stats
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: 0))
                    RecoveryCard()
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: 0))
                }
                if store.db.workouts.isEmpty {
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "dumbbell.fill").font(.system(size: 40)).foregroundStyle(Theme.accentGradient)
                            Text("Пока нет тренировок").font(.headline)
                            Text("Нажми «+», чтобы записать первую: упражнения, подходы, повторения и вес.")
                                .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .listRowBackground(Color.clear)
                    }
                }
                ForEach(grouped, id: \.0) { day, list in
                    Section {
                        ForEach(list) { w in
                            NavigationLink(value: w.id) { WorkoutRow(workout: w) }
                        }
                        .onDelete { idx in
                            for i in idx { store.deleteWorkout(list[i].id) }
                        }
                    } header: {
                        Text(DF.dayTitle(day) + (Calendar.current.isDateInToday(day) || Calendar.current.isDateInYesterday(day) ? "" : DF.string(day, ", EEEE")))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text2).textCase(nil)
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .darkForm()
            .navigationTitle("Тренировки")
            .navigationDestination(for: UUID.self) { id in
                WorkoutDetailView(id: id)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Theme.accent)
                    }
                }
            }
            .sheet(isPresented: $showAdd) { EditWorkoutSheet(workout: nil).environmentObject(store) }
            .fullScreenCover(isPresented: $showCoach) { CoachView().environmentObject(store) }
        }
    }

    private var coachCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(.white.opacity(0.18)).frame(width: 52, height: 52)
                Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.text)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("ИИ-тренер").font(.headline).foregroundStyle(Theme.text)
                Text("Напиши «жим лёжа 3×12 по 100» — запишу и посчитаю калории. Спрашивай про технику и программы.")
                    .font(.caption).foregroundStyle(.white.opacity(0.85))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.white.opacity(0.7))
        }
        .padding(16)
        .background(
            ZStack {
                LinearGradient(colors: [Color(hex: 0xE5333A), Color(hex: 0x6E161A)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.white.opacity(0.1)).frame(width: 150).offset(x: 140, y: -40)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.35), radius: 14, y: 6)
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
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 0) {
                    stat("\(week.count)", "трен.", Theme.accent)
                    stat(fmt(week.reduce(0) { $0 + $1.durationMin }), "мин", Theme.water)
                    stat(fmt(week.reduce(0) { $0 + $1.calories }), "ккал", Theme.kcal)
                    stat("\(store.workoutStreakDays)", "серия", Theme.accent2)
                }
                Chart(days) { d in
                    BarMark(x: .value("День", d.label), y: .value("мин", d.minutes), width: .ratio(0.5))
                        .foregroundStyle(LinearGradient(colors: [Theme.accent2, Theme.accent], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(5)
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.text2) } }
                .frame(height: 90)
                Text("Последние 7 дней").font(.caption).foregroundStyle(Theme.text3)
            }
        }
    }

    private func stat(_ value: String, _ title: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(color)
            Text(title).font(.caption).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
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
