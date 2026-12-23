import Foundation

/// Накапливает строки SSE и возвращает payload по пустой строке.
/// (Аналог Sse.kt/SseAccumulator из Android.)
struct SSEParser {
    private var dataLines: [String] = []

    mutating func feed(line: String) -> String? {
        if line.isEmpty {
            guard !dataLines.isEmpty else { return nil }
            let out = dataLines.joined(separator: "\n")
            dataLines.removeAll()
            return out
        }
        if line.hasPrefix(":") { return nil }
        if line.hasPrefix("data:") {
            var value = String(line.dropFirst(5))
            while value.hasPrefix(" ") || value.hasPrefix("\t") { value.removeFirst() }
            dataLines.append(value)
        }
        return nil
    }

    mutating func reset() {
        dataLines.removeAll()
    }
}
