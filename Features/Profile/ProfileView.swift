import SwiftUI
import PhotosUI

/// Профиль пользователя: аватар, имя, статус, о себе, день рождения, «Написать» / редактирование.
struct ProfileView: View {
    let uid: Int
    @EnvironmentObject private var app: AppState

    @State private var profile: ProfileInfo?
    @State private var loading = true
    @State private var error: String?
    @State private var editing = false
    @State private var editName = ""
    @State private var editStatus = ""
    @State private var editBio = ""
    @State private var editBirthday = ""
    @State private var busy = false
    @State private var msg: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var toast: String?

    var body: some View {
        let p = app.palette
        ZStack {
            Group {
                if p.isAero {
                    LinearGradient(colors: p.chatBackground, startPoint: .top, endPoint: .bottom)
                } else {
                    p.bg
                }
            }
            .ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    RoundIconButton(systemName: "chevron.left", label: "Назад", size: 40, tint: p.fg) {
                        app.backToChats()
                    }
                    Text("Профиль")
                        .font(appFont(app.appearance.font, size: 18, weight: .bold))
                        .foregroundColor(p.fg)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                Rectangle().fill(p.line).frame(height: 1)
                ScrollView {
                    VStack(spacing: 12) {
                        content(p)
                    }
                    .padding(14)
                }
            }
        }
        .toast($toast)
        .edgeSwipeBack { app.backToChats() }
        .task { await load() }
        .onChange(of: photoItem) { item in
            guard let item = item else { return }
            Task { await uploadAvatar(item) }
        }
    }

    @ViewBuilder
    private func content(_ p: Palette) -> some View {
        if loading {
            ProgressView().tint(p.accent).padding(.top, 60)
        } else if let error = error, profile == nil {
            VStack(spacing: 10) {
                Text(error).font(appFont(app.appearance.font, size: 14)).foregroundColor(p.danger).multilineTextAlignment(.center)
                GhostButton(title: "Повторить") { Task { await load() } }
            }
            .padding(.top, 60)
        } else if let pr = profile {
            SettingsCard {
                HStack(alignment: .center, spacing: 14) {
                    AvatarView(uid: pr.id, name: pr.displayName.isEmpty ? pr.username : pr.displayName, size: 84)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(pr.displayName.isEmpty ? pr.username : pr.displayName)
                            .font(appFont(app.appearance.font, size: 20, weight: .bold))
                            .foregroundColor(p.fg)
                        Text("@\(pr.username)")
                            .font(appFont(app.appearance.font, size: 14))
                            .foregroundColor(p.muted)
                        if pr.lastSeen > 0 {
                            let ago = Double(pr.lastSeen) - 0
                            Text("был(а) \(agoText(max(0, Double(nowSeconds()) - ago)))")
                                .font(appFont(app.appearance.font, size: 12))
                                .foregroundColor(p.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }

                if !pr.status.isEmpty {
                    Text(pr.status)
                        .font(appFont(app.appearance.font, size: 14))
                        .foregroundColor(p.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !pr.bio.isEmpty {
                    Text(pr.bio)
                        .font(appFont(app.appearance.font, size: 14))
                        .foregroundColor(p.fg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(metaText(pr))
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if pr.isSelf {
                    if !editing {
                        selfButtons(pr, p)
                    } else {
                        editForm(pr, p)
                    }
                } else {
                    GradientButton(title: "Написать", systemImage: "paperplane.fill", enabled: !busy, loading: busy) {
                        writeTo(pr)
                    }
                    GhostButton(title: "Закрыть", fillWidth: true) { app.backToChats() }
                }
                if let msg = msg, !msg.isEmpty {
                    Text(msg)
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(msg.hasPrefix("Ошибка") ? p.danger : p.ok)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if pr.isSelf {
                Text("Аватар: JPG, PNG, WebP или анимированный GIF до 5 МБ (загружается на /api/messenger/avatar).")
                    .font(appFont(app.appearance.font, size: 11))
                    .foregroundColor(p.muted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func metaText(_ pr: ProfileInfo) -> String {
        var s = "Общих чатов: \(pr.commonChats)"
        if !pr.birthday.isEmpty { s += " · 🎂 \(fmtBirthday(pr.birthday))" }
        return s
    }

    @ViewBuilder
    private func selfButtons(_ pr: ProfileInfo, _ p: Palette) -> some View {
        HStack(spacing: 8) {
            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                Text("Фото/GIF")
                    .font(appFont(app.appearance.font, size: 14, weight: .medium))
                    .foregroundColor(p.fg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.panel2))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.line, lineWidth: 1))
            }
            .disabled(busy)
            GhostButton(title: "Редактировать", enabled: !busy) {
                startEdit(pr)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func editForm(_ pr: ProfileInfo, _ p: Palette) -> some View {
        LabeledField(label: "Имя", text: $editName, placeholder: "Ваше имя")
        LabeledField(label: "Статус", text: $editStatus, placeholder: "Чем занимаешься?")
        LabeledField(label: "О себе", text: $editBio, placeholder: "Немного о себе", multiline: true)
        LabeledField(label: "День рождения (ММ-ДД)", text: $editBirthday, placeholder: "12-31",
                     keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
        HStack(spacing: 8) {
            GradientButton(title: "Сохранить", enabled: !busy, loading: busy) { save(pr) }
            GhostButton(title: "Отмена") {
                editing = false
                msg = nil
                apply(pr)
            }
        }
    }

    private func apply(_ pr: ProfileInfo) {
        editName = pr.displayName
        editStatus = pr.status
        editBio = pr.bio
        editBirthday = pr.birthday
    }

    private func startEdit(_ pr: ProfileInfo) {
        apply(pr)
        editing = true
        msg = nil
    }

    private func load() async {
        loading = true
        error = nil
        do {
            let pr = try await app.api.profile(uid: uid)
            profile = pr
            apply(pr)
            if !pr.isSelf { editing = false }
        } catch let e as APIError {
            if e.status != 401 { error = e.message }
        } catch {
            self.error = userMessage(error)
        }
        loading = false
    }

    private func save(_ pr: ProfileInfo) {
        guard !busy else { return }
        let name = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            msg = "Ошибка: имя не может быть пустым"
            return
        }
        guard let birthday = normalizeBirthdayInput(editBirthday) else {
            msg = "Ошибка: день рождения в формате ММ-ДД"
            return
        }
        busy = true
        msg = nil
        Task {
            do {
                let saved = try await app.api.saveProfile(
                    displayName: name,
                    bio: editBio.trimmingCharacters(in: .whitespacesAndNewlines),
                    status: editStatus.trimmingCharacters(in: .whitespacesAndNewlines),
                    birthday: birthday
                )
                profile = saved
                apply(saved)
                app.updateMe(displayName: saved.displayName)
                editing = false
                msg = "Сохранено"
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            busy = false
        }
    }

    private func uploadAvatar(_ item: PhotosPickerItem) async {
        guard !busy else { return }
        busy = true
        msg = nil
        defer { photoItem = nil; busy = false }
        guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else {
            msg = "Ошибка: не удалось прочитать изображение"
            return
        }
        if data.count > 5 * 1024 * 1024 {
            msg = "Ошибка: максимум 5 МБ"
            return
        }
        let mime = detectImageMime(data) ?? "image/jpeg"
        let ext = fileExtension(forMime: mime)
        let url = MediaImport.tempDir("mchat-avatar").appendingPathComponent("avatar-\(nowMillis()).\(ext)")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            msg = "Ошибка: не удалось сохранить файл"
            return
        }
        do {
            try await app.api.uploadAvatar(PickedFile(name: "avatar.\(ext)", mime: mime, url: url))
            await app.refreshAvatars()
            msg = "Аватар обновлён"
        } catch {
            msg = "Ошибка: \(userMessage(error))"
        }
    }

    private func writeTo(_ pr: ProfileInfo) {
        guard !busy else { return }
        busy = true
        msg = nil
        Task {
            do {
                let cid = try await app.api.createDirect(username: pr.username)
                busy = false
                app.openChat(id: cid, title: pr.displayName.isEmpty ? pr.username : pr.displayName)
            } catch {
                msg = "Ошибка: \(userMessage(error))"
                busy = false
            }
        }
    }
}
