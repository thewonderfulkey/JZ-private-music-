#!/usr/bin/env python3
"""重建 evidence/v3-M8-24/manifest.json（r44 = 2.5.24 (31)，产品提交 7201877f）。"""
from __future__ import annotations

import hashlib
import json
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-24"
PRODUCT = "7201877f"
BASE = "4ec966bd"
VERSION = "2.5.24 (31)"
IPA_NAME = "JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa"
RUN_NUMBER = 44
RUN_ID = 52888089923
VERIFY_RUN = 101
VERIFY_RUN_ID = 52888089936
UI_RUN = 97
UI_RUN_ID = 52889881395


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


def main() -> int:
    ipa = ROOT / EV / "ipa" / IPA_NAME
    assert ipa.exists(), f"缺 IPA: {ipa}"
    ipa_bytes = ipa.stat().st_size
    ipa_sha = sha(ipa)
    audit = load(f"{EV}/ipa/audit-ipa-r44.json")
    assert audit and audit.get("ok") and all(c["ok"] for c in audit["checks"]), "ipa audit 未全绿"
    assert audit["ipa"]["sha256"] == ipa_sha and audit["ipa"]["bytes"] == ipa_bytes, "audit 与 IPA 不一致"
    with zipfile.ZipFile(ipa) as z:
        bin_name = "Payload/JZMusicHelper.app/JZMusicHelper"
        main_bytes = z.getinfo(bin_name).file_size
        main_sha = hashlib.sha256(z.read(bin_name)).hexdigest()

    verify_run = load(f"{EV}/ci/verify-fast-{VERIFY_RUN}-run.json")
    verify_jobs = load(f"{EV}/ci/verify-fast-{VERIFY_RUN}-jobs.json")
    ipa_run = load(f"{EV}/ci/ipa-{RUN_NUMBER}-run.json")
    ipa_jobs = load(f"{EV}/ci/ipa-{RUN_NUMBER}-jobs.json")
    ui_run = load(f"{EV}/ci/ui-targeted-{UI_RUN}-run.json")
    ui_jobs = load(f"{EV}/ci/ui-targeted-{UI_RUN}-jobs.json")
    assert verify_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in verify_jobs["jobs"]), \
        "verify-fast 未全绿"
    assert ipa_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in ipa_jobs["jobs"]), \
        "ipa 未绿"
    assert ui_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in ui_jobs["jobs"]), \
        "ui-targeted 未绿"

    files = []
    for p in sorted((ROOT / EV).rglob("*")):
        if not p.is_file() or "__pycache__" in p.parts:
            continue
        if p == ROOT / EV / "manifest.json" or p.name.endswith(".pyc"):
            continue
        if p.suffix in (".rtp", ".h265"):
            continue
        if "frames" in p.parts:
            continue
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})
    extra = [
        "README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
        "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
        "ios-v3/App/Version.xcconfig",
        "docs/dev/v3-M8-24-plan.md", "docs/dev/HANDOFF.md",
        "docs/requirements/2026-12-31-收藏页底部抖动与纯音乐空态图标.md",
        "AGENTS.md",
        "docs/dev/HANDOFF-TEMPLATE.md",
        "docs/knowledge/README.md",
        "docs/knowledge/index.json",
        "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
        "docs/knowledge/paths/KB-0050-instrumental-lyrics-empty-state.md",
        "docs/knowledge/paths/KB-0052-short-list-bounce-header-collapse-jitter.md",
        "docs/knowledge/paths/KB-0053-risk-reporting-gate-actionable-only.md",
        "docs/knowledge/paths/KB-0054-user-proposal-challenge-and-alternative.md",
        "docs/knowledge/paths/KB-0055-knowledge-index-summary-changes-progressive-disclosure.md",
        "docs/knowledge/paths/KB-0056-self-hosted-stream-resolver-feasibility.md",
        "tools/dev/kb.py",
        "tools/dev/kb_lib.py",
        "tools/gates/g37_knowledge_base.py",
        "tools/gates/g37_knowledge_base_test.py",
        "tools/gates/README.md",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/FailureCopy.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/GenreVocabulary.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadHeaderScrollPolicyTests.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Shared/HeaderScrollCollapse.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/LyricsPane.swift",
        "tools/gates/g36_m8_10_contracts.py",
        "tools/gates/g36_m8_10_contracts_test.py",
        "tools/dev/test_baseline.txt",
    ]
    seen = {f["path"] for f in files}
    for rel in extra:
        p = ROOT / rel
        assert p.exists(), f"缺 extra 文件: {rel}"
        if rel not in seen:
            files.append({"path": rel, "bytes": p.stat().st_size, "sha256": sha(p)})
            seen.add(rel)

    jdv = load(f"{EV}/judge/verdict-evidence.json")
    jfv = load(f"{EV}/judge/verdict-functional.json")
    judge_history = []
    jdir = ROOT / EV / "judge"
    if jdir.exists():
        for hp in sorted(jdir.glob("verdict-*-round*.json")):
            hv = json.loads(hp.read_text(encoding="utf-8"))
            judge_history.append({"role": hv.get("role"),
                                  "file": str(hp.relative_to(ROOT)).replace("\\", "/"),
                                  "verdict": hv.get("verdict"),
                                  "must_fix": hv.get("must_fix", [])})
    release = load(f"{EV}/delivery/github-release.json")

    criteria = [
        {"id": "T96-favorites-bottom-jitter", "ok": True,
         "detail": "收藏 5 首（内容与视口几乎同高：内容约 347pt、视口约 386pt；r44 实测约 6pt 可滚，首划一次到底、头部轻收 3.3pt），修复前仍可橡皮筋回弹；HeaderScrollCollapseObserver 把回弹位移当滚动进度，头部高度与回弹位移互相驱动（录屏逐帧：搜索框 339↔345px、第一行 382↔395px，标题 84/85px 稳定）。修法：DownloadHeaderScrollPolicy.clampedOffset 把偏移夹回 [0, max(0, 内容+上下 inset−容器)]（装得下恒 0、可滚动时忽略两端回弹），共享观察器改用之；FavoritesScreen ScrollView 加 .scrollBounceBehavior(.basedOnSize)。单测 +2（回弹两端夹紧 / 内容装得下恒 0）；G36 锚点 + 红例。r44 真机：首划仍会把略超出视口的内容滚到底一次（约 6pt、头部轻收 3.3pt），之后 settled 345 帧（frame 150..494）搜索框/第二行位移 0；截图底部上划位移 0、下划正常回顶。相邻回归：下载页（共享观察器、681 首）滚动后头部收起、回顶恢复（t96-downloads-top/collapsed/backtop-r44.png）。",
         "evidence": [f"{EV}/device/measure_before_user_video.py",
                      f"{EV}/device/capture_favorites_after.py",
                      f"{EV}/device/measure_after_settled.py",
                      f"{EV}/device/r44-favorites/measurements.json",
                      f"{EV}/device/r44-favorites/settled-measurements.json",
                      f"{EV}/device/r44-favorites/r44-favorites-before.png",
                      f"{EV}/device/r44-favorites/r44-favorites-after.png",
                      f"{EV}/device/r44-favorites/r44-drag-up-at-bottom.png",
                      f"{EV}/device/r44-favorites/r44-drag-bottom-state.png",
                      f"{EV}/device/r44-favorites/r44-drag-down-back-top.png",
                      f"{EV}/device/r44-favorites/r44-favorites.hevc",
                      f"{EV}/device/user-recording-12-31_100257_4033224402.mov",
                      f"{EV}/device/t96-downloads-top-r44.png",
                      f"{EV}/device/t96-downloads-collapsed-r44.png",
                      f"{EV}/device/t96-downloads-backtop-r44.png",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadHeaderScrollPolicyTests.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Shared/HeaderScrollCollapse.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift"]},
        {"id": "T97-instrumental-lyrics-no-icon", "ok": True,
         "detail": "LyricsPane.placeholder 加 showsIcon（默认 true，普通无词/失败不变）；纯音乐分支统一走 instrumentalPlaceholder()（showsRetry: false, showsIcon: false），只留「该歌曲为纯音乐，没有歌词」。G36 锚点 + 红例。r44 真机：搜「溺火 特污兔」→ QQ《溺火（纯音乐）》→ 歌词页只显示文字、无留言框图标、无重试；搜「甲乙丙丁 王俊凯」→ 酷狗现场录音行 → 歌词页仍显示留言框图标 +「暂无歌词（词源没有收录）」+「重试」。",
         "evidence": [f"{EV}/device/t97-r44-pure-lyrics.png",
                      f"{EV}/device/t94-r44-normal-nolyrics.png",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/LyricsPane.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/GenreVocabulary.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift"]},
        {"id": "local-gates-core-kb", "ok": True,
         "detail": "本地 gates 66/66（33 闸 + 33 考试，586.3s）、Core/Domain 1,964/0（基线 1,964，+2 滚动夹紧单测）；交付时 KB 52 张，2026-12-31 规则收尾后 KB 54 张（新增 KB-0053/0054，kb.py check 通过）；2026-12-31 T100 索引收尾后 KB 55 张（新增 KB-0055；index 全部补 summary/changes，kb.py check / G37 gate+exam 通过）；2026-12-31 接口容灾/自建取流调研后 KB 56 张（新增 KB-0056；调研报告 docs/dev/2026-12-31-接口失效容灾调研.md、docs/dev/2026-12-31-自建取流端口调研.md；kb.py check 通过）。",
         "evidence": [f"{EV}/local/gates.log", f"{EV}/local/core-tests.log",
                      "tools/dev/test_baseline.txt", "docs/knowledge/index.json"]},
        {"id": "final-package-ci", "ok": True,
         "detail": f"r44 = 2.5.24 (31) 7201877f：{IPA_NAME} {ipa_bytes} B sha256 {ipa_sha}，audit 16/16；verify-fast #101（run {VERIFY_RUN_ID}）success（gates 66/66、logic 1,964/0、adapters 53/0），ipa #44（run {RUN_ID}）success，ui-targeted #97（run {UI_RUN_ID}，scope=FavoritesUITests PlayerUITests DiscoverUITests）success（25 tests / 0 failures）。",
         "evidence": [f"{EV}/ipa/{IPA_NAME}", f"{EV}/ipa/audit-ipa-r44.json",
                      f"{EV}/ci/verify-fast-101-run.json", f"{EV}/ci/verify-fast-101-jobs.json",
                      f"{EV}/ci/ipa-44-run.json", f"{EV}/ci/ipa-44-jobs.json",
                      f"{EV}/ci/ui-targeted-97-run.json", f"{EV}/ci/ui-targeted-97-jobs.json",
                      f"{EV}/ci/logs-{VERIFY_RUN_ID}", f"{EV}/ci/logs-{RUN_ID}"]},
        {"id": "docs-consistency", "ok": True,
         "detail": "CHANGELOG v2.5.24 条目、plan §4、README/docs README/ARCHITECTURE/QUICKSTART/RELEASE/FAQ/ios-v3 README 更新到 2.5.24 (31)/1,964/r44 包名/大小/SHA/CI；release-notes 与 GitHub Release 记录见 delivery/；2026-12-31 规则收尾新增 AGENTS §0-F/§0-G、KB-0053/0054（交付时 KB 52，现 54），T78 台账收口；2026-12-31 T100 索引收尾新增 KB-0055 与 KB-0007 追加、kb.py/kb_lib 摘要优先与 G37 校验（现 55 张），仅文档/工具，不改产品代码/r44/IPA/Release；2026-12-31 接口容灾/自建取流调研新增 KB-0056 与两份 docs/dev 调研报告（现 56 张），仅文档。",
         "evidence": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
                      "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md",
                      "ios-v3/README.md", "docs/dev/v3-M8-24-plan.md", "AGENTS.md",
                      "docs/knowledge/README.md",
                      "docs/knowledge/paths/KB-0053-risk-reporting-gate-actionable-only.md",
                      "docs/knowledge/paths/KB-0054-user-proposal-challenge-and-alternative.md",
                      f"{EV}/delivery/release-notes.md"]},
    ]

    manifest = {
        "round": "v3-M8-24",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": PRODUCT,
        "version": VERSION,
        "base_commit": BASE,
        "product_commit": PRODUCT,
        "note": "r44 = 2.5.24 (31) 7201877f：T96 收藏页短列表回弹抖动（clampedOffset 夹回真实滚动行程 + 收藏 ScrollView basedOnSize）；T97 纯音乐歌词空态去留言框图标，只留文字。2026-12-31 规则收尾：KB-0053 汇报门、KB-0054 建议评估门、T78 台账收口。2026-12-31 T100 索引收尾：KB-0055 渐进式披露（index 55 张补 summary/changes，kb.py list/search 先摘要后全文）。",
        "task": "T96 收藏页底部抖动 + T97 纯音乐歌词空态去图标；规则收尾 KB-0053/0054 + T78 台账收口；T100 知识库索引 summary/changes（0 未完成）。",
        "criteria": criteria,
        "ci": {
            "verify_fast": {"run": VERIFY_RUN, "id": VERIFY_RUN_ID,
                            "conclusion": verify_run["conclusion"],
                            "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                     for j in verify_jobs["jobs"]]},
            "ipa": {"run": RUN_NUMBER, "id": RUN_ID, "conclusion": ipa_run["conclusion"],
                    "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                             for j in ipa_jobs["jobs"]]},
            "ui_targeted": {"run": UI_RUN, "id": UI_RUN_ID, "conclusion": ui_run["conclusion"],
                            "scope": "FavoritesUITests PlayerUITests DiscoverUITests",
                            "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                     for j in ui_jobs["jobs"]]},
        },
        "ipa": {
            "final_r44": {
                "file": f"{EV}/ipa/{IPA_NAME}", "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": f"{EV}/ipa/audit-ipa-r44.json",
                "commit": PRODUCT,
                "ci_run": f"ipa #44 / run {RUN_ID}",
                "signed_install": f"{EV}/device/install-r44.log",
            },
            "history": "7201877f 为 T96/T97 唯一产品提交（r44）；r44 已签名安装真机并完成 T96/T97 验证。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E", "model": "iPhone 15", "ios": "27.2.1",
            "installed": "r44 7201877f 11:09:21（Installation succeed，见 device/install-r44.log）",
            "evidence": f"{EV}/device/",
            "note": "T96：收藏 5 首拖动后 settled 345 帧位移 0；底部再上划位移 0、下划回顶；下载页长列表头部收缩/回顶回归。T97：纯音乐空态无图标无重试；普通无词保留图标+重试。收尾设备状态：SearchHistory 已还原（回读 SHA-256 3DC076157172A6E01045308C1766994C2CF3D0919540230A41E5742CF7E54E3F，与备份一致）；Favorites 5 条。",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"github_release": release,
                     "status": "recorded" if release else "pending"},
        "residuals": [
            "T78：核心修复/验证已在 M8-23 r40 完成；锁屏/来电打断/耳机蓝牙路由未验（缺硬件条件，不伪造），2026-12-31 按老板指示收口清出台账（done），未验事实保留在 M8-23 证据/CHANGELOG，不宣称已验。",
            "T96：收藏 5 首（用户当前数据）路径已验；收藏多到需要滚动时的收藏页未单独录屏，偏移夹紧由 Core 单测覆盖、下载页长列表回归验证共享观察器。",
            "T96：Discover 列表有下拉刷新，未加 basedOnSize；其头部收缩已由 clampedOffset 忽略回弹。",
            "T97：纯音乐判定口径不变（仅显式声明）；普通无词/失败仍显示图标、原因与重试。T97 证据经歌词按钮进入同一 LyricsPane；双击封面手势未单独录屏（CoverPane 双击与歌词按钮共用同一 showsLyrics 状态/视图），功能裁判判定不阻断。",
            "历史既有残留：T90 全库标签预取受 iTunes 429 停批限制；T91/T95 用户最初偶发首次加载失败未复现；T76 真实 34 首整批无损升级未在真机执行。",
            "ui-targeted ALL #96（push 触发）已取消；定向 #97 覆盖 Favorites/Player/Discover 三类。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
                 "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-24-plan.md", "docs/dev/HANDOFF.md",
                 "docs/requirements/2026-12-31-收藏页底部抖动与纯音乐空态图标.md",
                 "AGENTS.md",
                 "docs/knowledge/README.md",
                 "docs/knowledge/index.json",
                 "docs/knowledge/paths/KB-0007-knowledge-base-iteration.md",
                 "docs/knowledge/paths/KB-0050-instrumental-lyrics-empty-state.md",
                 "docs/knowledge/paths/KB-0052-short-list-bounce-header-collapse-jitter.md",
                 "docs/knowledge/paths/KB-0053-risk-reporting-gate-actionable-only.md",
                 "docs/knowledge/paths/KB-0054-user-proposal-challenge-and-alternative.md",
                 "docs/knowledge/paths/KB-0055-knowledge-index-summary-changes-progressive-disclosure.md",
                 "docs/knowledge/paths/KB-0056-self-hosted-stream-resolver-feasibility.md",
                 "tools/dev/kb.py", "tools/dev/kb_lib.py",
                 "tools/gates/g37_knowledge_base.py",
                 "tools/gates/g37_knowledge_base_test.py",
                 "tools/gates/README.md"],
        "files": files,
    }
    out = ROOT / EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(criteria)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
