import SwiftUI
import UIKit
import SDWebImageSwiftUI

// MARK: - Кнопки

struct GradientButton: View {
    let title: String
    var systemImage: String? = nil
    var enabled: Bool = true
    var loading: Bool = false
    let action: () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        Button(action: action) {
            HStack(spacing: 8) {
                if loading {
                    ProgressView().progressViewStyle(.circular).tint(p.onAccent).scaleEffect(0.8)
                } else if let s = systemImage {
                    Image(systemName: s)
                }
                Text(title).lineLimit(1)
            }
            .font(appFont(app.appearance.font, size: 15, weight: .semibold))
            .foregroundColor(p.onAccent)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                LinearGradient(colors: [p.accent, p.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(enabled && !loading ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!enabled || loading)
    }
}

struct GhostButton: View {
    let title: String
    var systemImage: String? = nil
    var danger: Bool = false
    var enabled: Bool = true
    var fillWidth: Bool = false
    let action: () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        Button(action: action) {
            HStack(spacing: 6) {
                if let s = systemImage { Image(systemName: s) }
                Text(title)
            }
            .font(appFont(app.appearance.font, size: 14, weight: .medium))
            .foregroundColor(danger ? p.danger : p.fg)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(maxWidth: fillWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(p.panel2.opacity(p.isAero ? 0.7 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(p.line, lineWidth: 1)
            )
            .opacity(enabled ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct RoundIconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 40
    var tint: Color? = nil
    var background: Color? = nil
    let action: () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundColor(tint ?? p.fg)
                .frame(width: size, height: size)
                .background(Circle().fill(background ?? p.panel2.opacity(p.isAero ? 0.55 : 0.9)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Карточки и поля

struct SettingsCard<Content: View>: View {
    let title: String?
    private let content: () -> Content
    @EnvironmentObject private var app: AppState

    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        let p = app.palette
        VStack(alignment: .leading, spacing: 8) {
            if let t = title, !t.isEmpty {
                Text(t.uppercased())
                    .font(appFont(app.appearance.font, size: 11.5, weight: .bold))
                    .foregroundColor(p.muted)
            }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(p.panel.opacity(p.isAero ? 0.92 : 1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(p.isAero ? Color.white.opacity(0.85) : p.line, lineWidth: 1)
        )
    }
}

struct LabeledField: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var secure: Bool = false
    var multiline: Bool = false
    var keyboard: UIKeyboardType = .default
    var capitalization: TextInputAutocapitalization? = nil
    var disableAutocorrection: Bool? = nil
    @State private var revealed = false
    @FocusState private var focused: Bool
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        let font = appFont(app.appearance.font, size: 15)
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(appFont(app.appearance.font, size: 12, weight: .medium))
                .foregroundColor(p.muted)
            HStack(spacing: 6) {
                ZStack(alignment: .leading) {
                    if text.isEmpty && !placeholder.isEmpty {
                        Text(placeholder)
                            .font(font)
                            .foregroundColor(p.muted)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    fieldView(font: font)
                }
                if secure {
                    Button {
                        revealed.toggle()
                    } label: {
                        Image(systemName: revealed ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(p.muted)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(revealed ? "Скрыть пароль" : "Показать пароль"))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, multiline ? 9 : 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(p.inputBg.opacity(p.isAero ? 0.9 : 1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(borderColor(p), lineWidth: focused ? 1.5 : 1)
            )
        }
    }

    private func borderColor(_ p: Palette) -> Color {
        if focused {
            return p.isAero ? Color.white : p.accent
        }
        return p.isAero ? Color.white.opacity(0.8) : p.line
    }

    @ViewBuilder
    private func fieldView(font: Font) -> some View {
        let p = app.palette
        Group {
            if secure && !revealed {
                SecureField("", text: $text)
            } else if multiline {
                TextField("", text: $text, axis: .vertical)
                    .lineLimit(2...6)
            } else {
                TextField("", text: $text)
                    .lineLimit(1)
            }
        }
        .font(font)
        .foregroundColor(p.fg)
        .tint(p.accent)
        .keyboardType(keyboard)
        .textInputAutocapitalization(capitalization ?? (multiline || keyboard == .default ? .sentences : .never))
        .autocorrectionDisabled(disableAutocorrection ?? false)
        .focused($focused)
        .submitLabel(.done)
    }
}

struct SelectableChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        Button(action: action) {
            Text(title)
                .font(appFont(app.appearance.font, size: 13, weight: .medium))
                .foregroundColor(selected ? p.onAccent : p.fg)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill(selected
                        ? AnyShapeStyle(LinearGradient(colors: [p.accent, p.accent2], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(p.panel2.opacity(p.isAero ? 0.7 : 1)))
                )
                .overlay(Capsule().stroke(selected ? Color.clear : p.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Аватар и фирменный значок

struct AvatarView: View {
    let uid: Int
    let name: String
    var size: CGFloat = 40
    var onTap: (() -> Void)? = nil
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        let version: Int? = uid > 0 ? app.avatarVersions[uid] : nil
        let url: URL? = version.flatMap { v in
            app.api.fileUrl("/api/messenger/avatar/\(uid)?v=\(v)")
        }
        ZStack {
            Circle().fill(
                LinearGradient(colors: [p.accent, p.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            Text(avatarLetter(name))
                .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                .foregroundColor(p.onAccent)
            if let url = url {
                WebImage(url: url)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .transition(.fade(duration: 0.2))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .contentShape(Circle())
        .onTapGesture { onTap?() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Аватар \(name)"))
        .accessibilityAddTraits(onTap != nil ? [.isButton] : [])
    }
}

struct BrandBadge: View {
    var size: CGFloat = 44
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        let opt = appIconOption(app.appearance.icon)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(colors: [p.accent, p.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: opt.systemName)
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundColor(p.onAccent)
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text("Мы Chat"))
    }
}

// MARK: - Фон чата (включая Frutiger Aero: небо и облака)

struct AeroClouds: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                cloud(150, 40).position(x: geo.size.width - 90, y: 110)
                cloud(86, 34).position(x: geo.size.width - 190, y: 80)
                cloud(72, 26).position(x: 46, y: 150)
                cloud(110, 30).position(x: geo.size.width - 40, y: geo.size.height * 0.5)
                cloud(90, 24).position(x: 50, y: geo.size.height * 0.55)
                cloud(130, 34).position(x: geo.size.width - 70, y: geo.size.height - 130)
            }
        }
        .allowsHitTesting(false)
    }

    private func cloud(_ w: CGFloat, _ h: CGFloat) -> some View {
        Capsule().fill(Color.white.opacity(0.32)).frame(width: w, height: h)
    }
}

struct ChatBackgroundView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        ZStack {
            LinearGradient(colors: p.chatBackground, startPoint: .top, endPoint: .bottom)
            if p.isAero { AeroClouds() }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Тост (всплывающее сообщение об ошибке/статусе)

struct ToastModifier: ViewModifier {
    @Binding var text: String?
    @EnvironmentObject private var app: AppState

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let t = text, !t.isEmpty {
                    Text(t)
                        .font(appFont(app.appearance.font, size: 13, weight: .medium))
                        .foregroundColor(app.palette.isAero ? Color(hex: 0x062F4A) : app.palette.fg)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(app.palette.dialogBg.opacity(0.97))
                                .shadow(color: Color.black.opacity(0.25), radius: 10, x: 0, y: 4)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(app.palette.line, lineWidth: 1)
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 88)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .id(t)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: text)
            .task(id: text) {
                guard let t = text, !t.isEmpty else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled, text == t { text = nil }
            }
    }
}

// MARK: - Свайп от левого края (назад)

struct EdgeSwipeBackModifier: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) {
            if enabled {
                Color.clear
                    .frame(width: 24)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 12)
                            .onEnded { v in
                                let dx = v.translation.width
                                let dy = v.translation.height
                                if dx > 80 && dx > abs(dy) * 1.2 { action() }
                            }
                    )
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    func toast(_ text: Binding<String?>) -> some View {
        modifier(ToastModifier(text: text))
    }

    func edgeSwipeBack(enabled: Bool = true, action: @escaping () -> Void) -> some View {
        modifier(EdgeSwipeBackModifier(enabled: enabled, action: action))
    }
}

// MARK: - Индикатор загрузки/ошибки/пустоты

struct StateMessageView: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var buttonTitle: String? = nil
    var action: (() -> Void)? = nil
    @EnvironmentObject private var app: AppState

    var body: some View {
        let p = app.palette
        VStack(spacing: 10) {
            Text(icon).font(.system(size: 42))
            Text(title)
                .font(appFont(app.appearance.font, size: 15, weight: .semibold))
                .foregroundColor(p.fg)
                .multilineTextAlignment(.center)
            if let s = subtitle, !s.isEmpty {
                Text(s)
                    .font(appFont(app.appearance.font, size: 13))
                    .foregroundColor(p.muted)
                    .multilineTextAlignment(.center)
            }
            if let b = buttonTitle, let a = action {
                GhostButton(title: b, action: a)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct LoadingView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        VStack(spacing: 14) {
            BrandBadge(size: 64)
            ProgressView().tint(app.palette.accent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
