import XCTest
@testable import JZCore

final class SettingsPoliciesTests: XCTestCase {
    // MARK: - 步进常量（S4-3 / S4-4 / S4-8）

    func testStepConstants() {
        XCTAssertEqual(SettingsPolicies.lyricsCacheLimitStep, 50)
        XCTAssertEqual(SettingsPolicies.playbackCacheLimitStep, 5)
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareStep, 0.05, accuracy: 1e-12)
        XCTAssertEqual(SettingsPolicies.familiarityMinPer, 2)
        XCTAssertEqual(SettingsPolicies.recognizeSecondsChoices, [12, 15, 20])
        XCTAssertEqual(SettingsPolicies.lyricsCacheLimitRange, 50...1000)
        XCTAssertEqual(SettingsPolicies.playbackCacheLimitRange, 5...300)
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareRange, 0.0...0.6)
    }

    func testRangesDefaultsAndStepsAlign() {
        let lyrics = SettingsPolicies.lyricsCacheLimitRange
        XCTAssertEqual((lyrics.upperBound - lyrics.lowerBound) % SettingsPolicies.lyricsCacheLimitStep, 0)
        XCTAssertEqual((SettingsPolicies.lyricsCacheLimitDefault - lyrics.lowerBound)
                        % SettingsPolicies.lyricsCacheLimitStep, 0)
        XCTAssertTrue(lyrics.contains(SettingsPolicies.lyricsCacheLimitDefault))

        let playback = SettingsPolicies.playbackCacheLimitRange
        XCTAssertEqual((playback.upperBound - playback.lowerBound) % SettingsPolicies.playbackCacheLimitStep, 0)
        XCTAssertEqual((SettingsPolicies.playbackCacheLimitDefault - playback.lowerBound)
                        % SettingsPolicies.playbackCacheLimitStep, 0)
        XCTAssertTrue(playback.contains(SettingsPolicies.playbackCacheLimitDefault))

        let shareRange = SettingsPolicies.heartbeatOldShareRange
        let steps = (shareRange.upperBound - shareRange.lowerBound) / SettingsPolicies.heartbeatOldShareStep
        XCTAssertEqual(steps, 12, accuracy: 1e-9)
        XCTAssertTrue(shareRange.contains(SettingsPolicies.heartbeatOldShareDefault))
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareDefault, 1.0 / 3.0, accuracy: 1e-12)
    }

    // MARK: - 熟悉度换算（S4-8）

    func testFamiliarityTextBoundaries() {
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0), "全是新歌")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.001), "全是新歌")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: -0.1), "全是新歌")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 1.0 / 3.0), "约 3 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.5), "约 2 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.6), "约 2 首里 1 首旧")
    }

    func testFamiliarityTextSmallShares() {
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.002), "约 500 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.005), "约 200 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.01), "约 100 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.05), "约 20 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.1), "约 10 首里 1 首旧")
    }

    func testFamiliarityTextNeverGoesBelowMinPer() {
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.7), "约 2 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 1.0), "约 2 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 100), "约 2 首里 1 首旧")
    }

    func testFamiliarityTextCoversEverySliderStep() {
        let expected = [
            "全是新歌", "约 20 首里 1 首旧", "约 10 首里 1 首旧", "约 7 首里 1 首旧",
            "约 5 首里 1 首旧", "约 4 首里 1 首旧", "约 3 首里 1 首旧", "约 3 首里 1 首旧",
            "约 3 首里 1 首旧", "约 2 首里 1 首旧", "约 2 首里 1 首旧", "约 2 首里 1 首旧",
            "约 2 首里 1 首旧",
        ]
        for (index, text) in expected.enumerated() {
            let share = Double(index) * SettingsPolicies.heartbeatOldShareStep
            XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: share), text, "oldShare=\(share)")
        }
    }

    // MARK: - clamp 回归（S4-3 / S4-4 / S4-8）

    func testClampLyricsCacheLimit() {
        XCTAssertEqual(SettingsPolicies.clamp(.int(0), for: .lyricsCacheLimit), .int(50))
        XCTAssertEqual(SettingsPolicies.clamp(.int(49), for: .lyricsCacheLimit), .int(50))
        XCTAssertEqual(SettingsPolicies.clamp(.int(50), for: .lyricsCacheLimit), .int(50))
        XCTAssertEqual(SettingsPolicies.clamp(.int(350), for: .lyricsCacheLimit), .int(350))
        XCTAssertEqual(SettingsPolicies.clamp(.int(1000), for: .lyricsCacheLimit), .int(1000))
        XCTAssertEqual(SettingsPolicies.clamp(.int(1001), for: .lyricsCacheLimit), .int(1000))
        XCTAssertEqual(SettingsPolicies.clamp(.int(99_999), for: .lyricsCacheLimit), .int(1000))
    }

    func testClampPlaybackCacheLimit() {
        XCTAssertEqual(SettingsPolicies.clamp(.int(-5), for: .playbackCacheLimit), .int(5))
        XCTAssertEqual(SettingsPolicies.clamp(.int(4), for: .playbackCacheLimit), .int(5))
        XCTAssertEqual(SettingsPolicies.clamp(.int(5), for: .playbackCacheLimit), .int(5))
        XCTAssertEqual(SettingsPolicies.clamp(.int(55), for: .playbackCacheLimit), .int(55))
        XCTAssertEqual(SettingsPolicies.clamp(.int(300), for: .playbackCacheLimit), .int(300))
        XCTAssertEqual(SettingsPolicies.clamp(.int(301), for: .playbackCacheLimit), .int(300))
    }

    func testClampRecognizeSeconds() {
        for seconds in [12, 15, 20] {
            XCTAssertEqual(SettingsPolicies.clamp(.int(seconds), for: .recognizeSeconds), .int(seconds))
        }
        XCTAssertEqual(SettingsPolicies.clamp(.int(13), for: .recognizeSeconds), .int(12))
        XCTAssertEqual(SettingsPolicies.clamp(.int(0), for: .recognizeSeconds), .int(12))
        XCTAssertEqual(SettingsPolicies.clamp(.int(99), for: .recognizeSeconds), .int(12))
    }

    func testClampHeartbeatOldShare() {
        XCTAssertEqual(SettingsPolicies.clamp(.double(-0.5), for: .heartbeatOldShare), .double(0.0))
        XCTAssertEqual(SettingsPolicies.clamp(.double(0.0), for: .heartbeatOldShare), .double(0.0))
        XCTAssertEqual(SettingsPolicies.clamp(.double(0.6), for: .heartbeatOldShare), .double(0.6))
        XCTAssertEqual(SettingsPolicies.clamp(.double(0.61), for: .heartbeatOldShare), .double(0.6))
        XCTAssertEqual(SettingsPolicies.clamp(.double(5.0), for: .heartbeatOldShare), .double(0.6))
        XCTAssertEqual(SettingsPolicies.clamp(.double(1.0 / 3.0), for: .heartbeatOldShare),
                       .double(1.0 / 3.0))
    }

    func testClampStringChoicesFallBackToDefaults() {
        XCTAssertEqual(SettingsPolicies.clamp(.string("dark"), for: .appearance), .string("dark"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("neon"), for: .appearance), .string("system"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("extraLarge"), for: .lyricFont), .string("extraLarge"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("huge"), for: .lyricFont), .string("system"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("shuffle"), for: .playMode), .string("shuffle"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("random"), for: .playMode), .string("listLoop"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("320k"), for: .quality), .string("320k"))
        XCTAssertEqual(SettingsPolicies.clamp(.string("ultra"), for: .quality), .string("lossless"))
    }

    func testClampLeavesUnrelatedKeysUntouched() {
        XCTAssertEqual(SettingsPolicies.clamp(.bool(false), for: .wifiOnlyDownload), .bool(false))
        XCTAssertEqual(SettingsPolicies.clamp(.bool(true), for: .iCloudBackup), .bool(true))
        XCTAssertEqual(SettingsPolicies.clamp(.int(-500), for: .lyricOffsetMs), .int(-500))
        XCTAssertEqual(SettingsPolicies.clamp(.intMap(["a": 1]), for: .lyricOffsetBySong),
                       .intMap(["a": 1]))
        XCTAssertEqual(SettingsPolicies.clamp(.string("/tmp/music"), for: .downloadFolderName),
                       .string("/tmp/music"))
        XCTAssertEqual(SettingsPolicies.clamp(.int(42), for: .recognizeSeconds), .int(12))
        XCTAssertEqual(SettingsPolicies.clamp(.string("dark"), for: .wifiOnlyDownload),
                       .string("dark"))
    }

    func testUnknownValueKindsPassThroughClamp() {
        XCTAssertEqual(SettingsPolicies.clamp(.string("not-an-int"), for: .lyricsCacheLimit),
                       .string("not-an-int"))
        XCTAssertEqual(SettingsPolicies.clamp(.int(999), for: .heartbeatOldShare), .int(999))
    }

    // MARK: - 下载完成通知（默认关；新旧键唯一映射）

    func testDownloadNotificationsDefaultsOffAndLegacyKeyIsUnique() {
        XCTAssertEqual(SettingsPolicies.defaultValue(for: .downloadNotifications), .bool(false),
                       "下载完成通知默认必须关")
        XCTAssertEqual(SettingsPolicies.legacyKey(for: .downloadNotifications),
                       "download_notifications",
                       "新键只映射到一个旧版/唯一键，不复用旧键")
        XCTAssertEqual(SettingsPolicies.clamp(.bool(true), for: .downloadNotifications),
                       .bool(true), "布尔开关不夹取")

        let keys = SettingKey.allCases.map { SettingsPolicies.legacyKey(for: $0) }
        XCTAssertEqual(keys.count, Set(keys).count,
                       "每个 SettingKey 的旧版键映射必须唯一：\(keys)")
        XCTAssertEqual(Set(keys).count, SettingKey.allCases.count)
        XCTAssertTrue(SettingKey.allCases.contains(.downloadNotifications))
    }

    // MARK: - T110：后台识别小卡开关（默认开；独立旧键）

    func testRecognizeBackgroundDefaultsOnAndLegacyKeyIsUnique() {
        XCTAssertEqual(SettingsPolicies.defaultValue(for: .recognizeBackground), .bool(true),
                       "后台识别小卡默认必须开，保持既有离开 App 继续听口径")
        XCTAssertEqual(SettingsPolicies.legacyKey(for: .recognizeBackground), "rec_background",
                       "独立旧键，不复用其它设置键")
        XCTAssertEqual(SettingsPolicies.clamp(.bool(false), for: .recognizeBackground),
                       .bool(false), "布尔开关不夹取")
        XCTAssertTrue(SettingKey.allCases.contains(.recognizeBackground))
    }
}

final class LaunchPoliciesTests: XCTestCase {
    func testDisplayTextForEveryStage() {
        let expected: [(LaunchStage, String)] = [
            (.launching, "正在启动"),
            (.settingsLoaded, "设置已加载"),
            (.playbackStarted, "播放已启动"),
            (.libraryStarted, "收藏与最近播放已启动"),
            (.downloadsStarted, "下载已启动"),
            (.ready, "启动完成"),
        ]
        XCTAssertEqual(LaunchStage.allCases, expected.map(\.0))
        for (stage, text) in expected {
            XCTAssertEqual(LaunchPolicies.displayText(for: stage.rawValue), text)
        }
    }

    func testUnknownStageIsReturnedUnchanged() {
        XCTAssertEqual(LaunchPolicies.displayText(for: "custom-stage"), "custom-stage")
        XCTAssertEqual(LaunchPolicies.displayText(for: ""), "")
    }

    func testStatePath() {
        XCTAssertEqual(LaunchPolicies.statePath, "Data/LaunchState.json")
    }
}

final class ExportPoliciesTests: XCTestCase {
    func testFavoritesFileNameUsesStableISOStamp() {
        let date = Date(timeIntervalSince1970: 1_797_000_000)
        let fileName = ExportPolicies.favoritesFileName(at: date)
        XCTAssertEqual(fileName, "favorites-2026-12-11T14-40-00Z.json")
        XCTAssertTrue(fileName.hasPrefix(ExportPolicies.favoritesPrefix))
        XCTAssertTrue(fileName.hasSuffix("." + ExportPolicies.fileExtension))
        XCTAssertFalse(fileName.contains(":"))
    }

    func testFavoritesFileNameChangesWithDate() {
        let first = ExportPolicies.favoritesFileName(at: Date(timeIntervalSince1970: 1_797_000_000))
        let second = ExportPolicies.favoritesFileName(at: Date(timeIntervalSince1970: 1_797_000_001))
        XCTAssertNotEqual(first, second)
    }

    func testDirectoryAndConstants() {
        XCTAssertEqual(ExportPolicies.directory, "诊断")
        XCTAssertEqual(ExportPolicies.favoritesPrefix, "favorites-")
        XCTAssertEqual(ExportPolicies.fileExtension, "json")
    }
}

final class BackupPoliciesTests: XCTestCase {
    func testExcludedDirectories() {
        XCTAssertEqual(BackupPolicies.excludedDirectories, ["Download"])
    }
}
