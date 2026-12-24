# v3-M8-8 独立裁判结论（2026-12-24）

- 审查对象：`v3/m5-library` HEAD `d69986b3ece53385837171798418e0a7444439e1`；基线 `013bac3`；版本 2.5.5 build 7。
- 方式：只读审查代码/测试/闸/证据；独立重跑本地闸、Core、IPA 审计与二进制身份核对；未连真机、未发 Lark、未联网、未改源码/测试/版本。仅写入本文件。

## §0 结论

**PASS（无 MUST_FIX）。**

我独立核对了 5 条问题与 4 条老板拍板的实现、seek 单一真源/音频落点/旧 tick/拖动预览/手势竞态、下载行与识曲行统一、歌单广场三 lane 与转场、G34/G33 闸与考试、CI 四个 run、IPA 哈希/审计/二进制身份、版本单一源。结果均与证据一致；未发现阻断交付的 MUST_FIX。

证据总体诚实：README §4 明示无真机、无截图/ui-full、15 条 UI 未重跑；CI/包内事实可逐项复算。下面 §1 列出的是**不阻断交付**的实现边界/覆盖/措辞问题，供下一轮收口。

## §1 MUST_FIX

**无。**

### 非 MUST_FIX（不阻断交付；建议后续处理）

1. **Reduce Motion 实际是「即时切换」而非「只淡入」**
   - 位置：`PlaylistSquareScreen.swift:170` `withAnimation(reduceMotion ? nil : pageSwapAnimation)`；`contentTransition` 在 Reduce Motion 下虽返回 `.opacity`（`:201-207`），但事务动画为 `nil`，因此不会淡入淡出；类注释 `:16` 与 README §3 写「Reduce Motion 只淡入」。
   - 判断：无滑入动效，降低动态的主目标满足，但「淡入」的承诺未实现（这是本轮之前就有的写法）。建议后续把 Reduce Motion 分支改为一次 easeInOut opacity 动画，或修正注释/README 表述。

2. **歌词逐字染色未共享 `displayPosition`**
   - 位置：`LyricLineRow.swift:152` `milliseconds(fromTimeInterval: model.state.position)`；而当前行索引/滚动/进度/时间都走 `PlayerModel.displayPosition`（`PlayerModel.swift:97`、`:408`）。
   - 判断：拖动进度时**目标行选中与滚动**已正确预览；但该行内逐字渐变仍读音频旧位置，松手落定后会跳一下。属于单显示位置原则的一处遗漏（一行可改：改用 `model.displayPosition`），不影响「当前行预览目标」的主验收。

3. **下载完成行「纯 SongRow/无 footer」只有结构闸，没有运行时断言**
   - 实现本身正确：`DownloadRow.swift:80-104` 用 `isCompletedAndPresent` 决定 `showsFooter`、`delaysAction`，完成且文件在时不传 footer；`DownloadsScreen.swift:263-284` 注入收藏、清 inset/分隔线；`rowMenu`（`:306-328`）与 `rowAccessibilityValue`（`DownloadRow.swift:113-125`）承载状态/音质体积。
   - 覆盖缺口：G34 R3 只检查 `DownloadRow` 调用 `SongRow(` + `footer:` 等锚点，不检查「完成行不带 footer」这一条件；`DownloadsUITests`（run #5）未断言 80 高/无第三行/无音质体积行（旧 G-7 布局用例已在测试分层提交 `de6b0398` 中删除）。因此 README §4 把下载行 80 高/亮带描述为「代码 + 行为断言 + 模拟器 UI 用例」略宽。
   - 建议：给 G34 增加「完成行不得无条件挂 footer」的反例，或在 DownloadsUITests 补一条完成行 `downloads.row.status` 不存在 + 行高 80 的断言。

4. **被引擎拒绝的 seek 仍可能复位歌词浏览（边角态）**
   - `PlayerModel.seek` 只在 `seekRevision` 未变时清预览（`:251-259`），修订号驱动的复位本身正确；但 `LyricsList` 在 `isScrubbing` 变 true 时（`:69-74`）和点歌词行时（`:227-238`）先退出 manual，之后才由引擎判定接受/拒绝。
   - 正常 playing/paused 路径 seek 一定被接受；仅在 idle/resolving/loading/failed 等拒绝态拖进度/点歌词时，会出现「seek 未发生但已退出手动浏览」。与需求表「被引擎拒绝的 seek 不复位歌词」有字面差距。建议后续区分「预览开始」与「seek 接受」两个状态。

5. **音频 seek 无超时兜底**
   - `PlaybackEngine.performSeek` 串行等待 `audio.seek`（`:397-424`），`AudioPortLive.seek` 等待 AVPlayer 回调（`:111-124`）。新规则下在途期间所有 tick 被忽略（`Playback.swift:252-257`），若 seek 回调永不返回，UI 位置与后续 seek 会一直等待。属低概率健壮性风险；建议后续加超时/取消路径并写单测。

6. **G34 部分是「契约锚点」检查，不是行为断言**
   - 闸确实对去注释/去字符串后的代码做正则检查，并配有 29 个红/绿考试用例（`g34_m8_8_contracts_test.py`），不是注释/字符串假绿；G33 R4/R5/R9 同步且考试已更新。
   - 但如 `isSettled(`、`reconcilePresentedLane` 等是存在性锚点；动画手感、完成行 footer 条件等未由闸语义化验证。核心行为由 UI/单测补足（见 §2）。属覆盖强度问题，不是假闸。

7. **证据措辞的小幅过度概括**
   - README §3 第 5 条「Reduce Motion 只淡入」与 §4「下载行 80 高/亮带 … 为代码 + 行为断言 + 模拟器 UI 用例」两处偏宽（见 1、3）；其余未验项（无真机、无截图、15 条未跑、0.4s 容差、4 秒回位）均如实写明。未发现把未验说成已验。

## §2 逐条核对

### 5 条用户问题

| # | 结论 | 独立核对依据 |
|---|---|---|
| 1 拖进度/歌词/进度条对不上 | **PASS** | `Ports.swift:70-71` seek 返回 `TimeInterval`；`AudioPortLive.swift:111-124` 返回实际 `currentTime`；`PlaybackEngine.swift:397-424` 串行 seek、只留最新、`position: landed`；`Playback.swift:216-265` 单一 `seekRevision` + `pendingSeekToken`，`applyTick` 在途全忽略，`settleSeek` 只写音频落点；`PlaybackReducer.swift:56-64` 旧令牌/旧代次忽略；`PlayerModel.swift:97` `displayPosition = scrubPreview ?? state.position`，`seekRevision` 改为只读计算，`ProgressPane` 删 `dragFraction`，`LyricsList` 以 `seekRevision`/`isScrubbing` 复位并 `ignoreGesture` 防回写。单测：`PlaybackReducerTests:545-705`（落点、旧 tick、连续 seek、暂停保留、stop/失败/切歌清令牌）、`PlaybackEngineTests:1603-1771`（FakeAudio 落点≠目标、旧 tick 不结算、连续/暂停/收尾窗口）；UI：`PlayerUITests.testProgressSeekResetsManualLyricBrowsing` run #5 通过。 |
| 2 歌词滚动动效 | **PASS** | `LyricsList.swift:322-331` 使用 `lyricAdvanceResponse/Damping` spring；`LyricLineRow.swift:33-38` 行高槽位 + 当前行缩放；`PlayerStyle.swift:64-69` 中线 0.50/0.50 渐隐与 0.94 缩放；保留调参/两步点选/时间/回到当前（`LyricsList` 其余逻辑未删）。UI `testLyricsLineSeekAndBackToCurrent` run #5 通过。动效手感无逐帧/截图，见 §4。 |
| 3 下载页行统一 | **PASS**（有覆盖缺口） | `DownloadRow.swift:57-76` 直接 `SongRow`；`:80-104` 完成行无 footer、无第三行，进行中/失败/文件丢失保留状态/进度/重试；`:120-125` 状态+音质体积进 `accessibilityValue`；`:233-267` 左滑保留；`DownloadsScreen.swift:263-284` 清 inset/分隔线并注入 `favorites`；`:306-328` 长按菜单信息行；`RootShellView.swift:371-375` 注入全站 FavoriteModel。`SongRow.swift:56-93,132-157` 新增能力全为可选默认关闭，视觉仍 52/80/20；G34 R3 + G33 R4/R5/R9 通过。覆盖缺口见 §1.3。 |
| 4 点击反馈全局统一 | **PASS** | 下载完成行/识曲其他版本均走 `SongRow`/`JZRowShell`（上述）；`RecognizeVersionRow.swift` 仅剩余薄包装，徽标/标识保留；`RecognizeScreen.swift:35-36,272-276` 去掉外层 16pt 边距使亮带铺满；首页三榜/队列文件本轮未改，`SongRow` 可选参数默认关闭；G33 R10 点击反馈门通过。`RecognizeUITests.testMainPlayQueuesMainPlusOtherVersions` 含 80 高断言，run #5 通过。 |
| 5 歌单广场首次切源闪烁 | **PASS** | `PlaylistSquareScreen.swift:20-25` 三条 lane；`:54` 进页并发 `preloadLanes`；`:147-188` `requestedLane`/`presentedLane` 分离、`isSettled(ready/empty/failed)` 才提交；`:195-207` identity 只看 `presentedLane`，方向滑动/降级；`:217-223` 刷新只刷已呈现 lane；`PlaylistSquareModel.swift` 构造固定 sort、删 `selectSort`；`DemoDiscover.swift` 慢 lane 夹具 10s。两条首切 UI 用例 run #5 通过；G34 R4 通过。Reduce Motion「淡入」偏差见 §1.1。 |

### 4 条老板拍板

| 决定 | 结论 | 依据 |
|---|---|---|
| 1 歌词/seek 口径 | **PASS** | 单一 `PlaybackState.seekRevision`；音频确认落点；在途 tick 忽略；拖动预览/手势竞态；手动浏览保留；4s 回位保留；锁屏 seek 走同一 `command(.seek)` → 同一 reducer（`PlaybackEngine.swift:308-317`）。 |
| 2 行统一范围 | **PASS** | 下载页 + 识曲其他版本用 `SongRow`；首页三榜/队列保持紧凑行源码未动；点击反馈由 `JZRowShell`/`.jzPress` 统一。 |
| 3 下载行信息 | **PASS** | 完成行纯 `SongRow`（无 footer）；状态/音质体积进长按菜单 + 无障碍值；进行中/失败/文件丢失保留 footer；心形/编辑/左滑/长按/标识保留。 |
| 4 歌词动效 | **PASS** | 仅 spring + 当前行放大 + 邻行渐隐；JZ 调参/两步点选保留；未引入网易数据源或额外 UI。 |

### 闸、诚实性、边界

| 项 | 结论 | 依据 |
|---|---|---|
| G34 是真闸 | **PASS** | `g34_m8_8_contracts.py` 用 `strip_comments_and_strings` 后匹配代码；`g34_m8_8_contracts_test.py` 29 个红/绿变异用例；本地 run_all 中 G34 规则与 G34 考试均 PASS。非注释/字符串假绿。 |
| G33 同步 | **PASS** | 规则 R4 改要求 `DownloadRow` 走 `SongRow+footer`，R5 移除下载行自绘 `TrackArtwork` 要求（由 G34 禁止自绘），R9 要求 `SongRow+footer+footerTriggersAction`；`g33_alignment_contracts_test.py` 对应用例同步。未发现为绿放宽核心禁令。 |
| 测试数基线 | **PASS** | `tools/dev/test_baseline.txt:min_tests=1690`；本地 WSL 实测 1690/0。 |
| 旧 `ios/` 未动 | **PASS** | `git diff 013bac3..HEAD -- ios` 为空。 |
| 边界（搜索/取流/身份/封面/队列） | **PASS** | 本轮两笔提交（`88e97568`、`d69986b3`）未改这些引擎；改动集中在播放状态/端口/音频 seek、Player、行、Discover、Recognize、Shell、测试/闸/文档。 |
| 无新模块/设置/迁移 | **PASS** | 提交清单无新模块/设置项/迁移。 |
| 证据诚实性 | **PASS（有小幅措辞偏差）** | 无真机、无截图/ui-full、15 条未重跑、0.4s 容差、4s 回位均明示；偏差见 §1.7。 |
| 未把未闭合写成已闭合 | **PASS** | README §3 行 5「Reduce Motion 只淡入」是唯一明显偏差；其余未验项未冒充。 |

## §3 数字与证据核对

| 项 | 独立结果 |
|---|---|
| 分支/HEAD | `v3/m5-library` / `d69986b3ece53385837171798418e0a7444439e1`；`013bac3` 是祖先；工作区源码/测试/版本相对 HEAD 干净（仅 `CHANGELOG.md`、`docs/dev/v3-M8-8-plan.md` 两处未提交文档更新） |
| 版本单一源 | `ios-v3/App/Version.xcconfig` = `2.5.5` / `7`；`Widget/Info.plist` 用变量；IPA 内 App/Widget 均 2.5.5(7) |
| 本地闸 | 我重跑 `python tools/gates/run_all.py`：**30 道闸 + 30 场考试全绿，127.1s**，G34/G34 考试 PASS |
| Core | 我重跑 `wsl bash tools/dev/verify.sh --core-only`：**1690 tests / 0 failures**（基线 1690，exit 0） |
| 适配器 | CI verify-fast #9 日志：**14 条 / 0 失败 + 假绿自检通过**（未本地重跑，日志可核） |
| verify-fast | 原始 run JSON：run #9，`head_sha=d69986b3…`，success；三个 job（adapters/gates/logic）均 success |
| UI run #4（push） | 原始 run JSON+日志：run #4，同 head，success；Heartbeat/Player/Tuning **6 条全过** |
| UI run #5（dispatch） | 原始 run JSON+日志：run #5（51482442962），同 head，success；8 类 **30 条全过，1301.729s**；含 3 条新增：`testProgressSeekResetsManualLyricBrowsing`、`testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads`、`testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads`；`testMainPlayQueuesMainPlusOtherVersions` 含识曲行 80 断言，已跑 |
| UI 总量 | `ui_plan.py --count-all` = **45**；run #5 覆盖 30；run #4 的 6 条是 run #5 子集；未跑 **15**（Settings/Sleep/Splash/SystemSurface/JZMusicHelper）与 README 一致 |
| IPA run #4 | 原始 run JSON+日志：run #4（51480314463），同 head，success；日志版本 v2.5.5 build 7，`BUILD SUCCEEDED`，审计通过 |
| IPA 文件 | `JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa`；**6,661,253 B**；sha256 **d4c7ab79d624bf1b8f89c8455cf1d7f7f670df1b8b10d344357e84172bcaaa44**（我本地重算一致） |
| 审计 | 我本地重跑 `audit_ipa_v3.py`：**16/16 全通过**（`ok=true`，无 issues） |
| 二进制身份 | 我重跑 `check_ipa_identity.py --against evidence/v3-M8-7/ipa-r127/*.ipa`：主二进制 **bd527222e518cd78**（22,092,080 B）≠ v2.5.4 的 **2d6cc12d5683038b**（22,004,816 B） |
| 测试新增 | 基线 1688→1690；Core 断言新增 2 条（确认落点用实际值、音频落点≠请求目标），与说明一致 |

## §4 剩余风险与结论

1. **无真机（如实）**：音频真实 seek 落点在 AVPlayer 网络流/大文件上未听感/录屏验证；目前由 FakeAudio 协议层 + `AudioPlayerPort.seek` 语义测试 + `AudioPortLive` 返回 `player.currentTime()` 的代码路径证明。0.4s 容差保留。建议后续有真机时按 I8/I9 补一条带音频的拖动录屏。
2. **无视觉/逐帧（如实）**：歌词 spring/渐隐、下载行 80 高/亮带、广场转场无截图或 ui-full；由代码 + UI 行为断言覆盖，手感无法从日志证明。
3. **15 条 UI 未重跑（如实）**：Settings/Sleep/Splash/SystemSurface/JZMusicHelper 按依赖未变复用；本轮改动不触及这些模块的界面，但无本轮实测。
4. **seek 无超时兜底**：见 §1.5；若未来真机出现 seek 回调丢失，可能表现为进度冻结。建议下一轮加超时/看门狗。
5. **逐字染色的预览一致性 / 被拒 seek 的 manual 复位 / Reduce Motion 淡入**：见 §1.1、§1.2、§1.4；均为小范围边角，不影响本次 5 个主问题与 4 条拍板的正常路径。
6. **下载完成行视觉契约的自动化强度**：见 §1.3；当前实现正确，但防回退仅靠结构闸。

**最终：PASS。** 5 条问题、4 条拍板均在代码中落地并通过上述测试/闸；CI 四个 run、IPA 大小/哈希/审计/二进制身份、版本单一源均与证据一致；未验项已在证据中如实披露；无 MUST_FIX。
