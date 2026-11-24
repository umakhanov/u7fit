import SwiftUI
import Charts

struct WorkoutsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.tabBarSpace) private var tabSpace
    @State private var deleted: Workout? = nil
    @State private var toastToken = UUID()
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
                .appearIn(0)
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
            .overlay(alignment: .bottom) {
                if let d = deleted {
                    Toast(text: "«\(d.displayTitle)» удалена", action: "Вернуть") {
                        haptic()
                        withAnimation(.spring(response: 0.35)) { store.upsertWorkout(d); deleted = nil }
                    }
                    .padding(.bottom, tabSpace + 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }

    private func delete(_ w: Workout) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        withAnimation(.spring(response: 0.35)) { store.deleteWorkout(w.id); deleted = w }
        let t = UUID(); toastToken = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if toastToken == t { withAnimation { deleted = nil } } }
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
                    Text(DF.dayTitle(day) + (Calendar.current.isDateInToday(day) || Calendar.current.isDateInYesterday(day) ? "" : ", " + DF.string(day, "EEEE")))
                        .font(F.sub).foregroundStyle(Theme.text2)
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, w in
                            if i > 0 { RowDivider(inset: 70) }
                            SwipeToDelete(onDelete: { delete(w) }) {
                                HStack {
                                    WorkoutRow(workout: w)
                                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                                }
                                .padding(.horizontal, S.m).padding(.vertical, 12)
                                .background(Theme.card)
                                .contentShape(Rectangle())
                                .onTapGesture { openID = w.id }
                            }
                            .contextMenu {
                                Button { WorkoutSession.shared.start(w, store: store) } label: { Label("Начать снова", systemImage: "play.fill") }
                                Button(role: .destructive) { delete(w) } label: { Label("Удалить", systemImage: "trash") }
                            }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                    .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
                }
            }
            Text("Смахни тренировку влево, чтобы удалить").font(F.caption).foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity)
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
            VStack(spacing: 0) {
                Text(DF.string(workout.date, "d")).font(F.number(26)).foregroundStyle(Theme.text)
                Eyebrow(DF.string(workout.date, "MMM").replacingOccurrences(of: ".", with: ""), color: Theme.text3)
            }
            .frame(width: 46)
            RoundedRectangle(cornerRadius: 2).fill(workout.type.color).frame(width: 4, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.displayTitle).font(F.headline).foregroundStyle(Theme.text).lineLimit(1)
                Text(workout.summary)
                    .font(F.sub).foregroundStyle(Theme.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: workout.type.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(workout.type.color)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(workout.type.color.opacity(0.14)))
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
                                if w.isSetBased {
                                    bigStat("\(w.setsCount)", Workout.word(w.setsCount, "подход", "подхода", "подходов"))
                                    bigStat(fmt(w.durationMin), "мин")
                                    bigStat(fmt(w.calories), "ккал")
                                } else {
                                    bigStat(fmt(w.durationMin), "минут")
                                    bigStat(fmt(w.calories), "ккал")
                                }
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
                            x.calories = store.estimateCalories(type: w.type, minutes: x.durationMin, exercises: w.exercises)
                            withAnimation { store.upsertWorkout(x) }
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "wand.and.stars").foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Пересчитать по подходам").font(F.headline).foregroundStyle(Theme.text)
                                    Text("\(w.setsCount) подходов — это примерно \(fmt(store.estimateMinutes(w.exercises))) мин и \(fmt(store.estimateCalories(type: w.type, minutes: store.estimateMinutes(w.exercises), exercises: w.exercises))) ккал, а не \(fmt(w.durationMin)) мин")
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
                                    let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                                    if let t = SetFormat.total(ex.sets, mode) {
                                        Text(t).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                    }
                                }
                                let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                                ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                    HStack {
                                        Text("\(i + 1)")
                                            .font(.caption.weight(.bold))
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(Theme.card2))
                                        Text(mode == .hold ? "\(fmt(s.reps)) сек" : mode == .bodyweight ? "\(fmt(s.reps)) раз" : "\(fmt(s.reps)) повт.")
                                            .font(.subheadline)
                                        Spacer()
                                        if s.weight > 0 {
                                            Text(mode == .weighted ? "\(fmt(s.weight, 1)) кг" : "+\(fmt(s.weight, 1)) кг")
                                                .font(.subheadline.weight(.semibold))
                                            if mode == .bodyweight && SetMode.liftsWholeBody(ex.name) {
                                                Text("= \(fmt(store.currentWeight + s.weight, 1))").font(.caption).foregroundStyle(Theme.text3)
                                            }
                                        } else if mode == .bodyweight {
                                            Text("свой вес").font(.subheadline).foregroundStyle(Theme.text3)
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

                    if !w.exercises.isEmpty && !Calendar.current.isDateInToday(w.date) {
                        SecondaryButton(title: "Повторить сегодня", icon: "arrow.uturn.forward") {
                            var copy = w
                            copy.id = UUID()
                            copy.date = Date()
                            copy.timed = nil
                            copy.exercises = w.exercises.map { ExerciseEntry(name: $0.name, sets: $0.sets.map { WorkoutSet(reps: $0.reps, weight: $0.weight) }) }
                            if copy.manual != true {
                                copy.durationMin = store.estimateMinutes(copy.exercises)
                                copy.calories = store.estimateCalories(type: copy.type, minutes: copy.durationMin, exercises: copy.exercises)
                            }
                            store.upsertWorkout(copy)
                            haptic(.medium)
                            dismiss()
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
        if w.manual == true { return "Время и калории указаны вручную" }
        if w.timed == true { return "Время по таймеру · калории по весу \(fmt(store.currentWeight, 1)) кг" }
        if w.isSetBased { return "≈ \(fmt(w.durationMin)) мин с отдыхом · калории по весу \(fmt(store.currentWeight, 1)) кг — считается само" }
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
    @State private var manual = false
    @State private var timed = false
    @State private var exercises: [ExerciseEntry] = []
    @State private var note = ""
    @State private var showPicker = false
    @State private var loaded = false
    @State private var infoName: String? = nil

    private var setsCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
    private var setBased: Bool { setsCount > 0 }
    private var minutes: Double { setBased && !timed && !manual ? store.estimateMinutes(exercises) : duration }
    private var estimated: Double { store.estimateCalories(type: type, minutes: minutes, exercises: exercises) }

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

                Section {
                    TextField("Название (необязательно)", text: $title)
                    DatePicker("Когда", selection: $date, in: ...Date().addingTimeInterval(86400))
                }
                .listRowBackground(Theme.card)

                ForEach($exercises) { $ex in
                    Section {
                        HStack(spacing: 12) {
                            ExerciseVisual(name: ex.name, size: 46, corner: 11)
                                .onTapGesture { if !ex.name.isEmpty { infoName = ex.name } }
                            TextField("Упражнение", text: $ex.name).font(.headline)
                        }
                        let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                        SetColumns(mode: mode)
                        ForEach($ex.sets) { $s in
                            HStack(spacing: 10) {
                                Text("\((ex.sets.firstIndex(where: { $0.id == s.id }) ?? 0) + 1)")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Theme.card2))
                                SetFields(mode: mode, set: $s, bodyWeight: store.currentWeight,
                                          wholeBody: SetMode.liftsWholeBody(ex.name), vPad: 6)
                                Spacer(minLength: 0)
                            }
                        }
                        .onDelete { ex.sets.remove(atOffsets: $0) }
                        if mode != .weighted {
                            SetModeHint(mode: mode, bodyWeight: store.currentWeight, hasWeighIn: !store.sortedWeights.isEmpty)
                        }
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
                        VStack(spacing: 14) {
                            Image(systemName: "dumbbell.fill").font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 60, height: 60)
                                .background(Circle().fill(Theme.accent.opacity(0.14)))
                            VStack(spacing: 5) {
                                Text("Упражнений пока нет").font(F.headline).foregroundStyle(Theme.text)
                                Text("Выбери из базы с фото, что делал. Подходы и вес впишешь сразу после.")
                                    .font(F.sub).foregroundStyle(Theme.text2)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            GradientButton(title: "Добавить упражнения", icon: "plus") { haptic(); showPicker = true }
                            Text("Или напиши тренеру словами: «жим лёжа 3 по 10 на 60» — он запишет сам.")
                                .font(F.caption).foregroundStyle(Theme.text3)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    } header: {
                        FormHeader("Упражнения")
                    }
                    .listRowBackground(Theme.card)
                } else {
                    Section {
                        Button { haptic(); showPicker = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").font(.system(size: 16, weight: .heavy))
                                Text(exercises.isEmpty ? "Добавить упражнения" : "Добавить ещё упражнение")
                                    .font(F.headline)
                            }
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.accent.opacity(0.14)))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Theme.accent.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    }
                }

                Section {
                    if manual {
                        FieldRow(title: "Время", value: $duration, unit: "мин", integer: true)
                        FieldRow(title: "Сожжено", value: $calories, unit: "ккал", integer: true)
                        Button("Считать само") { withAnimation { manual = false } }
                            .font(F.sub.weight(.semibold))
                    } else if setBased {
                        summaryRow(left: timed ? "По таймеру" : "Посчитано само",
                                   value: "≈ \(fmt(minutes)) мин · \(fmt(estimated)) ккал")
                        Button("Указать время и калории вручную") {
                            duration = minutes; calories = estimated
                            withAnimation { manual = true }
                        }
                        .font(F.sub.weight(.semibold))
                    } else {
                        FieldRow(title: "Время", value: $duration, unit: "мин", integer: true)
                        summaryRow(left: "Сожжено ≈", value: "\(fmt(estimated)) ккал")
                        Button("Указать калории вручную") { calories = estimated; withAnimation { manual = true } }
                            .font(F.sub.weight(.semibold))
                    }
                } footer: {
                    Text(setBased && !manual && !timed
                         ? "Для силовых время не нужно: \(setsCount) \(Workout.word(setsCount, "подход", "подхода", "подходов")) × ~2 мин с отдыхом + 5 мин разминки. Калории — по поднятым килограммам и твоему весу \(fmt(store.currentWeight, 1)) кг: чем тяжелее и больше повторов, тем больше."
                         : "Калории считаются по типу тренировки, времени и твоему весу \(fmt(store.currentWeight, 1)) кг.")
                }
                .listRowBackground(Theme.card)

                Section(header: FormHeader("Заметка")) {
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

    private func summaryRow(left: String, value: String) -> some View {
        HStack {
            Text(left)
            Spacer()
            Text(value).font(.body.weight(.semibold)).foregroundStyle(Theme.kcal)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let w = workout else { return }
        type = w.type; title = w.title; date = w.date; duration = w.durationMin
        calories = w.calories; exercises = w.exercises; note = w.note
        timed = w.timed == true
        manual = w.manual == true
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
                        durationMin: manual ? duration : minutes, calories: manual ? calories : estimated,
                        exercises: cleaned, note: note,
                        timed: timed ? true : nil, manual: manual ? true : nil)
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
