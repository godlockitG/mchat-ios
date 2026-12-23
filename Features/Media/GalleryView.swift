import SwiftUI

/// Галерея чата: «Медиа и файлы» (GET /chats/<id>/gallery).
struct GalleryView: View {
    let chatId: Int
    let onOpen: (Attachment) -> Void
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var items: [Attachment] = []
    @State private var loading = true
    @State private var error: String?
    @State private var filter = 0
    private let filters = ["Все", "Фото", "Видео", "Файлы"]

    private var filtered: [Attachment] {
        items.filter { a in
            switch filter {
            case 1: return a.isImage
            case 2: return a.isVideo
            case 3: return !a.isImage && !a.isVideo
            default: return true
            }
        }
    }

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Медиа и файлы чата")
                    .font(appFont(app.appearance.font, size: 17, weight: .bold))
                    .foregroundColor(p.fg)
                    .lineLimit(1)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 38, action: onDismiss)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<filters.count, id: \.self) { i in
                        SelectableChip(title: filters[i], selected: filter == i) { filter = i }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            Group {
                if loading {
                    VStack(spacing: 8) {
                        ProgressView().tint(p.accent)
                        Text("Загрузка…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = error {
                    StateMessageView(icon: "⚠️", title: error, buttonTitle: "Повторить") { load() }
                } else if filtered.isEmpty {
                    StateMessageView(icon: "🗂", title: items.isEmpty ? "Пока нет файлов" : "В этой категории пусто")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                            ForEach(filtered) { a in
                                cell(a, p)
                            }
                        }
                        .padding(10)
                    }
                }
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .onAppear { if items.isEmpty { load() } }
    }

    @ViewBuilder
    private func cell(_ a: Attachment, _ p: Palette) -> some View {
        Button {
            onOpen(a)
        } label: {
            ZStack {
                if a.isImage, let url = app.api.fileUrl(a.url) {
                    AnimatedWebImage(url: url, playOnce: false, contentMode: .fill)
                        .frame(maxWidth: .infinity)
                        .frame(height: 108)
                        .clipped()
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(p.panel2)
                        .frame(height: 108)
                    VStack(spacing: 5) {
                        Image(systemName: a.isVideo ? "play.circle.fill" : (a.isAudio ? "waveform.circle.fill" : "doc.fill"))
                            .font(.system(size: 30))
                            .foregroundColor(p.accent)
                        Text(a.name)
                            .font(appFont(app.appearance.font, size: 10))
                            .foregroundColor(p.fg)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 4)
                        Text(fmtSize(a.size))
                            .font(.system(size: 9))
                            .foregroundColor(p.muted)
                    }
                }
            }
            .frame(height: 108)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(p.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(a.name))
    }

    private func load() {
        loading = true
        error = nil
        Task {
            do {
                items = try await app.api.gallery(chatId: chatId)
            } catch let e as APIError {
                if e.status != 401 { error = e.message }
            } catch {
                self.error = userMessage(error)
            }
            loading = false
        }
    }
}

/// Поиск по сообщениям (GET /search?q=), результаты фильтруются по текущему чату.
struct ChatSearchView: View {
    let chatId: Int
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var query = ""
    @State private var results: [SearchHit] = []
    @State private var searched = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Поиск в чате")
                    .font(appFont(app.appearance.font, size: 17, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 38, action: onDismiss)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)

            HStack(spacing: 8) {
                SearchField(placeholder: "Текст сообщения", text: $query, onSubmit: { run() })
                GhostButton(title: "Найти", enabled: !busy && query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2) {
                    run()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            if busy {
                ProgressView().tint(p.accent).padding(.vertical, 8)
            }
            if let error = error {
                Text(error).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger).padding(.horizontal, 14)
            }

            if searched && !busy && error == nil && results.isEmpty {
                StateMessageView(icon: "🔎", title: "Ничего не найдено")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(results) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.displayName)
                                    .font(appFont(app.appearance.font, size: 12, weight: .semibold))
                                    .foregroundColor(p.accent)
                                Text(r.text)
                                    .font(appFont(app.appearance.font, size: 13))
                                    .foregroundColor(p.fg)
                                    .lineLimit(3)
                                Text(fmtTime(r.createdAt))
                                    .font(appFont(app.appearance.font, size: 11))
                                    .foregroundColor(p.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            Rectangle().fill(p.line).frame(height: 0.5).padding(.leading, 14)
                        }
                    }
                }
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
    }

    private func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2, !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                let all = try await app.api.search(query: q)
                results = all.filter { $0.chatId == chatId }
            } catch let e as APIError {
                if e.status != 401 { error = e.message }
                results = []
            } catch {
                self.error = userMessage(error)
                results = []
            }
            searched = true
            busy = false
        }
    }
}
