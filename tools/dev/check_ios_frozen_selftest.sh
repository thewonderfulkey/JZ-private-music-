#!/usr/bin/env bash
# 旧线冻结闸的自检（考闸本身）：干净树必须通过；用临时 index + commit-tree 造一个
# 篡改受冻 ios/ 文件的临时提交后，冻结闸必须报红。
# 不创建 worktree、不写主工作树/分支/HEAD（只在对象库留几个未引用小对象，无害）。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

IDX=""
cleanup() {
    local rc=$?
    if [ -n "${IDX:-}" ]; then
        rm -f "$IDX" 2>/dev/null || true
    fi
    exit "$rc"
}
trap cleanup EXIT

# 1) 干净树：冻结闸必须绿；当前 HEAD 已改 ios/ 时在这里就红。
if ! bash tools/dev/check_ios_frozen.sh; then
    echo "✘ 旧线冻结自检失败：当前树未通过冻结检查（先修 ios/ 或基线）"
    exit 1
fi

# 受冻文件（排除唯一允许改的 FROZEN.md）；head 提前关管道在 pipefail 下会 141，故 || true（空值下面单独报红）。
FROZEN_FILE="$(git ls-files ios/ | grep -v '^ios/FROZEN.md$' | head -1 || true)"
if [ -z "${FROZEN_FILE:-}" ]; then
    echo "✘ 旧线冻结自检失败：git ls-files ios/ 里没有可篡改的受冻文件"
    exit 1
fi

# 2) 轻量造「篡改提交」：临时 index 读 HEAD 的树 → 受冻文件换成「原文 + 篡改行」的 blob →
#    write-tree + commit-tree（父 = HEAD）。不 checkout、不建 worktree、不碰主工作树/分支/HEAD。
IDX="$(mktemp)"
rm -f "$IDX"
GIT_INDEX_FILE="$IDX" git read-tree HEAD
BLOB="$( { git cat-file blob "HEAD:$FROZEN_FILE"; printf '\n<!-- freeze-selftest: tampered -->\n'; } | git hash-object -w --stdin )"
GIT_INDEX_FILE="$IDX" git update-index --add --cacheinfo 100644 "$BLOB" "$FROZEN_FILE"
TREE="$(GIT_INDEX_FILE="$IDX" git write-tree)"
COMMIT="$(GIT_AUTHOR_NAME=freeze-selftest GIT_AUTHOR_EMAIL=selftest@example.invalid \
    GIT_COMMITTER_NAME=freeze-selftest GIT_COMMITTER_EMAIL=selftest@example.invalid \
    git commit-tree "$TREE" -p HEAD -m 'freeze-selftest: tamper')"

# 3) 用主工作树的冻结闸对临时提交判定：必须非 0（红），且报的是被篡改的那个文件。
set +e
OUT="$(bash tools/dev/check_ios_frozen.sh "$COMMIT" 2>&1)"
RC=$?
set -e
if [ "$RC" -eq 0 ]; then
    echo "$OUT"
    echo "✘ 旧线冻结自检失败：篡改 ios/ 后判定仍然绿"
    exit 1
fi
case "$OUT" in
    *"$FROZEN_FILE"*) ;;
    *)
        echo "$OUT"
        echo "✘ 旧线冻结自检失败：判定非 0 但输出未列出被篡改文件 $FROZEN_FILE（疑似误报）"
        exit 1
        ;;
esac

echo "✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）"
