import SwiftUI

/// Chat with the coach. Opens full screen from «Сегодня» and «Тренировки».
struct CoachView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var slowHint = false
    @State private var requestID = UUID()

    @State private var messages: [CoachMessage] = []
    @State private var input = ""
    @State private var thinking = false
    @State private var editWorkout: Workout? = nil
    @State private var editMessageID: UUID? = nil
    @State private var planPick: PlanPick? = nil
    @State private var chatID = UUID()
    @State private var showHistory = false
    @State private var history: [CoachChat] = []
    @FocusState private var focused: Bool

    private let quick: [String] = [L("Составь тренировку на сегодня"), L("Что мне делать завтра?"), L("Как мой прогресс?"), L("Растяжка на 10 минут")]
    private var chips: [String] { if let n = messages.last?.next, !n.isEmpty { return n }; return quick }

    private let suggestions: [(String, String)] = [
        ("list.bullet.rectangle", L("Составь тренировку на сегодня")),
        ("calendar", L("Спланируй мою неделю")),
        ("house", L("Тренировка дома без снарядов")),
        ("figure.flexibility", L("Растяжка на 10 минут")),
        ("chart.line.uptrend.xyaxis", L("Как мой прогресс?"))
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: S.m) {
                        if messages.isEmpty { intro }
                        ForEach(messages) { m in
                            message(m).id(m.id)
                        }
                        if thinking {
                            typing.id("typing")
                        }
                    }
                    .padding(.horizontal, S.page)
                    .padding(.top, S.m)
                    .padding(.bottom, S.l)
                }
                .scrollDismissesKeyboard(.interactively)
                .onAppear { if let last = messages.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
                .onChange(of: chatID) { _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { if let last = messages.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
                }
                .onChange(of: messages.count) { _ in
                    withAnimation { proxy.scrollTo(messages.last?.id, anchor: .top) }
                }
                .onChange(of: thinking) { t in
                    if t { withAnimation { proxy.scrollTo("typing", anchor: .bottom) } }
                }
            }
            inputBar
        }
        .background(AppBackground())
        .onChange(of: messages) { _ in persist() }
        .sheet(isPresented: $showHistory) {
            CoachHistorySheet(chats: history, current: chatID,
                              open: { c in chatID = c.id; messages = c.messages; showHistory = false },
                              remove: { c in
                                  CoachChats.delete(c.id, login: store.login)
                                  history.removeAll { $0.id == c.id }
                                  if c.id == chatID { chatID = UUID(); messages = [] }
                              })
        }
        .onAppear {
            // continue the last conversation unless the screen was opened for a specific task
            let nav = AppNav.shared
            if nav.coachWorkoutID == nil, nav.coachDraft == nil, messages.isEmpty, let last = CoachChats.load(store.login).first {
                chatID = last.id
                messages = last.messages
            }
            if let id = AppNav.shared.coachWorkoutID, let w = store.db.workouts.first(where: { $0.id == id }) {
                AppNav.shared.coachWorkoutID = nil
                var m = CoachMessage(role: "assistant", text: LF("Дописываем «{0}». Напиши, что ещё сделал, — добавлю сюда и пересчитаю время и калории.", "\(w.displayTitle)"))
                m.workout = w
                m.saved = true
                messages = [m]
            }
            if let d = AppNav.shared.coachDraft { AppNav.shared.coachDraft = nil; send(d) }
            if let p = AppNav.shared.coachPrefill { AppNav.shared.coachPrefill = nil; input = p; focused = true }
        }
        .sheet(item: $planPick) { p in
            ExerciseLogSheet(name: p.item.name, detail: p.item.detail, plannedSets: p.item.sets, plannedReps: p.item.reps, rest: p.item.rest, plannedWeight: p.item.weight)
                .environmentObject(store)
        }
        .sheet(item: $editWorkout) { w in
            EditWorkoutSheet(workout: w).environmentObject(store)
                .onDisappear {
                    if store.db.workouts.contains(where: { $0.id == w.id }), let id = editMessageID {
                        mark(id)
                    }
                }
        }
    }

    // MARK: Top bar (own bar — nothing overlaps the status bar)

    private func barButton(_ icon: String, dim: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                .frame(width: 40, height: 40)
                .foregroundStyle(dim ? Theme.text3 : Theme.text)
                .liquidGlass(in: Circle(), interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            barButton("chevron.down") { dismiss() }
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Circle().fill(Theme.accent).frame(width: 40, height: 40)
                        .overlay(Image(systemName: "figure.strengthtraining.traditional").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.onAccent))
                    Circle().fill(Theme.good).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Theme.bg, lineWidth: 2))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(L("Тренер")).font(F.headline).foregroundStyle(Theme.text)
                    Text(thinking ? L("печатает…") : L("на связи")).font(F.caption).foregroundStyle(thinking ? Theme.accent : Theme.text3)
                }
            }
            .padding(.leading, 4)
            Spacer(minLength: 4)
            barButton("clock.arrow.circlepath") {
                haptic()
                focused = false
                history = CoachChats.load(store.login)
                showHistory = true
            }
            barButton("square.and.pencil", dim: messages.isEmpty) {
                haptic()
                withAnimation { chatID = UUID(); messages.removeAll() }
            }
            .disabled(messages.isEmpty)
        }
        .padding(.horizontal, S.page)
        .padding(.top, 6).padding(.bottom, 10)
    }

    // MARK: Empty state

    private var intro: some View {
        VStack(alignment: .leading, spacing: S.l) {
            VStack(alignment: .leading, spacing: S.s) {
                Text(store.db.profile.name.isEmpty ? L("Чем займёмся?") : LF("{0}, чем займёмся?", "\(store.db.profile.name)"))
                    .font(F.display).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Смотрю твой дневник и рабочие веса: составлю тренировку под тебя, подскажу технику и запишу, что сделал."))
                    .font(F.body).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Как записать тренировку")).font(F.headline).foregroundStyle(Theme.text)
                Text(L("Пиши как другу: упражнение, подходы × повторения и вес. Можно всё сразу."))
                    .font(F.sub).foregroundStyle(Theme.text2)
                VStack(alignment: .leading, spacing: 6) {
                    example(L("Жим лёжа 3 по 10 на 60 кг"))
                    example(L("Подтягивания 4×8, отжимания 3×20"))
                    example(L("Бегал 30 минут, 5 км"))
                }
                Text(L("Тренер сам сохранит тренировку в историю — потом можно поправить."))
                    .font(F.caption).foregroundStyle(Theme.text3)
            }
            .padding(S.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
            VStack(spacing: 0) {
                ForEach(Array(suggestions.enumerated()), id: \.offset) { i, s in
                    if i > 0 { RowDivider(inset: 52) }
                    Button { send(s.1) } label: {
                        ListRow(icon: s.0, tint: Theme.accent, title: s.1) {
                            Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        }
        .padding(.top, S.l)
    }

    private func example(_ t: String) -> some View {
        Button { input = t; focused = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "text.cursor").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.accent)
                Text(t).font(F.sub.weight(.medium)).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
        }
        .buttonStyle(.plain)
    }

    // MARK: Messages

    @ViewBuilder
    private func message(_ m: CoachMessage) -> some View {
        if m.role == "user" {
            HStack {
                Spacer(minLength: 56)
                Text(m.text)
                    .font(F.body)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.accent))
                    .foregroundStyle(Theme.onAccent)
            }
        } else if m.offTopic {
            HStack(spacing: 10) {
                Image(systemName: "nosign").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text3)
                Text(m.text).font(F.sub.weight(.medium)).foregroundStyle(Theme.text2)
            }
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().stroke(Theme.stroke))
        } else {
            VStack(alignment: .leading, spacing: S.m) {
                if !m.text.isEmpty {
                    RichText(text: m.text)
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke))
                        .padding(.trailing, 28)
                }
                if let p = m.plan { planCard(p) }
                if let w = m.workout { workoutCard(w, message: m) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var typing: some View {
        HStack(spacing: 10) {
            TypingDots()
            Text(slowHint ? L("Подожди чуть-чуть, ещё думаю…") : L("Тренер печатает"))
                .font(F.sub).foregroundStyle(Theme.text2)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Capsule().fill(Theme.card))
    }

    // MARK: Plan

    private func planCard(_ p: CoachPlanDTO) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if let t = p.title, !t.isEmpty { Text(t).font(F.title).foregroundStyle(Theme.text) }
                if let i = p.intro, !i.isEmpty {
                    Text(i).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(S.m)

            ForEach(Array(p.blocks.enumerated()), id: \.offset) { _, b in
                if let t = b.title, !t.isEmpty {
                    HStack(spacing: 8) {
                        Text(t).font(p.week == true ? F.headline : F.caption).foregroundStyle(p.week == true ? Theme.text : Theme.text3)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if p.week == true, !p.toWorkout(day: b).exercises.isEmpty {
                            Button {
                                haptic(.medium)
                                WorkoutSession.shared.start(p.toWorkout(day: b), store: store)
                                dismiss()
                            } label: {
                                Label(L("Начать"), systemImage: "play.fill").font(F.caption.weight(.bold))
                                    .padding(.horizontal, 12).frame(minHeight: 34)
                                    .background(Capsule().fill(Theme.accent)).foregroundStyle(Theme.onAccent)
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityLabel(LF("Начать: {0}", t))
                        }
                    }
                    .padding(.horizontal, S.m).padding(.top, p.week == true ? 16 : 10).padding(.bottom, 4)
                }
                ForEach(Array(b.items.enumerated()), id: \.offset) { idx, it in
                    if idx > 0 { RowDivider(inset: 72) }
                    Button { haptic(); planPick = PlanPick(item: it) } label: {
                    HStack(alignment: .center, spacing: 12) {
                        ExerciseVisual(name: it.name, size: 46, corner: 11)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.name.loc).font(F.body.weight(.medium)).foregroundStyle(Theme.text)
                            let sub = [it.detail, it.rest.map { LF("отдых {0}", "\($0)") }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            if !sub.isEmpty {
                                Text(sub).font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 8)
                        if let sets = it.sets, sets > 0 {
                            VStack(alignment: .trailing, spacing: 3) {
                                Text("\(sets) × \(it.reps ?? "—")").font(F.number(15)).foregroundStyle(Theme.text)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Capsule().fill(Theme.card2))
                                if let w = it.weight, w > 0 {
                                    Text(LF("{0} кг", fmt(w, 1))).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent)
                                }
                            }
                        }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                    }
                    .padding(.horizontal, S.m).padding(.vertical, 10)
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L("Открыть упражнение: как делать и записать подходы"))
                }
            }

            Label(L("Нажми на упражнение — покажу, как делать, и сразу запишешь подходы"), systemImage: "hand.tap")
                .font(F.caption).foregroundStyle(Theme.text3)
                .padding(.horizontal, S.m).padding(.top, 8).padding(.bottom, 4)
                .fixedSize(horizontal: false, vertical: true)

            if let tips = p.tips, !tips.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(tips, id: \.self) { t in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Theme.accent).frame(width: 5, height: 5).offset(y: -2)
                            Text(t).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(S.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.card2.opacity(0.5))
            }

            let w = p.toWorkout()
            if p.week != true && !w.exercises.isEmpty {
                Button {
                    haptic(.medium)
                    WorkoutSession.shared.start(w, store: store)
                    dismiss()
                } label: {
                    Label(L("Начать эту тренировку"), systemImage: "play.fill")
                        .font(F.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(Theme.accent))
                        .foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(PressStyle())
                .padding(S.m)
            }
        }
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: S.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
    }

    // MARK: Logged workout

    private func workoutCard(_ w: Workout, message: CoachMessage) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    IconBadge(system: w.type.icon, color: w.type.color, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.displayTitle).font(F.headline)
                        Text(w.summary)
                            .font(F.caption).foregroundStyle(Theme.text2)
                    }
                }
                if !w.exercises.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(w.exercises.enumerated()), id: \.element.id) { i, ex in
                            if i > 0 { RowDivider(inset: 0) }
                            HStack(alignment: .firstTextBaseline) {
                                Text(ex.name.loc).font(F.sub.weight(.medium))
                                Spacer()
                                Text(summary(ex)).font(F.caption.monospacedDigit()).foregroundStyle(Theme.text2)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                if message.superseded {
                    Text(L("Обновлено ниже ↓")).font(F.caption).foregroundStyle(Theme.text3)
                } else if message.removed {
                    Label(L("Отменено — не записано"), systemImage: "arrow.uturn.backward")
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text3)
                } else if message.saved {
                    HStack {
                        Label(L("Записано"), systemImage: "checkmark.circle.fill")
                            .font(F.sub.weight(.semibold)).foregroundStyle(Theme.good)
                        Spacer()
                        Button(L("Изменить")) { editMessageID = message.id; editWorkout = store.db.workouts.first { $0.id == w.id } ?? w }
                            .font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                        Button(L("Отменить")) {
                            haptic()
                            store.deleteWorkout(w.id)
                            if let i = messages.firstIndex(where: { $0.id == message.id }) { withAnimation { messages[i].removed = true } }
                        }
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text2)
                        .padding(.leading, 10)
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            editMessageID = message.id
                            editWorkout = w
                        } label: {
                            Text(L("Изменить")).font(F.sub.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Capsule().fill(Theme.card2))
                                .foregroundStyle(Theme.text)
                        }
                        .buttonStyle(.plain)
                        Button {
                            haptic(.medium)
                            store.upsertWorkout(w)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            mark(message.id)
                        } label: {
                            Text(L("Сохранить")).font(F.sub.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Capsule().fill(Theme.accent))
                                .foregroundStyle(Theme.onAccent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func summary(_ ex: ExerciseEntry) -> String {
        SetFormat.summary(ex.sets, SetMode.of(ex.name, custom: store.db.customExercises ?? []))
    }

    // MARK: Input

    private var canSend: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !thinking }

    private var inputBar: some View {
        VStack(spacing: 10) {
            if !messages.isEmpty && !thinking && input.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(chips, id: \.self) { q in
                            Button { send(q) } label: {
                                Text(q).font(F.sub.weight(.medium)).foregroundStyle(Theme.text)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .liquidGlass(in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, S.page)
                }
                .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(L("Сообщение тренеру"), text: $input, axis: .vertical)
                    .font(F.body)
                    .lineLimit(1...5)
                    .focused($focused)
                    .padding(.leading, 18).padding(.vertical, 13)
                Button { send(input) } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(canSend ? Theme.accent : Theme.card2))
                        .foregroundStyle(canSend ? Theme.onAccent : Theme.text3)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .padding(.trailing, 5).padding(.bottom, 5)
            }
            .liquidGlass(in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(focused ? Theme.accent.opacity(0.7) : Color.clear, lineWidth: 1.5))
            .padding(.horizontal, S.page)
        }
        .padding(.top, 6).padding(.bottom, 8)
        .animation(.easeOut(duration: 0.2), value: input.isEmpty)
    }

    private func persist() {
        guard messages.contains(where: { $0.role == "user" }) else { return }
        CoachChats.save(CoachChat(id: chatID, updated: Date(), messages: messages), login: store.login)
    }

    // MARK: Logic

    private func mark(_ id: UUID) {
        if let i = messages.firstIndex(where: { $0.id == id }) {
            withAnimation { messages[i].saved = true }
        }
    }

    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !thinking else { return }
        haptic()
        input = ""
        if messages.last?.failed == true {
            messages.removeLast()
            if messages.last?.role == "user", messages.last?.text == text { messages.removeLast() }
        }
        withAnimation { messages.append(CoachMessage(role: "user", text: text)) }
        thinking = true
        slowHint = false
        let rid = UUID()
        requestID = rid
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
            if thinking && requestID == rid { withAnimation { slowHint = true } }
        }
        let history = messages.filter { !$0.offTopic && $0.failed != true }
        Task {
            do {
                let r = try await store.askCoach(history)
                await MainActor.run {
                    var msg = CoachMessage(role: "assistant", text: (r.reply ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                    msg.offTopic = r.offTopic == true
                    msg.plan = r.plan
                    msg.next = r.next
                    if let w = r.workout {
                        var workout = w.toWorkout(date: Date())
                        // extending the last workout from this chat keeps its id → replaces it
                        if let pi = messages.lastIndex(where: { $0.workout != nil && !$0.removed }), let prev = messages[pi].workout {
                            workout.id = prev.id
                            workout.date = prev.date
                            messages[pi].superseded = true
                        }
                        msg.workout = workout
                        if r.needInfo != true {
                            store.upsertWorkout(workout)
                            msg.saved = true
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                    }
                    thinking = false
                    store.setFlag("coach")
                    withAnimation(.spring(response: 0.4)) { messages.append(msg) }
                }
            } catch {
                await MainActor.run {
                    thinking = false
                    let msg = error.localizedDescription
                    var m = CoachMessage(role: "assistant", text: error is APIError ? msg : L("Нет ответа. Проверь интернет и попробуй ещё раз."))
                    if msg != AIConsent.refused { m.next = [text] }
                    m.failed = true          // one tap sends the same question again
                    withAnimation { messages.append(m) }
                }
            }
        }
    }
}

/// Past conversations with the coach: open one to read the plan or the workout again.
struct CoachHistorySheet: View {
    @State var chats: [CoachChat]
    let current: UUID
    let open: (CoachChat) -> Void
    let remove: (CoachChat) -> Void
    @Environment(\.dismiss) private var dismiss

    private func day(_ d: Date) -> String { DF.dayTitle(d) + ", " + DF.string(d, "HH:mm") }

    var body: some View {
        NavigationStack {
            Group {
                if chats.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 34)).foregroundStyle(Theme.text3)
                        Text(L("Здесь будут твои разговоры с тренером.")).font(F.body).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
                    }
                    .padding(40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(chats) { c in
                            Button { open(c) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: c.hasWorkout ? "checkmark.circle.fill" : c.hasPlan ? "list.bullet.rectangle" : "bubble.left")
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(c.hasWorkout ? Theme.accent : Theme.text2)
                                        .frame(width: 40, height: 40)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(c.title).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                                        Text(day(c.updated) + (c.hasWorkout ? " · " + L("тренировка записана") : c.hasPlan ? " · " + L("план") : ""))
                                            .font(F.caption).foregroundStyle(Theme.text3).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    if c.id == current { Circle().fill(Theme.accent).frame(width: 8, height: 8) }
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Theme.card)
                            .swipeActions {
                                Button(role: .destructive) {
                                    remove(c)
                                    chats.removeAll { $0.id == c.id }
                                } label: { Label(L("Удалить"), systemImage: "trash") }
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(AppBackground())
            .navigationTitle(L("Прошлые чаты"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Coach text: paragraphs and «• » bullet lines rendered as a tidy list.
struct RichText: View {
    var text: String
    var body: some View {
        let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("•") || line.hasPrefix("- ") || line.hasPrefix("— ") {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(Theme.accent).frame(width: 5, height: 5).offset(y: -3)
                        Text(String(line.drop { "•-— ".contains($0) })).font(F.body).foregroundStyle(Theme.text)
                    }
                } else {
                    Text(line).font(F.body).foregroundStyle(Theme.text)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
    }
}

/// Three pulsing dots; uses a timeline only while visible.
struct TypingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate * 5
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Theme.text2).frame(width: 6, height: 6)
                        .opacity(0.3 + 0.7 * max(0, sin(t + Double(i) * 0.9)))
                }
            }
        }
    }
}

/// Simple wrapping chips.
struct FlowChips: View {
    var items: [String]
    var onTap: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(rows(), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Button { onTap(item) } label: {
                            Text(item).font(F.caption.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(Theme.card))
                                .overlay(Capsule().stroke(Theme.stroke))
                                .foregroundStyle(Theme.text)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func rows() -> [[String]] {
        var out: [[String]] = []
        var row: [String] = []
        var len = 0
        for item in items {
            if len + item.count > 34 && !row.isEmpty {
                out.append(row)
                row = []
                len = 0
            }
            row.append(item)
            len += item.count
        }
        if !row.isEmpty { out.append(row) }
        return out
    }
}


struct PlanPick: Identifiable {
    let id = UUID()
    let item: CoachPlanItemDTO
}
