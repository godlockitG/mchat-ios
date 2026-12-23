import Foundation

/// Хранит cookie сессии (portal_session и др.) в Keychain и раздаёт их
/// URLSession-запросам, AVPlayer и загрузчику изображений.
/// Значения cookie не логируются.
final class CookieJar {
    private let keychain: KeychainStore
    private let storageKey = "cookies"
    private let lock = NSLock()
    private var map: [String: String] = [:]

    init(keychain: KeychainStore) {
        self.keychain = keychain
        if let data = keychain.data(for: storageKey),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            map = decoded
        }
    }

    var isEmpty: Bool {
        lock.lock(); defer { lock.unlock() }
        return map.isEmpty
    }

    /// Значение заголовка Cookie: "a=b; c=d". Только для запросов, не для логов.
    var header: String {
        lock.lock(); defer { lock.unlock() }
        return map.keys.sorted().map { "\($0)=\(map[$0] ?? "")" }.joined(separator: "; ")
    }

    func value(for name: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return map[name]
    }

    func set(name: String, value: String) {
        guard !name.isEmpty else { return }
        lock.lock()
        if value.isEmpty { map.removeValue(forKey: name) } else { map[name] = value }
        let snapshot = map
        lock.unlock()
        persist(snapshot)
        syncShared(snapshot)
    }

    func absorb(response: HTTPURLResponse, url: URL) {
        let headers = response.allHeaderFields as? [String: String] ?? [:]
        var parsed: [HTTPCookie] = []
        if !headers.isEmpty {
            parsed += HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
        }
        // URLSession сам складывает Set-Cookie в общий HTTPCookieStorage — берём и оттуда.
        let host = url.host ?? ""
        if let stored = HTTPCookieStorage.shared.cookies {
            parsed += stored.filter { ($0.domain.hasSuffix(host) || host.hasSuffix($0.domain)) && !$0.value.isEmpty }
        }
        guard !parsed.isEmpty else { return }
        let now = Date()
        lock.lock()
        for c in parsed {
            if c.value.isEmpty || (c.expiresDate != nil && c.expiresDate! < now) {
                map.removeValue(forKey: c.name)
            } else {
                map[c.name] = c.value
            }
        }
        let snapshot = map
        lock.unlock()
        persist(snapshot)
        syncShared(snapshot)
    }

    func clear() {
        lock.lock()
        map = [:]
        lock.unlock()
        keychain.remove(storageKey)
        if let host = URL(string: BASE_URL)?.host {
            for c in HTTPCookieStorage.shared.cookies ?? [] where c.domain.contains(host) || host.contains(c.domain) {
                HTTPCookieStorage.shared.deleteCookie(c)
            }
        }
        ImageSupport.setCookieHeader("")
    }

    /// Cookie для AVURLAsset (AVURLAssetHTTPCookiesKey, iOS 16+).
    func avCookies(host: String? = URL(string: BASE_URL)?.host) -> [HTTPCookie] {
        guard let host = host else { return [] }
        lock.lock(); defer { lock.unlock() }
        return map.compactMap { name, value in
            HTTPCookie(properties: [
                .domain: host,
                .path: "/",
                .name: name,
                .value: value,
                .secure: "TRUE"
            ])
        }
    }

    private func persist(_ snapshot: [String: String]) {
        if snapshot.isEmpty {
            keychain.remove(storageKey)
        } else if let data = try? JSONEncoder().encode(snapshot) {
            try? keychain.set(data, for: storageKey)
        }
    }

    private func syncShared(_ snapshot: [String: String]) {
        guard let host = URL(string: BASE_URL)?.host else { return }
        let storage = HTTPCookieStorage.shared
        for c in storage.cookies ?? [] where c.domain.contains(host) || host.contains(c.domain) {
            storage.deleteCookie(c)
        }
        for (name, value) in snapshot {
            if let c = HTTPCookie(properties: [
                .domain: host, .path: "/", .name: name, .value: value, .secure: "TRUE"
            ]) {
                storage.setCookie(c)
            }
        }
        let h = snapshot.keys.sorted().map { "\($0)=\(snapshot[$0] ?? "")" }.joined(separator: "; ")
        ImageSupport.setCookieHeader(h)
    }
}
