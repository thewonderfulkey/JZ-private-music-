"""2026-12-05 一次性取证：歌手大全搜索「黄霄云」为什么搜不到 / 头像为什么错。

只发 2 次请求（严格顺序、间隔 1.5s、不重试），对应老板两个现象：
  ① `ft=music`（歌手大全搜索现在走的腿）用简体「黄霄云」能不能搜到 → 返回了什么
  ② `ft=artist`（播放页点歌手走的腿）用简体「黄霄云」→ 真档案（头像 / 曲目数）
"""
import json
import re
import time
import urllib.parse
import urllib.request

UA = {"User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)",
      "Referer": "https://www.kuwo.cn/"}


def get(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=12) as r:
        return r.read().decode("utf-8", "replace")


def music_url(kw):
    return ("https://search.kuwo.cn/r.s?all=" + urllib.parse.quote(kw)
            + "&ft=music&rn=50&pn=1&rformat=json&encoding=utf8"
            + "&vipver=MUSIC_8.7.8.0_WX")


def artist_url(kw):
    return ("https://search.kuwo.cn/r.s?client=kt&all=" + urllib.parse.quote(kw)
            + "&pn=0&rn=10&uid=0&ver=kwplayer_ar_9.2.2.1&vipver=1"
            + "&ft=artist&newver=1&encoding=utf8&rformat=json")


def abs_list(text):
    """酷我给的是单引号伪 JSON，按 `abslist:[...]` 截出来再逐个抠字段。"""
    m = re.search(r"abslist\s*:\s*\[(.*?)\]\s*[,}]", text, re.S)
    if not m:
        return []
    blob = m.group(1)
    items = []
    for chunk in re.split(r"\},\s*\{", blob):
        chunk = chunk.strip().strip("{}")
        d = {}
        for k, v in re.findall(r"'([A-Za-z0-9_]+)'\s*:\s*'((?:\\.|[^'])*)'", chunk):
            d[k] = v.replace("\\\\u0026", "&").replace("\\u0026", "&").replace("\\/", "/")
        if d:
            items.append(d)
    return items


print("=" * 70)
print("① ft=music  all=黄霄云   （歌手大全搜索现在走的腿）")
text = get(music_url("黄霄云"))
items = abs_list(text)
print("records =", len(items))
seen = {}
for it in items:
    name = it.get("ARTIST", "")
    aid = it.get("ARTISTID", "")
    if "霄" in name or "霄" in it.get("SONGNAME", ""):
        key = (name, aid, it.get("web_artistpic_short", ""))
        seen.setdefault(key, 0)
        seen[key] += 1
print("命中的歌手记录（名字, ARTISTID, web_artistpic_short, 出现次数）：")
for (name, aid, pic), hits in seen.items():
    print(f"  {name!r:24} id={aid:10} pic={pic!r} x{hits}")

time.sleep(1.5)

print("=" * 70)
print("② ft=artist all=黄霄云   （播放页点歌手走的腿）")
raw = get(artist_url("黄霄云"))
for it in abs_list(raw)[:6]:
    print("  ", {k: it.get(k) for k in
                 ("ARTIST", "ARTISTID", "AARTIST", "SONGNUM", "ALBUMNUM", "PICPATH", "ARTISTFANS")})
if not abs_list(raw):
    print("   abslist 解析为空，原样前 600 字：")
    print(raw[:600])
