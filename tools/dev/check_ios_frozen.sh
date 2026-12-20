#!/usr/bin/env bash
# 旧线冻结闸（Q2-A）：ios/ 自冻结基线起只许改 ios/FROZEN.md。
# 本地 verify.sh 与 CI gates job 共用；git 失败必须让脚本非 0 退出（不允许假绿）。
#
# 用法：bash tools/dev/check_ios_frozen.sh [TARGET]   # 默认 TARGET=HEAD
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

BASELINE_FILE="tools/dev/frozen-baseline.txt"
TARGET="${1:-HEAD}"

if [ ! -f "$BASELINE_FILE" ]; then
    echo "::error::旧线冻结基线文件不存在：$BASELINE_FILE"
    exit 1
fi

# 取第一个非注释、非空行作为 BASE（基线文件前两行是说明注释）。
BASE="$(grep -v '^[[:space:]]*#' "$BASELINE_FILE" | sed '/^[[:space:]]*$/d' | head -1 || true)"
if [ -z "${BASE:-}" ]; then
    echo "::error::旧线冻结基线为空：$BASELINE_FILE 没有非注释、非空的 commit 行"
    exit 1
fi

# BASE 必须能解析成 commit；解析不了直接红（旧实现把注释读成 BASE，git diff 报错又被 || true 吞掉）。
if ! git rev-parse --verify --quiet "$BASE^{commit}" >/dev/null; then
    echo "::error::旧线冻结基线不可解析为 commit：'$BASE'（$BASELINE_FILE）"
    exit 1
fi

# 这里不得 || true：git diff 失败（坏 BASE/TARGET、仓库异常）必须让脚本非 0 退出。
RAW="$(git diff --name-only "$BASE" "$TARGET" -- ios/)"

# 只允许 ios/FROZEN.md；此处的 || true 只挡过滤管道的「无输出=1」。
CHANGED="$(printf '%s\n' "$RAW" | grep -v '^ios/FROZEN.md$' | grep -v '^$' || true)"
if [ -n "$CHANGED" ]; then
    echo "::error::ios/ 已冻结（Q2-A），自 $BASE 起至 $TARGET 不许改（仅 ios/FROZEN.md 可改）："
    echo "$CHANGED"
    exit 1
fi
echo "✔ ios/ 自冻结基线 $BASE 起（至 $TARGET）没有改动（仅 FROZEN.md 可改）"
