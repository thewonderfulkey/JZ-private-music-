#!/usr/bin/env python3
"""G34 M8-8 播放/歌词/行统一/歌单广场契约（2026-12-24，老板 5 条 + 4 条拍板）。

抓什么（这些错误都能编译、都能“看起来没事”，但会在真机/下一次改动里复发）：
  R1 音频确认落点：AudioPlayerPort.seek 必须返回 TimeInterval；engine 把 audio.seek 的返回值
     作为 .seekSettled 的 position；reducer 用 settleSeek(position:) 写入，不再用请求目标冒充已确认位置。
  R2 单一显示位置：PlayerModel 不得自己存 seekRevision（必须从 state.seekRevision 读）；
     进度条/时间/歌词共用 displayPosition/scrubPreview；ProgressPane 不得再自己留 dragFraction；
     歌词滚动必须用 lyricAdvance spring，保留 ignoreGesture 防 seek 手势回写。
  R3 行统一：下载行 / 识曲其他版本必须走 SongRow，不得自己再画 TrackArtwork/JZRowButton；
     下载页注入收藏、行清零 inset/隐藏分隔线；SongRow 只加可选能力（footer/selection/titleBadge）。
  R4 歌单广场：三 lane（kuwoHot/kuwoNew/netease）分别预载；请求态与已呈现态分离；内容 identity 只看
     presentedLane；不得再用 source/model.sort 直接驱动页面转场；撤掉 selectSort 清空模型。
  R5 回归抓点：关键 UI 用例必须在（手动歌词浏览后拖进度、首次切源/切排序、识曲行 80 高）。

为什么编译器管不了：两套 seek 修订号、请求目标/音频落点、UI 自己留 dragFraction、下载行自绘、
loading 当转场目标——类型都对，行为在并发/首次加载时才错。

用法：python tools/gates/g34_m8_8_contracts.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    line_of,
    main_gate,
    read_text,
    strip_comments_and_strings,
)

GATE_ID = "G34"
TITLE = "M8-8 播放/歌词/行统一/广场契约"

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


def _code(raw: str) -> str:
    return strip_comments_and_strings(raw)


class Ctx:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.v: list[Violation] = []

    def raw(self, rel: str) -> str | None:
        path = self.root / rel
        if not path.is_file():
            return None
        return read_text(path)

    def need(self, rel: str, patterns: tuple[str, ...], message: str = "") -> None:
        raw = self.raw(rel)
        if raw is None:
            self.v.append(Violation(path=rel, line=1, rule=GATE_ID, message="缺少契约锚点文件"))
            return
        code = _code(raw)
        for pattern in patterns:
            if re.search(pattern, code, re.S) is None:
                self.v.append(Violation(
                    path=rel, line=1, rule=GATE_ID,
                    message=message or f"缺少契约 `{pattern}`（M8-8 修复不得回退）",
                ))

    def need_raw(self, rel: str, patterns: tuple[str, ...], message: str = "") -> None:
        raw = self.raw(rel)
        if raw is None:
            self.v.append(Violation(path=rel, line=1, rule=GATE_ID, message="缺少契约锚点文件"))
            return
        for pattern in patterns:
            if re.search(pattern, raw, re.S) is None:
                self.v.append(Violation(
                    path=rel, line=1, rule=GATE_ID,
                    message=message or f"缺少契约 `{pattern}`（M8-8 修复不得回退）",
                ))

    def forbid(self, rel: str, patterns: tuple[str, ...], message: str) -> None:
        raw = self.raw(rel)
        if raw is None:
            self.v.append(Violation(path=rel, line=1, rule=GATE_ID, message="缺少契约锚点文件"))
            return
        code = _code(raw)
        for pattern in patterns:
            match = re.search(pattern, code, re.S)
            if match is not None:
                self.v.append(Violation(
                    path=rel, line=line_of(code, match.start()), rule=GATE_ID,
                    message=message,
                ))


def _check_playhead(c: Ctx) -> None:
    c.need(PORTS, (r"func seek\(to position: TimeInterval\) async -> TimeInterval",),
           "音频 seek 必须返回实际落点（TimeInterval），UI 不得拿请求目标当已确认位置")
    c.need(AUDIO_LIVE, (r"func seek\(to position: TimeInterval\) async -> TimeInterval",),
           "AudioPortLive.seek 必须返回实际 currentTime")
    c.need(ENGINE, (r"\.seekSettled\(", r"position:\s*landed"),)
    c.need(PLAYBACK, (
        r"case seekSettled\(generation: UInt64, token: UInt64, position: TimeInterval\)",
        r"mutating func settleSeek\(position: TimeInterval\)",
        r"guard pendingSeekToken == nil else \{ return false \}",
    ), "reducer 必须用音频确认落点结算；在途期间旧 tick 一律忽略")
    c.need(REDUCER, (r"state\.settleSeek\(position:",), "seekSettled 必须写音频确认落点")
    c.forbid(PLAYER_MODEL, (
        r"seekRevision\s*(\+=|&+=)",
        r"var\s+seekRevision\s*:\s*UInt64\s*=",
        r"public\s+private\(set\)\s+var\s+seekRevision",
    ), "PlayerModel 不得再自存/自增 seekRevision（唯一真源是 PlaybackState.seekRevision）")
    c.need(PLAYER_MODEL, (
        r"public var seekRevision: UInt64 \{ state\.seekRevision \}",
        r"public var displayPosition: TimeInterval",
        r"public private\(set\) var scrubPreview",
        r"func updateScrub\(to position: TimeInterval\)",
        r"func endScrub\(\)",
    ), "进度条/时间/歌词必须共用一个显示位置（ scrubPreview ?? state.position ）")
    c.need(PROGRESS, (r"model\.updateScrub\(to:", r"model\.displayPosition"),
           "ProgressPane 必须把拖动预览交给 PlayerModel，不能自己留第二份位置")
    c.forbid(PROGRESS, (r"dragFraction",), "ProgressPane 不得再自己存 dragFraction")
    c.need(LYRICS, (
        r"MotionPolicies\.lyricAdvanceResponse",
        r"MotionPolicies\.lyricAdvanceDamping",
        r"ignoreGesture",
        r"model\.isScrubbing",
    ), "歌词滚动必须走 lyricAdvance spring，并处理 seek/手势竞态与拖动预览")
    c.forbid(LYRICS, (r"lyricFastScrollSeconds",), "歌词滚动不得回退到 easeInOut(lyricFastScrollSeconds)")
    c.need(LYRIC_ROW, (r"lineHeightReserve", r"lyricOtherScale"),
           "歌词行必须为当前行字号预留行高并做当前行缩放动画（邻行渐隐/换行不抖）")


def _check_local_flac_backend(c: Ctx) -> None:
    """R6 本地 FLAC 帧精确后端（KB-0041）：AVPlayer 播 FLAC 的 currentTime 不是真实落点。"""
    raw = c.raw(AUDIO_LIVE)
    if raw is not None:
        code = _code(raw)
        route = re.search(r"LocalLosslessPlaybackPolicy\.usesFrameAccurateBackend\(url:\s*url\)", code)
        load = re.search(r"loadLocalLossless\(url:\s*url,\s*at:\s*position\)", code)
        if route is None or load is None:
            c.v.append(Violation(
                path=AUDIO_LIVE, line=1, rule=GATE_ID,
                message="AudioPortLive.load 必须先按 LocalLosslessPlaybackPolicy 分流本地 FLAC 到帧精确后端（KB-0041）",
            ))
        else:
            avplayer = re.search(r"AVPlayerItem\(url:\s*url\)", code)
            if avplayer is not None and avplayer.start() < route.start():
                c.v.append(Violation(
                    path=AUDIO_LIVE, line=line_of(code, route.start()), rule=GATE_ID,
                    message="本地 FLAC 必须在构造 AVPlayerItem 之前分流（不得先走 AVPlayer，KB-0041）",
                ))
    c.need(LOCAL_LOSSLESS, (
        r"AVAudioFile\(forReading:\s*url\)",
        r"AVAudioPlayerNode\(\)",
        r"scheduleSegment\(",
        r"playerTime\(forNodeTime:",
    ), "本地 FLAC 帧精确后端必须用 AVAudioFile+AVAudioPlayerNode 按采样帧定位（KB-0041）")
    c.forbid(LOCAL_LOSSLESS, (r"\bAVPlayer\b", r"\bAVPlayerItem\b"),
             "本地 FLAC 帧精确后端不得回退 AVPlayer（KB-0041）")


def _check_rows(c: Ctx) -> None:
    c.need(DOWNLOAD_ROW, (
        r"SongRow\(",
        r"footer:",
        r"delaysAction:",
        r"selection:",
        r"accessibilityValue:",
    ), "下载行必须复用 SongRow（footer/delaysAction/selection/accessibilityValue 可选能力）")
    c.forbid(DOWNLOAD_ROW, (r"JZRowButton\(", r"TrackArtwork\("),
             "下载行不得再自绘封面/行壳（统一由 SongRow 渲染）")
    c.need(DOWNLOADS_SCREEN, (
        r"DownloadRow\(",
        r"isFavorite:",
        r"onToggleFavorite:",
        r"favorites\?\.start\(\)",
        r"listRowInsets\(EdgeInsets\(\)\)",
        r"listRowSeparator\(\.hidden\)",
    ), "下载页必须注入收藏、清 List 默认 inset/分隔线、状态与音质·体积走共用的菜单/朗读出口")
    c.need_raw(DOWNLOADS_SCREEN, (
        r"DownloadRow\.displayStatus",
        r"DownloadRow\.displayMetadata",
        r"downloads\.row\.info",
    ), "下载页长按菜单/朗读必须共用 DownloadRow 的状态与音质·体积出口")
    c.need(ROOT_SHELL, (
        r"DownloadsScreen\(.*?favorites:\s*favorites",
    ), "RootShellView 必须把全站 FavoriteModel 注入 DownloadsScreen（下载行心形与收藏共享状态）")
    c.need(RECOGNIZE_ROW, (r"SongRow\(",), "识曲其他版本必须复用 SongRow")
    c.forbid(RECOGNIZE_ROW, (r"JZRowButton\(", r"TrackArtwork\("),
             "识曲其他版本不得再自绘 44 封面/行壳")
    c.need(SONG_ROW, (
        r"footer: AnyView\?",
        r"delaysAction: Bool",
        r"selection: Bool\?",
        r"titleBadge: String\?",
        r"accessibilityValue: String\?",
    ), "SongRow 只允许追加向后兼容的可选能力参数，默认视觉不得改")
    c.forbid(SONG_ROW, (
        r"showsPlatformChip\s*:\s*Bool\s*=\s*true\s*,\s*\n\s*coverSide",
    ), "SongRow 不得新增调用方可调样式参数（coverSide/fontSize/inset）")


def _check_square(c: Ctx) -> None:
    c.need(SQUARE_SCREEN, (
        r"PlaylistSquareLane",
        r"var presentedLane: PlaylistSquareLane",
        r"requestedLane",
        r"reconcilePresentedLane",
        r"kuwoHot\.start\(\)",
        r"kuwoNew\.start\(\)",
        r"netease\.start\(\)",
        r"presentedLane\.rawValue",
        r"isSettled\(",
        r"phase\(for:",
    ), "歌单广场必须三 lane 预载、请求态/已呈现态分离、已落定才提交转场")
    c.forbid(SQUARE_SCREEN, (
        r"\.animation\([^\n]*value:\s*source",
        r"\.animation\([^\n]*value:\s*model\.sort",
        r"\(\"?source\.rawValue",
    ), "不得再用 source / model.sort 直接驱动内容身份与页面转场（loading 会被当转场目标）")
    c.need(SQUARE_MODEL, (
        r"public let sort: PlaylistSquareSort",
        r"init\(repository: any DiscoverRepositoryProtocol, sort: PlaylistSquareSort",
    ), "酷我热门/最新必须是两个独立 lane（排序构造时固定，切排序不清空另一条）")
    c.forbid(SQUARE_MODEL, (r"func selectSort\(",),
             "不得保留切排序清空模型/重载的旧路径（由页面切 lane 完成）")


def _check_tests(c: Ctx) -> None:
    c.need(PLAYER_UITESTS, (r"testProgressSeekResetsManualLyricBrowsing",),
           "缺「手动歌词浏览后拖进度必须回到当前」UI 用例")
    c.need(DISCOVER_UITESTS, (
        r"testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads",
        r"testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads",
    ), "缺歌单广场首次切源/切排序保留已呈现内容的 UI 用例")
    c.need(RECOGNIZE_UITESTS, (r"frame\.height,\s*80",),
           "识曲其他版本行高判据必须同步为 SongRow 的 80")


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult(detail="未发现 ios-v3（跳过）")
    c = Ctx(root)
    _check_playhead(c)
    _check_local_flac_backend(c)
    _check_rows(c)
    _check_square(c)
    _check_tests(c)
    return ScanResult(violations=c.v,
                      detail=f"M8-8 播放/歌词/行/广场 {len(c.v)} 处违反")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
