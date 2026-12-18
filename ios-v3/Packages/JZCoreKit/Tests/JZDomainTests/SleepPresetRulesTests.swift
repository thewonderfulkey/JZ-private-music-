import XCTest
import JZCore
@testable import JZDomain

/// 自定义组合纯规则（S3-4 / FR-SLEEP-003）：trim / 空名默认 / 空 mix 拒绝 / 同名覆盖置顶 / 新项在前 / 删除 / caption。
final class SleepPresetRulesTests: XCTestCase {
    private let names = SleepFixtures.soundNames

    func testCaptionJoinsKnownSoundNamesInMixOrder() {
        let mix = SleepFixtures.mix([("heavy-rain", 0.7), ("thunder", 0.25), ("rain-on-window", 0.45)])
        XCTAssertEqual(SleepPresetRules.caption(mix: mix, soundNames: names),
                       "大雨 + 雷声 + 雨打窗")
    }

    func testCaptionFallsBackToLayerCountWhenAllNamesMissing() {
        let mix = SleepFixtures.mix([("heavy-rain", 0.7), ("thunder", 0.25)])
        XCTAssertEqual(SleepPresetRules.caption(mix: mix, soundNames: [:]), "2 层")
        XCTAssertEqual(SleepPresetRules.caption(mix: [], soundNames: names), "0 层")
    }

    func testCaptionSkipsUnknownNamesButKeepsKnownOnes() {
        let mix = SleepFixtures.mix([("heavy-rain", 0.7), ("not-a-sound", 0.3), ("thunder", 0.2)])
        XCTAssertEqual(SleepPresetRules.caption(mix: mix, soundNames: names), "大雨 + 雷声")
    }

    func testUpsertTrimsName() {
        let mix = SleepFixtures.mix([("heavy-rain", 0.7)])
        let result = SleepPresetRules.upsert(name: "  雨夜加长版 \n", mix: mix, id: "p1",
                                             existing: [], soundNames: names)
        XCTAssertEqual(result?.count, 1)
        XCTAssertEqual(result?.first?.name, "雨夜加长版")
        XCTAssertEqual(result?.first?.id, "p1")
        XCTAssertEqual(result?.first?.caption, "大雨")
        XCTAssertEqual(result?.first?.mix, mix)
        XCTAssertEqual(result?.first?.isCustom, true)
    }

    func testUpsertEmptyNameUsesDefaultPresetName() {
        let mix = SleepFixtures.mix([("waves", 0.8)])
        let result = SleepPresetRules.upsert(name: "   \n\t ", mix: mix, id: "p1",
                                             existing: [], soundNames: names)
        XCTAssertEqual(result?.first?.name, SleepCopy.defaultPresetName)
        XCTAssertEqual(result?.first?.name, "我的组合")
    }

    func testUpsertRejectsEmptyMix() {
        XCTAssertNil(SleepPresetRules.upsert(name: "空的", mix: [], id: "p1",
                                             existing: [], soundNames: names))
        let existing = [SleepFixtures.customPreset("old", name: "旧", mix: SleepFixtures.mix([("river", 0.5)]))]
        XCTAssertNil(SleepPresetRules.upsert(name: "旧", mix: [], id: "p2",
                                             existing: existing, soundNames: names))
    }

    func testUpsertNewItemGoesFirst() {
        let a = SleepFixtures.customPreset("a", name: "A", mix: SleepFixtures.mix([("river", 0.5)]))
        let b = SleepFixtures.customPreset("b", name: "B", mix: SleepFixtures.mix([("waves", 0.6)]))
        let result = SleepPresetRules.upsert(name: "C", mix: SleepFixtures.mix([("wind", 0.4)]),
                                             id: "c", existing: [a, b], soundNames: names)
        XCTAssertEqual(result?.map(\.id), ["c", "a", "b"])
        XCTAssertEqual(result?.map(\.name), ["C", "A", "B"])
    }

    func testUpsertSameNameOverwritesAndMovesToFront() {
        let a = SleepFixtures.customPreset("a", name: "A", mix: SleepFixtures.mix([("river", 0.5)]))
        let old = SleepFixtures.customPreset("old", name: "  雨夜  ", mix: SleepFixtures.mix([("river", 0.2)]))
        let b = SleepFixtures.customPreset("b", name: "B", mix: SleepFixtures.mix([("waves", 0.6)]))
        let mix = SleepFixtures.mix([("heavy-rain", 0.7), ("thunder", 0.25)])
        let result = SleepPresetRules.upsert(name: "雨夜", mix: mix, id: "new",
                                             existing: [a, old, b], soundNames: names)
        XCTAssertEqual(result?.map(\.id), ["new", "a", "b"])
        XCTAssertEqual(result?.first?.name, "雨夜")
        XCTAssertEqual(result?.first?.caption, "大雨 + 雷声")
        XCTAssertEqual(result?.first?.mix, mix)
        XCTAssertEqual(result?.first?.isCustom, true)
        // 同名旧项被移除（不保留旧 id / 旧 mix）。
        XCTAssertFalse(result?.contains { $0.id == "old" } ?? true)
        // 其余自定义顺序不变。
        XCTAssertEqual(result?.dropFirst().map(\.id), ["a", "b"])
    }

    func testUpsertOverwriteMatchesTrimmedExistingName() {
        let old = SleepFixtures.customPreset("old", name: " 夜 ", mix: SleepFixtures.mix([("river", 0.2)]))
        let result = SleepPresetRules.upsert(name: "夜", mix: SleepFixtures.mix([("wind", 0.5)]),
                                             id: "new", existing: [old], soundNames: names)
        XCTAssertEqual(result?.map(\.id), ["new"])
    }

    func testRemoveFiltersByID() {
        let a = SleepFixtures.customPreset("a", name: "A", mix: SleepFixtures.mix([("river", 0.5)]))
        let b = SleepFixtures.customPreset("b", name: "B", mix: SleepFixtures.mix([("waves", 0.6)]))
        XCTAssertEqual(SleepPresetRules.remove("a", from: [a, b]).map(\.id), ["b"])
        XCTAssertEqual(SleepPresetRules.remove("missing", from: [a, b]).map(\.id), ["a", "b"])
        XCTAssertTrue(SleepPresetRules.remove("a", from: []).isEmpty)
        // 内置 id 不在自定义列表里 → 原样返回（删内置为空操作）。
        XCTAssertEqual(SleepPresetRules.remove("rainy-night", from: [a, b]).map(\.id), ["a", "b"])
    }

    func testCustomOnlyDropsBuiltInsEmptyMixAndDuplicatesAndForcesCustom() {
        let builtIn = SleepCatalog.builtInPresets[0] // rainy-night（isCustom=false）
        let asCustom = SleepPreset(id: "custom-1", name: "一", caption: "c",
                                   mix: SleepFixtures.mix([("river", 0.5)]), isCustom: false)
        let empty = SleepPreset(id: "empty", name: "空", caption: "",
                                mix: [], isCustom: true)
        let duplicate = SleepPreset(id: "custom-1", name: "重复", caption: "c",
                                    mix: SleepFixtures.mix([("waves", 0.5)]), isCustom: true)
        // 内置 id 被改名伪装成自定义也不允许落盘/展示为自定义。
        let disguisedBuiltIn = SleepPreset(id: "rainy-night", name: "伪雨天", caption: "x",
                                           mix: SleepFixtures.mix([("heavy-rain", 0.7)]), isCustom: true)
        let result = SleepPresetRules.customOnly([builtIn, asCustom, empty, duplicate, disguisedBuiltIn])
        XCTAssertEqual(result.map(\.id), ["custom-1"])
        XCTAssertEqual(result.first?.name, "一")
        XCTAssertEqual(result.first?.isCustom, true, "isCustom 必须强制为 true（不信输入标记）")
        XCTAssertEqual(result.first?.mix, asCustom.mix)
    }
}
