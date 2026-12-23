import SwiftUI

/// Создание опроса: вопрос, 2–10 вариантов, несколько ответов, анонимный.
struct PollDialog: View {
    let chatId: Int
    let onDismiss: () -> Void
    let onCreated: (Message) -> Void
    @EnvironmentObject private var app: AppState

    @State private var question = ""
    @State private var options: [String] = ["", ""]
    @State private var multiple = false
    @State private var anonymous = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Новый опрос")
                    .font(appFont(app.appearance.font, size: 18, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 36) {
                    if !busy { onDismiss() }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    LabeledField(label: "Вопрос", text: $question, placeholder: "О чём спросить?")
                    ForEach(options.indices, id: \.self) { idx in
                        HStack(alignment: .bottom, spacing: 6) {
                            LabeledField(
                                label: "Вариант \(idx + 1)",
                                text: Binding(
                                    get: { idx < options.count ? options[idx] : "" },
                                    set: { if idx < options.count { options[idx] = $0; error = nil } }
                                )
                            )
                            if options.count > 2 {
                                RoundIconButton(systemName: "xmark", label: "Удалить вариант \(idx + 1)",
                                                size: 34, tint: p.danger) {
                                    if idx < options.count { options.remove(at: idx) }
                                }
                                .padding(.bottom, 4)
                            }
                        }
                    }
                    GhostButton(title: "＋ Вариант", enabled: options.count < 10) {
                        if options.count < 10 { options.append("") }
                    }
                    Toggle(isOn: $multiple) {
                        Text("Несколько ответов").font(appFont(app.appearance.font, size: 14)).foregroundColor(p.fg)
                    }
                    .tint(p.accent)
                    Toggle(isOn: $anonymous) {
                        Text("Анонимный опрос").font(appFont(app.appearance.font, size: 14)).foregroundColor(p.fg)
                    }
                    .tint(p.accent)
                    if let error = error, !error.isEmpty {
                        Text(error).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                    }
                    GradientButton(title: "Создать", enabled: !busy, loading: busy) {
                        submit()
                    }
                    .padding(.top, 4)
                }
                .padding(14)
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .toast($app.toast)
    }

    private func submit() {
        guard !busy else { return }
        let q = capitalizeMessageStart(question.trimmingCharacters(in: .whitespacesAndNewlines))
        let opts = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if q.count < 3 {
            error = "Вопрос слишком короткий"
            return
        }
        if opts.count < 2 {
            error = "Нужно минимум 2 варианта"
            return
        }
        if opts.count > 10 {
            error = "Не больше 10 вариантов"
            return
        }
        busy = true
        error = nil
        Task {
            do {
                let m = try await app.api.createPoll(chatId: chatId, question: q, options: opts,
                                                    multiple: multiple, anonymous: anonymous)
                busy = false
                onCreated(m)
            } catch {
                self.error = userMessage(error)
                busy = false
            }
        }
    }
}
