import SwiftUI

// MARK: - Logo

/// Flante mark: an athlete-shaped "F" with a ball.
struct FlanteLogo: View {
    var size: CGFloat = 80
    var color: Color = Theme.accent
    var ball: Color = Color(hex: 0xF3EBD3)
    var showBall = true

    var body: some View {
        let s = size
        ZStack(alignment: .topLeading) {
            Circle().fill(color)
                .frame(width: s * 0.24, height: s * 0.24)
                .offset(x: s * 0.27, y: s * 0.02)
            RoundedRectangle(cornerRadius: s * 0.09, style: .continuous).fill(color)
                .frame(width: s * 0.66, height: s * 0.18)
                .offset(x: s * 0.10, y: s * 0.30)
            RoundedRectangle(cornerRadius: s * 0.09, style: .continuous).fill(color)
                .frame(width: s * 0.19, height: s * 0.64)
                .offset(x: s * 0.18, y: s * 0.32)
            RoundedRectangle(cornerRadius: s * 0.075, style: .continuous).fill(color)
                .frame(width: s * 0.44, height: s * 0.15)
                .offset(x: s * 0.18, y: s * 0.58)
            if showBall {
                Circle().fill(ball)
                    .frame(width: s * 0.2, height: s * 0.2)
                    .overlay(Circle().stroke(Color.black.opacity(0.08), lineWidth: s * 0.01))
                    .offset(x: s * 0.72, y: s * 0.04)
            }
        }
        .frame(width: s, height: s, alignment: .topLeading)
    }
}

struct SplashView: View {
    @State private var appear = false
    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 22) {
                FlanteLogo(size: 130)
                    .scaleEffect(appear ? 1 : 0.7)
                    .opacity(appear ? 1 : 0)
                Text("FLANTE")
                    .font(.system(size: 30, weight: .heavy))
                    .kerning(9)
                    .foregroundStyle(Theme.text)
                    .opacity(appear ? 1 : 0)
                    .offset(y: appear ? 0 : 12)
            }
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { appear = true } }
    }
}

// MARK: - Welcome

struct WelcomeView: View {
    @State private var showLogin = false
    @State private var float = false

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            Theme.heroGradient.frame(height: 560).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    FlanteLogo(size: 30, showBall: false)
                    Text("FLANTE").font(.system(size: 20, weight: .heavy)).kerning(5).foregroundStyle(Theme.text)
                    Spacer()
                    Text("RU")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.3)))
                        .foregroundStyle(Theme.text)
                }
                .padding(.top, 8)

                heroCards
                    .frame(maxWidth: .infinity)
                    .frame(height: 400)
                    .padding(.top, 10)

                Spacer(minLength: 10)

                VStack(alignment: .leading, spacing: 0) {
                    Text("Отслеживай\nтренировки").foregroundStyle(Theme.text)
                    Text("и держи дисциплину.").foregroundStyle(Theme.accent)
                }
                .font(.system(size: 40, weight: .heavy))
                .lineSpacing(-4)
                .minimumScaleFactor(0.7)

                HStack(spacing: 4) {
                    Spacer()
                    Text("Уже есть аккаунт?").foregroundStyle(Theme.text2)
                    Button("Войти") { showLogin = true }.foregroundStyle(Theme.accent).fontWeight(.semibold)
                    Spacer()
                }
                .font(.subheadline)
                .padding(.top, 26)
                .padding(.bottom, 14)

                Button {
                    haptic(.medium)
                    showLogin = true
                } label: {
                    Text("Начать")
                        .font(.title3.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(Capsule().fill(Theme.accent))
                        .foregroundStyle(Color.black.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
        .fullScreenCover(isPresented: $showLogin) { LoginView() }
        .onAppear { withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { float = true } }
    }

    private var heroCards: some View {
        ZStack {
            PhoneMock()
                .rotationEffect(.degrees(4))
                .offset(x: 50, y: float ? -6 : 4)
            YearDemoCard()
                .rotationEffect(.degrees(-3))
                .offset(x: -30, y: float ? 108 : 100)
            RecordCard()
                .rotationEffect(.degrees(-8))
                .offset(x: -95, y: float ? -128 : -118)
        }
    }
}

private struct RecordCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("РЕКОРД", systemImage: "trophy.fill")
                .font(.system(size: 12, weight: .heavy)).kerning(1.5)
                .foregroundStyle(Theme.accent)
            Text("+5 кг").font(.system(size: 34, weight: .heavy)).foregroundStyle(Color(hex: 0xF3EBD3))
            Text("Жим лёжа").font(.subheadline).foregroundStyle(Color(hex: 0xF3EBD3).opacity(0.6))
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: 0x141210)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.accent.opacity(0.35)))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
    }
}

private struct PhoneMock: View {
    private let cream = Color(hex: 0xF3EBD3)
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Capsule().fill(Color.black).frame(width: 70, height: 20).frame(maxWidth: .infinity)
            HStack(spacing: 6) {
                FlanteLogo(size: 16, showBall: false)
                Text("Твой тренер").font(.caption.weight(.semibold)).foregroundStyle(cream)
            }
            Text("Составь мне тренировку ног на вечер.")
                .font(.caption)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x24211D)))
                .foregroundStyle(cream)
            (Text("Готово: 5 упражнений, 45 мин. Присед растёт на ").foregroundColor(cream) + Text("5 кг").foregroundColor(Theme.accent) + Text(".").foregroundColor(cream))
                .font(.caption)
            VStack(alignment: .leading, spacing: 4) {
                Text("Ноги").font(.headline).foregroundStyle(cream)
                Text("5 упражнений · 45 мин · Зал").font(.caption2).foregroundStyle(cream.opacity(0.6))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x1A1815)))
            Spacer()
        }
        .padding(14)
        .frame(width: 210, height: 330)
        .background(RoundedRectangle(cornerRadius: 38, style: .continuous).fill(Color.black))
        .overlay(RoundedRectangle(cornerRadius: 38, style: .continuous).stroke(Color(hex: 0x2A2724), lineWidth: 4))
        .shadow(color: .black.opacity(0.6), radius: 24, y: 12)
    }
}

private struct YearDemoCard: View {
    private let cream = Color(hex: 0xF3EBD3)
    private let months = ["Дек.", "Янв.", "Февр.", "Март", "Апр.", "Май", "Июнь", "Июль"]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ТВОЙ ГОД").font(.system(size: 12, weight: .heavy)).kerning(2).foregroundStyle(cream.opacity(0.6))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("146").font(.system(size: 36, weight: .heavy)).foregroundStyle(cream)
                Text("тренировок").font(.subheadline).foregroundStyle(cream)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 8) {
                ForEach(0..<8, id: \.self) { m in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(months[m]).font(.system(size: 9)).foregroundStyle(cream.opacity(0.6))
                        MiniMonth(seed: m)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 250)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x141210)))
        .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
    }
}

/// Decorative month grid for the welcome illustration.
private struct MiniMonth: View {
    var seed: Int
    var body: some View {
        VStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { r in
                HStack(spacing: 2) {
                    ForEach(0..<7, id: \.self) { c in
                        let on = ((r * 7 + c) * (seed + 3) + seed * 5) % 7 < 3 && c < 5
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(on ? Theme.accent : Color(hex: 0x2B2825))
                            .frame(width: 5, height: 5)
                    }
                }
            }
        }
    }
}

// MARK: - Login

struct LoginView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var login = ""
    @State private var password = ""
    @State private var error: String? = nil
    @State private var loading = false
    @FocusState private var focus: Int?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(Theme.text2)
                        .frame(width: 44, height: 44)
                }
                Spacer().frame(height: 50)
                Text("С возвращением.").font(.system(size: 38, weight: .heavy)).foregroundStyle(Theme.text)
                Text("Войди, чтобы вернуть свой коучинг и свой прогресс.")
                    .font(.title3).foregroundStyle(Theme.text2)
                    .padding(.top, 10)

                VStack(spacing: 12) {
                    field(icon: "person.fill") {
                        TextField("Логин", text: $login)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                            .focused($focus, equals: 0)
                            .submitLabel(.next)
                            .onSubmit { focus = 1 }
                    }
                    field(icon: "lock.fill") {
                        SecureField("Пароль", text: $password)
                            .textContentType(.password)
                            .focused($focus, equals: 1)
                            .submitLabel(.go)
                            .onSubmit { submit() }
                    }
                    if let error {
                        Text(error).font(.footnote.weight(.semibold)).foregroundStyle(Theme.bad)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button(action: submit) {
                        ZStack {
                            if loading { ProgressView().tint(.white) } else { Text("Войти").font(.title3.weight(.bold)) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .background(Capsule().fill(Theme.accent))
                        .foregroundStyle(Theme.onAccent)
                    }
                    .buttonStyle(.plain)
                    .disabled(loading || login.isEmpty || password.isEmpty)
                    .opacity(login.isEmpty || password.isEmpty ? 0.55 : 1)
                    .padding(.top, 6)
                }
                .padding(.top, 60)

                Spacer()
                Text("Аккаунт сохраняет твой прогресс и дневник. Без спама.")
                    .font(.footnote).foregroundStyle(Theme.text3)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 10)
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
        .onAppear { focus = 0 }
    }

    private func field<C: View>(icon: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.text3).frame(width: 20)
            content().foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 20)
        .frame(height: 60)
        .background(Capsule().fill(Theme.card2))
    }

    private func submit() {
        guard !login.isEmpty, !password.isEmpty, !loading else { return }
        hideKeyboard()
        loading = true
        error = nil
        Task {
            do {
                try await store.signIn(login: login.trimmingCharacters(in: .whitespaces), password: password)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation { self.error = error.localizedDescription }
            }
            loading = false
        }
    }
}

// MARK: - Onboarding

struct OnboardingFlow: View {
    @EnvironmentObject var store: Store
    @State private var step = 0
    @State private var forward = true

    @State private var name = ""
    @State private var reason = ""
    @State private var goal: Goal? = nil
    @State private var level: TrainingLevel? = nil
    @State private var days: Set<Int> = [0, 2, 4]
    @State private var place = ""
    @State private var sex: Sex? = nil
    @State private var birthYear = 2000
    @State private var height: Double = 175
    @State private var weight: Double = 75
    @State private var goalWeight: Double = 70
    @State private var activity: Activity? = nil
    @State private var timeChoice = 4    // 0..3 fixed times, 4 = "по-разному" (22:00)

    private let total = 11
    private let times: [(String, String, Int, Int)] = [("Утром, около 7:00", "sunrise.fill", 7, 0),
                                                        ("Днём, около 12:30", "sun.max.fill", 12, 30),
                                                        ("В конце дня, около 18:00", "sunset.fill", 18, 0),
                                                        ("Вечером, около 20:00", "moon.fill", 20, 0),
                                                        ("По-разному (напомню в 22:00)", "shuffle", 22, 0)]

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if (1...total).contains(step) { header }
                ZStack {
                    content
                        .id(step)
                        .transition(.asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                continueButton
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 8)
        }
        .preferredColorScheme(Theme.isDark ? .dark : .light)
        .keyboardDoneButton()
        .onAppear {
            name = store.db.profile.name
            if let w = store.sortedWeights.last?.kg { weight = w }
        }
    }

    // Header: back, logo, counter, segmented progress
    private var header: some View {
        VStack(spacing: 18) {
            HStack {
                Button { go(-1) } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(Theme.text2)
                        .frame(width: 40, height: 40, alignment: .leading)
                }
                Spacer()
                FlanteLogo(size: 24, showBall: false)
                Spacer()
                Text("\(step) / \(total)").font(.subheadline).foregroundStyle(Theme.text3).frame(width: 40, alignment: .trailing)
            }
            HStack(spacing: 5) {
                ForEach(1...total, id: \.self) { i in
                    Capsule().fill(i <= step ? Theme.accent : Theme.card2).frame(height: 4)
                }
            }
            .animation(.easeInOut, value: step)
        }
        .padding(.top, 6)
        .padding(.bottom, 26)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0: intro
        case 1:
            StepPage(title: "Как к тебе обращаться?", subtitle: "Это имя появится в твоём профиле Flante.") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ИМЯ").font(.caption.weight(.semibold)).foregroundStyle(Theme.text3)
                    TextField("Твоё имя", text: $name)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 22).padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card))
            }
        case 2:
            StepPage(title: "Что привело тебя сюда?", subtitle: "От этого зависит твой план.",
                     kicker: name.isEmpty ? nil : "Привет, \(name)") {
                VStack(spacing: 12) {
                    option("Результаты в спорте", icon: "trophy.fill", selected: reason == "sport") { reason = "sport" }
                    option("Улучшить фигуру", icon: "figure.arms.open", selected: reason == "shape") { reason = "shape" }
                    option("Двигаться без травм", icon: "heart.fill", selected: reason == "health") { reason = "health" }
                    option("Другое", icon: "ellipsis.circle.fill", selected: reason == "other") { reason = "other" }
                }
            }
        case 3:
            StepPage(title: "Какая у тебя цель?", subtitle: "Под неё посчитаю калории и БЖУ.") {
                VStack(spacing: 12) {
                    option("Набор массы", icon: "dumbbell.fill", selected: goal == .gain) { goal = .gain }
                    option("Похудеть", icon: "chart.line.downtrend.xyaxis", selected: goal == .lose) { goal = .lose }
                    option("Держать форму", icon: "figure.arms.open", selected: goal == .maintain) { goal = .maintain }
                }
            }
        case 4:
            StepPage(title: "На каком ты уровне?", subtitle: "Будь честен, от этого зависит твой коучинг.") {
                VStack(spacing: 12) {
                    ForEach(TrainingLevel.allCases) { l in
                        option(l.title, subtitle: l.subtitle, icon: l.icon, selected: level == l) { level = l }
                    }
                }
            }
        case 5: daysStep
        case 6:
            StepPage(title: "Где ты тренируешься?", subtitle: "Выбери, где занимаешься чаще всего.") {
                VStack(spacing: 12) {
                    option("Зал", subtitle: "Тренажёры, большие веса", icon: "dumbbell.fill", selected: place == "gym") { place = "gym" }
                    option("Street workout", subtitle: "Турники, брусья, калистеника", icon: "figure.climbing", selected: place == "street") { place = "street" }
                    option("Дома", subtitle: "Свой вес, гантели, резинки", icon: "house.fill", selected: place == "home") { place = "home" }
                }
            }
        case 7:
            StepPage(title: "Биологический пол", subtitle: "Тренер учитывает это, чтобы подобрать калории и веса.") {
                VStack(spacing: 12) {
                    option("Мужской", icon: "figure.stand", selected: sex == .male) { sex = .male }
                    option("Женский", icon: "figure.stand.dress", selected: sex == .female) { sex = .female }
                }
            }
        case 8:
            StepPage(title: "Год рождения", subtitle: "Нужен для расчёта обмена веществ.") {
                Picker("Год", selection: $birthYear) {
                    ForEach((1950...2015).reversed(), id: \.self) { Text(String($0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(height: 220)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card))
            }
        case 9:
            StepPage(title: "Твои параметры", subtitle: "Рост, текущий вес и цель по весу.") {
                VStack(spacing: 12) {
                    NumberStepperRow(title: "Рост", value: $height, unit: "см", step: 1, range: 120...230)
                    NumberStepperRow(title: "Вес сейчас", value: $weight, unit: "кг", step: 0.5, range: 30...250)
                    NumberStepperRow(title: "Цель", value: $goalWeight, unit: "кг", step: 0.5, range: 30...250)
                }
            }
        case 10:
            StepPage(title: "Активность вне тренировок", subtitle: "Только обычный день — тренировки считаю отдельно, когда ты их записываешь.") {
                VStack(spacing: 12) {
                    option("Сидячий", subtitle: "Офис, учёба, мало хожу", icon: "desktopcomputer", selected: activity == .minimal) { activity = .minimal }
                    option("Немного хожу", subtitle: "Прогулки, дорога пешком", icon: "figure.walk", selected: activity == .light) { activity = .light }
                    option("На ногах полдня", subtitle: "Много хожу, стою", icon: "figure.walk.motion", selected: activity == .moderate) { activity = .moderate }
                    option("Физическая работа", subtitle: "Весь день в движении", icon: "hammer.fill", selected: activity == .high) { activity = .high }
                }
            }
        case 11:
            StepPage(title: "Во сколько ты обычно тренируешься?", subtitle: "Напомню о тренировке в твои дни. Время — по часам твоего телефона.") {
                VStack(spacing: 12) {
                    ForEach(times.indices, id: \.self) { i in
                        option(times[i].0, icon: times[i].1, selected: timeChoice == i) { timeChoice = i }
                    }
                }
            }
        case 12: rhythm
        default: ready
        }
    }

    private var intro: some View {
        VStack(spacing: 26) {
            Spacer()
            FlanteLogo(size: 110, showBall: false)
            Text("Давай поговорим\nо тебе.")
                .font(.system(size: 36, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
            Text("Твоему ИИ-тренеру нужно узнать тебя. По твоим ответам он рассчитает питание и подстроит тренировки.")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text2)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var daysStep: some View {
        VStack(spacing: 18) {
            Text("Сколько дней\nв неделю?").font(.system(size: 34, weight: .heavy)).multilineTextAlignment(.center).foregroundStyle(Theme.text)
            Text("Тренер подстраивается под твой ритм.").font(.title3).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            Text("\(days.count)").font(.system(size: 110, weight: .heavy)).foregroundStyle(Theme.text)
                .contentTransition(.numericText())
                .padding(.top, 14)
            Text(daysWord(days.count) + " в неделю").font(.title3).foregroundStyle(Theme.text2)
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { d in
                    VStack(spacing: 8) {
                        Text(["П", "В", "С", "Ч", "П", "С", "В"][d]).font(.headline).foregroundStyle(Theme.text)
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.3)) {
                                if days.contains(d) { days.remove(d) } else { days.insert(d) }
                            }
                        } label: {
                            Image(systemName: days.contains(d) ? "checkmark" : "plus")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(days.contains(d) ? Theme.onAccent : Theme.text3)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(days.contains(d) ? Theme.accent : Theme.card))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.stroke))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.top, 20)
            Text("Один квадрат = один тренировочный день.\nНажми, чтобы добавить или убрать день.")
                .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var rhythm: some View {
        VStack(spacing: 22) {
            Spacer()
            Text("Твой ритм оживает.").font(.system(size: 30, weight: .heavy)).foregroundStyle(Theme.text)
            Text(String(Calendar.current.component(.year, from: Date())))
                .font(.system(size: 84, weight: .heavy)).foregroundStyle(Theme.text)
            RhythmGrid(days: days)
                .frame(height: 120)
            Text("Прогноз твоего ритма на год").font(.subheadline).foregroundStyle(Theme.text2)
            Text("Каждая тренировка на счету.").font(.title2.weight(.heavy)).foregroundStyle(Theme.text).padding(.top, 20)
            Text("Тренер помогает двигаться вперёд неделя за неделей. Тренировки вписываются в твою жизнь.")
                .font(.body).multilineTextAlignment(.center).foregroundStyle(Theme.text2)
            Spacer()
        }
    }

    private var ready: some View {
        let p = previewProfile
        let w = weight
        let age = max(10, Calendar.current.component(.year, from: Date()) - p.birthYear)
        let kcal = Nutrition.calories(weight: w, height: p.heightCm, age: age, sex: p.sex, activity: p.activity, goal: p.goal)
        let protein = (w * (p.goal == .lose ? 1.8 : 1.6)).rounded()
        return VStack(spacing: 16) {
            Spacer()
            FlanteLogo(size: 70, showBall: false)
            Text("\(name.isEmpty ? "Атлет" : name), твоя программа готова.")
                .font(.system(size: 30, weight: .heavy)).multilineTextAlignment(.center).foregroundStyle(Theme.text)
            Text("\(p.goal.title) · \(days.count) \(daysWord(days.count).replacingOccurrences(of: "дня", with: "трен.").replacingOccurrences(of: "дней", with: "трен.").replacingOccurrences(of: "день", with: "трен.")) в неделю")
                .font(.headline).foregroundStyle(Theme.accent)
            VStack(spacing: 0) {
                readyRow("flame.fill", "Калории в день", "\(fmt(kcal)) ккал")
                readyRow("fork.knife", "Белок", "\(fmt(protein)) г")
                readyRow("scalemass.fill", "Путь", "\(fmt(w, 1)) → \(fmt(goalWeight, 1)) кг")
                readyRow("calendar", "Тренировки", days.sorted().map { ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"][$0] }.joined(separator: ", "))
            }
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
            Spacer()
        }
    }

    private func readyRow(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24)
            Text(title).foregroundStyle(Theme.text2)
            Spacer()
            Text(value).font(.headline).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
    }

    private var previewProfile: Profile {
        var p = store.db.profile
        p.name = name.trimmingCharacters(in: .whitespaces)
        p.goal = goal ?? .maintain
        p.sex = sex ?? .male
        p.birthYear = birthYear
        p.heightCm = height
        p.goalWeight = goalWeight
        p.activity = activity ?? .moderate
        p.level = level?.rawValue
        p.trainingDays = days.sorted()
        p.reason = reason.isEmpty ? nil : reason
        p.place = place.isEmpty ? nil : place
        p.trainingHour = times[timeChoice].2
        p.trainingMinute = times[timeChoice].3
        p.remindersOff = false
        return p
    }

    // MARK: Buttons & navigation

    private var canContinue: Bool {
        switch step {
        case 1: return !name.trimmingCharacters(in: .whitespaces).isEmpty
        case 2: return !reason.isEmpty
        case 3: return goal != nil
        case 4: return level != nil
        case 5: return !days.isEmpty
        case 6: return !place.isEmpty
        case 7: return sex != nil
        case 10: return activity != nil
        default: return true
        }
    }

    private var continueButton: some View {
        Button {
            haptic(.medium)
            if step >= total + 2 { finish() } else { go(1) }
        } label: {
            HStack(spacing: 10) {
                if step > 0 && step <= total { Image(systemName: "arrow.right") }
                Text(step >= total + 2 ? "Поехали" : "Продолжить")
            }
            .font(.title3.weight(.bold))
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Capsule().fill(canContinue ? Theme.accent : Theme.accentDark))
            .foregroundStyle(canContinue ? Theme.onAccent : Theme.onAccent.opacity(0.4))
        }
        .buttonStyle(.plain)
        .disabled(!canContinue)
    }

    private func go(_ delta: Int) {
        hideKeyboard()
        forward = delta > 0
        withAnimation(.easeInOut(duration: 0.3)) { step = max(0, step + delta) }
    }

    private func finish() {
        store.db.profile = previewProfile
        if weight > 0 { store.addWeight(weight, date: Date()) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        store.db.onboarded = true
        Reminders.requestAndSchedule(profile: store.db.profile)
    }

    private func option(_ title: String, subtitle: String? = nil, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        OptionCard(title: title, subtitle: subtitle, icon: icon, selected: selected) {
            haptic()
            withAnimation(.spring(response: 0.3)) { action() }
        }
    }

    private func daysWord(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "день" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "дня" }
        return "дней"
    }
}

struct StepPage<Content: View>: View {
    var title: String
    var subtitle: String
    var kicker: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                if let kicker { Text(kicker).font(.subheadline).foregroundStyle(Theme.text2) }
                Text(title).font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.title3).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
                content.padding(.top, 22)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct OptionCard: View {
    var title: String
    var subtitle: String? = nil
    var icon: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 16) {
                    ZStack {
                        if selected { Circle().fill(Theme.accent).frame(width: 48, height: 48) }
                        Image(systemName: icon)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(selected ? Theme.onAccent : Theme.text3)
                    }
                    .frame(width: 48, height: 48)
                    Text(title).font(.title3.weight(.bold)).foregroundStyle(Theme.text)
                    Spacer()
                    ZStack {
                        Circle().stroke(selected ? Color.clear : Theme.text3.opacity(0.5), lineWidth: 1.5).frame(width: 24, height: 24)
                        if selected {
                            Circle().fill(Theme.accent).frame(width: 24, height: 24)
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.onAccent)
                        }
                    }
                }
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(Theme.text2)
                        .multilineTextAlignment(.leading)
                        .padding(.leading, 64)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(selected ? Theme.accent : Color.clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

struct NumberStepperRow: View {
    var title: String
    @Binding var value: Double
    var unit: String
    var step: Double
    var range: ClosedRange<Double>

    var body: some View {
        HStack {
            Text(title).font(.headline).foregroundStyle(Theme.text2)
            Spacer()
            Button { haptic(); value = max(range.lowerBound, value - step) } label: {
                Image(systemName: "minus").font(.headline).frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card2)).foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                DecimalField(value: $value)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .frame(width: 76)
                    .foregroundStyle(Theme.text)
                Text(unit).font(.caption).foregroundStyle(Theme.text3)
            }
            Button { haptic(); value = min(range.upperBound, value + step) } label: {
                Image(systemName: "plus").font(.headline).frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card2)).foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
    }
}

/// Year forecast grid (7 weekday rows × 53 weeks) that fills in over time.
struct RhythmGrid: View {
    var days: Set<Int>
    @State private var filled = 0
    private let timer = Timer.publish(every: 0.03, on: .main, in: .common).autoconnect()

    var body: some View {
        Canvas { ctx, size in
            let cols = 53, rows = 7
            let gap: CGFloat = 1.6
            let cell = min((size.width - CGFloat(cols - 1) * gap) / CGFloat(cols), (size.height - CGFloat(rows - 1) * gap) / CGFloat(rows))
            let totalW = CGFloat(cols) * cell + CGFloat(cols - 1) * gap
            let x0 = (size.width - totalW) / 2
            for c in 0..<cols {
                for r in 0..<rows {
                    let rect = CGRect(x: x0 + CGFloat(c) * (cell + gap), y: CGFloat(r) * (cell + gap), width: cell, height: cell)
                    let on = days.contains(r) && c < filled
                    ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.25),
                             with: .color(on ? Theme.accent : Theme.card2))
                }
            }
        }
        .onReceive(timer) { _ in
            if filled < 53 { filled += 1 }
        }
    }
}

// MARK: - Tab bar

struct FlanteTabBar: View {
    @Binding var tab: Int
    @State private var pulse = false

    private let items: [(Int, String, String)] = [(0, "Сегодня", "chart.bar.fill"), (1, "Питание", "fork.knife"),
                                                   (3, "Трениров.", "dumbbell.fill"), (4, "Атлет", "person.fill")]

    var body: some View {
        HStack(spacing: 0) {
            item(items[0])
            item(items[1])
            centerButton
            item(items[2])
            item(items[3])
        }
        .padding(.horizontal, 8)
        .frame(height: 66)
        .background(
            RoundedRectangle(cornerRadius: 33, style: .continuous)
                .fill(Theme.card.opacity(0.92))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 33, style: .continuous))
        )
        .overlay(RoundedRectangle(cornerRadius: 33, style: .continuous).stroke(Theme.stroke))
        .shadow(color: .black.opacity(Theme.isDark ? 0.5 : 0.12), radius: 20, y: 8)
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
        .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { pulse = true } }
    }

    private func item(_ i: (Int, String, String)) -> some View {
        Button {
            haptic()
            tab = i.0
        } label: {
            VStack(spacing: 4) {
                Image(systemName: i.2).font(.system(size: 19, weight: .semibold))
                Text(i.1).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(tab == i.0 ? Theme.accent : Theme.text3)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var centerButton: some View {
        Button {
            haptic(.medium)
            tab = 2
        } label: {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.25)).frame(width: 74, height: 74)
                    .scaleEffect(pulse ? 1.08 : 0.92)
                    .blur(radius: 6)
                Circle().fill(Theme.accentGradient).frame(width: 60, height: 60)
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 1.5))
                    .shadow(color: Theme.accent.opacity(0.7), radius: 14)
                FlanteLogo(size: 30, color: .white, showBall: false)
            }
            .offset(y: -14)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Settings: appearance picker

struct AppearancePicker: View {
    @ObservedObject var theme = ThemeSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Оформление").font(.headline).foregroundStyle(Theme.text)
            HStack(spacing: 10) {
                ForEach(AppearanceMode.allCases) { m in
                    Button {
                        haptic()
                        theme.mode = m
                    } label: {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(m == .dark ? Color.black : Color(hex: 0xF6F2EA))
                                .frame(height: 54)
                                .overlay(
                                    VStack(alignment: .leading, spacing: 5) {
                                        Capsule().fill(Theme.accent).frame(width: 40, height: 6)
                                        Capsule().fill(m == .dark ? Color.white.opacity(0.3) : Color.black.opacity(0.2)).frame(width: 60, height: 5)
                                    }
                                )
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke))
                            Text(m.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.card2))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.mode == m ? Theme.accent : Color.clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 10) {
                ForEach(AccentChoice.allCases) { a in
                    Button {
                        haptic()
                        theme.accent = a
                    } label: {
                        HStack(spacing: 10) {
                            Circle().fill(LinearGradient(colors: a.swatch, startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 22, height: 22)
                            Text(a.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card2))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.accent == a ? Theme.accent : Color.clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
