import SwiftUI
import UIKit
import PhotosUI

/// Настройки одним экраном (без вкладки-меню), как в Android 3.2:
/// профиль, внешний вид, календарь, уведомления, ntfy, 2FA, сессии, API-токены,
/// обновление приложения, админ-панель и выход.
struct SettingsView: View {
    @EnvironmentObject private var app: AppState

    @State private var profile: ProfileInfo?
    @State private var editingProfile = false
    @State private var editName = ""
    @State private var editStatus = ""
    @State private var editBio = ""
    @State private var editBirthday = ""
    @State private var profileBusy = false
    @State private var profileMsg: String?
    @State private var avatarItem: PhotosPickerItem?

    @State private var settings: AppSettings?
    @State private var settingsError: String?
    @State private var showLogout = false
    @State private var showLogoutAll = false
    @State private var toast: String?

    var body: some View {
        let p = app.palette
        ZStack {
            (p.isAero ? AnyView(LinearGradient(colors: p.chatBackground, startPoint: .top, endPoint: .bottom)) : AnyView(p.bg))
                .ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    RoundIconButton(systemName: "chevron.left", label: "Назад", size: 40, tint: p.fg) {
                        app.backToChats()
                    }
                    Text("Настройки")
                        .font(appFont(app.appearance.font, size: 18, weight: .bold))
                        .foregroundColor(p.fg)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .background(p.panel.opacity(p.isAero ? 0.92 : 1))
                Rectangle().fill(p.line).frame(height: 1)
                ScrollView {
                    VStack(spacing: 12) {
                        profileCard(p)
                        AppearanceSectionView()
                        SettingsCard("Календарь") {
                            CalendarContent()
                        }
                        NotificationsSectionView(settings: $settings, loadError: settingsError)
                        TwoFaSectionView(totpEnabled: settings?.totpEnabled ?? false) { enabled in
                            if let s = settings {
                                settings = AppSettings(notifyMode: s.notifyMode, quietStart: s.quietStart,
                                                       quietEnd: s.quietEnd, ntfyTopic: s.ntfyTopic,
                                                       ntfyEnabled: s.ntfyEnabled, totpEnabled: enabled,
                                                       ntfyBase: s.ntfyBase)
                            }
                        }
                        SessionsSectionView(onLogoutAll: { showLogoutAll = true })
                        BotTokensSectionView()
                        UpdateSectionView()
                        footerCard(p)
                    }
                    .padding(12)
                }
            }
        }
        .toast($toast)
        .edgeSwipeBack { app.backToChats() }
        .task {
            await loadProfile()
            await loadSettings()
        }
        .onChange(of: avatarItem) { item in
            guard let item = item else { return }
            Task { await uploadAvatar(item) }
        }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $showLogout, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { doLogout() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Сессия на этом устройстве будет завершена.")
        }
        .confirmationDialog("Выйти на всех устройствах?", isPresented: $showLogoutAll, titleVisibility: .visible) {
            Button("Выйти везде", role: .destructive) { doLogoutAll() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Текущее устройство тоже выйдет из аккаунта.")
        }
    }

    // MARK: - Профиль

    @ViewBuilder
    private func profileCard(_ p: Palette) -> some View {
        SettingsCard("Профиль") {
            if let me = app.me {
                HStack(spacing: 12) {
                    AvatarView(uid: me.id, name: me.displayName, size: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile?.displayName.isEmpty == false ? (profile?.displayName ?? me.displayName) : me.displayName)
                            .font(appFont(app.appearance.font, size: 17, weight: .bold))
                            .foregroundColor(p.fg)
                            .lineLimit(1)
                        Text("@\(me.username)")
                            .font(appFont(app.appearance.font, size: 13))
                            .foregroundColor(p.muted)
                        if let pr = profile, pr.lastSeen > 0 {
                            Text("был(а) \(agoText(max(0, Double(nowSeconds()) - pr.lastSeen)))")
                                .font(appFont(app.appearance.font, size: 11))
                                .foregroundColor(p.muted)
                        }
                    }
                    Spacer(minLength: 4)
                    PhotosPicker(selection: $avatarItem, matching: .images, photoLibrary: .shared()) {
                        Text("Фото/GIF")
                            .font(appFont(app.appearance.font, size: 13, weight: .medium))
                            .foregroundColor(p.fg)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(p.panel2))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(p.line, lineWidth: 1))
                    }
                    .disabled(profileBusy)
                }
            }
            if let pr = profile {
                if !editingProfile {
                    if !pr.status.isEmpty {
                        Text(pr.status)
                            .font(appFont(app.appearance.font, size: 13))
                            .foregroundColor(p.accent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !pr.bio.isEmpty {
                        Text(pr.bio)
                            .font(appFont(app.appearance.font, size: 13))
                            .foregroundColor(p.fg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text(profileMeta(pr))
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        GhostButton(title: "Редактировать профиль") {
                            editingProfile = true
                            profileMsg = nil
                        }
                        GhostButton(title: "Открыть профиль") {
                            app.openProfile(pr.id)
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    LabeledField(label: "Имя", text: $editName, placeholder: "Ваше имя")
                    LabeledField(label: "Статус", text: $editStatus, placeholder: "Чем занимаешься?")
                    LabeledField(label: "О себе", text: $editBio, placeholder: "Немного о себе", multiline: true)
                    LabeledField(label: "День рождения (ММ-ДД)", text: $editBirthday, placeholder: "12-31",
                                 keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
                    HStack(spacing: 8) {
                        GradientButton(title: "Сохранить", enabled: !profileBusy, loading: profileBusy) {
                            saveProfile()
                        }
                        GhostButton(title: "Отмена") {
                            editingProfile = false
                            applyProfile(pr)
                            profileMsg = nil
                        }
                    }
                }
            } else {
                Text("Загрузка профиля…")
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.muted)
            }
            if let msg = profileMsg, !msg.isEmpty {
                Text(msg)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(msg.hasPrefix("Ошибка") ? p.danger : p.ok)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Аватар синхронизируется с веб-версией: JPG, PNG, WebP или анимированный GIF до 5 МБ.")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
        }
    }

    private func profileMeta(_ pr: ProfileInfo) -> String {
        var s = "Общих чатов: \(pr.commonChats)"
        if !pr.birthday.isEmpty { s += " · 🎂 \(fmtBirthday(pr.birthday))" }
        return s
    }

    private func applyProfile(_ pr: ProfileInfo) {
        editName = pr.displayName
        editStatus = pr.status
        editBio = pr.bio
        editBirthday = pr.birthday
    }

    private func loadProfile() async {
        guard let me = app.me else { return }
        do {
            let pr = try await app.api.profile(uid: me.id)
            profile = pr
            applyProfile(pr)
        } catch {
            // профиль подтянется при следующем открытии; настройки при этом доступны
        }
    }

    private func loadSettings() async {
        do {
            settings = try await app.api.settings()
            settingsError = nil
        } catch let e as APIError {
            if e.status != 401 { settingsError = e.message }
        } catch {
            settingsError = userMessage(error)
        }
    }

    private func saveProfile() {
        guard !profileBusy else { return }
        let name = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            profileMsg = "Ошибка: имя не может быть пустым"
            return
        }
        guard let birthday = normalizeBirthdayInput(editBirthday) else {
            profileMsg = "Ошибка: день рождения в формате ММ-ДД"
            return
        }
        profileBusy = true
        profileMsg = nil
        Task {
            do {
                let saved = try await app.api.saveProfile(
                    displayName: name,
                    bio: editBio.trimmingCharacters(in: .whitespacesAndNewlines),
                    status: editStatus.trimmingCharacters(in: .whitespacesAndNewlines),
                    birthday: birthday
                )
                profile = saved
                applyProfile(saved)
                app.updateMe(displayName: saved.displayName)
                editingProfile = false
                profileMsg = "Сохранено"
            } catch {
                profileMsg = "Ошибка: \(userMessage(error))"
            }
            profileBusy = false
        }
    }

    private func uploadAvatar(_ item: PhotosPickerItem) async {
        guard !profileBusy else { return }
        profileBusy = true
        profileMsg = nil
        defer { avatarItem = nil; profileBusy = false }
        guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
            profileMsg = "Ошибка: не удалось прочитать изображение"
            return
        }
        if data.count > 5 * 1024 * 1024 {
            profileMsg = "Ошибка: максимум 5 МБ"
            return
        }
        let mime = detectImageMime(data) ?? "image/jpeg"
        let ext = fileExtension(forMime: mime)
        let url = MediaImport.tempDir("mchat-avatar").appendingPathComponent("avatar-\(nowMillis()).\(ext)")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            profileMsg = "Ошибка: не удалось сохранить файл"
            return
        }
        do {
            try await app.api.uploadAvatar(PickedFile(name: "avatar.\(ext)", mime: mime, url: url))
            await app.refreshAvatars()
            profileMsg = "Аватар обновлён"
        } catch {
            profileMsg = "Ошибка: \(userMessage(error))"
        }
    }

    // MARK: - Нижняя карточка

    @ViewBuilder
    private func footerCard(_ p: Palette) -> some View {
        SettingsCard {
            GhostButton(title: "Админ-панель", systemImage: "safari", fillWidth: true) {
                if let url = URL(string: BASE_URL + "/messenger/admin") {
                    UIApplication.shared.open(url)
                }
            }
            GhostButton(title: "Выйти из аккаунта", systemImage: "rectangle.portrait.and.arrow.right",
                        danger: true, fillWidth: true) {
                showLogout = true
            }
            Text("Сервер: \(BASE_URL)")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
            Text("Мы Chat 3.2 (15) — нативное приложение iOS")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
            Text("Иконка в приложении: \(appIconOption(app.appearance.icon).label)")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
        }
    }

    private func doLogout() {
        Task {
            await app.logout()
        }
    }

    private func doLogoutAll() {
        Task {
            do {
                try await app.logoutAll()
            } catch {
                toast = userMessage(error)
            }
        }
    }
}
