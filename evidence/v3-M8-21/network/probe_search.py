import requests, json, sys, time, urllib.parse
H = {"User-Agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"}
kw = "别离开 HENRY刘宪华"
out = {}
# QQ search
try:
    u = "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp?format=json&from=android&n=10&p=1&w=" + urllib.parse.quote(kw)
    r = requests.get(u, headers=H, timeout=10)
    j = r.json()
    lst = (j.get("data") or {}).get("song", {}).get("list", [])
    print("QQ", r.status_code, len(lst))
    for it in lst[:8]:
        print("  QQ", it.get("songmid"), it.get("songname"), "/".join(s.get("name","") for s in it.get("singer",[])), it.get("albumname"), it.get("interval"), "pay=", (it.get("pay") or {}).get("payplay"))
except Exception as e:
    print("QQ ERR", e)
time.sleep(1)
# Netease search
try:
    u = "https://music.163.com/api/search/get?limit=10&offset=0&s=" + urllib.parse.quote(kw) + "&type=1"
    r = requests.get(u, headers=H, timeout=10)
    j = r.json()
    songs = (j.get("result") or {}).get("songs", [])
    print("NE", r.status_code, len(songs))
    for it in songs[:8]:
        print("  NE", it.get("id"), it.get("name"), "/".join(a.get("name","") for a in it.get("artists",[])), (it.get("album") or {}).get("name"), it.get("duration"))
except Exception as e:
    print("NE ERR", e)
time.sleep(1)
# Kuwo search
try:
    u = "https://search.kuwo.cn/r.s?all=" + urllib.parse.quote(kw) + "&encoding=utf8&ft=music&pn=1&rformat=json&rn=10&vipver=MUSIC_8.7.8.0_WX"
    r = requests.get(u, headers=H, timeout=10)
    j = r.json()
    lst = j.get("abslist", [])
    print("KW", r.status_code, len(lst))
    for it in lst[:8]:
        print("  KW", it.get("MUSICRID"), it.get("SONGNAME"), it.get("ARTIST"), it.get("ALBUM"), it.get("DURATION"), "formats=", it.get("formats"))
except Exception as e:
    print("KW ERR", e)
time.sleep(1)
# Kugou search
try:
    u = "https://mobiles.kugou.com/api/v3/search/song?format=json&keyword=" + urllib.parse.quote(kw) + "&page=1&pagesize=10&showtype=1"
    r = requests.get(u, headers=H, timeout=10)
    j = r.json()
    lst = (j.get("data") or {}).get("info", [])
    print("KG", r.status_code, len(lst))
    for it in lst[:8]:
        print("  KG", it.get("hash"), it.get("filename"), it.get("singername"), it.get("album_name"), it.get("duration"))
except Exception as e:
    print("KG ERR", e)
