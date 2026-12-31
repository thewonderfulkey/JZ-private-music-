"""项目知识库本体校验（唯一实现；tools/dev/kb.py check 与 G37 闸共用）。

规则见 docs/knowledge/README.md（唯一真源在仓库，DSH 知识库只是镜像）。
本文件只用标准库，不联网、不写文件。
"""
from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

KB_DIR = "docs/knowledge"
INDEX_REL = f"{KB_DIR}/index.json"
CARD_DIR = f"{KB_DIR}/paths"
TEMPLATE_REL = f"{KB_DIR}/templates/PATH-CARD.md"
README_REL = f"{KB_DIR}/README.md"
AGENTS_REL = "AGENTS.md"
HANDOFF_TEMPLATE_REL = "docs/dev/HANDOFF-TEMPLATE.md"
PROCESS_CARD_REL = f"{CARD_DIR}/KB-0007-knowledge-base-iteration.md"

REQUIRED_FIELDS = (
    "id", "title", "summary", "type", "areas", "keywords", "status", "card",
    "created", "updated", "changes", "links",
)
REQUIRED_SECTIONS = ("## 现象", "## 取证", "## 根因", "## 有效解法", "## 防再犯")
ALLOWED_TYPES = ("bug", "rule", "solution", "method", "process")
ALLOWED_STATUS = ("active", "superseded", "deprecated")
ID_RE = re.compile(r"^KB-\d{4}$")


@dataclass(frozen=True)
class Problem:
    path: str
    line: int
    message: str


def _line_of(text: str, needle: str, default: int = 1) -> int:
    pos = text.find(needle)
    if pos < 0:
        return default
    return text.count("\n", 0, pos) + 1


def _nonempty_str_list(value: object) -> bool:
    return (
        isinstance(value, list)
        and bool(value)
        and all(isinstance(item, str) and item.strip() for item in value)
    )


def validate(root: Path) -> list[Problem]:
    """校验 root 下的知识库本体；返回问题列表（空 = 通过）。"""
    problems: list[Problem] = []
    root = Path(root)

    index_path = root / INDEX_REL
    if not index_path.is_file():
        return [Problem(INDEX_REL, 1, "缺少知识库索引 docs/knowledge/index.json")]
    raw_index = index_path.read_text(encoding="utf-8", errors="replace")
    try:
        index = json.loads(raw_index)
    except json.JSONDecodeError as exc:
        return [Problem(INDEX_REL, exc.lineno, f"index.json 不是合法 JSON：{exc.msg}")]
    if not isinstance(index, dict) or not isinstance(index.get("entries"), list):
        return [Problem(INDEX_REL, 1, "index.json 顶层必须是含 entries 数组的对象")]

    entries = index["entries"]
    if not entries:
        problems.append(Problem(INDEX_REL, 1, "index.json 的 entries 不能为空（至少一张路径卡）"))

    seen_ids: set[str] = set()
    seen_cards: set[str] = set()
    for position, entry in enumerate(entries):
        where = f"entries[{position}]"
        if not isinstance(entry, dict):
            problems.append(Problem(INDEX_REL, 1, f"{where} 必须是对象"))
            continue
        missing = [field for field in REQUIRED_FIELDS if field not in entry]
        if missing:
            problems.append(Problem(INDEX_REL, 1, f"{where} 缺少必填字段：{', '.join(missing)}"))
            continue
        entry_id = entry.get("id")
        if not isinstance(entry_id, str) or not ID_RE.match(entry_id):
            problems.append(Problem(INDEX_REL, 1, f"{where}.id 必须是 KB-XXXX：{entry_id!r}"))
            continue
        line = _line_of(raw_index, f'"{entry_id}"')
        if entry_id in seen_ids:
            problems.append(Problem(INDEX_REL, line, f"id 重复：{entry_id}"))
        seen_ids.add(entry_id)

        if not isinstance(entry.get("title"), str) or not entry["title"].strip():
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.title 不能为空"))
        if not isinstance(entry.get("summary"), str) or not entry["summary"].strip():
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.summary 不能为空（1–2 句摘要，先读它再决定是否读全文）"))
        changes = entry.get("changes")
        if not isinstance(changes, list) or not changes:
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes 必须是非空数组（修改记录）"))
        else:
            change_dates: list[str] = []
            for idx, change in enumerate(changes):
                if not isinstance(change, dict):
                    problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes[{idx}] 必须是 {{date, note}} 对象"))
                    continue
                date = change.get("date")
                note = change.get("note")
                if not isinstance(date, str) or not re.match(r"^\d{4}-\d{2}-\d{2}$", date):
                    problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes[{idx}].date 必须是 YYYY-MM-DD"))
                else:
                    change_dates.append(date)
                if not isinstance(note, str) or not note.strip():
                    problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes[{idx}].note 不能为空"))
            if change_dates:
                if change_dates != sorted(change_dates):
                    problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes 日期必须按升序排列"))
                if change_dates[-1] != entry.get("updated"):
                    problems.append(Problem(INDEX_REL, line, f"{entry_id}.changes 最新日期必须等于 updated（{entry.get('updated')!r}）"))
        if entry.get("type") not in ALLOWED_TYPES:
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.type 非法：{entry.get('type')!r}"))
        if entry.get("status") not in ALLOWED_STATUS:
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.status 非法：{entry.get('status')!r}"))
        if not _nonempty_str_list(entry.get("areas")):
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.areas 必须是非空字符串数组"))
        if not _nonempty_str_list(entry.get("keywords")):
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.keywords 必须是非空字符串数组（检索靠它）"))
        if not isinstance(entry.get("links"), list):
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.links 必须是数组"))
        for date_field in ("created", "updated"):
            value = entry.get(date_field)
            if not isinstance(value, str) or not re.match(r"^\d{4}-\d{2}-\d{2}$", value):
                problems.append(Problem(INDEX_REL, line, f"{entry_id}.{date_field} 必须是 YYYY-MM-DD"))

        card_rel = entry.get("card")
        if not isinstance(card_rel, str) or not card_rel.startswith(CARD_DIR + "/"):
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.card 必须位于 {CARD_DIR}/ 下"))
            continue
        if card_rel in seen_cards:
            problems.append(Problem(INDEX_REL, line, f"card 被多个条目引用：{card_rel}"))
        seen_cards.add(card_rel)
        card_path = root / card_rel
        if not card_path.is_file():
            problems.append(Problem(INDEX_REL, line, f"{entry_id}.card 指向的卡片不存在：{card_rel}"))
            continue
        if not card_path.name.startswith(entry_id + "-"):
            problems.append(Problem(card_rel, 1, f"卡片文件名必须以 {entry_id}- 开头"))
        card_text = card_path.read_text(encoding="utf-8", errors="replace")
        first_line = card_text.strip().splitlines()[0] if card_text.strip() else ""
        if entry_id not in first_line or not first_line.startswith("# "):
            problems.append(Problem(card_rel, 1, f"卡片首行必须是以 `# ` 开头且包含 {entry_id} 的标题"))
        for section in REQUIRED_SECTIONS:
            if section not in card_text:
                problems.append(Problem(card_rel, 1, f"卡片缺少必填章节 `{section}`"))

    card_dir = root / CARD_DIR
    if card_dir.is_dir():
        for card_path in sorted(card_dir.glob("*.md")):
            rel = card_path.relative_to(root).as_posix()
            if rel not in seen_cards:
                problems.append(Problem(rel, 1, "路径卡未在 docs/knowledge/index.json 登记（索引是唯一清单）"))

    readme_path = root / README_REL
    if not readme_path.is_file():
        problems.append(Problem(README_REL, 1, "缺少知识库说明 docs/knowledge/README.md"))
    else:
        readme = readme_path.read_text(encoding="utf-8", errors="replace")
        for needle, why in (
            ("kb.py search", "README 必须给出开工前检索命令 `python tools/dev/kb.py search <关键词>`"),
            ("kb.py check", "README 必须给出校验命令 `python tools/dev/kb.py check`"),
            ("### 0f 每轮固定判定门", "README 必须保留 §0f「每轮固定判定门」（每轮更新/未更新都要汇报）"),
            ("KB 本轮：已更新", "README §0f 必须给出「KB 本轮：已更新」汇报话术"),
            ("KB 本轮：未更新", "README §0f 必须给出「KB 本轮：未更新（原因）」汇报话术"),
        ):
            if needle not in readme:
                problems.append(Problem(README_REL, 1, why))

    template_path = root / TEMPLATE_REL
    if not template_path.is_file():
        problems.append(Problem(TEMPLATE_REL, 1, "缺少路径卡模板 docs/knowledge/templates/PATH-CARD.md"))
    else:
        template = template_path.read_text(encoding="utf-8", errors="replace")
        for section in REQUIRED_SECTIONS:
            if section not in template:
                problems.append(Problem(TEMPLATE_REL, 1, f"模板缺少必填章节 `{section}`"))

    agents_path = root / AGENTS_REL
    if not agents_path.is_file():
        problems.append(Problem(AGENTS_REL, 1, "缺少 AGENTS.md（无法把知识库先查/必写挂到会话开场）"))
    else:
        agents = agents_path.read_text(encoding="utf-8", errors="replace")
        if "docs/knowledge/" not in agents:
            problems.append(Problem(AGENTS_REL, 1, "AGENTS.md 必须引用 docs/knowledge/（0-C 知识库硬规则）"))
        for needle, why in (
            ("每轮固定判定门", "AGENTS.md §0-C 必须保留「每轮固定判定门」（老板 2026-12-27 硬规则）"),
            ("KB 本轮：", "AGENTS.md §0-C 必须要求每轮汇报 `KB 本轮：已更新/未更新` 二选一结论"),
            ("判定标准随反馈迭代", "AGENTS.md §0-C 必须保留「判定标准随老板反馈迭代」规则"),
        ):
            if needle not in agents:
                problems.append(Problem(AGENTS_REL, 1, why))

    handoff_path = root / HANDOFF_TEMPLATE_REL
    if not handoff_path.is_file():
        problems.append(Problem(HANDOFF_TEMPLATE_REL, 1, "缺少 docs/dev/HANDOFF-TEMPLATE.md（每轮 KB 结论必须进交接单）"))
    else:
        handoff = handoff_path.read_text(encoding="utf-8", errors="replace")
        for needle, why in (
            ("KB 本轮：已更新", "HANDOFF 模板 §5b 必须要求 `KB 本轮：已更新 …` 结论"),
            ("KB 本轮：未更新", "HANDOFF 模板 §5b 必须要求 `KB 本轮：未更新（原因）` 结论"),
            ("规则迭代记录", "HANDOFF 模板 §5b 必须写明老板推翻未更新时更新 KB-0007 规则迭代记录"),
        ):
            if needle not in handoff:
                problems.append(Problem(HANDOFF_TEMPLATE_REL, 1, why))

    process_card = root / PROCESS_CARD_REL
    if not process_card.is_file():
        problems.append(Problem(PROCESS_CARD_REL, 1, "缺少 KB-0007 流程卡（每轮固定判定门与规则迭代必须可查）"))
    else:
        process = process_card.read_text(encoding="utf-8", errors="replace")
        for needle, why in (
            ("每轮固定判定门", "KB-0007 必须保留「每轮固定判定门」"),
            ("规则迭代记录", "KB-0007 必须保留「规则迭代记录」（老板反馈推翻未更新时的纠偏留痕）"),
        ):
            if needle not in process:
                problems.append(Problem(PROCESS_CARD_REL, 1, why))

    return problems
