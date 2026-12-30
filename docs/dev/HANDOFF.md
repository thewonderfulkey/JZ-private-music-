# HANDOFF · M8-23 T80 助眠钢琴最小切片落码 + 真机 r45 + CI 验证（2026-12-30，HEAD = fix/m811 代码 5f3dee52 + docs 提交待收尾）

## 0 一句话状态

本轮承接后完成 **T80 助眠钢琴最小切片**：① `SleepCategoryID.piano`（9 分类，静态环境音仍 84 条）+ 助眠页「钢琴」分类/同款卡/控制/弹层/混音条（无下载入口）；② 1 个公开精选源（网易 `12543759330`《【纯音乐】钢琴治愈助眠》），复用唯一 `PlaylistImportEngine` 新增只读 `fetchPublicDraft`（不写用户 `Data/ImportedPlaylists.json`）；③ `SleepPianoCatalogStore` 快照 `Data/SleepPiano.json` + TTL 24h + 失败冷却 1h（busy/取消不冷却）+ 失败/空/过滤后为空保留旧快照；④ `SleepPianoRules`/`SleepPianoQueue`（时长 45s–12min、负关键词、去重、顺序/随机、不单曲循环、末尾停层）；⑤ `SleepEngine` 独立钢琴层（与白噪音共用等响度 trim/单层音量/30s 淡出/定时/保留态/暂停恢复/让位）+ `SleepPianoPlayerLive`（AVPlayer 非循环、播完/失败事件）；⑥ 只对当前+下一首调用唯一 `StreamEngine.resolve`（预取结果复用，不重复请求），缓存 diff 实测仅新增当前/下一首；⑦ UI 在钢琴打开时隐藏保存组合（避免存出缺钢琴的组合）。验证：本地 Core **1910/0**（基线 1892→1910）、gates **66/66**；CI verify-fast **#88 success**（gates 66/66 + logic 1910/0 + adapters 47/0）、fast-ipa **#45 success**（r45 = `5f3dee52`，IPA 7,331,763 B / sha256 `766bee4f…` / audit 通过）、ui-targeted **#88 success**（`SleepUITests` 3/0 TEST SUCCEEDED）；真机 iPhone 15 r45 通过（钢琴起播/下一首/与大雨叠加/双路音频/只缓存当前下一首/未改用户文件/重置后 force-kill）；KB 新增 **KB-0044**（44 张，`kb.py check` 通过）。T80 整体仍为「doing」：多源/换一批/组合含钢琴/下载内嵌写标签/锁屏下一首属切片外未做。

## 1 本轮目标与非目标

- 要做（按 HANDOFF §3 上一轮）：T80 最小切片（piano 分类 + 1 个公开歌单源 + TTL/缓存回退 + 与白噪音叠加 + 只缓存当前/下一首）+ 逐项更新 plan/台账/证据/KB；真机取证；不伪造。
- 明确不做：T76（需老板口径）；T77/T78/T79 旧缺项清单/无硬件条件项；不逐首抓取平台标签；不改版本号/CHANGELOG/不做最终候选/Release/双裁判（本轮无候选冻结）；不改用户文件/库；不 `git add -A`。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 仍只有老板口径（无真无损保留不删，有身份确认才替换）。阻塞：触发方式、Wi-Fi、持久化、替换/删旧原子性；需老板口径。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 落码 `a39cc068`；r40 真机新下载 Timber 即时写回通过。未验：旧缺项逐项清单、手动“写回所选”入口。
- [已实现待验] **T78 歌词质量闸 + seek** — 落码 `a39cc068` / `5cb67bf9`；助眠定时真机通过（r40）。未验：锁屏、来电/系统音频打断、耳机/蓝牙路由切换（无硬件条件，不伪造）。
- [已实现待验] **T79 缺失封面** — 与 T77 同链路；r40 新下载 Timber 即时补封面（APIC 306,340 B）。未验：旧缺项逐项清单。
- [进行中] **T80 助眠模式钢琴曲（最小切片完成并已验；整体待续）** — 代码 `1d30f273` → `5f3dee52`。完成：piano 分类/1 个公开源/TTL+缓存回退/顺序随机不循环/独立钢琴层+AVPlayer/与白噪音叠加共用混音音量淡出定时/只缓存当前下一首/UI 同款卡+控制+弹层/单测 18 条新增（Core 1910/0）+ gates 66/66 + CI verify-fast #88 / fast-ipa #45 / ui-targeted #88（SleepUITests 3/0） + 真机 r45（见 §5）+ KB-0044。未做（切片外）：3–5 个歌单源、换一批、自定义组合包含钢琴、下载/内嵌/写标签、离线整首缓存库、锁屏下一首；独立裁判未做（无最终候选）。
- [完成] **T81 播放页曲风标签** — r41/r42 真机通过；ui-targeted #86 通过；iTunes 兜底随 T82 落码并在真机验证。残余：本地文件 GENRE 真机样本（Core 单测覆盖）；Last.fm key 未到（零请求预留）。
- [完成] **T82 曲风标签体系扩容与准确性** — `695e743a`；五类词表 162 词/配额/不猜；CI verify-fast #86 / fast-ipa #43 / ui-targeted #86 全绿；真机 r43 通过；证据 `evidence/v3-M8-23/t82-genre/`；KB-0043。残余同上（Last.fm key、本地 GENRE 真机样本、iTunes 命中率抽查）。
- [未开始] 收尾：版本号/CHANGELOG/最终出包/双裁判/Release/飞书群（本轮无候选冻结）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T80 后续片（按需/老板拍板）**：扩到 3–5 个公开歌单源（先只读探测+人工精选，失败跳过；不绕过 403/429）；「换一批」；自定义组合包含钢琴（当前钢琴打开时隐藏保存组合，避免缺层组合）；如老板要求，补锁屏下一首/离线整首缓存策略调整（当前只对当前+下一首 resolve/写缓存；共享 MediaCache 仍按既有 LRU 保留旧条目）。
2. **T76**：需求/设计（触发方式、Wi-Fi、持久化、身份闸、替换/删旧原子性）；需要老板口径。
3. **T81/T82 残余（非阻塞）**：本地文件 GENRE 真机样本；Last.fm key 到后从 Info.plist `LastFMAPIKey` 注入（已实现并单测，无 key 零请求）；其它歌曲 iTunes 命中率抽样（别批量刷外部）。
4. **T77/T79 残余**：旧缺项逐项清单、手动“写回所选”入口。
5. **T78 残余**：锁屏（需机主解锁）、来电/系统音频打断、耳机/蓝牙路由（无硬件条件）；不要伪造。
6. **ui-targeted #88（SleepUITests）已通过**：3 tests / 0 failures / TEST SUCCEEDED（`evidence/v3-M8-23/ci/ui-targeted-88-*`），无需处理。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ 代码 head **`5f3dee52`**（已 push；其前 `1d30f273` = 最小切片主体）。工作区未提交：本轮 docs/evidence/KB/HANDOFF（将 docs-only 提交并 push；`ios-v3/README.md` 的旧修改与大量旧未跟踪项保持不动，禁止整目录 add）。
- 版本/构建：`2.5.22 (29)` 未改；未出最终候选/Release。r45 = `evidence/v3-M8-23/ipa/JZ-Music-v2.5.22-5f3dee5-r45-ios-unsigned.ipa`（7,331,763 B / sha256 `766bee4faa945edb21546d9848da69654f9c17cf9ac5f328883cb79e7ba355bd` / audit 通过）；签名包 `.tmp_t80/signed_r45/JZ 音乐_2.5.22_20261230121541.ipa`（安装日志 `evidence/v3-M8-23/device/install-r45-sign.log`，12:16:02 安装成功）。r44（1d30f273）为首轮设备验证包：`evidence/v3-M8-23/ipa/JZ-Music-v2.5.22-1d30f27-r44-ios-unsigned.ipa`。
- 手机：iPhone 15 `00008120-0014286E36C2601E` 在线（USB，iOS 27.2.1）；**已装 r45**；App **已 force-kill**；库 681 条；`Downloads.json` 681；`ImportedPlaylists.json` sha256 `e434392dc56b969e873c46a87ad734c2d6b5b7784be7de08f58fe9595b7c230f` 未变；`GenreStore.json` 仍 `{"payload":{}}`；`Documents/Data/SleepPiano.json` 为 T80 自身缓存（167 首，40,049 B，TTL 内保留；非用户文件）；未改用户文件/库。

## 5 已验证据 / 判据

- 本地：`verify.sh --core-only` **1910/0**（基线 1892→1910，+18：SleepPianoRulesTests 6 + SleepPianoCatalogStoreTests 4 + SleepPianoEngineTests 7 + PlaylistImportEngineTests 1；日志 `evidence/v3-M8-23/t80-piano/local-core.log`）；`verify.sh --gates-only` **66/66**（33 闸 + 33 场考试；G23 初红因 SleepEngine 直接构造 `PlaybackTarget(`，改 `JZDomain/Stream/StreamTargets.swift` 唯一 helper 后绿）；`python tools/dev/kb.py check` 44 张通过。
- CI（代码 head `5f3dee52`）：
  - verify-fast **#88 success**（run `52675277988`：gates 66/66 + logic 1910/0 + adapters 47/0）；归档 `evidence/v3-M8-23/ci/verify-fast-88-*`。
  - fast-ipa **#45 success**（run `52675282332`；r45 audit 通过）；归档 `evidence/v3-M8-23/ci/fast-ipa-45-*`、`ipa/*r45*`。
  - ui-targeted **#88 success**（run `52675286642`，`SleepUITests` **3 tests / 0 failures / TEST SUCCEEDED**，min_tests=3：`testSidebarEntryOpensSleepWithoutPlaceholder` 153.013s、`testSidebarImportEntryOpensImportPlaylistScreen` 105.831s、`testThreeLayersMixBarAndPerLayerVolume` 108.239s）；归档 `evidence/v3-M8-23/ci/ui-targeted-88-*`。
- 真机 r45（`5f3dee52`，12:16 安装；`evidence/v3-M8-23/t80-piano/README.md` §4 + `device/r45-*.png`）：
  1. 钢琴分类胶囊/同款卡（无下载）；起播 `toki — hideyuki hashimoto`（1/167），混音条「正在播放（1）助眠钢琴」；下一首 → `opus — 坂本龍一`（2/167）。
  2. 与白噪音叠加：钢琴播放中开「雨 → 大雨」→ 混音条「正在播放（2）大雨 + 助眠钢琴」（`device/r45-piano-plus-rain.png`）。
  3. 系统音频（r44 同代码路径）：钢琴单独 RMS 0.113 / >4k 比 0.0；大雨单独 0.039 / 0.1735；两者同时 0.090 / 0.0222（`audio/features.json`）。
  4. 歌单缓存：首次进助眠页生成 `SleepPiano.json`（167 首，来源 netease-12543759330）；r45 重装后 mtime 保持 12:06:42 不变（TTL 内不重拉）。
  5. 只缓存当前/下一首：Media cache 起播前后均 100 文件，新增恰为当前 toki（`netease_28679443.mp3/.json`）+ 下一首 opus（`netease_500014.mp3/.json`），旧 LRU 淘汰 2 首；`Downloads.json` 681 不变、`Download/Music` 681 文件不变、`ImportedPlaylists.json` hash 前后一致、`GenreStore.json` 仍 `{"payload":{}}`。
  6. 收尾：混音条重置 → 两层层清空（`device/r45-after-reset.png`）；App force-kill。
- 独立裁判：未做（本轮无最终候选/无最终包）。

## 5b 本轮 KB

- 开工前已查：`python tools/dev/kb.py search 助眠`（KB-0041/KB-0008）、`白噪音`（无命中）、`歌单导入`（KB-0029/KB-0023）、`混音`（无命中）；查 plan §9.4/§10/§11 与旧线 `ios/`（旧 Sleep 只有环境音，无钢琴）→ 无旧问题复发，属新功能。
- **KB 本轮：已更新 KB-0044**（新增：助眠钢琴最小切片的结构口径——复用唯一歌单引擎只读取数 `fetchPublicDraft`（不写用户歌单）/独立钢琴层接入 SleepEngine 共用混音-音量-淡出-定时/只对当前+下一首 resolve 并复用预取/PlaybackTarget 只能走 `StreamTargets` 守 G23/TTL 失败冷却）；卡片：`docs/knowledge/paths/KB-0044-sleep-piano-playlist-layer.md`；`index.json` 已登记；`python tools/dev/kb.py check` 通过（44 张）。
- 旧卡被推翻：无；未更新旧卡（KB-0008 一套引擎原则被本轮复用，无需改）。

## 6 允许改 / 未动文件 / 风险

- 允许改：`ios-v3/Packages/JZCoreKit/Sources/JZCore/{Policies/SleepPianoPolicies.swift,SleepPianoRules.swift,Policies/SleepCopy.swift,FailureCopy.swift}`、`JZDomain/Sleep/**`、`JZDomain/Stream/StreamTargets.swift`、`JZDomain/PlaylistImport/PlaylistImportEngine.swift` + `PlaylistImportPorts.swift`、`JZMusicAdapters/Sources/JZAudio/Sleep/SleepPianoPlayerLive.swift`、`JZMusicUI/Sources/JZFeatures/Sleep/**`、`ios-v3/App/AppContainer.swift` + `AppContainer+Sleep.swift`、测试、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/v3-M8-23/**`。
- 未动：旧线 `ios/`、`android/`、`desktop/`、用户库/文件、版本号/CHANGELOG、`ios-v3/README.md`（工作区旧修改未纳入）；未 `git add -A`。
- 风险与未知（每条带建议）：
  1. **只缓存当前/下一首的语义**：钢琴本身只对当前+下一首 resolve/写缓存，但共享 `MediaCacheLive` 仍按既有 LRU 保留旧条目（实测起播替换 2 首旧缓存）；若老板要求“缓存目录同时只留 2 首”，需另开片改共享缓存淘汰策略（会动播放缓存全局行为，先拍板）。
  2. **末尾播完/长时定时/断网回放设备未实走**：由引擎/仓库单测覆盖（167 首走完需数小时；定时 1min+30s 淡出与既有 T78 同一状态机）。建议后续需要时用短队列夹具包或等待 1 分钟定时真机复验，不伪报。
  3. **网易歌单变更/限流**：TTL 刷新走既有唯一引擎，403/429 不重试、失败保留旧快照并冷却 1h（busy/取消不冷却）；后续扩源时先只读探测并人工精选。
  4. **AVPlayer 在线流**：当前直接播 `ResolvedAudio.url`（带 headers），播放缓存由唯一 StreamEngine 异步落盘；离线时需当前/下一首已在共享缓存。若真机弱网/切源有问题，优先复用 StreamEngine 缓存文件路径（不另写取流/缓存）。
  5. **ui-targeted #88 已绿**：SleepUITests 3/0 通过；后续改助眠 UI 仍走单 `SleepSheet` 入口，避免同视图多 sheet 覆盖。
  6. **当前工作区大量旧未跟踪项与 `ios-v3/README.md` 旧修改**：不要整目录 add。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §2/§3 与 `docs/dev/v3-M8-23-plan.md` §17；确认旧会话 goal 为 null（本会话 `get_goal` 为 null）；核对 `evidence/v3-M8-23/ci/ui-targeted-88-*` 的最终结果与 §5 是否一致。
2. 先按老板指令决定 T80 后续片（3–5 源/换一批/组合含钢琴）或 T76（需老板口径）；T81/T82 残余（本地 GENRE 真机样本 / Last.fm key）小项可先做；T77/T79 旧缺项清单、T78 设备条件项不伪造。
3. 逐项更新 plan/台账/证据/KB；上下文 >80% 再按 §13 交接；真机操作串行，不伪造证据；提交只 add 点名文件。

## 8 旧会话 goal 状态

- 本会话 `get_goal`：**null**（无 goal；无需 pause）；更早 `goal-a2249367-1e1a-4b7d-a7b9-8f03ddf8271a` 已 paused（上一轮）。无 active goal 自动续跑。
