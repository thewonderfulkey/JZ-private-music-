#!/usr/bin/env python3
"""G38 身份两类问题契约（T124 / T127 / KB-0063 / KB-0064）。

抓什么：
- 把「同一歌手跨语言/括号别名、同一录音」与「相似歌手/同名、不同版本或不同录音」两类问题区分开；
- 搜索/收藏/补源/缓存/下载都走唯一 IdentityEngine 的对称同录音/严格同名口径，不再回退到
  原始歌手串 key、单向 verdict、只看标题的版本类、同标题+同专辑桥接或按 TrackID 只认收藏；
- T127：日文汉字名 ↔ 罗马音只许走系统词典读音键（JapaneseReading → IdentityEngine.addNameKeys），
  不得硬编码歌手名/罗马音，也不得另起第二套身份判定。

规则：
  R1 Identity.swift：singerMatches 有拉丁转写别名；classifyVersion(title:album:) 看专辑；
     有 sameRecording 与 sameRecordingExactTitle；不得恢复 bridgedByTitleAndAlbum。
  R2 SearchMerge 必须用 SearchDedupePolicy.sameRecording（不得用 .key 自拼 keyToGroup）。
  R3 SearchRescue 与 StreamEngine 的补源/缓存必须做对称同录音校验（live↔studio 双向拒绝）。
  R4 收藏去重与心形必须按 sameRecordingExactTitle 判；不同版本保留。
  R5 正反例回归测试必须存在（别名同录音 / Live 专辑不同录音 / 搜索 / 补源 / 缓存 / 收藏）。
  R6 T127：IdentityEngine 必须调用 JapaneseReading（系统词典读音键）；JapaneseReading 必须用
     CFStringTokenizer + LatinTranscription，仅 Apple 平台、非 Apple 回退；禁止硬编码歌手名/罗马音，
     禁止其它 Sources 直接调用读音入口（绕过唯一 IdentityEngine）。

用法：python tools/gates/g38_identity_two_classes.py --root <repo>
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
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
)

GATE_ID = "G38"
TITLE = "身份两类问题契约"

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
UI = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
TESTS = "ios-v3/Packages/JZCoreKit/Tests"

IDENTITY = f"{CORE}/Identity.swift"
JAPANESE_READING = f"{CORE}/JapaneseReading.swift"
FAVORITE_INDEX = f"{CORE}/FavoriteIdentityIndex.swift"
SEARCH_ENGINE = f"{DOMAIN}/Search/SearchEngine.swift"
SEARCH_RESCUE = f"{DOMAIN}/Stream/SearchRescue.swift"
STREAM_ENGINE = f"{DOMAIN}/Stream/StreamEngine.swift"
LIBRARY_MODELS = f"{DOMAIN}/Library/LibraryModels.swift"
FAVORITE_MODEL = f"{UI}/Library/FavoriteModel.swift"

CHECKS: tuple[tuple[str, str, str, bool], ...] = (
    # (file, 正则, 说明, 是否允许缺失? 否)
    (IDENTITY, r"applyingTransform\(\.toLatin,", "歌手别名必须包含拉丁转写（日语/英文写法归一）"),
    (IDENTITY, r"func\s+classifyVersion\(_ title: String, album: String = \"\"\)",
     "版本类必须按歌名+专辑判断（Live 专辑里歌名无 Live 也要判 live）"),
    (IDENTITY, r"func\s+sameRecording\(", "必须有对称同录音 sameRecording"),
    (IDENTITY, r"func\s+sameRecordingExactTitle\(", "搜索/收藏去重必须有严格同名核心 sameRecordingExactTitle"),
    (SEARCH_ENGINE, r"SearchDedupePolicy\.sameRecording\(", "搜索合并必须委托唯一身份引擎的 sameRecording"),
    (SEARCH_RESCUE, r"let reverse = IdentityEngine\.verdict\(candidate, expected",
     "跨平台补源必须做反向 verdict（live↔studio 双向拒绝）"),
    (STREAM_ENGINE, r"IdentityEngine\.sameRecording\(", "播放缓存复用必须用对称 sameRecording"),
    (LIBRARY_MODELS, r"IdentityEngine\.sameRecordingExactTitle\(", "收藏去重必须用严格同录音身份"),
    (LIBRARY_MODELS, r"favoriteTitleProbe\(", "收藏去重必须有轻量标题预筛（性能）并保留身份判定"),
    (FAVORITE_MODEL, r"func\s+isFavorite\(_ track: DisplayedTrack\)", "收藏心形必须支持按曲目身份（而不是只按 TrackID）"),
    (FAVORITE_MODEL, r"favoriteIndex\.matches\(", "收藏心形必须走 FavoriteIdentityIndex 热路径（T126）"),
    (FAVORITE_INDEX, r"IdentityEngine\.identityKey\(title: track\.title\)",
     "收藏心形热路径必须先按歌名核心分桶（T126：不得逐行做完整身份计算）"),
    (FAVORITE_INDEX, r"IdentityEngine\.sameRecordingExactTitle\(",
     "收藏心形热路径的最终判定必须仍走唯一身份引擎的严格同录音"),
    (IDENTITY, r"JapaneseReading\.latinWords\(",
     "T127 日文系统词典读音键必须接入唯一 IdentityEngine（歌手别名，不另起身份判定）"),
    (JAPANESE_READING, r"CFStringTokenizerCreate\(",
     "T127 日文汉字读音必须用系统词典 CFStringTokenizer（离线、零打包、无 key）"),
    (JAPANESE_READING, r"kCFStringTokenizerAttributeLatinTranscription\b",
     "T127 必须取系统词典的拉丁转写（不能把日文汉字当中文拼音）"),
    (JAPANESE_READING, r"#if os\(iOS\) \|\| os\(macOS\)",
     "T127 系统词典实现必须限定在 iOS/macOS"),
    (JAPANESE_READING, r"#else\b",
     "T127 非 Apple 平台必须有回退（无 CoreFoundation 词典时返回空、不崩）"),
)

FORBID: tuple[tuple[str, str, str], ...] = (
    (IDENTITY, r"func\s+bridgedByTitleAndAlbum", "不得恢复同标题+同专辑的跨歌手桥接"),
    (SEARCH_ENGINE, r"SearchDedupePolicy\.key\(", "搜索合并不得回退为原始歌手串 key"),
    (SEARCH_ENGINE, r"keyToGroup", "搜索合并不得回退为原始 title|artist|version 分组"),
    (FAVORITE_MODEL, r"track\.recordingRef|IdentityEngine\.identityKey",
     "收藏心形不得在 FavoriteModel 逐行构造 RecordingRef/自算身份（T126 热路径回归）"),
    (IDENTITY, r"米津玄師|Kenshi Yonezu|Yonezu|宇多田ヒカル|Hikaru Utada",
     "自测：T127 不得硬编码歌手名/罗马音（必须走系统词典读音键通用规则）"),
    (JAPANESE_READING, r"米津玄師|Kenshi Yonezu|Yonezu|宇多田ヒカル|Hikaru Utada",
     "自测：T127 读音入口不得硬编码歌手名/罗马音（必须走系统词典通用规则）"),
)

TEST_NAMES: tuple[tuple[str, str], ...] = (
    ("JZCoreTests/IdentityEngineTests.swift", "testLilaSAliasRecordsAcrossLanguagesAreSameRecording"),
    ("JZCoreTests/IdentityEngineTests.swift", "testLilaSLiveAlbumIsDifferentRecordingFromStudio"),
    ("JZCoreTests/IdentityEngineTests.swift", "testClassifyVersionUsesAlbumWhenTitleHasNoVersionMarker"),
    ("JZCoreTests/IdentityEngineTests.swift", "testSingerAliasesInParenthesesMatchButRoleTextDoesNot"),
    ("JZDomainTests/SearchEngineTests.swift", "testMergeCollapsesSameRecordingAcrossArtistAliases"),
    ("JZDomainTests/SearchEngineTests.swift", "testMergeKeepsLiveAlbumVersionSeparateFromStudio"),
    ("JZDomainTests/SearchRescueTests.swift", "testRescueAcceptsSameRecordingAcrossArtistAliases"),
    ("JZDomainTests/SearchRescueTests.swift", "testRescueRejectsLiveAlbumVersionInBothDirections"),
    ("JZDomainTests/StreamEngineTests.swift", "testCacheIsUsedAcrossSameSingerLanguageAliases"),
    ("JZDomainTests/StreamEngineTests.swift", "testCacheIsRejectedForLiveAlbumVersionInBothDirections"),
    ("JZDomainTests/LibraryFavoritesTests.swift", "testFavoritesDedupeSameRecordingAcrossArtistAliasesButKeepLiveVersion"),
    ("JZDomainTests/LibraryFavoritesTests.swift", "testStoredFavoriteDuplicatesAreSanitizedByIdentityOnLoad"),
    ("JZCoreTests/FavoriteIdentityIndexTests.swift", "testMatchesSameRecordingAcrossArtistAliases"),
    ("JZCoreTests/FavoriteIdentityIndexTests.swift", "testRejectsLiveAlbumVersionOfSameTitle"),
    ("JZCoreTests/FavoriteIdentityIndexTests.swift", "testMatchesAgreesWithIdentityEngine"),
    ("JZCoreTests/IdentityJapaneseReadingTests.swift", "testSystemDictionaryOrFallbackAvailability"),
    ("JZCoreTests/IdentityJapaneseReadingTests.swift", "testKanjiArtistNameMatchesRomajiAliases"),
    ("JZCoreTests/IdentityJapaneseReadingTests.swift", "testRomajiVariantMatchesOnlyTightMultiTokenNames"),
    ("JZCoreTests/IdentityJapaneseReadingTests.swift", "testKanjiAliasDoesNotMergeDifferentArtistOrVersion"),
    ("JZCoreTests/IdentityJapaneseReadingTests.swift", "testExistingToLatinBehaviorUnchangedForKanaAndPinyin"),
)


def _violation(path: str, message: str) -> Violation:
    return Violation(path=path, line=1, rule=GATE_ID, message=message)


def scan(root: Path, _opts) -> ScanResult:
    violations: list[Violation] = []
    for rel, pattern, message in CHECKS:
        path = root / rel
        if not path.exists():
            violations.append(_violation(rel, f"缺文件：{message}"))
            continue
        text = read_text(path)
        if not re.search(pattern, text or ""):
            violations.append(_violation(rel, f"缺身份契约锚点：{message}"))
    for rel, pattern, message in FORBID:
        path = root / rel
        if not path.exists():
            continue
        text = read_text(path) or ""
        if re.search(pattern, text):
            violations.append(_violation(rel, f"出现禁止回退：{message}"))
    for rel, name in TEST_NAMES:
        path = root / TESTS / rel
        if not path.exists():
            violations.append(_violation(f"{TESTS}/{rel}", f"缺回归测试文件（T124 两类问题契约）：{name}"))
            continue
        text = read_text(path) or ""
        if name not in text:
            violations.append(_violation(f"{TESTS}/{rel}",
                                         f"缺 T124 回归测试：{name}（删除正反例会让两类问题再犯）"))
    for path in iter_swift_files(root, ("ios-v3/Packages/*/Sources",)):
        rel = relative(root, path)
        if rel in (IDENTITY, JAPANESE_READING):
            continue
        text = read_text(path) or ""
        if re.search(r"\bJapaneseReading\b", strip_comments_and_strings(text)):
            violations.append(_violation(
                rel, "T127 日文读音入口只许由唯一 IdentityEngine 调用（不得在调用点绕过身份判定）"))
    return ScanResult(violations, f"扫描身份两类问题契约（{len(CHECKS)} 锚点 + {len(TEST_NAMES)} 回归测试）")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
