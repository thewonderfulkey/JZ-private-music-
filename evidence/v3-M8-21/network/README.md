# v3-M8-21 · 网络实测记录（2026-12-29，Windows 本机，顺序单次请求）

> 目的：核对录屏歌曲《别离开》HENRY 刘宪华在所有源是否有真无损（老板要求：任意源有一个无损即视为我们的 bug）。
> 探针脚本：同目录 `probe_search.py` / `probe_netease.py` / `probe_qq_kg_kw.py` / `probe_qq_kw.py`（一次性、只读 GET、顺序、每目标 1 次）。
> 注意：以下为本次控制台观测记录（2026-12-29 10:20–10:33 北京时间）；时间敏感 URL 会过期，不含 token 打印。

## 1 四平台搜索「别离开 HENRY刘宪华」

- 网易搜索（`music.163.com/api/search/get`，type=1）：命中 `1462631921` 别离开 / HENRY刘宪华 / 专辑《别离开》/ duration 248768ms。
- 酷狗搜索（`mobiles.kugou.com/api/v3/search/song`）：命中 hash `9037dd971182e6a310f410fa5387c632`，文件名「HENRY刘宪华 - 别离开【《征途》电影主题曲】」，248s；另有 DJ/网友改编/其它歌。
- QQ 搜索：关键词「别离开 HENRY刘宪华」当次返回 0 条；「别离开 刘宪华」/「别离开 HENRY」命中 mid `002hwtIV2QWZNl` 别离开 / HENRY刘宪华 / duration 248，`payplay=0`。
- 酷我搜索（`search.kuwo.cn/r.s`，rformat=json 响应为 Python 字面量、用 ast 解析）：无原唱（命中「别离开 (cover: 刘宪华)」CHENjoy 248s、刘冲《别离开》等），无 HENRY 原唱条目。

## 2 取流侧核对（Range 0-2047 嗅探容器头 + 体积/时长反推码率）

| 源 | 请求 | 结果 |
|---|---|---|
| 网易 gdstudio | `source=netease&id=1462631921&br=740` | 200 JSON：`br=2778`、`size=86414121`，URL `https://m801.music.126.net/.../6d48c4326.flac`；Range → `206`，`Content-Range: bytes 0-2047/86414121`，头 16 字节 `664c6143000000220400040000003c00` = **`fLaC`** → 真无损 |
| 网易官方 player | `br=999000&ids=[1462631921]` | 200，返回 mp3 直链（非无损） |
| 网易 oiapi | `level=lossless` | 200，`items[0].url` 为 m4a（非 FLAC） |
| 酷狗星海 | `source=kg&quality=flac&mainHash=9037dd…` | 200 JSON `code=502 msg=统一上游请求失败：upstream HTTP 403`、`url=null`（当时不可用） |
| 酷我 ikun | `source=kw&musicId=132110&quality=flac` | `403 Forbidden`（HTML；且 132110 是另一首《别离开》） |
| 酷我星海 | `source=kw&id=132110&quality=flac` | 200 JSON 返回 flac24bit 跳转 URL，但该 URL `502`；且 rid 132110 非原唱 |
| QQ luoyue / cyapi | `mid=002hwtIV2QWZNl` | 当次分别超时 / 连接被重置（与录屏时 QQ 只给 128kbps 一致） |

**结论**：网易云 `1462631921` 存在真无损 FLAC（86,414,121 B / 2,778 kbps / `fLaC`）→ 录屏里「只有标准」是软件 bug（下载链未在平台档位不足时跨平台补源）。v3 修复后真机下载《别离开》选无损即取到 FLAC（见 `../device/`）。

## 3 r30 真机复测后的精确探针（2026-12-29 12:19，与 App 完全同参、同局域网，顺序单次）

- 脚本 `probe_exact_r30.py`（与 `StreamEndpoints` 的 App 参数一致）：
  - 网易 gdstudio（`use_xbridge3=true&loader_name=forest&need_sec_link=1&sec_link_scene=im&theme=light&types=url&source=netease&id=1462631921&br=740`，UA `LX-Music-Mobile`）：200 / 0.71s → FLAC URL（另 Range 嗅探 `fLaC`、`Content-Range: bytes 0-15/86414121`）；
  - 网易官方 player（`br=999000&ids=[1462631921]`）：200 / 0.06s → `data` 1 条，`br=320000`、`size=9953325`（320k mp3）；
  - 网易 oiapi（`level=lossless`）：200 / 0.07s → `data.items` 1 条候选；
  - 网易 meting：200 / 1.43s → mp3 字节（ID3）。
- 含义：4 条网易腿里 gdstudio 最慢（0.71s），在 `resolveParallel` 的完成顺序候选里排第 4；前 3 条被 `prefix(3)` 验真并返回 320k → 真 FLAC 永不验真（r30 真机弹「只有高品」的根因，见 KB-0037 追加节）。
