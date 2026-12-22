# r114 最终包真机安装确认（2026-12-22 13:20–13:22）

> 设备：iPhone 15（`iPhone15,4`，iOS 27.2.1，UDID `00008120-0014286E36C2601E`）；电脑与手机同一 Wi-Fi；全能签 `http://192.168.2.127:8080`（`qn_sign.py` 自动发现）。
> 候选包：`evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-5f783a0-r114-ios-unsigned.ipa`（6,594,301 B；sha256 `c8800fcaf9c7d6c88bf03b214783444f66a4a851c02aa7a8dc1a8f2276b4563b`；md5 `5860738B17DF5D777D5DE91C07030C5B`；audit 16/16；主程序 `JZMusicHelper` sha256 `D78A8ADD…` 同 r106；payload 14/16 同 r106）。
> 安装：`python tools/dev/qn_sign.py pipeline <unsigned.ipa> --out .tmp_signed_m86_r114` → `Signed/JZ 音乐_2.5.3_20261222132102.ipa`（6,778,604 B）；13:21:16 `Installation succeed.` + `launched com.jz.musichelper`；装后 App 版本 **2.5.3 (5)**（`apps query`）。

## 结果

| 项 | 结果 | 证据 |
|---|---|---|
| 安装/版本/启动 | **通过**：全能签签名安装成功；版本 2.5.3 (5)；启动后停在发现首屏（无 mini player，我的歌单 1 个 733 首） | `install.log`、`01-launch.png` |
| 数据保留 | **通过**：旧 5 JSON 哈希前后全同（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20；favorite_fingerprints/resolved_songs 同）；`Download/Music` 887 文件/35,035,237,569 B 未动；Data 仅 `LaunchState.json`（启动即写）变化 | `pre-snapshot.json`、`post-install-snapshot.json` |
| 产品等价性 | r113→r114 只改 `SleepUITests` 的 `JZ_SLEEP_DELAY_MS`；产品 `Sources` 零改动；r114 IPA 主程序 sha256 同 r113/r106（`D78A8ADD…`） | `git diff 8e182e94..5f783a05 -- ios-v3`（仅 `UITests/SleepUITests.swift`）；IPA 内主程序 sha256 |

## 2 竞品补验（2026-12-22 13:33–13:36；r114 包）

| 项 | 结果 | 证据 |
|---|---|---|
| 心形命中区 | **通过（部分边界）**：歌单第 1 行心形，在字形中心下 15pt 与 20pt 处点按均切换收藏且不跳播放页（20pt 处再点还原）；中心下约 30pt 处点按超出命中区 → 打开播放页（行 1 起播，随后暂停/关闭）。代码 `FavoriteButton` 的 `RowLayoutPolicy.heartHitSide = 44`（44×44 frame + `contentShape(Rectangle())`），与实测一致。逐边边界未穷举 | `03-heart-hittest.png`（30pt 越界→播放页）、`06-heart-hittest2.png`（15pt 命中→已收藏）、`07-heart-hittest3.png`（20pt 命中→还原） |
| 详情内搜索 | **部分**：输入 `qing` → 显示「共 0 首（筛选后 · 全部 733 首）」+ 空态「没有匹配「qing」的歌」；HID 在焦点切换后的首几笔偶发丢失（`Like`/`like`/`blue` 未进入字段，`qing` 成功），未据此判产品问题；匹配结果行未在真机复看 | `08-detail-search.png`、`09-detail-search3.png`、`10-detail-search-blue.png` |
| 清理 | **通过**：本次新增的 Data 状态文件（Favorites/HeartbeatState/LyricsCache/PlaybackSnapshot/RecentPlays/SearchHistory 及 .bak）已删；重启后停在发现首屏、无 mini player（`13-final-clean.png` 为杀掉后主屏、`14-final-launch.png` 为重启后发现首屏）；旧 5 JSON 哈希同、Music 887 未动、Data 仅 `LaunchState.json` 变化 | `pre-snapshot.json`、`post-cleanup-snapshot.json`、`13-final-clean.png`、`14-final-launch.png` |

> 说明：r114 只改 UI 测试夹具，未新增产品功能；真机行为证据沿用 r113 真机复验（`../r113/README.md`：点行亮带整行→进播放、心形只切收藏、歌手页行高、最新单曲/B 站整页、搜索联想提交、网易新链接导入 200 首后删除恢复）与 r106 全项（`../README.md` §8）。本机复验仅做“最终包可安装、可启动、数据保留”确认。
