"""给手写工程加一个 UI Test target（JZMusicHelperUITests）。

为什么需要：CI 的模拟器上没人能点，只有 XCUITest 能「走一遍五个 Tab 并截图」。
加 target 要同时改 9 处，少一处 xcodebuild 就报含糊的错（"Cycle inside" / "target has no product"）。

用法（仓库根目录）：python tools/ios/add_uitest_target.py
幂等：已有这个 target 就退出。先备份 project.pbxproj。
"""
from __future__ import annotations

import re
import shutil
import sys
import time
from pathlib import Path

PBX = Path("ios/JZMusicHelper.xcodeproj/project.pbxproj")
TEST_DIR = "JZMusicHelperUITests"
TEST_FILE = "JZMusicHelperUITests.swift"

ID: dict[str, str] = {}
USED: set[str] = set()


def alloc(src: str, prefix: str) -> str:
    """在 prefix 下找一个没被占用的 24 位 ID（prefix + 21 个 0 + 2 位十六进制）。"""
    for i in range(1, 256):
        cand = prefix + "0" * 21 + f"{i:02X}"
        if cand not in src and cand not in USED:
            USED.add(cand)
            return cand
    raise SystemExit(f"{prefix} 下没有空闲 ID 了")
BUNDLE_ID = "com.jz.musichelper.uitests"


def build_settings(debug: bool) -> str:
    return f"""			buildSettings = {{
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1,2";
				TEST_TARGET_NAME = JZMusicHelper;
			}};
			name = {"Debug" if debug else "Release"};"""


def main() -> int:
    if not PBX.exists():
        print(f"找不到 {PBX}")
        return 1
    src = PBX.read_text(encoding="utf-8")

    if re.search(r"/\* JZMusicHelperUITests \*/ = \{\s*\n\s*isa = PBXNativeTarget;", src):
        print("JZMusicHelperUITests target 已存在，无需改动")
        return 0

    ID.update({
        "target": alloc(src, "D"),
        "product_ref": alloc(src, "F"),
        "swift_ref": alloc(src, "F"),
        "group": alloc(src, "G"),
        "sources_phase": alloc(src, "E"),
        "frameworks_phase": alloc(src, "E"),
        "config_list": alloc(src, "C"),
        "config_debug": alloc(src, "C"),
        "config_release": alloc(src, "C"),
        "swift_build": alloc(src, "B"),
        "proxy": alloc(src, "P"),
        "dependency": alloc(src, "T"),
    })
    print("分配 ID：", ", ".join(f"{k}={v[-2:]}" for k, v in ID.items()))

    backup = PBX.with_suffix(f".pbxproj.bak-{time.strftime('%Y%m%d-%H%M%S')}")
    shutil.copy(PBX, backup)
    print(f"备份：{backup}")

    # 1) PBXBuildFile
    src = src.replace(
        "/* End PBXBuildFile section */",
        f"""\t\t{ID['swift_build']} /* {TEST_FILE} in Sources */ = {{isa = PBXBuildFile; fileRef = {ID['swift_ref']} /* {TEST_FILE} */; }};
/* End PBXBuildFile section */""",
        1,
    )

    # 2) PBXFileReference
    src = src.replace(
        "/* End PBXFileReference section */",
        f"""\t\t{ID['swift_ref']} /* {TEST_FILE} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {TEST_FILE}; sourceTree = "<group>"; }};
\t\t{ID['product_ref']} /* JZMusicHelperUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = JZMusicHelperUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */""",
        1,
    )

    # 3) PBXGroup（测试目录）
    src = src.replace(
        "/* End PBXGroup section */",
        f"""\t\t{ID['group']} /* {TEST_DIR} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{ID['swift_ref']} /* {TEST_FILE} */,
\t\t\t);
\t\t\tpath = {TEST_DIR};
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */""",
        1,
    )

    # 4) PBXNativeTarget
    src = src.replace(
        "/* End PBXNativeTarget section */",
        f"""\t\t{ID['target']} /* JZMusicHelperUITests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {ID['config_list']} /* Build configuration list for PBXNativeTarget "JZMusicHelperUITests" */;
\t\t\tbuildPhases = (
\t\t\t\t{ID['sources_phase']} /* Sources */,
\t\t\t\t{ID['frameworks_phase']} /* Frameworks */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{ID['dependency']} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = JZMusicHelperUITests;
\t\t\tproductName = JZMusicHelperUITests;
\t\t\tproductReference = {ID['product_ref']} /* JZMusicHelperUITests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.ui-testing";
\t\t}};
/* End PBXNativeTarget section */""",
        1,
    )

    # 5) PBXSourcesBuildPhase
    src = src.replace(
        "/* End PBXSourcesBuildPhase section */",
        f"""\t\t{ID['sources_phase']} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{ID['swift_build']} /* {TEST_FILE} in Sources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */""",
        1,
    )

    # 6) PBXFrameworksBuildPhase
    src = src.replace(
        "/* End PBXFrameworksBuildPhase section */",
        f"""\t\t{ID['frameworks_phase']} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */""",
        1,
    )

    # 7) PBXTargetDependency + PBXContainerItemProxy（依赖 app target）
    src = src.replace(
        "/* End PBXTargetDependency section */",
        f"""\t\t{ID['dependency']} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = D00000000000000000000001 /* JZMusicHelper */;
\t\t\ttargetProxy = {ID['proxy']} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */""",
        1,
    )
    src = src.replace(
        "/* End PBXContainerItemProxy section */",
        f"""\t\t{ID['proxy']} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = A00000000000000000000001 /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = D00000000000000000000001;
\t\t\tremoteInfo = JZMusicHelper;
\t\t}};
/* End PBXContainerItemProxy section */""",
        1,
    )

    # 8) XCBuildConfiguration
    src = src.replace(
        "/* End XCBuildConfiguration section */",
        f"""\t\t{ID['config_debug']} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
{build_settings(True)}
\t\t}};
\t\t{ID['config_release']} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
{build_settings(False)}
\t\t}};
/* End XCBuildConfiguration section */""",
        1,
    )

    # 9) XCConfigurationList
    src = src.replace(
        "/* End XCConfigurationList section */",
        f"""\t\t{ID['config_list']} /* Build configuration list for PBXNativeTarget "JZMusicHelperUITests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{ID['config_debug']} /* Debug */,
\t\t\t\t{ID['config_release']} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */""",
        1,
    )

    # 10) 项目 targets 列表 + TargetAttributes
    src = src.replace(
        "\t\t\t\tD00000000000000000000002 /* JZWidgets */,\n\t\t\t);",
        f"\t\t\t\tD00000000000000000000002 /* JZWidgets */,\n\t\t\t\t{ID['target']} /* JZMusicHelperUITests */,\n\t\t\t);",
        1,
    )
    src = src.replace(
        "\t\t\t\t\tD00000000000000000000002 = {\n\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;\n\t\t\t\t\t};",
        f"\t\t\t\t\tD00000000000000000000002 = {{\n\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;\n\t\t\t\t\t}};\n\t\t\t\t\t{ID['target']} = {{\n\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;\n\t\t\t\t\t\tTestTargetID = D00000000000000000000001;\n\t\t\t\t\t}};",
        1,
    )

    # 11) 测试目录挂到 mainGroup（否则文件不在工程里）
    src = src.replace(
        "\t\t\t\tG00000000000000000000008 /* JZWidgets */,",
        f"\t\t\t\tG00000000000000000000008 /* JZWidgets */,\n\t\t\t\t{ID['group']} /* {TEST_DIR} */,",
        1,
    )

    PBX.write_text(src, encoding="utf-8")

    # 自检：必须出现的标记
    checks = [
        "isa = PBXNativeTarget;",
        "JZMusicHelperUITests */ = {",
        "com.apple.product-type.bundle.ui-testing",
        "TEST_TARGET_NAME = JZMusicHelper;",
        f"{ID['target']} /* JZMusicHelperUITests */,",  # 在 targets 列表里
    ]
    missing = [c for c in checks if c not in src]
    if missing:
        print("❌ 自检失败，缺：")
        for m in missing:
            print("   ·", m)
        return 1

    print("✅ 已加 JZMusicHelperUITests target")
    print("   product = com.apple.product-type.bundle.ui-testing")
    print("   TEST_TARGET_NAME = JZMusicHelper")
    return 0


if __name__ == "__main__":
    sys.exit(main())
