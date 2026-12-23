import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var app: AppState

    @State private var mode = 0 // 0 — вход, 1 — регистрация
    @State private var username = ""
    @State private var password = ""
    @State private var displayName = ""
    @State private var invite = ""
    @State private var code = ""
    @State private var need2fa = false
    @State private var remember = false
    @State private var loading = false
    @State private var error: String?
    @State private var info: String?
    @State private var prefillDone = false

    var body: some View {
        let p = app.palette
        ZStack {
            background(p)
            ScrollView {
                VStack {
                    card(p)
                        .frame(maxWidth: 440)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 28)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            guard !prefillDone else { return }
            prefillDone = true
            remember = app.store.rememberPassword
            if remember {
                username = app.store.savedUser
                password = app.store.savedPassword
            }
        }
    }

    @ViewBuilder
    private func background(_ p: Palette) -> some View {
        if p.isAero {
            ZStack {
                LinearGradient(
                    colors: [Color(hex: 0x3F9BE8), Color(hex: 0xD2F0FF), Color(hex: 0x74CF4E)],
                    startPoint: .top, endPoint: .bottom
                )
                VStack {
                    HStack {
                        Spacer()
                        VStack(alignment: .trailing, spacing: 8) {
                            Capsule().fill(Color.white.opacity(0.45)).frame(width: 150, height: 40)
                            Capsule().fill(Color.white.opacity(0.5)).frame(width: 80, height: 32).offset(x: -30)
                        }
                        .padding(.trailing, 24)
                        .padding(.top, 40)
                    }
                    Spacer()
                }
            }
            .ignoresSafeArea()
        } else {
            LinearGradient(colors: [p.bg, p.composerBottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private func card(_ p: Palette) -> some View {
        VStack(spacing: 14) {
            BrandBadge(size: 64)
            Text("Мы Chat")
                .font(appFont(app.appearance.font, size: 26, weight: .bold))
                .foregroundColor(p.fg)
            Text("Свои аккаунты, чаты, фото и видео.")
                .font(appFont(app.appearance.font, size: 13))
                .foregroundColor(p.muted)
                .multilineTextAlignment(.center)

            HStack(spacing: 8) {
                tabButton("Вход", index: 0, p: p)
                tabButton("Регистрация", index: 1, p: p)
            }
            .padding(.top, 4)

            LabeledField(label: "Логин", text: $username, placeholder: "username",
                         keyboard: .asciiCapable, capitalization: .never, disableAutocorrection: true)
            LabeledField(label: "Пароль", text: $password, placeholder: "Минимум 8 символов",
                         secure: true, capitalization: .never, disableAutocorrection: true)

            if mode == 0 && need2fa {
                LabeledField(label: "Код 2FA", text: $code, placeholder: "6 цифр",
                             keyboard: .numberPad, capitalization: .never, disableAutocorrection: true)
            }
            if mode == 1 {
                LabeledField(label: "Имя (необязательно)", text: $displayName, placeholder: "Как вас показывать")
                LabeledField(label: "Код приглашения", text: $invite, placeholder: "Код от администратора",
                             capitalization: .never, disableAutocorrection: true)
            }

            Button {
                remember.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: remember ? "checkmark.square.fill" : "square")
                        .foregroundColor(remember ? p.accent : p.muted)
                        .font(.system(size: 18))
                    Text("Запомнить пароль")
                        .font(appFont(app.appearance.font, size: 14))
                        .foregroundColor(p.muted)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Запомнить пароль"))
            .accessibilityAddTraits(remember ? [.isSelected] : [])

            if let error = error, !error.isEmpty {
                Text(error)
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let info = info, !info.isEmpty {
                Text(info)
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.ok)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            GradientButton(title: mode == 0 ? "Войти" : "Зарегистрироваться", enabled: !loading, loading: loading) {
                submit()
            }
            .padding(.top, 2)

            Text("Пароль и cookie хранятся только в Keychain (шифрованное хранилище iOS). Сервер: \(BASE_URL)")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(p.panel.opacity(p.isAero ? 0.9 : 1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(p.isAero ? Color.white.opacity(0.85) : p.line, lineWidth: 1)
        )
    }

    private func tabButton(_ title: String, index: Int, p: Palette) -> some View {
        Button {
            guard !loading else { return }
            mode = index
            error = nil
            info = nil
            if index == 0 { need2fa = false }
        } label: {
            Text(title)
                .font(appFont(app.appearance.font, size: 14, weight: .semibold))
                .foregroundColor(mode == index ? p.onAccent : p.muted)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(mode == index
                              ? AnyShapeStyle(LinearGradient(colors: [p.accent, p.accent2], startPoint: .leading, endPoint: .trailing))
                              : AnyShapeStyle(p.panel2))
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(mode == index ? [.isSelected] : [])
    }

    private func submit() {
        guard !loading else { return }
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let pw = password
        if u.isEmpty || pw.isEmpty {
            error = "Введите логин и пароль"
            return
        }
        if mode == 1 {
            if pw.count < 8 {
                error = "Пароль минимум 8 символов"
                return
            }
            if invite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                error = "Нужен код приглашения"
                return
            }
        }
        if mode == 0 && need2fa && code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            error = "Введите код 2FA"
            return
        }
        loading = true
        error = nil
        info = nil
        let rememberValue = remember
        let displayValue = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let inviteValue = invite.trimmingCharacters(in: .whitespacesAndNewlines)
        let codeValue = code.trimmingCharacters(in: .whitespacesAndNewlines)
        let currentMode = mode
        Task {
            if currentMode == 0 {
                let res = await app.login(username: u, password: pw,
                                          code: codeValue.isEmpty ? nil : codeValue, remember: rememberValue)
                if !res.ok {
                    need2fa = res.need2fa
                    if res.need2fa {
                        error = res.error ?? "Введите код 2FA"
                    } else if res.attemptsLeft > 0 {
                        error = res.error ?? "Неверный логин или пароль"
                    } else {
                        error = res.error ?? "Не удалось войти"
                    }
                }
            } else {
                let res = await app.register(username: u, password: pw,
                                             displayName: displayValue.isEmpty ? nil : displayValue,
                                             invite: inviteValue, remember: rememberValue)
                if !res.ok {
                    error = res.error ?? "Не удалось зарегистрироваться"
                } else if res.pending {
                    info = res.message ?? "Заявка отправлена. Администратор подтвердит аккаунт."
                    mode = 0
                    need2fa = false
                    invite = ""
                }
            }
            loading = false
        }
    }
}
