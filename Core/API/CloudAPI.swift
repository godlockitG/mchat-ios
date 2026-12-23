import Foundation

// MARK: - Модели Облака

struct CloudEntry: Identifiable, Equatable {
    let name: String
    let path: String
    let isDir: Bool
    let kind: String
    let size: Int
    let sizeText: String
    let mtime: Int
    let thumb: String
    var id: String { path }

    var icon: String {
        if isDir { return "folder.fill" }
        switch kind {
        case "image": return "photo.fill"
        case "video": return "play.rectangle.fill"
        default: return "doc.fill"
        }
    }
}

struct CloudSharedItem: Identifiable, Equatable {
    let name: String
    let path: String
    let owner: String
    let access: String
    var id: String { path }
}

struct CloudCrumb: Identifiable, Equatable {
    let name: String
    let path: String
    var id: String { path }
}

struct CloudListing {
    let entries: [CloudEntry]
    let shared: [CloudSharedItem]
    let access: String
    let used: Int
    let quota: Int
    let crumbs: [CloudCrumb]
}

struct CloudProfile {
    let username: String
    let usedText: String
    let quotaText: String
    let remainingText: String
    let files: Int
    let photos: Int
    let videos: Int
    let percent: Double
    let qualityMode: String
}

struct CloudShareGiven: Identifiable {
    let id: Int
    let rel: String
    let username: String
    let displayName: String
    let access: String
}

struct CloudShareTarget: Identifiable {
    let username: String
    let displayName: String
    var id: String { username }
}

struct CloudShareLink: Identifiable {
    let token: String
    let url: String
    let access: String
    let active: Bool
    var id: String { token }
}

// MARK: - Парсеры (чистые функции, покрываются тестами)

func parseCloudEntry(_ o: [String: Any], dir: String, sharedFlag: Bool = false) -> CloudEntry {
    let name = jstr(o, "name")
    let serverPath = jstr(o, "path")
    let path: String
    if !serverPath.isEmpty {
        path = serverPath
    } else if dir.isEmpty {
        path = name
    } else {
        path = dir + "/" + name
    }
    let isDir = jstr(o, "type") == "dir"
    return CloudEntry(
        name: name, path: path, isDir: isDir, kind: jstr(o, "kind"),
        size: jint(o, "size"), sizeText: jstr(o, "size_text"), mtime: jint(o, "mtime"),
        thumb: jstr(o, "thumb")
    )
}

func parseCloudListing(_ obj: [String: Any], dir: String) -> CloudListing {
    let entries = jarr(obj, "entries").map { parseCloudEntry($0, dir: dir) }
    let shared = jarr(obj, "shared").map { o -> CloudSharedItem in
        CloudSharedItem(name: jstr(o, "name"), path: jstr(o, "path"),
                        owner: jstr(o, "owner"), access: jstr(o, "access"))
    }
    let crumbs = jarr(obj, "crumbs").map { o in
        CloudCrumb(name: jstr(o, "name"), path: jstr(o, "path"))
    }
    return CloudListing(entries: entries, shared: shared, access: jstr(obj, "access", "owner"),
                        used: jint(obj, "used"), quota: jint(obj, "quota"), crumbs: crumbs)
}

func parseCloudProfile(_ obj: [String: Any]) -> CloudProfile {
    let p = jdict(obj, "profile") ?? obj
    let src = jdict(p, "user") ?? p
    return CloudProfile(
        username: jstr(src, "username"), usedText: jstr(src, "used_text"),
        quotaText: jstr(src, "quota_text"), remainingText: jstr(src, "remaining_text"),
        files: jint(src, "files"), photos: jint(src, "photos"), videos: jint(src, "videos"),
        percent: jdouble(src, "percent"), qualityMode: jstr(src, "quality_mode", "original")
    )
}

func parseCloudSharesGiven(_ obj: [String: Any]) -> [CloudShareGiven] {
    jarr(obj, "given").map { o in
        CloudShareGiven(id: jint(o, "id"), rel: jstr(o, "rel"), username: jstr(o, "username"),
                        displayName: jstr(o, "display_name"), access: jstr(o, "access"))
    }
}

func parseCloudShareTargets(_ obj: [String: Any]) -> [CloudShareTarget] {
    jarr(obj, "users").map { o in
        CloudShareTarget(username: jstr(o, "username"), displayName: jstr(o, "display_name"))
    }
}

func parseCloudShareLinks(_ obj: [String: Any]) -> [CloudShareLink] {
    jarr(obj, "links").map { o in
        CloudShareLink(token: jstr(o, "token"), url: jstr(o, "url"),
                       access: jstr(o, "access"), active: jbool(o, "active", true))
    }
}

func cloudAccessTitle(_ access: String) -> String {
    switch access {
    case "owner": return "Владелец"
    case "write": return "Чтение и запись"
    case "delete": return "Чтение, запись и удаление"
    default: return "Только чтение"
    }
}

// MARK: - Клиент /api/cloud/*

/// REST-клиент «Мы Облако». Использует тот же CookieJar (Keychain), что и мессенджер.
final class CloudAPI {
    private let jar: CookieJar
    private let baseURL: URL
    private let session: URLSession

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
    }

    // MARK: Запросы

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

    private func makeRequest(_ method: String, _ path: String, query: [String: String] = [:],
                             json: [String: Any]? = nil, rawBody: Data? = nil) throws -> URLRequest {
        var req = URLRequest(url: try makeURL(path, query: query))
        req.httpMethod = method
        req.timeoutInterval = 30
        if let json = json {
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        } else if let rawBody = rawBody {
            req.httpBody = rawBody
        }
        let cookie = jar.header
        if !cookie.isEmpty { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("MChat-iOS/3.2", forHTTPHeaderField: "User-Agent")
        return req
    }

    private func check(_ response: URLResponse, _ data: Data) throws -> [String: Any] {
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "Нет ответа сервера")
        }
        if let url = response.url { jar.absorb(response: http, url: url) }
        let obj = jsonDict(from: data)
        guard (200...299).contains(http.statusCode) else {
            let msg = jstr(obj, "error").isEmpty ? "Ошибка сервера (\(http.statusCode))" : jstr(obj, "error")
            throw APIError(status: http.statusCode, message: msg)
        }
        return obj
    }

    private func send(_ req: URLRequest) async throws -> [String: Any] {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            if error is CancellationError { throw APIError(status: 0, message: "Запрос отменён") }
            throw friendlyNetworkError(error)
        }
        return try check(response, data)
    }

    @discardableResult
    private func ok(_ path: String, method: String = "GET", query: [String: String] = [:],
                    json: [String: Any]? = nil) async throws -> [String: Any] {
        try await send(try makeRequest(method, path, query: query, json: json))
    }

    // MARK: Авторизация

    func profile() async throws -> CloudProfile {
        parseCloudProfile(try await ok("/api/cloud/profile"))
    }

    func login(username: String, password: String, remember: Bool) async throws {
        let obj = try await ok("/api/cloud/login", method: "POST",
                               json: ["username": username, "password": password, "remember": remember])
        if jbool(obj, "must_change") {
            throw APIError(status: 403, message: "Требуется смена пароля в веб-версии облака")
        }
    }

    func logout() async {
        _ = try? await ok("/api/cloud/logout", method: "POST", json: [:])
    }

    func register(username: String, displayName: String, password: String, invite: String) async throws {
        _ = try await ok("/api/cloud/register", method: "POST", json: [
            "username": username, "display_name": displayName, "password": password, "invite": invite
        ])
    }

    func changePassword(current: String, new: String) async throws {
        _ = try await ok("/api/cloud/password", method: "POST",
                         json: ["current_password": current, "new_password": new])
    }

    // MARK: Файлы

    func list(path: String, sort: String = "date", type: String = "all") async throws -> CloudListing {
        let obj = try await ok("/api/cloud/list", query: ["path": path, "sort": sort, "type": type])
        return parseCloudListing(obj, dir: path)
    }

    func mkdir(path: String, name: String) async throws {
        _ = try await ok("/api/cloud/mkdir", method: "POST", json: ["path": path, "name": name])
    }

    func rename(path: String, newName: String) async throws {
        _ = try await ok("/api/cloud/rename", method: "POST", json: ["path": path, "new_name": newName])
    }

    func move(paths: [String], dest: String) async throws {
        _ = try await ok("/api/cloud/move", method: "POST", json: ["paths": paths, "dest": dest])
    }

    @discardableResult
    func delete(paths: [String]) async throws -> Int {
        let obj = try await ok("/api/cloud/delete", method: "POST", json: ["paths": paths])
        return jint(obj, "deleted")
    }

    /// Скачивает файл во временную папку и возвращает локальный URL.
    func download(path: String) async throws -> URL {
        let req = try makeRequest("GET", "/api/cloud/file", query: ["path": path, "download": "1"])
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
        if let url = response.url { jar.absorb(response: http, url: url) }
        guard (200...299).contains(http.statusCode) else {
            let msg = jstr(jsonDict(from: data), "error")
            throw APIError(status: http.statusCode, message: msg.isEmpty ? "Не удалось скачать файл" : msg)
        }
        let name = safeFileName((path as NSString).lastPathComponent)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        try data.write(to: dest, options: .atomic)
        return dest
    }

    /// Загрузка файла чанками: init → chunk (сырые байты, последовательно) → complete.
    func upload(fileURL: URL, name: String, path: String, relative: String,
                onProgress: @escaping (Double) -> Void) async throws {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw APIError(status: 0, message: "Не удалось прочитать файл «\(name)»")
        }
        let rel = relative.isEmpty ? name : relative
        let initObj = try await ok("/api/cloud/upload/init", method: "POST", json: [
            "name": name, "size": data.count, "path": path, "relative": rel
        ])
        let uploadId = jstr(initObj, "upload_id")
        guard !uploadId.isEmpty else { throw APIError(status: 0, message: "Сервер не выдал идентификатор загрузки") }
        let chunkSize = max(64 * 1024, jint(initObj, "chunk", 4 * 1024 * 1024))
        do {
            var offset = 0
            while offset < data.count {
                let end = min(offset + chunkSize, data.count)
                let part = data.subdata(in: offset..<end)
                let req = try makeRequest("POST", "/api/cloud/upload/chunk",
                                          query: ["upload_id": uploadId], rawBody: part)
                _ = try await send(req)
                offset = end
                let p = Double(offset) / Double(max(1, data.count))
                DispatchQueue.main.async { onProgress(p) }
            }
            _ = try await ok("/api/cloud/upload/complete", method: "POST", json: ["upload_id": uploadId])
        } catch {
            _ = try? await ok("/api/cloud/upload/cancel", method: "POST", json: ["upload_id": uploadId])
            throw error
        }
    }

    // MARK: Общий доступ

    func share(path: String, username: String, access: String) async throws {
        _ = try await ok("/api/cloud/share", method: "POST", json: [
            "path": path, "username": username, "access": access
        ])
    }

    func unshare(id: Int) async throws {
        _ = try await ok("/api/cloud/unshare", method: "POST", json: ["id": id])
    }

    func sharesGiven() async throws -> [CloudShareGiven] {
        parseCloudSharesGiven(try await ok("/api/cloud/shares"))
    }

    func shareTargets() async throws -> [CloudShareTarget] {
        parseCloudShareTargets(try await ok("/api/cloud/share-targets"))
    }

    func shareLink(path: String, access: String) async throws -> String {
        let obj = try await ok("/api/cloud/share-link", method: "POST", json: ["path": path, "access": access])
        let url = jstr(obj, "url")
        guard !url.isEmpty else { throw APIError(status: 0, message: "Сервер не вернул ссылку") }
        return url
    }

    func shareLinks(path: String) async throws -> [CloudShareLink] {
        parseCloudShareLinks(try await ok("/api/cloud/share-links", query: ["path": path]))
    }

    func setShareLink(token: String, open: Bool) async throws {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let tok = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
        _ = try await ok("/api/cloud/share-link/\(tok)/\(open ? "open" : "close")", method: "POST")
    }

    func deleteShareLink(token: String) async throws {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let tok = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
        _ = try await ok("/api/cloud/share-link/\(tok)", method: "DELETE")
    }

    func setQuality(_ mode: String) async throws {
        _ = try await ok("/api/cloud/quality", method: "POST", json: ["mode": mode])
    }
}
