import Foundation
import BackgroundTasks
import UserNotifications

/// Best-effort фоновое обновление (BGAppRefreshTask). iOS сам решает, когда его запустить;
/// это не замена APNs. Использует /api/messenger/updates/all и локальные уведомления.
enum BackgroundRefresh {
    static let taskId = "ru.now28.mchat.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refresh)
        }
    }

    static func schedule() {
        let req = BGAppRefreshTaskRequest(identifier: taskId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { () -> Bool in
            // Отдельные экземпляры: фоновая задача может стартовать без UI.
            let store = SessionStore()
            let api = APIClient(jar: store.cookies)
            return await checkOnce(store: store, api: api)
        }
        task.expirationHandler = { work.cancel() }
        Task {
            let ok = await work.value
            task.setTaskCompleted(success: ok)
        }
    }

    /// Один опрос /updates/all и показ локальных уведомлений.
    @discardableResult
    static func checkOnce(store: SessionStore, api: APIClient) async -> Bool {
        guard store.hasSession, store.notificationsEnabled else { return false }
        guard await NotificationService.shared.ensureAuthorization() else { return false }
        guard let me = await api.me() else { return false }

        if !store.cursorReady {
            do {
                let c = try await api.initCursor()
                store.cursor = c.cursor
                store.delCursor = c.delCursor
                store.cursorReady = true
            } catch {
                return false
            }
        }
        let chats = (try? await api.chats()) ?? []
        var mutes: [Int: Int] = [:]
        for c in chats { mutes[c.id] = c.muteUntil }
        let settings = try? await api.settings()

        let oldCursor = store.cursor
        guard let updates = try? await api.updatesAll(after: oldCursor, delAfter: store.delCursor) else {
            return false
        }
        if updates.cursor > store.cursor { store.cursor = updates.cursor }
        if updates.delCursor > store.delCursor { store.delCursor = updates.delCursor }
        store.pendingBackgroundRefresh = true
        guard store.notificationsEnabled else { return true }

        let mode = settings?.notifyMode ?? "all"
        let quietStart = settings?.quietStart ?? ""
        let quietEnd = settings?.quietEnd ?? ""
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let nowSec = nowSeconds()

        for m in updates.messages {
            if m.id <= oldCursor || m.username == me.username { continue }
            if (mutes[m.chatId] ?? 0) > nowSec { continue }
            if !shouldNotifyMessage(mode: mode, quietStart: quietStart, quietEnd: quietEnd,
                                    nowMinuteOfDay: nowMinute, text: m.text, username: me.username) {
                continue
            }
            let title = m.chatTitle.isEmpty ? "Новое сообщение" : m.chatTitle
            let preview = messagePreview(text: m.text, hasAttachments: false, sticker: false)
            let isGroup = !m.displayName.isEmpty && m.displayName != title
            let line = notificationLine(displayName: m.displayName, preview: preview, isGroup: isGroup)
            NotificationService.shared.showMessage(chatId: m.chatId, title: title, body: line, messageId: m.id)
        }
        return true
    }
}
