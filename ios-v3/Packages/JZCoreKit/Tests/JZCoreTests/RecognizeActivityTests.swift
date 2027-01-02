import XCTest
import Foundation
@testable import JZCore

/// 识曲实时活动快照策略（T107/T109；纯逻辑，可单测）。
final class RecognizeActivityTests: XCTestCase {
    private func candidate(_ title: String, artists: [String] = ["周杰伦"],
                           mark: RecognizeOriginalMark = .original) -> RecognizeCandidate {
        RecognizeCandidate(title: title, artists: artists, album: "叶惠美", duration: 269,
                           channel: .kugou, rank: 0, originalMark: mark)
    }

    private func track(_ raw: String, _ title: String, artists: [String] = ["周杰伦"]) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: raw),
                       title: title, artists: artists, album: "叶惠美",
                       duration: 269, coverURL: nil, platform: .qq)
    }

    private func result(heard: RecognizeCandidate, main: DisplayedTrack?) -> RecognizeResult {
        RecognizeResult(heard: heard, main: main, mainBadge: nil, others: [], evidence: "")
    }

    // MARK: - RecognizeActivityPolicy（何时发）

    func testSnapshotIsNilWhenAppActive() {
        let state = RecognizeActivityState.result(result(
            heard: candidate("晴天"), main: track("m1", "晴天")))
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: state, appActive: true),
                     "App 在前台不发小卡（App 内不显示）")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 12, totalSeconds: 12), appActive: true))
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .idle, appActive: false),
                     "idle → nil")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .idle, appActive: true))
    }

    // MARK: - RecognizeActivityPolicy（relevanceScore：多实时活动排序）

    func testRelevanceScoreRanksActiveRecognitionAboveIdleResults() {
        XCTAssertEqual(RecognizeActivityPolicy.relevanceScore(for: .listening), 100)
        XCTAssertEqual(RecognizeActivityPolicy.relevanceScore(for: .resolving), 100)
        XCTAssertEqual(RecognizeActivityPolicy.relevanceScore(for: .result), 90)
        XCTAssertEqual(RecognizeActivityPolicy.relevanceScore(for: .noMatch), 70)
        XCTAssertEqual(RecognizeActivityPolicy.relevanceScore(for: .failed), 70)
        XCTAssertGreaterThan(RecognizeActivityPolicy.relevanceScore(for: .listening),
                             RecognizeActivityPolicy.relevanceScore(for: .result),
                             "进行中的识曲优先级必须高于已出结果的卡")
        XCTAssertGreaterThan(RecognizeActivityPolicy.relevanceScore(for: .result),
                             RecognizeActivityPolicy.relevanceScore(for: .failed),
                             "结果卡优先级高于停住的状态")
    }

    // MARK: - T112：倒计时稳定结束时间 + 更新去重（不再每秒 Activity.update）

    func testListeningSnapshotCarriesEndsAtAndPerSecondRemainingDoesNotRepublish() {
        let endsAt = 1_800_000_012.0
        let first = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 12, totalSeconds: 12), appActive: false,
            listeningEndsAt: endsAt)
        let second = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 11, totalSeconds: 12), appActive: false,
            listeningEndsAt: endsAt)
        XCTAssertEqual(first?.listeningEndsAt, endsAt)
        XCTAssertEqual(second?.listeningEndsAt, endsAt)
        XCTAssertEqual(first?.remainingSeconds, 12)
        XCTAssertEqual(second?.remainingSeconds, 11)
        if let first, let second {
            XCTAssertTrue(RecognizeActivityPolicy.hasSamePublishedContent(first, second),
                          "listening 每秒 remaining 变化不应触发 Activity.update（否则灵动岛每秒重绘会闪）")
        }

        let nextRound = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 12, totalSeconds: 12), appActive: false,
            listeningEndsAt: endsAt + 12)
        if let first, let nextRound {
            XCTAssertFalse(RecognizeActivityPolicy.hasSamePublishedContent(first, nextRound),
                           "结束时间不同（新一轮）必须更新")
        }

        let result = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: candidate("晴天"), main: track("m1", "晴天"))),
            appActive: false)
        if let first, let result {
            XCTAssertFalse(RecognizeActivityPolicy.hasSamePublishedContent(first, result),
                           "listening→result 必须更新")
        }
    }

    func testSnapshotDecodesOldJSONWithoutListeningEndsAt() throws {
        let json = """
        {"phase":"listening","remainingSeconds":7,"totalSeconds":12,"title":"","artist":"","failureTitle":"","failureDetail":"","isFavorite":false}
        """
        let snapshot = try JSONDecoder().decode(RecognizeActivitySnapshot.self,
                                                 from: Data(json.utf8))
        XCTAssertEqual(snapshot.phase, .listening)
        XCTAssertNil(snapshot.listeningEndsAt, "旧活动 JSON 没有 listeningEndsAt 也要能解码")
        XCTAssertEqual(snapshot.remainingSeconds, 7)
    }

    // MARK: - RecognizeActivityPolicy（listening 秒数）

    func testListeningSnapshotCarriesRemainingAndTotal() {
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 7, totalSeconds: 15), appActive: false)
        XCTAssertEqual(snapshot?.phase, .listening)
        XCTAssertEqual(snapshot?.remainingSeconds, 7)
        XCTAssertEqual(snapshot?.totalSeconds, 15)
        XCTAssertEqual(snapshot?.title, "")
        XCTAssertEqual(snapshot?.artist, "")

        let clampedLow = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: -3, totalSeconds: 12), appActive: false)
        XCTAssertEqual(clampedLow?.remainingSeconds, 0)
        XCTAssertEqual(clampedLow?.totalSeconds, 12)

        let clampedHigh = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 99, totalSeconds: 12), appActive: false)
        XCTAssertEqual(clampedHigh?.remainingSeconds, 12)
        XCTAssertEqual(clampedHigh?.totalSeconds, 12)
    }

    // MARK: - RecognizeActivityPolicy（结果标题/歌手与 result.main 同源）

    func testResultSnapshotTakesMainTitleAndArtist() {
        let heard = candidate("晴天 (片段)", mark: .unknown)
        let main = track("m1", "晴天", artists: ["周杰伦", "方文山"])
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: heard, main: main)),
            appActive: false, isFavorite: true)
        XCTAssertEqual(snapshot?.phase, .result)
        XCTAssertEqual(snapshot?.title, "晴天", "结果标题取 result.main")
        XCTAssertEqual(snapshot?.artist, "周杰伦/方文山", "结果歌手取 result.main.artistLine")
        XCTAssertEqual(snapshot?.remainingSeconds, 0)
        XCTAssertEqual(snapshot?.totalSeconds, 0)
        XCTAssertEqual(snapshot?.isFavorite, true, "T110：结果收藏状态写入小卡快照")
    }

    func testResultSnapshotFallsBackToHeardWhenMainIsNil() {
        // 与 RecognizeResultCard 同口径：无 main 时显示听到的候选（标题/歌手同源）。
        let heard = candidate("晴天", artists: ["周杰伦"])
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: heard, main: nil)), appActive: false)
        XCTAssertEqual(snapshot?.phase, .result)
        XCTAssertEqual(snapshot?.title, "晴天")
        XCTAssertEqual(snapshot?.artist, "周杰伦")
    }

    // MARK: - RecognizeActivityPolicy（resolving / noMatch / failed）

    func testResolvingSnapshot() {
        let snapshot = RecognizeActivityPolicy.snapshot(for: .resolving, appActive: false)
        XCTAssertEqual(snapshot?.phase, .resolving)
        XCTAssertEqual(snapshot?.remainingSeconds, 0)
        XCTAssertEqual(snapshot?.totalSeconds, 0)
    }

    /// T109/T131：noMatch 是本轮终态（不自动续轮）；灵动岛只在 45 秒后台重试窗口内保留，
    /// 窗口内显示手动「重试」。
    func testNoMatchSnapshotStaysWithManualRetry() {
        let snapshot = RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                        retryWindowOpen: true)
        XCTAssertEqual(snapshot?.phase, .noMatch)
        XCTAssertEqual(snapshot?.showsManualRetry, true,
                       "没听出来后小卡必须给手动重试，不自动续轮")
        XCTAssertEqual(snapshot?.actions, [.retry, .viewResult])
    }

    func testFailedSnapshotKeepsFailureCopy() {
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .failed(title: "需要麦克风权限", detail: "到设置里打开再试。"),
            appActive: false, retryWindowOpen: true)
        XCTAssertEqual(snapshot?.phase, .failed)
        XCTAssertEqual(snapshot?.failureTitle, "需要麦克风权限")
        XCTAssertEqual(snapshot?.failureDetail, "到设置里打开再试。")
        XCTAssertEqual(snapshot?.title, "")
        XCTAssertEqual(snapshot?.artist, "")
        XCTAssertEqual(snapshot?.showsManualRetry, true,
                       "失败后小卡必须给手动重试，不自动续轮")
        XCTAssertEqual(snapshot?.actions, [.retry, .viewResult])
    }

    func testRetryActionOnlyForNoMatchAndFailed() {
        let listening = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 7, totalSeconds: 12), appActive: false)
        let resolving = RecognizeActivityPolicy.snapshot(for: .resolving, appActive: false)
        let recognized = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: candidate("晴天"), main: track("m1", "晴天"))),
            appActive: false)
        XCTAssertEqual(listening?.showsManualRetry, false)
        XCTAssertEqual(resolving?.showsManualRetry, false)
        XCTAssertEqual(recognized?.showsManualRetry, false,
                       "结果出来后不显示重试，改为继续识别")
        XCTAssertEqual(listening?.showsCancelAction, true)
        XCTAssertEqual(resolving?.showsCancelAction, true)
        XCTAssertEqual(listening?.showsViewResultAction, true)
        XCTAssertEqual(recognized?.showsCancelAction, false)
        XCTAssertEqual(recognized?.showsViewResultAction, false)
        XCTAssertEqual(recognized?.showsResultActions, true)
        XCTAssertEqual(listening?.showsResultActions, false)
    }

    /// T110/T131：灵动岛动作行由阶段唯一决定（result=播放+继续识别；失败=重试+查看结果；
    /// listening/resolving=取消识别+查看结果；不再有收藏按钮）。
    func testActionRowsForRecognitionPhases() {
        let noMatch = RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                       retryWindowOpen: true)
        XCTAssertEqual(noMatch?.showsManualRetry, true)
        XCTAssertEqual(noMatch?.showsViewResultAction, true)
        XCTAssertEqual(noMatch?.showsCancelAction, false)
        let failed = RecognizeActivityPolicy.snapshot(
            for: .failed(title: "需要麦克风权限", detail: "到设置里打开再试。"), appActive: false,
            retryWindowOpen: true)
        XCTAssertEqual(failed?.showsManualRetry, true)
        XCTAssertEqual(failed?.showsViewResultAction, true)
    }

    // MARK: - T131：活动结束规则（失败/没听出只在 45 秒重试窗口内发布）

    func testNoMatchAndFailedSnapshotsOnlyWithinRetryWindow() {
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                      retryWindowOpen: false),
                     "窗口关闭（到期/已释放）后不能再重试，灵动岛收起")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(
            for: .failed(title: "需要麦克风权限", detail: "到设置里打开再试。"),
            appActive: false, retryWindowOpen: false))
        XCTAssertNotNil(RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                         retryWindowOpen: true))
        XCTAssertNotNil(RecognizeActivityPolicy.snapshot(
            for: .failed(title: "x", detail: "y"), appActive: false, retryWindowOpen: true))
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: true,
                                                      retryWindowOpen: true),
                     "App 在前台一律不收（回 App 立即收）")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(
            for: .failed(title: "x", detail: "y"), appActive: true, retryWindowOpen: true))
        XCTAssertNotNil(RecognizeActivityPolicy.snapshot(for: .resolving, appActive: false,
                                                         retryWindowOpen: false),
                        "窗口开闭不影响其它阶段")
        XCTAssertNotNil(RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: candidate("晴天"), main: track("m1", "晴天"))),
            appActive: false, retryWindowOpen: false),
            "结果阶段仍发布（直到回 App/点播放/点继续识别）")
    }

    func testRetryWindowPolicyDurationAndEligibility() {
        XCTAssertEqual(TimeBudget.recognizeRetryWindow, .seconds(45),
                       "T131 R1：失败/没听出后保活 45 秒")
        XCTAssertEqual(RecognizeRetryWindowPolicy.seconds, 45)
        XCTAssertEqual(RecognizeRetryWindowPolicy.ticks, 45, "45 个 1 秒节拍")
        for phase in [RecognizeActivityPhase.noMatch, .failed] {
            XCTAssertTrue(RecognizeRetryWindowPolicy.shouldHold(
                after: phase, sessionActive: true, allowed: true))
            XCTAssertFalse(RecognizeRetryWindowPolicy.shouldHold(
                after: phase, sessionActive: false, allowed: true),
                "会话没开就没有可复用的会话，不进窗口")
            XCTAssertFalse(RecognizeRetryWindowPolicy.shouldHold(
                after: phase, sessionActive: true, allowed: false),
                "前台或关了后台识别不保活")
        }
        XCTAssertFalse(RecognizeRetryWindowPolicy.shouldHold(
            after: .result, sessionActive: true, allowed: true),
            "成功结果不保活麦克风")
        XCTAssertFalse(RecognizeRetryWindowPolicy.shouldHold(
            after: .listening, sessionActive: true, allowed: true))
        XCTAssertFalse(RecognizeRetryWindowPolicy.shouldHold(
            after: .resolving, sessionActive: true, allowed: true))
    }

    func testResultActionsDropFavoriteAndExpandToPlayAndContinue() {
        let resultSnapshot = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: candidate("晴天"), main: track("m1", "晴天"))),
            appActive: false)
        XCTAssertEqual(resultSnapshot?.actions, [.play, .continueRecognition],
                       "T131：成功只保留「播放」「继续识别」，收藏按钮去掉")
        XCTAssertEqual(resultSnapshot?.showsResultActions, true)
        XCTAssertEqual(resultSnapshot?.showsManualRetry, false)
        XCTAssertEqual(resultSnapshot?.showsCancelAction, false)
        XCTAssertEqual(resultSnapshot?.showsViewResultAction, false)
        let listening = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 7, totalSeconds: 12), appActive: false)
        XCTAssertEqual(listening?.actions, [.cancel, .viewResult])
        let resolving = RecognizeActivityPolicy.snapshot(for: .resolving, appActive: false)
        XCTAssertEqual(resolving?.actions, [.cancel, .viewResult])
    }

    func testRetryWindowDoesNotChangePublishedContentEquality() {
        let first = RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                     retryWindowOpen: true)
        let second = RecognizeActivityPolicy.snapshot(for: .noMatch, appActive: false,
                                                      retryWindowOpen: true)
        XCTAssertNotNil(first)
        if let first, let second {
            XCTAssertTrue(RecognizeActivityPolicy.hasSamePublishedContent(first, second),
                          "窗口状态不进快照；窗口关闭由策略改发 nil 表达")
        }
    }

    // MARK: - 快照 Codable / Hashable（App 与 Widget 共用 ContentState）

    func testSnapshotCodableRoundTripAndHashable() throws {
        let original = RecognizeActivitySnapshot(phase: .result,
                                                 remainingSeconds: 0,
                                                 totalSeconds: 0,
                                                 title: "晴天",
                                                 artist: "周杰伦",
                                                 failureTitle: "",
                                                 failureDetail: "")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(RecognizeActivitySnapshot.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(Set([original, decoded]).count, 1)

        let listening = RecognizeActivitySnapshot(phase: .listening,
                                                  remainingSeconds: 7,
                                                  totalSeconds: 12,
                                                  title: "",
                                                  artist: "",
                                                  failureTitle: "",
                                                  failureDetail: "")
        XCTAssertNotEqual(original, listening)

        // T110 兼容：旧小卡快照没有 isFavorite 字段也要能解码（App 升级时残留的活动不崩）。
        let legacy = """
        {"phase":"noMatch","remainingSeconds":0,"totalSeconds":0,"title":"","artist":"",
         "failureTitle":"","failureDetail":""}
        """
        let legacyDecoded = try JSONDecoder().decode(RecognizeActivitySnapshot.self,
                                                     from: Data(legacy.utf8))
        XCTAssertEqual(legacyDecoded.phase, .noMatch)
        XCTAssertEqual(legacyDecoded.isFavorite, false)
    }

    // MARK: - 文案（只在 JZCore RecognizeCopy）

    func testRetryAndActivityCopy() {
        XCTAssertEqual(RecognizeCopy.activityListening(12), "正在识别 12s")
        XCTAssertEqual(RecognizeCopy.activityListeningTotal(15), "共 15s")
        XCTAssertEqual(RecognizeCopy.activityCountdown(8), "8s")
        XCTAssertEqual(RecognizeCopy.activityResolving, "正在辨认")
        XCTAssertEqual(RecognizeCopy.activityRecognized, "已识别")
        XCTAssertEqual(RecognizeCopy.activityNoMatch, "没听出来")
        XCTAssertEqual(RecognizeCopy.activityNoMatchDetail, "点重试再听一轮")
        XCTAssertEqual(RecognizeCopy.activityFailed, "识别失败")
        XCTAssertEqual(RecognizeCopy.activityRetry, "重试")
        XCTAssertEqual(RecognizeCopy.activityCancel, "取消识别")
        XCTAssertEqual(RecognizeCopy.activityViewResult, "查看结果")
        XCTAssertEqual(RecognizeCopy.activityPlay, "播放")
        XCTAssertEqual(RecognizeCopy.continueRecognition, "继续识别")
        XCTAssertEqual(RecognizeCopy.activityLockLine(title: "晴天"), "晴天",
                       "T131：成功阶段锁屏极简一行（有歌名显示歌名）")
        XCTAssertEqual(RecognizeCopy.activityLockLine(title: "  "), RecognizeCopy.activityRecognized,
                       "T131：无歌名时回落「已识别」")
        XCTAssertEqual(RecognizeCopy.backgroundToggleTitle, "开启后台识别")
        XCTAssertFalse(RecognizeCopy.backgroundToggleDetail.isEmpty)
        XCTAssertEqual(RecognizeCopy.shortcutWidgetTitle, "听歌识曲")
        XCTAssertFalse(RecognizeCopy.shortcutWidgetSubtitle.isEmpty)
        XCTAssertTrue(RecognizeCopy.listeningDetail(remaining: 5).contains("切到别的 App 也能继续听"))
    }

    // MARK: - App 图标快捷入口口径

    func testAppShortcutPolicyRecognizeType() {
        XCTAssertEqual(AppShortcutPolicy.recognizeType, "com.jz.musichelper.recognize")
        XCTAssertTrue(AppShortcutPolicy.isRecognize("com.jz.musichelper.recognize"))
        XCTAssertFalse(AppShortcutPolicy.isRecognize("com.jz.musichelper.other"))
    }
}
