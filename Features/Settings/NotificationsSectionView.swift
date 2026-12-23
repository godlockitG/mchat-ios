import SwiftUI
import UIKit

/// Уведомления: режим (все / упоминания / не беспокоить), тихие часы, переключатель
/// фоновых уведомлений, ntfy (вкл/тема/копировать/проверить).
struct NotifyModeOption: Identifiable {
    let id: String
    let label: String
}

struct NotificationsSectionView: View {
    @Binding var settings: AppSettings?
    let loadError: String?
    @EnvironmentObject private var app: AppState

    @State private var notifyMode = "all"
    @State private var quietStart = ""
    @State private var quietEnd = ""
    @State private var ntfyEnabled = false
    @State private var notificationsOn = true
    @State private var busy = false
    @State private var msg: String?

    private let modes: [NotifyModeOption] = [
        NotifyModeOption(id: "all", label: "Все сообщения"),
        NotifyModeOption(id: "mentions", label: "Только упоминания и личные"),
        NotifyModeOption(id: "mute", label: "Не беспокоить")
    ]

    var body: some View {
        let p = app.palette
        VStack(spacing: 12) {
            SettingsCard("Уведомления") {
                if let err = loadError {
                    Text(err).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                }
                ForEach(modes) { item in
                    Button {
                        notifyMode = item.id
                        msg = nil
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: notifyMode == item.id ? "largecircle.fill.circle" : "circle")
                                .foregroundColor(notifyMode == item.id ? p.accent : p.muted)
                            Text(item.label)
                                .font(appFont(app.appearance.font, size: 14))
                                .foregroundColor(p.fg)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(notifyMode == item.id ? [.isSelected] : [])
                }
                HStack(alignment: .bottom, spacing: 8) {
                    LabeledField(label: "Тихие часы: с", text: $quietStart, placeholder: "23:00",
                                 keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
                    LabeledField(label: "по", text: $quietEnd, placeholder: "08:00",
                                 keyboard: .numbersAndPunctuation, capitalization: .never, disableAutocorrection: true)
                }
                Toggle(isOn: Binding(
                    get: { notificationsOn },
                    set: { v in
                        notificationsOn = v
                        Task { await app.setNotificationsEnabled(v) }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Фоновые уведомления (iOS)")
                            .font(appFont(app.appearance.font, size: 14))
                            .foregroundColor(p.fg)
                        Text("Пока приложение открыто — SSE-поток и локальные уведомления; в фоне — best-effort задача iOS. В убитом приложении уведомления не придут без APNs.")
                            .font(appFont(app.appearance.font, size: 11))
                            .foregroundColor(p.muted)
                    }
                }
                .tint(p.accent)

                GradientButton(title: "Сохранить настройки", enabled: !busy, loading: busy) {
                    save()
                }
            }

            SettingsCard("ntfy (резервный канал)") {
                Toggle(isOn: Binding(
                    get: { ntfyEnabled },
                    set: { v in ntfyEnabled = v; msg = nil }
                )) {
                    Text("Включить ntfy")
                        .font(appFont(app.appearance.font, size: 14))
                        .foregroundColor(p.fg)
                }
                .tint(p.accent)
                let topic = (settings?.ntfyTopic.isEmpty == false) ? (settings?.ntfyTopic ?? "—") : "—"
                let base = settings?.ntfyBase ?? "https://ntfy.sh"
                HStack(spacing: 8) {
                    Text("Тема: \(topic)")
                        .font(appFont(app.appearance.font, size: 13))
                        .foregroundColor(p.fg)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    RoundIconButton(systemName: "doc.on.doc", label: "Копировать тему", size: 36, tint: p.accent) {
                        UIPasteboard.general.string = topic
                        msg = "Тема скопирована"
                    }
                }
                Text("Подпишитесь на тему в приложении ntfy (App Store): \(base)/\(topic). Сервер уже умеет отправлять ntfy-уведомления; это резерв, пока не настроен APNs.")
                    .font(appFont(app.appearance.font, size: 12))
                    .foregroundColor(p.muted)
                GhostButton(title: "Проверить ntfy", systemImage: "paperplane", enabled: !busy) {
                    saveAndTestNtfy()
                }
                if let msg = msg, !msg.isEmpty {
                    Text(msg)
                        .font(appFont(app.appearance.font, size: 13))
                        .foregroundColor(msg.hasPrefix("Ошибка") ? p.danger : p.ok)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .onAppear {
            notificationsOn = app.store.notificationsEnabled
            if let s = settings { apply(s) }
        }
        .onChange(of: settings) { s in
            if let s = s { apply(s) }
        }
    }

    private func apply(_ s: AppSettings) {
        notifyMode = s.notifyMode
        quietStart = s.quietStart
        quietEnd = s.quietEnd
        ntfyEnabled = s.ntfyEnabled
    }

    private func save(andThen: (() -> Void)? = nil) {
        guard !busy else { return }
        let qs = quietStart.trimmingCharacters(in: .whitespacesAndNewlines)
        let qe = quietEnd.trimmingCharacters(in: .whitespacesAndNewlines)
        if !qs.isEmpty && parseHm(qs) == nil {
            msg = "Ошибка: время «с» в формате ЧЧ:ММ"
            return
        }
        if !qe.isEmpty && parseHm(qe) == nil {
            msg = "Ошибка: время «по» в формате ЧЧ:ММ"
            return
        }
        if (qs.isEmpty && !qe.isEmpty) || (!qs.isEmpty && qe.isEmpty) {
            msg = "Ошибка: укажите оба времени тихих часов или оставьте оба пустыми"
            return
        }
        busy = true
        msg = nil
        Task {
            do {
                let saved = try await app.api.saveSettings(
                    notifyMode: notifyMode,
                    quietStart: qs,
                    quietEnd: qe,
                    ntfyEnabled: ntfyEnabled,
                    ntfyTopic: nil
                )
                settings = saved
                app.events.invalidatePolicy()
                busy = false
                if let andThen = andThen {
                    andThen()
                } else {
                    msg = "Настройки сохранены"
                }
            } catch {
                msg = "Ошибка: \(userMessage(error))"
                busy = false
            }
        }
    }

    private func saveAndTestNtfy() {
        save {
            Task {
                do {
                    let topic = try await app.api.ntfyTest()
                    msg = topic.isEmpty ? "Тест отправлен в ntfy" : "Тест отправлен в ntfy (\(topic))"
                } catch {
                    msg = "Ошибка: \(userMessage(error))"
                }
            }
        }
    }
}
