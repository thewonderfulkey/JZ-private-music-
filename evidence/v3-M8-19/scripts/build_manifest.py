#!/usr/bin/env python3
# 历史脚本（M8-19 r35 候选时期）；最终候选 manifest 由 evidence/v3-M8-20/scripts/build_manifest.py 生成，
# 最终 manifest = evidence/v3-M8-20/manifest.json；本目录 manifest.json 为指向最终 manifest 的指针。
"""生成 evidence/v3-M8-19/manifest.json（最终包 r35 / 产品提交 1637fe5c）。

生成前核对 CI 结论/HEAD、本地闸与 G36、KB、IPA 审计与指纹；任何一项不是预期结果直接报错，不写 manifest。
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
EV = "evidence/v3-M8-19"
PRODUCT = "1637fe5c"
TEST_FIX = "6f5a9552"
VERSION = "2.5.19 (22)"
IPA_NAME = "JZ-Music-v2.5.19-1637fe5-r35-ios-unsigned.ipa"
IPA_BYTES = 6959870
IPA_SHA = "d9fb810caa4d359bcd18bbbc67cd1a2dd045fd54abe11f6534e1db820539e8e9"
MAIN_BYTES = 23071616
MAIN_SHA = "7e97377cc501aa89553ac37d90df8acb39edbd2bfbce8f0ea15662df7322d9b3"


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


def find_log(run_id: int, needle: str) -> str:
    logdir = ROOT / EV / "ci" / f"logs-{run_id}"
    for p in sorted(logdir.glob("*.txt")):
        t = p.read_text(encoding="utf-8", errors="replace")
        if needle in t:
            return t
    raise AssertionError(f"logs-{run_id} 找不到包含 {needle!r} 的日志")


def require_ci(label: str, tag: str, head_prefix: str) -> dict:
    run = load(f"{EV}/ci/{tag}-run.json")
    jobs = load(f"{EV}/ci/{tag}-jobs.json")
    assert run and jobs, f"{label} 缺少 run/jobs JSON"
    assert run["status"] == "completed" and run["conclusion"] == "success", (
        f"{label} 不是 success：{run['status']}/{run['conclusion']}")
    assert run["head_sha"].startswith(head_prefix), f"{label} head 不是 {head_prefix}：{run['head_sha']}"
    for job in jobs["jobs"]:
        assert job["conclusion"] == "success", f"{label} job 未绿：{job['name']}={job['conclusion']}"
    assert (ROOT / EV / "ci" / f"logs-{run['id']}").is_dir(), f"{label} 缺少日志目录"
    return run


def main() -> int:
    head = git("rev-parse", "--short", "HEAD")
    ev_dir = ROOT / EV

    verify = require_ci("verify-fast #67", "verify-fast-67", PRODUCT)
    ui = require_ci("ui-targeted #63", "ui-targeted-63", PRODUCT)
    ipa_run = require_ci("fast-ipa #35", "fast-ipa-35", PRODUCT)

    find_log(verify["id"], "Executed 1823 tests, with 0 failures")
    find_log(verify["id"], "全绿：33 道闸 + 33 场考试，共 66 项")
    find_log(verify["id"], "执行 39 条适配器测试")
    ui_log = find_log(ui["id"], "TEST SUCCEEDED")
    assert "Executed 4 tests, with 0 failures" in ui_log, "UI #63 日志不是 4 tests / 0 failures"
    assert "testFavoritesHeaderKeepsPageIdentifierWhenCollapsed" in ui_log, "UI #63 未跑收藏页 AX 用例"

    ui62 = load(f"{EV}/ci/ui-targeted-62-run.json")
    assert ui62 and ui62["conclusion"] == "success", "ui-targeted #62 历史成功记录缺失"
    find_log(ui62["id"], "Executed 2 tests, with 0 failures")
    ui61 = load(f"{EV}/ci/ui-targeted-61-run.json")
    assert ui61 and ui61["conclusion"] == "failure", "ui-targeted #61 历史失败记录缺失"
    find_log(ui61["id"], "Executed 15 tests")
    ui60 = load(f"{EV}/ci/ui-targeted-60-run.json")
    assert ui60 and ui60["conclusion"] == "failure", "ui-targeted #60 历史失败记录缺失"
    find_log(ui60["id"], "Executed 32 tests")

    gates = text(f"{EV}/local/gates-1637fe5c.log")
    assert "全绿：33 道闸 + 33 场考试，共 66 项；用时 563.4s" in gates, "local/gates-1637fe5c.log 不是 66/66"
    g36 = text(f"{EV}/local/g36-after-axfix.log")
    assert "G36 考试：全部通过" in g36, "G36 修复后考试未通过"
    kb = subprocess.run([sys.executable, "tools/dev/kb.py", "check"], cwd=ROOT,
                        capture_output=True, text=True, encoding="utf-8")
    assert kb.returncode == 0 and "35" in kb.stdout, f"kb.py check 失败：{kb.stdout}\n{kb.stderr}"

    audit = load(f"{EV}/ipa/audit-fast-ipa-35.json")
    assert audit and audit.get("ok") is True, "audit-fast-ipa-35 未通过"
    assert audit.get("xcconfig") == {"MARKETING_VERSION": "2.5.19",
                                     "CURRENT_PROJECT_VERSION": "22"}, "audit 版本不符"
    assert len(audit["checks"]) == 16 and all(c["ok"] for c in audit["checks"]), "audit 不是 16/16"
    ipa_path = ev_dir / "ipa" / IPA_NAME
    assert ipa_path.is_file(), "缺少 r35 IPA 本地文件"
    ipa_bytes = ipa_path.stat().st_size
    ipa_sha = sha(ipa_path)
    assert (ipa_bytes, ipa_sha) == (IPA_BYTES, IPA_SHA), "r35 IPA 指纹不符"
    assert ipa_sha == audit["ipa"]["sha256"], "r35 IPA 哈希与 audit 不一致"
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
        v = load(f"{EV}/judge/{fname}")
        if v:
            history.append({"role": role, "file": f"evidence/v3-M8-19/judge/{fname}",
                            "verdict": v.get("verdict"), "must_fix": len(v.get("must_fix", []))})

    manifest = {
        "round": "v3-M8-19",
        "generated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "branch": git("rev-parse", "--abbrev-ref", "HEAD"),
        "version": VERSION,
        "base_commit": "086b48e0",
        "head": head,
        "product_commit": PRODUCT,
        "test_fix_commits": ["734a7128", TEST_FIX],
        "note": "最终包 r35 = 2.5.19 (22)；产品提交 1637fe5c（e9faaa70 + 收藏页紧凑态 screen.favorites 两态 AX 修复）；"
                "测试-only 提交 734a7128 / 6f5a9552（UI 用例等待数据/阈值/方法级 runner）。"
                "旧候选 r32 已被 r35 取代（未发群/未 Release）。",
        "task": "T54 下载页头部滚动收缩共享化并移植到发现榜单/详情/收藏页（含收藏页紧凑态 screen.favorites）；T55 导入卡顿真机验证（asCopy:false 外部文件失败，保持现状 B）",
        "criteria": [
            {"id": "R1-header-collapse-charts", "ok": True,
             "detail": "共享一套 HeaderScrollCollapseState/Observer/TextBlock（240pt + ease-out）；真机 r32：酷我热歌展开→40pt→紧凑→回顶（r32-chart-*）、B 站只缩标题（r32-bili-*）；G36 T54 锚点 + 15 条 R15/T54 红例；UI 历史 #60 32/1 → #61 15/2 → 6f5a9552 测试修复 → #62 精确 2 方法 2/0；新最终包 FavoritesUITests 4/0 见 #63",
             "evidence": ["evidence/v3-M8-19/device/r32-chart-expanded.png",
                          "evidence/v3-M8-19/device/r32-chart-mid40.png",
                          "evidence/v3-M8-19/device/r32-chart-compact.png",
                          "evidence/v3-M8-19/device/r32-chart-restored.png",
                          "evidence/v3-M8-19/device/r32-bili-expanded.png",
                          "evidence/v3-M8-19/device/r32-bili-compact.png",
                          "tools/gates/g36_m8_10_contracts.py",
                          "evidence/v3-M8-19/ci/ui-targeted-62-run.json"]},
            {"id": "R2-hero-collapse-details", "ok": True,
             "detail": "酷我歌单真机 r32：封面 112→28 + 文字两态 + 操作行/搜索框不变（r32-playlist-*.png）；网易歌单共用 PlaylistDetailHero；歌手页/已导入歌单/最新单曲共用同一套共享文字块 + G36 T54 锚点，未逐页拍真机（residual）",
             "evidence": ["evidence/v3-M8-19/device/r32-playlist-expanded.png",
                          "evidence/v3-M8-19/device/r32-playlist-compact.png",
                          "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Detail/PlaylistDetailHero.swift",
                          "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Detail/ArtistDetailHero.swift"]},
            {"id": "R3-favorites-header", "ok": True,
             "detail": "收藏页真机 r32：大标题压缩淡出、96 心形头图→28、紧凑单行、按钮/搜索固定；功能裁判发现收起后 `screen.favorites` 消失 → 1637fe5c 修复：展开层 `headerCollapse < 0.5 ? screen.favorites : screen.favorites.expanded`、紧凑层容器 `collapse >= 0.5 ? screen.favorites : screen.favorites.compact`（children .contain）；UI #63 FavoritesUITests 4/0（含 testFavoritesHeaderKeepsPageIdentifierWhenCollapsed）；G36 锚点 + 1 条新红例",
             "evidence": ["evidence/v3-M8-19/device/r32-favorites.png",
                          "evidence/v3-M8-19/device/r32-favorites-compact.png",
                          "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift",
                          "ios-v3/UITests/FavoritesUITests.swift",
                          "evidence/v3-M8-19/ci/ui-targeted-63-run.json",
                          "evidence/v3-M8-19/local/g36-after-axfix.log"]},
            {"id": "R4-header-only-rerender-structure", "ok": True,
             "detail": "结构：HeaderScrollCollapseState + HeaderScrollCollapseObserver + HeaderCollapseTextBlock；DownloadsScreen/DiscoverListScaffold/FavoritesScreen body 不读 collapse；G36 T54 禁止 @State headerCollapse / 第二套状态 / 整页读 collapse；15 条 R15/T54 红例（含收藏页收起丢 screen.favorites）；A-1 方向演练通过",
             "evidence": ["ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Shared/HeaderScrollCollapse.swift",
                          "tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py",
                          "evidence/v3-M8-19/local/g36-after-axfix.log"]},
            {"id": "R5-ax-and-regression", "ok": True,
             "detail": "AX 两态只暴露激活层正式标识（非激活层 .expanded/.compact）；收藏页收起后 `screen.favorites` 唯一存在 + favorites.banner.title/count 保留（UI #63 4/0）；UI #62 2/0（chart header + artist alias）；UI #60 Downloads 14/0、Favorites 3/0、Discover 仅新增用例失败（测试问题，6f5a9552 修复）；真机 r32 下载/收藏回归；verify-fast #67 gates/logic/adapters 全绿",
             "evidence": ["evidence/v3-M8-19/ci/ui-targeted-63-run.json",
                          "evidence/v3-M8-19/ci/ui-targeted-62-run.json",
                          "evidence/v3-M8-19/ci/ui-targeted-60-run.json",
                          "evidence/v3-M8-19/device/r32-downloads-expanded.png",
                          "evidence/v3-M8-19/device/r32-downloads-compact.png"]},
            {"id": "R6-import-validation", "ok": True,
             "detail": "r33 diag（5f535d15，asCopy:false）外部文件 46s 无 picker.callback → 取消 → 未导入提示（diag/import-log-r33-diag-tail.txt + d2/d4/d5/d6/d7/d8.png）；对照 r32 asCopy:true callback 1、跳过重复 1 首、records 680（import-log-tail.txt：presented 12:21:42Z → callback 12:24:37Z，点击“打开”时刻未留档）；失败后按老板口径停下；老板 21:30 选 B 保持现状（A 不落码，产品导入未改）",
             "evidence": ["evidence/v3-M8-19/diag/import-log-r33-diag-tail.txt",
                          "evidence/v3-M8-19/diag/d6-after-open-04.png",
                          "evidence/v3-M8-19/diag/d7-after-open-2s.png",
                          "evidence/v3-M8-19/diag/d8-after-dismiss.png",
                          "evidence/v3-M8-19/device/import-baseline-asCopyTrue/"]},
            {"id": "R7-scope-data-clean", "ok": True,
             "detail": "未改导入产品入口/参数，不增 App 内直导入口，不改 DocumentPickerLive(产品)/ImportSheet/LocalLibraryModel/ImportEngine；外部测试文件用 svc.rm 删除（清理输出未在本证据包留档）；设备装回 r32；同轮老板授权删除 Download_backup：delete-backup.log 记录删前 present、Download/Music 680 文件、records 680、localPath 前缀全部 Download/Music/ → rm 成功 → 删后 absent、Music 680、records 680、Download 目录仍 Music/Cover/Lyrics；备份原始文件数/大小未在本证据包留档；Downloads-after-delete.json payload 680 条",
             "evidence": ["evidence/v3-M8-19/device/delete-backup.log",
                          "evidence/v3-M8-19/device/Downloads-after-delete.json",
                          "evidence/v3-M8-19/device/reinstall-r32-after-diag.log",
                          "evidence/v3-M8-19/device/install-r32-sign.log"]},
            {"id": "local-gates", "ok": True,
             "detail": "tools/gates/run_all.py：33 道闸 + 33 场考试 66/66（local/gates-1637fe5c.log，563.4s，exit 0）；G36 gate + 考试通过（local/g36-after-axfix.log）",
             "evidence": ["evidence/v3-M8-19/local/gates-1637fe5c.log",
                          "evidence/v3-M8-19/local/g36-after-axfix.log",
                          "tools/gates/g36_m8_10_contracts.py",
                          "tools/gates/g36_m8_10_contracts_test.py"]},
            {"id": "ci-verify-fast-67", "ok": True,
             "detail": f"run {verify['id']} head 1637fe5c success：gates/logic/adapters 全 success；gates 66/66、logic 1,823/0、adapters 39/0（logs-{verify['id']}/）；历史 #66/#65 logic 因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；#64（head e9faaa70）success",
             "evidence": ["evidence/v3-M8-19/ci/verify-fast-67-run.json",
                          "evidence/v3-M8-19/ci/verify-fast-67-jobs.json",
                          f"evidence/v3-M8-19/ci/logs-{verify['id']}/",
                          "evidence/v3-M8-19/ci/verify-fast-64-run.json"]},
            {"id": "ci-ui-targeted-63", "ok": True,
             "detail": f"run {ui['id']} head 1637fe5c success：FavoritesUITests 4 tests / 0 failures / TEST SUCCEEDED（含 testFavoritesHeaderKeepsPageIdentifierWhenCollapsed）；历史 #62（run {ui62['id']}，head 6f5a9552）2/0；#61（15/2，测试阈值/等待）与 #60（32/1，新增用例 40pt）均为测试问题并已由 734a7128 + 6f5a9552 修复；产品包由 r32 升至 r35 仅 FavoritesScreen AX 改变",
             "evidence": ["evidence/v3-M8-19/ci/ui-targeted-63-run.json",
                          "evidence/v3-M8-19/ci/ui-targeted-63-jobs.json",
                          f"evidence/v3-M8-19/ci/logs-{ui['id']}/",
                          "evidence/v3-M8-19/ci/ui-targeted-62-run.json",
                          "evidence/v3-M8-19/ci/ui-targeted-61-run.json",
                          "evidence/v3-M8-19/ci/ui-targeted-60-run.json"]},
            {"id": "ci-fast-ipa-35", "ok": True,
             "detail": f"run {ipa_run['id']} head 1637fe5c success；r35 IPA 6,959,870 B / sha256 d9fb810c…，main binary 23,071,616 B / 7e97377c…，audit 16/16（2.5.19 / 22）；历史 #34 cancelled（runner 排队，非代码）；#32 r32 候选（e9faaa70）已被 r35 取代；#31/#59 编译失败已由 e9faaa70 修复",
             "evidence": ["evidence/v3-M8-19/ipa/audit-fast-ipa-35.json",
                          "evidence/v3-M8-19/ci/fast-ipa-35-run.json",
                          "evidence/v3-M8-19/ci/fast-ipa-35-jobs.json",
                          f"evidence/v3-M8-19/ci/logs-{ipa_run['id']}/",
                          "evidence/v3-M8-19/ci/fast-ipa-34-run.json"]},
            {"id": "device-r32-and-final-r35", "ok": True,
             "detail": "r32（2.5.19/22，e9faaa70）已装真机（20:42:10 Installation succeed；iPhone 15 / iOS 27.2.1）并完成酷我热歌/B 站/歌单/收藏/下载回归与 C1–T55 证据；最终 r35（1637fe5c，仅收藏页 AX 修复）未重新真机安装（本机局域网未发现全能签服务），其 AX 修复由 ui-targeted #63 FavoritesUITests 4/0 与 G36 红例/锚点验证；r32→r35 无视觉改动",
             "evidence": ["evidence/v3-M8-19/device/install-r32-sign.log",
                          "evidence/v3-M8-19/device/reinstall-r32-after-diag.log",
                          "evidence/v3-M8-19/device/r32-01-discover.png",
                          "evidence/v3-M8-19/ci/ui-targeted-63-run.json"]},
            {"id": "kb-check", "ok": True,
             "detail": "python tools/dev/kb.py check 通过：35 张路径卡；产品实现轮（T54/T55）已更新既有卡 KB-0035 / KB-0012（无新增卡）；交付/仓库展示/发布收尾阶段 KB 判定未更新（纯文档/发布整理，复用既有卡）——见 plan §5 与 HANDOFF §5b",
             "evidence": ["docs/knowledge/index.json", "evidence/v3-M8-19/local/kb-check.log"]},
            {"id": "docs-and-repo", "ok": True,
             "detail": "README 全面重写（iOS v3 主端 / 架构图 / 真机拼图 / 12 张图 / 本地链接已检）；docs/ARCHITECTURE.md、QUICKSTART、RELEASE、FAQ、docs/README.md 与旧端历史标注完成；GitHub main + Release 结果见 delivery/（执行后生成）；Android/Windows 未发布",
             "evidence": ["README.md", "docs/images/v3/architecture.svg", "docs/images/v3/gallery-1.png",
                          "docs/images/v3/gallery-2.png", "docs/ARCHITECTURE.md"]},
        ],
        "ipa": {
            "final_r35": {
                "file": f"evidence/v3-M8-19/ipa/{IPA_NAME}",
                "bytes": ipa_bytes,
                "sha256": ipa_sha,
                "main_binary": {"bytes": MAIN_BYTES, "sha256": MAIN_SHA},
                "audit": "evidence/v3-M8-19/ipa/audit-fast-ipa-35.json",
                "commit": PRODUCT,
                "ci_run": f"fast-ipa #35 / {ipa_run['id']}",
            },
            "superseded_r32": {
                "file": "evidence/v3-M8-19/ipa/JZ-Music-v2.5.19-e9faaa7-r32-ios-unsigned.ipa",
                "bytes": 6958857,
                "sha256": "6410dbf09d0f72a9c28bc378de21be875c470af16810bec5a5ae0cc25fe9801b",
                "note": "候选包，未发群/未 Release；功能裁判发现收藏页紧凑态丢 screen.favorites 后由 r35 取代",
            },
            "history": "r33（2.5.20/23，diag 5f535d15）仅用于 asCopy:false 真机验证，不合并、不发群。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E",
            "model": "iPhone 15",
            "ios": "27.2.1",
            "installed": "2.5.19 (22) r32 (e9faaa70) 2026-12-28 20:42:10 Installation succeed；最终 r35 未重新真机安装（局域网未发现全能签服务）",
            "evidence": "evidence/v3-M8-19/device/",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": history,
        "residuals": [
            "最终包 r35（1637fe5c）只修了收藏页紧凑态 screen.favorites 的 AX 标识；r32 已在真机安装/验证（截图/日志均来自 r32）；r35 未重新真机安装（本机局域网 192.168.2.0/24 未发现全能签无线传输服务），AX 修复由 FavoritesUITests #63 4/0 + G36 红例覆盖。",
            "歌手页 / 已导入歌单详情 / 最新单曲未拍真机：共享同一套 HeaderScrollCollapse 文字块 + Hero 组件 + G36 T54 锚点；酷我/网易热歌、B 站、酷我歌单、收藏、下载已真机覆盖。",
            "逐帧顺滑度未对每个页面量测；沿用 240pt/ease-out 唯一策略 + UI 中间态断言 + 下载页既有逐帧数据。",
            "iOS 17 无 onScrollGeometryChange：头部保持展开、不崩溃（真机/CI 均为 iOS 18+）。",
            "导入：系统 asCopy:true 大文件批量复制等待仍在；asCopy:false 对 App 外文件也不回调（r33 diag 真机）；老板已选 B；本轮不改导入入口/选择器。",
            "外部测试文件清理输出未在本证据包留档；Download_backup 删除前的原始文件数/大小未在本证据包留档（delete-backup.log 只记录 present→absent、Music/records 680、目录）——相关数字已从交付声称中删除或改为证据支持的表述。",
            "verify-fast #67（1637fe5c）：若 logic 通过则全绿；#66/#65 的 logic 曾因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；#64（e9faaa70）全绿。",
            "ui-targeted 历史：#60 32/1、#61 15/2（测试断言/等待问题）已由 734a7128 + 6f5a9552 修复；#62 精确 2 方法 2/0；#63 FavoritesUITests 4/0（含新增 AX 用例）。未重跑整类 DiscoverUITests / 全量 UI。",
            "KB：产品实现轮已更新既有卡 KB-0035/KB-0012（无新增卡）；交付/仓库展示/发布收尾阶段未更新（纯文档/发布整理，复用既有卡）。",
        ],
        "docs": [
            "docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md",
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
