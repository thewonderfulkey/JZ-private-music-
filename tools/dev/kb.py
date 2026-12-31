#!/usr/bin/env python3
"""项目知识库本体 CLI（跨模型、脱离 DSH 也能用；纯标准库）。

用法（仓库根目录）：
    python tools/dev/kb.py list                 # 列出全部路径卡
    python tools/dev/kb.py search 亮带 List      # 检索（索引 + 卡片正文）
    python tools/dev/kb.py show KB-0001          # 读一张卡
    python tools/dev/kb.py check                 # 校验索引/卡片/规则钩子（与 G37 同源）

规则见 docs/knowledge/README.md 与 AGENTS.md §0-C。
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import kb_lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]


def _entries(root: Path) -> tuple[list[dict], str]:
    index_path = root / kb_lib.INDEX_REL
    if not index_path.is_file():
        raise SystemExit("缺少 docs/knowledge/index.json；先按 docs/knowledge/README.md 建库")
    raw = index_path.read_text(encoding="utf-8", errors="replace")
    data = json.loads(raw)
    return list(data.get("entries", [])), raw


def cmd_list(root: Path) -> int:
    entries, _ = _entries(root)
    if not entries:
        print("（知识库为空）")
        return 0
    for entry in sorted(entries, key=lambda e: str(e.get("id", ""))):
        areas = "/".join(entry.get("areas", []))
        print(f"{entry.get('id')} [{entry.get('status')}] ({entry.get('type')}) {entry.get('title')}")
        print(f"    更新 {entry.get('updated')}  ·  {areas}  ·  {entry.get('card')}")
        print(f"    摘要：{entry.get('summary', '')}")
    return 0


def cmd_search(root: Path, terms: list[str]) -> int:
    entries, _ = _entries(root)
    terms = [t.lower() for t in terms if t.strip()]
    if not terms:
        print("用法：python tools/dev/kb.py search <关键词...>")
        return 2
    scored: list[tuple[int, dict, list[str]]] = []
    for entry in entries:
        card_rel = entry.get("card", "")
        card_path = root / card_rel if card_rel else None
        card = card_path.read_text(encoding="utf-8", errors="replace") if card_path and card_path.is_file() else ""
        meta = " ".join([
            str(entry.get("id", "")),
            str(entry.get("title", "")),
            str(entry.get("summary", "")),
            " ".join(str(c.get("note", "")) for c in entry.get("changes", []) if isinstance(c, dict)),
            " ".join(entry.get("areas", [])),
            " ".join(entry.get("keywords", [])),
            " ".join(str(x) for x in entry.get("links", [])),
        ]).lower()
        haystack = meta + "\n" + card.lower()
        score = 0
        hits: list[str] = []
        for term in terms:
            count = haystack.count(term)
            if count:
                score += count + (20 if term in " ".join(entry.get("keywords", [])).lower() else 0)
                hits.append(term)
        if score:
            scored.append((score, entry, hits))
    scored.sort(key=lambda item: (-item[0], str(item[1].get("id"))))
    if not scored:
        print("知识库无命中。若这是新的根因/口径/修法，请按 docs/knowledge/README.md 新增路径卡并登记 index.json。")
        return 0
    print(f"命中 {len(scored)} 张（按相关度）：")
    for score, entry, hits in scored[:12]:
        print(f"\n{entry.get('id')} [{entry.get('status')}] {entry.get('title')}")
        print(f"  更新 {entry.get('updated')}  ·  关键词命中：{', '.join(hits)}  ·  分数 {score}")
        print(f"  摘要：{entry.get('summary', '')}")
        changes = entry.get("changes", [])
        if changes:
            last = changes[-1]
            print(f"  最近变更：{last.get('date')} — {last.get('note')}")
        print(f"  卡片：{entry.get('card')}")
        print(f"  读它：python tools/dev/kb.py show {entry.get('id')}")
    return 0


def cmd_show(root: Path, kb_id: str) -> int:
    entries, _ = _entries(root)
    for entry in entries:
        if entry.get("id") == kb_id:
            print(f"{entry.get('id')} · {entry.get('title')}")
            print(f"更新 {entry.get('updated')} · type={entry.get('type')} status={entry.get('status')} areas={entry.get('areas')}")
            print(f"摘要：{entry.get('summary')}")
            print("修改记录：")
            for change in entry.get("changes", []):
                print(f"  - {change.get('date')}：{change.get('note')}")
            print(f"keywords={entry.get('keywords')}")
            print(f"links={entry.get('links')}")
            card_path = root / entry.get("card", "")
            if card_path.is_file():
                print("-" * 60)
                print(card_path.read_text(encoding="utf-8", errors="replace"))
            else:
                print(f"（卡片文件不存在：{entry.get('card')}）")
                return 1
            return 0
    print(f"未找到 {kb_id}")
    return 1


def cmd_check(root: Path) -> int:
    problems = kb_lib.validate(root)
    if not problems:
        entries, _ = _entries(root)
        print(f"✅ 知识库本体校验通过：{len(entries)} 张路径卡，index/卡片/规则钩子一致")
        return 0
    print(f"❌ 知识库本体校验失败：{len(problems)} 处")
    for problem in problems:
        print(f"  {problem.path}:{problem.line}: {problem.message}")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description="项目知识库本体 CLI（docs/knowledge）")
    parser.add_argument("--root", default=str(ROOT), help="仓库根目录（默认自动定位）")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list", help="列出全部路径卡")
    search = sub.add_parser("search", help="按关键词检索（索引 + 卡片正文）")
    search.add_argument("terms", nargs="+")
    show = sub.add_parser("show", help="读一张路径卡")
    show.add_argument("id")
    sub.add_parser("check", help="校验索引/卡片/规则钩子")
    args = parser.parse_args()
    root = Path(args.root).resolve()
    if args.cmd == "list":
        return cmd_list(root)
    if args.cmd == "search":
        return cmd_search(root, args.terms)
    if args.cmd == "show":
        return cmd_show(root, args.id)
    if args.cmd == "check":
        return cmd_check(root)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
