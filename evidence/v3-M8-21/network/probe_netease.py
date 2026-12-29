import requests, json, time
H = {"User-Agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"}
UA_LX = "LX-Music-Mobile"
nid = "1462631921"
def sniff(url, referer, label):
    try:
        h = dict(H)
        if referer: h["Referer"] = referer
        h["Range"] = "bytes=0-2047"
        r = requests.get(url, headers=h, timeout=15, allow_redirects=True)
        head = r.content[:16]
        total = r.headers.get("Content-Range","")
        ct = r.headers.get("Content-Type","")
        print(f"{label}: status={r.status_code} ct={ct} range={total} first16={head.hex()} sniff={head[:12]}")
    except Exception as e:
        print(f"{label}: ERR {e}")
# gdstudio lossless
try:
    u = "https://music-api.gdstudio.xyz/api.php?br=740&id="+nid+"&need_sec_link=1&sec_link_scene=im&source=netease&theme=light&types=url&use_xbridge3=true&loader_name=forest"
    r = requests.get(u, headers={"User-Agent": UA_LX, "Accept":"application/json, text/javascript, */*; q=0.01"}, timeout=15)
    print("gdstudio", r.status_code, r.text[:300])
    j = r.json(); url = j.get("url") or ""
    if url: sniff(url, "https://music.163.com/", "gdstudio.flac")
except Exception as e: print("gdstudio ERR", e)
time.sleep(1)
# netease official player 999000
try:
    u = "https://music.163.com/api/song/enhance/player/url?br=999000&ids=%5B"+nid+"%5D"
    r = requests.get(u, headers={**H, "Referer":"https://music.163.com/"}, timeout=15)
    print("official", r.status_code, r.text[:300])
except Exception as e: print("official ERR", e)
time.sleep(1)
# oiapi lossless
try:
    u = "https://oiapi.net/api/Music_163?level=lossless&n=1&id="+nid+"&key=oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575&type=json"
    r = requests.get(u, headers=H, timeout=15)
    print("oiapi", r.status_code, r.text[:400])
except Exception as e: print("oiapi ERR", e)
