# v3-M8-13 · 真机定向验证（r16 = 2.5.10 (13) `de729c31`；r17 = `1862f1b6`）

- 设备：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；手机/电脑同一 Wi-Fi。
- r16 包：`evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa`（6,819,404 B，sha256 `debbf90fdc1b15d9830aadc2e587b391cc4e0eb270371d169ab1857fa119a59b`，audit 16/16，CI IPA #16 run `51959853536`）。
- 安装：`qn_sign.py pipeline`（自动发现 `http://192.168.2.127:8080`）→ `Installation succeed` → launch（`install.log`，2026-12-26 22:30:53）。
- 驱动：`tools/dev/phone_driver.py`（HID 真点击/截图，lease `m813`）；录屏帧不作计时，时间用截图文件墙钟 mtime。
- **r16 真机暴露并已修（`1862f1b6`，r17）**：
  1. T28 批量态「取消全选 / 删除所选」在「已选 680 首」时按钮文字换行（`03-t28-select-all.png`）→ 加 `lineLimit(1)+fixedSize`、收窄按钮内边距（`DownloadSupportViews.swift`）。
  2. T29 搜索 QQ 行歌手仍显示 `周杰伦;费玉清`（`11-search-results-qianli.png`/`17`）→ 数组元素清洗扩展到非 `&` 分隔符（`ArtistText.sanitizedArray`，保留 B 站 singer 原文逗号口径）；r17 复验。

## 真机结果（r16）

| 项 | 现象（真机） | 证据 |
|---|---|---|
| T26 播放列表即显当前曲 | 搜索队列（当前第 5 首《千里之外》蒋知意）点播放列表：弹层直接显示当前行在可视区中部（序号 2–8 可见，当前行「正在播放」徽标居中），无先露头部再跳 | `15-t26-player-fifth.png`、`16-t26-queue.png` |
| T27 多歌手选择卡 | 《千里之外》周杰伦/费玉清点歌手：旧版暗色底部卡片，**无标题头/副标题**，两行（周杰伦 1705 首 / 费玉清 1363 首），52 圆头像、行高 76、卡片高度随行数 | `12-t27-player-duet.png`、`13-t27-chooser.png` |
| T31 导入直达选择器 | 下载页菜单点「导入本地音乐」→**直接弹系统文件选择器**（无中间 ImportSheet 等待）；点右上取消 → 自动回到下载页，无空 sheet、无错误文案 | `04-t31-menu.png`、`05-t31-picker.png`、`06-t31-picker-cancelled.png` |
| T32 再点当前歌不重载 | 搜索页再点正在播放的《千里之外》蒋知意：700ms 截图播放页已开且进度 **0:14 正在播放**（暂停键/时间继续），3200ms 为 **0:17**；未回 0:00/无加载 | `17-t32-search-before-reatap.png`、`18-t32-reatap-700ms.png`、`19-t32-reatap-3200ms.png` |
| T33 预取下一首（shuffle） | 随机模式（左下「随机播放」）《千里之外》蒋知意 seek 到 3:49（剩余 0:15，窗口内）；3:59/4:00/4:02/4:03 → 下一首《千里之外》周婕纶/SFEEL 0:00 菊花 → 0:01 播放。下一首是随机计划下一首（非列表 index+1），切换 1s 内装载（无重新 resolve，由 Engine 测试证明）。墙钟：`21-t33-04.png`（界面 4:03）=22:35:07.941 → `21-t33-05.png`（0:00 菊花）=22:35:08.959 → `21-t33-06.png`（0:01 播放）=22:35:09.995（0:00→0:01 约 1.036s）；`21-t33-07/08/09.png`（0:02/0:03/0:04）=22:35:11.034/12.066/13.100 | `20-t33-seek-near-end.png`、`21-t33-01..16.png`、`t33-contact.png` |
| T29 歌手清洗（r16 部分） | 播放页《千里之外》歌手显示 `周杰伦/费玉清`（无 `//`）；QQ 搜索行仍出现 `周杰伦;费玉清` → `1862f1b6` 扩展数组清洗，r17 复验 | `11-search-results-qianli.png`、`12-t27-player-duet.png` |
| T28 全选在底栏 | 编辑态底栏「已选 0 首 / 全选（描边胶囊，checkmark.circle）/ 删除所选（主按键）」；点全选后已选 680 首、变「取消全选」；toolbar 只有定位+完成（无全选）。**r16 文字换行已修待 r17 复验** | `02-t28-edit-bar.png`、`03-t28-select-all.png` |
| T25 显示更多 | 周杰伦歌手页（1705 首）滚到底「已显示 20 / 1705」+「显示更多」；点后显示「已显示 20 / 1705 · 刚才没取到，点重试」。同端点一次只读探测返回 **HTTP 429 `超过阈值`**（`{"code":429,"msg":"超过阈值"}`；原始记录见 `kuwo-artist-music-429-probe.txt`，仅 1 次 GET，不重试、不再探测）→ 这是限流，按老板红线 403/429/cancelled **不得自动重试**；瞬态（5xx/timeout/offline）自动重试 2 次（3 次尝试）已落码（适配器测试覆盖） | `24-t25-artist-bottom.png`、`25-t25-more-after.png`、`kuwo-artist-music-429-probe.txt` |
| T30 批量删除 | 真机库有 680 首用户下载，**未实际删除**（避免破坏用户数据）；由 CI UI `testEditModeMultiDeleteNeedsConfirm`（确认层立刻关闭 + 删除后退出批量态）与模型进度逻辑覆盖 | 未验（真机删除）；见 residuals |

## r17 复验（`1862f1b6`，2026-12-26 22:53:52 安装 `Installation succeed`，`install-r17.log`）

- 包：`evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa`（6,827,424 B，sha256 `a0a3eac9433253b2ac8e2e8a73dfc7fa5e263e03152da7f0e483edf9b1e50518`，audit 16/16，CI IPA #17 run `51962530683`）。
- **T28 复验（换行已修）**：下载页编辑态 → 已选 0 首时底栏「已选 0 首 / 全选 / 删除所选」；点全选 →「已选 680 首 / **取消全选** / **删除所选**」均单行显示，无换行（`27-t28-r17-edit.png`、`28-t28-r17-selectall.png`）。
- **T29 复验**：搜索「千里之外」结果首行 QQ 显示 `周杰伦/费玉清`（单斜杠），原先 `周杰伦;费玉清` 的重复 QQ 行因数组清洗后同曲归并而消失；无 `//`、`;` 残留（`29-r17-search-open.png`、`30-t29-r17-results.png`）。
- 其余 T26/T27/T31/T32/T33 的 r16 验证截图与代码路径不受 `1862f1b6` 两处改动影响（改动仅 DownloadSupportViews 文本不换行 + ArtistText 数组分隔符）。

## 说明

- T25 复核：`RetryPolicies.artistMoreRetries = 2` 只对瞬态失败生效（`isRetryable`），`429/403` 单独由红线排除；本次真机失败是 Kuwo 限流（HTTP 429），因此不是重试次数能解决，需要老板决定是否放宽红线或改数据源/冷却策略。
- T33 预取解析在 StreamEngine 同时异步落播放缓存；切换直接用预取好的 `ResolvedAudio`（`.load`，不发 `.resolve`）。AVPlayer 装载约 1s（非真 gapless，非目标）。
