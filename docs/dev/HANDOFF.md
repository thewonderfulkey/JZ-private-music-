# HANDOFF · 2.5.10 (13) · M8-13（2026-12-27，最终交付 r17 / 1862f1b6；独立裁判第二轮 PASS，交付收尾完成）

## 0 一句话状态
本轮目标：修复老板 2026-12-26 晚对 2.5.9 之后版本的 9 条反馈（T25–T33）。完成度：**T25–T33 全部落码并验证，开发项 0 未完成**；最终产品代码 `1862f1b6`（r17），最终测试-only head `34071c72`（应用产品树/二进制=r17）；本地 Core **1792/0**、适配器 **37/0**、**33 闸 + 33 考 66/66**、KB **29 张**；CI verify-fast #39/#40/#41 success、UI targeted #36（de729c31，8 类 45 条）43/45（2 失败为导入用例测试脚本，已 test-only 34071c72 改为只验证直达系统选择器）、最终 UI #37（34071c72，DownloadsUITests）**11/0 TEST SUCCEEDED**、IPA #16/#17 success；最终包 **r17**（2.5.10 (13)，6,827,424 B，sha256 `a0a3eac9433253b2ac8e2e8a73dfc7fa5e263e03152da7f0e483edf9b1e50518`，audit 16/16）已安装真机（22:53:52 `Installation succeed`）并复验 T28/T29；独立裁判 **第二轮 PASS（0 MUST_FIX，2026-12-27T01:08:11+08:00）**，第一轮 4 项 docs/evidence MUST_FIX 已闭合。交付收尾：judge 终态文件（round1 FAIL + round2 PASS）、README/HANDOFF/plan/CHANGELOG 与 manifest（judge PASS）已随 docs/evidence-only 收尾提交入库并推送 `origin/fix/m811`；**当前 HEAD 以 `git log -1` 为准**（HEAD 只含 docs/evidence 提交，产品/测试树冻结在 `1862f1b6` / `34071c72`）；最终包 r17 已发 IPA 交付群。

## 1 本轮目标与非目标
- 要做什么：`docs/requirements/2026-12-26-第二轮9项反馈.md` / `docs/dev/v3-M8-13-plan.md` T25–T33：显示更多瞬态自动重试、播放列表即显当前曲、多歌手选择卡旧版、全选移底栏、全仓歌手清洗、删除进度、导入直达系统选择器、同曲复用不重载、预取下一首并在切歌时消费。
- 明确不做：旧线 `ios/`（冻结只读）；下载状态机/存储格式/用户数据；恢复已删入口；真 gapless；重做播放页整体 UI/新增播放模式/倍速/均衡器；**403/429/cancelled 永不自动重试**。

## 2 任务台账（逐项）
- [完成] **T25** 歌手页「显示更多」瞬态自动重试 — `RetryPolicies.artistMoreRetries=2`/`artistMorePolicy`（6s×3、总20s；403/429/cancelled 永不重试），仅 `KuwoDiscoverAdapter.artistSongs` 用；Core `RetryPoliciesTests` + 适配器 `RetryAdaptersTests`（503/timeout 两次后成功、429/403 只 1 次、三次全失败）37/0；真机 r16 点显示更多失败=酷我 HTTP 429「超过阈值」（`device/kuwo-artist-music-429-probe.txt` 单次只读探测，不重试/不再探测）→ 按红线未自动重试，是否放宽红线/改源/冷却待老板决定（residual 已登记）；G36 R13/R14；裁判 PASS。
- [完成] **T26** 播放列表打开即显当前曲 — `QueueSheet` `positioned` + `.opacity(0)` → `scrollTo(current,.center)` → 0.12s 显现（`MotionPolicies.queueSheetRevealDuration`），去掉 `jzOnTransitionCompleted` 定位；G36 R13/R14；真机 r16 15/16（当前第 5 首居中、无先露头部）；UI #36 其余类通过 + 最终 UI #37 11/0；裁判 PASS。
- [完成] **T27** 多歌手选择弹层还原旧版 — `PlayerArtistSheet` 删可见标题/副标题、`ArtistChooserMetrics`（76pt 行高/最多 4 行/16 内边距、高度自适应），`player.artist.chooser.title` 挂卡片容器（`children:.contain`）；G36 R4/R14；真机 r16 12/13（周杰伦/费玉清两行旧版暗色卡）；UI #36 SystemSurface 8/0；裁判 PASS。
- [完成] **T28** 全选移到底栏「删除所选」左侧 — toolbar 删 `selectAllButton`；`DownloadDeleteBar` 全选次级描边胶囊（checkmark.circle/44pt/`downloads.selectAll`）；r16 真机暴露「已选 680 首」时按钮文字换行 → `1862f1b6` 加 `lineLimit(1)+fixedSize`+收窄内边距；真机 r17 27/28 单行；最终 UI #37 11/0；G36 R14；裁判 PASS。
- [完成] **T29** 源歌手字段统一清洗 — 新增唯一 `JZCore/ArtistText.swift`（decode/split(rawJoined:)/sanitize/sanitizedArray）；四平台搜索、发现（酷我/网易/B 站）、歌单导入统一委托；数组拆非 `&` 分隔符、保留 B 站 singer 逗号口径；r16 真机 QQ 行仍有 `周杰伦;费玉清` → `1862f1b6` 扩展数组清洗 → r17 真机 29/30 首行 `周杰伦/费玉清`、重复 QQ 行归并消失；Core 1792/0；G36 R14；KB-0029；裁判 PASS。
- [完成] **T30** 批量删除确认即关 + 进度条 — `DownloadModel` 的 `DownloadDeleteProgress/deleteProgress/isDeleting`，`deleteSelected` 先快照 ids 并推进进度；`DownloadsScreen` 先 `asksDelete=false` 再异步删；底栏 `ProgressView`+「正在删除 x/y」（`downloads.deleteProgress/.text`）；最终 UI #37 `testEditModeMultiDeleteNeedsConfirm` 11/0；**真机未实际删除用户 680 首下载**（避免破坏数据，residual）；裁判 PASS。
- [完成] **T31** 导入本地音乐直达系统文件选择器 — `LocalLibraryModel.pickFiles → @discardableResult FilePickOutcome`；`ImportSheet(autoPick:)` 转场后自动弹选择器；`DownloadsScreen` 用 `ImportSheet(model: library, autoPick: true)`；取消自动 `onClose()`；真机 r16 04/05/06（直达选择器、取消回下载页）；UI #36 两条导入用例为模拟器远程取消回调不可观测（测试脚本问题）→ test-only `34071c72` 改为只验证直达选择器，最终 UI #37 11/0；G36 R14；裁判 PASS。
- [完成] **T32** 再点当前播放歌曲只换队列 — `PlaybackState.canAdoptQueue(for:)`（当前曲+resolved+playing/paused+无失败）+ `.adoptQueue(queue,index:)`；只替换 queue/index、保持 phase/position/duration/resolved/generation，不发 resolve/load/play；失败/未加载仍 `startQueue`；Core `PlaybackReducerTests/QueueStarterShuffleTests/PlaybackEngineTests` 1792/0；真机 r16 17/18/19（700ms 已开页且 0:14→0:17，无回 0:00）；G36 R14；裁判 PASS。
- [完成] **T33** 预取下一首并在切歌时消费 — 窗口 `1...20`；repeatAll 回绕、shuffle 实际随机下一首（`shufflePrefetchPlan`/`wrapSeed`）；advance 用 `startWithPrefetchedAudio` 直接 `.load` 不再 `.resolve`；prefetchReady/Failed 带 token+index+resolving 守卫防串；`PlaybackReducer+Prefetch.swift`（G06 拆分）；Core 1792/0；真机 r16 20/21（随机模式剩余 0:15，4:03→0:00 菊花→0:01 播放，0:00→0:01≈1.036s，随机计划下一首）；AVPlayer 装载仍 ~1s（非真 gapless，residual）；G36 R14；KB-0027；裁判 PASS。
- 历史 T1–T24 均完成（详见 `handoff_tasks` 台账与 `docs/dev/v3-M8-12-plan.md` / `v3-M8-11` 历史），本轮未改动其口径。

## 3 未完成 / 阻塞 / 半成品
无（开发项 0 未完成，交付收尾已完成）。留档的执行顺序（如后续需要复核）：
1. **manifest**：`python evidence/v3-M8-13/scripts/build_manifest.py`（HANDOFF 指纹刷新；`files` 178 个 / 0 空 hash、`criteria` 15/15 ok、`judge` PASS / `judge_history` 含 round1 FAIL + round2 PASS、`pending_fields` 为空）。
2. **提交并推送**：`git add CHANGELOG.md docs/dev/HANDOFF.md docs/dev/v3-M8-13-plan.md evidence/v3-M8-13` → docs/evidence-only commit → `git push origin fix/m811`；校验 `git status --short -- ios-v3` 为空，`git diff --name-only 1862f1b6..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget ios` 为空。
3. **最终包 r17 发 IPA 交付群**（仅此最终包，不发 r16）：`python tools/notify/lark.py --title "v2.5.10 (13) r17 已出包" --file evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa --name "JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa"`。
4. **收尾口径**：9 项结果（8 项通过 + T25 429 红线说明）、最终包 r17 路径/sha、CI/本地/裁判 PASS、residual（T25 429 待拍板；T30 真机未删除；T33 ~1s；旧缓存不回溯）。`handoff_library` 卡片已更新；旧 goal 已 paused（见 §8）。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；**当前 HEAD 以 `git log -1` 为准**（交付收尾为 docs/evidence-only 提交）；**最终产品代码 `1862f1b6`**（r17），**最终测试-only head `34071c72`**（仅 `ios-v3/UITests/DownloadsUITests.swift`）；之后只允许 docs/evidence/judge-only 提交。
- 工作区：收尾提交后 tracked 文件干净（`git status --short -- ios-v3` / `git status --short -- docs evidence CHANGELOG.md` 为空）；仓库里大量与本轮无关的既有未跟踪文件不要 `git add -A`。
- 版本：**2.5.10 / 13**（`ios-v3/App/Version.xcconfig`）。
- 最终包 **r17**：`evidence/v3-M8-13/ipa/JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa`（6,827,424 B，sha256 `a0a3eac9433253b2ac8e2e8a73dfc7fa5e263e03152da7f0e483edf9b1e50518`，主二进制 22,664,240 B `2a1209be…`，audit 16/16，CI IPA #17 run `51962530683`）。
- 中间候选 r16（不作最终包）：`JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa`（6,819,404 B，sha256 `debbf90f…`，audit 16/16，CI IPA #16 run `51959853536`）。
- 手机：USB 在线 iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`；**已装 r17**（2026-12-26 22:53:52 `Installation succeed`，`device/install-r17.log`）；全能签 `http://192.168.2.127:8080`。
- 交接时 goal `goal-4efe861c-f94a-416e-809b-8caf70cb012b` 已 paused（phase=paused, activation=disarmed）；系统将新开会话承接。新会话只做收尾，不恢复该 goal，也不得改产品代码。

## 5 已验证据 / 判据
- 本地：Core **1792/0**（基线 1740→1792，`local/core-tests.log`，WSL Swift 6.0.3）、适配器 **37/0**（基线 31→37，`local/adapter-tests.log` + `adapter-tests-final.log`）、**33 闸+33 考 66/66**（`local/local-gates.log`，167.5s；注意日志时间 22:14，早于 r17，最终 head gates 以 CI 为准）、pbxproj 140 对象 3 target、旧线冻结、KB 29 张（`local/kb-check.log`）；基线 `tools/dev/test_baseline.txt` = 1792 / 37。
- CI：verify-fast #39 run `51959847153`（de729c31）、#40 run `51963524618`（1862f1b6）、#41 run `51972241511`（34071c72）全 success（gates 66/66、logic 1792/0、adapters 37/0）；IPA #16 run `51959853536`、#17 run `51962530683` success；UI #36 run `51959850157`（de729c31，8 类 45 条）= 43/45（2 失败为测试脚本，历史）；最终 UI #37 run `51972235351`（34071c72，DownloadsUITests）= **11/0 TEST SUCCEEDED**（job 日志 `ci/ui-targeted-r17--ui-targeted（受影响子集）.txt`；成功 run 不产 artifact，不要引用不存在的 `ui-targeted-r17--v3-uitest.log`）。
- 包：r17/r16 本地 audit 均 16/16（`ipa/ipa-audit-r17-local.json`、`ipa-audit-r16-local.json`），版本 App/Widget = 2.5.10 (13)。
- 真机：`device/README.md`（r16 22:30:53、r17 22:53:52 均 `Installation succeed`）；关键截图：T26 15/16、T27 12/13、T28 r17 27/28、T29 r17 29/30、T31 04/05/06、T32 17/18/19、T33 20/21/t33-contact；T25 25-t25-more-after + `kuwo-artist-music-429-probe.txt`（HTTP 429「超过阈值」，单次只读、不重试）；T30 真机未删除。
- 独立裁判：**第二轮 PASS（0 MUST_FIX，0 非阻塞建议，2026-12-27T01:08:11+08:00）**，`judge/verdict.json` + `verdict-round2.json` + `judge-m8-13.md` + `judge-m8-13-round2.md`；第一轮 FAIL 4 项（文档占位语、HANDOFF §4、T33 时间映射、HANDOFF §8 goal）已闭合，`verdict-round1.json`/`judge-m8-13-round1.md` 保留；manifest `judge_history` 动态含 round1 FAIL + round2 PASS，`judge` 最终 PASS。
- 证据路径：`evidence/v3-M8-13/README.md`、`manifest.json`（files 含 judge 文件与 HANDOFF 最新指纹，criteria 15/15 ok，judge PASS / judge_history 含 round1 FAIL + round2 PASS）、`scripts/build_manifest.py`、`local/`、`ci/`、`ipa/`、`device/`、`judge/`。

## 5b 本轮 KB（知识库本体）
- 开工查重：`kb.py search` 队列/播放列表/歌手弹层/重试/下载批量/缓存下一首；复用 KB-0024/0025/0022。
- 新增/更新（已入库，`kb.py check` **29 张通过**）：**KB-0027**（预取只规划不消费/shuffle 预取错/token 串歌 → 1...20 + `startWithPrefetchedAudio` + `shufflePrefetchPlan`）、**KB-0028**（重构丢失旧线交互：T32 adoptQueue/T26 先定位后显现/T27 旧版选择卡）、**KB-0029**（多源歌手清洗唯一 `ArtistText` 入口）；更新 **KB-0024**（T25 artistMorePolicy 加档）、**KB-0026**（T28/T30/T31 下载页口径）。T25 429 探测记录已补 `device/kuwo-artist-music-429-probe.txt`；本轮无被推翻旧卡。
- 流程：`docs/knowledge/index.json` 已登记；G37 通过。收尾的文档/版本/提交不新增卡（KB 无新增，理由：纯交付收尾无新口径）。

## 6 允许改 / 未动文件 / 风险
- 允许改（收尾）：仅 `docs/dev/HANDOFF.md`、`docs/dev/v3-M8-13-plan.md`、`CHANGELOG.md`、`evidence/v3-M8-13/**`（含 judge 文件与 manifest）；**产品/测试/gates 冻结**（最终产品 `1862f1b6`，测试-only `34071c72`）。
- 未动：旧线 `ios/`；下载状态机/存储格式/用户数据；已删入口不恢复；403/429/cancelled 永不重试；手机用户 680 首下载未删除。
- 风险与未知（每条给建议）：
  1. **T25 酷我 429**：真机显示更多失败是 HTTP 429 限流（`device/kuwo-artist-music-429-probe.txt` 单次只读确认），按红线不自动重试；瞬态自动重试 2 次已交付。建议保持红线，等老板决定是否放宽/改源/冷却策略（代价：新策略/测试/闸/重出包）。
  2. **T30 真机删除未验**：未在真机删除 680 首用户下载；由最终 UI #37（testEditModeMultiDeleteNeedsConfirm）+ 模型进度逻辑覆盖。建议如需真机验证用隔离测试数据/备份（代价：可恢复环境）。
  3. **T33 非真 gapless**：预取消费后不再 resolve，但 AVPlayer 装载仍 ~1s（0:00 菊花→0:01）。建议本轮接受（需求非目标已声明），后续再评估预装载/缓存文件直读（代价：播放引擎改动）。
  4. **T31 模拟器取消不可观测**：UI 测试只验证直达系统选择器；取消回页由真机 r16/r17 截图覆盖；test-only `34071c72` 已改测试断言（应用二进制不变）。若老板要求模拟器也覆盖取消，需再设计系统选择器交互（代价：CI 时间）。
  5. **T29 历史数据**：旧发现日缓存/已导入歌单中的旧 `//`/`;` 不回溯重写（按日自然过期）；本地库标签/Identity 独立拆分未统一（未在本轮范围）。
  6. **T32 空歌词**：`openPlayer` 在空歌词时仍可能重拉歌词（音频不重载）。建议本轮接受，若后续可感知再改（代价：歌词缓存/去重策略）。
  7. **证据收尾**：manifest 的 HANDOFF 指纹会因 handoff_submit 重写而变化；新会话务必先重跑 `python evidence/v3-M8-13/scripts/build_manifest.py` 再提交；verify-fast/gates 的本地日志早于 r17，最终 head 以 CI #41 为准。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 本轮已交付完毕，无待办；如需复核：读 `evidence/v3-M8-13/manifest.json`、`evidence/v3-M8-13/README.md`、`evidence/v3-M8-13/judge/verdict.json`（PASS，0 MUST_FIX）；确认 `git status --short -- ios-v3` 为空、`git diff 1862f1b6..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget ios` 为空。
2. 若老板对 T25 429 / T30 / T33 等 residual 有新指示，另起需求，不在本轮擅自改红线或改产品代码。
3. 若只需查看最终结论：见 §3.4 与最终回复（9 项 + r17 包 + CI/本地/裁判 + residual）。

## 8 旧会话 goal 状态
- 本会话 goal：`goal-4efe861c-f94a-416e-809b-8caf70cb012b`，已在收尾时 `pause` 并确认 `phase=paused`、`activation=disarmed`；自动交接由系统暂停旧会话，不再自动续跑。新会话只承接交付收尾，不恢复旧 goal、不新建开发 goal（如确需可自行决定，但不得改产品代码）。
