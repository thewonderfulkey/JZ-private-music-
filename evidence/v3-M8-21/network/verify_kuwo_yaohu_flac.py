#!/usr/bin/env python3
"""核实 kuwo.yaohu 返回的《别离开》HENRY刘宪华 是否真 FLAC 无损（STREAMINFO 解析 + 身份元数据）。"""
from __future__ import annotations

import json
import sys
import time

import requests

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
ACCEPT = "application/json, text/javascript, */*; q=0.01"


def parse_streaminfo(head: bytes) -> dict:
    if head[:4] != b"fLaC":
        return {"error": "not fLaC", "head_hex": head[:16].hex()}
    # metadata block 0 头 4 字节：last/type + 24-bit length
    blk = head[4]
    blen = int.from_bytes(head[5:8], "big")
    type_ = blk & 0x7F
    si = head[8:8 + 34]
    if type_ != 0 or len(si) < 34:
        return {"error": f"first block type {type_} len {blen}"}
    min_blk = int.from_bytes(si[0:2], "big")
    max_blk = int.from_bytes(si[2:4], "big")
    min_frame = int.from_bytes(si[4:7], "big")
    max_frame = int.from_bytes(si[7:10], "big")
    bits = int.from_bytes(si[10:18], "big")  # 64 bits
    # 20 sample rate | 3 channels-1 | 5 bps-1 | 36 total samples
    sample_rate = (bits >> 44) & ((1 << 20) - 1)
    channels = ((bits >> 41) & 0x7) + 1
    bps = ((bits >> 36) & 0x1F) + 1
    total_samples = bits & ((1 << 36) - 1)
    md5 = si[18:34].hex()
    duration = round(total_samples / sample_rate, 3) if sample_rate else None
    return {"block_type": type_, "block_len": blen, "min_block": min_blk, "max_block": max_blk,
            "min_frame": min_frame, "max_frame": max_frame, "sample_rate": sample_rate,
            "channels": channels, "bits_per_sample": bps,
            "total_samples": total_samples, "duration_s": duration, "md5": md5}


def main() -> int:
    out_path = sys.argv[1] if len(sys.argv) > 1 else "kuwo-yaohu-flac.json"
    kw = "别离开 HENRY刘宪华"
    api_url = ("https://api.yaohud.cn/api/music/kuwo?key=nvgKtvzw7CFSNFrDhA6&action=search&msg=" +
               requests.utils.quote(kw) + "&n=1")
    t = time.time()
    r = requests.get(api_url, headers={"User-Agent": UA, "Accept": ACCEPT,
                                       "X-Client-Software": "lx"}, timeout=20)
    api_dt = time.time() - t
    j = r.json()
    data = j.get("data") or {}
    vip = data.get("vipmusic") or {}
    url = vip.get("url") or ""
    result = {
        "checked_at": time.strftime("%Y-%m-%d %H:%M:%S %z"),
        "api_status": r.status_code, "api_elapsed_s": round(api_dt, 2),
        "api_code": j.get("code"),
        "data_keys": list(data.keys()),
        "meta": {k: v for k, v in data.items() if k != "vipmusic"},
        "vipmusic_meta": {k: v for k, v in vip.items() if k != "url"},
        "url_prefix": url[:120],
    }
    if url:
        h = {"User-Agent": UA, "Range": "bytes=0-16383", "Referer": "https://www.kuwo.cn/"}
        t2 = time.time()
        rr = requests.get(url, headers=h, timeout=25, allow_redirects=True)
        result["sniff"] = {
            "status": rr.status_code, "elapsed_s": round(time.time() - t2, 2),
            "content_range": rr.headers.get("Content-Range"),
            "content_type": rr.headers.get("Content-Type"),
            "bytes_read": len(rr.content),
            "final_url_prefix": rr.url[:120],
            "streaminfo": parse_streaminfo(rr.content[:64]),
        }
        total = None
        cr = rr.headers.get("Content-Range", "")
        if "/" in cr:
            try:
                total = int(cr.rsplit("/", 1)[1])
            except Exception:
                pass
        result["sniff"]["total_bytes"] = total
        if total:
            result["sniff"]["kbps_calc"] = round(total * 8 / 248.0 / 1000)
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, indent=1)
    print(json.dumps(result, ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
