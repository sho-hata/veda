import Foundation
@preconcurrency import UserNotifications

/// ポモドーロの集中・休憩の満了を macOS の通知センターへ出す。
@MainActor
final class PomodoroNotifier: NSObject, UNUserNotificationCenterDelegate {
    /// `swift run` のようにバンドル外で起動すると UNUserNotificationCenter.current() がクラッシュするため、
    /// .app バンドルとして起動したときだけ有効にする。
    private let center: UNUserNotificationCenter? =
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()

    func start() {
        guard let center else { return }
        center.delegate = self
        // 完了ハンドラ版は UserNotifications のバックグラウンドキューで呼ばれ、
        // MainActor 隔離のクロージャだと Swift 6 の実行時チェックでクラッシュするため async 版を使う
        Task {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    func post(_ event: TransAmSettings.PomodoroEvent) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        switch event {
        case .focusEnded:
            content.title = "トランザム終了"
            content.body = "集中時間が終わりました。休憩しましょう。"
        case .restEnded:
            content.title = "休憩終了"
            content.body = "休憩時間が終わりました。次のトランザムを発動できます。"
        }
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "com.sho-hata.veda.pomodoro",
            content: content,
            trigger: nil
        )
        Task {
            try? await center.add(request)
        }
    }

    /// Veda が前面にあるときも通知バナーを表示する
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
