#!/usr/bin/env python3
"""核实 kuwo.yaohu 返回的《别离开》URL 改为 https 后能否取到真 FLAC（单次顺序请求）。"""
from __future__ import annotations
import json, sys, time
import requests

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
ACCEPT = "application/json, text/javascript, */*; q=0.01"

def parse_streaminfo(head: bytes) -> dict:
    if head[:4] != b"fLaC":
        return {"error": "not fLaC", "head_hex": head[:16].hex()}
    blk = head[4]; blen = int.from_bytes(head[5:8], "big"); type_ = blk & 0x7F
    si = head[8:8 + 34]
    if type_ != 0 or len(si) < 34:
        return {"error": f"first block type {type_} len {blen}"}
    bits = int.from_bytes(si[10:18], "big")
    sr = (bits >> 44) & ((1 << 20) - 1); ch = ((bits >> 41) & 0x7) + 1
    bps = ((bits >> 36) & 0x1F) + 1; ts = bits & ((1 << 36) - 1)
    return {"sample_rate": sr, "channels": ch, "bits_per_sample": bps,
            "total_samples": ts, "duration_s": round(ts / sr, 3) if sr else None}

def main() -> int:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "verify-kuwo-yaohu-https.json"
    api_url = ("https://api.yaohud.cn/api/music/kuwo?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=" +
               requests.utils.quote("别离开 HENRY刘宪华") + "&n=1")
    t = time.time()
    r = requests.get(api_url, headers={"User-Agent": UA, "Accept": ACCEPT,
                                       "X-Client-Software": "lx"}, timeout=20)
    api_dt = time.time() - t
    j = r.json(); data = j.get("data") or {}; vip = data.get("vipmusic") or {}
    url = vip.get("url") or ""
    https_url = url.replace("http://", "https://", 1) if url.startswith("http://") else url
    out = {"checked_at": time.strftime("%Y-%m-%d %H:%M:%S %z"),
           "api_status": r.status_code, "api_elapsed_s": round(api_dt, 2),
           "api_code": j.get("code"), "vipmusic_level": vip.get("level"),
           "original_scheme": url.split(":", 1)[0] if ":" in url else "",
           "url_prefix": url[:120], "sniff": None}
    if https_url:
        h = {"User-Agent": UA, "Range": "bytes=0-16383", "Referer": "https://www.kuwo.cn/"}
        t2 = time.time()
        try:
            rr = requests.get(https_url, headers=h, timeout=25, allow_redirects=True)
            cr = rr.headers.get("Content-Range", "")
            total = None
            if "/" in cr:
                try: total = int(cr.rsplit("/", 1)[1])
                except Exception: pass
            out["sniff"] = {"used_scheme": "https", "status": rr.status_code,
                            "elapsed_s": round(time.time() - t2, 2),
                            "content_range": cr, "content_type": rr.headers.get("Content-Type"),
                            "bytes_read": len(rr.content), "final_url_prefix": rr.url[:120],
                            "streaminfo": parse_streaminfo(rr.content[:64]),
                            "total_bytes": total}
        except Exception as exc:
            out["sniff"] = {"used_scheme": "https", "error": str(exc)[:200],
                            "elapsed_s": round(time.time() - t2, 2)}
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print(json.dumps(out, ensure_ascii=False, indent=1))
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
