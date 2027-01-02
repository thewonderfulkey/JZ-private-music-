# T124 身份两类问题：真实平台只读元数据与公开来源（2027-01-02）

> 用途：证明「同名/同封面」与「同一歌手跨语言别名」是两个不同问题；不是只按老板录屏里某一对歌名做特判。
> 请求纪律：本会话对 QQ、网易云各只发 **2 次**只读搜索请求（1 次宽搜 + 1 次带 Billboard Live 关键词），顺序、低频、无并发、不触取流/下载/登录态；遇 200 即停，无重试。原始响应为本目录 JSON。

## 1 老板反馈与确认

- 11:0x：收藏里两首看起来几乎一样的歌（86 系 Avid/LilaS 一带）概率性播放/收藏/下载成同一份音频。
- 13:08：确认对象是收藏两行 LilaS（QQ / 网易）。
- 13:25：QQ 那行播的是动漫原声（音色偏细）；另一个版本是「LilaS」from SawanoHiroyuki Billboard Live 2023（声音更饱满，非动漫原生）；网易云搜索 Honoka 的是动漫原声、网易云是准的；并强调这是例子：**歌手类似但不是一首歌（只是相同封面/同名）** 与 **同一歌手换名（日语/英文）但同一首歌** 是两类问题。

## 2 平台搜索原始结果（节选）

| 平台 | 关键字 | 命中 | 歌名 | 歌手 | 专辑 | 时长 |
|---|---|---|---|---|---|---|
| QQ | `LilaS SawanoHiroyuki` | `0002Jztl3eJKu0` | LilaS | SawanoHiroyuki[nZk] / たかはしほのか | LilaS | 245s |
| QQ | 同上 | `003Ap90h3vh4FL` | LilaS (Instrumental) | SawanoHiroyuki[nZk] | V - instrumental - | 246s |
| QQ | 同上 | `0028nTTk0Ixrbv` | LilaS | 澤野弘之 / SennaRin | PIANOUTA | 256s |
| 网易云 | `LilaS SawanoHiroyuki` | `1924858507` | LilaS | SawanoHiroyuki[nZk] / Honoka Takahashi | LilaS | 246.294s |
| 网易云 | 同上 | `2009677590` | LilaS | SawanoHiroyuki[nZk] / Honoka Takahashi | V | 245.397s |
| 网易云 | 同上 | `2009677604` | LilaS (instrumental) | SawanoHiroyuki[nZk] | V - instrumental - | 246.294s |

- QQ 原版（245s）与网易云原版（246.294s）是同一录音的两种歌手写法：**たかはしほのか = Honoka Takahashi**（Sony 官方原曲信息：SawanoHiroyuki[nZk]:Honoka Takahashi）。
- Billboard Live 2023 版本与原版不同：官方公演信息列出 `LilaS (COVER / Vo. mizuki)`；Shazam 收录的 Live/现场相关条目 credits 为 `Hiroyuki Sawano & SennaRin`；网易云搜索的 `LilaS Billboard Live 2023` 命中专辑 `SawanoHiroyuki Billboard Live 2023`（`Aesthetic` / SennaRin 等条目；Live 曲目本身不在前 30 行，未再发第 3 次请求）。
- 结论：**两行原版别名是同一录音**（必须按同一首合并/补源/缓存）；**同名现场版和录音室原版是不同录音**（必须保留两条、不得互串）；不能靠歌名/封面单独判断。

## 3 公开来源（web，非平台 API）

- Sony Music 原曲信息：https://www.sonymusic.co.jp/artist/sawanohiroyukinzk/info/539185 （LilaS by SawanoHiroyuki[nZk]:Honoka Takahashi，作词：たかはしほのか，作曲・编曲：泽野弘之）
- SawanoHiroyuki 官方 Billboard Live 2023 信息：https://www.sawanohiroyuki.com/information/page/82 （LilaS (COVER / Vo. mizuki)）
- Shazam LilaS 条目：https://www.shazam.com/song/1840837726/lilas （Hiroyuki Sawano & SennaRin；现场相关标注）
- SawanoHiroyuki 官方 2023 Live 信息页：https://www.sawanohiroyuki.com/information/page/87

## 4 对实现的约束

- 版本类必须同时看歌名与专辑（`SawanoHiroyuki Billboard Live 2023` → live）。
- 歌手身份必须支持跨语言写法（假名→罗马音、词序换序）与括号别名（瑞葵(mizuki)），同时不能用「共享企划 token」判同歌手。
- 搜索/收藏去重必须严格同名核心 + 版本相同 + 歌手别名匹配；补源/缓存/下载必须双向同录音，live↔studio 都拒绝。
- 所有判定走唯一 `IdentityEngine`；正反例测试与 G38 契约见 `docs/dev/v3-M8-26-plan.md`、KB-0063、KB-0064。
