# -*- coding: utf-8 -*-
"""T80 A1：公开助眠钢琴歌单只读可达性探测（每平台 1 次、顺序、不重试、不登录/不带 Cookie）。

红线：遇 401/403/429/验证码/限流立即停止该平台并如实记录，不绕过、不重试。
用法：python evidence/v3-M8-23/t80-piano/probe_public_playlists.py
输出：raw-<platform>.json + summary.json（同目录）。
"""
import json
import os
import urllib.error
import urllib.request

OUT = os.path.dirname(os.path.abspath(__file__))
UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")

TARGETS = [
    ("netease", "12543759330",
     "https://music.163.com/api/v6/playlist/detail?id=12543759330&n=1000&s=8",
     {"User-Agent": UA, "Referer": "https://music.163.com/"}),
    ("qq", "7796524496",
     "https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg"
     "?type=1&json=1&utf8=1&onlysong=0&new_format=1&format=json&disstid=7796524496",
     {"User-Agent": UA, "Referer": "https://y.qq.com/"}),
]


def fetch_once(url, headers):
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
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
        if not tracks:
            ids = pl.get("trackIds") or []
            return {"name": pl.get("name"), "trackCount": pl.get("trackCount"),
                    "tracksInPayload": 0, "trackIds": len(ids),
                    "code": data.get("code")}
        return {
            "name": pl.get("name"), "trackCount": pl.get("trackCount"),
            "tracksInPayload": len(tracks), "code": data.get("code"),
            "sample": [{
                "name": t.get("name"),
                "artist": "/".join(a.get("name", "") for a in (t.get("ar") or [])),
                "duration_ms": t.get("dt"),
            } for t in tracks[:20]],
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
            } for s in songs[:20]],
        }
    return {}


def main():
    summary = {"requestedAt": __import__("datetime").datetime.now().isoformat(),
               "policy": "one GET per platform, sequential, no retry, no login",
               "platforms": {}}
    for platform, pid, url, headers in TARGETS:
        result = fetch_once(url, headers)
        status = result.get("status")
        entry = {"playlist_id": pid, "status": status, "bytes": result.get("bytes")}
        if result.get("body"):
            if isinstance(status, int) and 200 <= status < 300:
                with open(os.path.join(OUT, f"raw-{platform}.json"), "wb") as f:
                    f.write(result["body"])
                entry["summary"] = summarize(platform, result["body"])
            else:
                entry["head"] = result["body"][:300].decode("utf-8", "replace")
        if result.get("error"):
            entry["error"] = result["error"]
        summary["platforms"][platform] = entry
        print(platform, status, json.dumps(entry.get("summary") or entry, ensure_ascii=False)[:500])
        # 遇风控/限流立即停（后续平台也不打）
        if status in (401, 403, 429) or (isinstance(status, int) and status >= 500):
            summary["stopped_early"] = f"{platform}: HTTP {status}"
            break
    with open(os.path.join(OUT, "summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
