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
                GradientButton(title: "Открыть страницу обновления", systemImage: "safari") {
                    openUpdate()
                }
                Text("На iOS установка идёт только по HTTPS-ссылке (TestFlight / App Store / сайт); APK не устанавливается. Для iOS-релиза номер сборки в манифесте должен быть больше \(current.code).")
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
        } else {
            note = "Открываем ссылку в браузере…"
        }
        UIApplication.shared.open(url)
    }
}
