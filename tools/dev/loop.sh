#!/bin/bash
# 一轮完整的活（编排层）：判据 → 证据包 → 裁判请求。
#
# 土豆姐的循环里，这三步应该是连着的；以前每次是主 Agent 手动串。
# 现在一条命令跑完前两步，第三步生成一个固定的裁判请求文件——
# 裁判是 DSH 的 subagent，shell 调不了，所以由 Agent 按这个文件去调。
#
# 用法（WSL / CI）：bash tools/dev/loop.sh <轮次>    例：bash tools/dev/loop.sh 2.4.223
# 退出码：0 = 判据过、证据包和裁判请求都生成好了；1 = 判据没过，直接回去修。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT" || exit 1
export PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin

ROUND="${1:-}"
if [ -z "$ROUND" ]; then
    echo "用法：bash tools/dev/loop.sh <轮次>   例如 bash tools/dev/loop.sh 2.4.223"
    exit 2
fi

echo "════════════════════════════════════════"
echo "  轮次 $ROUND · 1/3 判据"
echo "════════════════════════════════════════"
if ! bash tools/dev/verify.sh; then
    echo ""
    echo "❌ 判据没过 —— 带证据回去修（这一步不叫裁判）"
    exit 1
fi

echo ""
echo "════════════════════════════════════════"
echo "  轮次 $ROUND · 2/3 证据包"
echo "════════════════════════════════════════"
python3 tools/dev/evidence.py --round "$ROUND" || exit 1

echo ""
echo "════════════════════════════════════════"
echo "  轮次 $ROUND · 3/3 裁判请求"
echo "════════════════════════════════════════"
REQ="evidence/$ROUND/judge-request.md"
mkdir -p "evidence/$ROUND"
cat > "$REQ" <<EOF
# 裁判请求 · 轮次 $ROUND

请把本文件和 \`evidence/$ROUND/manifest.json\` 一起交给一个**没参与开发**的裁判 Agent，
按 \`tools/dev/judge.md\` 的铁律判 PASS/FAIL。裁判不许读源码、不许改文件、不信 declarations。

## 判据（照 manifest 字段核）

| 项 | 通过条件 |
|---|---|
| lint | \`criteria[id=lint].exit == 0\` |
| tests | \`criteria[id=tests].build_exit == 0\` 且 \`failed_items\` 全在已知项 |
| screenshots | \`criteria[id=screenshots].count >= 1\` 且每张 \`captured_at >= git.commit_time\` |

已知失败（不算判不过，但要点名）：zlib 解压底座可用 / 裸 deflate 可用 / 真实 KRC 解密成功 / 合成 KRC 解密成功

## 输出（裁判只回这一段）

\`\`\`
VERDICT: PASS | FAIL
REASONS:
- [判据项] 引用 manifest 字段和值
MUST_FIX:
- 要补什么证据
\`\`\`

## 判决之后

- PASS → 提交（\`git add -A evidence/$ROUND && git commit\`）
- FAIL → 按 MUST_FIX 回去补证据或修代码，**重跑 \`bash tools/dev/loop.sh $ROUND\`**，不手改判据
EOF

echo "✅ 证据包：evidence/$ROUND/manifest.json"
echo "✅ 裁判请求：$REQ"
echo ""
echo "下一步（Agent）：用 subagent 调裁判，只给 $REQ + manifest.json"
