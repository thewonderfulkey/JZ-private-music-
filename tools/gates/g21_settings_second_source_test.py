#!/usr/bin/env python3
"""G21 的考试：设置第二源必须红；唯一来源 / 合法注入 / 注释 / Tests 必须绿。

红样本（逐条对应闸的四条规则）：
  ① `JZFeatures` 里的 `UserDefaults.standard`、带 `// gate-g02-ok` 的 `UserDefaults`（G02 逃逸不放行 G21）、
     `@AppStorage`、带 `// gate-g02-ok` 的 `@AppStorage`；
  ② `JZFeatures` 里 `SettingsStore(files:)` 与 `SettingsStore.init(files:)`；
  ③ `"Data/Settings.json"` 在 Features / JZPlatform / JZDomain / App 的硬编码（无 MigrationPaths 定义），
     以及「只在注释里写 `enum MigrationPaths`」「用 `struct MigrationPaths` 冒充定义处」仍红；
  ④ 17 个键字面量在 Features 与 JZDomain 非定义处逐键红；`SettingsPolicies` legacyKey 表外出现键红；
     `player.lyricFont` 在 Features 红、在 legacyKey 表里也红；`quality` 在 JZPlatform 红；
     `play_mode` 在 JZNetwork（非 quality）红；App 里出现键红；
  逃逸：标记写在上一行（四规则各一条）仍红；只写 `// gate-g21-ok` 不写理由（四规则各一条）仍红；
  字符串里的 `// gate-g21-ok 理由` 不算注释逃逸，仍红。
绿样本：
  `SettingsStore` 实现文件（用 `MigrationPaths.settings`）；`MigrationPaths` 声明文件（故意换目录，
  证明按声明识别、不是写死路径白名单）；`SettingsPolicies` 的 legacyKey 映射表（16 个旧版键 + quality）；
  `AppContainer` 组合根构造 `SettingsStore`；`SettingsModel` 只用 `SettingKey` 枚举（`.appearance` / `.lyricFont`）
  且只注入不构造；修好后的 `PlayerModel` 注入 `SettingsStore`；注释/块注释/非 key 字符串/普通中文文案；
  Tests 目录不扫；同行 `// gate-g21-ok` 写理由（Features 四规则 + JZDomain 旧键）；
  JZNetwork 的 `"quality"` 协议字段。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g21_settings_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g21_settings_second_source.py")

FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
CORE_POLICIES = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies"
JZDOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
JZNETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
JZPLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
APP = "ios-v3/App"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

SETTINGS_POLICIES_REL = f"{CORE_POLICIES}/SettingsPolicies.swift"

# 与闸同源的 17 个旧版/私设 key；逐键造样本，闸漏一个就红。
KEYS = (
    "appearance",
    "lyrics_font",
    "rec_seconds",
    "wifi_only",
    "bg_download",
    "icloud_backup",
    "lyrics_cache_limit",
    "playback_cache_limit",
    "car_auto_play",
    "heartbeat_old_share",
    "lyric_offset_by_song",
    "lyric_offset_ms",
    "play_mode",
    "quality",
    "download_folder_name",
    "download_folder_bookmark",
    "player.lyricFont",
)

# ---------------------------------------------------------------------------
# 红样本
# ---------------------------------------------------------------------------

RED_USER_DEFAULTS = """import Foundation

final class PlayerPrefs {
    private let defaults = UserDefaults.standard
}
"""

RED_USER_DEFAULTS_G02_ESCAPE = """import Foundation

final class PlayerPrefs {
    private let defaults = UserDefaults.standard // gate-g02-ok
}
"""

RED_APP_STORAGE = """import SwiftUI

struct SettingsScreen: View {
    @AppStorage("some.flag") private var flag = false
    var body: some View { EmptyView() }
}
"""

RED_APP_STORAGE_G02_ESCAPE = """import SwiftUI

struct SettingsScreen: View {
    @AppStorage("some.flag") private var flag = false // gate-g02-ok
    var body: some View { EmptyView() }
}
"""

RED_SETTINGS_STORE = """import Foundation
import JZDomain

@MainActor
final class SettingsModel {
    private let store = SettingsStore(files: files)
}
"""

RED_SETTINGS_STORE_INIT = """import Foundation
import JZDomain

@MainActor
final class SettingsModel {
    private let store = SettingsStore.init(files: files)
}
"""

RED_SETTINGS_PATH = """import Foundation

enum ExportPaths {
    static let settings = "Data/Settings.json"
}
"""

RED_MIGRATION_COMMENT = """import Foundation

// enum MigrationPaths 只是注释，不算定义处
enum BadPaths {
    static let settings = "Data/Settings.json"
}
"""

RED_MIGRATION_STRUCT = """import Foundation

struct MigrationPaths {
    static let settings = "Data/Settings.json"
}
"""

RED_SETTINGS_POLICIES_OUTSIDE = """import Foundation

public enum SettingKey: String {
    case appearance
    case playMode
}

public enum SettingsPolicies {
    public static func legacyKey(for key: SettingKey) -> String {
        switch key {
        case .appearance: return "appearance"
        case .playMode: return "play_mode"
        }
    }

    public static let sneakyKey = "play_mode"
}
"""

RED_PLAYER_KEY_IN_LEGACY = """import Foundation

public enum SettingKey: String {
    case lyricFont
}

public enum SettingsPolicies {
    public static func legacyKey(for key: SettingKey) -> String {
        switch key {
        case .lyricFont: return "player.lyricFont"
        }
    }
}
"""

RED_PLAYER_KEY_IN_FEATURE = """import Foundation

final class PlayerPrefs {
    private static let fontKey = "player.lyricFont"
}
"""

RED_QUALITY_OUTSIDE_NETWORK = """import Foundation

enum QualityCopy {
    static let quality = "quality"
}
"""

RED_KEY_IN_NETWORK_NON_QUALITY = """import Foundation

enum StreamCopy {
    static let mode = "play_mode"
}
"""

RED_KEY_IN_APP = """import Foundation

enum AppSettingKeys {
    static let appearance = "appearance"
}
"""

RED_ESCAPE_PREV_LINE = """import Foundation
import JZDomain

final class SneakyPrefs {
    // gate-g21-ok 上一行写标记不算逃逸
    private let defaults = UserDefaults.standard
    private let path = "Data/Settings.json"
    private let key = "appearance"
    private let store = SettingsStore(files: files)
}
"""

RED_ESCAPE_NO_REASON = """import Foundation
import JZDomain

final class BareEscape {
    private let defaults = UserDefaults.standard // gate-g21-ok
    private let path = "Data/Settings.json" // gate-g21-ok
    private let key = "appearance" // gate-g21-ok
    private let store = SettingsStore(files: files) // gate-g21-ok
}
"""

RED_ESCAPE_IN_STRING = """import Foundation

final class FakeEscape {
    private let note = "// gate-g21-ok 理由写在字符串里不算逃逸"; private let defaults = UserDefaults.standard
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_PLAYER_MODEL = """import Foundation
import JZCore
import JZDomain

@MainActor
final class PlayerModel {
    private let settings: SettingsStore
    private var fontChoice: LyricFontChoice = .system

    init(settings: SettingsStore) {
        self.settings = settings
        fontChoice = LyricFontChoice(rawValue: settings.string(.lyricFont)) ?? .system
    }

    func cycleFont() {
        let next = fontChoice.cycled
        settings.set(.lyricFont, .string(next.rawValue))
        fontChoice = next
    }
}
"""

GREEN_APP_CONTAINER = """import Foundation
import JZCore
import JZDomain

@MainActor
final class AppContainer {
    let settings: SettingsStore

    init(files: any FileStore, diagnostics: any DiagnosticsPort) {
        self.settings = SettingsStore(files: files, diagnostics: diagnostics)
    }
}
"""

GREEN_SETTINGS_STORE_IMPL = """import Foundation
import JZCore

public final class SettingsStore {
    private let path: String

    public init(files: FileStore, path: String = MigrationPaths.settings) {
        self.path = path
    }
}
"""

GREEN_MIGRATION_PATHS = """import Foundation
import JZCore

public enum MigrationPaths {
    public static let marker = "Data/Migration.json"
    public static let settings = "Data/Settings.json"

    public static func newFile(for category: DataCategory) -> String? {
        switch category {
        case .settings: return settings
        default: return nil
        }
    }
}
"""

GREEN_SETTINGS_POLICIES = """import Foundation

public enum SettingKey: String, CaseIterable {
    case appearance
    case lyricFont
    case playMode
    case quality
}

public enum SettingsPolicies {
    public static let playModes = ["singleLoop", "listLoop", "shuffle", "heartbeat"]
    public static let defaultPlayMode = "listLoop"

    public static func legacyKey(for key: SettingKey) -> String {
        switch key {
        case .appearance: return "appearance"
        case .lyricFont: return "lyrics_font"
        case .playMode: return "play_mode"
        case .quality: return "quality"
        }
    }
}
"""

GREEN_SETTINGS_MODEL = """import Foundation
import JZCore
import JZDomain

@MainActor
final class SettingsModel {
    private let settings: SettingsStore

    init(settings: SettingsStore) { self.settings = settings }

    var appearance: AppearanceMode {
        AppearanceMode(rawValue: settings.string(.appearance)) ?? .system
    }

    var lyricFont: LyricFontChoice {
        LyricFontChoice(rawValue: settings.string(.lyricFont)) ?? .system
    }

    func setAppearance(_ value: AppearanceMode) {
        settings.set(.appearance, .string(value.rawValue))
    }
}
"""

GREEN_COMMENTS_AND_STRINGS = """import Foundation

// 视图不许用 UserDefaults.standard 或 @AppStorage；也不许 SettingsStore(files:) 自建。
// 设置路径 "Data/Settings.json" 只许 MigrationPaths；键 "appearance" / "player.lyricFont" 只许 SettingKey。
/*
  @AppStorage("appearance") private var appearance = "dark"
  let store = SettingsStore(files: files)
  let path = "Data/Settings.json"
*/
struct SettingsCopy {
    let title = "设置"
    let hint = "外观、歌词字号、仅 Wi-Fi 下载、后台下载、iCloud 备份"
    let nonKeys = ["qualityLevels", "appearanceMode", "lyrics_font_help", "player.lyricFontSize", "Data/Settings.json.bak"]
}
"""

GREEN_TESTS = """import Foundation
import JZDomain

final class LegacySettingsTests {
    let defaults = UserDefaults.standard
    let store = SettingsStore(files: files)
    let path = "Data/Settings.json"
    let key = "play_mode"
}
"""

GREEN_ESCAPE_SAME_LINE = """import Foundation
import JZDomain

final class TransitionalPrefs {
    private let defaults = UserDefaults.standard // gate-g21-ok 迁移期临时兼容，S4 收口删除
    private let store = SettingsStore(files: files) // gate-g21-ok 迁移期临时自建，S4 收口删除
    private let path = "Data/Settings.json" // gate-g21-ok 迁移期只读旧路径，收口后删除
    private let key = "appearance" // gate-g21-ok 迁移期兼容旧键，收口后删除
}
"""

GREEN_ESCAPE_JZDOMAIN = """import Foundation

enum TransitionalKeys {
    static let key = "play_mode" // gate-g21-ok 迁移期只读旧键，S4 收口删除
}
"""

GREEN_QUALITY_NETWORK_FIELD = """import Foundation

enum StreamEndpoints {
    static let qualityField = "quality"
}
"""


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _line_of(text: str, needle: str) -> int:
    return text.count("\n", 0, text.index(needle)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G21]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G21]"


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:600]}")
        if expect_count is not None:
            actual = out.count(": [G21]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:600]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def _check_keys_red(failures: list[str], name: str, rel: str) -> None:
    """把 17 个键字面量一次写进一个文件，逐键断言被红、行号正确、条数恰好 17。"""
    body = "\n".join(f'    static let key{index} = "{key}"' for index, key in enumerate(KEYS))
    sample = f"import Foundation\n\nenum LegacySettingKeys {{\n{body}\n}}\n"
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
            return
        for key in KEYS:
            line = _line_of(sample, f'"{key}"')
            if f"{rel}:{line}: [G21]" not in out:
                failures.append(f"{name} 没抓到键 {key}（期望行 {line}）\n{out[:800]}")
            elif f"「{key}」" not in out:
                failures.append(f"{name} 违规消息没点出「{key}」\n{out[:800]}")
        actual = out.count(": [G21]")
        if actual != len(KEYS):
            failures.append(f"{name} 违规条数不对：期望 {len(KEYS)}，实际 {actual}\n{out[:800]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ① JZFeatures 直接碰偏好：UserDefaults / @AppStorage；gate-g02-ok 不放行 G21
    rel = f"{FEATURES}/Player/PlayerPrefs.swift"
    _check_red(failures, "UserDefaults", rel, RED_USER_DEFAULTS,
               _at(rel, RED_USER_DEFAULTS, "UserDefaults.standard"),
               "UserDefaults", "NFR-ARCH-013", "gate-g21-ok", expect_count=1)
    _check_red(failures, "UserDefaultsWithG02Escape", rel, RED_USER_DEFAULTS_G02_ESCAPE,
               _at(rel, RED_USER_DEFAULTS_G02_ESCAPE, "UserDefaults.standard"),
               "UserDefaults", expect_count=1)
    rel = f"{FEATURES}/Settings/SettingsScreen.swift"
    _check_red(failures, "AppStorage", rel, RED_APP_STORAGE,
               _at(rel, RED_APP_STORAGE, "@AppStorage"),
               "@AppStorage", "NFR-ARCH-013", expect_count=1)
    _check_red(failures, "AppStorageWithG02Escape", rel, RED_APP_STORAGE_G02_ESCAPE,
               _at(rel, RED_APP_STORAGE_G02_ESCAPE, "@AppStorage"),
               "@AppStorage", expect_count=1)

    # ② JZFeatures 现场构造 SettingsStore（含 .init）
    rel = f"{FEATURES}/Settings/SettingsModel.swift"
    _check_red(failures, "SettingsStoreInFeatures", rel, RED_SETTINGS_STORE,
               _at(rel, RED_SETTINGS_STORE, "SettingsStore(files: files)"),
               "SettingsStore(", "AppContainer", "FR-SET-013", expect_count=1)
    _check_red(failures, "SettingsStoreInitInFeatures", rel, RED_SETTINGS_STORE_INIT,
               _at(rel, RED_SETTINGS_STORE_INIT, "SettingsStore.init(files: files)"),
               "SettingsStore.init(", expect_count=1)

    # ③ Data/Settings.json 只许 MigrationPaths 定义处；Features / JZPlatform / JZDomain / App 都红
    for label, target in (
        ("SettingsPathFeatures", f"{FEATURES}/Download/ExportPaths.swift"),
        ("SettingsPathPlatform", f"{JZPLATFORM}/LocalPaths.swift"),
        ("SettingsPathDomain", f"{JZDOMAIN}/Settings/LegacyPaths.swift"),
        ("SettingsPathApp", f"{APP}/AppPaths.swift"),
    ):
        _check_red(failures, label, target, RED_SETTINGS_PATH,
                   _at(target, RED_SETTINGS_PATH, '"Data/Settings.json"'),
                   "Data/Settings.json", "MigrationPaths", expect_count=1)
    rel = f"{JZDOMAIN}/Settings/BadPaths.swift"
    _check_red(failures, "MigrationPathsInCommentOnly", rel, RED_MIGRATION_COMMENT,
               _at(rel, RED_MIGRATION_COMMENT, '"Data/Settings.json"'),
               "Data/Settings.json", expect_count=1)
    rel = f"{JZDOMAIN}/Settings/StructMigrationPaths.swift"
    _check_red(failures, "MigrationPathsStructNotEnum", rel, RED_MIGRATION_STRUCT,
               _at(rel, RED_MIGRATION_STRUCT, '"Data/Settings.json"'),
               "Data/Settings.json", expect_count=1)

    # ④ 17 个键字面量在 Features 与 JZDomain 非定义处逐键红
    _check_keys_red(failures, "AllKeysInFeatures", f"{FEATURES}/Settings/LegacySettingKeys.swift")
    _check_keys_red(failures, "AllKeysInDomain", f"{JZDOMAIN}/Settings/LegacySettingKeys.swift")

    # ④ legacyKey 表只放行 16 个旧版键；表外键、player.lyricFont（含表内）都红
    _check_red(failures, "KeyOutsideLegacyKeyTable", SETTINGS_POLICIES_REL,
               RED_SETTINGS_POLICIES_OUTSIDE,
               _at(SETTINGS_POLICIES_REL, RED_SETTINGS_POLICIES_OUTSIDE, "sneakyKey"),
               "「play_mode」", expect_count=1)
    _check_red(failures, "PlayerKeyInsideLegacyKeyTable", SETTINGS_POLICIES_REL,
               RED_PLAYER_KEY_IN_LEGACY,
               _at(SETTINGS_POLICIES_REL, RED_PLAYER_KEY_IN_LEGACY, '"player.lyricFont"'),
               "player.lyricFont", "legacyKey", expect_count=1)
    rel = f"{FEATURES}/Player/PlayerPrefs.swift"
    _check_red(failures, "PlayerKeyInFeatures", rel, RED_PLAYER_KEY_IN_FEATURE,
               _at(rel, RED_PLAYER_KEY_IN_FEATURE, '"player.lyricFont"'),
               "「player.lyricFont」", expect_count=1)

    # ④ 允许集合不放宽：quality 出 JZNetwork 红；JZNetwork 里非 quality 键也红；App 里键红
    rel = f"{JZPLATFORM}/QualityCopy.swift"
    _check_red(failures, "QualityOutsideNetwork", rel, RED_QUALITY_OUTSIDE_NETWORK,
               _at(rel, RED_QUALITY_OUTSIDE_NETWORK, '"quality"'),
               "「quality」", "JZNetwork", expect_count=1)
    rel = f"{JZNETWORK}/Stream/StreamCopy.swift"
    _check_red(failures, "NonQualityKeyInsideNetwork", rel, RED_KEY_IN_NETWORK_NON_QUALITY,
               _at(rel, RED_KEY_IN_NETWORK_NON_QUALITY, '"play_mode"'),
               "「play_mode」", expect_count=1)
    rel = f"{APP}/AppSettingKeys.swift"
    _check_red(failures, "KeyInApp", rel, RED_KEY_IN_APP,
               _at(rel, RED_KEY_IN_APP, '"appearance"'),
               "「appearance」", expect_count=1)

    # 逃逸：上一行标（带理由）不算；同行只写标记不写理由不算
    rel = f"{FEATURES}/Player/SneakyPrefs.swift"
    _check_red(failures, "EscapeOnPreviousLine", rel, RED_ESCAPE_PREV_LINE,
               _at(rel, RED_ESCAPE_PREV_LINE, "UserDefaults.standard"),
               _at(rel, RED_ESCAPE_PREV_LINE, '"Data/Settings.json"'),
               _at(rel, RED_ESCAPE_PREV_LINE, '"appearance"'),
               _at(rel, RED_ESCAPE_PREV_LINE, "SettingsStore(files: files)"),
               expect_count=4)
    rel = f"{FEATURES}/Player/BareEscape.swift"
    _check_red(failures, "EscapeWithoutReason", rel, RED_ESCAPE_NO_REASON,
               _at(rel, RED_ESCAPE_NO_REASON, "UserDefaults.standard"),
               _at(rel, RED_ESCAPE_NO_REASON, '"Data/Settings.json"'),
               _at(rel, RED_ESCAPE_NO_REASON, '"appearance"'),
               _at(rel, RED_ESCAPE_NO_REASON, "SettingsStore(files: files)"),
               expect_count=4)
    rel = f"{FEATURES}/Player/FakeEscape.swift"
    _check_red(failures, "EscapeMarkerInsideString", rel, RED_ESCAPE_IN_STRING,
               _at(rel, RED_ESCAPE_IN_STRING, "UserDefaults.standard"),
               "UserDefaults", expect_count=1)

    # 绿样本：唯一来源 / 合法注入 / 允许集合
    _check_green(failures, "PlayerModelInjectedSettings",
                 f"{FEATURES}/Player/PlayerModel.swift", GREEN_PLAYER_MODEL)
    _check_green(failures, "AppContainerConstructsSettingsStore",
                 f"{APP}/AppContainer.swift", GREEN_APP_CONTAINER)
    _check_green(failures, "SettingsStoreImplementation",
                 f"{JZDOMAIN}/SettingsStore.swift", GREEN_SETTINGS_STORE_IMPL)
    # 故意换目录：定义处按「文件里声明 enum MigrationPaths」识别，不是写死路径白名单。
    _check_green(failures, "MigrationPathsDefinitionAnyPath",
                 f"{JZDOMAIN}/Migrated/MigrationModels.swift", GREEN_MIGRATION_PATHS)
    _check_green(failures, "SettingsPoliciesLegacyKeyTable",
                 SETTINGS_POLICIES_REL, GREEN_SETTINGS_POLICIES)
    _check_green(failures, "SettingsModelUsesEnumKeysAndInjection",
                 f"{FEATURES}/Settings/SettingsModel.swift", GREEN_SETTINGS_MODEL)
    _check_green(failures, "CommentsAndNonKeyStrings",
                 f"{FEATURES}/Settings/SettingsCopy.swift", GREEN_COMMENTS_AND_STRINGS)
    _check_green(failures, "TestsIgnored", f"{TESTS}/LegacySettingsTests.swift", GREEN_TESTS)
    _check_green(failures, "EscapeOnSameLineWithReason",
                 f"{FEATURES}/Player/TransitionalPrefs.swift", GREEN_ESCAPE_SAME_LINE)
    _check_green(failures, "EscapeOnSameLineInDomain",
                 f"{JZDOMAIN}/Settings/TransitionalKeys.swift", GREEN_ESCAPE_JZDOMAIN)
    _check_green(failures, "QualityProtocolFieldInNetwork",
                 f"{JZNETWORK}/Stream/StreamEndpoints.swift", GREEN_QUALITY_NETWORK_FIELD)

    # 空仓库 / 目录不存在：与既有闸一致（没有文件 = 没有违规；根不存在 = 无法执行）
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root))
        if code != 0:
            failures.append(f"空仓库应绿：exit={code}\n{out[:600]}")
        elif "扫描 0 个 Swift 文件" not in out:
            failures.append(f"空仓库输出异常：\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "README.md", "# 没有 ios-v3 的仓\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"没有 ios-v3 的目标目录应绿：exit={code}\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root) / "missing")
        if code != 2:
            failures.append(f"仓库根不存在应 exit 2：exit={code}\n{out[:600]}")

    if failures:
        print("❌ G21 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G21 考试全过（UserDefaults·@AppStorage（含 gate-g02-ok 逃逸）/ Features 造 "
          "SettingsStore / Data/Settings.json 硬编码 / 17 个键字面量在 Features·JZDomain·App·"
          "legacyKey 表外·player.lyricFont 表内 红；SettingsStore 实现·AppContainer 组合根·"
          "MigrationPaths 定义处（任意路径）·legacyKey 表·SettingsModel 枚举键·注释与非 key "
          "字符串·Tests·JZNetwork quality 字段·同行逃逸 绿；上一行逃逸仍红、裸标记仍红、"
          "字符串里的逃逸标记仍红；"
          "空仓库/缺目录/根不存在与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
