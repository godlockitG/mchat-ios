import Foundation

/// Сборщик тела multipart/form-data (совместим с Flask request.files/form).
struct MultipartForm {
    let boundary: String
    private var body = Data()

    init(boundary: String = "MChatBoundary-\(UUID().uuidString)") {
        self.boundary = boundary
    }

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    mutating func addField(name: String, value: String) {
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(Self.sanitize(name))\"\r\n\r\n")
        body.append(Data(value.utf8))
        append("\r\n")
    }

    mutating func addFile(name: String, filename: String, mime: String, data: Data) {
        let safeName = Self.sanitize(filename)
        let safeMime = mime.isEmpty ? "application/octet-stream" : mime
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"\(Self.sanitize(name))\"; filename=\"\(safeName)\"\r\n")
        append("Content-Type: \(safeMime)\r\n\r\n")
        body.append(data)
        append("\r\n")
    }

    func finalized() -> Data {
        var out = body
        out.append(Data("--\(boundary)--\r\n".utf8))
        return out
    }

    private mutating func append(_ string: String) {
        body.append(Data(string.utf8))
    }

    static func sanitize(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "\"\\\r\n")
        return s.components(separatedBy: bad).joined(separator: "_")
    }
}
