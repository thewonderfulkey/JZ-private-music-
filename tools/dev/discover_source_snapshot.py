#!/usr/bin/env python3
"""M6-S1 真机取证用「源接口快照」：只读 2 次（酷我热歌榜 + 酷我最新单曲歌单），顺序、不并发。

用途：把源接口原始响应与 App 缓存（`Library/Caches/Discover/section-*.json`）逐项对照，
证明 FR-HOME-006（榜单官方顺序）与 FR-HOME-008（最新单曲发行日稳定排序）。

预算：本脚本每次运行只发 2 个顺序 GET；同一会话不要重复跑；不重放、不并发、不加参数轰炸。

用法：
    py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/source
产物：
    kuwoHot-raw.json / kuwoHot-meta.json
    latest-raw.json / latest-meta.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
      "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
HEADERS = {
    "User-Agent": UA,
    "Accept": "application/json, text/javascript, */*; q=0.01",
    "Referer": "https://www.kuwo.cn/",
}
ENDPOINTS = (
    ("kuwoHot", "https://kbangserver.kuwo.cn/ksong.s?from=pc&type=bang&id=16&pn=0&rn=100"),
    ("latest", "https://wapi.kuwo.cn/api/www/playlist/playListInfo"
               "?pid=1082685104&pn=0&rn=100&httpsStatus=1"),
)


def iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def fetch(name: str, url: str, outdir: Path) -> dict:
    started = time.monotonic()
    request = urllib.request.Request(url, headers=HEADERS)
    meta = {"name": name, "url": url, "started_at": iso_now()}
    try:
        with urllib.request.urlopen(request, timeout=25) as response:
            body = response.read()
            status = response.status
            content_type = response.headers.get("Content-Type", "")
        elapsed = round(time.monotonic() - started, 2)
        (outdir / f"{name}-raw.json").write_bytes(body)
        meta.update({
            "ok": True,
            "status": status,
            "content_type": content_type,
            "bytes": len(body),
            "sha256": hashlib.sha256(body).hexdigest(),
            "elapsed_sec": elapsed,
            "finished_at": iso_now(),
        })
    except Exception as exc:  # noqa: BLE001 - 只读探针：失败写进 meta，不伪造
        meta.update({
            "ok": False,
            "error": f"{type(exc).__name__}: {exc}",
            "elapsed_sec": round(time.monotonic() - started, 2),
            "finished_at": iso_now(),
        })
    (outdir / f"{name}-meta.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(meta, ensure_ascii=False))
    return meta


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--outdir", required=True)
    args = parser.parse_args()
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    results = [fetch(name, url, outdir) for name, url in ENDPOINTS]
    return 0 if all(item["ok"] for item in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
