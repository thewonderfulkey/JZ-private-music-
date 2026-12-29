#!/usr/bin/env python3
"""补测：《别离开》HENRY刘宪华 —— 按各适配器真实取值字段核对 oiapi / kugou.playInfo / kuwo.yaohu 与 QQ 两条腿。"""
from __future__ import annotations

import json
import sys
import time

import requests

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
ACCEPT = "application/json, text/javascript, */*; q=0.01"
OUT: list[dict] = []


def sniff(url: str, referer: str, duration: float = 248.0) -> dict:
    h = {"User-Agent": UA, "Range": "bytes=0-2047"}
    if referer:
        h["Referer"] = referer
    try:
        t = time.time()
        r = requests.get(url, headers=h, timeout=20, allow_redirects=True)
        head = r.content[:16]
        cr = r.headers.get("Content-Range", "")
        total = None
        if "/" in cr:
            try:
                total = int(cr.rsplit("/", 1)[1])
            except Exception:
                pass
        if total is None and r.headers.get("Content-Length", "").isdigit():
            total = int(r.headers["Content-Length"])
        kind = ("fLaC" if head[:4] == b"fLaC" else
                "MP3(ID3)" if head[:3] == b"ID3" else
                "MP3" if head[:2] in (b"\xff\xfb", b"\xff\xfa", b"\xff\xf3", b"\xff\xf2") else
                "MP4/M4A" if b"ftyp" in head[:12] else "unknown")
        return {"status": r.status_code, "elapsed_s": round(time.time() - t, 2), "head_hex": head.hex(),
                "container": kind, "total_bytes": total,
                "kbps_calc": round(total * 8 / duration / 1000) if total else None,
                "url_final": r.url[:160]}
    except Exception as exc:  # noqa: BLE001
        return {"error": f"{type(exc).__name__}: {exc}"}


def add(leg: str, url: str, status, dt: float, ok: bool, detail: str, extra=None):
    item = {"leg": leg, "url": url, "status": status, "elapsed_s": round(dt, 2),
            "ok": ok, "detail": detail}
    if extra:
        item.update(extra)
    OUT.append(item)
    print(f"{leg}: status={status} {round(dt,2)}s ok={ok} {detail}")


def main() -> int:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "connectivity-detail.json"

    # 1) oiapi（适配器取 data.items[].url / data.url / data[].url / 顶层 url）
    url = ("https://oiapi.net/api/Music_163?key=oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575"
           "&level=lossless&n=1&id=1462631921&type=json")
    t = time.time()
    try:
        r = requests.get(url, headers={"User-Agent": UA, "Accept": ACCEPT}, timeout=20)
        dt = time.time() - t
        j = r.json()
        urls = []
        data = j.get("data")
        if isinstance(data, dict):
            for it in data.get("items") or []:
                if isinstance(it, dict) and it.get("url"):
                    urls.append(it["url"])
            if data.get("url"):
                urls.append(data["url"])
        if isinstance(data, list):
            urls += [x.get("url") for x in data if isinstance(x, dict) and x.get("url")]
        if j.get("url"):
            urls.append(j["url"])
        info = sniff(urls[0], "https://music.163.com/") if urls else None
        add("netease.oiapi", url, r.status_code, dt, r.status_code == 200 and bool(urls),
            f"data_keys={list(data.keys()) if isinstance(data, dict) else type(data).__name__} urls={len(urls)} "
            f"first={urls[0][:120] if urls else None} sniff={json.dumps(info, ensure_ascii=False)}",
            {"candidate_sniff": info, "json_keys": list(j.keys())})
    except Exception as exc:  # noqa: BLE001
        add("netease.oiapi", url, None, time.time() - t, False, f"ERR {type(exc).__name__}: {exc}")
    time.sleep(1)

    # 2) kugou playInfo（适配器取顶层 json["url"]）
    url = "https://m.kugou.com/app/i/getSongInfo.php?cmd=playInfo&hash=9037dd971182e6a310f410fa5387c632"
    t = time.time()
    try:
        r = requests.get(url, headers={"User-Agent": UA, "Accept": ACCEPT,
                                       "Referer": "https://m.kugou.com/"}, timeout=20)
        dt = time.time() - t
        j = r.json()
        u = j.get("url")
        info = sniff(u, "https://m.kugou.com/") if u else None
        add("kugou.playinfo", url, r.status_code, dt, r.status_code == 200 and bool(u),
            f"keys={list(j.keys())[:12]} url={str(u)[:120]} fileName={j.get('fileName')} "
            f"fileSize={j.get('fileSize')} bitRate={j.get('bitRate')} extName={j.get('extName')} "
            f"sniff={json.dumps(info, ensure_ascii=False)}", {"candidate_sniff": info})
    except Exception as exc:  # noqa: BLE001
        add("kugou.playinfo", url, None, time.time() - t, False, f"ERR {type(exc).__name__}: {exc}")
    time.sleep(1)

    # 3) kuwo.yaohu 搜索：看返回的歌曲身份（适配器要求 IdentityEngine 同曲才用 vipmusic.url）
    kw = "别离开 HENRY刘宪华"
    url = ("https://api.yaohud.cn/api/music/kuwo?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=" +
           requests.utils.quote(kw) + "&n=1")
    t = time.time()
    try:
        r = requests.get(url, headers={"User-Agent": UA, "Accept": ACCEPT,
                                       "X-Client-Software": "lx"}, timeout=20)
        dt = time.time() - t
        j = r.json()
        data = j.get("data") or {}
        vip = data.get("vipmusic") if isinstance(data, dict) else None
        u = (vip or {}).get("url") if isinstance(vip, dict) else None
        meta = {k: data.get(k) for k in ("songtitle", "songname", "name", "singer", "album", "songid")} if isinstance(data, dict) else {}
        add("kuwo.yaohu", url, r.status_code, dt, r.status_code == 200 and bool(u),
            f"code={j.get('code')} meta={json.dumps(meta, ensure_ascii=False)} "
            f"vipkeys={list(vip.keys()) if isinstance(vip, dict) else None} url={(u or '')[:100]}",
            {"returned_meta": meta})
    except Exception as exc:  # noqa: BLE001
        add("kuwo.yaohu", url, None, time.time() - t, False, f"ERR {type(exc).__name__}: {exc}")
    time.sleep(1)

    # 4) QQ 两条腿复测（第一次连接被重置/超时；再各试一次）
    url = ("https://cyapi.top/API/qq_music.php?apikey=1ffdf5733f5d538760e63d7e46ba17438d9f7b9dfc18c51be1109386fd74c3a1"
           "&type=json&mid=002hwtIV2QWZNl")
    t = time.time()
    try:
        r = requests.get(url, headers={"User-Agent": UA, "Accept": ACCEPT}, timeout=20)
        dt = time.time() - t
        try:
            j = r.json()
        except Exception:
            j = None
        u = None
        if isinstance(j, dict):
            for k in ("url", "data"):
                v = j.get(k)
                if isinstance(v, str) and v.startswith("http"):
                    u = v
                elif isinstance(v, dict) and isinstance(v.get("url"), str):
                    u = v["url"]
        info = sniff(u, "https://y.qq.com/") if u else None
        add("qq.cyapi", url, r.status_code, dt, r.status_code == 200 and bool(u),
            f"body={r.text[:200]} url={(u or '')[:120]} sniff={json.dumps(info, ensure_ascii=False)}",
            {"candidate_sniff": info})
    except Exception as exc:  # noqa: BLE001
        add("qq.cyapi", url, None, time.time() - t, False, f"ERR {type(exc).__name__}: {exc}")
    time.sleep(1)

    url = "https://api.vkeys.cn/music/tencent/song/link?mid=002hwtIV2QWZNl&quality=10"
    t = time.time()
    try:
        r = requests.get(url, headers={"User-Agent": UA, "Accept": ACCEPT}, timeout=25)
        dt = time.time() - t
        try:
            j = r.json()
        except Exception:
            j = None
        u = None
        if isinstance(j, dict):
            for k in ("url", "data"):
                v = j.get(k)
                if isinstance(v, str) and v.startswith("http"):
                    u = v
                elif isinstance(v, dict) and isinstance(v.get("url"), str):
                    u = v["url"]
        info = sniff(u, "https://y.qq.com/") if u else None
        add("qq.luoyue", url, r.status_code, dt, r.status_code == 200 and bool(u),
            f"body={r.text[:200]} url={(u or '')[:120]} sniff={json.dumps(info, ensure_ascii=False)}",
            {"candidate_sniff": info})
    except Exception as exc:  # noqa: BLE001
        add("qq.luoyue", url, None, time.time() - t, False, f"ERR {type(exc).__name__}: {exc}")
    time.sleep(1)

    result = {"checked_at": time.strftime("%Y-%m-%d %H:%M:%S %z"), "results": OUT}
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, indent=1)
    print("wrote", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
