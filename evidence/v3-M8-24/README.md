# evidence/v3-M8-24 交付（2026-12-31，2.5.24 (31)，产品提交 `7201877f`）

## 1 本轮任务

- **T96**：我的收藏划到底部时一直在抖动（与其他 tab 不一致）。
- **T97**：纯音乐歌词空态去掉留言框图标，只保留「该歌曲为纯音乐，没有歌词」。

## 2 取证（用户录屏 + 逐帧量测）

- 发布群录屏 `12-31_100257_4033224402.mov.mov`（`om_x100b7c6f33d66cb8b06939b1200bd54`，540×1168@30fps，19.1s，归档 `device/user-recording-12-31_100257_4033224402.mov`）：收藏页 5 首（5 行×约 69pt≈347pt，与列表视口约 386pt 几乎同高；r44 实测约 6pt 可滚动）；逐帧模板匹配（`device/measure_before_user_video.py`）：大标题「我的收藏」y 稳定 84/85px（容器顶不动），搜索框 y 在 339↔345px、第一行 y 在 382↔395px 反复位移；按住底部时 382/383/384px 微抖（15.0–15.6s），松手 1 帧回 395。
- 历史查重（0-B/0-C）：收藏页滚动记忆 U52（`scrollPosition(id:)`）自 2026-12-20 起就在，用户 12-28 仍评价收藏页「很完美」；头部收缩 T54 到 2.5.20（12-28 晚）才移植到收藏页 → **同类变体**（KB-0035 滚动收缩口径遇到短列表）。
- 代码：`HeaderScrollCollapseObserver` 直接喂 `geometry.contentOffset.y + geometry.contentInsets.top` 给 `DownloadHeaderScrollPolicy.progress`；头部在列表上方占布局高度，收缩会改变列表视口高度/回弹状态 → 回弹偏移 ↔ 头部高度反馈（头部可收缩约 121pt ≈ 240pt 行程一半、ease-out 起点斜率 2，环增益≈1）。

## 3 改了什么

- **T96**：`DownloadHeaderScrollPolicy.clampedOffset(_:contentHeight:containerHeight:topInset:bottomInset:)` 把偏移夹回 `[0, max(0, 内容高 + 上下 inset − 容器高)]`（内容装得下恒 0、忽略上下回弹）；`HeaderScrollCollapseObserver` 改用之（所有列表页共享同一观察器/策略）；`FavoritesScreen` 的 `ScrollView` 加 `.scrollBounceBehavior(.basedOnSize)`（真正装得下时不回弹；本例约 6pt 可滚时由 `clampedOffset` 切断回弹→头部反馈，`basedOnSize` 覆盖真正装得下的短内容）。Discover 列表有下拉刷新，不加（避免短列表丢下拉刷新）。
- **T97**：`LyricsPane.placeholder` 加 `showsIcon`（默认 `true`，普通无词/失败不变）；纯音乐分支统一走 `instrumentalPlaceholder()`（`showsRetry: false, showsIcon: false`），只留文字。
- 检查：Core +2 单测（回弹两端夹紧 / 内容装得下恒 0）；G36 锚点 + 红例（收藏页 `basedOnSize`、观察器 `clampedOffset`、纯音乐空态 `showsIcon`）。
- 需求 `docs/requirements/2026-12-31-收藏页底部抖动与纯音乐空态图标.md`；计划 `docs/dev/v3-M8-24-plan.md`；KB-0052 新增 + KB-0050 追加。

## 4 本地 / CI

- 本地（`7201877f`）：gates **66/66**（33 闸 + 33 考试，586.3s，`local/gates.log`）；Core/Domain **1,964 / 0**（`local/core-tests.log`；基线 `min_tests=1964`）；KB **52 张**（`kb.py check` 通过）。
- CI（head `7201877f`）：
  - **verify-fast #101**（run 52888089936）**success**：gates/adapters/logic 全 success（`ci/verify-fast-101-*`、`ci/logs-52888089936/`）。
  - **ipa #44**（run 52888089923）**success** → r44：`ipa/JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa` **7,446,775 B**，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`，`ipa/audit-ipa-r44.json` 16/16（`ci/ipa-44-*`、`ci/logs-52888089923/`）。
  - **ui-targeted**：推送触发的 ALL #96 已取消（先例：长跑全量）；定向 **#97**（run 52889881395，scope=FavoritesUITests PlayerUITests DiscoverUITests）**success**：25 tests / 0 failures（Discover 15 / Favorites 4 / Player 6），`TEST SUCCEEDED`，第 1 次运行即通过（`ci/logs-52889881395/`）。
- 真机：见 §5。

## 5 真机（iPhone 15 / iOS 27.2.1）

- r44 已签名安装：11:09:21（`device/install-r44.log`，产品 `7201877f`，2.5.24 / 31）。
- **T96（收藏 5 首）**：`device/r44-favorites/` 保存原始流（`r44-favorites.hevc`、`.rtp` 原始流不入库）、before/after 截图、`measurements.json` 与 `settled-measurements.json`。首划仍会把本就略超出视口的内容滚到底一次（约 6pt 行程、头部轻收 3.3pt），之后不再来回抖动；拖动后稳定段 **345 帧（frame 150..494）搜索框 / 第二行位移均为 0**（`settled-measurements.json`）；截图实测：底部再上划位移 0/0、下划回顶 +10/+29px（`r44-drag-bottom-state.png` / `r44-drag-up-at-bottom.png` / `r44-drag-down-back-top.png`）。逐帧 PNG（495 张，约 420MB）为可重建中间产物，未入库；原始 HEVC、量测 JSON 与脚本已留。
- **T96 相邻回归（共享观察器）**：下载页 681 首长列表滚动后头部收起为紧凑条（`t96-downloads-collapsed-r44.png`），回顶恢复展开（`t96-downloads-backtop-r44.png`；顶部 `t96-downloads-top-r44.png`）。
- **T97（纯音乐）**：搜「溺火 特污兔」→ 打开 QQ《溺火（纯音乐）》→ 歌词页只显示「该歌曲为纯音乐，没有歌词」，**无留言框图标、无重试按钮**（`device/t97-r44-pure-lyrics.png`）。
- **T97 回归（普通无词）**：搜「甲乙丙丁 王俊凯」→ 打开酷狗现场录音行 → 歌词页仍显示留言框图标 +「暂无歌词（词源没有收录）」+「重试」（`device/t94-r44-normal-nolyrics.png`）。
- 设备收尾：SearchHistory 已还原为注入前内容（备份/回读 SHA-256 均为 `3DC076157172A6E01045308C1766994C2CF3D0919540230A41E5742CF7E54E3F`）；Favorites 5 条未改。

## 6 KB 判定

- **KB 本轮：新增 KB-0052（短列表回弹 + 头部收缩反馈抖动）、追加 KB-0050（纯音乐空态去图标，T97）**；`kb.py check` 52 张通过。

## 7 双裁判

- **证据对账裁判：PASS**（`judge/verdict-evidence.json`，must_fix=[]；文件哈希、IPA/audit/CI/Release/时间链/文档全部核对通过）。
- **功能裁判：PASS**（`judge/verdict-functional.json`，must_fix=[]；T96/T97 用户路径、根因/修法、相邻回归与残留均已核对）。

## 8 残余 / 说明

- T78：核心修复/验证（歌词错源/错位、坏词质量闸、本地 FLAC seek）已在 M8-23 r40 完成；锁屏/来电打断/耳机蓝牙路由缺硬件未验，不伪造。2026-12-31 老板指示不必要则清出台账，按新汇报门（KB-0053）收口 done；未验事实保留在 M8-23 证据/CHANGELOG，不再作为 M8-24 未完项。
- T96：收藏 5 首路径已验；收藏多到需要滚动时的收藏页未单独录屏，偏移夹紧由 Core 单测覆盖，共享观察器由下载页长列表回归验证。
- Discover 列表（有下拉刷新）未加 `.scrollBounceBehavior(.basedOnSize)`；其头部收缩已由 `clampedOffset` 忽略回弹。
- 收藏页滚动位置记忆（U52 `scrollPosition(id:)`）未改：内容装得下时不产生位移，不是本问题根因。
- 纯音乐判定与文案不变；普通无词/失败仍显示图标、原因与重试。T97 证据经歌词按钮进入同一 `LyricsPane`，双击封面手势未单独录屏（`CoverPane` 双击与歌词按钮共用同一 `showsLyrics` 状态/视图）；功能裁判判定不阻断。
- 历史既有残留：T90 全库标签预取受 iTunes 429 停批限制；T91/T95 用户最初偶发首次加载失败未复现；T76 真实 34 首整批无损升级未在真机执行。

## 9 发布

- GitHub Release **v2.5.24**（release id `504902624`）：https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.24 ，仅 r44 IPA 一个资产（7,446,775 B，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`），target `7201877fe551a299f3cf291078465f896d1dccb0`；记录见 `delivery/github-release.json`。
