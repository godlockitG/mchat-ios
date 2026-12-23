import SwiftUI
import UIKit

/// Экран чата: история с подгрузкой, опрос /updates каждые ~1.5 с, пузыри, ответы,
/// пересылка, реакции, опросы, вложения, стикеры, запись голосовых/кружков,
/// меню чата (⋮), свайп от левого края — назад.
struct ChatView: View {
    let chatId: Int
    let initialTitle: String
    @EnvironmentObject private var app: AppState

    @State private var messages: [Message] = []
    @State private var pending: [PendingOutgoing] = []
    @State private var title = ""
    @State private var isGroup = false
    @State private var canManage = false
    @State private var members: [Member] = []
    @State private var readUpto = 0
    @State private var typing: [String] = []
    @State private var hasMore = false
    @State private var delCursor = 0
    @State private var lastReadSent = 0
    @State private var loadedOnce = false
    @State private var error: String?
    @State private var loadingMore = false
    @State private var muted = false
    @State private var scrollTrigger = 0

    @State private var replyTo: Message?
    @State private var showPoll = false
    @State private var showGallery = false
    @State private var showSearch = false
    @State private var showStickers = false
    @State private var toast: String?

    @State private var menuMessage: Message?
    @State private var editMessage: Message?
    @State private var editText = ""
    @State private var forwardMessage: Message?
    @State private var showLeaveConfirm = false

    @State private var viewerImage: Attachment?
    @State private var viewerVideo: Attachment?
    @State private var viewerFile: Attachment?
    @State private var pendingOpen: Attachment?

    private var displayTitle: String {
        if !title.isEmpty { return title }
        return initialTitle.isEmpty ? "Чат" : initialTitle
    }

    var body: some View {
        let p = app.palette
        ZStack {
            ChatBackgroundView()
            VStack(spacing: 0) {
                header(p)
                Rectangle().fill(p.line).frame(height: 1)
                messagesArea(p)
                if showStickers {
                    StickerPanelView(chatId: chatId,
                                     onClose: { showStickers = false },
                                     onMessageSent: { m in appendIncoming(m) },
                                     onToast: { toast = $0 })
                }
                ComposerView(
                    chatId: chatId,
                    replyTo: $replyTo,
                    onSend: { text, replyId, files in
                        try await send(text: text, replyToId: replyId, files: files)
                    },
                    onOpenPoll: { showPoll = true },
                    onToggleStickers: { toggleStickers() },
                    toast: $toast
                )
            }
        }
        .toast($toast)
        .edgeSwipeBack { closeChat() }
        .onAppear {
            app.setActiveChat(chatId)
            loadInitial()
        }
        .onDisappear {
            app.clearActiveChat(chatId)
        }
        .task(id: chatId) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if Task.isCancelled { break }
                if loadedOnce { await pollUpdates() }
            }
        }
        .sheet(isPresented: $showPoll) {
            PollDialog(chatId: chatId, onDismiss: { showPoll = false }, onCreated: { m in
                showPoll = false
                appendIncoming(m)
            })
            .environmentObject(app)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showGallery, onDismiss: {
            if let a = pendingOpen {
                pendingOpen = nil
                openAttachment(a)
            }
        }) {
            GalleryView(chatId: chatId, onOpen: { a in
                pendingOpen = a
                showGallery = false
            }, onDismiss: { showGallery = false })
            .environmentObject(app)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSearch) {
            ChatSearchView(chatId: chatId, onDismiss: { showSearch = false })
                .environmentObject(app)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $menuMessage) { m in
            MessageMenuSheet(
                message: m,
                onReact: { e in menuMessage = nil; react(m, e) },
                onReply: { menuMessage = nil; replyTo = m },
                onEdit: { menuMessage = nil; editText = m.text; editMessage = m },
                onForward: { menuMessage = nil; forwardMessage = m },
                onDelete: { menuMessage = nil; deleteMessage(m) },
                onClose: { menuMessage = nil }
            )
            .environmentObject(app)
            .presentationDetents([.height(440)])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $forwardMessage) { m in
            ForwardPickerSheet(chatId: chatId, message: m, onSent: { chatTitle in
                forwardMessage = nil
                toast = "Переслано в «\(chatTitle)»"
            }, onClose: { forwardMessage = nil })
            .environmentObject(app)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $viewerFile) { a in
            FileViewerView(attachment: a, onDismiss: { viewerFile = nil })
                .environmentObject(app)
        }
        .fullScreenCover(item: $viewerImage) { a in
            if let url = app.api.fileUrl(a.url) {
                ZoomableImageView(attachment: a, url: url, onDismiss: { viewerImage = nil })
                    .environmentObject(app)
            }
        }
        .fullScreenCover(item: $viewerVideo) { a in
            if let url = app.api.fileUrl(a.url) {
                VideoPlayerView(attachment: a, url: url, onDismiss: { viewerVideo = nil })
                    .environmentObject(app)
            }
        }
        .alert("Изменить сообщение", isPresented: Binding(
            get: { editMessage != nil },
            set: { if !$0 { editMessage = nil } }
        )) {
            TextField("Текст сообщения", text: $editText)
            Button("Сохранить") { saveEdit() }
            Button("Отмена", role: .cancel) { editMessage = nil }
        }
        .confirmationDialog(isGroup ? "Покинуть группу?" : "Покинуть чат?",
                            isPresented: $showLeaveConfirm, titleVisibility: .visible) {
            Button("Покинуть", role: .destructive) { leaveChat() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Вы больше не будете получать сообщения этого чата.")
        }
    }

    // MARK: - Шапка

    private func header(_ p: Palette) -> some View {
        let peer = isGroup ? nil : members.first(where: { $0.id != app.me?.id })
        return HStack(spacing: 8) {
            RoundIconButton(systemName: "chevron.left", label: "Назад", size: 40, tint: p.fg) {
                closeChat()
            }
            AvatarView(uid: peer?.id ?? 0, name: displayTitle, size: 38, onTap: {
                if let pid = peer?.id { app.openProfile(pid) }
            })
            VStack(alignment: .leading, spacing: 1) {
                Text(displayTitle)
                    .font(appFont(app.appearance.font, size: 16, weight: .bold))
                    .foregroundColor(p.fg)
                    .lineLimit(1)
                if !typing.isEmpty {
                    Text(typing.joined(separator: ", ") + " печатает…")
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.accent)
                        .lineLimit(1)
                } else if isGroup {
                    Text("\(members.count) участников")
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                }
            }
            Spacer(minLength: 4)
            Menu {
                chatMenuItems()
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(p.fg)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(p.panel2.opacity(p.isAero ? 0.55 : 0.9)))
            }
            .accessibilityLabel(Text("Настройки чата"))
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .background(p.panel.opacity(p.isAero ? 0.92 : 1))
    }

    @ViewBuilder
    private func chatMenuItems() -> some View {
        Button { showSearch = true } label: { Label("Поиск в чате", systemImage: "magnifyingglass") }
        Button { showGallery = true } label: { Label("Медиа и файлы", systemImage: "photo.on.rectangle") }
        Divider()
        Button { mute(minutes: 60) } label: { Label("Без звука 1 ч", systemImage: "speaker.slash") }
        Button { mute(minutes: 480) } label: { Label("Без звука 8 ч", systemImage: "moon.zzz") }
        Button { mute(minutes: 999999) } label: { Label("Навсегда", systemImage: "bell.slash") }
        if muted {
            Button { mute(minutes: 0) } label: { Label("Включить звук", systemImage: "bell") }
        }
        Divider()
        Button(role: .destructive) { showLeaveConfirm = true } label: {
            Label(isGroup ? "Выйти из группы" : "Выйти из чата",
                  systemImage: "rectangle.portrait.and.arrow.right")
        }
    }

    // MARK: - Лента сообщений

    @ViewBuilder
    private func messagesArea(_ p: Palette) -> some View {
        if !loadedOnce && error == nil {
            ProgressView().tint(p.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !loadedOnce, let error = error {
            VStack(spacing: 12) {
                Text(error)
                    .font(appFont(app.appearance.font, size: 14))
                    .foregroundColor(p.danger)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    GhostButton(title: "Повторить") { loadInitial() }
                    GhostButton(title: "Назад") { closeChat() }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if messages.isEmpty && pending.isEmpty {
            StateMessageView(icon: "👋", title: "Пока нет сообщений", subtitle: "Напишите первым!")
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if hasMore {
                            Button {
                                loadOlder()
                            } label: {
                                Text(loadingMore ? "Загрузка…" : "Загрузить ещё")
                                    .font(appFont(app.appearance.font, size: 12))
                                    .foregroundColor(p.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                            .disabled(loadingMore)
                        }
                        ForEach(messages) { m in
                            MessageBubbleView(
                                m: m,
                                isGroup: isGroup,
                                readUpto: readUpto,
                                canManage: canManage,
                                myId: app.me?.id ?? 0,
                                onLongPress: { menuMessage = m },
                                onReply: { replyTo = m },
                                onOpenMenu: { menuMessage = m },
                                onOpenAttachment: { a in openAttachment(a) },
                                onOpenProfile: { uid in app.openProfile(uid) },
                                onMessageUpdate: { updated in updateMessage(updated) },
                                onToast: { toast = $0 }
                            )
                            .id(m.id)
                        }
                        ForEach(pending) { item in
                            pendingBubble(item, p)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.vertical, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: scrollTrigger) { _ in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }
        }
    }

    private func pendingBubble(_ item: PendingOutgoing, _ p: Palette) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            if let r = item.reply {
                Text("Ответ: \(r.author)")
                    .font(appFont(app.appearance.font, size: 11))
                    .foregroundColor(p.muted)
            }
            if !item.text.isEmpty {
                Text(item.text)
                    .font(appFont(app.appearance.font, size: CGFloat(app.appearance.textSize)))
                    .foregroundColor(p.bubbleOutText)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(LinearGradient(colors: p.ownBubbleColors, startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: p.bubbleCorner, style: .continuous))
                    .frame(maxWidth: 310, alignment: .trailing)
            }
            ForEach(item.files) { f in
                Text("📎 \(f.name)")
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.fg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.panel2))
                    .lineLimit(1)
            }
            HStack(spacing: 4) {
                ProgressView().scaleEffect(0.6)
                Text("Отправка…")
                    .font(appFont(app.appearance.font, size: 10.5))
                    .foregroundColor(p.muted)
            }
        }
        .opacity(0.75)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
    }

    // MARK: - Загрузка и опрос

    private func loadInitial() {
        error = nil
        Task {
            do {
                let page = try await app.api.messages(chatId: chatId)
                messages = page.messages
                hasMore = page.hasMore
                applyInfo(page.info)
                loadedOnce = true
                error = nil
                await app.refreshAvatars()
                scrollTrigger += 1
                if let last = messages.last { markRead(last.id) }
            } catch let e as APIError {
                if e.status != 401 { error = e.message }
            } catch {
                self.error = userMessage(error)
            }
        }
    }

    private func applyInfo(_ info: PageInfo) {
        if !info.title.isEmpty { title = info.title }
        isGroup = info.type == "group"
        canManage = info.canManage
        members = info.members
        readUpto = max(readUpto, info.readUpto)
        muted = info.muteUntil > nowSeconds()
    }

    @MainActor
    private func pollUpdates() async {
        let lastId = messages.last?.id ?? 0
        do {
            let upd = try await app.api.updates(chatId: chatId, after: lastId, delAfter: delCursor)
            if upd.delCursor > delCursor { delCursor = upd.delCursor }
            if !upd.messages.isEmpty {
                let known = Set(messages.map { $0.id })
                let fresh = upd.messages.filter { !known.contains($0.id) && $0.id > lastId }
                if !fresh.isEmpty {
                    messages.append(contentsOf: fresh)
                    messages.sort { $0.id < $1.id }
                    scrollTrigger += 1
                }
            }
            if !upd.deleted.isEmpty {
                let removed = Set(upd.deleted)
                messages.removeAll { removed.contains($0.id) }
                if let m = menuMessage, removed.contains(m.id) { menuMessage = nil }
            }
            readUpto = max(readUpto, upd.readUpto)
            typing = upd.typing
            if !upd.members.isEmpty {
                // /updates отдаёт только id/last_seen — состав участников не меняем.
            }
            if let last = messages.last { markRead(last.id) }
        } catch {
            // временная сетевая ошибка или 401 (обрабатывается глобально) — повторим на следующем тике
        }
    }

    private func markRead(_ lastId: Int) {
        guard lastId > lastReadSent else { return }
        lastReadSent = lastId
        Task { await app.api.read(chatId: chatId, lastId: lastId) }
    }

    private func loadOlder() {
        guard !loadingMore, let first = messages.first?.id else { return }
        loadingMore = true
        Task {
            do {
                let page = try await app.api.messages(chatId: chatId, before: first)
                let known = Set(messages.map { $0.id })
                let older = page.messages.filter { !known.contains($0.id) }
                if !older.isEmpty {
                    messages.insert(contentsOf: older, at: 0)
                    messages.sort { $0.id < $1.id }
                }
                hasMore = page.hasMore
            } catch {
                toast = userMessage(error)
            }
            loadingMore = false
        }
    }

    // MARK: - Действия

    private func appendIncoming(_ m: Message) {
        if !messages.contains(where: { $0.id == m.id }) {
            messages.append(m)
            messages.sort { $0.id < $1.id }
        }
        scrollTrigger += 1
    }

    private func updateMessage(_ updated: Message) {
        if let i = messages.firstIndex(where: { $0.id == updated.id }) {
            messages[i] = updated
        }
    }

    /// Оптимистичная отправка: пузырь «Отправка…» появляется сразу, при ошибке исчезает,
    /// а ComposerView возвращает текст/файлы и показывает понятную ошибку.
    private func send(text: String, replyToId: Int?, files: [PickedFile]) async throws {
        var reply: Reply? = nil
        if let rid = replyToId, let rm = messages.first(where: { $0.id == rid }) {
            reply = Reply(id: rm.id, author: rm.mine ? "Вы" : rm.displayName, text: rm.replyPreview,
                          hasAttachments: !rm.attachments.isEmpty, deleted: false)
        }
        let item = PendingOutgoing(text: text, reply: reply, files: files)
        pending.append(item)
        scrollTrigger += 1
        do {
            let m = try await app.api.sendMessage(chatId: chatId, text: text, replyTo: replyToId, files: files)
            pending.removeAll { $0.id == item.id }
            appendIncoming(m)
        } catch {
            pending.removeAll { $0.id == item.id }
            throw error
        }
    }

    private func openAttachment(_ a: Attachment) {
        if a.isImage {
            viewerImage = a
        } else if a.isVideo || a.isAudio {
            viewerVideo = a
        } else {
            viewerFile = a
        }
    }

    private func closeChat() {
        hideKeyboard()
        app.closeChat()
    }

    private func toggleStickers() {
        showStickers.toggle()
        if showStickers {
            hideKeyboard()
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func mute(minutes: Int) {
        Task {
            do {
                try await app.api.muteChat(chatId: chatId, minutes: minutes)
                muted = minutes > 0
                app.events.invalidatePolicy()
                if minutes == 0 {
                    toast = "Уведомления включены"
                } else if minutes >= 100000 {
                    toast = "Чат без звука навсегда"
                } else if minutes >= 60 {
                    toast = "Чат без звука на \(minutes / 60) ч"
                } else {
                    toast = "Чат без звука на \(minutes) мин"
                }
            } catch {
                toast = userMessage(error)
            }
        }
    }

    private func leaveChat() {
        Task {
            do {
                try await app.api.leaveChat(chatId: chatId)
                hideKeyboard()
                app.closeChat()
            } catch {
                toast = userMessage(error)
            }
        }
    }

    private func react(_ m: Message, _ emoji: String) {
        Task {
            do {
                let reactions = try await app.api.react(id: m.id, emoji: emoji)
                if let i = messages.firstIndex(where: { $0.id == m.id }) {
                    messages[i].reactions = reactions
                }
            } catch {
                toast = userMessage(error)
            }
        }
    }

    private func deleteMessage(_ m: Message) {
        Task {
            do {
                try await app.api.deleteMessage(id: m.id)
                messages.removeAll { $0.id == m.id }
            } catch {
                toast = userMessage(error)
            }
        }
    }

    private func saveEdit() {
        guard let m = editMessage else { return }
        let newText = capitalizeMessageStart(editText.trimmingCharacters(in: .whitespacesAndNewlines))
        editMessage = nil
        guard !newText.isEmpty else { return }
        Task {
            do {
                try await app.api.editMessage(id: m.id, text: newText)
                if let i = messages.firstIndex(where: { $0.id == m.id }) {
                    messages[i].text = newText
                    messages[i].editedAt = "now"
                }
            } catch {
                toast = userMessage(error)
            }
        }
    }
}
