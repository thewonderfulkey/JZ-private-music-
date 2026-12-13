"""录制四家平台搜索接口的真实响应（每个平台 1 次，顺序、不并发、不重试）。

红线（AGENTS.md）：每个外部目标 1 次加载 + 1 次录制；遇 403/429/验证码立即停并如实报。
本脚本只做 GET，不带任何账号/cookie，只保存原始响应字节与哈希。
"""
from __future__ import annotations

import hashlib
import json
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/Search"

QUERY = "晴天"
UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
      "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
ACCEPT = "application/json, text/javascript, */*; q=0.01"

TARGETS = [
    ("qq", "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp?"
           f"p=1&n=20&w={urllib.parse.quote(QUERY)}&format=json&from=android",
     "https://y.qq.com/"),
    ("netease", "https://music.163.com/api/search/get?"
                f"s={urllib.parse.quote(QUERY)}&type=1&offset=0&limit=20",
     "https://music.163.com/"),
    ("kuwo", "https://search.kuwo.cn/r.s?"
             f"all={urllib.parse.quote(QUERY)}&ft=music&rn=20&pn=1"
             "&rformat=json&encoding=utf8&vipver=MUSIC_8.7.8.0_WX",
     "https://www.kuwo.cn/"),
    ("kugou", "https://mobiles.kugou.com/api/v3/search/song?"
              f"format=json&keyword={urllib.parse.quote(QUERY)}&page=1&pagesize=20&showtype=1",
     "https://www.kugou.com/"),
]


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    entries = []
    for platform, url, referer in TARGETS:
        request = urllib.request.Request(url, headers={
            "User-Agent": UA, "Accept": ACCEPT, "Referer": referer,
        })
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                body = response.read()
                status = response.status
                content_type = response.headers.get("Content-Type", "")
        except urllib.error.HTTPError as error:
            body = error.read()
            status = error.code
            content_type = error.headers.get("Content-Type", "") if error.headers else ""
        except Exception as error:  # noqa: BLE001
            print(f"✘ {platform}: 请求异常 {error} —— 立即停止，不重试")
            return 1

        if status in (403, 429) or status >= 500:
            print(f"✘ {platform}: HTTP {status} —— 触发红线，立即停止")
            return 2

        path = OUT / f"{platform}_search.json"
        path.write_bytes(body)
        digest = hashlib.sha256(body).hexdigest()
        entries.append({
            "platform": platform,
            "url": url,
            "referer": referer,
            "status": status,
            "content_type": content_type,
            "bytes": len(body),
            "sha256": digest,
            "file": path.name,
        })
        print(f"✔ {platform}: status={status} bytes={len(body)} sha256={digest[:12]}")
        time.sleep(2)

    manifest = {
        "query": QUERY,
        "captured_at": datetime.now(timezone.utc).isoformat(),
        "note": "每个平台 1 次 GET；原始响应字节；sha256 供测试校验夹具未被改动",
        "entries": entries,
    }
    (OUT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"wrote {OUT / 'manifest.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
