# docs/images/v3 · 视觉资产

本目录是 iOS v3 README / 发布说明使用的图片。除架构与播放链示意图外，截图都来自 `evidence/` 里的真机证据包。

| 文件 | 内容 | 来源 |
|---|---|---|
| `banner-light.png` / `banner-dark.png` | README 首图（浅色/深色） | 真机截图：`evidence/v3-M8-19/device/r32-01-discover.png`、`evidence/v3-M8-14/device/final-t35-01-player-duet.png`、`evidence/v3-M8-11/device/final/45-final-lyrics-auto.png` |
| `architecture.svg` / `architecture.png` | v3 架构全景（分层、15 个引擎、六个结构约束、三层防线） | 纯矢量，按 `docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` 与 `ios-v3/` 代码生成 |
| `playback-flow.svg` / `playback-flow.png` | 一次点歌的旅程 | `docs/design/2026-12-13-架构设计/diagrams/` |
| `gallery-1.png` | 发现 / 搜索 / 播放 / 歌词 | `evidence/v3-M8-19/device/r32-01-discover.png`、`evidence/v3-M8-13/device/11-search-results-qianli.png`、`evidence/v3-M8-14/device/final-t35-01-player-duet.png`、`evidence/v3-M8-11/device/final/45-final-lyrics-auto.png` |
| `gallery-2.png` | 下载 / 收藏 / 助眠 / 识曲 | `evidence/v3-M8-19/device/r32-downloads-expanded.png`、`evidence/v3-M8-19/device/r32-favorites.png`、`evidence/v3-M8-6/device/shots_r106/29-sleep.png`、`evidence/v3-M8/device/system/d_i/m8-i-07-recognize-cold.png` |

- 当前产品版本：2.5.20（23）；最新真机证据见 `evidence/v3-M8-20/`（M8-19 真机截图见 `evidence/v3-M8-19/device/`）。
- 图中的歌曲名、封面与列表数据来自真实设备演示库，仅用于展示界面。
- 架构图源文件 `architecture.svg` 可编辑；`banner-*`、`gallery-*` 为位图拼图。
