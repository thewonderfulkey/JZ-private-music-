#!/usr/bin/env python3
"""M6 真机取证用「源接口快照」：只读、顺序、一次（每端点 1 次，不并发、不重试）。

用途：把源接口原始响应与 App 缓存（`Library/Caches/Discover/*.json`）逐项对照，证明：
  - S1（FR-HOME-006/008）：酷我热歌官方顺序、酷我最新单曲发行日稳定排序；
  - S2（FR-HOME-006/009/010/014）：
      `neteaseHot`       网易热歌榜（`/api/v3/playlist/detail?id=3778678&n=100`）
      `neteasePlaylists` 网易歌单列表（`/api/playlist/list?cat=全部&limit=30&offset=0`）
      `banner`           网易首页 Banner 块（`/api/homepage/block/page?...`）
      `biliHot`          B 站全站榜期数索引 + 最新期曲目（all_period list_type=1 → music_list）
      `biliCreation`     B 站二创榜期数索引 + 最新期曲目（all_period list_type=3 → music_list）
      `neteaseDetail`    网易歌单详情（需 `--netease-playlist-id`；同 playlist/detail）

请求预算（零重试、顺序执行、记录时间/URL/状态）：
  - 默认（向后兼容 S1）：`kuwoHot,latest` = 2 GET；
  - S2 一次完整集：`neteaseHot,neteasePlaylists,banner,biliHot,biliCreation` = 7 GET
    （网易 3 + B 站 4；B 站 all_period→music_list 有依赖，必须 2 步）；
  - 可选 `neteaseDetail` = +1 GET（D13b 选定歌单 id 后）。
  **同一会话不要重复跑**；遇 429/403/风控/验证码 → 立即停、写 meta、不换方法重试；
  失败原样记录（不静默降级），由下一窗口/主 Agent 决定是否重跑。

用法：
    # S1（旧命令不变）
    py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/source
    # S2（真机阶段跑一次；输出到 s2-source/）
    py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/s2-source \
        --sources neteaseHot,neteasePlaylists,banner,biliHot,biliCreation
    # 可选（D13b 打开某网易歌单后）
    py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/s2-source \
        --sources neteaseDetail --netease-playlist-id <id>
产物：
    kuwoHot-raw.json / kuwoHot-meta.json；latest-raw.json / latest-meta.json
    neteaseHot-raw.json / meta；neteasePlaylists-raw.json / meta；banner-raw.json / meta
    biliHot-periods-raw.json + biliHot-raw.json + biliHot-meta.json
    biliCreation-periods-raw.json + biliCreation-raw.json + biliCreation-meta.json
    neteaseDetail-raw.json / meta
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

MOBILE_UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
             "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
KW_HEADERS = {
    "User-Agent": MOBILE_UA,
    "Accept": "application/json, text/javascript, */*; q=0.01",
    "Referer": "https://www.kuwo.cn/",
}
NETEASE_HEADERS = {
    "User-Agent": MOBILE_UA,
    "Accept": "application/json, text/javascript, */*; q=0.01",
    "Referer": "https://music.163.com/",
}
# B 站匿名直连：无 Referer/cookie/csrf（旧版/调研实测）。
BILI_HEADERS = {
    "User-Agent": MOBILE_UA,
    "Accept": "application/json",
}

KUWO_HOT_URL = "https://kbangserver.kuwo.cn/ksong.s?from=pc&type=bang&id=16&pn=0&rn=100"
KUWO_LATEST_URL = ("https://wapi.kuwo.cn/api/www/playlist/playListInfo"
                   "?pid=1082685104&pn=0&rn=100&httpsStatus=1")
NETEASE_HOT_URL = "https://music.163.com/api/v3/playlist/detail?id=3778678&n=100"
NETEASE_PLAYLISTS_URL = ("https://music.163.com/api/playlist/list"
                         "?cat=%E5%85%A8%E9%83%A8&limit=30&offset=0")
NETEASE_BANNER_URL = "https://music.163.com/api/homepage/block/page?refresh=false&cursor=&pageType=0"
BILI_ALL_PERIOD_URL = ("https://api.bilibili.com/x/copyright-music-publicity/toplist/all_period"
                       "?list_type={list_type}&web_location=333.934")
BILI_MUSIC_LIST_URL = ("https://api.bilibili.com/x/copyright-music-publicity/toplist/music_list"
                       "?list_id={list_id}&web_location=333.934")
NETEASE_DETAIL_URL = "https://music.163.com/api/v3/playlist/detail?id={id}&n=100"

SIMPLE_SOURCES = ("kuwoHot", "latest", "neteaseHot", "neteasePlaylists", "banner")
BILI_SOURCES = {"biliHot": 1, "biliCreation": 3}
ALL_SOURCES = SIMPLE_SOURCES + tuple(BILI_SOURCES) + ("neteaseDetail",)
DEFAULT_SOURCES = "kuwoHot,latest"


def iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def _http_get(url: str, headers: dict, timeout: float = 25) -> dict:
    """单次 GET（不重试）；返回 bytes/status/错误。"""
    started = time.monotonic()
    started_at = iso_now()
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            body = response.read()
            result = {"ok": True, "status": response.status,
                      "content_type": response.headers.get("Content-Type", ""),
                      "body": body, "error": None}
    except Exception as exc:  # noqa: BLE001 - 只读探针：失败写进 meta，不伪造
        result = {"ok": False, "status": None, "content_type": "",
                  "body": None, "error": f"{type(exc).__name__}: {exc}"}
    result["elapsed_sec"] = round(time.monotonic() - started, 2)
    result["started_at"] = started_at
    result["finished_at"] = iso_now()
    return result


def _save_raw(outdir: Path, name: str, body: bytes) -> dict:
    path = outdir / f"{name}-raw.json"
    path.write_bytes(body)
    return {"raw_file": str(path), "bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}


def _write_meta(outdir: Path, name: str, meta: dict) -> dict:
    path = outdir / f"{name}-meta.json"
    path.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(meta, ensure_ascii=False))
    return meta


def fetch_simple(name: str, url: str, headers: dict, outdir: Path) -> dict:
    """单端点：一次 GET → `<name>-raw.json` + `<name>-meta.json`。"""
    response = _http_get(url, headers)
    meta = {
        "name": name, "url": url, "started_at": response["started_at"],
        "finished_at": response["finished_at"], "elapsed_sec": response["elapsed_sec"],
        "ok": response["ok"], "status": response["status"],
        "content_type": response["content_type"],
    }
    if response["ok"] and response["body"] is not None:
        meta.update(_save_raw(outdir, name, response["body"]))
    else:
        meta["error"] = response["error"] or "empty body"
    return _write_meta(outdir, name, meta)


def latest_bili_period(raw: bytes) -> tuple[int, int] | None:
    """从 `all_period` 原始响应里取最新一期 (list_id, period)。

    `data.list` 是年份 key → `[{ID, priod, publish_time}]` 的字典；展平后取 `priod` 最大项
    （同 period 取 publish_time 较新/出现顺序靠前者）。纯函数，便于离线用夹具自测。
    """
    try:
        obj = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return None
    data = obj.get("data") if isinstance(obj, dict) else None
    raw_list = data.get("list") if isinstance(data, dict) else None
    if not isinstance(raw_list, dict):
        return None
    entries: list[tuple[int, int, int, int]] = []
    for year_key, rows in raw_list.items():
        if not isinstance(rows, list):
            continue
        try:
            year = int(year_key)
        except (TypeError, ValueError):
            year = 0
        for row in rows:
            if not isinstance(row, dict):
                continue
            try:
                list_id = int(row.get("ID"))
                period = int(row.get("priod"))
            except (TypeError, ValueError):
                continue
            try:
                publish_time = int(row.get("publish_time") or 0)
            except (TypeError, ValueError):
                publish_time = 0
            entries.append((period, publish_time, list_id, year))
    if not entries:
        return None
    entries.sort(key=lambda item: (item[0], item[1]), reverse=True)
    _, _, list_id, _ = entries[0]
    return list_id, entries[0][0]


def fetch_bili(name: str, list_type: int, outdir: Path) -> dict:
    """B 站复合端点：all_period（1 GET）→ 最新期 music_list（1 GET）；顺序、不重试。"""
    periods_url = BILI_ALL_PERIOD_URL.format(list_type=list_type)
    periods_response = _http_get(periods_url, BILI_HEADERS)
    meta: dict = {
        "name": name, "started_at": periods_response["started_at"],
        "list_type": list_type, "requests": [], "ok": False,
    }
    request_row = {
        "role": "all_period", "url": periods_url,
        "started_at": periods_response["started_at"],
        "finished_at": periods_response["finished_at"],
        "elapsed_sec": periods_response["elapsed_sec"],
        "ok": periods_response["ok"], "status": periods_response["status"],
        "content_type": periods_response["content_type"],
        "error": periods_response["error"],
    }
    if periods_response["ok"] and periods_response["body"] is not None:
        request_row.update(_save_raw(outdir, f"{name}-periods", periods_response["body"]))
    meta["requests"].append(request_row)
    if not periods_response["ok"] or periods_response["body"] is None:
        meta["error"] = f"all_period failed: {periods_response['error']}"
        meta["finished_at"] = periods_response["finished_at"]
        return _write_meta(outdir, name, meta)

    latest = latest_bili_period(periods_response["body"])
    if latest is None:
        meta["error"] = "all_period 解析不到最新期（data.list/ID/priod）"
        meta["finished_at"] = periods_response["finished_at"]
        return _write_meta(outdir, name, meta)
    list_id, period = latest
    music_url = BILI_MUSIC_LIST_URL.format(list_id=list_id)
    music_response = _http_get(music_url, BILI_HEADERS)
    request_row = {
        "role": "music_list", "url": music_url,
        "started_at": music_response["started_at"],
        "finished_at": music_response["finished_at"],
        "elapsed_sec": music_response["elapsed_sec"],
        "ok": music_response["ok"], "status": music_response["status"],
        "content_type": music_response["content_type"],
        "error": music_response["error"],
    }
    if music_response["ok"] and music_response["body"] is not None:
        request_row.update(_save_raw(outdir, name, music_response["body"]))
    meta["requests"].append(request_row)
    meta.update({
        "list_id": list_id,
        "period": period,
        "started_at": periods_response["started_at"],
        "finished_at": music_response["finished_at"],
        "ok": bool(periods_response["ok"] and music_response["ok"]
                   and music_response["body"] is not None),
        "status": music_response["status"],
    })
    if not meta["ok"]:
        meta["error"] = f"music_list failed: {music_response['error']}"
    meta.update({key: value for key, value in request_row.items()
                 if key in ("bytes", "sha256", "raw_file")})
    return _write_meta(outdir, name, meta)


def main() -> int:
    parser = argparse.ArgumentParser(description="M6 只读源快照（一次、顺序、不重试）")
    parser.add_argument("--outdir", required=True)
    parser.add_argument("--sources", default=DEFAULT_SOURCES,
                        help=f"逗号分隔；可选 {','.join(ALL_SOURCES)}；默认 {DEFAULT_SOURCES}（S1 向后兼容）")
    parser.add_argument("--netease-playlist-id", default="",
                        help="选 neteaseDetail 时必填（D13b 打开的网易歌单 id）")
    args = parser.parse_args()

    sources = [item.strip() for item in args.sources.split(",") if item.strip()]
    unknown = [item for item in sources if item not in ALL_SOURCES]
    if unknown:
        print(f"✘ 未知 source：{unknown}（可选 {', '.join(ALL_SOURCES)}）", file=sys.stderr)
        return 2
    if "neteaseDetail" in sources and not args.netease_playlist_id.strip():
        print("✘ --sources 含 neteaseDetail 时必须给 --netease-playlist-id", file=sys.stderr)
        return 2

    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    results: list[dict] = []
    request_count = 0

    for source in sources:
        if source == "kuwoHot":
            results.append(fetch_simple(source, KUWO_HOT_URL, KW_HEADERS, outdir)); request_count += 1
        elif source == "latest":
            results.append(fetch_simple(source, KUWO_LATEST_URL, KW_HEADERS, outdir)); request_count += 1
        elif source == "neteaseHot":
            results.append(fetch_simple(source, NETEASE_HOT_URL, NETEASE_HEADERS, outdir)); request_count += 1
        elif source == "neteasePlaylists":
            results.append(fetch_simple(source, NETEASE_PLAYLISTS_URL, NETEASE_HEADERS, outdir)); request_count += 1
        elif source == "banner":
            results.append(fetch_simple(source, NETEASE_BANNER_URL, NETEASE_HEADERS, outdir)); request_count += 1
        elif source in BILI_SOURCES:
            results.append(fetch_bili(source, BILI_SOURCES[source], outdir)); request_count += 2
        elif source == "neteaseDetail":
            url = NETEASE_DETAIL_URL.format(id=urllib.parse.quote(args.netease_playlist_id.strip(), safe=""))
            meta = fetch_simple(source, url, NETEASE_HEADERS, outdir)
            meta["playlist_id"] = args.netease_playlist_id.strip()
            _write_meta(outdir, source, meta)
            results.append(meta)
            request_count += 1

    summary = {
        "captured_at": iso_now(),
        "sources": sources,
        "request_count": request_count,
        "ok": all(item.get("ok") for item in results),
        "results": [{"name": item.get("name"), "ok": item.get("ok"),
                     "status": item.get("status"), "bytes": item.get("bytes"),
                     "list_id": item.get("list_id"), "period": item.get("period")}
                    for item in results],
    }
    (outdir / "snapshot-summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False))
    return 0 if summary["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
