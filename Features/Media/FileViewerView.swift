import SwiftUI
import UIKit
import PDFKit

/// Системный лист «Поделиться» (сохранить в «Файлы», открыть в другом приложении).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// Внутренний просмотр/скачивание не-медиа файлов: PDF, текст, картинки и прочие документы.
struct FileViewerView: View {
    let attachment: Attachment
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var localURL: URL?
    @State private var pdfDocument: PDFDocument?
    @State private var textContent: String?
    @State private var imageData: UIImage?
    @State private var loading = true
    @State private var error: String?
    @State private var showShare = false

    private var ext: String { (attachment.name as NSString).pathExtension.lowercased() }
    private var isPDF: Bool { attachment.mime == "application/pdf" || ext == "pdf" }
    private var isText: Bool {
        attachment.mime.hasPrefix("text/")
            || ["txt", "json", "csv", "md", "log", "xml", "ics", "html", "css", "js", "swift", "kt", "py"].contains(ext)
    }
    private var isImage: Bool { attachment.mime.hasPrefix("image/") }

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 38, action: onDismiss)
                VStack(alignment: .leading, spacing: 1) {
                    Text(attachment.name)
                        .font(appFont(app.appearance.font, size: 15, weight: .semibold))
                        .foregroundColor(p.fg)
                        .lineLimit(1)
                    Text("\(fmtSize(attachment.size)) · \(attachment.mime)")
                        .font(appFont(app.appearance.font, size: 11))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
                Spacer()
                if localURL != nil {
                    RoundIconButton(systemName: "square.and.arrow.up", label: "Сохранить или открыть в…",
                                    size: 38, tint: p.accent) { showShare = true }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Rectangle().fill(p.line).frame(height: 1)

            Group {
                if loading {
                    VStack(spacing: 10) {
                        ProgressView().tint(p.accent)
                        Text("Скачивание…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = error {
                    StateMessageView(icon: "⚠️", title: error, buttonTitle: "Повторить") { load() }
                } else if let doc = pdfDocument {
                    PDFKitView(document: doc)
                } else if let text = textContent {
                    ScrollView {
                        Text(text)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(p.fg)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                    }
                } else if let img = imageData {
                    ZoomableScrollView(image: img).background(Color.black)
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "doc.fill")
                            .font(.system(size: 58))
                            .foregroundColor(p.accent)
                        Text("Файл скачан во временную папку")
                            .font(appFont(app.appearance.font, size: 14, weight: .medium))
                            .foregroundColor(p.fg)
                        Text("Для просмотра может понадобиться другое приложение. Нажмите «Поделиться», чтобы сохранить файл в «Файлы» или открыть его.")
                            .font(appFont(app.appearance.font, size: 12))
                            .foregroundColor(p.muted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        GhostButton(title: "Поделиться / Сохранить в Файлы", systemImage: "square.and.arrow.up") {
                            showShare = true
                        }
                        .padding(.horizontal, 24)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .toast($app.toast)
        .onAppear { if localURL == nil { load() } }
        .sheet(isPresented: $showShare) {
            if let url = localURL {
                ShareSheet(items: [url]).ignoresSafeArea()
            }
        }
    }

    private func load() {
        loading = true
        error = nil
        let safe = safeFileName(attachment.name)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("mchat-downloads", isDirectory: true)
        let dest = dir.appendingPathComponent("\(attachment.id)_\(safe)")
        Task {
            do {
                if !FileManager.default.fileExists(atPath: dest.path) || (try? Data(contentsOf: dest).isEmpty) == true {
                    try await app.api.downloadAttachment(id: attachment.id, to: dest)
                }
                localURL = dest
                let data = (try? Data(contentsOf: dest)) ?? Data()
                if isPDF {
                    pdfDocument = PDFDocument(data: data)
                    if pdfDocument == nil { error = "Не удалось открыть PDF" }
                } else if isImage {
                    imageData = UIImage(data: data)
                    if imageData == nil { error = "Не удалось открыть изображение" }
                } else if isText {
                    textContent = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251) ?? String(decoding: data.prefix(200_000), as: UTF8.self)
                }
            } catch {
                self.error = userMessage(error)
            }
            loading = false
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        view.document = document
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
        }
    }
}
