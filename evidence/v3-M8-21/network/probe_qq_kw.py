import requests, json, time, urllib.parse, ast
H = {"User-Agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"}
mid = "002hwtIV2QWZNl"
def sniff(url, referer, label):
    try:
        h = dict(H)
        if referer: h["Referer"] = referer
        h["Range"] = "bytes=0-2047"
        r = requests.get(url, headers=h, timeout=15, allow_redirects=True)
        print(f"{label}: status={r.status_code} ct={r.headers.get('Content-Type','')} range={r.headers.get('Content-Range','')} sniff={r.content[:12]}")
    except Exception as e:
        print(f"{label}: ERR {e}")
# QQ luoyue lossless
for q in [10, 8]:
    try:
        u = f"https://api.vkeys.cn/music/tencent/song/link?mid={mid}&quality={q}"
        r = requests.get(u, headers=H, timeout=15)
        t = r.text
        print("luoyue", q, r.status_code, t[:200].encode('unicode_escape').decode()[:300])
        try:
            j = r.json()
            if j.get("code") == 0:
                url = (j.get("data") or {}).get("url","")
                if url: sniff(url, "https://y.qq.com/", f"luoyue-q{q}")
        except Exception as e: print("luoyue parse err", e)
    except Exception as e: print("luoyue ERR", e)
    time.sleep(1)
# QQ cyapi
try:
    u = "https://cyapi.top/API/qq_music.php?apikey=1ffdf5733f5d538760e63d7e46ba17438d9f7b9dfc18c51be1109386fd74c3a1&mid=" + mid + "&type=json"
    r = requests.get(u, headers={**H, "Referer":"https://y.qq.com/"}, timeout=15)
    print("cyapi", r.status_code, r.text[:250])
except Exception as e: print("cyapi ERR", e)
time.sleep(1)
# Kuwo search parse
try:
    kw = "别离开 HENRY刘宪华"
    u = "https://search.kuwo.cn/r.s?all=" + urllib.parse.quote(kw) + "&encoding=utf8&ft=music&pn=1&rformat=json&rn=10&vipver=MUSIC_8.7.8.0_WX"
    r = requests.get(u, headers={**H, "Referer":"https://www.kuwo.cn/"}, timeout=15)
    j = ast.literal_eval(r.text)
    lst = j.get("abslist", [])
    print("KW", len(lst))
    for it in lst[:5]:
        print("  KW", it.get("MUSICRID"), it.get("SONGNAME"), it.get("ARTIST"), it.get("ALBUM"), it.get("DURATION"), "formats=", it.get("formats"))
    # take first exact matching rid
    rid = None
    for it in lst:
        if it.get("SONGNAME") == "别离开":
            rid = str(it.get("MUSICRID","")).replace("MUSIC_","")
            break
    print("KW rid", rid)
    if rid:
        for label, u, headers in [
            ("ikun", "https://c.wwwweb.top/music/url", {"Content-Type":"application/json"}),
        ]:
            hh = dict(H); hh.update(headers)
            body = json.dumps({"source":"kw","musicId":rid,"quality":"flac"})
            rr = requests.post(u, headers=hh, data=body.encode(), timeout=15)
            print(label, rr.status_code, rr.text[:200])
            try:
                jj = rr.json(); url = jj.get("url","")
                if url: sniff(url, "https://www.kuwo.cn/", "ikun-kw.flac")
            except Exception as e: print("ikun parse err", e)
        time.sleep(1)
        u2 = "https://yy.zddyr.top/lx/api/?id="+rid+"&name="+urllib.parse.quote("别离开 HENRY刘宪华")+"&quality=flac&source=kw"
        rr = requests.get(u2, headers={**H, "Referer":"https://www.kuwo.cn/"}, timeout=15)
        print("xinghai-kw", rr.status_code, rr.text[:200])
        try:
            jj = rr.json(); url = jj.get("url","")
            if url: sniff(url, "https://www.kuwo.cn/", "xinghai-kw.flac")
        except Exception as e: print("xinghai parse err", e)
except Exception as e: print("KW ERR", e)
