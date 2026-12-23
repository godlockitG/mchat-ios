import SwiftUI
import UIKit
import UniformTypeIdentifiers
import QuickLook

/// Экран «Мы Облако»: вход, файловый менеджер, загрузка, ссылки и общий доступ.
struct CloudView: View {
    @EnvironmentObject private var app: AppState

    @State private var checking = true
    @State private var loggedIn = false
    @State private var profile: CloudProfile?

    @State private var username = ""
    @State private var password = ""
    @State private var loginBusy = false
    @State private var loginError: String?

    @State private var path = ""
    @State private var listing: CloudListing?
    @State private var loading = false
    @State private var error: String?
    @State private var query = ""
    @State private var sort = "date"
    @State private var type = "all"

    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var showUploadPicker = false
    @State private var uploading = false
    @State private var uploadProgress: Double = 0
    @State private var previewURL: URL?
    @State private var shareEntry: CloudEntry?
    @State private var renameEntry: CloudEntry?
    @State private var renameText = ""
    @State private var deleteEntry: CloudEntry?
    @State private var showLogout = false

    var body: some View {
        let p = app.palette
        ZStack {
            p.bg.ignoresSafeArea()
            if checking {
                ProgressView().tint(p.accent)
            } else if !loggedIn {
                loginView(p)
            } else {
                browserView(p)
            }
        }
        .task { await boot() }
        .quickLookPreview($previewURL)
        .fileImporter(isPresented: $showUploadPicker, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await uploadFiles(urls) } }
        }
    }

    // MARK: - Запуск и вход

    private func boot() async {
        checking = true
        do {
            profile = try await app.cloud.profile()
            loggedIn = true
            loginError = nil
        } catch {
            loggedIn = false
        }
        checking = false
        if loggedIn { await load("") }
    }

    @ViewBuilder
    private func loginView(_ p: Palette) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    RoundIconButton(systemName: "chevron.left", label: "Назад", size: 40, tint: p.fg) {
                        app.backToChats()
                    }
                    Spacer()
                }
                Text("Мы Облако")
                    .font(appFont(app.appearance.font, size: 24, weight: .bold))
                    .foregroundColor(p.fg)
                Text("Войдите в аккаунт облака. Аккаунт «Мы Chat» может не подойти — используйте логин облака.")
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.muted)
                    .multilineTextAlignment(.center)
                SettingsCard {
                    LabeledField(label: "Логин", text: $username, placeholder: "username",
                                 capitalization: .never, disableAutocorrection: true)
                    LabeledField(label: "Пароль", text: $password, placeholder: "••••••", secure: true)
                    if let e = loginError {
                        Text(e).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                    }
                    GradientButton(title: "Войти", enabled: !username.isEmpty && !password.isEmpty, loading: loginBusy) {
                        Task { await doLogin() }
                    }
                }
            }
            .padding(12)
        }
    }

    private func doLogin() async {
        loginBusy = true
        loginError = nil
        do {
            try await app.cloud.login(username: username, password: password, remember: true)
            password = ""
            profile = try await app.cloud.profile()
            loggedIn = true
            await load("")
        } catch {
            loginError = userMessage(error)
        }
        loginBusy = false
    }

    // MARK: - Браузер файлов

    @ViewBuilder
    private func browserView(_ p: Palette) -> some View {
        VStack(spacing: 0) {
            header(p)
            SearchField(placeholder: "Поиск в папке", text: $query)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            if let l = listing, !l.crumbs.isEmpty || !path.isEmpty {
                crumbsRow(l, p)
            }
            if let error = error, listing != nil {
                Text(error)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.danger)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4)
            }
            content(p)
        }
        .overlay(alignment: .top) {
            if uploading {
                VStack(spacing: 6) {
                    Text("Загрузка… \(Int(uploadProgress * 100))%")
                        .font(appFont(app.appearance.font, size: 12, weight: .medium))
                        .foregroundColor(p.fg)
                    ProgressView(value: uploadProgress).tint(p.accent)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(p.panel))
                .padding(.top, 8)
                .padding(.horizontal, 24)
            }
        }
        .confirmationDialog("Удалить «\(deleteEntry?.name ?? "")»?", isPresented: Binding(
            get: { deleteEntry != nil }, set: { if !$0 { deleteEntry = nil } }
        ), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                if let e = deleteEntry { Task { await deleteEntryNow(e) } }
            }
            Button("Отмена", role: .cancel) { deleteEntry = nil }
        }
        .confirmationDialog("Выйти из облака?", isPresented: $showLogout, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { Task { await doCloudLogout() } }
            Button("Отмена", role: .cancel) {}
        }
        .sheet(item: $shareEntry) { entry in
            CloudShareSheet(entry: entry)
                .environmentObject(app)
        }
        .alert("Новая папка", isPresented: $showNewFolder) {
            TextField("Название", text: $newFolderName)
            Button("Создать") { Task { await createFolder() } }
            Button("Отмена", role: .cancel) { newFolderName = "" }
        }
        .alert("Переименовать", isPresented: Binding(
            get: { renameEntry != nil }, set: { if !$0 { renameEntry = nil } }
        )) {
            TextField("Новое имя", text: $renameText)
            Button("Сохранить") { Task { await renameNow() } }
            Button("Отмена", role: .cancel) { renameEntry = nil }
        }
    }

    private func header(_ p: Palette) -> some View {
        HStack(spacing: 10) {
            RoundIconButton(systemName: "chevron.left", label: "Назад", size: 40, tint: p.fg) {
                app.backToChats()
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Мы Облако")
                    .font(appFont(app.appearance.font, size: 19, weight: .bold))
                    .foregroundColor(p.fg)
                Text(quotaLine)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                    .lineLimit(1)
            }
            Spacer()
            RoundIconButton(systemName: "arrow.down.doc.fill", label: "Загрузить файл", size: 38, tint: p.accent) {
                showUploadPicker = true
            }
            .disabled(uploading || listing?.access == "read")
            Menu {
                Button { newFolderName = ""; showNewFolder = true } label: {
                    Label("Новая папка", systemImage: "folder.badge.plus")
                }
                Picker("Сортировка", selection: $sort) {
                    Text("По дате").tag("date")
                    Text("По имени").tag("name")
                    Text("По размеру").tag("size")
                }
                Picker("Тип", selection: $type) {
                    Text("Все").tag("all")
                    Text("Фото").tag("image")
                    Text("Видео").tag("video")
                    Text("Файлы").tag("file")
                }
                Divider()
                Button { Task { await load(path) } } label: { Label("Обновить", systemImage: "arrow.clockwise") }
                Button(role: .destructive) { showLogout = true } label: { Label("Выйти из облака", systemImage: "rectangle.portrait.and.arrow.right") }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(p.muted)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .onChange(of: sort) { _ in Task { await load(path, showSpinner: false) } }
        .onChange(of: type) { _ in Task { await load(path, showSpinner: false) } }
    }

    private var quotaLine: String {
        guard let pr = profile else { return "20 ГБ" }
        if !pr.usedText.isEmpty || !pr.quotaText.isEmpty {
            return "\(pr.usedText) из \(pr.quotaText)"
        }
        if let l = listing, l.quota > 0 {
            return "\(fmtSize(l.used)) из \(fmtSize(l.quota))"
        }
        return "20 ГБ"
    }

    @ViewBuilder
    private func crumbsRow(_ l: CloudListing, _ p: Palette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    Task { await load("") }
                } label: {
                    Text("Облако")
                        .font(appFont(app.appearance.font, size: 12, weight: .medium))
                        .foregroundColor(p.accent)
                }
                ForEach(l.crumbs) { c in
                    Text("›").foregroundColor(p.muted)
                    Button {
                        Task { await load(c.path) }
                    } label: {
                        Text(c.name)
                            .font(appFont(app.appearance.font, size: 12, weight: c.path == path ? .regular : .medium))
                            .foregroundColor(c.path == path ? p.muted : p.accent)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        if loading && listing == nil {
            ProgressView().tint(p.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = error, listing == nil {
            StateMessageView(icon: "☁️", title: error, buttonTitle: "Повторить") {
                Task { await load(path) }
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    if path.isEmpty, let l = listing, !l.shared.isEmpty {
                        sectionTitle("Доступно мне", p)
                        ForEach(l.shared) { s in
                            Button {
                                Task { await load(s.path) }
                            } label: {
                                row(icon: "person.2.fill", name: s.name, sub: "\(s.owner.isEmpty ? "" : s.owner + " · ")\(cloudAccessTitle(s.access))",
                                    tint: p.accent2, p: p)
                            }
                            .buttonStyle(.plain)
                            divider(p)
                        }
                    }
                    if path.isEmpty && !query.isEmpty, let l = listing {
                        sectionTitle("Мои файлы", p)
                        ForEach(filtered(l)) { e in entryRow(e, p) }
                        if filtered(l).isEmpty { emptyRow(p) }
                    } else if let l = listing {
                        ForEach(filtered(l)) { e in entryRow(e, p) }
                        if filtered(l).isEmpty { emptyRow(p) }
                    }
                }
                .padding(.bottom, 16)
            }
            .refreshable { await load(path, showSpinner: false) }
        }
    }

    private func filtered(_ l: CloudListing) -> [CloudEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return l.entries }
        return l.entries.filter { $0.name.lowercased().contains(q) }
    }

    @ViewBuilder
    private func sectionTitle(_ t: String, _ p: Palette) -> some View {
        Text(t.uppercased())
            .font(appFont(app.appearance.font, size: 11, weight: .bold))
            .foregroundColor(p.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    @ViewBuilder
    private func emptyRow(_ p: Palette) -> some View {
        Text("Пусто")
            .font(appFont(app.appearance.font, size: 14))
            .foregroundColor(p.muted)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 40)
    }

    @ViewBuilder
    private func entryRow(_ e: CloudEntry, _ p: Palette) -> some View {
        Button {
            if e.isDir {
                Task { await load(e.path) }
            } else {
                Task { await openFile(e) }
            }
        } label: {
            row(icon: e.icon, name: e.name, sub: subtitle(e), tint: e.isDir ? p.accent : p.muted, p: p)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !e.isDir {
                Button { Task { await openFile(e) } } label: { Label("Открыть", systemImage: "eye") }
            }
            if listing?.access != "read" && !path.hasPrefix("@") {
                Button { renameText = e.name; renameEntry = e } label: { Label("Переименовать", systemImage: "pencil") }
                if e.isDir {
                    Button { shareEntry = e } label: { Label("Общий доступ", systemImage: "person.badge.plus") }
                }
                Button(role: .destructive) { deleteEntry = e } label: { Label("Удалить", systemImage: "trash") }
            }
        }
        divider(p)
    }

    private func subtitle(_ e: CloudEntry) -> String {
        if e.isDir { return "Папка" }
        return e.sizeText.isEmpty ? fmtSize(e.size) : e.sizeText
    }

    @ViewBuilder
    private func row(icon: String, name: String, sub: String, tint: Color, p: Palette) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(appFont(app.appearance.font, size: 15, weight: .medium))
                    .foregroundColor(p.fg)
                    .lineLimit(1)
                Text(sub)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func divider(_ p: Palette) -> some View {
        Rectangle().fill(p.line).frame(height: 0.5).padding(.leading, 58)
    }

    // MARK: - Действия

    @MainActor
    private func load(_ newPath: String, showSpinner: Bool = true) async {
        path = newPath
        if showSpinner { loading = true }
        do {
            listing = try await app.cloud.list(path: path, sort: sort, type: type)
            error = nil
            if let pr = try? await app.cloud.profile() { profile = pr }
        } catch let e as APIError {
            if e.status == 401 {
                loggedIn = false
                loginError = "Сессия облака истекла. Войдите снова."
            } else {
                error = e.message
            }
        } catch {
            self.error = userMessage(error)
        }
        loading = false
    }

    @MainActor
    private func openFile(_ e: CloudEntry) async {
        do {
            previewURL = try await app.cloud.download(path: e.path)
        } catch {
            app.toast = userMessage(error)
        }
    }

    @MainActor
    private func createFolder() async {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        newFolderName = ""
        guard !name.isEmpty else { return }
        do {
            try await app.cloud.mkdir(path: path, name: name)
            await load(path, showSpinner: false)
        } catch {
            app.toast = userMessage(error)
        }
    }

    @MainActor
    private func renameNow() async {
        guard let e = renameEntry else { return }
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        renameEntry = nil
        guard !newName.isEmpty, newName != e.name else { return }
        do {
            try await app.cloud.rename(path: e.path, newName: newName)
            await load(path, showSpinner: false)
        } catch {
            app.toast = userMessage(error)
        }
    }

    @MainActor
    private func deleteEntryNow(_ e: CloudEntry) async {
        deleteEntry = nil
        do {
            try await app.cloud.delete(paths: [e.path])
            await load(path, showSpinner: false)
        } catch {
            app.toast = userMessage(error)
        }
    }

    @MainActor
    private func uploadFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        uploading = true
        uploadProgress = 0
        var failed: String?
        for (idx, url) in urls.enumerated() {
            let scoped = url.startAccessingSecurityScopedResource()
            do {
                try await app.cloud.upload(fileURL: url, name: url.lastPathComponent, path: path, relative: "") { p in
                    uploadProgress = (Double(idx) + p) / Double(urls.count)
                }
            } catch {
                failed = "\(url.lastPathComponent): \(userMessage(error))"
            }
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        uploading = false
        if let f = failed { app.toast = f }
        await load(path, showSpinner: false)
    }

    @MainActor
    private func doCloudLogout() async {
        await app.cloud.logout()
        profile = nil
        listing = nil
        path = ""
        loggedIn = false
    }
}

// MARK: - Лист «Общий доступ»

struct CloudShareSheet: View {
    let entry: CloudEntry
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var targets: [CloudShareTarget] = []
    @State private var selectedUser = ""
    @State private var access = "read"
    @State private var given: [CloudShareGiven] = []
    @State private var links: [CloudShareLink] = []
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let p = app.palette
        NavigationView {
            ZStack {
                p.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        SettingsCard("Папка") {
                            Text(entry.path)
                                .font(appFont(app.appearance.font, size: 13))
                                .foregroundColor(p.muted)
                                .lineLimit(2)
                        }
                        SettingsCard("Поделиться с пользователем") {
                            if targets.isEmpty {
                                Text("Нет доступных пользователей")
                                    .font(appFont(app.appearance.font, size: 13))
                                    .foregroundColor(p.muted)
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(targets) { t in
                                            SelectableChip(title: t.displayName.isEmpty ? t.username : t.displayName,
                                                           selected: selectedUser == t.username) {
                                                selectedUser = t.username
                                            }
                                        }
                                    }
                                }
                            }
                            Picker("Права", selection: $access) {
                                Text("Только чтение").tag("read")
                                Text("Чтение и запись").tag("write")
                                Text("Чтение, запись и удаление").tag("delete")
                            }
                            .pickerStyle(.segmented)
                            GhostButton(title: "Поделиться", systemImage: "person.badge.plus", enabled: !selectedUser.isEmpty && !busy) {
                                Task { await shareWithUser() }
                            }
                        }
                        if !given.isEmpty {
                            SettingsCard("Уже открыто") {
                                ForEach(given) { g in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(g.displayName.isEmpty ? g.username : g.displayName)
                                                .font(appFont(app.appearance.font, size: 14, weight: .medium))
                                                .foregroundColor(p.fg)
                                            Text(cloudAccessTitle(g.access))
                                                .font(appFont(app.appearance.font, size: 12))
                                                .foregroundColor(p.muted)
                                        }
                                        Spacer()
                                        Button("Убрать") { Task { await unshare(g) } }
                                            .font(appFont(app.appearance.font, size: 13))
                                            .foregroundColor(p.danger)
                                    }
                                }
                            }
                        }
                        SettingsCard("Ссылка") {
                            GhostButton(title: "Создать ссылку", systemImage: "link", enabled: !busy) {
                                Task { await createLink() }
                            }
                            ForEach(links) { l in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(l.url)
                                        .font(.system(size: 11))
                                        .foregroundColor(p.muted)
                                        .lineLimit(2)
                                    HStack(spacing: 10) {
                                        Text(l.active ? "Активна" : "Закрыта")
                                            .font(appFont(app.appearance.font, size: 12))
                                            .foregroundColor(l.active ? p.accent : p.muted)
                                        Spacer()
                                        Button("Копировать") {
                                            UIPasteboard.general.string = l.url
                                            app.toast = "Ссылка скопирована"
                                        }
                                        .font(appFont(app.appearance.font, size: 13))
                                        .foregroundColor(p.fg)
                                        Button(l.active ? "Закрыть" : "Открыть") { Task { await toggleLink(l) } }
                                            .font(appFont(app.appearance.font, size: 13))
                                            .foregroundColor(p.fg)
                                        Button("Удалить", role: .destructive) { Task { await removeLink(l) } }
                                            .font(appFont(app.appearance.font, size: 13))
                                            .foregroundColor(p.danger)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        if let e = error {
                            Text(e).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                        }
                    }
                    .padding(12)
                }
            }
            .navigationTitle("Общий доступ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .task { await loadAll() }
    }

    @MainActor
    private func loadAll() async {
        targets = (try? await app.cloud.shareTargets()) ?? []
        if selectedUser.isEmpty { selectedUser = targets.first?.username ?? "" }
        given = (try? await app.cloud.sharesGiven()) ?? []
        links = (try? await app.cloud.shareLinks(path: entry.path)) ?? []
    }

    @MainActor
    private func shareWithUser() async {
        busy = true
        error = nil
        do {
            try await app.cloud.share(path: entry.path, username: selectedUser, access: access)
            app.toast = "Доступ открыт"
            await loadAll()
        } catch {
            self.error = userMessage(error)
        }
        busy = false
    }

    @MainActor
    private func unshare(_ g: CloudShareGiven) async {
        do {
            try await app.cloud.unshare(id: g.id)
            await loadAll()
        } catch {
            self.error = userMessage(error)
        }
    }

    @MainActor
    private func createLink() async {
        busy = true
        error = nil
        do {
            let url = try await app.cloud.shareLink(path: entry.path, access: access)
            UIPasteboard.general.string = url
            app.toast = "Ссылка создана и скопирована"
            await loadAll()
        } catch {
            self.error = userMessage(error)
        }
        busy = false
    }

    @MainActor
    private func toggleLink(_ l: CloudShareLink) async {
        do {
            try await app.cloud.setShareLink(token: l.token, open: !l.active)
            await loadAll()
        } catch {
            self.error = userMessage(error)
        }
    }

    @MainActor
    private func removeLink(_ l: CloudShareLink) async {
        do {
            try await app.cloud.deleteShareLink(token: l.token)
            await loadAll()
        } catch {
            self.error = userMessage(error)
        }
    }
}
