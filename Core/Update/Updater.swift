import Foundation

/// Публичный манифест обновлений (тот же, что у Android/веба).
let UPDATE_MANIFEST_URL = "\(BASE_URL)/static/messenger/updates/latest.json"

private let sha256Pattern = "^[0-9a-fA-F]{64}$"

enum UpdateParseError: LocalizedError, Equatable {
    case badVersionCode
    case badVersionName
    case badURL
    case badChecksum
    case badSize

    var errorDescription: String? {
        switch self {
        case .badVersionCode: return "Некорректный versionCode"
        case .badVersionName: return "Некорректное имя версии"
        case .badURL: return "Недопустимый адрес обновления"
        case .badChecksum: return "Некорректная контрольная сумма"
        case .badSize: return "Некорректный размер файла"
        }
    }
}

/// Разбор и валидация манифеста. Вынесено отдельно, чтобы покрыть unit-тестами.
/// В отличие от Android, ссылка может вести на TestFlight/App Store — требуется только HTTPS.
func parseUpdateInfo(json: String) throws -> UpdateInfo {
    guard let data = json.data(using: .utf8),
          let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
        throw UpdateParseError.badVersionCode
    }
    let versionCode = jint(o, "versionCode")
    let versionName = jstr(o, "versionName").trimmingCharacters(in: .whitespacesAndNewlines)
    let url = jstr(o, "url").trimmingCharacters(in: .whitespacesAndNewlines)
    let sha256 = jstr(o, "sha256").trimmingCharacters(in: .whitespacesAndNewlines)
    let size = jint(o, "size")
    let notes = jstr(o, "notes")
    let publishedAt = jstr(o, "publishedAt")

    guard versionCode > 0 else { throw UpdateParseError.badVersionCode }
    guard !versionName.isEmpty, versionName.count <= 40 else { throw UpdateParseError.badVersionName }
    guard let comps = URLComponents(string: url),
          comps.scheme?.lowercased() == "https",
          let host = comps.host, !host.isEmpty,
          !url.contains(".."),
          !url.contains(where: { $0.isWhitespace }) else {
        throw UpdateParseError.badURL
    }
    guard sha256.range(of: sha256Pattern, options: .regularExpression) != nil else {
        throw UpdateParseError.badChecksum
    }
    guard size > 0 else { throw UpdateParseError.badSize }

    return UpdateInfo(
        versionCode: versionCode,
        versionName: versionName,
        url: url,
        sha256: sha256.lowercased(),
        size: size,
        notes: notes,
        publishedAt: publishedAt
    )
}

enum Updater {
    /// Версия из Bundle (CFBundleVersion сравнивается с versionCode манифеста).
    static func currentVersion(bundle: Bundle = .main) -> (code: Int, name: String) {
        let code = Int(bundle.object(forInfoDictionaryKey: "CFBundleVersion" as String) as? String ?? "") ?? 0
        let name = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString" as String) as? String ?? ""
        return (code, name)
    }

    static func isNewer(_ info: UpdateInfo, currentCode: Int) -> Bool {
        info.versionCode > currentCode
    }

    /// Проверка обновления. Отдельная ephemeral-сессия без cookie пользователя.
    static func checkForUpdate(currentCode: Int? = nil, session: URLSession? = nil) async throws -> UpdateInfo? {
        guard let url = URL(string: UPDATE_MANIFEST_URL) else { throw UpdateParseError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let s = session ?? URLSession(configuration: .ephemeral)
        let (data, response) = try await s.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw UpdateParseError.badURL }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(domain: "Updater", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: "Сервер обновлений вернул ошибку \(http.statusCode)"])
        }
        let body = String(data: data, encoding: .utf8) ?? ""
        let info = try parseUpdateInfo(json: body)
        let code = currentCode ?? currentVersion().code
        return isNewer(info, currentCode: code) ? info : nil
    }
}
