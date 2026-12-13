# M5 片 1 真机收藏冒烟记录（iPhone 15 · iOS 27.2.1 · USB）

## 设备与包

| 项 | 值 |
|---|---|
| 设备 | `iPhone15,4`（iPhone 15），UDID `00008120-0014286E36C2601E`，iOS 27.2.1 |
| 设备上的包 | `v2.5.0` / commit **`0da1d6ee`** / CI run **#49136185882（r33）四 job 全绿** |
| 签名/安装 | 全能签（`tools/dev/qn_sign.py pipeline`）→ `pymobiledevice3 apps install --developer` |
| 操作通道 | `tools/dev/mtc_runner.py`（HID 真点击 / OCR 判据 / 真截图） |
| 数据核对 | `tools/dev/device_app_files.py`（HouseArrest 只读 dump `Documents/Data/*.json`） |
| 场景 | `tools/dev/scenarios/mtc/M5_FAV_A.json`（10 条判据）、`M5_FAV_B.json`（2 条判据） |
| 结果 | A 轮 `PASS (10/10)`；B 轮 `PASS (2/2)`（各自 `manifest.json`） |

> 截图时间 **01:11–01:12**（+08:00），晚于被验 commit `0da1d6ee`（00:46）。

## 判据与证据

| 判据（计划 S1） | 怎么测 | 证据 | 结论 |
|---|---|---|---|
| S1-2 心形四处一致 | 最近播放点行起播 → MiniPlayer 心形变实心 → 收藏页出现同一首 → 播放页心形实心 | [a/m5-05-mini-favorited.png](favorites/a/m5-05-mini-favorited.png)、[a/m5-06-favorites-with-song.png](favorites/a/m5-06-favorites-with-song.png)、[a/m5-07-player.png](favorites/a/m5-07-player.png) | **通过**（FAV-001） |
| S1-3 收藏页可用 | 头图标题 / 首数 / 播放全部 / 随机 / 本页搜索 / 定位 / 列表 | [a/m5-01-favorites-saved.png](favorites/a/m5-01-favorites-saved.png) | **通过**（FAV-002） |
| 取消收藏即消失 | 收藏页行心形点一下 → 行消失、空态出现 | [a/m5-02-favorites-empty.png](favorites/a/m5-02-favorites-empty.png) | **通过**（FAV-001） |
| S1-4 最近播放 | 播放后进「最近播放」页，第一行是刚播的歌（`RecentPlays.json` 两条） | [a/m5-03-recent.png](favorites/a/m5-03-recent.png)、[RecentPlays.json](favorites/RecentPlays.json) | **通过**（FAV-004） |
| S1-6 杀进程保留 | 收藏后杀 App → 冷启动 → 收藏页仍有该歌 | [b/m5-11-favorites-kept.png](favorites/b/m5-11-favorites-kept.png) | **通过**（FAV-008） |
| S1-5 展示一致（快照） | 设备上的 `Favorites.json` 存的是完整 `DisplayedTrack` 快照（title/artists/duration/id/platform，封面 URL 另一首有） | [Favorites.json](favorites/Favorites.json) | **通过**（FAV-007） |

## 本轮真机走查发现并修掉的问题

1. **系统深色模式下列表/弹层黑底吞字**（`0da1d6ee` 修复，并重出 r33 包复验）
   - 现象：收藏页 / 最近播放 / 搜索结果 / 队列列表整块变黑，`Palette.primaryText` 深色字几乎看不见。
   - 根因：`List` 自带系统底色，设计令牌只有浅色一套；模拟器 UI 用例只查元素存在，不查对比度。
   - 修法：`JZUI/jzListBackground()`（`scrollContentBackground(.hidden)` + `Palette.background`）一处定义、5 处 List 全部接上；`JZMusicApp` 在 S4 外观三档落地前强制 `.preferredColorScheme(.light)`。
2. **证据脚本第一次点空**（脚本问题，非产品缺陷）
   - 现象：第一版按固定坐标点 MiniPlayer 心形，`Favorites.json` 没生成。
   - 处置：改为「最近播放 → 点行起播 → 点 mini 心形」，点击后用 HouseArrest 读 `Documents/Data/Favorites.json` 复核，不靠截图猜。

## 未验 / 边界

- 本片没做：设置页（S4）、下载页（S2）、导入/写回（S3）、疑似重复复核（FR-FAV-003，登记 M9）。
- 真机没验：收藏上限 2000（只做纯函数单测）、损坏文件降级（只做单测）、识曲历史 UI（M7 才有点击来源）。
