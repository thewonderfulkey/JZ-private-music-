#!/usr/bin/env python3
"""G17 的考试：收藏第二源必须红；只读投影 / 模型注入 / 注释 / Tests 必须绿。

红样本（逐条对应闸的四条规则）：
  ① `var favorites: [FavoriteEntry]`、`let favoriteIDs: Set<TrackID>`；
  ①' `let favorites: FavoriteModel = FavoriteModel(...)` 自建第二份模型（引用豁免不成立）；
  ② `@State private var favoriteSet`、`@Published var favorites`；
  ③ 非 Library 文件里的 `"Data/Favorites.json"` / `"Data/RecentPlays.json"` / ... 字面量；
  ④ 非 Library 文件里声明 `FavoriteStore` / `App` 里声明 `FavoriteCache`。
绿样本：
  `FavoriteModel` 的 `private(set) var state` / `entries` / `favorites`；
  视图注入 `private let favorites: FavoriteModel`（同一份模型，不是集合）；
  `LibraryStore` 自身（Library/ 白名单：可写集合 + 路径字面量 + FavoritePersist 类型）；
  `MigrationPaths` 定义文件（路径字面量的唯一定义处）；
  注释里的同样文本；Tests 目录；`favoriteButton` / `favoritesLabel` /
  `AppTab.favorites` 这类自定义名字不误伤。
另验：同行逃逸绿、上一行逃逸仍红；空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致。

用法：python tools/gates/g17_favorite_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g17_favorite_second_source.py")

FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
SOURCES = "ios-v3/Packages/JZCoreKit/Sources"
APP = "ios-v3/App"

# ---------------------------------------------------------------------------
# 红样本
# ---------------------------------------------------------------------------

RED_STORED_VAR = """import Foundation
import JZDomain

@Observable
final class FavoriteBadgeModel {
    var favorites: [FavoriteEntry] = []
}
"""

RED_STORED_LET = """import Foundation
import JZCore

struct FavoriteBadgeModel {
    private let favoriteIDs: Set<TrackID>
}
"""

RED_MODEL_CONSTRUCTION = """import Foundation

@MainActor
final class FavoriteBadgeModel {
    private let favorites: FavoriteModel = FavoriteModel(store: mockStore)
}
"""

RED_STATE = """import SwiftUI
import JZCore

struct FavoriteBadge: View {
    @State private var favoriteSet: Set<TrackID> = []
    var body: some View { EmptyView() }
}
"""

RED_PUBLISHED = """import Foundation
import JZDomain

@MainActor
final class FavoriteFeed: ObservableObject {
    @Published var favorites: [FavoriteEntry] = []
}
"""

RED_PATH = """import Foundation

enum FavoriteFilePaths {
    static let paths = [
        "Data/Favorites.json",
        "Data/RecentPlays.json",
        "Data/RecognizeHistory.json",
    ]
}
"""

RED_TYPE = """import Foundation

final class FavoriteStore {
    private var ids: Set<TrackID> = []
}
"""

RED_TYPE_APP = """import Foundation

final class FavoriteCache {
    private var ids: Set<TrackID> = []
}
"""

RED_ESCAPE_PREV_LINE = """import Foundation
import JZDomain

struct FavoriteBadgeModel {
    // gate-g17-ok 写在上一行不算逃逸
    var favorites: [FavoriteEntry] = []
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_MODEL = """import Foundation
import JZCore
import JZDomain

/// 收藏的唯一状态入口：只读 FavoriteState 投影（FR-FAV-001）。
@MainActor
@Observable
public final class FavoriteModel {
    public private(set) var state: FavoriteState = .empty
    public private(set) var entries: [FavoriteEntry] = []
    public private(set) var favorites: Set<TrackID> = []
    private let store: any FavoriteStoring

    public init(store: any FavoriteStoring) { self.store = store }
}
"""

GREEN_INJECTION = """import SwiftUI
import JZDomain

@MainActor
struct CoverPane: View {
    private let favorites: FavoriteModel

    init(favorites: FavoriteModel) {
        self.favorites = favorites
    }

    var body: some View { EmptyView() }
}
"""

GREEN_LIBRARY = """import Foundation
import JZCore
import JZDomain

/// 收藏唯一可写实现：LibraryStore 是唯一可写收藏（S1-1）。
public final class LibraryStore {
    private var favoriteIDs: Set<TrackID> = []
}

enum FavoritePersistingPath {
    static let favorites = "Data/Favorites.json"
}
"""

GREEN_MIGRATION_PATHS = """import Foundation
import JZCore

public enum MigrationPaths {
    public static func newFile(for category: DataCategory) -> String? {
        switch category {
        case .favorites: return "Data/Favorites.json"
        case .recentPlays: return "Data/RecentPlays.json"
        case .recognizeHistory: return "Data/RecognizeHistory.json"
        default: return nil
        }
    }
}
"""

GREEN_COMMENTS = """import Foundation

// 视图不许自持：var favorites: [TrackID] 或 @State private var favorites 都是错的。
// 路径 "Data/Favorites.json" 也只许 MigrationPaths 里出现；FavoriteStore 只许在 JZDomain/Library。
/*
  let favoriteIDs: Set<TrackID> 与 "Data/RecognizeHistory.json" 出现在块注释里也不算。
*/
struct FavoriteButton: View {
    let favoriteButtonTitle = "收藏"
    var body: some View { EmptyView() }
}
"""

GREEN_TESTS = """import Foundation
import JZDomain

final class FavoriteStore {
    var favorites: [FavoriteEntry] = []
    let path = "Data/Favorites.json"
}
"""

GREEN_CUSTOM_NAMES = """import SwiftUI

struct FavoriteButton: View {
    @State private var favoriteButtonPulse = false
    @State private var selectedTab = AppTab.favorites
    let favoritesLabel = "收藏"
    let favoriteCount = 0
    var body: some View { EmptyView() }
}
"""

GREEN_ESCAPE = """import Foundation
import JZDomain

struct FavoriteBadgeModel {
    var favorites: [FavoriteEntry] = [] // gate-g17-ok 迁移期表单本地快照，S1 收口前删除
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


def _check_red(failures: list[str], name: str, rel: str, sample: str, needle: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
        elif needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:600]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ① 收藏集合存储属性
    _check_red(failures, "StoredVarFavorites", f"{FEATURES}/Library/Badge.swift",
               RED_STORED_VAR, "favorites")
    _check_red(failures, "StoredLetFavoriteIDs", f"{FEATURES}/Library/Badge.swift",
               RED_STORED_LET, "favoriteIDs")
    _check_red(failures, "SecondModelInstance", f"{FEATURES}/Library/Badge.swift",
               RED_MODEL_CONSTRUCTION, "favorites")

    # ② @State / @Published 自持
    _check_red(failures, "StateWrappedSet", f"{FEATURES}/Library/BadgeView.swift",
               RED_STATE, "@State")
    _check_red(failures, "PublishedFavorites", f"{FEATURES}/Library/FeedModel.swift",
               RED_PUBLISHED, "@Published")

    # ③ 路径字符串字面量
    _check_red(failures, "HardcodedFavoritePaths", f"{SOURCES}/JZDomain/FavoritePaths.swift",
               RED_PATH, "Data/RecentPlays.json")

    # ④ 收藏存储类型
    _check_red(failures, "FavoriteStoreType", f"{SOURCES}/JZDomain/Stores/FavoriteStore.swift",
               RED_TYPE, "FavoriteStore")
    _check_red(failures, "FavoriteCacheTypeInApp", f"{APP}/FavoriteCache.swift",
               RED_TYPE_APP, "FavoriteCache")

    # 逃逸：上一行不算
    _check_red(failures, "EscapeOnPreviousLine", f"{FEATURES}/Library/EscapePrev.swift",
               RED_ESCAPE_PREV_LINE, ":6: [G17]")

    # 绿样本
    _check_green(failures, "FavoriteModelPrivateSet", f"{FEATURES}/Library/FavoriteModel.swift",
                 GREEN_MODEL)
    _check_green(failures, "InjectedFavoriteModel", f"{FEATURES}/Player/CoverPane.swift",
                 GREEN_INJECTION)
    _check_green(failures, "LibraryStoreWhitelist",
                 f"{SOURCES}/JZDomain/Library/LibraryStore.swift", GREEN_LIBRARY)
    _check_green(failures, "MigrationPathsDefinition",
                 f"{SOURCES}/JZDomain/MigrationModels.swift", GREEN_MIGRATION_PATHS)
    _check_green(failures, "CommentsIgnored", f"{FEATURES}/Library/FavoriteButton.swift",
                 GREEN_COMMENTS)
    _check_green(failures, "TestsIgnored",
                 "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/FavoriteStoreTests.swift",
                 GREEN_TESTS)
    _check_green(failures, "CustomNamesNotFlagged", f"{FEATURES}/Library/FavoriteButton.swift",
                 GREEN_CUSTOM_NAMES)
    _check_green(failures, "EscapeOnSameLine", f"{FEATURES}/Library/Escape.swift", GREEN_ESCAPE)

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
        print("❌ G17 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G17 考试全过（收藏集合属性 / @State·@Published / 硬编码路径 / 自建收藏类型 "
          "红；只读投影·模型注入·LibraryStore·MigrationPaths·注释·Tests·同名自定义 绿；"
          "同行逃逸绿、上一行仍红；空仓库/缺目录/根不存在与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
