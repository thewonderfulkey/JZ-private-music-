#!/usr/bin/env bash
# 四平台歌单适配器测试（M8-6 真机回访，裁判 M6）。
#
# 测试源正式入库：`ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/PlaylistImportAdaptersTests.swift`。
# 为什么不在 JZMusicAdapters 包上直接 `swift test`：该包还含 iOS-only 的 JZPlatform/JZAudio（UIKit/AVFoundation），
# Linux/WSL 与 macOS 宿主无法编译；这里只组装 JZNetwork 所需的最小包（JZCoreKit Sources + JZNetwork + 测试文件）
# 来跑同一份测试源，CI logic（macOS）与 WSL 都执行同一脚本。
# 用法：bash tools/dev/run_adapter_tests.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin:$PATH

TMP="$(mktemp -d "${TMPDIR:-/tmp}/jz-adapter-tests.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/JZCoreKit/Sources" "$TMP/JZMusicAdapters/Sources/JZNetwork" \
         "$TMP/JZMusicAdapters/Tests/JZNetworkTests"
cp "$ROOT/ios-v3/Packages/JZCoreKit/Package.swift" "$TMP/JZCoreKit/Package.swift"
cp -R "$ROOT/ios-v3/Packages/JZCoreKit/Sources/." "$TMP/JZCoreKit/Sources/"
cp -R "$ROOT/ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/." "$TMP/JZMusicAdapters/Sources/JZNetwork/"
cp "$ROOT/ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/PlaylistImportAdaptersTests.swift" \
   "$TMP/JZMusicAdapters/Tests/JZNetworkTests/PlaylistImportAdaptersTests.swift"

cat > "$TMP/JZMusicAdapters/Package.swift" <<'SWIFT'
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JZMusicAdapters",
    platforms: [.iOS(.v17)],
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
( cd "$TMP/JZMusicAdapters" && swift test --filter PlaylistImportAdaptersTests ) >"$LOG" 2>&1
EXIT=$?
set -e
if [ "$EXIT" -ne 0 ]; then
    echo "✘ 适配器测试失败（exit $EXIT）；日志 $LOG"
    grep -E "error:|failed \(|Executed [0-9]+ tests|Test Case .* failed" "$LOG" | tail -40 || true
    exit 1
fi
if ! grep -q "Executed [0-9]* tests, with 0 failures" "$LOG"; then
    echo "✘ 适配器测试没有打印完整结果行；日志 $LOG"
    tail -40 "$LOG" || true
    exit 1
fi
if grep -q "skipped" "$LOG"; then
    echo "✘ 适配器测试出现 skipped；日志 $LOG"
    exit 1
fi
EXECUTED=$(grep -Eo "Executed [0-9]+ tests, with 0 failures" "$LOG" | tail -1 | grep -Eo "[0-9]+" | head -1)
MIN="${MIN_ADAPTER_TESTS:-14}"
if [ "${EXECUTED:-0}" -lt "$MIN" ]; then
    echo "✘ 只执行了 ${EXECUTED:-0} 条适配器测试，低于基线 ${MIN}；日志 $LOG"
    exit 1
fi
echo "执行 ${EXECUTED} 条适配器测试（基线 ${MIN}），0 失败；日志 ${LOG}"
