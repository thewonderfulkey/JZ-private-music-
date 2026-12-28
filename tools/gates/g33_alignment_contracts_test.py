#!/usr/bin/env python3
"""G33 的考试：M8-6 对齐契约逐条红/绿。

覆盖：行/心形/短名、首页模块/计数（含榜单行 JZRowShell 整行亮带）、搜索联想/历史/收键盘/状态行、
导入（系统选择器：[.audio, .item] + asCopy:true + 多选 + 回调先抢 staging；App 内文件夹导入：独立入口只列 Domain 候选，
经下载页 beginImport 走同一条引擎，禁文件系统/选择器/认领引擎）/格式表、封面唯一源、歌单唯一引擎/存储/UI 边界、
S2 主题/面包屑/强调色、点击反馈统一（R10：禁 .plain/.bordered/.automatic）、旧架构禁词、缺锚点、无 ios-v3 跳过。

用法：python tools/gates/g33_alignment_contracts_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g33_alignment_contracts.py")
CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
JZUI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"
APP = "ios-v3/App"

ROW = f"{FEATURES}/Library/SongRow.swift"
FAV = f"{FEATURES}/Library/FavoriteButton.swift"
VIS = f"{CORE}/Policies/VisualPolicies.swift"
ROWB = f"{JZUI}/RowButton.swift"
COVERPANE = f"{FEATURES}/Player/CoverPane.swift"
CARDS = f"{FEATURES}/Discover/Home/DiscoverCards.swift"
SECTIONS = f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift"
BILI_SECTION = f"{FEATURES}/Discover/Home/DiscoverBilibiliSection.swift"
SCAFFOLD = f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift"
CHIPS = f"{FEATURES}/Search/SearchHistoryChips.swift"
HEADER = f"{FEATURES}/Search/SearchHeader.swift"
SMODEL = f"{FEATURES}/Search/SearchModel.swift"
STATUS = f"{FEATURES}/Search/SearchStatusLine.swift"
SENGINE = f"{DOMAIN}/Search/SearchEngine.swift"
SHEET = f"{FEATURES}/Download/ImportSheet.swift"
FOLDER_SHEET = f"{FEATURES}/Download/AppFolderImportSheet.swift"
MENU = f"{FEATURES}/Download/DownloadMoreMenu.swift"
PICKER = f"{PLATFORM}/DocumentPickerLive.swift"
LIVELIB = f"{PLATFORM}/LocalLibraryLive.swift"
POLICIES = f"{CORE}/Policies/LocalLibraryPolicies.swift"
DROW = f"{FEATURES}/Download/DownloadRow.swift"
DSCREEN = f"{FEATURES}/Download/DownloadsScreen.swift"
COVER = f"{DOMAIN}/Cover/CoverResolver.swift"
ARTWORK = f"{FEATURES}/Cover/TrackArtwork.swift"
COVERLIVE = f"{NETWORK}/Cover/CoverResolverLive.swift"
IMGLOADER = f"{PLATFORM}/RemoteImageLoaderLive.swift"
PIMODEL = f"{FEATURES}/Library/PlaylistImport/PlaylistImportModel.swift"
ADAPTER = f"{NETWORK}/PlaylistImport/QQPlaylistAdapter.swift"
APPDISCOVER = f"{APP}/AppContainer+Discover.swift"
MYP = f"{FEATURES}/Library/MyPlaylists/MyPlaylistsScreen.swift"
SETTINGS = f"{FEATURES}/Settings/SettingsSectionPlayback.swift"
DHEADER = f"{FEATURES}/Download/DownloadHeader.swift"
DPANEL = f"{FEATURES}/Download/DownloadPanel.swift"
DSETTINGS = f"{FEATURES}/Settings/SettingsSectionDownloadsData.swift"
DSCREEN_MAIN = f"{FEATURES}/Discover/Home/DiscoverScreen.swift"
PLAYERSCREEN = f"{FEATURES}/Player/PlayerScreen.swift"
DISCOVER_MINE = f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift"

BASE: dict[str, str] = {
    f"{CORE}/PlatformText.swift": "enum PlatformText { static func shortName(for track: String) -> String { track } }\n",
    f"{CORE}/Policies/VisualPolicies.swift": """enum RowLayoutPolicy {
    static let heartGlyphList: Double = 16
    static let heartGlyphMini: Double = 16
    static let heartGlyphPlayer: Double = 20
    static let heartHitSide: Double = 44
    static let contentHorizontalInset: Double = 20
    static let moduleArtworkSide: Double = 46
    static let moduleArtworkRadius: Double = 8
    static let moduleRowHeight: Double = 60
    static let moduleRankWidth: Double = 26
}
struct PlayerVisualTuning { var favoriteSize: Double = 20 }
""",
    f"{CORE}/Policies/LocalLibraryPolicies.swift": """enum LocalLibraryPolicies {
    enum Import {
        static let supportedExtensions: [String: String] = ["mp3": "mp3", "flac": "flac"]
        static let undecodableExtensions: Set<String> = ["ape", "ogg"]
        static let grabBudget: TimeInterval = 40
        static let consecutiveMissingAbort = 5
        static func shouldStopGrabbing(elapsed: TimeInterval, consecutiveMissing: Int) -> Bool { false }
        static func isPickerStagingCopy(_ url: URL, documentsURL: URL, temporaryURL: URL) -> Bool { false }
    }
}
""",
    f"{CORE}/Policies/CoverPolicies.swift": "struct CoverPolicy { static let maxExternalLookups = 2 }\n",
    f"{CORE}/Policies/ImportPolicies.swift": "enum ImportFailureCode { case busy }\n",
    f"{CORE}/ImportRules.swift": "enum ImportRules {}\n",
    f"{CORE}/PlaylistImportCopy.swift": "enum PlaylistImportCopy { static let title = \"我的歌单\" }\n",
    f"{CORE}/LocalImportCopy.swift": "enum DownloadBreadcrumb { static func text(for location: String?) -> String { \"\" } }\n",
    f"{CORE}/LegacyLayout.swift": "enum LegacyLayout { static let importedPlaylists = \"Documents/my_playlists.json\" }\n",
    f"{CORE}/Policies/ImagePolicies.swift": """enum ImagePolicy {
    static func localFilePath(_ raw: String?) -> String? { raw }
    static func source(for raw: String?) -> String? { raw }
}
""",
    f"{DOMAIN}/LocalLibrary/ImportEngine.swift": """actor ImportEngine {
    func run() async {
        _ = source.acquire(batch, extraDirectory: extra)
        _ = commitNew(tempURL: a, path: b)
    }
}
""",
    f"{DOMAIN}/LocalLibrary/LocalImportModels.swift": """protocol FilePicking {
    func pickAudioFiles() async -> FilePickOutcome
}
""",
    f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift": """protocol LocalLibraryServing {
    func pickFiles() async -> FilePickOutcome
    func importFiles(_ urls: [URL]) async -> ImportReport
    func appFolderCandidates() async -> [LocalImportCandidate]
}
""",
    f"{DOMAIN}/LocalLibrary/ImportEngine+FileProcessing.swift": """extension ImportEngine {
    func performPickedImport(_ urls: [URL]) async -> ImportReport {
        let report = await runBatch(inPlace: [], externalURLs: urls, existing: [], base: base)
        _ = source.acquire(batch, extraDirectory: extra)
        _ = commitNew(tempURL: a, path: b)
    }
}
""",
    f"{DOMAIN}/Cover/CoverResolver.swift": """actor CoverResolver {
    let k = IdentityEngine.identityKey(x)
    let cap = CoverPolicy.maxExternalLookups
}
""",
    f"{DOMAIN}/PlaylistImport/PlaylistImportEngine.swift": """actor PlaylistImportEngine: PlaylistImportServing {
    let path = MigrationPaths.newFile(for: .importedPlaylists) ?? "Data/ImportedPlaylists.json"
    let store = JSONFileStore(files: files)
}
""",
    f"{DOMAIN}/Search/SearchEngine.swift": """actor SearchEngine {
    let ok = SearchSuggestionPolicy.shouldSuggest(p)
    let s = Suggestion(text: "x", artistLine: "")
}
""",
    f"{PLATFORM}/DocumentPickerLive.swift": """final class DocumentPickerLive {
    let vc = UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item], asCopy: true)
    let multi = allowsMultipleSelection = true
}
""",
    f"{PLATFORM}/LocalLibraryLive.swift": """final class LocalLibraryLive {
    let staging = stagingDirectory
    let temporaryURL = URL(fileURLWithPath: NSTemporaryDirectory())
    func acquire(_ urls: [URL], extraDirectory: URL?) async {
        _ = url.startAccessingSecurityScopedResource()
        url.stopAccessingSecurityScopedResource()
        let copied = fm.copyItem(at: url, to: target)
        let cleanup = isPickerStagingCopy(url)
        _ = fm.removeItem(at: item.url)
    }
}
""",
    f"{PLATFORM}/LocalImportSourceLive+Files.swift": """extension LocalImportSourceLive {
    func expand() {
        let a = .externalStaged
        let b = .picker
    }
}
""",
    f"{PLATFORM}/RemoteImageLoaderLive.swift": """import ImageIO
actor RemoteImageLoaderLive { func downsample() {} }
""",
    f"{NETWORK}/Cover/CoverResolverLive.swift": "actor CoverResolverLive { let t = transport }\n",
    f"{NETWORK}/Cover/NetworkCoverFetcher.swift": "struct NetworkCoverFetcher { let t = transport }\n",
    f"{NETWORK}/PlaylistImport/QQPlaylistAdapter.swift": "struct QQPlaylistAdapter { let t = transport }\n",
    f"{JZUI}/RowButton.swift": "struct JZRowShell { init(identifier: String) {} }\n",
    f"{FEATURES}/Cover/TrackArtwork.swift": "struct TrackArtwork { let r: any CoverResolving; let p = CoverPolicy.allowsFallback }\n",
    f"{FEATURES}/Library/SongRow.swift": """struct SongRow {
    let a = PlatformText.shortName(for: track)
    let b = TrackArtwork(track: track)
    let c = JZRowShell(identifier: "x")
}
""",
    f"{FEATURES}/Library/FavoriteButton.swift": "struct FavoriteButton { let a = RowLayoutPolicy.heartGlyphList }\n",
    f"{FEATURES}/Player/QuickActionsRow.swift": "struct QuickActionsRow { let a = favoriteSize }\n",
    f"{FEATURES}/Player/CoverPane.swift": """struct CoverPane {
    let s = PlatformText.shortName(for: track)
    let a = TrackArtwork(track: track)
}
""",
    f"{FEATURES}/Player/MiniPlayerBar.swift": "struct MiniPlayerBar { let a = TrackArtwork(track: track) }\n",
    f"{FEATURES}/Player/PlayerScreen.swift": """struct PlayerScreen {
    var root: some View {
        GeometryReader { _ in EmptyView() }
            .background(PlayerBackdrop(coverURL: c, tuning: p).ignoresSafeArea())
    }
    private func page() {}
}
""",
    f"{FEATURES}/Discover/Home/DiscoverCards.swift": """struct DiscoverHomeAvatarHeader {}
struct DiscoverHomeChartRow {
    let a = TrackArtwork(track: track)
    let s = RowLayoutPolicy.moduleArtworkSide
}
""",
    f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift": """struct DiscoverHomeModuleView {
    let h = DiscoverHomeAvatarHeader
    let m = DiscoverHomeMyPlaylistsSection
    func f() { switch content { case .myPlaylists: break } }
}
struct DiscoverHomeChartSection<Destination: View>: View {
    func row() { JZRowShell(identifier: "chart") }
}
""",
    f"{FEATURES}/Discover/Home/DiscoverBilibiliSection.swift": """struct DiscoverHomeBilibiliSection {
    let r = JZRowShell(identifier: "x")
}
""",
    f"{FEATURES}/Discover/Home/DiscoverMyPlaylistsSection.swift": "struct DiscoverHomeMyPlaylistsSection { let m: PlaylistImportModel }\n",
    f"{FEATURES}/Discover/Home/DiscoverScreen.swift": "struct DiscoverScreen { let t = Text(DiscoverCopy.searchCapsuleHint).foregroundStyle(Palette.accent) }\n",
    f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift": "struct DiscoverListScaffold { let a = usesVisibleOrdinalRanks; let b = countText; let c = showsPlatformChip }\n",
    f"{FEATURES}/Search/SearchModel.swift": "final class SearchModel { let a = showsSuggestions; let b = trimmedInput }\n",
    f"{FEATURES}/Search/SearchHeader.swift": "struct SearchHeader { func submit() { focused.wrappedValue = false } }\n",
    f"{FEATURES}/Search/SearchHistoryChips.swift": "struct SearchHistoryChips { let f = FlowLayout() }\n",
    f"{FEATURES}/Search/SearchStatusLine.swift": "struct SearchStatusLine { let p = PlatformText.shortName }\n",
    f"{FEATURES}/Download/ImportSheet.swift": """struct ImportSheet {
    let a = pickFiles
    let b = "import.section.files"
    let c = "import.pickFiles"
}
""",
    f"{FEATURES}/Download/DownloadRow.swift": """struct DownloadRow {
    let a = SongRow(track: t, footer: f, footerTriggersAction: true)
    let s = content.swipeActions(edge: .trailing)
}
""",
    f"{FEATURES}/Download/DownloadsScreen.swift": "struct DownloadsScreen { let id = \"downloads.empty.import\"; let s = ImportSheet(model: m); let f = AppFolderImportSheet(model: m) { }; let a = showsFolderImport; let b = beginImport(pendingFolderURLs) }\n",
    f"{FEATURES}/Download/AppFolderImportSheet.swift": """struct AppFolderImportSheet {
    let a = folderImport.importAll
    let b = folderImport.importSelected
    let c = folderImport.selectAll
    let d = folderImport.row
    let e = folderImport.count
    let f = refreshFolderCandidates()
    let g = ByteText.text(size)
    let h = onImport(urls)
    let i = Palette.accent
    let j = .jzPress
}
""",
    f"{FEATURES}/Download/DownloadMoreMenu.swift": """struct DownloadMoreMenu {
    let a = LocalImportCopy.appFolderMenuTitle
    let b = "downloads.importAppFolder"
}
""",
    f"{FEATURES}/Download/DownloadHeader.swift": """struct DownloadHeader {
    let s = DownloadSearchRow(model: m, focus: f)
}
struct DownloadSearchRow { let id = "downloads.search" }
""",
    f"{FEATURES}/Download/DownloadPanel.swift": "struct DownloadPanel { let t = DownloadBreadcrumb.text(for: loc) }\n",
    f"{FEATURES}/Settings/SettingsSectionPlayback.swift": """struct PlaybackSettings {
    let g = SettingsGroup(title: "外观", identifier: "x")
    let r = SettingsSegmentedRow(title: "主题", pickerIdentifier: "x")
}
""",
    f"{FEATURES}/Settings/SettingsSectionDownloadsData.swift": "struct DownloadsDataSettings { let t = DownloadBreadcrumb.text(for: loc) }\n",
    f"{FEATURES}/Library/PlaylistImport/PlaylistImportModel.swift": """final class PlaylistImportModel {
    let s: any PlaylistImportServing
    let c: any ClipboardReading
    let t = PlaylistImportCopy.title
}
""",
    f"{FEATURES}/Library/PlaylistImport/PlaylistImportCard.swift": "struct PlaylistImportCard { let m: PlaylistImportModel }\n",
    f"{FEATURES}/Library/MyPlaylists/MyPlaylistsScreen.swift": "struct MyPlaylistsScreen { let m: PlaylistImportModel }\n",
    f"{APP}/AppContainer+PlaylistImport.swift": """extension AppContainer {
    static func make() {
        _ = PlaylistImportEngine(files: files, transport: transport, adapters: [])
        _ = PlaylistImportAdapterRegistry(transport: transport)
    }
}
""",
    f"{APP}/AppContainer+Discover.swift": "extension AppContainer { let ids = [.myPlaylists] }\n",
}


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _fixture(root: Path) -> None:
    for rel, text in BASE.items():
        _write(root, rel, text)


def _replace(root: Path, rel: str, old: str, new: str) -> None:
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"夹具错误：{rel} 找不到 {old!r}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _append(root: Path, rel: str, extra: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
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
    _case("齐全（M8-6 契约全部满足）", lambda r: None, expect_red=False)

    # R1 行/心形/短名/视觉参数
    _case("R1 SongRow 回退长平台名", lambda r: _append(r, ROW, "\nlet x = ShareText.displayName(.qq)\n"))
    _case("R1 SongRow 回退裸 RemoteImage", lambda r: _append(r, ROW, "\nlet x = RemoteImage(urlString: u)\n"))
    _case("R1 FavoriteButton 回退 22pt Typography.title", lambda r: _append(r, FAV, "\nlet x = Typography.title\n"))
    _case("R1 播放页心形 20→22", lambda r: _replace(r, VIS, "favoriteSize: Double = 20", "favoriteSize: Double = 22"))
    _case("R1 CoverPane 回退长平台名", lambda r: _append(r, COVERPANE, "\nlet x = ShareText.displayName(.qq)\n"))
    _case("R1 RowButton 删 JZRowShell", lambda r: _replace(r, ROWB, "struct JZRowShell", "struct RowShell"))

    # R2 首页模块/计数
    _case("R2 榜单模块行回退条件封面", lambda r: _append(r, CARDS, "\nif let cover = track.coverURL { }\n"))
    _case("R2 首页丢 .myPlaylists case", lambda r: _replace(r, SECTIONS, "case .myPlaylists:", "case .other:"))
    _case("R2 首页榜行丢 JZRowShell", lambda r: _replace(r, SECTIONS,
        "JZRowShell(identifier: \"chart\")", "Button({})"))
    _case("R2 首页榜行回退 jzPress", lambda r: _replace(r, SECTIONS,
        "JZRowShell(identifier: \"chart\")", "JZRowShell(identifier: \"chart\").buttonStyle(.jzPress)"))
    _case("R2 首页卡片允许 jzPress（全局点击效果）", lambda r: _append(
        r, SECTIONS, "\nlet card = x.buttonStyle(.jzPress)\n"), expect_red=False)
    _case("R2 首页榜单组件缺失", lambda r: _replace(
        r, SECTIONS, "struct DiscoverHomeChartSection<Destination: View>: View {", "struct OtherSection: View {"))
    _case("R2 B站首页榜行丢 JZRowShell", lambda r: _replace(
        r, BILI_SECTION, "JZRowShell(identifier: \"x\")", "Button({})"))
    _case("R2 B站首页榜行回退 jzPress", lambda r: _append(r, BILI_SECTION, "\nlet s = x.buttonStyle(.jzPress)\n"))
    _case("R2 Scaffold 丢 usesVisibleOrdinalRanks", lambda r: _replace(r, SCAFFOLD, "usesVisibleOrdinalRanks", "ranksFixed"))

    # R3 搜索
    _case("R3 历史回退 LazyVGrid", lambda r: _append(r, CHIPS, "\nlet g = LazyVGrid()\n"))
    _case("R3 提交不收键盘", lambda r: _replace(r, HEADER, "focused.wrappedValue = false", "focused.wrappedValue = true"))
    _case("R3 SearchModel 状态行回合并", lambda r: _append(r, SMODEL, '\nlet s = "合并 2 条 · 去重 1 条"\n'))
    _case("R3 SearchStatusLine 回合并/去重", lambda r: _append(r, STATUS, '\nlet s = "去重 2 条"\n'))
    _case("R3 联想丢 artistLine", lambda r: _replace(r, SENGINE, 'artistLine: ""', 'platform: .qq'))

    # R4 导入（C 方案：多选文件 + asCopy:true 单一入口）
    _case("R4 ImportSheet 回退 .fileImporter", lambda r: _append(r, SHEET, "\nlet f = .fileImporter()\n"))
    _case("R4 ImportSheet 回退 App 内歌曲列表", lambda r: _append(r, SHEET, "\nlet bad = appFolderFiles\n"))
    _case("R4 ImportSheet 回退旧认领入口", lambda r: _append(r, SHEET, "\nlet bad = claimAppFolderFiles\n"))
    _case("R4 ImportSheet 回退文件夹入口", lambda r: _append(r, SHEET, "\nlet bad = pickFolder()\n"))
    _case("R4 ImportSheet 多出第二个文件入口", lambda r: _append(r, SHEET, '\nlet extra = "import.pickFiles"\n'))
    _case("R4 picker 改成单选", lambda r: _replace(
        r, PICKER, "allowsMultipleSelection = true", "allowsMultipleSelection = false"))
    _case("R4 picker 回退 asCopy:false", lambda r: _replace(r, PICKER, "asCopy: true", "asCopy: false"))
    _case("R4 picker 回退文件夹类型", lambda r: _replace(r, PICKER, "[.audio, .item]", "[.folder]"))
    _case("R4 picker 丢 .item", lambda r: _replace(r, PICKER, "[.audio, .item]", "[.audio]"))
    _case("R4 LocalLibraryLive 丢安全作用域", lambda r: _replace(
        r, LIVELIB, "startAccessingSecurityScopedResource()", "read()"))
    _case("R4 LocalLibraryLive 丢 stop 作用域", lambda r: _replace(
        r, LIVELIB, "url.stopAccessingSecurityScopedResource()", "read()"))
    _case("R4 LocalLibraryLive 攒 scope token", lambda r: _append(r, LIVELIB, "\nlet leak = scoped.append(url)\n"))
    _case("R4 LocalLibraryLive 改成 move 源文件", lambda r: _append(
        r, LIVELIB, "\nlet moved = fm.moveItem(at: url, to: target)\n"))
    _case("R4 LocalLibraryLive 不再 copy 源文件", lambda r: _replace(
        r, LIVELIB, "copyItem(at: url", "adoptItem(at: url"))
    _case("R4 LocalLibraryLive 丢临时副本清理", lambda r: _replace(
        r, LIVELIB, "isPickerStagingCopy(", "same("))
    _case("R4 源文件展开回退 inPlace", lambda r: _replace(
        r, f"{PLATFORM}/LocalImportSourceLive+Files.swift", "let a = .externalStaged", "let a = .inPlace"))
    _case("R4 源文件展开回退文件夹枚举", lambda r: _append(
        r, f"{PLATFORM}/LocalImportSourceLive+Files.swift", "\nlet e = fm.enumerator(at: url)\n"))
    _case("R4 服务协议暴露 App 认领", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift",
        "func importFiles", "func claimAppFolderFiles(_ c: [URL]) async -> ImportReport\n    func importFiles"))
    _case("R4 FilePicking 端口回退文件夹", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/LocalImportModels.swift", "pickAudioFiles", "pickAudioFolder"))
    _case("R4 选择器导入回退 inPlace 分类", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/ImportEngine+FileProcessing.swift", "inPlace: []", "inPlace: candidates"))
    _case("R4 抢取预算缺失", lambda r: _replace(
        r, POLICIES, "static let grabBudget:", "static let grabWindow:"))
    _case("R4 格式表回退 ape 可播", lambda r: _append(r, POLICIES, '\nlet bad = ["ape": "ape"]\n'))
    _case("R4 DownloadRow 丢 SongRow", lambda r: _replace(
        r, DROW, "SongRow(track: t, footer: f, footerTriggersAction: true)",
        "Row(track: t, footer: f, footerTriggersAction: true)"))
    _case("R4 DownloadRow 回退右滑删除", lambda r: _replace(
        r, DROW, "swipeActions(edge: .trailing)", "swipeActions(edge: .leading)"))
    _case("R4 下载空态丢导入 CTA", lambda r: _replace(r, DSCREEN, "downloads.empty.import", "downloads.empty"))
    # R4 T48（2026-12-28）：恢复 App 内文件夹导入（独立入口 + 同一条导入引擎）
    _case("R4 App 内导入页回退 .fileImporter", lambda r: _append(r, FOLDER_SHEET, "\nlet f = .fileImporter()\n"))
    _case("R4 App 内导入页自己弹系统选择器", lambda r: _append(r, FOLDER_SHEET, "\nlet p = UIDocumentPickerViewController()\n"))
    _case("R4 App 内导入页调 pickFiles", lambda r: _append(r, FOLDER_SHEET, "\nlet p = pickFiles()\n"))
    _case("R4 App 内导入页摸文件系统", lambda r: _append(r, FOLDER_SHEET, "\nlet fm = FileManager.default\n"))
    _case("R4 App 内导入页调认领引擎", lambda r: _append(r, FOLDER_SHEET, "\nlet c = claimAppFolderFiles(x)\n"))
    _case("R4 App 内导入页丢全部导入标识", lambda r: _replace(r, FOLDER_SHEET, "folderImport.importAll", "importAll"))
    _case("R4 App 内导入页丢全选标识", lambda r: _replace(r, FOLDER_SHEET, "folderImport.selectAll", "selectAll"))
    _case("R4 App 内导入页丢候选刷新", lambda r: _replace(r, FOLDER_SHEET, "refreshFolderCandidates()", "reload()"))
    _case("R4 App 内导入页自己呈现 ImportSheet", lambda r: _append(r, FOLDER_SHEET, "\nlet s = ImportSheet(model: m) { }\n"))
    _case("R4 下载页丢 App 内导入页", lambda r: _replace(r, DSCREEN, "AppFolderImportSheet(model: m) { }", ""))
    _case("R4 下载页丢 App 内导入 beginImport 串联", lambda r: _replace(r, DSCREEN, "beginImport(pendingFolderURLs)", "beginImport(urls)"))
    _case("R4 下载页丢 App 内导入状态", lambda r: _replace(r, DSCREEN, "showsFolderImport", "showsFolder"))
    _case("R4 三点菜单丢 App 内导入项", lambda r: _replace(r, MENU, "downloads.importAppFolder", "downloads.importFolder"))
    _case("R4 三点菜单自己弹选择器", lambda r: _append(r, MENU, "\nlet p = pickFiles()\n"))
    _case("R4 服务协议丢 App 内候选", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift",
        "func appFolderCandidates", "func appFolderNothing"))
    _case("R4 服务协议暴露引擎级扫描", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/LocalLibraryModels.swift",
        "func appFolderCandidates", "func appFolderAudioFiles\n    func appFolderCandidates"))

    # R5 封面
    _case("R5 封面解析丢 IdentityEngine", lambda r: _replace(r, COVER, "IdentityEngine.identityKey(x)", "sameTitle(x)"))
    _case("R5 TrackArtwork 丢 CoverPolicy", lambda r: _replace(r, ARTWORK, "CoverPolicy.allowsFallback", "true"))
    _case("R5 CoverResolverLive 另起 URLSession", lambda r: _append(r, COVERLIVE, "\nlet s = URLSession.shared\n"))
    _case("R5 图片加载器丢下采样", lambda r: _replace(r, IMGLOADER, "func downsample()", "func fullSize()"))

    # R6 歌单
    _case("R6 歌单 UI 摸 FileManager", lambda r: _append(r, PIMODEL, "\nlet fm = FileManager.default\n"))
    _case("R6 歌单网络适配器写 JSON", lambda r: _append(r, ADAPTER, "\nlet e = JSONEncoder()\n"))
    _case("R6 App 层第二处构造引擎", lambda r: _append(r, APPDISCOVER, "\nlet bad = PlaylistImportEngine(files: f)\n"))
    _case("R6 首页丢 myPlaylists 模块", lambda r: _replace(r, SECTIONS, "DiscoverHomeMyPlaylistsSection", "OtherSection"))
    _case("R6 领域层残留旧歌单字面量", lambda r: _write(
        r, f"{DOMAIN}/PlaylistImport/PlaylistImportModels.swift", 'let legacy = "my_playlists.json"\n'))
    _case("R6 我的歌单页摸 FileStore", lambda r: _append(r, MYP, "\nlet f: FileStore? = nil\n"))

    # R7 口径
    _case("R7 外观行回退「外观」", lambda r: _replace(r, SETTINGS, 'SettingsSegmentedRow(title: "主题"',
                                                       'SettingsSegmentedRow(title: "外观"'))
    _case("R7 下载面板绕过面包屑单源", lambda r: _replace(r, DPANEL, "DownloadBreadcrumb.text(for: loc)", '"JZ 音乐/Download/Music"'))
    _case("R7 搜索胶囊提示丢主色强调", lambda r: _replace(r, DSCREEN_MAIN, "Palette.accent", "Palette.secondaryText"))

    # R9 播放页整屏 / 布局 / 下载路径（真机回访新增）
    _case("R9 播放页背景挂进 page 内", lambda r: _replace(
        r, PLAYERSCREEN, "private func page() {}",
        "private func page() { _ = PlayerBackdrop(coverURL: c, tuning: p).ignoresSafeArea() }"))
    _case("R9 播放页背景放根层 ZStack 兄弟（撑宽页面）", lambda r: _replace(
        r, PLAYERSCREEN, "GeometryReader { _ in EmptyView() }",
        "ZStack { PlayerBackdrop(coverURL: c, tuning: p).ignoresSafeArea(); GeometryReader { _ in EmptyView() } }"))
    _case("R9 播放页背景丢整屏 ignoresSafeArea", lambda r: _replace(
        r, PLAYERSCREEN, "PlayerBackdrop(coverURL: c, tuning: p).ignoresSafeArea()",
        "PlayerBackdrop(coverURL: c, tuning: p)"))
    _case("R9 下载状态条挂回 SongRow 壳外（亮带不罩整行）", lambda r: _replace(
        r, DROW, "footer: f", ""))

    # R10 点击反馈统一（JZFeatures/JZUI 禁 .plain/.bordered/.automatic）
    _case("R10 按钮回退 .buttonStyle(.plain)", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackBad.swift",
        "let b = Button({}) {}.buttonStyle(.plain)\n"))
    _case("R10 按钮回退 .buttonStyle(.bordered)", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackBad.swift",
        "let b = Button({}) {}.buttonStyle(.bordered)\n"))
    _case("R10 按钮回退 .buttonStyle(.automatic)", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackBad.swift",
        "let b = Button({}) {}.buttonStyle(.automatic)\n"))
    _case("R10 白名单文件仍禁 .bordered", lambda r: _append(r, ROWB, "\nlet b = x.buttonStyle(.bordered)\n"))
    _case("R10 白名单 RowButton 放行 .plain", lambda r: _append(r, ROWB, "\nlet b = x.buttonStyle(.plain)\n"),
          expect_red=False)
    _case("R10 白名单 LyricLineRow 放行 .plain", lambda r: _write(
        r, f"{FEATURES}/Player/LyricLineRow.swift", "let b = x.buttonStyle(.plain)\n"),
        expect_red=False)
    _case("R10 白名单 PlayerTuningOverlay 放行 .plain", lambda r: _write(
        r, f"{FEATURES}/Player/PlayerTuningOverlay.swift", "let b = x.buttonStyle(.plain)\n"),
        expect_red=False)
    _case("R10 同行 gate-g33-ok 逃逸放行", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackEscaped.swift",
        "let b = x.buttonStyle(.plain) // gate-g33-ok 整屏遮罩层\n"),
        expect_red=False)
    _case("R10 上一行 gate-g33-ok 不放行", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackEscaped.swift",
        "// gate-g33-ok 上一行\nlet b = x.buttonStyle(.plain)\n"))
    _case("R10 其它闸标记不放行", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackEscaped.swift",
        "let b = x.buttonStyle(.plain) // gate-g22-ok 别的闸\n"))
    _case("R10 注释里的 .plain 不误报", lambda r: _write(
        r, f"{FEATURES}/Library/PressFeedbackComment.swift",
        "// 说明：不得再写 .buttonStyle(.plain)\nlet b = x.buttonStyle(.jzPress)\n"),
        expect_red=False)

    # R8 旧架构 / 缺锚点 / 无 ios-v3 跳过
    _case("R8 带回 MyPlaylistStore", lambda r: _write(
        r, f"{FEATURES}/Library/LegacyStore.swift", "final class MyPlaylistStore {}\n"))
    _case("缺锚点 SongRow", lambda r: (r / ROW).unlink())

    with tempfile.TemporaryDirectory() as tmp:
        code, out = _run(Path(tmp))
        if code != 0:
            raise SystemExit(f"✘ 无 ios-v3 应跳过（绿），实际红：\n{out}")

    print("✅ G33 考试通过：M8-6 契约逐条红/绿、缺锚点红、无 ios-v3 跳过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
