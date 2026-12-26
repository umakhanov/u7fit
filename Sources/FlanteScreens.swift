import SwiftUI

// MARK: - Logo

/// Flante mark: a forward-leaning stencil "F" plus a dot ("F.") — same as the app icon.
struct FlanteMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        // Designed in a 120 × 100 box.
        let sx = rect.width / 120, sy = rect.height / 100
        var p = Path()
        let parts: [CGRect] = [CGRect(x: 0, y: 0, width: 22, height: 100),
                               CGRect(x: 31, y: 0, width: 60, height: 22),
                               CGRect(x: 31, y: 39, width: 36, height: 22)]
        for r in parts { p.addRoundedRect(in: r, cornerSize: CGSize(width: 11, height: 11)) }
        // lean forward: x' = x - 0.2·y + 10 (+10 keeps it inside the box)
        let shear = CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: 20, ty: 0)
        return p.applying(shear).applying(CGAffineTransform(scaleX: sx, y: sy)).offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// Brand logo = the app icon, with rounded corners so it looks the same everywhere.
struct FlanteLogo: View {
    var size: CGFloat = 80
    var color: Color = Theme.text      // kept for call-site compatibility
    var ball: Color = Theme.accent2
    var showBall = true

    var body: some View {
        Image("BrandIcon")
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 0.5))
    }
}

struct FlanteBadge: View {
    var size: CGFloat = 64
    var body: some View { FlanteLogo(size: size) }
}

struct SplashView: View {
    @State private var mark = false
    @State private var line: CGFloat = 0
    @State private var word = false
    @State private var bar: CGFloat = 0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 22) {
                Image("Mark")
                    .resizable().scaledToFit()
                    .frame(width: 188)
                    .opacity(mark ? 1 : 0)
                    .offset(y: mark || Motion.reduce ? 0 : 22)
                    .scaleEffect(mark || Motion.reduce ? 1 : 0.92)
                Capsule().fill(Theme.accent)
                    .frame(width: 150 * line, height: 3)
                    .frame(width: 150, alignment: .leading)
                VStack(spacing: 6) {
                    Text("FLANTE")
                        .font(.system(size: 34, weight: .heavy).width(.condensed))
                        .tracking(word ? 9 : 3)
                        .foregroundStyle(Theme.text)
                    Text(L("ПИТАНИЕ · ТРЕНИРОВКИ · ТЕЛО"))
                        .font(F.eyebrow).tracking(2)
                        .foregroundStyle(Theme.text3)
                }
                .opacity(word ? 1 : 0)
            }
            VStack {
                Spacer()
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.card2).frame(width: 110, height: 3)
                    Capsule().fill(Theme.text2).frame(width: 110 * bar, height: 3)
                }
                .padding(.bottom, 54)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { mark = true }
            withAnimation(.easeInOut(duration: 0.6).delay(0.3)) { line = 1 }
            withAnimation(.easeOut(duration: 0.7).delay(0.45)) { word = true }
            withAnimation(.easeInOut(duration: 1.3)) { bar = 1 }
        }
    }
}

// MARK: - Welcome

struct WelcomeView: View {
    @State private var showLogin = false
    @State private var appear = false

    var body: some View {
        ZStack {
            AppBackground()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    FlanteBadge(size: 34)
                    Text("Flante").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.text)
                    Spacer()
                }
                .padding(.top, 8)

                ZStack {
                    PreviewWorkout()
                        .rotationEffect(.degrees(5))
                        .offset(x: 70, y: appear ? 120 : 150)
                    PreviewWeight()
                        .rotationEffect(.degrees(-6))
                        .offset(x: -80, y: appear ? 70 : 100)
                    PreviewToday()
                        .rotationEffect(.degrees(-2))
                        .offset(x: 20, y: appear ? -70 : -40)
                }
                .opacity(appear ? 1 : 0)
                .frame(maxWidth: .infinity)
                .frame(height: 420)

                Spacer(minLength: 0)

                Text(L("Ешь, тренируйся,\nрасти."))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .lineSpacing(-2)
                Text(L("Питание, тренировки и вес в одном спокойном ритме. Без лишнего."))
                    .font(.body).foregroundStyle(Theme.text2)
                    .padding(.top, 10)

                Button {
                    haptic(.medium)
                    showLogin = true
                } label: {
                    Text(L("Войти"))
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(Capsule().fill(Theme.accent))
                        .foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.plain)
                .padding(.top, 28)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .fullScreenCover(isPresented: $showLogin) { LoginView() }
        .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.1)) { appear = true } }
    }
}

private struct PreviewCard<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        content
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.ink.opacity(0.08)))
            .shadow(color: .black.opacity(Theme.isDark ? 0.45 : 0.12), radius: 24, y: 12)
    }
}

private struct PreviewToday: View {
    var body: some View {
        PreviewCard {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Theme.card2, lineWidth: 9)
                    Circle().trim(from: 0, to: 0.66).stroke(Theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("640").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.text)
                }
                .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Сегодня")).font(.caption).foregroundStyle(Theme.text2)
                    Text(L("1 240 / 1 880 ккал")).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                    HStack(spacing: 4) {
                        Capsule().fill(Theme.protein).frame(width: 34, height: 5)
                        Capsule().fill(Theme.fat).frame(width: 22, height: 5)
                        Capsule().fill(Theme.carbs).frame(width: 28, height: 5)
                    }
                }
            }
        }
        .frame(width: 250)
    }
}

private struct PreviewWeight: View {
    var body: some View {
        PreviewCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Вес")).font(.caption).foregroundStyle(Theme.text2)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("−2,4").font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.good)
                    Text(L("кг за месяц")).font(.caption).foregroundStyle(Theme.text2)
                }
                Path { p in
                    let pts: [CGFloat] = [0.2, 0.32, 0.28, 0.45, 0.5, 0.62, 0.7, 0.82]
                    for (i, v) in pts.enumerated() {
                        let pt = CGPoint(x: CGFloat(i) * 22, y: v * 40)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .frame(width: 154, height: 40)
            }
        }
    }
}

private struct PreviewWorkout: View {
    var body: some View {
        PreviewCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent)
                    Text(L("Грудь и трицепс")).font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                }
                ForEach([L("Жим лёжа · 4×8 · 80 кг"), L("Брусья · 3×12"), L("Французский жим · 3×10")], id: \.self) { line in
                    Text(line).font(.caption).foregroundStyle(Theme.text2)
                }
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3).fill([0, 2, 4].contains(i) ? Theme.accent : Theme.card2)
                            .frame(width: 18, height: 18)
                    }
                }
            }
        }
        .frame(width: 220)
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
                Text(L("С возвращением.")).font(.system(size: 38, weight: .bold)).foregroundStyle(Theme.text)
                Text(L("Войди, чтобы вернуть свой коучинг и свой прогресс."))
                    .font(.title3).foregroundStyle(Theme.text2)
                    .padding(.top, 10)

                VStack(spacing: 12) {
                    field(icon: "person.fill") {
                        TextField(L("Логин"), text: $login)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                            .focused($focus, equals: 0)
                            .submitLabel(.next)
                            .onSubmit { focus = 1 }
                    }
                    field(icon: "lock.fill") {
                        SecureField(L("Пароль"), text: $password)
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
                            if loading { ProgressView().tint(Theme.onAccent) } else { Text(L("Войти")).font(.title3.weight(.bold)) }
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
                Text(L("Аккаунт сохраняет твой прогресс и дневник. Без спама."))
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
    @State private var devices: [String]? = nil
    @State private var timeChoice = 4    // 0..3 fixed times, 4 = "по-разному" (22:00)

    private let total = 12
    private let times: [(String, String, Int, Int)] = [(L("Утром, около 7:00"), "sunrise.fill", 7, 0),
                                                        (L("Днём, около 12:30"), "sun.max.fill", 12, 30),
                                                        (L("В конце дня, около 18:00"), "sunset.fill", 18, 0),
                                                        (L("Вечером, около 20:00"), "moon.fill", 20, 0),
                                                        (L("По-разному (напомню в 22:00)"), "shuffle", 22, 0)]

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
            devices = store.db.profile.devices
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
                FlanteLogo(size: 24)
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
            StepPage(title: L("Как к тебе обращаться?"), subtitle: L("Это имя появится в твоём профиле Flante.")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("ИМЯ")).font(.caption.weight(.semibold)).foregroundStyle(Theme.text3)
                    TextField(L("Твоё имя"), text: $name)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 22).padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card))
            }
        case 2:
            StepPage(title: L("Что привело тебя сюда?"), subtitle: L("От этого зависит твой план."),
                     kicker: name.isEmpty ? nil : LF("Привет, {0}", "\(name)")) {
                VStack(spacing: 12) {
                    option(L("Результаты в спорте"), icon: "trophy.fill", selected: reason == "sport") { reason = "sport" }
                    option(L("Улучшить фигуру"), icon: "figure.arms.open", selected: reason == "shape") { reason = "shape" }
                    option(L("Двигаться без травм"), icon: "heart.fill", selected: reason == "health") { reason = "health" }
                    option(L("Другое"), icon: "ellipsis.circle.fill", selected: reason == "other") { reason = "other" }
                }
            }
        case 3:
            StepPage(title: L("Какая у тебя цель?"), subtitle: L("Под неё посчитаю калории и БЖУ.")) {
                VStack(spacing: 12) {
                    option(L("Набор массы"), icon: "dumbbell.fill", selected: goal == .gain) { goal = .gain }
                    option(L("Похудеть"), icon: "chart.line.downtrend.xyaxis", selected: goal == .lose) { goal = .lose }
                    option(L("Держать форму"), icon: "figure.arms.open", selected: goal == .maintain) { goal = .maintain }
                }
            }
        case 4:
            StepPage(title: L("На каком ты уровне?"), subtitle: L("Будь честен, от этого зависит твой коучинг.")) {
                VStack(spacing: 12) {
                    ForEach(TrainingLevel.allCases) { l in
                        option(l.title, subtitle: l.subtitle, icon: l.icon, selected: level == l) { level = l }
                    }
                }
            }
        case 5: daysStep
        case 6:
            StepPage(title: L("Где ты тренируешься?"), subtitle: L("Выбери, где занимаешься чаще всего.")) {
                VStack(spacing: 12) {
                    option(L("Зал"), subtitle: L("Тренажёры, большие веса"), icon: "dumbbell.fill", selected: place == "gym") { place = "gym" }
                    option("Street workout", subtitle: L("Турники, брусья, калистеника"), icon: "figure.climbing", selected: place == "street") { place = "street" }
                    option(L("Дома"), subtitle: L("Свой вес, гантели, резинки"), icon: "house.fill", selected: place == "home") { place = "home" }
                }
            }
        case 7:
            StepPage(title: L("Биологический пол"), subtitle: L("Тренер учитывает это, чтобы подобрать калории и веса.")) {
                VStack(spacing: 12) {
                    option(L("Мужской"), icon: "figure.stand", selected: sex == .male) { sex = .male }
                    option(L("Женский"), icon: "figure.stand.dress", selected: sex == .female) { sex = .female }
                }
            }
        case 8:
            StepPage(title: L("Год рождения"), subtitle: L("Нужен для расчёта обмена веществ.")) {
                Picker(L("Год"), selection: $birthYear) {
                    ForEach((1950...2015).reversed(), id: \.self) { Text(String($0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(height: 220)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Theme.card))
            }
        case 9:
            StepPage(title: L("Твои параметры"), subtitle: L("Рост, текущий вес и цель по весу.")) {
                VStack(spacing: 12) {
                    NumberStepperRow(title: L("Рост"), value: Units.length($height), unit: Units.lengthUnit, step: 1, range: Units.imperial ? 47...91 : 120...230)
                    NumberStepperRow(title: L("Вес сейчас"), value: Units.weight($weight), unit: Units.weightUnit, step: Units.imperial ? 1 : 0.5, range: Units.w(30)...Units.w(250))
                    NumberStepperRow(title: L("Цель"), value: Units.weight($goalWeight), unit: Units.weightUnit, step: Units.imperial ? 1 : 0.5, range: Units.w(30)...Units.w(250))
                }
            }
        case 10:
            StepPage(title: L("Активность вне тренировок"), subtitle: L("Только обычный день — тренировки считаю отдельно, когда ты их записываешь.")) {
                VStack(spacing: 12) {
                    option(L("Сидячий"), subtitle: L("Офис, учёба, мало хожу"), icon: "desktopcomputer", selected: activity == .minimal) { activity = .minimal }
                    option(L("Немного хожу"), subtitle: L("Прогулки, дорога пешком"), icon: "figure.walk", selected: activity == .light) { activity = .light }
                    option(L("На ногах полдня"), subtitle: L("Много хожу, стою"), icon: "figure.walk.motion", selected: activity == .moderate) { activity = .moderate }
                    option(L("Физическая работа"), subtitle: L("Весь день в движении"), icon: "hammer.fill", selected: activity == .high) { activity = .high }
                }
            }
        case 11:
            StepPage(title: L("Во сколько ты обычно тренируешься?"), subtitle: L("Напомню о тренировке в твои дни. Время — по часам твоего телефона.")) {
                VStack(spacing: 12) {
                    ForEach(times.indices, id: \.self) { i in
                        option(times[i].0, icon: times[i].1, selected: timeChoice == i) { timeChoice = i }
                    }
                }
            }
        case 12:
            StepPage(title: L("Что ты носишь?"), subtitle: L("Часы, кольцо или браслет. Подключить можно сразу после анкеты.")) {
                DevicePicker(picked: $devices)
            }
        case 13: rhythm
        default: ready
        }
    }

    private var intro: some View {
        VStack(spacing: 26) {
            Spacer()
            FlanteLogo(size: 110)
            Text(L("Давай поговорим\nо тебе."))
                .font(.system(size: 36, weight: .semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
            Text(L("Твоему ИИ-тренеру нужно узнать тебя. По твоим ответам он рассчитает питание и подстроит тренировки."))
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text2)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var daysStep: some View {
        VStack(spacing: 18) {
            Text(L("Сколько дней\nв неделю?")).font(.system(size: 34, weight: .bold)).multilineTextAlignment(.center).foregroundStyle(Theme.text)
            Text(L("Тренер подстраивается под твой ритм.")).font(.title3).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            Text("\(days.count)").font(.system(size: 110, weight: .bold)).foregroundStyle(Theme.text)
                .contentTransition(.numericText())
                .padding(.top, 14)
            Text(daysWord(days.count) + L(" в неделю")).font(.title3).foregroundStyle(Theme.text2)
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { d in
                    VStack(spacing: 8) {
                        Text(DF.weekLetters[d]).font(.headline).foregroundStyle(Theme.text)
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
            Text(L("Один квадрат = один тренировочный день.\nНажми, чтобы добавить или убрать день."))
                .font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var rhythm: some View {
        VStack(spacing: 22) {
            Spacer()
            Text(L("Твой ритм оживает.")).font(.system(size: 30, weight: .bold)).foregroundStyle(Theme.text)
            Text(String(Calendar.current.component(.year, from: Date())))
                .font(.system(size: 84, weight: .bold)).foregroundStyle(Theme.text)
            RhythmGrid(days: days)
                .frame(height: 120)
            Text(L("Прогноз твоего ритма на год")).font(.subheadline).foregroundStyle(Theme.text2)
            Text(L("Каждая тренировка на счету.")).font(.title2.weight(.heavy)).foregroundStyle(Theme.text).padding(.top, 20)
            Text(L("Тренер помогает двигаться вперёд неделя за неделей. Тренировки вписываются в твою жизнь."))
                .font(.body).multilineTextAlignment(.center).foregroundStyle(Theme.text2)
            Spacer()
        }
    }

    private var ready: some View {
        let p = previewProfile
        let w = weight
        let age = max(10, Calendar.current.component(.year, from: Date()) - p.birthYear)
        let kcal = Nutrition.calories(weight: w, height: p.heightCm, age: age, sex: p.sex, activity: p.activity, goal: p.goal)
        let protein = Nutrition.macros(kcal: kcal, weight: w, height: p.heightCm, age: age, goal: p.goal, trains: days.count >= 2).protein
        return VStack(spacing: 16) {
            Spacer()
            FlanteLogo(size: 70)
            Text(LF("{0}, твоя программа готова.", "\(name.isEmpty ? L("Атлет") : name)"))
                .font(.system(size: 30, weight: .bold)).multilineTextAlignment(.center).foregroundStyle(Theme.text)
            Text(LF("{0} · {1} {2} в неделю", "\(p.goal.title)", "\(days.count)", "\(daysWord(days.count).replacingOccurrences(of: L("дня"), with: L("трен.")).replacingOccurrences(of: L("дней"), with: L("трен.")).replacingOccurrences(of: L("день"), with: L("трен.")))"))
                .font(.headline).foregroundStyle(Theme.accent)
            VStack(spacing: 0) {
                readyRow("flame.fill", L("Калории в день"), LF("{0} ккал", "\(fmt(kcal))"))
                readyRow("fork.knife", L("Белок"), LF("{0} г", "\(fmt(protein))"))
                readyRow("scalemass.fill", L("Путь"), fmt(Units.w(w), 1) + " → " + Units.weight(goalWeight))
                readyRow("calendar", L("Тренировки"), days.sorted().map { [L("Пн"), L("Вт"), L("Ср"), L("Чт"), L("Пт"), L("Сб"), L("Вс")][$0] }.joined(separator: ", "))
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
        p.devices = devices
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
        case 12: return devices != nil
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
                Text(step >= total + 2 ? L("Поехали") : L("Продолжить"))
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
        if m10 == 1 && m100 != 11 { return L("день") }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return L("дня") }
        return L("дней")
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
                Text(title).font(.system(size: 34, weight: .bold)).foregroundStyle(Theme.text)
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
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.onAccent)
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
                    .font(.system(size: 26, weight: .bold))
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
        .task {
            // fills once, then stops (no endless timer)
            while filled < 53 {
                try? await Task.sleep(nanoseconds: 25_000_000)
                filled += 1
            }
        }
    }
}

// MARK: - Tab bar (docked, 4 tabs)

struct FlanteTabBar: View {
    @Binding var tab: Int
    var showBody = false
    @Namespace private var pill

    private var items: [(Int, String, String)] {
        var list = [(0, L("Сегодня"), "circle.grid.2x2.fill"),
                    (1, L("Питание"), "fork.knife"),
                    (2, L("Тренировки"), "figure.strengthtraining.traditional")]
        if showBody { list.append((4, L("Тело"), "heart.fill")) }
        list.append((3, L("Профиль"), "person.fill"))
        return list
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.0) { i in
                let on = tab == i.0
                Button {
                    if !on { haptic() }
                    withAnimation(Motion.snappy) { tab = i.0 }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: i.2)
                            .font(.system(size: 18, weight: .semibold))
                            .frame(height: 22)
                        Text(i.1)
                            .font(.system(size: 10.5, weight: on ? .bold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(on ? Theme.onAccent : Theme.text2)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if on {
                            Capsule().fill(Theme.accent)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(i.1)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .background(Capsule().fill(Theme.card.opacity(Theme.isDark ? 0.78 : 0.82)))
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardEdge, lineWidth: 1))
        .shadow(color: .black.opacity(Theme.isDark ? 0.4 : 0.1), radius: 18, y: 8)
        .padding(.horizontal, 14)
        .padding(.bottom, 2)
    }
}

// MARK: - Settings: appearance picker

struct AppearancePicker: View {
    @ObservedObject var theme = ThemeSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Оформление")).font(F.headline).foregroundStyle(Theme.text)
            HStack(spacing: 10) {
                ForEach(AppearanceMode.allCases) { m in
                    Button {
                        haptic()
                        theme.mode = m
                    } label: {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(m == .dark ? Color(hex: 0x0A0B0D) : Color(hex: 0xF3F4F6))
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
                        VStack(spacing: 8) {
                            Circle().fill(a.color).frame(width: 26, height: 26)
                            Text(a.title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12).padding(.horizontal, 4)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card2))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.accent == a ? Theme.accent : Color.clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
