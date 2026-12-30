# HANDOFF · M8-23：T89/T90/T91 标签只读全自动 + 后台预取缓存 + 加载失败兜底（2026-12-30，产品/CI head `2b1692aa` / r54；文档证据收尾见本次提交）

## 0 一句话状态

本轮目标：完成上一轮交接的 **T89 / T90 / T91**。完成度：**T89、T90、T91 全部完成并验证**；台账未完成项仅剩 **T78（等硬件条件，老板 17:29 选保留，本轮未动）**。T90 真机验证发现并修复了 `DownloadEngine` 启动并发 `items()` 返回空列表（**KB-0049**），r54 已验证后台标签预取覆盖下载库；T90 在 `done=131` 时因 iTunes HTTP 429 按口径停整批（残留见 §3/§6）。T91 原「点击重试」现场在 r52/r53/r54 均未复现，已按已知结构收口（标签单队列 + 解析空闲让路 + autoNext 瞬态重试）。未 bump 版本/CHANGELOG/Release（延续 M8-23 中间轮，仍 2.5.22 (29)，r54 为候选包）。

## 1 本轮目标与非目标

- 要做什么：T89 标签去手动编辑（只读、旧手改迁移回自动）；T90 标签后台预取缓存（本地库、播放直接读、受控逐首、403/429 立即停）；T91 偶发加载失败/点击重试复现诊断并结构收口。
- 明确不做：固定内置静态标签表、手动编辑/锁定、付费分类/猜标签/写回音频、第二套标签库/网络引擎；T78 硬件项（无硬件不伪造）；T80 需求外两项；发布/版本/CHANGELOG/Release/发群（本轮未做）；旧线 `ios/`、歌词/封面/下载/搜索主体（除 `PlaybackEngine` resolve 闸/重试与 `DownloadEngine` KB-0049 修复）。

## 2 任务台账（逐项，不得省略）

- **[完成] T89 播放页标签去手动编辑（只读、全自动；历史手动锁定改回自动）** — 改：删 `GenreSheet.swift`；`CoverPane` 胶囊只读（非 Button，保留 `player.genre`）；`PlayerScreen`/`SourceSheet` 去编辑入口；`GenreStore` 删手动 API、加载迁移丢弃 `locked || source == .user`（诊断 `genre-store:manual-migrated:N`）；`GenreModel` 删手动方法。验：Core 1953/0、adapters 53/0、gates 66/66（CI #97）、ui-targeted #91（`PlayerUITests/testGenreChipAndSourceDetails` 1/0，98.262s）；r53 真机点标签不弹编辑、音源详情无「编辑曲风」；注入 3 条旧 user/locked 记录 → 诊断 `manual-migrated:3`、均变自动、locked 0/user 0。证据 `evidence/v3-M8-23/t89-t91/`、KB-0045。
- **[完成] T90 标签后台预取缓存（内置本地，播放页不再出现可见加载过程）** — 改：`GenrePrefetchEngine` 唯一后台队列（逐首串行/当前曲插队/解析空闲等待/403·429 停批并唤醒等待者/300ms 让出/每 25 首进度）；`GenreLookupOutcome` + 5 适配器 403/429 回报；`GenreStore.cachedGenres/enrichIfNeeded/.auto+externalCheckedAt`；`GenreModel` 先读缓存立即显示 + 后台静默刷新；`AppContainer+Genre` 装配 `LibraryGenreTargetSource`（收藏+最近+已完成下载）+ 启动触发 + `waitForResolveIdle` 闸；`DownloadEngine` 启动并发等待修复（KB-0049）。验：Core 1953/0、adapters 53/0、gates 66/66、verify-fast #97、fast-ipa #54、ui #91；r54 真机启动 70s GenreStore 52→105（local 74），首条下载曲自动补 `[流行,日语,2020年代]`；`done=131` 时 iTunes HTTP 429 → `genre-rate-limited` → `genre.prefetch:rate-limited:stopped:done=131`（按设计立即停整批），最终 132 条 locked 0/user 0；Downloads payload hash 前后一致、Favorites 字节一致。证据 `evidence/v3-M8-23/t89-t91/`、KB-0045/0049。
- **[完成] T91 偶发播放加载失败/点击重试** — 改：`PlaybackEngine.waitUntilResolveIdle()`（`resolveBusy`=当前曲或下一首预取 `.resolving`；`publish()` 空闲唤醒；拆 `PlaybackEngine+ResolveIdleGate.swift` 满足 G06）；`shouldRetryResolve` 覆盖 `.autoNext`（1 次 800ms 同曲重试；403/429/离线/取消/身份拒绝不重试；心动接续不变）；标签网络统一进 `GenrePrefetchEngine` 且每次外部查询前等解析空闲。验：r53 连点 8 次、r54 图表队列连点 10 次（1.1s 间隔）均无可见失败页；r54 诊断 11 次 `playback.resolve.ok`（6 playbackCache + 5 网络取流 kugou.xinghai/kuwo.yaohu/kuwo.xinghai/qq.luoyue），`resolve.fail=0/retry=0/stream.nosource=0/playback.failure=0`；单测 `PlaybackEngineTests`（autoNext 重试/429 不重试/解析空闲闸）+ `GenrePrefetchEngineTests`（让路/串行/停批/插队）+ `GenreStoreTests`（限流/迁移/无结果 TTL）。证据 `evidence/v3-M8-23/t89-t91/`、KB-0047。
- **[进行中] T78 歌词错源/错位修复** — 既有落码与 r40 真机证据；未验锁屏/来电打断/耳机蓝牙路由（无硬件条件，不伪造）；本轮未动；老板 17:29 选「先保留，等有条件再验」。
- **[完成，前轮] T76/T77/T79/T80/T81–T88** — 见 plan §17–§22；本轮未动。T76 真实 34 首整批真机验收仍未做（前轮残留）；T80 老板 17:29 已按需求收口。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T78（唯一未完成项）**：等老板提供锁屏/来电打断/蓝牙耳机条件或书面 residual；不要伪造。
2. **T90 残留（非阻塞，按口径）**：全库 681 首未在单次会话补完——`done=131` 时 iTunes HTTP 429，按老板「遇 403/429 立即停整批」口径整批停止（本次运行不再后台查询）。同一 429 曲未写 `externalCheckedAt`，下次启动会在该曲再次触发停止；如老板后续要「跨会话补齐」，建议拍板加「限流冷却 + 跳过该首」策略（本轮未加）。
3. **T91 残留（如实记录）**：用户原「偶发加载不出来/点击重试」现场在 r52/r53/r54 压测均未复现（0 fail/retry/failure）；r54 压测开始时标签预取已因 iTunes 429 停批，**预取网络与网络解析的真并发未在真机上同时发生**，让路由单测覆盖。歌词网络（`LyricsEngine` 切歌即发）仍与解析并发，本轮未动、未证明其造成失败。
4. **UI 全类**：`PlayerUITests` 全类 #90（run `52748016255`，head `a8c934e1`）runner 40+ 分钟未出结果，被 #91 concurrency 取消（非断言失败）；#91（改动测试）绿；#92（`testGenreChipAndSourceDetails` + `testEveryPanelOpens`，head `2b1692aa`，run `52776414287`）**success 2/0**（`testEveryPanelOpens` 241.509s + `testGenreChipAndSourceDetails` 149.169s；`evidence/v3-M8-23/ci/ui-targeted-92/`）。上一轮 #89（SleepUITests）取消（同上）；其余 4 条 PlayerUITests 本轮 UI/逻辑未触及。
5. **本地偶发**：`LosslessUpgradeTests.testStopCancelsTransferAndNeverApplies` 全量跑曾 1 次时序失败（与本次改动无关；`--filter LosslessUpgradeTests` 连跑 5 次全 0 失败，本地复跑全量 1953/0，CI #96/#97 全绿）；本轮未改其代码，若 CI 偶发红可重跑或后续单独做确定性改造。
6. **未收尾**：未 bump 版本/CHANGELOG/Release/发群；正式发布需另走交付门（双裁判等）。本会话未创建 goal。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；产品/CI HEAD `2b1692aa`（已 push）；收尾 docs/evidence/KB 提交在本 HANDOFF 之后、已 push（以 `git log` 最新为准）。未提交：无（本收尾提交后）。
- 版本 `2.5.22 (29)`（未 bump）。候选包 **r54**：`.tmp_art/54/JZ-Music-v2.5.22-2b1692a-r54-ios-unsigned.ipa` **7,435,388 B**，sha256 `6c6144779f2570f6b6bb63961ebb28da2985fe45dd121339b9b85507a45e5d34`，audit 16/16；签名包 `.tmp_t89/signed_r54/JZ 音乐_2.5.22_20261230230505.ipa` 7,639,350 B。历史候选 r53：`.tmp_art/53/...` 7,433,316 B sha256 `fee9d548…`。
- 手机与真机：iPhone 15 / iOS 27.2.1 USB 在线；**r54 已装**（23:05:38）；App 当前暂停在「关于」页（`evidence/v3-M8-23/t89-t91/device/r54-04-final-paused-about.png`）；GenreStore 已后台更新到 132 条（locked 0/user 0），Downloads 681 条 payload 未变、Favorites 未变；`.tmp_t89/` 为本轮临时（备份/截图/诊断/签名包，勿入库勿外发）。手机已交回老板使用，未留占用。

## 5 已验证据 / 判据

- 本地：Core **1953/0**（`evidence/v3-M8-23/t89-t91/local-core.log`；基线 1942→1953，+11）；adapters **53/0**（`local-adapters.log`）；gates **66/66**（run_all 603.0s + CI #96/#97）；kb check **49 张**；`tools/dev/test_baseline.txt` min_tests=1953。
- CI（head `2b1692aa`）：verify-fast **#97 success**（run `52774337195`：gates 66/66 + logic 1953/0 + adapters 53/0）；fast-ipa **#54 success**（run `52774341629` → r54）；head `a8c934e1`：verify-fast **#96 success**（1952/0）、fast-ipa **#53 success**（r53）、ui-targeted **#91 success**（run `52767269172`，`testGenreChipAndSourceDetails` 1/0，98.262s）；ui-targeted **#92 success**（run `52776414287`，head `2b1692aa`，scope `testGenreChipAndSourceDetails + testEveryPanelOpens`，2/0，`testEveryPanelOpens` 241.509s + `testGenreChipAndSourceDetails` 149.169s）；归档 `evidence/v3-M8-23/ci/`。
- 真机：r53（T89 只读/迁移、T91 8 次压测、T90 首版发现 KB-0049）与 r54（T90 覆盖下载库 52→105→132、done=131 遇 iTunes 429 停批、T91 10 次压测 11 resolve.ok / 0 fail）——`evidence/v3-M8-23/t89-t91/README.md`、`device/summary.json` 与截图/诊断/日志。
- 独立裁判：未做（延续 M8-23 中间轮：本地+CI+真机+证据；正式发布需另走双裁判门）。

## 5b 本轮 KB（知识库本体，必填）

- 开工前已查：`python tools/dev/kb.py search 标签` → KB-0043/0045/0047；`重试` → KB-0024/0032/0047；`暂无音源` → KB-0047；CHANGELOG/SESSION-LESSONS/旧线 `ios/` 无同类批量标签预取先例。T91 属 KB-0047 同类变体/残留（非 T46 原样复发）；T90 推翻 KB-0045「不批量抓全库」旧口径（老板 19:29 确认后台预取）。
- **KB 本轮：已更新 KB-0045、KB-0047，新增 KB-0049**（原因：T89/T90 是口径变更+删入口+预取队列/限流防再犯；T91 是同类变体收口与真机补证；KB-0049 是 r53 真机发现的非显然根因——`DownloadEngine.start()` 启动标记提前置位导致并发 `items()` 返回空列表，后台预取漏 681 首下载库）。
- 更新明细：`docs/knowledge/paths/KB-0045-genre-tags-centered-platform-auto.md`（T89/T90 段）、`KB-0047-playback-resolve-no-source-lookup-contention-and-auto-retry.md`（T90/T91 段）、`KB-0049-download-engine-start-reentrancy-empty-items.md`（新卡）；`index.json` 已登记（49 张）。
- 校验：`python tools/dev/kb.py check` 通过。
- 旧卡被推翻：KB-0045 的「不要批量抓全库」被 T90 新口径取代（已在卡内注明）；旧卡未删除。

## 6 允许改 / 未动文件 / 风险

- 允许改：Genre 相关 `JZCoreKit/JZCore`（Policies/Playback）、`JZDomain/Genre`、`JZDomain/Playback`、`JZDomain/Download/DownloadEngine.swift`（KB-0049 真机所需）、`JZMusicAdapters/JZNetwork/Genre`、`JZMusicUI/Features/Player`（GenreModel/CoverPane/PlayerScreen/SourceSheet 删除 GenreSheet）、`App/AppContainer(+Genre)`、`FeatureFactory`、相关测试/UI 测试、docs（requirements/plan/evidence/KB）与 `tools/dev/test_baseline.txt`。
- 未动：旧线 `ios/`/`android/`/`desktop/`；歌词/封面/搜索/下载主体（除上述）；用户下载/收藏数据（payload hash 已验证不变）；版本号/CHANGELOG/Release。
- 风险与未知（每条给建议）：
  1. **T90 全库补齐**：iTunes 429 后按口径整批停（本次 done=131），且下次启动会在同一 429 曲再次停批；建议：若老板要单次尽量补齐，拍板加「限流冷却 + 跳过该首（短 TTL）」策略；代价是可能跨会话仍在 429 后停，但不会卡死在同一首。
  2. **T91 原现场未复现**：本轮按已知争用源 + autoNext 重试收口；建议：老板若再遇到，记录歌名/时间并导出诊断（关于→导出诊断文件），按 KB-0047 继续定位。
  3. **歌词网络并发**：`LyricsEngine` 切歌即发仍与解析并发；建议：后续如再有加载失败证据，评估让歌词查询也走解析空闲让路（本轮未动避免扩面）。
  4. **Lossless 单测偶发时序**：本地全量曾 1 次失败、单跑/CI 绿；建议：后续单独做确定性改造（不阻塞本轮）。
  5. **UI 全类未跑完**：#90 被 runner 容量取消；改动直接相关的 #91/#92 覆盖；建议：如要发正式版走全量 UI/双裁判门。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 本轮无待做代码项（T89/T90/T91 已交付验证，台账仅 T78 等硬件）；读 `docs/dev/v3-M8-23-plan.md` §23 与 `evidence/v3-M8-23/t89-t91/README.md` 确认状态，`git status` 确认干净/push 状态。
2. 如老板提新反馈或要「跨会话补齐标签」：先按 `private-music-dev-loop` 需求确认/拍板（限流冷却策略）再改，按 KB 先查 `KB-0045/0047/0049`。
3. 如要继续 M8-23 正式交付：补齐 T78 硬件条件或书面 residual、决定是否 bump 版本/CHANGELOG/Release/飞书群与双裁判（本轮均未做）。

## 8 旧会话 goal 状态

- 本会话未创建 goal（无 active goal）；交接/收尾无需 pause。
