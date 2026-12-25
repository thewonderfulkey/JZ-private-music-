# 2.5.8 (11) / 85f7616 / r8 中间构建真机定向验证（历史，非最终包）

> 这是本轮**中间构建**（CI IPA #8 / run `51790750577`，产品提交 `85f76164`，版本 `2.5.8 (11)`，r8），
> 用于复现/补验 M8-11 的 8 项反馈。**历史说明（2026-12-26）**：本目录是历史中间构建，未交付；
> 最终交付是 **`2963792b` / r13**（应用代码 `5c796aec`，见 `../final-r13/README.md` 与 `../final-r12/README.md`）。
> r8 之后的历史：r11（`717d7b1e`，见 `../final/`）因 UI targeted run `51798604949` 44/1 被 `5c796aec` 取代；r12（`5c796aec`）因 UI run `51810139959` 44/45 的测试时序失败由测试-only `2963792b` 重出 r13。
> 本文件下文凡是 2026-12-25 写的「最终包 / 最终 r11」都指 **r11 候选（历史）**；真正最终请以 `../final-r13/README.md` 为准。
> 各包同版本号 `2.5.8 (11)`，但二进制不同：
> - 中间 r8 主二进制：`9fa4d97e0e4ad6c95906789b8bb6f5a33ba8d18d637c7856a395474f0272c3f5`（22,787,744 B）
> - r11 主二进制（历史）：`a3dc5efa966bf6b0df59484084a3da6ae1402c4db698e3cee639f7d439486852`（22,755,264 B）
> - 最终 r13（= r12）主二进制：`39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`（22,746,536 B）
> 中间包只在本机装过做真机测试，没有群发，不是交付候选。

## 安装与数据

| 项 | 值 |
|---|---|
| 安装方式 | 全能签 pipeline（`--base http://192.168.2.127:8080`），`Installation succeed` |
| 安装前 | `2.5.7 (10)`；`app-version-before.json`、`before-install-state.json` |
| 安装后 | `2.5.8 (11)` / `85f76164`；`app-version-after.json`、`after-install-state.json`、`install.log` |
| 数据 | Music 680 / Cover 680 / Lyrics 662 / records 680 / backup 690；total_files 2712 / 54,518,880,827 B，前后一致 |

## 这个中间包上验证了什么

| 项 | 证据 | 结论 |
|---|---|---|
| T8 发现标题 | `m811-00-launch.png`、`07-discover-home.png` | 侧栏按钮单独一行、标题块另起一行，不再挤压 |
| T3 下载定位 | `m811-05-downloads.png`、`m811-08-downloads-filtered.png`、`m811-09-downloads-located.png` | 下载页有定位；点定位清掉艺人筛选并高亮当前曲「泡沫」 |
| T3 最近播放定位 | `07-discover-home.png` → `08-recent.png` → `09-recent-scrolled.png` → `10-recent-located.png`（`m811_recent_locate.mp4`） | 最近播放页有定位；滚动后点定位回到并高亮当前曲 |
| T4 歌手大全搜索 | `06-discover.png`（zhoujielun → 1 位周杰伦 / 1705 首）、`11-artist-search-jay.png`、`59` 等 | 搜索只留最佳分，搜索卡不显示 0 粉丝（r11 历史复验见 `../final/`） |
| T5 播放页歌手（单歌手） | `02-player-artist-detail.png`（中间包）、`../final/64-final-artist-detail.png`（r11 历史） | 点歌手 → 完整歌手页（88 头像/别名/meta/播放全部/随机/定位/搜索/歌曲列表/关闭） |
| T5 多歌手选择卡 | `32-artist-chooser.png`（国王与乞丐：华晨宇/杨宗纬）、`34-artist-chooser.png`、`35-chooser-detail.png`、`36-chooser-detail-retry.png` | 多歌手先出旧式暗色选择卡；选华晨宇 → 完整歌手页（首次偶发服务器无响应，点重试加载成功） |
| T6 歌词（中间包口径） | `04-lyrics-auto.png`、`05-lyrics-manual.png`、`m811_lyrics_manual.mp4`、`lyrics_contact.png` | 手动滑动时中央固定白底已生效（注意：中间包自动跟随仍有行内白底，最终包按老板追加口径去掉） |
| T7 键盘外触摸收键盘 | `12-search-scope-after-keyboard.png`、`13-search-refocus.png`、`15-search-after-submit.png`、`m811-13-keyboard-after-swipe.png` | 键盘外点 scope 胶囊：收键盘且动作照常执行；点输入框：保持键盘；键盘外滑动：收键盘；点搜索按钮：收键盘并提交 |
| T1 歌单详情/下载行 | `m811_pl_row.mp4`、`m811_dl_row.mp4`、`19-playlist-after-shuffle.png`、`20-playlist-after-row.png`、`21-downloads.png`、`22-after-dl-row.png` | **★ 发现 bug**：收藏（ScrollView）行亮带 52%→100% 铺宽；下载/歌单详情（List）行里同一代码只瞬间整行闪一下（`final_dl_row` 旧版帧分析见 `../final/analysis/` 的对比说明） |
| T1 非歌曲 | `m811_pl_shuffle_btn.mp4`、`m811_chart_row.mp4`、`25-after-chart-row.png` | 随机按钮、发现页榜单行只有普通按压，无扩散亮带 |

## 这个中间包暴露/确认的问题（已在 r11/最终修复）

1. **List 行亮带不铺宽（老板 22:15 指出）**：真机录屏逐帧对比确认，`List` 行内 SwiftUI `withAnimation` 驱动的 `scaleEffect` 不生效（收藏页是 `ScrollView` 才正常），肉眼只是整行闪一下；r11 起改为 `TapFlashTimeline` 按真实时间逐帧驱动，见 `../final/`。
2. **自动跟随歌词带行内白底（老板 22:05 追加口径）**：中间包仍保留行内白底；r11 起去掉（最终 r13 同），仅手动滑动显示中央固定白底。

## 说明

- 所有文件名带 `m811-` 前缀的是中间包/旧包阶段的截屏与录屏；`final_` / `4x-7x-` 等是 r11 历史证据（在 `../final/`）；最终 r13 证据在 `../final-r13/` 与 `../final-r12/`（同二进制）。
- 设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 连接；未改动用户下载/收藏/歌单/导入/backup 数据。
