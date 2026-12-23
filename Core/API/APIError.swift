import Foundation

/// Ошибка API. status == 0 — сетевая ошибка/нет ответа сервера.
struct APIError: LocalizedError, Equatable {
    let status: Int
    let message: String
    let attemptsLeft: Int
    let need2fa: Bool

    init(status: Int, message: String, attemptsLeft: Int = 0, need2fa: Bool = false) {
        self.status = status
        self.message = message
        self.attemptsLeft = attemptsLeft
        self.need2fa = need2fa
    }

    var errorDescription: String? { message }
    var isUnauthorized: Bool { status == 401 }
    var isRateLimited: Bool { status == 429 }
    var isNetwork: Bool { status == 0 }
}

/// Понятный пользователю текст ошибки (без технических подробностей и секретов).
func userMessage(_ error: Error) -> String {
    if let api = error as? APIError {
        var msg = api.message
        if api.status == 429 {
            if api.attemptsLeft > 0 && !msg.contains("попыток") {
                msg += " Осталось попыток: \(api.attemptsLeft)."
            } else if !msg.contains("Подождите") && !msg.contains("подождите") && !msg.contains("Попробуйте") {
                msg += " Подождите немного и попробуйте снова."
            }
        }
        return msg
    }
    if let urlError = error as? URLError {
        switch urlError.code {
        case .notConnectedToInternet, .dataNotAllowed:
            return "Нет подключения к интернету"
        case .timedOut:
            return "Сервер не отвечает. Попробуйте ещё раз"
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .secureConnectionFailed:
            return "Не удалось подключиться к серверу"
        case .cancelled:
            return "Запрос отменён"
        case .networkConnectionLost:
            return "Соединение прервано. Попробуйте ещё раз"
        default:
            return urlError.localizedDescription
        }
    }
    return (error as NSError).localizedDescription
}

func friendlyNetworkError(_ error: Error) -> APIError {
    if let api = error as? APIError { return api }
    return APIError(status: 0, message: userMessage(error))
}
