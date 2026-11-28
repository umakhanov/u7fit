import SwiftUI

/// Card on the Workouts tab: overall rank, progress to the next step.
struct StrengthCard: View {
    @EnvironmentObject var store: Store
    @State private var open = false

    var body: some View {
        let r = Ranks.report(store: store)
        Button { haptic(); open = true } label: {
            Card {
                HStack(spacing: 14) {
                    if let o = r.overall { RankEmblem(tier: o.tier, size: 54) }
                    else { RankEmblem(tier: Tier(index: 0), size: 54).saturation(0).opacity(0.4) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(r.experience ? L("Ранг атлета") : L("Силовой ранг")).font(F.caption).foregroundStyle(Theme.text3)
                        Text(r.overall?.tier.name ?? L("Пока без ранга")).font(F.title).foregroundStyle(Theme.text)
                        if let o = r.overall, o.tier.index < Tier.max {
                            RankBar(progress: o.progress, color: o.tier.color)
                            Text(LF("До {0} осталось {1}%", "\(Tier(index: o.tier.index + 1).name)", "\(Int((1 - o.progress) * 100))")).font(F.caption).foregroundStyle(Theme.text3)
                        } else if r.overall == nil {
                            Text(r.experience ? L("Запиши первую тренировку") : L("Сделай жим, присед, становую или подтягивания"))
                                .font(F.caption).foregroundStyle(Theme.text3)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text3)
                }
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) { StrengthView().environmentObject(store) }
    }
}

struct StrengthView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var mode: MapMode = .strength
    @State private var picked: MuscleGroup? = nil
    @State private var explain = false

    var body: some View {
        let r = Ranks.report(store: store)
        let stats = MuscleStats.compute(store)
        let ranks = Dictionary(uniqueKeysWithValues: r.groups.map { ($0.group, $0) })
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: S.l) {
                    hero(r)
                    Card {
                        VStack(alignment: .leading, spacing: S.m) {
                            Picker("", selection: $mode) { ForEach(MapMode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                            BodyMapView(mode: mode, stats: stats, ranks: ranks, selected: picked, onTap: { picked = $0 }).frame(height: 380)
                        }
                    }
                    if !r.groups.isEmpty {
                        section(L("Мышцы")) {
                            ForEach(r.groups) { g in
                                Button { picked = g.group } label: { row(tier: g.tier, title: g.group.title, sub: LF("{0} упр.", "\(g.exercises.count)"), progress: g.progress) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    if !r.exercises.isEmpty {
                        section(L("Упражнения")) {
                            ForEach(r.exercises) { e in row(tier: e.tier, title: e.name.loc, sub: exerciseLine(e, r.experience), progress: e.progress) }
                        }
                    }
                    if !r.history.isEmpty {
                        section(L("История ранга")) {
                            ForEach(r.history.prefix(12)) { h in
                                HStack(spacing: 12) {
                                    RankEmblem(tier: h.to, size: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(h.from == nil ? LF("Первый ранг: {0}", "\(h.to.name)") : (h.to > h.from! ? LF("Повышение: {0}", "\(h.to.name)") : LF("Понижение: {0}", "\(h.to.name)")))
                                            .font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                                        Text(DF.string(h.date, "d MMMM yyyy")).font(F.caption).foregroundStyle(Theme.text3)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                    Button { explain.toggle() } label: {
                        HStack { Text(L("Как считается ранг")).font(F.body.weight(.semibold)); Spacer(); Image(systemName: explain ? "chevron.up" : "chevron.down") }
                            .foregroundStyle(Theme.text)
                    }
                    .buttonStyle(.plain)
                    if explain { Text(r.experience ? Self.teenText : Self.adultText).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true) }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(r.experience ? L("Ранг атлета") : L("Силовой ранг"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
        }
        .sheet(item: $picked) { g in
            MuscleDetailSheet(group: g, stat: stats[g] ?? MuscleStat(group: g), rank: ranks[g], experience: r.experience).environmentObject(store)
        }
    }

    static let adultText = L("Для жима, приседа, становой, тяг, подтягиваний, отжиманий и брусьев берём твой лучший результат: расчётный максимум на 1 раз (формула Эпли, подходы до 12 повторений) или чистые повторения без доп. веса. Сравниваем с нормативами Strength Level для твоего пола и веса тела: Beginner — сильнее примерно 5% атлетов, Novice — 20%, Intermediate — 50%, Advanced — 80%, Elite — 95%. До Beginner — Bronze, дальше по ступеням Silver, Gold, Platinum; отрезок от Advanced до Elite делится на Diamond, Elite и Master; Elite и выше — Legend. Ранг мышцы — среднее её упражнений, общий ранг — среднее мышц. Упражнения без норматива в ранг не входят.")
    static let teenText = L("До 18 лет ранг не сравнивает тебя со взрослыми и не зависит от веса на штанге. Упражнение поднимается на ступень за каждые 6 подходов с ним, мышца — за каждые 12 подходов, общий ранг — за каждые 3 тренировки. Если исправишь тренировку и подходов станет больше или меньше, ранг сдвинется. Растёшь за регулярность, а не за рекордные веса.")

    @ViewBuilder
    private func hero(_ r: RankReport) -> some View {
        VStack(spacing: 12) {
            if let o = r.overall {
                RankEmblem(tier: o.tier, size: 96)
                Text(o.tier.name).font(.system(size: 30, weight: .heavy)).foregroundStyle(Theme.text)
                if o.tier.index < Tier.max {
                    RankBar(progress: o.progress, color: o.tier.color).frame(maxWidth: 240)
                    Text(LF("До {0} осталось {1}%", "\(Tier(index: o.tier.index + 1).name)", "\(Int((1 - o.progress) * 100))")).font(F.caption).foregroundStyle(Theme.text3)
                }
                Text(r.experience ? LF("По {0} мышцам и твоей регулярности", "\(r.groups.count)") : LF("По {0} мышцам с нормативами", "\(r.groups.count)"))
                    .font(F.caption).foregroundStyle(Theme.text3)
                ShareRankButton(tier: o.tier, title: r.experience ? L("Ранг атлета") : L("Силовой ранг"), name: store.db.profile.name, top: r.exercises.prefix(3).map { ($0.name.loc, $0.tier) })
            } else {
                RankEmblem(tier: Tier(index: 0), size: 96).saturation(0).opacity(0.4)
                Text(L("Пока без ранга")).font(F.title).foregroundStyle(Theme.text)
                Text(r.experience ? L("Запиши первую тренировку — ранг появится сразу.") : L("Ранг появится после жима, приседа, становой, тяги, подтягиваний, отжиманий или брусьев."))
                    .font(F.sub).foregroundStyle(Theme.text2).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    private func exerciseLine(_ e: ExerciseRank, _ teen: Bool) -> String {
        if teen { return LF("{0} подх.", "\(Int(e.value))") + (e.nextValue.map { LF(" · следующая ступень на {0}", "\(Int($0))") } ?? "") }
        let v = e.isReps ? LF("{0} раз", "\(fmt(e.value))") : LF("1ПМ {0} кг", "\(fmt(e.value, 1))")
        guard let n = e.nextValue else { return v }
        return v + (e.isReps ? LF(" · до след.: {0} раз", "\(Int(ceil(n)))") : LF(" · до след.: {0} кг", "\(fmt(ceil(n * 2) / 2, 1))"))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(F.headline).foregroundStyle(Theme.text)
            VStack(spacing: 12) { c() }
                .padding(S.m)
                .background(RoundedRectangle(cornerRadius: S.radius, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: S.radius, style: .continuous).stroke(Theme.stroke))
        }
    }

    private func row(tier: Tier, title: String, sub: String, progress: Double) -> some View {
        HStack(spacing: 12) {
            RankEmblem(tier: tier, size: 34)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(tier.name).font(F.caption.weight(.bold)).foregroundStyle(tier.color)
                }
                Text(sub).font(F.caption).foregroundStyle(Theme.text3).lineLimit(1).minimumScaleFactor(0.8)
                if tier.index < Tier.max { RankBar(progress: progress, color: tier.color) }
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Share card

struct RankShareCard: View {
    let tier: Tier
    let title: String
    let name: String
    let top: [(String, Tier)]
    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("FLANTE").font(.system(size: 16, weight: .black)).tracking(4).foregroundStyle(Color(hex: 0xB4F03C))
                Spacer()
                Text(title.uppercased()).font(.system(size: 12, weight: .bold)).tracking(1.5).foregroundStyle(.white.opacity(0.6))
            }
            RankEmblem(tier: tier, size: 130)
            Text(tier.name).font(.system(size: 40, weight: .heavy)).foregroundStyle(.white)
            if !name.isEmpty { Text(name).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white.opacity(0.7)) }
            VStack(spacing: 10) {
                ForEach(Array(top.enumerated()), id: \.offset) { _, t in
                    HStack(spacing: 10) {
                        RankEmblem(tier: t.1, size: 26)
                        Text(t.0).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        Text(t.1.name).font(.system(size: 13, weight: .bold)).foregroundStyle(t.1.color)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
        }
        .padding(28)
        .frame(width: 390)
        .background(Color(hex: 0x0A0B0D))
    }
}

struct ShareRankButton: View {
    let tier: Tier
    let title: String
    let name: String
    let top: [(String, Tier)]
    var body: some View {
        if let img = render() {
            ShareLink(item: Image(uiImage: img), preview: SharePreview(tier.name, image: Image(uiImage: img))) {
                Label(L("Поделиться"), systemImage: "square.and.arrow.up")
                    .font(F.sub.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Theme.card2))
                    .foregroundStyle(Theme.text)
            }
        }
    }
    @MainActor private func render() -> UIImage? {
        let r = ImageRenderer(content: RankShareCard(tier: tier, title: title, name: name, top: top))
        r.scale = 3
        return r.uiImage
    }
}

// MARK: - Rank-up section for the results sheet

struct RankUpRow: View {
    let up: Ranks.RankUp
    @State private var shown = false
    var body: some View {
        HStack(spacing: 12) {
            RankEmblem(tier: up.to, size: 40).scaleEffect(shown ? 1 : 0.5).rotationEffect(.degrees(shown ? 0 : -15))
            VStack(alignment: .leading, spacing: 2) {
                Text(up.what.loc).font(F.body.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text("\(up.from.name) → \(up.to.name)").font(F.caption.weight(.bold)).foregroundStyle(up.isDown ? Theme.text2 : up.to.color)
            }
            Spacer()
            Image(systemName: up.isDown ? "arrow.down" : "arrow.up").font(.system(size: 14, weight: .heavy))
                .foregroundStyle(up.isDown ? Theme.bad : Theme.good)
        }
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.2)) { shown = true } }
    }
}
