#!/usr/bin/env python3
"""生成 evidence/v3-M8-18/manifest.json（证据包指纹 + 判据 + 裁判结论）。

生成前核对 CI run 结论/HEAD、本地闸与 Core 日志、IPA 审计与 KB 校验；任何一项不是预期结果直接报错，不写 manifest。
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
EV = "evidence/v3-M8-18"
PRODUCT = "d597d183"
BASE = "03805480"
VERSION = "2.5.18 (21)"
IPA_NAME = "JZ-Music-v2.5.18-d597d18-r30-ios-unsigned.ipa"


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True,
                          encoding="utf-8").stdout.strip()


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load(path: str):
    p = ROOT / path
    if not p.is_file():
        return None
    return json.loads(p.read_text(encoding="utf-8"))


def text(path: str) -> str:
    p = ROOT / path
    assert p.is_file(), f"缺少文件：{path}"
    return p.read_text(encoding="utf-8", errors="replace")


def require_ci(label: str, tag: str) -> dict:
    run = load(f"{EV}/ci/{tag}-run.json")
    jobs = load(f"{EV}/ci/{tag}-jobs.json")
    assert run and jobs, f"{label} 缺少 run/jobs JSON"
    assert run["status"] == "completed" and run["conclusion"] == "success", (
        f"{label} 不是 success：{run['status']}/{run['conclusion']}")
    assert run["head_sha"].startswith(PRODUCT), f"{label} head 不是 {PRODUCT}：{run['head_sha']}"
    for job in jobs["jobs"]:
        assert job["conclusion"] == "success", f"{label} job 未绿：{job['name']}={job['conclusion']}"
    assert (ROOT / EV / "ci" / f"logs-{run['id']}").is_dir(), f"{label} 缺少日志目录"
    return run


def main() -> int:
    head = git("rev-parse", "--short", "HEAD")
    ev_dir = ROOT / EV

    verify = require_ci("verify-fast #61", "verify-fast-61")
    ui = require_ci("ui-targeted #58", "ui-targeted-58")
    ipa_run = require_ci("fast-ipa #30", "fast-ipa-30")
    ui_log = text(f"{EV}/ci/logs-{ui['id']}/0_ui-targeted（受影响子集）.txt")
    assert "Executed 14 tests, with 0 failures" in ui_log, "UI #58 日志不是 14/0"
    assert "** TEST SUCCEEDED **" in ui_log, "UI #58 日志没有 TEST SUCCEEDED"

    gates = text(f"{EV}/local/gates.log")
    assert "全绿：33 道闸 + 33 场考试，共 66 项" in gates, "gates.log 不是 66/66"
    core = text(f"{EV}/local/core-tests.log")
    assert "Executed 1823 tests, with 0 failures" in core, "core-tests.log 不是 1823/0"
    kb = subprocess.run([sys.executable, "tools/dev/kb.py", "check"], cwd=ROOT,
                        capture_output=True, text=True, encoding="utf-8")
    assert kb.returncode == 0, f"kb.py check 失败：{kb.stdout}\n{kb.stderr}"
    assert "35 张路径卡" in kb.stdout, f"KB 数量不是 35：{kb.stdout}"

    audit = load(f"{EV}/ipa/audit-r30.json")
    assert audit and audit.get("ok") is True, "audit-r30 未通过"
    assert audit.get("xcconfig") == {"MARKETING_VERSION": "2.5.18",
                                     "CURRENT_PROJECT_VERSION": "21"}, "audit-r30 版本不符"
    assert all(c["ok"] for c in audit["checks"]), "audit-r30 有失败检查"
    ipa_path = ev_dir / "ipa" / IPA_NAME
    assert ipa_path.is_file(), "缺少 r30 IPA 本地文件"
    ipa_bytes = ipa_path.stat().st_size
    ipa_sha = sha(ipa_path)
    assert ipa_sha == audit["ipa"]["sha256"], "r30 IPA 哈希与 audit 不一致"
    assert ipa_bytes == audit["ipa"]["bytes"], "r30 IPA 大小与 audit 不一致"
    with zipfile.ZipFile(ipa_path) as zf:
        entry = next(n for n in zf.namelist() if n.endswith("JZMusicHelper.app/JZMusicHelper"))
        main_binary = zf.read(entry)
    main_bytes = len(main_binary)
    main_sha = hashlib.sha256(main_binary).hexdigest()
    assert (main_bytes, main_sha) == (
        22970128, "644996a2a0f2f8514436b1e6afcf09b011bbec397dbb066cc45c09683d10b1d0")

    files = []
    for p in sorted(ev_dir.rglob("*")):
        if not p.is_file() or p.name == "manifest.json":
            continue
        if p.suffix == ".ipa" and "/ipa/" in p.as_posix():
            continue  # 未签名 IPA 本地留存（.gitignore 忽略 evidence/*/ipa/）
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})

    jdv = load(f"{EV}/judge/verdict-evidence.json")
    jfv = load(f"{EV}/judge/verdict-functional.json")
    history = []
    for n in (1, 2, 3, 4):
        hv = load(f"{EV}/judge/verdict-evidence-round{n}.json")
        if hv:
            history.append({"file": f"evidence/v3-M8-18/judge/verdict-evidence-round{n}.json",
                            "round_number": hv.get("round_number", n), "verdict": hv.get("verdict"),
                            "must_fix": len(hv.get("must_fix", []))})

    manifest = {
        "round": "v3-M8-18",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "version": VERSION,
        "base_commit": BASE,
        "head": head,
        "product_commit": PRODUCT,
        "note": "唯一产品提交 = d597d183（T52 滚动 240pt+ease-out+只重算头部；T53 导入等待/取消/两阶段连续进度；"
                "版本 2.5.18 (21)）。本证据包的 docs/evidence 收尾提交跟在 d597d183 之后，不改产品树。",
        "task": "T52 下载页滚动收缩手感（240pt 行程 + ease-out + 每帧只重算头部）；"
                "T53 导入本地音乐即时反馈（选择器等待态/取消提示/首帧 acquiring/两阶段连续总进度）",
        "criteria": [
            {"id": "R1-scroll-progressive-and-smoother", "ok": True,
             "detail": "滚动行程 120→240pt + ease-out（t*(2-t)）；真机同法慢滑（screen stream ~54fps + HID 60 步/1.6s）：r28 基线动态窗口 25/78 帧有整屏更新（17.4Hz）、头图宽度 14 次变化/15 档 → r30 56/74 帧（40.4Hz）、42 次变化/43 档；捕获窗口覆盖下拉收缩段约 0→0.78（列表约 127pt），240pt 行程由功能裁判按帧偏移复算与 240pt+ease-out 预测一致；r30 帧 95/110/120/130/140 为连续中间态；回顶终态 r30-scroll-99-after.png（逐帧回顶未在捕获窗口内）；Core 策略单测 5 条；G36 T52 锚点 + 5 红例",
             "evidence": ["evidence/v3-M8-18/device/scroll-before-after.json",
                          "evidence/v3-M8-18/device/scroll-r28-before/analysis.json",
                          "evidence/v3-M8-18/device/scroll-r30-after/analysis.json",
                          "evidence/v3-M8-18/device/scroll-r30-after/selected/",
                          "evidence/v3-M8-18/device/scroll-r30-after/r30-scroll-99-after.png",
                          "tools/gates/g36_m8_10_contracts.py"]},
            {"id": "R2-header-only-per-frame-rerender", "ok": True,
             "detail": "结构：@Observable DownloadHeaderScrollState（private(set) collapse + update(offset:) 走 DownloadHeaderScrollPolicy.progress）+ DownloadHeaderContainer 读 state.collapse；DownloadsScreen body 不读 collapse、List observer 只调 headerScroll.update(offset:)；禁止 @State headerCollapse / updateHeaderCollapse（G36 T52 锚点+红绿考试）。实测整屏更新率 17.4→40.4Hz（输入受 HID 60 步/1.6s 限速）",
             "evidence": ["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
                          "evidence/v3-M8-18/device/scroll-r28-before/analysis.json",
                          "evidence/v3-M8-18/device/scroll-r30-after/analysis.json",
                          "tools/gates/g36_m8_10_contracts_test.py"]},
            {"id": "R3-layout-ax-regression", "ok": True,
             "detail": "CI ui-targeted #58：DownloadsUITests 14 tests / 0 failures / TEST SUCCEEDED（testHeaderCollapsesWhileScrollingAndKeepsControls 40pt 慢滚中间态→紧凑→可点→回顶；testHeaderActionsAndSearchSitBelowBanner 三点/多选同行、三胶囊同排、定位靠右、AX 唯一）；下载页展开布局真机 r30-scroll-00-before.png / 11-back-downloads.png 不变",
             "evidence": ["evidence/v3-M8-18/ci/logs-52271822954/0_ui-targeted（受影响子集）.txt",
                          "evidence/v3-M8-18/device/scroll-r30-after/r30-scroll-00-before.png",
                          "evidence/v3-M8-18/device/import-run/11-back-downloads.png"]},
            {"id": "R4-import-picker-waiting-state", "ok": True,
             "detail": "r30 真机：点选择文件立刻出现等待态「正在等待系统选择文件…」+ 多文件复制提示，按钮禁用（import-wait/selected/frame-0060.png、frame-0080.png）；选择器退场但回调未到时仍显示等待态（import-run/selected/frame-0080.png）；新 fileHint（import-wait/02-import-sheet.png）；AX 标识 import.picker.waiting 由 G36 T53 锚点固化",
             "evidence": ["evidence/v3-M8-18/device/import-wait/selected/frame-0060.png",
                          "evidence/v3-M8-18/device/import-wait/selected/frame-0080.png",
                          "evidence/v3-M8-18/device/import-run/selected/frame-0080.png",
                          "evidence/v3-M8-18/device/import-wait/02-import-sheet.png"]},
            {"id": "R5-import-cancel-notice-and-reopen", "ok": True,
             "detail": "r30 真机：选择器取消后显示「已取消选择，未导入任何文件。」+ 按钮恢复（import-wait/04-cancelled-notice.png）；再点选择文件成功再弹（05-picker-again.png）；import.log 10:39:50 presented → 10:40:40 cancelled/outcome cancelled → 10:40:53 presented（重开）→ 10:43:52 callback 6；5s 看门狗失败路径未真机触发，由既有实现+G36 T53 锚点+等待态覆盖（residual）",
             "evidence": ["evidence/v3-M8-18/device/import-wait/04-cancelled-notice.png",
                          "evidence/v3-M8-18/device/import-wait/05-picker-again.png",
                          "evidence/v3-M8-18/device/import-log-verification.txt"]},
            {"id": "R6-import-continuous-progress", "ok": True,
             "detail": "r30 真机选 6 首重复：首帧「正在取回 0 / 6」（frame-0086）→「正在取回 2 / 6」（frame-0091）→「正在导入 3 / 6」进度条约 75%（frame-0120，totalFraction=0.5+0.5*0.5）→「导入结果 跳过重复 6 首」（frame-0123/10-result.png）；import.log 10:43:52 callback 6 → acquire.done files=6 fail=0 → import.done imported=0 dup=6 fail=0；Core ImportProgress.totalFraction 断言 + G36 T53 锚点/红例",
             "evidence": ["evidence/v3-M8-18/device/import-run/selected/frame-0086.png",
                          "evidence/v3-M8-18/device/import-run/selected/frame-0091.png",
                          "evidence/v3-M8-18/device/import-run/selected/frame-0120.png",
                          "evidence/v3-M8-18/device/import-run/selected/frame-0123.png",
                          "evidence/v3-M8-18/device/import-run/10-result.png",
                          "evidence/v3-M8-18/device/import-log-verification.txt",
                          "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/ImportEngineTests.swift"]},
            {"id": "R7-regression-and-user-data", "ok": True,
             "detail": "CI ui-targeted #58 DownloadsUITests 14/0；CI verify-fast #61 gates/logic/adapters 全 success；未动 DocumentPickerLive/ImportEngine/LocalDedupe/IdentityEngine/DownloadModel/DownloadRow/SongRow/收藏页/旧线 ios/；真机容器 baseline vs after 一致：Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / records 680；import.log 9774→9799 行；本轮只导重复文件（dup=6，imported=0）",
             "evidence": ["evidence/v3-M8-18/device/baseline-container.json",
                          "evidence/v3-M8-18/device/after-container.json",
                          "evidence/v3-M8-18/device/import-log-verification.txt",
                          "evidence/v3-M8-18/ci/logs-52271822954/0_ui-targeted（受影响子集）.txt"]},
            {"id": "local-gates", "ok": True,
             "detail": "tools/gates/run_all.py：33 道闸 + 33 场考试 66/66 绿（local/gates.log，591.3s；G36 新增 T52/T53 锚点与 13 条新红例）",
             "evidence": ["evidence/v3-M8-18/local/gates.log",
                          "tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py"]},
            {"id": "local-core", "ok": True,
             "detail": "WSL verify.sh --core-only：Executed 1823 tests, with 0 failures（local/core-tests.log；基线 1820→1823：DownloadHeaderScrollPolicyTests +2、ImportEngineTests +1）",
             "evidence": ["evidence/v3-M8-18/local/core-tests.log",
                          "tools/dev/test_baseline.txt"]},
            {"id": "ci-verify-fast-61", "ok": True,
             "detail": f"run {verify['id']} head d597d183 success：gates / logic / adapters 全 success（ci/verify-fast-61-run.json、-jobs.json、logs-{verify['id']}/）；历史 #60（run 52271895583）= failure：logic job 因 macOS runner 排队 15 分钟被取消（gates/adapters success），ci/verify-fast-60-* 留档",
             "evidence": ["evidence/v3-M8-18/ci/verify-fast-61-run.json",
                          "evidence/v3-M8-18/ci/verify-fast-61-jobs.json",
                          f"evidence/v3-M8-18/ci/logs-{verify['id']}/",
                          "evidence/v3-M8-18/ci/verify-fast-60-run.json"]},
            {"id": "ci-ui-targeted-58", "ok": True,
             "detail": f"run {ui['id']} head d597d183 success：DownloadsUITests 14 条，Executed 14 tests, with 0 failures，** TEST SUCCEEDED **（ci/ui-targeted-58-run.json、-jobs.json、logs-{ui['id']}/0_ui-targeted（受影响子集）.txt）",
             "evidence": ["evidence/v3-M8-18/ci/ui-targeted-58-run.json",
                          "evidence/v3-M8-18/ci/ui-targeted-58-jobs.json",
                          f"evidence/v3-M8-18/ci/logs-{ui['id']}/0_ui-targeted（受影响子集）.txt"]},
            {"id": "ci-fast-ipa-30", "ok": True,
             "detail": f"run {ipa_run['id']} head d597d183 success；r30 IPA 6,935,008 B / sha256 9758cda4…，main binary 22,970,128 B / 644996a2…，audit 16/16（2.5.18 / 21）；历史 fast-ipa #29（run 52271834055）= failure：job 因 macOS runner 排队 15 分钟 cancelled，ci/fast-ipa-29-* 留档",
             "evidence": ["evidence/v3-M8-18/ci/audit-r30.json",
                          "evidence/v3-M8-18/ci/fast-ipa-30-run.json",
                          "evidence/v3-M8-18/ci/fast-ipa-30-jobs.json",
                          f"evidence/v3-M8-18/ci/logs-{ipa_run['id']}/"]},
            {"id": "device-installed-and-verified", "ok": True,
             "detail": "最终包 r30 = 2.5.18 (21) 2026-12-28 18:33:17 Installation succeed + launched（iPhone 15 / iOS 27.2.1；device/install-r30-sign.log）；r30 真机完成滚动同法对照（r28→r30）、导入页新提示/等待态/取消提示/再弹选择器/6 首重复导入（取回→导入 3/6 75%→跳过重复 6 首）/关闭回下载页；容器 baseline vs after 一致",
             "evidence": ["evidence/v3-M8-18/device/install-r30-sign.log",
                          "evidence/v3-M8-18/device/scroll-before-after.json",
                          "evidence/v3-M8-18/device/import-wait/",
                          "evidence/v3-M8-18/device/import-run/",
                          "evidence/v3-M8-18/device/import-log-verification.txt"]},
            {"id": "kb-check", "ok": True,
             "detail": "python tools/dev/kb.py check 通过：35 张路径卡（新增 KB-0035 滚动跟手收缩顺滑三件事 + r28→r30 实测；KB-0034 T52/T53 追加并标旧 120pt 线性/@State headerCollapse 为 SUPERSEDED；KB-0012/KB-0026 T53 等待/取消/连续进度与 17:16 证据追加）",
             "evidence": ["docs/knowledge/index.json",
                          "docs/knowledge/paths/KB-0035-scroll-linked-header-smoothness.md",
                          "docs/knowledge/paths/KB-0034-import-flow-reverted-and-download-header-layout.md",
                          "docs/knowledge/paths/KB-0012-system-import-multiselect-asCopy.md",
                          "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md"]},
        ],
        "ipa": {
            "final_r30": {
                "file": f"evidence/v3-M8-18/ipa/{IPA_NAME}",
                "bytes": ipa_bytes,
                "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": "evidence/v3-M8-18/ci/audit-r30.json",
                "commit": PRODUCT,
            },
            "signed_r30": {
                "file": "evidence/v3-M8-18/device/JZ 音乐_2.5.18_20261228183250.ipa",
                "bytes": 7129665,
                "installed_at": "2026-12-28 18:33:17 +08",
            },
            "history": "fast-ipa #29（run 52271834055）被 macOS runner 排队取消，无 r29 包；最终 r30 重派成功。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone 15 (iPhone15,4)",
            "ios": "27.2.1",
            "installed": "2.5.18 (21) r30 (d597d183) 2026-12-28 18:33:17 Installation succeed",
            "evidence": "evidence/v3-M8-18/device/",
            "container_after": "evidence/v3-M8-18/device/after-container.json",
        },
        "judge_evidence": jdv,
        "judge_evidence_history": history,
        "judge_functional": jfv,
        "residuals": [
            "系统选择器 asCopy:true 整批复制 690 首（27GB）的等待/偶发不回调仍是 iOS 行为（KB-0026/KB-0012）：本轮按口径不选 690 首（保护用户库/备份），未声称消除；已验证等待态/取消提示/再弹选择器/6 首重复文件连续进度/结果。",
            "5 秒看门狗失败路径（picker.presented 但选择器没出现→5s→失败文案）未在真机触发：由既有 DocumentPickerLive 实现 + 本轮等待态 + G36 T53 锚点覆盖。",
            "取消后立刻重开时“选择器再次不弹”的系统时序（17:16:07 事件）未被本轮改变（未动选择器呈现/看门狗）：5s 看门狗会重试一次/失败提示；等待态提供了可见反馈。",
            "滚动依赖 iOS 18+ onScrollGeometryChange（同上一轮）：iOS 17 保持展开、不崩溃；真机/CI 均为 iOS 18+。",
            "真机 7.5s 捕获窗口只覆盖下拉收缩段（约 0→0.78 / 列表约 127pt）；240pt 行程由功能裁判按帧偏移复算与 240pt+ease-out 预测一致；回顶终态 r30-scroll-99-after.png + CI 中间态/紧凑/回顶断言覆盖，回顶逐帧未在视频窗口内量测。",
            "真机滚动实测有效更新率 40.4Hz 受 HID 输入 60 步/1.6s + XPC 延迟限速（不是产品上限）；120Hz 屏手感未直接量测。",
            "本轮 UI 只跑 ui-targeted DownloadsUITests 14 条（未跑全量）；verify-fast gates/logic/adapters 全绿；新歌首次入库未真机验（只导重复文件，引擎未改）。",
            "CI 历史：verify-fast #60（run 52271895583）= failure（logic job 排队 15 分钟被取消，gates/adapters success）、fast-ipa #29（run 52271834055）= failure（job 取消）；重派 #61/#30 成功。ui-targeted #58 首次即成功。",
            "真机 r30 录屏视频（RTP/HEVC）与关键帧保留在 device/scroll-*/ 与 device/import-*/（原始 frames 目录已裁剪，仅保留 selected 关键帧；测量 JSON/analysis 保留）。",
        ],
        "docs": [
            "docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md",
            "docs/dev/v3-M8-18-plan.md",
            "CHANGELOG.md",
            "docs/dev/HANDOFF.md",
            "docs/knowledge/paths/KB-0035-scroll-linked-header-smoothness.md",
            "docs/knowledge/paths/KB-0034-import-flow-reverted-and-download-header-layout.md",
            "docs/knowledge/paths/KB-0012-system-import-multiselect-asCopy.md",
            "docs/knowledge/paths/KB-0026-m812-copy-and-entry-changes.md",
            "docs/knowledge/index.json",
            "tools/dev/test_baseline.txt",
        ],
        "files": files,
    }
    out = ev_dir / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(manifest['criteria'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
