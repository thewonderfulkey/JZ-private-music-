import requests, json, time, urllib.parse
H = {"User-Agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"}
def sniff(url, referer, label):
    try:
        h = dict(H)
        if referer: h["Referer"] = referer
        h["Range"] = "bytes=0-2047"
        r = requests.get(url, headers=h, timeout=15, allow_redirects=True)
        print(f"{label}: status={r.status_code} ct={r.headers.get('Content-Type','')} range={r.headers.get('Content-Range','')} sniff={r.content[:12]}")
    except Exception as e:
        print(f"{label}: ERR {e}")
# QQ search variants
for kw in ["别离开 刘宪华", "别离开 HENRY"]:
    try:
        u = "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp?format=json&from=android&n=10&p=1&w=" + urllib.parse.quote(kw)
        r = requests.get(u, headers={**H, "Referer":"https://y.qq.com/"}, timeout=15)
        j = r.json()
        print("QQ", kw, r.status_code, "code", j.get("code"), "data keys", list((j.get("data") or {}).keys())[:6])
        lst = ((j.get("data") or {}).get("song") or {}).get("list") or []
        for it in lst[:5]:
            print("  QQ", it.get("songmid"), it.get("songname"), "/".join(s.get("name","") for s in it.get("singer",[])), it.get("albumname"), it.get("interval"), "payplay=", (it.get("pay") or {}).get("payplay"))
    except Exception as e:
        print("QQ ERR", e)
    time.sleep(1)
# Kugou xinghai lossless for hash
try:
    h = "9037dd971182e6a310f410fa5387c632"
    u = "https://yy.zddyr.top/lx/api/?mainHash="+h+"&quality=flac&source=kg"
    r = requests.get(u, headers={**H, "Referer":"https://www.kugou.com/"}, timeout=15)
    print("xinghai-kg", r.status_code, r.text[:300])
    try:
        j = r.json(); url = j.get("url","")
        if url: sniff(url, "https://m.kugou.com/", "xinghai-kg.flac")
    except Exception as e: print("kg json ERR", e)
except Exception as e: print("xinghai-kg ERR", e)
time.sleep(1)
# Kuwo search raw
try:
    kw = "别离开 HENRY刘宪华"
    u = "https://search.kuwo.cn/r.s?all=" + urllib.parse.quote(kw) + "&encoding=utf8&ft=music&pn=1&rformat=json&rn=10&vipver=MUSIC_8.7.8.0_WX"
    r = requests.get(u, headers={**H, "Referer":"https://www.kuwo.cn/"}, timeout=15)
    print("KW raw", r.status_code, r.text[:200].encode('unicode_escape'))
except Exception as e: print("KW ERR", e)
