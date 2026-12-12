"""G19 的考试：违规样本必须红、合规样本必须绿。

红样本：
  ① 同包兄弟 target 未声明依赖却 import → 红
  ② 跨包 product 未在 target 依赖里声明 → 红
  ③ `.product(name:package:)` 用了没在包级 dependencies 声明的包 → 红
  ④ 没逃逸标记的违规 → 红；同一行写 `// gate-g19-ok` → 绿
绿样本：
  ⑤ 声明的同包 target / 跨包 product → 绿
  ⑥ 系统框架（SwiftUI/UIKit/AVFoundation）→ 绿（系统框架归 G02，不归本闸）
  ⑦ Tests 目录里 `@testable import` → 绿（只扫 Sources）
  ⑧ 空仓库（没有包）→ 闸无法执行（exit 2），不许静默绿
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).with_name("g19_dependency_direction.py")


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _run(root: Path, *extra: str) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root), *extra],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


CORE_MANIFEST = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "CoreKit",
    products: [.library(name: "Core", targets: ["Core"])],
    targets: [.target(name: "Core")]
)
"""

UI_MANIFEST = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "UIKit2",
    products: [.library(name: "UI", targets: ["UI"])],
    dependencies: [.package(path: "../CoreKit")],
    targets: [
        .target(name: "UI", dependencies: [.product(name: "Core", package: "CoreKit")]),
    ]
)
"""


def _tree(root: Path, ui_manifest: str = UI_MANIFEST, ui_source: str = "import Core\n") -> None:
    _write(root, "ios-v3/Packages/CoreKit/Package.swift", CORE_MANIFEST)
    _write(root, "ios-v3/Packages/CoreKit/Sources/Core/Core.swift", "public struct CoreThing {}\n")
    _write(root, "ios-v3/Packages/UIKit2/Package.swift", ui_manifest)
    _write(root, "ios-v3/Packages/UIKit2/Sources/UI/UI.swift", ui_source)


def main() -> int:
    failures: list[str] = []

    # ⑤ 合规：同包 target + 跨包 product 都声明了 → 绿
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        _tree(root)
        _write(root, "ios-v3/Packages/UIKit2/Sources/UI/Inner.swift",
               "import Foundation\nimport Core\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"⑤ 合规树应绿：exit={code}\n{out[:800]}")

    # ① 同包兄弟未声明 → 红
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        _tree(root)
        sibling = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "UIKit2",
    products: [.library(name: "UI", targets: ["UI"])],
    dependencies: [.package(path: "../CoreKit")],
    targets: [
        .target(name: "UI", dependencies: [.product(name: "Core", package: "CoreKit")]),
        .target(name: "Secret")
    ]
)
"""
        _write(root, "ios-v3/Packages/UIKit2/Package.swift", sibling)
        _write(root, "ios-v3/Packages/UIKit2/Sources/Secret/Secret.swift", "public struct SecretThing {}\n")
        _write(root, "ios-v3/Packages/UIKit2/Sources/UI/UI.swift", "import Secret\n")
        code, out = _run(root)
        if code != 1 or "Secret" not in out:
            failures.append(f"① 同包兄弟未声明应红：exit={code}\n{out[:800]}")

    # ② 跨包 product 未声明 → 红
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        no_dep = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "UIKit2",
    products: [.library(name: "UI", targets: ["UI"])],
    dependencies: [.package(path: "../CoreKit")],
    targets: [.target(name: "UI")]
)
"""
        _tree(root, ui_manifest=no_dep, ui_source="import Core\n")
        code, out = _run(root)
        if code != 1 or "Core" not in out:
            failures.append(f"② 跨包 product 未声明应红：exit={code}\n{out[:800]}")

    # ③ product 依赖的包没在包级 dependencies 声明 → 红
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        missing_package = """// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "UIKit2",
    products: [.library(name: "UI", targets: ["UI"])],
    targets: [
        .target(name: "UI", dependencies: [.product(name: "Core", package: "CoreKit")]),
    ]
)
"""
        _tree(root, ui_manifest=missing_package, ui_source="import Core\n")
        code, out = _run(root)
        if code != 1 or "package" not in out.lower():
            failures.append(f"③ 缺包级依赖应红：exit={code}\n{out[:800]}")

    # ④ 逃逸标记：同一行写 gate-g19-ok → 绿
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        _tree(root, ui_source="import AVFoundation\n// gate-g19-ok 不是违规：系统框架不在本闸\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"④ 系统框架 import 应绿：exit={code}\n{out[:800]}")
        _write(root, "ios-v3/Packages/UIKit2/Sources/UI/Bad.swift", "import Core  // gate-g19-ok\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"④ 同行逃逸标记应绿：exit={code}\n{out[:800]}")
        _write(root, "ios-v3/Packages/UIKit2/Sources/UI/Bad.swift", "import Core\n")
        code, out = _run(root)
        if code != 0:
            failures.append("④ 恢复合规后应绿（前面的样本污染了状态）")

    # ⑦ Tests 里的 @testable import 不扫 → 绿
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        _tree(root)
        _write(root, "ios-v3/Packages/UIKit2/Tests/UITests/UITests.swift",
               "@testable import Secret\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"⑦ Tests 目录不扫：exit={code}\n{out[:800]}")

    # ⑧ 没有包 → 无法执行（exit 2），不许静默绿
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        code, out = _run(root)
        if code != 2:
            failures.append(f"⑧ 空仓库应 exit 2（无法执行），实际 {code}\n{out[:800]}")

    if failures:
        print("❌ G19 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1
    print("✅ G19 考试全过（声明齐全绿 / 同包兄弟未声明红 / 跨包 product 未声明红 / "
          "缺包级依赖红 / 同行逃逸绿 / 系统框架绿 / Tests 不扫绿 / 空仓库 exit2）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
