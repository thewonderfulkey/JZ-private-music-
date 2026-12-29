#!/usr/bin/env python3
"""G34 的考试：M8-8 播放/歌词/行统一/歌单广场契约逐条红/绿。

用法：python tools/gates/g34_m8_8_contracts_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g34_m8_8_contracts.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
UITESTS = "ios-v3/UITests"

PORTS = f"{DOMAIN}/Ports.swift"
PLAYBACK = f"{CORE}/Playback.swift"
REDUCER = f"{CORE}/PlaybackReducer.swift"
ENGINE = f"{DOMAIN}/Playback/PlaybackEngine.swift"
AUDIO_LIVE = f"{AUDIO}/AudioPortLive.swift"
LOCAL_LOSSLESS = f"{AUDIO}/LocalLosslessAudioPlayer.swift"
PLAYER_MODEL = f"{FEATURES}/Player/PlayerModel.swift"
PROGRESS = f"{FEATURES}/Player/ProgressPane.swift"
LYRICS = f"{FEATURES}/Player/LyricsList.swift"
LYRIC_ROW = f"{FEATURES}/Player/LyricLineRow.swift"
DOWNLOAD_ROW = f"{FEATURES}/Download/DownloadRow.swift"
DOWNLOADS_SCREEN = f"{FEATURES}/Download/DownloadsScreen.swift"
RECOGNIZE_ROW = f"{FEATURES}/Recognize/RecognizeVersionRow.swift"
SONG_ROW = f"{FEATURES}/Library/SongRow.swift"
ROOT_SHELL = f"{FEATURES}/Shell/RootShellView.swift"
SQUARE_SCREEN = f"{FEATURES}/Discover/Detail/PlaylistSquareScreen.swift"
SQUARE_MODEL = f"{FEATURES}/Discover/Detail/PlaylistSquareModel.swift"
PLAYER_UITESTS = f"{UITESTS}/PlayerUITests.swift"
DISCOVER_UITESTS = f"{UITESTS}/DiscoverUITests.swift"
RECOGNIZE_UITESTS = f"{UITESTS}/RecognizeUITests.swift"

BASE: dict[str, str] = {
    PORTS: "protocol AudioPlayerPort { func seek(to position: TimeInterval) async -> TimeInterval }\n",
    AUDIO_LIVE: """final class AudioPortLive {
    func seek(to position: TimeInterval) async -> TimeInterval { return current }
    func load(_ url: URL, at position: TimeInterval) {
        if LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(url: url) {
            loadLocalLossless(url: url, at: position)
            return
        }
        _ = AVPlayerItem(url: url)
    }
}
""",
    LOCAL_LOSSLESS: """final class LocalLosslessAudioPlayer {
    init(url: URL) throws { _ = try AVAudioFile(forReading: url); _ = AVAudioPlayerNode() }
    func schedule() { node.scheduleSegment(f); _ = node.playerTime(forNodeTime: t) }
}
""",
    ENGINE: "func performSeek() { await send(.seekSettled(generation: g, token: t, position: landed)) }\n",
    PLAYBACK: """enum PlaybackEvent { case seekSettled(generation: UInt64, token: UInt64, position: TimeInterval) }
struct PlaybackState {
    mutating func settleSeek(position: TimeInterval) { pendingSeekToken = nil }
    mutating func applyTick(position: TimeInterval) -> Bool {
        guard pendingSeekToken == nil else { return false }
        return true
    }
}
""",
    REDUCER: "func done() { _ = state.settleSeek(position: position) }\n",
    PLAYER_MODEL: """final class PlayerModel {
    public var seekRevision: UInt64 { state.seekRevision }
    public var displayPosition: TimeInterval { scrubPreview ?? state.position }
    public private(set) var scrubPreview: TimeInterval?
    func updateScrub(to position: TimeInterval) {}
    func endScrub() {}
}
""",
    PROGRESS: "func draw() { model.updateScrub(to: target); let x = model.displayPosition }\n",
    LYRICS: """func scroll() {
    let a = MotionPolicies.lyricAdvanceResponse
    let b = MotionPolicies.lyricAdvanceDamping
    if ignoreGesture { return }
    if model.isScrubbing { return }
}
""",
    LYRIC_ROW: "let a = lineHeightReserve; let b = PlayerLayout.lyricOtherScale\n",
    DOWNLOAD_ROW: """struct DownloadRow {
    var body: some View {
        SongRow(track: t, footer: f, delaysAction: false, selection: nil, accessibilityValue: nil)
    }
}
""",
    DOWNLOADS_SCREEN: """struct DownloadsScreen {
    let favorites = f
    var body: some View {
        DownloadRow(item: i, isFavorite: true, onToggleFavorite: nil)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        _ = DownloadRow.displayStatus
        _ = DownloadRow.displayMetadata
        let _ = "downloads.row.info"
        await favorites?.start()
    }
}
""",
    ROOT_SHELL: "final class RootShellView { var body: some View { DownloadsScreen(model: m, favorites: favorites) } }\n",
    RECOGNIZE_ROW: "struct RecognizeVersionRowView { var body: some View { SongRow(track: t) } }\n",
    SONG_ROW: """struct SongRow {
    let footer: AnyView?
    let delaysAction: Bool
    let selection: Bool?
    let titleBadge: String?
    let accessibilityValue: String?
}
""",
    SQUARE_SCREEN: """struct PlaylistSquareScreen {
    let lane: PlaylistSquareLane
    var presentedLane: PlaylistSquareLane
    var requestedLane: PlaylistSquareLane
    func reconcilePresentedLane() { _ = isSettled(x); _ = phase(for: x) }
    var id: String { presentedLane.rawValue }
    func preload() async {
        _ = kuwoHot.start()
        _ = kuwoNew.start()
        _ = netease.start()
    }
}
""",
    SQUARE_MODEL: """final class PlaylistSquareModel {
    public let sort: PlaylistSquareSort
    init(repository: any DiscoverRepositoryProtocol, sort: PlaylistSquareSort = .hot) {}
}
""",
    PLAYER_UITESTS: "func testProgressSeekResetsManualLyricBrowsing() {}\n",
    DISCOVER_UITESTS: """func testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads() {}
func testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads() {}
""",
    RECOGNIZE_UITESTS: "XCTAssertEqual(versionRow0.frame.height, 80, accuracy: 1)\n",
}


def _fixture(root: Path) -> None:
    (root / "ios-v3").mkdir(parents=True, exist_ok=True)
    for rel, text in BASE.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _replace(root: Path, rel: str, old: str, new: str) -> None:
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"夹具错误：{rel} 找不到 {old!r}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _append(root: Path, rel: str, extra: str) -> None:
    path = root / rel
    path.write_text(path.read_text(encoding="utf-8") + extra, encoding="utf-8")


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run([sys.executable, str(GATE), "--root", str(root)],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


def _case(name: str, mutate, expect_red: bool = True) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _fixture(root)
        mutate(root)
        code, out = _run(root)
        if expect_red and code == 0:
            raise SystemExit(f"✘ {name}：应红但绿了\n{out}")
        if not expect_red and code != 0:
            raise SystemExit(f"✘ {name}：应绿但红了\n{out}")


def main() -> int:
    _case("齐全（M8-8 契约全部满足）", lambda r: None, expect_red=False)
    _case("无 ios-v3 跳过", lambda r: _remove_ios(r), expect_red=False)

    # R1 音频确认落点
    _case("R1 seek 回退为不返回落点", lambda r: _replace(
        r, PORTS, "async -> TimeInterval", "async"))
    _case("R1 AudioPortLive 丢返回落点", lambda r: _replace(
        r, AUDIO_LIVE, "async -> TimeInterval", "async"))
    _case("R1 engine 不传音频落点", lambda r: _replace(
        r, ENGINE, "position: landed", "position: requested"))
    _case("R1 reducer 丢 settleSeek", lambda r: _replace(
        r, REDUCER, "state.settleSeek(position: position)", "state.position = position"))
    _case("R1 Playback 在途 tick 也能结算", lambda r: _replace(
        r, PLAYBACK, "guard pendingSeekToken == nil else { return false }", "if pendingSeekToken == nil { }"))

    # R6 本地 FLAC 帧精确后端（KB-0041）
    _case("R6 AudioPortLive 丢本地 FLAC 分流", lambda r: _replace(
        r, AUDIO_LIVE, "if LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(url: url) {",
        "if false {"))
    _case("R6 本地 FLAC 后端丢 scheduleSegment", lambda r: _replace(
        r, LOCAL_LOSSLESS, "scheduleSegment(", "scheduleBuffer("))
    _case("R6 本地 FLAC 后端丢 playerTime 时钟", lambda r: _replace(
        r, LOCAL_LOSSLESS, "playerTime(forNodeTime: t)", "currentTime()"))
    _case("R6 本地 FLAC 后端回退 AVPlayer", lambda r: _append(
        r, LOCAL_LOSSLESS, "\nlet p = AVPlayer()\n"))

    # R2 单一显示位置 / 歌词动效
    _case("R2 PlayerModel 自存 seekRevision", lambda r: _append(
        r, PLAYER_MODEL, "\nvar seekRevision: UInt64 = 0\n"))
    _case("R2 PlayerModel 自增 seekRevision", lambda r: _append(
        r, PLAYER_MODEL, "\nfunc bump() { seekRevision += 1 }\n"))
    _case("R2 ProgressPane 自留 dragFraction", lambda r: _append(
        r, PROGRESS, "\n@State private var dragFraction: Double?\n"))
    _case("R2 歌词回退 easeInOut", lambda r: _append(
        r, LYRICS, "\nlet x = lyricFastScrollSeconds\n"))
    _case("R2 歌词丢 spring", lambda r: _replace(
        r, LYRICS, "MotionPolicies.lyricAdvanceResponse", "0.3"))
    _case("R2 歌词丢手势保护", lambda r: _replace(
        r, LYRICS, "if ignoreGesture { return }", ""))

    # R3 行统一
    _case("R3 下载行回退 JZRowButton", lambda r: _append(
        r, DOWNLOAD_ROW, "\nlet b = JZRowButton()\n"))
    _case("R3 下载行自绘封面", lambda r: _append(
        r, DOWNLOAD_ROW, "\nlet a = TrackArtwork()\n"))
    _case("R3 下载页丢收藏注入", lambda r: _replace(
        r, ROOT_SHELL, "favorites: favorites", "favorites: nil"))
    _case("R3 下载行丢收藏态入参", lambda r: _replace(
        r, DOWNLOADS_SCREEN, "isFavorite: true, onToggleFavorite: nil", ""))
    _case("R3 下载页丢 inset 清零", lambda r: _replace(
        r, DOWNLOADS_SCREEN, ".listRowInsets(EdgeInsets())", ""))
    _case("R3 下载页丢菜单/朗读共用出口", lambda r: _replace(
        r, DOWNLOADS_SCREEN, "DownloadRow.displayStatus", "statusText"))
    _case("R3 识曲版本行回退 JZRowButton", lambda r: _append(
        r, RECOGNIZE_ROW, "\nlet b = JZRowButton()\n"))
    _case("R3 SongRow 丢可选能力", lambda r: _replace(
        r, SONG_ROW, "let footer: AnyView?", "let footer: AnyView"))
    _case("R3 识曲版本行高回退 72", lambda r: _replace(
        r, RECOGNIZE_UITESTS, "frame.height, 80", "frame.height, 72"))

    # R4 歌单广场
    _case("R4 内容身份回退 source.rawValue", lambda r: _replace(
        r, SQUARE_SCREEN, "presentedLane.rawValue", "(source.rawValue"))
    _case("R4 转场回退 value: source", lambda r: _append(
        r, SQUARE_SCREEN, "\nlet a = x.animation(nil, value: source)\n"))
    _case("R4 转场回退 value: model.sort", lambda r: _append(
        r, SQUARE_SCREEN, "\nlet a = x.animation(nil, value: model.sort)\n"))
    _case("R4 丢一条预载", lambda r: _replace(
        r, SQUARE_SCREEN, "_ = kuwoNew.start()", ""))
    _case("R4 丢请求/呈现分离", lambda r: _replace(
        r, SQUARE_SCREEN, "var presentedLane: PlaylistSquareLane", "var source: PlaylistSquareLane"))
    _case("R4 模型回退 selectSort", lambda r: _append(
        r, SQUARE_MODEL, "\nfunc selectSort() {}\n"))

    # R5 UI 抓点
    _case("R5 丢拖进度复位 UI 用例", lambda r: _replace(
        r, PLAYER_UITESTS, "testProgressSeekResetsManualLyricBrowsing", "testSeek"))
    _case("R5 丢首次切源 UI 用例", lambda r: _replace(
        r, DISCOVER_UITESTS, "testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads", "testSquare"))
    _case("R5 丢首次切排序 UI 用例", lambda r: _replace(
        r, DISCOVER_UITESTS, "testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads", "testSort"))

    print(f"G34 考试：全部通过")
    return 0


def _remove_ios(root: Path) -> None:
    import shutil
    shutil.rmtree(root / "ios-v3")


if __name__ == "__main__":
    sys.exit(main())
