import SwiftUI
import UniformTypeIdentifiers

/// Панель стикеров и смайликов (паритет со StickerPanel.kt 3.2):
/// 6 категорий эмодзи + свои наборы, порядок групп (включая встроенные) перемещается
/// и сохраняется локально, новый набор встаёт в начало, GIF/WebP/видео-стикеры
/// анимируются с учётом «проигрывать один раз» и паузой вне экрана.
struct StickerPanelView: View {
    let chatId: Int
    let onClose: () -> Void
    let onMessageSent: (Message) -> Void
    let onToast: (String) -> Void
    @EnvironmentObject private var app: AppState

    @State private var packs: [StickerPack] = []
    @State private var loaded = false
    @State private var loadError: String?
    @State private var tab = "cat:smile"
    @State private var order: [String] = builtinStickerGroupKeys()
    @State private var busy = false
    @State private var uploading = false
    @State private var showFileImporter = false
    @State private var showNewPack = false
    @State private var newPackTitle = ""
    @State private var renameTarget: StickerPack?
    @State private var renameTitle = ""
    @State private var deleteStickerTarget: Sticker?
    @State private var deletePackTarget: StickerPack?
    @State private var reorderKey: String?
    @State private var shareInfo: SharePackInfo?

    private var playOnce: Bool { app.stickerPlayOnce }

    private var currentPack: StickerPack? {
        guard tab.hasPrefix("pack:"), let id = Int(tab.dropFirst(5)) else { return nil }
        return packs.first(where: { $0.id == id })
    }

    private var currentCategory: StickerCategory? {
        guard tab.hasPrefix("cat:") else { return nil }
        return STICKER_CATS.first(where: { $0.key == String(tab.dropFirst(4)) })
    }

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(order, id: \.self) { key in
                            tabButton(key, p)
                        }
                        Button {
                            newPackTitle = "Мой набор"
                            showNewPack = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(p.accent)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(p.panel2))
                                .overlay(Circle().stroke(p.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Новый набор стикеров"))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                RoundIconButton(systemName: "xmark", label: "Закрыть стикеры", size: 34, action: onClose)
                    .padding(.trailing, 6)
            }
            actionRow(p)
            Rectangle().fill(p.line).frame(height: 1)
            content(p)
        }
        .frame(height: 318)
        .background(p.panel)
        .onAppear { if !loaded { load() } }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.image, .movie, .video, .webP],
                      allowsMultipleSelection: true) { result in
            upload(result)
        }
        .alert("Новый набор", isPresented: $showNewPack) {
            TextField("Название набора", text: $newPackTitle)
            Button("Создать") { createPack() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Например, «Мои стикеры»")
        }
        .alert("Название набора", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Название", text: $renameTitle)
            Button("Сохранить") { renamePack() }
            Button("Отмена", role: .cancel) { renameTarget = nil }
        }
        .confirmationDialog("Удалить стикер?", isPresented: Binding(
            get: { deleteStickerTarget != nil },
            set: { if !$0 { deleteStickerTarget = nil } }
        ), titleVisibility: .visible) {
            if let s = deleteStickerTarget {
                Button("Удалить", role: .destructive) { deleteSticker(s) }
            }
            Button("Отмена", role: .cancel) { deleteStickerTarget = nil }
        } message: {
            Text("Стикер будет удалён из набора.")
        }
        .confirmationDialog("Удалить набор?", isPresented: Binding(
            get: { deletePackTarget != nil },
            set: { if !$0 { deletePackTarget = nil } }
        ), titleVisibility: .visible) {
            if let pk = deletePackTarget {
                Button("Удалить", role: .destructive) { deletePack(pk) }
            }
            Button("Отмена", role: .cancel) { deletePackTarget = nil }
        } message: {
            Text("Набор «\(deletePackTarget?.title ?? "Мои стикеры")» и все его стикеры будут удалены.")
        }
        .alert(reorderTitle, isPresented: Binding(
            get: { reorderKey != nil },
            set: { if !$0 { reorderKey = nil } }
        )) {
            if let key = reorderKey {
                Button("← Влево") { moveGroup(key, -1) }
                Button("Вправо →") { moveGroup(key, 1) }
            }
            Button("Готово", role: .cancel) { reorderKey = nil }
        } message: {
            Text("Переместить группу среди стикеров и смайлов:")
        }
        .sheet(item: $shareInfo) { info in
            SharePackSheet(info: info, onDismiss: { shareInfo = nil })
                .environmentObject(app)
                .presentationDetents([.medium, .large])
        }
    }

    private var reorderTitle: String {
        let title = reorderKey.map { stickerGroupTitle($0, packs: packs) } ?? ""
        return "Группа «\(title)»"
    }

    // MARK: - Вкладки и действия

    private func tabButton(_ key: String, _ p: Palette) -> some View {
        let selected = tab == key
        return Button {
            tab = key
        } label: {
            HStack(spacing: 4) {
                Text(stickerGroupEmoji(key)).font(.system(size: 13))
                Text(stickerGroupTitle(key, packs: packs))
                    .font(appFont(app.appearance.font, size: 12, weight: selected ? .bold : .medium))
                    .lineLimit(1)
            }
            .foregroundColor(selected ? p.onAccent : p.fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(selected
                    ? AnyShapeStyle(LinearGradient(colors: [p.accent, p.accent2], startPoint: .leading, endPoint: .trailing))
                    : AnyShapeStyle(p.panel2))
            )
            .overlay(Capsule().stroke(selected ? Color.clear : p.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func actionRow(_ p: Palette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let pk = currentPack {
                    GhostButton(title: "Переименовать", systemImage: "pencil") {
                        renameTitle = pk.title
                        renameTarget = pk
                    }
                    GhostButton(title: "Поделиться", systemImage: "square.and.arrow.up") {
                        share(pk)
                    }
                    GhostButton(title: "Удалить", systemImage: "trash", danger: true) {
                        deletePackTarget = pk
                    }
                }
                GhostButton(title: "Переместить группу", systemImage: "arrow.left.arrow.right") {
                    reorderKey = tab
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
    }

    // MARK: - Контент

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        if !loaded {
            VStack(spacing: 8) {
                ProgressView().tint(p.accent)
                Text("Загрузка…").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let err = loadError {
            VStack(spacing: 8) {
                Text(err).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger).multilineTextAlignment(.center)
                GhostButton(title: "Повторить") { load() }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let cat = currentCategory {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 6), spacing: 4) {
                    ForEach(cat.emojis.indices, id: \.self) { idx in
                        let emoji = cat.emojis[idx]
                        Text(emoji)
                            .font(.system(size: 30))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                            .onTapGesture { sendEmoji(emoji) }
                            .accessibilityLabel(Text("Смайлик \(emoji)"))
                            .accessibilityAddTraits(.isButton)
                    }
                }
                .padding(8)
            }
        } else if let pk = currentPack {
            packContent(pk, p)
        } else {
            Text("Стикеры и смайлики")
                .font(appFont(app.appearance.font, size: 13))
                .foregroundColor(p.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func packContent(_ pk: StickerPack, _ p: Palette) -> some View {
        if pk.stickers.isEmpty && !uploading {
            VStack(spacing: 10) {
                Text("В наборе пока нет стикеров")
                    .font(appFont(app.appearance.font, size: 14, weight: .semibold))
                    .foregroundColor(p.fg)
                Text("PNG/WebP/GIF/JPEG/WebM/MP4 · до 8 МБ")
                    .font(appFont(app.appearance.font, size: 11))
                    .foregroundColor(p.muted)
                GhostButton(title: "Загрузить стикеры", systemImage: "square.and.arrow.up") {
                    showFileImporter = true
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 8) {
                    ForEach(pk.stickers) { s in
                        stickerCell(s, p)
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(p.panel2)
                            if uploading {
                                ProgressView().tint(p.accent)
                            } else {
                                Image(systemName: "plus")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundColor(p.accent)
                            }
                        }
                        .frame(width: 70, height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(uploading)
                    .accessibilityLabel(Text("Добавить стикеры"))
                }
                .padding(8)
            }
        }
    }

    private func stickerCell(_ s: Sticker, _ p: Palette) -> some View {
        let url = app.api.fileUrl(s.url)
        return ZStack {
            if s.isVideo {
                if let url = url {
                    LoopingVideoView(url: url, cookies: app.api.jar.avCookies(),
                                     loop: !playOnce, muted: true, gravity: .resizeAspect)
                } else {
                    Color.black
                }
            } else if let url = url {
                AnimatedWebImage(url: url, playOnce: playOnce, contentMode: .fit)
            } else {
                Image(systemName: "photo").foregroundColor(p.muted)
            }
        }
        .frame(width: 70, height: 70)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { sendSticker(s) }
        .onLongPressGesture(minimumDuration: 0.45) { deleteStickerTarget = s }
        .accessibilityLabel(Text(s.isVideo ? "Видео-стикер" : "Стикер"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Удалить стикер")) { deleteStickerTarget = s }
    }

    // MARK: - Сеть

    private func load() {
        loadError = nil
        Task {
            do {
                let list = try await app.api.stickers()
                packs = list
                applyOrder(list)
                loaded = true
            } catch let e as APIError {
                if e.status != 401 { loadError = e.message }
            } catch {
                loadError = userMessage(error)
            }
        }
    }

    private func applyOrder(_ list: [StickerPack]) {
        var next = normalizeStickerOrder(current: Prefs.stickerGroupOrder, packs: list)
        // Если в памяти уже был порядок (после перемещений) — он приоритетнее.
        if !order.elementsEqual(builtinStickerGroupKeys()) {
            next = normalizeStickerOrder(current: order, packs: list)
        }
        order = next
        Prefs.stickerGroupOrder = next
        if !next.contains(tab) { tab = next.first ?? "cat:smile" }
    }

    private func persistOrder(_ next: [String]) {
        order = next
        Prefs.stickerGroupOrder = next
    }

    private func replacePack(_ pk: StickerPack) {
        if let i = packs.firstIndex(where: { $0.id == pk.id }) {
            packs[i] = pk
        } else {
            packs.append(pk)
        }
    }

    private func createPack() {
        let title = newPackTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy else { return }
        busy = true
        Task {
            do {
                let pk = try await app.api.createStickerPack(title: title.isEmpty ? "Мои стикеры" : title)
                packs.append(pk)
                let next = prependStickerPack(order: order, packId: pk.id)
                persistOrder(next)
                tab = "pack:\(pk.id)"
                onToast("Набор «\(pk.title)» создан")
            } catch {
                onToast(userMessage(error))
            }
            busy = false
        }
    }

    private func renamePack() {
        guard let pk = renameTarget else { return }
        let title = renameTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        renameTarget = nil
        guard !title.isEmpty else {
            onToast("Пустое название")
            return
        }
        Task {
            do {
                let updated = try await app.api.renameStickerPack(id: pk.id, title: title)
                replacePack(updated)
                onToast("Набор переименован")
            } catch {
                onToast(userMessage(error))
            }
        }
    }

    private func deletePack(_ pk: StickerPack) {
        deletePackTarget = nil
        Task {
            do {
                try await app.api.deleteStickerPack(id: pk.id)
                packs.removeAll { $0.id == pk.id }
                let next = normalizeStickerOrder(current: order.filter { $0 != "pack:\(pk.id)" }, packs: packs)
                persistOrder(next)
                if tab == "pack:\(pk.id)" { tab = next.first ?? "cat:smile" }
                onToast("Набор удалён")
            } catch {
                onToast(userMessage(error))
            }
        }
    }

    private func deleteSticker(_ s: Sticker) {
        deleteStickerTarget = nil
        Task {
            do {
                try await app.api.deleteSticker(id: s.id)
                if let i = packs.firstIndex(where: { $0.stickers.contains(where: { $0.id == s.id }) }) {
                    let old = packs[i]
                    packs[i] = StickerPack(id: old.id, title: old.title, position: old.position,
                                           stickers: old.stickers.filter { $0.id != s.id })
                }
                onToast("Стикер удалён")
            } catch {
                onToast(userMessage(error))
            }
        }
    }

    private func share(_ pk: StickerPack) {
        Task {
            do {
                let res = try await app.api.shareStickerPack(id: pk.id)
                shareInfo = SharePackInfo(token: res.token, link: res.link,
                                          title: pk.title.isEmpty ? "Мои стикеры" : pk.title)
            } catch {
                onToast(userMessage(error))
            }
        }
    }

    private func moveGroup(_ key: String, _ delta: Int) {
        let next = moveStickerGroup(order: order, key: key, delta: delta)
        persistOrder(next)
        reorderKey = key
    }

    private func upload(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else {
            onToast("Не удалось открыть файлы")
            return
        }
        guard let pk = currentPack else { return }
        let all = MediaImport.fromFileURLs(urls)
        let files = all.filter { $0.size <= 8 * 1024 * 1024 }
        if files.count < all.count {
            onToast("Файлы больше 8 МБ пропущены")
        }
        guard !files.isEmpty else {
            if all.isEmpty { onToast("Не удалось прочитать файлы") }
            return
        }
        uploading = true
        Task {
            do {
                let before = currentPack?.stickers.count ?? pk.stickers.count
                let res = try await app.api.uploadStickers(packId: pk.id, files: files)
                if let updated = res.pack {
                    replacePack(updated)
                }
                let added = max(0, (res.pack?.stickers.count ?? before) - before)
                if !res.errors.isEmpty {
                    onToast("Загружено: \(added). " + res.errors.joined(separator: "; "))
                } else {
                    onToast("Стикеров добавлено: \(added)")
                }
            } catch {
                onToast(userMessage(error))
            }
            uploading = false
        }
    }

    private func sendEmoji(_ emoji: String) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let m = try await app.api.sendStickerEmoji(chatId: chatId, emoji: emoji)
                onMessageSent(m)
            } catch {
                onToast(userMessage(error))
            }
            busy = false
        }
    }

    private func sendSticker(_ s: Sticker) {
        guard !busy else { return }
        busy = true
        Task {
            do {
                let m = try await app.api.sendMessage(chatId: chatId, text: "", replyTo: nil,
                                                      files: [], sticker: true, stickerId: s.id)
                onMessageSent(m)
            } catch {
                onToast(userMessage(error))
            }
            busy = false
        }
    }
}
