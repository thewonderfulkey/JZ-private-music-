#!/usr/bin/env python3
"""2026-12-29 全源连通性实测：《别离开》HENRY刘宪华 的全部音源 / 全部取流腿。

顺序单次请求（每条腿一次；成功的候选 URL 再 Range 嗅探一次），结果写 JSON。
用法：python evidence/v3-M8-21/network/connectivity_all_sources.py <out.json>
"""
from __future__ import annotations

import ast
import json
import sys
import time
import urllib.parse

import requests

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
JSON_ACCEPT = "application/json, text/javascript, */*; q=0.01"
LX_UA = "LX-Music-Mobile"
KEYWORD = "别离开 HENRY刘宪华"
TITLE = "别离开"
ARTISTS = ("HENRY", "刘宪华", "Henry")
KNOWN = {"qq": "002hwtIV2QWZNl", "netease": "1462631921",
         "kugou": "9037dd971182e6a310f410fa5387c632"}
RESULTS: list[dict] = []


def record(kind: str, leg: str, url: str, status, elapsed: float, ok: bool,
           detail: str, extra: dict | None = None) -> None:
    item = {"kind": kind, "leg": leg, "url": url, "status": status,
            "elapsed_s": round(elapsed, 2), "ok": ok, "detail": detail}
    if extra:
        item.update(extra)
    RESULTS.append(item)
    print(f"[{kind}] {leg}: status={status} {round(elapsed,2)}s ok={ok} {detail}")


def find_urls(obj, out: list[str]) -> None:
    if isinstance(obj, dict):
        for k, v in obj.items():
            if isinstance(v, str) and v.startswith("http") and any(x in k.lower() for x in ("url", "link", "src")):
                out.append(v)
            else:
                find_urls(v, out)
    elif isinstance(obj, list):
        for v in obj:
            find_urls(v, out)


def sniff(url: str, referer: str, duration: float, label: str) -> dict:
    """Range 嗅探容器头 + 体积反推码率（一次请求）。"""
    h = {"User-Agent": UA, "Range": "bytes=0-2047"}
    if referer:
        h["Referer"] = referer
    try:
        t = time.time()
        r = requests.get(url, headers=h, timeout=20, allow_redirects=True)
        dt = time.time() - t
        head = r.content[:16]
        total = None
        cr = r.headers.get("Content-Range", "")
        if "/" in cr:
            try:
                total = int(cr.rsplit("/", 1)[1])
            except Exception:
                pass
        if total is None:
            cl = r.headers.get("Content-Length")
            if cl and cl.isdigit():
                total = int(cl)
        magic = head[:4]
        kind = ("fLaC" if magic == b"fLaC" else
                "MP3(ID3)" if head[:3] == b"ID3" else
                "MP3" if head[:2] in (b"\xff\xfb", b"\xff\xfa", b"\xff\xf3", b"\xff\xf2") else
                "MP4/M4A" if b"ftyp" in head[:12] else "unknown")
        kbps = round(total * 8 / duration / 1000) if (total and duration) else None
        return {"status": r.status_code, "elapsed_s": round(dt, 2), "head_hex": head.hex(),
                "container": kind, "content_range": cr, "total_bytes": total,
                "kbps_calc": kbps, "url_final": r.url[:160]}
    except Exception as exc:  # noqa: BLE001
        return {"error": f"{type(exc).__name__}: {exc}"}


def sleep():
    time.sleep(1.0)


def get_json(leg: str, kind: str, url: str, headers: dict, timeout: int = 20):
    t = time.time()
    try:
        r = requests.get(url, headers=headers, timeout=timeout)
        dt = time.time() - t
        body = r.text
        try:
            j = r.json()
        except Exception:
            j = None
        return r.status_code, dt, body, j
    except Exception as exc:  # noqa: BLE001
        return None, time.time() - t, f"ERR {type(exc).__name__}: {exc}", None


def parse_kuwo(text: str):
    try:
        return json.loads(text)
    except Exception:
        pass
    try:
        return ast.literal_eval(text)
    except Exception:
        return None


def main() -> int:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "connectivity.json"
    ids = dict(KNOWN)

    # ---------- A. 四平台搜索（各 1 次） ----------
    kw = urllib.parse.quote(KEYWORD)
    searches = [
        ("qq", "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp?format=json&from=android&n=10&p=1&w=" + kw,
         {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://y.qq.com/"}),
        ("netease", "https://music.163.com/api/search/get?limit=10&offset=0&s=" + kw + "&type=1",
         {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://music.163.com/"}),
        ("kuwo", "https://search.kuwo.cn/r.s?all=" + kw + "&encoding=utf8&ft=music&pn=1&rformat=json&rn=10&vipver=MUSIC_8.7.8.0_WX",
         {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://www.kuwo.cn/"}),
        ("kugou", "https://mobiles.kugou.com/api/v3/search/song?format=json&keyword=" + kw + "&page=1&pagesize=10&showtype=1",
         {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://www.kugou.com/"}),
    ]
    for platform, url, headers in searches:
        status, dt, body, j = get_json(platform, "search", url, headers)
        found = []
        if platform == "qq" and j:
            lst = ((j.get("data") or {}).get("song") or {}).get("list") or []
            for it in lst[:10]:
                name = it.get("songname") or ""
                singers = "/".join(s.get("name", "") for s in (it.get("singer") or []))
                if TITLE in name and any(a.lower() in singers.lower() for a in ARTISTS):
                    found.append({"mid": it.get("songmid"), "name": name, "singers": singers,
                                  "interval": it.get("interval")})
                    ids.setdefault("qq_hit", it.get("songmid"))
        elif platform == "netease" and j:
            lst = ((j.get("result") or {}).get("songs") or [])
            for it in lst[:10]:
                name = it.get("name") or ""
                singers = "/".join(a.get("name", "") for a in (it.get("artists") or []))
                if TITLE in name and any(a.lower() in singers.lower() for a in ARTISTS):
                    found.append({"id": it.get("id"), "name": name, "singers": singers,
                                  "duration": it.get("duration")})
                    ids.setdefault("netease_hit", str(it.get("id")))
        elif platform == "kuwo" and j:
            lst = j.get("abslist") or []
            for it in lst[:10]:
                name = it.get("SONGNAME") or ""
                singers = it.get("ARTIST") or ""
                if TITLE in name and any(a.lower() in singers.lower() for a in ARTISTS):
                    found.append({"rid": it.get("MUSICRID"), "name": name, "artists": singers,
                                  "formats": it.get("formats")})
                    ids.setdefault("kuwo_hit", str(it.get("MUSICRID", "")).replace("MUSIC_", ""))
        elif platform == "kugou" and j:
            lst = ((j.get("data") or {}).get("info") or [])
            for it in lst[:10]:
                fname = it.get("filename") or ""
                singer = it.get("singername") or ""
                if TITLE in fname and any(a.lower() in (singer + fname).lower() for a in ARTISTS):
                    found.append({"hash": it.get("hash"), "filename": fname,
                                  "singers": singer, "duration": it.get("duration")})
                    ids.setdefault("kugou_hit", it.get("hash"))
        summary = f"hits={len(found)}" + (" first=" + json.dumps(found[0], ensure_ascii=False) if found else "")
        extra = {"hits": found[:3], "body_prefix": body[:200] if status and status >= 400 else None}
        record("search", platform, url, status, dt, status == 200, summary, extra)
        sleep()

    qq_mid = ids.get("qq_hit") or ids["qq"]
    ne_id = ids.get("netease_hit") or ids["netease"]
    kg_hash = ids.get("kugou_hit") or ids["kugou"]
    kw_rid = ids.get("kuwo_hit")
    duration = 248.0

    def leg(name: str, url: str, headers: dict, referer: str, lossless: bool,
            method: str = "GET", data: str | None = None, timeout: int = 20, parse: str = "json"):
        nonlocal_status = None
        t = time.time()
        try:
            if method == "POST":
                r = requests.post(url, headers=headers, data=data, timeout=timeout)
            else:
                r = requests.get(url, headers=headers, timeout=timeout)
            dt = time.time() - t
            status = r.status_code
            nonlocal_status = status
            if parse == "text":
                urls = [r.text.strip()] if r.text.strip().startswith("http") else []
                j = None
            else:
                try:
                    j = r.json()
                except Exception:
                    j = None
                urls = []
                if j is not None:
                    find_urls(j, urls)
            urls = [u for u in urls if u.startswith("https://") or u.startswith("http://")]
            detail = ""
            extra = {}
            if status != 200:
                detail = f"HTTP {status}: " + r.text[:160].replace("\n", " ")
            elif not urls:
                detail = "no-url " + (json.dumps(j, ensure_ascii=False)[:220] if j is not None else r.text[:220])
            else:
                detail = "candidate=" + urls[0][:140]
                info = sniff(urls[0], referer, duration, name)
                extra["candidate_sniff"] = info
                detail += f" | sniff={info.get('container')} kbps={info.get('kbps_calc')} bytes={info.get('total_bytes')} status={info.get('status')}"
            record("stream", name, url, status, dt, status == 200 and bool(urls),
                   detail, {"lossless_request": lossless, **extra})
        except Exception as exc:  # noqa: BLE001
            record("stream", name, url, nonlocal_status, time.time() - t, False,
                   f"ERR {type(exc).__name__}: {exc}", {"lossless_request": lossless})
        sleep()

    # ---------- B. QQ（2 条腿，lossless 档） ----------
    leg("qq.cyapi", "https://cyapi.top/API/qq_music.php?apikey=1ffdf5733f5d538760e63d7e46ba17438d9f7b9dfc18c51be1109386fd74c3a1&type=json&mid=" + qq_mid,
        {"User-Agent": UA, "Accept": JSON_ACCEPT}, "https://y.qq.com/", False)
    leg("qq.luoyue", "https://api.vkeys.cn/music/tencent/song/link?mid=" + qq_mid + "&quality=10",
        {"User-Agent": UA, "Accept": JSON_ACCEPT}, "https://y.qq.com/", True)

    # ---------- C. Netease（4 条腿，lossless 档） ----------
    gd = ("https://music-api.gdstudio.xyz/api.php?br=740&id=" + ne_id +
          "&loader_name=forest&need_sec_link=1&sec_link_scene=im&source=netease&theme=light"
          "&types=url&use_xbridge3=true")
    leg("netease.gdstudio", gd, {"User-Agent": LX_UA, "Accept": JSON_ACCEPT},
        "https://music.163.com/", True)
    leg("netease.player", "https://music.163.com/api/song/enhance/player/url?br=999000&ids=%5B" + ne_id + "%5D",
        {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://music.163.com/"},
        "https://music.163.com/", True)
    leg("netease.oiapi", "https://oiapi.net/api/Music_163?key=oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575&level=lossless&n=1&id=" + ne_id + "&type=json",
        {"User-Agent": UA, "Accept": JSON_ACCEPT}, "https://music.163.com/", True)
    leg("netease.meting", "https://api.qijieya.cn/meting/?server=netease&type=url&id=" + ne_id,
        {"User-Agent": UA, "Accept": JSON_ACCEPT}, "https://music.163.com/", False, parse="text")

    # ---------- D. Kugou（2 条腿，lossless 档） ----------
    leg("kugou.playInfo", "https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=" + kg_hash,
        {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://m.kugou.com/"},
        "https://m.kugou.com/", False)
    leg("kugou.xinghai", "https://yy.zddyr.top/lx/api/?source=kg&quality=flac&mainHash=" + kg_hash,
        {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://www.kugou.com/"},
        "https://m.kugou.com/", True)

    # ---------- E. Kuwo（4 条腿；先看搜索是否有原唱 rid） ----------
    if kw_rid:
        leg("kuwo.yaohu", "https://api.yaohud.cn/api/music/kuwo?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=" + urllib.parse.quote(KEYWORD) + "&n=1",
            {"User-Agent": UA, "Accept": JSON_ACCEPT, "X-Client-Software": "lx"},
            "https://www.kuwo.cn/", False)
        leg("kuwo.official", "https://antiserver.kuwo.cn/anti.s?type=convert_url&format=mp3&response=url&rid=MUSIC_" + kw_rid,
            {"User-Agent": UA, "Accept": JSON_ACCEPT}, "https://www.kuwo.cn/", False, parse="text")
        leg("kuwo.ikun", "https://c.wwwweb.top/music/url",
            {"User-Agent": UA, "Content-Type": "application/json", "Accept": JSON_ACCEPT},
            "https://www.kuwo.cn/", True, method="POST",
            data=json.dumps({"source": "kw", "musicId": kw_rid, "quality": "flac"}))
        leg("kuwo.xinghai", "https://yy.zddyr.top/lx/api/?source=kw&name=" + urllib.parse.quote(TITLE + " " + "HENRY刘宪华") + "&id=" + kw_rid + "&quality=flac",
            {"User-Agent": UA, "Accept": JSON_ACCEPT, "Referer": "https://www.kuwo.cn/"},
            "https://www.kuwo.cn/", True)
    else:
        for name in ("kuwo.yaohu", "kuwo.official", "kuwo.ikun", "kuwo.xinghai"):
            record("stream", name, "-", None, 0.0, False,
                   "酷我搜索无 HENRY刘宪华 原唱条目（无原唱 rid；搜索只返回 cover/同名不同歌）→ 该平台无该录音可查",
                   {"lossless_request": name in ("kuwo.ikun", "kuwo.xinghai")})
        # 仍测一下妖狐搜索连通性（1 次）
        leg("kuwo.yaohu_search", "https://api.yaohud.cn/api/music/kuwo?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=" + urllib.parse.quote(KEYWORD) + "&n=1",
            {"User-Agent": UA, "Accept": JSON_ACCEPT, "X-Client-Software": "lx"},
            "https://www.kuwo.cn/", False)

    result = {
        "checked_at": time.strftime("%Y-%m-%d %H:%M:%S %z"),
        "song": {"title": TITLE, "artists": list(ARTISTS[:2]), "keyword": KEYWORD, "duration_s": duration},
        "ids": {k: v for k, v in ids.items()},
        "results": RESULTS,
        "summary": {
            "search_ok": [r["leg"] for r in RESULTS if r["kind"] == "search" and r["ok"]],
            "search_fail": [r["leg"] for r in RESULTS if r["kind"] == "search" and not r["ok"]],
            "stream_ok": [r["leg"] for r in RESULTS if r["kind"] == "stream" and r["ok"]],
            "stream_fail": [r["leg"] for r in RESULTS if r["kind"] == "stream" and not r["ok"]],
            "lossless_found": [r["leg"] for r in RESULTS
                               if r["kind"] == "stream" and r.get("lossless_request")
                               and r.get("candidate_sniff", {}).get("container") == "fLaC"],
        },
    }
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, indent=1)
    print("SUMMARY", json.dumps(result["summary"], ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
