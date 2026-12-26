import SwiftUI
import UIKit

// ============================================================
//  Flante design system
//  Colours · type · spacing · card · button · row. Every screen
//  uses only what is defined here.
// ============================================================

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case dark, light
    var id: String { rawValue }
    var title: String { self == .dark ? L("Тёмная") : L("Светлая") }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case green, blue, red
    var id: String { rawValue }
    var title: String {
        switch self {
        case .green: return L("Лайм")
        case .blue: return L("Синий")
        case .red: return L("Красный")
        }
    }
    var color: Color {
        switch self {
        case .green: return Color(hex: 0xB8F23E)
        case .blue: return Color(hex: 0x4D84FF)
        case .red: return Color(hex: 0xFF4F55)
        }
    }
    var swatch: [Color] { [color, color] }
}

final class ThemeSettings: ObservableObject {
    static let shared = ThemeSettings()
    @Published var mode: AppearanceMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "flante.mode") }
    }
    @Published var accent: AccentChoice {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "flante.accent.v3") }
    }
    @Published var lang: String = Lang.code
    var lastTab = 0

    private init() {
        mode = AppearanceMode(rawValue: UserDefaults.standard.string(forKey: "flante.mode") ?? "") ?? .dark
        accent = AccentChoice(rawValue: UserDefaults.standard.string(forKey: "flante.accent.v3") ?? "") ?? .green
    }

    var key: String { mode.rawValue + accent.rawValue + lang }
}

// MARK: Colour tokens

enum Theme {
    static var isDark: Bool { ThemeSettings.shared.mode == .dark }
    static var choice: AccentChoice { ThemeSettings.shared.accent }

    // Surfaces — neutral, no tint
    static var bg: Color { isDark ? Color(hex: 0x090A0C) : Color(hex: 0xF4F4F1) }
    static var card: Color { isDark ? Color(hex: 0x131518) : Color(hex: 0xFFFFFF) }
    static var card2: Color { isDark ? Color(hex: 0x1C1F24) : Color(hex: 0xEBEBE6) }
    static var ink: Color { isDark ? Color(hex: 0xF7F7F5) : Color(hex: 0x0F1012) }
    static var text: Color { ink }
    static var text2: Color { isDark ? Color(hex: 0x92969F) : Color(hex: 0x5D616A) }
    static var text3: Color { isDark ? Color(hex: 0x5E636B) : Color(hex: 0x868A92) }
    /// Card surface with a soft top-down light, like matte metal.
    static var cardFill: LinearGradient {
        isDark
        ? LinearGradient(colors: [Color(hex: 0x181A1E), Color(hex: 0x121417)], startPoint: .top, endPoint: .bottom)
        : LinearGradient(colors: [Color.white, Color.white], startPoint: .top, endPoint: .bottom)
    }
    static var stroke: Color { isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.07) }
    /// Card edge: a faint light top edge in dark mode gives depth without glow or shadow.
    static var cardEdge: LinearGradient {
        isDark
        ? LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.035)], startPoint: .top, endPoint: .bottom)
        : LinearGradient(colors: [Color.black.opacity(0.06), Color.black.opacity(0.08)], startPoint: .top, endPoint: .bottom)
    }

    // Accent
    static var accent: Color {
        // lime is too pale on white — use a deeper shade in light mode
        if choice == .green && !isDark { return Color(hex: 0x4E8F0C) }
        return choice.color
    }
    static var onAccent: Color { choice == .green && isDark ? Color(hex: 0x0A0B0D) : .white }
    static var accent2: Color { accent.opacity(0.7) }
    static var accentSoft: Color { accent.opacity(isDark ? 0.14 : 0.12) }
    static var accentDark: Color { accent.opacity(0.5) }
    // kept for older call sites — all flat now
    static var accentGradient: LinearGradient { LinearGradient(colors: [accent, accent], startPoint: .top, endPoint: .bottom) }
    static var glowGradient: LinearGradient { accentGradient }
    static var heroGradient: LinearGradient { LinearGradient(colors: [bg, bg], startPoint: .top, endPoint: .bottom) }

    // Data colours
    static let kcal = Color(hex: 0xFF8A3D)
    static let protein = Color(hex: 0x5B8CFF)
    static let fat = Color(hex: 0xF0B33A)
    static let carbs = Color(hex: 0x3FC48C)
    static let water = Color(hex: 0x3DB4EC)
    static let good = Color(hex: 0x3FC48C)
    static let bad = Color(hex: 0xF04452)
}

// MARK: Spacing (8pt grid)

enum S {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let page: CGFloat = 20      // horizontal page margin
    static let radius: CGFloat = 24    // card corner
    static let radiusS: CGFloat = 12   // thumbnails, inputs
    static let radiusM: CGFloat = 16   // inner tiles
}

// MARK: Motion — short springs; Reduce Motion turns movement into a quick fade

enum Motion {
    static var reduce: Bool { UIAccessibility.isReduceMotionEnabled }
    static var snappy: Animation { reduce ? .easeOut(duration: 0.12) : .spring(response: 0.32, dampingFraction: 0.82) }
    static var smooth: Animation { reduce ? .easeOut(duration: 0.16) : .spring(response: 0.5, dampingFraction: 0.86) }
}

/// Cards slide up and fade in once, a few ms apart.
struct AppearIn: ViewModifier {
    var index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || Motion.reduce ? 0 : 16)
            .onAppear {
                guard !shown else { return }
                if Motion.reduce { withAnimation(.easeOut(duration: 0.15)) { shown = true }; return }
                withAnimation(.spring(response: 0.55, dampingFraction: 0.88).delay(Double(min(index, 8)) * 0.045)) { shown = true }
            }
    }
}

extension View {
    func appearIn(_ index: Int) -> some View { modifier(AppearIn(index: index)) }
}

// MARK: Type scale

enum F {
    /// Follows the text size chosen in iPhone settings, within what the cards can hold. Read at launch.
    static let k: CGFloat = min(1.22, max(0.94, UIFontMetrics.default.scaledValue(for: 100) / 100))
    static let display = Font.system(size: 40, weight: .heavy).width(.condensed)   // page titles, uppercase
    static let title = Font.system(size: 24 * min(k, 1.12), weight: .heavy).width(.condensed)     // card titles
    static let headline = Font.system(size: 17 * k, weight: .semibold)       // card titles, rows
    static let body = Font.system(size: 16 * k, weight: .regular)
    static let sub = Font.system(size: 14 * k, weight: .regular)             // secondary lines
    static let caption = Font.system(size: 12 * k, weight: .medium)
    static func number(_ size: CGFloat) -> Font { .system(size: size * min(k, 1.1), weight: .heavy).width(.condensed).monospacedDigit() }
    static let eyebrow = Font.system(size: 11.5, weight: .heavy)
}

// MARK: Card

struct Card<Content: View>: View {
    var padding: CGFloat = S.m + 2
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.cardFill))
            .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).strokeBorder(Theme.cardEdge, lineWidth: 1))
    }
}

/// Small uppercase label with letter spacing — the voice of the new design.
struct Eyebrow: View {
    var text: String
    var color: Color = Theme.text2
    init(_ text: String, color: Color = Theme.text2) { self.text = text; self.color = color }
    var body: some View {
        Text(text.uppercased()).font(F.eyebrow).tracking(1.4).foregroundStyle(color).lineLimit(1)
    }
}

/// Section title inside settings-style forms: same uppercase label as on the main screens.
struct FormHeader: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(F.eyebrow).tracking(1.4).foregroundStyle(Theme.text2)
            .textCase(nil)
            .padding(.top, 6).padding(.bottom, 2)
    }
}

// MARK: Buttons

struct PrimaryButton: View {
    var title: String
    var icon: String? = nil
    var enabled = true
    var action: () -> Void
    var body: some View {
        Button {
            haptic(.medium)
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .heavy)) }
                Text(title.uppercased()).tracking(0.8)
            }
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.accent))
            .opacity(enabled ? 1 : 0.4)
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }
}

struct SecondaryButton: View {
    var title: String
    var icon: String? = nil
    var action: () -> Void
    var body: some View {
        Button {
            haptic()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .bold)) }
                Text(title.uppercased()).tracking(0.8)
            }
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card2))
        }
        .buttonStyle(PressStyle())
    }
}

/// Old name — same as PrimaryButton.
struct GradientButton: View {
    var title: String
    var icon: String? = nil
    var action: () -> Void
    var body: some View { PrimaryButton(title: title, icon: icon, action: action) }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !Motion.reduce ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Round icon button for page headers.
struct HeaderButton: View {
    var icon: String
    var filled = false
    var action: () -> Void
    var body: some View {
        Button {
            haptic()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(filled ? Theme.accent : Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(filled ? Color.clear : Theme.stroke))
                .foregroundStyle(filled ? Theme.onAccent : Theme.text)
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: List row

struct ListRow<Trailing: View>: View {
    var icon: String? = nil
    var tint: Color = Theme.accent
    var title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 14) {
            if let icon { IconBadge(system: icon, color: tint, size: 36) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(F.headline).foregroundStyle(Theme.text).lineLimit(2)
                if let subtitle { Text(subtitle).font(F.sub).foregroundStyle(Theme.text2).lineLimit(2) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, S.m)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

struct RowDivider: View {
    var inset: CGFloat = S.m
    var body: some View { Rectangle().fill(Theme.stroke).frame(height: 1).padding(.leading, inset) }
}

// MARK: Small pieces

struct IconBadge: View {
    var system: String
    var color: Color
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: system)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(color.opacity(0.14)))
    }
}

struct RingView: View {
    var progress: Double
    var colors: [Color] = [Theme.accent]
    var lineWidth: CGFloat = 12
    var body: some View {
        ZStack {
            Circle().stroke((colors.first ?? Theme.accent).opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0.001), 1)))
                .stroke(colors.first ?? Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.7, dampingFraction: 0.85), value: progress)
        }
    }
}

struct MacroBar: View {
    var title: String
    var value: Double
    var goal: Double
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(title)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(fmt(value)).font(F.number(22)).foregroundStyle(Theme.text).contentTransition(.numericText())
                Text("/\(fmt(goal))").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text3)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.16))
                    Capsule().fill(color)
                        .frame(width: max(6, geo.size.width * CGFloat(min(goal > 0 ? value / goal : 0, 1))))
                        .animation(Motion.smooth, value: value)
                }
            }
            .frame(height: 6)
        }
    }
}

struct DecimalField: View {
    var placeholder: String = "0"
    @Binding var value: Double
    var integer: Bool = false
    @State private var text = ""
    @State private var loaded = false
    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(integer ? .numberPad : .decimalPad)
            .onAppear {
                if !loaded {
                    text = value == 0 ? "" : fmtPlain(value)
                    loaded = true
                }
            }
            .onChange(of: text) { newValue in
                let parsed = DecimalField.parse(newValue)
                if parsed != value { value = parsed }
            }
            .onChange(of: value) { newValue in
                if DecimalField.parse(text) != newValue {
                    text = newValue == 0 ? "" : fmtPlain(newValue)
                }
            }
    }

    static func parse(_ s: String) -> Double {
        let cleaned = s.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: "")
        return Double(cleaned) ?? 0
    }
}

struct FieldRow: View {
    var title: String
    @Binding var value: Double
    var unit: String = ""
    var integer: Bool = false
    var body: some View {
        HStack {
            Text(title).font(F.body)
            Spacer()
            DecimalField(value: $value, integer: integer)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .font(F.headline)
            if !unit.isEmpty { Text(unit).font(F.sub).foregroundStyle(Theme.text2) }
        }
    }
}

struct DateNavigator: View {
    @Binding var date: Date
    var body: some View {
        HStack {
            Button { withAnimation { date = date.adding(days: -1) } } label: {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card))
            }
            Spacer()
            VStack(spacing: 2) {
                Text(DF.dayTitle(date)).font(F.headline)
                Text(DF.string(date, "EEEE, d MMMM")).font(F.caption).foregroundStyle(Theme.text2)
            }
            Spacer()
            Button { withAnimation { date = date.adding(days: 1) } } label: {
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card))
            }
            .disabled(Calendar.current.isDateInToday(date))
            .opacity(Calendar.current.isDateInToday(date) ? 0.3 : 1)
        }
        .foregroundStyle(Theme.text)
    }
}

/// Bottom toast with an optional action (used for "Удалено · Вернуть").
struct Toast: View {
    var text: String
    var action: String? = nil
    var onAction: () -> Void = {}
    var body: some View {
        HStack(spacing: 12) {
            Text(text).font(F.sub.weight(.medium)).foregroundStyle(Theme.isDark ? Color(hex: 0x111317) : .white)
            Spacer(minLength: 8)
            if let action {
                Button(action: onAction) {
                    Text(action).font(F.sub.weight(.bold)).foregroundStyle(Theme.isDark ? Color(hex: 0x111317) : .white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18).frame(height: 50)
        .background(Capsule().fill(Theme.isDark ? Color(hex: 0xF3F4F6) : Color(hex: 0x1A1C20)))
        .padding(.horizontal, S.page)
    }
}

// MARK: - Helpers

enum DF {
    static var ru: Locale { Lang.locale }
    static func string(_ d: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = ru
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }
    /// Mon…Sun as single letters in the app language.
    static var weekLetters: [String] {
        if Lang.isRu { return ["П", "В", "С", "Ч", "П", "С", "В"] }
        var cal = Calendar(identifier: .gregorian); cal.locale = Lang.locale
        let s = cal.veryShortStandaloneWeekdaySymbols   // starts with Sunday
        return Array(s[1...]) + [s[0]]
    }
    static func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return L("Сегодня") }
        if cal.isDateInYesterday(d) { return L("Вчера") }
        return string(d, "d MMMM")
    }
}

private let numberFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = Locale(identifier: "ru_RU")   // digit grouping with a space in every language
    f.numberStyle = .decimal
    f.minimumFractionDigits = 0
    return f
}()

func fmt(_ v: Double, _ digits: Int = 0) -> String {
    let sep = Lang.isRu ? "," : "."
    if numberFormatter.decimalSeparator != sep { numberFormatter.decimalSeparator = sep }
    numberFormatter.maximumFractionDigits = digits
    return numberFormatter.string(from: NSNumber(value: v)) ?? "\(v)"
}

func fmtPlain(_ v: Double) -> String {
    if v == v.rounded() { return String(Int(v)) }
    return String(format: abs(v * 10 - (v * 10).rounded()) < 0.001 ? "%.1f" : "%.2f", v).replacingOccurrences(of: ".", with: ",")
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func isSameDay(_ other: Date) -> Bool { Calendar.current.isDate(self, inSameDayAs: other) }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self) ?? self }
}

extension View {
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L("Готово")) { hideKeyboard() }.fontWeight(.semibold)
            }
        }
    }

    func darkForm() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .tint(Theme.accent)
            .environment(\.defaultMinListRowHeight, 50)
            .scrollDismissesKeyboard(.interactively)
    }
}

/// − [count] + with quick ½ / 1 / 2 / 3 chips.
struct QuantityStepper: View {
    @Binding var count: Double
    var unitName: String = L("шт.")

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(L("Количество")).font(.subheadline)
                Spacer()
                HStack(spacing: 0) {
                    stepButton("minus") { count = max(0.5, count >= 1.5 ? count - 1 : 0.5) }
                        .disabled(count <= 0.5)
                    Text("\(fmt(count, 1)) \(unitName)")
                        .font(.headline.monospacedDigit())
                        .frame(minWidth: 84)
                        .contentTransition(.numericText())
                    stepButton("plus") { count = min(99, count < 1 ? 1 : count + 1) }
                }
                .background(Capsule().fill(Theme.card2))
            }
            HStack(spacing: 8) {
                ForEach([0.5, 1.0, 2.0, 3.0, 4.0], id: \.self) { n in
                    Button {
                        haptic()
                        withAnimation(.spring(response: 0.3)) { count = n }
                    } label: {
                        Text(n == 0.5 ? "½" : "×\(Int(n))")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(Capsule().fill(count == n ? Theme.accent : Theme.card2))
                            .foregroundStyle(count == n ? Theme.onAccent : Theme.text)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            withAnimation(.spring(response: 0.3)) { action() }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 40, height: 38)
                .foregroundStyle(Theme.text)
        }
        .buttonStyle(.plain)
    }
}

/// Stance-like 7-day strip; tap a day to select it.
struct WeekStrip: View {
    @Binding var date: Date
    @State private var anchor = Date()   // last day shown

    var body: some View {
        HStack(spacing: 6) {
            Button { withAnimation { anchor = anchor.adding(days: -7) } } label: {
                Image(systemName: "chevron.left").font(.footnote.weight(.bold)).foregroundStyle(Theme.text3).frame(width: 18)
            }
            .buttonStyle(.plain)
            ForEach((0..<7).reversed(), id: \.self) { i in
                let d = anchor.adding(days: -i)
                let selected = d.isSameDay(date)
                let isToday = Calendar.current.isDateInToday(d)
                Button {
                    haptic()
                    withAnimation(.spring(response: 0.3)) { date = d }
                } label: {
                    VStack(spacing: 4) {
                        Text(DF.string(d, "EE")).font(F.caption)
                            .foregroundStyle(selected ? Theme.onAccent.opacity(0.8) : (isToday ? Theme.accent : Theme.text3))
                        Text(DF.string(d, "d")).font(F.number(17))
                            .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Theme.accent : Color.clear))
                }
                .buttonStyle(.plain)
            }
            Button { withAnimation { anchor = min(Date(), anchor.adding(days: 7)) } } label: {
                Image(systemName: "chevron.right").font(.footnote.weight(.bold))
                    .foregroundStyle(Calendar.current.isDateInToday(anchor) ? Theme.text3.opacity(0.3) : Theme.text3).frame(width: 18)
            }
            .buttonStyle(.plain)
            .disabled(Calendar.current.isDateInToday(anchor))
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
    }
}

/// Half-circle gauge like Stance's "съедено / потрачено".
struct ArcGauge: View {
    var value: Double
    var max: Double
    var label: String
    var sub: String
    var color: Color

    var body: some View {
        ZStack {
            ArcShape().stroke(Theme.card2, style: StrokeStyle(lineWidth: 12, lineCap: .round))
            ArcShape().trim(from: 0, to: CGFloat(Swift.min(Swift.max(value / Swift.max(max, 1), 0), 1)))
                .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .animation(.spring(response: 0.8), value: value)
            VStack(spacing: 1) {
                Text(fmt(value)).font(F.number(26)).foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                Text(sub).font(.caption2).foregroundStyle(Theme.text3)
                Text(label).font(.system(size: 10, weight: .bold)).kerning(1).foregroundStyle(color == Theme.text2 ? Theme.text2 : color)
            }
            .offset(y: 14)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = min(rect.width / 2, rect.height) - 8
        p.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - 8), radius: r,
                 startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        return p
    }
}


// MARK: - Flante layout system

/// Plain app background.
struct AppBackground: View {
    var body: some View { Theme.bg.ignoresSafeArea() }
}

/// Page title used instead of the system navigation title.
struct PageHeader<Trailing: View>: View {
    var title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let subtitle { Eyebrow(subtitle, color: Theme.accent) }
                Text(title.uppercased()).font(F.display).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, S.s)
    }
}

/// Small uppercase section label with an accent bar.
struct SectionLabel: View {
    var title: String
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            Text(title.uppercased()).font(.system(size: 13, weight: .heavy)).tracking(1.8).foregroundStyle(Theme.text)
            Rectangle().fill(Theme.stroke).frame(height: 1)
            if let trailing { Eyebrow(trailing, color: Theme.text3) }
        }
        .padding(.top, 8)
    }
}


// MARK: - Liquid Glass
// On iOS 26 this is Apple's real Liquid Glass (refracts what is behind it and reacts to touch).
// On older iOS it falls back to frosted material with a thin light edge.

extension View {
    @ViewBuilder
    func liquidGlass<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.frostedGlass(shape)
        }
        #else
        self.frostedGlass(shape)
        #endif
    }

    func frostedGlass<S: Shape>(_ shape: S) -> some View {
        self.background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(Theme.cardEdge, lineWidth: 1))
            .shadow(color: .black.opacity(Theme.isDark ? 0.35 : 0.08), radius: 16, y: 6)
    }
}
