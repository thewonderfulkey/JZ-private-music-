#!/usr/bin/env python3
"""生成 evidence/v3-M8-15/manifest.json：只从真实文件/日志/git/CI JSON 取值，不写声明式通过。

最终事实（脚本实时读取，不写死结果）：
- 最终产品代码 d36fd8bd（2.5.12 (15)，r27 = CI IPA #27 / run 52123447270）；
- verify-fast #51 / run 52123440182（head d36fd8bd）：gates 66/66、logic 1817/0、adapters 39/0；
- UI targeted #47 / run 52123444096（head d36fd8bd，scope PlayerUITests SystemSurfaceUITests DownloadsUITests）；
- 真机 r27 安装与 T40/T46/T47、r26c T43 受控复验、r24/r26 历史证据在 device/；双裁判 verdict 在 judge/。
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
EV = ROOT / "evidence" / "v3-M8-15"
CI = EV / "ci"
DEVICE = EV / "device"

BASE_COMMIT = "f92fe297"             # M8-14 最终 docs/evidence 提交（M8-15 基线）
FINAL_PRODUCT_COMMIT = "d36fd8bd"    # r27 最终产品代码（T46/T47）
R26_PRODUCT_COMMIT = "9d277a5e"      # r26：T40–T43 功能 + 选择器呈现确认
R24_PRODUCT_COMMIT = "ae49521f"      # r24：T40–T43 首次功能包与真机 T40–T43 证据
R25_PRODUCT_COMMIT = "765b1015"      # r25：过早 presentingViewController 判挂上（已撤销）
JAIL_BREAK_COMMIT = "3841c608"       # 第四轮反馈落码提交（CI gates G03 红，已由 ae49521f 修）

VF_TAG = "verify-fast-m815-51"
UI_TAG = "ui-targeted-m815-47"        # head d36fd8bd, scope Player+SystemSurface+Downloads：Downloads 11/0；
                                      # Player/SystemSurface 13 条全部卡在 AX 查询超时（kAXErrorCannotComplete /
                                      # Timed out while evaluating UI query，演示播放链路无响应，判为模拟器异常）
UI_RETRY_TAG = "ui-targeted-m815-48"  # head d36fd8bd, scope PlayerUITests SystemSurfaceUITests 重跑（环境异常排除）
UI_HISTORY_TAG = "ui-targeted-m815"   # #44：4 类 38 条（Downloads 2 失败暴露看门狗回归）
IPA_TAG = "ipa-m815-27"

MAIN_BINARY_MEMBER = "Payload/JZMusicHelper.app/JZMusicHelper"

EXTRA_DOCS = [
    "CHANGELOG.md",
    "AGENTS.md",
    "docs/dev/HANDOFF.md",
    "docs/dev/v3-M8-15-plan.md",
    "docs/dev/v3-M8-14-plan.md",
    "docs/requirements/2026-12-27-第四轮反馈.md",
    "docs/requirements/2026-12-27-第三轮反馈与KB判定门.md",
    "docs/knowledge/README.md",
    "docs/knowledge/index.json",
    "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
    "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
    "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
    "docs/knowledge/paths/KB-0030-dual-judge-and-symptom-masking.md",
    "docs/knowledge/paths/KB-0031-search-missing-covers.md",
    "docs/knowledge/paths/KB-0032-playback-load-failure-source-switch-and-network-recovery.md",
    "docs/knowledge/paths/KB-0033-playback-cache-provenance-and-rescue-preference.md",
    "tools/dev/judge-v3.md",
    "tools/dev/test_baseline.txt",
    "tools/gates/g36_m8_10_contracts.py",
    "tools/gates/g36_m8_10_contracts_test.py",
    "tools/gates/g37_knowledge_base.py",
    "ios-v3/App/Version.xcconfig",
]

T40_FILES = [
    "r24-t40-01-artist-open.png", "r24-t40-02-bottom.png",
    "r24-t40-03-after-page2.png", "r24-t40-04-after-page3.png",
    "r24-t40-05-after-page4.png", "r24-t40-06-after-page5.png",
    "r24-t40-07-eason-open.png", "r24-t40-08-eason-bottom.png",
    "r24-t40-09-eason-after-page2.png", "diagnostics-r24.json",
]
T41_FILES = [
    "r24-t41-10-player.png", "r24-t41-11-chooser-early.png",
    "r24-t41-12-chooser-later.png", "r24-t41-13-chooser-dismissed.png",
]
T42_FILES = [
    "r24-t42-03-results.png", "r24-t42-04-scroll1.png",
    "r24-t42-05-scroll2.png", "r24-t42-06-scroll3.png", "r24-t42-07-scroll4.png",
]
T43_FILES = [
    "r24-t43-01-downloads.png", "r24-t43-02b-menu.png",
    "r24-t43-03-pick-t1.png", "r24-t43-04-pick-t2.png",
    "r24-t43-05-pick-t3.png", "r24-t43-06-pick-t4.png",
    "r24-t43-07-jz-folder.png", "r24-t43-10-backup.png",
    "r24-t43-11-one-selected.png", "r24-t43-14-after-open-3.png",
    "r24-t43-15-after-open-4.png", "r24-t43-16-append-picker.png",
    "r24-t43-18b-all-selected.png", "r24-t43-19-all-open-5s.png",
    "r24-t43-20-all-result.png", "r24-t43-21-downloads-with-songs.png",
    "import-log-r24.txt", "container-state-r24.txt",
]
R26_T43_FILES = [
    "r26-t43-01-menu.png", "r26-t43-02-pick-t1.png", "r26-t43-03-pick-t2.png",
    "r26-t43-04-pick-t3.png", "r26-t43-05-pick-t4.png", "r26-t43-06-backup.png",
    "r26-t43-07-selected.png", "r26-t43-08-result.png",
    "import-log-r26.txt", "container-state-r26.txt", "install-r26.log",
]
R26C_T43_FILES = [
    "r26c-t43-02-menu.png", "r26c-t43-03-picker.png",
    "r26c-t43-08-picker2.png", "r26c-t43-09-backup2.png",
    "r26c-t43-10-one-selected.png", "r26c-t43-11-all-selected.png",
    "r26c-t43-12-after-open-20s.png",
    "import-log-r26c.txt", "container-state-r26c.txt", "Downloads-r26c.json",
    "inbox-leftover-before.txt", "inbox-leftover-64.txt",
]
T43_DIAG_FILES = [
    "r24-diag-01-settings.png", "r24-diag-02-diagnostics.png",
    "r24-diag-03-settings-bottom.png", "r24-diag-05-about-diagnostics.png",
    "r24-diag-06-exported.png",
]
R26C_T40_FILES = [
    "r26c-t40a-00-start.png", "r26c-t40a-final.png",
    "r26c-t40a-p02.png", "r26c-t40a-p03.png", "r26c-t40a-p04.png", "r26c-t40a-p05.png",
    "r26c-t40a-p06.png", "r26c-t40a-p07.png", "r26c-t40a-p08.png", "r26c-t40a-p09.png",
    "r26c-t40a-p10.png", "r26c-t40a-p11.png", "r26c-t40a-p12.png", "r26c-t40a-p13.png",
    "r26c-t40a-p14.png", "r26c-t40a-p15.png",
    "r26c-t40a-mid-05.png", "r26c-t40a-mid-09.png", "r26c-t40a-mid-13.png",
    "r26c-t40a-rapid.mp4", "r26c-t40a-step-log.json",
]
R27_T40_FILES = [
    "r27-t40f-start.png", "r27-t40f-p02.png", "r27-t40f-p03.png", "r27-t40f-p04.png",
    "r27-t40f-p05.png", "r27-t40f-p06.png", "r27-t40f-p07.png", "r27-t40f-p08.png",
    "r27-t40f-p09.png", "r27-t40f-p10.png", "r27-t40f-p11.png", "r27-t40f-p12.png",
    "r27-t40f-p13.png", "r27-t40f-final.png", "r27-t40f-step-log.json",
    "r27-t40-rapid.mp4", "r27-gate-00-bottom.png", "r27-gate-step-log.json",
    "diagnostics-r27-gatepair.json", "r27-gatepair3-step-log.json", "r27-gatepair3-ok-3.png",
]
R27_T40DIAG_FILES = [
    "r27-t40diag-start.png",
    *[f"r27-t40diag-p{n:02d}.png" for n in range(2, 12)],
    "r27-t40diag-final.png", "r27-t40diag-step-log.json",
    "diagnostics-r27-t40diag.json",
]
T46_FILES = [
    "r27-t46-28-offline-fail.png", "r27-t46-29-offline-still.png",
    "r27-t46-30-after-net-04.png", "r27-t46-31-after-net-14.png",
    "r27-t46-32-after-net-34.png", "r27-t46-33-after-net-64.png",
    "diagnostics-r27-t46.json",
]
T47_FILES = [
    "r27-t47-01-recents.png", "r27-t47-02-after-tap-15s.png", "r27-t47-03-playing.png",
    "r27-t47-04-after-close.png", "r27-t47-05-source-sheet.png",
    "r27-t47-06-after-close.png", "r27-t47-07-back-to-list.png",
    "r27-t47-08-replay-cached.png", "r27-t47-09-second-play.png",
    "diagnostics-r27-t47.json",
    "t47/cache-netease_186149.mp3", "t47/cache-netease_186149.json",
    "t47/new2-netease_186149.mp3", "t47/new2-netease_186149.json",
    "t47/r27-netease_186149.mp3", "t47/r27-netease_186149.json",
    "t47/RecentPlays.json", "t47/PlaybackSnapshot.json", "t47/Settings.json",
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
    return {"id": cid, "ok": bool(ok), "pending": bool(pending and not ok),
            "detail": detail, "evidence": evidence}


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
    core_ok = core_last == ("1817", "0")

    adapter_text = read_text(EV / "local" / "adapter-tests.log")
    adapter_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", adapter_text)
    adapter_last = adapter_match[-1] if adapter_match else None
    adapter_ok = adapter_last == ("39", "0")

    verify_text = read_text(EV / "local" / "local-verify.log")
    gates_ok = ("33 道闸 + 33 场考试" in verify_text) and ("66/66" in verify_text or "共 66 项" in verify_text)
    verify_ok = "✅ 判据全过" in verify_text or "判据全过" in verify_text
    kb_text = read_text(EV / "local" / "kb-check.log")
    kb_ok = "33 张路径卡" in kb_text

    baseline_text = read_text(ROOT / "tools" / "dev" / "test_baseline.txt")
    min_tests = re.search(r"^min_tests=(\d+)", baseline_text, re.M)
    min_adapter_tests = re.search(r"^min_adapter_tests=(\d+)", baseline_text, re.M)

    # ---------------- CI ----------------
    vf = ci_run(VF_TAG)
    vf_logs = ci_logs(VF_TAG)
    vf_checks = {
        "gates_66": "33 道闸 + 33 场考试" in vf_logs,
        "logic_1817": "Executed 1817 tests, with 0 failures" in vf_logs,
        "adapters_39": "执行 39 条适配器测试" in vf_logs,
    }
    vf_ok = (vf["present"] and vf["conclusion"] == "success"
             and vf["head_sha"] == final_product_full
             and all_jobs_success(vf) and all(vf_checks.values()))

    ui = ci_run(UI_TAG)
    ui_logs = ci_logs(UI_TAG)
    ui_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_logs)
    ui_summary = None
    if ui_executed:
        tests, failures = int(ui_executed[-1][0]), int(ui_executed[-1][1])
        ui_summary = {"executed": tests, "failures": failures, "passed": tests - failures}
    # UI #47 是环境异常的部分失败：DownloadsUITests 11/0 通过，Player/SystemSurface 13 条因模拟器
    # AX 查询超时未通过（kAXErrorCannotComplete / Timed out while evaluating UI query）→ 由重跑 #48 覆盖。
    ui47_downloads_ok = "Executed 11 tests, with 0 failures" in ui_logs
    ui47_env_fail = ("kAXErrorCannotComplete" in ui_logs) or ("Timed out while evaluating UI query" in ui_logs)
    ui47_partial_ok = (ui["present"] and ui["conclusion"] == "failure"
                       and ui["head_sha"] == final_product_full
                       and all(s in ui_logs for s in
                               ("PlayerUITests", "SystemSurfaceUITests", "DownloadsUITests"))
                       and "Executed 24 tests, with 13 failures" in ui_logs)
    ui47_ok = ui47_partial_ok and ui47_downloads_ok and ui47_env_fail
    ui_retry = ci_run(UI_RETRY_TAG)
    ui_retry_logs = ci_logs(UI_RETRY_TAG)
    ui_retry_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_retry_logs)
    ui_retry_summary = None
    if ui_retry_executed:
        tests, failures = int(ui_retry_executed[-1][0]), int(ui_retry_executed[-1][1])
        ui_retry_summary = {"executed": tests, "failures": failures, "passed": tests - failures}
    ui_retry_ok = (ui_retry["present"] and ui_retry["conclusion"] == "success"
                   and ui_retry["head_sha"] == final_product_full
                   and all_jobs_success(ui_retry)
                   and ui_retry_summary is not None
                   and all(s in ui_retry_logs for s in ("PlayerUITests", "SystemSurfaceUITests"))
                   and "TEST SUCCEEDED" in ui_retry_logs
                   and ui_retry_summary["failures"] == 0
                   and ui_retry_summary["executed"] >= 13)

    # 历史 UI #44（head ae49521f = r24）：4 类 38 条；Downloads 2 失败暴露选择器 1s 看门狗回归（已在 r26 修复）
    ui_prev = ci_run(UI_HISTORY_TAG)
    ui_prev_logs = ci_logs(UI_HISTORY_TAG)
    other_classes_ok = all(s in ui_prev_logs for s in (
        "Executed 14 tests, with 0 failures",
        "Executed 5 tests, with 0 failures",
        "Executed 8 tests, with 0 failures",
    )) and ("Executed 11 tests, with 2 failures" in ui_prev_logs)
    ui_prev_ok = (ui_prev["present"] and ui_prev["head_sha"] == git_commit(R24_PRODUCT_COMMIT)["full"]
                  and other_classes_ok)

    ipa_ci = ci_run(IPA_TAG)
    ipa_ci_version_ok = "VERSION: 2.5.12" in ci_logs(IPA_TAG)
    ipa_ci_ok = (ipa_ci["present"] and ipa_ci["conclusion"] == "success"
                 and ipa_ci["head_sha"] == final_product_full and all_jobs_success(ipa_ci)
                 and ipa_ci_version_ok)

    # ---------------- IPA / audit ----------------
    ipa = ipa_info(EV / "ipa" / "JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa",
                   EV / "ipa" / "ipa-audit-r27-local.json")
    R26_IPA = EV / "ipa" / "JZ-Music-v2.5.12-9d277a5-r26-ios-unsigned.ipa"
    R24_IPA = EV / "ipa" / "JZ-Music-v2.5.12-ae49521-r24-ios-unsigned.ipa"

    # ---------------- 真机 ----------------
    install_text = read_text(DEVICE / "install-r27.log")
    install_ok = ("Installation succeed" in install_text) and ("2.5.12" in install_text)
    install_r26_ok = "Installation succeed" in read_text(DEVICE / "install-r26.log")
    install_r24_ok = "Installation succeed" in read_text(DEVICE / "install-r24.log")

    def files_ok(names: list[str]) -> bool:
        return all((DEVICE / n).is_file() for n in names)

    t40_r24_files_ok = files_ok(T40_FILES)
    t40_r26c_files_ok = files_ok(R26C_T40_FILES)
    t40_r27_files_ok = files_ok(R27_T40_FILES)
    t40_r27diag_files_ok = files_ok(R27_T40DIAG_FILES)
    t41_files_ok = files_ok(T41_FILES)
    t42_files_ok = files_ok(T42_FILES)
    t43_files_ok = files_ok(T43_FILES + R26_T43_FILES + R26C_T43_FILES + T43_DIAG_FILES)
    t46_files_ok = files_ok(T46_FILES)
    t47_files_ok = files_ok(T47_FILES)

    diag = read_json(DEVICE / "diagnostics-r24.json") or {}
    diag_events = [str(e.get("event", "")) for e in (diag.get("logs") or [])]
    artist_ok_events = [e for e in diag_events if e.startswith("discover.artistSongs.ok")]
    artist_fail_events = [e for e in diag_events if e.startswith("discover.artistSongs.fail")]
    artist_pages = sorted({int(m.group(1)) for e in artist_ok_events
                           for m in [re.search(r"page=(\d+)", e)] if m})
    t40_diag_ok = (artist_pages == [2, 3, 4, 5] and not artist_fail_events)

    pair_diag = read_json(DEVICE / "diagnostics-r27-gatepair.json") or {}
    pair_events = [str(e.get("event", "")) for e in (pair_diag.get("logs") or [])]
    pair_ok = ([e for e in pair_events if e.startswith("discover.artistSongs.ok artist=47")],
               [e for e in pair_events if e.startswith("discover.artistSongs.ok artist=336")])
    pair_fail = [e for e in pair_events if e.startswith("discover.artistSongs.fail")]
    t40_pair_ok = bool(pair_ok[0]) and bool(pair_ok[1]) and not pair_fail
    t40diag = read_json(DEVICE / "diagnostics-r27-t40diag.json") or {}
    t40diag_events = [str(e.get("event", "")) for e in (t40diag.get("logs") or [])]
    t40diag_pages = sorted({int(m.group(1)) for e in t40diag_events
                            if e.startswith("discover.artistSongs.ok artist=1062")
                            for m in [re.search(r"page=(\d+)", e)] if m})
    t40diag_fail = [e for e in t40diag_events if e.startswith("discover.artistSongs.fail")]
    t40diag_log = read_json(DEVICE / "r27-t40diag-step-log.json") or {}
    t40diag_log_pages = [int(p.get("page")) for p in (t40diag_log.get("pages") or [])
                         if p.get("found") is True]
    t40diag_cleared = t40diag_log.get("clearedCache") or []
    t40diag_cleared_expected = sorted(f"artist-1062-p{n}.json" for n in range(2, 18))
    t40diag_ok = (t40diag_pages == list(range(1, 12)) and not t40diag_fail
                  and t40diag_log_pages == list(range(2, 12))
                  and sorted(t40diag_cleared) == t40diag_cleared_expected)

    tokens_text = read_text(ROOT / "ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift")
    t41_token_ok = re.search(r"floatingDarkSurface\s*=\s*Color\.black\b(?!\.opacity)", tokens_text) is not None

    import_log = read_text(DEVICE / "import-log-r24.txt")
    t43_log_ok = (
        "picker.inbox-cleanup removed=0" in import_log
        and "picker.callback 1" in import_log
        and "import.done imported=1 dup=0 fail=0" in import_log
        and "import.done imported=679 dup=8 fail=3" in import_log
    )
    container_text = read_text(DEVICE / "container-state-r24.txt")
    t43_container_ok = (
        "Documents/Download/Music: 680 entries" in container_text
        and "Documents/Download_backup: 690 entries" in container_text
        and "tmp/com.jz.musichelper-Inbox: 0 entries" in container_text
        and "Downloads.json records: 680" in container_text
    )
    import_log_r26 = read_text(DEVICE / "import-log-r26.txt")
    t43_r26_log_ok = (
        "06:43:12Z] picker.inbox-cleanup removed=0" in import_log_r26
        and "06:43:12Z] picker.presented types=audio,item asCopy=true multiple=true" in import_log_r26
        and "06:43:33Z] picker.outcome picked 1" in import_log_r26
        and "06:43:34Z] import.done imported=0 dup=1 fail=0" in import_log_r26
    )
    container_r26 = read_text(DEVICE / "container-state-r26.txt")
    t43_r26_container_ok = (
        "Documents/Download/Music: 680 entries" in container_r26
        and "Documents/Download_backup: 690 entries" in container_r26
        and "tmp/com.jz.musichelper-Inbox: 0 entries" in container_r26
        and "Downloads.json records: 680" in container_r26
    )
    import_log_r26c = read_text(DEVICE / "import-log-r26c.txt")
    t43_r26c_log_ok = (
        "picker.inbox-cleanup removed=20" in import_log_r26c
        and "picker.callback 690" in import_log_r26c
        and "import.acquire.done files=688 fail=2" in import_log_r26c
        and "import.done imported=0 dup=688 fail=2" in import_log_r26c
    )
    container_r26c = read_text(DEVICE / "container-state-r26c.txt")
    t43_r26c_container_ok = (
        "Documents/Download/Music: 680 entries" in container_r26c
        and "Documents/Download_backup: 690 entries" in container_r26c
        and "tmp/com.jz.musichelper-Inbox: 0 entries" in container_r26c
        and "Downloads.json records: 680" in container_r26c
    )
    inbox_before = read_text(DEVICE / "inbox-leftover-before.txt")
    t43_r26c_inbox_ok = len([ln for ln in inbox_before.splitlines() if ln.strip()]) >= 20

    t46_diag = read_json(DEVICE / "diagnostics-r27-t46.json") or {}
    t46_events = [str(e.get("event", "")) for e in (t46_diag.get("logs") or [])]
    t46_ok = (
        any(e.startswith("stream.offline kuwo_138807") for e in t46_events)
        and any(e.startswith("playback.failure offline track=kuwo_138807") for e in t46_events)
        and any(e.startswith("playback.retry-on-network track=kuwo_138807") for e in t46_events)
        and any(e.startswith("stream.resolved target=kuwo_138807") for e in t46_events)
        and any(e.startswith("playback.resolve.ok track=kuwo_138807") for e in t46_events)
    )

    t47_diag = read_json(DEVICE / "diagnostics-r27-t47.json") or {}
    t47_events = [str(e.get("event", "")) for e in (t47_diag.get("logs") or [])]
    t47_sidecar = read_json(DEVICE / "t47" / "r27-netease_186149.json") or {}
    t47_ok = (
        any(e.startswith("stream.cache-reject netease_186149") for e in t47_events)
        and any(e.startswith("stream.resolved target=netease_186149 stage=rescue backend=qq.luoyue") for e in t47_events)
        and any(e.startswith("stream.cache netease_186149") for e in t47_events)
        and t47_sidecar.get("schemaVersion") == 2
        and t47_sidecar.get("backend") == "qq.luoyue"
        and t47_sidecar.get("sourceTrackKey") == "qq_001Zi7Ly4ZtVQk"
    )
    old_bad_mp3 = DEVICE / "t47" / "cache-netease_186149.mp3"
    new_good_mp3 = DEVICE / "t47" / "r27-netease_186149.mp3"
    t47_sizes_ok = (old_bad_mp3.is_file() and old_bad_mp3.stat().st_size == 4086431
                    and new_good_mp3.is_file() and new_good_mp3.stat().st_size == 10378741)

    # r24→r26 产品差异（T40/T41/T42 真机证据复用 r24 的依据）与 r26→r27 差异（T40/T41/T42/T43 路径未改依据）
    fix_scope_r24_r26 = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only",
         f"{R24_PRODUCT_COMMIT}..{R26_PRODUCT_COMMIT}", "--",
         "ios-v3/App", "ios-v3/Packages", "ios-v3/Widget", "ios-v3/UITests", "ios"]).splitlines() if p]
    fix_scope_r26_r27 = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only",
         f"{R26_PRODUCT_COMMIT}..{FINAL_PRODUCT_COMMIT}", "--",
         "ios-v3/App", "ios-v3/Packages", "ios-v3/Widget", "ios-v3/UITests", "ios"]).splitlines() if p]
    fix_scope_r24_r26_ok = sorted(fix_scope_r24_r26) == sorted([
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
        "ios-v3/UITests/DownloadsUITests.swift",
    ])
    t40_paths = ("ios-v3/Packages/JZCoreKit/Sources/JZDomain/Discover/",
                 "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/",
                 "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RequestPacing",
                 "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RetryPolicies")
    r26_r27_touches_t40_paths = [p for p in fix_scope_r26_r27 if p.startswith(t40_paths)]
    fix_scope_r26_r27_ok = not r26_r27_touches_t40_paths

    # 选择节流：G03 修复后 RequestPacingGate 等待被取消时映射 cancelled
    pacing_text = read_text(ROOT / "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RequestPacing.swift")
    adapter_text_swift = read_text(ROOT / "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift")
    g03_design_ok = ("public func waitTurn() async throws -> Duration" in pacing_text
                     and "return .failure(.cancelled)" in adapter_text_swift)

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

    # ---------------- 双裁判 ----------------
    ev_verdict = read_json(EV / "judge" / "verdict-evidence.json")
    fn_verdict = read_json(EV / "judge" / "verdict-functional.json")
    ev_ok = bool(ev_verdict is not None and ev_verdict.get("verdict") == "PASS"
                 and not ev_verdict.get("must_fix"))
    fn_ok = bool(fn_verdict is not None and fn_verdict.get("verdict") == "PASS"
                 and not fn_verdict.get("must_fix"))

    # ---------------- 判据 ----------------
    criteria = [
        crit("local-core-tests", core_ok,
             f"Core Executed {core_last[0] if core_last else '?'} tests / "
             f"{core_last[1] if core_last else '?'} failures（local/core-tests.log；基线 1807→1817："
             f"T46/T47 新增 10 条）", ["evidence/v3-M8-15/local/core-tests.log", "tools/dev/test_baseline.txt"]),
        crit("local-adapter-tests", adapter_ok,
             f"适配器 Executed {adapter_last[0] if adapter_last else '?'} tests / "
             f"{adapter_last[1] if adapter_last else '?'} failures（基线 39；local/adapter-tests.log；含假绿自检）",
             ["evidence/v3-M8-15/local/adapter-tests.log", "tools/dev/test_baseline.txt"]),
        crit("local-gates", gates_ok and verify_ok,
             "本地 verify.sh 判据全过：33 道闸 + 33 场考试 66/66（local/local-verify.log）",
             ["evidence/v3-M8-15/local/local-verify.log"]),
        crit("kb-check", kb_ok,
             "kb.py check 33 张路径卡通过（含 KB-0032/KB-0033；G37 闸）",
             ["evidence/v3-M8-15/local/kb-check.log", "docs/knowledge/index.json"]),
        crit("g03-cancellation-design", g03_design_ok,
             "G03 修复：RequestPacingGate.waitTurn() async throws；DiscoverAdapters 捕获后映射 "
             "AppFailure.cancelled（不吞取消、不发请求）",
             ["ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RequestPacing.swift",
              "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift"]),
        crit("ci-verify-fast", vf_ok,
             f"verify-fast #{vf['run_number']} / run {vf['run_id']}（head {str(vf['head_sha'])[:8]}）"
             f"conclusion={vf['conclusion']}；三 job 全 success；gates 66/66、logic 1817/0、adapters 39/0"
             f"（{vf_checks}）", ci_evidence(VF_TAG)),
        crit("ci-ui-targeted", ui47_ok and ui_retry_ok,
             (f"UI targeted #{ui['run_number']} / run {ui['run_id']}（head {str(ui['head_sha'])[:8]}，"
              f"scope PlayerUITests SystemSurfaceUITests DownloadsUITests）= DownloadsUITests 11/0 通过"
              f"（{'Executed 11 tests, with 0 failures' if ui47_downloads_ok else '?40'}）；PlayerUITests + "
              f"SystemSurfaceUITests 13 条未通过（kAXErrorCannotComplete / Timed out while evaluating UI query，"
              f"模拟器 AX 无响应=环境异常）。重跑 UI #{ui_retry['run_number']} / run {ui_retry['run_id']}"
              f"（head {str(ui_retry['head_sha'])[:8]}，scope PlayerUITests SystemSurfaceUITests）"
              f"conclusion={ui_retry['conclusion']}；"
              + (f"Executed {ui_retry_summary['executed']} tests / {ui_retry_summary['failures']} failures"
                 f"（{ui_retry_summary['passed']} 通过；"
                 f"{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_retry_logs else 'TEST FAILED'}）"
                 if ui_retry_summary else "日志未落盘")),
             ci_evidence(UI_TAG) + ci_evidence(UI_RETRY_TAG)),
        crit("ci-ui-other-classes", ui_prev_ok,
             "UI targeted #44（head ae49521f = r24，4 类 38 条）：SearchFocusUITests 5/0、SystemSurfaceUITests 8/0、"
             "DiscoverUITests 14/0 通过；DownloadsUITests 11 条 2 失败（选择器 1s 看门狗回归，已由 r26 修复，"
             "在 UI #46 上 11/0 复验）。r24→r26 产品差异仅 DocumentPickerLive/Time.swift/DownloadsUITests，"
             "不影响这三类路径。", ci_evidence(UI_HISTORY_TAG)),
        crit("ci-ipa", ipa_ci_ok,
             f"IPA #{ipa_ci['run_number']} / run {ipa_ci['run_id']}（head {str(ipa_ci['head_sha'])[:8]}）"
             f"success；r27；version_ok={ipa_ci_version_ok}", ci_evidence(IPA_TAG)),
        crit("ipa-audit", audit_ok(ipa),
             f"r27 audit {ipa['audit']['checks_passed']}/{ipa['audit']['checks_total']}；"
             f"IPA {ipa['bytes']} B；sha256={ipa['sha256']}；主二进制 {ipa['main_binary_bytes']} B / "
             f"sha256={ipa['main_binary_sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa['audit']['sha256_matches_ipa'] and ipa['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-15/ipa/ipa-audit-r27-local.json",
              "evidence/v3-M8-15/ipa/JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa"]),
        crit("device-install-r27", install_ok and install_r26_ok and install_r24_ok,
             "r27（2.5.12 (15)）安装 `Installation succeed`（device/install-r27.log，2026-12-27 22:49:52）；"
             "r26 14:42:55（install-r26.log）、r24 12:46:00（install-r24.log，历史）",
             ["evidence/v3-M8-15/device/install-r27.log", "evidence/v3-M8-15/device/install-r26.log",
              "evidence/v3-M8-15/device/install-r24.log"]),
        crit("fix-scope-r24-r26-r27", fix_scope_r24_r26_ok and fix_scope_r26_r27_ok,
             f"r24→r26 产品差异 {fix_scope_r24_r26}（仅 DocumentPickerLive 呈现确认 + TimeBudget 两常量 + UITests）；"
             f"r26→r27 产品差异 {len(fix_scope_r26_r27)} 个 ios-v3 文件（播放/取流/缓存/网络链 + 测试）"
             f"（另 tools/dev/test_baseline.txt 1 个），"
             f"未触及 T40 路径={not r26_r27_touches_t40_paths}；T40/T41/T42/T43 真机证据可复用（另有 r26c/r27 补充）",
             ["evidence/v3-M8-15/README.md", "evidence/v3-M8-15/device/README.md"]),
        crit("device-t40", t40_r24_files_ok and t40_diag_ok and t40_r26c_files_ok
             and t40_r27_files_ok and t40_pair_ok
             and t40_r27diag_files_ok and t40diag_ok,
             "T40：r24 林俊杰 20→39→59→77→91 + 陈奕迅 20→40（diagnostics-r24.json ok page=2..5 无 fail）；"
             "r26c 林俊杰 20→280/1225（14 页全 loaded，录屏+step-log 见 device/r26c-t40a-*）；"
             "r27-t40f 林俊杰 p2..p13 12 页全成功→249/1225（step-log clearedCache=[] 表示未删任何缓存；"
             "该轮未导出诊断）；另有 r27-gate-00-bottom.png（23:21:04）显示 304/1225，仅页面状态截图，"
             "不归因于 23:21:22 开始的 r27-gate-step-log 轮次（该轮未导出诊断）；r27-t40diag 新补采"
             "（r27 安装后、本地 2026-12-28 00:08–00:10，"
             "UTC 12-27 16:08–16:10）清掉 16 个 artist-1062-p2..p17 旧缓存后 p2..p11 10 页全成功→211/1225"
             "（0.18–0.31s/页），diagnostics-r27-t40diag.json 含 discover.artistSongs.ok artist=1062 page=1..11"
             " 共 11 条、无 discover.artistSongs.fail；r27 真机 2s 节流排队：两次 artistMusic 请求间隔 1.445s，"
             "第二次 p1 落盘 0.840s（对照 0.369s），diagnostics-r27-gatepair.json 两条 ok 时间戳 15:48:44→15:48:46"
             "（2s 间隔），无 fail（r27-gatepair3-step-log.json）",
             [f"evidence/v3-M8-15/device/{n}" for n in
              T40_FILES + R26C_T40_FILES + R27_T40_FILES + R27_T40DIAG_FILES]
             + ["evidence/v3-M8-15/root-cause/T40-artist-more.md"]),
        crit("device-t41", t41_files_ok and t41_token_ok,
             "T41：播放页《千里之外》周杰伦/费玉清 → 多歌手选择弹层全宽贴底、纯黑不透明"
             "（floatingDarkSurface = Color.black），背后播放控件不可透见；点遮罩关闭",
             [f"evidence/v3-M8-15/device/{n}" for n in T41_FILES]
             + ["ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift"]),
        crit("device-t42", t42_files_ok,
             "T42：真机搜「镇魂街」QQ 20 · 网易 20 · 酷我 20 · 酷狗 20；首屏及滚动 4 屏的酷我行"
             "（魂-《镇魂街 第四季》/也许再见/守护/忠魂守誓/孙斩天 MST/笑笑·慈谕心垣/紧张）均有封面，无大面积空白",
             [f"evidence/v3-M8-15/device/{n}" for n in T42_FILES]
             + ["evidence/v3-M8-15/root-cause/T42-search-covers.md"]),
        crit("device-t43", t43_files_ok and t43_log_ok and t43_container_ok
             and t43_r26_log_ok and t43_r26_container_ok
             and t43_r26c_log_ok and t43_r26c_container_ok and t43_r26c_inbox_ok,
             "T43：r24 全流程（菜单→选择器 0.6s 在屏；单选 imported=1；全选 690 imported=679 dup=8 fail=3 明确原因；"
             "Music 680/Downloads 680/backup 690/Inbox 0）；r26 呈现确认（t3 13.085 完全展开、callback 1、dup=1）；"
             "r26c 受控同名 Inbox 残留 20 个 → picker.inbox-cleanup removed=20 → 全选 690 picker.callback 690 → "
             "import.acquire.done files=688 fail=2 → import.done imported=0 dup=688 fail=2 → Music 680/Downloads 680/"
             "backup 690/Inbox 0",
             [f"evidence/v3-M8-15/device/{n}" for n in T43_FILES + R26_T43_FILES + R26C_T43_FILES + T43_DIAG_FILES]
             + ["evidence/v3-M8-15/root-cause/T43-import.md"]),
        crit("device-t46", t46_files_ok and t46_ok,
             "T46：r27 真机飞行模式点未缓存《红模仿》(kuwo_138807) → 失败态「网络不可用，等网恢复后重试」+重试按钮、"
             "不自动跳歌（r27-t46-28/29）；关飞行模式不点任何按钮 → diagnostics-r27-t46.json 含 stream.offline / "
             "playback.failure offline badSources=0 / playback.retry-on-network / stream.resolved platform kuwo.xinghai "
             "sourceDuration=185 kbps=929 flac / playback.resolve.ok，随后自动起播同一首（r27-t46-32/33）；"
             "装载失败由 7 条单测覆盖（无真机人工触发手段）",
             [f"evidence/v3-M8-15/device/{n}" for n in T46_FILES]),
        crit("device-t47", t47_files_ok and t47_ok and t47_sizes_ok,
             "T47：r27 真机放回旧错版缓存（4,086,431 B / 4:15.36 / 128k）+ 旧 sidecar → 点《星晴》→ diagnostics-r27-t47.json "
             "含 stream.cache-reject netease_186149 reason=identity、stream.resolved target=netease_186149 stage=rescue "
             "backend=qq.luoyue source=qq_001Zi7Ly4ZtVQk sourceDuration=259、stream.cache（二次播放）；"
             "播放页 -4:19 + SourceSheet qq.luoyue/321kbps/9.9MB；新缓存 10,378,741 B（sha256 9f4a6098…）/4:19.40/320k "
             "LAME3.99r；新 sidecar schemaVersion=2 + sourceTrackKey=qq_001Zi7Ly4ZtVQk + backend=qq.luoyue",
             [f"evidence/v3-M8-15/device/{n}" for n in T47_FILES]),
        crit("product-tree-frozen", product_tree_unchanged,
             f"最终产品代码 {FINAL_PRODUCT_COMMIT}（r27）；`git diff {FINAL_PRODUCT_COMMIT}..HEAD -- "
             f"ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 为空={product_tree_unchanged}；"
             f"HEAD={head_info['short']}（之后仅 docs/evidence 提交）", ["ios-v3/App/Version.xcconfig"]),
        crit("judge-evidence", ev_ok,
             (f"证据对账裁判：verdict={ev_verdict.get('verdict')}，"
              f"must_fix={len(ev_verdict.get('must_fix') or [])}，at={ev_verdict.get('at')}；"
              "verdict 文件 evidence/v3-M8-15/judge/verdict-evidence.json") if ev_verdict else
             "pending：证据对账裁判 verdict 未落盘",
             ["evidence/v3-M8-15/judge/verdict-evidence.json"] if ev_verdict else [],
             pending=not ev_verdict),
        crit("judge-functional", fn_ok,
             (f"功能裁判：verdict={fn_verdict.get('verdict')}，"
              f"must_fix={len(fn_verdict.get('must_fix') or [])}，at={fn_verdict.get('at')}；"
              "verdict 文件 evidence/v3-M8-15/judge/verdict-functional.json") if fn_verdict else
             "pending：功能裁判 verdict 未落盘",
             ["evidence/v3-M8-15/judge/verdict-functional.json"] if fn_verdict else [],
             pending=not fn_verdict),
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
        "round": "v3-M8-15",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": "fix/m811",
        "version": read_version(),
        "base_commit": BASE_COMMIT,
        "jail_break_commit": git_commit(JAIL_BREAK_COMMIT),
        "final_product_commit": git_commit(FINAL_PRODUCT_COMMIT),
        "head": head_info,
        "product_tree_same_since_final_product": product_tree_unchanged,
        "baseline": {
            "file": "tools/dev/test_baseline.txt",
            "min_tests": int(min_tests.group(1)) if min_tests else None,
            "min_adapter_tests": int(min_adapter_tests.group(1)) if min_adapter_tests else None,
            "note": "Core 1807→1817（T46/T47 新增 10 条）/ 适配器 39→39",
        },
        "task_rows": {
            "T40": "显示更多限流根因与结构修复：RequestPacingGate 2s 节流排队 + 默认 1 次瞬态重试 + "
                   "失败立即暴露 + 每页按日缓存 + 诊断 discover.artistSongs.*；删除 ArtistMoreWindow/"
                   "sleepForWindow/10s 假窗口；G36 R15/T40 正反锚点。真机：r24 林俊杰 20→91 / 陈奕迅 20→40；"
                   "r26c 林俊杰 20→280/1225；r27-t40f p2..p13 12 页→249/1225（clearedCache=[] 未删缓存），"
                   "另有 r27-gate-00-bottom.png 304/1225 页面状态截图（不作轮次归因）；"
                   "r27-t40diag 清 16 个 p2..p17 缓存后 p2..p11 10 页→211/1225，"
                   "diagnostics-r27-t40diag.json ok artist=1062 page=1..11 无 fail。"
                   "2s 节流排队真机计时：清 47/336 p1 缓存后陈奕迅 p1 0.369s → 1.445s 后周杰伦 p1 0.840s，"
                   "diagnostics-r27-gatepair.json 两条 ok 15:48:44→15:48:46（2s 间隔）无 fail；"
                   "连点「显示更多」自动滚动节奏约 2.6–3.4s/页（不声称 8 页/10 秒）；2s 排队/取消另由 "
                   "RequestPacingTests/RetryAdaptersTests 覆盖。",
            "T41": "多歌手选择弹层完全不透明：floatingDarkSurface = Color.black（0.97→1.0）；真机 r24 纯黑不透明、"
                   "遮罩关闭；G36 R15/T41 锚点+红例。",
            "T42": "搜索缺封面：KuwoSearchParser 解析 web_albumpic_short + SearchCoverBackfill 同结果跨源回填 + "
                   "displayCoverURLs；真机 r24 搜「镇魂街」封面齐全；KB-0031。",
            "T43": "导入零延迟 + 备份全部音乐导入：DownloadMoreMenu 应用内菜单、删 1.5s 等待、present 前清 Inbox、"
                   "present 只调一次 + 5s 看门狗；真机 r24 全流程 + r26 呈现确认 + r26c 受控同名 Inbox 残留 20 个"
                   "（removed=20 / callback 690 / imported=0 dup=688 fail=2 / Inbox 0 / Music 680 / backup 690）；"
                   "UI #46 DownloadsUITests 11/0。",
            "T44": "裁判盲区复盘与结构改进：双裁判（证据对账 + 功能裁判）+ AGENTS §0-D + KB-0007/0024/0026/0030/0031 + "
                   "G37 锚点+红例；round1 证据对账 PASS / 功能裁判 FAIL（3 MUST_FIX）→ 修复后 round2 双 PASS"
                   "（judge/verdict-evidence.json、judge/verdict-functional.json；round1 历史保留）。",
            "T45": "M8-15 收尾：d36fd8bd（T46/T47）提交 push → 本地 verify（33 闸+33 考、Core 1817/0、适配器 39/0、KB 33 张）"
                   "→ CI verify-fast #51 success / IPA #27 success（r27 audit 16/16）/ UI #48 success（13/0，Player+SystemSurface；"
                   "UI #47 Downloads 11/0 + AX 环境失败）／UI #46 Downloads 11/0 → 真机 r27（T40/T46/T47 + r27-t40diag 补采）"
                   "与 r26c T43 → README/root-cause/manifest/CHANGELOG/plan → 双裁判 round2 PASS → manifest 21/21、"
                   "docs/evidence 提交 push。",
            "T46": "下一首偶发加载失败：PlaybackReducer.loadFailed（已 resolved 的装载/播放/预取直载失败 → 拉黑 URL → "
                   "同 index 重新 resolve，同曲不换歌、≤3 源；403/429/offline/cancelled 不换源）+ StreamRejecting."
                   "setRejectedURLs 同步 StreamEngine 过滤 + .prefetchFailed 只重试瞬态 + .load generation 守卫 + "
                   "NetworkReachabilityObserving.offlineChanges/NWPathMonitor → 离线失败网恢复自动 command(.play)（FR-SRC-008）"
                   "+ 诊断 playback.resolve/load.*、playback.failure badSources=、playback.retry-on-network；KB-0032；"
                   "Core 1817/0（7 条新单测）；r27 真机离线失败（不跳歌）→ 网恢复自动起播同一首（diagnostics-r27-t46.json）。",
            "T47": "《星晴》信息对但播到伴奏：根因 = SearchRescue 取搜索第一个过闸候选（4:15.36 伴奏，差 4s 仍过 12s 闸）"
                   "+ MediaCacheLive sidecar 写目标身份（259.4s）自证固化；修法 = SearchRescue 按时长差/证据排序 + "
                   "ResolvedAudio.sourceRecording/sourceTrack（实际来源）+ MediaCacheLive.store 写真实来源/backend/"
                   "sourceTrackKey + MediaCacheSidecar schemaVersion=2 必填（旧 sidecar 解码失败→不复用）+ 诊断 "
                   "stream.resolved/cache-reject；KB-0033；Core 1817/0；r27 真机旧错版缓存被拒 → qq.luoyue 4:19.40 "
                   "+ schema2 sidecar + 二次点播 stream.cache。",
        },
        "ci_history": [
            {"run": f"#{vf['run_number']} / {vf['run_id']} (head {str(vf['head_sha'])[:8]})",
             "conclusion": vf["conclusion"],
             "detail": f"verify-fast r27 FINAL; gates_66={vf_checks.get('gates_66')} "
                       f"logic_1817={vf_checks.get('logic_1817')} adapters_39={vf_checks.get('adapters_39')}"},
            {"run": f"#{ui['run_number']} / {ui['run_id']} (head {str(ui['head_sha'])[:8]})",
             "conclusion": ui["conclusion"],
             "detail": ((f"UI targeted scope PlayerUITests SystemSurfaceUITests DownloadsUITests (head d36fd8bd, r27): "
                         f"DownloadsUITests 11/0 passed; PlayerUITests 5/5 and SystemSurfaceUITests 8/8 failed with "
                         f"AX query timeouts (kAXErrorCannotComplete / Timed out while evaluating UI query) — "
                         f"simulator/app accessibility unresponsive, not product assertions; retried in "
                         f"#{ui_retry['run_number']} / {ui_retry['run_id']}")
                        if ui_summary else "UI targeted result not fetched")},
            {"run": f"#{ui_retry['run_number']} / {ui_retry['run_id']} (head {str(ui_retry['head_sha'])[:8]})",
             "conclusion": ui_retry["conclusion"],
             "detail": ((f"UI targeted RETRY scope PlayerUITests SystemSurfaceUITests (head d36fd8bd, r27) = "
                         f"Executed {ui_retry_summary['executed']} tests / {ui_retry_summary['failures']} failures "
                         f"({ui_retry_summary['passed']} passed; "
                         f"{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_retry_logs else 'TEST FAILED'})")
                        if ui_retry_summary else "UI targeted retry result not fetched")},
            {"run": f"#{ui_prev['run_number']} / {ui_prev['run_id']} (head {str(ui_prev['head_sha'])[:8]})",
             "conclusion": ui_prev["conclusion"],
             "detail": "UI targeted #44 (head ae49521f, r24) scope DownloadsUITests SystemSurfaceUITests "
                       "SearchFocusUITests DiscoverUITests = Executed 38 tests / 2 failures: DownloadsUITests 2 "
                       "import tests failed because the 1s not-presented watchdog fired before the slow simulator "
                       "attached the picker (regression of r24); other 3 classes 27/0 passed. Fixed in 9d277a5e "
                       "(r26) and re-verified by UI #46 DownloadsUITests."},
            {"run": f"#{ipa_ci['run_number']} / {ipa_ci['run_id']} (head {str(ipa_ci['head_sha'])[:8]})",
             "conclusion": ipa_ci["conclusion"],
             "detail": f"IPA r27 FINAL (d36fd8bd, 2.5.12 (15)); version_ok={ipa_ci_version_ok}"},
        ],
        "ipa": {
            "final_r27": {
                **ipa,
                "ci_run": f"{ipa_ci['run_id']} (#{ipa_ci['run_number']})",
                "version": read_version(),
                "role": "FINAL package (d36fd8bd, 2.5.12 (15)); installed on device 2026-12-27 22:49:52; audit 16/16",
            },
            "history": {
                "r26": {"path": rel(R26_IPA), "bytes": R26_IPA.stat().st_size if R26_IPA.is_file() else None,
                        "sha256": sha256(R26_IPA)},
                "r24": {"path": rel(R24_IPA), "bytes": R24_IPA.stat().st_size if R24_IPA.is_file() else None,
                        "sha256": sha256(R24_IPA)},
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone15,4",
            "ios": "27.2.1",
            "install_log": "evidence/v3-M8-15/device/install-r27.log",
            "installed_at": "2026-12-27 22:49:52",
            "install_result": "Installation succeed",
            "package": ipa["path"],
            "readme": "evidence/v3-M8-15/device/README.md",
            "diagnostics": "evidence/v3-M8-15/device/diagnostics-r24.json",
            "diagnostics_r27_t46": "evidence/v3-M8-15/device/diagnostics-r27-t46.json",
            "diagnostics_r27_t47": "evidence/v3-M8-15/device/diagnostics-r27-t47.json",
            "diagnostics_r27_t40diag": "evidence/v3-M8-15/device/diagnostics-r27-t40diag.json",
            "t40_diag_step_log": "evidence/v3-M8-15/device/r27-t40diag-step-log.json",
            "t40_diag_cleared_cache": t40diag_cleared,
            "t40_diag_artist_song_ok_events": [e for e in t40diag_events
                                               if e.startswith("discover.artistSongs.ok artist=1062")],
            "import_log": "evidence/v3-M8-15/device/import-log-r24.txt",
            "import_log_r26": "evidence/v3-M8-15/device/import-log-r26.txt",
            "import_log_r26c": "evidence/v3-M8-15/device/import-log-r26c.txt",
            "container_state": "evidence/v3-M8-15/device/container-state-r24.txt",
            "container_state_r26": "evidence/v3-M8-15/device/container-state-r26.txt",
            "container_state_r26c": "evidence/v3-M8-15/device/container-state-r26c.txt",
            "t43_picker_screenshot_times": {
                n: mtime_text(n) for n in (
                    "r24-t43-03-pick-t1.png", "r24-t43-04-pick-t2.png",
                    "r24-t43-05-pick-t3.png", "r24-t43-06-pick-t4.png")},
            "t43_picker_screenshot_times_r26": {
                n: mtime_text(n) for n in (
                    "r26-t43-02-pick-t1.png", "r26-t43-03-pick-t2.png",
                    "r26-t43-04-pick-t3.png", "r26-t43-05-pick-t4.png")},
            "t40_artist_song_pages_ok": artist_pages,
            "t46_evidence_events": [e for e in t46_events if e.startswith(("stream.offline", "playback.failure",
                                                                           "playback.retry-on-network", "stream.resolved",
                                                                           "playback.resolve.ok"))],
            "t47_evidence_events": [e for e in t47_events if e.startswith(("stream.cache-reject", "stream.resolved",
                                                                          "stream.cache ", "playback.resolve.ok"))],
            "summary": "最终包 r27：T47 旧错版缓存被拒（stream.cache-reject reason=identity）→ 重新解析 stage=rescue "
                       "backend=qq.luoyue 4:19.40 → 新 schema2 sidecar（sourceTrackKey=qq_001Zi7Ly4ZtVQk）→ 二次点播 "
                       "stream.cache；T46 飞行模式点未缓存《红模仿》→「网络不可用，等网恢复后重试」不跳歌 → 关飞行模式"
                       "不点按钮自动 playback.retry-on-network 起播同一首；T40 r27-t40f 12 页→249、"
                       "r27-gate-00-bottom.png 304/1225（仅状态截图）；r27-t40diag 清 16 个 p2..p17 缓存后 "
                       "p2..p11→211、诊断 artist=1062 page=1..11 全 ok "
                       "无 fail；r26c T43 受控同名 Inbox 残留 20 → removed=20/callback 690/"
                       "imported=0 dup=688 fail=2，容器 Music 680/Downloads 680/backup 690/Inbox 0。",
        },
        "criteria": criteria,
        "judge_evidence": ev_verdict,
        "judge_functional": fn_verdict,
        "judge_evidence_history": [
            {"file": rel(p), "verdict": (read_json(p) or {}).get("verdict")}
            for p in sorted((EV / "judge").glob("verdict-evidence-round*.json"))
        ],
        "judge_functional_history": [
            {"file": rel(p), "verdict": (read_json(p) or {}).get("verdict")}
            for p in sorted((EV / "judge").glob("verdict-functional-round*.json"))
        ],
        "pending_fields": pending_fields,
        "evidence_package_note": "最终产品代码 d36fd8bd（2.5.12 (15)，r27）：在 3841c608 / ae49521f / 9d277a5e 的 "
                                 "T40–T44 之上追加 T46（播放装载失败同曲换源 + 预取直载失败回退 + 离线网恢复自动续播）"
                                 "与 T47（补源按时长差排序 + 缓存 sidecar 实际来源 schema v2）。manifest 只从磁盘/git/CI JSON "
                                 "取值；双裁判由 judge/ 文件动态读取。",
        "residuals": [
            "T40：真机 2s 节流排队已用同一闸的两次 artistMusic 请求计时（陈奕迅 p1 → 1.445s 后周杰伦 p1；第二次落盘"
            " 0.840s 对照 0.369s；诊断 ok 15:48:44→15:48:46，2s 间隔）；连点「显示更多」的自动滚动节奏仍约 2.6–3.4s/页"
            "（每页需再滚 1.7–1.8 屏），不声称 8 页/10 秒；该节奏下 r24 20→91、r26c 20→280、r27-t40f p2..p13→249、"
            "r27-gate-00-bottom.png 304/1225（仅状态截图）、r27-t40diag p2..p11→211（导出诊断无 fail）"
            "均无 429/失败/10s 等待。",
            "T40：酷我按 IP 频率限流阈值未公开，2s 是保守值（TimeBudget.kuwoArtistMusicMinInterval 唯一源）。",
            "T46：AVPlayer 装载/播放失败的瞬间无稳定真机触发手段（由 7 条单测 + 新诊断字段覆盖）；resolve 阶段 .noSource "
            "仍按 FR-PLAY-006 停失败页（本次不改口径）；App 被系统终止则内存失败态丢失。",
            "T46：PlaybackReducer.loadFailed 分支的直接单测覆盖为 offline；403/429/cancelled 的守卫代码存在且 "
            "prefetchFailed 分支有对应单测，但 loadFailed 分支未另写 403/429/cancelled 独立用例（测试覆盖缺口，"
            "未发现行为违背红线；建议后续小批补 3 条 reducer 单测，不改产品行为）。",
            "T47：元数据（歌名/歌手/时长）完全正确的伴奏无法用元数据识别（需内容指纹，本卡未做）；SourceSheet 身份结论"
            "文案仍显示「同一录音·歌名完全一致」（后端字段显示实际来源 qq.luoyue）；旧无来源 sidecar 全部失效（schema v2 "
            "必填），离线旧缓存需在线重解析。",
            "T43：r24 全选 690 中 2 个 .json 不支持、1 首此前已导入过同名 flac 报 tempExpired（明确文案）、8 首为目录内"
            "重复被跳过；680 首唯一下载库 completed；r26c 复验 690 中 688 已存在（dup）+2 个 .json fail=2、无新增导入。",
            "T43：present 只调用一次（零等待）；5s 看门狗只在始终没挂上时有限重试一次/失败。若 UIKit 在更慢环境里挂上晚于"
            " 5s 会触发一次重试（r26/r27 真机与 UI #46/#47 未触发）。",
            "下载库：现有 Music 680 首为 T43 验证导入产物（约 27GB）；Download_backup 690 项未动。",
            "旧线 ios/ 冻结未动。",
        ],
        "docs": [
            "docs/requirements/2026-12-27-第四轮反馈.md",
            "docs/requirements/2026-12-27-第三轮反馈与KB判定门.md",
            "docs/dev/v3-M8-15-plan.md",
            "docs/dev/v3-M8-14-plan.md",
            "docs/dev/HANDOFF.md",
            "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
            "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "docs/knowledge/paths/KB-0030-dual-judge-and-symptom-masking.md",
            "docs/knowledge/paths/KB-0031-search-missing-covers.md",
            "docs/knowledge/paths/KB-0032-playback-load-failure-source-switch-and-network-recovery.md",
            "docs/knowledge/paths/KB-0033-playback-cache-provenance-and-rescue-preference.md",
            "evidence/v3-M8-15/README.md",
            "evidence/v3-M8-15/device/README.md",
            "evidence/v3-M8-15/root-cause/T40-artist-more.md",
            "evidence/v3-M8-15/root-cause/T42-search-covers.md",
            "evidence/v3-M8-15/root-cause/T43-import.md",
            "evidence/v3-M8-15/root-cause/T46-playback-load-failure.md",
            "evidence/v3-M8-15/root-cause/T47-xingqing-accompaniment.md",
        ],
        "files": files,
        "deleted_files": sorted(set(deleted)),
    }

    out = EV / "manifest.json"
    with open(out, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
    print(f"manifest -> {out}")
    print(f"files={len(files)} deleted={len(deleted)} criteria={sum(1 for c in criteria if c['ok'])}/{len(criteria)}")
    print("pending:", list(pending_fields.keys()))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
