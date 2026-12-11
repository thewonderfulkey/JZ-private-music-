#!/bin/bash
# 判据（什么算通过）：三行，每行一条命令。
#
# 顺序固定（2026-12-10 定，照"从零到能自己运行的验证循环"四步图）：
#   1) lint 没报错      → 静态闸（一套引擎 R1/R1b/R2/R3/R4）
#   2) 测试全绿         → 逻辑自测（和 CI 同一份文件清单；编译必须过，失败只放行已知 zlib）
#   3) 截图对得上       → 证据包（本机无 Xcode，只列待签，不阻塞）
#
# 用法（WSL / CI）：bash tools/dev/verify.sh
# 退出码 0 = 判据全过；非 0 = 带证据回去修。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin

# 已知失败：本机 WSL 的 zlib 桩 init 失败（真机/CI 不复现）。
# 记在 docs/ios/REPEAT-OFFENSES.md；这里只放行这 4 条，其他任何 ✗ 都算判不过。
KNOWN_FAIL='zlib 解压底座可用|裸 deflate 可用|真实 KRC 解密成功|合成 KRC 解密成功'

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

lint() {
    python3 tools/ios/check_engine_hygiene.py || return 1
    # 闸自己有考试：违规样本必须红、合规样本必须绿。闸坏了这一条就红。
    python3 tools/ios/check_engine_hygiene_test.py
}

tests() {
    # 落盘一份完整日志：run-selftest.sh 的 stdout（含 BUILD_EXIT / RUN_EXIT）
    # + 断言明细（它自己在 .build/selftest-run.log 里）
    local log=.build/verify-tests.log
    bash .build/swiftcheck/run-selftest.sh > "$log" 2>&1
    cat .build/selftest-run.log >> "$log" 2>/dev/null || true
    grep -q 'BUILD_EXIT=0' "$log" || { echo "编译没过（看 $log）"; grep -E 'error:' "$log" | head -10; return 1; }
    grep -q 'RUN_EXIT=' "$log" || { echo "没有 RUN_EXIT，测试进程没跑完（看 $log）"; return 1; }
    local pass
    pass=$(grep -c '✓' "$log" || true)
    echo "编译通过；断言通过 $pass 条；日志 $log"
    local bad
    bad=$(grep '✗' "$log" | grep -vE "$KNOWN_FAIL" || true)
    if [ -n "$bad" ]; then
        echo "新增失败："
        echo "$bad"
        return 1
    fi
    local known
    known=$(grep '✗' "$log" | grep -E "$KNOWN_FAIL" | sort -u | wc -l | tr -d ' ')
    echo "已知失败 $known 条（zlib 桩，见 REPEAT-OFFENSES.md），不算判不过"
    return 0
}

step "1/3 lint：一套引擎"        lint
step "2/3 测试：逻辑自测"        tests
step "3/3 截图：证据包"          python3 tools/dev/check_evidence.py

echo ""
if [ "$FAIL" = "0" ]; then
    echo "✅ 判据全过"
    exit 0
fi
echo "❌ 判据没过 —— 带证据回去修（不要手改判据）"
exit 1
