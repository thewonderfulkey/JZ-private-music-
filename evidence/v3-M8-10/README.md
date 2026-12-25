# v3-M8-10 证据（2026-12-25 · 15 项交互整改 · 最终 2.5.7 (10)）

> 状态：**最终交付 `32ca5b53` / 2.5.7 (10) r7；最终 UI #25 ALL 56 / 56 tests / 0 failures / `TEST SUCCEEDED`；verify-fast #25、IPA #7、audit 16/16、最终包真机定向均通过；独立裁判 PASS（0 MUST_FIX）**。
> 需求：`docs/requirements/2026-12-25-歌单发现歌手搜索交互整改.md`
> 计划/台账：`docs/dev/v3-M8-10-plan.md`
> 分支：`v3/m5-library`；基线 `0a70771f`；最终产品提交 `32ca5b53`；最终包 `JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`。
> CI-Only 祖先：`d3f3481e`（UI runner → `macos-15-intel`）、`4ae77d23`（UI job timeout 120→240 分钟）。
> 旧候选：`d5c01080` / 2.5.7 (9) / r6。**已因 UI #20 失败作废，旧包/旧真机证据只作历史。**
> 独立裁判：`PASS`（0 MUST_FIX；上轮 2 项证据/文档 MUST_FIX 已独立复核闭合；最终包真机为定向验证，未穷举风险已单独登记）；报告 `judge/judge-m8-10.md`、`judge/verdict.json`。

## 0 本轮目标 / 边界

- 目标：按 IPA 发布群 12-25 09:49 录屏与老板 15 条反馈，完成 T1–T15 交互整改并交付最终包。
- 范围：点击亮带全 App；歌单广场热门/最新重做 + 网易分页到底；播放页歌手底部弹层/多歌手/回退搜索；全局点键盘外收；歌手大全模糊搜索；队列整行亮带+音波；歌词当前行白底常显；浅色纸底；导入歌单迁发现侧栏；发现标题重做；下载歌手筛选弹层；搜索重进清词/自动键盘；任务台账/HANDOFF/skill。
- 未动：旧线 `ios/`、证书/签名、手机内容数据（下载/收藏/歌单/导入歌单/backup）、搜索/取流/身份/播放队列内核；DSH 配置未动。
- 明确不做：真机穷举所有状态；不在本轮实现 DSH 自动交接运行时（老板 15:13 选择先收 Private_music；方案见 §7）。

## 1 UI #20 失败与修复（必须保留的历史）

- `ios-v3-ui-targeted` #20 / attempt 1，run `51728757657`，head `d3f3481e`，Intel：43/56、4 failures、13 条未跑；测试步骤在 Sleep 首条被 **job 120 分钟超时取消**（不是 arm64 容量取消、不是网络失败）。日志：`ci/ui-targeted-20-attempt1-*`。
- 4 条失败：
  1. `DiscoverUITests.testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads`：旧卡不 hittable；
  2. `DiscoverUITests.testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads`：旧卡不 hittable；
  3. `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode`：找不到 `player.heartbeat.reason`；
  4. `RecognizeUITests.testRecognizeStartsCountdownAndCancels`：首值 19 而非 20。
- M8-9 49/0 全绿（`evidence/v3-M8-9/ci/ui-targeted-final.log`）；M8-10 之前 UI #16/#17 被 arm64 容量取消，因此 #20 是 M8-10 全量 UI 首次真正运行。
- 诊断结果（run #21 / `51745603243`，Discover 13 条）：仍是两条失败，但断言 message 显示来源慢加载时 `meta=115 张 · 网易歌单`、`hotExists=false`；排序慢加载时 `sortNew=true`、`hotMatches=0`。**结论：点击时目标 lane 已经加载并提交。真正根因是测试夹具慢窗口 10 秒在 Intel CI 上被点击前跑完，不是产品/亮带命中回归。** 这与 M8-9 通过、UI #20 失败完全一致。
- 修复：
  - 测试夹具：`DemoDiscoverFixtures.slowSquareLaneNanoseconds` 10s→60s（DEBUG demo，仅 `JZ_DISCOVER_SLOW_SQUARE_LANES` 测试用）；两条慢加载用例目标等待 20s→90s、网易 meta 等待 10s→60s。**产品逻辑与断言未改**，让测试真的在“加载中”核对旧卡保留。
  - Heartbeat：`JZPressSurface` 的亮带 overlay 从 `GeometryReader` 改为“背景测量高度 + 普通 overlay”（保留 52pt Capsule/卡片圆角策略）；run #22 中 HeartbeatUITests 通过（165.96s）。产品倒计时/心动断言未改。
  - Recognize：仅测试钩子 `JZ_RECOGNIZE_TICK_MS` 8s→30s（Intel UI 查询/截图开销超过 8s；倒计时首值 20 的断言不变）。
- 复验：run #23 / `51750559267`（Recognize，2 tests / 0 failures / `TEST SUCCEEDED`）；run #24 / `51752313397`（Discover，13 tests / 0 failures / `TEST SUCCEEDED`（31.2 分钟））；另预检 run #26 / `51762482190`（UI #20 未跑到的 13 条：Sleep/Splash/SystemSurface/Tuning，13 tests / 0 failures / `TEST SUCCEEDED`）；最终 ALL 56：56 tests / 0 failures / `TEST SUCCEEDED`。
- 旧包 r6 与 13:15 后的真机 T1–T14 证据全部标为历史；最终包 2.5.7 (10) 需重新安装/验证，见 §4。

## 2 T1–T15 对照

| 任务 | 实现要点 | 自动化证据 | 真机/备注 |
|---|---|---|---|
| T1 全 App 点击亮带 | `JZPressSurface`/`JZPressButtonStyle` 共用 `JZTapFlashBand` + `JZTapFlashDriver`；`JZRowShell` 共用行亮带；`JZPressShapePolicy` 按高度 Capsule/卡片圆角；本轮 overlay 修复 | G36；UI final ALL 56；Core 1717/0 | 最终包 v10 歌单广场分段亮带（frame 055）；全模块未逐按钮按住；旧 9 历史 |
| T2 歌单广场热门/最新 | `DiscoverSortSegmentedControl` 等宽分段+底板+matchedGeometry；保留真实排序参数 | DiscoverUITests；G36；UI final | 最终包 v10 热门/最新验证（24/25） |
| T3 网易歌单分页 | `neteasePlaylistLimit=100`；端口/adapter offset；`NeteasePlaylistSquareModel` 按 total 翻页/去重/进度/到底/重试；缓存 v2 | 真实接口探针；Core/Repository；DiscoverUITests `testNeteaseSquareLoadsAllPages`；UI final | 最终包 v10 滑到「已显示全部 675 张」（26/29）；探针 total=676，服务端 1 张波动 |
| T4 播放页歌手弹层 | `PlayerArtistSheet` 先查歌手大全→歌曲；多歌手 chooser；未收录回退搜索 `scope=.artist`；防重入；按解析 id 去重 | Core `ArtistSearchTests`；SystemSurfaceUITests 2 条；UI final | 最终包 v10 未重走（当前曲无 artistKeyword）；旧 9 单歌手历史；多歌手/未收录仅模拟器 |
| T5 点键盘外收 | 窗口级 `JZKeyboardDismissTapInstaller`，排除输入框、不吞触摸、同时识别；清空后下一主循环重聚焦 | SearchFocusUITests；G36；UI final | 最终包 v10 键盘开点最近搜索 Marshmello → 键盘收起+搜索执行 |
| T6 歌手大全模糊搜索 | `ArtistDirectoryModel` 防抖/清空/重试；`ArtistSearchRules` 原文/繁简/全角/拼音/首字母/别名/子序列；服务端候选兜底 | Core `ArtistSearchTests`；Discover alias 用例；UI final | 最终包 v10 `jay`→JAY 周杰伦；其他归一化单测 |
| T7 队列整行亮带+音波 | 队列左右 inset=0、行满宽；`QueuePlayingBars` 动态音波/暂停符/Reduce Motion 静态 | PlayerUITests；G36；UI final | 最终包 v10 暂停符/正在播放/两帧音波；整行按下亮带单测 |
| T8 歌词当前行白底 | `LyricsList` `visualFocusIndex`→`isHighlighted`；`LyricLineRow` 白底常显；保留 seek/4s 回位 | PlayerUITests；UI final | 最终包 v10 当前行高亮；4s/Reduce Motion 未逐帧 |
| T9 浅色纸底 | `AppearanceTheme.light.background`、DesignTokens、LaunchScreen/LaunchPaper 同步 `#F4EFE5` | G30/G36；AppearanceThemeTests；UI final | 最终包 v10 空白像素 #F4EFE5 |
| T10 导入歌单迁发现侧栏 | `DiscoverRoute.playlistImport` + sidebar entry；设置移除；`ImportPlaylistScreen` 同一实现 | G26/G36；SleepUITests 3 条；SettingsUITests；UI final | 最终包 v10 侧栏 2 入口 + 导入页 |
| T11 发现标题 | 衬线「发现」+ `DISCOVER` eyebrow + 细线；保留 `screen.discover` | G12/G36；DiscoverUITests；UI final | 最终包 v10 标题/eyebrow |
| T12 下载歌手筛选 | 紧凑筛选入口+清空；`DownloadArtistPickerSheet` 搜索/全部/分组；`DownloadModel.selectedArtist` 单一真源 | G36；Core 查询测试；DownloadsUITests；UI final | 最终包 v10 入口/弹层/搜索；选中/清除单测 |
| T13 搜索重进清词 | 发现入口 `openSearch()`→`prepareInput(nil)`；带词/深链不受影响 | SearchFocusUITests；UI final | 最终包 v10 输入 demo 重进为空 |
| T14 搜索自动键盘 | `SearchScreen` 无初始词自动 focus；带词/深链不抢焦点 | SearchFocusUITests；UI final | 最终包 v10 进入/重进自动键盘 |
| T15 任务化交接 | plan T1–T15、HANDOFF-TEMPLATE、skill §13.1、AGENTS 0-A 引用 | `docs/dev/`；本 README/manifest | 自动交接运行时未做；见 §7 |

## 3 本地 / CI / 包证据

- 本地（最终工作树）：**32 闸 + 32 考 64/64**（`local-gates-final.log`）；最终 verify-fast #25：**Core 1717/0**、**适配器 14/0 + 假绿自检**；G36 契约闸/考试通过。
- 最终 `verify-fast`：verify-fast #25 / run `51758996305` success（gates / logic 1717/0 / adapters 14/0）。
- 最终 `ui-targeted`：UI targeted #25 / run `51758996249`，head `32ca5b53`，ALL 56，**56 tests / 0 failures / `TEST SUCCEEDED`**（`Executed 56 tests, with 0 failures`、`TEST SUCCEEDED`）。
- 最终 `ios-v3-ipa`：IPA #7 / run `51759029680`，head `32ca5b53`，`BUILD SUCCEEDED`，artifact `17837883420`。
- 最终包：`evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`，**6,808,516 B**，SHA-256 `dd5e82459100c67b219eef58b537bd79b140ee3c09cf2cf1e3b58a5d8bf2537b`；本地 audit **16/16**（`ipa/ipa-audit-final-local.json`；CI audit `ipa/ipa-audit-final-ci.json`）；主二进制 **d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32**（22,718,896 B），与旧 r6 `e48b8aca…` 和 M8-9 r5 `ded792d7…` 不同（`ipa/identity-final-vs-r6-r5.txt`）。
- 旧候选：verify-fast #24（head `d5c01080`）success；IPA #6（run `51719211303`，artifact `17823255701`，6,804,949 B，sha `85211ce1…`，audit 16/16）success；**作废**。UI #18/#19 是 arm64 容量取消（0 tests）；UI #20 是真实失败+超时（见 §1）。

## 4 真机

- 设备：iPhone15,4 / iOS 27.2.1；全能签局域网签名；证书未换。
- **旧候选（2.5.7 (9) / r6，历史）**：13:15 手机接入；经全能签安装成功；T1–T14 定向证据 `device/online/`；装前/装后/最终内容数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 一致；旧包视频/截图均标 historical，不能当最终包。
- **最终候选（2.5.7 (10)）**：已安装 2.5.7 (10)（全能签签名成功，`Installation succeed`）；T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14 最终包定向复核；T4 未重走（当前曲无 artistKeyword；旧 9 单歌手 + 最终 UI 56 覆盖）；版本 `2.5.7 (10)`；数据前后 **Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 装前/装后/最终一致**；证据 `device/v10/README.md`。
- 最终包真机验证范围：T1 歌单广场亮带、T2 热门/最新、T3 网易到底、T5 键盘外点、T6 歌手别名、T7 队列音波、T8 歌词高亮、T9 纸色、T10 侧栏导入、T11 标题、T12 下载筛选、T13/T14 搜索；T4 未在最终包重走；未验项按 §6 如实列出，不声称穷举。

## 5 T3 接口探针

- 真实接口共 2 次只读探针，limit=100、total=676，`limit=700` 仍只回 100；记录 `api/netease-playlist-probe.txt`。
- 最终包真机 17:15 滑到「已显示全部 675 张 · 网易歌单」（`device/v10/screens/29-netease-scroll80.png`）；服务端总数 1 张波动，不是分页失败。旧包 13:29 的 675 张是历史。

## 6 风险 / 未验（每项给建议）

1. **最终包真机范围**：最终包真机为定向验证，非全状态穷举：T4 最终包未重走（当前曲无 artistKeyword）、T1 只重走歌单广场排序分段、T7 整行按下亮带/T8 4s 回位/Reduce Motion/T12 选中清除未在最终包真机；见 `device/v10/README.md` §3；建议需要全模块逐按钮/逐帧时再补，不用模拟器冒充。
2. **T3 服务端数字波动**：探针 676、真机 675；已看到「已显示全部」；分包/到底通过；建议按服务端波动记录，不改分页规则。
3. **T6 归一化**：拼音依赖系统 ICU、生僻字/多音字未穷举；建议遇到具体名字补 Core 样例，不建第二套搜索规则。
4. **T1 亮带视觉**：按高度自动选 Capsule/卡片圆角；极端异形控件可能有偏差；建议关键控件异常时给显式 shape，不改全局默认。
5. **测试时序**：Discover 慢窗口 60s、Recognize tick 30s、UI job 240 分钟均为 CI 慢 runner 韧性；产品断言未改；最终 ALL 56 已验证。若未来 runner 更快/更慢，仍按真实加载断言。
6. **旧候选**：2.5.7 (9) / r6 及旧真机证据已作废；最终包 2.5.7 (10) 与旧包 commit/hash 不同，禁止混用。
7. **DSH 自动交接**：仍只有提示词约束，未实现运行时插件；见 §7。

## 7 DSH 自动交接（未实施）

- 老板 15:12 再次指出“对话又压缩了，又没有自动触发新开对话”；15:13 选择先收完本包。
- 事实：`get_goal` 为 null；DSH 没有跨会话自动 handoff；AGENTS/skill 是提示词；`ceo_new_session` 仍是模型主动调用。
- 方案（等老板明确同意再动 DSH）：profile 插件在 compaction 前阈值用 guard 停住继续干活，强制结构化 HANDOFF；校验后暂停/解除旧 goal，在同一个 workspace `session.create({workspaceId})` 建新会话并发承接指令；幂等/单写锁/失败兜底；skill 只保留内容模板。

## 8 复跑命令

```powershell
# 本地闸/Core/适配器（WSL/本地按项目脚本）
python tools/gates/g36_m8_10_contracts.py
# UI 最终：GitHub Actions workflow_dispatch 或 push 触发，scope 留空 = ALL
# IPA 最终：手动 dispatch .github/workflows/ios-v3-ipa.yml（v3 分支不自动触发）
# 真机：见 jz-ipa-bugfix 真机矩阵；手机操作串行，禁止 HID --hold
```

## 9 证据文件

- `README.md`、`manifest.json`（文件哈希；`files` 按设计排除 `judge/`，judge 顶层引用）。
- `ci/`：verify-fast、IPA、UI 历史（含 #18/#19 容量取消、#20 失败、#21/#22/#23/#24 诊断/复验、#26 预检、最终 run）。
- `ipa/`：最终包（audit/identity）；旧 r6 包标 history。
- `device/online/`：旧 2.5.7 (9) r6 真机历史；`device/v10/`：最终 2.5.7 (10) 真机。
- `historical/old-d5c01080/`：旧候选 `product-tree-check` / `ui-runner-change`（首行 HISTORICAL）；旧候选来源，不作为最终证据。`product-tree-check.txt` 已按 `32ca5b53` 生成（pre-docs）；docs/evidence 提交后 lead 再生成一次 HEAD 版，随最终 manifest 提交。
- `local-gates-final.log`：最终工作树 32 闸 + 32 考 64/64。`local-gates-32.log`、`local/core-1717.log`、`local/verify-logic.log` 为 pre-fix 历史（`local-gates-32.log` 原记录 G09/G30 两红，已恢复，不得覆盖）；最终以 `local-gates-final.log` 与 verify-fast #25（`ci/verify-fast-final-*`）为准。
- `judge/`：`judge-request.md`、`judge-m8-10.md`、`verdict.json`。
