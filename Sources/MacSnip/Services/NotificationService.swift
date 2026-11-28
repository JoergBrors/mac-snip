import Foundation
import UserNotifications

@MainActor
protocol NotificationServicing: AnyObject {
    func requestAuthorizationIfNeeded() async
    func isAllowed() async -> Bool
    func post(title: String, body: String) async
}

@MainActor
final class NotificationService: NotificationServicing {
    func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let s = await center.notificationSettings()
        if s.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert])
        }
    }

    func isAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional
    }

    func post(title: String, body: String) async {
        let center = UNUserNotificationCenter.current()
        let s = await center.notificationSettings()
        guard s.authorizationStatus == .authorized || s.authorizationStatus == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
