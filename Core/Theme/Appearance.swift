import SwiftUI

// Палитры, акценты, иконки и шрифты — 1-в-1 с Android Appearance.kt (ветка v3.2).

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    /// Цвет в формате ARGB (0xAARRGGBB), как в палитрах Android.
    init(argb: UInt32) {
        let alpha = Double((argb >> 24) & 0xFF) / 255.0
        self.init(hex: argb & 0xFFFFFF, alpha: alpha)
    }
}

enum AppTheme: String, CaseIterable, Identifiable {
    case light = "light"
    case dark = "dark"
    case aero = "aero"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .light: return "Светлая"
        case .dark: return "Тёмная"
        case .aero: return "Frutiger Aero"
        }
    }
}

struct Appearance: Equatable {
    var theme: AppTheme = .dark
    var accent: String = "default"
    var icon: String = "default"
    var font: String = "system"
    var textSize: Double = 14.5

    /// Сохранение в UserDefaults (не секреты).
    func save() {
        Prefs.theme = theme.rawValue
        Prefs.accent = accent
        Prefs.appIcon = icon
        Prefs.font = font
        Prefs.textSize = textSize
    }

    static func load() -> Appearance {
        var a = Appearance()
        let raw = Prefs.theme
        if raw == "FUTURISTIC" || raw == "futuristic" {
            a.theme = .aero
        } else {
            a.theme = AppTheme(rawValue: raw) ?? .dark
        }
        a.accent = Prefs.accent
        a.icon = Prefs.appIcon
        a.font = Prefs.font
        a.textSize = Prefs.textSize
        return a
    }
}

struct AccentPreset: Identifiable, Equatable {
    let key: String
    let label: String
    let darkA: Color
    let darkB: Color
    let darkOwn: Color
    let darkOwn2: Color
    let lightA: Color
    let lightB: Color
    let lightOwn: Color
    let lightOwn2: Color
    let futA: Color
    let futB: Color
    let futOwn: Color
    let futOwn2: Color

    var id: String { key }

    /// Превью-градиент для карточки выбора акцента.
    func previewColors(theme: AppTheme) -> [Color] {
        switch theme {
        case .dark: return [darkA, darkB]
        case .light: return [lightA, lightB]
        case .aero: return [futA, futB]
        }
    }
}

let ACCENT_PRESETS: [AccentPreset] = [
    AccentPreset(
        key: "default", label: "Стандарт",
        darkA: Color(hex: 0x6B8CFF), darkB: Color(hex: 0xA78BFA),
        darkOwn: Color(hex: 0x3F6FD8), darkOwn2: Color(hex: 0x1E3568),
        lightA: Color(hex: 0x3F6FE8), lightB: Color(hex: 0x7A5CF0),
        lightOwn: Color(hex: 0x3F6FD8), lightOwn2: Color(hex: 0x1E3568),
        futA: Color(hex: 0x0B78B8), futB: Color(hex: 0x16763A),
        futOwn: Color(hex: 0x1B7BB0), futOwn2: Color(hex: 0x0B4A78)
    ),
    AccentPreset(
        key: "blue", label: "Голубой",
        darkA: Color(hex: 0x2A86E0), darkB: Color(hex: 0x45C4F0),
        darkOwn: Color(hex: 0x2B5F8F), darkOwn2: Color(hex: 0x132B40),
        lightA: Color(hex: 0x1D6FBF), lightB: Color(hex: 0x2F9BC9),
        lightOwn: Color(hex: 0x2468A8), lightOwn2: Color(hex: 0x132B40),
        futA: Color(hex: 0x0B6FA8), futB: Color(hex: 0x14789A),
        futOwn: Color(hex: 0x186F9F), futOwn2: Color(hex: 0x0A3F63)
    ),
    AccentPreset(
        key: "emerald", label: "Изумруд",
        darkA: Color(hex: 0x12A67A), darkB: Color(hex: 0x34D399),
        darkOwn: Color(hex: 0x1D6B55), darkOwn2: Color(hex: 0x0D3026),
        lightA: Color(hex: 0x0B7A5A), lightB: Color(hex: 0x12A67A),
        lightOwn: Color(hex: 0x12694F), lightOwn2: Color(hex: 0x0D3026),
        futA: Color(hex: 0x0E7A55), futB: Color(hex: 0x147A36),
        futOwn: Color(hex: 0x127A55), futOwn2: Color(hex: 0x084432)
    ),
    AccentPreset(
        key: "sunset", label: "Закат",
        darkA: Color(hex: 0xE07B2A), darkB: Color(hex: 0xF5B13D),
        darkOwn: Color(hex: 0x8A5220), darkOwn2: Color(hex: 0x3E250E),
        lightA: Color(hex: 0xA3550F), lightB: Color(hex: 0xD18A1E),
        lightOwn: Color(hex: 0x93551A), lightOwn2: Color(hex: 0x3E250E),
        futA: Color(hex: 0xA65A0A), futB: Color(hex: 0x9C5E0E),
        futOwn: Color(hex: 0x9A5A12), futOwn2: Color(hex: 0x53300A)
    ),
    AccentPreset(
        key: "rose", label: "Роза",
        darkA: Color(hex: 0xD94A8C), darkB: Color(hex: 0xF472B6),
        darkOwn: Color(hex: 0x7D2F52), darkOwn2: Color(hex: 0x381525),
        lightA: Color(hex: 0xB23370), lightB: Color(hex: 0xD0558F),
        lightOwn: Color(hex: 0x8E2F5C), lightOwn2: Color(hex: 0x381525),
        futA: Color(hex: 0xB23370), futB: Color(hex: 0x9D3B6B),
        futOwn: Color(hex: 0xA13066), futOwn2: Color(hex: 0x551838)
    ),
    AccentPreset(
        key: "mono", label: "Графит",
        darkA: Color(hex: 0x8B9BB0), darkB: Color(hex: 0xB6C2D1),
        darkOwn: Color(hex: 0x3D4B5C), darkOwn2: Color(hex: 0x1B2229),
        lightA: Color(hex: 0x5F6F83), lightB: Color(hex: 0x7D8EA3),
        lightOwn: Color(hex: 0x4E5D70), lightOwn2: Color(hex: 0x1B2229),
        futA: Color(hex: 0x5A6F85), futB: Color(hex: 0x5F7286),
        futOwn: Color(hex: 0x4E6275), futOwn2: Color(hex: 0x293744)
    )
]

func accentPreset(_ key: String) -> AccentPreset {
    ACCENT_PRESETS.first(where: { $0.key == key }) ?? ACCENT_PRESETS[0]
}

struct AppIconOption: Identifiable, Equatable {
    let key: String
    let label: String
    let emoji: String
    let systemName: String
    var id: String { key }
}

/// 7 вариантов иконки приложения (как в Android). На iOS меняется фирменный значок
/// внутри приложения (бейдж/шапка); иконка на домашнем экране задаётся сборкой.
let APP_ICONS: [AppIconOption] = [
    AppIconOption(key: "default", label: "Стандарт", emoji: "💬", systemName: "bubble.left.fill"),
    AppIconOption(key: "chat", label: "Чат", emoji: "💬", systemName: "message.fill"),
    AppIconOption(key: "rocket", label: "Ракета", emoji: "🚀", systemName: "paperplane.fill"),
    AppIconOption(key: "bolt", label: "Молния", emoji: "⚡", systemName: "bolt.fill"),
    AppIconOption(key: "moon", label: "Луна", emoji: "🌙", systemName: "moon.stars.fill"),
    AppIconOption(key: "cat", label: "Кот", emoji: "🐱", systemName: "pawprint.fill"),
    AppIconOption(key: "heart", label: "Сердце", emoji: "💜", systemName: "heart.fill")
]

func appIconOption(_ key: String) -> AppIconOption {
    APP_ICONS.first(where: { $0.key == key }) ?? APP_ICONS[0]
}

struct Palette {
    let theme: AppTheme
    let bg: Color
    let chatBgTop: Color
    let chatBgBottom: Color
    let panel: Color
    let panel2: Color
    let fg: Color
    let muted: Color
    let line: Color
    let accent: Color
    let accent2: Color
    let onAccent: Color
    let own: Color
    let own2: Color
    let bubbleIn: Color
    let bubbleIn2: Color
    let bubbleInText: Color
    let bubbleOutText: Color
    let bubbleBorder: Color
    let ownBorder: Color
    let inputBg: Color
    let composerTop: Color
    let composerBottom: Color
    let dialogBg: Color
    let danger: Color
    let ok: Color
    let bubbleCorner: CGFloat
    let bubbleCornerSmall: CGFloat
    let glow: Bool

    var isDark: Bool { theme == .dark }
    var isAero: Bool { theme == .aero }

    /// Фон чата: в Aero — небо (насыщенно-голубое сверху к светлому горизонту).
    var chatBackground: [Color] {
        if theme == .aero {
            return [Color(hex: 0x2E8BE6), Color(hex: 0x69B8F0), Color(hex: 0xC9ECFF)]
        }
        return [chatBgTop, chatBgBottom]
    }

    /// Панель ввода: в Aero — «зелёная трава» с глянцевым бликом.
    var composerBackground: [Color] {
        if theme == .aero {
            return [Color(hex: 0xB2EF7E), Color(hex: 0x63C74C), Color(hex: 0x2E9A3A)]
        }
        return [composerTop, composerBottom]
    }

    /// Градиент своих пузырей.
    var ownBubbleColors: [Color] {
        if theme == .aero { return [Color.white.opacity(0.88), Color(hex: 0xBFE7FF).opacity(0.78)] }
        return [own, own2]
    }

    /// Градиент входящих пузырей.
    var inBubbleColors: [Color] {
        if theme == .aero { return [Color.white.opacity(0.84), Color(hex: 0xEAF7FF).opacity(0.72)] }
        return [bubbleIn, bubbleIn2]
    }

    /// Цвет текста пузыря.
    func bubbleTextColor(mine: Bool) -> Color {
        if theme == .aero { return Color(hex: 0x062F4A) }
        return mine ? bubbleOutText : bubbleInText
    }

    /// Цвет «подвала» пузыря (время, «изм.», счётчики).
    func bubbleFooterColor(mine: Bool) -> Color {
        if theme == .aero { return Color(hex: 0x245B7A) }
        return mine ? bubbleOutText.opacity(0.72) : muted
    }
}

func buildPalette(_ appearance: Appearance) -> Palette {
    let a = accentPreset(appearance.accent)
    switch appearance.theme {
    case .dark:
        return Palette(
            theme: .dark,
            bg: Color(hex: 0x0E1621), chatBgTop: Color(hex: 0x0E1621), chatBgBottom: Color(hex: 0x0B131C),
            panel: Color(hex: 0x17212B), panel2: Color(hex: 0x1F2C3A),
            fg: Color(hex: 0xE9EDF2), muted: Color(hex: 0x7F91A4), line: Color(hex: 0x223142),
            accent: a.darkA, accent2: a.darkB, onAccent: .white,
            own: a.darkOwn, own2: a.darkOwn2,
            bubbleIn: Color(hex: 0x1E2A3A), bubbleIn2: Color(hex: 0x182230),
            bubbleInText: Color(hex: 0xE9EDF2), bubbleOutText: .white,
            bubbleBorder: Color.white.opacity(0.06), ownBorder: Color.white.opacity(0.14),
            inputBg: Color(hex: 0x1B2634),
            composerTop: Color(hex: 0x0D131C), composerBottom: Color(hex: 0x0B1018),
            dialogBg: Color(hex: 0x141B27),
            danger: Color(hex: 0xF87171), ok: Color(hex: 0x34D399),
            bubbleCorner: 18, bubbleCornerSmall: 6, glow: false
        )
    case .light:
        return Palette(
            theme: .light,
            bg: Color(hex: 0xEEF2F8), chatBgTop: Color(hex: 0xF7F9FD), chatBgBottom: Color(hex: 0xE9EEF7),
            panel: .white, panel2: Color(hex: 0xEEF3FA),
            fg: Color(hex: 0x16202C), muted: Color(hex: 0x5B6B7D), line: Color(hex: 0xD8E1EE),
            accent: a.lightA, accent2: a.lightB, onAccent: .white,
            own: a.lightOwn, own2: a.lightOwn2,
            bubbleIn: .white, bubbleIn2: Color(hex: 0xF7FAFF),
            bubbleInText: Color(hex: 0x16202C), bubbleOutText: .white,
            bubbleBorder: Color(argb: 0x1A10203A), ownBorder: .clear,
            inputBg: .white,
            composerTop: Color(hex: 0xEEF2F8), composerBottom: Color(hex: 0xEEF2F8),
            dialogBg: .white,
            danger: Color(hex: 0xD94A4A), ok: Color(hex: 0x1F9D63),
            bubbleCorner: 18, bubbleCornerSmall: 6, glow: false
        )
    case .aero:
        // Frutiger Aero: светлые оттенки голубого, белого и зелёного
        // (небо, трава, глянцевые «стеклянные» поверхности и пузыри).
        return Palette(
            theme: .aero,
            bg: Color(hex: 0x4FA8EE), chatBgTop: Color(hex: 0x2E8BE6), chatBgBottom: Color(hex: 0xC9ECFF),
            panel: Color(hex: 0xF3FBFF), panel2: .white,
            fg: Color(hex: 0x062F4A), muted: Color(hex: 0x2E6382), line: Color(hex: 0xA2D6F2),
            accent: a.futA, accent2: a.futB, onAccent: .white,
            own: Color(hex: 0xBFE7FF), own2: Color(hex: 0xEAF7FF),
            bubbleIn: .white, bubbleIn2: Color(hex: 0xE1F4FF),
            bubbleInText: Color(hex: 0x062F4A), bubbleOutText: Color(hex: 0x062F4A),
            bubbleBorder: Color.white.opacity(0.9), ownBorder: Color.white.opacity(0.9),
            inputBg: .white,
            composerTop: Color(hex: 0x9BE86E), composerBottom: Color(hex: 0x3FAE3F),
            dialogBg: Color(hex: 0xF2FBFF),
            danger: Color(hex: 0xC63C3C), ok: Color(hex: 0x1B8A4B),
            bubbleCorner: 20, bubbleCornerSmall: 8, glow: true
        )
    }
}

// MARK: - Шрифты

func fontDesign(for key: String) -> Font.Design {
    switch key {
    case "rounded": return .rounded
    case "serif": return .serif
    case "mono": return .monospaced
    default: return .default
    }
}

func appFont(_ key: String, size: CGFloat, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: fontDesign(for: key))
}

struct FontOption: Identifiable, Equatable {
    let key: String
    let label: String
    var id: String { key }
}

let FONT_OPTIONS: [FontOption] = [
    FontOption(key: "system", label: "Системный"),
    FontOption(key: "rounded", label: "Округлый"),
    FontOption(key: "serif", label: "С засечками"),
    FontOption(key: "mono", label: "Моноширинный")
]

let STICKER_PLAY_ONCE_LABEL = "Анимированные стикеры проигрывать один раз"
