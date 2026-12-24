#!/usr/bin/env python3
"""G35 M8-9 本地导入歌词源契约（2026-12-25）。

背景：本地导入把内嵌歌词写进 `Download/Lyrics/<基名>.lrc`，但 v3 的 `LyricsEngine`
只有网络词源，真机播放页仍显示“暂无歌词”。旧线已经有“本地歌词优先”
（`DownloadManager.localLyrics` + `AudioPlayer`），这次必须走已有的 LyricsEngine 管道。

抓什么：
  R1 本地旁车适配器存在：解析共享 LRC（`LyricsParsing.lrc(..., source: .local)`），
     按 TrackID 精确读并返回 LyricsCandidate；禁止另开网络/裸文件访问。
  R2 旁车读取走共享路径（`LocalLibraryPolicies.Writeback.lyricsSidecarPath`）与
     下载记录（`DownloadServing.downloadedFile`）、文件端口（`FileStore.read`）。
  R3 AppContainer 把本地适配器与网络词源一起注入同一个 LyricsEngine。
  R4 本地曲目不被网络词缓存挡住；本地词不写缓存（旁车随编辑/删除变化）。
  R5 播放页词源显示“本地”。
  R6 四条回归测试必须在（旁车读取 / LRC 解析 / 不写缓存 / 不被旧缓存挡住）。

用法：python tools/gates/g35_local_lyrics.py --root <repo>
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

GATE_ID = "G35"
TITLE = "M8-9 本地导入歌词源契约"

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
                    message=message or f"缺少契约 `{pattern}`（本地歌词源不得回退）",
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
                    message=message or f"缺少契约 `{pattern}`（本地歌词源不得回退）",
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


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult(detail="未发现 ios-v3（跳过）")
    c = Ctx(root)

    # R1 本地旁车适配器
    c.need(LOCAL_SOURCE, (
        r"struct LocalLyricsAdapter: LyricsAdapting",
        r"private let provider: any LocalLyricsProviding",
        r"LyricsParsing\.lrc\(text, source: \.local\)",
        r"LyricsCandidate\(document: document, role: role",
        r"claimedIdentity: nil",
    ), "本地旁车必须作为 LyricsEngine 的一个适配器，解析共享 LRC 并产出 LyricsCandidate")
    c.forbid(LOCAL_SOURCE, (
        r"URLSession",
        r"FileManager",
        r"URLSessionHTTPClient",
    ), "本地歌词源只许走 DownloadServing/FileStore 端口，不得另开网络或裸文件访问")

    # R2 旁车读取复用共享路径与端口
    c.need(LOCAL_SOURCE, (
        r"struct SidecarLocalLyricsProvider: LocalLyricsProviding",
        r"downloads\.downloadedFile\(for: track\)",
        r"LocalLibraryPolicies\.Writeback\.lyricsSidecarPath\(forFileName: file\.fileName\)",
        r"files\.read\(at: path\)",
        r"String\(data: data, encoding: \.utf8\)",
    ), "旁车必须由 TrackID→下载记录→共享 Lyrics/<基名>.lrc 路径→FileStore 读取")

    # R3 单一 LyricsEngine 注册（网络 + 本地）
    c.need_raw(LYRICS_CORE, (
        r"static let local: LyricsSourceID = \"local\"",
    ), "词源表必须有 local，不能把本地歌词另起一套结果类型")
    c.need(APP_CONTAINER, (
        r"Self\.makeLyricsAdapters\(downloads: downloadService, files: files",
        r"LyricsEngine\(\s*adapters: Self\.makeLyricsAdapters\(downloads: downloadService, files: files",
    ), "AppContainer 必须把本地适配器与网络词源一起注入同一个 LyricsEngine")
    c.need(APP_LYRICS, (
        r"let local = SidecarLocalLyricsProvider\(downloads: downloads, files: files",
        r"return \[LocalLyricsAdapter\(provider: local\)\]\s*\+\s*LyricsAdapterRegistry\(transport: network\)\.all",
    ), "歌词装配必须把本地适配器与网络词源合并进同一个 LyricsEngine")

    # R4 本地词不被网络缓存挡住，也不写缓存
    c.need(ENGINE, (
        r"let localTrack = song\.platform == \.local",
        r"if !localTrack, let hit = await freshCachedDocument\(for: song\)",
        r"!localTrack, document\.source != \.local",
    ), "本地曲目必须绕过网络词缓存；本地歌词不得写入 4 小时网络词缓存")

    # R5 播放页来源显示
    c.need_raw(PANEL, (
        r'case "local": return "本地"',
    ), "播放页词源来源必须把 local 显示为「本地」")

    # R6 回归测试
    c.need(TESTS, (
        r"testSidecarProviderReadsLyricsByRecordFileName",
        r"testLocalLyricsAdapterParsesTimedSidecar",
        r"testEngineLoadsLocalLyricsWithoutWritingCache",
        r"testLocalTrackBypassesFreshNetworkCache",
    ), "缺本地歌词回归测试（旁车读取/解析/不写缓存/不被缓存挡住）")

    return ScanResult(violations=c.v, detail=f"M8-9 本地歌词源 {len(c.v)} 处违反")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
