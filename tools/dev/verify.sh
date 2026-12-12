#!/bin/bash
# 判据（什么算通过）：三行，每行一条命令。
#
# 顺序固定（2026-12-10 定，照"从零到能自己运行的验证循环"四步图）：
#   1) lint 没报错      → 静态闸（一套引擎 R1–R22）+ 注释策略（只许留闸标记）
#   2) 测试全绿         → 逻辑自测（和 CI 同一份文件清单；编译必须过，失败只放行已知 zlib）
#   3) 截图对得上       → 证据包（本机无 Xcode，只列待签，不阻塞）
#
# 用法（WSL / CI）：bash tools/dev/verify.sh
# 退出码 0 = 判据全过；非 0 = 带证据回去修。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin

# 已知失败：本机 WSL 的两个桩（Compression 恒 ERROR / CryptoKit 的 MD5 恒全 0），
# 真机与 CI 不复现。名单只有一份：tools/ios/known_fail.txt（evidence.py 读同一份）。
# 其他任何 ✗ 都算判不过。新增白名单条目必须同时写清"为什么这台机器上做不到"。
KNOWN_FAIL=$(grep -v '^$' tools/ios/known_fail.txt | paste -sd'|' -)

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
    python3 tools/ios/check_engine_hygiene_test.py || return 1
    # 注释只许留闸标记（2026-12-12 加）：这条以前是一次性手术——12-11 删了 11016 处，
    # 12-12 修 bug 就回流 68 行。没有闸的规矩只能撑一天。
    python3 tools/dev/strip-comments.py --check || return 1
    python3 tools/dev/strip_comments_test.py
}

tests() {
    # 落盘一份完整日志：run-selftest.sh 的 stdout（含 BUILD_EXIT / RUN_EXIT）
    # + 断言明细（它自己在 .build/selftest-run.log 里）
    local log=.build/verify-tests.log
    bash .build/swiftcheck/run-selftest.sh > "$log" 2>&1
    cat .build/selftest-run.log >> "$log" 2>/dev/null || true
    grep -q 'BUILD_EXIT=0' "$log" || { echo "编译没过（看 $log）"; grep -E 'error:' "$log" | head -10; return 1; }
    grep -q 'RUN_EXIT=' "$log" || { echo "没有 RUN_EXIT，测试进程没跑完（看 $log）"; return 1; }

    # 2026-12-11：判据曾经把"没跑完"报成"全过"。SelfTest 里 krcDecrypt 的 guard 失败就
    # exit(1)，main.swift 后面 6778 行断言一条都不执行，而这里只 grep ✗，于是 323 条
    # 通过被当成 1943 条全过（覆盖率 16.6%）。下面三条就是那道缺失的闸：
    #   ① 必须打印结果行（进程跑到底才会打）
    #   ② section 数不许少（少一个就是提前退出）
    #   ③ 断言数不许少（同上，防"跑到一半崩了但没红"）
    grep -q '================ 结果 ================' "$log" \
        || { echo "测试没跑到结果行 —— 进程提前退出了，断言只跑了一部分（看 $log）"; return 1; }
    local sections
    sections=$(grep -c '^— ' "$log" || true)
    [ "$sections" -ge 182 ] \
        || { echo "只跑了 $sections 个 section（应为 182）—— 断言被截断"; return 1; }

    local pass
    pass=$(grep -c '✓' "$log" || true)
    [ "$pass" -ge 1964 ] \
        || { echo "断言只跑了 $pass 条（应为 1964）—— 断言被截断"; return 1; }
    echo "跑了 $sections 个 section；断言通过 $pass 条；日志 $log"
    local bad
    bad=$(grep '✗' "$log" | grep -vE "$KNOWN_FAIL" || true)
    if [ -n "$bad" ]; then
        echo "新增失败："
        echo "$bad"
        return 1
    fi
    local known
    known=$(grep '✗' "$log" | grep -E "$KNOWN_FAIL" | sort -u | wc -l | tr -d ' ')
    echo "已知失败 $known 条（WSL 的 zlib / CryptoKit 桩，见 REPEAT-OFFENSES.md），不算判不过"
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
