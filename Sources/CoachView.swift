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
    @FocusState private var focused: Bool

    private let suggestions: [(String, String)] = [
        ("list.bullet.rectangle", "Составь тренировку на сегодня"),
        ("calendar", "Спланируй мою неделю"),
        ("questionmark.circle", "Сколько отдыхать между подходами?")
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
                    .padding(.vertical, S.m)
                }
                .scrollDismissesKeyboard(.interactively)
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
        .onAppear {
            if let id = AppNav.shared.coachWorkoutID, let w = store.db.workouts.first(where: { $0.id == id }) {
                AppNav.shared.coachWorkoutID = nil
                var m = CoachMessage(role: "assistant", text: "Дописываем «\(w.displayTitle)». Напиши, что ещё сделал, — добавлю сюда и пересчитаю время и калории.")
                m.workout = w
                m.saved = true
                messages = [m]
            }
            if let d = AppNav.shared.coachDraft { AppNav.shared.coachDraft = nil; send(d) }
            if let p = AppNav.shared.coachPrefill { AppNav.shared.coachPrefill = nil; input = p; focused = true }
        }
        .sheet(item: $planPick) { p in
            ExerciseLogSheet(name: p.item.name, detail: p.item.detail, plannedSets: p.item.sets, plannedReps: p.item.reps, rest: p.item.rest)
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

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.card))
                    .foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
            Spacer()
            VStack(spacing: 1) {
                Text("Тренер").font(F.headline).foregroundStyle(Theme.text)
                Text(thinking ? "печатает…" : "тренировки и восстановление").font(F.caption).foregroundStyle(Theme.text3)
            }
            Spacer()
            Button {
                haptic()
                withAnimation { messages.removeAll() }
            } label: {
                Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.card))
                    .foregroundStyle(messages.isEmpty ? Theme.text3 : Theme.text)
            }
            .buttonStyle(.plain)
            .disabled(messages.isEmpty)
        }
        .padding(.horizontal, S.page)
        .padding(.vertical, 10)
        .background(Theme.bg)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    // MARK: Empty state

    private var intro: some View {
        VStack(alignment: .leading, spacing: S.l) {
            VStack(alignment: .leading, spacing: S.s) {
                Text(store.db.profile.name.isEmpty ? "Чем займёмся?" : "\(store.db.profile.name), чем займёмся?")
                    .font(F.display).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Я помогаю с тренировками: составлю план, подскажу технику и сам запишу то, что ты сделал.")
                    .font(F.body).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Как записать тренировку").font(F.headline).foregroundStyle(Theme.text)
                Text("Пиши как другу: упражнение, подходы × повторения и вес. Можно всё сразу.")
                    .font(F.sub).foregroundStyle(Theme.text2)
                VStack(alignment: .leading, spacing: 6) {
                    example("Жим лёжа 3 по 10 на 60 кг")
                    example("Подтягивания 4×8, отжимания 3×20")
                    example("Бегал 30 минут, 5 км")
                }
                Text("Тренер сам сохранит тренировку в историю — потом можно поправить.")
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
                if !m.text.isEmpty { RichText(text: m.text) }
                if let p = m.plan { planCard(p) }
                if let w = m.workout { workoutCard(w, message: m) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var typing: some View {
        HStack(spacing: 10) {
            TypingDots()
            Text(slowHint ? "Подожди чуть-чуть, ещё думаю…" : "Тренер печатает")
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
                    Text(t).font(F.caption).foregroundStyle(Theme.text3)
                        .padding(.horizontal, S.m).padding(.top, 10).padding(.bottom, 4)
                }
                ForEach(Array(b.items.enumerated()), id: \.offset) { idx, it in
                    if idx > 0 { RowDivider(inset: 72) }
                    Button { haptic(); planPick = PlanPick(item: it) } label: {
                    HStack(alignment: .center, spacing: 12) {
                        ExerciseVisual(name: it.name, size: 46, corner: 11)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.name).font(F.body.weight(.medium)).foregroundStyle(Theme.text)
                            let sub = [it.detail, it.rest.map { "отдых \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                            if !sub.isEmpty {
                                Text(sub).font(F.caption).foregroundStyle(Theme.text3).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 8)
                        if let sets = it.sets, sets > 0 {
                            Text("\(sets) × \(it.reps ?? "—")").font(F.number(15)).foregroundStyle(Theme.text)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(Theme.card2))
                        }
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                    }
                    .padding(.horizontal, S.m).padding(.vertical, 10)
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Открыть упражнение: как делать и записать подходы")
                }
            }

            Label("Нажми на упражнение — покажу, как делать, и сразу запишешь подходы", systemImage: "hand.tap")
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
            if !w.exercises.isEmpty {
                Button {
                    haptic(.medium)
                    WorkoutSession.shared.start(w, store: store)
                    dismiss()
                } label: {
                    Label("Начать эту тренировку", systemImage: "play.fill")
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
                                Text(ex.name).font(F.sub.weight(.medium))
                                Spacer()
                                Text(summary(ex)).font(F.caption.monospacedDigit()).foregroundStyle(Theme.text2)
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
                if message.superseded {
                    Text("Обновлено ниже ↓").font(F.caption).foregroundStyle(Theme.text3)
                } else if message.removed {
                    Label("Отменено — не записано", systemImage: "arrow.uturn.backward")
                        .font(F.sub.weight(.semibold)).foregroundStyle(Theme.text3)
                } else if message.saved {
                    HStack {
                        Label("Записано", systemImage: "checkmark.circle.fill")
                            .font(F.sub.weight(.semibold)).foregroundStyle(Theme.good)
                        Spacer()
                        Button("Изменить") { editMessageID = message.id; editWorkout = store.db.workouts.first { $0.id == w.id } ?? w }
                            .font(F.sub.weight(.semibold)).foregroundStyle(Theme.accent)
                        Button("Отменить") {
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
                            Text("Изменить").font(F.sub.weight(.semibold))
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
                            Text("Сохранить").font(F.sub.weight(.semibold))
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
        guard let first = ex.sets.first else { return "" }
        let same = ex.sets.allSatisfy { $0.reps == first.reps && $0.weight == first.weight }
        if same {
            return "\(ex.sets.count)×\(fmt(first.reps))" + (first.weight > 0 ? " · \(fmt(first.weight, 1)) кг" : "")
        }
        return ex.sets.map { "\(fmt($0.reps))" + ($0.weight > 0 ? "×\(fmt($0.weight, 1))" : "") }.joined(separator: ", ")
    }

    // MARK: Input

    private var canSend: Bool { !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !thinking }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Например: присед 4×8 по 80", text: $input, axis: .vertical)
                .font(F.body)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(focused ? Theme.accent : Theme.stroke))
            Button { send(input) } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(canSend ? Theme.accent : Theme.card2))
                    .foregroundStyle(canSend ? Theme.onAccent : Theme.text3)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
        }
        .padding(.horizontal, S.page).padding(.vertical, 10)
        .background(Theme.bg)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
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
        withAnimation { messages.append(CoachMessage(role: "user", text: text)) }
        thinking = true
        slowHint = false
        let rid = UUID()
        requestID = rid
        DispatchQueue.main.asyncAfter(deadline: .now() + 9) {
            if thinking && requestID == rid { withAnimation { slowHint = true } }
        }
        let history = messages.filter { !$0.offTopic }
        Task {
            do {
                let r = try await store.askCoach(history)
                await MainActor.run {
                    var msg = CoachMessage(role: "assistant", text: (r.reply ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                    msg.offTopic = r.offTopic == true
                    msg.plan = r.plan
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
                    let text = msg.contains("Сессия") ? msg : "Временная ошибка, повтори через 5 минут"
                    withAnimation { messages.append(CoachMessage(role: "assistant", text: text)) }
                }
            }
        }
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
