#!/usr/bin/env python3
"""M0 静态闸总入口：依次跑全部闸（当前 33 道）+ 33 场考试，全绿才 exit 0。

每道闸的规则在 `<gate>.py`，考试在 `<gate>_test.py`；没有考试的闸不许合。
本脚本只做调度（子进程 + sys.executable），不自己实现任何规则。

用法（仓库根目录）：python tools/gates/run_all.py
退出码 0 = 全绿；1 = 有红。
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
import unicodedata
from pathlib import Path

GATE_DIR = Path(__file__).resolve().parent
DEFAULT_ROOT = GATE_DIR.parent.parent

GATES = (
    ("G01", "内联数字", "g01_inline_numbers.py"),
    ("G02", "视图层禁用 API", "g02_view_layer_apis.py"),
    ("G03", "静默失败", "g03_silent_failure.py"),
    ("G05", "单例白名单", "g05_singleton_whitelist.py"),
    ("G06", "规模上限", "g06_size_limit.py"),
    ("G07", "焦点结构", "g07_focus_structure.py"),
    ("G09", "第二套身份", "g09_identity_second_source.py"),
    ("G10", "诊断进判断", "g10_diagnostics_read.py"),
    ("G12", "设计令牌", "g12_design_tokens.py"),
    ("G13", "文档追溯", "g13_doc_trace.py"),
    ("G15", "错误文案", "g15_error_copy.py"),
    ("G16", "队列入口", "g16_queue_entry.py"),
    ("G17", "收藏第二源", "g17_favorite_second_source.py"),
    ("G18", "下载第二源", "g18_download_second_source.py"),
    ("G19", "依赖方向", "g19_dependency_direction.py"),
    ("G20", "导入第二源", "g20_import_second_source.py"),
    ("G21", "设置第二源", "g21_settings_second_source.py"),
    ("G22", "发现第二源", "g22_discover_second_source.py"),
    ("G23", "B站展示身份", "g23_bili_identity.py"),
    ("G24", "识曲第二源/隐私", "g24_recognize_second_source.py"),
    ("G25", "心动第二源", "g25_heartbeat_second_source.py"),
    ("G26", "助眠第二源/占位/源隔离/资产落点/Demo", "g26_sleep_second_source.py"),
    ("G27", "音频 owner / NowPlaying", "g27_audio_owner.py"),
    ("G28", "系统面单一源", "g28_system_single_source.py"),
    ("G29", "导出诊断约束", "g29_diagnostics_export.py"),
    # P14 UI 门（阶段1/2）：资源门（图标/启动屏/Info）、调参隔离门、主色单源门。
    ("G30", "UI 资源门（图标/启动屏/Info）", "g30_ui_assets.py"),
    ("G31", "调参隔离门（JZ_UI_TUNING）", "g31_tuning_isolation.py"),
    ("G32", "主色单源门（朱砂/AccentColor/根tint）", "g32_accent_single_source.py"),
    # M8-6 对齐契约门：行/搜索/导入/封面/歌单/旧架构（老板 2026-12-21 逐项对齐那 7 条 + PM 未点名项）。
    ("G33", "M8-6 对齐契约门（行/搜索/导入/封面/歌单）", "g33_alignment_contracts.py"),
    # M8-8 播放/歌词/行统一/歌单广场契约门（老板 2026-12-24 五条 + 四条拍板）。
    ("G34", "M8-8 播放/歌词/行统一/广场契约", "g34_m8_8_contracts.py"),
    # M8-9 本地导入歌词源契约门（2026-12-25 真机“暂无歌词”回归）。
    ("G35", "M8-9 本地导入歌词源契约", "g35_local_lyrics.py"),
    # M8-10 交互整改契约门（2026-12-25 老板 15 项反馈）。
    ("G36", "M8-10 交互整改契约", "g36_m8_10_contracts.py"),
    # 知识库本体契约门（2026-12-25 老板 23:31：发现问题就记“路径”，跨模型长期记忆）。
    ("G37", "知识库本体契约", "g37_knowledge_base.py"),
    # 身份两类问题契约门（2027-01-02 T124：歌手别名同录音 vs 相似歌手/不同版本；KB-0063/KB-0064）。
    ("G38", "身份两类问题契约", "g38_identity_two_classes.py"),
)
TESTS = (
    ("G01", "G01 考试", "g01_inline_numbers_test.py"),
    ("G02", "G02 考试", "g02_view_layer_apis_test.py"),
    ("G03", "G03 考试", "g03_silent_failure_test.py"),
    ("G05", "G05 考试", "g05_singleton_whitelist_test.py"),
    ("G06", "G06 考试", "g06_size_limit_test.py"),
    ("G07", "G07 考试", "g07_focus_structure_test.py"),
    ("G09", "G09 考试", "g09_identity_second_source_test.py"),
    ("G10", "G10 考试", "g10_diagnostics_read_test.py"),
    ("G12", "G12 考试", "g12_design_tokens_test.py"),
    ("G13", "G13 考试", "g13_doc_trace_test.py"),
    ("G15", "G15 考试", "g15_error_copy_test.py"),
    ("G16", "G16 考试", "g16_queue_entry_test.py"),
    ("G17", "G17 考试", "g17_favorite_second_source_test.py"),
    ("G18", "G18 考试", "g18_download_second_source_test.py"),
    ("G19", "G19 考试", "g19_dependency_direction_test.py"),
    ("G20", "G20 考试", "g20_import_second_source_test.py"),
    ("G21", "G21 考试", "g21_settings_second_source_test.py"),
    ("G22", "G22 考试", "g22_discover_second_source_test.py"),
    ("G23", "G23 考试", "g23_bili_identity_test.py"),
    ("G24", "G24 考试", "g24_recognize_second_source_test.py"),
    ("G25", "G25 考试", "g25_heartbeat_second_source_test.py"),
    ("G26", "G26 考试", "g26_sleep_second_source_test.py"),
    ("G27", "G27 考试", "g27_audio_owner_test.py"),
    ("G28", "G28 考试", "g28_system_single_source_test.py"),
    ("G29", "G29 考试", "g29_diagnostics_export_test.py"),
    ("G30", "G30 考试", "g30_ui_assets_test.py"),
    ("G31", "G31 考试", "g31_tuning_isolation_test.py"),
    ("G32", "G32 考试", "g32_accent_single_source_test.py"),
    ("G33", "G33 考试", "g33_alignment_contracts_test.py"),
    ("G34", "G34 考试", "g34_m8_8_contracts_test.py"),
    ("G35", "G35 考试", "g35_local_lyrics_test.py"),
    ("G36", "G36 考试", "g36_m8_10_contracts_test.py"),
    ("G37", "G37 考试", "g37_knowledge_base_test.py"),
    ("G38", "G38 考试", "g38_identity_two_classes_test.py"),
)


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _display_width(text: str) -> int:
    width = 0
    for char in text:
        width += 2 if unicodedata.east_asian_width(char) in ("W", "F") else 1
    return width


def _pad(text: str, width: int) -> str:
    return text + " " * max(0, width - _display_width(text))


def _run(script: str, *args: str) -> tuple[int, str]:
    env = dict(os.environ)
    env["PYTHONDONTWRITEBYTECODE"] = "1"  # 别在仓库里留 __pycache__
    proc = subprocess.run(
        [sys.executable, str(GATE_DIR / script), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=300,
        env=env,
    )
    output = (proc.stdout + proc.stderr).strip()
    return proc.returncode, output


def main() -> int:
    _force_utf8()
    parser = argparse.ArgumentParser(description="M0 静态闸总入口")
    parser.add_argument("--root", default=None, help="仓库根（默认从本文件上溯两级）")
    args = parser.parse_args()
    root = Path(args.root).resolve() if args.root else DEFAULT_ROOT
    if not root.is_dir():
        print(f"❌ 仓库根不存在：{root}")
        return 1

    started = time.monotonic()
    results: list[tuple[str, str, int, str]] = []  # (编号, 名称, exit, 输出)

    for code, title, script in GATES:
        exit_code, output = _run(script, "--root", str(root))
        results.append((code, title, exit_code, output))
    for code, title, script in TESTS:
        exit_code, output = _run(script)
        results.append((code, title, exit_code, output))

    elapsed = time.monotonic() - started
    print(f"M0 静态闸（{len(GATES)} 道闸 + {len(TESTS)} 场考试；"
          "规则与考试同源：<gate>.py / <gate>_test.py）")
    label_width = max(_display_width(title) for _, title, _, _ in results) + 2
    for code, title, exit_code, _output in results:
        status = "✅ PASS" if exit_code == 0 else f"❌ FAIL（exit {exit_code}）"
        print(f"  {code:<4} {_pad(title, label_width)} {status}")

    failures = [row for row in results if row[2] != 0]
    print()
    if failures:
        print(f"❌ 未通过 {len(failures)} 项：")
        for code, title, exit_code, output in failures:
            print(f"\n── {code} {title}（exit {exit_code}）──")
            for line in output.splitlines():
                print("  " + line)
        print(f"\n共 {len(results)} 项，红 {len(failures)} 项；用时 {elapsed:.1f}s")
        return 1

    print(f"✅ 全绿：{len(GATES)} 道闸 + {len(TESTS)} 场考试，共 {len(results)} 项；"
          f"用时 {elapsed:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
