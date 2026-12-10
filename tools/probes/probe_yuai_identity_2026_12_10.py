"""《雨爱》取流挑错取证（2026-12-10）

老板要求：确认接口返回的结果里到底有没有「雨爱 (高品质男声)」这种条目。
- 有 → 说明是我们"挑哪一条"的问题（身份闸/排序）
- 没有 → 说明是"接口 → 展示"链路的问题

只打两次请求（网易 1 次、酷我 1 次），串行，不重试。
"""
import json
import re
import urllib.parse
import urllib.request

UA = ("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 "
      "(KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1")
KEYWORD = "雨爱 杨丞琳"


def get(url, headers):
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=12) as r:
        return r.read()


def netease():
    url = ("https://music.163.com/api/search/get?type=1&limit=10&s="
           + urllib.parse.quote(KEYWORD))
    raw = get(url, {"User-Agent": UA, "Referer": "https://music.163.com/"})
    root = json.loads(raw.decode("utf-8", "replace"))
    songs = (((root.get("result") or {}).get("songs")) or [])
    out = []
    for s in songs[:10]:
        artists = "/".join(a.get("name", "") for a in (s.get("artists") or []))
        dur = int((s.get("duration") or 0) / 1000)
        out.append((s.get("name", ""), artists, dur))
    return out


def kuwo():
    url = ("https://search.kuwo.cn/r.s?all=" + urllib.parse.quote(KEYWORD)
           + "&ft=music&rn=10&pn=1&rformat=json&encoding=utf8&vipver=MUSIC_8.7.8.0_WX")
    raw = get(url, {"User-Agent": UA, "Referer": "https://www.kuwo.cn/"})
    text = raw.decode("utf-8", "replace").replace("'", '"')
    rows = re.findall(r'"SONGNAME"\s*:\s*"(.*?)"', text)
    artists = re.findall(r'"ARTIST"\s*:\s*"(.*?)"', text)
    return list(zip(rows[:10], artists[:10]))


print("关键词：" + KEYWORD)
print("=" * 70)
for label, fn in (("网易", netease), ("酷我", kuwo)):
    print("-- " + label)
    try:
        rows = fn()
    except Exception as e:  # noqa: BLE001
        print("   请求失败：", e)
        continue
    if not rows:
        print("   0 条")
    for i, row in enumerate(rows, 1):
        print("   %2d. %s" % (i, " | ".join(str(x) for x in row)))
    hit = [r for r in rows if "高品质男声" in str(r[0]) or "男声" in str(r[0])]
    print("   带「男声」字样的条目：%d 条" % len(hit))
