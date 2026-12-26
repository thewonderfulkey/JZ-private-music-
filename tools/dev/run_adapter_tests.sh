#!/usr/bin/env bash
# 四平台歌单适配器测试（M8-6 真机回访，裁判 M6）。
#
# 测试源正式入库：`ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/PlaylistImportAdaptersTests.swift`。
# 为什么不在 JZMusicAdapters 包上直接 `swift test`：该包还含 iOS-only 的 JZPlatform/JZAudio（UIKit/AVFoundation），
# Linux/WSL 与 macOS 宿主无法编译；这里只组装 JZNetwork 所需的最小包（JZCoreKit Sources + JZNetwork + 测试文件）
# 来跑同一份测试源，CI logic（macOS）与 WSL 都执行同一脚本。
# 用法：bash tools/dev/run_adapter_tests.sh
#
# 兼容性注意（macOS bash 3.2）：
# - 变量必须写 `${VAR}`，不要写成 `$VAR）`（全角括号会被并入变量名 → unbound）；
# - EXIT trap 必须显式保留原退出码（`local status=$?` + `exit $status`），否则失败会被吞成 0；
# - 失败时打印测试日志尾部；`verify.sh` 还会校验本脚本打印「执行 N 条适配器测试」汇总，双保险防假绿。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin:$PATH

TMP="$(mktemp -d "${TMPDIR:-/tmp}/jz-adapter-tests.XXXXXX")"
cleanup() {
    local status=$?
    rm -rf "$TMP" 2>/dev/null || true
    exit "$status"
}
trap cleanup EXIT

mkdir -p "$TMP/JZCoreKit/Sources" "$TMP/JZMusicAdapters/Sources/JZNetwork" \
         "$TMP/JZMusicAdapters/Tests/JZNetworkTests"
cp "$ROOT/ios-v3/Packages/JZCoreKit/Package.swift" "$TMP/JZCoreKit/Package.swift"
cp -R "$ROOT/ios-v3/Packages/JZCoreKit/Sources/." "$TMP/JZCoreKit/Sources/"
cp -R "$ROOT/ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/." "$TMP/JZMusicAdapters/Sources/JZNetwork/"
cp "$ROOT"/ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/*.swift \
   "$TMP/JZMusicAdapters/Tests/JZNetworkTests/"

# 生成包必须声明 macOS 平台：JZCoreKit 要求 .macOS(.v14)，否则 macOS 宿主会以默认 10.13
# 与依赖平台冲突而直接失败（CI md 实跑暴露；WSL 是 Linux，不受影响）。
cat > "$TMP/JZMusicAdapters/Package.swift" <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicAdapters",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "JZNetwork", targets: ["JZNetwork"]),
    ],
    dependencies: [
        .package(path: "../JZCoreKit"),
    ],
    targets: [
        .target(name: "JZNetwork", dependencies: [
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
        ]),
        .testTarget(name: "JZNetworkTests", dependencies: [
            "JZNetwork",
            .product(name: "JZCore", package: "JZCoreKit"),
            .product(name: "JZDomain", package: "JZCoreKit"),
        ]),
    ],
    swiftLanguageModes: [.v5]
)
SWIFT

LOG="${ROOT}/build/adapter-tests.log"
mkdir -p "${ROOT}/build"
set +e
( cd "$TMP/JZMusicAdapters" && swift test ) >"$LOG" 2>&1
EXIT=$?
set -e
if [ "$EXIT" -ne 0 ]; then
    printf '✘ 适配器测试失败（exit %s）；日志 %s\n' "$EXIT" "$LOG"
    grep -E "error:|failed \(|Executed [0-9]+ tests|Test Case .* failed" "$LOG" | tail -40 || true
    printf '%s\n' '---- adapter-tests.log（tail 60）----'
    tail -60 "$LOG" || true
    exit 1
fi
if ! grep -q "Executed [0-9]* tests, with 0 failures" "$LOG"; then
    printf '✘ 适配器测试没有打印完整结果行；日志 %s\n' "$LOG"
    tail -60 "$LOG" || true
    exit 1
fi
if grep -q "skipped" "$LOG"; then
    printf '✘ 适配器测试出现 skipped；日志 %s\n' "$LOG"
    exit 1
fi
EXECUTED_SUMMARY=$(grep -Eo "Executed [0-9]+ tests, with 0 failures" "$LOG" | tail -1 | grep -Eo "[0-9]+" | head -1)
PASSED_CASES=$(grep -cE "Test Case '.*' passed" "$LOG" || true)
EXECUTED=${EXECUTED_SUMMARY:-0}
if [ "${PASSED_CASES:-0}" -gt "${EXECUTED:-0}" ]; then EXECUTED=$PASSED_CASES; fi
MIN="${MIN_ADAPTER_TESTS:-14}"
if [ "${EXECUTED:-0}" -lt "$MIN" ]; then
    printf '✘ 只执行了 %s 条适配器测试，低于基线 %s；日志 %s\n' "${EXECUTED:-0}" "$MIN" "$LOG"
    exit 1
fi
printf '执行 %s 条适配器测试（基线 %s），0 失败；日志 %s\n' "$EXECUTED" "$MIN" "$LOG"
