import SwiftUI

/// Loading animation: a wok tosses food up and catches it again.
struct PanTossView: View {
    var size: CGFloat = 220

    private struct Piece { let kind: Int; let color: Color; let dx: CGFloat; let height: CGFloat; let delay: Double; let spin: Double; let s: CGFloat }
    private let pieces: [Piece] = [
        Piece(kind: 0, color: Color(red: 0.36, green: 0.72, blue: 0.30), dx: -0.02, height: 0.62, delay: 0.00, spin: 160, s: 0.20), // broccoli
        Piece(kind: 1, color: Color(red: 0.93, green: 0.75, blue: 0.52), dx: 0.18, height: 0.74, delay: 0.08, spin: -120, s: 0.17), // mushroom
        Piece(kind: 2, color: Color(red: 0.95, green: 0.55, blue: 0.20), dx: -0.20, height: 0.48, delay: 0.14, spin: 90, s: 0.12),  // carrot coin
        Piece(kind: 3, color: Color(red: 0.86, green: 0.32, blue: 0.20), dx: 0.30, height: 0.52, delay: 0.05, spin: 200, s: 0.11),  // tomato slice
        Piece(kind: 4, color: Color(red: 0.98, green: 0.92, blue: 0.84), dx: -0.10, height: 0.80, delay: 0.18, spin: -220, s: 0.05), // cube
        Piece(kind: 4, color: Color(red: 0.98, green: 0.92, blue: 0.84), dx: 0.08, height: 0.56, delay: 0.22, spin: 180, s: 0.05),
        Piece(kind: 5, color: Color(red: 0.40, green: 0.80, blue: 0.35), dx: -0.28, height: 0.66, delay: 0.11, spin: 0, s: 0.045), // pea
        Piece(kind: 5, color: Color(red: 0.40, green: 0.80, blue: 0.35), dx: 0.26, height: 0.86, delay: 0.03, spin: 0, s: 0.045)
    ]
    private let period = 1.25

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let phase = (t.truncatingRemainder(dividingBy: period)) / period   // 0…1
            // pan flicks up at the start of each cycle, then settles
            let flick = phase < 0.18 ? sin(phase / 0.18 * .pi) : 0
            let catchDip = (phase > 0.78 && phase < 0.95) ? sin((phase - 0.78) / 0.17 * .pi) * 0.5 : 0
            let panY = (-flick * 0.07 + catchDip * 0.04) * size
            let tilt = -flick * 9 + catchDip * 3

            ZStack {
                ForEach(pieces.indices, id: \.self) { i in
                    let p = pieces[i]
                    let local = max(0, min(1, (phase - p.delay) / 0.78))
                    let arc = 4 * local * (1 - local)                       // 0→1→0
                    piece(p)
                        .rotationEffect(.degrees(p.spin * local))
                        .offset(x: p.dx * size * (0.6 + 0.4 * local),
                                y: size * 0.12 - arc * p.height * size + panY)
                }
                pan
                    .rotationEffect(.degrees(tilt), anchor: UnitPoint(x: 0.62, y: 0.5))
                    .offset(y: size * 0.24 + panY)
            }
            .frame(width: size, height: size)
        }
        .accessibilityLabel(L("Анализ еды"))
    }

    private var pan: some View {
        ZStack {
            // handle
            Capsule().fill(Color(red: 0.30, green: 0.58, blue: 0.20))
                .frame(width: size * 0.32, height: size * 0.075)
                .rotationEffect(.degrees(-12))
                .offset(x: -size * 0.40, y: size * 0.035)
            Capsule().fill(Color(white: 0.55))
                .frame(width: size * 0.10, height: size * 0.035)
                .rotationEffect(.degrees(-12))
                .offset(x: -size * 0.21, y: 0)
            // bowl
            HalfBowl()
                .fill(Color(red: 0.22, green: 0.24, blue: 0.29))
                .frame(width: size * 0.58, height: size * 0.20)
                .offset(x: size * 0.08, y: size * 0.07)
            Capsule().fill(Color(red: 0.28, green: 0.30, blue: 0.36))
                .frame(width: size * 0.62, height: size * 0.035)
                .offset(x: size * 0.08, y: -size * 0.03)
        }
    }

    @ViewBuilder private func piece(_ p: Piece) -> some View {
        let d = size * p.s
        switch p.kind {
        case 0:
            ZStack {
                Capsule().fill(p.color.opacity(0.85)).frame(width: d * 0.28, height: d * 0.55).offset(y: d * 0.25)
                Circle().fill(p.color).frame(width: d * 0.5).offset(x: -d * 0.2, y: -d * 0.05)
                Circle().fill(p.color).frame(width: d * 0.55).offset(x: d * 0.2, y: -d * 0.08)
                Circle().fill(p.color).frame(width: d * 0.55).offset(y: -d * 0.28)
            }
            .frame(width: d, height: d)
        case 1:
            ZStack {
                RoundedRectangle(cornerRadius: d * 0.08).fill(Color(red: 0.97, green: 0.88, blue: 0.75))
                    .frame(width: d * 0.32, height: d * 0.42).offset(y: d * 0.22)
                Ellipse().fill(p.color).frame(width: d, height: d * 0.62).offset(y: -d * 0.08)
            }
            .frame(width: d, height: d)
        case 2:
            ZStack {
                Circle().fill(p.color)
                Circle().fill(Color.white.opacity(0.18)).padding(d * 0.22)
            }
            .frame(width: d, height: d)
        case 3:
            HalfBowl().fill(p.color).frame(width: d, height: d * 0.5)
        case 4:
            RoundedRectangle(cornerRadius: d * 0.2).fill(p.color).frame(width: d, height: d)
        default:
            Circle().fill(p.color).frame(width: d, height: d)
        }
    }
}

/// Bottom half of an ellipse (wok bowl / tomato slice).
struct HalfBowl: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY),
                   control1: CGPoint(x: r.minX + r.width * 0.05, y: r.maxY * 1.3),
                   control2: CGPoint(x: r.maxX - r.width * 0.05, y: r.maxY * 1.3))
        p.closeSubpath()
        return p
    }
}

/// Full loading state used by smart food search (text or photo) and barcode lookup.
struct FoodLoadingView: View {
    var title = L("Анализирую еду…")
    var subtitle = L("Обычно это занимает несколько секунд")
    var body: some View {
        VStack(spacing: 18) {
            PanTossView(size: 230)
            VStack(spacing: 6) {
                Text(title).font(.title3.bold()).foregroundStyle(Theme.text)
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
        }
        .padding(30)
    }
}
