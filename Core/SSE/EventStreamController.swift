import Foundation

/// Приём событий, пока приложение живо: SSE /api/messenger/events.
/// Перезапуск с backoff, дедупликация по id сообщения, учёт mute чата,
/// notify_mode, тихих часов и открытого чата.
/// Убитое системой приложение уведомлений НЕ получает — для этого нужен APNs
/// (отдельная серверная задача, см. README).
@MainActor
final class EventStreamController: ObservableObject {
    @Published private(set) var connected = false

    private let api: APIClient
    private let store: SessionStore
    private let sse: SSEClient
    private var loopTask: Task<Void, Never>?

    private var meId = 0
    private var meUsername = ""
    private var mutes: [Int: Int] = [:]
    private var settings: AppSettings?
    private var policyAt: TimeInterval = 0

    /// Какой чат сейчас открыт (для него уведомления не показываем).
    var activeChatProvider: () -> Int = { 0 }
    /// Сессия истекла (401) — очистить и выйти на экран входа.
    var onUnauthorized: () -> Void = {}
    /// Пришли новые события — обновить список чатов.
    var onNewEvents: () -> Void = {}

    init(api: APIClient, store: SessionStore) {
        self.api = api
        self.store = store
        self.sse = SSEClient(api: api)
    }

    func start(me: UserLite) {
        stop()
        meId = me.id
        meUsername = me.username
        policyAt = 0
        guard store.notificationsEnabled, store.hasSession else { return }
        loopTask = Task { [weak self] in
            await self?.runLoop()
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
        connected = false
    }

    /// Сбросить кэш политики уведомлений (после смены настроек/мьюта).
    func invalidatePolicy() {
        policyAt = 0
    }

    private func refreshPolicyIfNeeded() async {
        let now = Date().timeIntervalSince1970
        if policyAt > 0 && now - policyAt < 300 { return }
        policyAt = now
        if let chats = try? await api.chats() {
            var m: [Int: Int] = [:]
            for c in chats { m[c.id] = c.muteUntil }
            mutes = m
        }
        if let s = try? await api.settings() { settings = s }
    }

    private func runLoop() async {
        let granted = await NotificationService.shared.ensureAuthorization()
        guard granted else { return }
        var backoff: UInt64 = 1_500_000_000
        while !Task.isCancelled {
            if !store.hasSession { return }
            if !store.cursorReady {
                do {
                    let c = try await api.initCursor()
                    store.cursor = c.cursor
                    store.delCursor = c.delCursor
                    store.cursorReady = true
                } catch let e as APIError where e.status == 401 {
                    onUnauthorized()
                    return
                } catch {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    continue
                }
            }
            await refreshPolicyIfNeeded()
            do {
                let after = store.cursor
                let delAfter = store.delCursor
                try await sse.stream(
                    path: "/api/messenger/events",
                    query: ["after": String(after), "del_after": String(delAfter)]
                ) { [weak self] payload in
                    await self?.handleEvent(payload)
                }
                // Штатное закрытие потока сервером (~55 с) — пауза перед переподключением.
                backoff = 1_500_000_000
                if !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
            } catch let e as APIError where e.status == 401 {
                onUnauthorized()
                return
            } catch {
                if Task.isCancelled { return }
                let delay = backoff
                try? await Task.sleep(nanoseconds: delay)
                backoff = min(backoff * 2, 30_000_000_000)
            }
        }
    }

    private func handleEvent(_ payload: String) async {
        guard let data = payload.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        connected = true
        let oldCursor = store.cursor
        let cursor = jint(obj, "cursor")
        let delCursor = jint(obj, "del_cursor")
        if cursor > store.cursor { store.cursor = cursor }
        if delCursor > store.delCursor { store.delCursor = delCursor }
        let items = jarr(obj, "messages")
        if items.isEmpty { return }
        onNewEvents()
        guard store.notificationsEnabled else { return }

        let mode = settings?.notifyMode ?? "all"
        let quietStart = settings?.quietStart ?? ""
        let quietEnd = settings?.quietEnd ?? ""
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let nowMinute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let nowSec = nowSeconds()
        let activeChat = activeChatProvider()

        for o in items {
            let m = parseMessage(o)
            if m.id <= oldCursor || m.mine || m.userId == meId { continue }
            if (mutes[m.chatId] ?? 0) > nowSec { continue }
            if activeChat == m.chatId { continue }
            if !shouldNotifyMessage(mode: mode, quietStart: quietStart, quietEnd: quietEnd,
                                    nowMinuteOfDay: nowMinute, text: m.text, username: meUsername) {
                continue
            }
            let chatTitle = jstr(o, "chat_title")
            let title = chatTitle.isEmpty ? "Новое сообщение" : chatTitle
            let preview = messagePreview(text: m.text, hasAttachments: !m.attachments.isEmpty, sticker: m.sticker)
            let isGroup = !m.displayName.isEmpty && m.displayName != title
            let line = notificationLine(displayName: m.displayName, preview: preview, isGroup: isGroup)
            NotificationService.shared.showMessage(chatId: m.chatId, title: title, body: line, messageId: m.id)
        }
    }
}
