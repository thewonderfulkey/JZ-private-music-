#!/bin/bash
# A-1 依赖方向演练（闸版；架构 §1.3 A-1 / ADR-16）。
#
# 事实（2026-12-13 CI run #8 实测，日志见 evidence/v3-M0）：
#   · 对照实验：故意写类型错误 → 构建失败（证明构建确实重编译，结论不是"没重编译"）；
#   · JZFeatures 里 import JZNetwork（跨包未声明）→ **Xcode 打包构建编译通过**；
#   · Widget 里 import JZUI（跨包未声明 product）→ **编译通过**；
#   · JZAudio 里 import JZNetwork（同包兄弟）→ **编译通过**；
#   · 本机 SwiftPM（swift build）对同样写法都报 `no such module`。
# 结论：SwiftPM 依赖图在 Xcode 打包链路上不生效，所以依赖方向不能只靠"编译器强制"，
#       必须有一道可执行的闸 —— G19（解析 Package.swift 的依赖图，扫 Sources 的 import）。
#
# 四步（每步都落日志 build/a1-*.log，CI 上传）：
#   A 跨包：JZFeatures import JZNetwork（实现层在另一个包）→ G19 必须红
#   B 同包：JZAudio import JZNetwork（同包兄弟，未声明）→ G19 必须红
#   C 同包：JZUI import JZNetwork → G19 必须红
#   D 系统框架：JZFeatures import AVFoundation → G02 必须红
#
# 用法：bash tools/dev/a1_dependency_drill.sh
# 退出码 0 = 四步都符合预期；1 = 有一步不符合。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
mkdir -p build

FEATURE_FILE="ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift"
UI_FILE="ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift"
ADAPTER_FILE="ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/AudioPortLive.swift"
FAIL=0

run_gate() {
    local gate="$1"
    local log="$2"
    set +e
    python3 "tools/gates/$gate" > "$log" 2>&1
    GATE_EXIT=$?
    set -e
    return 0
}

with_import() {
    local file="$1"
    local module="$2"
    local backup
    backup="$(mktemp)"
    cp "$file" "$backup"
    { echo "import $module"; cat "$backup"; } > "$file"
    echo "$backup"
}

restore_file() {
    cp "$2" "$1"
    rm -f "$2"
}

# ---------- A 跨包：Features import 实现层 ----------
BACKUP="$(with_import "$FEATURE_FILE" JZNetwork)"
run_gate g19_dependency_direction.py build/a1-g19-cross-package.log
restore_file "$FEATURE_FILE" "$BACKUP"
if [ "$GATE_EXIT" -eq 0 ]; then
    echo "✘ A 跨包：JZFeatures import JZNetwork，G19 竟然绿了"
    FAIL=1
elif ! grep -q "JZNetwork" build/a1-g19-cross-package.log; then
    echo "✘ A 跨包：G19 红了，但没指出 JZNetwork（看 build/a1-g19-cross-package.log）"
    FAIL=1
else
    echo "✔ A 跨包：JZFeatures import JZNetwork → G19 红"
fi

# ---------- B 同包：adapter 之间越界 ----------
BACKUP="$(with_import "$ADAPTER_FILE" JZNetwork)"
run_gate g19_dependency_direction.py build/a1-g19-same-package.log
restore_file "$ADAPTER_FILE" "$BACKUP"
if [ "$GATE_EXIT" -eq 0 ]; then
    echo "✘ B 同包：JZAudio import JZNetwork，G19 竟然绿了"
    FAIL=1
else
    echo "✔ B 同包：JZAudio import JZNetwork → G19 红"
fi

# ---------- C 同包：JZUI import 实现层 ----------
BACKUP="$(with_import "$UI_FILE" JZNetwork)"
run_gate g19_dependency_direction.py build/a1-g19-ui.log
restore_file "$UI_FILE" "$BACKUP"
if [ "$GATE_EXIT" -eq 0 ]; then
    echo "✘ C 同包：JZUI import JZNetwork，G19 竟然绿了"
    FAIL=1
else
    echo "✔ C 同包：JZUI import JZNetwork → G19 红"
fi

# ---------- D 系统框架：编译器挡不住，G02 必须红 ----------
BACKUP="$(with_import "$FEATURE_FILE" AVFoundation)"
run_gate g02_view_layer_apis.py build/a1-g02.log
restore_file "$FEATURE_FILE" "$BACKUP"
if [ "$GATE_EXIT" -eq 0 ]; then
    echo "✘ D 系统框架：JZFeatures import AVFoundation，G02 竟然绿了"
    FAIL=1
else
    echo "✔ D 系统框架：JZFeatures import AVFoundation → G02 红"
fi

if [ "$FAIL" -eq 0 ]; then
    echo "✅ A-1 演练通过（依赖方向由 G19 守、系统框架由 G02 守；Xcode 打包构建实测不拦 import）"
    exit 0
fi
echo "❌ A-1 演练失败（日志：build/a1-*.log）"
exit 1
