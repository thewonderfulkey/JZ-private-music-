#!/bin/bash
# A-1 依赖方向演练（带对照实验，架构文档 §1.3 A-1 / ADR-15）。
#
# 为什么要有对照：本机 SwiftPM（swift build）会拦"未声明依赖的 import"（no such module），
# 但 Xcode 的打包构建是另一套构建系统。2026-12-13 第一次演练出现"import JZNetwork
# 竟然编译通过"，无法区分是 (a) 构建系统没重编译，还是 (b) Xcode 不拦 —— 
# 所以先做对照：故意写一个类型错误，构建**必须**失败；对照不通过，后面的结论一律不算数。
#
# 五步（每步都落日志到 build/a1-*.log，CI 会一起上传）：
#   A 对照：语法/类型错误 → 构建必须失败（证明改动能进构建）
#   B 跨包：JZFeatures 里 import JZNetwork（实现层在另一个包，未声明依赖）→ 应失败
#   C 跨包：Widget 里 import JZUI（跨包 product，未声明依赖）→ 应失败
#   D 闸：JZFeatures 里 import AVFoundation → G02 必须红（系统框架靠闸）
#   E 记录（不计入退出码）：JZMusicAdapters 里 JZAudio import 同包兄弟 JZNetwork
#     → 用来给 ADR-16 留证据（Xcode 打包构建对同包兄弟 import 的真实行为）
#
# 用法：bash tools/dev/a1_dependency_drill.sh <simulator-udid>
# 退出码 0 = 四步都符合预期；1 = 有一步不符合（日志留在 build/a1-*.log）。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
DEV="${1:-}"
if [ -z "$DEV" ]; then
    echo "✘ 用法：a1_dependency_drill.sh <simulator-udid>"
    exit 1
fi
mkdir -p build

FEATURE_FILE="ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"
CONTROL_FILE="ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/PlaceholderScreen.swift"
WIDGET_FILE="ios-v3/Widget/JZWidgets.swift"

build_once() {
    local log="$1"
    set +e
    xcodebuild build \
        -project ios-v3/JZMusicHelper.xcodeproj \
        -scheme JZMusicHelper \
        -destination "platform=iOS Simulator,id=$DEV" \
        -derivedDataPath build/DerivedData \
        CODE_SIGNING_ALLOWED=NO \
        > "$log" 2>&1
    BUILD_EXIT=$?
    set -e
    return 0
}

FAIL=0
report() {
    echo "$1"
}

# ---------- A 对照：写入类型错误，构建必须失败 ----------
CONTROL_BACKUP="$(mktemp)"
cp "$CONTROL_FILE" "$CONTROL_BACKUP"
{
    cat "$CONTROL_BACKUP"
    echo ""
    echo "private let a1ControlBroken: Int = \"这不是 Int\""
} > "$CONTROL_FILE"
build_once build/a1-control.log
cp "$CONTROL_BACKUP" "$CONTROL_FILE"
rm -f "$CONTROL_BACKUP"
if [ "$BUILD_EXIT" -eq 0 ]; then
    report "✘ A 对照失败：写了类型错误的文件竟然编译通过 → 构建系统没重编译，B/C 的结论无效"
    report "  （看 build/a1-control.log；说明 DerivedData 或文件监听有问题）"
    exit 1
fi
report "✔ A 对照：故意写类型错误 → 构建失败（改动能进构建）"

# ---------- B 同包：JZFeatures import 同包兄弟 target JZNetwork ----------
B_BACKUP="$(mktemp)"
cp "$FEATURE_FILE" "$B_BACKUP"
{ echo "import JZNetwork"; cat "$B_BACKUP"; } > "$FEATURE_FILE"
build_once build/a1-same-package.log
cp "$B_BACKUP" "$FEATURE_FILE"
rm -f "$B_BACKUP"
if [ "$BUILD_EXIT" -eq 0 ]; then
    report "✘ B 跨包：JZFeatures 里 import JZNetwork 编译通过 —— 包边界没生效（ADR-16 的前提不成立）"
    report "  → 跨包边界也不可信，所有依赖边界都只能靠 G02 闸兜（见 build/a1-cross-package.log）"
    FAIL=1
else
    report "✔ B 跨包：JZFeatures import JZNetwork → 构建失败（包边界生效）"
fi

# ---------- C 跨包：Widget import 未声明的 product JZUI ----------
C_BACKUP="$(mktemp)"
cp "$WIDGET_FILE" "$C_BACKUP"
{ echo "import JZUI"; cat "$C_BACKUP"; } > "$WIDGET_FILE"
build_once build/a1-cross-package.log
cp "$C_BACKUP" "$WIDGET_FILE"
rm -f "$C_BACKUP"
if [ "$BUILD_EXIT" -eq 0 ]; then
    report "✘ C 跨包：Widget 里 import JZUI 编译通过 —— Xcode 打包构建不拦跨包未声明 product 的 import"
    report "  → 所有依赖边界都只能靠 G02 闸兜（见 build/a1-cross-package.log）"
    FAIL=1
else
    report "✔ C 跨包：Widget import JZUI → 构建失败（包级边界生效）"
fi

# ---------- E 记录：同包兄弟 import（给 ADR-16 留证据，不计退出码）----------
ADAPTER_FILE="ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/AudioPortLive.swift"
E_BACKUP="$(mktemp)"
cp "$ADAPTER_FILE" "$E_BACKUP"
{ echo "import JZNetwork"; cat "$E_BACKUP"; } > "$ADAPTER_FILE"
build_once build/a1-same-package-adapters.log
cp "$E_BACKUP" "$ADAPTER_FILE"
rm -f "$E_BACKUP"
if [ "$BUILD_EXIT" -eq 0 ]; then
    report "· E 记录：同包兄弟 import（JZAudio → JZNetwork）在 Xcode 打包构建里**通过**（ADR-16 的依据）"
else
    report "· E 记录：同包兄弟 import（JZAudio → JZNetwork）在 Xcode 打包构建里**被拦**"
fi

# ---------- D 闸：JZFeatures import AVFoundation → G02 红 ----------
D_BACKUP="$(mktemp)"
cp "$CONTROL_FILE" "$D_BACKUP"
{ echo "import AVFoundation"; cat "$D_BACKUP"; } > "$CONTROL_FILE"
set +e
python3 tools/gates/g02_view_layer_apis.py > build/a1-g02.log 2>&1
G02_EXIT=$?
set -e
cp "$D_BACKUP" "$CONTROL_FILE"
rm -f "$D_BACKUP"
if [ "$G02_EXIT" -eq 0 ]; then
    report "✘ D 闸：JZFeatures 里 import AVFoundation，G02 竟然绿了"
    FAIL=1
else
    report "✔ D 闸：JZFeatures import AVFoundation → G02 红"
fi

if [ "$FAIL" -eq 0 ]; then
    report "✅ A-1 演练通过"
    exit 0
fi
report "❌ A-1 演练与架构文档口径不一致（日志：build/a1-*.log）"
exit 1
