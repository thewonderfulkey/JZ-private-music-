#!/usr/bin/env bash
# 适配器 runner 自检（裁判 M6 假绿教训）：把基线抬到不可能满足的 999，runner 必须非 0 且给出「低于基线」。
# 防止 `$EXIT）`/EXIT trap 一类假绿再次让 verify/CI 把适配器测试失败当通过。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin:$PATH

set +e
OUT=$(MIN_ADAPTER_TESTS=999 bash tools/dev/run_adapter_tests.sh 2>&1)
CODE=$?
set -e
if [ "$CODE" -eq 0 ]; then
    printf '✘ 适配器 runner 自检失败：基线 999 也返回 0（假绿）\n%s\n' "$OUT"
    exit 1
fi
if ! printf '%s' "$OUT" | grep -q "低于基线"; then
    printf '✘ 适配器 runner 自检失败：返回 %s 但不是基线不满足（原因不对）\n%s\n' "$CODE" "$OUT"
    exit 1
fi
printf '✔ 适配器 runner 自检：基线不满足时必红（exit %s）\n' "$CODE"
