#!/usr/bin/env python3
"""重建 evidence/v3-M8-21/manifest.json（M8-21，最终候选 r34 = 2.5.21 (28)）。

只读：读取 git 状态、evidence 文件指纹、CI 归档、判决（若已生成）与交付记录（若已生成）。
用法：python evidence/v3-M8-21/scripts/build_manifest.py
"""
from __future__ import annotations

import hashlib
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-21"
IPA = f"{EV}/ipa/JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa"
PRODUCT = "4ce077c8"
PRIOR_PRODUCT = ["cb23c00b", "891a33f2", "78521f5e", "e1241f1b", "c2712b01", "36b1613e"]


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load(path: str, default=None):
    p = ROOT / path
    if not p.exists():
        return default
    return json.loads(p.read_text(encoding="utf-8"))


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()


def main() -> int:
    ipa = ROOT / IPA
    assert ipa.exists(), f"缺 IPA：{IPA}"
    ipa_bytes = ipa.stat().st_size
    ipa_sha = sha(ipa)
    audit = load(f"{EV}/ipa/audit-ipa-r34.json")
    assert audit and audit.get("ok") and all(c["ok"] for c in audit["checks"]), "ipa audit 未全绿"
    assert audit["ipa"]["sha256"] == ipa_sha, "audit sha 与 IPA 不一致"

    files = []
    for p in sorted((ROOT / EV).rglob("*")):
        if not p.is_file() or "__pycache__" in p.parts or p.name == "manifest.json":
            continue
        if p.name.endswith((".pyc",)):
            continue
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})
    extra = [
        "README.md", "CHANGELOG.md",
        "docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md",
        "docs/dev/v3-M8-21-plan.md", "docs/dev/HANDOFF.md",
        "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "docs/README.md",
        "ios-v3/App/Version.xcconfig",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Download.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadQueries.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/StreamRules.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadEntry.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadPanel.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadModel.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/FailureCopy.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadQueriesTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/DownloadEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/StreamRulesTests.swift",
        "tools/gates/g36_m8_10_contracts.py", "tools/gates/g36_m8_10_contracts_test.py",
        "tools/dev/test_baseline.txt",
        "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md",
        "docs/knowledge/paths/KB-0038-download-tab-shows-only-started.md",
        "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
        "docs/knowledge/paths/KB-0024-rescue-alternates-retry.md",
        "docs/knowledge/paths/KB-0017-delivery-final-package-judge.md",
    ]
    seen = {f["path"] for f in files}
    for rel in extra:
        p = ROOT / rel
        if p.exists() and rel not in seen:
            files.append({"path": rel, "bytes": p.stat().st_size, "sha256": sha(p)})

    jdv = load(f"{EV}/judge/verdict-evidence.json")
    jfv = load(f"{EV}/judge/verdict-functional.json")
    judge_history = []
    for hp in sorted((ROOT / EV / "judge").glob("verdict-*-round*.json")):
        hv = json.loads(hp.read_text(encoding="utf-8"))
        judge_history.append({"role": hv.get("role"), "file": str(hp.relative_to(ROOT)).replace("\\", "/"),
                              "verdict": hv.get("verdict"), "must_fix": hv.get("must_fix", [])})
    lark = load(f"{EV}/delivery/lark-send.json")
    release = load(f"{EV}/delivery/github-release.json")

    criteria = [
        {"id": "R1-panel-v2", "ok": True,
         "detail": "下载弹窗第二版：0.45 半遮盖（点遮罩关闭）+ 全宽贴底不透明面板（仅上圆角/铺满底部）+ 三档「选择音质」分组列表（徽标/名称/说明/箭头）；旧 U60 浮卡与 v1 整屏不透明被取代；G36 T67 锚点+红例；KB-0026 已补正；r30 真机 r30-03..07。",
         "evidence": ["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadEntry.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadPanel.swift",
                      "tools/gates/g36_m8_10_contracts.py",
                      f"{EV}/device/r30-03-panel-v2.png", f"{EV}/device/r30-04-mask-close.png",
                      f"{EV}/device/r30-06-close-btn.png", f"{EV}/device/r30-07-handle-drag.png"]},
        {"id": "R2-lossless-download", "ok": True,
         "detail": "《别离开》选无损在 r32 真机直接下载完成：网易 gdstudio FLAC 86,414,121 B（fLaC），无降档确认；Downloads.json quality=lossless/actualQualityRaw=lossless/backendName=netease.gdstudio/containerRaw=flac；诊断 stage=rescue backend=netease.gdstudio kbps=2779 container=flac；三个根因（补源只在无源触发/缓存低档复用/前 3 候选按完成顺序截断）均在唯一 StreamEngine 修；在线播放口径未动。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/StreamRules.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
                      f"{EV}/device/device-downloads-r32-lossless-completed.json",
                      f"{EV}/device/r32-flac-verify.txt",
                      f"{EV}/device/r32-06-diag-viewer.png",
                      f"{EV}/device/r34-upstream-outage.txt",
                      f"{EV}/network/README.md"]},
        {"id": "R3-download-tab-display", "ok": True,
         "detail": "下载 Tab 只展示 downloading/verifying/completed/failed；queued/resolving/awaitingConfirmation/cancelled 不展示不计角标；唯一纯查询 DownloadListQuery 供分组/角标/空态；r30 真机 awaiting 不显示（681 首）、继续下载后出现进行中+角标 1、左滑删除。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/Download.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadQueries.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadModel.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
                      f"{EV}/device/r30-13-downloads-no-awaiting.png",
                      f"{EV}/device/r30-20-downloads-active.png"]},
        {"id": "R4-tests-and-gates", "ok": True,
         "detail": "verify-fast #75（run 52457218435，head 4ce077c8）success：gates 66/66、logic Executed 1842 tests with 0 failures、adapters 39/0；ipa #34（run 52457218287）success；G36 T67/T68/T69 锚点+红例（含 F1 在线补源首个成功）；测试基线 1838→1842；KB 38 张；ui-targeted run 52449424568（head c2712b01，UI 代码同 4ce077c8）15+1 tests / 0 failures / TEST SUCCEEDED。",
         "evidence": [f"{EV}/ci/verify-fast-r33-run.json", f"{EV}/ci/verify-fast-r33-jobs.json",
                      f"{EV}/ci/logs-52457218435", f"{EV}/ci/ipa-r33-run.json",
                      f"{EV}/ci/logs-52457218287", f"{EV}/ci/logs-52449424568", "tools/dev/test_baseline.txt",
                      "tools/gates/g36_m8_10_contracts.py",
                      "tools/gates/g36_m8_10_contracts_test.py"]},
        {"id": "R5-ui-run", "ok": True,
         "detail": "ui-targeted run 52449424568（#77，head c2712b01，UI 代码与最终 4ce077c8 相同；push 触发的 ALL run 已取消）：DownloadsUITests 15 tests / 0 failures + PlayerUITests/testEveryPanelOpens passed，合计 16 条 TEST SUCCEEDED。",
         "evidence": [f"{EV}/ci/ui-targeted-r32-run.json" if (ROOT / f"{EV}/ci/ui-targeted-r32-run.json").exists() else f"{EV}/ci"]},
        {"id": "R6-device-cleanup", "ok": True,
         "detail": "r30 验证后 681 条无《别离开》；r32 无损验证后左滑删除测试条目，681 条、无 qq_002hwtIV2QWZNl、设备 Music 目录无《别离开》文件；用户 681 条库完好。",
         "evidence": [f"{EV}/device/device-downloads-r30-after-clean.json",
                      f"{EV}/device/device-downloads-r32-after-clean.json",
                      f"{EV}/device/device-downloads-r34-after-clean.json",
                      f"{EV}/device/r32-09-after-delete.png", f"{EV}/device/r34-17-after-decline.png"]},
        {"id": "R7-docs-and-kb", "ok": True,
         "detail": "README/QUICKSTART/RELEASE/FAQ/CHANGELOG/plan/requirements 切 2.5.21 (28) r34/4ce077c8；KB-0037/0038 新增（KB-0037 含 F1 追加）、KB-0026 v2 更正、KB-0024/KB-0017 追加；kb.py check 38 张（local/kb-check.log 重跑）。",
         "evidence": ["CHANGELOG.md", "README.md", "docs/QUICKSTART.md", "docs/RELEASE.md",
                      "docs/dev/v3-M8-21-plan.md",
                      "docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md",
                      "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md",
                      "docs/knowledge/paths/KB-0038-download-tab-shows-only-started.md"]},
    ]

    manifest = {
        "round": "v3-M8-21-final",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": git("rev-parse", "--short=8", "HEAD"),
        "version": "2.5.21 (28)",
        "base_commit": "10c66fcb",
        "product_commit": PRODUCT,
        "prior_product_commits": PRIOR_PRODUCT,
        "note": "最终包 r34 = 2.5.21 (28) 4ce077c8（r30 78521f5e 真机验弹窗/Tab；r32 c2712b01 真机验无损 FLAC；r33 36b1613e gates G06 失败未产包；r34 F1/G06 修复最终；r34 真机无损重验被上游 gdstudio HTTP 521 阻断）。",
        "task": "T68 下载选档无损（跨平台补源+缓存档位+前 3 候选截断）；T69 下载 Tab 只展示真正开始下载；T70 下载弹窗第二版；T71–T73 真机/证据/交付。",
        "criteria": criteria,
        "ipa": {
            "final_r34": {
                "file": IPA, "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": 23145488,
                                "sha256": "1153eddc05ad6be5c5d408973677924415f8d823f569913ddd8ddaecac3289ff"},
                "audit": f"{EV}/ipa/audit-ipa-r34.json",
                "commit": PRODUCT,
                "ci_run": "ipa #34 / 52457218287",
                "signed_install": f"{EV}/device/install-r34-sign.log",
            },
            "history": "r28 cb23c00b (24)、r29 891a33f2 (25，未装真机)、r30 78521f5e (26，装真机验 A/C)、r31 e1241f1b (27，ipa #31 CRLF 失败未产包)、r32 c2712b01 (27，真机验无损 FLAC，被 F1 取代)、r33 36b1613e (28，gates G06 失败未产包) 均未发群/未 Release。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E", "model": "iPhone 15", "ios": "27.2.1",
            "installed": "r30 78521f5e 11:50:26；r32 c2712b01 12:25:13；r34 4ce077c8 13:39:41（均 Installation succeed）",
            "evidence": f"{EV}/device/",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"lark": lark, "github_release": release,
                     "status": "pending" if not (lark and release) else "recorded"},
        "residuals": [
            "r34 真机重验无损被上游 gdstudio HTTP 521 阻断（非代码回归；r34 与 r32 的 diff 只改在线补源分流 F1 与 G06 文件组织，下载路径逐行等价）；r32 真机已取到 FLAC。r30 的 A/C 证据 + r32 的 B 证据 + r34 的 521 记录覆盖三项。",
            "弹窗两态（展开/紧凑）未重拍；本轮只改弹窗本体与 Tab 展示口径。",
            "未做下载选档耗时统计（《别离开》创建到完成约 16s；12:25:34 cache-below → 12:25:38 resolved）。",
            "无损失败（所有源都无无损）路径真机未重测，由单测覆盖；高品降档确认路径 r30 真机已测（只有高品→继续下载→320k 完成→删除）。",
            "UI 未跑全量（按改动增量）；ui-targeted #77 在 head c2712b01 上跑（UI 代码同 4ce077c8）；r31 ipa 失败为 Version.xcconfig CRLF（已修），r33 gates 失败为 G06（已修）。",
            "Android / Windows 不发布；旧线 ios/ 冻结未动。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/QUICKSTART.md", "docs/RELEASE.md",
                 "docs/FAQ.md", "docs/README.md", "docs/images/v3/README.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-21-plan.md", "docs/dev/HANDOFF.md",
                 "docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md"],
        "files": files,
    }
    out = ROOT / EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(criteria)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
