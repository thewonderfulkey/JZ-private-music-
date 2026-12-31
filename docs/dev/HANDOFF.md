# HANDOFF · M8-24 收藏页底部抖动 + 纯音乐歌词空态去图标（2026-12-31 12:34，产品提交 `7201877f`）

## 0 一句话状态

本轮目标：T96 收藏页底部抖动 + T97 纯音乐歌词空态去图标。**已完成并交付 r44 = 2.5.24 (31)**：代码/测试/闸/版本已在 `7201877f`；T97 真机取证完成并归档；证据包、双裁判（证据 PASS / 功能 PASS，must_fix 均为空）、GitHub Release v2.5.24（id `504902624`）均已落；本地 gates 66/66、Core 1,964/0、KB 52；CI verify-fast #101 success、ipa #44 success、ui-targeted #97 success（25 tests / 0 failures）。**台账仅剩 T78 [doing]**（锁屏/来电打断/耳机蓝牙路由缺硬件，用户 17:29 选先保留等有条件再验）；本轮 docs+evidence 收尾提交随后 push `main` 与 `fix/m811`。

## 1 本轮目标与非目标

- 目标：① T96 我的收藏划到底部一直抖动（与其他 tab 不一致）→ 定位根因、修复、真机验证；② T97 纯音乐歌词空态去掉留言框图标，只留文字「该歌曲为纯音乐，没有歌词」；③ 交付 2.5.24 (31) 最终包 + Release + 双裁判 + KB。
- 非目标：不改纯音乐判定口径/文案；不改收藏页 U52 滚动位置记忆；不改 Discover 列表的 `.refreshable`/bounce；不动播放/下载/搜索链路；T78 硬件项继续等条件。

## 2 任务台账（逐项）

- [done] **T96** 收藏页底部抖动 — 根因（录屏逐帧 + 历史查重）：收藏 5 首与视口几乎同高（内容约 347pt、视口约 386pt；r44 实测约 6pt 可滚），修复前上划/按住底部仍会橡皮筋回弹；`HeaderScrollCollapseObserver` 把回弹位移当滚动进度 → 头部高度与回弹偏移互相驱动（录屏：标题 84/85px 稳定、搜索框 339↔345px、第一行 382↔395px）。改：`DownloadHeaderScrollPolicy.clampedOffset` 把偏移夹回 `[0, max(0, 内容+上下 inset−容器)]`（装得下恒 0、可滚动时忽略两端回弹）+ 共享观察器改用；`FavoritesScreen` 加 `.scrollBounceBehavior(.basedOnSize)`（覆盖真正装得下的短内容；本例 6pt 可滚由 `clampedOffset` 切断反馈）。验证：Core +2 单测；G36 锚点/红例；r44 首划一次滚到底（约 6pt、头部轻收 3.3pt），稳定段 345 帧（frame 150..494）搜索框/第二行位移 0；底部再上划 0、下划正常回顶；下载页 681 首共享观察器回归（top/collapsed/backtop）。证据：`evidence/v3-M8-24/device/r44-favorites/`、`settled-measurements.json`、`t96-downloads-*.png`、`measurements.json`、`user-recording-12-31_100257_4033224402.mov`。
- [done] **T97** 纯音乐歌词空态去图标 — `LyricsPane.placeholder` 加 `showsIcon`（默认 true，普通无词/失败不变）；纯音乐统一走 `instrumentalPlaceholder()`（`showsRetry: false, showsIcon: false`）。G36 锚点+红例。r44 真机：搜「溺火 特污兔」→ QQ《溺火（纯音乐）》→ 歌词页只有「该歌曲为纯音乐，没有歌词」、无留言框图标、无重试（`device/t97-r44-pure-lyrics.png`）；普通无词《甲乙丙丁（巡演现场）》仍显示留言框图标 +「暂无歌词（词源没有收录）」+「重试」（`device/t94-r44-normal-nolyrics.png`）。证据经歌词按钮进入同一 `LyricsPane`，双击封面手势未单独录屏（与双击共用同一 `showsLyrics` 状态/视图；功能裁判判定不阻断）。
- [doing，等硬件] **T78** 歌词错源/错位修复 — 既有落码与 r40 证据；未验锁屏/来电打断/耳机蓝牙路由（缺硬件，不伪造）；用户 17:29 选先保留等有条件再验。
- [done] **T92–T95**（上一轮已交付 r42 = 2.5.23 (30)、Release v2.5.23、提交 4ec966bd；详见 `evidence/v3-M8-23/final/`）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T78（唯一未完成）**：硬件条件项，不阻塞本轮 T96/T97 交付；手机虽 USB 在线，但锁屏需机主解锁、来电/系统音频打断无第二路真实系统音频、耳机/蓝牙路由无硬件。不要伪造或把未验写成已验。用户已明确选择先保留。
2. 无其他半成品；T96/T97 的证据/裁判/Release 已完成。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；产品提交 `7201877f`（已 push origin/fix/m811 与 origin/main）；本轮 docs+evidence 收尾提交（`[skip ci]`）随后 push `main` 与 `fix/m811`。**勿 `git add -A`**（工作区有大量历史未跟踪临时目录/证据）。
- 版本：`ios-v3/App/Version.xcconfig` = 2.5.24 / 31。最终包 r44：`evidence/v3-M8-24/ipa/JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa`，7,446,775 B，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`，audit 16/16；已签名安装 11:09:21（`evidence/v3-M8-24/device/install-r44.log`）。
- Release：GitHub **v2.5.24**（id `504902624`，target `7201877f`，仅 r44 IPA 一个资产，大小/sha 已核对；`evidence/v3-M8-24/delivery/github-release.json`）。
- 设备：iPhone 15 / iOS 27.2.1 / USB 在线；已装 r44；Favorites 5 条；SearchHistory 已还原（备份/回读 SHA-256 一致：`3DC076157172A6E01045308C1766994C2CF3D0919540230A41E5742CF7E54E3F`）。

## 5 已验证据 / 判据

- 本地（`7201877f`）：gates **66/66**（33 闸+33 考，586.3s，`evidence/v3-M8-24/local/gates.log`）；Core/Domain **1,964/0**（`local/core-tests.log`）；KB **52**（`kb.py check` 通过）；基线 `min_tests=1964`。
- CI（head `7201877f`）：verify-fast **#101**（run 52888089936）success（gates 66/66、logic 1,964/0、adapters 53/0）；ipa **#44**（run 52888089923）success；ui-targeted **#97**（run 52889881395，scope=FavoritesUITests PlayerUITests DiscoverUITests）success（25 tests / 0 failures：Discover 15、Favorites 4、Player 6；ALL #96 已取消，run 52888089930）。
- 真机 r44：T96 稳定段 345 帧位移 0（`device/r44-favorites/settled-measurements.json`）；下载页长列表头部收缩/回顶回归（`t96-downloads-*.png`）；T97 纯音乐无图标无重试、普通无词保留图标+重试（`t97-r44-pure-lyrics.png`、`t94-r44-normal-nolyrics.png`）。
- 独立裁判：**证据对账 PASS**（`evidence/v3-M8-24/judge/verdict-evidence.json`）、**功能裁判 PASS**（`verdict-functional.json`），must_fix 均为空。
- 证据包：`evidence/v3-M8-24/manifest.json`（含全部文件哈希、CI、IPA/audit、设备、Release、裁判）。

## 5b 本轮 KB

- 开工查：`kb.py search 抖动/收缩/纯音乐` → KB-0042/0024/0047、KB-0034、KB-0035、KB-0050。
- **KB 本轮：新增 KB-0052（短列表回弹 + 头部收缩反馈抖动，含逐帧取证/无效尝试/闸）、追加 KB-0050（T97 纯音乐空态去图标口径）**；`kb.py check` 52 张通过（已提交 `7201877f`）。

## 6 允许改 / 未动文件 / 风险

- 允许改：T96/T97 相关 `DownloadHeaderScrollPolicy.swift`、`HeaderScrollCollapse.swift`、`FavoritesScreen.swift`、`LyricsPane.swift`、对应测试/基线/G36 闸与考试、`Version.xcconfig`、CHANGELOG、展示文档、`docs/dev/v3-M8-24-plan.md`、需求文档、KB-0052/KB-0050/index、`evidence/v3-M8-24/`、GitHub Release/main。本会话未再改产品代码（产品修复已在 `7201877f`）；未动：发现/下载/播放/搜索数据链路、旧线 `ios/`、android/desktop、用户 Favorites（5 条保持）。
- 风险与未知（每条附建议）：
  1. T78 硬件项未验（锁屏/来电打断/耳机蓝牙路由）；建议保持 doing，条件具备时按 M8-23 T78 清单补验，不改已交付代码。
  2. T96 首划仍有一次约 6pt 真实滚动（头部轻收 3.3pt），不是持续抖动；README/CHANGELOG/plan 已如实写明；建议不要把它说成「完全不动」。
  3. T96 收藏多到需要滚动时的收藏页未单独录屏；偏移夹紧由 Core 单测覆盖、共享观察器由下载页长列表回归验证；建议后续有空补录。
  4. T97 证据用歌词入口打开同一 `LyricsPane`（双击封面手势未单独录屏）；功能裁判判定不阻断；建议如需完全对齐用户操作可补一次双击录屏。
  5. T90 全库标签预取受 iTunes 429 停批、T91/T95 最初偶发首次加载失败未复现、T76 真实 34 首整批无损升级未真机执行：均如实登记，非本轮引入。
  6. 证据包未入库的 `r44-favorites.rtp`、495 张逐帧 PNG 为可重建中间产物（`frames/` 在 `.tmp_t96/frames-r44-favorites` 保留）；HEVC、量测 JSON、脚本已入库。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读 `docs/dev/HANDOFF.md`、`docs/dev/v3-M8-24-plan.md` 与 `handoff_tasks list`，确认唯一未完成项是 T78；旧会话无 active goal。
2. 不要重做已交付的 T96/T97（r44/2.5.24 已 Release）；有新反馈时按「现在是什么 → 期望是什么 → 怎么算改好」另开记录。
3. T78 只有硬件条件具备时才补验（锁屏需机主解锁、来电打断需真实系统音频、耳机/蓝牙路由需硬件）；无硬件继续保留，不伪造。

## 8 旧会话 goal 状态

- 本会话无 goal；自动交接后旧会话已停，不自动续跑；新会话单一活跃承接。
