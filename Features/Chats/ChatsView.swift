import SwiftUI

enum ChatFilter: String, CaseIterable, Identifiable {
    case all, unread, direct, group

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "Все"
        case .unread: return "Непрочитанные"
        case .direct: return "Личные"
        case .group: return "Группы"
        }
    }
}

struct ChatsView: View {
    @EnvironmentObject private var app: AppState
    @State private var chats: [Chat] = []
    @State private var loading = true
    @State private var error: String?
    @State private var query = ""
    @State private var filter: ChatFilter = .all
    @State private var showNewChat = false

    private var filtered: [Chat] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return chats.filter { c in
            switch filter {
            case .all: break
            case .unread: if c.unread <= 0 { return false }
            case .direct: if c.isGroup { return false }
            case .group: if !c.isGroup { return false }
            }
            if q.isEmpty { return true }
            return c.title.lowercased().contains(q)
                || c.lastText.lowercased().contains(q)
                || c.lastUser.lowercased().contains(q)
        }
    }

    var body: some View {
        let p = app.palette
        ZStack {
            p.panel.ignoresSafeArea()
            VStack(spacing: 0) {
                header(p)
                SearchField(placeholder: "Поиск по чатам", text: $query)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ChatFilter.allCases) { f in
                            SelectableChip(title: f.label, selected: filter == f) { filter = f }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                }
                if let error = error, !chats.isEmpty {
                    Text(error)
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.danger)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 4)
                }
                content(p)
            }
        }
        .toast($app.toast)
        .task {
            await refresh(showError: true)
            loading = false
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                if Task.isCancelled { break }
                await refresh(showError: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .mchatShouldRefreshChats)) { _ in
            Task { await refresh(showError: false) }
        }
        .sheet(isPresented: $showNewChat) {
            NewChatSheet(onCreated: { id, title in
                showNewChat = false
                app.openChat(id: id, title: title)
            }, onDismiss: {
                showNewChat = false
            })
            .environmentObject(app)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private func header(_ p: Palette) -> some View {
        HStack(spacing: 10) {
            if let me = app.me {
                AvatarView(uid: me.id, name: me.displayName, size: 42, onTap: { app.openSettings() })
                VStack(alignment: .leading, spacing: 1) {
                    Text("Мы Chat")
                        .font(appFont(app.appearance.font, size: 19, weight: .bold))
                        .foregroundColor(p.fg)
                    Text(me.displayName)
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                        .lineLimit(1)
                }
            }
            Spacer()
            RoundIconButton(systemName: "cloud.fill", label: "Облако", size: 40, tint: p.accent2) {
                app.openCloud()
            }
            RoundIconButton(systemName: "plus", label: "Новый чат", size: 40, tint: p.accent) {
                showNewChat = true
            }
            RoundIconButton(systemName: "gearshape.fill", label: "Настройки", size: 40, tint: p.muted) {
                app.openSettings()
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        if loading && chats.isEmpty {
            ProgressView().tint(p.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = error, chats.isEmpty {
            StateMessageView(icon: "⚠️", title: error, buttonTitle: "Повторить") {
                loading = true
                Task {
                    await refresh(showError: true)
                    loading = false
                }
            }
        } else if filtered.isEmpty {
            StateMessageView(
                icon: "💬",
                title: chats.isEmpty ? "Чатов пока нет" : "Ничего не найдено",
                subtitle: chats.isEmpty ? "Нажмите +, чтобы начать." : "Измените запрос или фильтр."
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { chat in
                        ChatRowView(chat: chat, myId: app.me?.id ?? 0, onTap: {
                            app.openChatFromList(chat)
                        })
                        Rectangle()
                            .fill(p.line)
                            .frame(height: 0.5)
                            .padding(.leading, 68)
                    }
                }
                .padding(.bottom, 16)
            }
            .refreshable { await refresh(showError: false) }
        }
    }

    @MainActor
    private func refresh(showError: Bool) async {
        do {
            let list = try await app.api.chats()
            chats = list
            error = nil
            await app.refreshAvatars()
        } catch let e as APIError {
            if e.status == 401 { return }
            if showError { error = e.message }
        } catch {
            if showError { self.error = userMessage(error) }
        }
    }
}

struct ChatRowView: View {
    let chat: Chat
    let myId: Int
    let onTap: () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        let peer = chat.peerId(myId: myId)
        Button(action: onTap) {
            HStack(spacing: 10) {
                AvatarView(uid: peer ?? 0, name: chat.title, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(chat.title.isEmpty ? "Чат" : chat.title)
                            .font(appFont(app.appearance.font, size: 15, weight: chat.unread > 0 ? .bold : .semibold))
                            .foregroundColor(p.fg)
                            .lineLimit(1)
                        if chat.channel {
                            Image(systemName: "megaphone.fill")
                                .font(.system(size: 11))
                                .foregroundColor(p.accent)
                                .accessibilityLabel(Text("Канал"))
                        }
                        if chat.pinnedId > 0 {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10))
                                .foregroundColor(p.muted)
                        }
                        Spacer(minLength: 4)
                        Text(fmtTime(chat.lastAt))
                            .font(appFont(app.appearance.font, size: 11))
                            .foregroundColor(p.muted)
                    }
                    HStack(spacing: 5) {
                        if chat.lastAt.isEmpty {
                            Text("Нет сообщений")
                                .font(appFont(app.appearance.font, size: 12))
                                .foregroundColor(p.muted)
                                .lineLimit(1)
                        } else {
                            Text(summary)
                                .font(appFont(app.appearance.font, size: 13, weight: chat.unread > 0 ? .medium : .regular))
                                .foregroundColor(chat.unread > 0 ? p.fg : p.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if chat.isMutedNow {
                            Image(systemName: "bell.slash.fill")
                                .font(.system(size: 11))
                                .foregroundColor(p.muted)
                                .accessibilityLabel(Text("Без звука"))
                        }
                        if chat.unread > 0 {
                            Text(chat.unread > 99 ? "99+" : "\(chat.unread)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(p.onAccent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule().fill(
                                        LinearGradient(colors: [p.accent, p.accent2],
                                                       startPoint: .leading, endPoint: .trailing)
                                    )
                                )
                                .accessibilityLabel(Text("Непрочитанных: \(chat.unread)"))
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .background(chat.unread > 0 ? p.accent.opacity(p.isAero ? 0.12 : 0.06) : Color.clear)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let base: String
        if chat.lastText.isEmpty {
            base = chat.lastAt.isEmpty ? "Нет сообщений" : "Вложение"
        } else {
            base = chat.lastText
        }
        if chat.isGroup && !chat.lastUser.isEmpty {
            return "\(chat.lastUser): \(base)"
        }
        return base
    }
}
