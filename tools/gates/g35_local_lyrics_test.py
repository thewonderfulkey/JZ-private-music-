#!/usr/bin/env python3
"""G35 的考试：M8-9 本地导入歌词源契约逐条红/绿。

用法：python tools/gates/g35_local_lyrics_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g35_local_lyrics.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
LOCAL_SOURCE = f"{DOMAIN}/Lyrics/LocalLyricsSource.swift"
LYRICS_CORE = f"{CORE}/Lyrics.swift"
ENGINE = f"{DOMAIN}/Lyrics/LyricsEngine.swift"
PANEL = f"{FEATURES}/Player/LyricsPane.swift"
APP_CONTAINER = "ios-v3/App/AppContainer.swift"
APP_LYRICS = "ios-v3/App/AppContainer+Lyrics.swift"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/LocalLyricsTests.swift"

BASE: dict[str, str] = {
    LOCAL_SOURCE: """import Foundation
public struct LocalLyricsAdapter: LyricsAdapting {
    private let provider: any LocalLyricsProviding
    public let role: LyricsSourceRole = .official
    public init(provider: any LocalLyricsProviding) { self.provider = provider }
    public func candidates(for song: DisplayedTrack, before deadline: Deadline) async -> LyricsFetchResult {
        guard let text = await provider.lyricsText(for: song.id),
              let document = LyricsParsing.lrc(text, source: .local) else { return .candidates([]) }
        return .candidates([LyricsCandidate(document: document, role: role, claimedIdentity: nil)])
    }
}
public struct SidecarLocalLyricsProvider: LocalLyricsProviding {
    public func lyricsText(for track: TrackID) async -> String? {
        guard let file = await downloads.downloadedFile(for: track) else { return nil }
        let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: file.fileName)
        do {
            let data = try await files.read(at: path)
            return String(data: data, encoding: .utf8)
        } catch { return nil }
    }
}
""",
    LYRICS_CORE: "public extension LyricsSourceID { static let local: LyricsSourceID = \"local\" }\n",
    ENGINE: """func collect() async {
    let localTrack = song.platform == .local
    if !localTrack, let hit = await freshCachedDocument(for: song) { return }
    if case .loaded(let document) = outcome,
       !localTrack, document.source != .local {
        await cache.store(entry, for: song.id)
    }
}
""",
    APP_CONTAINER: """func make() {
    let lyricsEngine = LyricsEngine(
        adapters: Self.makeLyricsAdapters(downloads: downloadService, files: files,
                                          network: network, diagnostics: diagnostics),
        cache: cache, diagnostics: diagnostics)
}
""",
    APP_LYRICS: """extension AppContainer {
    static func makeLyricsAdapters(downloads: any DownloadServing, files: any FileStore,
                                   network: any HTTPTransport) -> [any LyricsAdapting] {
        let local = SidecarLocalLyricsProvider(downloads: downloads, files: files)
        return [LocalLyricsAdapter(provider: local)]
            + LyricsAdapterRegistry(transport: network).all
    }
}
""",
    PANEL: "func sourceName(_ source: String) -> String {\n    switch source {\n    case \"local\": return \"本地\"\n    default: return source\n    }\n}\n",
    TESTS: """func testSidecarProviderReadsLyricsByRecordFileName() {}
func testLocalLyricsAdapterParsesTimedSidecar() {}
func testEngineLoadsLocalLyricsWithoutWritingCache() {}
func testLocalTrackBypassesFreshNetworkCache() {}
""",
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
    _case("齐全（M8-9 本地歌词契约全部满足）", lambda r: None, expect_red=False)
    _case("无 ios-v3 跳过", lambda r: _remove_ios(r), expect_red=False)

    _case("R1 旁车不再走共享 LRC 解析", lambda r: _replace(
        r, LOCAL_SOURCE, "LyricsParsing.lrc(text, source: .local)", "LyricsParsing.lrc(text, source: .qq)"))
    _case("R1 旁车适配器丢身份口径", lambda r: _replace(
        r, LOCAL_SOURCE, "claimedIdentity: nil", "claimedIdentity: song.recordingRef"))
    _case("R1 本地词源另开网络", lambda r: _append(
        r, LOCAL_SOURCE, "\nlet t = URLSession.shared\n"))
    _case("R1 本地词源裸读文件", lambda r: _append(
        r, LOCAL_SOURCE, "\nlet f = FileManager.default\n"))

    _case("R2 旁车不再用共享路径", lambda r: _replace(
        r, LOCAL_SOURCE,
        "LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: file.fileName)",
        "file.fileName"))
    _case("R2 旁车不按下载记录找文件", lambda r: _replace(
        r, LOCAL_SOURCE, "downloads.downloadedFile(for: track)", "downloads.items()"))
    _case("R2 旁车不从文件端口读", lambda r: _replace(
        r, LOCAL_SOURCE, "files.read(at: path)", "Data(contentsOf: path)"))

    _case("R3 词源表丢 local", lambda r: _replace(
        r, LYRICS_CORE, "static let local: LyricsSourceID = \"local\"", "static let local = \"local\""))
    _case("R3 装配丢本地适配器", lambda r: _replace(
        r, APP_LYRICS, "[LocalLyricsAdapter(provider: local)]", "[]"))
    _case("R3 装配丢网络适配器", lambda r: _replace(
        r, APP_LYRICS, "+ LyricsAdapterRegistry(transport: network).all", ""))
    _case("R3 AppContainer 不经共享装配", lambda r: _replace(
        r, APP_CONTAINER, "Self.makeLyricsAdapters(downloads: downloadService, files: files",
        "[any LyricsAdapting]()"))
    _case("R3 本地歌词另起 LyricsEngine", lambda r: _replace(
        r, APP_CONTAINER,
        "LyricsEngine(\n        adapters: Self.makeLyricsAdapters(downloads: downloadService, files: files",
        "LyricsEngine(adapters: []"))

    _case("R4 本地曲目仍先查网络缓存", lambda r: _replace(
        r, ENGINE, "if !localTrack, let hit = await freshCachedDocument(for: song)",
        "if let hit = await freshCachedDocument(for: song)"))
    _case("R4 本地词仍写进缓存", lambda r: _replace(
        r, ENGINE, "!localTrack, document.source != .local", "true"))

    _case("R5 播放页来源不再显示本地", lambda r: _replace(
        r, PANEL, "case \"local\": return \"本地\"", "case \"local\": return \"local\""))

    _case("R6 丢旁车读取回归测试", lambda r: _replace(
        r, TESTS, "testSidecarProviderReadsLyricsByRecordFileName", "testSidecar"))
    _case("R6 丢 LRC 解析回归测试", lambda r: _replace(
        r, TESTS, "testLocalLyricsAdapterParsesTimedSidecar", "testAdapter"))
    _case("R6 丢不写缓存回归测试", lambda r: _replace(
        r, TESTS, "testEngineLoadsLocalLyricsWithoutWritingCache", "testCache"))
    _case("R6 丢缓存绕过回归测试", lambda r: _replace(
        r, TESTS, "testLocalTrackBypassesFreshNetworkCache", "testBypass"))

    print("G35 考试：全部通过")
    return 0


def _remove_ios(root: Path) -> None:
    import shutil
    shutil.rmtree(root / "ios-v3")


if __name__ == "__main__":
    sys.exit(main())
