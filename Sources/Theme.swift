import SwiftUI
import UIKit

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
    var title: String { self == .dark ? "Тёмная" : "Светлая" }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case blue, green, red
    var id: String { rawValue }
    var title: String {
        switch self {
        case .blue: return "Синий"
        case .green: return "Зелёный"
        case .red: return "Красный"
        }
    }
    var swatch: [Color] {
        switch self {
        case .blue: return [Color(hex: 0x6C9BFF), Color(hex: 0x2F5BFF)]
        case .green: return [Color(hex: 0x4BE3A0), Color(hex: 0x10A86B)]
        case .red: return [Color(hex: 0xFF5A5F), Color(hex: 0xC61F27)]
        }
    }
}

/// User-selectable look. Theme reads from it; the root view is rebuilt when it changes.
final class ThemeSettings: ObservableObject {
    static let shared = ThemeSettings()
    @Published var mode: AppearanceMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "flante.mode") }
    }
    @Published var accent: AccentChoice {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: "flante.accent.v2") }
    }
    var lastTab = 0

    private init() {
        mode = AppearanceMode(rawValue: UserDefaults.standard.string(forKey: "flante.mode") ?? "") ?? .dark
        accent = AccentChoice(rawValue: UserDefaults.standard.string(forKey: "flante.accent.v2") ?? "") ?? .blue
    }

    var key: String { mode.rawValue + accent.rawValue }
}

enum Theme {
    static var isDark: Bool { ThemeSettings.shared.mode == .dark }
    static var choice: AccentChoice { ThemeSettings.shared.accent }
    static var isBlue: Bool { choice == .blue }

    // Surfaces (slightly tinted by the accent)
    static var bg: Color {
        if isDark {
            switch choice {
            case .blue: return Color(hex: 0x05070E)
            case .green: return Color(hex: 0x040907)
            case .red: return Color(hex: 0x080506)
            }
        }
        switch choice {
        case .blue: return Color(hex: 0xEEF2FA)
        case .green: return Color(hex: 0xEDF5F0)
        case .red: return Color(hex: 0xF6F1EE)
        }
    }
    static var card: Color {
        if isDark {
            switch choice {
            case .blue: return Color(hex: 0x0D1220)
            case .green: return Color(hex: 0x0B1410)
            case .red: return Color(hex: 0x15100F)
            }
        }
        return Color(hex: 0xFFFFFF)
    }
    static var card2: Color {
        if isDark {
            switch choice {
            case .blue: return Color(hex: 0x172036)
            case .green: return Color(hex: 0x14231C)
            case .red: return Color(hex: 0x231A18)
            }
        }
        switch choice {
        case .blue: return Color(hex: 0xE2E8F5)
        case .green: return Color(hex: 0xDFEDE5)
        case .red: return Color(hex: 0xEEE5E1)
        }
    }
    /// Base ink colour for text and subtle overlays.
    static var ink: Color {
        if isDark { return Color(hex: 0xEEF1F8) }
        return Color(hex: 0x0E1322)
    }
    static var text: Color { ink }
    static var text2: Color { ink.opacity(0.62) }
    static var text3: Color { ink.opacity(0.38) }
    static var stroke: Color { ink.opacity(isDark ? 0.08 : 0.09) }
    static let onAccent = Color.white

    // Accent
    static var accent: Color {
        switch choice {
        case .blue: return Color(hex: 0x4479FF)
        case .green: return Color(hex: 0x1FC27D)
        case .red: return Color(hex: 0xE5333A)
        }
    }
    static var accent2: Color {
        switch choice {
        case .blue: return Color(hex: 0x38D0FF)
        case .green: return Color(hex: 0xB7F04A)
        case .red: return Color(hex: 0xFF8A4D)
        }
    }
    static var accentDark: Color {
        switch choice {
        case .blue: return Color(hex: 0x132A6B)
        case .green: return Color(hex: 0x0B4A30)
        case .red: return Color(hex: 0x5C1418)
        }
    }
    static var accentGradient: LinearGradient {
        LinearGradient(colors: choice.swatch, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Two-tone accent → accent2 (for rings, charts, highlights).
    static var glowGradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    }
    /// Glow at the top of hero screens.
    static var heroGradient: LinearGradient {
        LinearGradient(colors: [accent.opacity(isDark ? 0.45 : 0.30), accent.opacity(isDark ? 0.12 : 0.08), bg],
                       startPoint: .top, endPoint: .bottom)
    }

    // Data colours
    static let kcal = Color(hex: 0xFF7A45)
    static let protein = Color(hex: 0x4F8DFF)
    static let fat = Color(hex: 0xEDB53A)
    static let carbs = Color(hex: 0x3EC48A)
    static let water = Color(hex: 0x3FB7EE)
    static let good = Color(hex: 0x37BF83)
    static let bad = Color(hex: 0xF0414E)
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.card2, Theme.card], startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(LinearGradient(colors: [Theme.accent.opacity(Theme.isDark ? 0.28 : 0.18), Theme.ink.opacity(0.04), Theme.ink.opacity(0.02)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
    }
}

struct RingView: View {
    var progress: Double
    var colors: [Color]
    var lineWidth: CGFloat = 14
    var body: some View {
        ZStack {
            Circle().stroke(Theme.ink.opacity(0.07), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0.001), 1)))
                .stroke(AngularGradient(colors: colors + [colors.first ?? .white], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (colors.last ?? .clear).opacity(0.45), radius: 8)
                .animation(.spring(response: 0.9, dampingFraction: 0.8), value: progress)
        }
    }
}

struct MacroBar: View {
    var title: String
    var value: Double
    var goal: Double
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ink.opacity(0.07))
                    Capsule().fill(color)
                        .frame(width: max(6, geo.size.width * CGFloat(min(goal > 0 ? value / goal : 0, 1))))
                        .shadow(color: color.opacity(0.5), radius: 4)
                        .animation(.spring(), value: value)
                }
            }
            .frame(height: 7)
            HStack(spacing: 2) {
                Text(fmt(value)).font(.subheadline.weight(.bold))
                Text("/ \(fmt(goal)) г").font(.caption).foregroundStyle(Theme.text3)
            }
        }
    }
}

struct IconBadge: View {
    var system: String
    var color: Color
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: system)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous).fill(color.opacity(0.16)))
    }
}

struct GradientButton: View {
    var title: String
    var icon: String? = nil
    var action: () -> Void
    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        }) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(Theme.accentGradient, in: Capsule())
            .shadow(color: Theme.accent.opacity(0.35), radius: 12, y: 6)
        }
        .buttonStyle(.plain)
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
            Text(title)
            Spacer()
            DecimalField(value: $value, integer: integer)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .font(.body.weight(.semibold))
            if !unit.isEmpty {
                Text(unit).foregroundStyle(Theme.text2)
            }
        }
    }
}

struct DateNavigator: View {
    @Binding var date: Date
    var body: some View {
        HStack {
            Button { withAnimation { date = date.adding(days: -1) } } label: {
                Image(systemName: "chevron.left").font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card2))
            }
            Spacer()
            VStack(spacing: 2) {
                Text(DF.dayTitle(date)).font(.headline)
                Text(DF.string(date, "EEEE, d MMMM")).font(.caption).foregroundStyle(Theme.text2)
            }
            Spacer()
            Button { withAnimation { date = date.adding(days: 1) } } label: {
                Image(systemName: "chevron.right").font(.headline)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card2))
            }
            .disabled(Calendar.current.isDateInToday(date))
            .opacity(Calendar.current.isDateInToday(date) ? 0.3 : 1)
        }
        .foregroundStyle(Theme.text)
    }
}

// MARK: - Helpers

enum DF {
    static let ru = Locale(identifier: "ru_RU")
    static func string(_ d: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = ru
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }
    static func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Сегодня" }
        if cal.isDateInYesterday(d) { return "Вчера" }
        return string(d, "d MMMM")
    }
}

private let numberFormatter: NumberFormatter = {
    let f = NumberFormatter()
    f.locale = DF.ru
    f.numberStyle = .decimal
    f.minimumFractionDigits = 0
    return f
}()

func fmt(_ v: Double, _ digits: Int = 0) -> String {
    numberFormatter.maximumFractionDigits = digits
    return numberFormatter.string(from: NSNumber(value: v)) ?? "\(v)"
}

func fmtPlain(_ v: Double) -> String {
    if v == v.rounded() { return String(Int(v)) }
    return String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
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
                Button("Готово") { hideKeyboard() }.fontWeight(.semibold)
            }
        }
    }

    func darkForm() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
    }
}

/// − [count] + with quick ½ / 1 / 2 / 3 chips.
struct QuantityStepper: View {
    @Binding var count: Double
    var unitName: String = "шт."

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Количество").font(.subheadline)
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
                            .background(Capsule().fill(count == n ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.card2)))
                            .foregroundStyle(Theme.text)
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
                        Text(DF.string(d, "EE").uppercased()).font(.system(size: 10, weight: .bold))
                            .foregroundStyle(isToday ? Theme.accent : Theme.text3)
                        Text(DF.string(d, "d")).font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(selected ? Theme.text : Theme.text2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Theme.card2 : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? Theme.accent : Color.clear, lineWidth: 1.5))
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
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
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
                Text(fmt(value)).font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text)
                    .contentTransition(.numericText())
                Text(sub).font(.caption2).foregroundStyle(Theme.text3)
                Text(label).font(.system(size: 10, weight: .heavy)).kerning(1).foregroundStyle(color == Theme.text2 ? Theme.text2 : color)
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

/// App background: deep base with soft accent glows.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(colors: [Theme.accent.opacity(Theme.isDark ? 0.28 : 0.16), .clear],
                           center: .topLeading, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Theme.accent2.opacity(Theme.isDark ? 0.12 : 0.08), .clear],
                           center: UnitPoint(x: 1.1, y: 0.35), startRadius: 10, endRadius: 380)
        }
        .ignoresSafeArea()
    }
}

/// Large page title used instead of the system navigation title.
struct PageHeader<Trailing: View>: View {
    var title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let subtitle {
                    Text(subtitle.uppercased()).font(.system(size: 12, weight: .heavy)).kerning(1.6).foregroundStyle(Theme.accent)
                }
                Text(title).font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.top, 8)
    }
}

/// Small uppercase section label with an accent bar.
struct SectionLabel: View {
    var title: String
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(Theme.glowGradient).frame(width: 14, height: 4)
            Text(title.uppercased()).font(.system(size: 12, weight: .heavy)).kerning(1.4).foregroundStyle(Theme.text2)
            Spacer()
            if let trailing { Text(trailing).font(.caption.weight(.semibold)).foregroundStyle(Theme.text3) }
        }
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
                .font(.system(size: 17, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Circle().fill(filled ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.card)))
                .overlay(Circle().stroke(Theme.stroke))
                .foregroundStyle(filled ? Theme.onAccent : Theme.text)
                .shadow(color: filled ? Theme.accent.opacity(0.4) : .clear, radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}
