#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""UI 全量套件的分片计划（环二 ui-full）。

读 `tools/dev/ui_test_shards.json`（分片 → UI 测试类），扫描 `ios-v3/UITests/*.swift`
得到每个类里的 `func test...` 条数，输出：
  - `--matrix`：GitHub Actions `matrix=` 单行 JSON（include: shard/classes/min_tests）
  - `--list`：人读的清单
  - `--selftest`：解析与校验逻辑自检（不依赖真实仓库）

校验（任何一条不满足 → 非 0，规则变成闸）：
  - 分片里写的类必须在 ios-v3/UITests 里存在
  - 每个 UI 测试类（含 XCTestCase 的 final class）必须恰好出现在一个分片
  - 每个分片的 min_tests = 该类集中 `func test...` 的条数（防漏跑/选择器写错）
"""
import argparse
import glob
import json
import os
import re
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
UITESTS_DIR = os.path.join(ROOT, "ios-v3", "UITests")
SHARDS_PATH = os.path.join(ROOT, "tools", "dev", "ui_test_shards.json")

CLASS_RE = re.compile(r"^\s*final\s+class\s+(\w+)\s*:\s*XCTestCase\b", re.M)
TEST_RE = re.compile(r"^\s*func\s+test\w*\s*\(", re.M)


def scan_class_counts(uiteests_dir):
    """{类名: 测试条数}。类从声明处到下一个类声明（或文件尾）之间的 func test 条数。"""
    counts = {}
    for path in sorted(glob.glob(os.path.join(uiteests_dir, "*.swift"))):
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        matches = list(CLASS_RE.finditer(text))
        for i, m in enumerate(matches):
            end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
            body = text[m.start():end]
            counts[m.group(1)] = len(TEST_RE.findall(body))
    return counts


def scan_class_tests(uiteests_dir):
    """{类名: set(方法名)}；用于 --count 支持 Class/testMethod 精确子集。"""
    tests = {}
    for path in sorted(glob.glob(os.path.join(uiteests_dir, "*.swift"))):
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        matches = list(CLASS_RE.finditer(text))
        for i, m in enumerate(matches):
            end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
            body = text[m.start():end]
            tests[m.group(1)] = set(re.findall(r"^\s*func\s+(test\w*)\s*\(", body, re.M))
    return tests


def validate(shards, counts):
    errors = []
    seen = {}
    for sh in shards:
        name = sh.get("name") or ""
        classes = sh.get("classes") or []
        if not name:
            errors.append("分片缺少 name")
        if not classes:
            errors.append("分片 %s 没有 classes" % name or "(空)")
        for cls in classes:
            if cls not in counts:
                errors.append("分片 %s 写了不存在的 UI 类：%s" % (name, cls))
            if cls in seen:
                errors.append("UI 类重复分片：%s（%s 与 %s）" % (cls, seen[cls], name))
            seen[cls] = name
    for cls in sorted(counts):
        if cls not in seen:
            errors.append("UI 类未被任何分片覆盖：%s" % cls)
        elif counts[cls] <= 0:
            errors.append("UI 类没有 func test：%s" % cls)
    return errors


def build_matrix(shards, counts):
    include = []
    for sh in shards:
        classes = list(sh["classes"])
        min_tests = sum(counts.get(c, 0) for c in classes)
        include.append({
            "shard": sh["name"],
            "classes": " ".join(classes),
            "min_tests": min_tests,
        })
    return {"include": include}


def load_shards(path=SHARDS_PATH):
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    return data.get("shards") or []


def selftest():
    with tempfile.TemporaryDirectory() as tmp:
        files = {
            "A.swift": "final class AlphaUITests: XCTestCase {\n  func testOne() {}\n  func testTwo() {}\n}\nfinal class AlphaMemoryUITests: XCTestCase {\n  func testThree() {}\n}\n",
            "B.swift": "final class BetaUITests: XCTestCase {\n  func testX() {}\n}\n",
        }
        for name, text in files.items():
            with open(os.path.join(tmp, name), "w", encoding="utf-8") as fh:
                fh.write(text)
        counts = scan_class_counts(tmp)
        assert counts == {"AlphaUITests": 2, "AlphaMemoryUITests": 1, "BetaUITests": 1}, counts
        shards = [{"name": "a", "classes": ["AlphaUITests", "AlphaMemoryUITests"]},
                  {"name": "b", "classes": ["BetaUITests"]}]
        assert validate(shards, counts) == [], validate(shards, counts)
        mat = build_matrix(shards, counts)
        assert mat["include"][0]["min_tests"] == 3 and mat["include"][1]["min_tests"] == 1
        # 漏一个类必须报错
        errs = validate([{"name": "a", "classes": ["AlphaUITests"]}], counts)
        assert any("未被任何分片覆盖" in e for e in errs), errs
        # 写不存在的类必须报错
        errs = validate(shards + [{"name": "c", "classes": ["GhostUITests"]}], counts)
        assert any("不存在的 UI 类" in e for e in errs), errs
        # 重复必须报错
        errs = validate(shards + [{"name": "c", "classes": ["BetaUITests"]}], counts)
        assert any("重复分片" in e for e in errs), errs
    print("ui_plan selftest: PASS")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--matrix", action="store_true", help="输出 GitHub Actions matrix= 单行")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--shards", default=SHARDS_PATH)
    ap.add_argument("--count", default="", help="给这些类（空格分隔）算测试条数")
    ap.add_argument("--count-all", action="store_true", help="算全部类测试条数")
    args = ap.parse_args()
    if args.selftest:
        selftest()
        return 0
    counts = scan_class_counts(UITESTS_DIR)
    if args.count_all or args.count:
        names = list(counts) if args.count_all else args.count.split()
        unknown_classes = []
        missing_methods = []
        total = 0
        tests_by_class = scan_class_tests(UITESTS_DIR)
        for n in names:
            if "/" in n:
                cls, method = n.split("/", 1)
                if cls not in counts or method not in tests_by_class.get(cls, set()):
                    missing_methods.append(n)
                else:
                    total += 1
            elif n in counts:
                total += counts[n]
            else:
                unknown_classes.append(n)
        if unknown_classes or missing_methods:
            if unknown_classes:
                print("✘ 不存在的 UI 类：%s" % " ".join(unknown_classes), file=sys.stderr)
            if missing_methods:
                print("✘ 不存在的 UI 测试方法：%s" % " ".join(missing_methods), file=sys.stderr)
            return 1
        print(total)
        return 0
    shards = load_shards(args.shards)
    errors = validate(shards, counts)
    if errors:
        for e in errors:
            print("✘ " + e, file=sys.stderr)
        return 1
    mat = build_matrix(shards, counts)
    total = sum(counts.values())
    if args.matrix:
        print("matrix=" + json.dumps(mat, ensure_ascii=False, separators=(",", ":")))
        print("total=%d" % total)
    else:
        print("UI 测试类 %d 个 / 测试 %d 条 / 分片 %d 个" % (len(counts), total, len(shards)))
        for sh in mat["include"]:
            print("  %-10s min_tests=%-3d classes=%s" % (sh["shard"], sh["min_tests"], sh["classes"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
