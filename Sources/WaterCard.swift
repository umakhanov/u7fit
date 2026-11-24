import SwiftUI

/// Water tracker: tap + to log one glass; "…" to change glass size, daily goal or the total.
struct WaterCard: View {
    @EnvironmentObject var store: Store
    var date: Date
    var compact = false

    @State private var showMenu = false
    @State private var editKind: EditKind? = nil
    @State private var input = ""

    enum EditKind: String, Identifiable { case glass, goal, total; var id: String { rawValue } }

    private var ml: Double { store.water(on: date) }
    private var goal: Double { max(store.db.profile.waterGoalMl, 1) }
    private var progress: Double { min(ml / goal, 1) }

    var body: some View {
        Card(padding: compact ? 16 : 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.water)
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.water.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(L("Вода")).font(F.headline).foregroundStyle(Theme.text)
                        Text(LF("{0} из {1} л", "\(liters(ml))", "\(liters(goal))")).font(F.sub).foregroundStyle(Theme.text2)
                            .contentTransition(.numericText())
                    }
                    Spacer(minLength: 0)
                    Button { showMenu = true } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Theme.text2)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Theme.card2))
                    }
                    .buttonStyle(.plain)
                    Button {
                        haptic(.medium)
                        withAnimation(.spring(response: 0.35)) { store.addWater(store.glassMl, day: date) }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Theme.water))
                    }
                    .buttonStyle(.plain)
                }

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.card2)
                        Capsule().fill(Theme.water)
                            .frame(width: max(progress > 0 ? 28 : 0, g.size.width * progress))
                        Text("\(Int((ml / goal * 100).rounded()))%")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(progress > 0.12 ? .white : Theme.text2)
                            .padding(.leading, 10)
                    }
                }
                .frame(height: 22)
                .animation(.spring(response: 0.5), value: ml)

                HStack {
                    Text(LF("Стакан {0} мл", "\(Int(store.glassMl))")).font(F.caption).foregroundStyle(Theme.text3)
                    Spacer()
                    if ml > 0 {
                        Button {
                            haptic()
                            withAnimation(.spring(response: 0.35)) { store.addWater(-store.glassMl, day: date) }
                        } label: {
                            Text(L("− убрать стакан")).font(.caption.weight(.semibold)).foregroundStyle(Theme.text2)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .confirmationDialog(L("Вода"), isPresented: $showMenu, titleVisibility: .hidden) {
            Button(LF("Объём стакана ({0} мл)", "\(Int(store.glassMl))")) { open(.glass) }
            Button(LF("Цель по воде ({0} л)", "\(liters(goal))")) { open(.goal) }
            Button(L("Изменить выпитое за день")) { open(.total) }
            Button(L("Отмена"), role: .cancel) {}
        }
        .alert(title(for: editKind), isPresented: Binding(get: { editKind != nil }, set: { if !$0 { editKind = nil } })) {
            TextField(L("мл"), text: $input).keyboardType(.numberPad)
            Button(L("Сохранить")) { apply() }
            Button(L("Отмена"), role: .cancel) { editKind = nil }
        } message: {
            Text(L("Введи значение в миллилитрах"))
        }
    }

    private func open(_ k: EditKind) {
        switch k {
        case .glass: input = String(Int(store.glassMl))
        case .goal: input = String(Int(goal))
        case .total: input = String(Int(ml))
        }
        editKind = k
    }

    private func title(for k: EditKind?) -> String {
        switch k {
        case .glass: return L("Объём стакана")
        case .goal: return L("Цель по воде")
        case .total: return L("Выпито за день")
        case nil: return ""
        }
    }

    private func apply() {
        let v = Double(input.filter(\.isNumber)) ?? 0
        switch editKind {
        case .glass: if v >= 20 && v <= 2000 { store.db.profile.glassMl = v }
        case .goal: if v >= 300 && v <= 8000 { store.db.profile.waterGoalMl = v }
        case .total: withAnimation { store.setWater(min(v, 15000), day: date) }
        case nil: break
        }
        editKind = nil
        haptic()
    }

    private func liters(_ v: Double) -> String { fmt(v / 1000, v.truncatingRemainder(dividingBy: 1000) == 0 ? 0 : 2) }
}
