#!/usr/bin/env python3
"""G37 知识库本体契约（2026-12-25，老板 23:31）。

背景：老板要求把每次发现/解决的有价值“路径”沉淀成跨模型、脱离 DSH 也能用的项目知识库本体，
不能只靠 skills / 会话上下文；每次发现即记录，绝不重犯。

规则（校验逻辑唯一实现在 tools/dev/kb_lib.py，与 `python tools/dev/kb.py check` 共用）：
  R1  docs/knowledge/index.json 合法、entries 非空、必填字段齐全（含 summary/changes）、枚举合法、id 唯一；summary 非空、changes 非空且日期/note 合法、日期升序且最新日期=updated
  R2  索引 ↔ paths/*.md 双向一致；卡片文件名带 id、首行是 `# KB-XXXX` 标题、必含五章节
      （## 现象 / ## 取证 / ## 根因 / ## 有效解法 / ## 防再犯）
  R3  docs/knowledge/README.md 给出 `kb.py search` 与 `kb.py check`、§0f 每轮固定判定门与二选一汇报话术；
      模板存在且含五章节
  R4  AGENTS.md 引用 docs/knowledge/，并保留每轮固定判定门 / 二选一汇报 / 规则随反馈迭代
      （把先查、必写、每轮必报挂到每个会话开场；老板 2026-12-27 追加）
  R5  HANDOFF 模板 §5b 必须保留 KB 本轮二选一结论与 KB-0007 规则迭代记录；
      KB-0007 流程卡必须保留每轮固定判定门与规则迭代记录（规则本身不可被删）
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "dev"))
import kb_lib  # noqa: E402
from gate_util import ScanResult, Violation, main_gate  # noqa: E402

GATE_ID = "G37"
TITLE = "知识库本体契约"


def scan(root: Path, _opts) -> ScanResult:
    problems = kb_lib.validate(root)
    violations = [
        Violation(path=problem.path, line=problem.line, rule=GATE_ID, message=problem.message)
        for problem in problems
    ]
    # R6 双裁判与症状掩盖（T44，2026-12-27 老板质疑裁判盲区后）
    agents = root / "AGENTS.md"
    agents_text = agents.read_text(encoding="utf-8", errors="replace") if agents.is_file() else ""
    if "功能裁判" not in agents_text or "症状掩盖" not in agents_text or "双裁判" not in agents_text:
        violations.append(Violation(
            path="AGENTS.md", line=1, rule=GATE_ID,
            message="AGENTS.md 必须保留 §0-D：双裁判（证据对账 + 功能裁判）与「症状掩盖 = FAIL」（T44）"))
    judge = root / "tools/dev/judge-v3.md"
    judge_text = judge.read_text(encoding="utf-8", errors="replace") if judge.is_file() else ""
    if "功能裁判" not in judge_text or "FUNCTIONAL_VERDICT" not in judge_text:
        violations.append(Violation(
            path="tools/dev/judge-v3.md", line=1, rule=GATE_ID,
            message="judge-v3.md 必须保留功能裁判模板与 FUNCTIONAL_VERDICT 输出格式（T44）"))
    card_dir = root / kb_lib.CARD_DIR
    cards = len(list(card_dir.glob("*.md"))) if card_dir.is_dir() else 0
    return ScanResult(
        violations=violations,
        detail=f"知识库路径卡 {cards} 张；{len(violations)} 处违反",
    )


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
