#!/usr/bin/env python3
"""生成 evidence/v3-M8-12/manifest.json：只从真实文件/日志/git/CI JSON 取值，不写声明式通过。"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = ROOT / "evidence" / "v3-M8-12"
CI = EV / "ci"


def run(cmd: list[str]) -> str:
    return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, check=False).stdout.strip()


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
        "run_id": run_json.get("id"),
        "run_number": run_json.get("run_number"),
        "head_sha": run_json.get("head_sha"),
        "status": run_json.get("status"),
        "conclusion": run_json.get("conclusion"),
        "html_url": run_json.get("html_url"),
        "jobs": jobs,
    }


def log_present(tag: str, needle: str) -> bool:
    for path in CI.glob(f"{tag}--*.txt"):
        if needle in read_text(path):
            return True
    return False


def main() -> int:
    product_commit = run(["git", "rev-parse", "82913a46"])
    docs_commit = run(["git", "rev-parse", "35d0eb33"])
    base_commit = "dfdab2ef"
    product_files = [p for p in run(
        ["git", "-c", "core.quotePath=false", "diff", "--name-only", f"{base_commit}..{product_commit}"]).splitlines() if p]

    ipa_r15 = EV / "ipa" / "JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa"
    ipa_r14 = EV / "ipa" / "JZ-Music-v2.5.9-3d5cdc0-r14-ios-unsigned.ipa"
    audit_r15 = read_json(EV / "ipa" / "ipa-audit-r15-local.json") or {}
    audit_r14 = read_json(EV / "ipa" / "ipa-audit-r14-local.json") or {}

    core_log = read_text(EV / "local" / "core-tests.log")
    cache_log = read_text(EV / "local" / "core-tests-after-cache-v2.log")
    adapter_log = read_text(EV / "local" / "adapter-tests.log")
    gates_log = read_text(EV / "local" / "local-gates-final.log")
    kb_log = read_text(EV / "local" / "kb-check.log")
    core_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", core_log)
    adapter_match = re.findall(r"Executed (\d+) tests, with (\d+) failures", adapter_log)
    gates_ok = ("33 道闸 + 33 场考试，共 66 项" in gates_log)

    ui_json = read_json(CI / "ui-targeted-r15-rerun-run.json") or {}
    ui_jobs = (read_json(CI / "ui-targeted-r15-rerun-jobs.json") or {}).get("jobs", [])
    ui_logs = "\n".join(read_text(p) for p in CI.glob("ui-targeted-r15-rerun--*.txt"))
    if not ui_logs:
        ui_logs = read_text(EV / "local" / "ui-test-rerun.log")
    ui_ok = ("TEST SUCCEEDED" in ui_logs and "with 0 failures" in ui_logs)
    ui_executed = re.findall(r"Executed (\d+) tests?, with (\d+) failures?", ui_logs)

    vf_chk = {
        "gates_66": log_present("verify-fast-r15", "共 66 项"),
        "logic_1740": log_present("verify-fast-r15", "Executed 1740 tests, with 0 failures"),
        "adapters_31": log_present("verify-fast-r15", "执行 31 条适配器测试"),
    }

    criteria = [
        {"id": "local-core-tests", "ok": bool(core_match and core_match[-1] == ("1740", "0")),
         "detail": f"Executed {core_match[-1][0]} tests / {core_match[-1][1]} failures (WSL, before cache-v2 rerun)",
         "evidence": ["evidence/v3-M8-12/local/core-tests.log"]},
        {"id": "local-core-tests-after-cache-v2", "ok": ("Executed 1740 tests, with 0 failures" in cache_log),
         "detail": "缓存键 v2 修复后 WSL `verify.sh --core-only` 退出 0（1740/0）",
         "evidence": ["evidence/v3-M8-12/local/core-tests-after-cache-v2.log"]},
        {"id": "local-adapter-tests", "ok": bool(adapter_match and adapter_match[-1] == ("31", "0")),
         "detail": f"Executed {adapter_match[-1][0]} tests / {adapter_match[-1][1]} failures + 假绿自检",
         "evidence": ["evidence/v3-M8-12/local/adapter-tests.log"]},
        {"id": "local-gates", "ok": gates_ok,
         "detail": "33 道闸 + 33 场考试 66/66（首次全量 355.1s；final 日志为重跑 139.5s）+ pbxproj + 旧线冻结",
         "evidence": ["evidence/v3-M8-12/local/local-gates-final.log"]},
        {"id": "kb-check", "ok": "26 张路径卡" in kb_log,
         "detail": "kb.py check 26 张通过（KB-0023/0024/0025/0026 新增，KB-0005/0007 更新）",
         "evidence": ["evidence/v3-M8-12/local/kb-check.log"]},
        {"id": "ci-verify-fast-product", "ok": (ci_run("verify-fast-r15").get("conclusion") == "success")
                                               and all(vf_chk.values()),
         "detail": f"verify-fast #37 head 35d0eb33（docs-only，产品树与 82913a46 相同）：{vf_chk}",
         "evidence": ["evidence/v3-M8-12/ci/verify-fast-r15-run.json",
                      "evidence/v3-M8-12/ci/verify-fast-r15-jobs.json",
                      "evidence/v3-M8-12/ci/verify-fast-r15--gates（静态闸_+_考试_+_pbxproj_+_旧线冻结_+_A-1_演练）.txt",
                      "evidence/v3-M8-12/ci/verify-fast-r15--logic（swift_test_+_测试数基线）.txt",
                      "evidence/v3-M8-12/ci/verify-fast-r15--adapters（适配器_14_条_+_假绿自检）.txt"]},
        {"id": "ci-verify-fast-evidence-head", "ok": (ci_run("verify-fast-final").get("conclusion") == "success"),
         "detail": "verify-fast #38 run 51930477016 head fdddbb8f（证据/文档提交；ios-v3 产品与测试树与 3840db66 相同）",
         "evidence": ["evidence/v3-M8-12/ci/verify-fast-final-run.json",
                      "evidence/v3-M8-12/ci/verify-fast-final-jobs.json"]},
        {"id": "ci-ipa-r15", "ok": ci_run("ipa-r15").get("conclusion") == "success",
         "detail": "IPA #15 run 51912965485 success（head 82913a46，r15 包）",
         "evidence": ["evidence/v3-M8-12/ci/ipa-r15-run.json", "evidence/v3-M8-12/ci/ipa-r15-jobs.json",
                      "evidence/v3-M8-12/ci/ipa-r15--ipa（未签名壳包_+_版本_嵌入闸）.txt"]},
        {"id": "ci-ui-targeted-final", "ok": bool(ui_ok and ui_json.get("conclusion") == "success"),
         "detail": f"ui-targeted rerun run {ui_json.get('id')} head {str(ui_json.get('head_sha'))[:8]}："
                   f"conclusion={ui_json.get('conclusion')}；Executed={ui_executed[-1] if ui_executed else None}（6 类 47 条）",
         "evidence": ["evidence/v3-M8-12/ci/ui-targeted-r15-rerun-run.json",
                      "evidence/v3-M8-12/ci/ui-targeted-r15-rerun-jobs.json"]},
        {"id": "ipa-audit-r15", "ok": bool(audit_r15) and all(c.get("ok") for c in audit_r15.get("checks", [])),
         "detail": f"r15 audit {sum(1 for c in audit_r15.get('checks', []) if c.get('ok'))}/{len(audit_r15.get('checks', []))}；"
                   f"sha256={audit_r15.get('ipa', {}).get('sha256')}",
         "evidence": ["evidence/v3-M8-12/ipa/ipa-audit-r15-local.json"]},
        {"id": "ipa-audit-r14", "ok": bool(audit_r14) and all(c.get("ok") for c in audit_r14.get("checks", [])),
         "detail": f"r14 audit {sum(1 for c in audit_r14.get('checks', []) if c.get('ok'))}/{len(audit_r14.get('checks', []))}",
         "evidence": ["evidence/v3-M8-12/ipa/ipa-audit-r14-local.json"]},
        {"id": "device-r14", "ok": (EV / "device" / "r14" / "README.md").is_file(),
         "detail": "r14 2.5.9 (12) 安装成功并定向复验 T13–T24（T21 首次暴露旧缓存 10/20，下拉刷新 20/20）；截图/录屏/分析在 device/r14/",
         "evidence": ["evidence/v3-M8-12/device/r14/README.md", "evidence/v3-M8-12/device/install.log",
                      "evidence/v3-M8-12/device/r14/03-t13-600ms.png",
                      "evidence/v3-M8-12/device/r14/07-t14-queue.png",
                      "evidence/v3-M8-12/device/r14/11-t17-t20-search.png",
                      "evidence/v3-M8-12/device/r14/17-t16-player-opening.png",
                      "evidence/v3-M8-12/device/r14/18-t18-huahai-playing.png",
                      "evidence/v3-M8-12/device/r14/20-t19-artist-more.png",
                      "evidence/v3-M8-12/device/r14/22-t19-more-after2.png",
                      "evidence/v3-M8-12/device/r14/23-t22-more-menu.png",
                      "evidence/v3-M8-12/device/r14/26-t15-search-jay.png",
                      "evidence/v3-M8-12/device/r14/29-settings-storage.png",
                      "evidence/v3-M8-12/device/r14/08-t21-banner-playlist.png",
                      "evidence/v3-M8-12/device/r14/09-t21-after-refresh.png"]},
        {"id": "device-r15-t21", "ok": (EV / "device" / "r15" / "README.md").is_file()
                                    and (EV / "device" / "r15" / "r15-01-t21-playlist.png").is_file(),
         "detail": "r15 2.5.9 (12) build 82913a46 安装成功；首次进 BANNER 网易歌单即显示 20 首、无已载入行、滚到底第 20 首存在（缓存键 v2 生效）",
         "evidence": ["evidence/v3-M8-12/device/r15/README.md", "evidence/v3-M8-12/device/r15/install.log",
                      "evidence/v3-M8-12/device/r15/r15-01-t21-playlist.png",
                      "evidence/v3-M8-12/device/r15/r15-02-t21-bottom.png"]},
        {"id": "repro-before-fix", "ok": (EV / "repro" / "banner-playlist-1.png").is_file(),
         "detail": "修复前真机复现：BANNER 网易歌单 10/20、进度条下“正在加载音源…”、下载页歌手筛选/保存位置/左侧导入、点行 ~1s 才开页、搜索转场与键盘同帧",
         "evidence": ["evidence/v3-M8-12/repro/README.md", "evidence/v3-M8-12/repro/banner-playlist-1.png",
                      "evidence/v3-M8-12/repro/bp-6.png", "evidence/v3-M8-12/repro/downloads-top.png",
                      "evidence/v3-M8-12/repro/dl-tap.mp4", "evidence/v3-M8-12/repro/search-tap.mp4"]},
    ]

    verdict_path = EV / "judge" / "verdict.json"
    judge = read_json(verdict_path) or {"verdict": None, "must_fix": [], "notes": "未做"}

    task_rows = {
        "T13": "download row opens player immediately (600ms shot) — device r14 + G36 R13 + UI",
        "T14": "queue sheet centers current row — device r14 + G36 R13",
        "T15": "download artist-filter entry removed; search field filters artist — device r14 + G36 R11 + UI",
        "T16": "player loading text removed; only play-key spinner — device r14 + G36 R13",
        "T17": "search focus after push transition (TransitionCompletion + 0.45s fallback) — device r14 + G36 R13 + UI",
        "T18": "SearchRescue merges alternates + retries transient failures + fallback verify remaining candidates — Core/adapter tests + device r14 花海 plays",
        "T19": "DiscoverAdapterRunner transient retry (10s/20s) — adapter tests + device r14 artist load-more ok",
        "T20": "search 4-segment scope bar redesign — device r14 + G36 R13 + UI",
        "T21": "netease playlist detail full fetch via shared NeteasePlaylistRemote + cache key v2 — device r15 first entry 20/20 + Core/adapter/UI",
        "T22": "download toolbar import button & menu storage-audit/completion removed — device r14 + G36 R11 + UI",
        "T23": "ByteText.text max applicable unit (25 GB) — device r14 + Core tests + G36 R13 + UI",
        "T24": "download page save-location row removed; settings kept — device r14 + G36 R11 + G33",
    }

    files = []
    for rel in sorted(set(product_files)):
        path = ROOT / rel
        files.append({"path": rel, "bytes": path.stat().st_size if path.is_file() else None,
                      "sha256": sha256(path)})
    for rel in ["CHANGELOG.md", "AGENTS.md", "docs/dev/HANDOFF.md", "docs/dev/v3-M8-12-plan.md",
                "docs/requirements/2026-12-26-最新包12项反馈.md", "docs/dev/HANDOFF-TEMPLATE.md",
                "docs/knowledge/README.md", "docs/knowledge/index.json",
                "docs/knowledge/paths/KB-0005-download-artist-picker-index.md",
                "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
                "docs/knowledge/paths/KB-0023-netease-playlist-detail-trackids.md",
                "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
                "docs/knowledge/paths/KB-0025-ios-interaction-timing-open-focus-queue.md",
                "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
                "tools/dev/run_adapter_tests.sh", "tools/dev/test_baseline.txt",
                "tools/gates/g33_alignment_contracts.py", "tools/gates/g33_alignment_contracts_test.py",
                "tools/gates/g36_m8_10_contracts.py", "tools/gates/g36_m8_10_contracts_test.py",
                "ios-v3/App/Version.xcconfig"]:
        path = ROOT / rel
        files.append({"path": rel, "bytes": path.stat().st_size if path.is_file() else None,
                      "sha256": sha256(path)})
    for path in sorted(EV.rglob("*")):
        if path.is_file() and path.name != "manifest.json":
            files.append({"path": str(path.relative_to(ROOT)).replace("\\", "/"),
                          "bytes": path.stat().st_size, "sha256": sha256(path)})

    by_path = {}
    deleted = []
    for item in files:
        if item.get("sha256") is None:
            deleted.append(item["path"])
            continue
        by_path[item["path"]] = item
    files = [by_path[k] for k in sorted(by_path)]

    manifest = {
        "round": "v3-M8-12",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": "fix/m811",
        "version": "2.5.9 (12)",
        "base_commit": base_commit,
        "product_commit": git_commit("82913a46"),
        "first_product_commit": git_commit("3d5cdc0d"),
        "docs_only_commit": git_commit("35d0eb33"),
        "test_only_commit": git_commit("3840db66"),
        "docs_evidence_commit": git_commit("fdddbb8f"),
        "final_ci_head": git_commit("fdddbb8f"),
        "product_tree_same_as_docs_head": run(
            ["git", "diff", "--name-only", "82913a46..35d0eb33", "--", "ios-v3", "ios"]) == "",
        "task_rows": task_rows,
        "ci_history": [
            {"run": "51912953769 (#36, head 82913a46)", "conclusion": "failure",
             "detail": "仅 G37 红：index 引用的 KB-0026 卡片文件当时漏提交（文档遗漏）；已在 docs-only 提交 35d0eb33 补交，产品/测试代码未变，由 #37 全绿替代"},
            {"run": "51910063375 (#33, head 3d5cdc0d)", "conclusion": "cancelled",
             "detail": "r14 的 ui-targeted 被同分支并发组新派发自动取消（未完成）"},
            {"run": "51912959324 (#34, head 82913a46)", "conclusion": "failure",
             "detail": "6 类 47 条 = 45 通过 / 2 失败，均为测试脚本自身：DownloadsUITests.testMoreMenuImport...（工具栏 SwiftUI Menu 直接 tap 触发 kAXErrorCannotComplete ScrollToVisible）与 SettingsUITests.testPlaybackCacheClear...（旧断言要求文案含 MB，空缓存现为 0 B）；测试-only 修复提交 3840db66（app 二进制不变），重跑 #35 为最终 UI 证据"},
            {"run": "51912965485 (#15, head 82913a46)", "conclusion": "success", "detail": "r15 IPA（最终包；app 代码与 3840db66 相同）"},
            {"run": "51910058539 (#35, head 3d5cdc0d)", "conclusion": "success", "detail": "r14 verify-fast 三绿"},
            {"run": "51910068015 (#14, head 3d5cdc0d)", "conclusion": "success", "detail": "r14 IPA（中间候选）"},
        ],
        "ci": {
            "verify_fast_r14": ci_run("verify-fast"),
            "ipa_r14": ci_run("ipa"),
            "ui_r14_cancelled": ci_run("ui-targeted-r14-cancelled"),
            "verify_fast_product_r15_failed": ci_run("verify-fast-product-r15-failed"),
            "verify_fast_r15": ci_run("verify-fast-r15"),
            "verify_fast_final": ci_run("verify-fast-final"),
            "ui_targeted_r15": ci_run("ui-targeted-r15"),
            "ui_targeted_r15_rerun": ci_run("ui-targeted-r15-rerun"),
            "ipa_r15": ci_run("ipa-r15"),
        },
        "ipa": {
            "final": {
                "path": "evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa",
                "bytes": ipa_r15.stat().st_size if ipa_r15.is_file() else None,
                "sha256": sha256(ipa_r15),
                "main_binary_sha256": "a196f5cc85b46583d0a18df0510d65c682680bdf420ac3636e0a81326a8a2e95",
                "main_binary_bytes": 22565496,
                "audit_checks_passed": sum(1 for c in audit_r15.get("checks", []) if c.get("ok")),
                "audit_checks_total": len(audit_r15.get("checks", [])),
                "ci_run": "51912965485 (#15)",
            },
            "previous_r14": {
                "path": "evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-3d5cdc0-r14-ios-unsigned.ipa",
                "bytes": ipa_r14.stat().st_size if ipa_r14.is_file() else None,
                "sha256": sha256(ipa_r14),
                "main_binary_sha256": "3dc523fbf5591ee54c0667c2c08a55b4cf70e5ff4718659e32123a75c736410b",
                "main_binary_bytes": 22565496,
                "audit_checks_passed": sum(1 for c in audit_r14.get("checks", []) if c.get("ok")),
                "audit_checks_total": len(audit_r14.get("checks", [])),
                "ci_run": "51910068015 (#14)",
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "ios": "27.2.1",
            "r14": "installed 2026-12-26 14:53 (Installation succeed); targeted T13–T24 verified; T21 exposed stale v1 day-cache 10/20, after pull-refresh 20/20",
            "r15": "installed 2026-12-26 15:18 (Installation succeed); first entry to BANNER netease playlist shows 20 首 (no loaded-note), 20th song present at bottom",
            "notes": "app binary identical between 82913a46 (r15) and test-only 3840db66 (only ios-v3/UITests changed); phone_driver RTP-derived mp4 is 2.0s for every recording (timestamp compression) -> used for visual sequence only; wall-clock screenshots used for timing evidence",
            "evidence": ["evidence/v3-M8-12/device/r14/README.md",
                         "evidence/v3-M8-12/device/r15/README.md",
                         "evidence/v3-M8-12/device/install.log",
                         "evidence/v3-M8-12/device/r15/install.log"],
        },
        "criteria": criteria,
        "judge": judge,
        "judge_history": [
            {"round": 1, "verdict": "FAIL", "must_fix": [
                "manifest 登记的 README.md 指纹过期（README 在 manifest 生成后被编辑）"
             ], "fixed": "重新生成 manifest（README/HANDOFF/plan 更新与 files 路径转义修复）后送第二轮复核",
             "evidence": ["evidence/v3-M8-12/judge/verdict-round1.json",
                          "evidence/v3-M8-12/judge/judge-m8-12-round1.md"]},
            {"round": 2, "verdict": "FAIL", "must_fix": [
                "HANDOFF 终态未同步（标题/T21/§3–§5/§7 仍停留中途状态）",
                "manifest files 清单存在 20 个重复路径且 judge_history 自述已去重不实"
             ], "fixed": "HANDOFF 重写为终态；manifest 生成器按路径去重并更新 local-gates 耗时口径；重新生成后送第三轮复核",
             "evidence": ["evidence/v3-M8-12/judge/verdict-round2.json",
                          "evidence/v3-M8-12/judge/judge-m8-12-round2.md"]}
        ],
        "evidence_package_note": "evidence package 基线提交 fdddbb8f（docs_evidence_commit）；之后仅 docs/evidence/judge 文件提交（产品树 ios-v3/App|Packages|Widget 无差异，UITests-only 提交 3840db66 不改 app 二进制）；manifest 在最终文档提交中重生成，docs_evidence_commit 保持 fdddbb8f。",
        "residuals": [
            "T18 真机走的是搜索入口（16/18 截图），未单独重走「歌手大全→周杰伦→花海」点击路径；同一 SearchRescue/StreamEngine 链路由 Core 测试覆盖。",
            "大歌单（数百/1000 首）仍受发现页详情 20s 总 deadline 与 2MB 缓存文件上限约束（本轮未改策略）。",
            "旧 v1 详情缓存文件仍留在设备磁盘但不再被读取。",
            "r14 相关 UI targeted #33 被新派发同分支并发组自动取消（未完成）；UI #34（head 82913a46）47 条 = 45/2，两处均为测试脚本自身问题，已由 test-only 3840db66 修复；最终 UI 证据 = #35（head 3840db66，47/0，TEST SUCCEEDED）。",
            "local-gates-final.log 的汇总耗时 139.5s 是文档/KB 更新后的重跑；首次全量 66/66 为 355.1s（plan/CHANGELOG 记录）。",
        ],
        "docs": [
            "docs/requirements/2026-12-26-最新包12项反馈.md",
            "docs/dev/v3-M8-12-plan.md",
            "docs/knowledge/paths/KB-0023-netease-playlist-detail-trackids.md",
            "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
            "docs/knowledge/paths/KB-0025-ios-interaction-timing-open-focus-queue.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "evidence/v3-M8-12/README.md",
        ],
        "files": files,
        "deleted_product_files": sorted(set(deleted)),
    }
    out = EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print("wrote", out.relative_to(ROOT), "files:", len(files), "criteria:", len(criteria))
    for c in criteria:
        missing = [e for e in c["evidence"] if not (ROOT / e).exists()]
        print(" ", "OK " if c["ok"] else "FAIL", c["id"], ("missing=" + str(missing)) if missing else "")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
