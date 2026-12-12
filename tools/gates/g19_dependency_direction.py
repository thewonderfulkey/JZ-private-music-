"""G19 依赖方向（NFR-ARCH-002/005；架构 §2.1 / ADR-16）。

为什么需要这道闸（证据）：2026-12-13 M0 的 A-1 演练（CI run #8，日志 build/a1-*.log）：
  · 对照实验：故意写类型错误 → 构建失败（证明构建确实重编译）；
  · `JZFeatures` 里 `import JZNetwork`（未声明依赖）→ **Xcode 打包构建编译通过**；
  · Widget 里 `import JZUI`（跨包未声明 product）→ **编译通过**；
  · `JZAudio` 里 `import JZNetwork`（同包兄弟）→ **编译通过**。
本机 SwiftPM（`swift build`）对同样三种写法都报 `no such module`。也就是说：
**Xcode 的打包构建设置了过宽的模块搜索路径，SwiftPM 的依赖图在打包链路上不生效。**
D1 的"编译器强制"只在 SwiftPM CLI 下成立；打包链路上必须靠这道闸。

口径（可执行的那一句）：
  ① 解析 `ios-v3/Packages/*/Package.swift`：包级 `.package(path:)`、`.target(name:dependencies:)`、
     `.library(name:targets:)`；
  ② 每个 target 的允许模块 = 它的 string 依赖（同包 target）+ `.product(...)` 依赖的 product 名；
  ③ 扫 Sources/<target>/**/*.swift 的 `import`：**只要 import 的是本仓库的模块名**
     （= 任一 target 名或任一 product 名），就必须在允许模块里，否则红；
  ④ `.product(name: "X", package: "P")` 里的包 P 必须在包级 dependencies 里声明过，否则红
     （2026-12-13 真实踩过：JZMusicUI 直接写 "JZCore" 字符串，缺少 `.package(path:)`）。

不查什么：系统框架（SwiftUI/UIKit/AVFoundation…）不在本闸范围 —— 视图层的系统框架禁令归 G02，
系统框架本身任何 target 都能 import，编译器和闸都只能按层禁。

逃逸标记：`// gate-g19-ok`（必须与 import 同一行；例如 App/Widget 这类非包 target 需要 import
实现层时，由它们自己的白名单文件承担，不在本闸扫描范围）。

用法：python tools/gates/g19_dependency_direction.py --root <repo>
退出码：0 绿 / 1 红 / 2 无法执行（解析不到任何包/目标时不许静默绿）。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import GateError, ScanResult, Violation, main_gate, read_text

GATE_ID = "G19"
TITLE = "依赖方向"

PACKAGES_DIR = "ios-v3/Packages"
BLOCK = re.compile(r"\.(?:target|testTarget)\s*\(", re.M)
LIBRARY = re.compile(r"\.library\s*\(\s*name\s*:\s*\"([^\"]+)\"", re.S)
PACKAGE_DEP = re.compile(r"\.package\s*\(\s*path\s*:\s*\"([^\"]+)\"", re.S)
PRODUCT_DEP = re.compile(r"\.product\s*\(\s*name\s*:\s*\"([^\"]+)\"\s*,\s*package\s*:\s*\"([^\"]+)\"\s*\)", re.S)
IMPORT = re.compile(r"^[ \t]*(?:@testable[ \t]+)?import[ \t]+([A-Za-z_][A-Za-z0-9_]*)", re.M)


def _balanced(text: str, start: int, open_ch: str = "(", close_ch: str = ")") -> str:
    """从 text[start] == open_ch 开始，返回括号内内容（不含最外层括号）。"""
    depth = 0
    for index in range(start, len(text)):
        char = text[index]
        if char == open_ch:
            depth += 1
        elif char == close_ch:
            depth -= 1
            if depth == 0:
                return text[start + 1:index]
    raise GateError(f"括号不平衡（位置 {start}）")


def _target_blocks(manifest: str) -> list[str]:
    blocks = []
    for match in BLOCK.finditer(manifest):
        paren = manifest.find("(", match.start())
        blocks.append(_balanced(manifest, paren))
    return blocks


def _target_name(block: str) -> str | None:
    match = re.search(r"name\s*:\s*\"([^\"]+)\"", block)
    return match.group(1) if match else None


def _target_dependencies(block: str) -> tuple[list[str], list[tuple[str, str]]]:
    """返回 (同包 target 名列表, [(product, package)] 列表)。"""
    local: list[str] = []
    products: list[tuple[str, str]] = []
    marker = block.find("dependencies:")
    if marker < 0:
        return local, products
    bracket = block.find("[", marker)
    if bracket < 0:
        return local, products
    spec = _balanced(block, bracket, "[", "]")
    products = PRODUCT_DEP.findall(spec)
    clean = PRODUCT_DEP.sub("", spec)
    for item in re.findall(r"\"([A-Za-z0-9_]+)\"", clean):
        local.append(item)
    return local, products


class Target:
    def __init__(self, name: str, package_dir: str, package_identity: str,
                 local_deps: list[str], product_deps: list[tuple[str, str]]):
        self.name = name
        self.package_dir = package_dir
        self.package_identity = package_identity
        self.local_deps = local_deps
        self.product_deps = product_deps

    @property
    def allowed_modules(self) -> set[str]:
        return set(self.local_deps) | {name for name, _package in self.product_deps}


def parse_packages(root: Path) -> tuple[dict[str, Target], dict[str, str], dict[str, set[str]]]:
    targets: dict[str, Target] = {}
    products: dict[str, str] = {}
    package_deps: dict[str, set[str]] = {}
    packages_root = root / PACKAGES_DIR
    if not packages_root.is_dir():
        raise GateError(f"找不到 {PACKAGES_DIR}（没有包就不能判依赖方向）")
    manifests = sorted(packages_root.glob("*/Package.swift"))
    if not manifests:
        raise GateError(f"{PACKAGES_DIR} 下没有 Package.swift")
    for manifest_path in manifests:
        package_dir = manifest_path.parent.name
        identity = package_dir.lower()
        text = read_text(manifest_path)
        declared = {Path(dep).name for dep in PACKAGE_DEP.findall(text)}
        package_deps[identity] = declared
        for product in LIBRARY.findall(text):
            products[product] = identity
        for block in _target_blocks(text):
            name = _target_name(block)
            if not name:
                continue
            local, product_deps = _target_dependencies(block)
            targets[name] = Target(name, package_dir, identity, local, product_deps)
    if not targets:
        raise GateError("解析不到任何 SwiftPM target（Package.swift 写法超出本闸口径）")
    return targets, products, package_deps


def scan(root: Path, _opts=None) -> ScanResult:
    targets, products, package_deps = parse_packages(root)
    local_modules = set(targets) | set(products)
    violations: list[Violation] = []

    for target in targets.values():
        declared_packages = package_deps.get(target.package_identity, set())
        for product, package in target.product_deps:
            if not any(entry.lower() == package.lower() for entry in declared_packages):
                violations.append(Violation(
                    path=f"{PACKAGES_DIR}/{target.package_dir}/Package.swift",
                    line=1, rule=GATE_ID,
                    message=(f"target {target.name} 依赖 product {product}（包 {package}），"
                             f"但包级 dependencies 里没有 .package(path: \"../{package}\")"),
                ))

        sources = root / PACKAGES_DIR / target.package_dir / "Sources" / target.name
        if not sources.is_dir():
            continue
        allowed = target.allowed_modules
        for swift in sorted(sources.rglob("*.swift")):
            text = read_text(swift)
            for lineno, raw in enumerate(text.splitlines(), 1):
                if "gate-g19-ok" in raw:
                    continue
                match = IMPORT.match(raw)
                if not match:
                    continue
                module = match.group(1)
                if module not in local_modules or module == target.name:
                    continue
                if module in allowed:
                    continue
                violations.append(Violation(
                    path=str(swift.relative_to(root)), line=lineno, rule=GATE_ID,
                    message=(f"target {target.name} 没有声明对模块 {module} 的依赖"
                             f"（允许：{', '.join(sorted(allowed)) or '无'}）—— "
                             "Xcode 打包构建不会拦这种 import，必须靠本闸"),
                ))
    return ScanResult(violations, f"{len(targets)} 个 target / {len(products)} 个 product")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
