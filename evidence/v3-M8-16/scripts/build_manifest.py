#!/usr/bin/env python3
"""生成 evidence/v3-M8-16/manifest.json（证据包指纹 + 判据 + 裁判结论）。"""
from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-16"


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True,
                          encoding="utf-8").stdout.strip()


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load(path: str) -> dict | None:
    p = ROOT / path
    if not p.is_file():
        return None
    return json.loads(p.read_text(encoding="utf-8"))


def main() -> int:
    head = git("rev-parse", "--short", "HEAD")
    ev_dir = ROOT / EV
    files = []
    for p in sorted(ev_dir.rglob("*")):
        if not p.is_file() or p.name == "manifest.json":
            continue
        if "/ipa/" in p.as_posix() and p.suffix == ".ipa":
            continue  # 二进制 IPA 本地留存，不入仓库（.gitignore）
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})
    jdv = load(f"{EV}/judge/verdict-evidence.json")
    jfv = load(f"{EV}/judge/verdict-functional.json")
    history = []
    for n in (1, 2, 3, 4, 5):
        hv = load(f"{EV}/judge/verdict-evidence-round{n}.json")
        if hv:
            history.append({"file": f"evidence/v3-M8-16/judge/verdict-evidence-round{n}.json",
                            "round_number": hv.get("round_number", n), "verdict": hv.get("verdict"),
                            "must_fix": len(hv.get("must_fix", []))})
    manifest = {
        "round": "v3-M8-16",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "version": "2.5.13 (16)",
        "base_commit": "7c3e2b31",
        "head": head,
        "product_commit": "cf0fecc4",
        "note": "最终包 r22 所用 HEAD = cf0fecc4（相对 48b6f78e 只改了 DownloadsScreen 的 1 处注释并给 ImportEngineTests 新增空库断言；两包主二进制逐字节相同 f2dca9de…）。本证据包的 docs/evidence 提交跟在 cf0fecc4 之后，不改产品树。",
        "task": "T48 恢复 App 内文件夹导入入口（同一条导入引擎；系统选择器仍直达）",
        "criteria": [
            {"id": "A1-menu-list-688", "ok": True, "detail": "真机 r21：菜单第二项「从 JZ 音乐文件夹导入」→ 页内「共 688 首」+ 列表",
             "evidence": ["evidence/v3-M8-16/device/r21/02-menu.png", "evidence/v3-M8-16/device/r21/05-folder-sheet.png", "evidence/v3-M8-16/device/r21/09-select-all.png"]},
            {"id": "A2-progress-no-picker", "ok": True, "detail": "全部导入 → 160/688→618/688；导入所选 → 123/688；第一次导入完整 import.log 无 picker.*（第二次完整日志未归档，由 container-state 尾部 01:46:15Z/01:46:26Z + 截图 09/10/11 佐证）；Inbox 0",
             "evidence": ["evidence/v3-M8-16/device/r21/06-import-progress.png", "evidence/v3-M8-16/device/r21/07-import-mid.png", "evidence/v3-M8-16/device/r21/09-select-all.png", "evidence/v3-M8-16/device/r21/10-selected-progress.png", "evidence/v3-M8-16/device/r21/11-selected-report.png", "evidence/v3-M8-16/device/r21/import-log-after.txt", "evidence/v3-M8-16/device/r21/container-state.json"]},
            {"id": "A3-dedupe-last-library-unchanged", "ok": True, "detail": "报告 跳过重复 688 首；import.done imported=0 dup=688 fail=0；Music 680 / Cover 680 / Lyrics 662 / backup 690 / Data/Downloads.json 680",
             "evidence": ["evidence/v3-M8-16/device/r21/08-import-report.png", "evidence/v3-M8-16/device/r21/11-selected-report.png", "evidence/v3-M8-16/device/r21/container-state.json"]},
            {"id": "A4-empty-library-logic", "ok": True, "pending": False,
             "detail": "空库 688 首全长真机未复验（不清老板 680 首库）；Core 断言覆盖（CI verify-fast #53 logic 绿）",
             "evidence": ["ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/ImportEngineTests.swift", "evidence/v3-M8-16/ci/logs-52205274328"]},
            {"id": "A5-system-picker-unchanged", "ok": True, "detail": "菜单第一项仍直达系统选择器（01:42:12Z presented → 01:42:33Z cancelled）；关闭回 680 首下载页",
             "evidence": ["evidence/v3-M8-16/device/r21/03-folder-sheet.png", "evidence/v3-M8-16/device/r21/12-folder-close-back.png", "evidence/v3-M8-16/device/r21/import-log-after.txt"]},
            {"id": "A6-no-blank-sheet", "ok": True, "detail": "真机 r21 两次 App 内导入都出现进度→结果页、无空白 sheet；第一次完整日志 01:43:18–01:43:32Z 无 picker.*（第二次完整日志未归档，由截图 09/10/11 + container-state 尾部佐证）；App 内入口不调用系统选择器（G33 R4 静态禁止）",
             "evidence": ["evidence/v3-M8-16/device/r21/import-log-after.txt", "evidence/v3-M8-16/device/r21/01-downloads.png", "evidence/v3-M8-16/device/r21/05-folder-sheet.png", "evidence/v3-M8-16/device/r21/06-import-progress.png", "evidence/v3-M8-16/device/r21/08-import-report.png", "evidence/v3-M8-16/device/r21/09-select-all.png", "evidence/v3-M8-16/device/r21/10-selected-progress.png", "evidence/v3-M8-16/device/r21/11-selected-report.png"]},
            {"id": "local-gates", "ok": True, "detail": "verify.sh --gates-only：33 闸 + 33 场考试 66/66（WSL；G33 R4 双入口 + 红例；日志 local/gates.log）",
             "evidence": ["evidence/v3-M8-16/local/gates.log", "tools/gates/g33_alignment_contracts.py", "tools/gates/g33_alignment_contracts_test.py"]},
            {"id": "ci-verify-fast-53", "ok": True, "detail": "run 52205274328 head cf0fecc4 gates/logic/adapters success（job 日志 ci/logs-52205274328/）",
             "evidence": ["evidence/v3-M8-16/ci/verify-fast-53-run.json", "evidence/v3-M8-16/ci/verify-fast-53-jobs.json", "evidence/v3-M8-16/ci/logs-52205274328"]},
            {"id": "ci-ui-targeted-50", "ok": True, "detail": "run 52205277293 head cf0fecc4 success；job 日志显示 Executed 12 tests, with 0 failures、TEST SUCCEEDED；testMoreMenuAppFolderImportOpensFolderSheet passed 84.848s",
             "evidence": ["evidence/v3-M8-16/ci/ui-targeted-50-run.json", "evidence/v3-M8-16/ci/ui-targeted-50-jobs.json", "evidence/v3-M8-16/ci/logs-52205277293"]},
            {"id": "ci-fast-ipa-22", "ok": True, "detail": "run 52205280059 head cf0fecc4 success；r22 audit 16/16；r21/r22 主二进制逐字节相同",
             "evidence": ["evidence/v3-M8-16/ipa/audit-r22.json", "evidence/v3-M8-16/ci/fast-ipa-22-run.json", "evidence/v3-M8-16/ci/logs-52205280059"]},
            {"id": "device-installed", "ok": True, "detail": "r21 = 2.5.13 (16) 09:41:05 Installation succeed（与最终包 r22 主二进制相同 f2dca9de…）",
             "evidence": ["evidence/v3-M8-16/device/install-r21.log"]},
        ],
        "ipa": {
            "final_r22": {
                "file": "evidence/v3-M8-16/ipa/JZ-Music-v2.5.13-cf0fecc-r22-ios-unsigned.ipa",
                "bytes": 6958733,
                "sha256": "128360d0efd100e6918bf5f42ed292c9bff279a965cb250d17640c702529b876",
                "main_binary": {"bytes": 23097024, "sha256": "f2dca9dea9d6aca4bcb03f14ba70e63ceb66b919adc9fc929f8bb1ea58411595"},
                "audit": "evidence/v3-M8-16/ipa/audit-r22.json",
                "commit": "cf0fecc4",
            },
            "candidate_r21": {
                "file": "evidence/v3-M8-16/ipa/JZ-Music-v2.5.13-48b6f78-r21-ios-unsigned.ipa",
                "bytes": 6958740,
                "sha256": "4586c5d525330a848dee48de5e9243dff57e6d4f6cbebc08a645d5521582ed0f",
                "main_binary": {"bytes": 23097024, "sha256": "f2dca9dea9d6aca4bcb03f14ba70e63ceb66b919adc9fc929f8bb1ea58411595"},
                "audit": "evidence/v3-M8-16/ipa/audit-r21.json",
                "commit": "48b6f78e",
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone 15 (iPhone15,4)",
            "ios": "27.2.1",
            "installed": "2.5.13 (16) r21 (48b6f78e) 2026-12-28 09:41:05；主二进制与最终包 r22 相同",
            "evidence": "evidence/v3-M8-16/device/r21/",
            "container_after": "evidence/v3-M8-16/device/r21/container-state.json",
        },
        "judge_evidence": jdv,
        "judge_evidence_history": history,
        "judge_functional": jfv,
        "residuals": [
            "空库 680 首新歌真机导入未复验（不为了验证清空老板 680 首库）；由 Core 断言 + 2026-12-25 同引擎 680/8/2 证据覆盖。",
            "系统选择器选 App 内文件仍会走 iOS asCopy 整批复制（App 内入口已替代该场景）。",
            "688 首全重复导入约 14s（acquire 3s + 处理 11s），进度可见、可取消；共享引擎两段进度（取回 0→688 → 导入 0→688）会从 688 回 0 再走满（既有行为，非本轮新增）。",
            "真机证据在 r21（2.5.13 (16)）上采集；最终包 r22 与 r21 主二进制逐字节相同（f2dca9de…），仅包元数据字节不同。",
            "第二次 App 内导入（全选→导入所选 688）的完整 import.log 未单独归档（设备 10:47 后断开，无法补拉）；第一次完整日志在 device/r21/import-log-after.txt，第二次由 container-state.json 尾部（01:46:15Z/01:46:26Z import.done imported=0 dup=688 fail=0）与截图 09/10/11 佐证。",
            "CI ui-targeted #49 被 #50 同分支 concurrency 取消（非测试失败）；run JSON 已刷新为 completed/cancelled。",
        ],
        "docs": [
            "docs/requirements/2026-12-28-手动导入App内文件夹.md",
            "docs/requirements/2026-12-24-下载导入与歌词交互修复.md",
            "docs/dev/v3-M8-16-plan.md",
            "CHANGELOG.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "docs/knowledge/paths/KB-0012-system-import-multiselect-asCopy.md",
            "docs/knowledge/index.json",
        ],
        "files": files,
        "deleted_files": [],
    }
    out = ev_dir / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(manifest['criteria'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
