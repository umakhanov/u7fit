import SwiftUI

struct CoachView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var embedded = false
    @State private var slowHint = false
    @State private var requestID = UUID()

    @State private var messages: [CoachMessage] = []
    @State private var input = ""
    @State private var thinking = false
    @State private var editWorkout: Workout? = nil
    @State private var editMessageID: UUID? = nil
    @FocusState private var focused: Bool

    private let suggestions = ["Жим лёжа 3×12 по 100 кг", "Составь тренировку на сегодня", "Спланируй мою неделю",
                               "Как накачать грудь?", "Сколько отдыхать между подходами?"]

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        header
                        ForEach(messages) { m in
                            bubble(m).id(m.id)
                        }
                        if thinking {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    FlanteLogo(size: 16, showBall: false)
                                    Text(slowHint ? "Подожди чуть-чуть, ещё думаю…" : "Тренер печатает")
                                        .font(.caption).foregroundStyle(Theme.text2)
                                    TypingDots()
                                }
                                .padding(.horizontal, 14).padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("typing")
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _ in
                    withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                }
                .onChange(of: thinking) { t in
                    if t { withAnimation { proxy.scrollTo("typing", anchor: .bottom) } }
                }
            }
            .background(
                ZStack {
                    Theme.bg
                    Circle().fill(Theme.accent.opacity(0.28)).frame(width: 300).blur(radius: 120).offset(x: -120, y: -340)
                }
                .ignoresSafeArea()
            )
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(messages.isEmpty ? "" : "Тренер")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if !embedded { Button("Закрыть") { dismiss() } }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if !messages.isEmpty {
                        Button { withAnimation { messages.removeAll() } } label: { Image(systemName: "square.and.pencil") }
                    }
                }
            }
            .sheet(item: $editWorkout) { w in
                EditWorkoutSheet(workout: w).environmentObject(store)
                    .onDisappear {
                        if store.db.workouts.contains(where: { $0.id == w.id }), let id = editMessageID,
                           let i = messages.firstIndex(where: { $0.id == id }) {
                            messages[i].saved = true
                        }
                    }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            FlanteLogo(size: 30, showBall: false)
                .padding(.top, messages.isEmpty ? 30 : 6)
            Text(store.db.profile.name.isEmpty ? "Над чем поработаем сегодня?" : "Привет, \(store.db.profile.name), над чем поработаем сегодня?")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            if messages.isEmpty {
                Text("Пиши, что сделал на тренировке — запишу подходы и посчитаю калории. Или спроси про технику и программы.")
                    .font(.subheadline).foregroundStyle(Theme.text2)
                VStack(spacing: 10) {
                    ForEach(suggestions, id: \.self) { sug in
                        Button { send(sug) } label: {
                            HStack {
                                Text(sug).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                Spacer()
                                Image(systemName: "arrow.right").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 15)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func bubble(_ m: CoachMessage) -> some View {
        if m.role == "user" {
            HStack {
                Spacer(minLength: 50)
                Text(m.text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.accentGradient))
                    .foregroundStyle(Theme.onAccent)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    Text(m.text)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.stroke))
                        .textSelection(.enabled)
                    Spacer(minLength: 30)
                }
                if let w = m.workout { workoutCard(w, message: m) }
            }
        }
    }

    private func workoutCard(_ w: Workout, message: CoachMessage) -> some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconBadge(system: w.type.icon, color: w.type.color, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(w.displayTitle).font(.headline)
                        Text("\(fmt(w.durationMin)) мин · \(fmt(w.calories)) ккал" + (w.volume > 0 ? " · \(fmt(w.volume)) кг объём" : ""))
                            .font(.caption).foregroundStyle(Theme.text2)
                    }
                }
                ForEach(w.exercises) { ex in
                    HStack(alignment: .firstTextBaseline) {
                        Text(ex.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(summary(ex)).font(.caption.monospacedDigit()).foregroundStyle(Theme.text2)
                    }
                }
                if !w.exercises.isEmpty {
                    Button {
                        haptic(.medium)
                        var plan = w
                        plan.id = UUID()
                        WorkoutSession.shared.start(plan, store: store)
                    } label: {
                        Label("Начать тренировку", systemImage: "play.fill")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Capsule().stroke(Theme.accent, lineWidth: 1.5))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
                if message.saved {
                    Label("Сохранено в тренировки", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.good)
                } else {
                    HStack(spacing: 8) {
                        Button {
                            haptic(.medium)
                            store.upsertWorkout(w)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            mark(message.id)
                        } label: {
                            Label("Сохранить", systemImage: "checkmark")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(Capsule().fill(Theme.accentGradient))
                                .foregroundStyle(Theme.onAccent)
                        }
                        .buttonStyle(.plain)
                        Button {
                            editMessageID = message.id
                            editWorkout = w
                        } label: {
                            Label("Изменить", systemImage: "pencil")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(Capsule().fill(Theme.card2))
                                .foregroundStyle(Theme.text)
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

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Например: жим лёжа 3×12 по 100 кг", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.stroke))
            Button { send(input) } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.accentGradient))
                    .foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking ? 0.5 : 1)
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 8)
        .background(.ultraThinMaterial)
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
        let history = messages
        Task {
            do {
                let r = try await store.askCoach(history)
                await MainActor.run {
                    var msg = CoachMessage(role: "assistant", text: r.reply ?? "")
                    if let w = r.workout {
                        // If this extends a not-yet-saved workout from the chat, keep its id so «Сохранить» replaces it.
                        var workout = w.toWorkout(date: Date())
                        if let prev = messages.last(where: { $0.workout != nil && !$0.saved })?.workout {
                            workout.id = prev.id
                            workout.date = prev.date
                        }
                        msg.workout = workout
                    }
                    thinking = false
                    store.setFlag("coach")
                    withAnimation(.spring()) { messages.append(msg) }
                }
            } catch {
                await MainActor.run {
                    thinking = false
                    let msg = error.localizedDescription
                    let text = msg.contains("Сессия") ? msg : "Временная ошибка, повтори через 5 минут 🙏"
                    withAnimation { messages.append(CoachMessage(role: "assistant", text: text)) }
                }
            }
        }
    }
}

struct TypingDots: View {
    @State private var phase = 0.0
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle().fill(Theme.text2).frame(width: 7, height: 7)
                    .opacity(0.35 + 0.65 * max(0, sin(phase + Double(i) * 0.9)))
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { phase = .pi * 2 }
        }
    }
}

/// Simple wrapping chips.
struct FlowChips: View {
    var items: [String]
    var onTap: (String) -> Void

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows(), id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { item in
                        Button { onTap(item) } label: {
                            Text(item).font(.caption.weight(.semibold))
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
