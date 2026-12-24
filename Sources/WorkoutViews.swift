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
                    PageHeader(title: L("Тренировки"), subtitle: LF("Неделя {0}", "\(weekNumber)")) {
                        HeaderButton(icon: "plus", filled: true) { showAdd = true }
                    }
                    coachCard
                    logHowTo
                    stats
                    StrengthCard()
                    MuscleMapCard()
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
                    Toast(text: LF("«{0}» удалена", "\(d.displayTitle)"), action: L("Вернуть")) {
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
                    Text(L("Спросить тренера")).font(F.title)
                    Text(L("Составит план, разберёт технику или запишет подходы из обычного текста."))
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
            Text(L("Сделал тренировку? Запиши одним из способов"))
                .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                .padding(.horizontal, S.m).padding(.top, 14).padding(.bottom, 6)
            Button {
                haptic()
                AppNav.shared.coachPrefill = L("Сделал: ")
                AppNav.shared.showCoach = true
            } label: {
                ListRow(icon: "text.bubble", tint: Theme.accent, title: L("Написать словами"),
                        subtitle: L("«Жим лёжа 3 по 10 на 60 кг, подтягивания 4 по 8» — тренер сам разберёт и сохранит")) {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
            .buttonStyle(.plain)
            RowDivider(inset: 66)
            Button { haptic(); showAdd = true } label: {
                ListRow(icon: "photo.on.rectangle", tint: Theme.accent, title: L("Выбрать упражнения"),
                        subtitle: L("Каталог с фото: отмечаешь, что делал, и вписываешь подходы")) {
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
                Text(L("Последние 7 дней")).font(F.headline)
                HStack(spacing: 0) {
                    stat("\(week.count)", L("тренировок"))
                    stat(fmt(week.reduce(0) { $0 + $1.durationMin }), L("минут"))
                    stat(fmt(week.reduce(0) { $0 + $1.calories }), L("ккал"))
                    stat("\(store.workoutStreakDays)", L("серия"))
                }
                Chart(days) { d in
                    BarMark(x: .value(L("День"), d.date, unit: .day), y: .value(L("мин"), max(d.minutes, hasData ? 0 : 1)), width: .ratio(0.5))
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
        SectionLabel(title: L("История"), trailing: store.db.workouts.isEmpty ? nil : "\(store.db.workouts.count)")
        if store.db.workouts.isEmpty {
            Card(padding: S.l) {
                VStack(alignment: .leading, spacing: S.m) {
                    Text(L("Пока пусто")).font(F.headline)
                    Text(L("Нажми «+» или напиши тренеру — упражнения, подходы и вес запишутся сами."))
                        .font(F.sub).foregroundStyle(Theme.text2)
                    PrimaryButton(title: L("Записать тренировку"), icon: "plus") { showAdd = true }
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
                                Button { WorkoutSession.shared.start(w, store: store) } label: { Label(L("Начать снова"), systemImage: "play.fill") }
                                Button(role: .destructive) { delete(w) } label: { Label(L("Удалить"), systemImage: "trash") }
                            }
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                    .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
                }
            }
            Text(L("Смахни тренировку влево, чтобы удалить")).font(F.caption).foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity)
            if grouped.count > limit {
                SecondaryButton(title: L("Показать ещё")) { withAnimation { limit += 15 } }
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
                                    bigStat("\(w.setsCount)", Workout.word(w.setsCount, L("подход"), L("подхода"), L("подходов")))
                                    bigStat(fmt(w.durationMin), L("мин"))
                                    bigStat(fmt(w.calories), L("ккал"))
                                } else {
                                    bigStat(fmt(w.durationMin), L("минут"))
                                    bigStat(fmt(w.calories), L("ккал"))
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
                                    Text(L("Пересчитать по подходам")).font(F.headline).foregroundStyle(Theme.text)
                                    Text(LF("{0} подходов — это примерно {1} мин и {2} ккал, а не {3} мин", "\(w.setsCount)", "\(fmt(store.estimateMinutes(w.exercises)))", "\(fmt(store.estimateCalories(type: w.type, minutes: store.estimateMinutes(w.exercises), exercises: w.exercises)))", "\(fmt(w.durationMin))"))
                                        .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(S.m)
                            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.accentSoft))
                        }
                        .buttonStyle(PressStyle())
                    }

                    if w.isSetBased && w.manual != true {
                        Card { KcalBreakdown(exercises: w.exercises, minutes: w.durationMin, bodyWeight: store.weight(at: w.date)) }
                    }

                    ForEach(w.exercises) { ex in
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    ExerciseVisual(name: ex.name, size: 46, corner: 11)
                                    Text(ex.name.loc).font(.headline)
                                    Spacer()
                                    let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                                    VStack(alignment: .trailing, spacing: 2) {
                                        if let t = SetFormat.total(ex.sets, mode) {
                                            Text(t).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                                        }
                                        Text(LF("≈ {0} ккал", fmt(store.exerciseKcal(ex, bodyWeight: store.weight(at: w.date))))).font(F.caption).foregroundStyle(Theme.kcal)
                                    }
                                }
                                let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                                ForEach(Array(ex.sets.enumerated()), id: \.element.id) { i, s in
                                    HStack {
                                        Text("\(i + 1)")
                                            .font(.caption.weight(.bold))
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(Theme.card2))
                                        Text(mode == .hold ? LF("{0} сек", "\(fmt(s.reps))") : mode == .bodyweight ? LF("{0} раз", "\(fmt(s.reps))") : LF("{0} повт.", "\(fmt(s.reps))"))
                                            .font(.subheadline)
                                        Spacer()
                                        if s.weight > 0 {
                                            Text(mode == .weighted ? LF("{0} кг", "\(fmt(s.weight, 1))") : LF("+{0} кг", "\(fmt(s.weight, 1))"))
                                                .font(.subheadline.weight(.semibold))
                                            if mode == .bodyweight && SetMode.liftsWholeBody(ex.name) {
                                                Text("= \(fmt(store.currentWeight + s.weight, 1))").font(.caption).foregroundStyle(Theme.text3)
                                            }
                                        } else if mode == .bodyweight {
                                            Text(L("свой вес")).font(.subheadline).foregroundStyle(Theme.text3)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !w.note.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L("Заметка")).font(.caption).foregroundStyle(Theme.text2)
                                Text(w.note)
                            }
                        }
                    }

                    Button {
                        haptic()
                        AppNav.shared.coachWorkoutID = w.id
                        AppNav.shared.coachPrefill = L("Ещё сделал: ")
                        AppNav.shared.showCoach = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "text.bubble").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("Дописать через тренера")).font(F.headline).foregroundStyle(Theme.text)
                                Text(L("Напиши «ещё жим 3 по 10 на 50» — добавится сюда, время и калории пересчитаются"))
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
                        GradientButton(title: L("Начать эту тренировку"), icon: "play.fill") {
                            WorkoutSession.shared.start(w, store: store)
                        }
                    }

                    if !w.exercises.isEmpty && !Calendar.current.isDateInToday(w.date) {
                        SecondaryButton(title: L("Повторить сегодня"), icon: "arrow.uturn.forward") {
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
                        Label(L("Удалить тренировку"), systemImage: "trash")
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.bad.opacity(0.12)))
                    }
                    .foregroundStyle(Theme.bad)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle(L("Тренировка"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L("Изменить")) { editing = true }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $editing) { EditWorkoutSheet(workout: w).environmentObject(store) }
            .confirmationDialog(L("Удалить тренировку?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Удалить"), role: .destructive) {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { store.deleteWorkout(id) }
                }
            }
        } else {
            Text(L("Тренировка удалена")).foregroundStyle(Theme.text2)
        }
    }

    private func calcNote(_ w: Workout) -> String {
        if w.manual == true { return L("Время и калории указаны вручную") }
        if w.timed == true { return LF("Время по таймеру · калории по весу {0} кг", "\(fmt(store.currentWeight, 1))") }
        if w.isSetBased { return LF("≈ {0} мин с отдыхом · калории по весу {1} кг — считается само", "\(fmt(w.durationMin))", "\(fmt(store.currentWeight, 1))") }
        return LF("Калории ≈ интенсивность × твой вес {0} кг × время", "\(fmt(store.currentWeight, 1))")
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
    private var bodyWeight: Double { store.weight(at: date) }
    private var estimated: Double { store.estimateCalories(type: type, minutes: minutes, exercises: exercises, bodyWeight: bodyWeight) }
    @State private var question: String? = nil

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
                    TextField(L("Название (необязательно)"), text: $title)
                    DatePicker(L("Когда"), selection: $date, in: ...Date().addingTimeInterval(86400))
                }
                .listRowBackground(Theme.card)

                ForEach($exercises) { $ex in
                    Section {
                        HStack(spacing: 12) {
                            ExerciseVisual(name: ex.name, size: 46, corner: 11)
                                .onTapGesture { if !ex.name.isEmpty { infoName = ex.name } }
                            TextField(L("Упражнение"), text: $ex.name).font(.headline)
                        }
                        let mode = SetMode.of(ex.name, custom: store.db.customExercises ?? [])
                        SetColumns(mode: mode, name: ex.name)
                        ForEach($ex.sets) { $s in
                            HStack(spacing: 10) {
                                Text("\((ex.sets.firstIndex(where: { $0.id == s.id }) ?? 0) + 1)")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Theme.card2))
                                SetFields(mode: mode, set: $s, bodyWeight: store.currentWeight,
                                          wholeBody: SetMode.liftsWholeBody(ex.name), vPad: 6, name: ex.name)
                                Spacer(minLength: 0)
                            }
                        }
                        .onDelete { ex.sets.remove(atOffsets: $0) }
                        SetIssuesView(name: ex.name, sets: $ex.sets)
                        if !ex.sets.isEmpty {
                            HStack {
                                Text(L("Работа в упражнении")).font(F.caption).foregroundStyle(Theme.text3)
                                Spacer()
                                Text(LF("≈ {0} ккал", fmt(store.exerciseKcal(ex, bodyWeight: bodyWeight)))).font(F.number(14)).foregroundStyle(Theme.kcal)
                            }
                        }
                        if mode != .weighted {
                            SetModeHint(mode: mode, bodyWeight: store.currentWeight, hasWeighIn: !store.sortedWeights.isEmpty)
                        }
                        HStack {
                            Button {
                                haptic()
                                let last = ex.sets.last ?? WorkoutSet()
                                ex.sets.append(WorkoutSet(reps: last.reps, weight: last.weight))
                            } label: {
                                Label(L("Подход"), systemImage: "plus")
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
                                Text(L("Упражнений пока нет")).font(F.headline).foregroundStyle(Theme.text)
                                Text(L("Выбери из базы с фото, что делал. Подходы и вес впишешь сразу после."))
                                    .font(F.sub).foregroundStyle(Theme.text2)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            GradientButton(title: L("Добавить упражнения"), icon: "plus") { haptic(); showPicker = true }
                            Text(L("Или напиши тренеру словами: «жим лёжа 3 по 10 на 60» — он запишет сам."))
                                .font(F.caption).foregroundStyle(Theme.text3)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    } header: {
                        FormHeader(L("Упражнения"))
                    }
                    .listRowBackground(Theme.card)
                } else {
                    Section {
                        Button { haptic(); showPicker = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").font(.system(size: 16, weight: .heavy))
                                Text(exercises.isEmpty ? L("Добавить упражнения") : L("Добавить ещё упражнение"))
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
                    if manual && setBased && exercises != (workout?.exercises ?? []) {
                        Button { haptic(); withAnimation { manual = false; timed = true } } label: {
                            Label(LF("Подходы изменились. Пересчитать: ≈ {0} ккал", fmt(store.estimateCalories(type: type, minutes: duration, exercises: exercises, bodyWeight: bodyWeight))), systemImage: "arrow.triangle.2.circlepath")
                                .font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                        }
                    }
                    if manual {
                        FieldRow(title: L("Время"), value: $duration, unit: L("мин"), integer: true)
                        FieldRow(title: L("Сожжено"), value: $calories, unit: L("ккал"), integer: true)
                        Button(L("Считать само")) { withAnimation { manual = false } }
                            .font(F.sub.weight(.semibold))
                    } else if setBased {
                        summaryRow(left: timed ? L("По таймеру") : L("Посчитано само"),
                                   value: LF("≈ {0} мин · {1} ккал", "\(fmt(minutes))", "\(fmt(estimated))"))
                        Button(L("Указать время и калории вручную")) {
                            duration = minutes; calories = estimated
                            withAnimation { manual = true }
                        }
                        .font(F.sub.weight(.semibold))
                    } else {
                        FieldRow(title: L("Время"), value: $duration, unit: L("мин"), integer: true)
                        summaryRow(left: L("Сожжено ≈"), value: LF("{0} ккал", "\(fmt(estimated))"))
                        Button(L("Указать калории вручную")) { calories = estimated; withAnimation { manual = true } }
                            .font(F.sub.weight(.semibold))
                    }
                } footer: {
                    Text(setBased && !manual && !timed
                         ? LF("Для силовых время не нужно: {0} {1} × ~2 мин с отдыхом + 5 мин разминки. Калории — по весу, повторам, мышцам и твоему весу {2} кг.", "\(setsCount)", "\(Workout.word(setsCount, L("подход"), L("подхода"), L("подходов")))", "\(fmt(store.currentWeight, 1))")
                         : LF("Калории считаются по типу тренировки, времени и твоему весу {0} кг.", "\(fmt(store.currentWeight, 1))"))
                }
                .listRowBackground(Theme.card)

                Section(header: FormHeader(L("Заметка"))) {
                    TextField(L("Самочувствие, рекорды…"), text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
                .listRowBackground(Theme.card)

                Section {
                    GradientButton(title: workout == nil ? L("Сохранить тренировку") : L("Сохранить изменения"), icon: "checkmark") { trySave() }
                        .disabled(SetCheck.wrong(exercises, store: store)).opacity(SetCheck.wrong(exercises, store: store) ? 0.45 : 1)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .darkForm()
            .keyboardDoneButton()
            .navigationTitle(workout == nil ? L("Новая тренировка") : L("Изменить"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } }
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
            .alert(L("Проверь вес"), isPresented: Binding(get: { question != nil }, set: { if !$0 { question = nil } })) {
                Button(L("Да, верно")) { save() }
                Button(L("Исправить"), role: .cancel) {}
            } message: { Text(question ?? "") }
        }
    }

    private func trySave() {
        if exercises != (workout?.exercises ?? []), let q = SetCheck.question(exercises, store: store) { question = q } else { save() }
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
                        Label(LF("Добавить «{0}»", "\(query)"), systemImage: "plus")
                    }
                    .listRowBackground(Theme.card)
                }
                ForEach(filtered, id: \.self) { name in
                    Button {
                        onPick(name); dismiss()
                    } label: {
                        Text(name.loc).foregroundStyle(Theme.text)
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .darkForm()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Найти или вписать своё"))
            .navigationTitle(L("Упражнение"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct NameBox: Identifiable { let id: String }
