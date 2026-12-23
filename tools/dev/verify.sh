#!/bin/bash
# 判据（NFR-TEST-001：一条命令跑全部本地判据，CI 与本地同一套脚本）。
#
#   1) gates：静态闸 + 闸的考试 + pbxproj 离线检查 + 旧线冻结（含自检）（ubuntu 也能跑）
#   2) logic：JZCoreKit 的 swift test（Linux / macOS 都能跑；WSL 本机用 /home/zhou 的 Swift 6.0.3）
#
# 用法：
#   bash tools/dev/verify.sh               # 全跑（本机 WSL / macOS CI）
#   bash tools/dev/verify.sh --gates-only  # 只跑闸（ubuntu CI）
#   bash tools/dev/verify.sh --logic-only  # 只跑 swift test + 适配器（macOS CI / WSL）
#   bash tools/dev/verify.sh --core-only   # 只跑 JZCoreKit swift test（CI verify-fast 的 logic job）
#   bash tools/dev/verify.sh --adapters-only # 只跑适配器测试 + 假绿自检（CI verify-fast 的 adapters job）
#
# 退出码 0 = 判据全过；非 0 = 带证据回去修。注意：找不到 swift 时 logic 判红（不装绿）。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1

MODE="all"
case "${1:-}" in
    --gates-only) MODE="gates" ;;
    --logic-only) MODE="logic" ;;
    --core-only) MODE="core" ;;
    --adapters-only) MODE="adapters" ;;
    "") MODE="all" ;;
    *) echo "未知参数：$1"; exit 2 ;;
esac

export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin:$PATH
BASELINE="tools/dev/test_baseline.txt"

FAIL=0
step() {
    local name="$1"; shift
    echo ""
    echo "────────────────────────────────────────"
    echo "▸ $name"
    echo "────────────────────────────────────────"
    if "$@"; then
        echo "✔ $name"
    else
        echo "✘ $name"
        FAIL=1
    fi
}

gates() {
    python3 tools/gates/run_all.py || return 1
    python3 tools/ios/check_pbxproj_v3.py || return 1
    bash tools/dev/check_ios_frozen.sh || return 1
    bash tools/dev/check_ios_frozen_selftest.sh || return 1
}

core_logic() {
    if ! command -v swift >/dev/null 2>&1; then
        echo "✘ 找不到 swift（这台机器跑不了 Core/Domain 断言）"
        echo "  · 本机：在 WSL 里跑，Swift 在 /home/zhou/swift/usr/bin"
        echo "  · CI：logic job 在 macos-15 上跑"
        return 1
    fi
    local log="build/verify-logic.log"
    mkdir -p build
    for pkg in ios-v3/Packages/JZCoreKit ios-v3/Packages/JZMusicUI ios-v3/Packages/JZMusicAdapters; do
        if ! swift package describe --package-path "$pkg" >/dev/null 2>&1; then
            echo "✘ Package.swift 清单/依赖图不可解析：$pkg"
            swift package describe --package-path "$pkg" 2>&1 | head -10 || true
            return 1
        fi
    done
    swift test --package-path ios-v3/Packages/JZCoreKit 2>&1 | tee "$log"
    local test_exit=${PIPESTATUS[0]}
    local executed executed_summary passed_cases
    # 2026-12-24：ubuntu-latest 的 Swift 6.4 XCTest 汇总行长这样：1688 条 Test Case 全 passed，
    # 但 "All tests" 汇总只写 715。不能只看汇总行（会把全过误判成测试被删），
    # 取「汇总数」与「逐条 Test Case passed 数」的较大者作为执行数（两者都应 >= 基线）。
    executed_summary=$(grep -Eo "Executed [0-9]+ tests?, with 0 failures" "$log" | tail -1 | grep -Eo "[0-9]+" | head -1 || true)
    passed_cases=$(grep -cE "Test Case '.*' passed" "$log" || true)
    executed=${executed_summary:-0}
    if [ "${passed_cases:-0}" -gt "${executed:-0}" ]; then executed=$passed_cases; fi
    if [ "$test_exit" -ne 0 ]; then
        echo "✘ swift test 退出码 $test_exit"
        grep -E "error:|failed|✘" "$log" | tail -20 || true
        return 1
    fi
    if ! grep -q "Executed [0-9]* tests, with 0 failures" "$log"; then
        echo "✘ swift test 没有打印完整结果行（可能提前退出）"
        return 1
    fi
    if grep -qE "Test Case '.*' failed" "$log"; then
        echo "✘ 有失败用例（Test Case failed）"
        grep -E "Test Case '.*' failed" "$log" | tail -20 || true
        return 1
    fi
    local min_tests
    min_tests=$(grep -E '^min_tests=' "$BASELINE" | cut -d= -f2)
    min_tests=${min_tests:-1}
    if [ "${executed:-0}" -lt "$min_tests" ]; then
        echo "✘ 只执行了 ${executed:-0} 条测试，低于基线 ${min_tests}（测试被删/被跳过）"
        return 1
    fi
    if grep -q "skipped" "$log"; then
        echo "✘ 出现 skipped 测试（M0 口径：禁 skip）"
        return 1
    fi
    echo "执行 ${executed} 条测试（基线 ${min_tests}），0 失败；日志 ${log}（summary=${executed_summary:-0}, per-case=${passed_cases:-0}）"
}

adapters_logic() {
    # M8-6 真机回访（裁判 M6）：四平台歌单适配器测试正式入库（Tests/JZNetworkTests），
    # 经最小 JZNetwork 包在 CI logic / WSL 执行（JZMusicAdapters 整包含 iOS-only 目标，不能直接 swift test）。
    local min_adapter adapter_out
    min_adapter=$(grep -E '^min_adapter_tests=' "$BASELINE" | cut -d= -f2)
    min_adapter=${min_adapter:-14}
    bash -n tools/dev/run_adapter_tests.sh || return 1
    if ! adapter_out=$(MIN_ADAPTER_TESTS="$min_adapter" bash tools/dev/run_adapter_tests.sh 2>&1); then
        printf '%s\n' "$adapter_out"
        return 1
    fi
    printf '%s\n' "$adapter_out"
    # 双保险：脚本失败被 trap/宿主吞成 0 时，没有成功汇总行 → 仍然判红（macOS bash 3.2 假绿教训）。
    if ! printf '%s' "$adapter_out" | grep -q "执行 .* 条适配器测试"; then
        echo "✘ 适配器测试脚本没有输出成功汇总（疑似假绿）；日志 build/adapter-tests.log"
        return 1
    fi
    # 假绿自检：基线不可满足时必须红（防 bash 3.2 unbound / EXIT trap 把失败吞成 0）。
    if ! bash tools/dev/run_adapter_tests_selftest.sh; then
        return 1
    fi
}

logic() {
    core_logic || return 1
    adapters_logic
}

if [ "$MODE" = "all" ] || [ "$MODE" = "gates" ]; then
    step "1/2 闸：静态规则 + 考试 + pbxproj + 旧线冻结" gates
fi
if [ "$MODE" = "all" ] || [ "$MODE" = "logic" ]; then
    step "2/2 测试：JZCoreKit 断言" logic
fi
if [ "$MODE" = "core" ]; then
    step "测试：JZCoreKit 断言（core）" core_logic
fi
if [ "$MODE" = "adapters" ]; then
    step "测试：适配器 14 条 + 假绿自检" adapters_logic
fi

echo ""
if [ "$FAIL" = "0" ]; then
    echo "✅ 判据全过"
    exit 0
fi
echo "❌ 判据没过 —— 带证据回去修（不要手改判据）"
exit 1
