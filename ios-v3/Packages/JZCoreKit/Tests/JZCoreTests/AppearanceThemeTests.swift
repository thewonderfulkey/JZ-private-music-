import XCTest
@testable import JZCore

final class AppearanceThemeTests: XCTestCase {
    func testAppearanceModeRawValuesMatchSettingsPolicies() {
        XCTAssertEqual(AppearanceMode.allCases.map(\.rawValue),
                       SettingsPolicies.appearanceValues)
        for mode in AppearanceMode.allCases {
            XCTAssertEqual(AppearanceMode(rawValue: mode.rawValue), mode)
        }
    }

    func testAppearanceDefaultIsSystemMode() {
        XCTAssertEqual(SettingsPolicies.defaultValue(for: .appearance),
                       .string(AppearanceMode.system.rawValue))
    }

    func testPaletteMappingFollowsModeAndSystem() {
        XCTAssertEqual(AppearanceTheme.palette(for: .system, systemIsDark: false),
                       AppearanceTheme.light)
        XCTAssertEqual(AppearanceTheme.palette(for: .system, systemIsDark: true),
                       AppearanceTheme.dark)
        XCTAssertEqual(AppearanceTheme.palette(for: .light, systemIsDark: true),
                       AppearanceTheme.light)
        XCTAssertEqual(AppearanceTheme.palette(for: .dark, systemIsDark: false),
                       AppearanceTheme.dark)
    }

    func testLightPaletteMatchesPaperInkVermilionTokens() {
        let palette = AppearanceTheme.light
        // 旧版实际 / D-12 / NFR-UI-005：纸 #FAF8F3、浮纸 #FFFDF8、朱砂 #B03A2E、墨 #2E2A24、弱字 #746C60。
        XCTAssertEqual(palette.background, AppearanceColor(red: 0.980, green: 0.973, blue: 0.953))
        XCTAssertEqual(palette.surface, AppearanceColor(red: 1.000, green: 0.992, blue: 0.973))
        XCTAssertEqual(palette.primaryText, AppearanceColor(red: 0.180, green: 0.165, blue: 0.141))
        XCTAssertEqual(palette.secondaryText, AppearanceColor(red: 0.455, green: 0.424, blue: 0.376))
        XCTAssertEqual(palette.accent, AppearanceColor(red: 0.690, green: 0.227, blue: 0.180))
        XCTAssertEqual(palette.accentFill, AppearanceColor(red: 0.690, green: 0.227, blue: 0.180))
        XCTAssertEqual(palette.onAccent, AppearanceColor(red: 1, green: 1, blue: 1))
    }

    func testLightPaletteIsNotTeal() {
        // 防回退：浅色主色必须是朱砂（红 > 绿），不能再回到青绿（绿 > 红）。
        let accent = AppearanceTheme.light.accent
        XCTAssertGreaterThan(accent.red, accent.green, "浅色主色应是朱砂，不能是青绿")
        XCTAssertGreaterThan(accent.red, accent.blue, "浅色主色应是朱砂，不能是青绿")
    }

    func testLightPaletteMeetsContrastThresholds() {
        let palette = AppearanceTheme.light
        assertBodyContrast(palette.primaryText, on: palette.background, "浅色 primary/bg")
        assertBodyContrast(palette.primaryText, on: palette.surface, "浅色 primary/surface")
        assertBodyContrast(palette.secondaryText, on: palette.background, "浅色 secondary/bg")
        assertBodyContrast(palette.secondaryText, on: palette.surface, "浅色 secondary/surface")
        assertAccentContrast(palette.accent, on: palette.background, "浅色 accent/bg")
        assertAccentContrast(palette.accent, on: palette.surface, "浅色 accent/surface")
        assertOnAccentContrast(palette.onAccent, on: palette.accentFill, "浅色 onAccent/accentFill")
    }

    func testDarkPaletteMatchesPaperInkVermilionTokens() {
        let palette = AppearanceTheme.dark
        XCTAssertEqual(palette.background, AppearanceColor(red: 0.055, green: 0.051, blue: 0.043))
        XCTAssertEqual(palette.surface, AppearanceColor(red: 0.106, green: 0.098, blue: 0.086))
        XCTAssertEqual(palette.primaryText, AppearanceColor(red: 0.949, green: 0.933, blue: 0.902))
        XCTAssertEqual(palette.secondaryText, AppearanceColor(red: 0.718, green: 0.690, blue: 0.643))
        XCTAssertEqual(palette.accent, AppearanceColor(red: 1.0, green: 0.541, blue: 0.463))
        XCTAssertEqual(palette.accentFill, AppearanceColor(red: 1.0, green: 0.541, blue: 0.463))
        XCTAssertEqual(palette.onAccent, AppearanceColor(red: 0.106, green: 0.098, blue: 0.086))
    }

    func testDarkPaletteMeetsContrastThresholds() {
        let palette = AppearanceTheme.dark
        assertBodyContrast(palette.primaryText, on: palette.background, "暗色 primary/bg")
        assertBodyContrast(palette.primaryText, on: palette.surface, "暗色 primary/surface")
        assertBodyContrast(palette.secondaryText, on: palette.background, "暗色 secondary/bg")
        assertBodyContrast(palette.secondaryText, on: palette.surface, "暗色 secondary/surface")
        assertAccentContrast(palette.accent, on: palette.background, "暗色 accent/bg")
        assertAccentContrast(palette.accent, on: palette.surface, "暗色 accent/surface")
        assertOnAccentContrast(palette.onAccent, on: palette.accentFill, "暗色 onAccent/accentFill")
    }

    func testContrastRatioBoundaries() {
        let black = AppearanceColor(red: 0, green: 0, blue: 0)
        let white = AppearanceColor(red: 1, green: 1, blue: 1)
        XCTAssertEqual(AppearanceTheme.relativeLuminance(black), 0, accuracy: 1e-12)
        XCTAssertEqual(AppearanceTheme.relativeLuminance(white), 1, accuracy: 1e-12)
        XCTAssertEqual(AppearanceTheme.contrastRatio(black, white), 21, accuracy: 1e-9)
        XCTAssertEqual(AppearanceTheme.contrastRatio(white, black), 21, accuracy: 1e-9)
        XCTAssertEqual(AppearanceTheme.contrastRatio(white, white), 1, accuracy: 1e-12)
    }

    func testThresholdConstantsMatchRequirement() {
        XCTAssertEqual(AppearanceTheme.minimumBodyContrast, 4.5)
        XCTAssertEqual(AppearanceTheme.minimumAccentContrast, 3.0)
        XCTAssertEqual(AppearanceTheme.minimumOnAccentContrast, 4.5)
    }

    private func assertBodyContrast(_ foreground: AppearanceColor, on background: AppearanceColor, _ label: String) {
        let ratio = AppearanceTheme.contrastRatio(foreground, background)
        XCTAssertGreaterThanOrEqual(ratio, AppearanceTheme.minimumBodyContrast,
                                    "\(label) 对比度 \(ratio) 低于 \(AppearanceTheme.minimumBodyContrast)")
    }

    private func assertAccentContrast(_ foreground: AppearanceColor, on background: AppearanceColor, _ label: String) {
        let ratio = AppearanceTheme.contrastRatio(foreground, background)
        XCTAssertGreaterThanOrEqual(ratio, AppearanceTheme.minimumAccentContrast,
                                    "\(label) 对比度 \(ratio) 低于 \(AppearanceTheme.minimumAccentContrast)")
    }

    private func assertOnAccentContrast(_ foreground: AppearanceColor, on background: AppearanceColor,
                                        _ label: String) {
        let ratio = AppearanceTheme.contrastRatio(foreground, background)
        XCTAssertGreaterThanOrEqual(ratio, AppearanceTheme.minimumOnAccentContrast,
                                    "\(label) 对比度 \(ratio) 低于 \(AppearanceTheme.minimumOnAccentContrast)")
    }
}
