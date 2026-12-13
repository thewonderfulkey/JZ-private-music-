#!/usr/bin/env python3
"""抓歌词六源的真实响应，作为解析测试夹具（每个源 1 次，酷狗 2 步：搜候选 + 下 KRC）。

红线（老板 2026-12-13 授权的口径）：
- 顺序发、不并发、不重试；每个源最多 1 次（酷狗链 = 1 次搜索 + 1 次下载）。
- 遇到 429 / 403 / 验证码 / 限流 → 立刻停并把已抓到的写盘，不换方法再试。
- 只读，不写对方系统，不带账号 cookie。

用法：python tools/dev/capture_lyrics_fixtures.py [--dry-run]
输出：ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Lyrics/<source>.json
      + manifest.json（url / status / bytes / sha256 / captured_at）
"""
from __future__ import annotations

import hashlib
import json
import sys
import time
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Lyrics"
KG_SALT = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"
UA_IPHONE = (
    "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
    "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
)
GAP_SECONDS = 2.0
TIMEOUT_SECONDS = 20

STOP_STATUS = {403, 429}


def kg_query(params: list[tuple[str, str]], mid: str) -> str:
    all_params = list(params) + [("appid", "3116"), ("clientver", "11070")]
    ordered = sorted(all_params, key=lambda item: item[0])
    plain = "".join(f"{key}={value}" for key, value in ordered)
    signature = hashlib.md5((KG_SALT + plain + KG_SALT).encode("utf-8")).hexdigest()
    query = "&".join(
        f"{key}={urllib.parse.quote(value, safe='')}" for key, value in ordered
    )
    return f"{query}&signature={signature}", mid


def fetch(url: str, headers: dict[str, str]) -> tuple[int, bytes, str]:
    request = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
        return response.status, response.read(), response.headers.get("Content-Type", "")


def main() -> int:
    dry = "--dry-run" in sys.argv
    OUT.mkdir(parents=True, exist_ok=True)
    captured = []
    failures = []

    kugou_mid = hashlib.md5(str(int(time.time() * 1000)).encode()).hexdigest()

    jobs = [
        {
            "source": "kuwo",
            "url": "https://www.kuwo.cn/openapi/v1/www/lyric/getlyric"
                   "?musicId=201506960&httpsStatus=1",
            "headers": {"Referer": "https://www.kuwo.cn/", "User-Agent": UA_IPHONE},
        },
        {
            "source": "netease",
            "url": "https://music.163.com/api/song/lyric?id=386538&lv=-1&kv=-1&tv=-1&yv=-1",
            "headers": {"Referer": "https://music.163.com/", "User-Agent": UA_IPHONE},
        },
        {
            "source": "qq",
            "url": "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg"
                   "?songmid=0039MnYb0qxYhV&format=json&nobase64=1",
            "headers": {"Referer": "https://y.qq.com/", "User-Agent": UA_IPHONE},
        },
        {
            "source": "kugou-search",
            "url": None,
            "headers": {
                "User-Agent": "Android14-1070-11070-201-0-Lyric-wifi",
                "mid": kugou_mid,
            },
        },
        {
            "source": "lrclib",
            "url": "https://lrclib.net/api/get?"
                   + urllib.parse.urlencode({
                       "artist_name": "周杰伦",
                       "track_name": "晴天",
                       "album_name": "叶惠美",
                       "duration": 269,
                   }),
            "headers": {"User-Agent": "JZMusicHelper/0.1 (fixture capture)"},
        },
    ]

    for index, job in enumerate(jobs):
        source = job["source"]
        url = job["url"]
        if url is None:
            query, _ = kg_query([
                ("album_audio_id", "32100650"),
                ("duration", "269000"),
                ("hash", "b3a52a7a958bf0aed0ebfba2e9a818b7"),
                ("keyword", "周杰伦 - 晴天"),
                ("lrctxt", "1"),
                ("man", "no"),
            ], kugou_mid)
            url = "https://lyrics.kugou.com/v1/search?" + query
        if dry:
            print(f"[dry] {source}: {url}")
            continue
        if index:
            time.sleep(GAP_SECONDS)
        try:
            status, body, content_type = fetch(url, job["headers"])
        except Exception as exc:  # noqa: BLE001
            print(f"✘ {source} 请求失败：{exc}")
            failures.append(source)
            break
        print(f"· {source}: HTTP {status} {len(body)}B {content_type}")
        entry = {
            "source": source,
            "url": url,
            "status": status,
            "content_type": content_type,
            "bytes": len(body),
            "sha256": hashlib.sha256(body).hexdigest(),
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "file": f"{source}.json",
        }
        (OUT / entry["file"]).write_bytes(body)
        captured.append(entry)
        if status in STOP_STATUS:
            print(f"✘ {source} 返回 {status}（限流/拒绝）→ 立刻停，不再发下一个源")
            failures.append(source)
            break
        if source == "kugou-search":
            try:
                payload = json.loads(body)
                first = (payload.get("candidates") or [])[0]
            except Exception as exc:  # noqa: BLE001
                print(f"✘ 酷狗候选解析失败：{exc}")
                failures.append(source)
                break
            download_query, _ = kg_query([
                ("accesskey", first["accesskey"]),
                ("charset", "utf8"),
                ("client", "mobi"),
                ("fmt", "krc"),
                ("id", str(first["id"])),
                ("ver", "1"),
            ], kugou_mid)
            time.sleep(GAP_SECONDS)
            dl_url = "https://lyrics.kugou.com/download?" + download_query
            try:
                status, body, content_type = fetch(dl_url, job["headers"])
            except Exception as exc:  # noqa: BLE001
                print(f"✘ kugou-download 请求失败：{exc}")
                failures.append("kugou-download")
                break
            print(f"· kugou-download: HTTP {status} {len(body)}B {content_type}")
            entry = {
                "source": "kugou-download",
                "url": dl_url,
                "status": status,
                "content_type": content_type,
                "bytes": len(body),
                "sha256": hashlib.sha256(body).hexdigest(),
                "captured_at": datetime.now(timezone.utc).isoformat(),
                "file": "kugou-download.json",
            }
            (OUT / entry["file"]).write_bytes(body)
            captured.append(entry)
            if status in STOP_STATUS:
                failures.append("kugou-download")
                break

    if not dry:
        manifest = {
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "note": "每个源 1 次顺序请求（酷狗链 2 步）；原始字节；sha256 供测试校验夹具未被改动",
            "entries": captured,
            "failures": failures,
        }
        (OUT / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(f"\n共 {len(captured)} 个响应写入 {OUT}")
        if failures:
            print(f"失败：{failures}")
            return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
