import Foundation

/// Локальные (несекретные) настройки и ключи сессии.
/// Пароль и cookie — только в Keychain (см. KeychainStore / CookieJar).
final class SessionStore {
    private let keychain: KeychainStore
    let cookies: CookieJar
    private let defaults: UserDefaults

    private enum KeychainKey {
        static let savedUser = "saved_user"
        static let savedPassword = "saved_password"
    }

    private enum DefaultKey {
        static let rememberPassword = "mchat_remember_password"
        static let notificationsEnabled = "mchat_notifications_enabled"
        static let cursor = "mchat_cursor"
        static let delCursor = "mchat_del_cursor"
        static let cursorReady = "mchat_cursor_ready"
        static let pendingRefresh = "mchat_pending_refresh"
    }

    init(keychain: KeychainStore = KeychainStore(), defaults: UserDefaults = .standard) {
        self.keychain = keychain
        self.cookies = CookieJar(keychain: keychain)
        self.defaults = defaults
    }

    // MARK: Сессия

    var hasSession: Bool { !cookies.isEmpty }

    var cookieHeader: String { cookies.header }

    func clearSession() {
        cookies.clear()
        cursorReady = false
        cursor = 0
        delCursor = 0
    }

    // MARK: «Запомнить пароль»

    var rememberPassword: Bool {
        get { defaults.bool(forKey: DefaultKey.rememberPassword) }
        set { defaults.set(newValue, forKey: DefaultKey.rememberPassword) }
    }

    var savedUser: String {
        keychain.string(for: KeychainKey.savedUser) ?? ""
    }

    /// Пароль читается из Keychain только если включено «Запомнить пароль».
    var savedPassword: String {
        guard rememberPassword else { return "" }
        return keychain.string(for: KeychainKey.savedPassword) ?? ""
    }

    func saveCredentials(user: String, password: String, remember: Bool) {
        rememberPassword = remember
        try? keychain.setString(user, for: KeychainKey.savedUser)
        if remember {
            try? keychain.setString(password, for: KeychainKey.savedPassword)
        } else {
            keychain.remove(KeychainKey.savedPassword)
        }
    }

    func clearSavedPassword() {
        rememberPassword = false
        keychain.remove(KeychainKey.savedPassword)
    }

    // MARK: Уведомления

    var notificationsEnabled: Bool {
        get { defaults.object(forKey: DefaultKey.notificationsEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: DefaultKey.notificationsEnabled) }
    }

    // MARK: Курсоры SSE / updates-all

    var cursor: Int {
        get { defaults.integer(forKey: DefaultKey.cursor) }
        set { defaults.set(newValue, forKey: DefaultKey.cursor) }
    }

    var delCursor: Int {
        get { defaults.integer(forKey: DefaultKey.delCursor) }
        set { defaults.set(newValue, forKey: DefaultKey.delCursor) }
    }

    var cursorReady: Bool {
        get { defaults.bool(forKey: DefaultKey.cursorReady) }
        set { defaults.set(newValue, forKey: DefaultKey.cursorReady) }
    }

    var pendingBackgroundRefresh: Bool {
        get { defaults.bool(forKey: DefaultKey.pendingRefresh) }
        set { defaults.set(newValue, forKey: DefaultKey.pendingRefresh) }
    }
}

/// Настройки внешнего вида и стикеров (не секреты) в UserDefaults.
enum Prefs {
    private static let d = UserDefaults.standard

    static var stickerPlayOnce: Bool {
        get { d.object(forKey: "mchat_sticker_play_once") as? Bool ?? true }
        set { d.set(newValue, forKey: "mchat_sticker_play_once") }
    }

    static var stickerGroupOrder: [String] {
        get { (d.string(forKey: "mchat_sticker_group_order") ?? "").split(separator: ",").map(String.init) }
        set { d.set(newValue.joined(separator: ","), forKey: "mchat_sticker_group_order") }
    }

    static var theme: String {
        get { d.string(forKey: "mchat_theme") ?? AppTheme.dark.rawValue }
        set { d.set(newValue, forKey: "mchat_theme") }
    }

    static var accent: String {
        get { d.string(forKey: "mchat_accent") ?? "default" }
        set { d.set(newValue, forKey: "mchat_accent") }
    }

    static var appIcon: String {
        get { d.string(forKey: "mchat_app_icon") ?? "default" }
        set { d.set(newValue, forKey: "mchat_app_icon") }
    }

    static var font: String {
        get { d.string(forKey: "mchat_font") ?? "system" }
        set { d.set(newValue, forKey: "mchat_font") }
    }

    static var textSize: Double {
        get {
            let v = d.object(forKey: "mchat_text_size") as? Double ?? 14.5
            return min(30, max(12, v))
        }
        set { d.set(min(30, max(12, newValue)), forKey: "mchat_text_size") }
    }
}
