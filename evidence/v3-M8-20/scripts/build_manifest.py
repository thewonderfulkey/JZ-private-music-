#!/usr/bin/env python3
"""生成 evidence/v3-M8-20/manifest.json（最终包 r36 / 2.5.20 (23) / 产品提交 6f58b89c）。

生成前核对 CI 结论/HEAD、本地闸与 G36、KB、IPA 审计与指纹；任何一项不是预期结果直接报错，不写 manifest。
裁决文件（verdict-*-round2.json）与交付记录（delivery/*.json）允许在首次生成时不存；收尾重建时自动纳入。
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
EV = "evidence/v3-M8-20"
EV19 = "evidence/v3-M8-19"
PRODUCT = "6f58b89c"
TEST_ONLY = "cab98faf"
PRIOR_PRODUCTS = ["e9faaa70", "1637fe5c"]
VERSION = "2.5.20 (23)"
IPA_NAME = "JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa"
IPA_BYTES = 6960575
IPA_SHA = "7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df"
MAIN_BYTES = 23070256
MAIN_SHA = "a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2"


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


def find_log(run_id: int, needle: str, base: str = EV) -> str:
    logdir = ROOT / base / "ci" / f"logs-{run_id}"
    for p in sorted(logdir.glob("*.txt")):
        t = p.read_text(encoding="utf-8", errors="replace")
        if needle in t:
            return t
    raise AssertionError(f"logs-{run_id} 找不到包含 {needle!r} 的日志")


def require_ci(label: str, tag: str, head_prefix: str, base: str = EV) -> dict:
    run = load(f"{base}/ci/{tag}-run.json")
    jobs = load(f"{base}/ci/{tag}-jobs.json")
    assert run and jobs, f"{label} 缺少 run/jobs JSON"
    assert run["status"] == "completed" and run["conclusion"] == "success", (
        f"{label} 不是 success：{run['status']}/{run['conclusion']}")
    assert run["head_sha"].startswith(head_prefix), f"{label} head 不是 {head_prefix}：{run['head_sha']}"
    for job in jobs["jobs"]:
        assert job["conclusion"] == "success", f"{label} job 未绿：{job['name']}={job['conclusion']}"
    assert (ROOT / base / "ci" / f"logs-{run['id']}").is_dir(), f"{label} 缺少日志目录"
    return run


def main() -> int:
    ev_dir = ROOT / EV

    verify = require_ci("verify-fast #68", "verify-fast-68", PRODUCT)
    ui = require_ci("ui-targeted #67", "ui-targeted-67", TEST_ONLY)
    ipa_run = require_ci("fast-ipa #36", "fast-ipa-36", PRODUCT)
    ui63 = require_ci("ui-targeted #63", "ui-targeted-63", "1637fe5c", base=EV19)

    find_log(verify["id"], "Executed 1823 tests, with 0 failures")
    find_log(verify["id"], "全绿：33 道闸 + 33 场考试，共 66 项")
    find_log(verify["id"], "执行 39 条适配器测试")
    find_log(verify["id"], "A-1 演练通过")
    ui_log = find_log(ui["id"], "TEST SUCCEEDED")
    assert "Executed 2 tests, with 0 failures" in ui_log, "UI #67 日志不是 2 tests / 0 failures"
    assert "testSearchKeepsHeaderBannerAndActionBarLikeFavorites" in ui_log, "UI #67 未跑 T60 新用例"
    assert "testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent" in ui_log, "UI #67 未跑旧搜索过滤用例（T60 适配）"
    ui64 = load(f"{EV}/ci/ui-targeted-64-run.json")
    assert ui64 and ui64["conclusion"] == "failure", "ui-targeted #64 失败历史记录缺失"
    ui64_log = find_log(ui64["id"], "Executed 15 tests, with 2 failures")
    assert "testSearchKeepsHeaderBannerAndActionBarLikeFavorites" in ui64_log
    assert (ROOT / EV / "ci" / f"logs-{ui64['id']}").is_dir()
    ui63_log = find_log(ui63["id"], "TEST SUCCEEDED", base=EV19)
    assert "Executed 4 tests, with 0 failures" in ui63_log, "UI #63 日志不是 4 tests / 0 failures"
    assert "testFavoritesHeaderKeepsPageIdentifierWhenCollapsed" in ui63_log, "UI #63 未跑收藏页 AX 用例"

    gates = text(f"{EV}/local/gates-6f58b89c.log")
    assert "全绿：33 道闸 + 33 场考试，共 66 项；用时 600.4s" in gates, "local/gates-6f58b89c.log 不是 66/66"
    assert "G36 考试：全部通过" in text(f"{EV}/local/g36-exam.log"), "G36 考试未通过"
    kb = subprocess.run([sys.executable, "tools/dev/kb.py", "check"], cwd=ROOT,
                        capture_output=True, text=True, encoding="utf-8")
    assert kb.returncode == 0 and "35" in kb.stdout, f"kb.py check 失败：{kb.stdout}\n{kb.stderr}"

    audit = load(f"{EV}/ipa/audit-fast-ipa-36.json")
    assert audit and audit.get("ok") is True, "audit-fast-ipa-36 未通过"
    assert audit.get("xcconfig") == {"MARKETING_VERSION": "2.5.20",
                                     "CURRENT_PROJECT_VERSION": "23"}, "audit 版本不符"
    assert len(audit["checks"]) == 16 and all(c["ok"] for c in audit["checks"]), "audit 不是 16/16"
    ipa_path = ev_dir / "ipa" / IPA_NAME
    assert ipa_path.is_file(), "缺少 r36 IPA 本地文件"
    ipa_bytes = ipa_path.stat().st_size
    ipa_sha = sha(ipa_path)
    assert (ipa_bytes, ipa_sha) == (IPA_BYTES, IPA_SHA), "r36 IPA 指纹不符"
    assert ipa_sha == audit["ipa"]["sha256"], "r36 IPA 哈希与 audit 不一致"
    with zipfile.ZipFile(ipa_path) as zf:
        entry = next(n for n in zf.namelist() if n.endswith("JZMusicHelper.app/JZMusicHelper"))
        main_binary = zf.read(entry)
    assert (len(main_binary), hashlib.sha256(main_binary).hexdigest()) == (MAIN_BYTES, MAIN_SHA), "主二进制指纹不符"

    files = []
    for p in sorted(ev_dir.rglob("*")):
        if not p.is_file() or p.name == "manifest.json":
            continue
        if p.suffix == ".ipa" and p.parent.name == "ipa":
            continue
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})

    jdv = load(f"{EV}/judge/verdict-evidence-round2.json")
    jfv = load(f"{EV}/judge/verdict-functional-round2.json")
    history = []
    for role, fname in (("evidence", "verdict-evidence-round1.json"),
                        ("functional", "verdict-functional-round1.json")):
        v = load(f"{EV19}/judge/{fname}")
        if v:
            history.append({"role": role, "file": f"{EV19}/judge/{fname}",
                            "verdict": v.get("verdict"), "must_fix": len(v.get("must_fix", []))})
    for role, fname in (("evidence-first-round2", "verdict-evidence-round2-fail1.json"),
                        ("evidence-second-round2", "verdict-evidence-round2-fail2.json")):
        v = load(f"{EV}/judge/{fname}")
        if v:
            history.append({"role": role, "file": f"{EV}/judge/{fname}",
                            "verdict": v.get("verdict"), "must_fix": len(v.get("must_fix", []))})
    lark = load(f"{EV}/delivery/lark-send.json")
    release = load(f"{EV}/delivery/github-release.json")

    manifest = {
        "round": "v3-M8-19+M8-20-final",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "head_at_build": git("rev-parse", "--short", "HEAD"),
        "version": VERSION,
        "base_commit": "b0b786e0",
        "product_commit": PRODUCT,
        "prior_product_commits": PRIOR_PRODUCTS,
        "test_fix_commits": ["734a7128", "6f5a9552", TEST_ONLY],
        "note": "最终包 r36 = 2.5.20 (23)；产品提交 6f58b89c = e9faaa70（M8-19 T54 头部滚动收缩共享化移植）"
                " + 1637fe5c（收藏页紧凑态 screen.favorites 两态 AX）"
                " + 6f58b89c（M8-20 T60 下载页搜索聚焦保留头图/图标/操作行 + 版本 2.5.20(23)）；测试-only cab98faf（UI 用例改坐标点搜索 + 收键盘后断言过滤结果；产品代码未改，r36 IPA 仍由 6f58b89c 构建）。"
                "r32（e9faaa70）、r35（1637fe5c）仅候选历史，未发群/未 Release。",
        "task": "T54 头部滚动收缩移植（发现榜单/详情/收藏页）；T55 导入 asCopy:false 外部文件验证（失败→保持现状 B）；"
                "T60 下载页搜索交互对齐收藏页（点搜索保持头图/图标/按钮行、不再卡一下）；"
                "仓库展示重写 + 仅 iOS IPA 的 GitHub Release v2.5.20 + 飞书群交付。",
        "criteria": [
            {"id": "R1-search-keeps-header-expanded", "ok": True,
             "detail": "下载页展开态点搜索（键盘弹出）：大标题/头图卡（含向下箭头图标）/播放全部/随机/定位/搜索框全部保留（对齐收藏页）；"
                       "输入关键词仍过滤列表。真机 r36：r36-01-downloads-expanded → r36-02-search-focused-expanded（对比 r36-03 输入中、r36-04b 过滤后）；"
                       "收藏页对照 r36-10/11；UI #63（收藏页）/#64+#67（下载页）与 G36 钉住。",
             "evidence": [f"{EV}/device/r36-01-downloads-expanded.png",
                          f"{EV}/device/r36-02-search-focused-expanded.png",
                          f"{EV}/device/r36-03-search-typed-a.png",
                          f"{EV}/device/r36-04b-after-outside-tap.png",
                          f"{EV}/device/r36-10-favorites-expanded.png",
                          f"{EV}/device/r36-11-favorites-search-focused.png",
                          f"{EV}/ci/ui-targeted-67-run.json"]},
            {"id": "R2-search-keeps-header-mid-compact", "ok": True,
             "detail": "滚动收缩中间态（r36-05）点搜索→r36-06 头部保持中间态+键盘；紧凑态（r36-07）点搜索→r36-08 紧凑摘要条/小图标/操作行仍在+键盘；"
                       "回顶恢复展开 r36-09；录屏 r36-t60-downloads-search.mp4（387 帧）与 contact.jpg 显示聚焦前后头部不消失。",
             "evidence": [f"{EV}/device/r36-05-mid-scroll.png",
                          f"{EV}/device/r36-06-search-focused-mid.png",
                          f"{EV}/device/r36-07-compact.png",
                          f"{EV}/device/r36-08-search-focused-compact.png",
                          f"{EV}/device/r36-09-restored-top.png",
                          f"{EV}/device/r36-t60-downloads-search.mp4",
                          f"{EV}/device/r36-t60-downloads-search-contact.jpg"]},
            {"id": "R3-regression", "ok": True,
             "detail": "头部滚动收缩/回顶恢复（r36-05/07/09）、搜索过滤（r36-04b）、收藏页对照（r36-10/11）、导入入口/焦点/定位/多选代码未改；"
                       "verify-fast #68：gates 66/66、logic 1,823/0、adapters 39/0；ui-targeted #64 在 head 6f58b89c 15 tests 中 13 通过、2 失败（测试适配/键盘遮挡+AX 超时）→ 测试-only cab98faf 只改这 2 条 → ui-targeted #67 这 2 条 2/0 通过（合计 DownloadsUITests 15/15）；"
                       "ui-targeted #63 FavoritesUITests 4/0（1637fe5c；FavoritesScreen 自该提交未改）；本地 gates 66/66。",
             "evidence": [f"{EV}/local/gates-6f58b89c.log",
                          f"{EV}/ci/verify-fast-68-run.json",
                          f"{EV}/ci/ui-targeted-67-run.json",
                          f"{EV19}/ci/ui-targeted-63-run.json"]},
            {"id": "R4-gates-and-ui-test", "ok": True,
             "detail": "G36 R15/T60 锚点：DownloadsScreen 禁止 focus.wrappedValue/if focus 条件；必须始终有 DownloadHeader/DownloadActionBar/DownloadSearchRow(focus: focus)；"
                       "DownloadHeader 保留 TextField($model.query)+.focused(focus)；新增 2 条红例；TEST_NAMES 新增 testSearchKeepsHeaderBannerAndActionBarLikeFavorites；"
                       "G36 考试全部通过。",
             "evidence": ["tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py",
                          f"{EV}/local/g36-exam.log",
                          "ios-v3/UITests/DownloadsUITests.swift"]},
            {"id": "M8-19-carried", "ok": True,
             "detail": "M8-19 T54（头部滚动收缩共享化移植到发现榜单/详情/收藏页；r32 真机截图 evidence/v3-M8-19/device/r32-*.png；UI #62 2/0；G36 15 条 R15/T54 红例）"
                       "与 T55（asCopy:false 外部文件验证失败→保持现状 B，产品未改导入）继续成立；r36 仅在其上加收藏页 AX 修复（1637fe5c）与下载页搜索聚焦修复（6f58b89c）。"
                       "round1 双裁判 FAIL 的 must_fix 已在 docs/evidence 修正（见 evidence/v3-M8-19/README.md §7 与 evidence/v3-M8-19/judge/verdict-*-round1.json）。",
             "evidence": [f"{EV19}/README.md", f"{EV19}/manifest.json",
                          f"{EV19}/ci/ui-targeted-63-run.json",
                          f"{EV19}/device/r32-downloads-expanded.png",
                          f"{EV19}/device/r32-favorites-compact.png"]},
            {"id": "local-gates", "ok": True,
             "detail": "tools/gates/run_all.py：33 道闸 + 33 场考试 66/66（local/gates-6f58b89c.log，600.4s，exit 0）；G36 gate + 考试通过（local/g36-gate.log、local/g36-exam.log）",
             "evidence": [f"{EV}/local/gates-6f58b89c.log",
                          f"{EV}/local/g36-exam.log",
                          "tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py"]},
            {"id": "ci-verify-fast-68", "ok": True,
             "detail": f"run {verify['id']} head 6f58b89c success：gates/logic/adapters 全 success；gates 66/66、logic 1,823/0、adapters 39/0、A-1 演练通过（logs-{verify['id']}/）；"
                       f"历史：#64（e9faaa70）success；#65/#66 logic 因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；"
                       f"#67（1637fe5c）在新提交后被 #68 取代。",
             "evidence": [f"{EV}/ci/verify-fast-68-run.json",
                          f"{EV}/ci/verify-fast-68-jobs.json",
                          f"{EV}/ci/logs-{verify['id']}/",
                          f"{EV19}/ci/verify-fast-64-run.json"]},
            {"id": "ci-ui-targeted-67", "ok": True,
             "detail": f"run {ui['id']} head cab98faf（test-only；产品代码=6f58b89c）success：2 tests / 0 failures / TEST SUCCEEDED（testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent + testSearchKeepsHeaderBannerAndActionBarLikeFavorites，即 #64 中仅有的 2 条失败用例在测试-only 适配后通过；其余 13 条已在 #64 于产品 head 6f58b89c 通过，合计 DownloadsUITests 15/15）；"
                       f"#64（head 6f58b89c）15 tests / 2 failures：旧搜索过滤用例在头部保留+键盘下等结果行被挤出可视区、新用例 AX scroll-to-visible 超时 → 测试-only cab98faf 改坐标点搜索/收键盘后断言，产品代码未改；"
                       f"历史 #65（head cab98faf）macOS runner 排队 15 分钟未获取 cancelled（非代码/测试失败）；#66 全类重跑已启动后我方取消（改为只重跑受影响 2 方法增量，产品未改）；#62（2 方法 2/0，head 6f5a9552）、#61（15/2）、#60（32/1）为测试问题修复历史。",
             "evidence": [f"{EV}/ci/ui-targeted-67-run.json",
                          f"{EV}/ci/ui-targeted-67-jobs.json",
                          f"{EV}/ci/ui-targeted-64-run.json",
                          f"{EV}/ci/logs-{ui['id']}/",
                          f"{EV19}/ci/ui-targeted-62-run.json"]},
            {"id": "ci-ui-targeted-63", "ok": True,
             "detail": f"run {ui63['id']} head 1637fe5c success：FavoritesUITests 4 tests / 0 failures / TEST SUCCEEDED（含 testFavoritesHeaderKeepsPageIdentifierWhenCollapsed）；"
                       f"FavoritesScreen 自 1637fe5c 到最终 6f58b89c 未改（git diff 核对）。",
             "evidence": [f"{EV19}/ci/ui-targeted-63-run.json",
                          f"{EV19}/ci/ui-targeted-63-jobs.json",
                          f"{EV19}/ci/logs-{ui63['id']}/"]},
            {"id": "ci-fast-ipa-36", "ok": True,
             "detail": f"run {ipa_run['id']} head 6f58b89c success；r36 IPA 6,960,575 B / sha256 7daea03b…，main binary 23,070,256 B / a27e33a7…，audit 16/16（2.5.20 / 23）；"
                       "历史 #35 r35（1637fe5c）与 #32 r32（e9faaa70）仅候选未发布；#34 cancelled；#31/#59 编译失败已由 e9faaa70 修复。",
             "evidence": [f"{EV}/ipa/audit-fast-ipa-36.json",
                          f"{EV}/ci/fast-ipa-36-run.json",
                          f"{EV}/ci/fast-ipa-36-jobs.json",
                          f"{EV}/ci/logs-{ipa_run['id']}/"]},
            {"id": "device-r36", "ok": True,
             "detail": "r36（2.5.20/23，6f58b89c）经全能签签名安装成功（device/install-r36-sign.log：2026-12-28 23:54:28 Installation succeed + launched）；"
                       "真机完成 T60 搜索对齐收藏页验证（展开/中间/紧凑三态 + 输入过滤 + 回顶恢复 + 收藏页对照 + 录屏），"
                       "并见库 680 首 / 45 小时 31 分 / 25 GB 完好；重启后清空搜索词状态干净 r36-13。"
                       "M8-19 列表头部收缩真机截图来自 r32（evidence/v3-M8-19/device/），r36 相对 r32 只改收藏页 AX 与下载页搜索焦点。",
             "evidence": [f"{EV}/device/install-r36-sign.log",
                          f"{EV}/device/r36-02-search-focused-expanded.png",
                          f"{EV}/device/r36-06-search-focused-mid.png",
                          f"{EV}/device/r36-08-search-focused-compact.png",
                          f"{EV}/device/r36-t60-downloads-search.mp4",
                          f"{EV19}/device/r32-chart-expanded.png"]},
            {"id": "kb-check", "ok": True,
             "detail": "python tools/dev/kb.py check 通过：35 张路径卡；产品轮 KB：M8-19 T54/T55 更新既有卡 KB-0035/KB-0012（无新增卡）；"
                       "M8-20 T60 更新既有卡 KB-0034/KB-0035/KB-0012（无新增卡；口径变更：搜索聚焦保留头部、旧 M8-7 #6 折叠口径 SUPERSEDED）；"
                       "交付/仓库展示/发布收尾阶段 KB 未新增（纯文档/发布整理，复用既有卡）。",
             "evidence": ["docs/knowledge/index.json", f"{EV}/local/kb-check.log",
                          "docs/knowledge/paths/KB-0034-import-flow-reverted-and-download-header-layout.md",
                          "docs/knowledge/paths/KB-0035-scroll-linked-header-smoothness.md"]},
            {"id": "docs-and-repo", "ok": True,
             "detail": "README 全面重写（iOS v3 主端 / 架构图 / 真机拼图 / 12 张图 / 本地链接）；docs/ARCHITECTURE、QUICKSTART、RELEASE、FAQ、docs/README 与旧端历史标注完成；"
                       "全部切到 2.5.20 (23) / r36 / 6f58b89c / fast-ipa #36 / verify #68 / UI #67+#64/#63 / audit 16/16；"
                       "GitHub main + Release v2.5.20（仅 r36 IPA）+ 飞书发群在双裁判 PASS 后执行（delivery/*.json 记录）。Android/Windows 未发布。",
             "evidence": ["README.md", "docs/images/v3/architecture.svg", "docs/images/v3/gallery-1.png",
                          "docs/images/v3/gallery-2.png", "docs/ARCHITECTURE.md", "docs/QUICKSTART.md",
                          "docs/RELEASE.md"]},
        ],
        "ipa": {
            "final_r36": {
                "file": f"{EV}/ipa/{IPA_NAME}",
                "bytes": ipa_bytes,
                "sha256": ipa_sha,
                "main_binary": {"bytes": MAIN_BYTES, "sha256": MAIN_SHA},
                "audit": f"{EV}/ipa/audit-fast-ipa-36.json",
                "commit": PRODUCT,
                "ci_run": f"fast-ipa #36 / {ipa_run['id']}",
                "signed_install": f"{EV}/device/install-r36-sign.log",
            },
            "superseded_r35": {
                "file": f"{EV19}/ipa/JZ-Music-v2.5.19-1637fe5-r35-ios-unsigned.ipa",
                "bytes": 6959870,
                "sha256": "d9fb810caa4d359bcd18bbbc67cd1a2dd045fd54abe11f6534e1db820539e8e9",
                "note": "候选包，未发群/未 Release/未装真机；被 2.5.20 r36 取代（T60 新需求）。",
            },
            "superseded_r32": {
                "file": f"{EV19}/ipa/JZ-Music-v2.5.19-e9faaa7-r32-ios-unsigned.ipa",
                "bytes": 6958857,
                "sha256": "6410dbf09d0f72a9c28bc378de21be875c470af16810bec5a5ae0cc25fe9801b",
                "note": "候选包，未发群/未 Release；功能裁判 R5 发现收藏页紧凑态丢 screen.favorites 后作废。",
            },
            "history": "r33（5f535d15，diag/asCopy-inplace）仅用于 asCopy:false 真机验证，不合并、不发群。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone 15",
            "ios": "27.2.1",
            "installed": "2.5.20 (23) r36 (6f58b89c) 经全能签签名安装 2026-12-28 23:54:28 Installation succeed（install-r36-sign.log）；此前 r32 装过真机",
            "evidence": f"{EV}/device/",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": history,
        "delivery": {"lark": lark, "github_release": release},
        "residuals": [
            "T60 搜索点击没有做逐帧时延量测：真机以三态截图（展开/中间/紧凑）+ 录屏（387 帧联系表）证明头部不再被条件卸载/消失，UI #64（13/15 通过）+ #67（2 条适配后 2/0）钉住头部保留与过滤；未量化点击到键盘的帧间隔。",
            "下载页键盘弹出后头部保留会占用更高空间（与收藏页同款口径）：结果区更小、列表向键盘下方延伸；这是老板明确要求（搜索时不隐藏图标/直接搜）。",
            "r36 只改了收藏页紧凑态 AX + 下载页搜索焦点条件 + 版本号（测试-only cab98faf 只改 DownloadsUITests 的等待/点击方式，不改产品）；M8-19 的发现榜单/详情/收藏页头部收缩真机截图来自 r32（e9faaa70，产品代码相同，除上述两处）；"
            "UI #63 FavoritesUITests 4/0 在 1637fe5c 上（FavoritesScreen 之后未改）；DownloadsUITests 增量：#64（head 6f58b89c）13/15 通过、2 条失败（旧过滤用例键盘遮挡+新用例 AX 超时）→ 测试-only cab98faf 只改这 2 条 → #67（2 方法）2/0 通过，合计 15/15；未重跑 DiscoverUITests/全量 UI（#62 2 方法 2/0 在 6f5a9552，Discover 产品代码之后未改）。",
            "歌手页 / 已导入歌单详情 / 最新单曲未拍真机（共享 HeaderScrollCollapse 文字块 + Hero + G36 锚点）；酷我/网易热歌、B 站、酷我歌单、收藏、下载有真机截图。",
            "逐帧滚动顺滑度未对每个页面量测；沿用 240pt/ease-out 唯一策略 + UI 中间态断言 + 下载页既有逐帧数据（r28/r30 17.4→40.4Hz）。",
            "iOS 17 无 onScrollGeometryChange：头部保持展开、不崩溃（真机/CI 均为 iOS 18+）。",
            "导入：系统 asCopy:true 大文件批量复制等待仍在；asCopy:false 对 App 外文件也不回调（r33 diag 真机）；老板已选 B；本轮不改导入入口/选择器。",
            "外部测试文件清理输出与 Download_backup 删除前原始文件数/大小未在证据包留档（delete-backup.log 只记录 present→absent、Music/records 680、目录）——相关数字已从交付声称中删除或改为证据支持表述。",
            "verify-fast #67（1637fe5c）在 logic 排队时被新提交的 #68 取代；#66/#65 logic 因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；最终 #68 全绿（head 6f58b89c；其后仅测试-only cab98faf 改 UITests，产品/Core/闸锚点未变）。",
            "KB：产品轮已更新既有卡 KB-0034/KB-0035/KB-0012（无新增卡）；交付/仓库展示/发布收尾阶段未新增（纯文档/发布整理，复用既有卡）。",
            "r32/r35 均未发群/未 Release；最终 Release 只发 r36（v2.5.20）；Android / Windows 不发布。",
            "功能裁判 round2（verdict-functional-round2.json，PASS）完成于证据裁判前；其 notes 中提到的旧版 judge-request-evidence「#65→52342298929 15/0」文本已在证据裁判复核前修正为真实链（#64 13/15 + #65 cancelled + #66 cancelled + #67 2/0 success），功能判据与 PASS 结论不依赖该旧文本。",
            "版本号说明：一次性 diag 分支 r33（5f535d15，用于 asCopy:false 外部文件真机验证，仅改 DocumentPickerLive，不合并/未发布/未装回最终）当时也标 2.5.20 (23)；"
            "最终 r36 同为 2.5.20 (23) 但为不同二进制（6,960,575 B，sha256 7daea03b…；r33 diag 6,958,794 B）。Release/发群只发 r36；r33 diag 仅作验证历史。",
        ],
        "docs": [
            "docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md",
            "docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md",
            "docs/dev/v3-M8-20-plan.md",
            "docs/dev/v3-M8-19-plan.md",
            "CHANGELOG.md",
            "docs/dev/HANDOFF.md",
            "README.md",
            "docs/README.md",
            "docs/ARCHITECTURE.md",
            "docs/QUICKSTART.md",
            "docs/RELEASE.md",
            "docs/FAQ.md",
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
