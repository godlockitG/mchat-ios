import SwiftUI
import UIKit

struct SharePackInfo: Identifiable {
    let id = UUID()
    let token: String
    let link: String
    let title: String
}

/// Лист «Поделиться набором»: ссылка, копирование, отправка в чат.
struct SharePackSheet: View {
    let info: SharePackInfo
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var chats: [Chat] = []
    @State private var busy = false
    @State private var status: String?

    private var fullLink: String { fullStickerShareLink(info.link) }

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Поделиться набором")
                    .font(appFont(app.appearance.font, size: 17, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 36, action: onDismiss)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Набор «\(info.title)»").font(appFont(app.appearance.font, size: 14, weight: .semibold)).foregroundColor(p.fg)
                    Text("Ссылка на набор:").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
                    HStack(alignment: .top, spacing: 8) {
                        Text(fullLink)
                            .font(.system(size: 12))
                            .foregroundColor(p.fg)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        GhostButton(title: "Копировать") {
                            UIPasteboard.general.string = fullLink
                            status = "Ссылка скопирована"
                        }
                    }
                    if let status = status {
                        Text(status).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.ok)
                    }
                    Text("Отправить в чат:").font(appFont(app.appearance.font, size: 12, weight: .semibold)).foregroundColor(p.muted)
                    if chats.isEmpty {
                        Text("Загрузка чатов…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(chats) { c in
                                Button {
                                    send(c)
                                } label: {
                                    HStack(spacing: 10) {
                                        AvatarView(uid: c.peerId(myId: app.me?.id ?? 0) ?? 0, name: c.title, size: 34)
                                        Text(c.title.isEmpty ? "Чат" : c.title)
                                            .font(appFont(app.appearance.font, size: 14))
                                            .foregroundColor(p.fg)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "paperplane").foregroundColor(p.accent)
                                    }
                                    .padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(busy)
                                Rectangle().fill(p.line).frame(height: 0.5)
                            }
                        }
                    }
                }
                .padding(14)
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .task {
            chats = (try? await app.api.chats()) ?? []
        }
    }

    private func send(_ chat: Chat) {
        guard !busy else { return }
        busy = true
        status = nil
        Task {
            do {
                _ = try await app.api.sendMessage(chatId: chat.id, text: fullLink, replyTo: nil, files: [])
                status = "Отправлено в «\(chat.title)»"
            } catch {
                status = userMessage(error)
            }
            busy = false
        }
    }
}

/// Карточка набора стикеров в сообщении (ссылка /messenger/?stickers=<token>): «Добавить себе».
struct StickerShareCard: View {
    let token: String
    let onToast: (String) -> Void
    @EnvironmentObject private var app: AppState

    @State private var info: StickerShareInfo?
    @State private var loading = true
    @State private var failed = false
    @State private var added = false

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 5) {
            Text("📦 Набор стикеров")
                .font(appFont(app.appearance.font, size: 11, weight: .bold))
                .foregroundColor(p.accent)
            if loading {
                Text("Загрузка…").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
            } else if failed || info == nil {
                Text("Набор недоступен").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
            } else if let info = info {
                Text(info.title)
                    .font(appFont(app.appearance.font, size: 14, weight: .bold))
                    .foregroundColor(p.fg)
                Text("Стикеров: \(info.count)")
                    .font(appFont(app.appearance.font, size: 11))
                    .foregroundColor(p.muted)
                HStack(spacing: 4) {
                    ForEach(info.stickers.prefix(4)) { st in
                        if let url = app.api.fileUrl(st.url) {
                            AnimatedWebImage(url: url, playOnce: app.stickerPlayOnce, contentMode: .fit)
                                .frame(width: 44, height: 44)
                                .clipped()
                        }
                    }
                }
                GhostButton(title: added ? "Добавлено" : "Добавить себе", enabled: !added) {
                    guard !added else { return }
                    Task {
                        do {
                            let already = try await app.api.addStickerShare(token: token)
                            added = true
                            onToast(already ? "Набор уже был добавлен" : "Набор добавлен")
                        } catch {
                            onToast(userMessage(error))
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.panel2))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.line, lineWidth: 1))
        .task(id: token) {
            loading = true
            failed = false
            let res = try? await app.api.stickerShareInfo(token: token)
            info = res
            failed = res == nil
            loading = false
        }
    }
}
