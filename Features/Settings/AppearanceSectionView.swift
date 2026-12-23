import SwiftUI

/// Внешний вид: 3 темы (Светлая, Тёмная, Frutiger Aero), 6 акцентов, 7 иконок,
/// 4 шрифта, размер текста 12–30, предпросмотр пузырей, переключатель анимации стикеров.
struct AppearanceSectionView: View {
    @EnvironmentObject private var app: AppState

    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        let p = app.palette
        SettingsCard("Внешний вид") {
            Text("Тема приложения")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
            HStack(spacing: 8) {
                ForEach(AppTheme.allCases) { theme in
                    themeCard(theme, p)
                }
            }

            Text("Акцентный цвет")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
                .padding(.top, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(ACCENT_PRESETS) { preset in
                    accentCell(preset, p)
                }
            }

            Text("Иконка в приложении")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
                .padding(.top, 4)
            LazyVGrid(columns: iconColumns, spacing: 8) {
                ForEach(APP_ICONS) { opt in
                    iconCell(opt, p)
                }
            }
            Text("На iOS выбор меняет фирменный значок внутри приложения; иконка на домашнем экране задаётся сборкой (см. README).")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)

            Text("Шрифт")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
                .padding(.top, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(FONT_OPTIONS) { opt in
                    fontCell(opt.key, opt.label, p)
                }
            }

            let size = app.appearance.textSize
            Text("Размер текста сообщений: \(String(format: "%.1f", size)) pt")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
                .padding(.top, 4)
            Slider(
                value: Binding(
                    get: { app.appearance.textSize },
                    set: { v in
                        var a = app.appearance
                        a.textSize = min(30, max(12, (v * 2).rounded() / 2))
                        app.updateAppearance(a)
                    }
                ),
                in: 12...30,
                step: 0.5
            )
            .tint(p.accent)

            Text("Предпросмотр")
                .font(appFont(app.appearance.font, size: 12))
                .foregroundColor(p.muted)
                .padding(.top, 4)
            preview(p)

            Toggle(isOn: Binding(
                get: { app.stickerPlayOnce },
                set: { app.setStickerPlayOnce($0) }
            )) {
                Text(STICKER_PLAY_ONCE_LABEL)
                    .font(appFont(app.appearance.font, size: 14))
                    .foregroundColor(p.fg)
            }
            .tint(p.accent)
            Text("Вкл — GIF/WebP/видео-стикеры проигрываются один раз; выкл — циклично. Вне экрана анимация ставится на паузу.")
                .font(appFont(app.appearance.font, size: 11))
                .foregroundColor(p.muted)
        }
    }

    private func themeCard(_ theme: AppTheme, _ p: Palette) -> some View {
        let selected = app.appearance.theme == theme
        let previewPalette = buildPalette(Appearance(theme: theme, accent: app.appearance.accent))
        return Button {
            var a = app.appearance
            a.theme = theme
            app.updateAppearance(a)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(LinearGradient(colors: previewPalette.chatBackground, startPoint: .top, endPoint: .bottom))
                    VStack(spacing: 3) {
                        Capsule().fill(previewPalette.own).frame(width: 36, height: 9).frame(maxWidth: .infinity, alignment: .trailing)
                        Capsule().fill(previewPalette.bubbleIn).frame(width: 34, height: 9).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(height: 52)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? p.accent : p.line, lineWidth: selected ? 2 : 1)
                )
                Text(theme.label)
                    .font(appFont(app.appearance.font, size: 11, weight: selected ? .bold : .regular))
                    .foregroundColor(selected ? p.accent : p.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func accentCell(_ preset: AccentPreset, _ p: Palette) -> some View {
        let selected = app.appearance.accent == preset.key
        let colors = preset.previewColors(theme: app.appearance.theme)
        return Button {
            var a = app.appearance
            a.accent = preset.key
            app.updateAppearance(a)
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 22, height: 22)
                    .overlay(Circle().stroke(selected ? p.fg : Color.clear, lineWidth: 2))
                Text(preset.label)
                    .font(appFont(app.appearance.font, size: 12, weight: selected ? .semibold : .regular))
                    .foregroundColor(selected ? p.fg : p.muted)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? p.accent.opacity(0.16) : p.panel2.opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(selected ? p.accent : p.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func iconCell(_ opt: AppIconOption, _ p: Palette) -> some View {
        let selected = app.appearance.icon == opt.key
        return Button {
            var a = app.appearance
            a.icon = opt.key
            app.updateAppearance(a)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: opt.systemName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(selected ? p.onAccent : p.muted)
                    .frame(width: 42, height: 42)
                    .background(
                        Circle().fill(selected
                            ? AnyShapeStyle(LinearGradient(colors: [p.accent, p.accent2], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(p.panel2))
                    )
                Text(opt.label)
                    .font(appFont(app.appearance.font, size: 10.5))
                    .foregroundColor(selected ? p.accent : p.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Иконка \(opt.label)"))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func fontCell(_ key: String, _ label: String, _ p: Palette) -> some View {
        let selected = app.appearance.font == key
        return Button {
            var a = app.appearance
            a.font = key
            app.updateAppearance(a)
        } label: {
            Text(label)
                .font(appFont(key, size: 14, weight: selected ? .semibold : .regular))
                .foregroundColor(selected ? p.fg : p.muted)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? p.accent.opacity(0.16) : p.panel2.opacity(0.7))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? p.accent : p.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func preview(_ p: Palette) -> some View {
        let font = app.appearance.font
        let size = CGFloat(app.appearance.textSize)
        let shape = RoundedRectangle(cornerRadius: p.bubbleCorner, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            Text("Привет! Это предпросмотр темы и шрифта.")
                .font(appFont(font, size: size))
                .foregroundColor(p.bubbleTextColor(mine: false))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    LinearGradient(colors: p.inBubbleColors, startPoint: .top, endPoint: .bottom)
                )
                .clipShape(shape)
                .overlay(shape.stroke(p.isAero ? Color.white.opacity(0.9) : p.bubbleBorder, lineWidth: 1))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("А это — ваше сообщение.")
                .font(appFont(font, size: size))
                .foregroundColor(p.bubbleTextColor(mine: true))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    LinearGradient(colors: p.ownBubbleColors, startPoint: .top, endPoint: .bottom)
                )
                .clipShape(shape)
                .overlay(shape.stroke(p.isAero ? Color.white.opacity(0.9) : p.ownBorder, lineWidth: 1))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: p.chatBackground, startPoint: .top, endPoint: .bottom))
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
