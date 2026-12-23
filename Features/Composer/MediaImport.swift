import Foundation
import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import CoreTransferable

/// Видео из PhotosPicker: копируется во временный файл.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let dir = MediaImport.tempDir("mchat-picked")
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension.lowercased()
            let dest = dir.appendingPathComponent("pick-\(nowMillis()).\(ext)")
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedMovie(url: dest)
        }
    }
}

enum MediaImport {
    static func tempDir(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Импорт выбранных фото/видео из PhotosPicker. Возвращает файлы и число неудач.
    static func fromPhotos(_ items: [PhotosPickerItem]) async -> (files: [PickedFile], failed: Int) {
        var out: [PickedFile] = []
        var failed = 0
        for item in items {
            let types = item.supportedContentTypes
            let isVideo = types.contains(where: { $0.conforms(to: .movie) || $0.conforms(to: .video) })
            if isVideo {
                if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                    let ext = movie.url.pathExtension.lowercased()
                    let mime: String
                    switch ext {
                    case "mp4", "m4v": mime = "video/mp4"
                    case "mov": mime = "video/quicktime"
                    case "webm": mime = "video/webm"
                    default: mime = "video/\(ext.isEmpty ? "mp4" : ext)"
                    }
                    out.append(PickedFile(name: movie.url.lastPathComponent, mime: mime, url: movie.url))
                } else {
                    failed += 1
                }
            } else {
                if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                    let mime = detectImageMime(data) ?? "image/jpeg"
                    let ext = fileExtension(forMime: mime)
                    let name = "photo-\(nowMillis())-\(out.count).\(ext)"
                    let url = tempDir("mchat-picked").appendingPathComponent(name)
                    if (try? data.write(to: url, options: .atomic)) != nil {
                        out.append(PickedFile(name: name, mime: mime, url: url))
                    } else {
                        failed += 1
                    }
                } else {
                    failed += 1
                }
            }
        }
        return (out, failed)
    }

    /// Импорт документов из файлового приложения (security-scoped URL копируются во временную папку).
    static func fromFileURLs(_ urls: [URL]) -> [PickedFile] {
        var out: [PickedFile] = []
        let dir = tempDir("mchat-files")
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let original = safeFileName(url.lastPathComponent)
            let ext = (original as NSString).pathExtension.lowercased()
            let mime = UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
            let dest = dir.appendingPathComponent("\(nowMillis())-\(original)")
            do {
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.copyItem(at: url, to: dest)
                out.append(PickedFile(name: original, mime: mime, url: dest))
            } catch {
                continue
            }
        }
        return out
    }
}

/// Миниатюра выбранного локального изображения для превью перед отправкой.
struct LocalImageThumb: View {
    let file: PickedFile

    var body: some View {
        if let img = UIImage(contentsOfFile: file.url.path) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: "photo")
                .font(.system(size: 26))
                .foregroundColor(.secondary)
        }
    }
}
