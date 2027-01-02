#!/usr/bin/env python3
"""G38 的考试：身份两类问题契约的锚点/禁止回退/正反例测试缺失都必须红。

用法：python tools/gates/g38_identity_two_classes_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g38_identity_two_classes.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
UI = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
TESTS = "ios-v3/Packages/JZCoreKit/Tests"

BASE: dict[str, str] = {
    f"{CORE}/Identity.swift": """
public enum IdentityEngine {
    public static func classifyVersion(_ title: String, album: String = "") -> VersionClass { .studio }
    public static func sameRecording(_ a: RecordingRef, _ b: RecordingRef) -> Bool { false }
    public static func sameRecordingExactTitle(_ a: RecordingRef, _ b: RecordingRef) -> Bool { false }
    static func alias() { _ = "x".applyingTransform(.toLatin, reverse: false) }
    static func readingKeys(_ raw: String) -> [String] { JapaneseReading.latinWords(raw) }
}
""",
    f"{CORE}/JapaneseReading.swift": """
public enum JapaneseReading {
    public static func latinWords(_ raw: String) -> [String] { transcribe(raw) }
    private static func transcribe(_ raw: String) -> [String] {
        #if os(iOS) || os(macOS)
        let tokenizer = CFStringTokenizerCreate(kCFAllocatorDefault, raw as CFString,
                                                CFRange(location: 0, length: 0),
                                                kCFStringTokenizerUnitWordBoundary, nil)
        _ = CFStringTokenizerCopyCurrentTokenAttribute(
            tokenizer, kCFStringTokenizerAttributeLatinTranscription)
        return [raw]
        #else
        return []
        #endif
    }
}
""",
    f"{DOMAIN}/Search/SearchEngine.swift": """
func merge() { _ = SearchDedupePolicy.sameRecording(a, b) }
""",
    f"{DOMAIN}/Stream/SearchRescue.swift": """
func rescue() { let reverse = IdentityEngine.verdict(candidate, expected) }
""",
    f"{DOMAIN}/Stream/StreamEngine.swift": """
func cache() { _ = IdentityEngine.sameRecording(a, b) }
""",
    f"{DOMAIN}/Library/LibraryModels.swift": """
enum LibraryRules {
    static func same() { _ = IdentityEngine.sameRecordingExactTitle(a, b) }
    static func favoriteTitleProbe(_ x: String) -> String { x }
}
""",
    f"{CORE}/FavoriteIdentityIndex.swift": """
public final class FavoriteIdentityIndex {
    public func matches(_ track: DisplayedTrack) -> Bool {
        let key = IdentityEngine.identityKey(title: track.title)
        return IdentityEngine.sameRecordingExactTitle(a, b) && key.isEmpty
    }
}
""",
    f"{UI}/Library/FavoriteModel.swift": """
final class FavoriteModel {
    func isFavorite(_ track: DisplayedTrack) -> Bool {
        favoriteIndex.matches(track)
    }
}
""",
    f"{TESTS}/JZCoreTests/IdentityEngineTests.swift": """
final class IdentityEngineTests: XCTestCase {
    func testLilaSAliasRecordsAcrossLanguagesAreSameRecording() {}
    func testLilaSLiveAlbumIsDifferentRecordingFromStudio() {}
    func testClassifyVersionUsesAlbumWhenTitleHasNoVersionMarker() {}
    func testSingerAliasesInParenthesesMatchButRoleTextDoesNot() {}
}
""",
    f"{TESTS}/JZDomainTests/SearchEngineTests.swift": """
final class SearchEngineTests: XCTestCase {
    func testMergeCollapsesSameRecordingAcrossArtistAliases() {}
    func testMergeKeepsLiveAlbumVersionSeparateFromStudio() {}
}
""",
    f"{TESTS}/JZDomainTests/SearchRescueTests.swift": """
final class SearchRescueTests: XCTestCase {
    func testRescueAcceptsSameRecordingAcrossArtistAliases() {}
    func testRescueRejectsLiveAlbumVersionInBothDirections() {}
}
""",
    f"{TESTS}/JZDomainTests/StreamEngineTests.swift": """
final class StreamEngineTests: XCTestCase {
    func testCacheIsUsedAcrossSameSingerLanguageAliases() {}
    func testCacheIsRejectedForLiveAlbumVersionInBothDirections() {}
}
""",
    f"{TESTS}/JZDomainTests/LibraryFavoritesTests.swift": """
final class LibraryFavoritesTests: XCTestCase {
    func testFavoritesDedupeSameRecordingAcrossArtistAliasesButKeepLiveVersion() {}
    func testStoredFavoriteDuplicatesAreSanitizedByIdentityOnLoad() {}
}
""",
    f"{TESTS}/JZCoreTests/FavoriteIdentityIndexTests.swift": """
final class FavoriteIdentityIndexTests: XCTestCase {
    func testMatchesSameRecordingAcrossArtistAliases() {}
    func testRejectsLiveAlbumVersionOfSameTitle() {}
    func testMatchesAgreesWithIdentityEngine() {}
}
""",
    f"{TESTS}/JZCoreTests/IdentityJapaneseReadingTests.swift": """
final class IdentityJapaneseReadingTests: XCTestCase {
    func testSystemDictionaryOrFallbackAvailability() {}
    func testExistingToLatinBehaviorUnchangedForKanaAndPinyin() {}
    func testKanjiArtistNameMatchesRomajiAliases() {}
    func testRomajiVariantMatchesOnlyTightMultiTokenNames() {}
    func testKanjiAliasDoesNotMergeDifferentArtistOrVersion() {}
}
""",
}


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run([sys.executable, str(GATE), "--root", str(root)],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


def _fixture(root: Path) -> None:
    for rel, text in BASE.items():
        _write(root, rel, text)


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


def _replace(root: Path, rel: str, old: str, new: str) -> None:
    p = root / rel
    text = p.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"fixture 缺锚点：{rel} :: {old}")
    p.write_text(text.replace(old, new), encoding="utf-8")


def _append(root: Path, rel: str, extra: str) -> None:
    p = root / rel
    p.write_text(p.read_text(encoding="utf-8") + extra, encoding="utf-8")


def main() -> int:
    _case("齐全（身份两类契约全部满足）", lambda r: None, expect_red=False)
    _case("删掉歌手拉丁转写别名", lambda r: _replace(
        r, f"{CORE}/Identity.swift", "applyingTransform(.toLatin", "applyingTransform(.toLatinOld"))
    _case("版本类回退为只看标题", lambda r: _replace(
        r, f"{CORE}/Identity.swift", "classifyVersion(_ title: String, album: String = \"\")",
        "classifyVersion(_ title: String)"))
    _case("删掉对称 sameRecording", lambda r: _replace(
        r, f"{CORE}/Identity.swift", "func sameRecording(", "func sameRecordingOld("))
    _case("恢复同标题同专辑跨歌手桥接", lambda r: _append(
        r, f"{CORE}/Identity.swift", "\nfunc bridgedByTitleAndAlbum() {}\n"))
    _case("搜索合并回退原始歌手串 key", lambda r: _append(
        r, f"{DOMAIN}/Search/SearchEngine.swift", "\nlet x = SearchDedupePolicy.key(a, b)\nlet keyToGroup = 1\n"))
    _case("补源去掉反向 verdict", lambda r: _replace(
        r, f"{DOMAIN}/Stream/SearchRescue.swift",
        "let reverse = IdentityEngine.verdict(candidate, expected", "let reverse = false //"))
    _case("缓存复用回退单向 verdict", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "IdentityEngine.sameRecording(a, b)", "IdentityEngine.verdict(a, b)"))
    _case("收藏去重回退 TrackID/宽松身份", lambda r: _replace(
        r, f"{DOMAIN}/Library/LibraryModels.swift",
        "IdentityEngine.sameRecordingExactTitle(a, b)", "IdentityEngine.verdict(a, b).isSame"))
    _case("收藏心形回退只按 TrackID", lambda r: _replace(
        r, f"{UI}/Library/FavoriteModel.swift",
        "func isFavorite(_ track: DisplayedTrack) -> Bool", "func isFavorite(_ id: TrackID) -> Bool"))
    _case("收藏心形热路径去掉歌名核心分桶", lambda r: _replace(
        r, f"{CORE}/FavoriteIdentityIndex.swift",
        "IdentityEngine.identityKey(title: track.title)", "String(describing: track.title.count)"))
    _case("FavoriteModel 心形逐行构造 RecordingRef", lambda r: _append(
        r, f"{UI}/Library/FavoriteModel.swift",
        "\nfunc hotPathRegression(_ track: DisplayedTrack) { _ = track.recordingRef }\n"))
    _case("删掉收藏心形热路径正反例测试", lambda r: _replace(
        r, f"{TESTS}/JZCoreTests/FavoriteIdentityIndexTests.swift",
        "func testMatchesSameRecordingAcrossArtistAliases() {}", ""))
    _case("删掉 Live 专辑不同录音测试", lambda r: _replace(
        r, f"{TESTS}/JZCoreTests/IdentityEngineTests.swift",
        "func testLilaSLiveAlbumIsDifferentRecordingFromStudio() {}", ""))
    _case("T127 删掉 IdentityEngine 接入系统读音键", lambda r: _replace(
        r, f"{CORE}/Identity.swift", "JapaneseReading.latinWords(", "JapaneseReadingOld.latinWords("))
    _case("T127 删掉系统词典拉丁转写", lambda r: _replace(
        r, f"{CORE}/JapaneseReading.swift",
        "kCFStringTokenizerAttributeLatinTranscription",
        "kCFStringTokenizerAttributeLatinTranscriptionOld"))
    _case("T127 删掉系统词典创建", lambda r: _replace(
        r, f"{CORE}/JapaneseReading.swift", "CFStringTokenizerCreate(", "CFStringTokenizerCreateOld("))
    _case("T127 删掉非 Apple 平台回退", lambda r: _replace(
        r, f"{CORE}/JapaneseReading.swift", "#else", "#elseif false"))
    _case("T127 IdentityEngine 硬编码歌手罗马音", lambda r: _append(
        r, f"{CORE}/Identity.swift", "\nlet t127Hardcoded = \"Kenshi Yonezu\"\n"))
    _case("T127 读音入口硬编码日文汉字名", lambda r: _append(
        r, f"{CORE}/JapaneseReading.swift", "\nlet t127HardcodedName = \"米津玄師\"\n"))
    _case("T127 缺 JapaneseReading.swift", lambda r: (r / f"{CORE}/JapaneseReading.swift").unlink())
    _case("T127 删掉日文汉字↔罗马音正例测试", lambda r: _replace(
        r, f"{TESTS}/JZCoreTests/IdentityJapaneseReadingTests.swift",
        "func testKanjiArtistNameMatchesRomajiAliases() {}", ""))
    _case("T127 删掉 Linux 回退/平台可用性测试", lambda r: _replace(
        r, f"{TESTS}/JZCoreTests/IdentityJapaneseReadingTests.swift",
        "func testSystemDictionaryOrFallbackAvailability() {}", ""))
    _case("T127 绕过 IdentityEngine 直接调用读音入口", lambda r: _append(
        r, f"{DOMAIN}/Search/SearchEngine.swift",
        "\nlet t127Bypass = JapaneseReading.latinWords(raw)\n"))
    _case("缺文件", lambda r: (r / f"{CORE}/Identity.swift").unlink())

    print("✅ G38 考试全过（别名转写/专辑版本/双向同录音/搜索收藏锚点/禁止桥接与原始 key/收藏心形热路径回退/"
          "T127 系统词典读音接入与禁止硬编码/绕过 IdentityEngine/正反例测试缺失 都红；齐全 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
