#!/usr/bin/env python3
"""M8-S1 `evidence_m8.py` 自测（不碰设备/不联网/不写仓库 evidence/v3-M8；全部在 tempfile 里）。

用法（仓库根）：`py -3.14 tools/dev/m8_s1_evidence_selftest.py`
退出码：0 = 全部 PASS；1 = 有 FAIL（逐项打印 `FAIL <name>`）。

做法：
1. 在 `tempfile.TemporaryDirectory` 里 `git init` 一个临时仓库（commit 时间固定 2026-12-19T00:00:00Z），
   合成 `evidence/v3-M8/` 预设备夹具：
   - `local-verify.txt`（`✔ 1/2`、`✔ 2/2`、`判据全过`、`Executed 1500 tests, with 0 failures`）；
   - `gates.txt`（25 道闸 + 25 场考试、`✅ 全绿`、`pbxproj 检查通过：132 个对象，4 个 target`）；
   - `swift-test.txt`（`Test Suite 'All tests' passed` + `Executed 1500 tests, with 0 failures`，
     配套 `tools/dev/test_baseline.txt` 的 `min_tests=1500`）；
   - `simulator/build/a1-drill-result.log`（A–D + `A-1 演练通过`）；
   - `simulator/build/v3-uitest.log`（`TEST SUCCEEDED` + 末条 `Executed 113 tests, with 0 failures`）；
   - `g28-g29-system-drill.log`（`HEAD：`、M1–M4、`G28 红`/`G29 红`、真实仓库 exit=0、结束行含 `用时 12.3s`）；
   - `ci/{run.json, jobs.json}`（run conclusion=success、4 job 全 success、head_sha=commit）；
   - `ipa/JZ-Music-v2.5.0-<sha7>-r81-ios-unsigned.ipa`（假 bytes）；
   - 3 张 `simulator/evidence-v3-shots/**/*.png`（假 PNG 字节，mtime 02:00 / 02:30 / 03:00 UTC）。
2. 断言：8 条 criteria 全 ok、ci ok（4 job、head_sha==commit）、screenshots 3 张、first/last_captured_at、
   git.commit 归一化为完整 sha / changed_files、默认输出 `manifest-pre-device-<sha8>.json`、时间链口径、
   `screenshots`/`evidence` 路径为 posix；`--check`/`--slice sys`/`--dry-run`/CLI 子进程实跑。
3. 逐项坏例（`--check` 必须退出 1 且对应 criterion `ok=false`，不静默跳过）：
   缺 local-verify / gates 数字 24+24 / swift 有 failures / swift 有 skipped / swift 低于 baseline /
   UI 有 `Test Case .* failed` / UI 缺 `TEST SUCCEEDED` / 演练缺结束行 / 演练缺 HEAD /
   CI 失败 job / CI run conclusion 失败 / CI head_sha 不匹配 / CI job < 4 / 缺 CI 文件 /
   缺 ipa / ipa 空文件。
4. 时间链：预设备 mtime 早于 commit 默认不判红（记录 `mtime_before_commit` + warning），`--strict-time` 判红。
5. `device/system`：`--device` 缺目录 → 红；合成 `checks.json`（5 checks 全 true / 3 runs PASS / issues=[] /
   unverified=2）→ 自动检测进入真机模式、默认写 `manifest.json`、第 9 条 criterion ok、截图含真机图；
   再逐项坏例：check false / issues 非空 / run FAIL / 缺 checks.json（仅 manual-report.md 不替代）/
   真机截图早于 commit / checks.json mtime 早于 commit / 坏 JSON；dict 形 checks 兼容。
"""
from __future__ import annotations

import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEV = ROOT / "tools" / "dev"
if str(DEV) not in sys.path:
    sys.path.insert(0, str(DEV))

import evidence_m8 as m  # noqa: E402

ROUND = "v3-M8"
EVIDENCE_REL = f"evidence/{ROUND}"
COMMIT_TS = "2026-12-19T00:00:00+00:00"
T_BEFORE = "2026-12-18T23:00:00+00:00"  # 早于 commit
T_1 = "2026-12-19T01:00:00+00:00"
T_1_30 = "2026-12-19T01:30:00+00:00"
T_2 = "2026-12-19T02:00:00+00:00"
T_2_30 = "2026-12-19T02:30:00+00:00"
T_3 = "2026-12-19T03:00:00+00:00"
T_3_10 = "2026-12-19T03:10:00+00:00"
T_3_20 = "2026-12-19T03:20:00+00:00"
T_3_40 = "2026-12-19T03:40:00+00:00"
T_4 = "2026-12-19T04:00:00+00:00"

GATE_IDS = ["01", "02", "03", "05", "06", "07", "09", "10", "12", "13", "15", "16", "17",
            "18", "19", "20", "21", "22", "23", "24", "25", "26", "27", "28", "29"]
PRE_CRITERIA = [
    "local-verify.txt",
    "gates.txt",
    "swift-test.txt",
    "build/a1-drill-result.log",
    "build/v3-uitest.log",
    "g28-g29-system-drill.log",
    "ci",
    "ipa",
]
DEVICE_CRITERIA = PRE_CRITERIA + ["device/system"]
DEVICE_CHECK_IDS = [
    "sys.pre.launch",
    "sys.about.version",
    "sys.about.export_cta",
    "sys.export.ui_result",
    "sys.multi.local_only",
]
DEVICE_RUN_IDS = ["pre", "d_e/about", "d_e/export", "d_e/share", "d_e/deeplink", "cleanup"]


# ── 时间/文件 helper ──────────────────────────────────────────────────────────────────


def _ts(value: str) -> float:
    return datetime.fromisoformat(value).timestamp()


def write_text(path: Path, text: str, mtime: str = T_1) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    stamp = _ts(mtime)
    os.utime(path, (stamp, stamp))


def write_bytes(path: Path, data: bytes, mtime: str = T_1) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    stamp = _ts(mtime)
    os.utime(path, (stamp, stamp))


def write_json(path: Path, payload, mtime: str = T_1) -> None:
    write_text(path, json.dumps(payload, ensure_ascii=False, indent=2) + "\n", mtime)


def restore(path: Path, saved: tuple[bytes, float]) -> None:
    data, stamp = saved
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    os.utime(path, (stamp, stamp))


def _backup(path: Path) -> tuple[bytes, float]:
    return path.read_bytes(), path.stat().st_mtime


@contextlib.contextmanager
def text_patch(path: Path, old: str, new: str, count: int = -1):
    saved = _backup(path)
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise AssertionError(f"夹具缺 {old!r}：{path.name}")
    path.write_text(text.replace(old, new, count), encoding="utf-8")
    try:
        yield
    finally:
        restore(path, saved)


@contextlib.contextmanager
def json_patch(path: Path, fn):
    saved = _backup(path)
    payload = json.loads(path.read_text(encoding="utf-8"))
    fn(payload)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    try:
        yield
    finally:
        restore(path, saved)


@contextlib.contextmanager
def appended(path: Path, extra: str):
    saved = _backup(path)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(extra)
    try:
        yield
    finally:
        restore(path, saved)


@contextlib.contextmanager
def overwritten(path: Path, data: bytes):
    saved = _backup(path)
    path.write_bytes(data)
    try:
        yield
    finally:
        restore(path, saved)


@contextlib.contextmanager
def removed(path: Path):
    saved = _backup(path)
    path.unlink()
    try:
        yield
    finally:
        restore(path, saved)


@contextlib.contextmanager
def moved(path: Path, target: Path):
    path.rename(target)
    try:
        yield
    finally:
        target.rename(path)


@contextlib.contextmanager
def mtime_at(path: Path, stamp: str):
    original = path.stat().st_mtime
    os.utime(path, (_ts(stamp), _ts(stamp)))
    try:
        yield
    finally:
        os.utime(path, (original, original))


# ── 夹具内容 ──────────────────────────────────────────────────────────────────────────


def local_verify_text() -> str:
    return "\n".join([
        "────────────────────────────────────────",
        "▸ 1/2 闸：静态规则 + 考试 + pbxproj",
        "────────────────────────────────────────",
        "✅ 全绿：25 道闸 + 25 场考试，共 50 项；用时 182.4s",
        "✅ pbxproj 检查通过：132 个对象，4 个 target",
        "✔ 1/2 闸：静态规则 + 考试 + pbxproj",
        "",
        "────────────────────────────────────────",
        "▸ 2/2 测试：JZCoreKit 断言",
        "────────────────────────────────────────",
        "Test Suite 'All tests' passed at 2026-12-19 00:40:00.000",
        "\t Executed 1500 tests, with 0 failures (0 unexpected) in 28.123 (28.123) seconds",
        "执行 1500 条测试（基线 1500），0 失败；日志 build/verify-logic.log",
        "✔ 2/2 测试：JZCoreKit 断言",
        "",
        "✅ 判据全过",
    ]) + "\n"


def gates_text() -> str:
    lines = [
        "▸ 1/2 闸：静态规则 + 考试 + pbxproj",
        "────────────────────────────────────────",
        "M0 静态闸（25 道闸 + 25 场考试；规则与考试同源：<gate>.py / <gate>_test.py）",
    ]
    for gid in GATE_IDS:
        lines.append(f"  G{gid}  规则                                   ✅ PASS")
    for gid in GATE_IDS:
        lines.append(f"  G{gid}  G{gid} 考试                               ✅ PASS")
    lines += [
        "",
        "✅ 全绿：25 道闸 + 25 场考试，共 50 项；用时 182.4s",
        "✅ pbxproj 检查通过：132 个对象，4 个 target",
        "✔ 1/2 闸：静态规则 + 考试 + pbxproj",
    ]
    return "\n".join(lines) + "\n"


def swift_test_text() -> str:
    return "\n".join([
        "Building for debugging...",
        "Build complete! (5.21s)",
        "Test Suite 'All tests' passed at 2026-12-19 00:40:00.000",
        "\t Executed 1500 tests, with 0 failures (0 unexpected) in 28.123 (28.123) seconds",
    ]) + "\n"


def a1_text() -> str:
    return "\n".join([
        "✔ A 跨包：JZFeatures import JZNetwork → G19 红",
        "✔ B 同包：JZAudio import JZNetwork → G19 红",
        "✔ C 同包：JZUI import JZNetwork → G19 红",
        "✔ D 系统框架：JZFeatures import AVFoundation → G02 红",
        "✅ A-1 演练通过（依赖方向由 G19 守、系统框架由 G02 守；Xcode 打包构建实测不拦 import）",
    ]) + "\n"


def ui_log_text() -> str:
    return "\n".join([
        "Command line invocation:",
        "    xcodebuild test -project ios-v3/JZMusicHelper.xcodeproj -scheme JZMusicHelper "
        "-destination \"platform=iOS Simulator,name=iPhone 15\"",
        "Test Case '-[JZMusicUITests.DiscoverUITests testAllFiveTabsAreReachable]' passed (12.345 seconds).",
        "Executed 11 tests, with 0 failures (0 unexpected) in 520.000 (520.000) seconds",
        "Test Case '-[JZMusicUITests.SystemSurfaceUITests testIntentSearch]' passed (9.000 seconds).",
        "Executed 12 tests, with 0 failures (0 unexpected) in 560.000 (560.000) seconds",
        "Test Case '-[JZMusicUITests.SettingsUITests testAboutExport]' passed (8.000 seconds).",
        "Executed 113 tests, with 0 failures (0 unexpected) in 4500.000 (4500.000) seconds",
        "Test session results, code coverage, and logs:",
        "\t/Users/runner/work/JZ-private-music-/JZ-private-music-/build/DerivedData/Logs/Test/Test-JZMusicHelper.xcresult",
        "** TEST SUCCEEDED **",
    ]) + "\n"


def drill_text(head_short: str) -> str:
    """G28/G29 演练日志（按 sys-gates 约定：M1/M3 验 G28，M2/M4 验 G29）。"""
    return "\n".join([
        "# G28/G29 变异演练 2026-12-19T00:10:00+00:00",
        "仓库：D:\\Projects\\Private_music（selftest 副本）",
        f"HEAD：{head_short}  branch=v3/m8-s1",
        "Python：3.14.0",
        "模式：G28 M1/M3 + G29 M2/M4",
        "",
        "── 真实仓库基线（不注入变异；期望 G28/G29 均 0 命中）──",
        "  真实仓库 G28：exit=0（0 命中；扫描 360 个 Swift 文件）",
        "  真实仓库 G29：exit=0（0 命中；扫描 360 个 Swift 文件）",
        "",
        "## G28 系统面单一源（M1/M3）",
        "── M1 Intents 直接调 PlaybackEngine ──",
        "    ✔ G28 红（exit=1；命中 G28 R1 / PlaybackEngine / JZIntents.swift:）",
        "    （隔离）G29 绿（exit=0）",
        "  ✔ M1 Intents 直接调 PlaybackEngine：预期红成立",
        "── M3 Widget 自己拉 URLSession + 第二份歌单池 ──",
        "    ✔ G28 红（exit=1；命中 G28 R3 / URLSession / JZWidgets.swift:）",
        "    （隔离）G29 绿（exit=0）",
        "  ✔ M3 Widget 自己拉 URLSession + 第二份歌单池：预期红成立",
        "",
        "## G29 导出诊断约束（M2/M4）",
        "── M2 DiagnosticsExportBuilder 读 FileManager ──",
        "    ✔ G29 红（exit=1；命中 G29 R2 / FileManager / DiagnosticsExportBuilder.swift:）",
        "    （隔离）G28 绿（exit=0）",
        "  ✔ M2 DiagnosticsExportBuilder 读 FileManager：预期红成立",
        "── M4 DiagnosticsExporter 写死 5_000_000 + 诊断-/diagnostics- 字面量 ──",
        "    ✔ G29 红（exit=1；命中 G29 R3 / 5_000_000 / DiagnosticsExporter.swift:）",
        "    （隔离）G28 绿（exit=0）",
        "  ✔ M4 DiagnosticsExporter 写死 5_000_000 + 诊断-/diagnostics- 字面量：预期红成立",
        "",
        "说明：G28 M1/M3 只验 G28，G29 M2/M4 只验 G29；每个变异同时验证另一闸保持绿（职责隔离）。"
        "真实仓库 0 命中已在上方记录。",
        "✅ G28/G29 变异演练通过（G28 M1/M3 + G29 M2/M4 预期红；真实仓库 G28 0 命中 / G29 0 命中；用时 12.3s）",
    ]) + "\n"


def run_json(head: str) -> dict:
    return {
        "id": 99001,
        "name": "iOS v3",
        "run_number": 81,
        "run_attempt": 1,
        "html_url": "https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/99001",
        "head_sha": head,
        "head_branch": "v3/m8-s1",
        "status": "completed",
        "conclusion": "success",
        "created_at": "2026-12-19T00:20:00Z",
        "updated_at": "2026-12-19T01:00:00Z",
    }


def jobs_json() -> dict:
    names = [
        "ipa（未签名壳包 + Widget 嵌入/版本/scheme 闸）",
        "logic（swift test + 测试数基线）",
        "simulator（UI 113 条 + A-1 演练）",
        "gates（25 闸 + 25 考试 + pbxproj + 旧线冻结）",
    ]
    return {
        "total_count": len(names),
        "jobs": [
            {"id": 1000 + index, "name": name, "status": "completed", "conclusion": "success",
             "started_at": "2026-12-19T00:20:00Z", "completed_at": "2026-12-19T00:50:00Z"}
            for index, name in enumerate(names)
        ],
    }


def device_checks_payload() -> dict:
    """按 sys-evidence 已定稿的 device_system_evidence.py --assemble 输出形状（selftest 精简版）。"""
    runs = [
        ("pre", "M8_SYS_PRE", 1, "pre/manifest.json"),
        ("d_e/about", "M8_SYS_ABOUT", 8, "d_e/about/manifest.json"),
        ("d_e/export", "M8_SYS_EXPORT", 6, "d_e/export/manifest.json"),
        ("d_e/share", "M8_SYS_SHARE", 3, "d_e/share/manifest.json"),
        ("d_e/deeplink", "M8_SYS_DEEPLINK", 5, "d_e/deeplink/manifest.json"),
        ("cleanup", "M8_SYS_CLEANUP", 3, "cleanup/manifest.json"),
    ]
    return {
        "kind": "m8-system-checks",
        "schema": 1,
        "generated_at": T_4,
        "tool": "tools/dev/device_system_evidence.py",
        "evidence_root": f"{EVIDENCE_REL}/device/system",
        "check_ids": DEVICE_CHECK_IDS,
        "checks": [{"id": cid, "ok": True, "note": f"{cid} 真机核对通过"} for cid in DEVICE_CHECK_IDS],
        "runs": [
            {"id": rid, "case": case, "status": "PASS", "verdict": "PASS",
             "passed": total, "total": total,
             "captured_at": "2026-12-19T03:40:00+00:00", "manifest": rel}
            for rid, case, total, rel in runs
        ],
        "issues": [],
        "unverified": [
            "Widget 跨本地零点换日需改系统日期/等次日（未验）",
            "蓝牙车机触发需真实车机（未验）",
        ],
        "unverified_ids": ["sys.multi.legacy_device", "sys.car.bt_trigger"],
    }


def png_bytes(tag: str) -> bytes:
    return b"\x89PNG\r\n\x1a\n" + tag.encode("utf-8") + b"\x00" * 32


def build_fixture(tmp: Path, head: str) -> dict:
    ev = tmp / EVIDENCE_REL
    write_text(ev / "local-verify.txt", local_verify_text(), T_1)
    write_text(ev / "gates.txt", gates_text(), T_1)
    write_text(ev / "swift-test.txt", swift_test_text(), T_1)
    write_text(ev / "simulator" / "build" / "a1-drill-result.log", a1_text(), T_2_30)
    write_text(ev / "simulator" / "build" / "v3-uitest.log", ui_log_text(), T_2_30)
    write_text(ev / "g28-g29-system-drill.log", drill_text(head[:8]), T_1_30)
    write_json(ev / "ci" / "run.json", run_json(head), T_3_10)
    write_json(ev / "ci" / "jobs.json", jobs_json(), T_3_10)
    fake_ipa = b"PK\x03\x04-jz-music-fake-ipa-" + bytes(range(256))
    ipa_path = ev / "ipa" / f"JZ-Music-v2.5.0-{head[:7]}-r81-ios-unsigned.ipa"
    write_bytes(ipa_path, fake_ipa, T_3_20)
    shots = {
        "01-launch.png": png_bytes("launch"),
        "sys/02-intent-search.png": png_bytes("intent-search"),
        "sys/03-about.png": png_bytes("about"),
    }
    shot_times = {"01-launch.png": T_2, "sys/02-intent-search.png": T_2_30, "sys/03-about.png": T_3}
    shot_paths = {}
    for rel, data in shots.items():
        path = ev / "simulator" / "evidence-v3-shots" / rel
        write_bytes(path, data, shot_times[rel])
        shot_paths[rel] = path
    return {"ev": ev, "ipa": ipa_path, "ipa_bytes": fake_ipa, "shots": shot_paths}


def add_device_fixture(ev: Path) -> dict:
    """按 sys-evidence 的证据布局：pre/、d_e/*、d_w/、manual-report.md、checks.json；不设 shots/。"""
    dev = ev / "device" / "system"
    checks = device_checks_payload()
    write_json(dev / "checks.json", checks, T_4)
    write_text(dev / "manual-report.md", "# M8-S1 真机人工报告（selftest 夹具）\n\n结论：PASS\n", T_4)
    write_json(dev / "d_e" / "export-scan.json",
               {"round": "v3-M8-S1", "files": ["diagnostics-20261219T033000Z.json"], "ok": True}, T_4)
    pre_shot = dev / "pre" / "pre-01.png"
    write_bytes(pre_shot, png_bytes("device-pre"), T_3_40)
    widget_shot = dev / "d_w" / "d1-widget.png"
    write_bytes(widget_shot, png_bytes("device-widget"), T_4)
    return {"dev": dev, "checks": dev / "checks.json", "shot": pre_shot, "shots": [pre_shot, widget_shot],
            "payload": checks}


# ── 断言 helper ───────────────────────────────────────────────────────────────────────


def evaluate(root: Path, *, require_device: bool = False, strict_time: bool = False,
             commit: str | None = None) -> dict:
    return m.evaluate(root, root / EVIDENCE_REL, round_name=ROUND, commit=commit,
                      require_device=require_device, strict_time=strict_time)


def run(root: Path, *args: str) -> tuple[int, str]:
    buffer = io.StringIO()
    with contextlib.redirect_stdout(buffer):
        code = m.main(["--round", ROUND, "--root", str(root), *args])
    return code, buffer.getvalue()


def crit(manifest: dict, cid: str) -> dict:
    for item in manifest.get("criteria") or []:
        if item["id"] == cid:
            return item
    raise AssertionError(f"manifest 缺 criterion {cid}：{[c['id'] for c in manifest.get('criteria') or []]}")


def expect_red(root: Path, *, cid: str, tokens: tuple[str, ...] = (), args: tuple[str, ...] = (),
               strict_time: bool = False) -> tuple[bool, dict, dict, str, str]:
    """`--check` 必须退出 1；evaluate 对应 criterion `ok=false` 且红因含 tokens；返回上下文。"""
    code, out = run(root, "--check", *args)
    manifest = evaluate(root, require_device="--device" in args,
                        strict_time=strict_time or "--strict-time" in args)
    item = crit(manifest, cid)
    haystack = str(item.get("detail") or "") + " " + " ".join(
        str(reason) for reason in (item.get("missing_result_lines") or []))
    ok = code == 1 and item.get("ok") is False and all(token in haystack for token in tokens) and "✘" in out
    return ok, manifest, item, haystack, out


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        with contextlib.suppress(AttributeError, OSError, ValueError):
            stream.reconfigure(encoding="utf-8", errors="replace")

    passed = 0
    failures: list[str] = []

    def check(name: str, cond: bool, detail: str = "") -> None:
        nonlocal passed
        status = "PASS" if cond else "FAIL"
        print(f"  {status} {name}{(' — ' + detail) if detail else ''}")
        if cond:
            passed += 1
        else:
            failures.append(name)

    print("M8-S1 evidence_m8 selftest：合成 evidence/v3-M8 夹具（临时 git 仓库）")
    with tempfile.TemporaryDirectory(prefix="m8_s1_evidence_") as raw:
        tmp = Path(raw)
        head = git_commit(tmp)
        head_short, head7 = head[:8], head[:7]
        fixture = build_fixture(tmp, head)
        ev = fixture["ev"]
        ipa_path = fixture["ipa"]

        # ══ A. 预设备 good（不传 --out，验证默认文件名）════════════════════════════════
        print("── A. 预设备 good（8 criteria / 默认 manifest-pre-device-<sha8>.json）")
        code, out = run(tmp, "--slice", "pre")
        pre_path = ev / f"manifest-pre-device-{head_short}.json"
        pre = json.loads(pre_path.read_text(encoding="utf-8")) if pre_path.is_file() else {}
        check("pre-main-rc0", code == 0, f"rc={code} tail={out.strip().splitlines()[-1:] }")
        check("pre-default-out-name", pre_path.is_file() and pre.get("round") == ROUND
              and pre.get("mode") == "pre-device",
              f"exists={pre_path.is_file()} mode={pre.get('mode')}")
        check("pre-criteria-ids", [c["id"] for c in pre.get("criteria", [])] == PRE_CRITERIA,
              str([c["id"] for c in pre.get("criteria", [])]))
        check("pre-all-criteria-ok", all(c["ok"] for c in pre.get("criteria", []))
              and len(pre.get("criteria", [])) == 8,
              f"red={[c['id'] for c in pre.get('criteria', []) if not c['ok']]}")
        check("pre-criteria-shape", all(
            {"id", "ok", "detail", "evidence"} <= set(c) and isinstance(c["evidence"], list)
            and isinstance(c["detail"], str) and c["detail"] for c in pre.get("criteria", [])),
            "每条须含 id/ok/detail/evidence")
        git = pre.get("git", {})
        check("pre-git", git.get("commit") == head and git.get("commit_short") == head_short
              and str(git.get("commit_time", "")).startswith("2026-12-19T00:00:00")
              and bool(git.get("branch"))
              and set(git.get("changed_files") or [])
              == {"README.md", "ios-v3/App/Marker.swift", "tools/dev/test_baseline.txt"}
              and git.get("changed_files_count") == 3,
              f"commit={git.get('commit')} short={git.get('commit_short')} time={git.get('commit_time')} files={git.get('changed_files')}")
        ci_top = pre.get("ci", {})
        check("pre-ci-top", ci_top.get("ok") is True and ci_top.get("workflow") == "iOS v3"
              and ci_top.get("run_number") == 81 and ci_top.get("head_sha") == head
              and ci_top.get("conclusion") == "success" and ci_top.get("job_count") == 4
              and len(ci_top.get("jobs") or []) == 4
              and all(job.get("conclusion") == "success" for job in ci_top.get("jobs") or [])
              and ci_top.get("head_sha_matches_commit") is True
              and str(ci_top.get("run_url", "")).endswith("/actions/runs/99001"),
              f"ci={ {k: ci_top.get(k) for k in ('ok', 'run_number', 'head_sha', 'conclusion', 'job_count')} }")
        ci_item = crit(pre, "ci")
        check("pre-ci-criterion", ci_item["ok"] is True and ci_item["head_sha"] == head
              and ci_item["job_count"] == 4
              and ci_item["evidence"] == [f"{EVIDENCE_REL}/ci/run.json", f"{EVIDENCE_REL}/ci/jobs.json"]
              and ci_item["head_sha_matches_commit"] is True
              and ci_item.get("log") == f"{EVIDENCE_REL}/ci/run.json"
              and ci_item.get("jobs_json") == f"{EVIDENCE_REL}/ci/jobs.json",
              f"evidence={ci_item.get('evidence')}")
        check("pre-swift", crit(pre, "swift-test.txt")["ok"] is True
              and crit(pre, "swift-test.txt").get("executed") == 1500
              and crit(pre, "swift-test.txt").get("failures") == 0
              and crit(pre, "swift-test.txt").get("baseline") == 1500
              and pre["criteria"][2]["id"] == "swift-test.txt",
              f"criteria[2]={pre['criteria'][2]['id']} executed={crit(pre, 'swift-test.txt').get('executed')}")
        check("pre-gates", crit(pre, "gates.txt")["ok"] is True
              and crit(pre, "gates.txt").get("gates") == 25
              and crit(pre, "gates.txt").get("exams") == 25
              and crit(pre, "gates.txt").get("pbxproj") == {"objects": 132, "targets": 4},
              str({k: crit(pre, "gates.txt").get(k) for k in ("gates", "exams", "pbxproj")}))
        check("pre-local-verify", crit(pre, "local-verify.txt")["ok"] is True
              and crit(pre, "local-verify.txt").get("executed") == 1500
              and crit(pre, "local-verify.txt").get("failures") == 0,
              str({k: crit(pre, "local-verify.txt").get(k) for k in ("executed", "failures")}))
        check("pre-a1", crit(pre, "build/a1-drill-result.log")["ok"] is True
              and len(crit(pre, "build/a1-drill-result.log").get("matched_result_lines") or []) == 5,
              str([m["pattern"] for m in crit(pre, "build/a1-drill-result.log").get("matched_result_lines") or []]))
        ui = crit(pre, "build/v3-uitest.log")
        check("pre-uitest", ui["ok"] is True and ui.get("executed") == 113 and ui.get("failures") == 0
              and ui.get("failed_cases") == 0,
              f"executed={ui.get('executed')} failures={ui.get('failures')} failed_cases={ui.get('failed_cases')}")
        drill = crit(pre, "g28-g29-system-drill.log")
        check("pre-drill", drill["ok"] is True and drill.get("head_sha") == head_short
              and drill.get("head_matches_commit") is True and drill.get("duration_s") == 12.3
              and drill.get("g28_red") is True and drill.get("g29_red") is True
              and drill.get("real_repo_g28_exit0") is True and drill.get("real_repo_g29_exit0") is True
              and drill.get("mutations_seen") == ["M1", "M2", "M3", "M4"],
              str({k: drill.get(k) for k in ("head_sha", "head_matches_commit", "duration_s",
                                             "g28_red", "g29_red", "mutations_seen")}))
        ipa = crit(pre, "ipa")
        check("pre-ipa", ipa["ok"] is True and ipa.get("bytes") == len(fixture["ipa_bytes"])
              and ipa.get("sha256") == m.sha256(ipa_path)
              and ipa.get("path") == f"{EVIDENCE_REL}/ipa/{ipa_path.name}"
              and ipa.get("filename_pattern") == "JZ-Music-v*.ipa"
              and ipa.get("matched_by") == "only",
              str({k: ipa.get(k) for k in ("name", "bytes", "matched_by", "sha256")}))
        shots = pre.get("screenshots") or []
        check("pre-screenshots", len(shots) == 3
              and all(s["path"].startswith(f"{EVIDENCE_REL}/simulator/") and "\\" not in s["path"]
                      for s in shots)
              and all(s.get("bytes", 0) > 0 and len(s.get("sha256", "")) == 64 for s in shots)
              and shots[0]["sha256"] == m.sha256(fixture["shots"]["01-launch.png"]),
              f"count={len(shots)} first={shots[0]['path'] if shots else None}")
        check("pre-captured-range", pre.get("first_captured_at") == T_2
              and pre.get("last_captured_at") == T_3,
              f"first={pre.get('first_captured_at')} last={pre.get('last_captured_at')}")
        chain = pre.get("time_chain", {})
        check("pre-time-chain", chain.get("enforced") is False and chain.get("ok") is True
              and chain.get("mtime_before_commit") == [] and len(chain.get("checked") or []) == 8
              and chain.get("first_captured_at") == T_2 and chain.get("last_captured_at") == T_3,
              str({k: chain.get(k) for k in ("enforced", "ok", "mtime_before_commit", "checked")}))
        decl = pre.get("declarations", {})
        check("pre-declarations", "自述，裁判一律打折" in str(decl.get("note", ""))
              and decl.get("mode") == "pre-device" and decl.get("slice") == "pre"
              and "unverified" not in pre and "unverified_ids" not in pre,
              str({k: decl.get(k) for k in ("mode", "slice")}))
        check("pre-warnings-empty", pre.get("warnings") == [], str(pre.get("warnings")))
        check("pre-evidence-posix-exists", all(
            p and "\\" not in p and (tmp / p).is_file()
            for c in pre.get("criteria", []) for p in (c.get("evidence") or []))
            and all(c.get("evidence") for c in pre.get("criteria", [])),
            "evidence 路径须为存在的 posix 相对路径")
        check("pre-stdout", "✅ 全绿" in out and "· ci: ok=True" in out
              and "· screenshots: 3 张" in out and "· ipa: ok=True" in out,
              out.strip().splitlines()[-1] if out.strip() else "无输出")

        # 短 sha / --slice sys / --dry-run / --check 不写盘 / CLI 子进程
        short_manifest = evaluate(tmp, commit=head[:7])
        code_short, _ = run(tmp, "--check", "--commit", head[:7])
        check("pre-short-commit", code_short == 0 and short_manifest["git"]["commit"] == head
              and short_manifest["git"]["commit_short"] == head_short
              and short_manifest["ci"]["ok"] is True
              and crit(short_manifest, "g28-g29-system-drill.log").get("head_matches_commit") is True,
              f"commit={short_manifest['git'].get('commit')}")
        check("pre-slice-sys-equivalent", run(tmp, "--check", "--slice", "sys")[0] == 0, "")
        dry_out = tmp / "dry-run-should-not-exist.json"
        code_dry, out_dry = run(tmp, "--dry-run", "--out", str(dry_out))
        check("pre-dry-run-no-write", code_dry == 0 and not dry_out.exists()
              and "dry-run" in out_dry, f"rc={code_dry} exists={dry_out.exists()}")
        check_out = tmp / "check-should-not-exist.json"
        code_chk, _ = run(tmp, "--check", "--out", str(check_out))
        check("pre-check-no-write", code_chk == 0 and not check_out.exists(), f"rc={code_chk}")
        proc = subprocess.run(
            [sys.executable, str(DEV / "evidence_m8.py"), "--round", ROUND, "--root", str(tmp), "--check"],
            capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=180)
        check("pre-cli-subprocess", proc.returncode == 0 and "✅ 全绿" in proc.stdout,
              f"rc={proc.returncode} stderr={proc.stderr[-200:]}")

        # ══ B. 坏例必红（预设备；--check 退出 1 且对应 criterion ok=false）════════════════
        print("── B. 坏例必红（预设备；缺项/数字不对/结果行缺失/CI/ipa）")
        with removed(ev / "local-verify.txt"):
            ok, _, item, _, _ = expect_red(tmp, cid="local-verify.txt", tokens=("日志不存在",))
            check("bad-missing-local-verify", ok and item.get("evidence") == []
                  and "\\" not in str(item.get("detail", "")),
                  f"detail={item.get('detail')}")
        with text_patch(ev / "gates.txt", "25 道闸 + 25 场考试", "24 道闸 + 24 场考试"):
            ok, _, item, _, _ = expect_red(tmp, cid="gates.txt", tokens=("闸数 24 < 25", "考试数 24 < 25"))
            check("bad-gates-count", ok and item.get("gates") == 24 and item.get("exams") == 24,
                  f"gates={item.get('gates')} exams={item.get('exams')}")
        with text_patch(ev / "swift-test.txt", "with 0 failures", "with 2 failures"):
            ok, _, item, _, _ = expect_red(tmp, cid="swift-test.txt", tokens=("failures=2",))
            check("bad-swift-failures", ok and item.get("failures") == 2,
                  f"detail={item.get('detail')}")
        with appended(ev / "swift-test.txt", "\nTest Case 'x' skipped\n"):
            ok, _, item, _, _ = expect_red(tmp, cid="swift-test.txt", tokens=("skipped",))
            check("bad-swift-skipped", ok and item.get("skipped_occurrences") == 1,
                  f"detail={item.get('detail')}")
        with text_patch(ev / "swift-test.txt", "Executed 1500 tests", "Executed 1400 tests"):
            ok, _, item, _, _ = expect_red(tmp, cid="swift-test.txt", tokens=("executed 1400 < 基线 1500",))
            check("bad-swift-below-baseline", ok and item.get("executed") == 1400,
                  f"detail={item.get('detail')}")
        with appended(ev / "simulator" / "build" / "v3-uitest.log",
                      "Test Case '-[JZMusicUITests.SystemSurfaceUITests testBoom]' failed (0.1 seconds).\n"):
            ok, _, item, _, _ = expect_red(tmp, cid="build/v3-uitest.log",
                                           tokens=("Test Case .* failed",))
            check("bad-ui-failed-case", ok and item.get("failed_cases") == 1,
                  f"failed_cases={item.get('failed_cases')} detail={item.get('detail')}")
        with text_patch(ev / "simulator" / "build" / "v3-uitest.log",
                        "** TEST SUCCEEDED **", "** TEST FAILED **"):
            ok, _, item, _, _ = expect_red(tmp, cid="build/v3-uitest.log",
                                           tokens=("TEST SUCCEEDED", "TEST FAILED"))
            check("bad-ui-no-succeeded", ok, f"detail={item.get('detail')}")
        with text_patch(ev / "g28-g29-system-drill.log",
                        "✅ G28/G29 变异演练通过", "演练结束"):
            ok, _, item, _, _ = expect_red(tmp, cid="g28-g29-system-drill.log",
                                           tokens=("变异演练通过",))
            check("bad-drill-missing-end", ok and item.get("head_sha") == head_short,
                  f"detail={item.get('detail')}")
        with text_patch(ev / "g28-g29-system-drill.log", "HEAD：", "HEADX："):
            ok, _, item, _, _ = expect_red(tmp, cid="g28-g29-system-drill.log",
                                           tokens=("HEAD",))
            check("bad-drill-missing-head", ok and "head_sha" not in item,
                  f"detail={item.get('detail')}")
        with json_patch(ev / "ci" / "jobs.json",
                        lambda d: d["jobs"][1].__setitem__("conclusion", "failure")):
            ok, manifest, item, _, _ = expect_red(tmp, cid="ci", tokens=("job 未全 success",))
            check("bad-ci-failed-job", ok and manifest["ci"]["ok"] is False
                  and manifest["ci"]["jobs"][1]["conclusion"] == "failure",
                  f"ci_jobs={[j['conclusion'] for j in manifest['ci']['jobs']]}")
        with json_patch(ev / "ci" / "run.json",
                        lambda d: d.__setitem__("conclusion", "failure")):
            ok, manifest, item, _, _ = expect_red(tmp, cid="ci", tokens=("conclusion", "failure"))
            check("bad-ci-run-failed", ok and manifest["ci"]["ok"] is False,
                  f"detail={item.get('detail')}")
        with json_patch(ev / "ci" / "run.json",
                        lambda d: d.__setitem__("head_sha", "deadbeef" * 5)):
            ok, manifest, item, _, _ = expect_red(tmp, cid="ci", tokens=("head_sha=",))
            check("bad-ci-head-mismatch", ok
                  and item.get("head_sha_matches_commit") is False
                  and manifest["ci"]["head_sha_matches_commit"] is False
                  and manifest["ci"]["ok"] is False,
                  f"detail={item.get('detail')}")
        with json_patch(ev / "ci" / "jobs.json",
                        lambda d: d.__setitem__("jobs", d["jobs"][:3])):
            ok, _, item, _, _ = expect_red(tmp, cid="ci", tokens=("job 数 3 < 4",))
            check("bad-ci-too-few-jobs", ok and item.get("job_count") == 3,
                  f"detail={item.get('detail')}")
        with removed(ev / "ci" / "run.json"):
            ok, manifest, item, _, _ = expect_red(tmp, cid="ci", tokens=("缺 ci/run.json",))
            check("bad-ci-missing", ok and manifest["ci"]["ok"] is False
                  and "ci/run.json" in str(manifest["ci"].get("missing")),
                  f"detail={item.get('detail')}")
        with removed(ipa_path):
            ok, manifest, item, _, _ = expect_red(tmp, cid="ipa", tokens=("缺 ipa/JZ-Music-v*.ipa",))
            check("bad-missing-ipa", ok and item.get("evidence") == []
                  and manifest["ci"]["ok"] is True,
                  f"detail={item.get('detail')}")
        with overwritten(ipa_path, b""):
            ok, _, item, _, _ = expect_red(tmp, cid="ipa", tokens=("ipa 文件为空",))
            check("bad-empty-ipa", ok and item.get("bytes") == 0,
                  f"detail={item.get('detail')}")

        # 时间链：预设备默认不判红；--strict-time 判红
        with mtime_at(ev / "local-verify.txt", T_BEFORE):
            code_early, _ = run(tmp, "--check")
            early = evaluate(tmp)
            early_chain = early.get("time_chain", {})
            check("pre-early-mtime-nonfatal",
                  code_early == 0 and crit(early, "local-verify.txt")["ok"] is True
                  and early_chain.get("enforced") is False
                  and early_chain.get("mtime_before_commit") == ["local-verify.txt"]
                  and early_chain.get("ok") is True
                  and crit(early, "local-verify.txt").get("mtime_before_commit") is True
                  and any("时间链" in str(w) for w in early.get("warnings") or []),
                  f"rc={code_early} early={early_chain.get('mtime_before_commit')} warnings={early.get('warnings')}")
            ok, strict_manifest, item, _, _ = expect_red(
                tmp, cid="local-verify.txt", tokens=("早于 code commit",), args=("--strict-time",))
            strict_chain = strict_manifest.get("time_chain", {})
            check("pre-early-mtime-strict",
                  ok and strict_chain.get("enforced") is True and strict_chain.get("ok") is False
                  and strict_chain.get("mtime_before_commit") == ["local-verify.txt"],
                  f"detail={item.get('detail')} chain={strict_chain}")

        # ══ C. device/system（真机模式）══════════════════════════════════════════════════
        print("── C. device/system：--device 缺目录红 / checks 全 true 绿 / 坏例必红")
        ok, dev_missing, item, _, _ = expect_red(
            tmp, cid="device/system", tokens=("缺 device/system/checks.json",), args=("--device",))
        check("device-missing-with-flag",
              ok and dev_missing.get("mode") == "device"
              and [c["id"] for c in dev_missing["criteria"]] == DEVICE_CRITERIA
              and m.default_out_path(ev, dev_missing) == ev / "manifest.json",
              f"detail={item.get('detail')}")

        dev = add_device_fixture(ev)
        code_dev, out_dev = run(tmp)  # 不传 --device：自动检测 device/system → 真机模式；默认写 manifest.json
        dev_path = ev / "manifest.json"
        device_manifest = json.loads(dev_path.read_text(encoding="utf-8")) if dev_path.is_file() else {}
        check("device-autodetect-rc0", code_dev == 0 and dev_path.is_file()
              and pre_path.is_file() and device_manifest.get("mode") == "device",
              f"rc={code_dev} device_manifest={dev_path.is_file()} pre_kept={pre_path.is_file()}")
        check("device-criteria-ids", [c["id"] for c in device_manifest.get("criteria", [])] == DEVICE_CRITERIA,
              str([c["id"] for c in device_manifest.get("criteria", [])]))
        dev_item = crit(device_manifest, "device/system")
        check("device-checks-all-true", dev_item["ok"] is True
              and dev_item.get("checks") == {cid: True for cid in DEVICE_CHECK_IDS}
              and set(dev_item.get("runs", {})) == set(DEVICE_RUN_IDS)
              and all(run_item["ok"] for run_item in dev_item.get("runs", {}).values())
              and all(run_item.get("status") == "PASS" for run_item in dev_item.get("runs", {}).values())
              and dev_item.get("issues") == [] and len(dev_item.get("unverified") or []) == 2
              and dev_item.get("unverified_ids") == ["sys.multi.legacy_device", "sys.car.bt_trigger"]
              and dev_item.get("checks_count") == 5 and dev_item.get("runs_count") == 6
              and dev_item.get("runs_first_captured_at") == T_3_40
              and dev_item.get("log_mtime") == T_3_40
              and set(dev_item.get("shots") or []) == {
                  f"{EVIDENCE_REL}/device/system/pre/pre-01.png",
                  f"{EVIDENCE_REL}/device/system/d_w/d1-widget.png"}
              and dev_item.get("first_captured_at") == T_3_40
              and dev_item.get("last_captured_at") == T_4
              and device_manifest.get("unverified") == dev_item.get("unverified")
              and device_manifest.get("unverified_ids") == dev_item.get("unverified_ids"),
              str({k: dev_item.get(k) for k in ("checks", "issues", "shots", "first_captured_at")}))
        check("device-shots-collected", len(device_manifest.get("screenshots") or []) == 5
              and device_manifest.get("first_captured_at") == T_2
              and device_manifest.get("last_captured_at") == T_4,
              f"count={len(device_manifest.get('screenshots') or [])} "
              f"first={device_manifest.get('first_captured_at')} last={device_manifest.get('last_captured_at')}")
        dev_chain = device_manifest.get("time_chain", {})
        check("device-time-chain-enforced", dev_chain.get("enforced") is True
              and dev_chain.get("ok") is True and device_manifest.get("warnings") == []
              and "device/system" in (dev_chain.get("checked") or []),
              str({k: dev_chain.get(k) for k in ("enforced", "ok", "mtime_before_commit")}))
        check("device-flag-explicit-ok", run(tmp, "--check", "--device")[0] == 0, "")
        check("device-stdout", "✅ 全绿" in out_dev and "· device/system: ok=True" in out_dev
              and "· screenshots: 5 张" in out_dev,
              out_dev.strip().splitlines()[-1] if out_dev.strip() else "无输出")

        with json_patch(dev["checks"], lambda d: d["checks"][2].__setitem__("ok", False)):
            ok, _, item, _, _ = expect_red(tmp, cid="device/system",
                                           tokens=("checks 有 1 项未过", "sys.about.export_cta"))
            check("device-check-false", ok
                  and item.get("checks", {}).get("sys.about.export_cta") is False,
                  f"detail={item.get('detail')}")
        with json_patch(dev["checks"],
                        lambda d: d.__setitem__("issues", [{"id": "d1_widget", "msg": "Widget 未显示"}])):
            ok, _, item, _, _ = expect_red(tmp, cid="device/system", tokens=("issues 非空",))
            check("device-issues-nonempty", ok and len(item.get("issues") or []) == 1,
                  f"detail={item.get('detail')}")
        with json_patch(dev["checks"],
                        lambda d: d["runs"][0].update({"status": "FAIL", "verdict": "FAIL",
                                                       "passed": 0, "total": 1})):
            ok, _, item, _, _ = expect_red(tmp, cid="device/system", tokens=("run pre 未 PASS",))
            check("device-run-fail", ok and item.get("runs", {}).get("pre", {}).get("ok") is False
                  and item.get("runs", {}).get("pre", {}).get("status") == "FAIL",
                  f"detail={item.get('detail')}")
        with json_patch(dev["checks"],
                        lambda d: d["runs"][1].update({"status": "MISSING", "verdict": None,
                                                       "passed": 0, "total": 0})):
            ok, _, item, _, _ = expect_red(tmp, cid="device/system",
                                           tokens=("run d_e/about 未 PASS", "MISSING"))
            check("device-run-missing", ok, f"detail={item.get('detail')}")
        with json_patch(dev["checks"],
                        lambda d: d["runs"][0].__setitem__("captured_at", T_BEFORE)):
            ok, manifest, item, _, _ = expect_red(
                tmp, cid="device/system", tokens=("早于 code commit",))
            check("device-run-early-captured", ok
                  and item.get("runs_first_captured_at") == T_BEFORE
                  and "device/system" in (manifest.get("time_chain", {}).get("mtime_before_commit") or []),
                  f"detail={item.get('detail')}")
        with moved(dev["checks"], dev["checks"].with_suffix(".json.bak")):
            ok, _, item, _, _ = expect_red(
                tmp, cid="device/system",
                tokens=("缺 device/system/checks.json", "manual-report.md"))
            check("device-missing-checks-json", ok, f"detail={item.get('detail')}")
        with mtime_at(dev["shot"], T_BEFORE):
            ok, manifest, item, _, _ = expect_red(
                tmp, cid="device/system", tokens=("首张截图", "早于 code commit"))
            check("device-early-shot", ok
                  and f"{EVIDENCE_REL}/device/system/pre/pre-01.png"
                  in (manifest.get("time_chain", {}).get("screenshots_before_commit") or []),
                  f"detail={item.get('detail')}")
        with mtime_at(dev["checks"], T_BEFORE):
            ok, manifest, item, _, _ = expect_red(
                tmp, cid="device/system", tokens=("早于 code commit",))
            check("device-checks-early-mtime", ok
                  and "device/system" in (manifest.get("time_chain", {}).get("mtime_before_commit") or [])
                  and manifest.get("time_chain", {}).get("ok") is False,
                  f"detail={item.get('detail')}")
        dict_checks = {"checks": {"pre": True, "d1": True}, "runs": [], "issues": [],
                       "unverified": ["人工项"]}
        with overwritten(dev["checks"],
                         (json.dumps(dict_checks, ensure_ascii=False) + "\n").encode("utf-8")):
            code_dict, _ = run(tmp, "--check")
            dict_manifest = evaluate(tmp)
            dict_item = crit(dict_manifest, "device/system")
            check("device-dict-checks-compat",
                  code_dict == 0 and dict_item["ok"] is True
                  and dict_item.get("checks") == {"pre": True, "d1": True}
                  and dict_item.get("unverified") == ["人工项"],
                  f"rc={code_dict} checks={dict_item.get('checks')}")
        with overwritten(dev["checks"], b"{not valid json"):
            ok, _, item, _, _ = expect_red(tmp, cid="device/system", tokens=("checks.json 解析失败",))
            check("device-bad-json", ok, f"detail={item.get('detail')}")

    total = passed + len(failures)
    print(f"\n{passed} PASS, {len(failures)} FAIL（共 {total} 项）")
    for name in failures:
        print(f"  ✘ {name}")
    return 0 if not failures else 1


def git_commit(root: Path) -> str:
    env = dict(os.environ)
    env.update({
        "GIT_AUTHOR_NAME": "selftest",
        "GIT_AUTHOR_EMAIL": "selftest@example.invalid",
        "GIT_COMMITTER_NAME": "selftest",
        "GIT_COMMITTER_EMAIL": "selftest@example.invalid",
        "GIT_AUTHOR_DATE": COMMIT_TS,
        "GIT_COMMITTER_DATE": COMMIT_TS,
    })
    subprocess.run(["git", "-C", str(root), "init", "-q"], check=True, env=env)
    (root / "README.md").write_text("m8 s1 evidence selftest\n", encoding="utf-8")
    write_text(root / "ios-v3" / "App" / "Marker.swift", "// selftest code marker\n", T_1)
    write_text(root / "tools" / "dev" / "test_baseline.txt", "# selftest baseline\nmin_tests=1500\n", T_1)
    subprocess.run(
        ["git", "-C", str(root), "add", "README.md", "ios-v3/App/Marker.swift",
         "tools/dev/test_baseline.txt"], check=True, env=env)
    subprocess.run(["git", "-C", str(root), "commit", "-q", "-m", "selftest code"],
                   check=True, env=env)
    return m.git(root, "rev-parse", "HEAD")


if __name__ == "__main__":
    raise SystemExit(main())
