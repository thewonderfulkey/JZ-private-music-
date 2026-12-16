"""离线检查 ios-v3 手写 pbxproj：没有 Xcode 的机器上先把结构错误判掉。

判什么：
  ① 括号平衡、被引用对象都定义了、定义都被引用了；
  ② 每个 native target 的必填字段齐；
  ③ build phase 都挂到了 target；build file 的 fileRef / productRef 都存在；
  ④ 本地 Swift 包相对路径存在且带 Package.swift；product 依赖名与包内 products 对得上；
  ⑤ Widget appex 被 App 的 Embed 阶段嵌入、Widget target 被 App 依赖；
  ⑥ Info.plist 能解析且版本引用单一源（Version.xcconfig），pbxproj 里不写死版本号；
  ⑦ 引用的源码/plist/资源文件真实存在；目录里的 .swift 都挂了编译；
  ⑧ 未加引号的 `path = ...;` 只允许 `[A-Za-z0-9_./-]`（`+`/空格等必须加双引号，否则 Xcode 旧式 plist 解析失败）。

用法：python tools/ios/check_pbxproj_v3.py [--root .]
退出码 0 = 通过。
"""
from __future__ import annotations

import argparse
import plistlib
import re
import sys
from pathlib import Path

IDS = r"\b([A-Z][0-9A-F]{23})\b"
DEF_RE = re.compile(r"^\t\t([A-Z][0-9A-F]{23})(?: /\*[^*]*\*/)? = \{", re.M)
PRODUCT = "com.jz.musichelper"


def parse(root: Path) -> tuple[str, list[str]]:
    pbx_path = root / "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
    if not pbx_path.is_file():
        return "", [f"找不到 {pbx_path}"]
    src = pbx_path.read_text(encoding="utf-8")
    problems: list[str] = []

    for open_ch, close_ch in (("{", "}"), ("(", ")")):
        if src.count(open_ch) != src.count(close_ch):
            problems.append(f"括号不平衡：{open_ch}{src.count(open_ch)} vs {close_ch}{src.count(close_ch)}")

    defined = set(DEF_RE.findall(src))
    referenced = set(re.findall(IDS, src))
    missing = sorted(referenced - defined)
    if missing:
        problems.append("被引用但没有定义的对象：" + ", ".join(missing))
    unused = sorted(defined - referenced)
    if unused:
        problems.append("定义了但没人引用（多半是漏挂）：" + ", ".join(unused))

    targets = re.findall(
        r"([A-Z][0-9A-F]{23}) /\* ([^*]+) \*/ = \{\s*\n\s*isa = PBXNativeTarget;(.*?)\n\t\t\};", src, flags=re.S)
    if not targets:
        problems.append("一个 PBXNativeTarget 都没找到")
    target_ids = {tid: name for tid, name, _ in targets}

    for tid, name, body in targets:
        for field in ("buildConfigurationList", "buildPhases", "productReference", "productType"):
            if field not in body:
                problems.append(f"target {name} 缺字段 {field}")
        for ref in re.findall(IDS, body):
            if ref not in defined:
                problems.append(f"target {name} 的 {ref} 未定义")

    phases = set(re.findall(
        r"([A-Z][0-9A-F]{23}) /\* [^*]* \*/ = \{\s*\n\s*isa = PBX(?:Sources|Frameworks|Resources|CopyFiles)BuildPhase;",
        src))
    in_targets: set[str] = set()
    for _, _, body in targets:
        in_targets.update(re.findall(IDS, body))
    orphan = sorted(phases - in_targets - {tid for tid in target_ids})
    if orphan:
        problems.append("build phase 没挂到任何 target：" + ", ".join(orphan))

    build_files = re.findall(
        r"([A-Z][0-9A-F]{23}) /\* [^*]* \*/ = \{isa = PBXBuildFile;(.*?)\};", src)
    for bid, body in build_files:
        refs = re.findall(IDS, body)
        if not refs:
            problems.append(f"build file {bid} 没有 fileRef/productRef")
        for ref in refs:
            if ref not in defined:
                problems.append(f"build file {bid} 引用的 {ref} 未定义")

    packages = re.findall(r"relativePath = ([^;]+);", src)
    for rel in packages:
        pkg_dir = root / "ios-v3" / rel.strip().strip('"')
        if not (pkg_dir / "Package.swift").is_file():
            problems.append(f"本地包不存在或缺 Package.swift：{pkg_dir}")
        else:
            text = (pkg_dir / "Package.swift").read_text(encoding="utf-8")
            for product in re.findall(r"\.library\(name: \"([^\"]+)\"", text):
                if f"productName = {product};" not in src:
                    problems.append(f"包 product {product} 没被工程引用（包 {rel}）")

    for product in product_dependencies(src):
        matches = list((root / "ios-v3/Packages").glob("*/Package.swift"))
        found = False
        for path in matches:
            if f"name: \"{product}\"" in path.read_text(encoding="utf-8"):
                found = True
        if not found:
            problems.append(f"product 依赖 {product} 在任何本地包里都找不到")

    for pid, body in re.findall(
            r"([A-Z][0-9A-F]{23}) /\* [^*]* \*/ = \{\s*\n\s*isa = XCLocalSwiftPackageReference;(.*?)\n\t\t\};",
            src, flags=re.S):
        rel = re.search(r"relativePath = ([^;]+);", body)
        if not rel:
            problems.append(f"本地包引用 {pid} 缺 relativePath")
            continue
        pkg_dir = root / "ios-v3" / rel.group(1).strip().strip('"')
        if not (pkg_dir / "Package.swift").is_file():
            problems.append(f"本地包不存在或缺 Package.swift：{pkg_dir}")

    embed = re.search(
        r"[A-Z][0-9A-F]{23} /\* Embed Foundation Extensions \*/ = \{\s*\n\s*isa = PBXCopyFilesBuildPhase;(.*?)\n\t\t\};",
        src, flags=re.S)
    if not embed:
        problems.append("App 缺少 Embed Foundation Extensions 拷贝阶段（Widget 不会被嵌入）")
    elif ".appex" not in embed.group(1):
        problems.append("Embed Foundation Extensions 阶段没有 .appex")

    app_body = next((body for _, name, body in targets if name == "JZMusicHelper"), "")
    widget_body = next((body for _, name, body in targets if name == "JZWidgets"), "")
    if "com.apple.product-type.application" not in app_body:
        problems.append("JZMusicHelper 不是 application target")
    if "com.apple.product-type.app-extension" not in widget_body:
        problems.append("JZWidgets 不是 app-extension target")
    uitest_body = next((body for _, name, body in targets if name == "JZMusicHelperUITests"), "")
    if "bundle.ui-testing" not in uitest_body:
        problems.append("JZMusicHelperUITests 不是 ui-testing target")
    if f"{PRODUCT}" not in src:
        problems.append(f"工程没写 bundle id {PRODUCT}")

    problems.extend(check_files(root, src))
    problems.extend(check_versions(root, src))
    problems.extend(check_unquoted_paths(src))
    problems.extend(check_recognizer_resources(root, src))
    return src, problems


def check_unquoted_paths(src: str) -> list[str]:
    """pbxproj 是旧式 plist：未加引号的 path 只允许安全字符集；`+`/空格等会让 Xcode 报
    `missing semicolon in dictionary`（CI run #57 实际踩过：`AppContainer+Discover.swift`）。
    本地检查器必须与 Xcode 解析口径一致：特殊字符路径必须加双引号。"""
    problems: list[str] = []
    pattern = re.compile(r"isa = PBX(?:FileReference|Group|VariantGroup);[^\n]*?\bpath = ([^;]+);")
    for match in pattern.finditer(src):
        raw = match.group(1).strip()
        if raw.startswith('"') and raw.endswith('"'):
            continue
        if not re.fullmatch(r"[A-Za-z0-9_./-]+", raw):
            problems.append(
                f"pbxproj 未加引号的 path 含特殊字符：{raw} —— 旧式 plist 会解析失败"
                "（Xcode: missing semicolon in dictionary）；请写成 path = \"...\" 或改用安全文件名")
    return problems


def product_dependencies(src: str) -> list[str]:
    block = re.search(
        r"/\* Begin XCSwiftPackageProductDependency section \*/(.*?)/\* End XCSwiftPackageProductDependency section \*/",
        src, flags=re.S)
    if not block:
        return []
    return re.findall(r"productName = ([A-Za-z0-9_]+);", block.group(1))


def check_files(root: Path, src: str) -> list[str]:
    problems: list[str] = []
    base = root / "ios-v3"
    required = [
        "App/JZMusicApp.swift", "App/AppDelegate.swift", "App/AppContainer.swift",
        "App/Version.xcconfig", "App/Resources/Info.plist", "App/Resources/Assets.xcassets",
        "Widget/JZWidgets.swift", "Widget/Info.plist",
        "UITests/JZMusicHelperUITests.swift",
        "Packages/JZCoreKit/Package.swift", "Packages/JZMusicUI/Package.swift",
    ]
    for rel in required:
        if not (base / rel).exists():
            problems.append(f"工程引用的文件不存在：ios-v3/{rel}")
    for directory in ("App", "Widget", "UITests"):
        for swift in sorted((base / directory).rglob("*.swift")):
            if swift.name not in src:
                problems.append(f"{swift.relative_to(root)} 没被工程挂上（新增文件必须同步 pbxproj）")
    for plist in ("App/Resources/Info.plist", "Widget/Info.plist"):
        path = base / plist
        if not path.is_file():
            continue
        try:
            data = plistlib.loads(path.read_bytes())
        except Exception as exc:  # noqa: BLE001
            problems.append(f"{plist} 不是合法 plist：{exc}")
            continue
        for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion"):
            if key not in data:
                problems.append(f"{plist} 缺 {key}")
        if data.get("CFBundleShortVersionString") != "$(MARKETING_VERSION)":
            problems.append(f"{plist} 的版本没有引用 $(MARKETING_VERSION)")
        if data.get("CFBundleVersion") != "$(CURRENT_PROJECT_VERSION)":
            problems.append(f"{plist} 的构建号没有引用 $(CURRENT_PROJECT_VERSION)")
    return problems


RECOGNIZER_ASSETS = ("afp_wasm_b64.js", "recognizer.html", "sandbox.bundle.js")


def check_recognizer_resources(root: Path, src: str) -> list[str]:
    """识曲指纹资产必须真进 App 包：三个文件存在、pbxproj 有文件引用、进了 Resources 构建阶段。

    为什么单独查：`Bundle.main.url(forResource: "recognizer", ...)` 缺失时不是编译错误，而是
    运行时回 nil（旧线 `IOS-RECOGNIZE.md` 已踩过）；D-16 降级能兜底，但包缺资产必须在这里先红。
    """
    problems: list[str] = []
    base = root / "ios-v3/App/Resources/Recognizer"
    phase = re.search(r"/\* Begin PBXResourcesBuildPhase section \*/(.*?)/\* End PBXResourcesBuildPhase section \*/",
                      src, flags=re.S)
    phase_text = phase.group(1) if phase else ""
    if "/* Recognizer */ = {" not in src or "path = Recognizer;" not in src:
        problems.append("pbxproj 缺少 Recognizer 资源分组（App/Resources/Recognizer）")
    for name in RECOGNIZER_ASSETS:
        if not (base / name).is_file():
            problems.append(f"缺识曲指纹资产：ios-v3/App/Resources/Recognizer/{name}")
            continue
        if f"/* {name} */" not in src:
            problems.append(f"{name} 没有登记进 pbxproj（PBXFileReference）")
        if f"/* {name} in Resources */" not in src:
            problems.append(f"{name} 没有挂进 pbxproj 的 Resources 构建阶段（Bundle.main 会取不到）")
        if phase_text and f"/* {name} in Resources */" not in phase_text:
            problems.append(f"{name} 不在 App 的 PBXResourcesBuildPhase 里（运行时 Bundle.main 取不到）")
    return problems


def check_versions(root: Path, src: str) -> list[str]:
    problems: list[str] = []
    if re.search(r"MARKETING_VERSION\s*=\s*[0-9]", src):
        problems.append("pbxproj 里写死了 MARKETING_VERSION（版本号必须只在 Version.xcconfig）")
    if re.search(r"CURRENT_PROJECT_VERSION\s*=\s*[0-9]", src):
        problems.append("pbxproj 里写死了 CURRENT_PROJECT_VERSION（构建号必须只在 Version.xcconfig）")
    xcconfig = root / "ios-v3/App/Version.xcconfig"
    if xcconfig.is_file():
        text = xcconfig.read_text(encoding="utf-8")
        for key in ("MARKETING_VERSION", "CURRENT_PROJECT_VERSION"):
            if not re.search(rf"^{key}\s*=\s*\S+", text, flags=re.M):
                problems.append(f"Version.xcconfig 缺 {key}")
    return problems


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    args = parser.parse_args()
    root = Path(args.root).resolve()
    _, problems = parse(root)
    if problems:
        print("❌ pbxproj 检查未通过：")
        for problem in problems:
            print("  -", problem)
        return 1
    src, _ = parse(root)
    count = len(re.findall(IDS, src))
    targets = re.findall(r"isa = PBXNativeTarget;", src)
    print(f"✅ pbxproj 检查通过：{len(set(re.findall(IDS, src)))} 个对象，{len(targets)} 个 target")
    return 0


if __name__ == "__main__":
    sys.exit(main())
