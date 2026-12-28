#!/usr/bin/env python3
"""G33 M8-6 对齐契约（行/搜索/导入/封面/歌单/旧架构单一源）。

抓什么：M8-6（2026-12-21）逐项对齐旧版时，七类问题都容易在后续改动里“悄悄长回去”——
  ① 行高/短平台名/心形尺寸/整行反馈/封面槽又分叉（两套 SongRow、条件隐藏封面、22pt 心形）；
  ② 首页最新单曲/榜单模块/计数又回旧实现（叠放头像、46 槽、可见序号、countText）；
  ③ 搜索又变成“无联想/历史大格子/提交收键盘失效/状态行报合并去重”；
  ④ 导入又回 `.fileImporter` / 改成文件夹就地选择 / 回 App 内歌曲列表 / 外部的 Inbox·tmp 副本不先暂存或误当库内就地 / 把 ape·ogg 当可播；
  ⑤ 封面又绕开 `TrackArtwork`/`CoverResolver`，或在 Cover 里自建身份/网络/缓存；
  ⑥ 歌单导入在 Feature/Network 里摸文件/造引擎/写第二份存储（唯一写入口是 `PlaylistImportEngine`）；
  ⑦ 又带回旧架构的 `MyPlaylistStore`/`CoverImageCache` 等第二真值源。

为什么编译器管不了：这些都是“跨文件的结构/口径”——例如 `SongRow` 里换成 `ShareText.displayName`
仍能编译、UI 照样出字，但平台长名会把副行/时长挤坏；`ImportSheet` 换回 `.fileImporter` 仍能编译，
但真机“打开”无回调；Feature 里 `FileManager` 读歌单也合法却会造出第二份读取源。

可执行口径（文本级，去注释/去字符串后判断；每条都可由 G33 考试的红/绿样本复现）：
  R1 行/心形/短名：SongRow 必须有 `PlatformText.shortName(for:`/`TrackArtwork(`/`JZRowShell(`，不得有
     `ShareText.displayName`/`RemoteImage(`；FavoriteButton 不得用 `Typography.title` 且走
     `RowLayoutPolicy.heartGlyphList`；CoverPane 事实胶囊走 `PlatformText.shortName(for:` 且用 `TrackArtwork(`；
     `RowLayoutPolicy` 的 16/16/20 心形、contentHorizontalInset 20、module 46/60/26 与 `favoriteSize=20` 不许改；
     `RowButton` 必须提供 `struct JZRowShell`。
  R2 首页模块/计数：DiscoverCards 必须有 `DiscoverHomeAvatarHeader`/`TrackArtwork(`/`RowLayoutPolicy.moduleArtworkSide`，
     不得再写 `if let cover = track.coverURL` 的条件封面；DiscoverHomeSections 必须有 `case .myPlaylists`、
     `DiscoverHomeAvatarHeader`；榜单组件 `DiscoverHomeChartSection` 内必须走 `JZRowShell(`（整行亮带，
     不得回 `.buttonStyle(.jzPress)`），而同一文件里的歌手/最近播放/最新单曲/歌单广场等**卡片**统一用
     `.jzPress`（2026-12-24 老板要求全局点击效果；不再有 `jzPressSubtle` 第二套）；
     DiscoverBilibiliSection 同样必须走 `JZRowShell(` 且不得回 `.buttonStyle(.jzPress)`；DiscoverListScaffold 必须保留
     `usesVisibleOrdinalRanks`/`countText`/`showsPlatformChip` 三个参数。
  R3 搜索：SearchHistoryChips 必须走 `FlowLayout(`，不得用 `LazyVGrid`；SearchHeader 提交必须收键盘
     （`focused.wrappedValue = false` 且 `= true` 最多 1 处=清空按钮）；SearchModel 必须有 `showsSuggestions`，
     不得残留「合并 / 去重 / static func shortName」；SearchEngine 必须用 `SearchSuggestionPolicy.shouldSuggest`
     并带 `artistLine:`；SearchStatusLine 必须用 `PlatformText.shortName`，不得出现「合并」「去重」。
  R4 导入（2026-12-24 C 方案 + 2026-12-28 T48 口径变更：两个入口、同一套引擎）：
     ① 系统多选文件（App 外文件唯一入口）：ImportSheet 必须调 `pickFiles`，标识必须是 `import.section.files`/`import.pickFiles`（仅 1 个），
     不得含 `.fileImporter`/直接 UIKit，也不得出现 `appFolderFiles`/`importFromAppFolder`/`loadAppFolder`/
     `claimAppFolderFiles`/`pickFolder`/旧 `import.folder.*`（系统选择器页不展示 App 内歌曲或文件夹入口）；
     DocumentPickerLive 必须 `UIDocumentPickerViewController` + `[.audio, .item]` + `asCopy: true` + 多选，
     禁止 `.folder`/`asCopy: false`/单选（旧版实证：这台手机只有复制模式会回调）；
     `FilePicking` 端口必须 `pickAudioFiles`，不得再留 `pickAudioFolder`；
     ② App 内文件夹导入（2026-12-28 老板拍板 A：恢复旧版逻辑；系统选择器 asCopy 选 App 自己 Documents 的大批量文件会长时间不回调）：
     AppFolderImportSheet 只读 Domain 候选（`folderCandidates`/`refreshFolderCandidates`），标识
     `folderImport.importAll`/`folderImport.importSelected`/`folderImport.selectAll`/`folderImport.row`/`folderImport.count`，
     不得自己摸文件系统（`FileManager`/`URLSession`/`UserDefaults`）、不得弹系统选择器或调认领引擎；
     选好后经下载页 `AppFolderImportSheet(` + `showsFolderImport` + `beginImport(pendingFolderURLs)` 走与系统选择器同一条 `importFiles` 引擎；
     DownloadMoreMenu 必须有 `downloads.importAppFolder` + `LocalImportCopy.appFolderMenuTitle`；
     `LocalLibraryServing` 必须暴露 `appFolderCandidates`（只列候选），仍不得暴露 `appFolderAudioFiles`/`claimAppFolderFiles`（UI 不得直调引擎级认领/扫描）；
     LocalLibraryLive 必须有 `startAccessingSecurityScopedResource` 与成对 `stopAccessing...`、staging、
     `copyItem`、`extraDirectory`，逐首开关 scope（禁止把 690 个 token 攒在数组里）；
     选择器来源只许 `copyItem`（绝不 move 来源），并必须用 `temporaryURL` + `isPickerStagingCopy` 清理
     `Documents/Inbox`/tmp 的临时副本；新增 `LocalImportSourceLive+Files.swift` 只许 `.externalStaged`/`.picker`
     单文件展开，不得含 `.inPlace`/`.appFolder`/`containingLibraryRoot`/`enumerator(`（不得回文件夹递归/就地认领）；
     ImportEngine 必须 `source.acquire(` + `commitNew` + `inPlace: []`（picker URL 一律先暂存后解析/不覆盖）；
     LocalLibraryPolicies 必须 `undecodableExtensions`、`grabBudget`、`consecutiveMissingAbort`、
     `shouldStopGrabbing`、`isPickerStagingCopy`，且 `supportedExtensions` 里不得再映射 `"ape":`/`"ogg":`；
     DownloadRow 必须走 `SongRow(` + `footer:`（2026-12-24 老板拍板，行统一为全局 SongRow）；
     DownloadsScreen 空态必须有 `downloads.empty.import`。
  R4 导入（旧记录，2026-12-24 已废止）：曾守 `pickFolder` + `.folder` + `asCopy:false` 单选；该模式在本机不回调，已按老板 C 方案改回多选文件 + `asCopy:true`。
  R5 封面：`JZDomain/Cover/*` 必须用 `IdentityEngine` 与 `CoverPolicy.maxExternalLookups`；TrackArtwork 必须
     依赖 `CoverResolving`/`CoverPolicy`；SongRow/DiscoverCards/MiniPlayerBar/CoverPane 必须接
     `TrackArtwork(`（下载行统一由 SongRow 渲染，不再自绘）；CoverResolverLive/NetworkCoverFetcher 不得直接 `URLSession`；RemoteImageLoaderLive 必须
     `ImageIO`/`downsample`；ImagePolicies 必须保留 `localFilePath`/`source(for:)`；Cover 目录不得出现
     `CoverImageCache`/`CoverResolver.shared`。
  R6 歌单：Features 的 PlaylistImport/MyPlaylists 文件及 DiscoverMyPlaylistsSection 不得出现 `FileManager`/
     `FileStore`/`JSONEncoder`/`URLSession`/`PlaylistImportEngine`/`import UIKit`/`import JZNetwork`/
     `import JZPlatform`；Network/PlaylistImport 不得 `FileManager`/`JSONEncoder`/`write(to:`/`Data(contentsOf:`；
     `PlaylistImportEngine(` 只许 App 层与 Tests 构造；`my_playlists.json` 字面量只许 `LegacyLayout.swift`；
     Features 不得出现 `ImportedPlaylists.json`；DiscoverHomeSections 必须有 `DiscoverHomeMyPlaylistsSection`；
     AppContainer+Discover 必须注册 `.myPlaylists`；AppContainer+PlaylistImport 必须构造唯一引擎；模型必须有
     `ImportFailureCode`/`PlaylistImportCopy` 路由（`FailureCopy` 引用在 Core 单独校验）。
  R7 口径：SettingsSectionPlayback 外观分组行内标签必须是 `title: "主题"`（不得再 `title: "外观"`）；
     DownloadPanel/SettingsSectionDownloadsData 必须共用 `DownloadBreadcrumb.text`（2026-12-26 起下载页头
     不再展示保存位置，DownloadHeader 不在该列表）；
     DiscoverScreen 搜索胶囊提示必须用 `Palette.accent`。
  R8 旧架构禁词（全仓业务源码）：`MyPlaylistStore`、`CoverImageCache`、`CoverResolver.shared`、
     `PlaylistImport.shared`。
  R9 整屏/布局/路径/下载行亮带（真机回访 2026-12-21）：`PlayerScreen` 的 `PlayerBackdrop` 必须在 page 之外
     且带 `.ignoresSafeArea()`（挂 page 内只铺安全区、露黑底；放根层 ZStack 兄弟会撑大 GeometryReader 宽度，
     顶栏 chevron/更多与快捷行收藏/音源被挤出屏幕——r105 真机发现，须挂根层 `.background(...)`）；
     （2026-12-26 起下载页头不再显示保存路径；设置页保存位置仍用 DownloadBreadcrumb.text）；
     `DownloadRow` 必须把状态条作为 SongRow 的 footer（`footer:` +
     `footerTriggersAction:`），亮带才罩住整行（2026-12-24 起行本体统一 SongRow，不再自绘 48pt 行）。
  R10 点击反馈统一：`JZFeatures/**` 与 `JZUI/**`（白名单文件除外）不得出现 `.buttonStyle(.plain)`
     （会盖掉根层 `.jzPress`，点下去无动画），也不得出现 `.buttonStyle(.bordered)`/`.buttonStyle(.automatic)`
     （系统样式与全局 `.press` 不一致）；行用 `JZRowShell`/`JZRowButton`（整行亮带），
     按钮/卡片用 `.jzPress`/`.jzPrimaryButton`/`.jzDangerButton`（2026-12-24 起删除 jzPressSubtle 第二套按压参数）。
     白名单文件（仅放行 `.plain`）：`JZUI/RowButton.swift`（行壳内部用 .plain 承载亮带）、
     `JZFeatures/Player/LyricLineRow.swift`（歌词文字命中区自带聚焦高亮）、
     `JZFeatures/Player/PlayerTuningOverlay.swift`（仅调参面板，正式包不编译）。

逃逸：`// gate-g33-ok <理由>` 标在违规行（同一行）；当前真实仓库 5 条（R10：侧栏整屏遮罩 1、
旧版 TextSegmentedTabs 1、下载行左滑系统按钮 3），评审需逐条看理由。
缺文件：ios-v3 不存在 → 绿（跳过）；ios-v3 存在但约定锚点文件缺失 → 红；`PlaylistImport`/`MyPlaylists`
目录不存在或为空 → 红（防止把整块功能删掉绕过）。

用法：python tools/gates/g33_alignment_contracts.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    iter_swift_files,
    line_of,
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
    strip_comments_only,
)

GATE_ID = "G33"
TITLE = "M8-6 对齐契约"
ESCAPE = re.compile(r"//\s*gate-g33-ok\b")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
JZUI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"
APP = "ios-v3/App"

# 约定锚点（缺 = 红；防止删功能式绕过）
ANCHORS = (
    f"{CORE}/PlatformText.swift",
    f"{CORE}/Policies/VisualPolicies.swift",
    f"{CORE}/Policies/LocalLibraryPolicies.swift",
    f"{CORE}/Policies/CoverPolicies.swift",
    f"{CORE}/Policies/ImportPolicies.swift",
    f"{CORE}/ImportRules.swift",
    f"{CORE}/PlaylistImportCopy.swift",
    f"{CORE}/LocalImportCopy.swift",
    f"{DOMAIN}/LocalLibrary/ImportEngine.swift",
    f"{DOMAIN}/Cover/CoverResolver.swift",
    f"{DOMAIN}/PlaylistImport/PlaylistImportEngine.swift",
    f"{DOMAIN}/Search/SearchEngine.swift",
    f"{JZUI}/RowButton.swift",
    f"{NETWORK}/Cover/CoverResolverLive.swift",
    f"{NETWORK}/Cover/NetworkCoverFetcher.swift",
    f"{PLATFORM}/DocumentPickerLive.swift",
    f"{PLATFORM}/LocalLibraryLive.swift",
    f"{PLATFORM}/LocalImportSourceLive+Files.swift",
    f"{DOMAIN}/LocalLibrary/LocalImportModels.swift",
    f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift",
    f"{PLATFORM}/RemoteImageLoaderLive.swift",
    f"{FEATURES}/Library/SongRow.swift",
    f"{FEATURES}/Library/FavoriteButton.swift",
    f"{FEATURES}/Discover/Home/DiscoverCards.swift",
    f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift",
    f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift",
    f"{FEATURES}/Discover/Home/DiscoverScreen.swift",
    f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift",
    f"{FEATURES}/Search/SearchModel.swift",
    f"{FEATURES}/Search/SearchHeader.swift",
    f"{FEATURES}/Search/SearchHistoryChips.swift",
    f"{FEATURES}/Search/SearchStatusLine.swift",
    f"{FEATURES}/Download/ImportSheet.swift",
    f"{FEATURES}/Download/AppFolderImportSheet.swift",
    f"{FEATURES}/Download/DownloadMoreMenu.swift",
    f"{FEATURES}/Download/DownloadRow.swift",
    f"{FEATURES}/Download/DownloadsScreen.swift",
    f"{FEATURES}/Download/DownloadHeader.swift",
    f"{FEATURES}/Download/DownloadPanel.swift",
    f"{FEATURES}/Settings/SettingsSectionPlayback.swift",
    f"{FEATURES}/Settings/SettingsSectionDownloadsData.swift",
    f"{FEATURES}/Player/CoverPane.swift",
    f"{FEATURES}/Player/PlayerScreen.swift",
    f"{FEATURES}/Player/MiniPlayerBar.swift",
    f"{FEATURES}/Player/QuickActionsRow.swift",
    f"{FEATURES}/Cover/TrackArtwork.swift",
    f"{APP}/AppContainer+PlaylistImport.swift",
    f"{APP}/AppContainer+Discover.swift",
    f"{FEATURES}/Library/PlaylistImport/PlaylistImportModel.swift",
    f"{FEATURES}/Library/MyPlaylists/MyPlaylistsScreen.swift",
)

# R8：旧架构/第二真值源禁词
LEGACY_TOKENS = ("MyPlaylistStore", "CoverImageCache", "CoverResolver.shared", "PlaylistImport.shared")

# R10：点击反馈统一（旧版根层 `.buttonStyle(.press)`；显式 .plain 会盖掉根层反馈，系统 bordered/automatic 不一致）
# 仅放行 `.plain` 的白名单文件（bordered/automatic 仍一律禁止）。
PRESS_FEEDBACK_WHITELIST = {
    f"{JZUI}/RowButton.swift": "行壳内部用 .plain 承载整行亮带",
    f"{FEATURES}/Player/LyricLineRow.swift": "歌词文字命中区自带聚焦高亮",
    f"{FEATURES}/Player/PlayerTuningOverlay.swift": "仅调参面板（正式包不编译）",
}
PRESS_FEEDBACK_FORBIDDEN = re.compile(r"\.buttonStyle\(\s*\.(plain|bordered|automatic)\s*\)")
PRESS_FEEDBACK_MESSAGE = {
    "plain": "`.buttonStyle(.plain)` 会盖掉根层 .jzPress（点击无动画）",
    "bordered": "`.buttonStyle(.bordered)` 是系统样式，与全局 .jzPress 不一致",
    "automatic": "`.buttonStyle(.automatic)` 是系统样式，与全局 .jzPress 不一致",
}


def _code(raw: str) -> str:
    """去注释 + 去字符串（看代码 token / 标识符）。"""
    return strip_comments_and_strings(raw)


def _noc(raw: str) -> str:
    """去注释保留字符串（看字面量）。"""
    return strip_comments_only(raw)


class Ctx:
    def __init__(self, root: Path):
        self.root = root
        self.v: list[Violation] = []
        self.cache: dict[str, str] = {}

    def raw(self, rel: str) -> str | None:
        if rel in self.cache:
            return self.cache[rel]
        path = self.root / rel
        if not path.is_file():
            return None
        text = read_text(path)
        self.cache[rel] = text or ""
        return self.cache[rel]

    def bad(self, rel: str, message: str, needle: str | None = None, raw: str | None = None) -> None:
        line = 1
        text = self.raw(rel) if raw is None else raw
        if text and needle:
            index = text.find(needle)
            if index >= 0:
                line = line_of(text, index)
        self.v.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))

    def need(self, rel: str, *tokens: str) -> str | None:
        """文件存在且代码含全部 token；返回 raw 或 None（违规已记）。"""
        raw = self.raw(rel)
        if raw is None:
            self.bad(rel, f"缺少约定文件（M8-6 锚点；防删功能式绕过）")
            return None
        # 保留字符串字面量：部分契约 token 本身就是文案/标识（如 `downloads.empty.import`、`title: "主题"`）。
        text = _noc(raw)
        for token in tokens:
            if token not in text:
                self.bad(rel, f"必须保留 `{token}`（M8-6 对齐契约）", token, raw)
        return raw

    def forbid(self, rel: str, patterns: tuple[str, ...], *, raw_strings: bool = False,
               message: str = "") -> None:
        """代码/字面量禁词；去注释后匹配，逐行报告；同文件每 pattern 只报一次。"""
        raw = self.raw(rel)
        if raw is None:
            return
        text = _noc(raw) if raw_strings else _code(raw)
        lines = raw.splitlines()
        for pattern in patterns:
            match = re.search(pattern, text, flags=re.MULTILINE)
            if not match:
                continue
            line_no = line_of(text, match.start())
            raw_line = lines[line_no - 1] if 0 < line_no <= len(lines) else ""
            if ESCAPE.search(raw_line):
                continue
            self.v.append(Violation(
                path=rel, line=line_no, rule=GATE_ID,
                message=(message or f"不得出现 `{pattern}`（M8-6 对齐契约）"),
            ))

    def files(self, globs: tuple[str, ...]) -> list[str]:
        return [relative(self.root, path) for path in iter_swift_files(self.root, globs)]


def _check_rows(c: Ctx) -> None:
    song_row = f"{FEATURES}/Library/SongRow.swift"
    raw = c.need(song_row, "PlatformText.shortName(for:", "TrackArtwork(", "JZRowShell(")
    if raw:
        c.forbid(song_row, (r"ShareText\.displayName", r"RemoteImage\(",
                            r"Typography\.title\b"), message="行不得回退到长平台名/裸 RemoteImage/22pt 心形")
    fav = f"{FEATURES}/Library/FavoriteButton.swift"
    fav_raw = c.need(fav, "RowLayoutPolicy.heartGlyphList")
    if fav_raw:
        c.forbid(fav, (r"Typography\.title\b",), message="心形字号不得回 22pt（列表 16/迷你 16/播放页 20）")
    cover_pane = f"{FEATURES}/Player/CoverPane.swift"
    cp_raw = c.need(cover_pane, "PlatformText.shortName(for:", "TrackArtwork(")
    if cp_raw:
        c.forbid(cover_pane, (r"ShareText\.displayName",), message="播放页事实胶囊必须用平台短名")
    vis = f"{CORE}/Policies/VisualPolicies.swift"
    vis_raw = c.raw(vis)
    if vis_raw is None:
        c.bad(vis, "缺少 RowLayoutPolicy 锚点")
    else:
        code = _code(vis_raw)
        expected = (
            (r"heartGlyphList\s*:\s*Double\s*=\s*16", "heartGlyphList = 16"),
            (r"heartGlyphMini\s*:\s*Double\s*=\s*16", "heartGlyphMini = 16"),
            (r"heartGlyphPlayer\s*:\s*Double\s*=\s*20", "heartGlyphPlayer = 20"),
            (r"favoriteSize\s*:\s*Double\s*=\s*20", "favoriteSize = 20"),
            (r"contentHorizontalInset\s*:\s*Double\s*=\s*20", "contentHorizontalInset = 20"),
            (r"moduleArtworkSide\s*:\s*Double\s*=\s*46", "moduleArtworkSide = 46"),
            (r"moduleRowHeight\s*:\s*Double\s*=\s*60", "moduleRowHeight = 60"),
            (r"moduleRankWidth\s*:\s*Double\s*=\s*26", "moduleRankWidth = 26"),
        )
        for pattern, label in expected:
            if not re.search(pattern, code):
                c.bad(vis, f"视觉契约被改：`{label}`（M8-6 老板拍板）", label, vis_raw)
    c.need(f"{JZUI}/RowButton.swift", "struct JZRowShell")
    quick = f"{FEATURES}/Player/QuickActionsRow.swift"
    q_raw = c.need(quick, "favoriteSize")
    if q_raw:
        c.forbid(quick, (r"Typography\.title\b",), message="播放页心形字号必须走 favoriteSize=20")


def _type_block(code: str, name: str) -> str | None:
    """在去注释/去字符串的代码里取一个类型声明的花括号块（用于把契约收窄到具体组件）。"""
    match = re.search(rf"\b(?:struct|class|actor|enum|extension)\s+{re.escape(name)}\b", code)
    if match is None:
        return None
    start = code.find("{", match.end())
    if start < 0:
        return None
    depth = 0
    for index in range(start, len(code)):
        if code[index] == "{":
            depth += 1
        elif code[index] == "}":
            depth -= 1
            if depth == 0:
                return code[start:index + 1]
    return None


def _check_home(c: Ctx) -> None:
    cards = f"{FEATURES}/Discover/Home/DiscoverCards.swift"
    raw = c.need(cards, "DiscoverHomeAvatarHeader", "TrackArtwork(", "RowLayoutPolicy.moduleArtworkSide")
    if raw:
        c.forbid(cards, (r"if\s+let\s+cover\s*=\s*track\.coverURL",
                         r"if\s+let\s+cover\s*=\s*track\.cover"),
                 message="模块行封面不得再条件隐藏（固定 46 槽，无图也占位）")
    sections = f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift"
    sections_raw = c.need(sections, "case .myPlaylists", "DiscoverHomeAvatarHeader")
    if sections_raw is not None:
        chart = _type_block(_code(sections_raw), "DiscoverHomeChartSection")
        if chart is None:
            c.bad(sections, "首页榜单组件 DiscoverHomeChartSection 缺失（必须用 JZRowShell 整行亮带）")
        else:
            if "JZRowShell(" not in chart:
                c.bad(sections, "首页榜单歌曲行必须走 JZRowShell 整行亮带（不得自绘行/回缩放）",
                      "DiscoverHomeChartSection", sections_raw)
            if re.search(r"\.buttonStyle\(\.jzPress\)", chart):
                c.bad(sections, "首页榜单歌曲行必须走 JZRowShell 整行亮带（不得回 jzPress 缩放/压暗）",
                      "DiscoverHomeChartSection", sections_raw)
            if re.search(r"\.jzPressSubtle\b", _code(sections_raw)):
                c.bad(sections, "首页卡片不得回 jzPressSubtle（点击效果统一为全局 jzPress）",
                      "DiscoverHomeChartSection", sections_raw)
    bili = f"{FEATURES}/Discover/Home/DiscoverBilibiliSection.swift"
    c.need(bili, "JZRowShell(")
    c.forbid(bili, (r"\.buttonStyle\(\.jzPress\)",),
             message="B 站首页榜行必须走 JZRowShell 整行亮带（不得回 jzPress 缩放/压暗）")
    scaffold = f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift"
    c.need(scaffold, "usesVisibleOrdinalRanks", "countText", "showsPlatformChip")


def _check_search(c: Ctx) -> None:
    chips = f"{FEATURES}/Search/SearchHistoryChips.swift"
    chips_raw = c.need(chips, "FlowLayout(")
    if chips_raw:
        c.forbid(chips, (r"LazyVGrid",), message="历史必须流式紧凑（FlowLayout），不得回大格子")
    header = f"{FEATURES}/Search/SearchHeader.swift"
    raw = c.need(header, "focused.wrappedValue = false")
    if raw:
        code = _code(raw)
        if len(re.findall(r"focused\.wrappedValue\s*=\s*true", code)) > 1:
            c.bad(header, "提交后只能由清空按钮重新聚焦（`focused.wrappedValue = true` 最多 1 处）", "focused.wrappedValue = true", raw)
    model = f"{FEATURES}/Search/SearchModel.swift"
    m_raw = c.need(model, "showsSuggestions", "trimmedInput")
    if m_raw:
        c.forbid(model, (r"合并", r"去重"), raw_strings=True,
                 message="状态行不得报合并/去重（旧口径已按 PM 拍板移除）")
        c.forbid(model, (r"static\s+func\s+shortName\b",),
                 message="平台短名不得再存第二份映射（唯一源 PlatformText）")
    engine = f"{DOMAIN}/Search/SearchEngine.swift"
    e_raw = c.need(engine, "SearchSuggestionPolicy.shouldSuggest", "artistLine:")
    if e_raw:
        c.forbid(engine, (r"contains\(.*title",), message="联想/搜索身份不得用标题包含式第二套判定")
    status = f"{FEATURES}/Search/SearchStatusLine.swift"
    s_raw = c.need(status, "PlatformText.shortName")
    if s_raw:
        c.forbid(status, (r"合并", r"去重"), raw_strings=True,
                 message="状态行只报四家条数/失败，不报合并去重")


def _check_import(c: Ctx) -> None:
    sheet = f"{FEATURES}/Download/ImportSheet.swift"
    raw = c.need(sheet, "pickFiles", "import.section.files", "import.pickFiles")
    if raw:
        c.forbid(sheet, (r"\.fileImporter\b", r"UIDocumentPickerViewController",
                         r"appFolderFiles", r"appFolderAudioFiles", r"importFromAppFolder",
                         r"loadAppFolder", r"claimAppFolderFiles", r"pickFolder",
                         r"import\.folder\.", r"import\.section\.folder",
                         r"import\.selectedFolder"),
                 message="系统选择器页（ImportSheet）只保留多选文件入口；不得把 App 内歌曲列表/文件夹入口塞回这里（App 内文件走独立的 AppFolderImportSheet，T48 2026-12-28）")
        if len(re.findall(r"import\.pickFiles", _noc(raw))) != 1:
            c.bad(sheet, "ImportSheet 必须只有一个 `import.pickFiles` 入口（单一入口）", "import.pickFiles", raw)
    picker = f"{PLATFORM}/DocumentPickerLive.swift"
    p_raw = c.need(picker, "UIDocumentPickerViewController", "[.audio, .item]",
                   "asCopy: true", "allowsMultipleSelection = true")
    if p_raw:
        c.forbid(picker, (r"allowsMultipleSelection\s*=\s*false", r"asCopy:\s*false",
                          r"\[\.folder\]", r"pickAudioFolder", r"forOpeningContentTypes:\s*\[\.folder\]"),
                 message="系统选择器必须多选音频文件 + asCopy:true + [.audio, .item]（旧版实证可回调）")
    models = f"{DOMAIN}/LocalLibrary/LocalImportModels.swift"
    m_raw = c.need(models, "pickAudioFiles")
    if m_raw:
        c.forbid(models, (r"pickAudioFolder",),
                 message="FilePicking 端口必须是 `pickAudioFiles()`；不得回文件夹选择")
    serving = f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift"
    s_raw = c.need(serving, "pickFiles", "importFiles", "appFolderCandidates")
    if s_raw:
        c.forbid(serving, (r"appFolderAudioFiles", r"claimAppFolderFiles", r"pickFolder"),
                 message="LocalLibraryServing 只能暴露 appFolderCandidates（只列候选）+ 系统选择器 pickFiles；不得暴露引擎级认领/扫描/文件夹选择")
    folder_sheet = f"{FEATURES}/Download/AppFolderImportSheet.swift"
    fs_raw = c.need(folder_sheet, "folderImport.importAll", "folderImport.importSelected",
                    "folderImport.selectAll", "folderImport.row", "folderImport.count",
                    "refreshFolderCandidates()", "ByteText.text(", "onImport(urls)",
                    "Palette.accent", ".jzPress")
    if fs_raw:
        c.forbid(folder_sheet, (r"\.fileImporter\b", r"UIDocumentPickerViewController",
                                r"\bpickFiles\b", r"pickAndBeginImport", r"pickFolder",
                                r"claimAppFolderFiles", r"appFolderAudioFiles",
                                r"\bFileManager\b", r"UserDefaults", r"URLSession",
                                r"import\.pickFiles", r"autoPick"),
                 message="App 内文件夹导入页只列 Domain 候选（不摸文件系统/不弹系统选择器/不调认领引擎）；选好后由下载页 beginImport 走同一条引擎")
        if "onImport(urls)" not in _noc(fs_raw):
            c.bad(folder_sheet, "选好后必须通过 onImport(urls) 交给下载页 beginImport（不在这里直接导入）", "onImport(urls)", fs_raw)
    menu = f"{FEATURES}/Download/DownloadMoreMenu.swift"
    c.need(menu, "LocalImportCopy.appFolderMenuTitle", "downloads.importAppFolder")
    screen = f"{FEATURES}/Download/DownloadsScreen.swift"
    c.need(screen, "AppFolderImportSheet(", "showsFolderImport", "beginImport(pendingFolderURLs)")
    c.forbid(f"{FEATURES}/Download/AppFolderImportSheet.swift", (r"ImportSheet\(",),
             message="App 内文件夹导入页不自己呈现进度页（由下载页在退场后打开 ImportSheet）")
    c.forbid(menu, (r"ImportSheet\(", r"pickFiles"),
             message="三点菜单只做入口跳转，不自己呈现导入页/系统选择器")
    live = f"{PLATFORM}/LocalLibraryLive.swift"
    c.need(live, "startAccessingSecurityScopedResource", "stopAccessingSecurityScopedResource",
           "stagingDirectory", "acquire(", "copyItem(at:", "extraDirectory",
           "temporaryURL", "isPickerStagingCopy(", "removeItem(")
    c.forbid(live, (r"\bmoveItem\(at:", r"scoped\.append"),
             message="来源只许复制且安全作用域必须逐首成对关；绝不 move 来源/攒 scope token")
    files_src = f"{PLATFORM}/LocalImportSourceLive+Files.swift"
    f_raw = c.need(files_src, "externalStaged", ".picker", "expand(")
    if f_raw:
        c.forbid(files_src, (r"\.inPlace", r"\.appFolder", r"containingLibraryRoot",
                             r"enumerator\("),
                 message="picker 源文件展开只许外部暂存单文件；不得回文件夹递归/库内就地")
    engine_files = c.files((f"{DOMAIN}/LocalLibrary",))
    engine_code = "\n".join(_code(c.raw(rel) or "") for rel in engine_files if "ImportEngine" in rel)
    if "source.acquire(" not in engine_code:
        c.bad(f"{DOMAIN}/LocalLibrary/ImportEngine.swift", "必须经 `source.acquire(` 先抢进 staging（先抢后解析）")
    if "extraDirectory:" not in engine_code:
        c.bad(f"{DOMAIN}/LocalLibrary/ImportEngine.swift", "acquire 必须收自定义保存位置（extraDirectory）")
    if "commitNew(" not in engine_code:
        c.bad(f"{DOMAIN}/LocalLibrary/ImportEngine.swift", "落目的文件必须走 `commitNew(`（同名换唯一名，不覆盖）")
    if "inPlace: []" not in engine_code:
        c.bad(f"{DOMAIN}/LocalLibrary/ImportEngine+FileProcessing.swift",
              "选择器导入必须 `inPlace: []`（picker URL 一律先抢进 staging，不就地认领）")
    policies = f"{CORE}/Policies/LocalLibraryPolicies.swift"
    po_raw = c.need(policies, "undecodableExtensions", "grabBudget",
                    "consecutiveMissingAbort", "shouldStopGrabbing", "isPickerStagingCopy")
    if po_raw:
        c.forbid(policies, (r'"ape"\s*:', r'"ogg"\s*:'), raw_strings=True,
                 message="supportedExtensions 不得把 ape/ogg 映射成可播容器（iOS 无解码器，按旧版拒绝）")
    row = f"{FEATURES}/Download/DownloadRow.swift"
    drow = c.need(row, "SongRow(", "footer:", ".swipeActions(edge: .trailing")
    if drow:
        c.forbid(row, (r"\.swipeActions\(edge:\s*\.leading",),
                 message="下载行只允许左滑（trailing），删除在右侧；不得出现 leading 右滑按钮")
    c.need(screen, "downloads.empty.import", "ImportSheet(")


def _check_cover(c: Ctx) -> None:
    domain_cover = c.files((f"{DOMAIN}/Cover",))
    if not domain_cover:
        c.bad(f"{DOMAIN}/Cover", "缺少封面规则/解析实现（CoverResolver/CoverRules）")
    joined = ""
    for rel in domain_cover:
        raw = c.raw(rel) or ""
        joined += _code(raw) + "\n"
        c.forbid(rel, (r"CoverImageCache", r"CoverResolver\.shared", r"URLSession"),
                 message="封面解析不得自建缓存/网络/单例（统一 CoverResolverLive + HTTPTransport）")
    if "IdentityEngine" not in joined or "CoverPolicy.maxExternalLookups" not in joined:
        c.bad(f"{DOMAIN}/Cover", "封面解析必须复用 IdentityEngine 身份闸与 CoverPolicy 预算（每首≤2 次外部查询）")
    artwork = f"{FEATURES}/Cover/TrackArtwork.swift"
    c.need(artwork, "CoverResolving", "CoverPolicy")
    for rel in (f"{FEATURES}/Library/SongRow.swift",
                f"{FEATURES}/Discover/Home/DiscoverCards.swift",
                f"{FEATURES}/Player/MiniPlayerBar.swift",
                f"{FEATURES}/Player/CoverPane.swift"):
        c.need(rel, "TrackArtwork(")
    net_cover = c.files((f"{NETWORK}/Cover",))
    for rel in net_cover:
        c.forbid(rel, (r"URLSession", r"CoverImageCache", r"CoverResolver\.shared"),
                 message="Cover live 必须走同一 HTTPTransport，不得另起 URLSession/CoverImageCache")
    loader = f"{PLATFORM}/RemoteImageLoaderLive.swift"
    c.need(loader, "ImageIO", "downsample(")
    image_policies = f"{CORE}/Policies/ImagePolicies.swift"
    c.need(image_policies, "localFilePath(", "source(for")
    for rel in c.files((f"{FEATURES}/Cover",)):
        c.forbid(rel, (r"CoverImageCache", r"CoverResolver\.shared"), message="Cover 视图层不得自建解析单例")


def _check_playlist(c: Ctx) -> None:
    ui_globs = (f"{FEATURES}/Library/PlaylistImport", f"{FEATURES}/Library/MyPlaylists")
    ui_files = c.files(ui_globs) + [f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift"]
    ui_files = [rel for rel in ui_files if (c.root / rel).is_file()]
    if not c.files(ui_globs):
        c.bad(f"{FEATURES}/Library/PlaylistImport", "缺少歌单导入/我的歌单 UI 文件（防删功能式绕过）")
    if f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift" not in ui_files:
        c.bad(f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift", "缺少发现页「我的歌单」模块")
    for rel in ui_files:
        c.forbid(rel, (r"\bFileManager\b", r"\bFileStore\b", r"\bJSONEncoder\b", r"\bURLSession\b",
                       r"PlaylistImportEngine\s*\(", r"^\s*import\s+UIKit\b", r"^\s*import\s+JZNetwork\b",
                       r"^\s*import\s+JZPlatform\b", r"ImportedPlaylists\.json", r"my_playlists\.json"),
                 message="歌单 UI 只读 PlaylistImportModel/引擎投影，不得摸文件/网络/构造引擎")
    net_files = c.files((f"{NETWORK}/PlaylistImport",))
    if not net_files:
        c.bad(f"{NETWORK}/PlaylistImport", "缺少四平台歌单适配器（QQ/网易/酷我/酷狗）")
    for rel in net_files:
        c.forbid(rel, (r"\bFileManager\b", r"\bJSONEncoder\b", r"write\(to:", r"Data\(contentsOf:",
                       r"ImportedPlaylists\.json", r"my_playlists\.json"),
                 message="歌单网络适配器只解析 HTTP 响应，不得读写存储/落盘")
    domain_files = c.files((f"{DOMAIN}/PlaylistImport",))
    for rel in domain_files:
        c.forbid(rel, (r"my_playlists\.json",),
                 raw_strings=True, message="旧歌单字面量只许 LegacyLayout；旧文件只许一次性只读迁移")
        if not rel.endswith("/PlaylistImportEngine.swift"):
            c.forbid(rel, (r"ImportedPlaylists\.json",),
                     raw_strings=True, message="新存储路径只许 MigrationPaths/PlaylistImportEngine 唯一写入口")
    engine_file = f"{DOMAIN}/PlaylistImport/PlaylistImportEngine.swift"
    c.need(engine_file, "PlaylistImportServing", "MigrationPaths", "JSONFileStore")
    app_files = c.files((APP,))
    for rel in app_files:
        if rel != f"{APP}/AppContainer+PlaylistImport.swift":
            c.forbid(rel, (r"PlaylistImportEngine\s*\(",),
                     message="PlaylistImportEngine 只许在 AppContainer+PlaylistImport 构造一次")
    c.need(f"{APP}/AppContainer+PlaylistImport.swift", "PlaylistImportEngine(", "PlaylistImportAdapterRegistry(")
    c.need(f"{APP}/AppContainer+Discover.swift", ".myPlaylists")
    c.need(f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift", "DiscoverHomeMyPlaylistsSection")
    model = f"{FEATURES}/Library/PlaylistImport/PlaylistImportModel.swift"
    c.need(model, "PlaylistImportServing", "ClipboardReading", "PlaylistImportCopy")
    c.need(f"{CORE}/PlaylistImportCopy.swift", "PlaylistImportCopy")
    # 唯一旧文件字面量只许 LegacyLayout.swift（Core 层）
    legacy_layout = f"{CORE}/LegacyLayout.swift"
    c.need(legacy_layout, "my_playlists.json")


def _check_pm(c: Ctx) -> None:
    settings = f"{FEATURES}/Settings/SettingsSectionPlayback.swift"
    raw = c.need(settings, 'title: "主题"')
    if raw:
        # 只抓「行内标签」：分组标题仍可以是「外观」；SettingsSegmentedRow(title: "外观") 才是旧重复。
        c.forbid(settings, (r'SettingsSegmentedRow\(\s*title:\s*"外观"',), raw_strings=True,
                 message="外观分组行内标签必须叫「主题」，不得与分组标题重复")
    # 2026-12-26（M8-12）：下载页不再展示保存位置（只保留设置页与下载面板弹层），
    # DownloadBreadcrumb 单源仍由 DownloadPanel / SettingsSectionDownloadsData 共用。
    for rel in (f"{FEATURES}/Download/DownloadPanel.swift",
                f"{FEATURES}/Settings/SettingsSectionDownloadsData.swift"):
        c.need(rel, "DownloadBreadcrumb.text(for:")
    discover = f"{FEATURES}/Discover/Home/DiscoverScreen.swift"
    raw = c.need(discover, "DiscoverCopy.searchCapsuleHint")
    if raw:
        code = _code(raw)
        index = code.find("DiscoverCopy.searchCapsuleHint")
        snippet = code[index:index + 260] if index >= 0 else ""
        if "Palette.accent" not in snippet:
            c.bad(discover, "「四家一起找」提示必须用主色强调（Palette.accent）", "DiscoverCopy.searchCapsuleHint", raw)


def _check_player(c: Ctx) -> None:
    """R9：播放页背景必须整屏；下载页默认路径不得被 393pt 屏截断（真机回访新增，2026-12-21）。"""
    player = f"{FEATURES}/Player/PlayerScreen.swift"
    raw = c.need(player, "PlayerBackdrop(coverURL:", "GeometryReader")
    if raw:
        code = _code(raw)
        # 背景必须整屏铺：在 page 之外（根层 background/ZStack）+ .ignoresSafeArea。
        # - 挂进 page 内/只铺安全区 → 状态栏/底部露黑底（r103）；
        # - 放根层 ZStack 兄弟 → 撑大 GeometryReader 宽度，顶栏/快捷行两侧按钮被挤出屏幕（r105 真机）。
        if not re.search(r"PlayerBackdrop\(coverURL:[^)]*\)\s*\.ignoresSafeArea\(\)", code):
            c.bad(player, "播放页背景必须整屏 `PlayerBackdrop(...).ignoresSafeArea()`（否则状态栏/底部露黑底）",
                  "PlayerBackdrop(coverURL:", raw)
        page_index = code.find("private func page(")
        backdrop_indexes = [m.start() for m in re.finditer(r"PlayerBackdrop\(", code)]
        if page_index >= 0 and any(i > page_index for i in backdrop_indexes):
            c.bad(player, "PlayerBackdrop 不得挂在 page 内（只铺安全区且/或撑大页面宽度；须挂根层 background 之外）",
                  "private func page(", raw)
        # 根层 background 用 `.background(` 形式挂 backdrop（不产生额外布局宽度）；禁止再放根层 ZStack 兄弟。
        if re.search(r"ZStack\s*\{\s*PlayerBackdrop\(", code):
            c.bad(player, "PlayerBackdrop 不得作为根层 ZStack 兄弟（会撑大 GeometryReader 宽度，顶栏/快捷行两侧按钮出屏）",
                  "ZStack", raw)
    # 2026-12-26（M8-12）：下载页头不再显示保存路径行（DownloadHeader 的路径最小缩放/优先级断言随之移除；
    # 设置页保存位置仍用 DownloadBreadcrumb.text + lineLimit/最小缩放）。
    # 下载行状态条必须在同一行壳里（亮带罩住主行+状态条）；挂在行壳外=只闪主行（裁判 M4）。
    drow = f"{FEATURES}/Download/DownloadRow.swift"
    c.need(drow, "SongRow(", "footer:", "footerTriggersAction:")


def _check_legacy(c: Ctx) -> None:
    for rel in c.files(("ios-v3/Packages", APP)):
        raw = c.raw(rel)
        if not raw:
            continue
        code = _code(raw)
        for token in LEGACY_TOKENS:
            if token in code:
                c.bad(rel, f"旧架构禁词 `{token}`（不得带回第二套歌单/封面）", token, raw)


def _check_press_feedback(c: Ctx) -> None:
    """R10：点击反馈统一（禁止盖掉根层反馈的 .plain 与系统 bordered/automatic 样式）。"""
    for rel in c.files((FEATURES, JZUI)):
        raw = c.raw(rel)
        if not raw:
            continue
        code = _code(raw)
        raw_lines = raw.splitlines()
        for match in PRESS_FEEDBACK_FORBIDDEN.finditer(code):
            style = match.group(1)
            if style == "plain" and rel in PRESS_FEEDBACK_WHITELIST:
                continue
            line_no = line_of(code, match.start())
            raw_line = raw_lines[line_no - 1] if 0 < line_no <= len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            c.v.append(Violation(
                path=rel, line=line_no, rule=GATE_ID,
                message=("R10 点击反馈统一：" + PRESS_FEEDBACK_MESSAGE[style]
                         + "；行用 JZRowShell/JZRowButton，按钮/卡片用 .jzPress/.jzPressSubtle/"
                           ".jzPrimaryButton/.jzDangerButton"),
            ))


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult(detail="未发现 ios-v3（跳过）")
    c = Ctx(root)
    for rel in ANCHORS:
        if not (root / rel).is_file():
            c.bad(rel, "缺少约定锚点文件（M8-6 对齐契约；防删功能式绕过）")
    if c.v:
        return ScanResult(violations=c.v, detail=f"锚点缺失 {len(c.v)} 处")
    _check_rows(c)
    _check_home(c)
    _check_search(c)
    _check_import(c)
    _check_cover(c)
    _check_playlist(c)
    _check_pm(c)
    _check_player(c)
    _check_press_feedback(c)
    _check_legacy(c)
    scanned = len(c.files(("ios-v3/Packages", APP)))
    return ScanResult(violations=c.v, detail=f"扫描 {scanned} 个 Swift 文件")


def main(argv: list[str] | None = None) -> int:
    return main_gate(GATE_ID, TITLE, scan, argv)


if __name__ == "__main__":
    sys.exit(main())
