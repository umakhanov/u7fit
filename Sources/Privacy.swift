import SwiftUI
import UIKit

/// Permission to send words and photos to outside AI services (App Review 5.1.2). Asked once, can be taken back in settings.
enum AIConsent {
    /// v2: the coach now also gets recent workouts, so everybody is asked once more.
    private static let key = "flante.ai.ok2"
    static var given: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static var refused: String { L("ИИ выключен. Включить можно в настройках, раздел «Приватность».") }
    static func reset() { UserDefaults.standard.removeObject(forKey: key) }

    @MainActor
    static func ask() async -> Bool {
        if given { return true }
        guard let top = topController() else { return false }
        return await withCheckedContinuation { c in
            let a = UIAlertController(title: L("Отправить ИИ?"),
                                      message: L("Чтобы ответить, Flante отправит твоё сообщение или фото сервисам ИИ (Google, OpenAI). Тренеру — ещё вес, рост, возраст, пол, цель и твои последние тренировки с весами. Пульс, сон и данные «Здоровья» не отправляются."),
                                      preferredStyle: .alert)
            a.addAction(UIAlertAction(title: L("Не сейчас"), style: .cancel) { _ in c.resume(returning: false) })
            a.addAction(UIAlertAction(title: L("Разрешаю"), style: .default) { _ in given = true; c.resume(returning: true) })
            top.present(a, animated: true)
        }
    }

    @MainActor
    private static func topController() -> UIViewController? {
        let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }
        var t = w?.rootViewController
        while let p = t?.presentedViewController, !p.isBeingDismissed { t = p }
        return t
    }
}

struct DeleteAccountSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var busy = false
    @State private var error: String? = nil

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: S.m) {
                Text(L("Удалить аккаунт навсегда?")).font(F.title).foregroundStyle(Theme.text)
                Text(L("С сервера сразу исчезнут профиль, тренировки, еда, вес, сон, пульс, фото и история копий. Вернуть их нельзя. Технические копии сервера удаляем по твоей просьбе.")).font(F.body).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                SecureField(L("Твой пароль"), text: $password)
                    .textContentType(.password).font(F.body)
                    .padding(16).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                if let error { Text(error).font(F.sub).foregroundStyle(Theme.bad) }
                Button {
                    busy = true; error = nil
                    Task {
                        do { try await store.deleteAccount(password: password); dismiss() }
                        catch let e { error = (e as? APIError)?.message ?? L("Не получилось удалить. Попробуй ещё раз.") }
                        busy = false
                    }
                } label: {
                    Text(busy ? L("Удаляю…") : L("Удалить навсегда")).font(F.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 54).background(Capsule().fill(Theme.bad))
                }
                .buttonStyle(.plain).disabled(busy || password.isEmpty).opacity(busy || password.isEmpty ? 0.5 : 1)
                Spacer()
            }
            .padding(S.page)
            .background(AppBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Отмена")) { dismiss() } } }
        }
    }
}
