import SwiftUI

/// Меню сообщения (долгое нажатие / свайп вправо): реакции, ответ, изменить, переслать, удалить.
struct MessageMenuSheet: View {
    let message: Message
    let onReact: (String) -> Void
    let onReply: () -> Void
    let onEdit: () -> Void
    let onForward: () -> Void
    let onDelete: () -> Void
    let onClose: () -> Void
    @EnvironmentObject private var app: AppState

    private let emojis = ["👍", "❤️", "😂", "😮", "😢", "👌", "🔥"]

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Сообщение")
                    .font(appFont(app.appearance.font, size: 17, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 34, action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 6)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(emojis, id: \.self) { e in
                        Button {
                            onReact(e)
                        } label: {
                            Text(e)
                                .font(.system(size: 26))
                                .frame(width: 46, height: 46)
                                .background(Circle().fill(p.panel2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Реакция \(e)"))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
            }
            Rectangle().fill(p.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    actionRow("Ответить", systemImage: "arrowshape.turn.up.left", p: p, action: onReply)
                    if message.mine && !message.text.isEmpty {
                        actionRow("Изменить", systemImage: "pencil", p: p, action: onEdit)
                    }
                    actionRow("Переслать", systemImage: "arrowshape.turn.up.right", p: p, action: onForward)
                    if message.mine {
                        actionRow("Удалить", systemImage: "trash", p: p, danger: true, action: onDelete)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
    }

    private func actionRow(_ title: String, systemImage: String, p: Palette,
                           danger: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage).frame(width: 22)
                Text(title).font(appFont(app.appearance.font, size: 15, weight: .medium))
                Spacer()
            }
            .foregroundColor(danger ? p.danger : p.fg)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Выбор чата для пересылки сообщения.
struct ForwardPickerSheet: View {
    let chatId: Int
    let message: Message
    let onSent: (String) -> Void
    let onClose: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var chats: [Chat] = []
    @State private var loading = true
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Переслать в чат")
                    .font(appFont(app.appearance.font, size: 17, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 34, action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)
            if loading {
                ProgressView().tint(p.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = error, chats.isEmpty {
                StateMessageView(icon: "⚠️", title: error, buttonTitle: "Повторить") { load() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(chats) { c in
                            Button {
                                forward(to: c)
                            } label: {
                                HStack(spacing: 10) {
                                    AvatarView(uid: c.peerId(myId: app.me?.id ?? 0) ?? 0, name: c.title, size: 38)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.title.isEmpty ? "Чат" : c.title)
                                            .font(appFont(app.appearance.font, size: 15, weight: .medium))
                                            .foregroundColor(p.fg)
                                            .lineLimit(1)
                                        if c.id == chatId {
                                            Text("Текущий чат").font(appFont(app.appearance.font, size: 11)).foregroundColor(p.muted)
                                        }
                                    }
                                    Spacer()
                                    if busy {
                                        ProgressView().scaleEffect(0.7)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            Rectangle().fill(p.line).frame(height: 0.5).padding(.leading, 62)
                        }
                    }
                }
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .task { load() }
    }

    private func load() {
        loading = true
        error = nil
        Task {
            do {
                chats = try await app.api.chats()
            } catch {
                self.error = userMessage(error)
            }
            loading = false
        }
    }

    private func forward(to chat: Chat) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await app.api.forward(id: message.id, chatIds: [chat.id])
                busy = false
                onSent(chat.title)
            } catch {
                self.error = userMessage(error)
                busy = false
            }
        }
    }
}
