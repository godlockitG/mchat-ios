import XCTest
import SwiftUI
@testable import MChat

final class ThemeTests: XCTestCase {
    func testThreeThemesWithRussianLabels() {
        XCTAssertEqual(AppTheme.allCases.count, 3)
        XCTAssertEqual(AppTheme.allCases.map { $0.label }, ["Светлая", "Тёмная", "Frutiger Aero"])
    }

    func testSixAccentsAndSevenIcons() {
        XCTAssertEqual(ACCENT_PRESETS.count, 6)
        XCTAssertEqual(ACCENT_PRESETS.map { $0.key }, ["default", "blue", "emerald", "sunset", "rose", "mono"])
        XCTAssertEqual(ACCENT_PRESETS.map { $0.label }, ["Стандарт", "Голубой", "Изумруд", "Закат", "Роза", "Графит"])
        XCTAssertEqual(APP_ICONS.count, 7)
        XCTAssertEqual(APP_ICONS.map { $0.key }, ["default", "chat", "rocket", "bolt", "moon", "cat", "heart"])
    }

    func testDarkPaletteMatchesAndroid() {
        let p = buildPalette(Appearance(theme: .dark))
        XCTAssertEqual(p.bg, Color(hex: 0x0E1621))
        XCTAssertEqual(p.chatBgBottom, Color(hex: 0x0B131C))
        XCTAssertEqual(p.panel, Color(hex: 0x17212B))
        XCTAssertEqual(p.panel2, Color(hex: 0x1F2C3A))
        XCTAssertEqual(p.fg, Color(hex: 0xE9EDF2))
        XCTAssertEqual(p.muted, Color(hex: 0x7F91A4))
        XCTAssertEqual(p.line, Color(hex: 0x223142))
        XCTAssertEqual(p.bubbleIn, Color(hex: 0x1E2A3A))
        XCTAssertEqual(p.inputBg, Color(hex: 0x1B2634))
        XCTAssertEqual(p.danger, Color(hex: 0xF87171))
        XCTAssertEqual(p.ok, Color(hex: 0x34D399))
        XCTAssertEqual(p.bubbleCorner, 18)
        XCTAssertEqual(p.bubbleCornerSmall, 6)
        XCTAssertTrue(p.isDark)
        XCTAssertFalse(p.glow)
        XCTAssertEqual(p.chatBackground.count, 2)
    }

    func testLightPaletteMatchesAndroid() {
        let p = buildPalette(Appearance(theme: .light))
        XCTAssertEqual(p.bg, Color(hex: 0xEEF2F8))
        XCTAssertEqual(p.chatBgTop, Color(hex: 0xF7F9FD))
        XCTAssertEqual(p.chatBgBottom, Color(hex: 0xE9EEF7))
        XCTAssertEqual(p.fg, Color(hex: 0x16202C))
        XCTAssertEqual(p.muted, Color(hex: 0x5B6B7D))
        XCTAssertEqual(p.line, Color(hex: 0xD8E1EE))
        XCTAssertEqual(p.bubbleInText, Color(hex: 0x16202C))
        XCTAssertEqual(p.danger, Color(hex: 0xD94A4A))
        XCTAssertEqual(p.ok, Color(hex: 0x1F9D63))
        XCTAssertEqual(p.bubbleBorder, Color(argb: 0x1A10203A))
        XCTAssertFalse(p.isDark)
        XCTAssertFalse(p.isAero)
    }

    func testAeroPaletteMatchesAndroid() {
        let p = buildPalette(Appearance(theme: .aero))
        XCTAssertTrue(p.isAero)
        XCTAssertTrue(p.glow)
        XCTAssertEqual(p.bg, Color(hex: 0x4FA8EE))
        XCTAssertEqual(p.chatBgTop, Color(hex: 0x2E8BE6))
        XCTAssertEqual(p.chatBgBottom, Color(hex: 0xC9ECFF))
        XCTAssertEqual(p.panel, Color(hex: 0xF3FBFF))
        XCTAssertEqual(p.fg, Color(hex: 0x062F4A))
        XCTAssertEqual(p.own, Color(hex: 0xBFE7FF))
        XCTAssertEqual(p.own2, Color(hex: 0xEAF7FF))
        XCTAssertEqual(p.composerTop, Color(hex: 0x9BE86E))
        XCTAssertEqual(p.composerBottom, Color(hex: 0x3FAE3F))
        XCTAssertEqual(p.bubbleCorner, 20)
        XCTAssertEqual(p.bubbleCornerSmall, 8)
        XCTAssertEqual(p.chatBackground, [Color(hex: 0x2E8BE6), Color(hex: 0x69B8F0), Color(hex: 0xC9ECFF)])
        XCTAssertEqual(p.composerBackground, [Color(hex: 0xB2EF7E), Color(hex: 0x63C74C), Color(hex: 0x2E9A3A)])
        XCTAssertEqual(p.bubbleTextColor(mine: true), Color(hex: 0x062F4A))
    }

    func testAccentPresetsApplyToEachTheme() {
        for preset in ACCENT_PRESETS {
            let dark = buildPalette(Appearance(theme: .dark, accent: preset.key))
            XCTAssertEqual(dark.accent, preset.darkA)
            XCTAssertEqual(dark.accent2, preset.darkB)
            XCTAssertEqual(dark.own, preset.darkOwn)
            XCTAssertEqual(dark.own2, preset.darkOwn2)
            let light = buildPalette(Appearance(theme: .light, accent: preset.key))
            XCTAssertEqual(light.accent, preset.lightA)
            XCTAssertEqual(light.own, preset.lightOwn)
            let aero = buildPalette(Appearance(theme: .aero, accent: preset.key))
            XCTAssertEqual(aero.accent, preset.futA)
            XCTAssertEqual(aero.accent2, preset.futB)
        }
    }

    func testUnknownKeysFallBackToDefault() {
        XCTAssertEqual(accentPreset("unknown").key, "default")
        XCTAssertEqual(appIconOption("unknown").key, "default")
        let p = buildPalette(Appearance(theme: .dark, accent: "unknown"))
        XCTAssertEqual(p.accent, ACCENT_PRESETS[0].darkA)
    }

    func testFonts() {
        XCTAssertEqual(fontDesign(for: "rounded"), .rounded)
        XCTAssertEqual(fontDesign(for: "serif"), .serif)
        XCTAssertEqual(fontDesign(for: "mono"), .monospaced)
        XCTAssertEqual(fontDesign(for: "system"), .default)
        XCTAssertEqual(FONT_OPTIONS.count, 4)
    }

    func testTextSizeClampedInStore() {
        let old = Prefs.textSize
        defer { Prefs.textSize = old }
        Prefs.textSize = 999
        XCTAssertEqual(Prefs.textSize, 30)
        Prefs.textSize = 1
        XCTAssertEqual(Prefs.textSize, 12)
        Prefs.textSize = 17.5
        XCTAssertEqual(Prefs.textSize, 17.5)
    }

    func testDefaultAccentColorsFromAndroid() {
        let a = accentPreset("default")
        XCTAssertEqual(a.darkA, Color(hex: 0x6B8CFF))
        XCTAssertEqual(a.darkB, Color(hex: 0xA78BFA))
        XCTAssertEqual(a.lightA, Color(hex: 0x3F6FE8))
        XCTAssertEqual(a.futA, Color(hex: 0x0B78B8))
        XCTAssertEqual(a.futB, Color(hex: 0x16763A))
    }
}
