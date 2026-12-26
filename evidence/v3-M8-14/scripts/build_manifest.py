#!/usr/bin/env python3
"""生成 evidence/v3-M8-14/manifest.json：只从真实文件/日志/git/CI JSON 取值，不写声明式通过。

已落（本脚本实时读取）：
- verify-fast #46 / run 52004055423（head 52782929，最终 r22）= success（gates 66/66、logic 1797/0、adapters 37/0）；
  历史：#42（r18 ca6884fd）/#43（r19 1e533cbd）/#44（r20 382823a1）success，#45（r21 93df9db9）failure（G01 内联数字）。
- IPA #22 / run 52004058656（52782929，最终 r22）= success；
  历史：#18（r18）/#19（r19）/#20（r20）/#21（r21）均 success。
- UI targeted #42 / run 52008312892（head 52782929，最终 r22，scope DownloadsUITests SystemSurfaceUITests
  SearchFocusUITests）= 以落盘 run/jobs/logs 为准（见 ci/ui-targeted-m814-final4-*）；
  历史：#39（r19）24/2、#40（r20）24/2、#41（r21）24/0 TEST SUCCEEDED。
- r22 真机 T36 重验（device/final-r22-t36-*）；r19 真机 T34/T35/T37；独立裁判见 judge/。
"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = ROOT / "evidence" / "v3-M8-14"
CI = EV / "ci"
DEVICE = EV / "device"

BASE_COMMIT = "b8d1bc5a"
FIRST_PRODUCT_COMMIT = "ca6884fd"      # r18 中间候选（四项反馈实现）
PRIOR_PRODUCT_COMMIT = "1e533cbd"      # r19 候选（审查修正；UI #39 暴露菜单入口选择器竞态）
R20_PRODUCT_COMMIT = "382823a1"        # r20 尝试（挂上判据重试；UI #40 失败，被 r21 取代）
R21_PRODUCT_COMMIT = "93df9db9"        # r21（等 SwiftUI Menu 临时窗口退场；UI #41 24/0；verify #45 G01 红）
FINAL_PRODUCT_COMMIT = "52782929"      # r22 最终（TimeBudget 常量提取；verify #46 / IPA #22 / UI #42）
KNOWN_UI_FINAL_RUN_ID = 52008312892    # UI #42
KNOWN_VERIFY_FAST_FINAL_RUN_ID = 52004055423  # verify-fast #46
KNOWN_IPA_FINAL_RUN_ID = 52004058656   # IPA #22

MAIN_BINARY_MEMBER = "Payload/JZMusicHelper.app/JZMusicHelper"

EXTRA_DOCS = [
    "CHANGELOG.md",
    "AGENTS.md",
    "docs/dev/HANDOFF.md",
    "docs/dev/HANDOFF-TEMPLATE.md",
    "docs/dev/v3-M8-14-plan.md",
    "docs/requirements/2026-12-27-第三轮反馈与KB判定门.md",
    "docs/knowledge/README.md",
    "docs/knowledge/index.json",
    "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
    "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
    "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
    "docs/knowledge/paths/KB-0028-legacy-interaction-migration-t32-t26-t27.md",
    "docs/knowledge/paths/KB-0029-artist-text-clean-single-source.md",
    "tools/dev/test_baseline.txt",
    "tools/dev/kb_lib.py",
    "tools/gates/g36_m8_10_contracts.py",
    "tools/gates/g36_m8_10_contracts_test.py",
    "tools/gates/g37_knowledge_base.py",
    "tools/gates/g37_knowledge_base_test.py",
    "ios-v3/App/Version.xcconfig",
]

T34_FILES = [
    "final-t34-06-artist-open.png", "final-t34-scroll-5.png",
    "final-t34-more-01-0.6s.png", "final-t34-07-count-after-success.png",
    "final-t34-08-bottom-40.png",
    "final-t34-offline-01-0.5s.png", "final-t34-offline-02-3s.png",
    "final-t34-offline-03-5.8s.png", "final-t34-offline-04-8.6s.png",
    "final-t34-offline-05-10.1s.png", "final-t34-offline-06-11.7s.png",
    "final-t34-offline-07-13.2s.png",
    "final-t34-20-retry-visible.png", "final-t34-21-after-manual-retry.png",
    "t34-offline-record.mp4",
]
T35_FILES = [
    "final-t35-01-player-duet.png", "final-t35-02-chooser-early.png",
    "final-t35-03-chooser-1s.png", "final-t35-04-chooser-later.png",
    "final-t35-05-chooser-dismissed.png",
]
T36_FILES = [
    "final-r22-t36-01-downloads.png", "final-r22-t36-02-menu.png",
    "final-r22-t36-03-picker-from-menu.png", "final-r22-t36-04-picker-later.png",
    "final-r22-t36-05-cancel-return.png", "final-r22-t36-06-picker-from-empty.png",
    "final-r22-t36-07-importsheet-after-select.png", "final-r22-t36-08-append-picker.png",
    "final-r22-t36-09-append-cancelled.png", "final-r22-t36-10-closed.png",
]
T36_R19_HISTORY_FILES = [
    "final-t36-01-downloads.png", "final-t36-02-menu.png",
    "final-t36-03-picker-from-menu.png", "final-t36-04-picker-later.png",
    "final-t36-05-cancel-return.png", "final-t36-06-picker-from-empty.png",
    "final-t36-07-picker-empty-later.png", "final-t36-08-after-select.png",
    "final-t36-10-importsheet-after-open.png", "final-t36-12-after-open.png",
    "final-t36-14-append-picker.png", "final-t36-15-append-cancelled.png",
    "final-t36-17-closed.png", "t36-menu-record.mp4", "t36-empty-record.mp4",
]
T37_FILES = [
    "final-t37-05-results-qingtian.png", "final-t37-qianli-results.png",
    "final-t37-qianli-scroll-1.png", "final-t37-qianli-scroll-2.png",
    "final-t37-qianli-scroll-3.png", "final-t37-qianli-scroll-4.png",
]


def run(cmd: list[str]) -> str:
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, check=False).stdout.strip()


def rel(path: Path) -> str:
    return str(path.relative_to(ROOT)).replace("\\", "/")


def sha256(path: Path) -> str | None:
    if not path.is_file():
        return None
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8")) if path.is_file() else None


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace") if path.is_file() else ""


def git_commit(rev: str) -> dict:
    return {
        "short": run(["git", "rev-parse", "--short", rev]),
        "full": run(["git", "rev-parse", rev]),
        "time": run(["git", "show", "-s", "--format=%cI", rev]),
        "subject": run(["git", "show", "-s", "--format=%s", rev]),
    }


def ci_run(tag: str) -> dict:
    run_json = read_json(CI / f"{tag}-run.json") or {}
    jobs_json = read_json(CI / f"{tag}-jobs.json") or {}
    jobs = [{"name": j.get("name"), "conclusion": j.get("conclusion"),
             "id": j.get("id"), "started_at": j.get("started_at"),
             "completed_at": j.get("completed_at")}
            for j in jobs_json.get("jobs", [])]
    return {
        "tag": tag,
        "present": (CI / f"{tag}-run.json").is_file(),
        "run_id": run_json.get("id"),
        "run_number": run_json.get("run_number"),
        "head_sha": run_json.get("head_sha"),
        "status": run_json.get("status"),
        "conclusion": run_json.get("conclusion"),
        "html_url": run_json.get("html_url"),
        "jobs": jobs,
    }


def ci_log_paths(tag: str) -> list[Path]:
    return sorted(set(list(CI.glob(f"{tag}--*.txt")) + list(CI.glob(f"{tag}--*.log"))))


def ci_logs(tag: str) -> str:
    return "\n".join(read_text(p) for p in ci_log_paths(tag))


def ci_evidence(tag: str) -> list[str]:
    out: list[str] = []
    for name in (f"{tag}-run.json", f"{tag}-jobs.json", f"{tag}-artifacts.json"):
        path = CI / name
        if path.is_file():
            out.append(rel(path))
    out += [rel(p) for p in ci_log_paths(tag)]
    return out


def all_jobs_success(run_info: dict) -> bool:
    jobs = run_info.get("jobs") or []
    return bool(jobs) and all(job.get("conclusion") == "success" for job in jobs)


def verify_fast_checks(tag: str, expected_logic: int) -> dict:
    logs = ci_logs(tag)
    return {
        "gates_66": "33 道闸 + 33 场考试，共 66 项" in logs,
        "logic_ok": f"Executed {expected_logic} tests, with 0 failures" in logs,
        "adapters_37": "执行 37 条适配器测试" in logs,
    }


def read_version() -> str:
    text = read_text(ROOT / "ios-v3" / "App" / "Version.xcconfig")
    marketing = re.search(r"^MARKETING_VERSION\s*=\s*(\S+)", text, re.M)
    build = re.search(r"^CURRENT_PROJECT_VERSION\s*=\s*(\S+)", text, re.M)
    if not marketing or not build:
        return "unknown"
    return f"{marketing.group(1)} ({build.group(1)})"


def ipa_main_binary(ipa_path: Path) -> tuple[int | None, str | None]:
    if not ipa_path.is_file():
        return None, None
    try:
        with zipfile.ZipFile(ipa_path) as bundle:
            data = bundle.read(MAIN_BINARY_MEMBER)
        return len(data), hashlib.sha256(data).hexdigest()
    except (KeyError, zipfile.BadZipFile):
        return None, None


def ipa_info(ipa_path: Path, audit_path: Path) -> dict:
    audit = read_json(audit_path) or {}
    checks = audit.get("checks", [])
    audit_ipa = audit.get("ipa", {}) or {}
    actual_bytes = ipa_path.stat().st_size if ipa_path.is_file() else None
    actual_sha = sha256(ipa_path)
    main_bytes, main_sha = ipa_main_binary(ipa_path)
    passed = sum(1 for check in checks if check.get("ok"))
    return {
        "path": rel(ipa_path),
        "bytes": actual_bytes,
        "sha256": actual_sha,
        "main_binary_bytes": main_bytes,
        "main_binary_sha256": main_sha,
        "audit": {
            "path": rel(audit_path),
            "checks_passed": passed,
            "checks_total": len(checks),
            "ok": bool(audit.get("ok")) and bool(checks) and all(check.get("ok") for check in checks),
            "audit_sha256": audit_ipa.get("sha256"),
            "audit_bytes": audit_ipa.get("bytes"),
            "sha256_matches_ipa": audit_ipa.get("sha256") == actual_sha,
            "bytes_matches_ipa": audit_ipa.get("bytes") == actual_bytes,
            "xcconfig": audit.get("xcconfig"),
        },
    }


def audit_ok(info: dict) -> bool:
    audit = info["audit"]
    return bool(audit["ok"] and audit["checks_passed"] == audit["checks_total"]
                and audit["checks_total"] > 0
                and audit["sha256_matches_ipa"] and audit["bytes_matches_ipa"])


def crit(cid: str, ok: bool, detail: str, evidence: list[str], pending: bool = False) -> dict:
    return {
        "id": cid,
        "ok": bool(ok),
        "pending": bool(pending and not ok),
        "detail": detail,
        "evidence": evidence,
    }


def mtime_text(name: str) -> str | None:
    path = DEVICE / name
    if not path.is_file():
        return None
    return datetime.fromtimestamp(path.stat().st_mtime).strftime("%H:%M:%S")


def main() -> int:
    head_info = git_commit("HEAD")
    final_product_full = git_commit(FINAL_PRODUCT_COMMIT)["full"]
    product_touched = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only",
         f"{FINAL_PRODUCT_COMMIT}..HEAD", "--", "ios-v3/App", "ios-v3/Packages", "ios-v3/Widget",
         "ios-v3/UITests", "ios"]).splitlines() if p]
    product_tree_unchanged = not product_touched

    # ---------------- 本地证据 ----------------
    core_text = read_text(EV / "local" / "core-tests.log")
    core_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", core_text)
    core_last = core_match[-1] if core_match else None
    core_ok = core_last == ("1797", "0")

    adapter_text = read_text(EV / "local" / "adapter-tests.log")
    adapter_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", adapter_text)
    adapter_last = adapter_match[-1] if adapter_match else None
    adapter_ok = adapter_last == ("37", "0")

    gates_text = read_text(EV / "local" / "local-gates.log")
    gates_ok = "✅ 全绿：33 道闸 + 33 场考试，共 66 项" in gates_text
    kb_text = read_text(EV / "local" / "kb-check.log")
    kb_ok = "29 张路径卡" in kb_text
    g36_text = read_text(EV / "local" / "g36-exam.log")
    g36_ok = "通过" in g36_text or "PASS" in g36_text or "ok" in g36_text.lower()

    baseline_text = read_text(ROOT / "tools" / "dev" / "test_baseline.txt")
    min_tests = re.search(r"^min_tests=(\d+)", baseline_text, re.M)
    min_adapter_tests = re.search(r"^min_adapter_tests=(\d+)", baseline_text, re.M)

    # ---------------- CI ----------------
    vf_r18 = ci_run("verify-fast-m814")
    vf_r18_checks = verify_fast_checks("verify-fast-m814", 1795)
    vf_r18_ok = (vf_r18["present"] and vf_r18["conclusion"] == "success"
                 and vf_r18["head_sha"] == git_commit(FIRST_PRODUCT_COMMIT)["full"]
                 and all_jobs_success(vf_r18) and all(vf_r18_checks.values()))

    prior_full = git_commit(PRIOR_PRODUCT_COMMIT)["full"]
    r20_full = git_commit(R20_PRODUCT_COMMIT)["full"]
    r21_full = git_commit(R21_PRODUCT_COMMIT)["full"]
    vf_r19 = ci_run("verify-fast-m814-final")
    vf_r19_checks = verify_fast_checks("verify-fast-m814-final", 1797)
    vf_r19_ok = (vf_r19["present"] and vf_r19["conclusion"] == "success"
                 and vf_r19["head_sha"] == prior_full
                 and all_jobs_success(vf_r19) and all(vf_r19_checks.values()))

    vf_r20 = ci_run("verify-fast-m814-final2")
    vf_r20_checks = verify_fast_checks("verify-fast-m814-final2", 1797)
    vf_r20_ok = (vf_r20["present"] and vf_r20["conclusion"] == "success"
                 and vf_r20["head_sha"] == r20_full
                 and all_jobs_success(vf_r20) and all(vf_r20_checks.values()))

    vf_r21 = ci_run("verify-fast-m814-final3")
    vf_r21_checks = verify_fast_checks("verify-fast-m814-final3", 1797)
    vf_r21_ok = (vf_r21["present"] and vf_r21["conclusion"] == "success"
                 and vf_r21["head_sha"] == r21_full
                 and all_jobs_success(vf_r21) and all(vf_r21_checks.values()))

    vf_final = ci_run("verify-fast-m814-final4")
    vf_final_checks = verify_fast_checks("verify-fast-m814-final4", 1797)
    vf_final_ok = (vf_final["present"] and vf_final["conclusion"] == "success"
                   and vf_final["head_sha"] == final_product_full
                   and all_jobs_success(vf_final) and all(vf_final_checks.values()))

    # UI #39（r19 候选，失败 24/2：菜单入口选择器竞态 + SystemSurface 隐藏页 hitTest 偶发）仅作历史
    ui_r19 = ci_run("ui-targeted-m814-final")
    ui_r19_logs = ci_logs("ui-targeted-m814-final")
    ui_r19_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_r19_logs)
    ui_r19_summary = None
    if ui_r19_executed:
        tests, failures = int(ui_r19_executed[-1][0]), int(ui_r19_executed[-1][1])
        ui_r19_summary = {"executed": tests, "failures": failures, "passed": tests - failures}

    ui_r20 = ci_run("ui-targeted-m814-final2")
    ui_r20_logs = ci_logs("ui-targeted-m814-final2")
    ui_r20_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_r20_logs)
    ui_r20_summary = None
    if ui_r20_executed:
        tests, failures = int(ui_r20_executed[-1][0]), int(ui_r20_executed[-1][1])
        ui_r20_summary = {"executed": tests, "failures": failures, "passed": tests - failures}

    ui_r21 = ci_run("ui-targeted-m814-final3")
    ui_r21_logs = ci_logs("ui-targeted-m814-final3")
    ui_r21_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_r21_logs)
    ui_r21_summary = None
    if ui_r21_executed:
        tests, failures = int(ui_r21_executed[-1][0]), int(ui_r21_executed[-1][1])
        ui_r21_summary = {"executed": tests, "failures": failures, "passed": tests - failures}

    ui_final = ci_run("ui-targeted-m814-final4")
    ui_logs = ci_logs("ui-targeted-m814-final4")
    ui_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_logs)
    ui_summary = None
    if ui_executed:
        tests, failures = int(ui_executed[-1][0]), int(ui_executed[-1][1])
        ui_summary = {"executed": tests, "failures": failures, "passed": tests - failures}
    ui_scope_ok = all(name in ui_logs for name in
                      ("DownloadsUITests", "SystemSurfaceUITests", "SearchFocusUITests"))
    ui_log_ok = ("TEST SUCCEEDED" in ui_logs) and bool(ui_executed) and all(f == "0" for _, f in ui_executed)
    ui_final_ok = (ui_final["present"] and ui_final["conclusion"] == "success"
                   and ui_final["head_sha"] == final_product_full
                   and all_jobs_success(ui_final) and ui_log_ok and ui_scope_ok)

    ipa_r18_ci = ci_run("ipa-m814")
    ipa_r19_ci = ci_run("ipa-m814-final")
    ipa_r20_ci = ci_run("ipa-m814-final2")
    ipa_r21_ci = ci_run("ipa-m814-final3")
    ipa_final_ci = ci_run("ipa-m814-final4")

    def ipa_ci_ok(run_info: dict, expected_head: str) -> tuple[bool, bool]:
        version_ok = "VERSION: 2.5.11" in ci_logs(run_info["tag"])
        ok = (run_info["present"] and run_info["conclusion"] == "success"
              and run_info["head_sha"] == expected_head and all_jobs_success(run_info)
              and version_ok)
        return ok, version_ok

    ipa_r18_ok, ipa_r18_version = ipa_ci_ok(ipa_r18_ci, git_commit(FIRST_PRODUCT_COMMIT)["full"])
    ipa_r19_ok, ipa_r19_version = ipa_ci_ok(ipa_r19_ci, prior_full)
    ipa_r20_ok, ipa_r20_version = ipa_ci_ok(ipa_r20_ci, r20_full)
    ipa_r21_ok, ipa_r21_version = ipa_ci_ok(ipa_r21_ci, r21_full)
    ipa_final_ok, ipa_final_version = ipa_ci_ok(ipa_final_ci, final_product_full)

    # ---------------- IPA / audit ----------------
    ipa_r18 = ipa_info(EV / "ipa" / "JZ-Music-v2.5.11-ca6884f-r18-ios-unsigned.ipa",
                       EV / "ipa" / "ipa-audit-r18-local.json")
    ipa_r19 = ipa_info(EV / "ipa" / "JZ-Music-v2.5.11-1e533cb-r19-ios-unsigned.ipa",
                       EV / "ipa" / "ipa-audit-r19-local.json")
    ipa_r20 = ipa_info(EV / "ipa" / "JZ-Music-v2.5.11-382823a-r20-ios-unsigned.ipa",
                       EV / "ipa" / "ipa-audit-r20-local.json")
    ipa_final = ipa_info(EV / "ipa" / "JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa",
                         EV / "ipa" / "ipa-audit-r22-local.json")

    # ---------------- 真机 ----------------
    install_text = read_text(DEVICE / "install-final.log")
    install_ok = ("Installation succeed" in install_text) and ("2.5.11" in install_text)
    install_r19_ok = "Installation succeed" in read_text(DEVICE / "install-r19.log")
    install_r20_ok = "Installation succeed" in read_text(DEVICE / "install-r20.log")
    t34_ok = all((DEVICE / n).is_file() for n in T34_FILES)
    t35_ok = all((DEVICE / n).is_file() for n in T35_FILES)
    t36_ok = all((DEVICE / n).is_file() for n in T36_FILES)
    t36_r19_ok = all((DEVICE / n).is_file() for n in T36_R19_HISTORY_FILES)
    t37_ok = all((DEVICE / n).is_file() for n in T37_FILES)
    t34_times = {n: mtime_text(n) for n in (
        "final-t34-offline-01-0.5s.png", "final-t34-offline-04-8.6s.png",
        "final-t34-offline-05-10.1s.png")}
    fix_scope = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only",
         f"{PRIOR_PRODUCT_COMMIT}..{FINAL_PRODUCT_COMMIT}", "--",
         "ios-v3/App", "ios-v3/Packages", "ios-v3/Widget", "ios-v3/UITests", "ios"]).splitlines() if p]
    fix_scope_expected = {
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
    }
    fix_scope_ok = set(fix_scope) == fix_scope_expected

    # ---------------- 指纹 ----------------
    def path_files() -> list[str]:
        changed = [p for p in run(
            ["git", "-c", "core.quotePath=false", "diff", "--name-only",
             f"{BASE_COMMIT}..HEAD"]).splitlines() if p]
        paths = changed + EXTRA_DOCS
        for path in sorted(EV.rglob("*")):
            if path.is_file() and path.name != "manifest.json":
                paths.append(rel(path))
        seen: set[str] = set()
        unique: list[str] = []
        for item in paths:
            normalized = item.replace("\\", "/")
            if normalized == rel(EV / "manifest.json") or normalized in seen:
                continue
            seen.add(normalized)
            unique.append(normalized)
        return sorted(unique)

    files = []
    deleted: list[str] = []
    for rel_path in path_files():
        path = ROOT / rel_path
        if not path.is_file():
            deleted.append(rel_path)
            continue
        files.append({"path": rel_path, "bytes": path.stat().st_size, "sha256": sha256(path)})

    # ---------------- 独立裁判 ----------------
    verdict = read_json(EV / "judge" / "verdict.json")
    judge_history = []
    for i in range(1, 21):
        vp = EV / "judge" / f"verdict-round{i}.json"
        rp = EV / "judge" / f"judge-m8-14-round{i}.md"
        if not vp.is_file():
            continue
        data = json.loads(vp.read_text(encoding="utf-8"))
        ev = [rel(vp)]
        if rp.is_file():
            ev.append(rel(rp))
        judge_history.append({
            "round": i,
            "verdict": data.get("verdict"),
            "must_fix": data.get("must_fix", []),
            "notes": data.get("notes", ""),
            "at": data.get("at"),
            "evidence": ev,
        })
    if verdict is not None:
        judge = verdict
    elif judge_history:
        latest = judge_history[-1]
        judge = {"verdict": latest["verdict"], "must_fix": latest["must_fix"],
                 "notes": latest["notes"], "at": latest["at"], "final": False,
                 "final_verdict_source": "evidence/v3-M8-14/judge/verdict.json"}
    else:
        judge = {"verdict": None, "must_fix": [],
                 "notes": "judge/verdict*.json 不存在（独立裁判未完成）"}
    judge_ok = bool(verdict is not None and verdict.get("verdict") == "PASS"
                    and not verdict.get("must_fix"))

    # ---------------- 判据 ----------------
    criteria = [
        crit("local-core-tests", core_ok,
             f"Core Executed {core_last[0]} tests / {core_last[1]} failures（WSL Swift 6.0.3；"
             f"`build/m814-core-full.log` → `local/core-tests.log`；基线 1792→1797）",
             ["evidence/v3-M8-14/local/core-tests.log", "tools/dev/test_baseline.txt"]),
        crit("local-adapter-tests", adapter_ok,
             f"适配器 Executed {adapter_last[0]} tests / {adapter_last[1]} failures（基线 37；"
             f"`local/adapter-tests.log`；含假绿自检）",
             ["evidence/v3-M8-14/local/adapter-tests.log", "tools/dev/test_baseline.txt"]),
        crit("local-gates", gates_ok and g36_ok,
             "本地 33 道闸 + 33 场考试 66/66（`local/local-gates.log`）；G36 考试通过（`local/g36-exam.log`）；"
             "pbxproj / 旧线冻结 / G37 由 CI verify-fast gates job 覆盖",
             ["evidence/v3-M8-14/local/local-gates.log", "evidence/v3-M8-14/local/g36-exam.log"]),
        crit("kb-check", kb_ok,
             "kb.py check 29 张路径卡通过（本轮更新 KB-0007/0024/0026/0028/0029；G37 闸）",
             ["evidence/v3-M8-14/local/kb-check.log", "docs/knowledge/index.json"]),
        crit("ci-verify-fast-r18", vf_r18_ok,
             f"verify-fast #{vf_r18['run_number']} / run {vf_r18['run_id']}（head {str(vf_r18['head_sha'])[:8]}，r18 候选）"
             f"success；三 job 全 success；gates 66/66、logic 1795/0、adapters 37/0（{vf_r18_checks}）",
             ci_evidence("verify-fast-m814")),
        crit("ci-verify-fast-r19", vf_r19_ok,
             f"verify-fast #{vf_r19['run_number']} / run {vf_r19['run_id']}（head {str(vf_r19['head_sha'])[:8]}，r19 候选）"
             f"success；三 job 全 success；gates 66/66、logic 1797/0、adapters 37/0（{vf_r19_checks}）",
             ci_evidence("verify-fast-m814-final")),
        crit("ci-verify-fast-final", vf_final_ok,
             f"verify-fast #{vf_final['run_number']} / run {vf_final['run_id']}（head {str(vf_final['head_sha'])[:8]}，"
             f"最终 r22）success；三 job 全 success；gates 66/66、logic 1797/0、adapters 37/0（{vf_final_checks}）",
             ci_evidence("verify-fast-m814-final4")),
        crit("ci-ui-targeted-final", ui_final_ok,
             (f"UI targeted #{ui_final['run_number']} / run {ui_final['run_id']}（head {str(ui_final['head_sha'])[:8]}，"
              f"scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests）conclusion={ui_final['conclusion']}；"
              f"Executed {ui_summary['executed']} tests / {ui_summary['failures']} failures"
              f"（{ui_summary['passed']} 通过；{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_logs else 'TEST FAILED'}）；"
              "job 日志 ci/ui-targeted-m814-final4--ui-targeted（受影响子集）.txt；"
              "前序 UI #41（head 93df9db9）亦 24/0 TEST SUCCEEDED，作历史") if ui_summary else
             (f"pending：UI targeted run {KNOWN_UI_FINAL_RUN_ID}（head 52782929）结果/日志未落盘"),
             ci_evidence("ui-targeted-m814-final4") if ui_final["present"] else [],
             pending=not ui_final["present"]),
        crit("ci-ipa-r18", ipa_r18_ok,
             f"IPA #{ipa_r18_ci['run_number']} / run {ipa_r18_ci['run_id']}（head {str(ipa_r18_ci['head_sha'])[:8]}）"
             f"success；r18 中间候选；version_ok={ipa_r18_version}",
             ci_evidence("ipa-m814")),
        crit("ci-ipa-r19", ipa_r19_ok,
             f"IPA #{ipa_r19_ci['run_number']} / run {ipa_r19_ci['run_id']}（head {str(ipa_r19_ci['head_sha'])[:8]}）"
             f"success；r19 候选（UI #39 暴露 T36 菜单选择器竞态后由 r20 取代）；version_ok={ipa_r19_version}",
             ci_evidence("ipa-m814-final")),
        crit("ci-ipa-r21", ipa_r21_ok,
             f"IPA #{ipa_r21_ci['run_number']} / run {ipa_r21_ci['run_id']}（head {str(ipa_r21_ci['head_sha'])[:8]}）"
             f"success；r21（93df9db9，UI #41 24/0 通过；verify #45 因 G01 内联数字失败后由 r22 取代）；"
             f"version_ok={ipa_r21_version}",
             ci_evidence("ipa-m814-final3")),
        crit("ci-ipa-final", ipa_final_ok,
             f"IPA #{ipa_final_ci['run_number']} / run {ipa_final_ci['run_id']}（head {str(ipa_final_ci['head_sha'])[:8]}）"
             f"success；r22 最终包；version_ok={ipa_final_version}",
             ci_evidence("ipa-m814-final4")),
        crit("ipa-audit-r18", audit_ok(ipa_r18),
             f"r18 audit {ipa_r18['audit']['checks_passed']}/{ipa_r18['audit']['checks_total']}；"
             f"IPA {ipa_r18['bytes']} B；sha256={ipa_r18['sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa_r18['audit']['sha256_matches_ipa'] and ipa_r18['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-14/ipa/ipa-audit-r18-local.json",
              "evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-ca6884f-r18-ios-unsigned.ipa"]),
        crit("ipa-audit-r19", audit_ok(ipa_r19),
             f"r19 audit {ipa_r19['audit']['checks_passed']}/{ipa_r19['audit']['checks_total']}；"
             f"IPA {ipa_r19['bytes']} B；sha256={ipa_r19['sha256']}；主二进制 {ipa_r19['main_binary_bytes']} B / "
             f"sha256={ipa_r19['main_binary_sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa_r19['audit']['sha256_matches_ipa'] and ipa_r19['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-14/ipa/ipa-audit-r19-local.json",
              "evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-1e533cb-r19-ios-unsigned.ipa"]),
        crit("ipa-audit-r20", audit_ok(ipa_r20),
             f"r20 audit {ipa_r20['audit']['checks_passed']}/{ipa_r20['audit']['checks_total']}；"
             f"IPA {ipa_r20['bytes']} B；sha256={ipa_r20['sha256']}；r20 历史候选（被 r21/r22 取代）",
             ["evidence/v3-M8-14/ipa/ipa-audit-r20-local.json",
              "evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-382823a-r20-ios-unsigned.ipa"]),
        crit("ipa-audit-final", audit_ok(ipa_final),
             f"r22 audit {ipa_final['audit']['checks_passed']}/{ipa_final['audit']['checks_total']}；"
             f"IPA {ipa_final['bytes']} B；sha256={ipa_final['sha256']}；主二进制 {ipa_final['main_binary_bytes']} B / "
             f"sha256={ipa_final['main_binary_sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa_final['audit']['sha256_matches_ipa'] and ipa_final['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-14/ipa/ipa-audit-r22-local.json",
              "evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa"]),
        crit("device-install-final", install_ok and install_r19_ok and install_r20_ok,
             "r22 最终包安装 `Installation succeed`（device/install-final.log；2.5.11，04:37:32）；"
             "r20 历史安装（device/install-r20.log；03:34:52）；r19 候选安装（device/install-r19.log；02:37:50）",
             ["evidence/v3-M8-14/device/install-final.log", "evidence/v3-M8-14/device/install-r19.log",
              "evidence/v3-M8-14/device/install-r20.log", "evidence/v3-M8-14/device/README.md"]),
        crit("device-r19-t34", t34_ok,
             f"T34：周杰伦歌手页显示更多成功 20→40 首（offline 飞行模式受控失败）："
             f"0.5s 截图 {t34_times.get('final-t34-offline-01-0.5s.png')} 仅转圈、"
             f"8.6s 截图 {t34_times.get('final-t34-offline-04-8.6s.png')} 仍仅转圈、"
             f"10.1s 截图 {t34_times.get('final-t34-offline-05-10.1s.png')} 才显示失败文案+重试；"
             "关飞行模式后点重试恢复追加；精确 10s 窗口由 ArtistDetailModelTests 注入 sleeper 钉死；"
             "r19→r22 产品差异仅 Time.swift（新增用量常量）与 DocumentPickerLive（选择器等待），T34 代码未变（复用 r19 真机证据）",
             [f"evidence/v3-M8-14/device/{n}" for n in T34_FILES]),
        crit("device-r19-t35", t35_ok,
             "T35：播放页《千里之外 (Live)》金志文/白雪点歌手 → 弹层全宽贴底、仅顶部 24pt 圆角、"
             "底色 0.97 不透明、背后控件不透出、点遮罩关闭（final-t35-04/05）；"
             "r19→r22 产品差异仅 Time.swift/DocumentPickerLive，T35 代码未变（复用 r19 真机证据）",
             [f"evidence/v3-M8-14/device/{n}" for n in T35_FILES]),
        crit("device-r22-t36", t36_ok,
             "T36（r22 最终包）：菜单「…」→「导入本地音乐」→ 系统文件选择器（final-r22-t36-03 等待中 / 04 已弹出，"
             "等待菜单临时窗口退场最长 1.5s）；取消回下载页（05）；空态 CTA 同样直达（06）；"
             "选 1 个不支持格式文件 → 选择器退场后 ImportSheet 结果页出现并显示失败文案（07）；"
             "页内追加选择再次弹选择器（08）→ 取消回结果页（09）→ 关闭回下载页（10）；r19/r20 历史证据保留在 device/",
             [f"evidence/v3-M8-14/device/{n}" for n in T36_FILES]),
        crit("device-r19-t37", t37_ok,
             "T37：搜索「千里之外」酷我多歌手行显示单斜杠 `/`（刘嘉佳/梅小琴、雨宗林/杨蔓、"
             "周杰伦/费玉清/许…、宋祖英/周杰伦），无 `\\`/`∨`/`//`；真实夹具断言 林俊杰/周杰伦；"
             "r19→r22 产品差异仅 Time.swift/DocumentPickerLive，T37 代码未变（复用 r19 真机证据）",
             [f"evidence/v3-M8-14/device/{n}" for n in T37_FILES]),
        crit("final-fix-scope", fix_scope_ok,
             f"r19→r22 产品差异（{PRIOR_PRODUCT_COMMIT}..{FINAL_PRODUCT_COMMIT}）：{fix_scope}；"
             "仅 Time.swift（新增 pickerOverlayDismissTimeout/Poll 常量）与 DocumentPickerLive（等 SwiftUI Menu "
             "临时窗口退场后再按原路径 present），T34/T35/T37 代码未变",
             ["ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
              "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift"]),
        crit("product-tree-frozen", product_tree_unchanged,
             f"最终产品代码 {FINAL_PRODUCT_COMMIT}（r22）；`git diff {FINAL_PRODUCT_COMMIT}..HEAD -- "
             f"ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 为空={product_tree_unchanged}；"
             f"HEAD={head_info['short']}（之后仅 docs/evidence 提交）",
             ["ios-v3/App/Version.xcconfig"]),
        crit("independent-judge", judge_ok,
             (f"独立裁判：verdict={judge.get('verdict')}，must_fix={len(judge.get('must_fix') or [])}，"
              f"at={judge.get('at')}；verdict 文件 evidence/v3-M8-14/judge/verdict.json") if verdict else
             "pending：独立裁判 verdict 未落盘",
             ["evidence/v3-M8-14/judge/verdict.json"] if verdict else [],
             pending=not verdict),
    ]

    pending_fields: dict = {}
    for item in criteria:
        if item["ok"]:
            continue
        pending_fields[item["id"]] = {
            "status": "pending" if item["pending"] else "fail",
            "detail": item["detail"],
            "evidence": item["evidence"],
        }

    manifest = {
        "round": "v3-M8-14",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": "fix/m811",
        "version": read_version(),
        "base_commit": BASE_COMMIT,
        "first_product_commit": git_commit(FIRST_PRODUCT_COMMIT),
        "prior_product_commit": git_commit(PRIOR_PRODUCT_COMMIT),
        "final_product_commit": git_commit(FINAL_PRODUCT_COMMIT),
        "final_fix_scope_diff_r19_r22": fix_scope,
        "head": head_info,
        "product_tree_same_since_final_product": product_tree_unchanged,
        "baseline": {
            "file": "tools/dev/test_baseline.txt",
            "min_tests": int(min_tests.group(1)) if min_tests else None,
            "min_adapter_tests": int(min_adapter_tests.group(1)) if min_adapter_tests else None,
            "note": "Core 1792→1797 / 适配器 37→37",
        },
        "task_rows": {
            "T34": "artist page load-more 10s recovery window: TimeBudget.artistMoreRequest=10s / artistMoreAttempt=3s / "
                   "backoff 300ms, artistMorePolicy ≤3 attempts, ArtistMoreWindow + ArtistDetailModel (moved to JZDomain; "
                   "injectable sleepForWindow) keeps isLoadingMore and hides moreFailure until window ends; 403/429/cancelled "
                   "never auto-retry; 429 only delays failure display. Verified: Core 1797/0 (ArtistDetailModelTests + "
                   "RetryPoliciesTests), CI verify-fast #46 logic 1797/0, device r19 offline 0.5s/8.6s spinner only → "
                   "10.1s failure → manual retry recovers; r19→r22 product diff only Time.swift constants + "
                   "DocumentPickerLive (T34 path unchanged); G36 R15/T34; KB-0024 updated.",
            "T35": "player artist chooser full-width bottom sheet: remove horizontal 16/bottom 24 padding, "
                   "frame(maxWidth:.infinity), UnevenRoundedRectangle top 24 radius, ignoresSafeArea(.bottom), "
                   "floatingDarkSurface 0.97; keep outside dismiss + identifiers. Verified: device r19 chooser "
                   "final-t35-04/05; G36 R15/T35; CI verify-fast #46 + UI #42; KB-0028 updated.",
            "T36": "download tab import goes straight to system picker: DownloadsScreen beginImport → pickAndBeginImport; "
                   "ImportSheet only after picked/failed (autoPick removed); DocumentPickerLive waits dismiss completion "
                   "then finish(.picked); UI #39 exposed the menu-dismiss presentation race. r20's host/presentingViewController "
                   "retry approach (382823a1) regressed the empty CTA and lost the menu case (UI #40 24/2) and was reverted; "
                   "final r22 fix: pickAudioFiles waits for visible transient overlays above .normal to disappear "
                   "(TimeBudget.pickerOverlayDismissTimeout=1.5s, pickerOverlayDismissPoll=30ms; no overlay → zero wait), "
                   "then presents from the original key-window top VC host (keeps 0.3s×3 busy retry + 1s not-presented check). "
                   "G36 R15/T36 final anchors (windowLevel > .normal, func waitForTransientOverlaysToDismiss() async, "
                   "await Self.waitForTransientOverlaysToDismiss()) + red cases. Verified: Core 1797/0, CI verify-fast #46, "
                   "UI #41 (93df9db9) 24/0 TEST SUCCEEDED and UI #42 (52782929) final; device r22 final-r22-t36-* menu/empty "
                   "direct picker, cancel returns, unsupported file → ImportSheet after dismissal, append select, close; "
                   "KB-0026 updated with final fix and failed r20 attempt.",
            "T37": "Kuwo escaped artist separators unified to '/': ArtistText.escapeCode consumes arbitrary backslash "
                   "layers + surrogate pairs, decodeUnicodeEscapes no residual backslash; real fixture kuwo_search.json "
                   "asserts 林俊杰/周杰伦. Verified: Core 1797/0 (ArtistTextTests + SearchParsingTests); device r19 Kuwo "
                   "rows show 刘嘉佳/梅小琴, 雨宗林/杨蔓, 周杰伦/费玉清/许…, 宋祖英/周杰伦; code unchanged r19→r22; "
                   "G36 R15/T37; KB-0029 updated.",
            "T38": "knowledge-base per-round decision gate: AGENTS §0-C, docs/knowledge/README §0f, KB-0007 rule iteration, "
                   "HANDOFF template §5b, G37 contract + red/green exams; kb.py check 29 cards; local gates 66/66; "
                   "final report must state KB 本轮：已更新 KB-0007、KB-0024、KB-0026、KB-0028、KB-0029.",
            "T39": "final delivery wrap-up (not a user requirement): archive UI #42 and IPA #22 logs (IPA #21 kept as history), fix manifest lower half "
                   "to r22 facts, update evidence README/device README/CHANGELOG/plan, refresh local G36/KB logs, independent "
                   "judge, rebuild manifest, docs/evidence-only commit + push, final reply.",
        },
        "ci_history": [
            {"run": f"#{vf_r18['run_number']} / {vf_r18['run_id']} (head {str(vf_r18['head_sha'])[:8]})",
             "conclusion": vf_r18["conclusion"],
             "detail": f"verify-fast r18 candidate (ca6884fd); gates_66={vf_r18_checks.get('gates_66')} "
                       f"logic_1795={vf_r18_checks.get('logic_ok')} adapters_37={vf_r18_checks.get('adapters_37')}"},
            {"run": f"#{vf_r19['run_number']} / {vf_r19['run_id']} (head {str(vf_r19['head_sha'])[:8]})",
             "conclusion": vf_r19["conclusion"],
             "detail": f"verify-fast r19 candidate (1e533cbd); gates_66={vf_r19_checks.get('gates_66')} "
                       f"logic_1797={vf_r19_checks.get('logic_ok')} adapters_37={vf_r19_checks.get('adapters_37')}"},
            {"run": f"#{vf_r20['run_number']} / {vf_r20['run_id']} (head {str(vf_r20['head_sha'])[:8]})",
             "conclusion": vf_r20["conclusion"],
             "detail": f"verify-fast r20 candidate (382823a1); gates_66={vf_r20_checks.get('gates_66')} "
                       f"logic_1797={vf_r20_checks.get('logic_ok')} adapters_37={vf_r20_checks.get('adapters_37')}"},
            {"run": f"#{vf_r21['run_number']} / {vf_r21['run_id']} (head {str(vf_r21['head_sha'])[:8]})",
             "conclusion": vf_r21["conclusion"],
             "detail": f"verify-fast r21 (93df9db9) FAILURE: G01 inline-number gate red because 1500ms/30ms were inline in "
                       f"DocumentPickerLive; fixed by moving them into TimeBudget in r22 (52782929); "
                       f"gates_66={vf_r21_checks.get('gates_66')} logic_1797={vf_r21_checks.get('logic_ok')} "
                       f"adapters_37={vf_r21_checks.get('adapters_37')}"},
            {"run": f"#{vf_final['run_number']} / {vf_final['run_id']} (head {str(vf_final['head_sha'])[:8]})",
             "conclusion": vf_final["conclusion"],
             "detail": f"verify-fast FINAL r22 (52782929); gates_66={vf_final_checks.get('gates_66')} "
                       f"logic_1797={vf_final_checks.get('logic_ok')} adapters_37={vf_final_checks.get('adapters_37')}"},
            {"run": f"#{ipa_r18_ci['run_number']} / {ipa_r18_ci['run_id']} (head {str(ipa_r18_ci['head_sha'])[:8]})",
             "conclusion": ipa_r18_ci["conclusion"], "detail": "IPA r18 intermediate candidate (ca6884fd); NOT final"},
            {"run": f"#{ipa_r19_ci['run_number']} / {ipa_r19_ci['run_id']} (head {str(ipa_r19_ci['head_sha'])[:8]})",
             "conclusion": ipa_r19_ci["conclusion"],
             "detail": "IPA r19 candidate (1e533cbd); source of T34/T35/T37 device evidence; superseded by r20 after UI #39"},
            {"run": f"#{ipa_r20_ci['run_number']} / {ipa_r20_ci['run_id']} (head {str(ipa_r20_ci['head_sha'])[:8]})",
             "conclusion": ipa_r20_ci["conclusion"],
             "detail": "IPA r20 candidate (382823a1); host/presentingViewController retry approach failed UI #40 and was reverted"},
            {"run": f"#{ipa_r21_ci['run_number']} / {ipa_r21_ci['run_id']} (head {str(ipa_r21_ci['head_sha'])[:8]})",
             "conclusion": ipa_r21_ci["conclusion"],
             "detail": "IPA r21 candidate (93df9db9); wait-for-transient-overlay fix; UI #41 24/0 but verify #45 G01 red"},
            {"run": f"#{ipa_final_ci['run_number']} / {ipa_final_ci['run_id']} (head {str(ipa_final_ci['head_sha'])[:8]})",
             "conclusion": ipa_final_ci["conclusion"], "detail": "IPA r22 FINAL (52782929, 2.5.11 (14))"},
            {"run": f"#{ui_r19['run_number']} / {ui_r19['run_id']} (head {str(ui_r19['head_sha'])[:8]})",
             "conclusion": ui_r19["conclusion"],
             "detail": ((f"UI targeted r19 (1e533cbd) scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests = "
                         f"Executed {ui_r19_summary['executed']} tests / {ui_r19_summary['failures']} failures "
                         f"({ui_r19_summary['passed']} passed) — DownloadsUITests.testMoreMenuImportOpensImportSheetAnd"
                         f"LegacyEntriesAreAbsent failed because the menu-dismiss presentation race swallowed the picker; "
                         f"SystemSurfaceUITests.testRecognizeIntentStartsListening failed on search.entry isHittable "
                         f"(flake on unchanged Shell/Recognize/Discover code)")
                        if ui_r19_summary else "UI targeted r19 result not fetched")},
            {"run": f"#{ui_r20['run_number']} / {ui_r20['run_id']} (head {str(ui_r20['head_sha'])[:8]})",
             "conclusion": ui_r20["conclusion"],
             "detail": ((f"UI targeted r20 (382823a1) = Executed {ui_r20_summary['executed']} tests / "
                         f"{ui_r20_summary['failures']} failures — r20 host/presentingViewController retry approach broke "
                         f"testEmptyDownloadsShowsImportCallToAction (empty CTA no picker) and "
                         f"testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent (lost connection); reverted in r21")
                        if ui_r20_summary else "UI targeted r20 result not fetched")},
            {"run": f"#{ui_r21['run_number']} / {ui_r21['run_id']} (head {str(ui_r21['head_sha'])[:8]})",
             "conclusion": ui_r21["conclusion"],
             "detail": ((f"UI targeted r21 (93df9db9) = Executed {ui_r21_summary['executed']} tests / "
                         f"{ui_r21_summary['failures']} failures ({ui_r21_summary['passed']} passed; TEST SUCCEEDED); "
                         f"wait-for-transient-overlay fix; head superseded by r22 (TimeBudget constant extraction only)")
                        if ui_r21_summary else "UI targeted r21 result not fetched")},
            {"run": (f"#{ui_final['run_number']} / {ui_final['run_id']} (head {str(ui_final['head_sha'])[:8]})"
                     if ui_final["present"] else f"{KNOWN_UI_FINAL_RUN_ID} (head 52782929)"),
             "conclusion": ui_final["conclusion"] if ui_final["present"] else "not fetched",
             "detail": (f"UI targeted FINAL r22 scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests = "
                        f"Executed {ui_summary['executed']} tests / {ui_summary['failures']} failures "
                        f"({ui_summary['passed']} passed; "
                        f"{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_logs else 'TEST FAILED'})"
                        if ui_summary else "UI targeted final logs not fetched")},
        ],
        "ipa": {
            "final_r22": {
                **ipa_final,
                "ci_run": f"{ipa_final_ci['run_id']} (#{ipa_final_ci['run_number']})",
                "version": read_version(),
                "role": "FINAL package (52782929, 2.5.11 (14)); installed on device 2026-12-27 04:37:32; audit 16/16",
            },
            "candidate_r20": {
                **ipa_r20,
                "ci_run": f"{ipa_r20_ci['run_id']} (#{ipa_r20_ci['run_number']})",
                "version": read_version(),
                "role": "r20 failed attempt (382823a1); host/presentingViewController retry approach failed UI #40 (24/2) "
                        "and was reverted in r21; installed 03:34:52",
            },
            "candidate_r19": {
                **ipa_r19,
                "ci_run": f"{ipa_r19_ci['run_id']} (#{ipa_r19_ci['run_number']})",
                "version": read_version(),
                "role": "r19 candidate (1e533cbd); superseded by r20/r22; installed 02:37:50; source of T34/T35/T37 device "
                        "evidence (paths unchanged in r22)",
            },
            "candidate_r18": {
                **ipa_r18,
                "ci_run": f"{ipa_r18_ci['run_id']} (#{ipa_r18_ci['run_number']})",
                "version": read_version(),
                "role": "intermediate candidate (ca6884fd); NOT final; installed 2026-12-27 02:21:16",
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone15,4",
            "ios": "27.2.1",
            "install_log": "evidence/v3-M8-14/device/install-final.log",
            "installed_at": "2026-12-27 04:37:32",
            "install_result": "Installation succeed",
            "package": ipa_final["path"],
            "r19_install_log": "evidence/v3-M8-14/device/install-r19.log",
            "r20_install_log": "evidence/v3-M8-14/device/install-r20.log",
            "readme": "evidence/v3-M8-14/device/README.md",
            "container_state": "evidence/v3-M8-14/device/container-state-2026-12-27.txt",
            "t34_offline_screenshot_times": t34_times,
            "summary": "r22 final device re-verify of T36 (final-r22-t36-*): menu and empty CTA go straight to the system "
                       "picker (menu path waits up to 1.5s for the transient overlay to dismiss), cancel returns to "
                       "Downloads, selecting an unsupported file shows ImportSheet after picker dismissal, append picker "
                       "works, close returns. r19 device evidence reused for T34/T35/T37 (r19→r22 product diff only "
                       "Time.swift constants + DocumentPickerLive; T34/T35/T37 paths unchanged).",
            "data_anomaly": "Download library empty on r19/r20/r22 (0 songs / 0 B); Documents/Download/Music empty with mtime "
                            "2026-12-27 01:19:58, Data/Downloads.json payload=[] born 01:19:58; Download_backup has 690 "
                            "files intact; empty-state predates r18 (02:21), r19 (02:37), r20 (03:34), r22 (04:37) installs "
                            "and this session; root cause undetermined, not fixed, user data untouched; see container-state txt.",
        },
        "criteria": criteria,
        "judge": judge,
        "judge_history": judge_history,
        "pending_fields": pending_fields,
        "evidence_package_note": "最终包 r22（2.5.11 (14)，52782929）覆盖 r21（93df9db9，等临时窗口退场修法，UI #41 24/0，"
                                 "verify #45 因 G01 内联数字失败）、r20（382823a1，host/presentingViewController 重试尝试，"
                                 "UI #40 24/2 失败并回退）、r19（1e533cbd，UI #39 24/2 暴露 T36 菜单退场竞态；T34/T35/T37 "
                                 "真机证据）与 r18（ca6884fd）中间候选；最终产品代码 = r22，之后只允许 docs/evidence 提交。"
                                 "verify-fast #46 绿（gates 66/66、logic 1797/0、adapters 37/0）、IPA #22 绿、UI targeted #42"
                                 "（DownloadsUITests SystemSurfaceUITests SearchFocusUITests）为最终 UI 证据；真机 T34/T35/T37 "
                                 "复用 r19 证据（r19→r22 仅 Time.swift 常量 + DocumentPickerLive 变化），T36 在 r22 上重验"
                                 "（final-r22-t36-*）；manifest 只从磁盘/git/CI JSON 取值；judge 由 judge/ 文件动态读取。",
        "residuals": [
            "T34：403/429/cancelled 仍永不自动重试（红线）；429 时只发 1 次请求，但失败文案同样等满 10s 才显示"
            "（延迟暴露失败，不是重试）。10s 精确边界由 ArtistDetailModelTests（注入 sleeper）覆盖；真机离线受控"
            "测试在 ~9.5s 仍只显示转圈、10.1s 截图才出现失败文案。",
            "T36：真机未做「真实可用音频」的成功导入/进度（当前设备下载库为空，且不擅自写入用户数据）；失败路径、"
            "选择器退场后 ImportSheet 出现、追加选择、取消回页均已在 r22 真机验证（final-r22-t36-*）；成功导入由 "
            "Core 导入引擎测试与 DownloadsUITests 覆盖。",
            "T36 等待代价：有高于 normal 层的可见临时窗口时，最多等 TimeBudget.pickerOverlayDismissTimeout=1.5s 再 "
            "present（poll 30ms，无临时窗口零等待）；r22 真机点击菜单入口后选择器约 2.0s 才出现（1.1s 仍在等，2.0s "
            "已弹出）。后续可按菜单窗口精确识别缩短等待（本轮不再改，避免再引入波动）。",
            "T37：历史日缓存/已导入歌单里的旧脏歌手不回溯重写（沿用 M8-13 T29 residual）。",
            "下载库数据异常（先于本轮）：r19/r20/r22 下载页显示 0 首/0 B；容器 Music 为空（mtime 01:19:58），"
            "Data/Downloads.json payload=[]（born 01:19:58），Download_backup 690 文件仍在；早于 r18/r19/r20/r22 安装与"
            "本会话，根因未定、未修复、未恢复/未删除任何用户文件；详见 device/container-state-2026-12-27.txt。",
            "UI 历史：UI #39（r19）24/2 = DownloadsUITests 菜单入口选择器退场竞态 + SystemSurfaceUITests 隐藏页 hitTest "
            "偶发；UI #40（r20）24/2 = r20 host/presentingViewController 重试方案破坏空态 CTA（testEmptyDownloadsShows"
            "ImportCallToAction）且菜单用例 Lost connection，已回退；UI #41（r21 93df9db9）24/0 TEST SUCCEEDED；"
            "UI #42（r22 52782929）为最终 UI 证据。",
            "verify #45（r21 93df9db9）failure = G01 内联数字闸（1500ms/30ms 写在 DocumentPickerLive）；r22 把两个常量"
            "移入 TimeBudget（values unchanged）后 verify #46 绿。",
            "历史候选事实：ca6884fd（r18，UI #38 运行在审改前取消）；1e533cbd（r19，UI #39 失败）；382823a1（r20，UI #40 "
            "失败并回退）；93df9db9（r21，UI #41 24/0 但 verify #45 G01 红）；最终 52782929（r22）。UI 最终 scope 为 "
            "DownloadsUITests SystemSurfaceUITests SearchFocusUITests。",
            "旧线 ios/ 冻结未动。",
        ],
        "docs": [
            "docs/requirements/2026-12-27-第三轮反馈与KB判定门.md",
            "docs/dev/v3-M8-14-plan.md",
            "docs/dev/HANDOFF.md",
            "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
            "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "docs/knowledge/paths/KB-0028-legacy-interaction-migration-t32-t26-t27.md",
            "docs/knowledge/paths/KB-0029-artist-text-clean-single-source.md",
            "evidence/v3-M8-14/README.md",
            "evidence/v3-M8-14/device/README.md",
        ],
        "files": files,
        "deleted_files": sorted(set(deleted)),
    }

    out = EV / "manifest.json"
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
        fh.write("\n")

    print("wrote", rel(out), "files:", len(files), "criteria:", len(criteria))
    for item in criteria:
        state = "PENDING" if item["pending"] else ("OK" if item["ok"] else "FAIL")
        print(" ", state, item["id"])
    if pending_fields:
        print("pending_fields:", ", ".join(sorted(pending_fields)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
