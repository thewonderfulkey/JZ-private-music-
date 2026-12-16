#!/usr/bin/env python3
"""M6-S2 `evidence_v3.device_discover_s2_entry` 自测（不碰设备/不联网/不写 evidence/v3-M6）。

用法（仓库根）：`py -3.14 tools/dev/m6_s2_evidence_selftest.py`
- 合成 `evidence/v3-M6/device/discover/`（含 S2 全部必选轮/可选 D15c+D15d+D16b/快照/源对照/
  bili-identity/banner-rotation/50 张截图）→ 要求 **80 checks 全 true**（含可选 d16b）；
- 真实 S1 `device_discover_entry` 必须仍 ok（39 checks/16 runs）；
- 真实 S2：若 `device/discover/s2_pre/snapshot.json` 已落，则真实 `device_discover_s2_entry`
  必须 ok（当前 77 checks，D16b 未做）；未落才要求如实报缺。

`d15c_no_fake_cache` 回归：真实快照 `sections.bilibiliChart` 是 `{"present": false}`
（key 仍在，不是缺 key），夹具按真实形状构造，防 `not section(...)` 真值误判复发。
"""
from __future__ import annotations

import json
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "dev"))
import evidence_v3 as ev  # noqa: E402

TODAY = "2026-12-15"
PRE_FAV = ["你比从前快乐"]
LEGACY = {"downloads_sha256": "abc", "legacy_record_count": 688,
          "file_counts": {"Download/Music": 688}}


def write(root: Path, rel: str, payload) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")


def snap(cache_files=None, sections=None, favorite_titles=None, recent=0, search=0,
         appearance="system", legacy=None, images=0, url_cache=False, host_today=TODAY):
    cache_files = cache_files or []
    sections = sections or {}
    return {
        "captured_at": "2026-12-15T10:00:00+00:00",
        "host_today": host_today,
        "discover_cache": {
            "exists": bool(cache_files), "files": cache_files,
            "all_sections_today": bool(sections) and all(
                (sections[k].get("present") and sections[k].get("day") == TODAY) for k in sections),
        },
        "sections": sections,
        "images_cache": {"exists": images > 0, "file_count": images},
        "url_cache": {"exists": url_cache},
        "data": {"favorites": {"titles": PRE_FAV if favorite_titles is None else favorite_titles},
                 "recent_plays": {"count": recent},
                 "search_history": {"count": search},
                 "appearance": appearance},
        "legacy": LEGACY if legacy is None else legacy,
    }


def section(day=TODAY, count=20, sha="sha-bili", list_id=455, period=234, chart_kind=1):
    return {"present": True, "day": day, "count": count, "sha256": sha,
            "list_id": list_id, "period": period, "chart_kind": chart_kind}


def fentry(name, day=TODAY, sha="sha-x", count=10, **extra):
    row = {"name": name, "day": day, "sha256": sha, "count": count}
    row.update(extra)
    return row


def manifest(ids):
    return {"verdict": "PASS", "results": [{"id": rid, "ok": True, "detail": ""} for rid in ids],
            "captured_at": "2026-12-15T10:00:00+00:00"}


def manual_manifest(expects, forbids, vanishes=(), keep_after=()):
    results = [{"id": "manual.video", "ok": True, "detail": "30 帧"}]
    results += [{"id": f"manual.expect:{x}", "ok": True, "detail": "1 帧命中"} for x in expects]
    results += [{"id": f"manual.forbid:{x}", "ok": True, "detail": "0 帧命中"} for x in forbids]
    results += [{"id": f"manual.vanish:{x}", "ok": True, "detail": "最后命中 t0500，之后 2 帧未再出现"}
                for x in vanishes]
    results += [{"id": f"manual.keep_after:{x}", "ok": True, "detail": "2 帧命中"} for x in keep_after]
    return {"verdict": "PASS", "results": results, "captured_at": "2026-12-15T10:00:00+00:00"}


def build(root: Path) -> None:
    base = "evidence/v3-M6/device/discover/"
    write(root, base + "s2_pre/snapshot.json", snap())
    write(root, base + "d12/manifest.json", manifest([f"d12-{i}" for i in range(10)]))
    d12_files = [
        fentry("section-banner.json", count=2, sha="sha-banner"),
        fentry("section-artists.json", count=30, total=8712, sha="sha-artists"),
        fentry("section-newReleases.json", count=100, sha="sha-new"),
        fentry("section-kuwoHot.json", count=100, sha="sha-kuwo"),
        fentry("section-neteaseHot.json", count=100, sha="sha-ne"),
        fentry("section-bilibiliChart.json", count=20, sha="sha-bili", list_id=455, period=234, chart_kind=1),
        fentry("section-playlistSquare.json", count=30, total=100, sha="sha-square"),
        fentry("square-netease-p1.json", count=30, total=30, sha="sha-sq-ne"),
        fentry("bili-periods-hot.json", count=1, sha="sha-bp-h", latest_list_id=455, latest_period=234),
        fentry("bili-chart-455.json", count=20, sha="sha-bc-455", list_id=455),
    ]
    d12_sections = {
        "banner": section(count=2, sha="sha-banner"),
        "artists": section(count=30, sha="sha-artists"),
        "newReleases": section(count=100, sha="sha-new"),
        "kuwoHot": section(count=100, sha="sha-kuwo"),
        "neteaseHot": section(count=100, sha="sha-ne"),
        "bilibiliChart": section(count=20, sha="sha-bili", list_id=455, period=234, chart_kind=1),
        "playlistSquare": section(count=30, sha="sha-square"),
    }
    write(root, base + "d12/snapshot.json", snap(cache_files=d12_files, sections=d12_sections, images=5, recent=0, search=0))
    for meta in ("neteaseHot", "neteasePlaylists", "banner", "biliHot", "biliCreation"):
        write(root, base + f"s2-source/{meta}-meta.json", {"name": meta, "ok": True, "status": 200})
    write(root, base + "d12/source-compare-neteaseHot.json",
          {"order_equal": True, "compared": 100, "actual_count": 100, "mismatch_count": 0})
    write(root, base + "d12/source-compare-neteasePlaylists.json",
          {"order_equal": True, "compared": 30, "actual_count": 30})
    write(root, base + "d12/source-compare-banner.json",
          {"ok": True, "cache_count": 2, "source_usable_count": 2})

    # D15A 离线无缓存（全失败：子行失败行出现→点 × 后消失；Banner/Bili 隐藏）
    # 关闭按钮可见为 ×，a11y「关闭这一行」不可 OCR → vanish/keep-after 验证关闭生效。
    d15a_expects = ["发现", "搜索歌曲", "网络不可用", "重试", "网易歌单暂时取不到"]
    d15a_forbids = ["Bilibili", "我的歌单", "猜你喜欢", "编辑精选", "酷我热歌榜", "最新单曲",
                    "歌手大全", "歌单广场", "网易热歌"]
    write(root, base + "d15a/manual-report.json", {})
    write(root, base + "d15a/manifest.json", manual_manifest(
        d15a_expects, d15a_forbids,
        vanishes=["网易歌单暂时取不到"], keep_after=["网络不可用"]))
    write(root, base + "d15a/snapshot.json", snap())

    # D13A / D13B / D13C
    write(root, base + "d13a/snapshot.json", snap(cache_files=d12_files, sections=d12_sections, recent=1, images=6))
    write(root, base + "d13a/manifest.json", manifest([f"d13a-{i}" for i in range(10)]))
    d13b_files = d12_files + [fentry("netease-playlist-1842.json", count=50, total=120, sha="sha-npl", playlist_id="1842")]
    write(root, base + "d13b/snapshot.json", snap(cache_files=d13b_files, sections=d12_sections, recent=1, images=7))
    write(root, base + "d13b/manifest.json", manifest([f"d13b-{i}" for i in range(10)]))
    write(root, base + "d13c/snapshot.json", snap(cache_files=d13b_files, sections=d12_sections, recent=1, images=8))
    write(root, base + "d13c/manifest.json", manifest([f"d13c-{i}" for i in range(10)]))

    # D14A（hot 455 + creation 456 + 切旧期 454 → 3 个 chart；心形 +1）
    d14a_files = d13b_files + [
        fentry("bili-periods-creation.json", count=1, sha="sha-bp-c", latest_list_id=456, latest_period=56),
        fentry("bili-chart-456.json", count=30, sha="sha-bc-456", list_id=456),
        fentry("bili-chart-454.json", count=30, sha="sha-bc-454", list_id=454),
    ]
    write(root, base + "d14a/snapshot.json", snap(cache_files=d14a_files, sections=d12_sections,
                                                  favorite_titles=PRE_FAV + ["Demo B站热歌 001"], recent=1, images=10))
    write(root, base + "d14a/manifest.json", manifest([f"d14a-{i}" for i in range(12)]))
    write(root, base + "d14a/source-compare-biliHot.json",
          {"order_equal": True, "fields_equal": True, "compared": 20, "actual_count": 20})
    write(root, base + "d14a/source-compare-biliCreation.json",
          {"order_equal": True, "fields_equal": True, "compared": 30, "actual_count": 30})

    # D14B（心形复原；scan_rows + 队列/MiniPlayer）
    write(root, base + "d14b/snapshot.json", snap(cache_files=d14a_files, sections=d12_sections,
                                                  recent=2, images=11))
    scan_results = [
        {"id": "BILI.1", "ok": True, "detail": "『Demo B站二创 001』/『Demo 歌手A · 专辑A』 点(0.5,0.5) 打开=True 标题=True 歌手=True 封面=0.9@2.5s/0.8@4s"},
        {"id": "BILI.2", "ok": True, "detail": "『Demo B站二创 002』/『Demo 歌手B · 专辑B』 点(0.5,0.6) 打开=True 标题=True 歌手=True 封面=0.9@2.5s/0.8@4s"},
        {"id": "BILI.3", "ok": True, "detail": "『Demo B站二创 003』/『Demo 歌手C · 专辑C』 点(0.5,0.7) 打开=True 标题=True 歌手=True 封面=0.9@2.5s/0.8@4s"},
        {"id": "BILI.done", "ok": True, "detail": "共扫 3 行"},
        {"id": "d14b-tap-row", "ok": True, "detail": "第 1 行「Demo B站二创 001」@(0.5,0.5)"},
        {"id": "d14b-player-title", "ok": True, "detail": "期望「Demo B站二创 001」→ 命中"},
        {"id": "d14b-queue-origin", "ok": True, "detail": "屏幕上有「来自榜单」"},
        {"id": "d14b-queue-title", "ok": True, "detail": "期望「Demo B站二创 001」→ 命中"},
        {"id": "d14b-mini-title", "ok": True, "detail": "期望「Demo B站二创 001」→ 命中"},
    ]
    write(root, base + "d14b/manifest.json", {"verdict": "PASS", "results": scan_results})
    write(root, base + "d14b/bili-identity.json", {
        "ok": True, "rows_checked": 3, "cover_scored_rows": 2,
        "all_title_match": True, "all_singer_match": True, "all_cover_ok": True,
        "flip_count": 0, "queue": {"origin_ok": True, "current_title_ok": True},
        "mini": {"title_ok": True}, "scanned_titles": ["Demo B站二创 001"],
        "historical_sample_present": False,
    })

    # D15B（stale：旧内容+提示；不是无缓存失败行；子行无 × 由帧人工核对 + UI 用例覆盖）
    d15b_files = d14a_files
    before = snap(cache_files=d15b_files, sections=d12_sections, recent=2, images=11)
    after = snap(cache_files=d15b_files, sections=d12_sections, recent=2, images=11)
    write(root, base + "d15b/before.json", before)
    write(root, base + "d15b/snapshot.json", after)
    d15b_expects = ["刚才没刷新成功", "Bilibili全站音乐榜", "网易热歌榜", "歌单广场", "歌手大全", "酷我热歌榜"]
    d15b_forbids = ["网络不可用", "我的歌单", "网易歌单暂时取不到"]
    write(root, base + "d15b/manual-report.json", {})
    write(root, base + "d15b/manifest.json", manual_manifest(d15b_expects, d15b_forbids))

    # D16（Banner 轮播 + 点卡→网易歌单详情）
    d16_files = d14a_files + [fentry("netease-playlist-999.json", count=12, total=12, sha="sha-npl2", playlist_id="999")]
    write(root, base + "d16/snapshot.json", snap(cache_files=d16_files, sections=d12_sections, recent=2, images=12))
    write(root, base + "d16/manifest.json", manifest([f"d16-{i}" for i in range(10)]))
    write(root, base + "d16/banner-rotation.json", {"ok": True, "banner_count": 2, "changed": True})
    write(root, base + "d16/banner-identity.json",
          {"ok": True, "cache_count": 2, "source_usable_count": 2, "cache_titles": ["a", "b"]})

    # D17（顺序 + 我的歌单不出现 + 同日零请求）
    write(root, base + "d17/snapshot.json", snap(cache_files=d16_files, sections=d12_sections, recent=2, images=12))
    d17_ids = [
        "d17-order-artists", "d17-order-recent", "d17-order-new", "d17-order-kuwoHot",
        "d17-order-neteaseHot", "d17-order-bilibili", "d17-order-square",
        "d17-recent-module",
        "d17-no-myplaylists", "d17-no-myplaylists-top", "d17-no-myplaylists-mid",
        "d17-no-guess", "d17-no-guess-top", "d17-no-editor", "d17-no-editor-top",
    ]
    write(root, base + "d17/manifest.json", manifest(d17_ids))

    # D18（深色/相邻/键盘；外观复原；搜索 love）
    write(root, base + "d18/snapshot.json", snap(cache_files=d16_files, sections=d12_sections,
                                                  recent=2, search=1, appearance="system", images=13))
    write(root, base + "d18/manifest.json", manifest([f"d18-{i}" for i in range(12)]))

    # 可选轮（存在才校验）：D16B / D15C / D15D（D15C/D15D 在 D18 后；recent=2/search=1 与 D18 一致）
    write(root, base + "d16b/snapshot.json", snap(cache_files=d16_files, sections=d12_sections, recent=2, images=12))
    write(root, base + "d16b/manifest.json", manifest(["d16b-top-title", "d16b-top-artists"]))
    write(root, base + "d16b/banner-rotation.json",
          {"ok": True, "banner_count": 2, "changed": False, "reduce_motion": True})
    d15c_files = [item for item in d12_files
                  if not item["name"].startswith(("bili-", "square-netease"))
                  and item["name"] != "section-bilibiliChart.json"]
    # 真实快照里 sections 仍列出 bilibiliChart，只是 present=False（不能被 dict 真值蒙混）。
    d15c_sections = dict(d12_sections)
    d15c_sections["bilibiliChart"] = {"present": False}
    d15c_snap = snap(cache_files=d15c_files, sections=d15c_sections, recent=2, search=1, images=13)
    write(root, base + "d15c/snapshot.json", d15c_snap)
    write(root, base + "d15c/before.json", d15c_snap)
    write(root, base + "d15c/manual-report.json", {})
    write(root, base + "d15c/manifest.json", manual_manifest(
        ["酷我热歌榜", "网易歌单暂时取不到", "重试"],
        ["Bilibili", "我的歌单", "猜你喜欢"],
        vanishes=["网易歌单暂时取不到"], keep_after=["歌单广场"]))
    d15d_files = [item for item in d12_files if not item["name"].startswith("bili-")]
    d15d_snap = snap(cache_files=d15d_files, sections=d12_sections, recent=2, search=1, images=13)
    write(root, base + "d15d/snapshot.json", d15d_snap)
    write(root, base + "d15d/before.json", d15d_snap)
    write(root, base + "d15d/manual-report.json", {})
    write(root, base + "d15d/manifest.json", manual_manifest(
        ["Bilibili全站音乐榜", "网络不可用", "重试"],
        ["我的歌单", "来自榜单", "播放全部"]))

    # CLEANUP / POST
    write(root, base + "s2_cleanup/clean-cache.json", {"ok": True, "removed": []})
    write(root, base + "s2_cleanup/manifest.json", manifest(["s2-cleanup-1", "s2-cleanup-2", "s2-cleanup-3", "s2-cleanup-4"]))
    write(root, base + "s2_post/snapshot.json", snap(cache_files=[], sections=[], recent=0, search=0,
                                                      appearance="system", images=0))
    for i in range(50):
        path = root / base / "d12" / f"shot-{i:02d}.png"
        path.write_bytes(b"\x89PNG\r\n\x1a\n" + bytes([i]))


def main() -> int:
    with tempfile.TemporaryDirectory() as raw:
        root = Path(raw)
        build(root)
        result = ev.device_discover_s2_entry(root, root / "evidence/v3-M6")
        false_checks = [key for key, value in result["checks"].items() if not value]
        print(f"S2 entry ok={result['ok']} checks={len(result['checks'])} false={false_checks}")
        if result["issues"]:
            print("issues:", result["issues"][:8])
        if not result["ok"] or false_checks:
            return 1
        print("SYNTHETIC S2 EVIDENCE SELFTEST PASS")

    # 真实 S1：device/discover 仍 ok；真实 S2：已落则必须 ok，未落才要求如实报缺。
    real_root = ROOT
    s1 = ev.device_discover_entry(real_root, real_root / "evidence/v3-M6")
    print(f"real S1 device entry ok={s1['ok']} checks={len(s1['checks'])} runs={len(s1['runs'])}")
    if not s1["ok"]:
        print("issues:", s1["issues"][:5])
        return 1
    s2 = ev.device_discover_s2_entry(real_root, real_root / "evidence/v3-M6")
    real_s2_present = (real_root / "evidence/v3-M6/device/discover/s2_pre/snapshot.json").is_file()
    print(f"real S2 present={real_s2_present} -> ok={s2['ok']} checks={len(s2['checks'])} "
          f"issues={len(s2['issues'])}")
    if real_s2_present:
        if not s2["ok"]:
            print("issues:", s2["issues"][:8])
            return 1
    elif s2["ok"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
