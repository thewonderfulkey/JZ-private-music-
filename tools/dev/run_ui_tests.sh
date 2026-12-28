#!/usr/bin/env bash
# 跑 UI 测试子集/全量；区分「测试失败」与「环境失败」，环境失败自动重试一次。
#
# 用法：
#   bash tools/dev/run_ui_tests.sh "DiscoverUITests DownloadsUITests" [min_tests]
#   bash tools/dev/run_ui_tests.sh "DiscoverUITests/testChartHeaderCollapsesWithScroll" 1
#   bash tools/dev/run_ui_tests.sh ALL 150
# 环境变量：DEV = 模拟器 udid（不设则找已启动的 iPhone 模拟器）
# 退出码：0 通过 / 1 测试失败（断言/跳过/编译/数量不足）/ 2 环境失败（已重试一次）/ 3 参数或选择器错误
#
# 「环境失败」只认这些（xcodebuild 没跑到断言）：测试管理器断连、runner 初始化失败、
# 模拟器启动失败、没有结果汇总行。真实断言失败不会重试（避免把 flaky 当绿灯）。
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 3

CLASSES="${1:-ALL}"
MIN_TESTS="${2:-0}"
LOG="build/v3-uitest.log"
mkdir -p build

# --selftest：只用假日志验证 classify 的口径（无需 xcodebuild，任何机器可跑）。
selftest() {
  local tmp; tmp="$(mktemp -d)"
  printf "Test Suite 'DownloadsUITests' started at x\nTest Case '-[JZMusicHelperUITests.DownloadsUITests testFoo]' passed (1.0 seconds).\nExecuted 1 test, with 0 failures (0 unexpected) in 1.0 (1.0) seconds\n** TEST SUCCEEDED **\n" > "$tmp/pass.log"
  printf "Test Case '-[JZMusicHelperUITests.DownloadsUITests testFoo]' failed (1.0 seconds).\nExecuted 1 test, with 1 failure (0 unexpected) in 1.0 (1.0) seconds\n** TEST FAILED **\n" > "$tmp/fail.log"
  printf "Test Case '-[JZMusicHelperUITests.DownloadsUITests testFoo]' skipped (0.1 seconds).\nExecuted 1 test, with 0 failures (0 unexpected) in 0.1 (0.1) seconds\n** TEST SUCCEEDED **\n" > "$tmp/skip.log"
  printf "error: cannot find x in scope\n** TEST BUILD FAILED **\n" > "$tmp/build.log"
  printf "Lost connection to test manager services\n** TEST EXECUTE FAILED **\n" > "$tmp/env.log"
  printf "Test Suite 'OtherUITests' started at x\nExecuted 1 test, with 0 failures (0 unexpected) in 1.0 (1.0) seconds\n** TEST SUCCEEDED **\n" > "$tmp/sel.log"
  # 2026-12-28 M8-17 #53/#54：XCUITest 无障碍动作层断连（未到断言）→ 环境失败，自动重试。
  printf "Test Case '-[JZMusicHelperUITests.DownloadsUITests testFoo]' failed (1.0 seconds).\n/Users/runner/work/x/DownloadsUITests.swift:68: error: -[JZMusicHelperUITests.DownloadsUITests testFoo] : Failed to failed to scroll to visible (by AX action) TextField, {{56.3, 340.0}, {317.7, 22.0}}, identifier: 'downloads.search', error: Error kAXErrorCannotComplete performing AXAction kAXScrollToVisibleAction on element AX element pid: 64165\nExecuted 1 test, with 1 failure (0 unexpected) in 1.0 (1.0) seconds\n** TEST FAILED **\n" > "$tmp/axenv.log"
  printf "Test Case '-[JZMusicHelperUITests.DownloadsUITests testFoo]' failed (1.0 seconds).\n/Users/runner/work/x/DownloadsUITests.swift:68: error: -[JZMusicHelperUITests.DownloadsUITests testFoo] : XCTAssertEqual failed: (\"a\") is not equal to (\"b\")\nExecuted 1 test, with 1 failure (0 unexpected) in 1.0 (1.0) seconds\n** TEST FAILED **\n" > "$tmp/assert.log"
  CLASSES="DownloadsUITests"; MIN_TESTS=1
  [ "$(classify "$tmp/pass.log" 0)" = "pass" ] || { echo "✘ selftest pass"; return 1; }
  [ "$(classify "$tmp/fail.log" 65)" = "test_failed" ] || { echo "✘ selftest fail"; return 1; }
  [ "$(classify "$tmp/skip.log" 0)" = "test_skipped" ] || { echo "✘ selftest skip"; return 1; }
  [ "$(classify "$tmp/build.log" 65)" = "build_failed" ] || { echo "✘ selftest build"; return 1; }
  [ "$(classify "$tmp/sel.log" 0)" = "selection_error" ] || { echo "✘ selftest selection"; return 1; }
  [ "$(classify "$tmp/env.log" 65)" = "env_failed" ] || { echo "✘ selftest env"; return 1; }
  [ "$(classify "$tmp/axenv.log" 65)" = "env_failed" ] || { echo "✘ selftest axenv"; return 1; }
  [ "$(classify "$tmp/assert.log" 65)" = "test_failed" ] || { echo "✘ selftest assert"; return 1; }
  CLASSES="DownloadsUITests"; MIN_TESTS=3
  [ "$(classify "$tmp/pass.log" 0)" = "selection_error" ] || { echo "✘ selftest min_tests"; return 1; }
  FULL_CLASSES="DownloadsUITests"; CLASSES="DownloadsUITests/testFoo"; MIN_TESTS=1
  [ "$(classify "$tmp/pass.log" 0)" = "pass" ] || { echo "✘ selftest method scope"; return 1; }
  CLASSES="DownloadsUITests/testNotRun"
  [ "$(classify "$tmp/pass.log" 0)" = "selection_error" ] || { echo "✘ selftest method missing"; return 1; }
  CLASSES="$FULL_CLASSES"; MIN_TESTS=1
  rm -rf "$tmp"
  echo "run_ui_tests selftest: PASS (11 cases)"
  return 0
}
if [ "${1:-}" = "--selftest" ]; then
  # 先定义 classify 需要函数体在后面：这里只设置标志，函数定义完再跑（见文末）。
  SELFTEST=1
fi

if [ "${SELFTEST:-0}" != "1" ] && [ -z "${DEV:-}" ]; then
  DEV=$(xcrun simctl list devices booted -j 2>/dev/null | python3 -c "import json,sys;d=json.load(sys.stdin)['devices'];print(next((x['udid'] for rt in d for x in d[rt] if x['name'].startswith('iPhone')), ''))" 2>/dev/null || true)
fi
if [ "${SELFTEST:-0}" != "1" ] && [ -z "${DEV:-}" ]; then
  echo "✘ 找不到已启动的 iPhone 模拟器（DEV 未设置）" >&2
  exit 2
fi

ONLY=()
if [ "$CLASSES" != "ALL" ]; then
  for c in $CLASSES; do
    ONLY+=("-only-testing:JZMusicHelperUITests/$c")
  done
fi
echo "▸ UI 目标：${CLASSES}（min_tests=${MIN_TESTS}，DEV=${DEV:-}）"

run_xcode() {
  local log="$1"
  set +e
  xcodebuild test \
    -project ios-v3/JZMusicHelper.xcodeproj \
    -scheme JZMusicHelper \
    -destination "platform=iOS Simulator,id=${DEV}" \
    -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO \
    ${ONLY[@]+"${ONLY[@]}"} \
    2>&1 | tee "$log" | grep --line-buffered -E "Test Case|Test Suite .* (passed|failed)|error:|TEST (SUCCEEDED|FAILED)|Executed [0-9]+ tests"
  return "${PIPESTATUS[0]}"
}

# 输出 pass / test_failed / test_skipped / build_failed / selection_error / env_failed
# 仅当全部 error 行都是 XCUITest 无障碍动作层失败（Failed to scroll to visible + kAXErrorCannotComplete，
# 或 Timed out while evaluating UI query）且没有任何断言失败时，才算环境失败可重试（M8-17 #53/#54）。
ax_environment_only() {
  local log="$1" errors
  grep -qE "kAXErrorCannotComplete|Timed out while evaluating UI query" "$log" || return 1
  if grep -qE "XCTAssert" "$log"; then return 1; fi
  errors=$(grep -E "error: -\[JZMusicHelperUITests\." "$log" || true)
  [ -n "$errors" ] || return 1
  if printf '%s\n' "$errors" | grep -vqE "Failed to (failed to scroll to visible|scroll to visible).*kAXErrorCannotComplete|Timed out while evaluating UI query"; then
    return 1
  fi
  return 0
}

classify() {
  local log="$1"; local code="$2"; local executed summary
  if ax_environment_only "$log"; then echo env_failed; return; fi
  if grep -qE "Test Case '.*' failed" "$log"; then echo test_failed; return; fi
  if grep -qE "Executed [0-9]+ tests?, with [1-9][0-9]* failures" "$log"; then echo test_failed; return; fi
  if grep -qE "Test Case '.*' skipped" "$log"; then echo test_skipped; return; fi
  if grep -qE "\*\* (TEST )?BUILD FAILED \*\*" "$log"; then echo build_failed; return; fi
  summary=$(grep -E "Executed [0-9]+ tests?, with 0 failures" "$log" | tail -1 || true)
  if [ -n "$summary" ] && grep -qE "\*\* TEST SUCCEEDED \*\*" "$log"; then
    executed=$(printf '%s' "$summary" | grep -Eo "Executed [0-9]+" | grep -Eo "[0-9]+" | head -1)
    if [ "$CLASSES" != "ALL" ]; then
      for c in $CLASSES; do
        if [[ "$c" == */* ]]; then
          cls="${c%%/*}"; method="${c#*/}"
          if ! grep -Fq "Test Case '-[JZMusicHelperUITests.${cls} ${method}]'" "$log"; then
            echo selection_error; return
          fi
        else
          if ! grep -q "Test Suite '${c}' started" "$log"; then
            echo selection_error; return
          fi
        fi
      done
    fi
    if [ "${MIN_TESTS:-0}" -gt 0 ] && [ "${executed:-0}" -lt "${MIN_TESTS}" ]; then
      echo selection_error; return
    fi
    if [ "${executed:-0}" -lt 1 ]; then echo selection_error; return; fi
    if [ "$code" -eq 0 ]; then echo pass; return; fi
  fi
  # 没跑到断言就挂了：环境失败（xcodebuild 退出非 0 且没有失败用例/构建失败）
  echo env_failed
}

if [ "${SELFTEST:-0}" = "1" ]; then
  selftest
  exit $?
fi

echo "▸ 第 1 次运行"
run_xcode "$LOG"
CODE=$?
RESULT=$(classify "$LOG" "$CODE")
echo "▸ 第 1 次结果：${RESULT}（xcodebuild exit=${CODE}）"

if [ "$RESULT" = "pass" ]; then
  echo "✔ UI 测试通过（${CLASSES}）"
  exit 0
fi
if [ "$RESULT" = "test_failed" ] || [ "$RESULT" = "test_skipped" ] || [ "$RESULT" = "build_failed" ]; then
  echo "✘ UI 测试失败（${RESULT}）；日志 ${LOG}" >&2
  grep -E "Test Case '.*' (failed|skipped)|Executed [0-9]+ tests?, with [1-9]|error:" "$LOG" | tail -20 || true
  exit 1
fi
if [ "$RESULT" = "selection_error" ]; then
  echo "✘ UI 选择/数量校验失败（选了 ${CLASSES}，min_tests=${MIN_TESTS}）；日志 ${LOG}" >&2
  grep -E "Executed [0-9]+ tests|Test Suite '" "$LOG" | tail -20 || true
  exit 3
fi

# env_failed → 自动重试一次
cp "$LOG" "build/v3-uitest-attempt1.log" 2>/dev/null || true
echo "⚠ 环境失败（不是断言失败），自动重试一次（首次日志 build/v3-uitest-attempt1.log）"
echo "▸ 第 2 次运行"
run_xcode "$LOG"
CODE=$?
RESULT=$(classify "$LOG" "$CODE")
echo "▸ 第 2 次结果：${RESULT}（xcodebuild exit=${CODE}）"
if [ "$RESULT" = "pass" ]; then
  echo "✔ UI 测试通过（第 2 次；环境失败已重试一次）"
  exit 0
fi
if [ "$RESULT" = "test_failed" ] || [ "$RESULT" = "test_skipped" ] || [ "$RESULT" = "build_failed" ]; then
  echo "✘ UI 测试失败（${RESULT}，第 2 次）；日志 ${LOG}" >&2
  exit 1
fi
echo "✘ ENVIRONMENT_FAILURE：环境失败，已重试一次仍失败（${RESULT}）；日志 ${LOG} / build/v3-uitest-attempt1.log" >&2
exit 2
