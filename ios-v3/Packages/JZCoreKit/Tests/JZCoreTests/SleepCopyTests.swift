import XCTest
@testable import JZCore

/// 助眠非错误文案（`SleepCopy` 唯一来源；与 UI/场景/证据共用）。
final class SleepCopyTests: XCTestCase {
    private let bannedErrorWords = [
        "失败", "错误", "无法", "超时", "重试", "暂无", "网络", "请稍后", "不可用", "不能播放",
    ]
    private let bannedPlaceholderWords = [
        "更多入口", "敬请期待", "即将上线", "陆续搬进来",
    ]

    /// 全部非错误文案（含带参函数的所有分支），用于统一检查禁用词/占位词。
    private func allNonErrorCopy() -> [(label: String, text: String)] {
        [
            ("pageTitle", SleepCopy.pageTitle),
            ("openSidebarLabel", SleepCopy.openSidebarLabel),
            ("sidebarBrand", SleepCopy.sidebarBrand),
            ("sidebarTagline", SleepCopy.sidebarTagline),
            ("sidebarEntryTitle", SleepCopy.sidebarEntryTitle),
            ("sidebarEntrySubtitle", SleepCopy.sidebarEntrySubtitle),
            ("presetsTitle", SleepCopy.presetsTitle),
            ("presetsHint", SleepCopy.presetsHint),
            ("presetSaveCard", SleepCopy.presetSaveCard),
            ("savePresetTitle", SleepCopy.savePresetTitle),
            ("savePresetPlaceholder", SleepCopy.savePresetPlaceholder),
            ("savePresetMessage", SleepCopy.savePresetMessage),
            ("savePresetConfirm", SleepCopy.savePresetConfirm),
            ("cancel", SleepCopy.cancel),
            ("defaultPresetName", SleepCopy.defaultPresetName),
            ("presetCaption(names)", SleepCopy.presetCaption(["大雨", "远雷"], count: 2)),
            ("presetCaption(fallback)", SleepCopy.presetCaption([], count: 3)),
            ("deletePresetLabel", SleepCopy.deletePresetLabel("我的组合")),
            ("footerHint", SleepCopy.footerHint),
            ("footerUsage", SleepCopy.footerUsage(downloaded: 2, localBytes: 10_485_760, cacheBytes: 2_097_152)),
            ("soundAccessibilityLabel", SleepCopy.soundAccessibilityLabel("大雨", category: "雨")),
            ("soundAccessibilityValue(on)", SleepCopy.soundAccessibilityValue(isOn: true, level: 0.7)),
            ("soundAccessibilityValue(off)", SleepCopy.soundAccessibilityValue(isOn: false, level: 0)),
            ("loadingLabel", SleepCopy.loadingLabel),
            ("soundLoadingAccessibilityValue(on)", SleepCopy.soundLoadingAccessibilityValue(isOn: true)),
            ("soundLoadingAccessibilityValue(off)", SleepCopy.soundLoadingAccessibilityValue(isOn: false)),
            ("toggleLayerLabel(on)", SleepCopy.toggleLayerLabel("大雨", isOn: true)),
            ("toggleLayerLabel(off)", SleepCopy.toggleLayerLabel("大雨", isOn: false)),
            ("mixBarPlaying", SleepCopy.mixBarPlaying(3)),
            ("mixBarPreparing", SleepCopy.mixBarPreparing(3)),
            ("mixBarPaused", SleepCopy.mixBarPaused(2)),
            ("mixBarRetained", SleepCopy.mixBarRetained(2)),
            ("mixBarSummary", SleepCopy.mixBarSummary(["大雨", "远雷"])),
            ("mixBarResetLabel", SleepCopy.mixBarResetLabel),
            ("mixBarPlayLabel", SleepCopy.mixBarPlayLabel),
            ("mixBarPauseLabel", SleepCopy.mixBarPauseLabel),
            ("timerButton", SleepCopy.timerButton),
            ("timerDialogTitle", SleepCopy.timerDialogTitle),
            ("timerCustom", SleepCopy.timerCustom),
            ("timerCustomTitle", SleepCopy.timerCustomTitle),
            ("timerCustomPlaceholder", SleepCopy.timerCustomPlaceholder),
            ("timerCustomConfirm", SleepCopy.timerCustomConfirm),
            ("timerCustomInvalid", SleepCopy.timerCustomInvalid),
            ("timerCustomMessage", SleepCopy.timerCustomMessage),
            ("timerClose", SleepCopy.timerClose),
            ("timerMessage", SleepCopy.timerMessage),
            ("timerFading", SleepCopy.timerFading),
            ("timerCountdownLabel", SleepCopy.timerCountdownLabel),
            ("timerMinutes", SleepCopy.timerMinutes(45)),
            ("timerCountdown", SleepCopy.timerCountdown(90)),
            ("libraryMenuLabel", SleepCopy.libraryMenuLabel),
            ("libraryMenuTitle", SleepCopy.libraryMenuTitle),
            ("clearCacheTitle", SleepCopy.clearCacheTitle),
            ("removeAllDownloadsTitle", SleepCopy.removeAllDownloadsTitle),
            ("downloadCategoryTitle", SleepCopy.downloadCategoryTitle("雨")),
            ("volumeDone", SleepCopy.volumeDone),
            ("volumeDownloaded", SleepCopy.volumeDownloaded),
            ("volumeNotDownloaded", SleepCopy.volumeNotDownloaded),
            ("volumeDownload", SleepCopy.volumeDownload),
            ("volumeDelete", SleepCopy.volumeDelete),
            ("volumeDownloading", SleepCopy.volumeDownloading),
            ("volumeTurnOff", SleepCopy.volumeTurnOff),
            ("volumeTurnOn", SleepCopy.volumeTurnOn),
            ("volumeLevel", SleepCopy.volumeLevel(70)),
            ("downloadedBadgeLabel", SleepCopy.downloadedBadgeLabel),
            ("noticeDismiss", SleepCopy.noticeDismiss),
            ("nowPlayingTitle", SleepCopy.nowPlayingTitle),
            ("nowPlayingEmpty", SleepCopy.nowPlayingEmpty),
            ("nowPlayingLoop", SleepCopy.nowPlayingLoop),
            ("nowPlayingTimed", SleepCopy.nowPlayingTimed),
        ]
    }

    // MARK: - 入口 / 外壳

    func testEntryAndShellCopy() {
        XCTAssertEqual(SleepCopy.pageTitle, "助眠")
        XCTAssertEqual(SleepCopy.openSidebarLabel, "打开侧边栏")
        XCTAssertEqual(SleepCopy.sidebarBrand, "JZ 音乐助手")
        XCTAssertEqual(SleepCopy.sidebarTagline, "把夜里的声音调好")
        XCTAssertEqual(SleepCopy.sidebarEntryTitle, "助眠模式")
        XCTAssertEqual(SleepCopy.sidebarEntrySubtitle, "84 种环境音 · 定时淡出")
        // 旧版占位副题不得带回（FR-SLEEP-001 / FR-APP-010）
        XCTAssertNotEqual(SleepCopy.sidebarEntrySubtitle, "八十四种环境音，可叠加")
    }

    // MARK: - 搭配组合

    func testPresetCopy() {
        XCTAssertEqual(SleepCopy.presetsTitle, "搭配组合")
        XCTAssertEqual(SleepCopy.presetsHint, "点一下整组调出来")
        XCTAssertEqual(SleepCopy.presetSaveCard, "存下当前混音")
        XCTAssertEqual(SleepCopy.savePresetTitle, "保存为搭配组合")
        XCTAssertEqual(SleepCopy.savePresetPlaceholder, "给它起个名字")
        XCTAssertEqual(SleepCopy.savePresetMessage, "会存下当前这几层和各自的音量，下次一键调出来。")
        XCTAssertEqual(SleepCopy.savePresetConfirm, "保存")
        XCTAssertEqual(SleepCopy.cancel, "取消")
        XCTAssertEqual(SleepCopy.defaultPresetName, "我的组合")
        XCTAssertEqual(SleepCopy.deletePresetLabel("雨夜"), "删除组合「雨夜」")
    }

    func testPresetCaptionUsesNamesOrLayerCount() {
        XCTAssertEqual(SleepCopy.presetCaption(["大雨", "远雷", "窗上的雨"], count: 3),
                       "大雨 + 远雷 + 窗上的雨")
        XCTAssertEqual(SleepCopy.presetCaption(["大雨"], count: 1), "大雨")
        XCTAssertEqual(SleepCopy.presetCaption([], count: 3), "3 层")
        XCTAssertEqual(SleepCopy.presetCaption([], count: 1), "1 层")
        XCTAssertEqual(SleepCopy.presetCaption([], count: 0), "0 层")
    }

    // MARK: - 网格页脚 / 无障碍

    func testGridFooterCopy() {
        XCTAssertEqual(SleepCopy.footerHint,
                       "点左边图标开一层，拖动卡里的滑杆单独调音量；点名字可调音量/下载。")
        XCTAssertEqual(SleepCopy.footerUsage(downloaded: 0, localBytes: 0, cacheBytes: 0),
                       "已下载 0 个 · 本地 0.0 MB · 缓存 0.0 MB")
        XCTAssertEqual(SleepCopy.footerUsage(downloaded: 1, localBytes: 1_048_576, cacheBytes: 0),
                       "已下载 1 个 · 本地 1.0 MB · 缓存 0.0 MB")
        XCTAssertEqual(SleepCopy.footerUsage(downloaded: 2, localBytes: 10_485_760, cacheBytes: 2_097_152),
                       "已下载 2 个 · 本地 10 MB · 缓存 2.0 MB")
    }

    func testAccessibilityCopy() {
        XCTAssertEqual(SleepCopy.soundAccessibilityLabel("大雨", category: "雨"), "大雨，雨")
        XCTAssertEqual(SleepCopy.soundAccessibilityValue(isOn: true, level: 0.7), "开，音量 70%")
        XCTAssertEqual(SleepCopy.soundAccessibilityValue(isOn: false, level: 0), "关，音量 0%")
        XCTAssertEqual(SleepCopy.soundAccessibilityValue(isOn: true, level: 1), "开，音量 100%")
        XCTAssertEqual(SleepCopy.soundAccessibilityValue(isOn: true, level: 0.75), "开，音量 75%")
        XCTAssertEqual(SleepCopy.loadingLabel, "加载中")
        XCTAssertEqual(SleepCopy.soundLoadingAccessibilityValue(isOn: true), "开，加载中")
        XCTAssertEqual(SleepCopy.soundLoadingAccessibilityValue(isOn: false), "关，加载中")
        XCTAssertEqual(SleepCopy.toggleLayerLabel("大雨", isOn: false), "打开 大雨")
        XCTAssertEqual(SleepCopy.toggleLayerLabel("大雨", isOn: true), "关掉 大雨")
    }

    // MARK: - 混音条

    func testMixBarCopy() {
        XCTAssertEqual(SleepCopy.mixBarPlaying(3), "正在播放（3）")
        XCTAssertEqual(SleepCopy.mixBarPlaying(1), "正在播放（1）")
        XCTAssertEqual(SleepCopy.mixBarPreparing(3), "正在加载（3）")
        XCTAssertEqual(SleepCopy.mixBarPreparing(1), "正在加载（1）")
        XCTAssertEqual(SleepCopy.mixBarPaused(2), "已暂停（2）")
        XCTAssertEqual(SleepCopy.mixBarRetained(2), "已停止 · 2 层保留")
        XCTAssertEqual(SleepCopy.mixBarSummary(["大雨", "远雷"]), "大雨 + 远雷")
        XCTAssertEqual(SleepCopy.mixBarSummary([]), "")
        XCTAssertEqual(SleepCopy.mixBarResetLabel, "重置：取消全部勾选并恢复默认音量")
        XCTAssertEqual(SleepCopy.mixBarPlayLabel, "播放")
        XCTAssertEqual(SleepCopy.mixBarPauseLabel, "暂停")
    }

    // MARK: - 定时

    func testTimerCopyAndCountdown() {
        XCTAssertEqual(SleepCopy.timerButton, "定时")
        XCTAssertEqual(SleepCopy.timerDialogTitle, "定时关闭")
        XCTAssertEqual(SleepCopy.timerCustom, "自定义…")
        XCTAssertEqual(SleepCopy.timerCustomTitle, "自定义定时")
        XCTAssertEqual(SleepCopy.timerCustomPlaceholder, "分钟（1–720）")
        XCTAssertEqual(SleepCopy.timerCustomConfirm, "开始")
        XCTAssertEqual(SleepCopy.timerCustomInvalid, "请输入 1–720 分钟")
        XCTAssertEqual(SleepCopy.timerCustomMessage, "到点后先淡出 30 秒再停。")
        XCTAssertEqual(SleepCopy.timerClose, "关闭定时")
        XCTAssertEqual(SleepCopy.timerMessage, "到点后先淡出 30 秒再停，明晚点一下就能原样回来。")
        XCTAssertEqual(SleepCopy.timerFading, "淡出中")
        XCTAssertEqual(SleepCopy.timerCountdownLabel, "剩余时间")
        XCTAssertEqual(SleepCopy.timerMinutes(15), "15 分钟")
        XCTAssertEqual(SleepCopy.timerMinutes(720), "720 分钟")
    }

    func testTimerCountdownFormatsMinutesAndSeconds() {
        XCTAssertEqual(SleepCopy.timerCountdown(0), "0:00")
        XCTAssertEqual(SleepCopy.timerCountdown(5), "0:05")
        XCTAssertEqual(SleepCopy.timerCountdown(59), "0:59")
        XCTAssertEqual(SleepCopy.timerCountdown(60), "1:00")
        XCTAssertEqual(SleepCopy.timerCountdown(90), "1:30")
        XCTAssertEqual(SleepCopy.timerCountdown(121), "2:01")
        XCTAssertEqual(SleepCopy.timerCountdown(3_661), "61:01")
        XCTAssertEqual(SleepCopy.timerCountdown(43_200), "720:00")
        XCTAssertEqual(SleepCopy.timerCountdown(-5), "0:00")
    }

    // MARK: - 下载与存储

    func testLibraryAndVolumeCopy() {
        XCTAssertEqual(SleepCopy.libraryMenuLabel, "下载与存储")
        XCTAssertEqual(SleepCopy.libraryMenuTitle, "下载与存储")
        XCTAssertEqual(SleepCopy.clearCacheTitle, "清理播放缓存")
        XCTAssertEqual(SleepCopy.removeAllDownloadsTitle, "删除全部已下载")
        XCTAssertEqual(SleepCopy.downloadCategoryTitle("雨"), "下载「雨」全部")
        XCTAssertEqual(SleepCopy.volumeDone, "完成")
        XCTAssertEqual(SleepCopy.volumeDownloaded, "已下载到本地，飞行模式也能听")
        XCTAssertEqual(SleepCopy.volumeNotDownloaded, "还没下载，播放时会先缓存")
        XCTAssertEqual(SleepCopy.volumeDownload, "下载")
        XCTAssertEqual(SleepCopy.volumeDelete, "删除")
        XCTAssertEqual(SleepCopy.volumeDownloading, "下载中…")
        XCTAssertEqual(SleepCopy.volumeTurnOff, "关掉这一层")
        XCTAssertEqual(SleepCopy.volumeTurnOn, "打开这一层")
        XCTAssertEqual(SleepCopy.volumeLevel(70), "音量 70%")
        XCTAssertEqual(SleepCopy.downloadedBadgeLabel, "已下载")
    }

    // MARK: - 提示 / 锁屏

    func testNoticeAndLockScreenCopy() {
        XCTAssertEqual(SleepCopy.noticeDismiss, "知道了")
        XCTAssertEqual(SleepCopy.nowPlayingTitle, "助眠模式")
        XCTAssertEqual(SleepCopy.nowPlayingEmpty, "未选择声音")
        XCTAssertEqual(SleepCopy.nowPlayingLoop, "整夜循环")
        XCTAssertEqual(SleepCopy.nowPlayingTimed, "定时中")
    }

    // MARK: - 非错误文案不得含 G15 禁用词 / 占位词

    func testNonErrorCopyHasNoBannedErrorWords() {
        for entry in allNonErrorCopy() {
            for word in bannedErrorWords {
                XCTAssertFalse(entry.text.contains(word),
                               "\(entry.label) 含 G15 禁用词「\(word)」：\(entry.text)")
            }
        }
    }

    func testNonErrorCopyHasNoPlaceholderWords() {
        for entry in allNonErrorCopy() {
            for word in bannedPlaceholderWords {
                XCTAssertFalse(entry.text.contains(word),
                               "\(entry.label) 含占位词「\(word)」：\(entry.text)")
            }
            XCTAssertFalse(entry.text.isEmpty, "\(entry.label) 为空")
        }
    }
}

/// 助眠失败/提示文案（`FailureCopy` 唯一来源）：有下一步、不泄露 HTTP/系统错误、不冒充全成功。
final class SleepFailureCopyTests: XCTestCase {
    private let nextStepMarkers = ["先下载", "稍后再试", "点一下重试", "检查网络后再试"]
    private let leakTokens = [
        "HTTP", "http", "503", "404", "500", "服务器返回", "NSURLError", "NSCocoa",
        "Error", "error", "Domain", "Code=", "localizedDescription", "系统", "timed out", "-1009",
    ]

    private let representativeFailures: [AppFailure] = [
        .httpStatus(503), .httpStatus(404), .timeout, .decodeFailed, .fakeHTTP200,
        .encryptedRejected, .verifyFailed, .fileMissing, .unknown("NSURLErrorDomain -1009"),
        .unknown("sleep-decode"), .unknown("Error Domain=NSCocoaErrorDomain Code=256"),
        .offline, .platformUnavailable(.netease),
    ]

    private func assertNoLeak(_ message: String, file: StaticString = #filePath, line: UInt = #line) {
        for token in leakTokens {
            XCTAssertFalse(message.contains(token),
                           "文案泄露技术细节「\(token)」：\(message)", file: file, line: line)
        }
    }

    // MARK: - 常量与下一步

    func testSleepFailureConstants() {
        XCTAssertEqual(FailureCopy.sleepOffline, "现在没有网络，先下载才能听")
        XCTAssertEqual(FailureCopy.sleepSourceUnavailable, "这个环境音暂时取不到，稍后再试")
        XCTAssertEqual(FailureCopy.sleepStartFailed, "声音没能启动，点一下重试")
        XCTAssertEqual(FailureCopy.sleepPresetSaveFailed, "组合没保存成功，稍后再试")
    }

    func testSleepFailureMessagesNameTheSound() {
        XCTAssertEqual(FailureCopy.sleepLoadFailed("大雨"), "「大雨」没准备好，稍后再试")
        XCTAssertEqual(FailureCopy.sleepDownloadFailed("大雨"), "「大雨」没下载成功，检查网络后再试")
        XCTAssertEqual(FailureCopy.sleepDownloadPartial("大雨"), "「大雨」没下载成功，其余已下载")
        XCTAssertTrue(FailureCopy.sleepLoadFailed("大雨").contains("「大雨」"))
        XCTAssertTrue(FailureCopy.sleepDownloadFailed("大雨").contains("「大雨」"))
        XCTAssertTrue(FailureCopy.sleepDownloadPartial("大雨").contains("「大雨」"))
    }

    func testSleepFailureMessagesIncludeNextStep() {
        let messages: [(String, String)] = [
            ("sleepOffline", FailureCopy.sleepOffline),
            ("sleepSourceUnavailable", FailureCopy.sleepSourceUnavailable),
            ("sleepStartFailed", FailureCopy.sleepStartFailed),
            ("sleepPresetSaveFailed", FailureCopy.sleepPresetSaveFailed),
            ("sleepLoadFailed", FailureCopy.sleepLoadFailed("大雨")),
            ("sleepDownloadFailed", FailureCopy.sleepDownloadFailed("大雨")),
            ("sleepPlayFailure", FailureCopy.sleepPlayFailure(.timeout, soundName: "大雨")),
            ("sleepDownloadFailure", FailureCopy.sleepDownloadFailure(.timeout, soundName: "大雨")),
        ]
        for (label, message) in messages {
            XCTAssertTrue(nextStepMarkers.contains { message.contains($0) },
                          "\(label) 缺少可执行的下一步：\(message)")
        }
    }

    func testSleepDownloadPartialNamesFailedSoundAndDoesNotClaimFullSuccess() {
        let partial = FailureCopy.sleepDownloadPartial("大雨")
        XCTAssertTrue(partial.contains("没下载成功"))
        XCTAssertTrue(partial.contains("其余已下载"))
        XCTAssertFalse(partial.contains("全部"))
        XCTAssertFalse(partial.contains("已完成"))
        XCTAssertNotEqual(partial, FailureCopy.sleepDownloadFailed("大雨"))
        XCTAssertNotEqual(partial, FailureCopy.sleepDownloadFailed("其余"))
    }

    // MARK: - 播放失败映射

    func testSleepPlayFailureOfflineUsesOfflineCopy() {
        XCTAssertEqual(FailureCopy.sleepPlayFailure(.offline, soundName: "大雨"),
                       FailureCopy.sleepOffline)
    }

    func testSleepPlayFailureNonOfflineUsesLoadFailedCopy() {
        for failure in representativeFailures where failure != .offline {
            XCTAssertEqual(FailureCopy.sleepPlayFailure(failure, soundName: "大雨"),
                           FailureCopy.sleepLoadFailed("大雨"), "failure=\(failure)")
        }
    }

    func testSleepDownloadFailureAlwaysUsesDownloadFailedCopy() {
        for failure in representativeFailures {
            XCTAssertEqual(FailureCopy.sleepDownloadFailure(failure, soundName: "大雨"),
                           FailureCopy.sleepDownloadFailed("大雨"), "failure=\(failure)")
        }
    }

    // MARK: - 不泄露 HTTP / 系统错误

    func testSleepPlayFailureDoesNotLeakHTTPOrSystemErrors() {
        for failure in representativeFailures {
            let message = FailureCopy.sleepPlayFailure(failure, soundName: "大雨")
            assertNoLeak(message)
            if failure != .offline {
                XCTAssertTrue(message.contains("「大雨」"), "文案应点名环境音：\(message)")
            }
        }
    }

    func testSleepDownloadFailureDoesNotLeakHTTPOrSystemErrors() {
        for failure in representativeFailures {
            let message = FailureCopy.sleepDownloadFailure(failure, soundName: "大雨")
            assertNoLeak(message)
            XCTAssertTrue(message.contains("「大雨」"))
        }
    }

    func testSleepFailureDoesNotFallBackToGenericHTTPMessage() {
        let generic = FailureCopy.message(for: .httpStatus(503))
        // K12：HTTP 状态去码，不再暴露 503；改为「服务器暂时没响应，稍后重试」。
        XCTAssertTrue(generic.contains("稍后重试"), "通用 HTTP 文案应含下一步：\(generic)")
        XCTAssertFalse(generic.contains("503"), "通用 HTTP 文案不应暴露状态码：\(generic)")
        XCTAssertNotEqual(FailureCopy.sleepPlayFailure(.httpStatus(503), soundName: "大雨"), generic)
        XCTAssertNotEqual(FailureCopy.sleepDownloadFailure(.httpStatus(503), soundName: "大雨"), generic)
    }
}
