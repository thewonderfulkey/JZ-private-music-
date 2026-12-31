import XCTest
import Foundation
@testable import JZCore

/// 识曲持续识别会话策略 + 系统实时活动快照策略（T107；纯逻辑，可单测）。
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

    // MARK: - RecognizeSessionPolicy（noMatch 续轮；result/failed/idle 停）

    func testSessionPolicyContinuesOnlyAfterNoMatch() {
        XCTAssertTrue(RecognizeSessionPolicy.shouldContinue(after: .noMatch),
                      "没听出来必须自动再听一轮")
        XCTAssertFalse(RecognizeSessionPolicy.shouldContinue(after: .result),
                       "识别出结果必须停")
        XCTAssertFalse(RecognizeSessionPolicy.shouldContinue(after: .failed),
                       "权限/采集/通道失败必须停（不自动重试）")
        XCTAssertFalse(RecognizeSessionPolicy.shouldContinue(after: .idle),
                       "取消/空闲必须停")
        XCTAssertFalse(RecognizeSessionPolicy.shouldContinue(after: .listening),
                       "listening 不是续轮判定点")
        XCTAssertFalse(RecognizeSessionPolicy.shouldContinue(after: .resolving),
                       "resolving 不是续轮判定点")
    }

    // MARK: - RecognizeActivityPolicy（何时发）

    func testSnapshotIsNilWhenAppActive() {
        let state = RecognizeActivityState.result(result(
            heard: candidate("晴天"), main: track("m1", "晴天")))
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: state, sessionActive: false, appActive: true),
                     "App 在前台不发小卡（App 内不显示）")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .listening(remainingSeconds: 12, totalSeconds: 12),
                                                      sessionActive: true, appActive: true))
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .idle,
                                                      sessionActive: false, appActive: false),
                     "idle → nil")
        XCTAssertNil(RecognizeActivityPolicy.snapshot(for: .idle,
                                                      sessionActive: true, appActive: true))
    }

    // MARK: - RecognizeActivityPolicy（listening 秒数）

    func testListeningSnapshotCarriesRemainingAndTotal() {
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 7, totalSeconds: 15),
            sessionActive: true, appActive: false)
        XCTAssertEqual(snapshot?.phase, .listening)
        XCTAssertEqual(snapshot?.remainingSeconds, 7)
        XCTAssertEqual(snapshot?.totalSeconds, 15)
        XCTAssertEqual(snapshot?.title, "")
        XCTAssertEqual(snapshot?.artist, "")

        let clampedLow = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: -3, totalSeconds: 12),
            sessionActive: true, appActive: false)
        XCTAssertEqual(clampedLow?.remainingSeconds, 0)
        XCTAssertEqual(clampedLow?.totalSeconds, 12)

        let clampedHigh = RecognizeActivityPolicy.snapshot(
            for: .listening(remainingSeconds: 99, totalSeconds: 12),
            sessionActive: true, appActive: false)
        XCTAssertEqual(clampedHigh?.remainingSeconds, 12)
        XCTAssertEqual(clampedHigh?.totalSeconds, 12)
    }

    // MARK: - RecognizeActivityPolicy（结果标题/歌手与 result.main 同源）

    func testResultSnapshotTakesMainTitleAndArtist() {
        let heard = candidate("晴天 (片段)", mark: .unknown)
        let main = track("m1", "晴天", artists: ["周杰伦", "方文山"])
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: heard, main: main)),
            sessionActive: false, appActive: false)
        XCTAssertEqual(snapshot?.phase, .result)
        XCTAssertEqual(snapshot?.title, "晴天", "结果标题取 result.main")
        XCTAssertEqual(snapshot?.artist, "周杰伦/方文山", "结果歌手取 result.main.artistLine")
        XCTAssertEqual(snapshot?.remainingSeconds, 0)
        XCTAssertEqual(snapshot?.totalSeconds, 0)
    }

    func testResultSnapshotFallsBackToHeardWhenMainIsNil() {
        // 与 RecognizeResultCard 同口径：无 main 时显示听到的候选（标题/歌手同源）。
        let heard = candidate("晴天", artists: ["周杰伦"])
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .result(result(heard: heard, main: nil)),
            sessionActive: false, appActive: false)
        XCTAssertEqual(snapshot?.phase, .result)
        XCTAssertEqual(snapshot?.title, "晴天")
        XCTAssertEqual(snapshot?.artist, "周杰伦")
    }

    // MARK: - RecognizeActivityPolicy（resolving / noMatch / failed）

    func testResolvingSnapshot() {
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .resolving, sessionActive: true, appActive: false)
        XCTAssertEqual(snapshot?.phase, .resolving)
        XCTAssertEqual(snapshot?.remainingSeconds, 0)
        XCTAssertEqual(snapshot?.totalSeconds, 0)
    }

    func testNoMatchSnapshotOnlyWhileSessionIsActive() {
        XCTAssertNil(RecognizeActivityPolicy.snapshot(
            for: .noMatch, sessionActive: false, appActive: false),
            "会话已结束的 noMatch 不挂实时活动")
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .noMatch, sessionActive: true, appActive: false)
        XCTAssertEqual(snapshot?.phase, .noMatch)
    }

    func testFailedSnapshotKeepsFailureCopy() {
        let snapshot = RecognizeActivityPolicy.snapshot(
            for: .failed(title: "需要麦克风权限", detail: "到设置里打开再试。"),
            sessionActive: false, appActive: false)
        XCTAssertEqual(snapshot?.phase, .failed)
        XCTAssertEqual(snapshot?.failureTitle, "需要麦克风权限")
        XCTAssertEqual(snapshot?.failureDetail, "到设置里打开再试。")
        XCTAssertEqual(snapshot?.title, "")
        XCTAssertEqual(snapshot?.artist, "")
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
    }

    // MARK: - 文案（新文案只在 JZCore RecognizeCopy）

    func testRetryAndActivityCopy() {
        XCTAssertEqual(RecognizeCopy.sessionRetryingTitle, "没听出来，继续听…")
        XCTAssertFalse(RecognizeCopy.sessionRetryingDetail.isEmpty)
        XCTAssertEqual(RecognizeCopy.activityListening(12), "正在识别 12s")
        XCTAssertEqual(RecognizeCopy.activityListeningTotal(15), "共 15s")
        XCTAssertEqual(RecognizeCopy.activityCountdown(8), "8s")
        XCTAssertEqual(RecognizeCopy.activityResolving, "正在辨认")
        XCTAssertEqual(RecognizeCopy.activityRecognized, "已识别")
        XCTAssertEqual(RecognizeCopy.activityNoMatch, "没听出来继续听")
        XCTAssertEqual(RecognizeCopy.activityFailed, "识别失败")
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
