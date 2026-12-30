#!/usr/bin/env python3
"""重建 evidence/v3-M8-23/final/manifest.json（最终包 r42 = 2.5.23 (30)，产品提交 4aa997f3）。"""
from __future__ import annotations

import hashlib
import json
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
EV = "evidence/v3-M8-23/final"
PRODUCT = "4aa997f3"
PRIOR = ["7df81593", "d4f06352"]
BASE = "a74beab8"
VERSION = "2.5.23 (30)"
IPA_NAME = "JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa"
RUN_NUMBER = 42
RUN_ID = 52802792995
VERIFY_RUN = 100
VERIFY_RUN_ID = 52802792957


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
    ipa = ROOT / EV / "ipa" / IPA_NAME
    assert ipa.exists(), f"缺 IPA: {ipa}"
    ipa_bytes = ipa.stat().st_size
    ipa_sha = sha(ipa)
    audit_path = ROOT / EV / "ipa/audit-ipa-r42.json"
    audit = json.loads(audit_path.read_text(encoding="utf-8"))
    assert audit.get("ok") and all(c["ok"] for c in audit["checks"]), "ipa audit 未全绿"
    assert audit["ipa"]["sha256"] == ipa_sha, "audit sha 与 IPA 不一致"
    with zipfile.ZipFile(ipa) as z:
        bin_name = "Payload/JZMusicHelper.app/JZMusicHelper"
        main_bytes = z.getinfo(bin_name).file_size
        main_sha = hashlib.sha256(z.read(bin_name)).hexdigest()

    files = []
    for p in sorted((ROOT / EV).rglob("*")):
        if not p.is_file() or "__pycache__" in p.parts:
            continue
        if p == ROOT / EV / "manifest.json":
            continue
        if p.name.endswith(".pyc"):
            continue
        files.append({"path": str(p.relative_to(ROOT)).replace("\\", "/"),
                      "bytes": p.stat().st_size, "sha256": sha(p)})
    extra = [
        "README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
        "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
        "ios-v3/App/Version.xcconfig",
        "docs/dev/v3-M8-23-plan.md", "docs/dev/HANDOFF.md",
        "docs/requirements/2026-12-31-列表随机与纯音乐歌词及搜索去重.md",
        "docs/knowledge/index.json",
        "docs/knowledge/paths/KB-0046-play-mode-single-truth-snapshot-no-override.md",
        "docs/knowledge/paths/KB-0050-instrumental-lyrics-empty-state.md",
        "docs/knowledge/paths/KB-0051-search-dedupe-best-representative.md",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Lyrics.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/FailureCopy.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/GenreVocabulary.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/SearchRules.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/CoverPolicies.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/IdentityPolicies.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/LyricsPolicies.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SearchPolicies.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Lyrics/LyricsEngine.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/QueueStarter.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/SearchEngine.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/SearchCoverBackfill.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/LyricsPolicyTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/LyricsEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/QueueStarterShuffleTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SearchEngineTests.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/LyricsPane.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift",
        "tools/dev/test_baseline.txt",
    ]
    seen = {f["path"] for f in files}
    for rel in extra:
        p = ROOT / rel
        if p.exists() and rel not in seen:
            files.append({"path": rel, "bytes": p.stat().st_size, "sha256": sha(p)})
            seen.add(rel)
    extra_dirs = [
        "evidence/v3-M8-23/t95-search-quality",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search",
    ]
    for rel_dir in extra_dirs:
        base = ROOT / rel_dir
        if not base.exists():
            continue
        for p in sorted(base.rglob("*")):
            if not p.is_file() or "__pycache__" in p.parts:
                continue
            rel = str(p.relative_to(ROOT)).replace("\\", "/")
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
        {"id": "T92-final-package", "ok": True,
         "detail": f"最终包 r42 = 2.5.23 (30) 4aa997f3：{IPA_NAME} {ipa_bytes} B sha256 {ipa_sha}，audit 16/16，CI verify-fast #100（run {VERIFY_RUN_ID}，run_attempt=3）success（attempt 1 gates 66/66 + adapters 53/0 success、logic Heartbeat 时序抖动；attempt 2 logic SleepPiano 时序抖动；attempt 3 logic 1,962/0 success；attempt1/2 日志已归档）、ipa #42（run {RUN_ID}）success。",
         "evidence": [f"{EV}/ipa/{IPA_NAME}", f"{EV}/ipa/audit-ipa-r42.json",
                      f"{EV}/ci/verify-fast-100-run.json", f"{EV}/ci/verify-fast-100-jobs.json",
                      f"{EV}/ci/ipa-42-run.json",
                      f"{EV}/ci/logs-{VERIFY_RUN_ID}", f"{EV}/ci/logs-{VERIFY_RUN_ID}-attempt1",
                      f"{EV}/ci/logs-{VERIFY_RUN_ID}-attempt2", f"{EV}/ci/logs-{RUN_ID}"]},
        {"id": "T93-list-random-once", "ok": True,
         "detail": "QueueStarter.shuffleAll 只发 startQueue（打乱队列），不再 setMode(.shuffle)；单测 QueueStarterShuffleTests.testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode；真机 r40：列表循环→收藏页点随机→播放页仍列表循环，Settings.play_mode=listLoop。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/QueueStarter.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/QueueStarterShuffleTests.swift",
                      f"{EV}/device/t93-05-after-list-shuffle-player.png",
                      f"{EV}/device/Settings-after-favorites-shuffle-r40.json"]},
        {"id": "T94-instrumental-lyrics", "ok": True,
         "detail": "LyricsPolicy.isInstrumental（显式版本词/曲风标签纯音乐）+ isInstrumentalNotice（短声明文档）→ LyricsEmptyReason.instrumental；FailureCopy「该歌曲为纯音乐，没有歌词」；LyricsPane 隐藏重试并接 GenreModel 实时判定；单测 7 条；真机 r42 三态：《溺火（纯音乐）》显示纯音乐空态且无重试按钮（修复前 r40 显示 6 行声明文档）；普通有词《晴天》显示 63 行 · QQ 歌词；普通无词《甲乙丙丁（巡演现场）》显示「暂无歌词（词源没有收录）」+ 重试按钮。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Lyrics.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/FailureCopy.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/GenreVocabulary.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Lyrics/LyricsEngine.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/LyricsPane.swift",
                      f"{EV}/device/t94r42-02-lyrics.png", f"{EV}/device/t94-04-lyrics-pure.png",
                      f"{EV}/device/t94r42-03-normal-lyrics.png",
                      f"{EV}/device/t94r42-04-normal-nolyrics.png"]},
        {"id": "T95-search-best-representative", "ok": True,
         "detail": "SearchMerge 跨平台去重组内按信息完整度择优（可用封面4/专辑2/时长1/歌手1，同分保持排序在前），其余进 alternates；单测 SearchEngineTests.testMergeKeepsMostCompleteRepresentativeAcrossPlatforms（以可接受封面 URL 夹具）；真机 r54 取证《甲乙丙丁》王俊凯版仅酷狗 2026 巡演现场录音（98kbps M4A、无封面/歌词）→ 源侧资源限制记录。真机 r42：清掉该曲播放缓存后首次联网解析并起播（无重试页，音源详情后端 qq.cyapi、来源平台酷狗，经 alternates/SearchRescue）；「晴天」合并代表行（周杰伦 QQ 321kbps、蓝心羽酷狗 129kbps）点击起播；行数据对比（脚本按产品同一封面闸 CoverMatch.acceptableRemoteURL 复算）：录制夹具（晴天 80 行→68 组）与 2026-12-31 实时一次录制（80 行→71 组，t95-live/）旧/新代表均 0 组不同——真实数据上没有代表变化样本（夹具里 QQ 缺封面/专辑两条的酷狗副本封面为被拒收的 singerimg 歌手头像，完整度同分保持 QQ），规则效果仅有单测覆盖，如实记录不伪造；歌手大全翻页与周杰伦显示更多 20→40 新增行均有头像/封面/专辑/时长（F2）。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/SearchEngine.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/CoverPolicies.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SearchEngineTests.swift",
                      "evidence/v3-M8-23/t95-search-quality/README.md",
                      "evidence/v3-M8-23/t95-search-quality/device/t95-02-results.png",
                      "evidence/v3-M8-23/t95-search-quality/device/t95-08-source-sheet.png",
                      f"{EV}/t95-row-data.md", f"{EV}/t95-row-data.json",
                      f"{EV}/t95-live/manifest.json",
                      f"{EV}/t95-live/qq_search.json", f"{EV}/t95-live/netease_search.json",
                      f"{EV}/t95-live/kuwo_search.json", f"{EV}/t95-live/kugou_search.json",
                      f"{EV}/t95-live-row-data.md", f"{EV}/t95-live-row-data.json",
                      f"{EV}/scripts/t95_merge_diff.py",
                      f"{EV}/device/r42-t95-jia-yi-bing-ding-results.png",
                      f"{EV}/device/r42-t95-first-network-play.png",
                      f"{EV}/device/r42-t95-source-net.png",
                      f"{EV}/device/r42-qingtian-results.png",
                      f"{EV}/device/r42-t95-qq-rep-play.png",
                      f"{EV}/device/r42-t95-kugou-rep-play.png",
                      f"{EV}/device/r42-t95-kugou-rep-source.png",
                      f"{EV}/device/r42-f2-artists.png",
                      f"{EV}/device/r42-f2-jay-scroll.png",
                      f"{EV}/device/r42-f2-jay-more.png",
                      f"{EV}/device/r42-f2-jay-more-bottom.png",
                      f"{EV}/device/r42-f2-directory-1.png",
                      f"{EV}/device/r42-f2-directory-paged.png"]},
        {"id": "local-gates-core-kb", "ok": True,
         "detail": "本地 gates 66/66（622.8s）、Core/Domain 1,962/0（基线 1,962）、KB 51 张（kb.py check 通过）；CI verify-fast #100（run_attempt=3）success：attempt 1 gates 66/66 + adapters 53/0 success、logic Heartbeat 时序抖动失败；attempt 2 logic SleepPiano 时序抖动失败；attempt 3 logic 1,962/0 success。",
         "evidence": [f"{EV}/local/gates.log", f"{EV}/local/core-tests.log",
                      "tools/dev/test_baseline.txt", "docs/knowledge/index.json",
                      f"{EV}/ci/verify-fast-100-run.json",
                      f"{EV}/ci/logs-{VERIFY_RUN_ID}", f"{EV}/ci/logs-{VERIFY_RUN_ID}-attempt1",
                      f"{EV}/ci/logs-{VERIFY_RUN_ID}-attempt2"]},
        {"id": "docs-humanized", "ok": True,
         "detail": "README/docs README/ARCHITECTURE/QUICKSTART/RELEASE/FAQ/CHANGELOG 新版条目/ios-v3 README 重写：去内部关系措辞与 AI 腔、保留图、版本与统计更新为 2.5.23 (30)/1,962/53/67/66；docs/dev、requirements、knowledge、evidence 只改本轮内容；最终包信息已回填（文件名/大小/SHA/run）。",
         "evidence": ["README.md", "docs/README.md", "docs/ARCHITECTURE.md",
                      "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md",
                      "CHANGELOG.md", "ios-v3/README.md"]},
    ]

    manifest = {
        "round": "v3-M8-23-final",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": PRODUCT,
        "version": VERSION,
        "base_commit": BASE,
        "product_commit": PRODUCT,
        "prior_product_commits": PRIOR,
        "note": "最终包 r42 = 2.5.23 (30) 4aa997f3。T92 最终包/文档 humanize；T93 列表随机不改播放模式；T94 纯音乐歌词空态（含平台声明文档识别）；T95 搜索去重保留最完整代表 + 《甲乙丙丁》王俊凯现场录音资源限制记录。",
        "task": "T92 最终包 2.5.23 (30) + GitHub 仓库/Release + 文档 humanize；T93/T94/T95 用户新反馈；T78 仍等硬件。",
        "criteria": criteria,
        "ipa": {
            "final_r42": {
                "file": f"{EV}/ipa/{IPA_NAME}", "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": f"{EV}/ipa/audit-ipa-r42.json",
                "commit": PRODUCT,
                "ci_run": f"ipa #42 / run {RUN_ID}",
                "signed_install": f"{EV}/device/install-r42.log",
            },
            "history": "7df81593（T93/T94/T95 首提交，r40）→ d4f06352（T94 声明文档识别，r41）→ 4aa997f3（T94 声明只认完整短语/整行，最终包 r42）；r40/r41 非最终包。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E", "model": "iPhone 15", "ios": "27.2.1",
            "installed": "r40 7df81593 00:48:29；r41 d4f06352 01:15:14；r42 4aa997f3 01:38:46（Installation succeed，见 device/install-r42.log）",
            "evidence": f"{EV}/device/",
            "note": "T93 验证在 r40；T94 r42 三态（纯音乐/普通有词/普通无词）；T95 r42 首次联网解析（清缓存后）、代表行播放（周杰伦 QQ 与蓝心羽酷狗）、音源详情；F2 歌手大全翻页与周杰伦显示更多 20→40。收尾设备状态：SearchHistory 已还原（备份 .tmp_t92/device/SearchHistory-restore-r42.json）、Favorites 5 条、Settings.playMode=listLoop。",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"github_release": release,
                     "status": "recorded" if release else "pending"},
        "residuals": [
            "T78：锁屏/来电打断/耳机蓝牙路由未验（缺硬件，不伪造）。",
            "T90：全库标签预取受 iTunes 429 停批限制，单次未补完。",
            "T91/T95：用户报告的偶发首次加载失败未复现（T95 清缓存后 r42 首次联网解析成功，后端 qq.cyapi）。",
            "T76：真实 34 首整批无损升级未在真机执行。",
            "T95：《甲乙丙丁》王俊凯版仅酷狗 2026 巡演现场录音（98kbps M4A、无封面/歌词），四平台首屏无更好版本 → 资源限制/潜在优化；歌手大全/歌手页单源分页跨源补全未落码（r42 显示更多新增行已有封面/专辑/时长）。",
            "T95：去重择优规则在真实数据（晴天录制夹具与实时录制）上 0 组代表变化；真实数据代表变化样本缺失，规则效果仅由单测覆盖。",
            "纯音乐识别为显式声明口径；普通无词歌仍显示原词源原因与重试。",
            "ui-targeted ALL #94 取消（沿用 #91/#92）；T93/T94 另有真机验证。",
            "CI verify-fast #100 logic 慢 runner 上两处既有测试时序抖动（HeartbeatEngineTests / SleepPianoEngineTests），attempt 3 success；未改这两个测试。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
                 "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-23-plan.md", "docs/dev/HANDOFF.md",
                 "docs/requirements/2026-12-31-列表随机与纯音乐歌词及搜索去重.md",
                 "docs/knowledge/index.json",
                 "docs/knowledge/paths/KB-0046-play-mode-single-truth-snapshot-no-override.md",
                 "docs/knowledge/paths/KB-0050-instrumental-lyrics-empty-state.md",
                 "docs/knowledge/paths/KB-0051-search-dedupe-best-representative.md"],
        "files": files,
    }
    out = ROOT / EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(criteria)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
