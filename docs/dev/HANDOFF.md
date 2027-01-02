# HANDOFF · v3-M8-25 → v3-M8-26（2027-01-02 10:5x，branch fix/m811）

## 0 一句话状态
**M8-25 交付已基本收口**：产品 `1df36063` / 版本 2.5.27 (34)，r71 候选包已出（10,754,376 B，sha256 `3bdeb057…77e4bfbf`，audit 17/17）并发飞书交付群，老板录屏核对通过；**GitHub Release v2.5.27 已创建**（id `507147777`，唯一资产 r71 IPA）；`fix/m811` 与 `main` 已推到 `576b046b` 之后再提交。双裁判：round1 功能 PASS / 证据 FAIL（5 条已修）；round2 功能 PASS / 证据 FAIL（5 条文档/证据同步项已修，待 round3 复核后落最终 verdict 并重建 manifest）；round2/round1 判决归档在 `evidence/v3-M8-25/judge/`。**T123（下载 tab 延迟）根因（假设 + 旧版同型实测证据，待 v3 681 行测量确认）**：v3 重写了下载页但丢失旧版「首屏只建少数行 + 分页/触底加载」能力（旧 v2.4.53 真机实测 80 行 t0→t1=507–813ms），v3 把 681 行全进 List 首帧、每行带 `contextMenu`/`swipeActions`/`.id`；老板猜测方向成立。老板已选定口径：**旧版原样（首屏 8 → 自动分块补到 80 → 滑到底 +24）**。已开工：v3-M8-26 计划、JZCore `DownloadListPaging`、DownloadsScreen 窗口渲染/触底加载/懒挂载/去 `.id`、DEBUG demo 大库夹具、单测（进行中）。

## 1 本轮目标与非目标
- 要做什么：M8-25 收尾（判据/证据/双裁判/Release/台账）；**T123 下载 tab 延迟（根因→分页修复→测试/证据/出包）**。
- 明确不做：听歌识曲小卡；T102/T104（取消）；T119/T121（老板确认不是 bug 撤销）；自动续轮；跨 App 悬浮窗/内录；分享链接/二维码/签名；本轮不顺手改 `ShareCopy.cardHint`「纸色卡片」遗留文案（记 plan §6 下轮）。

## 2 任务台账（未完成项逐项，其余 done 见 handoff_tasks）
未完成（M8-25 收口等待 round3 + 台账标 done；T123 doing）：
- [done] **T105–T110、T114、T116–T118、T120、T122**（12 项）：r71 真机录屏核对通过（`evidence/v3-M8-25/device/r71-manual-verification.md`、`device/r71-manual/`），Release v2.5.27 已建（id 507147777），round3 双裁判 PASS → 已标 done。注意：round2 证据裁判的 5 条 must_fix 已修（锁屏截屏 sha256 64 位、HANDOFF 更新与排除说明、device 判据 T118 只写已验分支、README 台账表述、QUICKSTART v2.5.27）；另修了功能裁判 round2 的文档建议（Wi-Fi 恢复 5:45→5:50、5:06 シグナル来源=网易云音乐、4:01 控制中心无进度数字、plan T120/T122 行尾、T122 暂停态未复测标注、证据 README 加 cardHint 遗留说明）并归档 `ci/log-excerpts.md`。
- [doing] **T123** 下载 tab 打开延迟（681 首）— 老板 2027-01-02 原话：「打开 app 后切到下载 tab 会有明显的延迟，我猜测是因为下载 tab 歌曲太多，因此你是否可以查明原因，如果是的话是否可以用旧版本的方法，一次加载 8 首，划到底部的时候再加载一次」。
  - **根因（只读调查 + 旧版实测证据）**：v3 `DownloadsScreen` 把 `model.sections` 的 681 行一次性交给 `List`（`ForEach(section.items)`），每行带 `.contextMenu`（DownloadsScreen.swift:298-300）、`DownloadRow` 内 `swipeActions`（DownloadRow.swift:74-78）、显式 `.id(item.id.rawValue)`（DownloadsScreen.swift:306）；旧版 v2.4.53（commit `41b90e20`，2026-11-21）真机 perf 日志证明同型延迟在「页面插入 + 首屏行构建」（80 行 t0→t1=507–813ms、maxGap 676–952ms，rows=80、file=0、art=5），修法=首屏 8 行 + 每拍 +4 补到 80 + 「继续加载」+24 + swipe/contextMenu 懒挂载 + 去 `.id` + 新 Tab 延迟一拍建页；v3 重写（`22c5d4a8`，M5 片 2）未迁移这些（`git log -S visibleLimit -- ios-v3` 为空），属 KB-0018「旧能力未迁移」。次要因素：`DownloadsScreen.task` 首次进入还会 `model.refreshFilePresence()`（engine.start 已在启动时扫过 681 个文件一次，首次进页再扫一次；回访经 RootShellView.syncTabOnReentry 再扫）；List 仍懒加载 cell，但 681 行行描述 + `.id` 等放大首帧成本。**旧版实际口径**是 8→自动补到 80→+24，不是字面「每次 8 首」；老板字面是「一次 8 首、滑到底再加载」。
  - **下一步（新会话/本轮继续）**：① 先做可复现测量（建议加 DEBUG-only 大库 demo fixture，如 `JZ_DEMO_DOWNLOAD_COUNT=681`，复用 `DemoDownloadServing.seed()`；UI 用例在 macOS 模拟器走 681 条，记录点 Tab→首行可见耗时）。② 在 JZCore 增纯逻辑 `DownloadListPaging`（首屏 8、页步按老板口径 8 或旧版 8→80→+24 二选一必须先确认；建议按老板原话「一次 8 首、触底 +8」或报老板确认；进行中组全显示；showing/total/hasMore 用完整筛选总数；搜索变化重置窗口；播放/全选/定位仍用完整筛选结果）。③ `DownloadsScreen` 用窗口渲染 + 底部「已显示 X / Y 首 + 继续加载」行（自动触底加载需防重入）、保留 List 不换 LazyVStack、定位前先扩窗到目标再 scrollTo、复用现有 HeaderScrollCollapseObserver。④ 视测量结果再决定是否做懒挂载 contextMenu/swipeActions、去掉行级 `.id`（需保留左滑/长按可用并有 UI 用例）、首访延迟一拍建页、减少重复 `refreshFilePresence`（结构改法，不做临时定时器）。⑤ 单测（JZCore，WSL：`PATH=/home/zhou/swift/usr/bin:$PATH swift test --package-path ios-v3/Packages/JZCoreKit`）+ UI 用例（681 fixture：首屏显示窗口数、触底加载、搜索/全选/定位/头部回归）+ G36 或新闸锚点/红例 + 基线更新 + KB 新增（下载 Tab 首屏分页/旧能力未迁移）+ 版本 2.5.28 (35) + 证据 `evidence/v3-M8-26/` + 新包 r72 + 双裁判 + Release。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **先收 M8-25**：确认 `judge/verdict-evidence.json`、`verdict-functional.json` 是否已由 round3 写入；若已 PASS 则 `python evidence/v3-M8-25/scripts/build_manifest.py` 重建（把 verdict 纳入）→ 只提交 manifest → push `fix/m811` 与 `main`；`handoff_tasks` 把 T105–T110/T114/T116–T118/T120/T122 标 done（note 写 r71 录屏 + Release v2.5.27 + 双裁判 PASS）。若 round3 未做，用两个全新只读 subagent 复核（prompt 参考上一轮 `evidence/v3-M8-25/judge/verdict-*-round2.json` + `tools/dev/judge-v3.md`）。
2. **然后做 T123**（见 §2）；不确定「每页 8 还是旧版 8→80→24」时按 0-G 先向老板说结论/建议（老板原话是 8 首+触底加载，建议照原话做「首屏 8、触底 +8」，并说明旧版实际会自动补到 80）。
3. 每做一项更新台账/KB/证据；上下文 >65% 会自动交接。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；HEAD 见 `git log -1`（最近提交：Release 回填、CHANGELOG CRLF 恢复、manifest 重建、round2 判决/文档修正提交）。`main` 已与 `fix/m811` 同步（需在 round3 后再次 push）。
- 版本 **2.5.27 (34)**（`ios-v3/App/Version.xcconfig`）；r71 包：`evidence/v3-M8-25/ipa/fast-ipa-1df36063/out/JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`（10,754,376 B，sha256 `3bdeb057…77e4bfbf`，audit 17/17）；Release v2.5.27 id 507147777（`evidence/v3-M8-25/delivery/github-release.json`）。
- 手机离线在老板手里；r71 已由老板录屏核对（09:48–09:49）；未做新包 r72。
- 工作区：M8-25 的 round2/round3 修正与判决已提交（tracked 干净）；T123（v3-M8-26）的代码改动见 `git status`。

## 5 已验证据 / 判据
- CI：verify-fast **121**（run 53171831836，head 7d007fbb）success（gates/adapters success，logic **2019/0**）；fast-ipa **71**（run 53171584569，head 1df36063）success → r71 audit 17/17；ui-targeted **108**（run 53171590617，head 1df36063）19/21 + **109** 重跑（run 53177096257，head fd456d6b）2/0。
- 本地：gates 66/66（`local/gates-t120-t122.log`）、kb 61 张（`local/kb-check.log`）、pbxproj 通过；`tools/dev/test_baseline.txt` min_tests=2019。
- 真机：r71 录屏 470s + 锁屏截屏逐帧核对（`device/r71-manual-verification.md`，24 帧 `device/r71-manual/`；录屏原件只在 `.tmp-m826/lark/r49f/`，sha256 `bbdc2c8d…`；锁屏原件 sha256 `efa00653004662967106e25cdd2cbae70b69397434cf37a01ee8c9e644484bae`）。
- 双裁判：round1 证据 FAIL（5 条已修）/ 功能 PASS；round2 证据 FAIL（5 条已修）/ 功能 PASS；**round3 证据 PASS / 功能 PASS**（`judge/verdict-evidence.json`、`judge/verdict-functional.json`，历史 round1/2 在 `judge/*-round*.json`）。
- 台账：未完成 13 项 = 12 项 M8-25 收口（待 round3 PASS → done）+ T123。

## 6 允许改 / 未动文件 / 风险
- 允许改（M8-25 收尾）：docs/evidence/KB/工具（manifest、Release 记录、HANDOFF/plan/CHANGELOG/README）。**不改 `ios-v3/` 产品代码（保持 r71 指纹）**。
- 允许改（T123）：下载页加载/渲染层（`DownloadsScreen`/`DownloadModel`/`JZCore DownloadQueries` + 对应测试/闸）；不改下载主流程、记录/文件语义、组序与展示口径（不加特判、不新建第二套排序/分组）；旧线 `ios/` 只读。
- 必须处理的风险（已入台账）：**T123 下载 tab 打开延迟**（根因已查，待修复验证）。
- 备注：`ShareCopy.cardHint`「纸色卡片」文案遗留（plan §6，下轮改）；T122 暂停态 seek/锁屏拖动未真机复测（单测覆盖）；T78/T76/T90 历史缺口保留。

## 7 新会话第一件事（≤3 条）
1. 看 `evidence/v3-M8-25/judge/` 与 `git log -3`：若 round3 PASS 且 verdict-evidence.json/verdict-functional.json 已写入 → 重建 manifest → 提交 → push main → 台账 12 项标 done。
2. 做 T123：按 §2 的根因与下一步落码（分页策略在 JZCore + 下载页窗口渲染 + 触底加载 + 测试/闸/KB/新包）。
3. 上下文 >65% 时按 §13 再次交接。

## 8 旧会话 goal 状态
- 上一会话 goal `goal-bd8d9dfd-a4f9-46e8-9fba-20551e81d468` 已 paused；本会话未新建 goal；无并行活跃会话。
