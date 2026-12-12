#!/bin/bash
# A-1 依赖方向演练：在 JZFeatures 里 import JZNetwork / import AVFoundation 必须红。
#
# 两层防线（架构文档 §1.3 A-1 / §11.1）：
#   · 本地包之间的依赖由编译器挡：JZFeatures 不依赖 JZNetwork → import 必失败。
#   · 系统框架（AVFoundation/UIKit/WebKit）编译器挡不住 → 由 G02 闸挡。
#
# 用法（CI 的 simulator job，仓库根目录）：
#   bash tools/dev/a1_dependency_drill.sh <模拟器 udid>
# 退出码 0 = 两种越界都被判红（演练成立）。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
DEV="${1:-}"
if [ -z "$DEV" ]; then
    echo "✘ 用法：a1_dependency_drill.sh <simulator-udid>"
    exit 1
fi

TARGET="ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"
BACKUP="$(mktemp)"
cp "$TARGET" "$BACKUP"
restore() {
    cp "$BACKUP" "$TARGET"
    rm -f "$BACKUP"
}
trap restore EXIT

build_log="$(mktemp)"

fail() {
    echo "✘ $1"
    exit 1
}

# ---- 演练 1：Features 里 import JZNetwork → 编译必须失败 ----
{
    echo "import JZNetwork"
    cat "$BACKUP"
} > "$TARGET"

set +e
xcodebuild build \
    -project ios-v3/JZMusicHelper.xcodeproj \
    -scheme JZMusicHelper \
    -destination "platform=iOS Simulator,id=$DEV" \
    -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO \
    > "$build_log" 2>&1
network_exit=$?
set -e
restore
trap - EXIT

if [ "$network_exit" -eq 0 ]; then
    fail "在 JZFeatures 里 import JZNetwork 竟然编译通过了 —— 依赖方向没被编译器挡住"
fi
if ! grep -qE "No such module 'JZNetwork'|no such module 'JZNetwork'" "$build_log"; then
    echo "（编译确实失败了，但不是'找不到模块'，日志尾巴：）"
    tail -30 "$build_log"
    fail "演练 1 的失败原因不是依赖边界"
fi
echo "✔ 演练 1：JZFeatures import JZNetwork → 编译失败（No such module）"

# ---- 演练 2：Features 里 import AVFoundation → G02 闸必须红 ----
FEATURE_FILE="ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/PlaceholderScreen.swift"
BACKUP2="$(mktemp)"
cp "$FEATURE_FILE" "$BACKUP2"
{
    echo "import AVFoundation"
    cat "$BACKUP2"
} > "$FEATURE_FILE"
set +e
python3 tools/gates/g02_view_layer_apis.py > /tmp/a1-g02.log 2>&1
g02_exit=$?
set -e
cp "$BACKUP2" "$FEATURE_FILE"
rm -f "$BACKUP2"
if [ "$g02_exit" -eq 0 ]; then
    fail "在 JZFeatures 里 import AVFoundation，G02 闸竟然绿了 —— 视图层边界没人守"
fi
echo "✔ 演练 2：JZFeatures import AVFoundation → G02 闸红"
echo "✅ A-1 演练通过：模块依赖由编译器挡、系统框架由 G02 闸挡"
