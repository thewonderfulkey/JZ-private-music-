# v3-M8-11 真机复现证据（2.5.7 / 10，2026-12-25 20:48–20:57）

设备：iPhone15,4 / iOS 27.2.1；已装包 2.5.7 (10)（`pymobiledevice3 apps query` 核实）。

| 项 | 复现证据 | 观察 |
|---|---|---|
| T1 点击反馈 | `dl_row_tap.mp4`, `fav_row_tap2.mp4`（逐帧见 `.tmp_v2510/dl_frames`、`fav_frames`） | 收藏/下载歌曲行同为 52%→100% 亮带；代码 `.jzPress` 与所有 `JZRowShell` 也套亮带；范围过宽 |
| T2 下载歌手筛选 | `03-artist-picker.png` | 默认 medium 弹层；输入每次重建分组 + ICU 归一化；行套亮带 |
| T3 下载定位 | `02-downloads.png` | 下载页无定位入口（最近播放 header 也无） |
| T4 歌手大全搜索 | `11-artist-search-jay.png`, `14-artist-search-zhoujielun.png` | `jay` 显示 “JAY 周杰伦 / 0 粉丝”；`zhoujielun` 返回 13 个含“周杰伦微博台/周杰伦的歌/周杰伦演唱会”，全部 0 粉丝 |
| T5 播放页歌手弹层 | `19-player-artist-sheet.png` | 深色裸列表 + 52 头像 + “关闭”；缺旧版完整歌手页 |
| T6 歌词白底 | `20-lyrics.png`, `21-lyrics-after-scroll.png`, `lyrics_scroll.mp4` | 白底挂在最近行，滑动中随居中行切换 |
| T7 键盘外收键盘 | `23-search-keyboard.png`, `24-keyboard-after-scroll.png` | 点按会收；键盘外上滑不收（仅 Tap 手势） |
| T8 发现标题 | `01-home.png` | 侧栏按钮与“发现”大标题同排挤压 |

真机操作由 `tools/dev/phone_tool.py` / `phone_driver.py` 完成；未改动用户数据。
