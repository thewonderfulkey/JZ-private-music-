#!/usr/bin/env python3
"""生成 evidence/v3-M8-17/manifest.json（证据包指纹 + 判据 + 裁判结论）。

生成前会核对 CI run 结论/HEAD、本地闸与 Core 日志、IPA 审计与 KB 校验；
任何一项不是预期结果就直接报错，不写 manifest（避免把失败/未验写成 PASS）。
"""
from __future__ import annotations

import hashlib
import json
import subprocess
import sys
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-17"
PRODUCT = "286c2520"
BASE = "d08d614a"
VERSION = "2.5.17 (20)"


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


def text(path: str) -> str:
    p = ROOT / path
    assert p.is_file(), f"缺少文件：{path}"
    return p.read_text(encoding="utf-8", errors="replace")


def require_ci(label: str, run_json: str, jobs_json: str, logs_zip: str) -> dict:
    run = load(f"{EV}/ci/{run_json}")
    jobs = load(f"{EV}/ci/{jobs_json}")
    assert run and jobs, f"{label} 缺少 run/jobs JSON"
    assert run["status"] == "completed" and run["conclusion"] == "success", (
        f"{label} 不是 success：{run['status']}/{run['conclusion']}")
    assert run["head_sha"].startswith(PRODUCT), f"{label} head 不是 {PRODUCT}：{run['head_sha']}"
    for job in jobs["jobs"]:
        assert job["conclusion"] == "success", f"{label} job 未绿：{job['name']}={job['conclusion']}"
    assert (ROOT / EV / "ci" / logs_zip).is_file(), f"{label} 缺少日志压缩包 {logs_zip}"
    return run


def main() -> int:
    head = git("rev-parse", "--short", "HEAD")
    ev_dir = ROOT / EV

    verify59 = require_ci("verify-fast #59", "verify-fast-59-run.json",
                          "verify-fast-59-jobs.json", "logs-52252727570.zip")
    ui57 = require_ci("ui-targeted #57", "ui-targeted-57-run.json",
                      "ui-targeted-57-jobs.json", "logs-52252732077.zip")
    ipa28 = require_ci("fast-ipa #28", "fast-ipa-28-run.json",
                       "fast-ipa-28-jobs.json", "logs-52252736412.zip")
    # 成功 run 不上传 artifact（工作流只在 failure() 时上传日志包），
    # 因此 #57 的测试日志来源是 run 的 ui-targeted job 完整日志（0_ui-targeted（受影响子集）.txt）。
    ui_log = text(f"{EV}/ci/ui-targeted-57-v3-uitest.log")
    assert "Executed 14 tests, with 0 failures" in ui_log, "UI #57 日志不是 14/0"
    assert "** TEST SUCCEEDED **" in ui_log, "UI #57 日志没有 TEST SUCCEEDED"

    gates = text(f"{EV}/local/gates-r28.log")
    assert "全绿：33 道闸 + 33 场考试，共 66 项" in gates, "gates-r28.log 不是 66/66"
    core = text(f"{EV}/local/core-tests-r27.log")
    assert "Executed 1820 tests, with 0 failures" in core, "core-tests-r27.log 不是 1820/0"
    kb = subprocess.run([sys.executable, "tools/dev/kb.py", "check"], cwd=ROOT,
                        capture_output=True, text=True, encoding="utf-8")
    assert kb.returncode == 0, f"kb.py check 失败：{kb.stdout}\n{kb.stderr}"

    audit = load(f"{EV}/ipa/audit-r28.json")
    assert audit and audit.get("ok") is True, "audit-r28 未通过"
    assert audit.get("xcconfig") == {"MARKETING_VERSION": "2.5.17",
                                     "CURRENT_PROJECT_VERSION": "20"}, "audit-r28 版本不符"
    assert all(c["ok"] for c in audit["checks"]), "audit-r28 有失败检查"
    ipa_path = ev_dir / "ipa" / "JZ-Music-v2.5.17-286c252-r28-ios-unsigned.ipa"
    assert ipa_path.is_file(), "缺少 r28 IPA 本地文件"
    ipa_bytes = ipa_path.stat().st_size
    ipa_sha = sha(ipa_path)
    assert ipa_sha == audit["ipa"]["sha256"], "r28 IPA 哈希与 audit 不一致"
    assert ipa_bytes == audit["ipa"]["bytes"], "r28 IPA 大小与 audit 不一致"
    with zipfile.ZipFile(ipa_path) as zf:
        entry = next(n for n in zf.namelist()
                     if n.endswith("JZMusicHelper.app/JZMusicHelper"))
        main_binary = zf.read(entry)
    main_bytes = len(main_binary)
    main_sha = hashlib.sha256(main_binary).hexdigest()
    assert (main_bytes, main_sha) == (
        22952264, "7c03d0d354405017eba2fc19c19944f9fc81bbd5d7becff3f25f2cc9929251d8")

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
            history.append({"file": f"evidence/v3-M8-17/judge/verdict-evidence-round{n}.json",
                            "round_number": hv.get("round_number", n), "verdict": hv.get("verdict"),
                            "must_fix": len(hv.get("must_fix", []))})

    manifest = {
        "round": "v3-M8-17",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "version": VERSION,
        "base_commit": BASE,
        "head": head,
        "product_commit": PRODUCT,
        "note": "最终包 r28 所用产品提交 HEAD = 286c2520（1787e66a 导入链路/去菜单 → 262b01bc 头部重排 → "
                "47f1c9a3 阈值滚动收缩 → 847bce71 T50/T51 逐帧平滑收缩+收藏页胶囊按钮行+多选右上 → "
                "4f4deee7 Version.xcconfig 改回 LF → 286c2520 修复展开/紧凑两套文字重复暴露 AX 标识）。"
                "本证据包的 docs/evidence 提交跟在 286c2520 之后，不改产品树。",
        "task": "T49+T50/T51：恢复导入页→选择文件链路 + 去 App 内文件夹重复入口 + 下载页头部重排"
                "（头图卡片 + 收藏页同款胶囊按钮行（播放全部/随机/定位）+ 多选移导航栏右上）"
                "+ 列表滚动逐帧连续收缩（DownloadHeaderScrollPolicy.progress → collapse 连续插值，末段并入单行摘要条）",
        "criteria": [
            {"id": "R1-single-import-entry-no-appfolder", "ok": True,
             "detail": "三点菜单（未选中）只有「导入本地音乐」，无「从 JZ 音乐文件夹导入」（r24/r25/r27/r28 真机；r28 `device/r28-07-menu.png`）；空态只有「导入本地音乐」一个导入按钮（CI UI #57 testEmptyDownloadsShowsImportCallToAction；G33 R4/G36 R15 固化）",
             "evidence": ["evidence/v3-M8-17/device/r24-02-menu.png",
                          "evidence/v3-M8-17/device/r28-07-menu.png",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log"]},
            {"id": "R2-import-sheet-first", "ok": True,
             "detail": "点菜单/空态「导入本地音乐」先打开 ImportSheet（关闭 + 选择文件导入 + 选择文件按钮），不直接弹系统选择器；关闭回下载页（r28 `device/r28-08-import-sheet.png` → `device/r28-14-back-downloads.png`；CI UI #57 断言 import.pickFiles / import.close）",
             "evidence": ["evidence/v3-M8-17/device/r28-08-import-sheet.png",
                          "evidence/v3-M8-17/device/r28-14-back-downloads.png",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log"]},
            {"id": "R3-choose-file-picker-import-cancel", "ok": True,
             "detail": "导入页点「选择文件」才弹系统多选选择器；选中后本页显示进度/结果「导入结果 跳过重复 1 首」；取消留在导入页不报错。r28 真机：选择导入 08:14:14Z picker.presented → 08:15:22Z callback → 08:15:23Z import.done imported=0 dup=1 fail=0（`device/r28-11-import-result.png`、`r28-import-log-tail.txt`）；取消 `r28-12-picker-cancel.png` → 点 X → `r28-13-after-cancel.png` 回导入页；取消链路日志：`device/r28-cancel-log-tail.txt` 只有 08:16:07Z `picker.cancelled` / `picker.outcome cancelled` 两行（无 import.*），08:15:54Z `picker.inbox-cleanup`/`picker.presented` 在其前（见 `device/r28-import-log-tail.txt` 尾与 `device/r28-after-container.json` 的 import.log.tail）；CI UI #57 testImportSheetChooseFileOpensSystemPicker 通过",
             "evidence": ["evidence/v3-M8-17/device/r28-09-picker.png",
                          "evidence/v3-M8-17/device/r28-10-picker-selected.png",
                          "evidence/v3-M8-17/device/r28-11-import-result.png",
                          "evidence/v3-M8-17/device/r28-import-log-tail.txt",
                          "evidence/v3-M8-17/device/r28-12-picker-cancel.png",
                          "evidence/v3-M8-17/device/r28-13-after-cancel.png",
                          "evidence/v3-M8-17/device/r28-cancel-log-tail.txt",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log"]},
            {"id": "R4-header-layout-capsules-edit-topright", "ok": True,
             "detail": "展开态（r28 真机 `device/r28-01-expanded.png`）：导航栏左上三点 + 右上「多选」同一行；「下载」标题下是「我的下载」头图卡片（80 渐变头图+标题+摘要）；卡片下方是收藏页同款胶囊行（播放全部/随机靠左、定位靠右，caption 字 + surface Capsule + 横 12/纵 8 内边距）；再下方 44pt 搜索框；列表在搜索框下。CI UI #57 testHeaderActionsAndSearchSitBelowBanner 断言多选与三点都在头图上方同行、三胶囊同一行、定位靠右、搜索框在操作行下，且 screen.downloads / downloads.count 在 AX 中唯一（修复 UI #56 重复标识实红）",
             "evidence": ["evidence/v3-M8-17/device/r28-01-expanded.png",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log",
                          "tools/gates/g36_m8_10_contracts.py"]},
            {"id": "R5-edit-mode-regression", "ok": True,
             "detail": "编辑态导航栏右上「多选」→「完成」并高亮（r28 `device/r28-05-compact-edit-topright.png`），底栏全选/删除/进度、左滑、行契约不回归；CI UI #57 testEditModeSelectAllSelectsVisibleRows / testEditModeMultiDeleteNeedsConfirm / testSwipeEditSitsLeftOfDelete 等通过",
             "evidence": ["evidence/v3-M8-17/device/r28-05-compact-edit-topright.png",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log"]},
            {"id": "R6-user-data-unchanged", "ok": True,
             "detail": "r28 真机导入重复文件 dup=1、取消选择后：目录计数 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 与 baseline 一致；`Downloads.json.records` = 680 见 `device/r28-after-container.json`（`baseline-container.json` 对 Downloads.json 仅记 \"parsed\"，无 records 字段）；import.log 8293 → 8364 行仅本轮操作日志",
             "evidence": ["evidence/v3-M8-17/device/baseline-container.json",
                          "evidence/v3-M8-17/device/r28-after-container.json",
                          "evidence/v3-M8-17/device/r28-import-log-tail.txt",
                          "evidence/v3-M8-17/device/r28-cancel-log-tail.txt"]},
            {"id": "R7-scroll-progressive-collapse", "ok": True,
             "detail": "滚动逐帧连续收缩（非阈值跳变）：r28 真机 `r28-01-expanded.png`（展开）→ `r28-02-header-mid.png`（头图卡片与头图缩小、大标题变小，中途态）→ `r28-03-header-compact.png`（继续缩小到很小）→ `r28-04-header-compact-clean.png`（大标题消失、并入单行摘要条，胶囊行/搜索框仍在）→ `r28-06-scrollback-expanded.png`（回顶逐帧恢复）；CI UI #57 testHeaderCollapsesWhileScrollingAndKeepsControls（先 40pt 慢滚验证标题仍在且搜索框已上移，再滚到紧凑条、按钮/搜索框可点、回顶恢复）；Core `DownloadHeaderScrollPolicyTests` 3 条；G36 R15/T50 锚点与红绿考试",
             "evidence": ["evidence/v3-M8-17/device/r28-01-expanded.png",
                          "evidence/v3-M8-17/device/r28-02-header-mid.png",
                          "evidence/v3-M8-17/device/r28-03-header-compact.png",
                          "evidence/v3-M8-17/device/r28-04-header-compact-clean.png",
                          "evidence/v3-M8-17/device/r28-06-scrollback-expanded.png",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log",
                          "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift"]},
            {"id": "local-gates", "ok": True,
             "detail": "tools/gates/run_all.py：33 道闸 + 33 场考试 66/66 绿（`local/gates-r28.log`；G36 R15/T50/T51 新锚点与考试 9 条新红例；run_ui_tests selftest 9 例）",
             "evidence": ["evidence/v3-M8-17/local/gates-r28.log",
                          "tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py"]},
            {"id": "local-core", "ok": True,
             "detail": "WSL verify.sh --core-only：Executed 1820 tests, with 0 failures（`local/core-tests-r27.log`；基线 1817→1820，新增 DownloadHeaderScrollPolicyTests 3 条；Core 自 847bce71 后未改）",
             "evidence": ["evidence/v3-M8-17/local/core-tests-r27.log",
                          "tools/dev/test_baseline.txt"]},
            {"id": "ci-verify-fast-59", "ok": True,
             "detail": f"run {verify59['id']} head 286c2520 success：gates / logic / adapters 全 success（ci/verify-fast-59-run.json、-jobs.json、logs-52252727570/）",
             "evidence": ["evidence/v3-M8-17/ci/verify-fast-59-run.json",
                          "evidence/v3-M8-17/ci/verify-fast-59-jobs.json",
                          "evidence/v3-M8-17/ci/logs-52252727570/"]},
            {"id": "ci-ui-targeted-57", "ok": True,
             "detail": f"run {ui57['id']} head 286c2520 success：DownloadsUITests 14 条，Executed 14 tests, with 0 failures，** TEST SUCCEEDED **（ci/ui-targeted-57-run.json、-jobs.json、logs-52252732077/；成功 run 按工作流只在 failure() 上传 artifact，测试日志取自 job 日志 `ci/ui-targeted-57-v3-uitest.log`，14 条全部 passed）",
             "evidence": ["evidence/v3-M8-17/ci/ui-targeted-57-run.json",
                          "evidence/v3-M8-17/ci/ui-targeted-57-jobs.json",
                          "evidence/v3-M8-17/ci/logs-52252732077/",
                          "evidence/v3-M8-17/ci/ui-targeted-57-v3-uitest.log"]},
            {"id": "ci-fast-ipa-28", "ok": True,
             "detail": f"run {ipa28['id']} head 286c2520 success；r28 IPA 6,928,123 B / sha256 a93147aa…，main binary 22,952,264 B / 7c03d0d3…，audit-r28 16/16 ok（版本 2.5.17 / 20）",
             "evidence": ["evidence/v3-M8-17/ipa/audit-r28.json",
                          "evidence/v3-M8-17/ci/fast-ipa-28-run.json",
                          "evidence/v3-M8-17/ci/fast-ipa-28-jobs.json",
                          "evidence/v3-M8-17/ci/logs-52252736412/"]},
            {"id": "device-installed", "ok": True,
             "detail": "最终包 r28 = 2.5.17 (20) 2026-12-28 16:10:45 Installation succeed（iPhone 15 / iOS 27.2.1，device/install-r28.log）；r28 真机完成菜单/导入页/选择器/导入重复文件/取消/展开-中间态-紧凑-回顶/右上编辑态验证",
             "evidence": ["evidence/v3-M8-17/device/install-r28.log",
                          "evidence/v3-M8-17/device/r28-01-expanded.png",
                          "evidence/v3-M8-17/device/r28-05-compact-edit-topright.png",
                          "evidence/v3-M8-17/device/r28-11-import-result.png"]},
            {"id": "kb-check", "ok": True,
             "detail": "python tools/dev/kb.py check 通过：34 张路径卡（KB-0034 追加 T50/T51 平滑收缩+胶囊行+多选右上；KB-0015 追加 #53/#54 AX 环境失败与 run_ui_tests 分类修复；KB-0026/KB-0012 T49 追加）",
             "evidence": ["docs/knowledge/index.json",
                          "docs/knowledge/paths/KB-0034-import-flow-reverted-and-download-header-layout.md",
                          "docs/knowledge/paths/KB-0015-ui-ci-intel-timing-and-overlay.md"]},
        ],
        "ipa": {
            "final_r28": {
                "file": "evidence/v3-M8-17/ipa/JZ-Music-v2.5.17-286c252-r28-ios-unsigned.ipa",
                "bytes": ipa_bytes,
                "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": "evidence/v3-M8-17/ipa/audit-r28.json",
                "commit": PRODUCT,
            },
            "candidate_r27": {
                "file": "evidence/v3-M8-17/ipa/JZ-Music-v2.5.17-4f4deee-r27-ios-unsigned.ipa",
                "bytes": 6928287,
                "sha256": "765536af4d1da1d37abf1bf9dfd5c9976dc4ff49745944b89cf1f59274178a75",
                "main_binary": {"bytes": 22952072,
                                "sha256": "e99728c607812de9dc53e0cc2b1da4ac1b3698135fb24bf52ffd22b73828f721"},
                "audit": "evidence/v3-M8-17/ipa/audit-r27.json",
                "commit": "4f4deee7",
            },
            "candidate_r25": {
                "file": "evidence/v3-M8-17/ipa/JZ-Music-v2.5.16-47f1c9a-r25-ios-unsigned.ipa",
                "bytes": 6922057,
                "sha256": "cd1179bd1abbf6b916f771e82947209eca9a6ae5ec58303bf00a1c393a4bab37",
                "main_binary": {"bytes": 22910208,
                                "sha256": "bcc884cd74f23c341a5780032ff2e887dd28bd2c972197cea15fa8fb26c25a84"},
                "audit": "evidence/v3-M8-17/ipa/audit-r25.json",
                "commit": "47f1c9a3",
            },
            "candidate_r24": {
                "file": "evidence/v3-M8-17/ipa/JZ-Music-v2.5.15-262b01b-r24-ios-unsigned.ipa",
                "bytes": 6912615,
                "sha256": "43ae5d0fe2273db9d4ee5094d1bfadb8da0736fbba4eee195bb6cdf9970bff66",
                "main_binary": {"bytes": 22875280,
                                "sha256": "298da693982ee1eea4572eb708df1bbeec057047f1f6a4061ffd832d7e9a1e80"},
                "audit": "evidence/v3-M8-17/ipa/audit-r24.json",
                "commit": "262b01bc",
            },
            "candidate_r23": {
                "file": "evidence/v3-M8-17/ipa/JZ-Music-v2.5.14-1787e66-r23-ios-unsigned.ipa",
                "bytes": 6911264,
                "sha256": "4915c1e3caeefa296902528c46d6de14b536bc793883dec7363117a50b75c4b0",
                "main_binary": {"bytes": 22852232,
                                "sha256": "35c496974cbf9a6bb8fc9874c11dfc84039f8b20a5c7af6835d94f9ffd63cb59"},
                "audit": "evidence/v3-M8-17/ipa/audit-r23.json",
                "commit": "1787e66a",
            },
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone 15 (iPhone15,4)",
            "ios": "27.2.1",
            "installed": "2.5.17 (20) r28 (286c2520) 2026-12-28 16:10:45 Installation succeed",
            "evidence": "evidence/v3-M8-17/device/",
            "container_after": "evidence/v3-M8-17/device/r28-after-container.json",
        },
        "judge_evidence": jdv,
        "judge_evidence_history": history,
        "judge_functional": jfv,
        "residuals": [
            "系统选择器 asCopy:true 选 App 自己 Documents 的 690 首（27GB）仍可能长时间不回调（KB-0026 历史事实）：本轮恢复旧链路，真机验证了单首已入库重复文件完整链路（dup=1）与取消返回，未验证 690 首批量。",
            "真机验证用已入库重复文件（不向老板 680 首库新增歌曲），未现场验新歌首次入库；由 Core 断言（1820/0）+ 12-25 同引擎 680/8/2 证据覆盖。",
            "滚动收缩依赖 iOS 18+ onScrollGeometryChange：目标部署 iOS 17，iOS 17 保持展开态（不崩溃、无收缩）；真机/CI 模拟器均为 iOS 18+。",
            "候选历史（非最终）：r27=2.5.17 (20) 4f4deee7（verify #58/fast-ipa #27 绿，但 UI #56 实红：展开/紧凑两套文字重复暴露 screen.downloads/downloads.count AX 标识，已在 286c2520 修：仅激活那份暴露正式标识、另一份带 .expanded/.compact 后缀，并加 UI 唯一性断言）；r25=2.5.16 (19) 47f1c9a3（阈值二值收缩+四等宽操作条，被老板否决）；r24=262b01bc；r23=1787e66a。",
            "CI 历史（非最终）：ui #53/#54（head 47f1c9a3）失败于模拟器 AX 动作层 kAXErrorCannotComplete（未到断言；run_ui_tests.sh 已把“仅 AX 动作错误且无 XCTAssert”归环境失败自动重试一次 + selftest 9 例）；#55 被 #56 concurrency 取消；fast-ipa #26（head 847bce71）失败=Version.xcconfig CRLF 读版本带 \\r（4f4deee7 改回 LF → #27 绿）；ui #56（head 4f4deee7）失败=重复 AX 标识真实缺陷（286c2520 修 → #57 绿）。",
            "本地 Core 首跑曾出现既有 PlaybackEngine 时序 flake（已复跑绿，非本轮改动）；最终 local/core-tests-r27.log 为 1820/0（Core 自 847bce71 后未改，r28 只改 JZMusicUI/UITests）。",
        ],
        "docs": [
            "docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md",
            "docs/requirements/2026-12-28-手动导入App内文件夹.md",
            "docs/dev/v3-M8-17-plan.md",
            "CHANGELOG.md",
            "docs/dev/HANDOFF.md",
            "docs/knowledge/paths/KB-0034-import-flow-reverted-and-download-header-layout.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "docs/knowledge/paths/KB-0012-system-import-multiselect-asCopy.md",
            "docs/knowledge/paths/KB-0015-ui-ci-intel-timing-and-overlay.md",
            "docs/knowledge/index.json",
            "tools/dev/run_ui_tests.sh",
            "tools/dev/test_baseline.txt",
        ],
        "files": files,
        "deleted_files": [
            "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/AppFolderImportSheet.swift",
        ],
    }
    out = ev_dir / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(manifest['criteria'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
