# v3-M8-12 修复前真机复现证据（2.5.8 (11) r13 / 2026-12-26 13:xx，来自 `.tmp-m812/`）

- 设备：iPhone15,4 / iOS 27.2.1（装 2.5.8 (11) r13）。
- 用途：12 项反馈的修复前现象取证（老板反馈 + 真机复现），与 `device/r14`（修复后）对照。
- 文件说明：
  - `banner-playlist-1.png`、`bp-4.png`、`bp-5.png`：BANNER 进网易歌单详情，头部「已载入 10 首 / 共 20 首」，列表只有 10 首（T21）。
  - `bp-6.png`：播放页进度条下「正在加载音源…」小字（T16）。
  - `downloads-top.png`、`downloads.png`：下载页含保存位置行/路径、歌手筛选行、左上导入按钮、「25823 MB」（T15/T22/T23/T24）。
  - `dl-tap.mp4`、`after-dl-tap.png`、`frames-dl/`：点下载行亮带结束后约 1.0–1.2s 才进播放页（用户因延迟再点一次造成“反馈两次”）（T13）。
  - `search-tap.mp4`、`disc-before-search.png`、`search-opened.png`、`frames-search/`：发现页点搜索框 push 转场与键盘同帧抢帧（T17）。
  - `steps-*.json`、`extract*.py`、`lum.py`、`sheet2.py`：真机操作脚本与帧分析脚本。
- 备注：`.tmp-m812/` 原目录未入库；本目录只保留关键截图/录屏/脚本（帧目录未入库，原件留在 `.tmp-m812/`）。
