# -*- coding: utf-8 -*-
"""T80 多源：酷狗 8873779 的 special/info 只读探测（同一目标第 2 次也是最后一次 GET）。

适配器会先取 info（失败可忽略，但 403/429 会中止）；这里确认同一歌单匿名可读。
不重试、不登录、不带 Cookie；状态与摘要追加到 info-summary.json。
"""
import datetime
import json
import os
import urllib.error
import urllib.request

OUT = os.path.dirname(os.path.abspath(__file__))
UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1")
URL = ("https://mobiles.kugou.com/api/v3/special/info?specialid=8873779"
       "&version=8000&plat=0")


def main():
    req = urllib.request.Request(URL, headers={"User-Agent": UA,
                                              "Referer": "https://m.kugou.com/"})
    status = None
    body = b""
    error = None
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            status = resp.status
            body = resp.read()
    except urllib.error.HTTPError as err:
        status = err.code
        body = err.read() or b""
    except Exception as err:  # noqa: BLE001
        error = repr(err)
    entry = {"platform": "kugou", "playlist_id": "8873779", "url": URL,
             "requestedAt": datetime.datetime.now().isoformat(),
             "status": status, "bytes": len(body), "error": error}
    if status == 200:
        with open(os.path.join(OUT, "raw-kugou-8873779-info.json"), "wb") as f:
            f.write(body)
        try:
            data = json.loads(body.decode("utf-8", "replace"))
            info = (data.get("data") or {})
            entry["summary"] = {"name": info.get("specialname"),
                                "songCount": info.get("songcount"),
                                "code": data.get("status")}
        except Exception as parse_err:  # noqa: BLE001
            entry["parseError"] = repr(parse_err)
    elif body:
        entry["head"] = body[:300].decode("utf-8", "replace")
    with open(os.path.join(OUT, "info-summary.json"), "w", encoding="utf-8") as f:
        json.dump(entry, f, ensure_ascii=False, indent=2)
    print(json.dumps(entry, ensure_ascii=False)[:500])


if __name__ == "__main__":
    main()
