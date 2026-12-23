import SwiftUI
import Combine

enum Route: Equatable {
    case loading
    case login
    case chats
    case chat(id: Int, title: String)
    case settings
    case profile(uid: Int)
    case cloud
}

/// Глобальное состояние приложения: сессия, маршрут, внешний вид, аватары, уведомления.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    let store: SessionStore
    let api: APIClient
    let cloud: CloudAPI
    let events: EventStreamController

    @Published var route: Route = .loading
    @Published var me: UserLite?
    @Published var appearance: Appearance
    @Published var stickerPlayOnce: Bool
    @Published var avatarVersions: [Int: Int] = [:]
    @Published var toast: String?
    @Published var pendingChatId: Int?

    private var bootstrapped = false
    private var activeChatId = 0

    var palette: Palette { buildPalette(appearance) }

    private init() {
        let store = SessionStore()
        let api = APIClient(jar: store.cookies)
        let events = EventStreamController(api: api, store: store)
        let appearance = Appearance.load()
        let playOnce = Prefs.stickerPlayOnce
        self.store = store
        self.api = api
        self.cloud = CloudAPI(jar: store.cookies)
        self.events = events
        self.appearance = appearance
        self.stickerPlayOnce = playOnce

        ImageSupport.configure()
        ImageSupport.setCookieHeader(store.cookieHeader)

        api.onUnauthorized = { [weak self] in
            self?.handleUnauthorized()
        }
        events.activeChatProvider = { [weak self] in
            self?.activeChatId ?? 0
        }
        events.onUnauthorized = { [weak self] in
            self?.handleUnauthorized()
        }
        events.onNewEvents = { [weak self] in
            self?.store.pendingBackgroundRefresh = false
            NotificationCenter.default.post(name: .mchatShouldRefreshChats, object: nil)
        }
        NotificationService.shared.onOpenChat = { [weak self] chatId in
            self?.openChatFromNotification(chatId)
        }
    }

    // MARK: - Запуск

    func bootstrap() {
        guard !bootstrapped else { return }
        bootstrapped = true
        Task { await bootstrapAsync() }
    }

    private func bootstrapAsync() async {
        guard store.hasSession else {
            route = .login
            return
        }
        if let u = await api.me() {
            await completeLogin(u, resetCursors: false)
        } else {
            store.clearSession()
            events.stop()
            route = .login
        }
    }

    private func completeLogin(_ u: UserLite, resetCursors: Bool) async {
        me = u
        if resetCursors {
            store.cursor = 0
            store.delCursor = 0
            store.cursorReady = false
        }
        await refreshAvatars()
        await startBackgroundWork()
        if let pending = pendingChatId {
            pendingChatId = nil
            activeChatId = pending
            route = .chat(id: pending, title: "")
        } else {
            activeChatId = 0
            route = .chats
        }
    }

    // MARK: - Вход/регистрация/выход

    func login(username: String, password: String, code: String?, remember: Bool) async -> LoginResult {
        do {
            let res = try await api.login(username: username, password: password, code: code, remember: remember)
            guard res.ok else { return res }
            guard let u = await api.me() else {
                return LoginResult(ok: false, need2fa: false, error: "Не удалось получить профиль", attemptsLeft: 0)
            }
            store.saveCredentials(user: username, password: password, remember: remember)
            await completeLogin(u, resetCursors: true)
            return res
        } catch {
            return LoginResult(ok: false, need2fa: false, error: userMessage(error), attemptsLeft: 0)
        }
    }

    func register(username: String, password: String, displayName: String?, invite: String,
                  remember: Bool) async -> RegisterResult {
        do {
            let res = try await api.register(username: username, password: password,
                                             displayName: displayName, invite: invite)
            if res.ok && !res.pending {
                guard let u = await api.me() else {
                    return RegisterResult(ok: false, pending: false, message: nil, error: "Не удалось получить профиль")
                }
                store.saveCredentials(user: username, password: password, remember: remember)
                await completeLogin(u, resetCursors: true)
            }
            return res
        } catch {
            return RegisterResult(ok: false, pending: false, message: nil, error: userMessage(error))
        }
    }

    func logout() async {
        await api.logout()
        clearLocalSession(message: nil)
    }

    func logoutAll() async throws {
        try await api.logoutAll()
        clearLocalSession(message: "Вы вышли на всех устройствах")
    }

    /// 401 от любого авторизованного запроса: чистим сессию и уходим на вход.
    func handleUnauthorized() {
        guard store.hasSession || me != nil else { return }
        clearLocalSession(message: "Сессия истекла. Войдите снова.")
    }

    private func clearLocalSession(message: String?) {
        store.clearSession()
        events.stop()
        me = nil
        avatarVersions = [:]
        pendingChatId = nil
        activeChatId = 0
        route = .login
        if let m = message { toast = m }
    }

    // MARK: - Навигация

    func openChatFromList(_ chat: Chat) {
        openChat(id: chat.id, title: chat.title)
    }

    func openChat(id: Int, title: String) {
        activeChatId = id
        route = .chat(id: id, title: title)
    }

    func closeChat() {
        activeChatId = 0
        route = .chats
    }

    /// Какой чат сейчас на экране (для подавления уведомлений по открытому чату).
    func setActiveChat(_ id: Int) {
        activeChatId = id
    }

    func clearActiveChat(_ id: Int) {
        if activeChatId == id { activeChatId = 0 }
    }

    func backToChats() {
        activeChatId = 0
        route = .chats
    }

    func openSettings() {
        route = .settings
    }

    func openCloud() {
        route = .cloud
    }

    func openProfile(_ uid: Int) {
        route = .profile(uid: uid)
    }

    func openChatFromNotification(_ chatId: Int) {
        guard me != nil else {
            pendingChatId = chatId
            return
        }
        if case .chat(let id, _) = route, id == chatId { return }
        openChat(id: chatId, title: "")
    }

    // MARK: - Профиль и внешний вид

    func updateMe(displayName: String?) {
        guard let cur = me else { return }
        if let d = displayName, !d.isEmpty, d != cur.displayName {
            me = UserLite(id: cur.id, username: cur.username, displayName: d)
        }
    }

    func updateAppearance(_ a: Appearance) {
        appearance = a
        a.save()
    }

    func setStickerPlayOnce(_ v: Bool) {
        stickerPlayOnce = v
        Prefs.stickerPlayOnce = v
    }

    // MARK: - Аватары и уведомления

    func refreshAvatars() async {
        if let m = try? await api.avatarVersions() {
            avatarVersions = m
        }
    }

    func startBackgroundWork() async {
        guard let u = me, store.notificationsEnabled else {
            events.stop()
            return
        }
        let granted = await NotificationService.shared.ensureAuthorization()
        if granted {
            events.start(me: u)
        } else {
            events.stop()
        }
        BackgroundRefresh.schedule()
    }

    /// Переключатель «Фоновые уведомления» в настройках.
    func setNotificationsEnabled(_ on: Bool) async {
        if on {
            let granted = await NotificationService.shared.requestAuthorization()
            if granted {
                store.notificationsEnabled = true
                await startBackgroundWork()
            } else {
                store.notificationsEnabled = false
                events.stop()
                toast = "Уведомления запрещены. Разрешите их для «Мы Chat» в Настройках iOS → Уведомления."
            }
        } else {
            store.notificationsEnabled = false
            events.stop()
        }
    }

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if let u = me, store.notificationsEnabled {
                events.start(me: u)
            }
            if store.pendingBackgroundRefresh {
                store.pendingBackgroundRefresh = false
            }
            NotificationCenter.default.post(name: .mchatShouldRefreshChats, object: nil)
        case .background:
            events.stop()
            if me != nil && store.notificationsEnabled {
                BackgroundRefresh.schedule()
            }
        case .inactive:
            break
        @unknown default:
            break
        }
    }
}
