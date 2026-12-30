import XCTest
import JZCore
@testable import JZDomain

/// 冻结目录回归（S3-2 / FR-SLEEP-002/003）：84 条静态环境音 / 9 分类（8 旧 + T80 钢琴）/ 旧顺序 /
/// 81 mp3 + 3 wav / 6 套内置组合。只读事实；不改目录、不联网。
final class SleepCatalogTests: XCTestCase {
    private let expectedCategoryOrder: [SleepCategoryID] = [
        .nature, .rain, .animals, .things, .places, .transport, .urban, .noise, .piano,
    ]
    private let expectedCategoryNames = ["自然", "雨", "动物", "器物", "场所", "交通", "城市", "噪声", "钢琴"]
    private let expectedCounts: [SleepCategoryID: Int] = [
        .nature: 12, .rain: 8, .animals: 16, .things: 16,
        .places: 16, .transport: 6, .urban: 7, .noise: 3, .piano: 0,
    ]

    func testCatalogHas84SoundsAcross9CategoriesInOldOrder() {
        XCTAssertEqual(SleepCatalog.categories.map(\.id), expectedCategoryOrder)
        XCTAssertEqual(SleepCatalog.categories.map(\.name), expectedCategoryNames)
        XCTAssertTrue(SleepCatalog.categories.allSatisfy { !$0.symbol.isEmpty })
        XCTAssertEqual(SleepCatalog.categories.count, 9)
        XCTAssertEqual(SleepCatalog.all.count, 84)
        XCTAssertTrue(SleepCatalog.sounds(in: .piano).isEmpty,
                      "钢琴是在线层，不占 84 条静态环境音目录")

        // 全量顺序 = 分类顺序逐段排列（旧版胶囊顺序 → 卡片顺序）。
        var expectedOrder: [SleepCategoryID] = []
        for category in expectedCategoryOrder {
            let count = expectedCounts[category] ?? 0
            expectedOrder.append(contentsOf: Array(repeating: category, count: count))
        }
        XCTAssertEqual(SleepCatalog.all.map(\.category), expectedOrder)
    }

    func testCategoryCountsMatchLegacyCatalog() {
        for category in expectedCategoryOrder {
            let expected = expectedCounts[category] ?? 0
            XCTAssertEqual(SleepCatalog.sounds(in: category).count, expected, "分类 \(category.rawValue) 数量不符")
            XCTAssertEqual(SleepCatalog.sounds(in: category).map { $0.id },
                           SleepCatalog.all.filter { $0.category == category }.map { $0.id },
                           "sounds(in:) 顺序应与目录一致")
        }
        // 抽查旧目录锚点（顺序/名字/英文名）。
        let rain = SleepCatalog.sounds(in: .rain)
        XCTAssertEqual(rain.first?.id, "light-rain")
        XCTAssertEqual(rain.map(\.id), [
            "light-rain", "heavy-rain", "thunder", "rain-on-window",
            "rain-on-car-roof", "rain-on-umbrella", "rain-on-tent", "rain-on-leaves",
        ])
        XCTAssertEqual(SleepCatalog.find("heavy-rain")?.name, "大雨")
        XCTAssertEqual(SleepCatalog.find("heavy-rain")?.english, "Heavy Rain")
        let noise = SleepCatalog.sounds(in: .noise)
        XCTAssertEqual(noise.map(\.id), ["white-noise", "pink-noise", "brown-noise"])
    }

    func testAllSoundIDsUniqueURLSafeAndExtensionMatchesPath() {
        var ids: Set<SleepSoundID> = []
        var extensions: [String: Int] = [:]
        for sound in SleepCatalog.all {
            let inserted = ids.insert(sound.id).inserted
            XCTAssertTrue(inserted, "重复 id: \(sound.id.rawValue)")
            let id = sound.id.rawValue
            XCTAssertFalse(id.isEmpty)
            let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
            XCTAssertEqual(id.unicodeScalars.filter { !allowed.contains($0) }.count, 0,
                           "id 只允许小写字母/数字/连字符: \(id)")
            XCTAssertTrue(sound.path.hasPrefix("/sounds/\(sound.category.rawValue)/"),
                          "path 应按分类归档: \(sound.path)")
            XCTAssertTrue(sound.path.hasSuffix("/\(id).\(sound.fileExtension)"),
                          "path 文件名应与 id + 扩展名一致: \(sound.path)")
            XCTAssertEqual(sound.path.components(separatedBy: "/").count, 4,
                           "path 形状应为 /sounds/<category>/<id>.<ext>: \(sound.path)")
            XCTAssertTrue(["mp3", "wav"].contains(sound.fileExtension),
                          "扩展名只应 mp3/wav: \(sound.fileExtension)")
            extensions[sound.fileExtension, default: 0] += 1
            XCTAssertFalse(sound.name.isEmpty, "缺中文名: \(id)")
            XCTAssertFalse(sound.english.isEmpty, "缺英文名: \(id)")
            XCTAssertFalse(sound.symbol.isEmpty, "缺图标: \(id)")
        }
        XCTAssertEqual(SleepCatalog.all.count, 84)
        XCTAssertEqual(extensions["mp3"], 81)
        XCTAssertEqual(extensions["wav"], 3)
        // 3 条 wav = 噪声三兄弟（旧目录唯一 wav）。
        let wavIDs = SleepCatalog.all.filter { $0.fileExtension == "wav" }.map { $0.id }
        XCTAssertEqual(wavIDs.sorted { $0.rawValue < $1.rawValue },
                       ["brown-noise", "pink-noise", "white-noise"])
        XCTAssertEqual(wavIDs, ["white-noise", "pink-noise", "brown-noise"])
    }

    func testPathsAreRelativeAndCarryNoHost() {
        // 目录只放相对 path；完整 URL 只由 SleepSourceAdapter 生成（D1 / G26 R2）。
        for sound in SleepCatalog.all {
            XCTAssertTrue(sound.path.hasPrefix("/sounds/"), "path 必须是相对源路径: \(sound.path)")
            XCTAssertFalse(sound.path.contains("://"), "path 不得带 scheme: \(sound.path)")
            XCTAssertFalse(sound.path.lowercased().contains("http"), "path 不得带域名/协议: \(sound.path)")
            XCTAssertFalse(sound.path.contains("moodist"), "目录不得出现源域名: \(sound.path)")
            XCTAssertFalse(sound.path.contains(".."), "path 不得含上级跳转: \(sound.path)")
        }
    }

    func testLookupAndCategoryHelpers() {
        for sound in SleepCatalog.all {
            XCTAssertEqual(SleepCatalog.find(sound.id), sound)
        }
        XCTAssertNil(SleepCatalog.find("not-a-sound"))
        XCTAssertEqual(SleepCatalog.category(.nature)?.name, "自然")
        XCTAssertEqual(SleepCatalog.categories.count, SleepCategoryID.allCases.count)
        XCTAssertEqual(SleepCatalog.categories.map(\.id), SleepCategoryID.allCases)
    }

    func testBuiltInPresetsAreSixValidMixes() {
        let presets = SleepCatalog.builtInPresets
        XCTAssertEqual(presets.count, 6)
        XCTAssertEqual(presets.map(\.id), [
            "rainy-night", "seaside", "forest-night", "fireplace", "journey", "deep-sleep",
        ])
        XCTAssertEqual(presets.map(\.name), ["雨夜", "海边", "森林夜", "壁炉", "旅途", "深睡"])
        XCTAssertEqual(presets.map(\.caption), [
            "大雨 + 远雷 + 窗上的雨",
            "浪 + 风 + 远处海鸥",
            "虫鸣 + 树梢风 + 猫头鹰",
            "柴火 + 窗外风",
            "车厢 + 车窗上的雨",
            "棕噪铺底 + 帐篷雨",
        ])
        let expectedMixes: [SleepPresetID: [(String, Float)]] = [
            "rainy-night": [("heavy-rain", 0.70), ("thunder", 0.25), ("rain-on-window", 0.45)],
            "seaside": [("waves", 0.80), ("wind", 0.30), ("seagulls", 0.12)],
            "forest-night": [("crickets", 0.60), ("wind-in-trees", 0.45), ("owl", 0.18)],
            "fireplace": [("campfire", 0.80), ("howling-wind", 0.20)],
            "journey": [("train", 0.70), ("rain-on-window", 0.35)],
            "deep-sleep": [("brown-noise", 0.55), ("rain-on-tent", 0.40), ("campfire", 0.15)],
        ]
        for preset in presets {
            XCTAssertFalse(preset.isCustom, "内置组合必须 isCustom=false: \(preset.id.rawValue)")
            XCTAssertFalse(preset.name.isEmpty)
            XCTAssertFalse(preset.caption.isEmpty)
            XCTAssertFalse(preset.mix.isEmpty)
            XCTAssertEqual(Set(preset.mix.map(\.soundID)).count, preset.mix.count, "同组合内不得重复层")
            let expected = expectedMixes[preset.id] ?? []
            XCTAssertEqual(preset.mix.map { $0.soundID.rawValue }, expected.map { $0.0 },
                           "mix 顺序/成员不符: \(preset.id.rawValue)")
            for (index, item) in preset.mix.enumerated() {
                XCTAssertNotNil(SleepCatalog.find(item.soundID), "组合引用未知声音: \(item.soundID.rawValue)")
                XCTAssertEqual(item.volume, expected[index].1, accuracy: 0.0001,
                               "音量不符: \(preset.id.rawValue)/\(item.soundID.rawValue)")
                XCTAssertTrue(SleepPolicies.layerVolumeRange.contains(item.volume))
            }
        }
        // 内置 id 与目录内声音 id 不冲突（preset 与 sound 的 id 空间分离）。
        let soundIDs = Set(SleepCatalog.all.map(\.id.rawValue))
        XCTAssertTrue(presets.allSatisfy { !soundIDs.contains($0.id.rawValue) })
    }
}
