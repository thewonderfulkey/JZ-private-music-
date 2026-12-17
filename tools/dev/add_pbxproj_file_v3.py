# -*- coding: utf-8 -*-
"""把新 Swift 文件登记进 ios-v3 的薄工程（四处：BuildFile / FileRef / 组 / Sources 阶段）。

用法：python tools/dev/add_pbxproj_file_v3.py --file SearchFocusUITests.swift --group UITests --anchor JZMusicHelperUITests.swift
说明：锚点的 ID 从工程里现查（不写死），只在目标文件尚未登记时插入；新 ID 从现有最大 AA… 递增。
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PBXPROJ = ROOT / "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"

ID_RE = r"(AA[0-9A-F]{22})"


def find_id(text: str, pattern: str, what: str) -> str:
    match = re.search(pattern, text)
    if not match:
        raise SystemExit(f"{what} 锚点不存在")
    return match.group(1)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--file", required=True)
    parser.add_argument("--group", required=True)
    parser.add_argument("--anchor", required=True)
    args = parser.parse_args()

    text = PBXPROJ.read_text(encoding="utf-8", newline="")
    if f"/* {args.file} */" in text:
        print(f"already registered: {args.file}")
        return 0

    ids = [int(x, 16) for x in re.findall(r"\bAA([0-9A-F]{22})\b", text)]
    next_id = max(ids) + 1
    file_ref = f"AA{next_id:022X}"
    build_file = f"AA{next_id + 1:022X}"
    newline = "\r\n" if "\r\n" in text else "\n"

    build_id = find_id(
        text,
        rf"{ID_RE} /\* {re.escape(args.anchor)} in Sources \*/ = \{{isa = PBXBuildFile;",
        f"PBXBuildFile {args.anchor}",
    )
    ref_id = find_id(
        text,
        rf"{ID_RE} /\* {re.escape(args.anchor)} \*/ = \{{isa = PBXFileReference;",
        f"PBXFileReference {args.anchor}",
    )

    build_anchor = (
        f"\t\t{build_id} /* {args.anchor} in Sources */ = "
        f"{{isa = PBXBuildFile; fileRef = {ref_id} /* {args.anchor} */; }};"
    )
    if build_anchor not in text:
        raise SystemExit(f"PBXBuildFile 行与预期格式不符：{args.anchor}")
    build_line = (
        f"\t\t{build_file} /* {args.file} in Sources */ = "
        f"{{isa = PBXBuildFile; fileRef = {file_ref} /* {args.file} */; }};"
    )
    text = text.replace(build_anchor, build_anchor + newline + build_line, 1)

    ref_anchor = (
        f"\t\t{ref_id} /* {args.anchor} */ = "
        f"{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; "
        f"path = {args.anchor}; sourceTree = \"<group>\"; }};"
    )
    if ref_anchor not in text:
        raise SystemExit(f"PBXFileReference 行与预期格式不符：{args.anchor}")
    # pbxproj 是旧式 plist：path 含 `+`/空格等特殊字符必须加引号（2026-12-17：AppContainer+Heartbeat.swift 实测）。
    quoted = args.file if re.fullmatch(r"[A-Za-z0-9_.-]+", args.file) else f'"{args.file}"'
    ref_line = (
        f"\t\t{file_ref} /* {args.file} */ = "
        f"{{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; "
        f"path = {quoted}; sourceTree = \"<group>\"; }};"
    )
    text = text.replace(ref_anchor, ref_anchor + newline + ref_line, 1)

    group_anchor = f"\t\t\t\t{ref_id} /* {args.anchor} */,"
    if group_anchor not in text:
        raise SystemExit(f"组 children 锚点不存在：{args.anchor}（group={args.group}）")
    text = text.replace(group_anchor, group_anchor + newline + f"\t\t\t\t{file_ref} /* {args.file} */,", 1)

    sources_anchor = f"\t\t\t\t{build_id} /* {args.anchor} in Sources */,"
    if sources_anchor not in text:
        raise SystemExit(f"Sources 阶段锚点不存在：{args.anchor}")
    text = text.replace(sources_anchor, sources_anchor + newline + f"\t\t\t\t{build_file} /* {args.file} in Sources */,", 1)

    PBXPROJ.write_text(text, encoding="utf-8", newline="")
    print(f"registered {args.file}: fileRef={file_ref} buildFile={build_file}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
