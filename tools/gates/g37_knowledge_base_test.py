#!/usr/bin/env python3
"""G37 的考试：知识库本体契约逐条红/绿（建 fixture → 变异 → 跑闸看红/绿）。"""
from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g37_knowledge_base.py")

CARD_TEXT = """# KB-0001 · 示例路径卡

- **类型**：bug
- **领域**：示例
- **关键词**：示例, 亮带
- **状态**：active

## 现象（用户可观察）

- 示例现象

## 取证（怎么确认为真）

- 示例取证

## 根因（为什么）

- 示例根因

## 无效/错误尝试（避免重走）

- 示例无效尝试

## 有效解法（现在怎么做）

- 示例解法

## 防再犯（闸 / 结构约束）

- 示例闸

## 检索提示（下次遇到什么先看这张）

- 示例检索提示
"""

INDEX_ENTRY = {
    "id": "KB-0001",
    "title": "示例路径卡",
    "type": "bug",
    "areas": ["示例"],
    "keywords": ["示例", "亮带"],
    "status": "active",
    "card": "docs/knowledge/paths/KB-0001-demo.md",
    "created": "2026-12-25",
    "updated": "2026-12-25",
    "links": ["gate:G37"],
}


def _fixture(root: Path) -> None:
    def write(rel: str, text: str) -> None:
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    write("AGENTS.md", "## 0-C 知识库本体\n- 真源：docs/knowledge/README.md\n")
    write("docs/knowledge/README.md", "查：python tools/dev/kb.py search 关键词\n校验：python tools/dev/kb.py check\n")
    write("docs/knowledge/templates/PATH-CARD.md", CARD_TEXT)
    write("docs/knowledge/paths/KB-0001-demo.md", CARD_TEXT)
    write(
        "docs/knowledge/index.json",
        json.dumps({"version": 1, "updated": "2026-12-25", "entries": [INDEX_ENTRY]},
                   ensure_ascii=False, indent=2),
    )


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _replace(root: Path, rel: str, old: str, new: str) -> None:
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"夹具错误：{rel} 找不到 {old!r}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _append(root: Path, rel: str, extra: str) -> None:
    path = root / rel
    path.write_text(path.read_text(encoding="utf-8") + extra, encoding="utf-8")


def _set_index(root: Path, mutate) -> None:
    path = root / "docs/knowledge/index.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    mutate(data)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, (proc.stdout + proc.stderr).strip()


def _case(name: str, mutate, expect_red: bool = True) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _fixture(root)
        mutate(root)
        code, out = _run(root)
        if expect_red and code == 0:
            raise SystemExit(f"✘ {name}：应红但绿了\n{out}")
        if not expect_red and code != 0:
            raise SystemExit(f"✘ {name}：应绿但红了\n{out}")


def main() -> int:
    _case("齐全（知识库契约全部满足）", lambda r: None, expect_red=False)

    _case("缺整个 docs/knowledge", lambda r: __import__("shutil").rmtree(r / "docs"))
    _case("缺 index.json", lambda r: (r / "docs/knowledge/index.json").unlink())
    _case("index.json 不是合法 JSON",
          lambda r: _write(r, "docs/knowledge/index.json", "{not json"))
    _case("entries 为空", lambda r: _set_index(r, lambda d: d.__setitem__("entries", [])))
    _case("缺少必填字段 keywords",
          lambda r: _set_index(r, lambda d: d["entries"][0].pop("keywords")))
    _case("type 非法",
          lambda r: _set_index(r, lambda d: d["entries"][0].__setitem__("type", "随便")))
    _case("status 非法",
          lambda r: _set_index(r, lambda d: d["entries"][0].__setitem__("status", "done")))
    _case("id 非法",
          lambda r: _set_index(r, lambda d: d["entries"][0].__setitem__("id", "XB-1")))
    _case("id 重复",
          lambda r: _set_index(r, lambda d: d["entries"].append(dict(d["entries"][0]))))
    _case("索引指向不存在的卡片",
          lambda r: _set_index(
              r, lambda d: d["entries"][0].__setitem__(
                  "card", "docs/knowledge/paths/KB-0001-missing.md")))
    _case("卡片文件不在索引里（索引不是唯一清单）",
          lambda r: _write(r, "docs/knowledge/paths/KB-0002-extra.md",
                           CARD_TEXT.replace("KB-0001", "KB-0002")))
    _case("卡片缺 `## 根因` 章节",
          lambda r: _replace(r, "docs/knowledge/paths/KB-0001-demo.md", "## 根因（为什么）", "## 原因"))
    _case("卡片缺 `## 防再犯` 章节",
          lambda r: _replace(r, "docs/knowledge/paths/KB-0001-demo.md", "## 防再犯（闸 / 结构约束）", "## 以后注意"))
    _case("卡片首行没有 id",
          lambda r: _replace(r, "docs/knowledge/paths/KB-0001-demo.md", "# KB-0001 · ", "# "))
    _case("卡片文件名不以 id 开头",
          lambda r: (r / "docs/knowledge/paths/KB-0001-demo.md").rename(
              r / "docs/knowledge/paths/demo-card.md"))
    _case("README 没给 kb.py search 命令",
          lambda r: _replace(r, "docs/knowledge/README.md", "kb.py search", "手动找"))
    _case("README 没给 kb.py check 命令",
          lambda r: _replace(r, "docs/knowledge/README.md", "kb.py check", "手动校验"))
    _case("缺模板",
          lambda r: (r / "docs/knowledge/templates/PATH-CARD.md").unlink())
    _case("AGENTS.md 没引用知识库",
          lambda r: _write(r, "AGENTS.md", "## 0-C\n- 这里没有引用\n"))
    _case("缺 AGENTS.md", lambda r: (r / "AGENTS.md").unlink())

    print("G37 考试：全部通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
