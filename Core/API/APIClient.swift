import Foundation

let BASE_URL = "https://godlockitserv.duckdns.org"

/// REST-клиент мессенджера (URLSession + async/await, без сторонних сетевых библиотек).
/// Cookie сессии хранятся в Keychain (CookieJar) и отправляются заголовком Cookie.
/// Пароли и cookie не логируются.
final class APIClient {
    let jar: CookieJar
    private let baseURL: URL
    private let session: URLSession
    let sseSession: URLSession
    /// Вызывается на главном потоке при 401 от обычного авторизованного запроса.
    var onUnauthorized: (() -> Void)?

    init(jar: CookieJar) {
        self.jar = jar
        self.baseURL = URL(string: BASE_URL)!
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage.shared
        cfg.httpShouldSetCookies = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 600
        self.session = URLSession(configuration: cfg)
        let scfg = URLSessionConfiguration.default
        scfg.httpCookieStorage = HTTPCookieStorage.shared
        scfg.httpShouldSetCookies = true
        scfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        scfg.timeoutIntervalForRequest = 70
        scfg.timeoutIntervalForResource = 0
        self.sseSession = URLSession(configuration: scfg)
    }

    // MARK: - URL и запросы

    /// Только URL нашего сервера: чужие хосты не получают Cookie.
    func fileUrl(_ path: String) -> URL? {
        guard !path.isEmpty else { return nil }
        if path.hasPrefix("/") { return URL(string: BASE_URL + path) }
        if path.hasPrefix(BASE_URL + "/") { return URL(string: path) }
        return URL(string: BASE_URL + "/" + path)
    }

    private func makeURL(_ path: String, query: [String: String] = [:]) throws -> URL {
        guard var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError(status: 0, message: "Некорректный адрес запроса")
        }
        comps.path = path
        if !query.isEmpty {
            comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = comps.url else { throw APIError(status: 0, message: "Некорректный адрес запроса") }
        return url
    }

    private func applyHeaders(_ req: inout URLRequest) {
        let cookie = jar.header
        if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("MChat-iOS/3.2", forHTTPHeaderField: "User-Agent")
    }

    private func makeRequest(
        _ method: String,
        _ path: String,
        query: [String: String] = [:],
        json: [String: Any]? = nil,
        rawBody: Data? = nil,
        contentType: String? = nil
    ) throws -> URLRequest {
        var req = URLRequest(url: try makeURL(path, query: query))
        req.httpMethod = method
        req.timeoutInterval = 30
        if let json = json {
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        } else if let rawBody = rawBody {
            req.httpBody = rawBody
            if let ct = contentType { req.setValue(ct, forHTTPHeaderField: "Content-Type") }
        }
        applyHeaders(&req)
        return req
    }

    /// URLRequest для SSE-потока (используется SSEClient).
    func makeSSERequest(path: String, query: [String: String]) throws -> URLRequest {
        var req = URLRequest(url: try makeURL(path, query: query))
        req.httpMethod = "GET"
        req.timeoutInterval = 70
        applyHeaders(&req)
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        return req
    }

    /// Базовый запрос для картинок/видео вне SDWebImage (например, загрузка файла).
    func authorizedRequest(url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 120
        if let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
           url.host == baseURL.host {
            applyHeaders(&req)
        }
        return req
    }

    @discardableResult
    private func perform(_ req: URLRequest, handleUnauthorized: Bool = true) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            if error is CancellationError { throw APIError(status: 0, message: "Запрос отменён") }
            throw friendlyNetworkError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "Нет ответа сервера")
        }
        if let url = req.url { jar.absorb(response: http, url: url) }
        let obj = jsonDict(from: data)
        guard (200...299).contains(http.statusCode) else {
            if handleUnauthorized && http.statusCode == 401 {
                DispatchQueue.main.async { [weak self] in self?.onUnauthorized?() }
            }
            let msg = jstr(obj, "error").isEmpty ? "Ошибка сервера (\(http.statusCode))" : jstr(obj, "error")
            throw APIError(
                status: http.statusCode,
                message: msg,
                attemptsLeft: jint(obj, "attempts_left"),
                need2fa: jbool(obj, "need_2fa")
            )
        }
        if obj.isEmpty && !data.isEmpty {
            throw APIError(status: http.statusCode, message: "Некорректный ответ сервера")
        }
        return obj
    }

    private func ok(_ path: String, method: String = "GET", query: [String: String] = [:],
                    json: [String: Any]? = nil) async throws -> [String: Any] {
        let req = try makeRequest(method, path, query: query, json: json)
        return try await perform(req)
    }

    private func multipart(
        path: String,
        fields: [String: String],
        files: [(name: String, file: PickedFile)]
    ) throws -> URLRequest {
        var form = MultipartForm()
        for (k, v) in fields where !v.isEmpty { form.addField(name: k, value: v) }
        for item in files {
            let data: Data
            do {
                data = try Data(contentsOf: item.file.url)
            } catch {
                throw APIError(status: 0, message: "Не удалось прочитать файл «\(item.file.name)»")
            }
            form.addFile(name: item.name, filename: item.file.name, mime: item.file.mime, data: data)
        }
        return try makeRequest("POST", path, rawBody: form.finalized(), contentType: form.contentType)
    }

    private func parseMessageResponse(_ obj: [String: Any]) throws -> Message {
        guard let m = jdict(obj, "message") else {
            throw APIError(status: 0, message: "Сервер не вернул сообщение")
        }
        return parseMessage(m)
    }

    // MARK: - Авторизация

    func me() async -> UserLite? {
        do {
            let req = try makeRequest("GET", "/api/messenger/me")
            let obj = try await perform(req, handleUnauthorized: false)
            guard let u = jdict(obj, "user") else { return nil }
            return parseUser(u)
        } catch {
            return nil
        }
    }

    func login(username: String, password: String, code: String?, remember: Bool) async throws -> LoginResult {
        var payload: [String: Any] = ["username": username, "password": password, "remember": remember]
        if let code = code, !code.isEmpty { payload["code"] = code }
        let req = try makeRequest("POST", "/api/messenger/login", json: payload)
        do {
            _ = try await perform(req, handleUnauthorized: false)
            return LoginResult(ok: true, need2fa: false, error: nil, attemptsLeft: 0)
        } catch let e as APIError {
            if e.status == 0 { throw e }
            return LoginResult(ok: false, need2fa: e.need2fa, error: e.message, attemptsLeft: e.attemptsLeft)
        }
    }

    func register(username: String, password: String, displayName: String?, invite: String) async throws -> RegisterResult {
        var payload: [String: Any] = ["username": username, "password": password, "invite": invite]
        if let d = displayName, !d.isEmpty { payload["display_name"] = d }
        let req = try makeRequest("POST", "/api/messenger/register", json: payload)
        do {
            let obj = try await perform(req, handleUnauthorized: false)
            return RegisterResult(ok: true, pending: jbool(obj, "pending"),
                                  message: jstr(obj, "message").isEmpty ? nil : jstr(obj, "message"), error: nil)
        } catch let e as APIError {
            if e.status == 0 { throw e }
            return RegisterResult(ok: false, pending: false, message: nil, error: e.message)
        }
    }

    func logout() async {
        _ = try? await ok("/api/messenger/logout", method: "POST", json: [:])
    }

    func logoutAll() async throws {
        _ = try await ok("/api/messenger/sessions/logout-all", method: "POST", json: [:])
    }

    // MARK: - Чаты и сообщения

    func chats() async throws -> [Chat] {
        let obj = try await ok("/api/messenger/chats")
        return jarr(obj, "chats").map(parseChat)
    }

    func users(query: String) async throws -> [UserLite] {
        let obj = try await ok("/api/messenger/users", query: ["q": query])
        return jarr(obj, "users").map(parseUser)
    }

    func createDirect(username: String) async throws -> Int {
        let obj = try await ok("/api/messenger/chats", method: "POST", json: ["username": username])
        return jint(obj, "chat_id")
    }

    func createGroup(title: String, members: [String], channel: Bool) async throws -> Int {
        let obj = try await ok("/api/messenger/chats/group", method: "POST", json: [
            "title": title, "members": members.joined(separator: ","), "channel": channel
        ])
        return jint(obj, "chat_id")
    }

    func messages(chatId: Int, before: Int = 0) async throws -> MessagesPage {
        var q = ["chat_id": String(chatId)]
        if before > 0 { q["before"] = String(before) }
        let obj = try await ok("/api/messenger/messages", query: q)
        return parseMessagesPage(obj)
    }

    func updates(chatId: Int, after: Int, delAfter: Int = 0) async throws -> UpdatesPage {
        var q = ["chat_id": String(chatId), "after": String(after)]
        if delAfter > 0 { q["del_after"] = String(delAfter) }
        let obj = try await ok("/api/messenger/updates", query: q)
        return parseUpdatesPage(obj)
    }

    func initCursor() async throws -> CursorPair {
        let obj = try await ok("/api/messenger/updates/all", query: ["init": "1"])
        return CursorPair(cursor: jint(obj, "cursor"), delCursor: jint(obj, "del_cursor"))
    }

    func updatesAll(after: Int, delAfter: Int) async throws -> AllUpdates {
        let obj = try await ok("/api/messenger/updates/all", query: [
            "after": String(after), "del_after": String(delAfter)
        ])
        return parseAllUpdates(obj)
    }

    func sendMessage(chatId: Int, text: String, replyTo: Int?, files: [PickedFile],
                     sticker: Bool = false, stickerId: Int? = nil) async throws -> Message {
        var fields: [String: String] = ["chat_id": String(chatId)]
        if !text.isEmpty { fields["text"] = text }
        if sticker || stickerId != nil { fields["sticker"] = "1" }
        if let sid = stickerId { fields["sticker_id"] = String(sid) }
        if let rid = replyTo, rid > 0 { fields["reply_to"] = String(rid) }
        let req = try multipart(path: "/api/messenger/messages", fields: fields,
                                files: files.map { ("files", $0) })
        let obj = try await perform(req)
        return try parseMessageResponse(obj)
    }

    func editMessage(id: Int, text: String) async throws {
        _ = try await ok("/api/messenger/messages/\(id)/edit", method: "POST", json: ["text": text])
    }

    func deleteMessage(id: Int) async throws {
        _ = try await ok("/api/messenger/messages/\(id)", method: "DELETE")
    }

    func react(id: Int, emoji: String) async throws -> [Reaction] {
        let obj = try await ok("/api/messenger/messages/\(id)/react", method: "POST", json: ["emoji": emoji])
        return jarr(obj, "reactions").map(parseReaction)
    }

    func forward(id: Int, chatIds: [Int]) async throws {
        _ = try await ok("/api/messenger/messages/\(id)/forward", method: "POST", json: ["chat_ids": chatIds])
    }

    func search(query: String) async throws -> [SearchHit] {
        let obj = try await ok("/api/messenger/search", query: ["q": query])
        return jarr(obj, "results").map(parseSearchHit)
    }

    func read(chatId: Int, lastId: Int) async {
        _ = try? await ok("/api/messenger/read", method: "POST", json: ["chat_id": chatId, "last_id": lastId])
    }

    func typing(chatId: Int) async {
        _ = try? await ok("/api/messenger/typing", method: "POST", json: ["chat_id": chatId])
    }

    func muteChat(chatId: Int, minutes: Int) async throws {
        _ = try await ok("/api/messenger/chats/\(chatId)/mute", method: "POST", json: ["minutes": minutes])
    }

    func leaveChat(chatId: Int) async throws {
        _ = try await ok("/api/messenger/chats/\(chatId)/leave", method: "POST", json: [:])
    }

    func gallery(chatId: Int) async throws -> [Attachment] {
        let obj = try await ok("/api/messenger/chats/\(chatId)/gallery")
        return jarr(obj, "items").map(parseAttachment)
    }

    /// Скачивание вложения в файл (с Cookie). Возвращает dest.
    @discardableResult
    func downloadAttachment(id: Int, to dest: URL) async throws -> URL {
        let req = try makeRequest("GET", "/api/messenger/file/\(id)")
        let tmp: URL
        let response: URLResponse
        do {
            (tmp, response) = try await session.download(for: req)
        } catch {
            throw friendlyNetworkError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "Нет ответа сервера")
        }
        if let url = req.url { jar.absorb(response: http, url: url) }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 { DispatchQueue.main.async { [weak self] in self?.onUnauthorized?() } }
            throw APIError(status: http.statusCode, message: "Не удалось скачать файл (\(http.statusCode))")
        }
        let fm = FileManager.default
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: tmp, to: dest)
        return dest
    }

    func downloadIcs() async throws -> Data {
        let req = try makeRequest("GET", "/api/messenger/calendar.ics")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw friendlyNetworkError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "Нет ответа сервера")
        }
        if let url = req.url { jar.absorb(response: http, url: url) }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 { DispatchQueue.main.async { [weak self] in self?.onUnauthorized?() } }
            throw APIError(status: http.statusCode, message: "Не удалось скачать ICS (\(http.statusCode))")
        }
        return data
    }

    // MARK: - 2FA

    func twoFaSetup() async throws -> TwoFaSetup {
        let obj = try await ok("/api/messenger/2fa/setup", method: "POST", json: [:])
        return TwoFaSetup(secret: jstr(obj, "secret"), uri: jstr(obj, "uri"))
    }

    func twoFaEnable(code: String) async throws {
        _ = try await ok("/api/messenger/2fa/enable", method: "POST", json: ["code": code])
    }

    func twoFaDisable(password: String) async throws {
        _ = try await ok("/api/messenger/2fa/disable", method: "POST", json: ["password": password])
    }

    // MARK: - Настройки уведомлений, сессии, токены

    func settings() async throws -> AppSettings {
        parseSettings(try await ok("/api/messenger/settings"))
    }

    func saveSettings(notifyMode: String, quietStart: String, quietEnd: String,
                      ntfyEnabled: Bool, ntfyTopic: String? = nil) async throws -> AppSettings {
        var payload: [String: Any] = [
            "notify_mode": notifyMode,
            "quiet_start": quietStart,
            "quiet_end": quietEnd,
            "ntfy_enabled": ntfyEnabled
        ]
        if let topic = ntfyTopic, !topic.isEmpty { payload["ntfy_topic"] = topic }
        return parseSettings(try await ok("/api/messenger/settings", method: "POST", json: payload))
    }

    func ntfyTest() async throws -> String {
        let obj = try await ok("/api/messenger/ntfy/test", method: "POST", json: [:])
        return jstr(obj, "topic")
    }

    func sessions() async throws -> SessionsInfo {
        parseSessions(try await ok("/api/messenger/sessions"))
    }

    func botTokens() async throws -> [BotToken] {
        let obj = try await ok("/api/messenger/bot/tokens")
        return jarr(obj, "tokens").map(parseBotToken)
    }

    func createBotToken(name: String) async throws -> String {
        let obj = try await ok("/api/messenger/bot/tokens", method: "POST", json: ["name": name])
        return jstr(obj, "token")
    }

    func deleteBotToken(id: Int) async throws {
        _ = try await ok("/api/messenger/bot/tokens/\(id)", method: "DELETE")
    }

    // MARK: - Профиль и аватар

    func profile(uid: Int) async throws -> ProfileInfo {
        let obj = try await ok("/api/messenger/profile/\(uid)")
        guard let p = jdict(obj, "profile") else { throw APIError(status: 0, message: "Профиль недоступен") }
        return parseProfile(p)
    }

    func saveProfile(displayName: String, bio: String, status: String, birthday: String) async throws -> ProfileInfo {
        let obj = try await ok("/api/messenger/profile", method: "POST", json: [
            "display_name": displayName, "bio": bio, "status": status, "birthday": birthday
        ])
        guard let p = jdict(obj, "profile") else { throw APIError(status: 0, message: "Профиль недоступен") }
        return parseProfile(p)
    }

    func avatarVersions() async throws -> [Int: Int] {
        parseAvatarVersions(try await ok("/api/messenger/avatars"))
    }

    func uploadAvatar(_ file: PickedFile) async throws {
        let req = try multipart(path: "/api/messenger/avatar", fields: [:], files: [("avatar", file)])
        _ = try await perform(req)
    }

    // MARK: - Опросы

    func createPoll(chatId: Int, question: String, options: [String], multiple: Bool, anonymous: Bool) async throws -> Message {
        let obj = try await ok("/api/messenger/polls", method: "POST", json: [
            "chat_id": chatId, "question": question, "options": options,
            "multiple": multiple, "anonymous": anonymous
        ])
        return try parseMessageResponse(obj)
    }

    func votePoll(pollId: Int, optionIds: [Int]) async throws -> Message {
        let obj = try await ok("/api/messenger/polls/\(pollId)/vote", method: "POST", json: ["option_ids": optionIds])
        return try parseMessageResponse(obj)
    }

    func closePoll(pollId: Int) async throws -> Message {
        let obj = try await ok("/api/messenger/polls/\(pollId)/close", method: "POST", json: [:])
        return try parseMessageResponse(obj)
    }

    // MARK: - Стикеры

    func stickers() async throws -> [StickerPack] {
        let obj = try await ok("/api/messenger/stickers")
        return jarr(obj, "packs").map(parseStickerPack)
    }

    func createStickerPack(title: String) async throws -> StickerPack {
        let obj = try await ok("/api/messenger/stickers/packs", method: "POST", json: ["title": title])
        guard let p = jdict(obj, "pack") else { throw APIError(status: 0, message: "Набор не создан") }
        return parseStickerPack(p)
    }

    func renameStickerPack(id: Int, title: String) async throws -> StickerPack {
        let obj = try await ok("/api/messenger/stickers/packs/\(id)", method: "PATCH", json: ["title": title])
        guard let p = jdict(obj, "pack") else { throw APIError(status: 0, message: "Набор не найден") }
        return parseStickerPack(p)
    }

    func deleteStickerPack(id: Int) async throws {
        _ = try await ok("/api/messenger/stickers/packs/\(id)", method: "DELETE")
    }

    func uploadStickers(packId: Int, files: [PickedFile]) async throws -> (pack: StickerPack?, errors: [String]) {
        let req = try multipart(path: "/api/messenger/stickers/packs/\(packId)/upload", fields: [:],
                                files: files.map { ("files", $0) })
        let obj = try await perform(req)
        let pack = jdict(obj, "pack").map(parseStickerPack)
        return (pack, jlist(obj, "errors"))
    }

    func deleteSticker(id: Int) async throws {
        _ = try await ok("/api/messenger/stickers/\(id)", method: "DELETE")
    }

    func shareStickerPack(id: Int) async throws -> (token: String, link: String) {
        let obj = try await ok("/api/messenger/stickers/packs/\(id)/share", method: "POST", json: [:])
        return (jstr(obj, "token"), jstr(obj, "link"))
    }

    func stickerShareInfo(token: String) async throws -> StickerShareInfo? {
        do {
            let obj = try await ok("/api/messenger/stickers/share/\(token)")
            guard let pk = jdict(obj, "pack") else { return nil }
            return parseStickerShareInfo(pk)
        } catch let e as APIError where e.status != 0 && e.status != 401 {
            return nil
        }
    }

    /// Возвращает true, если набор уже был добавлен ранее (already).
    func addStickerShare(token: String) async throws -> Bool {
        let obj = try await ok("/api/messenger/stickers/share/\(token)/add", method: "POST", json: [:])
        return jbool(obj, "already")
    }

    func sendStickerEmoji(chatId: Int, emoji: String) async throws -> Message {
        try await sendMessage(chatId: chatId, text: emoji, replyTo: nil, files: [], sticker: true)
    }

    // MARK: - Календарь

    func calendar(month: String? = nil) async throws -> CalendarData {
        var q: [String: String] = [:]
        if let m = month, !m.isEmpty { q["month"] = m }
        return parseCalendarData(try await ok("/api/messenger/calendar", query: q))
    }

    func saveCalendarEvent(eventId: Int?, title: String, date: String, time: String,
                           yearly: Bool, visibility: String, description: String) async throws -> CalendarData {
        let payload: [String: Any] = [
            "title": title, "event_date": date, "event_time": time,
            "yearly": yearly, "visibility": visibility, "description": description
        ]
        let path = eventId != nil ? "/api/messenger/calendar/\(eventId!)" : "/api/messenger/calendar"
        let obj = try await ok(path, method: "POST", json: payload)
        guard let cal = jdict(obj, "calendar") else { throw APIError(status: 0, message: "Некорректный ответ сервера") }
        return parseCalendarData(cal)
    }

    func deleteCalendarEvent(eventId: Int) async throws -> CalendarData? {
        let obj = try await ok("/api/messenger/calendar/\(eventId)", method: "DELETE")
        return jdict(obj, "calendar").map(parseCalendarData)
    }
}
