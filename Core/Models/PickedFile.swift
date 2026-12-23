import Foundation

/// Файл, выбранный пользователем (фото/видео/документ/запись).
/// Данные лежат во временном файле, в памяти не держим.
struct PickedFile: Identifiable, Equatable {
    let id: UUID
    let name: String
    let mime: String
    let url: URL

    init(name: String, mime: String, url: URL, id: UUID = UUID()) {
        self.id = id
        self.name = name
        self.mime = mime.isEmpty ? "application/octet-stream" : mime
        self.url = url
    }

    var size: Int {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.intValue ?? 0
    }

    var isImage: Bool { mime.hasPrefix("image/") }
    var isVideo: Bool { mime.hasPrefix("video/") }
    var isAudio: Bool { mime.hasPrefix("audio/") }

    static func == (lhs: PickedFile, rhs: PickedFile) -> Bool { lhs.id == rhs.id }
}
