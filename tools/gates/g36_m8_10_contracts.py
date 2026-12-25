#!/usr/bin/env python3
"""G36 M8-10 交互整改契约（2026-12-25）。

背景：老板 12-25 录屏 15 项反馈：点击反馈只有收藏页合格、歌单广场热门/最新难看、网易歌单只显示 30 张、
播放页点歌手直接跳搜索、歌手大全无搜索、队列亮带/音波不全、歌词白色焦点行不稳、浅色太亮、
导入歌单藏设置、发现标题缺设计、下载歌手筛选难找、搜索页留旧词/不自动弹键盘。
本闸防止这 15 项与后续对话里再被改回去。

规则：
  R1  点击反馈单源：TapFeedback 提供 JZTapFlashBand；ButtonStyles/RowButton 共用
  R2  歌单广场排序：热门/最新改分段控件（保留旧标识），不再回 FilterPill 胶囊
  R3  网易歌单真分页：端口带 offset、仓库 page→offset、解析 total、模型 loadMore、缓存 v2、页尾进度/到底
  R4  播放页歌手：底部弹层 + 歌手大全同源查找 + 多歌手 chooser + 搜索兜底（不再直接跳搜索）
  R5  全局点键盘外收起（窗口手势不吞点击；输入框不触发）
  R6  队列：整行亮带 + 当前行音波 repeatForever + Reduce Motion
  R7  歌词：当前/焦点行 isHighlighted 白底常显，不再只靠 isFocused 停稳后出现
  R8  浅色米纸底令牌（#F4EFE5）+ 测试钉子
  R9  导入歌单入口移到发现页侧栏；设置移除
  R10 发现标题重设计（衬线标题 + DISCOVER 眉题）+ 搜索入口走统一 openSearch + 搜索页自动聚焦
  R11 下载歌手筛选：紧凑入口 + 可搜索弹层（复用模糊匹配引擎）
  R12 回归测试必须在（core/domain/UI 关键用例名）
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
DOWNLOAD_PICKER = f"{FEATURES}/Download/DownloadArtistPickerSheet.swift"
DOWNLOADS_SCREEN = f"{FEATURES}/Download/DownloadsScreen.swift"
PLAYER = f"{FEATURES}/Player/PlayerScreen.swift"
PLAYER_SHEET = f"{FEATURES}/Player/PlayerArtistSheet.swift"
QUEUE = f"{FEATURES}/Player/QueueSheet.swift"
LYRICS_LIST = f"{FEATURES}/Player/LyricsList.swift"
LYRIC_ROW = f"{FEATURES}/Player/LyricLineRow.swift"
PLAYER_STYLE = f"{FEATURES}/Player/PlayerStyle.swift"
SETTINGS = f"{FEATURES}/Settings/SettingsScreen.swift"
ROOT_SHELL = f"{FEATURES}/Shell/RootShellView.swift"
ROOT_MODEL = f"{FEATURES}/Shell/RootViewModel.swift"
SIDEBAR = f"{FEATURES}/Shell/SidebarOverlay.swift"
SEARCH_SCREEN = f"{FEATURES}/Search/SearchScreen.swift"

PORTS = f"{DOMAIN}/Discover/DiscoverPorts.swift"
REPO = f"{DOMAIN}/Discover/DiscoverRepository.swift"
CACHE = f"{DOMAIN}/Discover/DiscoverCache.swift"
ENDPOINTS = f"{DOMAIN}/Discover/DiscoverEndpoints.swift"
PARSER = f"{DOMAIN}/Discover/Parsing/NeteaseDiscoverParser.swift"
KUWO_ARTIST_PARSER = f"{DOMAIN}/Discover/Parsing/KuwoArtistParser.swift"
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
    "testBestMatchUsesAliasAndFallsBackToNil",
    "testKuwoArtistProfileABSParser",
    "testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage",
    "testArtistSearchRanksFuzzyResultsAndDoesNotCache",
    "testFilterArtistsUsesFuzzyNameEngine",
    "testArtistDirectoryFuzzySearchByAlias",
    "testNeteaseSquareLoadsAllPages",
    "testArtistFilterOpensSearchablePickerAndAppliesArtist",
    "testSidebarImportEntryOpensImportPlaylistScreen",
    "testReentryClearsPreviousQueryAndAutoFocusesKeyboard",
    "testTapOutsideKeyboardDismissesKeyboard",
    "testOpenArtistOpensArtistSongSheet",
    "testMultiArtistChooserMissingFallsBackToSearch",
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
        roots = [self.root / "ios-v3/Packages/JZCoreKit/Tests", self.root / "ios-v3/UITests"]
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

    # R1 点击反馈单源
    c.need(TAP, (r"struct JZTapFlashBand", r"scaleEffect\(x: max\(progress", r"JZTapFlashDriver"),
           "点击亮带必须由 JZUI/TapFeedback 单源提供")
    c.need(BUTTON, (r"JZTapFlashBand\(progress: flashProgress, alpha: flashAlpha\)",
                    r"JZTapFlashDriver\.begin", r"triggerFlash\(\)"),
           "所有 .jzPress 按钮/卡片必须走共用亮带（与收藏行同一套）")
    c.need(ROW, (r"JZTapFlashBand\(progress: flashProgress, alpha: flashAlpha\)",),
           "行壳亮带必须使用共用 JZTapFlashBand")
    c.forbid(BUTTON, (r"jzPressSubtle",), "不得恢复第二套轻按参数")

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

    # R4 播放页歌手弹层 + 多歌手
    c.need(PLAYER, (r"PlayerArtistSheet\(", r"ArtistSearchRules\.uniqueNames",
                    r"artistPrompt = PlayerArtistPrompt", r"pendingArtistSearch"),
           "播放页歌手点击必须走歌手弹层/搜索兜底的统一流程")
    c.need(PLAYER_SHEET, (r"loadArtistSearch", r"DiscoverArtistSearchRank\.bestMatch",
                          r"origin: \.artist", r"onFallbackSearch"),
           "歌手弹层必须优先查歌手大全同源，查不到回搜索，点歌走整列队列")
    c.need_raw(PLAYER_SHEET, (r"player\.artist\.choice\.", r"选择歌手"),
               "多歌手必须有选择页（与旧版 chooser 一致）")
    c.need(DIRECTORY_MODEL, (r"loadArtistSearch", r"func search\(_ raw: String\)",
                             r"clearSearch"),
           "歌手大全必须有搜索/清空，数据走同一歌手搜索")

    # R5 点键盘外收起
    c.need(KEYBOARD, (r"cancelsTouchesInView = false", r"UITextField", r"UITextView",
                      r"resignFirstResponder", r"gestureRecognizer"),
           "全局键盘收起必须用不吞点击的窗口手势，且输入框内不触发")
    c.need(ROOT_SHELL, (r"jzKeyboardDismissOnTapOutside\(\)",),
           "根壳必须安装全局点键盘外收起")

    # R6 队列亮带 + 音波
    c.need(QUEUE, (r"JZRowButton", r"listHorizontalInset: CGFloat = 0",
                   r"repeatForever\(autoreverses: true\)",
                   r"MotionPolicies\.queueBarDurationBase", r"reduceMotion"),
           "队列必须整行亮带、音波 repeatForever 且遵守 Reduce Motion")

    # R7 歌词白底常显
    c.need(LYRICS_LIST, (r"isHighlighted: index == visualFocus",),
           "歌词必须把视觉焦点行传给 isHighlighted（滚动中跟随）")
    c.need(LYRIC_ROW, (r"let isHighlighted: Bool", r"if isHighlighted",
                       r"PlayerLayout\.lyricHighlightFillOpacity"),
           "歌词白底必须由 isHighlighted 常显，不得只在 isFocused 停稳后出现")
    c.need(PLAYER_STYLE, (r"lyricHighlightFillOpacity",), "歌词常显白底不透明度必须有令牌")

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
    c.need(DISCOVER_SCREEN, (r"Typography\.discoverTitle", r"Button\(action: onOpenSearch\)"),
           "发现页标题必须重设计；搜索入口必须走统一 openSearch")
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

    # R11 下载歌手筛选
    c.need(DOWNLOAD_HEADER, (r"onArtistFilter",), "下载页头必须使用紧凑歌手筛选入口")
    c.need_raw(DOWNLOAD_HEADER, (r"downloads\.artistFilter",), "下载歌手筛选入口标识必须保留")
    c.forbid_raw(DOWNLOAD_HEADER, (r"artistChip", r"headerArtistChips", r"\bartistMenu\b", r"Menu\s*\{"),
                 "下载页不得回退到长胶囊/末尾全部歌手菜单")
    c.need(DOWNLOAD_PICKER, (r"DownloadListQuery\.filterArtists",),
           "下载歌手弹层必须走统一模糊搜索")
    c.need_raw(DOWNLOAD_PICKER, (r"downloads\.artistPicker\.search", r"downloads\.artist\.all"),
               "歌手弹层必须有搜索框与置顶全部歌手")
    c.need(DOWNLOADS_SCREEN, (r"DownloadArtistPickerSheet\(model:", r"showsArtistPicker"),
           "下载页必须能打开歌手筛选弹层")

    # R12 回归测试
    c.test_names_present(TEST_NAMES)

    return ScanResult(violations=c.v, detail=f"M8-10 交互整改 {len(c.v)} 处违反")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
