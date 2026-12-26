import SwiftUI

// Label check, «why this target», one-tap grams. The website has the same (app.js / train.js).

extension FoodCheck.Verdict {
    var text: String {
        switch kind {
        case .sum: return L("Белки, жиры и углеводы вместе больше 100 г в 100 г продукта. Так не бывает — проверь цифры.")
        case .empty: return LF("Калории не указаны, а по БЖУ выходит ≈ {0}.", fmt(expected))
        case .kj: return LF("Похоже, это килоджоули. В килокалориях будет {0}.", fmt(fix))
        case .high: return L("Больше 900 ккал на 100 г не бывает даже у масла. Проверь, не килоджоули ли это.")
        case .more: return LF("По БЖУ выходит ≈ {0} ккал — меньше, чем указано. Для алкоголя это нормально, иначе сверь с упаковкой.", fmt(expected))
        case .less: return LF("По БЖУ выходит ≈ {0} ккал — больше, чем указано. Бывает у продуктов с подсластителем, иначе сверь с упаковкой.", fmt(expected))
        }
    }
    var serious: Bool { kind == .sum || kind == .kj || kind == .high }
}

/// Shown when calories and macros on the label disagree. `scale` — the numbers are for a portion of this many grams / 100.
struct FoodWarning: View {
    var kcal: Double
    var protein: Double
    var fat: Double
    var carbs: Double
    var fiber: Double = 0
    var scale: Double = 1
    var onFix: ((Double) -> Void)? = nil

    var body: some View {
        let s = scale > 0 ? scale : 1
        if let v = FoodCheck.check(kcal: kcal / s, protein: protein / s, fat: fat / s, carbs: carbs / s, fiber: fiber / s) {
            let c = v.serious ? Theme.bad : Theme.fat, fix = (v.fix * s).rounded()
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(c).padding(.top, 1)
                VStack(alignment: .leading, spacing: 6) {
                    Text(s == 1 ? v.text : (v.kind == .kj ? L("Похоже, это килоджоули, а не килокалории.") : L("Калории не сходятся с БЖУ — проверь цифры.")))
                        .font(F.caption).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if v.fix > 0, let onFix {
                        Button { haptic(.medium); withAnimation(Motion.snappy) { onFix(fix) } } label: {
                            Text(LF("Поставить {0} ккал", fmt(fix))).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent).frame(minHeight: 28)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(c.opacity(0.12)))
        }
    }
}

/// «Dry or cooked?» for grain and pasta: the label is for the dry product, people often weigh it cooked.
struct DryHint: View {
    var name: String
    var kcal: Double
    var grams: Double = 0
    var onFix: ((Double) -> Void)? = nil
    var body: some View {
        if let k = FoodCheck.dry(name, kcal: kcal) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "drop.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent).padding(.top, 1)
                VStack(alignment: .leading, spacing: 6) {
                    Text(LF("Калории здесь для сухого продукта. После варки он тяжелее примерно в {0} раза.", fmt(k, 1))).font(F.caption).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    if grams >= 100, let onFix {
                        Button { haptic(.medium); withAnimation(Motion.snappy) { onFix((grams / k).rounded()) } } label: {
                            Text(LF("Я взвесил готовое → {0} г сухого", fmt((grams / k).rounded()))).font(F.caption.weight(.bold)).foregroundStyle(Theme.accent).frame(minHeight: 28)
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.accentSoft))
        }
    }
}

/// Grams in the diary: tap → half, ±25 g, double, without opening the dish.
struct GramsMenu: View {
    @EnvironmentObject var store: Store
    var entry: FoodEntry
    var onExact: () -> Void

    private var options: [(String, Double)] {
        let g = entry.grams
        let all: [(String, Double)] = [(L("Половина"), g / 2), (L("На 25 г меньше"), g - 25), (L("На 25 г больше"), g + 25), (L("В полтора раза"), g * 1.5), (L("Вдвое"), g * 2)]
        return all.filter { $0.1 >= 5 }.map { ($0.0, $0.1.rounded()) }
    }

    var body: some View {
        Menu {
            ForEach(options, id: \.0) { t, g in
                Button {
                    haptic(.medium)
                    var e = entry
                    e.grams = g
                    withAnimation(Motion.snappy) { store.updateFood(e) }
                } label: { Text(LF("{0} — {1} г", t, fmt(g))) }
            }
            Divider()
            Button { onExact() } label: { Label(L("Вписать точно"), systemImage: "pencil") }
        } label: {
            Text(LF("{0} г", fmt(entry.grams, 1))).font(F.caption.weight(.semibold)).foregroundStyle(Theme.text)
                .padding(.horizontal, 9).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.card2))
        }
        .accessibilityLabel(LF("Изменить граммы: {0}", fmt(entry.grams, 1)))
    }
}

/// «Почему столько»: every part of today's number in plain words.
struct NormSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var date: Date
    @State private var settings = false

    private var floor: Double {
        let male = store.db.profile.sex == .male
        if store.isTeen { return store.requestedKcal != nil ? store.minKcal : (male ? 1900 : 1700) }
        return male ? 1500 : 1200
    }

    var body: some View {
        let p = store.db.profile, t = store.totals(on: date), goal = store.calorieGoal, bonus = store.bonus(on: date)
        let burned = store.burned(on: date), left = goal + bonus - t.kcal
        let raw = (store.autoKcal - store.tdee).rounded(), diff = abs(raw) <= 5 ? 0 : raw
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: S.m) {
                    Card(padding: S.l) {
                        VStack(spacing: 2) {
                            Text(fmt(abs(left))).font(F.number(48)).foregroundStyle(left < 0 ? Theme.bad : Theme.text)
                            Text(left < 0 ? L("ккал сверх дня") : L("ккал осталось")).font(F.sub).foregroundStyle(Theme.text2)
                            Text(LF("{0} норма + {1} активность − {2} съедено", fmt(goal), fmt(bonus), fmt(t.kcal)))
                                .font(F.caption).foregroundStyle(Theme.text3).padding(.top, 8).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            line(L("Обычный день"), fmt(store.tdee),
                                 LF("{0}, {1}, {2} лет. {3}. ", Units.weight(store.currentWeight), Units.height(p.heightCm), "\(store.age)", p.activity.title)
                                 + (store.isTeen ? L("Формула NASEM 2023 для подростков: в ней уже есть энергия на рост.") : L("Формула Миффлина — Сан Жеора × активность без тренировок.")))
                            RowDivider()
                            if store.requestedKcal != nil {
                                line(L("Твоя норма"), fmt(goal), L("Ты указал её сам в настройках."))
                            } else {
                                line(p.goal.title, (diff > 0 ? "+" : diff < 0 ? "−" : "") + fmt(abs(diff)), goalText(p.goal))
                            }
                            RowDivider()
                            line(L("Активность за день"), "+" + fmt(bonus), burned > 0
                                 ? LF("Сожжено ≈ {0}: {1}. Добавляю {2}%, потому что расход всегда считается с ошибкой.", fmt(burned), store.burnSplit(on: date) ?? "", fmt(store.eatBackShare * 100))
                                 : L("Пока ничего сверх обычного дня."), Theme.kcal)
                            RowDivider()
                            line(L("Съедено"), "−" + fmt(t.kcal), LF("Белки {0} г, жиры {1} г, углеводы {2} г", fmt(t.protein), fmt(t.fat), fmt(t.carbs)))
                        }
                    }
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(store.isTeen ? Theme.fat : Theme.accent).padding(.top, 1)
                        Text(store.isTeen ? LF("До 18 лет ниже {0} ккал норму не опускаю: организм ещё растёт, и ему нужна энергия.", fmt(floor))
                                          : LF("Ниже {0} ккал приложение само не предложит — это уже небезопасно без врача.", fmt(floor)))
                            .font(F.caption).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill((store.isTeen ? Theme.fat : Theme.accent).opacity(0.12)))
                    if let r = store.diaryTDEE, store.db.profile.customKcal == 0 {
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(LF("По твоему дневнику ты тратишь ≈ {0} ккал", fmt(r.kcal))).font(F.headline).foregroundStyle(Theme.text)
                                Text(LF("Полных дней еды: {0}, вес изменился на {1}. Формула даёт {2}. Если записывал не всё, цифра занижена.", "\(r.days)", Units.weight(r.delta), fmt(store.tdee))).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                                if r.goal != store.calorieGoal { SecondaryButton(title: LF("Поставить норму {0} ккал", fmt(r.goal)), icon: "checkmark") { haptic(.medium); store.db.profile.customKcal = r.goal } }
                            }
                        }
                    }
                    SecondaryButton(title: L("Изменить данные и цель"), icon: "slider.horizontal.3") { settings = true }
                }
                .padding(S.page)
            }
            .background(AppBackground())
            .navigationTitle(L("Почему столько"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Закрыть")) { dismiss() } } }
            .sheet(isPresented: $settings) { ProfileView().environmentObject(store) }
        }
        .presentationDetents([.large])
        .preferredColorScheme(Theme.isDark ? .dark : .light)
    }

    private func goalText(_ g: Goal) -> String {
        switch g {
        case .lose: return L("Небольшой дефицит, чтобы уходил жир, а не мышцы.")
        case .maintain: return L("Вес держится, когда ешь столько же, сколько тратишь.")
        case .gain: return L("Небольшой плюс: больше — уже в жир.")
        }
    }

    private func line(_ t: String, _ v: String, _ sub: String, _ c: Color = Theme.text) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(F.body.weight(.semibold)).foregroundStyle(Theme.text)
                Text(sub).font(F.sub).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text(v).font(F.number(19)).foregroundStyle(c)
        }
        .padding(.horizontal, S.m).padding(.vertical, 13)
    }
}
