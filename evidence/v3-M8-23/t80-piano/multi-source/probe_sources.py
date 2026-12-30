# -*- coding: utf-8 -*-
"""T80 多源候选 A1：3 个新公开钢琴歌单只读探测（每个目标 1 次匿名 GET，顺序、不重试、不登录）。

红线：遇 401/403/429/验证码/5xx 立即停止后续目标并如实记录，不绕过、不重试。
用法：python evidence/v3-M8-23/t80-piano/multi-source/probe_sources.py
输出：raw-<platform>-<id>.json + summary.json（同目录）。
"""
import datetime
import json
import os
import time
import urllib.error
import urllib.request

OUT = os.path.dirname(os.path.abspath(__file__))
UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")

TARGETS = [
    ("netease", "9390820200",
     "https://music.163.com/api/v6/playlist/detail?id=9390820200&n=1000&s=8",
     {"User-Agent": UA, "Referer": "https://music.163.com/"}),
    ("qq", "6995718306",
     "https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg"
     "?type=1&json=1&utf8=1&onlysong=0&new_format=1&format=json&disstid=6995718306",
     {"User-Agent": UA, "Referer": "https://y.qq.com/"}),
    ("kugou", "8873779",
     "https://mobiles.kugou.com/api/v3/special/song?specialid=8873779&page=1&pagesize=100"
     "&version=8000&plat=0",
     {"User-Agent": UA, "Referer": "https://m.kugou.com/"}),
]


def fetch_once(url, headers):
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            body = resp.read()
            return {"status": resp.status, "bytes": len(body), "body": body}
    except urllib.error.HTTPError as err:
        return {"status": err.code, "bytes": 0, "body": err.read() or b""}
    except Exception as err:  # noqa: BLE001
        return {"status": "error", "error": repr(err), "bytes": 0, "body": b""}


def summarize(platform, body):
    try:
        data = json.loads(body.decode("utf-8", "replace"))
    except Exception:
        return {"parse": "failed", "head": body[:200].decode("utf-8", "replace")}
    if platform == "netease":
        pl = data.get("playlist") or {}
        tracks = pl.get("tracks") or []
        return {
            "name": pl.get("name"), "trackCount": pl.get("trackCount"),
            "tracksInPayload": len(tracks), "code": data.get("code"),
            "sample": [{
                "name": t.get("name"),
                "artist": "/".join(a.get("name", "") for a in (t.get("ar") or [])),
                "duration_ms": t.get("dt"),
            } for t in tracks[:12]],
        }
    if platform == "qq":
        cd = data.get("cdlist") or []
        pl = cd[0] if cd else {}
        songs = pl.get("songlist") or []
        return {
            "name": pl.get("dissname"), "songCount": pl.get("songcount"),
            "songsInPayload": len(songs), "code": data.get("code"),
            "sample": [{
                "name": s.get("songname"),
                "artist": "/".join(x.get("name", "") for x in (s.get("singer") or [])),
                "duration_s": s.get("interval"),
            } for s in songs[:12]],
        }
    if platform == "kugou":
        data_info = data.get("data") or {}
        songs = data_info.get("info") or []
        return {
            "songCount": data_info.get("total"),
            "songsInPayload": len(songs), "code": data.get("status"),
            "err": data.get("error"),
            "sample": [{
                "name": s.get("filename") or s.get("songname"),
                "artist": s.get("singername"),
                "duration_s": s.get("duration"),
            } for s in songs[:12]],
        }
    return {}


def main():
    summary = {"requestedAt": datetime.datetime.now().isoformat(),
               "policy": "one GET per target, sequential, no retry, no login",
               "targets": {}}
    for index, (platform, pid, url, headers) in enumerate(TARGETS):
        if index:
            time.sleep(1.5)  # 顺序 + 间隔，绝不并发
        result = fetch_once(url, headers)
        status = result.get("status")
        entry = {"platform": platform, "playlist_id": pid, "url": url,
                 "status": status, "bytes": result.get("bytes")}
        body = result.get("body") or b""
        if body:
            if isinstance(status, int) and 200 <= status < 300:
                with open(os.path.join(OUT, f"raw-{platform}-{pid}.json"), "wb") as f:
                    f.write(body)
                entry["summary"] = summarize(platform, body)
            else:
                entry["head"] = body[:300].decode("utf-8", "replace")
        if result.get("error"):
            entry["error"] = result["error"]
        summary["targets"][f"{platform}-{pid}"] = entry
        print(platform, pid, status, json.dumps(entry.get("summary") or entry, ensure_ascii=False)[:500])
        # 遇风控/限流/服务端错误立即停（后续目标也不打）
        if status in (401, 403, 429) or (isinstance(status, int) and status >= 500):
            summary["stopped_early"] = f"{platform}-{pid}: HTTP {status}"
            break
    with open(os.path.join(OUT, "summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
