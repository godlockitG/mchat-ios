import Foundation
import UserNotifications

/// Локальные уведомления iOS (UNUserNotificationCenter).
/// Честно: это НЕ APNs-push. Уведомления приходят, пока приложение живо
/// (foreground SSE) или когда система разрешила фоновую задачу BGAppRefresh.
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    /// Нажатие на уведомление → открыть чат.
    var onOpenChat: ((Int) -> Void)?

    private let center = UNUserNotificationCenter.current()
    private let lock = NSLock()
    private var notifiedIds: [Int] = []
    private var notifiedSet = Set<Int>()
    private var authorized = false

    private override init() {
        super.init()
    }

    func configure() {
        center.delegate = self
    }

    /// Запрос/проверка разрешения. Возвращает true, если уведомления разрешены.
    func ensureAuthorization() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            setAuthorized(true)
            return true
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            setAuthorized(granted)
            return granted
        default:
            setAuthorized(false)
            return false
        }
    }

    /// Запросить разрешение (кнопка/включение фоновых уведомлений).
    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { setAuthorized(true) }
        return granted
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    private func setAuthorized(_ v: Bool) {
        lock.lock(); authorized = v; lock.unlock()
    }

    private var isAuthorized: Bool {
        lock.lock(); defer { lock.unlock() }
        return authorized
    }

    /// Дедупликация по id сообщения: одно сообщение — одно уведомление.
    private func claim(messageId: Int) -> Bool {
        guard messageId > 0 else { return true }
        lock.lock(); defer { lock.unlock() }
        if notifiedSet.contains(messageId) { return false }
        notifiedSet.insert(messageId)
        notifiedIds.append(messageId)
        if notifiedIds.count > 1000 {
            let old = Array(notifiedIds.prefix(200))
            notifiedIds.removeFirst(200)
            notifiedSet.subtract(old)
        }
        return true
    }

    /// Показать локальное уведомление о новом сообщении.
    @discardableResult
    func showMessage(chatId: Int, title: String, body: String, messageId: Int, sound: Bool = true) -> Bool {
        guard isAuthorized else { return false }
        guard claim(messageId: messageId) else { return false }
        let content = UNMutableNotificationContent()
        content.title = title.isEmpty ? "Мы Chat" : title
        content.body = body
        content.sound = sound ? .default : nil
        content.threadIdentifier = "chat-\(chatId)"
        content.userInfo = ["chat_id": chatId, "message_id": messageId]
        let request = UNNotificationRequest(identifier: "msg-\(messageId)", content: content, trigger: nil)
        center.add(request) { _ in }
        return true
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // Приложение открыто, но другой чат (или список чатов) — показываем баннер.
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        var chatId: Int?
        if let n = info["chat_id"] as? Int {
            chatId = n
        } else if let n = info["chat_id"] as? NSNumber {
            chatId = n.intValue
        } else if let s = info["chat_id"] as? String {
            chatId = Int(s)
        }
        guard let cid = chatId, cid > 0 else { return }
        await MainActor.run {
            self.onOpenChat?(cid)
        }
    }
}

extension Notification.Name {
    static let mchatShouldRefreshChats = Notification.Name("mchatShouldRefreshChats")
}
