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

enum Theme {
    static let bg = Color(hex: 0x09090F)
    static let card = Color(hex: 0x14141E)
    static let card2 = Color(hex: 0x1C1C29)
    static let stroke = Color.white.opacity(0.07)
    static let text2 = Color.white.opacity(0.55)
    static let text3 = Color.white.opacity(0.35)
    static let accent = Color(hex: 0x8B5CFF)
    static let accent2 = Color(hex: 0xFF4D8D)
    static let kcal = Color(hex: 0xFF7A45)
    static let protein = Color(hex: 0x4D9BFF)
    static let fat = Color(hex: 0xFFC83D)
    static let carbs = Color(hex: 0x3DDC97)
    static let water = Color(hex: 0x3DC8FF)
    static let good = Color(hex: 0x3DDC97)
    static let bad = Color(hex: 0xFF5A6E)

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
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
                    .stroke(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.03)],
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
            Circle().stroke(Color.white.opacity(0.07), lineWidth: lineWidth)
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
                    Capsule().fill(Color.white.opacity(0.07))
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
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Theme.accent.opacity(0.4), radius: 12, y: 6)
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
        .foregroundStyle(.white)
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
                            .foregroundStyle(.white)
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
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}
