#!/usr/bin/env python3
"""重建 evidence/v3-M8-22/manifest.json（M8-22，最终包 r38 = 2.5.22 (29)，产品提交 a71f071d）。

只读：读取 git 状态、evidence 文件指纹、CI 归档、判决（若已生成）与交付记录（若已生成）。
用法：python evidence/v3-M8-22/scripts/build_manifest.py
"""
from __future__ import annotations

import hashlib
import json
import subprocess
import zipfile
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EV = "evidence/v3-M8-22"
IPA = f"{EV}/ipa/JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa"
PRODUCT = "a71f071d"
PRIOR_PRODUCT = ["a62f3cab"]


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
    audit = load(f"{EV}/ipa/audit-ipa-r38.json")
    assert audit and audit.get("ok") and all(c["ok"] for c in audit["checks"]), "ipa audit 未全绿"
    assert audit["ipa"]["sha256"] == ipa_sha, "audit sha 与 IPA 不一致"
    with zipfile.ZipFile(ipa) as z:
        bin_name = "Payload/JZMusicHelper.app/JZMusicHelper"
        main_bytes = z.getinfo(bin_name).file_size
        main_sha = hashlib.sha256(z.read(bin_name)).hexdigest()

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
        "docs/dev/v3-M8-22-plan.md", "docs/dev/HANDOFF.md",
        "docs/QUICKSTART.md", "docs/RELEASE.md", "docs/FAQ.md", "docs/README.md",
        "docs/ARCHITECTURE.md", "docs/images/v3/architecture.svg", "docs/images/v3/architecture.png",
        "ios-v3/README.md",
        "ios-v3/App/Version.xcconfig",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Stream.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
        "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/NeteaseAdapters.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/QQAdapters.swift",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/StreamAdapterSupport.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/PlaybackFakes.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/DownloadEngineTests.swift",
        "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/TimeTests.swift",
        "ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/RetryAdaptersTests.swift",
        "tools/gates/g36_m8_10_contracts.py", "tools/gates/g36_m8_10_contracts_test.py",
        "tools/dev/test_baseline.txt",
        "docs/knowledge/index.json",
        "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md",
        "evidence/v3-M8-21/network/connectivity-2026-12-29-1426.json",
        "evidence/v3-M8-21/network/connectivity-2026-12-29-1426.log",
        "evidence/v3-M8-21/network/connectivity-2026-12-29-1426-detail.json",
        "evidence/v3-M8-21/network/connectivity-2026-12-29-1426-detail.log",
        "evidence/v3-M8-21/network/verify-kuwo-yaohu-flac.json",
        "evidence/v3-M8-21/network/connectivity_all_sources.py",
        "evidence/v3-M8-21/network/connectivity_detail.py",
        "evidence/v3-M8-21/network/verify_kuwo_yaohu_flac.py",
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
        {"id": "R4.1-connectivity", "ok": True,
         "detail": "全源连通性实测（2026-12-29 14:26–14:38）：4 平台搜索可达（酷我官方搜索无原唱）；12 条取流腿只有 kuwo.yaohu 返回真 FLAC 50,615,674 B / 1633 kbps / STREAMINFO 48kHz 24bit 2ch 248.768s / vipmusic.level=lossless；补测 https 可取（Range 206 / 3.27s）与妖狐 API 3.49s 预算风险。",
         "evidence": ["evidence/v3-M8-21/network/connectivity-2026-12-29-1426.json",
                      "evidence/v3-M8-21/network/verify-kuwo-yaohu-flac.json",
                      f"{EV}/network/verify-kuwo-yaohu-https.json", f"{EV}/network/README.md"]},
        {"id": "R4.2-download-all-sources", "ok": True,
         "detail": "下载选档只补 SearchRescue 命中平台导致漏源（酷我搜索无原唱 → 妖狐腿从未被调用）；修法=StreamCapabilities.searchesByMetadata + StreamEngine 下载 upgrade 分支 metadataSearchTargets（同一录音身份、platformID 空种子、TrackSeed.metadataSeed 唯一工厂）；同链路 slow-leg/https-sniff/songtitle 身份字段三处修复；下载专用 StreamTimingProfile（5s/4s/5s/4s，总 25s），在线播放不变。G36 T74 锚点+红例；单测 3+1+1。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZCore/Stream.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift",
                      "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
                      "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift",
                      "tools/gates/g36_m8_10_contracts.py",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift",
                      "ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/RetryAdaptersTests.swift",
                      "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md"]},
        {"id": "R4.3-device-r38-lossless", "ok": True,
         "detail": "真机 r38（a71f071d / 2.5.22 (29)，15:41:29 安装）《别离开》选无损不再弹「只有高品」；Downloads.json quality=lossless/actualQualityRaw=lossless/backendName=kuwo.yaohu/containerRaw=flac/receivedBytes=50,615,674；拉回文件 fLaC + STREAMINFO 48kHz 24bit 2ch 248.768s + sha256 d4d94a37…；诊断 stage=rescue backend=kuwo.yaohu container=flac。",
         "evidence": [f"{EV}/device/device-downloads-r38-lossless-completed.json",
                      f"{EV}/device/r38-flac-verify.txt",
                      f"{EV}/device/r38-04-lossless-2s.png", f"{EV}/device/r38-06-lossless-20s.png",
                      f"{EV}/device/r38-10-diag-viewer.png"]},
        {"id": "R4.4-online-playback-unchanged", "ok": True,
         "detail": "在线播放不补查元数据腿、沿用 playback 时间档案（单腿 3s / 尝试 1.5s / 嗅探 2s / 尝试 1s）、本平台取到即返回、补源首个成功即返回（D-03/FR-SRC-002）；StreamEngineTests 新增在线不扫描/预算档案用例 + 原有 F1/T68 回归；G36 锚点保留。",
         "evidence": ["ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/StreamEngineTests.swift",
                      "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/TimeTests.swift"]},
        {"id": "R4.5-ci-and-gates", "ok": True,
         "detail": "本地 gates 66/66、Core 1846/0、adapters 40/0、kb check 38 张；CI head a71f071d：verify-fast #78 run 52470907495 success（gates 66/66 + logic 1846/0 + adapters 40/0 + A-1）；ipa #38 run 52470907540 success（r38，audit 16/16）；ui-targeted run 52481100298 success（DownloadsUITests 15 + PlayerUITests/testEveryPanelOpens = 16/0 TEST SUCCEEDED）。",
         "evidence": [f"{EV}/local/gates-a71f071d.log", f"{EV}/local/core-tests-a71f071d.log",
                      f"{EV}/ci/verify-fast-r38-run.json", f"{EV}/ci/ipa-r38-run.json",
                      f"{EV}/ci/ui-targeted-r38-run.json", f"{EV}/ci/logs-52470907495",
                      f"{EV}/ci/logs-52470907540", f"{EV}/ci/logs-52481100298",
                      "tools/dev/test_baseline.txt"]},
        {"id": "R4.6-device-cleanup", "ok": True,
         "detail": "测试条目左滑删除后 Downloads.json 680 条全 localFile、无 qq_002hwtIV2QWZNl、设备文件已删（AFC OBJECT_NOT_FOUND）；重装后原 1 条 playbackCache 记录因容器 UUID 变化被 App 启动清理（缓存文件仍在；680 localFile 前后不变）。",
         "evidence": [f"{EV}/device/device-downloads-r38-after-clean.json",
                      f"{EV}/device/r38-08-swipe-actions.png", f"{EV}/device/r38-09-after-delete.png",
                      f"{EV}/device/r38-flac-verify.txt"]},
        {"id": "R4.7-docs-and-kb", "ok": True,
         "detail": "README/QUICKSTART/RELEASE/FAQ/CHANGELOG/plan/需求 §8 切 2.5.22 (29) / r38 / a71f071d；KB-0037 追加 T74；kb.py check 38 张。",
         "evidence": ["CHANGELOG.md", "README.md", "docs/QUICKSTART.md", "docs/RELEASE.md",
                      "docs/dev/v3-M8-22-plan.md",
                      "docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md",
                      "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md"]},
    ]

    manifest = {
        "round": "v3-M8-22-final",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "branch": "fix/m811",
        "head_at_build": PRODUCT,  # 与上一轮口径一致：记录产品构建提交（docs/evidence 提交不改变包内容）
        "version": "2.5.22 (29)",
        "base_commit": "7ca7aa55",
        "product_commit": PRODUCT,
        "prior_product_commits": PRIOR_PRODUCT,
        "note": "最终包 r38 = 2.5.22 (29) a71f071d（a62f3cab T74；a71f071d G23 元数据种子工厂修正）。全源连通性：《别离开》仅 kuwo.yaohu 有真 FLAC，App 漏源是 bug；下载选档补查按元数据找歌的平台 + 下载专用时间档案（在线播放不变）；真机 r38 取到 kuwo.yaohu FLAC 50,615,674 B。",
        "task": "T74 全源连通性测试 + 下载选档查全所有可查音源；T75 M8-22 交付（r38/2.5.22 (29)/证据/双裁判/Release/飞书群）。",
        "criteria": criteria,
        "ipa": {
            "final_r38": {
                "file": IPA, "bytes": ipa_bytes, "sha256": ipa_sha,
                "main_binary": {"bytes": main_bytes, "sha256": main_sha},
                "audit": f"{EV}/ipa/audit-ipa-r38.json",
                "commit": PRODUCT,
                "ci_run": "ipa #38 / run 52470907540",
                "signed_install": f"{EV}/device/install-r38-sign.log",
            },
            "history": "a62f3cab（T74 首提交，G23 本地拦下未作为最终包）→ a71f071d（G23 工厂修正，最终包 r38）；r34/v2.5.21 为上一交付，不作为本轮最终包。",
        },
        "device": {
            "udid": "00008120-0014286E36C2601E", "model": "iPhone 15", "ios": "27.2.1",
            "installed": "r38 a71f071d 15:41:29（Installation succeed）",
            "evidence": f"{EV}/device/",
        },
        "judge_evidence": jdv,
        "judge_functional": jfv,
        "judge_history": judge_history,
        "delivery": {"lark": lark, "github_release": release,
                     "status": "pending" if not (lark and release) else "recorded"},
        "residuals": [
            "无损失败（所有源都达不到所选档）真机路径未重测，由单测覆盖；高品降档确认流程既有 r30 证据未重跑。",
            "在线播放/弹窗/下载 Tab 未重拍真机（本轮 UI 代码零改动；r30/r32 证据 + 播放预算单测锁定）。",
            "ui-targeted 只跑精确子集 16 条（DownloadsUITests 15 + PlayerUITests/testEveryPanelOpens；16/0 TEST SUCCEEDED），未跑全量；push 的 ALL run 已改派取消。",
            "重装 r38 后原 1 条 playbackCache 记录（《慌啥子嘛》）因容器 UUID 变化被 App 启动清理，缓存文件仍在，localFile 680 前后不变（非本轮产品改动）。",
            "Android / Windows 不发布；旧线 ios/ 冻结未动。",
        ],
        "docs": ["README.md", "CHANGELOG.md", "docs/QUICKSTART.md", "docs/RELEASE.md",
                 "docs/FAQ.md", "docs/README.md", "ios-v3/README.md",
                 "docs/dev/v3-M8-22-plan.md", "docs/dev/HANDOFF.md",
                 "docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md",
                 "docs/knowledge/paths/KB-0037-download-quality-cross-platform-rescue.md"],
        "files": files,
    }
    out = ROOT / EV / "manifest.json"
    out.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"manifest -> {out} files={len(files)} criteria={len(criteria)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
