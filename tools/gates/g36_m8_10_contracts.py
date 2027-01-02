#!/usr/bin/env python3
"""G36 M8-10 交互整改契约（2026-12-25）。

背景：老板 12-25 录屏 15 项反馈：点击反馈只有收藏页合格、歌单广场热门/最新难看、网易歌单只显示 30 张、
播放页点歌手直接跳搜索、歌手大全无搜索、队列亮带/音波不全、歌词白色焦点行不稳、浅色太亮、
导入歌单藏设置、发现标题缺设计、下载歌手筛选难找、搜索页留旧词/不自动弹键盘。
本闸防止这 15 项与后续对话里再被改回去。

规则：
  R1  点击反馈单源（M8-11 收窄）：TapFeedback 提供 JZTapFlashBand；只有 SongRow 的
      JZRowShell(feedback: .diffuse) 使用扩散亮带；普通按钮/卡片/非歌曲行只用缩放+压暗
  R2  歌单广场排序：热门/最新改分段控件（保留旧标识），不再回 FilterPill 胶囊
  R3  网易歌单真分页：端口带 offset、仓库 page→offset、解析 total、模型 loadMore、缓存 v2、页尾进度/到底
  R4  播放页歌手：歌手大全同源查找 + 多歌手旧式 chooser + 搜索兜底；详情 sheet 复用完整歌手页
  R5  全局键盘外任意触摸（含滑动）收起（窗口手势不吞点击；输入框不触发）
  R6  队列：整行亮带 + 当前行音波 repeatForever + Reduce Motion
  R7  歌词：自动跟随=当前行白底常显；手动浏览=屏幕中央固定白底常显（行内白底不跟随切换）
  R8  浅色米纸底令牌（#F4EFE5）+ 测试钉子
  R9  导入歌单入口移到发现页侧栏；设置移除
  R10 发现标题重设计（衬线标题 + DISCOVER 眉题）+ 搜索入口走统一 openSearch + 搜索页自动聚焦
  R11 下载页入口（M8-12 2026-12-26）：搜索框替代歌手筛选入口；去掉保存位置/左侧导入/存储自检/补全进度
  R12 回归测试必须在（core/domain/UI 关键用例名）
  R13 M8-12 12 项真机反馈契约（立即开播放页/队列居中/加载无小字/转场后聚焦/分段条/体积单位/网易全量）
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

GATE_ID = "G36"
TITLE = "M8-10 交互整改契约"

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
JZUI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"
APP = "ios-v3/App"

TAP = f"{JZUI}/TapFeedback.swift"
BUTTON = f"{JZUI}/ButtonStyles.swift"
ROW = f"{JZUI}/RowButton.swift"
KEYBOARD = f"{JZUI}/KeyboardDismiss.swift"
TOKENS = f"{JZUI}/DesignTokens.swift"

DISCOVER_SCREEN = f"{FEATURES}/Discover/Home/DiscoverScreen.swift"
SQUARE = f"{FEATURES}/Discover/Detail/PlaylistSquareScreen.swift"
SQUARE_MODEL = f"{FEATURES}/Discover/Detail/NeteasePlaylistSquareModel.swift"
SORT_CONTROL = f"{FEATURES}/Discover/Shared/DiscoverListControls.swift"
DIRECTORY_MODEL = f"{FEATURES}/Discover/Detail/ArtistDirectoryModel.swift"
DIRECTORY_SCREEN = f"{FEATURES}/Discover/Detail/ArtistDirectoryScreen.swift"
DOWNLOAD_HEADER = f"{FEATURES}/Download/DownloadHeader.swift"
DOWNLOAD_HEADER_CONTAINER = f"{FEATURES}/Download/DownloadHeaderContainer.swift"
DOWNLOAD_PICKER = f"{FEATURES}/Download/DownloadArtistPickerSheet.swift"
DOWNLOADS_SCREEN = f"{FEATURES}/Download/DownloadsScreen.swift"
PLAYER = f"{FEATURES}/Player/PlayerScreen.swift"
PLAYER_SHEET = f"{FEATURES}/Player/PlayerArtistSheet.swift"
QUEUE = f"{FEATURES}/Player/QueueSheet.swift"
LYRICS_LIST = f"{FEATURES}/Player/LyricsList.swift"
LYRIC_ROW = f"{FEATURES}/Player/LyricLineRow.swift"
LYRICS_PANE = f"{FEATURES}/Player/LyricsPane.swift"
SONG_ROW = f"{FEATURES}/Library/SongRow.swift"
LYRICS_POLICY = f"{CORE}/Policies/LyricsHighlightPolicy.swift"
PLAYER_STYLE = f"{FEATURES}/Player/PlayerStyle.swift"
SETTINGS = f"{FEATURES}/Settings/SettingsScreen.swift"
ROOT_SHELL = f"{FEATURES}/Shell/RootShellView.swift"
ROOT_MODEL = f"{FEATURES}/Shell/RootViewModel.swift"
SIDEBAR = f"{FEATURES}/Shell/SidebarOverlay.swift"
SEARCH_SCREEN = f"{FEATURES}/Search/SearchScreen.swift"
SEARCH_HEADER = f"{FEATURES}/Search/SearchHeader.swift"
TRANSITION = f"{JZUI}/TransitionCompletion.swift"
PLAYER_MODEL = f"{FEATURES}/Player/PlayerModel.swift"
PROGRESS_PANE = f"{FEATURES}/Player/ProgressPane.swift"
DOWNLOAD_QUERIES = f"{CORE}/DownloadQueries.swift"
NETEASE_REMOTE = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/PlaylistImport/NeteasePlaylistRemote.swift"
DEMO_S2 = "ios-v3/App/DemoDiscoverS2.swift"
RETRY_POLICY = f"{CORE}/Policies/RetryPolicies.swift"
SEARCH_RESCUE = f"{DOMAIN}/Stream/SearchRescue.swift"
STREAM_ENGINE = f"{DOMAIN}/Stream/StreamEngine.swift"
SEARCH_ADAPTERS = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Search/SearchAdapters.swift"
STREAM_SUPPORT = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/StreamAdapterSupport.swift"
STREAM_CORE = f"{CORE}/Stream.swift"
KUWO_KUGOU_STREAM_ADAPTERS = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift"
# M8-13（2026-12-26 晚 9 项反馈）
ARTIST_TEXT = f"{CORE}/ArtistText.swift"
TIME_BUDGET = f"{CORE}/Time.swift"
ARTIST_DETAIL_MODEL = f"{DOMAIN}/Discover/ArtistDetailModel.swift"
DOCUMENT_PICKER = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift"
SEARCH_SUPPORT = f"{DOMAIN}/Search/Parsing/SearchParsingSupport.swift"
DISCOVER_SUPPORT = f"{DOMAIN}/Discover/Parsing/DiscoverParsingSupport.swift"
DOWNLOAD_SUPPORT = f"{FEATURES}/Download/DownloadSupportViews.swift"
DOWNLOAD_MODEL = f"{FEATURES}/Download/DownloadModel.swift"
IMPORT_SHEET = f"{FEATURES}/Download/ImportSheet.swift"
LOCAL_LIBRARY_MODEL = f"{FEATURES}/Download/LocalLibraryModel.swift"
# M8-18（2026-12-28 晚 T52/T53）：滚动手感（240pt + ease-out + 只重算头部）与导入即时反馈（等待/取消/连续进度）。
DOWNLOAD_POLICY = f"{CORE}/Policies/DownloadHeaderScrollPolicy.swift"
# M8-19（2026-12-28 晚 T54）：同一套头部滚动收缩移植到发现榜单/详情与收藏页（共享状态/观察器/文字块）。
HEADER_COLLAPSE = f"{FEATURES}/Discover/Shared/HeaderScrollCollapse.swift"
DISCOVER_SCAFFOLD = f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift"
DISCOVER_CONTROLS = f"{FEATURES}/Discover/Shared/DiscoverListControls.swift"
CHART_SCREEN = f"{FEATURES}/Discover/Detail/ChartSongsScreen.swift"
NEW_SONGS_SCREEN = f"{FEATURES}/Discover/Detail/NewSongsScreen.swift"
BILI_SCREEN = f"{FEATURES}/Discover/Detail/BiliChartScreen.swift"
PLAYLIST_DETAIL_SCREEN = f"{FEATURES}/Discover/Detail/PlaylistDetailScreen.swift"
NETEASE_PLAYLIST_DETAIL_SCREEN = f"{FEATURES}/Discover/Detail/NeteasePlaylistDetailScreen.swift"
ARTIST_DETAIL_SCREEN = f"{FEATURES}/Discover/Detail/ArtistDetailScreen.swift"
PLAYLIST_DETAIL_HERO = f"{FEATURES}/Discover/Detail/PlaylistDetailHero.swift"
ARTIST_DETAIL_HERO = f"{FEATURES}/Discover/Detail/ArtistDetailHero.swift"
IMPORTED_PLAYLIST_SCREEN = f"{FEATURES}/Library/MyPlaylists/ImportedPlaylistDetailScreen.swift"
FAVORITES_SCREEN = f"{FEATURES}/Library/FavoritesScreen.swift"
LOCAL_IMPORT_MODELS = f"{DOMAIN}/LocalLibrary/LocalImportModels.swift"
LOCAL_IMPORT_COPY = f"{CORE}/LocalImportCopy.swift"
RETRY_POLICIES = f"{CORE}/Policies/RetryPolicies.swift"
REQUEST_PACING = f"{CORE}/Policies/RequestPacing.swift"
LOCAL_LIBRARY_POLICIES = f"{CORE}/Policies/LocalLibraryPolicies.swift"
DOWNLOAD_MORE_MENU = f"{FEATURES}/Download/DownloadMoreMenu.swift"
PLAYBACK = f"{CORE}/Playback.swift"
PLAYBACK_REDUCER = f"{CORE}/PlaybackReducer.swift"
PREFETCH_REDUCER = f"{CORE}/PlaybackReducer+Prefetch.swift"
PLAYBACK_RULES = f"{CORE}/PlaybackRules.swift"
PLAYBACK_POLICIES = f"{CORE}/Policies/PlaybackPolicies.swift"
QUEUE_STARTER = f"{DOMAIN}/Playback/QueueStarter.swift"
# M8-21（2026-12-29）：下载弹窗贴底不透明 / 下载选档跨平台补源 / 下载 Tab 未开始不展示
DOWNLOAD_ENTRY = f"{FEATURES}/Download/DownloadEntry.swift"
DOWNLOAD_PANEL = f"{FEATURES}/Download/DownloadPanel.swift"
DOWNLOAD_CORE = f"{CORE}/Download.swift"
STREAM_RULES = f"{CORE}/StreamRules.swift"
DOWNLOAD_ENGINE = f"{DOMAIN}/Download/DownloadEngine.swift"

PORTS = f"{DOMAIN}/Discover/DiscoverPorts.swift"
REPO = f"{DOMAIN}/Discover/DiscoverRepository.swift"
CACHE = f"{DOMAIN}/Discover/DiscoverCache.swift"
ENDPOINTS = f"{DOMAIN}/Discover/DiscoverEndpoints.swift"
PARSER = f"{DOMAIN}/Discover/Parsing/NeteaseDiscoverParser.swift"
KUWO_ARTIST_PARSER = f"{DOMAIN}/Discover/Parsing/KuwoArtistParser.swift"
KUWO_SEARCH_PARSER = f"{DOMAIN}/Search/Parsing/KuwoSearchParser.swift"
SEARCH_BACKFILL = f"{DOMAIN}/Search/SearchCoverBackfill.swift"
SEARCH_ENGINE = f"{DOMAIN}/Search/SearchEngine.swift"
SEARCH_RESULT_ROW = f"{FEATURES}/Search/SearchResultRow.swift"
ADAPTER = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/NeteaseDiscoverAdapter.swift"
KUWO_ADAPTER = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift"
POLICIES = f"{CORE}/Policies/DiscoverPolicies.swift"
APPEARANCE = f"{CORE}/Policies/AppearancePolicies.swift"
COPY = f"{CORE}/PlaylistImportCopy.swift"
TESTS_THEME = "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/AppearanceThemeTests.swift"
LAUNCH_STORYBOARD = "ios-v3/App/Resources/LaunchScreen.storyboard"
LAUNCH_COLOR = "ios-v3/App/Resources/Assets.xcassets/LaunchPaper.colorset/Contents.json"

TEST_NAMES = (
    "testArtistSearchRulesMatchFuzzyAliasAndSubsequence",
    "testSquareNeteaseProgressCopyDoesNotPretend30IsAll",
    "testRankOrdersExactPrefixContainThenSubsequence",
    "testRankDropsAliasLikeNoiseAndKeepsOnlyBestGroup",
    "testPreparedArtistSearchMatchesLegacyMatchScore",
    "testBestMatchUsesAliasAndFallsBackToNil",
    "testKuwoArtistProfileABSParser",
    "testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage",
    "testArtistSearchRanksFuzzyResultsAndDoesNotCache",
    "testFilterArtistsUsesFuzzyNameEngine",
    "testArtistFilterIndexMatchesLegacyFilterAndSortsByCount",
    "testArtistDirectoryFuzzySearchByAlias",
    "testNeteaseSquareLoadsAllPages",
    "testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent",
    "testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent",
    "testBannerPlaylistDetailLoadsAllSongs",
    "testSidebarImportEntryOpensImportPlaylistScreen",
    "testReentryClearsPreviousQueryAndAutoFocusesKeyboard",
    "testTapOutsideKeyboardDismissesKeyboard",
    "testDragOutsideKeyboardDismissesKeyboard",
    "testLocateButtonIsAvailableAndFindsCurrentDownload",
    "testOnlyManualLyricBrowsingShowsFixedCenterPlate",
    "testTapFlashTimelineExpandsThenFades",
    "testOpenArtistOpensArtistSongSheet",
    "testMultiArtistChooserMissingFallsBackToSearch",
    "testMultiArtistChooserPicksFoundArtistAndOpensDetail",
    # M8-13（T25–T33）
    "testArtistMoreRetries503OnceThenSucceeds",
    "testArtistMoreDoesNotRetry429Or403",
    "testSplitRawJoinedCollapsesSlashRunsAndKeepsLegacyAmpersandSplitting",
    "testSanitizeFoldsSlashRunsAndTrimsEdges",
    "testAdoptQueueReplacesWholeQueueAndKeepsCurrentPlayback",
    "testPrefetchReadyIsConsumedOnItemEndedWithoutResolve",
    "testTappingCurrentSongAdoptsNewQueueWithoutReloading",
    "testPrefetchTargetsActualShuffleNextIncludingReshuffle",
    "testStalePrefetchTokenAfterAdoptQueueSameIndexIsDropped",
    # M8-14（T34–T37）
    "testLoadMoreSuccessAppendsPageImmediately",
    "testDecodeUnicodeEscapesConsumesNestedBackslashLayers",
    "testKuwoSearchRealFixtureCleansNestedEscapedAmpersandToSlashLine",
    # M8-15（T40–T43）
    "testLoadMoreFailureIsImmediateWithoutArtificialWait",
    "testArtistMoreUsesDefaultOneRetryOnTransientFailure",
    "testKuwoArtistSongsPacesConsecutiveRequests",
    "testPacingGateSpacesConsecutiveTurnsByMinInterval",
    "testArtistSongsCachesEveryPageWithinDay",
    "testKuwoParsesAlbumCoverFromWebAlbumpicShort",
    "testBackfillsMissingCoverFromOtherPlatformSameSong",
    "testClearPickerInboxesRemovesOnlyPickerCopies",
    # M8-17（T49，2026-12-28）：恢复 T31 前导入链路 + 下载页头部排版
    "testHeaderActionsAndSearchSitBelowBanner",
    "testHeaderCollapsesWhileScrollingAndKeepsControls",
    "testImportSheetChooseFileOpensSystemPicker",
    # M8-20（T60，2026-12-28）：下载页搜索聚焦保持头图/操作行（对齐收藏页）
    "testSearchKeepsHeaderBannerAndActionBarLikeFavorites",
    # M8-21（2026-12-29）：下载弹窗 / 无损下载跨平台补源 / 下载 Tab 展示口径
    "testDownloadQualityUpgradeUsesCrossPlatformLossless",
    "testDownloadQualityRescueIsSkippedWhenOwnPlatformMeetsRequestedTier",
    "testDownloadQualityRescueKeepsOwnAudioWhenNoBetterTierExists",
    "testDownloadQualityRescuePicksBestAcrossAlternates",
    "testPlaybackResolveDoesNotWaitForCrossPlatformQualityUpgrade",
    "testResolveBudgetUsesDownloadResolveWindow",
    "testOnlyStartedOrFinishedDownloadsAreListed",
    "testOnlyUnstartedDownloadsHaveNoListedItems",
    "testSatisfiesRequiresRequestedTier",
    "testLosslessBeatsHighForLosslessRequestInAnyOrder",
    "testIsActiveStillCoversPreStartStatesForStateMachine",
    "testDownloadQualityResolveSkipsLowerTierPlaybackCacheAndFindsLossless",
    "testDownloadQualityResolveReusesCacheWhenItMeetsRequestedTier",
    "testPlaybackStillReusesLowerTierCache",
    "testDownloadQualityRescueSearchUsesEightSecondBudget",
    # M8-22（2026-12-29 老板 14:26）：下载选档查全所有可查音源（《别离开》酷我妖狐真 FLAC）
    "testDownloadQualityRescueUsesMetadataSearchForPlatformsMissingFromSearch",
    "testPlaybackRescueDoesNotScanMetadataOnlyLegs",
    "testDownloadQualityLegUsesDownloadTimingProfileWhilePlaybackKeepsPlaybackProfile",
    "testStreamTimingProfilesKeepPlaybackAndDownloadSeparate",
    "testYaohuKuwoAdapterAcceptsSongTitleContainingTrackAndReturnsCandidate",
)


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
                    message=message or f"缺少契约 `{pattern}`（M8-10 交互不得回退）",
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
                    message=message or f"缺少契约 `{pattern}`（M8-10 交互不得回退）",
                ))

    def forbid(self, rel: str, patterns: tuple[str, ...], message: str) -> None:
        raw = self.raw(rel)
        if raw is None:
            self.v.append(Violation(path=rel, line=1, rule=GATE_ID, message="缺少契约锚点文件"))
            return
        code = _code(raw)
        for pattern in patterns:
            m = re.search(pattern, code, re.S)
            if m is not None:
                self.v.append(Violation(
                    path=rel, line=line_of(code, m.start()), rule=GATE_ID, message=message,
                ))

    def forbid_raw(self, rel: str, patterns: tuple[str, ...], message: str) -> None:
        raw = self.raw(rel)
        if raw is None:
            self.v.append(Violation(path=rel, line=1, rule=GATE_ID, message="缺少契约锚点文件"))
            return
        for pattern in patterns:
            m = re.search(pattern, raw, re.S)
            if m is not None:
                self.v.append(Violation(
                    path=rel, line=line_of(raw, m.start()), rule=GATE_ID, message=message,
                ))

    def test_names_present(self, names: tuple[str, ...]) -> None:
        roots = [self.root / "ios-v3/Packages/JZCoreKit/Tests",
                 self.root / "ios-v3/Packages/JZMusicAdapters/Tests",
                 self.root / "ios-v3/UITests"]
        corpus = ""
        for base in roots:
            if not base.is_dir():
                continue
            for path in base.rglob("*.swift"):
                corpus += "\n" + path.read_text(encoding="utf-8", errors="replace")
        for name in names:
            if name not in corpus:
                self.v.append(Violation(
                    path="ios-v3", line=1, rule=GATE_ID,
                    message=f"缺少 M8-10 回归测试 `{name}`",
                ))


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult(detail="未发现 ios-v3（跳过）")
    c = Ctx(root)

    # R1 点击反馈单源（M8-11：扩散亮带只给歌曲行；按真实时间自驱动，不依赖 List 隐式动画）
    c.need(TAP, (r"struct JZTapFlashBand", r"scaleEffect\(x: max\(progress", r"JZTapFlashDriver",
                 r"TapFlashTimeline\.sample", r"\.task\(id: trigger\)"),
           "点击亮带必须由 JZUI/TapFeedback 单源提供，并按真实时间逐帧驱动")
    c.forbid(TAP, (r"withAnimation",),
             "亮带不得依赖 SwiftUI 隐式动画事务（List 行内不会铺宽，只会整行闪一下，M8-11 真机复现）")
    c.forbid(ROW, (r"withAnimation", r"flashProgress", r"flashAlpha"),
             "行壳不得自己用隐式动画/进度状态驱动亮带（应只递增触发标记交给 JZTapFlashBand）")
    c.need(BUTTON, (r"JZPressButtonStyle", r"PressTiming\.pressScale", r"PressTiming\.pressDim",
                    r"holdAfterRelease"),
           "普通按钮/卡片必须保留缩放 0.95 + 压暗 0.78 + 最短可见的按压反馈")
    c.forbid(BUTTON, (r"JZTapFlashBand", r"JZTapFlashDriver", r"jzPressSubtle"),
             "普通按钮/卡片不得套扩散亮带，也不得恢复第二套轻按参数")
    c.need(ROW, (r"enum JZRowFeedback", r"case diffuse", r"case standard",
                 r"feedback: JZRowFeedback = \.standard",
                 r"if feedback == \.diffuse",
                 r"JZTapFlashBand\(trigger: flashToken, reduceMotion: reduceMotion\)", r"flashToken &\+= 1"),
           "行壳必须区分歌曲行扩散亮带与普通行按压（默认 standard；扩散亮带按触发标记自驱动）")
    c.need(SONG_ROW, (r"feedback: \.diffuse",),
           "歌曲行 SongRow 必须显式启用扩散亮带（所有歌曲列表共用它）")
    for rel in (
        PLAYER_SHEET,
        f"{FEATURES}/Library/MyPlaylists/MyPlaylistsScreen.swift",
        f"{FEATURES}/Search/SearchSuggestionsOverlay.swift",
        f"{FEATURES}/Discover/Detail/BiliPeriodSheet.swift",
        f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift",
        f"{FEATURES}/Discover/Home/DiscoverBilibiliSection.swift",
    ):
        c.forbid(rel, (r"feedback:\s*\.diffuse",),
                 "只有 SongRow 歌曲行可用扩散亮带（非歌曲行/弹层行必须普通按压）")

    # R2 歌单广场排序分段控件
    c.need(SQUARE, (r"DiscoverSortSegmentedControl",),
           "歌单广场热门/最新必须走新分段控件")
    c.need_raw(SQUARE, (r"discover\.square\.sort\.",),
               "歌单广场排序必须保留旧标识 discover.square.sort.*")
    c.forbid(SQUARE, (r"DiscoverFilterPill",), "歌单广场排序不得回退成 FilterPill 胶囊")
    c.need(SORT_CONTROL, (r"struct DiscoverSortSegmentedControl", r"matchedGeometryEffect"),
           "排序分段控件必须带滑动选中底")

    # R3 网易歌单真分页
    c.need(PORTS, (r"func neteasePlaylists\(limit: Int, offset: Int\)",
                   r"func loadArtistSearch\(keyword: String\)",
                   r"func artistSearch\(keyword: String, limit: Int\)"),
           "发现端口必须支持网易 offset 分页与歌手搜索")
    c.need(ENDPOINTS, (r"neteasePlaylistList\(limit:.*offset:", r"kuwoArtistSearch"),
           "端点层必须构造网易 offset 与酷我歌手搜索")
    c.need(ADAPTER, (r"neteasePlaylistList\(limit: clamped, offset:",
                     r"neteasePlaylists\(limit: Int, offset: Int\)"),
           "网易适配器必须把 offset 传给接口")
    c.need(REPO, (r"offset = \(pageNumber - 1\)", r"loadArtistSearch",
                  r"DiscoverArtistSearchRank\.rank"),
           "仓库必须 page→offset 翻页并做歌手模糊排序")
    c.forbid_raw(REPO, (r"netease-square-page-unsupported",), "网易歌单不得再只允许 p1")
    c.need(PARSER, (r"DiscoverJSON\.number\(root", r"PlaylistSquarePage\(total: total", r"parsePlaylistList"),
           "网易列表必须读接口 total（不再把 total 固定成 items.count）")
    c.need(KUWO_ARTIST_PARSER, (r"parseSearchProfiles", r"KuwoSearchParser\.records"),
           "酷我歌手搜索档案必须解析 ABS 列表（与歌手大全同源）")
    c.need(SQUARE_MODEL, (r"DiscoverSquarePaging", r"func loadMore", r"retryLoadMore"),
           "网易歌单模型必须支持自动翻页/重试")
    c.need_raw(CACHE, (r"square-netease-v2-p",), "网易歌单缓存必须升 v2，旧 30 张缓存不复用")
    c.need_raw(POLICIES, (r"neteasePlaylistLimit = 100", r"squareNeteaseProgress"),
               "网易单页上限实测 100；页尾文案必须有进度函数")
    c.need(SQUARE, (r"squareNeteaseProgress", r"squareNeteaseShown"),
           "网易歌单页尾必须显示已显示/总数与全部显示")

    # R4 播放页歌手：同源查找（收口一个解析函数）+ 单歌手静默解析直接弹详情 + 多歌手旧式 chooser + 搜索兜底
    c.need(PLAYER, (r"PlayerArtistSheet\(", r"PlayerArtistDetailSheet\(",
                    r"ArtistSearchRules\.uniqueNames", r"artistPrompt = PlayerArtistPrompt",
                    r"pendingArtistSearch", r"pendingArtistDetail", r"artistDetail",
                    r"PlayerArtistResolver\.resolve", r"isResolvingArtist"),
           "播放页歌手点击必须走统一解析（单歌手静默解析→详情；多歌手 chooser）；查不到才搜索兜底")
    c.need(PLAYER_SHEET, (r"enum PlayerArtistResolver", r"func resolve\(name: String,",
                          r"loadArtistSearch\(keyword: name\)",
                          r"DiscoverArtistSearchRank\.bestMatch",
                          r"onFound", r"onFallbackSearch", r"PlayerArtistDetailSheet",
                          r"ArtistDetailScreen\(", r"navigationTitleText", r"rowIdentifier:"),
           "歌手解析必须收口 PlayerArtistResolver（歌手大全同源）；详情必须复用完整 ArtistDetailScreen")
    c.need_raw(PLAYER_SHEET, (r"player\.artist\.sheet", r"player\.artist\.row", r"player\.artist\.close"),
               "歌手详情弹层必须保留旧回归测试标识（player.artist.sheet/title/row/close）")
    # T27 回旧版 artistChooserCard：无可见标题头；标识挂卡片容器 + 行标识 + 暗色令牌 + 旧版尺寸口径。
    c.need_raw(PLAYER_SHEET, (r"player\.artist\.chooser\.title", r"player\.artist\.choice\.",
                              r"floatingDarkSurface"),
               "多歌手必须有旧版暗色选择卡（player.artist.chooser.title/choice.N）")
    c.need(PLAYER_SHEET, (r"ArtistChooserMetrics", r"rowHeight", r"maxVisibleRows",
                          r"accessibilityElement\(children: \.contain\)"),
           "多歌手选择卡必须按旧版 ArtistChooserMetrics（76pt 行高/最多 4 行/自适应高度）")
    c.forbid_raw(PLAYER_SHEET, (r'Text\("选择歌手"\)', r'Text\("这是合唱歌曲'),
                 "多歌手选择弹层不得恢复可见标题头/副标题（T27：旧版无标题头）")
    c.need(DIRECTORY_MODEL, (r"loadArtistSearch", r"func search\(_ raw: String\)",
                             r"clearSearch"),
           "歌手大全必须有搜索/清空，数据走同一歌手搜索")

    # R5 键盘外任意触摸（点按/滑动）收起
    c.need(KEYBOARD, (r"cancelsTouchesInView = false", r"UIGestureRecognizer",
                      r"override func touchesBegan", r"UITextField", r"UITextView",
                      r"resignFirstResponder", r"isInsideTextInput"),
           "全局键盘收起必须用不吞点击的窗口触摸手势（含滑动），且输入框内不触发")
    c.need(ROOT_SHELL, (r"jzKeyboardDismissOnTapOutside\(\)",),
           "根壳必须安装全局点键盘外收起")

    # R6 队列亮带 + 音波
    c.need(QUEUE, (r"JZRowButton", r"listHorizontalInset: CGFloat = 0",
                   r"repeatForever\(autoreverses: true\)",
                   r"MotionPolicies\.queueBarDurationBase", r"reduceMotion"),
           "队列必须整行亮带、音波 repeatForever 且遵守 Reduce Motion")

    # R7 歌词白底（2026-12-25 追加口径）：自动跟随歌词无任何白底；仅手动滑动时显示屏幕中央固定白底
    c.need(LYRICS_LIST, (r"LyricsHighlightPolicy\.showsCenterPlate\(manual: manual\)",
                         r"lyricCenterPlate",
                         r"PlayerLayout\.lyricHighlightFillOpacity"),
           "歌词手动浏览必须显示屏幕中央固定白底（自动跟随时不显示）")
    c.forbid(LYRICS_LIST, (r"rowHighlightIndex", r"isHighlighted:", r"isHighlighted\s*="),
             "歌词行不得再挂白底：自动跟随无白底，白底只在手动滑动时出现")
    c.forbid(LYRIC_ROW, (r"isHighlighted", r"lyricHighlightFillOpacity"),
             "歌词行内不得出现白底（白底只能由歌词区中央固定块提供）")
    c.need(LYRICS_POLICY, (r"enum LyricsHighlightPolicy",
                           r"showsCenterPlate\(manual: Bool\) -> Bool \{ manual \}"),
           "歌词白底归属策略必须单源：仅手动滑动显示中央固定白底")
    c.forbid(LYRICS_POLICY, (r"rowHighlightIndex",),
             "自动跟随不得再挂行内白底")
    c.need(PLAYER_STYLE, (r"lyricHighlightFillOpacity",), "歌词固定白底不透明度必须有令牌")

    # R8 浅色米纸底
    c.need(APPEARANCE, (r"background: AppearanceColor\(red: 0\.957,\s*green: 0\.937,\s*blue: 0\.898\)",),
           "浅色纸底必须是 #F4EFE5 米纸色")
    c.need(TESTS_THEME, (r"0\.957, green: 0\.937, blue: 0\.898",), "外观测试必须钉住新米纸色")
    c.need_raw(LAUNCH_STORYBOARD, (r'red="0\.95686274509803915"',
                                   r'green="0\.93725490196078431"',
                                   r'blue="0\.89803921568627454"'),
               "启动图纸底必须同步新米纸色，避免启动闪一下旧纸色")
    c.need_raw(LAUNCH_COLOR, (r'"red" : "0\.957"', r'"green" : "0\.937"',
                              r'"blue" : "0\.898"'),
               "LaunchPaper colorset 必须同步新米纸色（单一纸色来源）")

    # R9 导入歌单入口迁移
    c.need(ROOT_MODEL, (r"case playlistImport", r"openPlaylistImportFromSidebar"),
           "发现路由必须支持 playlistImport 并由侧栏入口触发")
    c.need_raw(SIDEBAR, (r"sidebar\.playlistImport\.entry", r"PlaylistImportCopy\.sidebarSubtitle"),
               "发现页侧栏必须有导入歌单入口")
    c.need(ROOT_SHELL, (r"case \.playlistImport:", r"ImportPlaylistScreen\(model: playlistImport\)"),
           "发现导航栈必须能打开导入歌单页")
    c.forbid(SETTINGS, (r"SettingsPlaylistSection", r"playlistImport"), "设置页不得再保留导入歌单入口")
    c.forbid_raw(COPY, (r"设置 → 导入歌单", r"回设置里重新导入一次"),
                 "导入歌单空态/缺失文案不得再指向设置")
    c.need_raw(COPY, (r"sidebarSubtitle",), "侧栏副标题必须复用导入计数口径")

    # R10 发现标题 + 搜索清词/自动聚焦
    c.need(DISCOVER_SCREEN, (r"Typography\.discoverTitle", r"Button\(action: onOpenSearch\)",
                             r"Spacer\(minLength: 0\)"),
           "发现页标题必须重设计；侧栏按钮与标题必须分开排；搜索入口必须走统一 openSearch")
    c.need_raw(DISCOVER_SCREEN,
               (r"Button\(action: onOpenSidebar\).*?accessibilityIdentifier\(\"discover\.sidebar\.button\"\)"
                r".*?Spacer\(minLength: 0\).*?\}\s*VStack\(alignment: \.leading, spacing: Spacing\.xs\)"
                r".*?Text\(\"发现\"\)",),
               "发现页侧栏按钮必须单独一行，标题块另起一行（不得与按钮同排挤压）")
    c.forbid(DISCOVER_SCREEN, (r"NavigationLink\(value: DiscoverRoute\.search",),
             "发现搜索入口不得再用 NavigationLink 绕过清词")
    c.need_raw(DISCOVER_SCREEN, (r'Text\("DISCOVER"\)',), "发现标题必须有 DISCOVER 眉题")
    c.need(TOKENS, (r"discoverTitle", r"discoverEyebrow"), "发现标题字体令牌必须存在")
    c.need(ROOT_SHELL, (r"onOpenSearch: \{ model\.openSearch\(keyword: nil, scope: \.all\) \}",),
           "发现搜索入口必须传 keyword:nil 走清词路由")
    c.need(SEARCH_SCREEN, (r"focused = true", r"if let keyword = initialKeyword"),
           "搜索页无关键词进入必须自动聚焦")
    c.need(ROOT_MODEL, (r"prepareInput\(keyword, scope: scope\)",),
           "程序化搜索仍必须走 prepareInput")

    # R11 下载页入口（M8-12 2026-12-26 老板口径：搜索框可替代歌手筛选；去掉保存位置、左侧导入、
    # 菜单里的存储自检/补全进度；导入只走三点菜单）
    c.need(DOWNLOAD_HEADER, (r"DownloadSearchRow",), "下载页头必须保留搜索框行")
    c.need_raw(DOWNLOAD_HEADER, (r"downloads\.search",), "下载页搜索框标识必须保留")
    c.forbid(DOWNLOAD_HEADER, (r"onArtistFilter", r"\bartistBar\b", r"\blocationRow\b",
                               r"DownloadBreadcrumb", r"selectedArtist"),
             "下载页头不得恢复歌手筛选入口或保存位置行")
    c.forbid_raw(DOWNLOAD_HEADER, (r"downloads\.artistFilter", r"downloads\.artistClear",
                                   r"downloads\.saveLocation", r"downloads\.path"),
                 "下载页头不得恢复已移除的入口标识")
    c.forbid(DOWNLOADS_SCREEN, (r"showsArtistPicker", r"DownloadArtistPickerSheet",
                                r"showsStorageAudit", r"StorageAuditSheet",
                                r"showsSaveLocation", r"DownloadSaveLocationSheet",
                                r"pendingCompletion", r"downloads\.importEntry"),
             "下载页不得恢复已移除的歌手筛选/存储自检/补全进度/保存位置/左侧导入入口")
    c.forbid_raw(DOWNLOADS_SCREEN, (r"downloads\.importEntry", r"downloads\.storageAudit",
                                    r"downloads\.completion",
                                    r"downloads\.artistFilter", r"downloads\.saveLocation",
                                    r"downloads\.path"),
                 "下载页不得恢复已移除的入口标识")
    c.need_raw(DOWNLOADS_SCREEN, (r"downloads\.more",),
               "下载页三点入口必须保留 downloads.more（T43 应用内菜单）")
    c.need_raw(DOWNLOAD_MORE_MENU, (r"downloads\.import",),
               "三点菜单里必须有 downloads.import（T43 应用内菜单）")
    if (c.root / DOWNLOAD_PICKER).exists():
        c.v.append(Violation(path=DOWNLOAD_PICKER, line=1, rule=GATE_ID,
                             message="DownloadArtistPickerSheet 已删除，不得恢复"))

    # R16 T123（M8-26）：下载 Tab 首屏分页（旧版 DownloadListPaging 旧能力迁移）。
    # 681 首一次进 List 首帧会卡数秒（旧版 v2.4.53 真机 perf 实测 80 行 0.5–0.8s）；分页策略只能有一套，
    # 常量只在 JZCore DownloadPaging；下载页必须走窗口 + 继续加载行，不得回退全量 ForEach(model.sections)。
    paging = f"{CORE}/DownloadPaging.swift"
    c.need(paging, (r"enum DownloadListPaging", r"firstFrame = 8\b", r"fillTarget = 80",
                    r"fillChunk = 4", r"pageStep = 24", r"limitRevealing\("),
           "T123：分页策略必须在 JZCore DownloadPaging（首屏 8 / 补行 4 到 80 / 继续加载 24 的唯一常量）")
    c.need(DOWNLOAD_QUERIES, (r"func displayOrdered\(",),
           "T123：下载页展示顺序唯一口径 displayOrdered（active → completed → failed）")
    c.need(DOWNLOADS_SCREEN, (r"DownloadListPaging\.page\(", r"DownloadLoadMoreRow",
                              r"scrollTo\(rows\[index\]\.id, anchor: \.center\)"),
           "T123：下载页必须走分页窗口 + 继续加载行 + ForEach identity 定位（去行级 .id）")
    c.need(DOWNLOAD_SUPPORT, (r"struct DownloadLoadMoreRow",),
           "T123：继续加载行必须是 DownloadSupportViews 的 DownloadLoadMoreRow（单一实现）")
    c.need_raw(DOWNLOAD_SUPPORT, (r"downloads\.paging", r"downloads\.loadMore"),
               "T123：继续加载行必须有 accessibility 标识 downloads.paging / downloads.loadMore")
    c.forbid(DOWNLOADS_SCREEN, (r"ForEach\(model\.sections\)",),
             "T123：下载页不得回退成一次渲染全部 model.sections（681 行首屏卡顿）")
    # T126（M8-26）：r73 切下载 Tab 过渡冻结 0.27s——每次 body 求值只允许算一次完整排序/分组/窗口
    # （首屏补行 8→80 会让 body 连算 18 拍；listContent 里反复读 sortedVisibleItems 会重排 683 首 5~6 次）。
    c.need(DOWNLOADS_SCREEN, (r"let ordered = sortedVisibleItems",
                              r"DownloadListQuery\.groups\(paged\)"),
           "T126：下载页每个 body 只算一次完整排序/分组/分页窗口")
    c.need(DOWNLOADS_SCREEN, (r"DownloadListPaging\.restCount\(visible:",),
           "T126：补行/继续加载的 restCount 不得每拍重排 683 首（用不排序的 restCount(visible:)）")
    c.forbid(DOWNLOADS_SCREEN, (r"DownloadListQuery\.sortedAll\(",),
             "T123/T126：下载页定位必须用展示顺序 displayOrdered（sortedAll 的 failed 顺序会让扩窗错位）")
    screen_text = read_text(root / DOWNLOADS_SCREEN) or ""
    start = screen_text.find("private func listContent(")
    if start >= 0:
        end = screen_text.find("\n    private func ", start + 1)
        body = screen_text[start:end if end > 0 else len(screen_text)]
        if body.count("sortedVisibleItems") > 1:
            c.v.append(Violation(path=DOWNLOADS_SCREEN, line=line_of(screen_text, start),
                                 rule=GATE_ID,
                                 message="T126：listContent 不得多次调用 sortedVisibleItems（body 每拍重复排序 683 首 → 卡顿）"))

    # R13 M8-12 真机反馈契约（2026-12-26）
    # T13 点击下载行立即打开播放页（不再等引擎/落盘副作用，否则亮带结束后用户会再点一次）
    c.need(PLAYER_MODEL, (r"openPlayer\(\)\s*_ = await starter\.play\(",
                          r"openPlayer\(\)\s*await starter\.playAll\("),
           "点行/播放全部必须立即 openPlayer 再 await starter（不得先等起播副作用）")
    # T14/T26 播放列表打开即显示当前曲（先定位再显现，不得露出头部再跳）
    c.need(QUEUE, (r"ScrollViewReader", r"positioned", r"\.opacity\(positioned \? 1 : 0\)",
                   r"\.onAppear \{ position\(proxy\) \}",
                   r"scrollTo\([^)]*anchor: \.center\)", r"positioned = false"),
           "播放队列必须先定位当前曲再显示（opacity 0→scrollTo center→显现），打开首帧即在当前曲")
    c.forbid(QUEUE, (r"jzOnTransitionCompleted",),
             "播放队列不得再等 sheet 转场结束才滚动（会先露出头部再跳，T26）")
    # T16 播放页加载态只留播放键转圈，进度条下不显示解析/加载小字
    c.forbid(PROGRESS_PANE, (r"resolvingRow", r"resolvingText", r"loadingSource"),
             "播放页进度条下只允许失败状态行；加载态只由播放键转圈表达")
    c.forbid_raw(PROGRESS_PANE, (r"player\.resolving",),
                 "播放页不得保留「正在加载」小字标识")
    c.forbid(PLAYER_STYLE, (r"loadingSource",), "PlayerCopy 不得保留加载小字文案")
    # T17 搜索页等 push 转场结束后再聚焦（带兜底）
    c.need(TRANSITION, (r"JZTransitionCompletionView", r"transitionCoordinator",
                        r"jzOnTransitionCompleted"),
           "转场结束回调必须走 JZUI 单源 UIKit transitionCoordinator")
    c.need(SEARCH_SCREEN, (r"jzOnTransitionCompleted", r"navigationFocusFallbackSeconds"),
           "搜索页自动聚焦必须等转场结束并有兜底")
    c.forbid(SEARCH_SCREEN, (r"await Task\.yield\(\)\s*\n\s*focused = true",),
             "搜索页不得在 push 转场同帧立即聚焦（会卡顿）")
    # T20 搜索范围四段统一容器 + 朱砂选中段 + 44pt 命中 + 保留每段标识
    c.need(SEARCH_HEADER, (r"Palette\.accent", r"Palette\.onAccent", r"SearchLayout\.hitTarget"),
           "搜索范围四段必须统一容器 + 朱砂选中段 + 44pt 命中")
    c.need_raw(SEARCH_HEADER, (r"accessibilityIdentifier\(\"search\.scope\.\\\(scope\.rawValue\)\"\)",),
               "搜索范围每段必须保留 search.scope.<raw> 标识")
    c.forbid_raw(SEARCH_HEADER, (r"accessibilityIdentifier\(\"search\.scope\"\)",),
                 "搜索范围容器不得挂 search.scope 标识（会退回旧系统分段/盖住每段标识）")
    # T23 体积文案按最大适用单位换算（ByteText.text 单源）
    c.need(DOWNLOAD_QUERIES, (r"func text\(_ bytes: Int64\) -> String",),
           "体积文案必须由 ByteText.text 按 1024 进制最大适用单位换算")
    c.need_raw(DOWNLOAD_QUERIES, (r'"TB"', r'"GB"', r'"KB"'),
               "体积文案必须包含 TB/GB/KB/MB/B 单位表")
    c.forbid(DOWNLOAD_QUERIES, (r"func megabytes\(",), "ByteText 不得保留旧 megabytes 口径")
    c.need_raw(DOWNLOAD_HEADER, (r"ByteText\.text\(",), "下载页头体积必须用 ByteText.text")
    # T21 网易歌单详情全量：复用歌单导入的共享取数器（v6→v3 + trackIds 补 song/detail），不再走 v3 截断 parser
    c.need(NETEASE_REMOTE, (r"enum NeteasePlaylistRemote", r"func fetch\(",
                             r"neteaseSongDetail", r"NeteasePlaylistParser\.merge"),
           "网易歌单详情共享取数器必须按 trackIds 补歌并复用 NeteasePlaylistParser.merge")
    c.need(ADAPTER, (r"NeteasePlaylistRemote\.fetch\(",),
           "发现页网易歌单详情必须复用 NeteasePlaylistRemote（不得另写第二套取数）")
    c.forbid(ADAPTER, (r"NeteaseDiscoverParser\.parsePlaylistDetail",),
             "发现页网易歌单详情不得回退到只读 tracks 的旧 parser")
    c.need(REPO, (r"DiscoverLimits\.neteasePlaylistDetailSongs",),
           "发现页仓库网易歌单详情 limit 必须用 neteasePlaylistDetailSongs")
    c.need(PORTS, (r"neteasePlaylistDetailSongs\s*=\s*ImportPolicies\.maxSongs",),
           "网易歌单详情上限必须复用 ImportPolicies.maxSongs（1000），酷我仍 100")
    c.need(DEMO_S2, (r"neteaseDetailLoadedCount\s*=\s*120",),
           "Demo 网易歌单详情夹具必须 120/120（验证全量载入）")
    c.need_raw(CACHE, (r"netease-playlist-v2-",),
               "网易歌单详情缓存键必须 v2（旧 v1 文件可能只有截断的前 10 首，升级后不得复用）")
    # T18/T19/T40 唯一共享瞬态重试引擎（只重试瞬态；默认 1 次；403/429/cancelled 永不重试）
    c.need(RETRY_POLICY, (r"enum RetryPolicies", r"maxAutomaticRetries = 1",
                          r"enum RetryRunner",
                          r"func isRetryable", r"case \.offline, \.timeout, \.decodeFailed",
                          r"httpStatus"),
           "瞬态重试必须走唯一共享 RetryPolicies/RetryRunner（默认 1 次；只重试瞬态）")
    c.forbid(RETRY_POLICY, (r"maxAutomaticRetries = [2-9]",), "默认自动重试不得超过 1 次")
    c.need(SEARCH_RESCUE, (r"outcome\.alternates", r"recordHistory: false", r"rescueTargets"),
           "跨平台补源必须合并 songs + alternates 且不写搜索历史")
    c.forbid(SEARCH_RESCUE, (r"recordHistory: true",), "自动补源不得写搜索历史")
    c.need(STREAM_ENGINE, (r"RetryRunner\.run", r"dropFirst\(limit\)", r"verify\(rest"),
           "取流验真必须瞬态重试 1 次，且前 3 条全失败后兜底验剩余候选")
    c.need(KUWO_ADAPTER, (r"RetryRunner\.run", r"RetryPolicies\.policy\(attemptBudget: TimeBudget\.discoverAttempt\)",
                          r"RetryPolicies\.policy\(attemptBudget: TimeBudget\.artistMoreAttempt\)",
                          r"TimeBudget\.artistMoreRequest",
                          r"before: Deadline\.after\(TimeBudget\.artistMoreRequest\)",
                          r"await artistSongsGate\.waitTurn\(\)"),
           "发现页请求必须走共享 RetryRunner；歌手页显示更多先过节流闸再用默认策略（T40）")
    c.need(SEARCH_ADAPTERS, (r"RetryRunner\.run", r"TimeBudget\.searchAttempt"),
           "搜索请求必须走共享 RetryRunner（单次 4s + 总 8s 内重试 1 次）")
    c.need(STREAM_SUPPORT, (r"RetryRunner\.run",
                            r"RetryPolicies\.policy\(attemptBudget: attemptBudget\)"),
           "取流腿请求必须走共享 RetryRunner，单次尝试预算由引擎时间档案传入（T74）")

    # R14 M8-13 九项反馈契约（2026-12-26 晚）
    # T28 全选移到底栏（删除所选左侧）+ T30 删除进度
    c.need(DOWNLOAD_SUPPORT, (r"struct DownloadDeleteBar",
                              r"ProgressView\(value: progress\.fraction\)",
                              r"minHeight: 44"),
           "批量态底栏必须有删除进度条与 44pt 命中（T28/T30）")
    c.need_raw(DOWNLOAD_SUPPORT, (r"downloads\.selectAll", r"downloads\.deleteSelected",
                                  r"downloads\.deleteProgress", r"checkmark\.circle"),
               "批量态底栏必须保留全选/删除/进度标识（T28/T30）")
    c.forbid_raw(DOWNLOADS_SCREEN, (r"downloads\.selectAll", r"private var selectAllButton"),
                 "下载页全选按钮不得留在 toolbar（T28 移到底栏）")
    c.need(DOWNLOAD_MODEL, (r"struct DownloadDeleteProgress", r"deleteProgress",
                            r"isDeleting", r"func deleteSelected",
                            r"deleteProgress = DownloadDeleteProgress"),
           "批量删除必须有只读进度投影（T30）")
    c.need_raw(DOWNLOADS_SCREEN,
               (r"asksDelete = false\s*\n\s*Task \{ await model\.deleteSelected\(\) \}",),
               "确认删除必须先关确认弹层再异步删除（T30）")
    c.forbid_raw(DOWNLOADS_SCREEN, (r"await model\.deleteSelected\(\)\s*\n\s*asksDelete = false",),
                 "确认弹层不得等删除完成才关闭（T30）")
    # T31 已被 T36 取代（下载页不再走 autoPick 中间页；入口先 pick，ImportSheet 只做进度/结果）。
    # T29 唯一歌手清洗引擎（所有源解析边界委托 ArtistText）
    c.need(ARTIST_TEXT, (r"enum ArtistText", r"func split\(rawJoined",
                         r"func sanitize\(", r"func sanitizedArray",
                         r"func decodeEntities", r"func decodeUnicodeEscapes"),
           "歌手清洗必须有唯一 ArtistText 实现（T29）")
    c.need(SEARCH_SUPPORT, (r"ArtistText\.split\(rawJoined", r"ArtistText\.decodeEntities"),
           "搜索解析必须委托 ArtistText（不得另写清洗/拆分）")
    c.need(DISCOVER_SUPPORT, (r"ArtistText\.split\(rawJoined", r"ArtistText\.decode\("),
           "发现解析必须委托 ArtistText（不得另写清洗/拆分）")
    c.forbid(SEARCH_SUPPORT, (r"replacingOccurrences",),
             "搜索解析不得再自带第二套字符串清洗")
    # T32 同曲再点只换队列不重载（唯一判定 canAdoptQueue + adoptQueue 事件，零 resolve/load）
    c.need(PLAYBACK, (r"func canAdoptQueue\(for tapped: TrackID\) -> Bool",
                      r"case adoptQueue\(PlayQueue, index: Int\)",
                      r"prefetchPlanSeq", r"func invalidatePrefetch\(\)",
                      r"case prefetchReady\(token: UInt64", r"case prefetchFailed\(token: UInt64"),
           "播放状态必须有 adoptQueue 与预取计划 token（T32/T33）")
    c.need(QUEUE_STARTER, (r"snapshot\(\)\.canAdoptQueue\(for: tapped\)",
                           r"engine\.send\(\.adoptQueue\("),
           "QueueStarter 同曲再点必须走 adoptQueue（不得重新 startQueue/resolve）")
    c.need(PLAYBACK_REDUCER, (r"case \.adoptQueue",
                              r"guard state\.prefetch\.token == token, state\.prefetch\.index == index,\s*\n\s*state\.prefetch\.phase == \.resolving else \{ return \[\] \}"),
           "播放 reducer 必须处理 adoptQueue 且只接受当前 token+index+resolving 的预取结果")
    c.need(PLAYBACK_POLICIES, (r"prefetchWindowSeconds: ClosedRange<Double> = 1\.\.\.20",),
           "预取窗口必须是最后 20 秒（1...20，T33）")
    c.forbid(PLAYBACK_POLICIES, (r"prefetchWindowSeconds.*20\.\.\.30",),
             "预取窗口不得回退 20...30 秒（T33 口径：最后 20 秒内）")
    c.need(PREFETCH_REDUCER, (r"func startWithPrefetchedAudio", r"func shufflePrefetchPlan",
                              r"func tickPrefetch", r"\.load\(audio"),
           "预取结果必须在推进时真正消费（直接 load，不再 resolve；shuffle 预取实际下一首，T33）")

    # R15 M8-14 / M8-15 反馈
    # T40（取代 T34）：显示更多查限流根因——唯一节流闸防连点触发 429；默认 1 次瞬态重试；
    # 失败立即暴露（不再用 10s 假窗口延迟错误）；每一页按日缓存 + 失败诊断。
    c.need(TIME_BUDGET, (r"artistMoreRequest = Duration\.seconds\(20\)",
                         r"artistMoreAttempt = Duration\.seconds\(6\)",
                         r"kuwoArtistMusicMinInterval = Duration\.seconds\(2\)"),
           "显示更多预算/节流间隔必须有唯一常量（T40：总 20s / 单次 6s / 间隔 2s）")
    c.need(REQUEST_PACING, (r"public actor RequestPacingGate",
                            r"public func waitTurn\(\) async throws -> Duration"),
           "连续请求最小间隔必须有唯一节流闸 RequestPacingGate（T40）")
    c.need(KUWO_ADAPTER, (r"artistSongsGate: RequestPacingGate",
                          r"await artistSongsGate\.waitTurn\(\)"),
           "酷我歌手歌曲请求必须先过唯一节流闸（T40）")
    c.forbid_raw(RETRY_POLICIES, (r"artistMorePolicy", r"artistMoreRetries", r"ArtistMoreWindow"),
                 "显示更多不得再用加档重试或 ArtistMoreWindow 掩盖加载不出来（T40）")
    c.need(ARTIST_DETAIL_MODEL, (r"moreFailure = failure",),
           "显示更多失败必须立即记录 moreFailure（T40）")
    c.forbid(ARTIST_DETAIL_MODEL, (r"failureVisibilityWindow", r"sleepForWindow", r"ArtistMoreWindow"),
             "显示更多模型不得再等待假窗口才暴露失败（T40）")
    c.need(REPO, (r"loadArtistSongs", r"DiscoverCacheKey\.artistSongs\(artistID: artistID, page: pageNumber\)"),
           "歌手歌曲每页按日缓存（T40）")
    c.need_raw(REPO, (r"discover\.artistSongs\.fail",),
               "歌手歌曲失败必须有诊断记录（T40）")
    # T41（升级 T35）歌手选择弹层：全宽（显式 frame）+ 贴底 + 完全不透明
    c.need(PLAYER_SHEET, (r"UnevenRoundedRectangle", r"ignoresSafeArea\(edges: \.bottom\)",
                          r"topCornerRadius", r"\.frame\(maxWidth: \.infinity\)"),
           "歌手选择弹层必须显式全宽、贴底且只留上圆角（T35）")
    c.forbid(PLAYER_SHEET, (r"\.padding\(\.horizontal, 16\)", r"\.padding\(\.bottom, 24\)"),
             "歌手选择弹层不得恢复悬挂留白（左右 16 / 底部 24，T35）")
    c.need_raw(TOKENS, (r"floatingDarkSurface = Color\.black(?!\.opacity)",),
               "歌手选择弹层底色必须完全不透明（T41）")
    c.forbid_raw(TOKENS, (r"floatingDarkSurface = Color\.black\.opacity",),
                 "歌手选择弹层底色不得再带透明度（T41）")
    # T49（2026-12-28 老板口径，恢复 T31 前）：下载页菜单/空态先打开 ImportSheet（不直达系统选择器）；
    # 用户在 ImportSheet 点「选择文件」才 pick 并开始导入；下载页不得直接 pick/autoPick/App 内重复入口。
    c.need(DOWNLOADS_SCREEN, (r"showsImport = true",
                              r"ImportSheet\(model: library\)"),
           "下载页导入入口必须先打开 ImportSheet（菜单/空态 → showsImport = true；T49 恢复 T31 前口径）")
    c.forbid(DOWNLOADS_SCREEN, (r"pickAndBeginImport", r"\bautoPick\b", r"func beginImport\(",
                                r"AppFolderImportSheet", r"downloads\.importAppFolder",
                                r"downloads\.empty\.importAppFolder"),
             "下载页不得直接 pick/autoPick 或恢复 App 内导入重复入口（T49）")
    c.forbid(IMPORT_SHEET, (r"\bautoPick\b", r"jzOnTransitionCompleted", r"autoPickIfNeeded"),
             "ImportSheet 不得自动弹系统选择器（无 autoPick；T49）")
    c.need(IMPORT_SHEET, (r"pickAndBeginImport\(\)",),
           "ImportSheet 页内「选择文件」必须走 pickAndBeginImport（选中即导入；T49）")
    c.need(LOCAL_LIBRARY_MODEL, (r"func pickFiles\(\) async -> FilePickOutcome",
                                 r"func pickAndBeginImport\(\) async -> FilePickOutcome",
                                 r"func beginImport\(_ urls: \[URL\]\)",
                                 r"func prepareImport\(initial:",
                                 r"func finishImport\(",
                                 r"service\.importFiles\(urls\)"),
           "导入必须有 pickFiles/pickAndBeginImport/beginImport 与唯一 prepare/finish 状态机（T49）")
    # T49/T51 头部排版（参考收藏页固定头部）：大标题 → 头图卡片 → 收藏页同款胶囊操作行
    # （播放全部/随机靠左、定位靠右）→ 搜索框 → 列表；三点在导航栏左上、多选（多选/完成）在导航栏右上同一行。
    # 不得回退为四等宽统一操作条，也不得把多选塞回头图下方。
    c.need(DOWNLOADS_SCREEN, (r"header\(proxy: proxy\)", r"DownloadHeaderContainer\("),
           "下载页固定头部必须保留 header(proxy:) 与头部容器（T49）")
    c.need(DOWNLOAD_HEADER_CONTAINER, (r"DownloadHeader\(", r"DownloadActionBar\(",
                                       r"DownloadSearchRow\("),
           "下载页固定头部必须保留 标题→DownloadHeader→DownloadActionBar→DownloadSearchRow（T49；M8-26 拆到 DownloadHeaderContainer.swift）")
    c.need(DOWNLOAD_HEADER, (r"struct DownloadActionBar", r"Capsule\(\)", r"Typography\.caption",
                             r"Spacer\(minLength: Spacing\.s\)"),
           "DownloadActionBar 必须是收藏页同款胶囊行：播放全部/随机靠左、定位靠右（T51）")
    c.need_raw(DOWNLOAD_HEADER, (r"downloads\.playAll", r"downloads\.shuffle", r"downloads\.locate"),
               "DownloadActionBar 必须保留播放全部/随机/定位三个动作标识（T51）")
    c.forbid_raw(DOWNLOAD_HEADER, (r"downloads\.edit",),
                 "多选不得留在头图下方操作行（T51 移到导航栏右上）")
    c.need(DOWNLOADS_SCREEN, (r"ToolbarItemGroup\(placement: \.topBarLeading\)",
                              r"ToolbarItemGroup\(placement: \.topBarTrailing\)",
                              r"private var editButton"),
           "多选必须在导航栏右上角、与三点同一行（T51）")
    c.need_raw(DOWNLOADS_SCREEN, (r"downloads\.edit",),
               "导航栏右上按钮必须保留 downloads.edit 标识（T51）")
    # T60（2026-12-28 老板口径，对齐收藏页）：下载页搜索聚焦不得隐藏/卸载大标题、头图卡与操作行。
    # 旧 M8-7「聚焦折叠页头」口径被真机体验推翻（点搜索时图标消失 + 整块布局高度突变卡一下）；
    # 结构上禁止 `focus.wrappedValue` / `if ... focus ...` 条件包裹头部——焦点只给搜索框的 .focused/.onSubmit。
    c.forbid(DOWNLOADS_SCREEN, (r"focus\.wrappedValue", r"if\s+!?\s*focus\b",
                                r"if\s+!?\s*focus\?"),
             "下载页搜索聚焦不得条件隐藏/卸载头图与操作行（T60：与收藏页一致，保持图标/头图/按钮行）")
    c.forbid(DOWNLOAD_HEADER_CONTAINER, (r"focus\.wrappedValue", r"if\s+!?\s*focus\b",
                                         r"if\s+!?\s*focus\?"),
             "下载页头部容器同样不得按搜索焦点条件隐藏/卸载内容（T60；M8-26 拆文件）")
    c.need(DOWNLOAD_HEADER_CONTAINER, (r"DownloadHeader\(model: model, collapse: headerCollapse\)",
                                       r"DownloadActionBar\(",
                                       r"DownloadSearchRow\(model: model, focus: focus\)"),
           "下载页头部必须始终渲染 头图卡片→操作行→搜索框（T60：不按焦点条件移除；M8-26 拆到 DownloadHeaderContainer.swift）")
    c.need(DOWNLOAD_HEADER, (r"TextField\([^)]*text: \$model\.query\)",
                             r"\.focused\(focus\)"),
           "下载页搜索框必须保留焦点绑定（T60：焦点只控制键盘/提交，不控制头部显隐）")
    # T54：滚动观察/状态收敛到共享文件（原在 DownloadsScreen 的 onScrollGeometryChange/progress 锚点
    # 移到 HEADER_COLLAPSE）；下载页只保留 collapse → DownloadHeader 的消费链。
    c.need(DOWNLOAD_HEADER_CONTAINER, (r"headerCollapse",
                                       r"DownloadHeader\(model: model, collapse: headerCollapse\)"),
           "下载页头部必须由滚动进度逐帧连续驱动（T50：progress → headerCollapse → collapse；M8-26 拆到 DownloadHeaderContainer.swift）")
    c.forbid(DOWNLOADS_SCREEN, (r"headerCollapsed", r"collapseAt", r"expandAt",
                                r"withAnimation[\s\S]{0,120}headerCollapse"),
             "头部收缩不得再用阈值布尔开关/withAnimation 跳变（T50）")
    c.forbid(DOWNLOAD_HEADER_CONTAINER, (r"headerCollapsed", r"collapseAt", r"expandAt",
                                         r"withAnimation[\s\S]{0,120}headerCollapse"),
             "头部收缩不得再用阈值布尔开关/withAnimation 跳变（T50）")
    # T52（2026-12-28 晚）：滚动手感 —— 240pt 行程 + ease-out + 每帧只重算头部子视图（不是“补帧”，
    # 也不让整页 body / 680 行列表随每帧滚动重算）。
    # T54：状态/观察器单源共享（下载/发现/收藏共用；下载页仍只让头部容器重算）。
    c.need(HEADER_COLLAPSE, (r"@Observable\s+final class HeaderScrollCollapseState",
                             r"private\(set\) var collapse: CGFloat = 0",
                             r"func update\(offset: CGFloat\)",
                             r"DownloadHeaderScrollPolicy\.progress\(offset: Double\(offset\)\)",
                             r"struct HeaderScrollCollapseObserver",
                             r"onScrollGeometryChange",
                             r"geometry\.contentOffset\.y \+ geometry\.contentInsets\.top",
                             r"DownloadHeaderScrollPolicy\.clampedOffset\("),
           "滚动收缩状态/观察器必须单源共享（T54：下载/发现/收藏共用 HeaderScrollCollapseState + HeaderScrollCollapseObserver；T96：偏移必须先夹回可滚动行程、忽略回弹）")
    c.need(DOWNLOADS_SCREEN, (r"@State private var headerScroll = HeaderScrollCollapseState\(\)",
                              r"headerScroll\.update\(offset: offset\)",
                              r"HeaderScrollCollapseObserver",
                              r"DownloadHeaderContainer\("),
           "下载页滚动收缩必须经共享可观察 HeaderScrollCollapseState 只驱动头部容器重算（T52/T54：禁止 @State headerCollapse 整页每帧重算）")
    c.need(DOWNLOAD_HEADER_CONTAINER, (r"private var headerCollapse: CGFloat\s*\{\s*state\.collapse\s*\}",
                                       r"DownloadHeader\(model: model, collapse: headerCollapse\)"),
           "头部容器必须是唯一读 collapse 并驱动 DownloadHeader 的子视图（T52/T54；M8-26 拆文件）")
    c.forbid(DOWNLOADS_SCREEN, (r"@State private var headerCollapse",
                                r"func updateHeaderCollapse\(",
                                r"final class DownloadHeaderScrollState",
                                r"struct DownloadsScrollCollapseObserver"),
             "下载页不得回退 @State headerCollapse / 自带第二套状态/观察器（T52/T54）")
    c.forbid(DOWNLOAD_HEADER_CONTAINER, (r"@State private var headerCollapse",
                                         r"func updateHeaderCollapse\(",
                                         r"final class DownloadHeaderScrollState",
                                         r"struct DownloadsScrollCollapseObserver"),
             "头部容器不得自带第二套收缩状态/观察器（T52/T54）")
    c.need(DOWNLOAD_POLICY, (r"public static let collapseDistance: Double = 240",
                             r"public static func easeOut\(",
                             r"return t \* \(2 - t\)"),
           "滚动收缩策略必须是 240pt 行程 + ease-out（T52：开头跟手、结尾柔和）")
    c.forbid(DOWNLOAD_POLICY, (r"collapseDistance: Double = 120",),
             "滚动收缩不得回退 120pt 短行程（T52）")
    # T53（2026-12-28 晚）：导入即时反馈 —— 选择器等待/取消状态 + 首帧 acquiring + 两阶段连续总进度（不归零）。
    c.need(LOCAL_LIBRARY_MODEL, (r"public private\(set\) var isPicking = false",
                                 r"public private\(set\) var pickerCancelled = false",
                                 r"isPicking = true",
                                 r"defer \{ isPicking = false \}",
                                 r"case \.cancelled:\s*pickerCancelled = true",
                                 r"func clearPickerNotice\(\)",
                                 r"ImportProgress\(phase: \.acquiring, finished: 0, total: urls\.count\)"),
           "导入必须有可观察 isPicking/pickerCancelled、开始即 acquiring 的首帧进度与清除提示入口（T53）")
    c.forbid(LOCAL_LIBRARY_MODEL, (r"prepareImport\(initial: ImportProgress\(phase: \.importing",
                                   r"@ObservationIgnored private var isPicking"),
             "导入不得回退 importing 首帧或隐藏 isPicking（T53）")
    c.need(IMPORT_SHEET, (r"if model\.isPicking", r"else if model\.pickerCancelled",
                          r"LocalImportCopy\.pickerWaitingText", r"LocalImportCopy\.pickerCancelledNotice",
                          r"ProgressView\(value: progress\.totalFraction\)",
                          r"disabled\(model\.isImporting \|\| model\.isPicking\)"),
           "导入页必须立刻显示选择器等待/取消状态，并用两阶段连续总进度（T53）")
    c.need_raw(IMPORT_SHEET, (r"import\.picker\.waiting", r"import\.picker\.cancelled"),
               "导入页必须保留等待/取消状态的 AX 标识（T53）")
    c.forbid(IMPORT_SHEET, (r"ProgressView\(value: progress\.fraction\)",),
             "导入页不得回退单阶段 fraction 进度条（阶段交界归零；T53）")
    c.need(LOCAL_IMPORT_MODELS, (r"public var totalFraction: Double",
                                 r"case \.acquiring: return 0\.5 \* done",
                                 r"case \.importing: return 0\.5 \+ 0\.5 \* done"),
           "ImportProgress.totalFraction 必须是两阶段合并的连续总进度（T53）")
    c.need(LOCAL_IMPORT_COPY, (r"public static let pickerWaitingText",
                               r"public static let pickerWaitingHint",
                               r"public static let pickerCancelledNotice"),
           "导入等待/取消文案必须收口在 LocalImportCopy（T53）")
    c.need(DOWNLOAD_HEADER, (r"collapse: CGFloat", r"compactLine", r"summaryLine",
                             r"DownloadHeaderScrollPolicy\.lerp",
                             r"DownloadHeaderScrollPolicy\.smoothstep"),
           "DownloadHeader 必须按连续 collapse 进度插值并保留紧凑单行摘要条（T50）")
    c.forbid(DOWNLOAD_HEADER, (r"compact: Bool", r"\bif compact\b"),
             "DownloadHeader 不得回退为布尔 compact 开关（T50 连续进度）")
    c.need(DOWNLOAD_HEADER, (r"accessibilityHidden\(collapse < 0\.5\)",
                             r"accessibilityHidden\(collapse >= 0\.5\)"),
           "展开/紧凑两套文字必须按进度二选一暴露无障碍，避免重复 screen.downloads/downloads.count（T50）")
    c.forbid(DOWNLOAD_MORE_MENU, (r"downloads\.importAppFolder", r"appFolderMenuTitle"),
             "三点菜单不得恢复 App 内文件夹导入项（T49 去重复入口）")
    # T54（2026-12-28 晚）：下载页头部收缩同套移植到发现榜单/详情与收藏页。
    c.need(HEADER_COLLAPSE, (r"struct HeaderCollapseTextBlock",
                             r"onGeometryChange",
                             r"DownloadHeaderScrollPolicy\.lerp",
                             r"DownloadHeaderScrollPolicy\.smoothstep"),
           "共享头部收缩文字块必须实测高度连续插值 + 两态交叉淡变（T54）")
    c.need(DISCOVER_SCAFFOLD, (r"private let hero: \(CGFloat\) -> Hero",
                               r"hero: @escaping \(CGFloat\) -> Hero",
                               r"@State private var headerScroll = HeaderScrollCollapseState\(\)",
                               r"HeaderScrollCollapseObserver",
                               r"headerScroll\.update\(offset: offset\)",
                               r"CollapsingHero\(state: headerScroll, builder: hero\)",
                               r"builder\(state\.collapse\)"),
           "发现列表骨架必须用共享状态只驱动 hero 收缩（T54：列表/行不随每帧滚动重算）")
    c.forbid(DISCOVER_SCAFFOLD, (r"@State private var headerCollapse", r"hero\(state\.collapse\)"),
             "发现列表骨架不得整页读 collapse 或自持收缩状态（T54）")
    c.need(DISCOVER_CONTROLS, (r"struct DiscoverListTitleHeader", r"collapse: CGFloat = 0",
                               r"HeaderCollapseTextBlock\(",
                               r"collapse < 0\.5 \? screenIdentifier",
                               r"collapse >= 0\.5 \? screenIdentifier"),
           "标题头部（酷我/网易/B站/最新单曲）必须随 collapse 两态交叉淡变且 AX 单标识（T54）")
    c.need(CHART_SCREEN, (r"DiscoverListTitleHeader\([\s\S]*collapse: collapse",),
           "酷我/网易热歌榜必须把 collapse 传给标题头部（T54）")
    c.need(NEW_SONGS_SCREEN, (r"DiscoverListTitleHeader\([\s\S]*collapse: collapse",),
           "最新单曲页必须把 collapse 传给标题头部（T54）")
    c.need(BILI_SCREEN, (r"DiscoverListTitleHeader\([\s\S]*collapse: collapse",
                         r"kindTabs", r"periodRow"),
           "B 站榜必须收缩标题块且保留固定可点的榜 tabs / 期数 pill（T54）")
    c.need(PLAYLIST_DETAIL_SCREEN, (r"PlaylistDetailHero\([\s\S]*collapse: collapse",),
           "酷我歌单详情必须把 collapse 传给头图 hero（T54）")
    c.need(NETEASE_PLAYLIST_DETAIL_SCREEN, (r"PlaylistDetailHero\([\s\S]*collapse: collapse",),
           "网易歌单详情必须把 collapse 传给头图 hero（T54）")
    c.need(ARTIST_DETAIL_SCREEN, (r"ArtistDetailHero\([\s\S]*collapse: collapse",),
           "歌手页必须把 collapse 传给头像 hero（T54）")
    c.need(IMPORTED_PLAYLIST_SCREEN, (r"ImportedPlaylistHero\([^)]*collapse: collapse",),
           "已导入歌单详情必须把 collapse 传给封面 hero（T54）")
    c.need(PLAYLIST_DETAIL_HERO, (r"let collapse: CGFloat", r"HeaderCollapseTextBlock\(",
                                  r"compactArtworkSide", r"DownloadHeaderScrollPolicy\.lerp"),
           "歌单头图 hero 必须随 collapse 缩封面且两态文字交叉淡变（T54）")
    c.need_raw(PLAYLIST_DETAIL_HERO, (r"\.expanded", r"\.compact"),
               "歌单头图 hero 两态文字必须暴露唯一 AX 标识（T54）")
    c.need(ARTIST_DETAIL_HERO, (r"let collapse: CGFloat", r"HeaderCollapseTextBlock\(",
                                r"compactArtworkSide", r"DownloadHeaderScrollPolicy\.lerp"),
           "歌手头像 hero 必须随 collapse 缩头像且两态文字交叉淡变（T54）")
    c.need_raw(ARTIST_DETAIL_HERO, (r"\.expanded", r"\.compact"),
               "歌手头像 hero 两态文字必须暴露唯一 AX 标识（T54）")
    c.need(IMPORTED_PLAYLIST_SCREEN, (r"private struct ImportedPlaylistHero", r"let collapse: CGFloat",
                                      r"HeaderCollapseTextBlock\(", r"compactArtworkSide"),
           "已导入歌单 hero 必须随 collapse 缩封面且两态文字交叉淡变（T54）")
    c.need_raw(IMPORTED_PLAYLIST_SCREEN, (r"\.expanded", r"\.compact"),
               "已导入歌单 hero 两态文字必须暴露唯一 AX 标识（T54）")
    c.need(FAVORITES_SCREEN, (r"@State private var headerScroll = HeaderScrollCollapseState\(\)",
                              r"HeaderScrollCollapseObserver",
                              r"headerScroll\.update\(offset: offset\)",
                              r"FavoritesHeaderContainer\(",
                              r"private var headerCollapse: CGFloat\s*\{\s*state\.collapse\s*\}",
                              r"HeaderCollapseTextBlock\(",
                              r"compactArtworkSide",
                              r"DownloadHeaderScrollPolicy\.smoothstep",
                              r"accessibilityElement\(children: \.contain\)",
                              r"\.scrollBounceBehavior\(\.basedOnSize\)"),
           "收藏页头部必须走共享状态逐帧收缩（大标题 + 头图卡片；T54），且紧凑态仍暴露唯一 screen.favorites（T54/R5）；内容装得下时不回弹（T96，避免底部反复回弹抖动）")
    c.need_raw(FAVORITES_SCREEN, (r'headerCollapse < 0\.5 \? "screen\.favorites"',
                                  r'collapse >= 0\.5 \? "screen\.favorites"'),
               "收藏页展开/紧凑两态必须按 collapse 暴露唯一 screen.favorites（T54/R5）")
    c.forbid(FAVORITES_SCREEN, (r"@State private var headerCollapse",),
             "收藏页不得回退 @State headerCollapse 整页每帧重算（T54）")
    # T97（2026-12-31 老板反馈）：纯音乐歌词空态只保留文字（去掉留言框图标、重试仍保持不显示）。
    c.need(LYRICS_PANE, (r"showsIcon: Bool = true",
                         r"if showsIcon \{",
                         r"private func instrumentalPlaceholder\(\) -> some View",
                         r"showsRetry: false,\s*showsIcon: false"),
           "纯音乐歌词空态必须走 instrumentalPlaceholder：showsRetry false + showsIcon false（T97，只保留「该歌曲为纯音乐，没有歌词」）")
    c.need_raw(LYRICS_PANE, (r'if showsIcon \{\s*Image\(systemName: "quote\.bubble"\)',),
               "歌词空态留言框图标必须受 showsIcon 控制（T97）")
    c.need(DOCUMENT_PICKER, (r"dismissingPick", r"controller\.dismiss\(animated: true\)\s*\{",
                             r"finish\(\.picked\(picked\)\)"),
           "选中文件后必须等系统选择器退场完成再回调 .picked，避免结果页撞退场动画（T36）")
    # T43：零延迟 + 清理选择器临时副本（取代 T36 的 1.5s 退场等待）
    c.forbid(DOCUMENT_PICKER, (r"waitForTransientOverlaysToDismiss", r"windowLevel > \.normal"),
             "选择器呈现不得再等待 SwiftUI Menu 高层窗口退场（T43：延迟根因）")
    c.need_raw(DOCUMENT_PICKER, (r"picker\.inbox-cleanup", r"await clearPickerInbox\(\)",
                                 r"clearPickerInboxes\("),
               "选择器 present 前必须清理系统 asCopy Inbox 残留（T43）")
    c.forbid(DOWNLOADS_SCREEN, (r"\bMenu\s*\{",),
             "下载页导入入口不得再用 SwiftUI Menu（会起高层临时窗口→只能等待，T43）")
    c.need(DOWNLOADS_SCREEN, (r"DownloadMoreMenu", r"showsMoreMenu"),
           "下载页三点入口必须是应用内菜单（同一窗口，点项可直接弹选择器，T43）")
    c.forbid_raw(TIME_BUDGET, (r"pickerOverlayDismissTimeout", r"pickerOverlayDismissPoll"),
                 "选择器不得再保留退场等待常量（T43）")
    c.need(LOCAL_LIBRARY_POLICIES,
           (r"func clearPickerInboxes\(temporaryURL: URL, documentsURL: URL\) -> Int",),
           "选择器临时副本清理必须有唯一策略函数（T43）")
    c.need_raw(LOCAL_LIBRARY_POLICIES, (r"hasSuffix\(\"-Inbox\"\)",),
               "选择器临时副本目录识别必须是 *-Inbox（T43）")
    c.forbid(DOCUMENT_PICKER, (r"controller\.dismiss\(animated: true\)\s*\n\s*finish\(\.picked",
                               r"controller\.dismiss\(animated: true\)\s*\n\s*Task"),
             "选中文件后不得同步 resume 或绕过退场完成就打开结果页（T36）")
    # T42 搜索结果缺封面：酷我搜索解析专辑封面字段 + 同一结果集内跨源回填（零额外请求）
    c.need_raw(KUWO_SEARCH_PARSER, (r"web_albumpic_short",
                                    r"albumCoverBase = \"https://img2\.kuwo\.cn/star/albumcover/\"",
                                    r"coverURL: albumCoverURL\("),
               "酷我搜索必须解析 web_albumpic_short 专辑封面（T42）")
    c.forbid_raw(KUWO_SEARCH_PARSER, (r"MVPIC", r"web_artistpic_short"),
                 "酷我搜索不得把横图/歌手头像字段当封面（T42）")
    c.need(SEARCH_BACKFILL, (r"enum SearchCoverBackfill",
                             r"CoverMatch\.pickFirstCoverURL",
                             r"func covers\(songs: \[DisplayedTrack\]",
                             r"\$0\.platform != song\.platform"),
           "同结果集跨源封面回填必须复用唯一身份闸 CoverMatch（T42）")
    c.need(SEARCH_ENGINE, (r"SearchCoverBackfill\.covers", r"displayCoverURLs"),
           "搜索合并后必须计算展示用封面回填（T42）")
    c.need(SEARCH_SCREEN, (r"model\.displayCovers\[row\.id\]",),
           "搜索页必须把展示封面传给结果行（T42）")
    c.need(SEARCH_RESULT_ROW, (r"artworkURL: String\?", r"artworkURL: artworkURL"),
           "搜索结果行必须支持展示封面（T42）")
    # T37 多重转义歌手字段：ArtistText 必须消费任意层反斜杠，不得残留 \ 与 / 拼成 V 形
    c.need(ARTIST_TEXT, (r"func escapeCode", r"let escape = escapeCode"),
           "ArtistText 必须消费多重反斜杠转义（T37）")
    c.forbid(ARTIST_TEXT, (r"isEscapeStart",),
             "ArtistText 不得回退只吃单层反斜杠的旧解码（T37）")

    # T67（2026-12-29 老板口径，第二次修订）：下载弹窗对齐多歌手选择弹层（PlayerArtistSheet）——
    # 半遮盖（0.45 遮罩压暗、上方页面保留可见，点空白关闭）+ 全宽贴底、面板本身完全不透明；
    # 三档选项重做成「选择音质」分组列表（128K/320K/FLAC 徽标 + 档位名 + 说明 + 下载箭头）。
    # 旧 U60/U68 的「四周圆角浮卡 + 左右/底部 16 留白」与第一版的「整屏不透明盖住页面」都不得回退。
    c.need(DOWNLOAD_ENTRY, (r"ZStack\(alignment: \.bottom\)",
                            r"Color\.black\.opacity\(0\.45\)",
                            r"\.onTapGesture \{ model\.closePanel\(\) \}",
                            r"DownloadPanel\(model: model\)\s*\n\s*\.frame\(maxWidth: \.infinity\)"),
           "下载弹窗必须半遮盖（0.45 遮罩压暗页面、仍可点空白关闭）+ 面板全宽贴底（T67）")
    c.forbid(DOWNLOAD_ENTRY, (r"Palette\.background\s*\n\s*\.ignoresSafeArea\(\)",
                              r"\.padding\(\.horizontal, Spacing\.l\)",
                              r"\.padding\(\.bottom, Spacing\.l\)"),
             "下载弹窗不得回退整屏不透明盖住页面（老板要求半遮盖）或左右/底部留白浮卡（T67）")
    c.need(DOWNLOAD_PANEL, (r"UnevenRoundedRectangle\(", r"topLeadingRadius: Radius\.sheet",
                            r"bottomLeadingRadius: 0", r"bottomTrailingRadius: 0",
                            r"topTrailingRadius: Radius\.sheet",
                            r"\.fill\(Palette\.background\)", r"\.ignoresSafeArea\(edges: \.bottom\)",
                            r"FailureCopy\.downloadChooseQuality",
                            r"FailureCopy\.qualityHint\(tier\)", r"tierBadge\("),
           "下载面板必须全宽贴底（仅上圆角、底色铺满底部安全区）+ 三档改为分组列表（徽标/名称/说明/箭头；T67）")
    c.need_raw(DOWNLOAD_PANEL, (r"sheet\.download\.tier\.",),
               "三档选项必须保留 sheet.download.tier.<raw> 标识（T67）")
    c.forbid(DOWNLOAD_PANEL, (r"RoundedRectangle\(cornerRadius: Radius\.sheet",),
             "下载面板不得回退四周圆角浮卡（T67）")
    # T68（2026-12-29）：下载选档跨平台补源（FR-DL-003）——《别离开》QQ 只有 128k、网易有真 FLAC。
    c.need(STREAM_RULES, (r"public static func satisfies\(_ audio: ResolvedAudio, want: QualityTier\) -> Bool",
                          r"want == \.lossless \? StreamPolicies\.tierBonus - StreamPolicies\.losslessPenalty"),
           "选无损时真无损必须严格高于 320k（此前打平，先到的 320k 会被当无损档结果）；满足判定唯一入口（T68）")
    c.need(STREAM_ENGINE, (r"upgradeForRequestedQuality: true",
                           r"QualityPicker\.satisfies\(ownSourced, want: quality\)",
                           r"QualityPicker\.satisfies\(localAudio, want: quality\)",
                           r"QualityPicker\.satisfies\(cacheAudio, want: quality\)",
                           r"func resolveRescue\(",
                           r"TimeBudget\.downloadRescueSearch",
                           r"QualityPicker\.best\(rescued, want: quality\)"),
           "下载链本平台档位不足必须按同一身份跨平台补源并择优；低于所选档的本地/播放缓存不得复用（T68 / FR-DL-003）")
    c.need_raw(STREAM_ENGINE, (r"stream\.quality-below", r"stream\.cache-below-quality"),
               "下载链本平台档位不足/缓存低于所选档必须有诊断记录（T68）")
    c.need(TIME_BUDGET, (r"downloadResolve = Duration\.seconds\(25\)",
                         r"downloadRescueSearch = Duration\.seconds\(8\)"),
           "下载解析预算必须用单独 25s（搜索/慢腿/嗅探实测各约 3.5s），不沿用播放首声 8s；补源搜索给足 8s（T68/T74）")
    c.need(DOWNLOAD_ENGINE, (r"TimeBudget\.downloadResolve",),
           "DownloadEngine 解析必须使用 TimeBudget.downloadResolve（T68）")
    # 2026-12-29 r30 真机：网易 4 条腿按完成顺序取前 3 条验真，gdstudio 真 FLAC 恰是第 4 条 → 只剩 320k。
    # 下载选档前 3 条未达所选档时必须继续验剩余候选（仍受同一 deadline，播放链不传 requireSatisfying）。
    c.need(STREAM_ENGINE, (r"requireSatisfying: Bool = false",
                           r"QualityPicker\.satisfies\(bestFirst, want: quality\)",
                           r"requireSatisfying: upgradeForRequestedQuality",
                           r"QualityPicker\.best\(verified \+ fallback, want: quality\)"),
           "下载选档前 3 条未达所选档必须继续验剩余候选（不能被完成顺序截断；T68）")
    # 功能裁判 F1（2026-12-29）：在线播放跨平台补源必须按候选顺序逐个解析、首个成功即返回；
    # 只有下载选档链才并行取全部补源候选择优（不得让在线起播等最慢腿；D-03 / R2.4）。
    c.need(STREAM_ENGINE, (r"if upgradeForRequestedQuality \{",
                           r"for alternate in targets \{",
                           r"requireSatisfying: false\)"),
           "在线播放跨平台补源必须逐个候选首个成功即返回（不得等全部补源候选；D-03/R2.4；F1）")
    # T74（2026-12-29 老板 14:26）：下载选档必须查全所有可查音源——《别离开》酷我官方搜索无原唱，
    # SearchRescue 没给酷我目标，但 kuwo.yaohu 能按歌名+歌手元数据搜并过身份闸拿到真 FLAC。
    c.need(STREAM_CORE, (r"public let searchesByMetadata: Bool",
                         r"searchesByMetadata: Bool = false",
                         r"attemptBudget: Duration\) async -> \[StreamCandidate\]"),
           "下载选档查全所有可查音源：StreamCapabilities 必须声明 searchesByMetadata（默认 false）；"
           "适配器候选接口必须接收引擎传下来的单次尝试预算（T74）")
    c.need(KUWO_KUGOU_STREAM_ADAPTERS, (r"YaohuKuwoAdapter: StreamAdapting",
                                        r"searchesByMetadata: true"),
           "酷我妖狐腿必须声明 searchesByMetadata = true（按歌名+歌手元数据找歌；T74）")
    c.need_raw(KUWO_KUGOU_STREAM_ADAPTERS, (r'string\(data, "name"\)',),
               "妖狐腿身份标题必须取歌名 name（songtitle 是长展示串：实测《别离开》被判不同 → 返回 0 候选；T74）")
    c.need(STREAM_ENGINE, (r"targets \+ metadataSearchTargets\(for: target, already: targets\)",
                           r"func metadataSearchTargets\(for target: PlaybackTarget,",
                           r"capabilities\.searchesByMetadata",
                           r"metadataSeed\(on: platform\)",
                           r"let timing: StreamTimingProfile = requireSatisfying \? \.download : \.playback",
                           r"attemptBudget: timing\.adapterAttempt",
                           r"attemptBudget: timing\.sniffAttempt"),
           "下载选档必须补查按元数据找歌的腿，并按 playback/download 两套时间档案取流（在线播放不变；T74）")
    c.need(STREAM_CORE, (r"func metadataSeed\(on platform: MusicPlatform\) -> TrackSeed",
                         r"TrackSeed\(platform: platform, platformID:"),
           "元数据空 id 种子必须由 Stream.swift 的唯一工厂构造（G23：其它位置不得直接 TrackSeed(...)；T74）")
    c.need_raw(STREAM_CORE, (r'platformID: ""',),
               "元数据补查种子必须 platformID 为空（只有按歌名+歌手找歌的腿会命中；T74）")
    c.need(TIME_BUDGET, (r"downloadStreamPerBackend = Duration\.seconds\(5\)",
                         r"downloadStreamAdapterAttempt = Duration\.seconds\(4\)",
                         r"downloadStreamSniff = Duration\.seconds\(5\)",
                         r"downloadStreamSniffAttempt = Duration\.seconds\(4\)",
                         r"static let playback = StreamTimingProfile\(",
                         r"static let download = StreamTimingProfile\("),
           "下载选档单腿 5s / 单次尝试 4s / 嗅探 5s / 嗅探尝试 4s（实测妖狐 API 3.49s、https Range 3.27s；T74）")
    # T69（2026-12-29 老板口径）：还没真正开始下载（queued/resolving/awaitingConfirmation）不在下载 Tab 展示；
    # 角标与「进行中」同口径；空态看「有可展示记录」；失败仍保留可重试。
    c.need(DOWNLOAD_CORE, (r"case \.downloading, \.verifying:\s*\n\s*return \.active",
                           r"case \.queued, \.resolving, \.awaitingConfirmation, \.cancelled:\s*\n\s*return nil"),
           "下载页仅 downloading/verifying 进「进行中」；queued/resolving/awaitingConfirmation 不展示（T69）")
    c.need(DOWNLOAD_QUERIES, (r"public static func listed\(", r"public static func hasListed\(",
                              r"public static func activeCount\("),
           "下载页可展示记录/空态/角标必须有唯一纯查询（T69）")
    c.need(DOWNLOAD_MODEL, (r"DownloadListQuery\.activeCount\(items\)", r"var hasListedItems: Bool"),
           "下载角标与空态必须复用 DownloadListQuery 的统一口径（T69）")
    c.forbid(DOWNLOAD_MODEL, (r"items\.filter \{ \$0\.status\.isActive \}\.count",),
             "下载角标不得再用 status.isActive（会把未开始下载算进去；T69）")
    c.need(DOWNLOADS_SCREEN, (r"if !model\.hasListedItems",),
           "下载页空态必须以「有可展示记录」判定（T69）")
    c.forbid(DOWNLOADS_SCREEN, (r"if model\.items\.isEmpty",),
             "下载页空态不得再用未过滤的 model.items（会把等确认当空库；T69）")

    # R12 回归测试
    c.test_names_present(TEST_NAMES)

    return ScanResult(violations=c.v, detail=f"M8-10 交互整改 {len(c.v)} 处违反")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
