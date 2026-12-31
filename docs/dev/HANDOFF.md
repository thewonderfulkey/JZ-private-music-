# HANDOFF · M8-24 收藏页底部抖动 + 纯音乐歌词空态去图标（2026-12-31 12:49，产品提交 `7201877f`）

## 0 一句话状态

本轮目标：T96 收藏页底部抖动 + T97 纯音乐歌词空态去图标。**已完成并交付 r44 = 2.5.24 (31)**：代码/测试/闸/版本已在 `7201877f`；证据包、双裁判（证据 PASS / 功能 PASS，must_fix 均为空）、GitHub Release v2.5.24（id `504902624`）均已落；本地 gates 66/66、Core 1,964/0、KB 54；CI verify-fast #101 success、ipa #44 success、ui-targeted #97 success（25 tests / 0 failures）。**2026-12-31 12:45 起的规则收尾**：新增 KB-0053（汇报门：风险只在必须处理时展示，先入台账进入迭代）与 KB-0054（敢否定门：用户的一切指令/话语/方案/建议都可被质疑，说明担忧/原因/后续建议）；全局/项目 AGENTS、skills、HANDOFF 模板同步；**T78 按老板指示收口 done，台账清零（0 未完成）**。

## 1 本轮目标与非目标

- 目标：① T96 我的收藏划到底部一直抖动（与其他 tab 不一致）→ 定位根因、修复、真机验证；② T97 纯音乐歌词空态去掉留言框图标，只留文字「该歌曲为纯音乐，没有歌词」；③ 交付 2.5.24 (31) 最终包 + Release + 双裁判 + KB；④ 汇报门 + 敢否定门入规则/知识库；⑤ T78 台账收口。
- 非目标：不改纯音乐判定口径/文案；不改收藏页 U52 滚动位置记忆；不改 Discover 列表的 `.refreshable`/bounce；不动播放/下载/搜索链路。

## 2 任务台账（逐项）

- [done] **T96** 收藏页底部抖动 — 根因（录屏逐帧 + 历史查重）：收藏 5 首与视口几乎同高（内容约 347pt、视口约 386pt；r44 实测约 6pt 可滚），修复前上划/按住底部仍会橡皮筋回弹；`HeaderScrollCollapseObserver` 把回弹位移当滚动进度 → 头部高度与回弹偏移互相驱动。改：`DownloadHeaderScrollPolicy.clampedOffset` + 共享观察器；`FavoritesScreen` 加 `.scrollBounceBehavior(.basedOnSize)`。r44：首划一次滚到底（约 6pt、头部轻收 3.3pt），稳定段 345 帧位移 0；下载页长列表回归正常。
- [done] **T97** 纯音乐歌词空态去图标 — `LyricsPane.placeholder(showsIcon:)` + `instrumentalPlaceholder()`；G36 锚点/红例；r44 纯音乐无图标无重试，普通无词保留图标+重试。
- [done，收口] **T78** 歌词错源/错位修复 — 核心问题（歌词错源/错位、坏词质量闸、本地 FLAC seek）已在 `5cb67bf9`/r40 落码并真机验证；剩余锁屏/来电打断/耳机蓝牙路由为缺硬件、无已知缺陷的验证缺口，不伪造。**2026-12-31 老板指示不必要则清出台账**，按 KB-0053 收口 done；未验事实保留在 `evidence/v3-M8-23/t78-seek/`、CHANGELOG v2.5.23 与 M8-23 文档，不宣称已验。
- [done] **T98** 汇报门收窄 + 入 KB + T78 台账收口 — AGENTS §0-F、全局 AGENTS、skills 同步；KB-0053；T78 done。
- [done] **T99** 敢否定门 — AGENTS §0-G、全局 AGENTS、skill 同步；KB-0054；允许对用户的一切指令/话语/方案/建议提出异议，说明担忧、原因与后续建议。
- [done] **T92–T95**（上一轮已交付 r42 = 2.5.23 (30)、Release v2.5.23、提交 4ec966bd；详见 `evidence/v3-M8-23/final/`）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **无未完成项（台账 0 未完成）**。T78 已收口；其锁屏/来电/耳机蓝牙路由未验事实保留在 M8-23 证据/CHANGELOG，不重开台账，除非老板新要求或硬件条件具备后要验。
2. 无半成品；T96/T97 证据/裁判/Release/规则收尾均已完成。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；产品提交 `7201877f`（已 push origin/fix/m811 与 origin/main）；M8-24 证据收尾 `1417c19b`（已 push main/fix/m811）；本轮规则/T78 收口 docs 提交随后 push `main` 与 `fix/m811`。**勿 `git add -A`**（工作区有大量历史未跟踪临时目录/证据）。
- 版本：`ios-v3/App/Version.xcconfig` = 2.5.24 / 31。最终包 r44：`evidence/v3-M8-24/ipa/JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa`，7,446,775 B，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`，audit 16/16；已签名安装 11:09:21。
- Release：GitHub **v2.5.24**（id `504902624`，target `7201877f`，仅 r44 IPA 一个资产，大小/sha 已核对；`evidence/v3-M8-24/delivery/github-release.json`）。
- 设备：iPhone 15 / iOS 27.2.1 / USB 在线；已装 r44；Favorites 5 条；SearchHistory 已还原（备份/回读 SHA-256 一致：`3DC076157172A6E01045308C1766994C2CF3D0919540230A41E5742CF7E54E3F`）。

## 5 已验证据 / 判据

- 本地（`7201877f`）：gates **66/66**（33 闸+33 考，586.3s，`evidence/v3-M8-24/local/gates.log`）；Core/Domain **1,964/0**（`local/core-tests.log`）；KB **54**（`kb.py check` 通过）；基线 `min_tests=1964`。
- CI（head `7201877f`）：verify-fast **#101**（run 52888089936）success（gates 66/66、logic 1,964/0、adapters 53/0）；ipa **#44**（run 52888089923）success；ui-targeted **#97**（run 52889881395，scope=FavoritesUITests PlayerUITests DiscoverUITests）success（25 tests / 0 failures：Discover 15、Favorites 4、Player 6；ALL #96 已取消，run 52888089930）。
- 真机 r44：T96 稳定段 345 帧位移 0（`device/r44-favorites/settled-measurements.json`）；下载页长列表头部收缩/回顶回归；T97 纯音乐无图标无重试、普通无词保留图标+重试。
- 独立裁判：**证据对账 PASS**（`evidence/v3-M8-24/judge/verdict-evidence.json`）、**功能裁判 PASS**（`verdict-functional.json`），must_fix 均为空。
- 证据包：`evidence/v3-M8-24/manifest.json`（含全部文件哈希、CI、IPA/audit、设备、Release、裁判）。

## 5b 本轮 KB

- M8-24：新增 KB-0052（短列表回弹 + 头部收缩反馈抖动，已补 6pt 实测口径）、追加 KB-0050（T97 纯音乐空态去图标）。
- 2026-12-31 规则收尾：新增 **KB-0053（汇报门）**、**KB-0054（敢否定门）**；`kb.py check` **54 张**通过。

## 6 允许改 / 未动文件 / 风险

- 允许改：本轮产品修复（已在 `7201877f`）、M8-24 文档/证据/Release、汇报规则文件（全局 AGENTS、项目 AGENTS §0-F/§0-G、skills、HANDOFF 模板、KB-0053/KB-0054/KB-0052/index）。本会话未再改产品代码；未动：发现/下载/播放/搜索数据链路、旧线 `ios/`、android/desktop、用户 Favorites（5 条保持）。
- **必须处理的风险：无**（按 KB-0053：已接受/缺硬件/已知未验项保留在 M8-23/M8-24 文档与 CHANGELOG，不在每次结尾刷屏）。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读 `docs/dev/HANDOFF.md`、`docs/dev/v3-M8-24-plan.md` 与 `handoff_tasks list`，确认台账 0 未完成、旧会话无 active goal。
2. 不要重做已交付的 T96/T97（r44/2.5.24 已 Release）；有新反馈按「现在是什么 → 期望是什么 → 怎么算改好」另开记录。
3. 按 AGENTS §0-F/§0-G 与 KB-0053/KB-0054：默认「结论 + 依据」；风险只在必须处理时展示并先入台账；用户的一切指令/话语/方案/建议不妥都可以否定/质疑，说明担忧、原因与后续建议。

## 8 旧会话 goal 状态

- 本会话无 goal；自动交接后旧会话已停，不自动续跑；新会话单一活跃承接。
