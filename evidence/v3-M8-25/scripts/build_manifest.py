#!/usr/bin/env python3
"""重建 evidence/v3-M8-25/manifest.json（r71 = 2.5.27 (34)，产品提交 1df36063）。"""
from __future__ import annotations

import hashlib
import json
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-25"
PRODUCT = "1df36063"
HEAD = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
                      capture_output=True, text=True).stdout.strip()
BASE = "cc029357"
VERSION = "2.5.27 (34)"
IPA_NAME = "JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa"
IPA_REL = f"{EV}/ipa/fast-ipa-1df36063/out/{IPA_NAME}"
AUDIT_REL = f"{EV}/ipa/fast-ipa-1df36063/build/ipa-audit.json"
RUN_NUMBER = 71
RUN_ID = 53171584569
VERIFY_RUN = 121
VERIFY_RUN_ID = 53171831836
UI_RUN = 108
UI_RUN_ID = 53171590617
UI_RERUN = 109
UI_RERUN_ID = 53177096257
UI_SCOPE = "PlayerUITests SystemSurfaceUITests"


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
    ui2_run = load(f"{EV}/ci/ui-targeted-{UI_RERUN}-run.json")
    ui2_jobs = load(f"{EV}/ci/ui-targeted-{UI_RERUN}-jobs.json")
    assert verify_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in verify_jobs["jobs"]), \
        "verify-fast 未全绿"
    assert ipa_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in ipa_jobs["jobs"]), \
        "fast-ipa 未绿"
    assert ui2_run["conclusion"] == "success" and all(j["conclusion"] == "success" for j in ui2_jobs["jobs"]), \
        "ui-targeted 重跑未绿"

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
        "docs/dev/v3-M8-25-plan.md",
        "docs/requirements/2026-12-31-更多菜单与分享及识曲小卡.md",
        "AGENTS.md", "docs/dev/HANDOFF-TEMPLATE.md",
        "docs/knowledge/README.md", "docs/knowledge/index.json",
        "docs/knowledge/paths/KB-0009-seek-single-source.md",
        "docs/knowledge/paths/KB-0028-legacy-interaction-migration-t32-t26-t27.md",
        "docs/knowledge/paths/KB-0057-device-timing-test-batch-actions.md",
        "docs/knowledge/paths/KB-0058-share-song-one-tap-auto-and-temp-path.md",
        "docs/knowledge/paths/KB-0059-recognize-live-activity-ios-boundaries.md",
        "docs/knowledge/paths/KB-0060-explicit-play-must-resume-paused-current-song.md",
        "docs/knowledge/paths/KB-0061-share-card-redesign-bundled-wenkai-font.md",
        "tools/dev/kb.py", "tools/dev/kb_lib.py",
        "tools/gates/g37_knowledge_base.py",
        "tools/gates/g37_knowledge_base_test.py",
        "tools/gates/README.md",
        "tools/dev/test_baseline.txt",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/PlaybackReducer.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/ArtistCoverFallback.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/PlaybackReducerTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/PlaybackEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/ArtistCoverFallbackTests.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerArtistSheet.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZUI/ShareCardView.swift",
        "ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift",
        "ios-v3/App/AppContainer.swift",
        "ios-v3/App/JZMusicApp.swift",
    ]
    # 仅纳入存在且已提交的 extra 文件（KB 卡片名以实际存在为准）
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

    r71_device = ev_files("device/r71-manual/*") + ev_files("device/r71-manual-verification.md") \
        + ev_files("device/user-recording-*r71*") + ev_files("device/install-r71*")
    t114_device = r71_device

    criteria = [
        {"id": "T105-more-menu-only-share", "ok": True,
         "detail": "播放页更多改为系统原生小菜单：只留「分享」（心动模式额外「不感兴趣」）；下载/音源在快捷行、歌手点歌手名、重新解析走失败重试。r56/r59/r47 真机/手动录屏已验证（device/r47-manual-more-menu-t328.png）；UI：testMoreMenuOnlyShareAndSharePanelHasBothModes、testEveryPanelOpens、SystemSurfaceUITests.testMoreMenuShareOpensShareSheet 在 ui-targeted 108 通过。",
         "evidence": [f"{EV}/device/r47-manual-more-menu-t328.png",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerTopBar.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift"]},
        {"id": "T106-T108-share-card-and-song-auto", "ok": True,
         "detail": "分享面板两模式；歌曲只有一个「分享歌曲」按钮：已下载任意档直发不删、未下载与播放同一取流口径（先到先用/播放缓存命中复制临时副本）、临时文件写入封面/歌名/歌手/专辑后系统分享、完成/取消清理临时文件；缺封面明确提示。r47 手动录屏验证（device/r47-manual-share-*.png）；UI：testShareSongFreshAutoResolvesAndSends（30s 终态已分享）、testShareSongLowQualityAutoDowngradesWithoutPrompt、testShareSongMetadataFailureShowsMessageAndAllowsRetry 在 108 通过，testShareSongDownloadedUsesExistingDirectly 在 109 重跑通过。",
         "evidence": [f"{EV}/device/r47-manual-share-sheet-shiguang-t332.png",
                      f"{EV}/device/r47-manual-share-cancelled-t348.png",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Share/ShareModel.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Share/ShareSheet.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine+Share.swift"]},
        {"id": "T107-T110-T112-T113-T115-recognize", "ok": True,
         "detail": "听歌识曲：单轮不自动续轮（noMatch/failed 停住，重试必须手动）；本轮进行中切 Tab/播放页不停；小卡不做，改灵动岛（实时活动只在 App 非 active 时发布/回 active 结束；识别到结果自动弹开灵动岛）；灵动岛/结果页动作按阶段（取消/查看结果/重试/播放/收藏/继续识别）；后台开关「开启后台识别」默认开，关闭后离开停本轮；App 图标长按「听歌识曲」走 SceneDelegate 冷/热启动落桌面识曲并开始；重试/继续识别回 App 前台开始（iOS 不允许后台从零起录音，老板选 A）；只有 Cancel 留后台。r63/r65/r67/r47 真机/手动录屏已验证；识曲相关 Core 单测（RecognizeActivityTests/RecognizeRulesTests 等）在 verify-fast 121（logic 2019/0）全绿。r71 录屏覆盖：2:36 聆听→2:44 辨认→2:46 听出来了；3:20 灵动岛展开（播放/已收藏/继续识别）；2:46–3:08 结果保持不自动续轮。聆听中切后台/关闭开关离开停本轮/取消识别等本轮 r71 未复测，沿用 r47/r63/r65/r67 旧证据（r47 后产品 Sources 仅改 T116 文案与 T117 playMain，均在 r71 复验）。",
         "evidence": [f"{EV}/device/r47-manual-result-play-t50.png",
                      f"{EV}/device/r47-manual-heart-filled-t59.png",
                      f"{EV}/device/r47-manual-island-expanded-t127.png",
                      f"{EV}/device/r47-manual-island-continue-t162.png",
                      f"{EV}/device/r63-island-expanded.png",
                      f"{EV}/device/r65-shortcut-2.png",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Recognize/RecognizeModel.swift",
                      "ios-v3/App/RecognizeActivityPublisherLive.swift"]},
        {"id": "T114-share-card-redesign", "ok": True,
         "detail": "老板选 D2a 黑胶：360×480pt；封面 200pt 居中偏左 + 黑胶（24 圈纹/朱砂 JZ 标签/孔）+ 封面模糊底 (black 0.60 + 暗角) + 来源徽标 + 霞鹜文楷 29.3pt 歌名（两行自动缩）+ 歌手/专辑/朱砂短线 + 底部「来自… · JZ 音乐」；无封面深墨底 + 描边占位 + 音符；内置 LXGWWenKai-Medium.ttf（OFL，字符清单 9977 字 → cmap 实测 9905 码位 / 4,849,808 B，Info.plist UIAppFonts + pbxproj）；DesignTokens 新令牌。模拟器真实 App 渲染证据见 t114-samples/simulator-r71/（demo 无封面版）；r71 真机录屏见 device（带封面卡片的实际效果）。",
         "evidence": ev_files("t114-samples/simulator-r71/*") + ev_files("t114-samples/round3/*")
                     + [f"{EV}/t114-samples/README.md",
                        "ios-v3/Packages/JZMusicUI/Sources/JZUI/ShareCardView.swift",
                        "ios-v3/Packages/JZMusicUI/Sources/JZUI/DesignTokens.swift",
                        "ios-v3/App/Resources/Fonts/LXGWWenKai-Medium.ttf"]},
        {"id": "T116-recognize-copy", "ok": True,
         "detail": "识曲小卡不做、改灵动岛：开关标题「开启后台识别」+ 说明「离开 App 也能继续听环境声，识曲状态显示在灵动岛；…」；需求/计划/测试锚点同步；r71 真机录屏核对文案。",
         "evidence": ev_files("device/r71-*") + ["docs/requirements/2026-12-31-更多菜单与分享及识曲小卡.md"]},
        {"id": "T117-play-resume", "ok": True,
         "detail": "结果页/灵动岛「播放」在当前曲已加载且暂停时，先建队列再补 .command(.play) 恢复播放（Playback.QueueStarting.playAndStart；队列列表再点当前曲仍只换队列不重载 T32）；QueueStarterShuffleTests +3；r71 真机录屏。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/QueueStarter.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Playback.swift"] + ev_files("device/r71-*")},
        {"id": "T118-share-cached-network-order", "ok": True,
         "detail": "仅 Wi-Fi 下载开 + 蜂窝：分享先看本地/播放缓存（不触网）命中直接分享，未命中才拦联网（StreamServing.resolveLocalOrCached + DownloadEngine+Share.runShareResolve 顺序）；ShareDownloadTests +2、StreamEngineTests +3；r71 真机录屏。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Stream.swift"] + ev_files("device/r71-*")},
        {"id": "T120-artist-cover-fallback", "ok": True,
         "detail": "播放页多歌手选择卡：未收录/无头像歌手头像按旧版 resolveArtist/songCover 口径兜底——按歌手名走唯一搜索入口（Domain 端口 ArtistCoverServing + ArtistCoverLookup，recordHistory=false）取确实挂他名字的歌曲专辑封面（solo 优先合唱，URL 过 CoverMatch.acceptableRemoteURL），再没有退当前播放歌曲封面，最后才首字；头像优先级 档案头像 → 搜到封面 → 当前歌曲封面 → 首字。G25 闸拦 Player 直接引用 SearchServing → 改 Domain 端口（无逃逸注释）。单测 ArtistCoverFallbackTests 6 条；r71 真机录屏（Honoka Takahashi 未收录行显示专辑封面，不再灰字母 H）。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Search/ArtistCoverFallback.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/ArtistCoverFallbackTests.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerArtistSheet.swift",
                      "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift"] + r71_device},
        {"id": "T122-lockscreen-progress-sync", "ok": True,
         "detail": "锁屏/控制中心 Now Playing 进度在拖动播放进度条后不跟随：根因 PlaybackReducer .seekSettled 只 settleSeek 后返回空 effects，不触发 .updateNowPlaying，锁屏 ElapsedPlaybackTime 停在 seek 前旧值按 rate 外推；修法 .seekSettled（有效代次/令牌）返回 [.updateNowPlaying]，经既有 pushNowPlaying 写音频确认落点（暂停时同样写）。PlaybackReducerTests.testSeekSettledClearsInFlightAndThenTicksApply 断言 effects == [.updateNowPlaying]；PlaybackEngineTests.testSeekSettledPushesLockScreenProgress 断言锁屏写入落点 118.5 且 isPlaying=true；r71 真机录屏（拖动后锁屏进度跟到新位置）。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/PlaybackReducer.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/PlaybackReducerTests.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/PlaybackEngineTests.swift"] + r71_device},
        {"id": "T119-T121-revoked-by-boss", "ok": True,
         "detail": "老板 2027-01-02 确认：搜索「86 不存在的战区」Avid 的 QQ/网易两行、收藏里 LilaS 的 QQ 04:05 / 网易 04:06 两条，都是歌手/演唱不同的两首歌，测试误判，不是 bug；搜索去重（T119）与收藏去重（T121）撤销、未改代码；台账标 done（取消）+ 备注。",
         "evidence": ["CHANGELOG.md"]},
        {"id": "ui-targeted-slow-runner-and-rerun", "ok": True,
         "detail": "ui-targeted 53171590617（head 1df36063，scope PlayerUITests SystemSurfaceUITests，21 条）：19 passed / 2 failed（testShareCardPreviewGeneratesAndSends、testShareSongDownloadedUsesExistingDirectly 卡在 openSharePanel 的 sheet.share 10s 等待；同 run 其它 4 条分享/更多菜单用例通过，慢 runner 时序，同 KB-0057 性质）。修（测试口径，fd456d6b）：openMoreMenu 8→15s、openSharePanel 5/10→10/20s + 等不到重开菜单再点一次；KB-0057 追加。定向重跑 53177096257（2 条）**success 2/0**，并取回真实 App 渲染卡片预览 artifact v3-ui-card-preview。",
         "evidence": ev_files("ci/ui-targeted-108-*") + ev_files("ci/ui-targeted-109-*")
                     + ev_files("t114-samples/simulator-r71/*")},
        {"id": "local-gates-core-kb", "ok": True,
         "detail": "本地 gates 66/66（33 闸 + 33 场考试，608.0s；G25 曾拦 Player 直接引用 SearchServing → 改 Domain 端口 ArtistCoverServing 后全绿）；kb.py check 61 张（KB-0028/KB-0009/KB-0057 追加）；pbxproj 153 对象通过；check_pbxproj 通过。verify-fast 121（head 7d007fbb）：gates/adapters success、logic **2019/0**（= 2012 + T120 6 + T122 1）。",
         "evidence": ev_files("local/*") + ["docs/knowledge/index.json",
                                          "tools/dev/test_baseline.txt"]},
        {"id": "final-package-ci", "ok": True,
         "detail": f"r71 = 2.5.27 (34) 1df36063（+ 7d007fbb 测试去竞态 / fd456d6b 慢 runner 测试）：{IPA_NAME} {ipa_bytes} B sha256 {ipa_sha}，audit 17/17（{AUDIT_REL}）；fast-ipa #71（run {RUN_ID}）success；verify-fast #121（run {VERIFY_RUN_ID}）success；ui-targeted #108（run {UI_RUN_ID}）19/21 + #109（run {UI_RERUN_ID}）2/0。",
         "evidence": [IPA_REL, AUDIT_REL,
                      f"{EV}/ci/fast-ipa-{RUN_NUMBER}-run.json", f"{EV}/ci/fast-ipa-{RUN_NUMBER}-jobs.json",
                      f"{EV}/ci/verify-fast-{VERIFY_RUN}-run.json", f"{EV}/ci/verify-fast-{VERIFY_RUN}-jobs.json",
                      f"{EV}/ci/ui-targeted-{UI_RUN}-run.json", f"{EV}/ci/ui-targeted-{UI_RERUN}-run.json"]},
        {"id": "device-r71-manual-verification", "ok": bool(r71_device) and bool(t114_device),
         "detail": "老板按 evidence/v3-M8-25/manual-test-r49.md 用 r71 录一条连续视频发交付群，主 Agent 逐帧核对：T120 未收录歌手头像显示专辑封面、T122 播放中拖动后锁屏进度跟随（暂停态 seek/锁屏拖动未单独复测）、T114 新卡片带封面/缺封面、T116 文案、T117 播放恢复、T118 仅 Wi-Fi+蜂窝分享已缓存/正在播放成功（未缓存拦截本次未复测，沿用 r47 截图 + 单测）、T105/T108 回归。核对记录见 device/r71-manual-verification.md、device/r71-manual/*.png 与 README §4。",
         "evidence": r71_device},
        {"id": "docs-consistency", "ok": bool(release),
         "detail": "CHANGELOG v2.5.27 条目、plan（T120/T122/T119/T121 撤销）、README/证据 README、KB 更新到 2.5.27 (34)/r71；delivery/release-notes.md 与 delivery/github-release.json 记录 Release v2.5.27（唯一资产 r71 IPA）。docs/dev/HANDOFF.md 每轮交接会重写，列入 moving_docs_excluded 不参与哈希。",
         "evidence": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/RELEASE.md",
                      "docs/QUICKSTART.md", "docs/FAQ.md", "ios-v3/README.md",
                      "docs/dev/v3-M8-25-plan.md",
                      f"{EV}/delivery/release-notes.md"]},
    ]

    manifest = {
        "round": "v3-M8-25",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": HEAD,
        "version": VERSION,
        "base_commit": BASE,
        "product_commit": PRODUCT,
        "note": "r71 = 2.5.27 (34) 1df36063（+ 7d007fbb 测试去竞态 / fd456d6b 慢 runner 测试 / docs 提交）：T105–T110/T114/T115/T116–T118 收口 + T120 多歌手弹层未收录/无头像歌手头像兜底（Domain端口 ArtistCoverServing，旧版 resolveArtist/songCover 口径）+ T122 seek 落点确认后补 .updateNowPlaying 同步锁屏 Now Playing 进度；T119 搜索去重与 T121 收藏去重经老板确认不是 bug 撤销；T102/T104 已取消。",
        "task": "T105–T110、T114–T118 收口验证/证据/双裁判/Release；T120（未收录歌手头像专辑封面）；T122（锁屏进度跟随拖动）；T119/T121 撤销。",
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
                            "jobs": [{"name": j["name"], "conclusion": j["conclusion"]}
                                     for j in ui_jobs["jobs"]],
                            "result": "19 passed / 2 failed（慢 runner 分享面板等待超时）",
                            "rerun": {"run": UI_RERUN, "id": UI_RERUN_ID,
                                      "conclusion": ui2_run["conclusion"],
                                      "scope": "PlayerUITests/testShareCardPreviewGeneratesAndSends PlayerUITests/testShareSongDownloadedUsesExistingDirectly",
                                      "result": "2 tests / 0 failures"}},
        },
        "ipa": {
            "final_r71": {
                "file": IPA_REL, "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": AUDIT_REL,
                "commit": PRODUCT,
                "ci_run": f"fast-ipa #71 / run {RUN_ID}",
                "signed_install": "device/r71 真机手动验证（手机离线在老板手里；老板按 manual-test-r49.md 录屏）",
            },
            "history": "r70 = 2.5.26 (33) d1186b79 未真机录屏、被 r71 取代；r47 = 2.5.25 (32) cc029357 为上一已验证手动包。",
        },
        "device": {
            "udid": "手机离线（老板手里）",
            "model": "iPhone 15", "ios": "27.2.1",
            "installed": "r71（2.5.27 (34)）由老板手动安装并按 manual-test-r49.md 录屏；证据文件见 device/r71-* 与 README §4",
            "evidence": f"{EV}/device/",
            "note": "r71 手动录屏核对记录见 evidence/v3-M8-25/README.md §4 与本目录 r71-manual-*；r63/r65/r67/r47 旧证据保留。",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"github_release": release,
                     "status": "recorded" if release else "pending"},
        "residuals": [
            "T119 搜索去重 / T121 收藏自动去重：老板 2027-01-02 确认 Avid 与 LilaS 两条都是歌手/演唱不同的两首歌（测试误判），撤销、未改码；不存在已知产品缺陷。",
            "T114 带封面的卡片真机效果以 r71 录屏为准；模拟器真实 App 渲染样张为 demo 无封面版（t114-samples/simulator-r71）。",
            "T78 锁屏/来电/耳机路由、T76 真实 34 首整批无损升级、T90 全库单次预取未补完（429 停批）等历史缺口保留（缺硬件/源侧限制）。",
            "r70（2.5.26 (33)）未真机录屏，被 r71 取代。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/README.md", "docs/ARCHITECTURE.md",
                 "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-25-plan.md",
                 "docs/requirements/2026-12-31-更多菜单与分享及识曲小卡.md",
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
