# v3-M8-12 · 真机定向复验（r14 = 2.5.9 (12) build 3d5cdc0d，2026-12-26 14:53–15:04）

- 设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；同一 Wi-Fi。
- 包：`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-3d5cdc0-r14-ios-unsigned.ipa`（6,796,879 B，sha256 `19238faa65d8904cfcf9799689cd8b7c67060cfa395473d42f88da995ae7bcae`，主二进制 `3dc523fb…`，本地 audit 16/16）。
- 安装：全能签 pipeline（`tools/dev/qn_sign.py check` 自动发现 `http://192.168.2.246:8080`；`pipeline` 上传→签名→`Installation succeed`→launch），日志 `../install.log`。
- 驱动：`tools/dev/phone_driver.py`（HID 真点击/截图/录屏）；修复前复现证据在 `evidence/v3-M8-12/repro/`（来自 `.tmp-m812/`）。
- **注意**：`phone_driver` 录屏转出的 mp4 一律 2.00s（RTP 时间戳压缩），只能作视觉序列证据，**不能用来计秒**；计时用墙钟截图（见 T13）。

| 项 | 真机现象（r14） | 证据文件 |
|---|---|---|
| T13 点行立即进播放页 | 下载页点已完成行《你还要我怎样》：**600ms 后截图播放页已完整打开**（0:00、正在播放）；录屏帧序列只有一次按压/亮带脉冲（帧 23–49），无第二次反馈，帧 58 起播放页出现 | `03-t13-600ms.png`、`04-t13-2100ms.png`、`02-t13-player.png`、`t13-dl-tap.mp4`、`t13-contact.png`、`t13-analysis.txt` |
| T14 播放列表当前曲居中 | 下载队列第 25 首《如愿》打开播放列表：当前行（正在播放）直接出现在列表可视区中部（上 22–24、下 26–28） | `07-t14-queue.png` |
| T15 删歌手筛选按钮 | 下载页顶部只有搜索框，无「按歌手筛选」入口；搜索「周杰伦」筛出《烟花易冷》《蓝色风暴》（周杰伦）” | `01-downloads.png`、`26-t15-search-jay.png` |
| T16 去掉加载小字 | 点非缓存《花海》：650ms 截图播放页暂停键为菊花，进度条下无「正在加载」小字；约 5s 后 0:05 正常播放 | `17-t16-player-opening.png`、`18-t18-huahai-playing.png` |
| T17 搜索转场后聚焦 | 发现页点搜索框：约 1.6s 后搜索页已打开、键盘自动弹出且光标在输入框（`11-t17-t20-search.png`）；录屏 `t17-search-open.mp4` 仅作视觉序列 | `11-t17-t20-search.png`、`t17-search-open.mp4`、`t17-contact.png` |
| T18 花海兜底/重试 | 搜索「花海」→ 点第一条 QQ 周杰伦 → 正常起播（0:05，MP3 321kbps，QQ 320k 档；`16-search-results-hai.png`、`18-t18-huahai-playing.png`）。注：走搜索入口（与歌手大全共用 SearchRescue/StreamEngine 链），未单独重走「歌手大全→周杰伦→花海」 | `16-search-results-hai.png`、`18-t18-huahai-playing.png`、`t18-huahai-play.mp4` |
| T19 加载更多自动重试 | 周杰伦歌手页（1705 首）滚到底：「已显示 20 / 1705」+「显示更多」；点后继续加载后续歌曲（一路向北、反方向的钟等），无「服务器暂时没响应」 | `19-t19-artist-detail.png`、`20-t19-artist-more.png`、`21-t19-more-after.png`、`22-t19-more-after2.png` |
| T20 搜索四分类 | 搜索页「综合/歌名/歌手/专辑」统一圆角容器内 4 段等宽，选中「综合」为朱砂胶囊 + 白字；结果态右侧出现「定位」 | `11-t17-t20-search.png`、`16-search-results-hai.png` |
| T21 BANNER 网易歌单全量 | 从 BANNER 进网易歌单详情：**首次仍显示「已载入 10 首 / 共 20 首」**（升级前当日旧缓存 v1 被复用）；**下拉刷新后** meta 变「20 首」、无「已载入」行，滚到底 20 首完整 | `08-t21-banner-playlist.png`、`09-t21-after-refresh.png`、`10-t21-bottom.png` → 修复：详情缓存键 v2（`82913a46`），r15 复验见 `../r15/` |
| T22 菜单收窄 | 下载页左上仅三点菜单（无左侧导入按钮）；点开菜单只有「导入本地音乐」（无存储自检/补全进度） | `01-downloads.png`、`23-t22-more-menu.png` |
| T23 体积最大适用单位 | 下载页头「680 首 · 45 小时 31 分 · **25 GB**」（修复前 25823 MB）；记录体 680 首 | `01-downloads.png` |
| T24 保存位置仅设置页 | 下载页头无保存位置/路径行；设置页「下载与数据」仍显示「保存位置 JZ 音乐 › Download/Music」 | `01-downloads.png`、`29-settings-storage.png` |

补充：其它截图（`05/06`、`12–15`、`24b`、`25`、`27`、`28`）为操作过程/辅助证据；`24b-t15-search-beat.png` 显示真实下载库无 “beat” 匹配（演示夹具才有 Yesterday，真实库搜索 “周杰伦” 命中见 `26`）。
