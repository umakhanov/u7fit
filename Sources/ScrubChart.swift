import SwiftUI
import UIKit

// Charts you can drag a finger along, minute by minute. Drawn on Canvas: the line is drawn once,
// only the thin cursor moves. Vertical swipes keep scrolling the page.

/// Horizontal drags and taps only; a vertical pan is left to the ScrollView.
struct ScrubPad: UIViewRepresentable {
    var onMove: (CGFloat) -> Void          // 0…1 across the width
    var onEnd: () -> Void = {}

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        v.addGestureRecognizer(pan)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: ScrubPad
        init(_ p: ScrubPad) { parent = p }
        private func send(_ g: UIGestureRecognizer) {
            guard let v = g.view, v.bounds.width > 0 else { return }
            parent.onMove(max(0, min(1, g.location(in: v).x / v.bounds.width)))
        }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began, .changed: send(g)
            default: parent.onEnd()
            }
        }
        @objc func tap(_ g: UITapGestureRecognizer) { send(g); parent.onEnd() }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y)
        }
    }
}

enum Zone {
    static let colors: [Color] = [Color(hex: 0x7F8A9A), Color(hex: 0x5B8CFF), Color(hex: 0x3FC48C), Color(hex: 0xF0B33A), Color(hex: 0xFF8A3D), Color(hex: 0xF04452)]
    static func name(_ z: Int) -> String {
        [L("Спокойно"), L("Зона 1, лёгкая"), L("Зона 2, жиросжигание"), L("Зона 3, аэробная"), L("Зона 4, тяжёлая"), L("Зона 5, максимум")][max(0, min(5, z))]
    }
}

struct ChartBand: Equatable {
    var start: Int
    var end: Int
    var color: Color
    var title: String
    var icon: String
}

/// The pulse line itself. Equatable so that moving the cursor never redraws it.
struct PulseCanvas: View, Equatable {
    var mins: [Int]
    var from: Int
    var span: Int
    var rest: Double
    var top: Double
    var gap: Int
    var bands: [ChartBand]
    var dark: Bool

    static func bounds(_ mins: [Int], _ from: Int, _ span: Int) -> (lo: Double, hi: Double) {
        let v = mins[max(0, from)..<min(mins.count, from + span)].filter { $0 > 0 }
        let lo = Double(v.min() ?? 50), hi = Double(v.max() ?? 120)
        return (max(30, (lo / 10).rounded(.down) * 10 - 5), max((hi / 10).rounded(.up) * 10 + 5, lo + 40))
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { g, size in
            let (lo, hi) = Self.bounds(mins, from, span)
            func x(_ m: Int) -> CGFloat { CGFloat(m - from) / CGFloat(max(1, span - 1)) * size.width }
            func y(_ v: Double) -> CGFloat { size.height - CGFloat((v - lo) / (hi - lo)) * size.height }
            for b in bands where b.end > from && b.start < from + span {
                let r = CGRect(x: x(max(from, b.start)), y: 0, width: max(2, x(min(from + span - 1, b.end)) - x(max(from, b.start))), height: size.height)
                g.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(b.color.opacity(dark ? 0.13 : 0.12)))
            }
            // zone borders
            for z in 1...5 {
                let v = rest + (0.4 + Double(z) * 0.1) * max(top - rest, 40)
                guard v > lo, v < hi else { continue }
                var p = Path(); p.move(to: CGPoint(x: 0, y: y(v))); p.addLine(to: CGPoint(x: size.width, y: y(v)))
                g.stroke(p, with: .color(Zone.colors[z].opacity(0.28)), style: StrokeStyle(lineWidth: 1, dash: [2, 5]))
                g.draw(Text("\(Int(v.rounded()))").font(.system(size: 9, weight: .semibold)).foregroundColor(Zone.colors[z].opacity(0.9)), at: CGPoint(x: size.width - 2, y: max(7, y(v) - 7)), anchor: .trailing)
            }
            let lw: CGFloat = span > 720 ? 1.6 : (span > 120 ? 2.2 : 3)
            for run in BodyMath.runs(mins, maxGap: gap) where run.upperBound >= from - gap && run.lowerBound <= from + span + gap {
                var pts: [(CGPoint, Int)] = []
                for m in max(run.lowerBound, from - gap)...min(run.upperBound, from + span + gap) where mins[m] > 0 {
                    pts.append((CGPoint(x: x(m), y: y(Double(mins[m]))), BodyMath.zone(Double(mins[m]), rest: rest, max: top)))
                }
                guard let f = pts.first, let l = pts.last else { continue }
                if pts.count == 1 { g.fill(Path(ellipseIn: CGRect(x: f.0.x - lw, y: f.0.y - lw, width: lw * 2, height: lw * 2)), with: .color(Zone.colors[f.1])); continue }
                var area = Path()
                area.move(to: CGPoint(x: f.0.x, y: size.height))
                pts.forEach { area.addLine(to: $0.0) }
                area.addLine(to: CGPoint(x: l.0.x, y: size.height))
                area.closeSubpath()
                g.fill(area, with: .linearGradient(Gradient(colors: [Zone.colors[5].opacity(dark ? 0.20 : 0.14), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                var i = 0
                while i < pts.count - 1 {
                    let z = max(pts[i].1, pts[i + 1].1)
                    var p = Path(); p.move(to: pts[i].0)
                    var j = i + 1
                    p.addLine(to: pts[j].0)
                    while j < pts.count - 1, max(pts[j].1, pts[j + 1].1) == z { j += 1; p.addLine(to: pts[j].0) }
                    g.stroke(p, with: .color(Zone.colors[z]), style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                    i = j
                }
            }
        }
    }
}

/// Pulse with a cursor, zoom and one-minute steps. Works for a day, a night or a workout.
struct PulseScrubber: View {
    var mins: [Int]
    var domain: ClosedRange<Int>            // minutes that may be shown
    var rest: Double
    var top: Double
    var bands: [ChartBand] = []
    var clock: (Int) -> String
    var zooms: [Int] = [1440, 360, 60]
    var height: CGFloat = 190
    var idle: String = ""                   // shown when nothing is selected
    @State private var sel: Int? = nil
    @State private var span = 0
    @State private var from = 0
    @State private var lastZone = -1

    /// Watches write pulse every few minutes, bands every minute: a line may bridge only the usual pause.
    private var gap: Int {
        let idx = mins.indices.filter { mins[$0] > 0 }
        guard idx.count > 10 else { return 6 }
        let d = zip(idx.dropFirst(), idx).map { $0 - $1 }.sorted()
        return max(3, min(15, d[d.count * 3 / 4] * 2 + 1))
    }
    private var full: Int { domain.count }
    private var curSpan: Int { span == 0 ? full : min(span, full) }
    private var curFrom: Int { max(domain.lowerBound, min(from == 0 && span == 0 ? domain.lowerBound : from, domain.upperBound + 1 - curSpan)) }

    var body: some View {
        let g = gap
        VStack(alignment: .leading, spacing: 12) {
            readout
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    PulseCanvas(mins: mins, from: curFrom, span: curSpan, rest: rest, top: top, gap: g, bands: bands, dark: Theme.isDark).equatable()
                    if let s = sel, s >= curFrom, s < curFrom + curSpan { cursor(s, geo.size) }
                    ScrubPad(onMove: { f in move(f, g) })
                }
            }
            .frame(height: height)
            .accessibilityElement()
            .accessibilityLabel(L("График пульса"))
            .accessibilityValue(sel.map { "\(clock($0)), \(mins[$0] > 0 ? "\(mins[$0])" : L("нет данных"))" } ?? idle)
            .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
            ticks
            controls
        }
        #if DEBUG
        .onAppear { if Demo.on && ProcessInfo.processInfo.arguments.contains("-touch") { sel = 1100 } }
        #endif
    }

    private func cursor(_ s: Int, _ size: CGSize) -> some View {
        let (lo, hi) = PulseCanvas.bounds(mins, curFrom, curSpan)
        let x = CGFloat(s - curFrom) / CGFloat(max(1, curSpan - 1)) * size.width
        let v = Double(mins[s]), z = BodyMath.zone(v, rest: rest, max: top)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(Theme.text.opacity(0.55)).frame(width: 1.5, height: size.height).offset(x: x - 0.75)
            if mins[s] > 0 {
                Circle().fill(Zone.colors[z]).frame(width: 13, height: 13).overlay(Circle().stroke(Theme.card, lineWidth: 3))
                    .offset(x: x - 6.5, y: size.height - CGFloat((v - lo) / (hi - lo)) * size.height - 6.5)
            }
        }
        .allowsHitTesting(false)
    }

    private var readout: some View {
        HStack(alignment: .center, spacing: 10) {
            if let s = sel {
                let v = mins[s], z = BodyMath.zone(Double(v), rest: rest, max: top)
                Text(v > 0 ? "\(v)" : "—").font(F.number(40)).foregroundStyle(v > 0 ? Zone.colors[z] : Theme.text3).frame(minWidth: 66, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(clock(s)).font(F.number(18)).foregroundStyle(Theme.text)
                    Text(v > 0 ? [context(s), Zone.name(z)].compactMap { $0 }.joined(separator: " · ") : L("нет данных за эту минуту")).font(F.caption).foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Button { sel = nil } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.text3).frame(width: 34, height: 34).background(Circle().fill(Theme.card2)) }
                    .buttonStyle(.plain).accessibilityLabel(L("Убрать метку"))
            } else {
                Image(systemName: "hand.draw.fill").font(.system(size: 15)).foregroundStyle(Theme.text3)
                Text(idle.isEmpty ? L("Веди пальцем по графику") : idle).font(F.sub).foregroundStyle(Theme.text2).lineLimit(2)
                Spacer(minLength: 0)
            }
        }
        .frame(height: 46)
    }

    private func context(_ m: Int) -> String? { bands.last { m >= $0.start && m <= $0.end }?.title }

    private var ticks: some View {
        HStack {
            ForEach(0..<5, id: \.self) { i in
                Text(clock(min(domain.upperBound, curFrom + (curSpan * i) / 4))).font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(Theme.text3)
                if i < 4 { Spacer(minLength: 0) }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            ForEach(zooms.filter { $0 <= full || $0 == zooms.first }, id: \.self) { z in
                let on = curSpan == min(z, full)
                Button { haptic(); zoom(z) } label: {
                    Text(z > full ? L("Вся") : z >= 60 ? LF("{0} ч", "\(z / 60)") : LF("{0} мин", "\(z)")).font(F.caption.weight(.bold)).foregroundStyle(on ? Theme.onAccent : Theme.text2)
                        .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(on ? Theme.accent : Theme.card2))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            stepButton("chevron.left", -1)
            stepButton("chevron.right", 1)
        }
    }
    private func stepButton(_ i: String, _ d: Int) -> some View {
        Button { step(d) } label: { Image(systemName: i).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.text).frame(width: 44, height: 36).background(Capsule().fill(Theme.card2)) }
            .buttonStyle(.plain).holdRepeats()
            .accessibilityLabel(d < 0 ? L("На минуту назад") : L("На минуту вперёд"))
    }

    private var anchor: Int { sel ?? mins.lastIndex { $0 > 0 } ?? domain.upperBound }
    private func zoom(_ z: Int) {
        withAnimation(Motion.snappy) {
            span = min(z, full)
            from = max(domain.lowerBound, min(anchor - span / 2, domain.upperBound + 1 - span))
        }
    }
    private func step(_ d: Int) {
        let n = max(domain.lowerBound, min(domain.upperBound, anchor + (sel == nil ? 0 : d)))
        pickMinute(n)
        if n < curFrom { from = n } else if n >= curFrom + curSpan { from = n - curSpan + 1 }
    }
    private func move(_ f: CGFloat, _ g: Int) {
        if curSpan < full {           // near the edge the window slides on
            let d = max(1, curSpan / 60)
            if f > 0.97 { from = min(domain.upperBound + 1 - curSpan, curFrom + d) } else if f < 0.03 { from = max(domain.lowerBound, curFrom - d) }
        }
        let m = min(domain.upperBound, curFrom + Int((f * CGFloat(curSpan - 1)).rounded()))
        pickMinute(BodyMath.nearest(mins, to: m, within: g / 2 + 1) ?? m)
    }
    private func pickMinute(_ m: Int) {
        guard m != sel, mins.indices.contains(m) else { return }
        sel = m
        let z = mins[m] > 0 ? BodyMath.zone(Double(mins[m]), rest: rest, max: top) : -1
        if z != lastZone { UISelectionFeedbackGenerator().selectionChanged(); lastZone = z }
    }
}

extension View {
    @ViewBuilder func holdRepeats() -> some View {
        if #available(iOS 17, *) { self.buttonRepeatBehavior(.enabled) } else { self }
    }
}

// MARK: - The night

enum SleepStage {
    static let order = [2, 5, 3, 4]
    static func color(_ k: Int) -> Color {
        switch k {
        case 2: return Color(hex: 0xF0B33A)
        case 3: return Color(hex: 0x5B8CFF)
        case 4: return Color(hex: 0x6A4BFF)
        case 5: return Color(hex: 0x3DC9EC)
        default: return Color(hex: 0x5B8CFF)
        }
    }
    static func name(_ k: Int) -> String {
        switch k {
        case 2: return L("Не спал")
        case 3: return L("Лёгкий сон")
        case 4: return L("Глубокий сон")
        case 5: return L("Быстрый сон (REM)")
        default: return L("Сон")
        }
    }
}

/// Sleep stages with pulse underneath; one finger reads both.
struct NightScrubber: View {
    var segs: [[Int]]           // start, end, kind; minutes after 21:00
    var pulse: [Int]            // same axis, 0 = nothing recorded
    var a: Int
    var b: Int
    @State private var sel: Int? = nil
    @State private var lastKind = 0

    private var staged: Bool { segs.contains { $0[2] >= 3 } }
    private func kind(_ m: Int) -> Int? { segs.last { m >= $0[0] && m < $0[1] }?[2] }
    private var hasPulse: Bool { pulse.contains { $0 > 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let s = sel {
                    let k = kind(s)
                    RoundedRectangle(cornerRadius: 3).fill(k.map(SleepStage.color) ?? Theme.text3).frame(width: 6, height: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(k.map(SleepStage.name) ?? L("нет данных")).font(F.headline).foregroundStyle(Theme.text)
                        Text(Store.sleepClock(s)).font(F.number(14)).foregroundStyle(Theme.text2)
                    }
                    Spacer()
                    if let i = BodyMath.nearest(pulse, to: s, within: 5) {
                        VStack(alignment: .trailing, spacing: 0) { Text("\(pulse[i])").font(F.number(24)).foregroundStyle(Theme.bad); Text(L("уд/мин")).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text3) }
                    }
                } else {
                    Image(systemName: "hand.draw.fill").font(.system(size: 15)).foregroundStyle(Theme.text3)
                    Text(L("Веди пальцем по ночи")).font(F.sub).foregroundStyle(Theme.text2)
                    Spacer()
                }
            }
            .frame(height: 38)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    NightCanvas(segs: segs, pulse: pulse, a: a, b: b, staged: staged, hasPulse: hasPulse).equatable()
                    if let s = sel {
                        Rectangle().fill(Theme.text.opacity(0.6)).frame(width: 1.5, height: geo.size.height).offset(x: CGFloat(s - a) / CGFloat(max(1, b - a)) * geo.size.width - 0.75).allowsHitTesting(false)
                    }
                    ScrubPad(onMove: { f in
                        let m = a + Int((f * CGFloat(b - a)).rounded())
                        guard m != sel else { return }
                        sel = m
                        let k = kind(m) ?? 0
                        if k != lastKind { UISelectionFeedbackGenerator().selectionChanged(); lastKind = k }
                    })
                }
            }
            .frame(height: (staged ? 108 : 34) + (hasPulse ? 70 : 0))
            HStack {
                Text(Store.sleepClock(a)); Spacer(); Text(Store.sleepClock((a + b) / 2)); Spacer(); Text(Store.sleepClock(b))
            }
            .font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(Theme.text3)
        }
    }
}

private struct NightCanvas: View, Equatable {
    var segs: [[Int]]
    var pulse: [Int]
    var a: Int
    var b: Int
    var staged: Bool
    var hasPulse: Bool
    var body: some View {
        Canvas { g, size in
            let lanes = staged ? 4 : 1, laneH: CGFloat = staged ? 27 : 34, total = CGFloat(max(1, b - a))
            func x(_ m: Int) -> CGFloat { CGFloat(m - a) / total * size.width }
            func lane(_ k: Int) -> CGFloat { staged ? CGFloat(SleepStage.order.firstIndex(of: k) ?? 2) * laneH : 0 }
            var prev: (CGFloat, CGFloat)? = nil
            for s in segs.sorted(by: { $0[0] < $1[0] }) {
                let x0 = x(max(a, s[0])), x1 = x(min(b, s[1])), y = lane(s[2])
                guard x1 > x0 else { continue }
                if staged, let p = prev, abs(p.0 - x0) < 2, p.1 != y {
                    var l = Path(); l.move(to: CGPoint(x: x0, y: min(p.1, y) + 12)); l.addLine(to: CGPoint(x: x0, y: max(p.1, y) + 12))
                    g.stroke(l, with: .color(Theme.text3.opacity(0.4)), lineWidth: 1)
                }
                g.fill(Path(roundedRect: CGRect(x: x0, y: y + 3, width: max(2.5, x1 - x0), height: laneH - 8), cornerRadius: min(5, (x1 - x0) / 2)), with: .color(SleepStage.color(s[2])))
                prev = (x1, y)
            }
            guard hasPulse else { return }
            let y0 = CGFloat(lanes) * laneH + 8, h = size.height - y0
            let v = pulse[max(0, a)...min(pulse.count - 1, max(a, b))].filter { $0 > 0 }
            guard !v.isEmpty else { return }
            let lo = Double((v.min() ?? 40) - 3), hi = Double((v.max() ?? 90) + 3)
            for r in BodyMath.runs(pulse, maxGap: 12) {
                var p = Path(), first = true
                for m in r where pulse[m] > 0 && m >= a && m <= b {
                    let pt = CGPoint(x: x(m), y: y0 + h - CGFloat((Double(pulse[m]) - lo) / max(1, hi - lo)) * h)
                    if first { p.move(to: pt); first = false } else { p.addLine(to: pt) }
                }
                g.stroke(p, with: .color(Theme.bad), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - Trends

struct TrendPoint: Equatable { var date: Date; var value: Double? }

/// Bars or a line over days with the person's usual range behind them.
struct TrendScrubber: View {
    var points: [TrendPoint]
    var bars: Bool
    var color: (Double) -> Color
    var format: (Double) -> String
    var band: ClosedRange<Double>? = nil
    var zero = false
    @State private var sel: Int? = nil

    var body: some View {
        let v = points.compactMap(\.value)
        let lo0 = min(v.min() ?? 0, band?.lowerBound ?? .infinity), hi0 = max(v.max() ?? 1, band?.upperBound ?? -.infinity)
        let pad = max((hi0 - lo0) * 0.15, 1), lo = zero || bars ? 0 : lo0 - pad, hi = hi0 + pad
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                let i = sel ?? points.lastIndex { $0.value != nil }
                Text(i.flatMap { points[$0].value }.map(format) ?? "—").font(F.number(30)).foregroundStyle(i.flatMap { points[$0].value }.map(color) ?? Theme.text3)
                Text(i.map { DF.dayTitle(points[$0].date) } ?? L("нет данных")).font(F.sub).foregroundStyle(Theme.text2)
                Spacer()
                if v.count > 1 {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(format(v.reduce(0, +) / Double(v.count))).font(F.number(16)).foregroundStyle(Theme.text)
                        Text(L("в среднем")).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text3)
                    }
                }
            }
            GeometryReader { geo in
                let n = max(1, points.count), w = geo.size.width / CGFloat(n), h = geo.size.height
                let y: (Double) -> CGFloat = { h - CGFloat(($0 - lo) / max(hi - lo, 0.001)) * h }
                ZStack(alignment: .topLeading) {
                    Canvas { g, size in
                        if let b = band {
                            g.fill(Path(roundedRect: CGRect(x: 0, y: y(b.upperBound), width: size.width, height: max(4, y(b.lowerBound) - y(b.upperBound))), cornerRadius: 6), with: .color(Theme.good.opacity(0.13)))
                        }
                        if bars {
                            for (i, p) in points.enumerated() {
                                guard let v = p.value else { continue }
                                let bw = max(2, w * 0.62), top = y(v)
                                g.fill(Path(roundedRect: CGRect(x: CGFloat(i) * w + (w - bw) / 2, y: top, width: bw, height: max(3, h - top)), cornerRadius: min(5, bw / 2)), with: .color(color(v).opacity(sel == nil || sel == i ? 1 : 0.4)))
                            }
                        } else {
                            var path = Path(), last: Int? = nil
                            for (i, p) in points.enumerated() {
                                guard let v = p.value else { continue }
                                let pt = CGPoint(x: (CGFloat(i) + 0.5) * w, y: y(v))
                                // two missing days or more: a break, not a guess
                                if let l = last, i - l <= 2 { path.addLine(to: pt) } else { path.move(to: pt) }
                                last = i
                            }
                            g.stroke(path, with: .color(Theme.text3.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            for (i, p) in points.enumerated() {
                                guard let v = p.value else { continue }
                                let r: CGFloat = sel == i ? 6 : (n > 40 ? 2.2 : 3.6)
                                g.fill(Path(ellipseIn: CGRect(x: (CGFloat(i) + 0.5) * w - r, y: y(v) - r, width: r * 2, height: r * 2)), with: .color(color(v)))
                            }
                        }
                    }
                    if let s = sel { Rectangle().fill(Theme.text.opacity(0.35)).frame(width: 1.2, height: h).offset(x: (CGFloat(s) + 0.5) * w - 0.6).allowsHitTesting(false) }
                    ScrubPad(onMove: { f in
                        let i = min(n - 1, Int(f * CGFloat(n)))
                        if i != sel { sel = i; UISelectionFeedbackGenerator().selectionChanged() }
                    })
                }
            }
            .frame(height: 140)
            HStack {
                Text(points.first.map { DF.dayTitle($0.date) } ?? ""); Spacer(); Text(points.last.map { DF.dayTitle($0.date) } ?? "")
            }
            .font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.text3)
        }
        .onChange(of: points) { _ in sel = nil }
    }
}
