import SwiftUI

/// Поисковая строка в стиле Android/веба.
struct SearchField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: (() -> Void)? = nil
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(p.muted)
            TextField("", text: $text, prompt: Text(placeholder).foregroundColor(p.muted))
                .font(appFont(app.appearance.font, size: 15))
                .foregroundColor(p.fg)
                .tint(p.accent)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit { onSubmit?() }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(p.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Очистить"))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 42)
        .background(
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .fill(p.inputBg.opacity(p.isAero ? 0.9 : 1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .stroke(p.isAero ? Color.white.opacity(0.85) : p.line, lineWidth: 1)
        )
    }
}

struct NewChatSheet: View {
    let onCreated: (Int, String) -> Void
    let onDismiss: () -> Void
    @EnvironmentObject private var app: AppState

    @State private var tab = 0 // 0 — личный, 1 — группа
    @State private var query = ""
    @State private var users: [UserLite] = []
    @State private var searching = false
    @State private var username = ""
    @State private var title = ""
    @State private var members = ""
    @State private var channel = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let p = app.palette
        VStack(spacing: 0) {
            HStack {
                Text("Новый чат")
                    .font(appFont(app.appearance.font, size: 18, weight: .bold))
                    .foregroundColor(p.fg)
                Spacer()
                RoundIconButton(systemName: "xmark", label: "Закрыть", size: 38, action: onDismiss)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            Rectangle().fill(p.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        SelectableChip(title: "Личный чат", selected: tab == 0) { tab = 0; error = nil }
                        SelectableChip(title: "Группа", selected: tab == 1) { tab = 1; error = nil }
                    }
                    if tab == 0 {
                        directForm(p)
                    } else {
                        groupForm(p)
                    }
                    if let error = error, !error.isEmpty {
                        Text(error).font(appFont(app.appearance.font, size: 13)).foregroundColor(p.danger)
                    }
                }
                .padding(14)
            }
        }
        .background(p.dialogBg.ignoresSafeArea())
        .toast($app.toast)
    }

    @ViewBuilder
    private func directForm(_ p: Palette) -> some View {
        SearchField(placeholder: "Логин пользователя", text: $query)
            .onChange(of: query) { value in
                if username != value { username = "" }
                Task { await search(value) }
            }
        if searching {
            HStack(spacing: 8) {
                ProgressView().tint(p.accent)
                Text("Поиск…").font(appFont(app.appearance.font, size: 13)).foregroundColor(p.muted)
            }
        } else if !users.isEmpty {
            VStack(spacing: 0) {
                ForEach(users) { u in
                    Button {
                        username = u.username
                        query = u.username
                    } label: {
                        HStack(spacing: 10) {
                            AvatarView(uid: u.id, name: u.displayName, size: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(u.displayName).font(appFont(app.appearance.font, size: 14, weight: .medium)).foregroundColor(p.fg)
                                Text("@\(u.username)").font(appFont(app.appearance.font, size: 12)).foregroundColor(p.muted)
                            }
                            Spacer()
                            if username == u.username {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(p.accent)
                            }
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        Text("Начнёт личный чат с пользователем @\(username.isEmpty ? "…" : username)")
            .font(appFont(app.appearance.font, size: 12))
            .foregroundColor(p.muted)
        GradientButton(title: "Начать чат", systemImage: "bubble.left.fill",
                       enabled: !username.isEmpty && !busy, loading: busy) {
            let name = username
            run {
                let cid = try await app.api.createDirect(username: name)
                onCreated(cid, name)
            }
        }
    }

    @ViewBuilder
    private func groupForm(_ p: Palette) -> some View {
        LabeledField(label: "Название группы", text: $title, placeholder: "Например, «Друзья»")
        LabeledField(label: "Логины участников через запятую", text: $members,
                     placeholder: "ivan, anna, petr", capitalization: .never, disableAutocorrection: true)
        Toggle(isOn: $channel) {
            Text("Канал (писать могут только администраторы)")
                .font(appFont(app.appearance.font, size: 14))
                .foregroundColor(p.fg)
        }
        .tint(p.accent)
        GradientButton(title: "Создать группу", systemImage: "person.3.fill",
                       enabled: !busy, loading: busy) {
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let list = members.split(whereSeparator: { ",;\n ".contains($0) }).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            run {
                let cid = try await app.api.createGroup(title: t.isEmpty ? "Группа" : t, members: list, channel: channel)
                onCreated(cid, t.isEmpty ? "Группа" : t)
            }
        }
    }

    private func search(_ q: String) async {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 1 else {
            users = []
            searching = false
            return
        }
        searching = true
        try? await Task.sleep(nanoseconds: 300_000_000)
        if Task.isCancelled { return }
        do {
            let found = try await app.api.users(query: text)
            if query.trimmingCharacters(in: .whitespacesAndNewlines) == text {
                users = found
            }
        } catch {
            users = []
        }
        searching = false
    }

    private func run(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await work()
            } catch {
                self.error = userMessage(error)
            }
            busy = false
        }
    }
}
