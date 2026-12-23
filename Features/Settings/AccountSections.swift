import SwiftUI
import UIKit

/// Двухфакторный вход (TOTP): настройка, включение по коду, отключение по паролю.
struct TwoFaSectionView: View {
    let totpEnabled: Bool
    let onTotpChanged: (Bool) -> Void
    @EnvironmentObject private var app: AppState

    @State private var setup: TwoFaSetup?
    @State private var code = ""
    @State private var busy = false
    @State private var showDisable = false
    @State private var password = ""
    @State private var msg: String?

    var body: some View {
        let p = app.palette
        SettingsCard("Двухфакторный вход (2FA)") {
            Text(totpEnabled ? "2FA включена" : "2FA выключена")
                .font(appFont(app.appearance.font, size: 13))
                .foregroundColor(totpEnabled ? p.ok : p.muted)
            if totpEnabled {
                GhostButton(title: "Отключить 2FA") {
                    password = ""
                    showDisable = true
                }
            } else if let s = setup {
                Text("Добавьте секрет в приложение-аутентификатор:")
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                Text(s.secret)
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundColor(p.fg)
                    .textSelection(.enabled)
                LabeledField(label: "Код из приложения (6 цифр)",
                             text: Binding(get: { code }, set: { code = String($0.filter { $0.isNumber }.prefix(6)) }),
                             placeholder: "000000", keyboard: .numberPad, capitalization: .never,
                             disableAutocorrection: true)
                HStack(spacing: 8) {
                    GhostButton(title: "Включить", enabled: !busy && !code.isEmpty) { enable() }
                    GhostButton(title: "Отмена") { setup = nil; code = ""; msg = nil }
                }
            } else {
                GhostButton(title: "Настроить 2FA", enabled: !busy) { startSetup() }
            }
            if let msg = msg, !msg.isEmpty {
                Text(msg)
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(msg.hasPrefix("Ошибка") ? p.danger : p.ok)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .alert("Отключить 2FA", isPresented: $showDisable) {
            SecureField("Текущий пароль", text: $password)
            Button("Отключить", role: .destructive) { disable() }
            Button("Отмена", role: .cancel) { password = "" }
        } message: {
            Text("Введите текущий пароль.")
        }
    }

    private func startSetup() {
        guard !busy else { return }
        busy = true
        msg = nil
        Task {
            do {
                setup = try await app.api.twoFaSetup()
                code = ""
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            busy = false
        }
    }

    private func enable() {
        guard !busy, !code.isEmpty else { return }
        busy = true
        msg = nil
        let value = code
        Task {
            do {
                try await app.api.twoFaEnable(code: value)
                setup = nil
                code = ""
                onTotpChanged(true)
                msg = "2FA включена"
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
            busy = false
        }
    }

    private func disable() {
        let pw = password
        password = ""
        guard !pw.isEmpty else {
            msg = "Ошибка: введите пароль"
            return
        }
        Task {
            do {
                try await app.api.twoFaDisable(password: pw)
                onTotpChanged(false)
                msg = "2FA отключена"
            } catch {
                msg = "Ошибка: \(userMessage(error))"
            }
        }
    }
}

/// Устройства и сессии: последние входы, push-подписки (веб), выход на всех устройствах.
struct SessionsSectionView: View {
    let onLogoutAll: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var sessions: SessionsInfo?
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        let p = app.palette
        SettingsCard("Устройства и сессии") {
            if loading {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8).tint(p.accent)
                    Text("Загрузка…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
                }
            } else if let error = error {
                Text(error).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
            } else if let s = sessions {
                if s.events.isEmpty && s.subs.isEmpty {
                    Text("Нет данных о сессиях")
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                }
                ForEach(s.events) { e in
                    let ua = e.ua.isEmpty ? "устройство" : String(e.ua.prefix(70))
                    let ip = e.ip.isEmpty ? "" : " · \(e.ip)"
                    Text("• \(ua) · \(e.createdAt)\(ip)")
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                }
                if s.subs.isEmpty {
                    Text("Push-подписок нет (уведомления только при открытом приложении).")
                        .font(appFont(app.appearance.font, size: 12))
                        .foregroundColor(p.muted)
                } else {
                    ForEach(s.subs) { sub in
                        Text("🔔 \(sub.ua.isEmpty ? "устройство" : String(sub.ua.prefix(60))) · \(sub.createdAt)")
                            .font(appFont(app.appearance.font, size: 12))
                            .foregroundColor(p.muted)
                    }
                }
            }
            GhostButton(title: "Выйти на всех устройствах", systemImage: "rectangle.portrait.and.arrow.right",
                        danger: false, action: onLogoutAll)
        }
        .task { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            sessions = try await app.api.sessions()
        } catch let e as APIError {
            if e.status != 401 { error = e.message }
        } catch {
            self.error = userMessage(error)
        }
        loading = false
    }
}

/// API-токены ботов: список, создание (токен показывается один раз), удаление.
struct BotTokensSectionView: View {
    @EnvironmentObject private var app: AppState

    @State private var tokens: [BotToken] = []
    @State private var loading = true
    @State private var error: String?
    @State private var msg: String?
    @State private var showCreate = false
    @State private var name = "Бот"
    @State private var busy = false
    @State private var newToken: String?

    var body: some View {
        let p = app.palette
        SettingsCard("API-токены ботов") {
            if loading {
                Text("Загрузка…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
            } else if tokens.isEmpty {
                Text("Токенов нет").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
            } else {
                ForEach(tokens) { t in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.name).font(appFont(app.appearance.font, size: 14)).foregroundColor(p.fg)
                            Text("\(t.prefix)…" + (t.createdAt.isEmpty ? "" : " · \(t.createdAt)"))
                                .font(appFont(app.appearance.font, size: 11))
                                .foregroundColor(p.muted)
                        }
                        Spacer(minLength: 4)
                        GhostButton(title: "Удалить", danger: true) { delete(t) }
                    }
                }
            }
            if let error = error, !error.isEmpty {
                Text(error).font(appFont(app.appearance.font, size: 12)).foregroundColor(p.danger)
            }
            if let msg = msg, !msg.isEmpty {
                Text(msg).font(appFont(app.appearance.font, size: 12)).foregroundColor(p.ok)
            }
            GhostButton(title: "Создать токен", systemImage: "plus") {
                name = "Бот"
                showCreate = true
            }
        }
        .task { await reload() }
        .alert("Новый токен бота", isPresented: $showCreate) {
            TextField("Название токена", text: $name)
            Button("Создать") { create() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Токен будет показан один раз.")
        }
        .alert("Токен создан", isPresented: Binding(
            get: { newToken != nil },
            set: { if !$0 { newToken = nil } }
        )) {
            Button("Копировать") {
                if let tok = newToken { UIPasteboard.general.string = tok }
                msg = "Токен скопирован"
            }
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text("Сохраните токен — он показывается один раз:\n\(newToken ?? "")")
        }
    }

    private func reload() async {
        do {
            tokens = try await app.api.botTokens()
            error = nil
        } catch let e as APIError {
            if e.status != 401 { error = e.message }
        } catch {
            self.error = userMessage(error)
        }
        loading = false
    }

    private func create() {
        guard !busy else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true
        Task {
            do {
                let tok = try await app.api.createBotToken(name: title.isEmpty ? "Бот" : title)
                newToken = tok
                await reload()
            } catch {
                self.error = userMessage(error)
            }
            busy = false
        }
    }

    private func delete(_ t: BotToken) {
        Task {
            do {
                try await app.api.deleteBotToken(id: t.id)
                msg = "Токен удалён"
                await reload()
            } catch {
                self.error = userMessage(error)
            }
        }
    }
}
