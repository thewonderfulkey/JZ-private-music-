import XCTest
@testable import JZCore

/// 助眠策略常量与布局（唯一数字源；D2/D6；G01）。
final class SleepPoliciesTests: XCTestCase {
    func testTimerChoicesAndFadePolicy() {
        XCTAssertEqual(SleepPolicies.timerChoices, [15, 30, 60, 90])
        XCTAssertEqual(SleepPolicies.customTimerRange, 1...720)
        XCTAssertEqual(SleepPolicies.fadeOutSeconds, 30)
        XCTAssertEqual(SleepPolicies.tickSeconds, 1.0 / 30.0, accuracy: 0.000_001)
        XCTAssertEqual(SleepPolicies.layerFadeStep, 1.0 / 15.0, accuracy: 0.000_001)
        // 30Hz × 15 拍 = 0.5s 包络（旧版 1/15 步进）
        XCTAssertEqual(SleepPolicies.tickSeconds * Double(1 / SleepPolicies.layerFadeStep),
                       0.5, accuracy: 0.000_001)
    }

    func testTimerChoicesAreOrderedAndInsideCustomRange() {
        XCTAssertEqual(SleepPolicies.timerChoices, SleepPolicies.timerChoices.sorted())
        XCTAssertEqual(Set(SleepPolicies.timerChoices).count, SleepPolicies.timerChoices.count)
        for minutes in SleepPolicies.timerChoices {
            XCTAssertTrue(SleepPolicies.customTimerRange.contains(minutes), "minutes=\(minutes)")
        }
        XCTAssertFalse(SleepPolicies.customTimerRange.contains(0))
        XCTAssertFalse(SleepPolicies.customTimerRange.contains(721))
    }

    func testDefaultLevelIs07AndRange0To1() {
        XCTAssertEqual(SleepPolicies.defaultLayerVolume, 0.7, accuracy: 0.0001)
        XCTAssertEqual(SleepPolicies.layerVolumeRange.lowerBound, 0)
        XCTAssertEqual(SleepPolicies.layerVolumeRange.upperBound, 1)
        XCTAssertEqual(SleepMixRule.defaultLevel, SleepPolicies.defaultLayerVolume)
    }

    func testCacheLimitConst() {
        XCTAssertEqual(SleepPolicies.cacheMaxBytes, 200 * 1024 * 1024)
        XCTAssertEqual(SleepPolicies.cacheMaxBytes, 209_715_200)
        XCTAssertEqual(SleepPolicies.maxAssetBytes, 200 * 1024 * 1024)
        XCTAssertEqual(SleepPolicies.maxAssetBytes, 209_715_200)
        // 单文件上限 ≥ 缓存上限：缓存里的单个文件不会必然超过缓存预算
        XCTAssertGreaterThanOrEqual(SleepPolicies.maxAssetBytes, SleepPolicies.cacheMaxBytes)
    }

    func testFolderNamesAndPresetsPath() {
        XCTAssertEqual(SleepPolicies.downloadFolderName, "SleepSounds")
        XCTAssertEqual(SleepPolicies.cacheFolderName, "SleepSounds")
        XCTAssertEqual(SleepPolicies.presetsPath, "Data/SleepPresets.json")
        XCTAssertFalse(SleepPolicies.presetsPath.hasPrefix("/"))
        XCTAssertFalse(SleepPolicies.presetsPath.contains("Documents/"))
        XCTAssertFalse(SleepPolicies.presetsPath.contains("sleep.customPresets.v1"))
    }

    func testLegacyLayoutUsesSleepFolderNames() {
        XCTAssertEqual(LegacyLayout.sleepLibraryDir, "Library/Application Support/SleepSounds")
        XCTAssertEqual(LegacyLayout.sleepCacheDir, "Library/Caches/SleepSounds")
        XCTAssertTrue(LegacyLayout.sleepLibraryDir.hasSuffix(SleepPolicies.downloadFolderName))
        XCTAssertTrue(LegacyLayout.sleepCacheDir.hasSuffix(SleepPolicies.cacheFolderName))
        XCTAssertFalse(LegacyLayout.sleepLibraryDir.contains("Documents/"))
        XCTAssertFalse(LegacyLayout.sleepCacheDir.contains("Documents/"))
        // 不污染音乐下载 / 播放缓存目录
        XCTAssertNotEqual(LegacyLayout.sleepLibraryDir, LegacyLayout.downloadMusicDir)
        XCTAssertNotEqual(LegacyLayout.sleepCacheDir, LegacyLayout.playbackCacheDir)
    }

    func testPlayableExtensionsMatchStreamPolicies() {
        let expected = Set(StreamPolicies.playableContainers.map(\.fileExtension))
        XCTAssertEqual(SleepPolicies.playableExtensions, expected)
        XCTAssertEqual(SleepPolicies.playableExtensions.count, StreamPolicies.playableContainers.count)
        XCTAssertTrue(SleepPolicies.playableExtensions.isSuperset(of: ["mp3", "wav"]))
        XCTAssertTrue(StreamPolicies.playableContainers.contains(.mp3))
        XCTAssertTrue(StreamPolicies.playableContainers.contains(.wav))
        XCTAssertFalse(SleepPolicies.playableExtensions.contains("mgg"))
        XCTAssertFalse(SleepPolicies.playableExtensions.contains("mp4"))
        XCTAssertFalse(SleepPolicies.playableExtensions.contains(""))
    }

    func testAssetBudgetUsesTimeBudget() {
        XCTAssertEqual(TimeBudget.sleepAsset, .seconds(30))
        XCTAssertEqual(TimeBudget.sleepAsset.timeInterval, 30, accuracy: 0.000_001)
    }
}
