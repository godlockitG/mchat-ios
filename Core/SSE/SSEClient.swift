import Foundation

/// Обёртка над URLSession.bytes для чтения SSE-потока сервера.
final class SSEClient {
    private let api: APIClient

    init(api: APIClient) {
        self.api = api
    }

    /// Подключается к SSE и вызывает onEvent для каждого `data:`-блока.
    /// Возвращает управление при штатном закрытии потока сервером (~55 с) или ошибке.
    func stream(path: String, query: [String: String], onEvent: @escaping (String) async -> Void) async throws {
        let req = try api.makeSSERequest(path: path, query: query)
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await api.sseSession.bytes(for: req)
        } catch {
            if error is CancellationError { throw APIError(status: 0, message: "Запрос отменён") }
            throw friendlyNetworkError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, message: "Нет ответа сервера")
        }
        if http.statusCode == 401 {
            throw APIError(status: 401, message: "Сессия истекла")
        }
        guard (200...299).contains(http.statusCode) else {
            throw APIError(status: http.statusCode, message: "Ошибка потока (\(http.statusCode))")
        }
        let contentType = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        guard contentType.hasPrefix("text/event-stream") else {
            throw APIError(status: 0, message: "Неожиданный Content-Type: \(contentType)")
        }
        if let url = req.url { api.jar.absorb(response: http, url: url) }
        var parser = SSEParser()
        for try await line in bytes.lines {
            if Task.isCancelled { break }
            if let payload = parser.feed(line: line) {
                await onEvent(payload)
            }
        }
    }
}
