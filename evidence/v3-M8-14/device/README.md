# v3-M8-14 · 真机定向验证（最终包 r22 = 2.5.11 (14) `52782929`；r19 候选 `1e533cbd`）

- 设备：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；手机/电脑同一 Wi-Fi。
- **最终包 r22**：`evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，本地 audit 16/16，CI IPA #22 / run `52004058656`）。安装：`qn_sign.py pipeline`（自动发现当前局域网全能签）→ `Installation succeed` 2026-12-27 **04:37:32** → launched（`install-final.log`）。
- **r19 候选**（历史，T34/T35/T37 真机证据来源）：`evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-1e533cb-r19-ios-unsigned.ipa`（6,833,398 B，sha256 `51205e5de612117c08258c28dfb0768da255626065c3c5076f50cb814df81bee`，本地 audit 16/16，CI IPA #19 / run `51988974920`）；安装 2026-12-27 **02:37:50**（`install-r19.log`）。
- 历史包：r20 `382823a1`（03:34:52 安装，`device/final-r20-t36-*`；host/presentingViewController 重试尝试，UI #40 24/2 失败并回退）；r21 `93df9db9`（等临时窗口退场修法，UI #41 24/0；verify #45 G01 红；IPA #21 未下载入 evidence）。
- r19→r22 产品差异（`git diff --name-only 1e533cbd..52782929 -- ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios`）：**仅** `ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift`（新增 `pickerOverlayDismissTimeout`/`pickerOverlayDismissPoll` 常量）与 `ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift`（等 SwiftUI Menu 临时窗口退场）。因此 T34/T35/T37 复用 r19 真机证据（代码路径未变）；T36 在 r22 上重验。
- 驱动：`tools/dev/phone_driver.py`（HID 真点击/截图，lease `m814`）；计时用截图文件墙钟 mtime（录屏/截图不作精确计时）；`tools/dev/phone_tool.py record` 录屏只作过程补充（mp4 的 fps 元数据不可靠，未用于计时）。
- **下载库数据异常（先于本轮，见 `container-state-2026-12-27.txt`）**：打开下载页显示 0 首 / 0 B；`Documents/Download/Music` 为空（mtime 01:19:58），`Data/Downloads.json` payload=[]（born 01:19:58），`Download_backup` 690 个原始文件仍在，本会话未做任何删除/恢复。此事发生在 r18（02:21）/r19（02:37）/r20（03:34）/r22（04:37）安装之前，根因未确定，已列 residual；**不要据此认为 r19/r20/r22 清空了数据，也不要擅自恢复/导入**。

## T34 歌手页「显示更多」10 秒恢复窗口（真机，r19）

- 导航：发现 → 周杰伦（1705 首）→ 滚到底「已显示 20 / 1705」+「显示更多」（`final-t34-06-artist-open.png`、`final-t34-scroll-5.png`）。
- **成功路径**：点「显示更多」→ 新追加 20 首（我落泪情绪零碎 / 千里之外 / 最长的电影 / 以父之名 / 暗号…），滚到底「已显示 40 / 1705」（`final-t34-more-01-0.6s.png`、`final-t34-07-count-after-success.png`、`final-t34-08-bottom-40.png`）。
- **失败窗口（受控离线）**：打开飞行模式（`final-t34-13-app-after-airplane.png`，状态栏飞机标）+ 点击「显示更多」：
  - 0.5 s：页尾**只显示转圈**，无失败文案/重试（`final-t34-offline-01-0.5s.png`，mtime 02:51:30.004）；
  - 8.6 s：仍**只显示转圈**（`final-t34-offline-04-8.6s.png`，mtime 02:51:38.849）；
  - 10.1 s：出现「已显示 40 / 1705 · 刚才没取到，点重试」（`final-t34-offline-05-10.1s.png`，mtime 02:51:40.629）；
  - 13.2 s：保持失败文案+「重试」按钮（`final-t34-offline-07-13.2s.png`）。
  - 即：**点击起 10 s 内（实测约 9.5 s 仍在加载）不出现失败文案/重试；窗口走完才显示**。精确 10 s 边界由 `ArtistDetailModelTests`（注入 sleeper 确定性验证，窗口内保持 `isLoadingMore` 且 `moreFailure` 不出现，窗口结束仍失败才置 `moreFailure`；成功立即收尾）与 `ArtistMoreWindow` 单测钉死。
- **恢复**：关闭飞行模式恢复 Wi-Fi → 点「重试」→ 追加新歌（`final-t34-20-retry-visible.png`、`final-t34-21-after-manual-retry.png`，可见 Mojito 等新行）。
- 失败不会早露（`ArtistDetailModel` 窗口逻辑） + 瞬态重试最多 3 次（`artistMorePolicy` 3s×3 + 2×300ms）+ **403/429/cancelled 永不自动重试**（适配器测试覆盖；429 只发 1 次，但失败文案同样等满 10 s 才显示）。
- r19→r22 该路径代码未变（复用 r19 证据）。

## T35 播放页多歌手选择弹层：全宽贴底 + 不透明度 0.97（真机，r19）

- 选《千里之外 (Live)》金志文/白雪（QQ）打开播放页（`final-t35-01-player-duet.png`）→ 点歌手行「金志文/白雪」→ 弹出选择弹层。
- 视觉：**左右无留白、铺满屏宽；底部与屏幕底边严丝合缝（忽略底部安全区）；只保留顶部 24pt 圆角；底色 `floatingDarkSurface` 0.97，不透明，背景播放页控件被压暗但不再透出**（`final-t35-02-chooser-early.png`、`final-t35-03-chooser-1s.png`、`final-t35-04-chooser-later.png`；对照 r17 旧悬浮卡片 `evidence/v3-M8-13/device/13-t27-chooser.png`）。
- 保留：两行歌手（金志文 844 首 / 白雪 512 首）、52 圆头像、行高 76、点击外部仍可关闭（点遮罩后回播放页，`final-t35-05-chooser-dismissed.png`）。
- G36 R15/T35 静态锚点 + 红例（恢复左右 16/底部 24 或回退 0.86 会红）。
- r19→r22 该路径代码未变（复用 r19 证据）。

## T36 下载 Tab 导入本地音乐：直达系统选择器（真机）

### r22 最终包（`52782929`；菜单退场竞态最终修法，`final-r22-t36-*`）

- 包：`evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2…`，audit 16/16，CI IPA #22），安装 04:37:32 `Installation succeed`。
- 菜单入口：下载页 → 左上角「…」→「导入本地音乐」→ **先等菜单临时窗口退场**（`final-r22-t36-02-menu.png`；`03-picker-from-menu.png` 时 1.1s 截图仍在等；`04-picker-later.png` 2.0s 选择器已弹出）→ **直接弹系统文件选择器**（没有先出现 ImportSheet）。等待上限 `TimeBudget.pickerOverlayDismissTimeout=1.5s`（poll 30ms，无临时窗口零等待）。
- 取消：点选择器右上 X → 回到下载页（空态），无报错、无空 sheet（`final-r22-t36-05-cancel-return.png`）。
- 空态 CTA：点空态「导入本地音乐」→ 同样**直接弹选择器**（`final-r22-t36-06-picker-from-empty.png`）。
- 选中文件后：选 1 个不支持格式的文件 → 点「打开」→ 系统选择器退场完成后才出现 ImportSheet 结果页，显示失败文案（不支持的格式）与已选文件数（`final-r22-t36-07-importsheet-after-select.png`）；页面正常出现、不闪退/不卡住。
- 页内追加选择：结果页「选择文件」→ 再次弹系统选择器（`final-r22-t36-08-append-picker.png`）→ 取消回结果页（`final-r22-t36-09-append-cancelled.png`）→ 关闭回下载页（`final-r22-t36-10-closed.png`）。
- 最终修法：`DocumentPickerLive.pickAudioFiles()` 先等高于 `normal` 层的可见临时窗口消失（`func waitForTransientOverlaysToDismiss() async`，`TimeBudget.pickerOverlayDismissTimeout=1.5s` / `pickerOverlayDismissPoll=30ms`，无临时窗口零等待），再按原路径从 key-window 顶层 VC 宿主 present（保留 0.3s×3 busy 重试与 1s 未挂上检查）。r20 的 host/presentingViewController 重试方案（`382823a1`）在模拟器把空态 CTA 也弄失败且菜单用例丢失连接（UI #40 24/2），已回退；该教训写入 KB-0026。
- CI 闸：UI targeted #42（head `52782929`）= 24 tests / 0 failures / `TEST SUCCEEDED`（DownloadsUITests 11/0，含 `testEmptyDownloadsShowsImportCallToAction` 与 `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`；SystemSurfaceUITests 8/0；SearchFocusUITests 5/0）。
- 历史（r20 `382823a1`，`final-r20-t36-*`）：上述流程在 r20 真机也走过一遍，但 r20 方案在 UI #40 失败（24/2），已被 r21/r22 取代。
- 历史（r19 `1e533cbd`，`final-t36-*`）：菜单/空态直达、取消回页、选中后 ImportSheet、追加选择均通过真机；该竞态在慢模拟器上暴露、真机一次通过但仍是真实时序问题。

### 未验（同一项）

- 真实可用音频的成功导入/进度（当前设备下载库为空、且不愿改动用户数据；由 Core 导入引擎测试与 `DownloadsUITests` 导入用例覆盖；本机没有可用的真实音乐文件可无损试选）。

## T37 酷我搜索歌手分隔符统一为 `/`（真机，r19）

- 搜索「千里之外」（综合：QQ 20·网易 20·酷我 20·酷狗 20），酷我多歌手行都显示**单斜杠 `/`**，无 `\`、无 `∨`、无 `//`：
  - 酷我「千里之外」刘嘉佳/梅小琴（`final-t37-qianli-scroll-1.png` 04:27 行）
  - 酷我「千里之外」雨宗林/杨蔓（`final-t37-qianli-scroll-1.png` 04:22 行）
  - 酷我「千里之外（倾城）」周杰伦/费玉清/许…（`final-t37-qianli-scroll-2.png` 04:15 行）
  - 酷我「千里之外 (Live)」宋祖英/周杰伦（`final-t37-qianli-scroll-4.png` 04:34 行）
  - 酷我「千里之外」周杰伦/费玉清（周杰伦歌手页内，`final-t34-07-count-after-success.png` 04:16 行）
- 搜索「晴天」结果（`final-t37-05-results-qingtian.png` 等）与真实夹具 `kuwo_search.json`（ARTIST=`林俊杰\\\\u0026周杰伦`）由 Core 测试断言：`ArtistTextTests` 2/4 层反斜杠/代理对、`SearchParsingTests` 真实夹具 `artistLine == 林俊杰/周杰伦`。
- 结论：播放页/搜索/歌手页同一清洗入口，酷我双人显示 `/`，与 QQ/网易一致。
- r19→r22 该路径代码未变（复用 r19 证据）。

## 手机收尾状态

- 飞行模式已关闭、Wi-Fi 正常；r19 走查结束时停在周杰伦歌手详情页（`final-t34-21-after-manual-retry.png`）。
- r22 安装后完成 T36 重验，最终停在下载页（`final-r22-t36-10-closed.png`，空态，无遗留系统选择器/弹层）。
- 手机当前安装的包 = **最终包 r22（`52782929`）**，不是 r18/r19/r20/r21。
