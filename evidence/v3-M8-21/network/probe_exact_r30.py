import json,time,urllib.request,urllib.parse

def get(url,headers=None,timeout=15):
    t=time.time()
    try:
        rq=urllib.request.Request(url,headers=headers or {"User-Agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1","Accept":"application/json, text/javascript, */*; q=0.01"})
        with urllib.request.urlopen(rq,timeout=timeout) as r:
            return r.status, r.read(), time.time()-t, r.geturl()
    except Exception as e:
        return None, str(e).encode(), time.time()-t, None

# 1) gdstudio exact app URL
p={"use_xbridge3":"true","loader_name":"forest","need_sec_link":"1","sec_link_scene":"im","theme":"light","types":"url","source":"netease","id":"1462631921","br":"740"}
url="https://music-api.gdstudio.xyz/api.php?"+urllib.parse.urlencode(sorted(p.items()))
s,b,dt,_=get(url,{"User-Agent":"LX-Music-Mobile","Accept":"application/json, text/javascript, */*; q=0.01"})
print("gdstudio exact", s, "%.2fs"%dt, b[:160])

# 2) netease player br=999000
s,b,dt,_=get("https://music.163.com/api/song/enhance/player/url?br=999000&ids=%5B1462631921%5D")
try:
    j=json.loads(b); data=j.get("data") or []
    print("player", s, "%.2fs"%dt, "entries", len(data), [(d.get("br"), d.get("size"), (d.get("url") or "")[:60]) for d in data][:5])
except Exception as e:
    print("player", s, "%.2fs"%dt, "parse-err", e, b[:160])

# 3) oiapi
url="https://oiapi.net/api/Music_163?"+urllib.parse.urlencode(sorted({"key":"oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575","type":"json","level":"lossless","n":"1","id":"1462631921"}.items()))
s,b,dt,_=get(url)
print("oiapi", s, "%.2fs"%dt, b[:200])

# 4) meting
url="https://api.qijieya.cn/meting/?"+urllib.parse.urlencode(sorted({"server":"netease","type":"url","id":"1462631921"}.items()))
s,b,dt,final=get(url)
print("meting", s, "%.2fs"%dt, "final", (final or "")[:120], "body", b[:120])
