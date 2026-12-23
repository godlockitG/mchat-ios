import SwiftUI
import UIKit

/// «Проверить обновления»: читает latest.json, сравнивает versionCode с CFBundleVersion.
/// APK не устанавливается — только открытие HTTPS-ссылки (TestFlight / App Store / сайт).
struct UpdateSectionView: View {
    @EnvironmentObject private var app: AppState

    @State private var checking = false
    @State private var checked = false
    @State private var info: UpdateInfo?
    @State private var error: String?
    @State private var note: String?

    var body: some View {
        let p = app.palette
        let current = Updater.currentVersion()
        SettingsCard("Обновление приложения") {
            Text("Установлено: версия \(current.name) (сборка \(current.code)). Проверка читает \(UPDATE_MANIFEST_URL) и сравнивает versionCode с CFBundleVersion.")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
            if checking {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8).tint(p.accent)
                    Text("Проверка обновлений…")
                        .font(appFont(app.appearance.font, size: 13))
                        .foregroundColor(p.muted)
                }
            } else if let info = info {
                Text("Доступно обновление: версия \(info.versionName) (сборка \(info.versionCode))")
                    .font(appFont(app.appearance.font, size: 14, weight: .bold))
                    .foregroundColor(p.fg)
                if !info.publishedAt.isEmpty {
                    Text("Опубликовано: \(info.publishedAt)")
                        .font(appFont(app.appearance.font, size: 11))
                        .foregroundColor(p.muted)
                }
                Text("Размер: \(fmtSize(info.size)) · SHA-256: \(String(info.sha256.prefix(16)))…")
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                if !info.notes.isEmpty {
                    Text(info.notes)
                        .font(appFont(app.appearance.font, size: 13))
                        .foregroundColor(p.fg)
                }
                GradientButton(title: "Обновить", systemImage: "arrow.down.circle") {
                    openUpdate()
                }
                Text("На iOS: если в манифесте ссылка на IPA — приложение скачается, проверит размер и SHA-256 и откроется список действий для установки (Sideloadly/другой способ). APK открывается в браузере; TestFlight/App Store — по ссылке.")
                    .font(appFont(app.appearance.font, size: 11))
                    .foregroundColor(p.muted)
            } else if checked && error == nil {
                Text("У вас последняя версия (сборка \(current.code)).")
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.ok)
            }
            if let error = error, !error.isEmpty {
                Text("Ошибка: \(error)")
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.danger)
            }
            if let note = note, !note.isEmpty {
                Text(note)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.accent)
            }
            GhostButton(title: "Проверить обновления", systemImage: "arrow.clockwise", enabled: !checking) {
                check()
            }
        }
    }

    private func check() {
        guard !checking else { return }
        checking = true
        error = nil
        note = nil
        checked = false
        Task {
            do {
                let found = try await Updater.checkForUpdate()
                let cur = Updater.currentVersion()
                if let f = found, Updater.isNewer(f, currentCode: cur.code) {
                    info = f
                } else {
                    info = nil
                }
                checked = true
            } catch {
                info = nil
                self.error = error.localizedDescription
            }
            checking = false
        }
    }

    private func openUpdate() {
        guard let info = info, let url = URL(string: info.url),
              url.scheme?.lowercased() == "https" else {
            note = "Ссылка обновления недоступна"
            return
        }
        if url.pathExtension.lowercased() == "apk" {
            note = "В манифесте сейчас ссылка на Android APK — на iOS она не устанавливается. Открыта страница в браузере; для iOS нужна ссылка TestFlight/App Store."
            UIApplication.shared.open(url)
        } else if url.pathExtension.lowercased() == "ipa" {
            installUpdate(info: info, url: url)
        } else {
            note = "Открываем ссылку в браузере…"
            UIApplication.shared.open(url)
        }
    }

    private func installUpdate(info: UpdateInfo, url: URL) {
        guard !checking else { return }
        checking = true
        error = nil
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                    throw NSError(domain: "Updater",
                                   code: http?.statusCode ?? -1,
                                   userInfo: [NSLocalizedDescriptionKey:
                                     "Сервер вернул HTTP \(http?.statusCode ?? 0)"])
                }
                guard data.count == info.size else {
                    throw NSError(domain: "Updater", code: 0,
                                   userInfo: [NSLocalizedDescriptionKey:
                                     "Размер файла (\(data.count) байт) не совпадает с манифестом (\(info.size) байт)"])
                }
                let digest = try sha256Hex(data: data)
                guard digest == info.sha256 else {
                    throw NSError(domain: "Updater", code: 0,
                                   userInfo: [NSLocalizedDescriptionKey: "SHA-256 файла не совпадает с манифестом"])
                }
                let dir = FileManager.default.urls(for: .documentDirectory,
                                                   in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let path = dir.appendingPathComponent("MChat-\(info.versionName).ipa")
                try data.write(to: path)
                note = "IPA сохранён в Documents (\(path.lastPathComponent)); передайте его в Sideloadly или сохраните через share sheet."
                presentShareSheet(path: path, versionName: info.versionName)
            } catch {
                self.error = error.localizedDescription
            }
            checking = false
        }
    }

    private func presentShareSheet(path: URL, versionName: String) {
        let activity = UIActivityViewController(activityItems: [path], applicationActivities: nil)
        if let root = topViewController() {
            root.present(activity, animated: true)
        }
    }

    private func topViewController() -> UIViewController? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: { $0.isKeyWindow })?
            .rootViewController
    }
}
