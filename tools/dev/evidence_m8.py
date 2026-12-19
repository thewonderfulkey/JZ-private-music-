#!/usr/bin/env python3
"""M8 片 1（系统面收尾 + 多人）证据生成器：预设备 / 真机 manifest。

产物（默认写到 `evidence/v3-M8/`）：
  - 预设备模式（`--slice pre|sys`，且未 `--device`、无 `device/system/`）：
      `manifest-pre-device-<commit 前 8 位>.json`
  - 真机模式（`--device` 或 `device/system/` 已存在）：
      `manifest.json`

与 M7 `tools/dev/evidence_v3.py` 的关系：
  - 本脚本**独立新写**，不改 `evidence_v3.py` / `m7_*` / `ci_fetch_v3.py` / 产品代码；
  - 只 `from evidence_v3 import` 纯 helper（`iso` / `sha256` / `git` / `log_entry` / `parse_ci` /
    `collect_screenshots`；import 无副作用，实测约 0.03s）。若 `evidence_v3.py` 将来不可 import，
    可把这几只最小 helper 复制进来并注明来源（M7 文件不要动）。

设计原则（同 evidence_v3）：
  - **不运行**耗时命令（swift test / xcodebuild / 演练 / 联网 / 真机）；只核已经落盘的日志/文件；
  - 任何缺文件、缺结果行、坏 JSON、数量不达标，一律写成 `ok=false`（**不静默跳过**），
    不抛异常、不猜测；退出码 0 = 全绿，1 = 有红；
  - 只读 git（`rev-parse` / `log` / `show`），不写 git。

criteria（预设备模式 8 条；真机模式追加 `device/system` 为第 9 条）：
  1. `local-verify.txt`      `✔ 1/2`、`✔ 2/2`、`判据全过`；无 `❌ 判据没过` / `✘ 1/2` / `✘ 2/2`
  2. `gates.txt`             `全绿：<N> 道闸 + <N> 场考试`（≥25 且相等）、`pbxproj 检查通过：`、`✅ 全绿`
  3. `swift-test.txt`        `Executed <N> tests, with 0 failures`、`Test Suite 'All tests' passed`（或
                             `All tests passed`）、无 `skipped`、`executed ≥ tools/dev/test_baseline.txt` 的
                             `min_tests`；提取 `executed/failures/baseline`
  4. `build/a1-drill-result.log`  证据在 `simulator/build/`；`✔ A 跨包` / `✔ B 同包` / `✔ C 同包` /
                             `✔ D 系统框架` / `A-1 演练通过`（沿用 M7 口径）
  5. `build/v3-uitest.log`   证据在 `simulator/build/`；`TEST SUCCEEDED`、末条 `Executed <N> tests, with
                             0 failures`、无 `Test Case .* failed` / `TEST FAILED`、`executed ≥ 107`（既有
                             107 条不得减少）；提取 UI `executed/failures`
  6. `g28-g29-system-drill.log`  证据在 evidence 根；`✔ M1`..`✔ M4`、`G28 红`/`G29 红`、`真实仓库 G28：
                             exit=0`/`真实仓库 G29：exit=0`、`HEAD：<sha>`（或 `HEAD=<sha>`）、结束行
                             `✅ G28/G29 变异演练通过`；提取 `head_sha/head_matches_commit/duration_s`
  7. `ci`                    `ci/run.json` + `ci/jobs.json`（兼容 `ci/run-*.json`/`ci/jobs-*.json` 候选）：
                             `run.conclusion=="success"`、`≥4` 个 job 全 `success`（将来 5+ 也过）、
                             `head_sha == 被验 commit`；同时写顶层 `ci{ok,workflow,run_number,run_url,
                             head_sha,conclusion,jobs,...}`
  8. `ipa`                   `ipa/JZ-Music-v*.ipa`（或 `ipa/**/*.ipa` 回退并告警）：存在、`bytes>0`、记
                             `bytes/sha256`；多包时优先文件名含 commit 前 7 位，否则取最新
  9. `device/system`         **仅当** `--device` 或 `evidence/<round>/device/system/` 存在时纳入；要求
                             `device/system/checks.json`（最小形状 `{"checks":[{"id":...,"ok":true}],
                             "runs":[...],"issues":[],"unverified":[...]}`）：`checks` 非空且全 `ok`、
                             `issues` 空、`runs` 全 PASS；`unverified` 只记录不判红；缺 `checks.json` 时
                             **不接受**仅 `manual-report.md`/`export-scan.json` 代替（保守口径）。

时间链：
  - `git.commit_time = git log -1 --format=%cI <commit>`；`git.commit` 归一化为完整 sha（`--commit` 可传
    短 sha；`git.commit_short` = 前 8 位，用于默认文件名与 CI/演练 sha 前缀比对）。
  - **预设备模式**默认只记录 `log_mtime`、不因 mtime 早于 commit 判红（证据常在 commit 之后生成/提交）；
    加 `--strict-time` 可强制。**真机模式**强制所有带 `log_mtime` 的 criterion 与 `device/system` 首张
    截图 captured_at ≥ `commit_time`（早于即红）。
  - 顶层 `first_captured_at`/`last_captured_at` 由收集到的截图 mtime 计算；`screenshots` 收
    `simulator/**/*.png` 与 `device/**/*.png`（复用 `collect_screenshots`，路径统一为 posix 斜杠）。

用法（仓库根；Windows 用 `py -3.14`，WSL 用 `python3`）：
  py -3.14 tools/dev/evidence_m8.py --round v3-M8 --slice pre
  py -3.14 tools/dev/evidence_m8.py --round v3-M8 --slice pre --commit 08b03f32
  py -3.14 tools/dev/evidence_m8.py --round v3-M8 --slice sys --device      # 真机段
  py -3.14 tools/dev/evidence_m8.py --round v3-M8 --slice pre --check       # 只校验不写盘；红=1
  py -3.14 tools/dev/evidence_m8.py --round v3-M8 --slice pre --dry-run
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

_DEV_DIR = Path(__file__).resolve().parent
if str(_DEV_DIR) not in sys.path:
    sys.path.insert(0, str(_DEV_DIR))

from evidence_v3 import (  # noqa: E402  M7 纯 helper 复用（不改 M7 文件）
    collect_screenshots,
    git,
    iso,
    log_entry,
    parse_ci,
    sha256,
)

DEFAULT_ROUND = "v3-M8"
SLICES = ("sys", "pre")  # 本轮两者等价：预设备模式（系统面）；真机由自动检测或 --device 进入
MIN_GATES = 25
MIN_EXAMS = 25
MIN_CI_JOBS = 4  # S1 = gates/logic/simulator/ipa；将来 5+（如 ipad）也允许
MIN_UI_TESTS = 107  # 既有 107 条 UI 不得减少（M8 计划 §5）
A1_REQUIRED = [r"✔ A 跨包", r"✔ B 同包", r"✔ C 同包", r"✔ D 系统框架", r"A-1 演练通过"]
G28_RED_RE = r"G28\s*(?:预期)?红"
G29_RED_RE = r"G29\s*(?:预期)?红"
G28_G29_REQUIRED = [
    r"✔\s*M1",
    r"✔\s*M2",
    r"✔\s*M3",
    r"✔\s*M4",
    G28_RED_RE,
    G29_RED_RE,
    r"真实仓库[^\n]*G28[^\n]*exit=0",
    r"真实仓库[^\n]*G29[^\n]*exit=0",
    r"HEAD[：:=]\s*[0-9a-fA-F]{7,40}",
    r"✅\s*G28/G29\s*变异演练通过",
]

# ── 通用小工具 ────────────────────────────────────────────────────────────────────────


def _rel(root: Path, path: Path | None) -> str | None:
    """相对仓库根的 posix 路径（M7 manifest 用反斜杠；M8 统一 `/`，跨平台可核）。"""
    if path is None:
        return None
    try:
        return Path(path).resolve().relative_to(Path(root).resolve()).as_posix()
    except (ValueError, OSError):
        return Path(path).as_posix()


def _text(path: Path) -> str | None:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None


def _parse_dt(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        return datetime.fromisoformat(str(value))
    except ValueError:
        return None


def _sha_matches(left: str | None, right: str | None) -> bool:
    """短/长 sha 互相前缀匹配（至少 7 位，避免偶然前缀）。"""
    a = (left or "").strip().lower()
    b = (right or "").strip().lower()
    if not a or not b:
        return False
    if a == b:
        return True
    if len(a) < 7 or len(b) < 7:
        return False
    return a.startswith(b) or b.startswith(a)


def _add_issue(entry: dict, reason: str) -> None:
    reasons = entry.setdefault("missing_result_lines", [])
    if reason not in reasons:
        reasons.append(reason)
    entry["ok"] = False
    _refresh_detail(entry)


def _refresh_detail(entry: dict) -> None:
    if entry.get("ok"):
        return
    reasons = list(entry.get("missing_result_lines") or [])
    if entry.get("reason") and entry["reason"] not in reasons:
        reasons.insert(0, entry["reason"])
    entry["detail"] = "红：" + "；".join(str(item) for item in reasons) if reasons else "红：未通过"


def _finalize(entry: dict, root: Path, evidence_paths: list[Path | None],
              ok_detail: str = "", warnings: list[str] | None = None) -> dict:
    """收口：ok 以 issues/reason 为准；补 detail / evidence（已存在文件，posix 相对路径）。"""
    if entry.get("reason"):
        entry["reason"] = str(entry["reason"]).replace("\\", "/")
    reasons = list(entry.get("missing_result_lines") or [])
    if entry.get("reason") and entry["reason"] not in reasons:
        reasons.insert(0, entry["reason"])
    entry["ok"] = bool(entry.get("ok")) and not reasons
    entry["evidence"] = [_rel(root, path) for path in evidence_paths
                         if path is not None and Path(path).exists()]
    if entry.get("log"):
        entry["log"] = str(entry["log"]).replace("\\", "/")
    if entry["ok"]:
        entry["detail"] = ok_detail or "判据通过"
    else:
        entry["detail"] = "红：" + "；".join(str(item) for item in reasons) if reasons else "红：未通过"
    if warnings:
        entry["warnings"] = list(warnings)
    return entry


def _read_baseline(root: Path) -> int | None:
    path = root / "tools" / "dev" / "test_baseline.txt"
    text = _text(path)
    if text is None:
        return None
    match = re.search(r"^\s*min_tests\s*=\s*(\d+)\s*$", text, re.M)
    return int(match.group(1)) if match else None


def _changed_files(root: Path, commit: str) -> list[str]:
    """被验 commit 自身的改动文件（git show --name-only；根提交回退 diff-tree）。"""
    if not commit:
        return []
    raw = git(root, "show", "--name-only", "--format=", commit)
    files = [line.strip() for line in raw.splitlines() if line.strip()]
    if not files:
        raw = git(root, "diff-tree", "--no-commit-id", "--name-only", "-r", "--root", commit)
        files = [line.strip() for line in raw.splitlines() if line.strip()]
    if not files:
        # 合并提交：git show 的 combined diff 可能为空 → 对第一父取 diff
        raw = git(root, "diff", "--name-only", f"{commit}^1", commit)
        files = [line.strip() for line in raw.splitlines() if line.strip()]
    return files


def _find_ci_files(evidence: Path) -> tuple[Path | None, Path | None]:
    """CI 落盘候选：ci_fetch_v3.py 现行写 ci/{run,jobs}.json；兼容 run-*.json / jobs-*.json。"""
    ci_dir = evidence / "ci"

    def pick(exact: str, globs: tuple[str, ...]) -> Path | None:
        candidate = ci_dir / exact
        if candidate.is_file():
            return candidate
        for pattern in globs:
            found = sorted(item for item in ci_dir.glob(pattern) if item.is_file())
            if found:
                return found[-1]
        return None

    return pick("run.json", ("run-*.json", "run_*.json")), pick(
        "jobs.json", ("jobs-*.json", "jobs_*.json"))


def _collect_shots(root: Path, evidence: Path) -> list[dict]:
    shots = collect_screenshots(root, evidence)
    for shot in shots:
        shot["path"] = str(shot.get("path", "")).replace("\\", "/")
    return shots


def _time_range(shots: list[dict]) -> tuple[str | None, str | None]:
    stamps = sorted(str(item["captured_at"]) for item in shots if item.get("captured_at"))
    if not stamps:
        return None, None
    return stamps[0], stamps[-1]


# ── criteria 判定 ─────────────────────────────────────────────────────────────────────


def check_local_verify(root: Path, evidence: Path) -> dict:
    path = evidence / "local-verify.txt"
    entry = log_entry(root, evidence, "local-verify.txt", "bash tools/dev/verify.sh",
                      [r"✔ 1/2", r"✔ 2/2", r"判据全过"])
    text = _text(path)
    if text is not None:
        for pattern in (r"❌ 判据没过", r"✘ 1/2", r"✘ 2/2"):
            if re.search(pattern, text):
                _add_issue(entry, f"出现失败行 {pattern}")
    detail = "✔ 1/2 + ✔ 2/2 + ✅ 判据全过（verify.sh）"
    if "executed" in entry:
        detail += f"；executed={entry['executed']} failures={entry['failures']}"
    return _finalize(entry, root, [path], detail)


def check_gates(root: Path, evidence: Path) -> dict:
    path = evidence / "gates.txt"
    entry = log_entry(
        root, evidence, "gates.txt",
        "python3 tools/gates/run_all.py && python3 tools/ios/check_pbxproj_v3.py",
        [r"全绿：\d+ 道闸 \+ \d+ 场考试", r"pbxproj 检查通过：", r"✅ 全绿"])
    text = _text(path)
    if text is not None:
        hit = re.search(r"全绿：(\d+) 道闸 \+ (\d+) 场考试", text)
        if hit:
            gates, exams = int(hit.group(1)), int(hit.group(2))
            entry["gates"] = gates
            entry["exams"] = exams
            if gates < MIN_GATES:
                _add_issue(entry, f"闸数 {gates} < {MIN_GATES}（M8 = 25 闸）")
            if exams < MIN_EXAMS:
                _add_issue(entry, f"考试数 {exams} < {MIN_EXAMS}（M8 = 25 场考试）")
            if gates != exams:
                _add_issue(entry, f"闸数 {gates} != 考试数 {exams}")
        pbx = re.search(r"pbxproj 检查通过：(\d+) 个对象，(\d+) 个 target", text)
        if pbx:
            entry["pbxproj"] = {"objects": int(pbx.group(1)), "targets": int(pbx.group(2))}
        duration = re.search(r"全绿：\d+ 道闸 \+ \d+ 场考试[^\n]*用时\s*([0-9.]+)\s*s", text)
        if duration:
            entry["duration_s"] = float(duration.group(1))
    detail = f"{entry.get('gates', '?')} 道闸 + {entry.get('exams', '?')} 场考试全绿；pbxproj 通过"
    if "pbxproj" in entry:
        detail += f"（{entry['pbxproj']['objects']} 对象 / {entry['pbxproj']['targets']} target）"
    return _finalize(entry, root, [path], detail)


def check_swift_test(root: Path, evidence: Path) -> dict:
    path = evidence / "swift-test.txt"
    entry = log_entry(
        root, evidence, "swift-test.txt", "swift test --package-path ios-v3/Packages/JZCoreKit",
        [r"Executed [0-9]+ tests?, with 0 failures",
         r"Test Suite 'All tests' passed|All tests passed"])
    text = _text(path)
    baseline = _read_baseline(root)
    if baseline is not None:
        entry["baseline"] = baseline
    if text is not None:
        matches = re.findall(r"Executed (\d+) tests?, with (\d+) failures", text)
        if matches:
            executed, failures = int(matches[-1][0]), int(matches[-1][1])
            entry["executed"] = executed
            entry["failures"] = failures
            if failures != 0:
                _add_issue(entry, f"末条 Executed 结果 failures={failures}（要求 0）")
            if baseline is not None and executed < baseline:
                _add_issue(entry, f"executed {executed} < 基线 {baseline}（tools/dev/test_baseline.txt）")
        else:
            _add_issue(entry, "未解析到 Executed <N> tests, with <M> failures")
        skipped = re.findall(r"skipped", text)
        if skipped:
            entry["skipped_occurrences"] = len(skipped)
            _add_issue(entry, f"出现 skipped（{len(skipped)} 处；M0 口径 0 skip）")
    detail = f"executed={entry.get('executed', '?')} failures={entry.get('failures', '?')}"
    if baseline is not None:
        detail += f"（基线 {baseline}）"
    detail += "；All tests passed；0 skipped"
    return _finalize(entry, root, [path], detail)


def check_a1(root: Path, evidence: Path) -> dict:
    sim = evidence / "simulator"
    path = sim / "build" / "a1-drill-result.log"
    entry = log_entry(root, sim, "build/a1-drill-result.log",
                      "bash tools/dev/a1_dependency_drill.sh（CI simulator job）", A1_REQUIRED)
    return _finalize(entry, root, [path], "A-1 演练通过（跨包 A/B/C + 系统框架 D 预期红）")


def check_uitest(root: Path, evidence: Path) -> dict:
    sim = evidence / "simulator"
    path = sim / "build" / "v3-uitest.log"
    entry = log_entry(
        root, sim, "build/v3-uitest.log",
        "xcodebuild test（CI simulator job，全部 UI 用例 0 失败）",
        [r"Executed [0-9]+ tests?, with 0 failures", r"TEST SUCCEEDED"])
    text = _text(path)
    if text is not None:
        matches = re.findall(r"Executed (\d+) tests?, with (\d+) failures", text)
        if matches:
            executed, failures = int(matches[-1][0]), int(matches[-1][1])
            entry["executed"] = executed
            entry["failures"] = failures
            if failures != 0:
                _add_issue(entry, f"末条 Executed 结果 failures={failures}（要求 0）")
            if executed < MIN_UI_TESTS:
                _add_issue(entry, f"UI executed {executed} < {MIN_UI_TESTS}（既有 107 条不得减少）")
        else:
            _add_issue(entry, "未解析到 Executed <N> tests, with <M> failures")
        failed_cases = re.findall(r"Test Case .* failed", text)
        entry["failed_cases"] = len(failed_cases)
        if failed_cases:
            _add_issue(entry, f"出现 {len(failed_cases)} 条 Test Case .* failed")
        if re.search(r"TEST FAILED", text):
            _add_issue(entry, "出现 TEST FAILED")
    detail = (f"TEST SUCCEEDED；UI executed={entry.get('executed', '?')} "
              f"failures={entry.get('failures', '?')}；0 条 Test Case failed（≥{MIN_UI_TESTS}）")
    return _finalize(entry, root, [path], detail)


def check_g28_g29(root: Path, evidence: Path, commit: str) -> dict:
    name = "g28-g29-system-drill.log"
    path = evidence / name
    entry = log_entry(
        root, evidence, name,
        "python3 tools/dev/g28_g29_system_drill.py（本机 WSL；G28/G29 M1–M4 预期红；真实仓库 0 命中）",
        G28_G29_REQUIRED)
    text = _text(path)
    warnings: list[str] = []
    if text is not None:
        head_hit = re.search(r"HEAD[：:=]\s*([0-9a-fA-F]{7,40})", text)
        if head_hit:
            entry["head_sha"] = head_hit.group(1)
            entry["head_matches_commit"] = _sha_matches(entry["head_sha"], commit)
        branch_hit = re.search(r"branch=([^\s]+)", text)
        if branch_hit:
            entry["branch"] = branch_hit.group(1)
        duration = re.search(r"用时\s*[:：]?\s*([0-9]+(?:\.[0-9]+)?)\s*s", text)
        entry["duration_s"] = float(duration.group(1)) if duration else None
        mutations = re.findall(r"✔\s*M(\d+)", text)
        entry["mutations_seen"] = sorted({f"M{num}" for num in mutations})
        entry["g28_red"] = bool(re.search(G28_RED_RE, text))
        entry["g29_red"] = bool(re.search(G29_RED_RE, text))
        entry["real_repo_g28_exit0"] = bool(re.search(r"真实仓库[^\n]*G28[^\n]*exit=0", text))
        entry["real_repo_g29_exit0"] = bool(re.search(r"真实仓库[^\n]*G29[^\n]*exit=0", text))
        if entry.get("head_sha") and commit and not entry.get("head_matches_commit"):
            warnings.append(
                f"演练日志 HEAD={entry['head_sha'][:8]} 与被验 commit {commit[:8]} 不一致"
                "（演练可能早于冻结 commit；记录不判红，建议 lead 核对/必要时重跑）")
    bits = ["M1–M4 预期红", "G28/G29 真实仓库 exit=0"]
    if entry.get("head_sha"):
        flag = "==" if entry.get("head_matches_commit") else "!="
        bits.append(f"HEAD={entry['head_sha'][:8]}（{flag} commit）")
    if entry.get("duration_s") is not None:
        bits.append(f"用时 {entry['duration_s']}s")
    return _finalize(entry, root, [path], "；".join(bits), warnings=warnings)


def check_ci(root: Path, evidence: Path, commit: str) -> tuple[dict, dict]:
    """返回 (criteria 里的 ci 条目, 顶层 manifest['ci'])。缺项/坏 JSON 一律 red。"""
    run_json, jobs_json = _find_ci_files(evidence)
    entry: dict = {
        "id": "ci",
        "command": ("py -3.14 tools/dev/ci_fetch_v3.py --sha <被验 commit> --round <round> "
                    "--require-success（联网抓取；本脚本只读落盘 JSON）"),
        "ok": False,
        "evidence": [],
        "missing_result_lines": [],
    }
    top: dict = {"ok": False, "workflow": None, "run_number": None, "run_url": None,
                 "head_sha": None, "conclusion": None, "jobs": [], "job_count": 0,
                 "head_sha_matches_commit": False}
    missing = []
    if run_json is None:
        missing.append("ci/run.json（或 ci/run-*.json）")
    if jobs_json is None:
        missing.append("ci/jobs.json（或 ci/jobs-*.json）")
    if missing:
        _add_issue(entry, "缺 " + "、".join(missing))
        top["missing"] = missing
        return _finalize(entry, root, [p for p in (run_json, jobs_json) if p is not None]), top
    try:
        parsed = parse_ci(run_json, jobs_json)
    except Exception as exc:  # noqa: BLE001 - 坏 JSON 必须判红，不能崩
        _add_issue(entry, f"CI JSON 解析失败：{type(exc).__name__}: {exc}")
        return _finalize(entry, root, [run_json, jobs_json]), top
    jobs = list(parsed.get("jobs") or [])
    head_sha = str(parsed.get("head_sha") or "")
    head_matches = _sha_matches(head_sha, commit)
    conclusion = parsed.get("conclusion")
    if conclusion != "success":
        _add_issue(entry, f"run conclusion={conclusion!r} != 'success'")
    if not jobs:
        _add_issue(entry, "jobs.json 无 job")
    elif len(jobs) < MIN_CI_JOBS:
        _add_issue(entry, f"job 数 {len(jobs)} < {MIN_CI_JOBS}（S1 要求 gates/logic/simulator/ipa 全绿）")
    bad_jobs = [f"{job.get('name')}:{job.get('conclusion')}" for job in jobs
                if job.get("conclusion") != "success"]
    if bad_jobs:
        _add_issue(entry, "job 未全 success：" + "、".join(bad_jobs))
    if not head_sha:
        _add_issue(entry, "run.json 缺 head_sha")
    elif not head_matches:
        _add_issue(entry, f"run.json head_sha={head_sha[:12]}… != 被验 commit {commit[:12]}…")
    entry.update({
        "workflow": parsed.get("workflow"),
        "run_number": parsed.get("run_number"),
        "run_url": parsed.get("run_url"),
        "head_sha": head_sha,
        "head_sha_matches_commit": head_matches,
        "conclusion": conclusion,
        "jobs": jobs,
        "job_count": len(jobs),
        "log": _rel(root, run_json),
        "log_sha256": sha256(run_json),
        "log_mtime": iso(run_json.stat().st_mtime),
        "jobs_json": _rel(root, jobs_json),
        "jobs_sha256": sha256(jobs_json),
        "jobs_mtime": iso(jobs_json.stat().st_mtime),
    })
    entry["ok"] = not entry["missing_result_lines"]
    top = {
        "ok": entry["ok"],
        "workflow": entry["workflow"],
        "run_number": entry["run_number"],
        "run_url": entry["run_url"],
        "head_sha": head_sha,
        "conclusion": conclusion,
        "jobs": jobs,
        "job_count": len(jobs),
        "head_sha_matches_commit": head_matches,
        "run_json": _rel(root, run_json),
        "jobs_json": _rel(root, jobs_json),
    }
    detail = (f"run #{entry['run_number']}（{entry['workflow']}）conclusion=success；"
              f"{len(jobs)}/{len(jobs)} job success；head_sha={head_sha[:8]}… == commit；jobs: "
              + "、".join(str(job.get("name")) for job in jobs))
    return _finalize(entry, root, [run_json, jobs_json], detail), top


def check_ipa(root: Path, evidence: Path, commit: str) -> dict:
    ipa_dir = evidence / "ipa"
    entry: dict = {
        "id": "ipa",
        "command": ("py -3.14 tools/dev/ci_fetch_v3.py --sha <被验 commit> --round <round>"
                    "（ipa artifact：ios-ipa → ipa/）"),
        "ok": False,
        "evidence": [],
        "missing_result_lines": [],
    }
    candidates = (sorted(path for path in ipa_dir.rglob("*.ipa") if path.is_file())
                  if ipa_dir.is_dir() else [])
    preferred = [path for path in candidates if path.name.startswith("JZ-Music-v")]
    pool = preferred or candidates
    warnings: list[str] = []
    chosen = None
    matched_by = None
    if pool:
        if len(pool) == 1:
            chosen, matched_by = pool[0], "only"
        else:
            by_commit = [path for path in pool
                         if commit and commit[:7].lower() in path.name.lower()]
            if by_commit:
                chosen, matched_by = sorted(by_commit, key=lambda p: p.name)[-1], "commit"
            else:
                chosen = sorted(pool, key=lambda p: (p.stat().st_mtime, p.name))[-1]
                matched_by = "newest"
                warnings.append(
                    f"ipa/ 有 {len(pool)} 个包且文件名都不含 commit {commit[:7] or '-'}，取最新 {chosen.name}")
        if not preferred:
            warnings.append(f"ipa/ 下无 JZ-Music-v*.ipa，回退取 {chosen.name}（请核对 CI 产物命名）")
    if chosen is None:
        found = "、".join(path.name for path in candidates[:5]) or "无任何 .ipa"
        _add_issue(entry, f"缺 ipa/JZ-Music-v*.ipa（当前 ipa/：{found}）")
        return _finalize(entry, root, [], warnings=warnings)
    size = chosen.stat().st_size
    digest = sha256(chosen)
    entry.update({
        "path": _rel(root, chosen),
        "name": chosen.name,
        "bytes": size,
        "sha256": digest,
        "log": _rel(root, chosen),
        "log_sha256": digest,
        "log_mtime": iso(chosen.stat().st_mtime),
        "matched_by": matched_by,
        "candidates": [_rel(root, path) for path in candidates],
        "filename_pattern": "JZ-Music-v*.ipa" if preferred else "*.ipa",
        "widget_note": "Widget 嵌入/版本/scheme 由 CI ipa job 保证；本脚本只记 ipa 文件信息",
    })
    if size <= 0:
        _add_issue(entry, f"ipa 文件为空（{size} bytes）：{chosen.name}")
    entry["ok"] = not entry["missing_result_lines"] and size > 0
    name_note = "JZ-Music-v*.ipa" if preferred else "非 JZ-Music-v*.ipa（回退 *.ipa，请核对）"
    detail = (f"{chosen.name}；bytes={size}；sha256={digest[:16]}…；matched_by={matched_by}；"
              f"{name_note}")
    return _finalize(entry, root, [chosen], detail, warnings=warnings)


def check_device_system(root: Path, evidence: Path, commit_time: str) -> dict:
    """真机 `device/system`：保守口径要求 `checks.json`；缺目录时由 evaluate 决定是否调用。"""
    device_dir = evidence / "device" / "system"
    checks_path = device_dir / "checks.json"
    entry: dict = {
        "id": "device/system",
        "command": ("tools/dev/mtc_runner.py（M8_SYS_* 自动轮）+ tools/dev/device_system_evidence.py"
                    "（--snapshot-json / --export-scan-json / --manual-report；只读、不联网）"),
        "ok": True,
        "evidence": [],
        "issues": [],
        "missing_result_lines": [],
        "checks": {},
        "runs": {},
        "unverified": [],
    }
    warnings: list[str] = []
    present = (sorted(path.relative_to(device_dir).as_posix()
                      for path in device_dir.rglob("*") if path.is_file())
               if device_dir.is_dir() else [])
    entry["present_files"] = present[:40]
    entry["present_files_count"] = len(present)
    if not checks_path.is_file():
        found = [name for name in ("manual-report.md", "export-scan.json", "snapshot.json", "shots")
                 if (device_dir / name).exists()]
        reason = ("缺 device/system/checks.json（真机段必须由 device_system_evidence.py 汇总产出；"
                  "保守口径：不接受仅 manual-report.md/export-scan.json 代替）")
        if found:
            reason += f"；当前仅有 {', '.join(found)}"
        _add_issue(entry, reason)
        entry["ok"] = False
        return _finalize(entry, root, [checks_path], warnings=warnings)
    try:
        payload = json.loads(checks_path.read_text(encoding="utf-8"))
        if not isinstance(payload, dict):
            raise ValueError("顶层不是 JSON 对象")
    except Exception as exc:  # noqa: BLE001 - 坏文件必须判红，不静默
        _add_issue(entry, f"checks.json 解析失败：{type(exc).__name__}: {exc}")
        entry["ok"] = False
        return _finalize(entry, root, [checks_path], warnings=warnings)

    # checks：list[{id, ok}] 为主，兼容 dict{id: bool}（M7 checks 形状）
    checks: dict[str, bool] = {}
    raw_checks = payload.get("checks")
    if isinstance(raw_checks, list):
        for index, item in enumerate(raw_checks):
            if isinstance(item, dict):
                cid = str(item.get("id") or item.get("name") or f"check[{index}]")
                value = item.get("ok")
                if not isinstance(value, bool):
                    value = str(item.get("verdict") or item.get("status") or "").upper() in (
                        "PASS", "PASSED", "OK")
                checks[cid] = bool(value)
            else:
                checks[f"check[{index}]"] = False
    elif isinstance(raw_checks, dict):
        for key, value in raw_checks.items():
            if isinstance(value, bool):
                checks[str(key)] = value
            elif isinstance(value, dict):
                checks[str(key)] = bool(value.get("ok")) or str(
                    value.get("verdict") or "").upper() in ("PASS", "PASSED", "OK")
            else:
                checks[str(key)] = bool(value)
    else:
        _add_issue(entry, "checks.json 缺 checks 数组/对象")
    entry["checks"] = checks
    if not checks:
        _add_issue(entry, "checks 为空（真机 checks 至少 1 项）")
    false_checks = [cid for cid, value in checks.items() if not value]
    if false_checks:
        _add_issue(entry, f"checks 有 {len(false_checks)} 项未过：{', '.join(false_checks[:10])}")
    if payload.get("ok") is False:
        _add_issue(entry, "checks.json 顶层 ok=false")

    raw_issues = payload.get("issues", [])
    if isinstance(raw_issues, list):
        entry["issues"] = raw_issues
        if raw_issues:
            _add_issue(entry, f"issues 非空（{len(raw_issues)} 条）："
                              f"{json.dumps(raw_issues[:3], ensure_ascii=False)[:300]}")
    else:
        _add_issue(entry, "issues 不是数组")

    def _run_ok(run) -> tuple[bool, str, dict]:
        if isinstance(run, bool):
            return run, "", {"verdict": None, "passed": None, "total": None, "captured_at": None}
        if not isinstance(run, dict):
            return False, f"run 非对象：{run!r}", {}
        verdict = str(run.get("verdict") or "").upper()
        status = str(run.get("status") or "").upper()
        passed, total = run.get("passed"), run.get("total")
        meta = {"verdict": run.get("verdict"), "status": run.get("status"),
                "passed": passed, "total": total, "captured_at": run.get("captured_at")}
        # 自动场景 run：device_system_evidence.py 写 status=PASS|FAIL|MISSING + verdict=PASS|FAIL
        if status in ("FAIL", "FAILED", "MISSING", "ERROR"):
            return False, f"status={status} verdict={verdict or '-'}", meta
        if isinstance(run.get("ok"), bool):
            return run["ok"], f"verdict={verdict or '-'}", meta
        if verdict:
            # status/verdict 是 device_system_evidence.py 的权威字段；passed/total 只作展示/告警。
            okv = verdict in ("PASS", "PASSED", "OK")
            note = f"verdict={verdict} passed={passed}/{total}"
            if (okv and isinstance(passed, int) and isinstance(total, int)
                    and total > 0 and passed != total):
                note += "（passed != total，以 verdict 为准）"
            return okv, note, meta
        if isinstance(passed, int) and isinstance(total, int):
            return (total > 0 and passed == total), f"passed={passed}/{total}", meta
        return False, "缺 verdict/ok/passed+total", meta

    raw_runs = payload.get("runs", [])
    runs: dict[str, dict] = {}
    if isinstance(raw_runs, list):
        for index, run in enumerate(raw_runs):
            rid = (str(run.get("id") or run.get("name") or run.get("round") or f"run[{index}]")
                   if isinstance(run, dict) else f"run[{index}]")
            okv, note, meta = _run_ok(run)
            runs[rid] = {"ok": okv, "note": note, **meta}
            if not okv:
                _add_issue(entry, f"run {rid} 未 PASS（{note}）")
    elif isinstance(raw_runs, dict):
        for rid, run in raw_runs.items():
            okv, note, meta = _run_ok(run)
            runs[str(rid)] = {"ok": okv, "note": note, **meta}
            if not okv:
                _add_issue(entry, f"run {rid} 未 PASS（{note}）")
    elif raw_runs is not None:
        _add_issue(entry, f"runs 格式非法（{type(raw_runs).__name__}）")
    entry["runs"] = runs
    entry["runs_count"] = len(runs)
    # 轮次 captured_at（M8 时间链：各轮 captured_at ≥ commit_time；最早值并入 log_mtime 供 time_chain 核）
    run_stamps: list[str] = []
    for rid, meta in runs.items():
        captured = meta.get("captured_at") if isinstance(meta, dict) else None
        if captured in (None, ""):
            continue
        parsed = _parse_dt(str(captured))
        if parsed is None:
            warnings.append(f"run {rid} 的 captured_at 无法解析：{captured!r}（未计入时间链）")
            continue
        run_stamps.append(iso(parsed.timestamp()))
    entry["runs_first_captured_at"] = min(run_stamps) if run_stamps else None
    entry["runs_last_captured_at"] = max(run_stamps) if run_stamps else None

    raw_unverified = payload.get("unverified", [])
    if isinstance(raw_unverified, list):
        entry["unverified"] = raw_unverified
    else:
        warnings.append("unverified 不是数组，未记录")
        entry["unverified"] = []
    raw_unverified_ids = payload.get("unverified_ids", [])
    entry["unverified_ids"] = raw_unverified_ids if isinstance(raw_unverified_ids, list) else []

    shots = sorted(path for path in device_dir.rglob("*.png") if path.is_file())
    entry["shots"] = [_rel(root, path) for path in shots]
    entry["screenshots_count"] = len(shots)
    stamps = sorted(iso(path.stat().st_mtime) for path in shots)
    entry["first_captured_at"] = stamps[0] if stamps else None
    entry["last_captured_at"] = stamps[-1] if stamps else None
    commit_dt = _parse_dt(commit_time)
    if stamps and commit_dt is not None:
        first_dt = _parse_dt(stamps[0])
        if first_dt is not None and first_dt < commit_dt:
            _add_issue(entry, f"device/system 首张截图 captured_at {stamps[0]} 早于 code commit {commit_time}")
    # log_mtime 取「最早证据时间」= min(checks.json mtime, runs captured_at)：与 M7 device entry 同口径，
    # 让 main 的时间闸把「run 轮次早于 commit」也判红（仅真机模式强制）。
    evidence_stamps = [iso(checks_path.stat().st_mtime), *run_stamps]
    entry.update({
        "log": _rel(root, checks_path),
        "log_sha256": sha256(checks_path),
        "log_mtime": min(evidence_stamps),
        "checks_count": len(checks),
    })
    entry["ok"] = not entry["missing_result_lines"]
    passed_runs = sum(1 for item in runs.values() if item["ok"])
    detail = (f"checks {len(checks) - len(false_checks)}/{len(checks)} 全 true；"
              f"runs {passed_runs}/{len(runs)} PASS；issues=0；"
              f"unverified={len(entry['unverified'])} 条；截图 {len(shots)} 张")
    return _finalize(entry, root, [checks_path, *shots], detail, warnings=warnings)


# ── 组装 manifest ─────────────────────────────────────────────────────────────────────


def evaluate(root: Path, evidence: Path | str | None = None, *, round_name: str = DEFAULT_ROUND,
             commit: str | None = None, slice_name: str = "sys", require_device: bool = False,
             strict_time: bool = False) -> dict:
    """只读核证据并组装 manifest（不写盘、不打印；main() 负责落盘与输出）。"""
    root = Path(root).resolve()
    if evidence is None:
        evidence_path = root / "evidence" / round_name
    else:
        evidence_path = Path(evidence)
        if not evidence_path.is_absolute():
            evidence_path = root / evidence_path
        evidence_path = evidence_path.resolve()

    head = git(root, "rev-parse", "HEAD")
    given = (commit or head or "").strip()
    resolved = git(root, "rev-parse", "--verify", f"{given}^{{commit}}") if given else ""
    resolved_commit = resolved or given
    commit_short = resolved_commit[:8] if resolved_commit else "unknown"
    commit_time = git(root, "log", "-1", "--format=%cI", resolved_commit) if resolved_commit else ""
    branch = git(root, "rev-parse", "--abbrev-ref", "HEAD")
    changed = _changed_files(root, resolved_commit)

    device_dir = evidence_path / "device" / "system"
    include_device = bool(require_device or device_dir.is_dir())
    mode = "device" if include_device else "pre-device"

    local = check_local_verify(root, evidence_path)
    gates = check_gates(root, evidence_path)
    swift = check_swift_test(root, evidence_path)
    a1 = check_a1(root, evidence_path)
    uitest = check_uitest(root, evidence_path)
    drill = check_g28_g29(root, evidence_path, resolved_commit)
    ci_entry, ci_top = check_ci(root, evidence_path, resolved_commit)
    ipa = check_ipa(root, evidence_path, resolved_commit)
    criteria = [local, gates, swift, a1, uitest, drill, ci_entry, ipa]
    device_entry: dict | None = None
    if include_device:
        device_entry = check_device_system(root, evidence_path, commit_time)
        criteria.append(device_entry)

    warnings: list[str] = []
    for criterion in criteria:
        for note in criterion.get("warnings", []) or []:
            warnings.append(f"{criterion['id']}: {note}")

    # 时间顺序：预设备默认只记录（证据常在 commit 后生成/提交）；真机模式 / --strict-time 强制。
    enforce = mode == "device" or bool(strict_time)
    commit_dt = _parse_dt(commit_time)
    early: list[str] = []
    if commit_dt is not None:
        for criterion in criteria:
            stamp = criterion.get("log_mtime")
            if not stamp:
                continue
            stamp_dt = _parse_dt(str(stamp))
            if stamp_dt is None:
                continue
            if stamp_dt < commit_dt:
                criterion["mtime_before_commit"] = True
                early.append(str(criterion["id"]))
                if enforce:
                    _add_issue(criterion, f"日志时间 {stamp} 早于 code commit {commit_time}")
    if early and not enforce:
        warnings.append(
            f"预设备模式未强制时间链：{', '.join(early)} 的 mtime 早于 commit_time {commit_time}"
            "（记录不判红；加 --strict-time 可判红）")

    shots = _collect_shots(root, evidence_path)
    first, last = _time_range(shots)
    shots_early: list[str] = []
    if commit_dt is not None:
        for shot in shots:
            stamp_dt = _parse_dt(str(shot.get("captured_at") or ""))
            if stamp_dt is not None and stamp_dt < commit_dt:
                shots_early.append(str(shot["path"]))
    if shots_early:
        warnings.append(
            f"有 {len(shots_early)} 张截图 captured_at 早于 commit_time {commit_time}"
            "（预设备不判红；真机成品须 first/last_captured_at ≥ commit_time，旧图请移出本 round）")

    time_chain = {
        "mode": mode,
        "enforced": enforce,
        "commit_time": commit_time,
        "ok": not (early and enforce),
        "mtime_before_commit": early,
        "checked": [str(item["id"]) for item in criteria if item.get("log_mtime")],
        "first_captured_at": first,
        "last_captured_at": last,
        "screenshots_before_commit": shots_early,
    }

    manifest = {
        "round": round_name,
        "generated_at": iso(datetime.now(tz=timezone.utc).timestamp()),
        "mode": mode,
        "git": {
            "commit": resolved_commit,
            "commit_short": commit_short,
            "commit_time": commit_time,
            "branch": branch,
            "changed_files": changed,
            "changed_files_count": len(changed),
        },
        "criteria": criteria,
        "screenshots": shots,
        "first_captured_at": first,
        "last_captured_at": last,
        "time_chain": time_chain,
        "declarations": {
            "note": ("自述，裁判一律打折：本包由 tools/dev/evidence_m8.py 生成，只记录落盘日志/文件的"
                     "哈希与正向后判据；不运行耗时命令、不联网、不碰设备。"),
            "mode": mode,
            "slice": slice_name,
            "generator": "tools/dev/evidence_m8.py",
        },
        "ci": ci_top,
        "warnings": warnings,
    }
    if device_entry is not None:
        # 真机成品：把 device/system 的 unverified（与 checklist/index/judge 同序同标题）透传到顶层。
        manifest["unverified"] = list(device_entry.get("unverified") or [])
        manifest["unverified_ids"] = list(device_entry.get("unverified_ids") or [])
    return manifest


def default_out_path(evidence: Path, manifest: dict) -> Path:
    if manifest.get("mode") == "device":
        return evidence / "manifest.json"
    short = str((manifest.get("git") or {}).get("commit_short") or "unknown")
    return evidence / f"manifest-pre-device-{short}.json"


def manifest_ok(manifest: dict) -> bool:
    criteria = manifest.get("criteria") or []
    return bool(criteria) and all(item.get("ok") for item in criteria) and bool(
        (manifest.get("ci") or {}).get("ok"))


# ── CLI ───────────────────────────────────────────────────────────────────────────────


def _ensure_utf8_stdio() -> None:
    """Windows 重定向到文件/管道时切 UTF-8，避免中文/✔/✅ 在 cp936 下抛 UnicodeEncodeError。"""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except (AttributeError, OSError, ValueError):
            pass


def _print_report(manifest: dict, root: Path, out: Path, written: bool, label: str) -> None:
    if written:
        print(f"写入 {_rel(root, out)}（mode={manifest['mode']}）")
    else:
        print(f"{label}（不写 manifest）：mode={manifest['mode']}；out={_rel(root, out)}")
    for criterion in manifest["criteria"]:
        print(f"  · {criterion['id']}: ok={criterion['ok']}")
        if not criterion["ok"]:
            reasons = criterion.get("missing_result_lines") or []
            if not reasons and criterion.get("reason"):
                reasons = [criterion["reason"]]
            for reason in reasons or ["未通过"]:
                print(f"      ✘ {reason}")
    ci = manifest.get("ci") or {}
    print(f"  · ci: ok={ci.get('ok')}（run #{ci.get('run_number')}，{ci.get('job_count', 0)} job，"
          f"head_sha={str(ci.get('head_sha') or '')[:8]}…）")
    shots = manifest.get("screenshots") or []
    span = (f"（{manifest['first_captured_at']} → {manifest['last_captured_at']}）"
            if manifest.get("first_captured_at") else "")
    print(f"  · screenshots: {len(shots)} 张{span}")
    chain = manifest.get("time_chain") or {}
    print(f"  · time_chain: mode={chain.get('mode')} enforced={chain.get('enforced')} "
          f"ok={chain.get('ok')} mtime_before_commit={len(chain.get('mtime_before_commit') or [])}")
    for note in manifest.get("warnings") or []:
        print(f"  ! {note}")
    red = [str(item["id"]) for item in manifest["criteria"] if not item["ok"]]
    if manifest_ok(manifest):
        print(f"✅ 全绿：{len(manifest['criteria'])}/{len(manifest['criteria'])} criteria ok；ci ok")
    else:
        if not ci.get("ok") and "ci" not in red:
            red.append("ci")
        print(f"❌ 有红：{', '.join(red) if red else '未知'}")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="evidence_m8.py",
        description=("M8 片 1 证据生成器（预设备 / 真机 manifest）：只核已落盘日志与文件，"
                     "不跑耗时命令、不联网、不碰设备；全绿退出 0，有红退出 1。"),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "落盘路径（默认 `<root>/evidence/<round>/`）：\n"
            "  local-verify.txt / gates.txt / swift-test.txt / g28-g29-system-drill.log\n"
            "  simulator/build/{a1-drill-result.log, v3-uitest.log}\n"
            "  ci/{run.json, jobs.json}；ipa/JZ-Music-v*.ipa；device/system/checks.json（仅真机）\n"
            "默认输出：预设备 → manifest-pre-device-<sha8>.json；真机 → manifest.json"
        ))
    parser.add_argument("--round", default=DEFAULT_ROUND,
                        help=f"验收轮次目录名（默认 {DEFAULT_ROUND}；证据目录 evidence/<round>/）")
    parser.add_argument("--slice", choices=list(SLICES), default="sys",
                        help="sys | pre（本轮等价：预设备模式；真机由 --device 或 device/system 目录自动纳入）")
    parser.add_argument("--commit", "--code-sha", dest="commit", default=None,
                        help="被验 commit（默认 git rev-parse HEAD；可传短 sha，manifest 归一化为完整 sha）")
    parser.add_argument("--root", default=str(Path(__file__).resolve().parents[2]),
                        help="仓库根（默认脚本上两级；selftest 用临时目录）")
    parser.add_argument("--evidence", default=None,
                        help="证据目录（默认 <root>/evidence/<round>；须位于 --root 内，便于记录相对路径；"
                             "selftest 用临时 --root）")
    parser.add_argument("--out", default=None,
                        help="manifest 输出路径（默认按模式：manifest-pre-device-<sha8>.json / manifest.json）")
    parser.add_argument("--device", action="store_true",
                        help="纳入 device/system（真机模式）；缺目录/缺 checks.json 判红")
    parser.add_argument("--strict-time", action="store_true",
                        help="预设备模式也强制证据 mtime ≥ commit_time（默认预设备只记录不判红）")
    parser.add_argument("--check", action="store_true",
                        help="只校验、不写 manifest；打印每条 criteria 状态与红项原因；全 ok 返回 0，有红返回 1")
    parser.add_argument("--dry-run", action="store_true", help="不写 manifest，仅打印将写入路径与状态")
    return parser


def main(argv: list[str] | None = None) -> int:
    _ensure_utf8_stdio()
    args = build_parser().parse_args(argv)
    root = Path(args.root).resolve()
    if args.evidence:
        evidence = Path(args.evidence)
        if not evidence.is_absolute():
            evidence = root / evidence
        evidence = evidence.resolve()
    else:
        evidence = (root / "evidence" / args.round).resolve()
    try:
        evidence.relative_to(root)
    except ValueError:
        print(f"✘ --evidence 必须位于 --root 内（manifest 以相对 root 的 posix 路径记录证据）："
              f"evidence={evidence} root={root}")
        return 2

    manifest = evaluate(root, evidence, round_name=args.round, commit=args.commit,
                        slice_name=args.slice, require_device=args.device,
                        strict_time=args.strict_time)
    out = Path(args.out) if args.out else default_out_path(evidence, manifest)
    if not out.is_absolute():
        out = root / out
    out = out.resolve()

    if args.check or args.dry_run:
        _print_report(manifest, root, out, written=False, label="校验" if args.check else "dry-run")
    else:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        _print_report(manifest, root, out, written=True, label="")
    return 0 if manifest_ok(manifest) else 1


if __name__ == "__main__":
    raise SystemExit(main())
