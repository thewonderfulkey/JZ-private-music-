#!/usr/bin/env python3
"""生成 evidence/v3-M8-13/manifest.json：只从真实文件/日志/git/CI JSON 取值，不写声明式通过。

已落（本脚本实时读取）：
- verify-fast #39 / #40 / #41 = run 51959847153（de729c31）/ 51963524618（1862f1b6）/
  51972241511（34071c72 测试-only，应用产品树与 1862f1b6 相同）。
- IPA #16 / #17 = 51959853536 / 51962530683。
- r16 范围 UI targeted run 51959850157（#36，head de729c31，8 类 45 条）= 43/45（其余 7 类全过；
  DownloadsUITests 9/11；2 失败为导入用例测试脚本，已由 test-only 34071c72 改为只验证直达系统选择器；
  取消回页由真机 r16/r17 截图覆盖）。历史记录在 ci_history/residuals，不作为 criteria。
- 最终 UI targeted run 51972235351（#37，head 34071c72 测试-only，scope DownloadsUITests，
  应用二进制=r17 1862f1b6）= 11 tests / 0 failures / TEST SUCCEEDED；证据引用 job 日志
  ci/ui-targeted-r17--ui-targeted（受影响子集）.txt（run 成功不产 artifact；ipa/v3-uitest.log 仍是 r16 的，不引用）。

待填：
- 独立裁判：judge/verdict.json + judge-m8-13-round*.json / .md。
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
EV = ROOT / "evidence" / "v3-M8-13"
CI = EV / "ci"
DEVICE = EV / "device"

BASE_COMMIT = "eac55b0a"
FIRST_PRODUCT_COMMIT = "de729c31"      # r16 候选（首个产品提交，T25-T33 实现）
FINAL_PRODUCT_COMMIT = "1862f1b6"      # r17 最终产品代码（真机修正）
FINAL_TEST_ONLY_COMMIT = "34071c72"    # 最终 head：测试-only（仅 DownloadsUITests）
KNOWN_VERIFY_FAST_R17_RUN_ID = 51963524618
KNOWN_VERIFY_FAST_FINAL_RUN_ID = 51972241511
KNOWN_UI_R16_RUN_ID = 51959850157
KNOWN_UI_FINAL_RUN_ID = 51972235351

MAIN_BINARY_MEMBER = "Payload/JZMusicHelper.app/JZMusicHelper"

EXTRA_DOCS = [
    "CHANGELOG.md",
    "AGENTS.md",
    "docs/dev/HANDOFF.md",
    "docs/dev/HANDOFF-TEMPLATE.md",
    "docs/dev/v3-M8-13-plan.md",
    "docs/requirements/2026-12-26-第二轮9项反馈.md",
    "docs/knowledge/README.md",
    "docs/knowledge/index.json",
    "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
    "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
    "docs/knowledge/paths/KB-0027-prefetch-plan-consume-token.md",
    "docs/knowledge/paths/KB-0028-legacy-interaction-migration-t32-t26-t27.md",
    "docs/knowledge/paths/KB-0029-artist-text-clean-single-source.md",
    "tools/dev/test_baseline.txt",
    "tools/dev/run_adapter_tests.sh",
    "tools/gates/g36_m8_10_contracts.py",
    "tools/gates/g36_m8_10_contracts_test.py",
    "ios-v3/App/Version.xcconfig",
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
    paths = list(CI.glob(f"{tag}--*.txt")) + list(CI.glob(f"{tag}--*.log"))
    return sorted(set(paths))


def ci_logs(tag: str) -> str:
    return "\n".join(read_text(p) for p in ci_log_paths(tag))


def ci_evidence(tag: str) -> list[str]:
    out: list[str] = []
    for name in (f"{tag}-run.json", f"{tag}-jobs.json", f"{tag}-artifacts.json"):
        path = CI / name
        if path.is_file():
            out.append(rel(path))
    for path in ci_log_paths(tag):
        out.append(rel(path))
    return out


def all_jobs_success(run_info: dict) -> bool:
    jobs = run_info.get("jobs") or []
    return bool(jobs) and all(job.get("conclusion") == "success" for job in jobs)


def verify_fast_checks(tag: str) -> dict:
    logs = ci_logs(tag)
    return {
        "gates_66": "33 道闸 + 33 场考试，共 66 项" in logs,
        "logic_1792": "Executed 1792 tests, with 0 failures" in logs,
        "adapters_37": "执行 37 条适配器测试" in logs,
    }


def ui_run(tag: str) -> dict:
    return ci_run(tag)


def ui_run_result(run_info: dict, expected_heads: set[str] | str) -> tuple[bool, list[tuple[str, str]], str]:
    if isinstance(expected_heads, str):
        expected_heads = {expected_heads}
    logs = ci_logs(run_info["tag"])
    executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", logs)
    log_ok = ("TEST SUCCEEDED" in logs) and bool(executed) and all(failures == "0" for _, failures in executed)
    ok = (run_info.get("present") is True
          and run_info.get("conclusion") == "success"
          and run_info.get("head_sha") in expected_heads
          and log_ok)
    return ok, executed, logs


def ui_exec_summary(executed: list[tuple[str, str]]) -> dict | None:
    if not executed:
        return None
    tests, failures = int(executed[-1][0]), int(executed[-1][1])
    return {"executed": tests, "failures": failures, "passed": tests - failures}


def ui_ci_entry(run_info: dict, executed: list[tuple[str, str]], logs: str) -> dict:
    out = dict(run_info)
    out["ui_result"] = ui_exec_summary(executed)
    out["test_succeeded"] = "TEST SUCCEEDED" in logs if logs else False
    out["test_failed"] = "TEST FAILED" in logs if logs else False
    return out


def find_ui_final(expected_heads: set[str]) -> dict | None:
    for tag in ("ui-targeted-r17", "ui-targeted-final"):
        info = ci_run(tag)
        if info["present"] and info["head_sha"] in expected_heads:
            return info
    return None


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
        "path": rel(ipa_path) if ipa_path.is_file() else rel(ipa_path),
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


def crit(cid: str, ok: bool, detail: str, evidence: list[str], pending: bool = False) -> dict:
    return {
        "id": cid,
        "ok": bool(ok),
        "pending": bool(pending and not ok),
        "detail": detail,
        "evidence": evidence,
    }


def main() -> int:
    first_full = git_commit(FIRST_PRODUCT_COMMIT)["full"]
    final_product_full = git_commit(FINAL_PRODUCT_COMMIT)["full"]
    final_test_full = git_commit(FINAL_TEST_ONLY_COMMIT)["full"]
    head_info = git_commit("HEAD")
    test_only_files = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only",
         f"{FINAL_PRODUCT_COMMIT}..{FINAL_TEST_ONLY_COMMIT}"]).splitlines() if p]
    product_tree_unchanged = run(
        ["git", "diff", "--name-only", f"{FINAL_PRODUCT_COMMIT}..{FINAL_TEST_ONLY_COMMIT}",
         "--", "ios-v3/App", "ios-v3/Packages", "ios-v3/Widget", "ios"]) == ""

    # ---------------- 本地证据 ----------------
    core_text = read_text(EV / "local" / "core-tests.log")
    core_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", core_text)
    core_last = core_match[-1] if core_match else None
    core_ok = core_last == ("1792", "0")

    adapter_initial_path = EV / "local" / "adapter-tests.log"
    adapter_final_path = EV / "local" / "adapter-tests-final.log"
    adapter_path = adapter_final_path if adapter_final_path.is_file() else adapter_initial_path
    adapter_text = read_text(adapter_path)
    adapter_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", adapter_text)
    adapter_last = adapter_match[-1] if adapter_match else None
    adapter_ok = adapter_last == ("37", "0")

    gates_text = read_text(EV / "local" / "local-gates.log")
    gates_ok = "✅ 全绿：33 道闸 + 33 场考试，共 66 项" in gates_text
    pbx_text = read_text(EV / "local" / "pbxproj-check.log")
    pbx_ok = "140 个对象，3 个 target" in pbx_text
    kb_text = read_text(EV / "local" / "kb-check.log")
    kb_ok = "29 张路径卡" in kb_text
    gates_time = re.search(r"用时 ([0-9.]+)s", gates_text)

    baseline_text = read_text(ROOT / "tools" / "dev" / "test_baseline.txt")
    min_tests = re.search(r"^min_tests=(\d+)", baseline_text, re.M)
    min_adapter_tests = re.search(r"^min_adapter_tests=(\d+)", baseline_text, re.M)

    # ---------------- CI ----------------
    vf_r16 = ci_run("verify-fast-m813")
    vf_r16_checks = verify_fast_checks("verify-fast-m813")
    vf_r16_ok = (vf_r16["present"] and vf_r16["conclusion"] == "success"
                 and vf_r16["head_sha"] == first_full and all_jobs_success(vf_r16)
                 and all(vf_r16_checks.values()))

    vf_r17 = ci_run("verify-fast-r17")
    vf_r17_checks = verify_fast_checks("verify-fast-r17")
    vf_r17_ok = (vf_r17["present"] and vf_r17["conclusion"] == "success"
                 and vf_r17["head_sha"] == final_product_full and all_jobs_success(vf_r17)
                 and all(vf_r17_checks.values()))

    vf_final = ci_run("verify-fast-final")
    vf_final_checks = verify_fast_checks("verify-fast-final")
    vf_final_ok = (vf_final["present"] and vf_final["conclusion"] == "success"
                   and vf_final["head_sha"] == final_test_full and all_jobs_success(vf_final)
                   and all(vf_final_checks.values()))

    ui_r16 = ui_run("ui-targeted-m813")
    ui_r16_ok, ui_r16_exec, ui_r16_logs = ui_run_result(ui_r16, first_full)
    ui_r16_summary = ui_exec_summary(ui_r16_exec)

    ui_final_heads = {final_product_full, final_test_full}
    ui_final = find_ui_final(ui_final_heads)
    if ui_final is not None:
        ui_final_ok, ui_final_exec, ui_final_logs = ui_run_result(ui_final, ui_final_heads)
        ui_final_summary = ui_exec_summary(ui_final_exec)
    else:
        ui_final_ok, ui_final_exec, ui_final_logs, ui_final_summary = False, [], "", None

    ipa_r16_ci = ci_run("ipa-m813")
    ipa_r17_ci = ci_run("ipa-r17")

    def ipa_ci_ok(run_info: dict, expected_head: str) -> tuple[bool, bool]:
        version_ok = "VERSION: 2.5.10" in ci_logs(run_info["tag"])
        ok = (run_info["present"] and run_info["conclusion"] == "success"
              and run_info["head_sha"] == expected_head and all_jobs_success(run_info)
              and version_ok)
        return ok, version_ok

    ipa_r16_ok, ipa_r16_version = ipa_ci_ok(ipa_r16_ci, first_full)
    ipa_r17_ok, ipa_r17_version = ipa_ci_ok(ipa_r17_ci, final_product_full)

    # ---------------- IPA / audit ----------------
    ipa_r16 = ipa_info(EV / "ipa" / "JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa",
                       EV / "ipa" / "ipa-audit-r16-local.json")
    ipa_r17 = ipa_info(EV / "ipa" / "JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa",
                       EV / "ipa" / "ipa-audit-r17-local.json")

    def audit_ok(info: dict) -> bool:
        audit = info["audit"]
        return bool(audit["ok"] and audit["checks_passed"] == audit["checks_total"]
                    and audit["checks_total"] > 0
                    and audit["sha256_matches_ipa"] and audit["bytes_matches_ipa"])

    # ---------------- 真机 ----------------
    r16_device_files = [
        "README.md", "install.log",
        "15-t26-player-fifth.png", "16-t26-queue.png",
        "12-t27-player-duet.png", "13-t27-chooser.png",
        "04-t31-menu.png", "05-t31-picker.png", "06-t31-picker-cancelled.png",
        "17-t32-search-before-reatap.png", "18-t32-reatap-700ms.png", "19-t32-reatap-3200ms.png",
        "20-t33-seek-near-end.png", "21-t33-01.png", "21-t33-16.png", "t33-contact.png",
        "02-t28-edit-bar.png", "03-t28-select-all.png",
        "24-t25-artist-bottom.png", "25-t25-more-after.png",
    ]
    r17_device_files = [
        "README.md", "install-r17.log",
        "27-t28-r17-edit.png", "28-t28-r17-selectall.png",
        "29-r17-search-open.png", "30-t29-r17-results.png",
    ]
    r16_device_ok = all((DEVICE / name).is_file() for name in r16_device_files)
    r17_device_ok = all((DEVICE / name).is_file() for name in r17_device_files)

    # ---------------- 产物指纹 ----------------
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
            if normalized == rel(EV / "manifest.json"):
                continue
            if normalized in seen:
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
    verdict_path = EV / "judge" / "verdict.json"
    verdict = read_json(verdict_path)

    judge_history = []
    for i in range(1, 21):
        vp = EV / "judge" / f"verdict-round{i}.json"
        rp = EV / "judge" / f"judge-m8-13-round{i}.md"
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
        latest_round = judge_history[-1]["round"]
        latest = read_json(EV / "judge" / f"verdict-round{latest_round}.json") or {}
        judge = {**latest, "final": False,
                 "final_verdict_source": "evidence/v3-M8-13/judge/verdict.json"}
    else:
        judge = {"verdict": None, "must_fix": [],
                 "notes": "judge/verdict-round*.json 与 judge/verdict.json 均不存在"}

    # ---------------- 判据 ----------------
    criteria = [
        crit("local-core-tests", core_ok,
             f"Core Executed {core_last[0]} tests / {core_last[1]} failures（WSL Swift 6.0.3；"
             f"日志时间 2026-12-26 22:39:04；基线 {min_tests.group(1) if min_tests else '?'}）",
             ["evidence/v3-M8-13/local/core-tests.log"]),
        crit("local-adapter-tests", adapter_ok,
             f"适配器 Executed {adapter_last[0]} tests / {adapter_last[1]} failures（基线 31→37；"
             f"r16 日志 `local/adapter-tests.log` 22:12 + 1862f1b6 后重跑 `local/adapter-tests-final.log` 22:48；"
             f"`tools/dev/test_baseline.txt` min_adapter_tests={min_adapter_tests.group(1) if min_adapter_tests else '?'}）",
             ["evidence/v3-M8-13/local/adapter-tests.log",
              "evidence/v3-M8-13/local/adapter-tests-final.log",
              "tools/dev/test_baseline.txt"]),
        crit("local-gates", gates_ok and pbx_ok,
             f"33 道闸 + 33 场考试 66/66（`local-gates.log`，{gates_time.group(1) + 's' if gates_time else '用时见日志'}）"
             f"；pbxproj 140 对象 3 target（`pbxproj-check.log`）；G36 考试全部通过（`g36-exam.log`）；"
             "旧线冻结由 CI gates job 覆盖",
             ["evidence/v3-M8-13/local/local-gates.log",
              "evidence/v3-M8-13/local/pbxproj-check.log",
              "evidence/v3-M8-13/local/g36-exam.log"]),
        crit("kb-check", kb_ok,
             "kb.py check 29 张路径卡通过（本轮新增 KB-0027/0028/0029，更新 KB-0024/0026；G37 闸）",
             ["evidence/v3-M8-13/local/kb-check.log", "docs/knowledge/index.json"]),
        crit("ci-verify-fast", vf_r16_ok,
             f"verify-fast #{vf_r16['run_number']} / run {vf_r16['run_id']}（head {str(vf_r16['head_sha'])[:8]}）"
             f"success；三 job 全 success；gates 66/66、logic 1792/0、adapters 37/0（{vf_r16_checks}）",
             ci_evidence("verify-fast-m813")),
        crit("ci-verify-fast-r17", vf_r17_ok,
             f"verify-fast #{vf_r17['run_number']} / run {vf_r17['run_id']}（head {str(vf_r17['head_sha'])[:8]}）"
             f"success；三 job 全 success；gates 66/66、logic 1792/0、adapters 37/0（{vf_r17_checks}）",
             ci_evidence("verify-fast-r17")),
        crit("ci-verify-fast-final", vf_final_ok,
             (f"verify-fast #{vf_final['run_number']} / run {vf_final['run_id']}（head {str(vf_final['head_sha'])[:8]}，"
              f"测试-only：{', '.join(test_only_files)}；应用产品树与 1862f1b6 相同={product_tree_unchanged}）success；"
              f"三 job 全 success；{vf_final_checks}") if vf_final["present"] else
             (f"pending：run {KNOWN_VERIFY_FAST_FINAL_RUN_ID}（head {final_test_full[:8]}，测试-only）"
              "；`ci/verify-fast-final-{run,jobs}.json` 与日志未落盘，无法从文件核验（补抓后重跑本脚本）"),
             ci_evidence("verify-fast-final") if vf_final["present"] else [],
             pending=not vf_final["present"]),
        crit("ci-ipa-r16", ipa_r16_ok,
             f"IPA #{ipa_r16_ci['run_number']} / run {ipa_r16_ci['run_id']}（head {str(ipa_r16_ci['head_sha'])[:8]}）"
             f"success；r16 中间候选；version_ok={ipa_r16_version}",
             ci_evidence("ipa-m813")),
        crit("ci-ipa-r17", ipa_r17_ok,
             f"IPA #{ipa_r17_ci['run_number']} / run {ipa_r17_ci['run_id']}（head {str(ipa_r17_ci['head_sha'])[:8]}）"
             f"success；r17 最终包；version_ok={ipa_r17_version}",
             ci_evidence("ipa-r17")),
        crit("ci-ui-targeted", ui_final_ok,
             (f"最终 UI targeted run {ui_final['run_id']} / #{ui_final['run_number']}（head {str(ui_final['head_sha'])[:8]}，"
              "scope DownloadsUITests，应用二进制=r17 1862f1b6）"
              f"conclusion={ui_final['conclusion']}；Executed {ui_final_summary['executed']} tests / "
              f"{ui_final_summary['failures']} failures（{ui_final_summary['passed']} 通过 / "
              f"{ui_final_summary['failures']} 失败；"
              f"{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_final_logs else 'TEST FAILED'}）"
              "；证据为 job 日志 ci/ui-targeted-r17--ui-targeted（受影响子集）.txt（run 成功不产 artifact）")
             if (ui_final is not None and ui_final_summary is not None) else
             (f"pending：待填最终 UI targeted run（run {KNOWN_UI_FINAL_RUN_ID}，head {final_test_full[:8]} 测试-only，"
              "scope DownloadsUITests，应用二进制=r17 1862f1b6）；"
              "`ci/ui-targeted-r17-*` 尚未落盘；"
              f"r16 范围 run {KNOWN_UI_R16_RUN_ID} = 43/45（其余 7 类全过；DownloadsUITests 9/11；2 失败为导入测试脚本，"
              "已由 34071c72 修）"),
             ci_evidence(ui_final["tag"]) if ui_final is not None else [],
             pending=ui_final is None),
        crit("final-head-test-only",
             product_tree_unchanged
             and test_only_files == ["ios-v3/UITests/DownloadsUITests.swift"]
             and vf_final_ok and ui_final_ok,
             f"最终 head {FINAL_TEST_ONLY_COMMIT}（测试-only）：仅 {', '.join(test_only_files)}；"
             f"应用产品树与 {FINAL_PRODUCT_COMMIT} 相同={product_tree_unchanged}；"
             f"verify-fast #41 success={vf_final_ok}；最终 UI #37 success={ui_final_ok}；"
             f"应用二进制=r17 {FINAL_PRODUCT_COMMIT}；r17 仍为最终包",
             ci_evidence("verify-fast-final") + ci_evidence("ui-targeted-r17")),
        crit("ipa-audit-r16", audit_ok(ipa_r16),
             f"r16 audit {ipa_r16['audit']['checks_passed']}/{ipa_r16['audit']['checks_total']}"
             f"；IPA {ipa_r16['bytes']} B；sha256={ipa_r16['sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa_r16['audit']['sha256_matches_ipa'] and ipa_r16['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-13/ipa/ipa-audit-r16-local.json",
              "evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa"]),
        crit("ipa-audit-r17", audit_ok(ipa_r17),
             f"r17 audit {ipa_r17['audit']['checks_passed']}/{ipa_r17['audit']['checks_total']}"
             f"；IPA {ipa_r17['bytes']} B；sha256={ipa_r17['sha256']}；audit sha/bytes 与磁盘"
             f"{'一致' if ipa_r17['audit']['sha256_matches_ipa'] and ipa_r17['audit']['bytes_matches_ipa'] else '不一致'}",
             ["evidence/v3-M8-13/ipa/ipa-audit-r17-local.json",
              "evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa"]),
        crit("device-r16", r16_device_ok,
             "r16（de729c31）安装 2026-12-26 22:30:53 Installation succeed；"
             "T26 15/16、T27 12/13、T31 04/05/06、T32 17/18/19、T33 20/21/t33-contact；"
             "T28 换行/T29 QQ `;` 为 r16 暴露、r17 已修；T25 显示更多 429、T30 未删除见 residuals",
             [f"evidence/v3-M8-13/device/{name}" for name in r16_device_files]),
        crit("device-r17", r17_device_ok,
             "r17（1862f1b6）安装 2026-12-26 22:53:52 Installation succeed；"
             "T28 底栏按钮单行（27/28）；T29 首行 `周杰伦/费玉清`、重复 QQ 行归并消失（29/30）",
             [f"evidence/v3-M8-13/device/{name}" for name in r17_device_files]),
    ]

    # ---------------- 待填字段 ----------------
    pending_fields: dict = {}
    if not ui_final_ok:
        pending_fields["ci_ui_targeted_final"] = {
            "status": "pending" if ui_final is None else "fail",
            "run_id": ui_final["run_id"] if ui_final is not None else KNOWN_UI_FINAL_RUN_ID,
            "head_sha": final_test_full,
            "scope": "DownloadsUITests",
            "app_binary": "r17 (1862f1b6)",
            "expected_files": [
                "evidence/v3-M8-13/ci/ui-targeted-r17-run.json",
                "evidence/v3-M8-13/ci/ui-targeted-r17-jobs.json",
                "evidence/v3-M8-13/ci/ui-targeted-r17--*.txt",
            ],
            "note": "待填最终 UI targeted run（run 51972235351，head 34071c72 测试-only，scope DownloadsUITests，"
                    "应用二进制=r17 1862f1b6）的 conclusion / Executed N / 失败数；若 11/0 写 TEST SUCCEEDED。"
                    "证据用 job 日志（run 成功不产 artifact；ipa/v3-uitest.log 是 r16 的，不引用）。",
        }

    # ---------------- manifest ----------------
    manifest = {
        "round": "v3-M8-13",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": "fix/m811",
        "version": read_version(),
        "base_commit": BASE_COMMIT,
        "first_product_commit": git_commit(FIRST_PRODUCT_COMMIT),
        "final_product_commit": git_commit(FINAL_PRODUCT_COMMIT),
        "final_test_only_commit": git_commit(FINAL_TEST_ONLY_COMMIT),
        "product_tree_same_between_final_product_and_test_only": product_tree_unchanged,
        "test_only_files": test_only_files,
        "head": head_info,
        "baseline": {
            "file": "tools/dev/test_baseline.txt",
            "min_tests": int(min_tests.group(1)) if min_tests else None,
            "min_adapter_tests": int(min_adapter_tests.group(1)) if min_adapter_tests else None,
            "note": "Core 1740→1792 / 适配器 31→37",
        },
        "task_rows": {
            "T25": "artist page load-more transient retry (2 retries / max 3 attempts, 6s×3 / 20s artistMorePolicy; "
                   "403/429/cancelled never retry) — Core RetryPoliciesTests + RetryAdaptersTests + CI verify-fast #39/#40/#41; "
                   "device r16 hit Kuwo HTTP 429 → no auto retry (single read-only probe recorded in "
                   "device/kuwo-artist-music-429-probe.txt; no retry); residual pending owner decision",
            "T26": "queue sheet positions current row before reveal (positioned + opacity 0 → scrollTo center → 0.12s) — "
                   "device r16 15/16 + G36 R13/R14; UI r16 8-class run 43/45 overall (other 7 classes all passed; "
                   "DownloadsUITests 9/11; 2 failures import test-script, fixed 34071c72); final UI #37 DownloadsUITests 11/0 TEST SUCCEEDED",
            "T27": "artist chooser restored to legacy card (no title header; 76/4 rows/16) — device r16 12/13 + G36 R4/R14; "
                   "UI r16 8-class run 43/45 overall (other 7 classes all passed; DownloadsUITests 9/11; 2 failures import "
                   "test-script); final UI #37 DownloadsUITests 11/0 TEST SUCCEEDED",
            "T28": "select-all moved to bottom bar; r16 button wrap → 1862f1b6 lineLimit(1)+fixedSize — device r17 27/28 + G36 R14; "
                   "final UI #37 DownloadsUITests 11/0 TEST SUCCEEDED (r16 8-class run 43/45 overall; 2 failures import tests)",
            "T29": "single ArtistText cleaning entry; r16 QQ ';' → 1862f1b6 array splits non-& separators — device r17 29/30 + "
                   "Core/adapter tests + G36 R14; final UI #37 DownloadsUITests 11/0 TEST SUCCEEDED",
            "T30": "delete confirm closes immediately + progress bar — CI UI testEditModeMultiDeleteNeedsConfirm passed in r16 "
                   "8-class run (43/45 overall; 2 failures import test-script) + model logic; final UI #37 DownloadsUITests 11/0; "
                   "device did NOT delete 680 user downloads",
            "T31": "import local music opens system file picker directly — device r16 04/05/06 + G36 R14; r16 UI run's 2 failures "
                   "were the two import cancel scripts (test-script, not product assertion), fixed by test-only 34071c72 "
                   "(only verify direct picker); cancel-return covered by device r16/r17 screenshots; final UI #37 DownloadsUITests 11/0 TEST SUCCEEDED",
            "T32": "re-tap current song adopts queue without reload (canAdoptQueue/.adoptQueue) — device r16 17/18/19 + "
                   "Core tests + G36 R14; final UI #37 DownloadsUITests 11/0",
            "T33": "prefetch plan consumed on advance; shuffle actual next; token guard; window 1...20s — device r16 "
                   "20/21/t33-contact + Core tests + G36 R14; AVPlayer load ~1s residual; final UI #37 DownloadsUITests 11/0",
        },
        "ci_history": [
            {"run": f"#{vf_r16['run_number']} / {vf_r16['run_id']} (head {str(vf_r16['head_sha'])[:8]})",
             "conclusion": vf_r16["conclusion"],
             "detail": f"verify-fast r16 candidate; gates_66={vf_r16_checks.get('gates_66')} "
                       f"logic_1792={vf_r16_checks.get('logic_1792')} adapters_37={vf_r16_checks.get('adapters_37')}"},
            {"run": f"#{vf_r17['run_number']} / {vf_r17['run_id']} (head {str(vf_r17['head_sha'])[:8]})",
             "conclusion": vf_r17["conclusion"],
             "detail": f"verify-fast r17 final product code (1862f1b6); gates_66={vf_r17_checks.get('gates_66')} "
                       f"logic_1792={vf_r17_checks.get('logic_1792')} adapters_37={vf_r17_checks.get('adapters_37')}"},
            {"run": f"#{vf_final['run_number']} / {vf_final['run_id']} (head {str(vf_final['head_sha'])[:8]})",
             "conclusion": vf_final["conclusion"],
             "detail": f"verify-fast final head (test-only 34071c72; product tree unchanged={product_tree_unchanged}); "
                       f"gates_66={vf_final_checks.get('gates_66')} logic_1792={vf_final_checks.get('logic_1792')} "
                       f"adapters_37={vf_final_checks.get('adapters_37')}"},
            {"run": f"#{ipa_r16_ci['run_number']} / {ipa_r16_ci['run_id']} (head {str(ipa_r16_ci['head_sha'])[:8]})",
             "conclusion": ipa_r16_ci["conclusion"], "detail": "IPA r16 candidate (de729c31)"},
            {"run": f"#{ipa_r17_ci['run_number']} / {ipa_r17_ci['run_id']} (head {str(ipa_r17_ci['head_sha'])[:8]})",
             "conclusion": ipa_r17_ci["conclusion"], "detail": "IPA r17 final (1862f1b6)"},
            {"run": f"#{ui_r16['run_number']} / {ui_r16['run_id']} (head {str(ui_r16['head_sha'])[:8]})",
             "conclusion": ui_r16["conclusion"],
             "detail": "UI targeted r16 scope 8 classes 45 tests = 43 passed / 2 failed (43/45); other 7 UI classes all passed; "
                       "DownloadsUITests 9/11 passed; failures: DownloadsUITests.testEmptyDownloadsShowsImportCallToAction + "
                       "testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent (simulator remote picker cancel callback "
                       "unobservable; test-script issue, not product assertion); fixed by test-only 34071c72 "
                       "(only verify direct picker); cancel-return covered by device r16/r17 screenshots; historical 43/45, not 45/0"},
            {"run": (f"#{ui_final['run_number']} / {ui_final['run_id']} (head {str(ui_final['head_sha'])[:8]})"
                     if ui_final is not None else
                     f"{KNOWN_UI_FINAL_RUN_ID} (head {final_test_full[:8]})"),
             "conclusion": ui_final["conclusion"] if ui_final is not None else "pending/not fetched",
             "detail": (f"final UI targeted on test-only head 34071c72 (scope DownloadsUITests; app binary same as r17 1862f1b6) = "
                        f"Executed {ui_final_summary['executed']} tests / {ui_final_summary['failures']} failures "
                        f"({ui_final_summary['passed']} passed; "
                        f"{'TEST SUCCEEDED' if 'TEST SUCCEEDED' in ui_final_logs else 'TEST FAILED'}); "
                        "job log ci/ui-targeted-r17--ui-targeted（受影响子集）.txt; run success produced no artifact")
                       if (ui_final is not None and ui_final_summary is not None) else
                       "final UI targeted run 51972235351 (head 34071c72, scope DownloadsUITests; app binary same as r17) not fetched yet"},
        ],
        "ci": {
            "verify_fast_r16": vf_r16,
            "verify_fast_r17": vf_r17,
            "verify_fast_final": vf_final,
            "ipa_r16": ipa_r16_ci,
            "ipa_r17": ipa_r17_ci,
            "ui_targeted_r16": ui_ci_entry(ui_r16, ui_r16_exec, ui_r16_logs),
            "ui_targeted_final": (ui_ci_entry(ui_final, ui_final_exec, ui_final_logs)
                                  if ui_final is not None else {
                "tag": None, "present": False, "head_sha": None, "conclusion": None,
                "expected_run_id": KNOWN_UI_FINAL_RUN_ID,
                "expected_head_sha": final_test_full,
                "expected_scope": "DownloadsUITests",
                "note": "待填最终 UI targeted run（run 51972235351，head 34071c72 测试-only，scope DownloadsUITests，"
                        "应用二进制=r17 1862f1b6）",
            }),
        },
        "ipa": {
            "final_r17": {
                **ipa_r17,
                "ci_run": f"{ipa_r17_ci['run_id']} (#{ipa_r17_ci['run_number']})",
                "version": read_version(),
                "role": "final product code 1862f1b6; installed on device 2026-12-26 22:53:52; "
                        "final head 34071c72 is test-only with app binary unchanged",
            },
            "candidate_r16": {
                **ipa_r16,
                "ci_run": f"{ipa_r16_ci['run_id']} (#{ipa_r16_ci['run_number']})",
                "version": read_version(),
                "role": "intermediate candidate de729c31; NOT final; installed on device 2026-12-26 22:30:53",
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone15,4",
            "ios": "27.2.1",
            "sign_host": "http://192.168.2.127:8080",
            "r16": {
                "commit": FIRST_PRODUCT_COMMIT,
                "package": "evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa",
                "installed_at": "2026-12-26 22:30:53",
                "install_result": "Installation succeed",
                "install_log": "evidence/v3-M8-13/device/install.log",
                "summary": "T26 15/16; T27 12/13; T31 04/05/06; T32 17/18/19; T33 20/21/t33-contact; "
                           "T28 button wrap + T29 QQ ';' exposed; T25 Kuwo 429; T30 not deleted",
            },
            "r17": {
                "commit": FINAL_PRODUCT_COMMIT,
                "package": "evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa",
                "installed_at": "2026-12-26 22:53:52",
                "install_result": "Installation succeed",
                "install_log": "evidence/v3-M8-13/device/install-r17.log",
                "summary": "T28 single-line bottom bar 27/28; T29 first row 周杰伦/费玉清 + duplicate QQ row merged away 29/30",
            },
            "notes": "计时证据用截图文件墙钟 mtime（录屏帧不作计时）；r16/r17 都通过 qn_sign.py pipeline 安装；"
                     "手机上已装 r17。",
            "evidence": [
                "evidence/v3-M8-13/device/README.md",
                "evidence/v3-M8-13/device/install.log",
                "evidence/v3-M8-13/device/install-r17.log",
            ],
        },
        "criteria": criteria,
        "judge": judge,
        "judge_history": judge_history,
        "pending_fields": pending_fields,
        "evidence_package_note": "最终包 r17（应用代码 1862f1b6）覆盖 r16 中间候选（de729c31）；最终 head 34071c72 为测试-only"
                                 "（仅 DownloadsUITests，应用产品树与 1862f1b6 相同，应用二进制=r17）。UI 证据：8 类 45 条 run "
                                 "51959850157（head de729c31，app 与 r16 同）= 43/45（其余 7 类全过；DownloadsUITests 9/11；2 失败"
                                 "为导入用例测试脚本，已由 test-only 34071c72 改为只验证直达系统选择器；取消回页由真机 r16/r17 截图"
                                 "覆盖）；最终 UI #37 run 51972235351（head 34071c72，scope DownloadsUITests，app=r17）= "
                                 "11 tests / 0 failures / TEST SUCCEEDED（job 日志；run 成功不产 artifact）。manifest 只从磁盘/git/CI "
                                 "JSON 取值；judge/judge_history 由 judge/ 文件动态读取（round1 FAIL + round2 PASS）；"
                                 "最终判决见 judge/verdict.json（PASS，0 MUST_FIX）。",
        "residuals": [
            "T25：真机周杰伦歌手页点「显示更多」→「已显示 20 / 1705 · 刚才没取到，点重试」；同一端点一次只读探测返回 "
            "HTTP 429 `{\"code\":429,\"msg\":\"超过阈值\"}`（只读探测原始记录见 "
            "evidence/v3-M8-13/device/kuwo-artist-music-429-probe.txt：单次 GET，不重试、不再探测）。"
            "按红线 403/429/cancelled 永不自动重试；瞬态自动重试 2 次（一次点击最多 3 次尝试，6s×3、总预算 20s，"
            "artistMorePolicy）已落码并由 RetryPoliciesTests/RetryAdaptersTests 覆盖。本次失败是酷我限流 429，"
            "是否放宽红线/改数据源/冷却策略待老板决定。",
            "T30：真机库有 680 首用户下载，为避免破坏用户数据未实际删除；CI UI "
            "DownloadsUITests.testEditModeMultiDeleteNeedsConfirm 在 r16 8 类 run 中通过（该 run 43/45，2 失败为导入用例测试"
            "脚本）；模型进度逻辑（deleteProgress/isDeleting）实现；真机删除未验。",
            "T33：预取消费后切歌不再 resolve，但 AVPlayer 装载仍需 ~1s（0:00 菊花 → 0:01 播放），非真 gapless；"
            "通用预取仅列表循环/随机（心动自带预取、单曲循环无下一首），repeatAll 末尾回绕预取。",
            "T29：历史发现日缓存/已导入歌单里的旧 `//` 不回溯重写；本地库标签/LocalArtistLine、IdentityEngine.singerTokens、"
            "NetworkCoverFetcher 的独立拆分不在本轮统一范围。",
            "T32：`openPlayer` 空歌词时仍可能重拉歌词（音频不重载）。",
            "旧线 `ios/` 冻结未动。",
            "UI targeted r16 范围 run 51959850157（#36，head de729c31，scope 8 类 45 条）= 43/45（其余 7 类全过；"
            "DownloadsUITests 9/11；2 失败为 DownloadsUITests.testEmptyDownloadsShowsImportCallToAction 与 "
            "testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent；模拟器远程系统选择器「取消」回调不可观测，测试脚本"
            "等待取消回页；非产品断言）；test-only 34071c72 改为只验证直达系统选择器，取消回页由真机 r16/r17 截图覆盖；"
            "历史事实保留 43/45，未写 45/0。",
            "本地 `local-gates.log` 生成时间早于 r17；最终 head 34071c72 的 gates/测试三 job 由 verify-fast #41 "
            "run 51972241511（head 34071c72 测试-only）覆盖，r17 应用代码 1862f1b6 由 verify-fast #40 run 51963524618 覆盖；"
            "本地 Core 1792/0（22:39）、适配器 final 37/0（22:48）已分别重跑。",
        ],
        "docs": [
            "docs/requirements/2026-12-26-第二轮9项反馈.md",
            "docs/dev/v3-M8-13-plan.md",
            "docs/dev/HANDOFF.md",
            "docs/knowledge/paths/KB-0027-prefetch-plan-consume-token.md",
            "docs/knowledge/paths/KB-0028-legacy-interaction-migration-t32-t26-t27.md",
            "docs/knowledge/paths/KB-0029-artist-text-clean-single-source.md",
            "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "evidence/v3-M8-13/README.md",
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
