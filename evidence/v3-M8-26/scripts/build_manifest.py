#!/usr/bin/env python3
"""重建 evidence/v3-M8-26/manifest.json（r73 = 2.5.28 (35)，产品提交 0c2c60e2）。"""
from __future__ import annotations

import hashlib
import json
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-26"
PRODUCT = "f3d2e756"
BASE = "74b4d21e"
HEAD = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                      capture_output=True, text=True).stdout.strip()
VERSION = "2.5.28 (35)"
IPA_NAME = "JZ-Music-v2.5.28-f3d2e75-r74-ios-unsigned.ipa"
IPA_REL = f"{EV}/ipa/fast-ipa-f3d2e756/out/{IPA_NAME}"
AUDIT_REL = f"{EV}/ipa/fast-ipa-f3d2e756/build/ipa-audit.json"
RUN_NUMBER = 74
RUN_ID = 53267422731
VERIFY_RUN = 127
VERIFY_RUN_ID = 53267417699
UI_RUN = 115
UI_RUN_ID = 53267427441
UI_SCOPE = "DownloadsUITests FavoritesUITests"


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


def ev_files(pattern: str) -> list[str]:
    return sorted(str(p.relative_to(ROOT)).replace("\\", "/")
                  for p in (ROOT / EV).glob(pattern) if p.is_file())


def main() -> int:
    ipa = ROOT / IPA_REL
    assert ipa.exists(), f"缺 IPA: {ipa}"
    ipa_bytes = ipa.stat().st_size
    ipa_sha = sha(ipa)
    audit = load(AUDIT_REL)
    assert audit and all(c["ok"] for c in audit["checks"]), "ipa audit 未全绿"
    assert audit["ipa"]["sha256"] == ipa_sha and audit["ipa"]["bytes"] == ipa_bytes, "audit 与 IPA 不一致"
    with zipfile.ZipFile(ipa) as z:
        bin_name = "Payload/JZMusicHelper.app/JZMusicHelper"
        main_bytes = z.getinfo(bin_name).file_size
        main_sha = hashlib.sha256(z.read(bin_name)).hexdigest()

    verify_run = load(f"{EV}/ci/verify-fast-{VERIFY_RUN}-run.json")
    verify_jobs = load(f"{EV}/ci/verify-fast-{VERIFY_RUN}-jobs.json")
    ipa_run = load(f"{EV}/ci/fast-ipa-{RUN_NUMBER}-run.json")
    ipa_jobs = load(f"{EV}/ci/fast-ipa-{RUN_NUMBER}-jobs.json")
    ui_run = load(f"{EV}/ci/ui-targeted-{UI_RUN}-run.json")
    ui_jobs = load(f"{EV}/ci/ui-targeted-{UI_RUN}-jobs.json")
    assert verify_run and verify_run["conclusion"] == "success" and all(
        j["conclusion"] == "success" for j in verify_jobs["jobs"]), "verify-fast 未全绿"
    assert ipa_run and ipa_run["conclusion"] == "success" and all(
        j["conclusion"] == "success" for j in ipa_jobs["jobs"]), "fast-ipa 未绿"
    assert ui_run and ui_run["conclusion"] == "success" and all(
        j["conclusion"] == "success" for j in ui_jobs["jobs"]), "ui-targeted 未绿"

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
        "docs/dev/v3-M8-26-plan.md",
        "docs/requirements/2026-01-02-下载Tab分页与同名歌曲取流身份.md",
        "AGENTS.md", "docs/dev/HANDOFF-TEMPLATE.md",
        "docs/knowledge/README.md", "docs/knowledge/index.json",
        "docs/knowledge/paths/KB-0062-download-tab-first-frame-paging.md",
        "docs/knowledge/paths/KB-0063-identity-shared-project-different-vocalists.md",
        "docs/knowledge/paths/KB-0064-fix-scope-instance-vs-class.md",
        "tools/dev/kb.py", "tools/dev/kb_lib.py",
        "tools/gates/README.md", "tools/gates/run_all.py",
        "tools/gates/g38_identity_two_classes.py", "tools/gates/g38_identity_two_classes_test.py",
        "tools/dev/test_baseline.txt",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Identity.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/FavoriteIdentityIndex.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/FavoriteIdentityIndexTests.swift",
        "docs/knowledge/paths/KB-0065-list-hot-path-identity-favorite-lookup.md",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/IdentityBaseTitle.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/DisplayedTrack.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadPaging.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadQueries.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/IdentityPolicies.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/SearchEngine.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Library/LibraryModels.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Library/LibraryStore.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/SearchRescue.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Cover/CoverRules.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/LocalDedupe.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoriteModel.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadRow.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadSupportViews.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadHeaderContainer.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/SearchScreen.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadPagingTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/IdentityEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/IdentityPoliciesTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SearchEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SearchRescueTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/LibraryFavoritesTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/LocalDedupeTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/CoverResolverTests.swift",
        "ios-v3/UITests/DownloadsUITests.swift",
    ]
    seen = {f["path"] for f in files}
    for rel in extra:
        p = ROOT / rel
        if not p.exists():
            continue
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
    r73_device = ev_files("device/r73*")
    ui_logs = ev_files("ci/logs-ui-115/*")

    criteria = [
        {"id": "T123-download-tab-paging", "ok": True,
         "detail": "T123 根因=v3 重写丢失旧版下载页首屏分页（681 行一次进 List 首帧；旧版 v2.4.53 真机 perf 80 行 0.5–0.8s）；修法=JZCore 唯一 DownloadListPaging（firstFrame 8 / fillTarget 80 / fillChunk 4 / pageStep 24）+ DownloadQueries.displayOrdered + DownloadsScreen 窗口渲染/DownloadLoadMoreRow/懒挂载/去行级 .id/定位扩窗 + G36 R16 锚点/红例。回归：DownloadPagingTests 6 + UI testLargeLibraryPagingFirstFrameAndLoadMore（681 夹具，首屏/触底第 102 行/搜索远行，日志打印 T123_TAB_SWITCH_SECONDS）+ 既有 DownloadsUITests；本地全量 2045/0；真机 r73 录屏见下载页 683 首正常显示（切 Tab 过渡冻结已由 T126 修复）。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadPaging.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadPagingTests.swift",
                      "ios-v3/UITests/DownloadsUITests.swift",
                      "tools/gates/g36_m8_10_contracts.py",
                      "evidence/v3-M8-26/device/r73-manual/01-download-tab-683-songs.jpg"]},
        {"id": "T124-identity-two-classes", "ok": True,
         "detail": "T124 按老板 13:25 的两类规则重做（不是 LilaS 单例特判）：① 不同歌手/不同版本（标题+专辑版本类，含 Live 2023 专辑里歌名只写 LilaS）→ sameRecording=false，搜索/收藏分开，补源/缓存/下载不互串；② 同歌手跨语言/括号别名（たかはしほのか ↔ Honoka Takahashi、瑞葵(mizuki)）且同一录音 → sameRecordingExactTitle 合并/收藏去重/补源缓存复用。IdentityEngine 别名组（toLatin/换序/括号别名/role 词过滤/集合覆盖）、classifyVersion(title:album:)、对称 sameRecording、严格 sameRecordingExactTitle、移除 bridging；SearchMerge/StreamEngine/SearchRescue/CoverRules/LibraryModels/LibraryStore/FavoriteModel 统一走唯一引擎。新增正反例测试 9 条；本地全量 2045/0；G38 契约+考试；真机 r73 录屏核对（收藏只剩一条 LilaS 04:05、搜 lilas 原版一条 + 其它版本/歌手保留、播放 QQ 原版たかはしほのか）。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/Identity.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/FavoriteIdentityIndex.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/FavoriteIdentityIndexTests.swift",
        "docs/knowledge/paths/KB-0065-list-hot-path-identity-favorite-lookup.md",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/IdentityBaseTitle.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/SearchEngine.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Library/LibraryModels.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoriteModel.swift",
                      "docs/knowledge/paths/KB-0063-identity-shared-project-different-vocalists.md",
                      f"{EV}/device/r73-manual-verification.md",
                      f"{EV}/device/r73-manual/02-favorites-one-lilas.jpg",
                      f"{EV}/device/r73-manual/03-search-lilas-list.jpg",
                      f"{EV}/identity/README.md",
                      f"{EV}/identity/qq-search.json", f"{EV}/identity/netease-search.json"]},
        {"id": "rule-fix-scope-in-kb", "ok": True,
         "detail": "老板 13:46 指示任何修复前先判断小范围实例问题还是一类问题；一类问题从底层/共享引擎修，禁止按实例特判。KB-0064 新增，AGENTS §0-H 与 private-music-dev-loop 同步；T124/T126 按此规则归类（均为一类问题）；index 65 张。",
         "evidence": ["docs/knowledge/paths/KB-0064-fix-scope-instance-vs-class.md",
                      "docs/knowledge/index.json", "AGENTS.md"]},
        {"id": "T126-list-hot-path", "ok": True,
         "detail": "T126（老板 2027-01-02 14:5x r73 录屏「最新包2.5.28切换到tab页更卡了」）：录屏逐帧实测 00:03.50–00:03.77「发现→下载」过渡冻结在叠加帧 0.27s（连续 8 帧帧差 ≈0.01）。根因（一类问题）=T124 把 FavoriteModel.isFavorite(track) 改成逐行构造 RecordingRef（classifyVersion 扫标题+专辑）+ identityKey + sameRecordingExactTitle（改前 O(1)），T123 首屏补行 8→80（每拍 +4，18 拍）让下载页 body 连算 18 次且 listContent 每 body 读 5–6 次 sortedVisibleItems（每次 displayOrdered 重排 683 首 + 分组）。修法=新增 JZCore FavoriteIdentityIndex（歌名核心先分桶；桶命中才构造 RecordingRef 并走唯一 sameRecordingExactTitle；TrackID+元数据指纹记忆）+ FavoriteModel 只走索引 + DownloadsScreen listContent 每 body 只算一次 ordered/paged/sections/hasMore + scheduleFill 只做常量前置闸；FavoriteIdentityIndexTests 7 + G38/G36 锚点/红例；KB-0065。WSL release 微基准（683 首 + 21 条收藏）：逐行心形补行 8→80 共 792 次 46.79ms → 0.43ms；6 次 displayOrdered(683) 6.91ms → 1 次 1.25ms。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/FavoriteIdentityIndex.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/FavoriteModel.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/FavoriteIdentityIndexTests.swift",
                      "docs/knowledge/paths/KB-0065-list-hot-path-identity-favorite-lookup.md",
                      f"{EV}/t126/README.md",
                      f"{EV}/t126/perf-before-after.log",
                      f"{EV}/t126/perf-bench.swift",
                      f"{EV}/device/r73-manual-verification.md",
                      f"{EV}/device/r73-manual/07-tab-switch-frozen-composite-3.50s.png",
                      f"{EV}/device/r73-manual/08-tab-switch-snaps-3.77s.png"]},
        {"id": "local-tests-gates-kb", "ok": True,
         "detail": "WSL 全量 2045 tests / 0 failures（含 T123 6 + T124 9 + T126 7 新测试）；gates 34 道 + 34 场考试 = 68 项全绿（629.1s，含 G38/G36 T126 锚点与红例）；kb.py check 65 张。日志见 local/。",
         "evidence": ev_files("local/*") + ["tools/dev/test_baseline.txt", "docs/knowledge/index.json"]},
        {"id": "final-package-ci", "ok": True,
         "detail": f"r74 = 2.5.28 (35) / 产品提交 f3d2e756：{IPA_NAME} {ipa_bytes} B sha256 {ipa_sha}，audit 17/17，主二进制 sha256 {main_sha}（≠ r73 的 27e67ce9…）；fast-ipa #74（run {RUN_ID}）success；verify-fast #127（run {VERIFY_RUN_ID}）success（logic 2045/0）；ui-targeted #115（run {UI_RUN_ID}）success（scope {UI_SCOPE}）。旧 r73（0c2c60e2，T126 前候选）与 r72 作废不出交付。",
         "evidence": [IPA_REL, AUDIT_REL,
                      f"{EV}/ci/fast-ipa-{RUN_NUMBER}-run.json", f"{EV}/ci/fast-ipa-{RUN_NUMBER}-jobs.json",
                      f"{EV}/ci/verify-fast-{VERIFY_RUN}-run.json", f"{EV}/ci/verify-fast-{VERIFY_RUN}-jobs.json",
                      f"{EV}/ci/ui-targeted-{UI_RUN}-run.json", f"{EV}/ci/ui-targeted-{UI_RUN}-jobs.json"]},
        {"id": "ui-targeted-t123-t126", "ok": bool(ui_logs),
         "detail": "ui-targeted #115（head f3d2e756，scope DownloadsUITests FavoritesUITests）成功；覆盖 T123 681 首分页 UI（补行/触底继续加载/搜索远行）与收藏心形/去重相关 UI；日志见 ci/logs-ui-115/（含 T123_TAB_SWITCH_SECONDS）。",
         "evidence": ui_logs + [f"{EV}/ci/ui-targeted-{UI_RUN}-run.json"]},
        {"id": "device-r73-manual-verification", "ok": bool(r73_device),
         "detail": "老板装 r73（2.5.28 (35) 0c2c60e2 候选）后发交付群录屏（01-02 14:51:57，65.43s，sha256 c570ae80…62c2）：T124 真机验证（收藏 21 首只剩一条 LilaS 04:05 ♥、搜 lilas 原版一条 + 其它版本/歌手保留、播放 QQ 原版たかはしほのか/FLAC 1751kbps）；同一录屏暴露 T126（切下载 Tab 过渡冻结 0.27s）并已修复。**最终包 r74 按老板 15:0x 指示只出一个最终包、未再由老板真机复测**（r73 不再交付）。",
         "evidence": r73_device + [f"{EV}/manual-test-r73.md"]},
        {"id": "docs-consistency", "ok": bool(release),
         "detail": "CHANGELOG v2.5.28 条目、README/RELEASE/QUICKSTART/FAQ/ARCHITECTURE/ios-v3 README 切到 2.5.28 (35)/r74/2,045/34；delivery/release-notes.md 与 github-release.json 记录 Release v2.5.28（唯一 r74 IPA）；docs/dev/HANDOFF.md 每轮交接重写，列入 moving_docs_excluded 不参与哈希。",
         "evidence": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/RELEASE.md",
                      "docs/QUICKSTART.md", "docs/FAQ.md", "ios-v3/README.md",
                      "docs/dev/v3-M8-26-plan.md", f"{EV}/delivery/release-notes.md"]},
    ]

    manifest = {
        "round": "v3-M8-26",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": HEAD,
        "version": VERSION,
        "base_commit": BASE,
        "product_commit": PRODUCT,
        "note": "r74 = 2.5.28 (35) f3d2e756：T123 下载 Tab 首屏分页（首屏 8→80→+24，681 行不再首帧全量）；T124 身份两类问题重做（跨语言/括号别名同录音=同一首；不同歌手/不同版本/现场专辑=不同录音；搜索/收藏/补源/缓存/下载统一 IdentityEngine，正反例测试 + G38）；T125 KB-0064 修复前范围判断规则；T126 切 Tab 更卡修复（收藏心形热路径 FavoriteIdentityIndex + 下载页 body 单次排序 + G36/G38 锚点，KB-0065）。r73（0c2c60e2，T126 前候选）与 r72（15786916，T124 第一轮错误方向）作废。",
        "task": "T123 下载 Tab 延迟；T124 同名歌曲身份两类问题；T125 修复前范围判断规则入库；T126 r73 切 Tab 更卡修复。",
        "criteria": criteria,
        "ci": {
            "verify_fast": {"run": VERIFY_RUN, "id": VERIFY_RUN_ID,
                            "conclusion": verify_run["conclusion"],
                            "head": verify_run.get("head_sha", "")[:7],
                            "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                     for j in verify_jobs["jobs"]]},
            "fast_ipa": {"run": RUN_NUMBER, "id": RUN_ID, "conclusion": ipa_run["conclusion"],
                         "head": ipa_run.get("head_sha", "")[:7],
                         "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                  for j in ipa_jobs["jobs"]]},
            "ui_targeted": {"run": UI_RUN, "id": UI_RUN_ID, "conclusion": ui_run["conclusion"],
                            "scope": UI_SCOPE,
                            "head": ui_run.get("head_sha", "")[:7],
                            "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                     for j in ui_jobs["jobs"]]},
        },
        "ipa": {
            "final_r74": {
                "file": IPA_REL, "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": AUDIT_REL,
                "commit": PRODUCT,
                "ci_run": f"fast-ipa #74 / run {RUN_ID}",
                "signed_install": "最终包 r74（老板 15:0x：只出最终包）；r73（0c2c60e2）与 r72（15786916）作废",
            },
            "history": "r72 = 2.5.28 (35) 15786916（T124 第一轮错误方向）作废；r73 = 2.5.28 (35) 0c2c60e2（T126 前候选，切 Tab 更卡）作废；r74 = 2.5.28 (35) f3d2e756 为最终包；r71 = 2.5.27 (34) 1df36063 为上一已验证手动包。",
        },
        "device": {
            "udid": "手机离线（老板手里）",
            "model": "iPhone 15", "ios": "27.2.1",
            "r73_candidate": "老板 2027-01-02 14:51:57 交付群录屏（65.43s，540×1168，sha256 c570ae8009eaed38f75c7207e3eb98fe47be217a0439b86e51bf303d9d2362c2）：T124 别名合并/搜索保留/播放验证通过；暴露 T126（切下载 Tab 冻结 0.27s）",
            "installed_final": "r74 最终包未由老板真机复测（老板 15:0x：先不用出过程包，所有台账问题做完后只出一个最终包）",
            "evidence": f"{EV}/device/r73-manual-verification.md",
            "frames": f"{EV}/device/r73-manual/",
            "note": "r73 真机录屏核对见 device/r73-manual-verification.md；旧 r71 证据在 evidence/v3-M8-25/device/。",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"github_release": release,
                     "status": "recorded" if release else "pending"},
        "residuals": [
            "最终包 r74 未再由老板真机复测（老板 15:0x 要求只出最终包）；T126 修复证据=WSL 微基准 + G38/G36 锚点/红例 + UI targeted 新 head（t126 记录）。",
            "T124 Live 2023 版本在不同平台标题/歌手写法可能不同；当前按保守规则（宁可不合并/不补源不串音）处理；r73 录屏未点开 Live 版播放/下载。",
            "Live 版未做真实取流/下载请求（低频红线）；真实平台只读元数据在 identity/。",
            "r72（15786916）T124 第一轮错误方向、r73（0c2c60e2）T126 前候选均作废，不发布。",
            "历史缺口 T78 锁屏/来电/耳机路由、T76 真实 34 首整批无损升级、T90 全库单次预取未补完（429 停批）等保留（缺硬件/源侧限制）。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
                 "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-26-plan.md",
                 "docs/requirements/2026-01-02-下载Tab分页与同名歌曲取流身份.md",
                 "AGENTS.md", "docs/knowledge/README.md", "docs/knowledge/index.json"],
        "files": files,
        "moving_docs_excluded": [
            {"path": "docs/dev/HANDOFF.md",
             "reason": "每轮交接由 dsh-auto-handoff 重写；不纳入本轮冻结证据哈希，避免交接后 manifest 过期"},
        ],
    }
    out = ROOT / EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(criteria)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
