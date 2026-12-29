# HANDOFF · M8-23 真机残留回归（T78 定时已验）与 T81 影响面待点头（2026-12-30 01:40，HEAD 892d943b）

## 0 一句话状态

本轮目标：承接上一轮，先补 T78 剩余设备项或做 T81 UI（落码前先报影响面）。当前完成度：**T78 助眠定时已补验（0:58→0:06→淡出中→已停止·1 层保留；系统音频淡出到全零后静音）；T78 仍未验：锁屏、来电/系统音频打断、耳机/蓝牙路由切换（无设备条件）；T81 仅报影响面、代码未动（等待老板点头）；T80 只有需求/A1；T76 未开始；T77/T79 与上一轮相同。** 本轮无产品代码、无新包、无新 CI；只新增 T78 定时证据与文档/KB。设备 App 已 force-kill，库 681 条未动。

## 1 本轮目标与非目标

- 要做：在 r40（`b483f112`）包上补 T78 剩余设备项（已完成助眠定时）；给出 T81 UI 最小切片影响面（等待点头）；逐项更新 plan/台账/证据/KB。
- 明确不做：未获点头前不改 T81 代码；不 `git add -A`；不动用户库/用户文件；不伪造锁屏/打断/路由证据；不做版本号/最终包/Release/双裁判。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 仍只有老板口径（无真无损保留、不删；身份确认的真无损才替换并删旧）；需求/设计/落码均未做。阻塞：触发方式、Wi-Fi 约束、持久化、替换/删旧原子性。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 落码 `a39cc068`。上一轮 r40 真机：新下载网易 Timber（标准 128K）681→682，2.5s 内自动写回：`fileTruth.cover=has`、`hasCoverSidecar/hasLyricsSidecar=true`、记录 `coverURL` 本地旁车，MP3 `mutagen` 读到 `TIT2/TALB=Timber`、`TPE1=CDM Project`、`USLT` 3,084 字、`APIC` 306,340 B；测试下载已删除，库回 681、记录/旁车/缓存无残留。另有 r38 启动回填替换 2 首坏词旁车（眉南边 70 行/62 种、平凡的一天 32 行/25 种）。未验：旧缺项逐项清单、手动“写回所选”入口。
- [已实现待验] **T78 歌词质量闸 + seek** — 落码 `a39cc068` / `5cb67bf9`。真机 r40 已验：24bit/96k seek +0.028s/−0.084s、74.5MB 大文件 ≤0.10s、后台 9s、静音键 6s、本地 MP3 +0.008s、在线 MP3 −0.056s；坏词拦截与 2 首坏词旁车替换。**本轮新增**：助眠页「河流」开层→自定义 1 分钟定时：`0:58`→`0:06`→`淡出中`→`已停止 · 1 层保留`（定时回「定时」、播放键可见），重置回无层；系统音频播放 RMS 0.014–0.016，淡出段逐秒线性下降（0.0130→0.0056→0.0018→0.0004），停后 5s/6s 全零 PCM。**未验**：锁屏、来电/系统音频打断、耳机/蓝牙路由切换（无设备条件）；精确 30.0s 淡出时长未逐秒对齐。
- [已实现待验] **T79 缺失封面** — 与 T77 同一链路。上一轮真机新下载 Timber 即时补封面 `Download/Cover/netease_1340890767.jpg`，记录 `coverURL` 本地化、`fileTruth.cover=has`、APIC 306,340 B；测试下载与旁车已清理，库回 681。未验：全部旧缺项逐项清单；只读复核 681 条 completed `fileTruth.cover` 全为 `has`、`lyrics` 全非空。
- [未开始（需求门/设计完成；A1 已过）] **T80 助眠钢琴** — 需求/设计在 `docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`；A1 只读探测网易 `12543759330`、QQ `7796524496` 各 1 次匿名 GET 均 200（`evidence/v3-M8-23/t80-piano/`）。代码未动：分类/层/队列/TTL 同步/过滤/缓存回退、与白噪音叠加/音量/淡出、真机、初始 3–5 歌单人工精选。
- [进行中] **T81 播放页曲风标签** — 需求/设计完成；第一切片代码 `da96e048`（`GenreVocabulary`、`GenrePolicies`、`GenreStore`、`LocalFileFacts.genre`、FLAC/ID3/MP4 GENRE 读取；Core 1880/0）。**本轮仅报影响面（见 §3.4），等待老板点头，未动代码。** 待做：播放页封面下曲风胶囊、技术事实挪“音源详情”、手改/锁定 UI、`GenreStore` 装配进 AppContainer/首次本地 GENRE 读取、iTunes 兜底、UI 测试与真机。
- [未开始] 收尾：版本号/CHANGELOG/最终出包/双裁判/Release/飞书群（本轮无候选冻结）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **设备**：iPhone 15 在线（USB），装 r40（`b483f112`）；本轮结束后 App 已 force-kill 停止。库 681 条（`Documents/Data/Downloads.json` payload 681，已只读复核）；助眠页层已重置为无层、无混音条；未改任何用户文件/记录。
2. **工作区**：分支 `fix/m811` @ HEAD `892d943b`（已 push）。本轮新增提交见 §4。未提交：`ios-v3/README.md` 是更早的修改，**不是本轮**，不要混提交；大量旧未跟踪 `.tmp-*`/`tmp_*` 等不要 `git add -A`。
3. **T78 残留未验**：锁屏（需解锁，可能要机主 Face ID/密码）、来电/系统音频打断（无来电/第二路系统音频）、耳机/蓝牙路由切换（无硬件）。需要设备条件；不要伪造。
4. **T81 最小切片（等待点头后第一件事）** — 影响面（≥2 模块，必须先报再动）：
   - **播放页**：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/CoverPane.swift`（原技术胶囊位置改曲风胶囊 1–3 个/未分类；原技术标签 `FLAC/码率/平台/无损/已下载` 移走）、`PlayerScreen.swift`（加曲风弹层/传递依赖）、`PlayerModel` 或新增轻量 GenreModel（按当前曲目异步取曲风、手改后刷新）。
   - **音源详情**：`SourceSheet.swift`（新增平台/品质/无损/已下载等技术事实 + 曲风来源/编辑入口；保持 `sheet.source.*` 现有标识不变）。
   - **曲风编辑/锁定 UI（新增）**：受控词表多选（≤3）、保存锁定、恢复自动（复用现有 sheet 样式，不新造导航）。
   - **装配**：`ios-v3/App/AppContainer.swift`（用 `LocalAudioLocator` + `TagReadingLive` + `JSONFileStore` 构造 `GenreStore`，复用已有 `localAudio`）；`FeatureFactory`/`RootShellView` 把曲风读取/编辑入口传进播放页（当前 `PlayerScreen(model:favorites:downloads:...)` 与 `RootShellView` 调用点）。
   - **外部兜底（随后）**：iTunes Search 适配器（新建，复用 `IdentityEngine`/HTTP 预算规则；Last.fm key 未到不接）。
   - **测试/回归**：Core `GenreStoreTests`/`GenreVocabularyTests` 已有；补 UI/模型测试与 `SourceSheet` 现有 UI 用例（`PlayerUITests` 打开音源弹层）、真机播放页/音源详情回归；不动下载/取流/播放/歌词/封面引擎与收藏/最近播放口径。
5. **T80 最小切片**：`SleepCategoryID.piano` + 1 个公开歌单源（网易/QQ 二选一，初始 3–5 歌单人工精选）+ TTL/缓存回退 + 与白噪音叠加（复用 SleepEngine/SleepMixerLive/PlaylistImportEngine）+ 只缓存当前/下一首；真机。
6. **T76**：需求/设计（触发方式、Wi-Fi、持久化、身份闸、替换/删旧原子性）；需要老板口径或明确默认。
7. **T77/T79 残余**：手动“写回所选”入口回归、旧缺项逐项清单（当前只读核对 681 条 completed 的 fileTruth：cover 全 has、lyrics 全非空）；如需可补做。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ HEAD **`892d943b`**（已 push）；本轮 docs/evidence/KB 提交见 `git log -3`（未推送则先 push）。此前提交链：`a39cc068` → `780240cd` → `5cb67bf9` → `1ccf496f` → `da96e048` → `f1d3eaa8` → `b483f112` → `ae145e7a` → `4b0a0ffc` → `892d943b`。
- 版本/构建：`2.5.22 (29)` 未改；未出新候选包/Release。设备安装的是 fast-ipa #40（run 52565128653，head `b483f112`，`JZ-Music-v2.5.22-b483f11-r40-ios-unsigned.ipa`；签名包在 `.tmp_t78/signed_r40/`）。
- 手机：iPhone 15 `00008120-0014286E36C2601E` 在线（USB，iOS 27.2.1）；App 已停止；库 681 条 completed。

## 5 已验证据 / 判据

- 本地：本轮未改产品代码，未重跑 Swift tests/全量 gates；`python tools/dev/kb.py check` 通过（见 §5b）。上一轮基线：Core 1880/0、gates 66/66、adapters 40/0（CI #82），本轮未变。
- CI：verify-fast #82（head `b483f112`，gates 66/66 + logic 1880/0 + adapters 40/0）success；fast-ipa #40（run 52565128653，head `b483f112`）success；本轮无新代码/新 CI。
- 真机（r40 / b483f112）：
  - T78 seek：`evidence/v3-M8-23/t78-seek/device-regression-2026-12-30-r40.md` + JSON/截图；24bit/96k seek（+0.028s/−0.084s）、大文件 ≤0.10s、后台 9s、静音 6s、本地 MP3 +0.008s、在线 MP3 −0.056s。
  - **T78 定时（本轮新增）**：`evidence/v3-M8-23/t78-seek/device-timer-2026-12-30-r40.md` + `device-shots/timer-*.png` + `timer_audio_analyze.py` + `timer_*_audio.analysis.json`；UI 0:58→0:06→淡出中→已停止·1 层保留；音频淡出到全零、停后全零 PCM。
  - T77/T79：`evidence/v3-M8-23/device/t77-t79-2026-12-30.md` + `t77-t79-new-download-2026-12-30.json` + 截图；新下载 681→682→删回 681；内嵌 TIT2/TPE1/TALB/USLT/APIC 实证；空壳 UI 拦截。
  - 坏词：`evidence/v3-M8-23/device/bad-lyrics-2026-12-30.json`；眉南边/平凡的一天旁车被启动回填替换（00:30），空壳仍坏但拦截。
- 独立裁判：未做（无候选冻结/无最终包）。

## 5b 本轮 KB

- 开工查：`kb.py search 锁屏/路由/曲风`；读 KB-0019/KB-0009/KB-0041 与设计文档。
- **KB 本轮：更新 KB-0041（追加 2026-12-30 01:34 助眠定时真机补验，残留清单从“锁屏/定时/打断/路由”改为“锁屏/打断/路由”）；`kb.py check` 通过（42 张）。** 本轮无新增卡（理由：验证结果/证据记录，已并入既有卡）。

## 6 允许改 / 未动文件 / 风险

- 允许改：`ios-v3`（T81 曲风相关代码+测试+闸，需先获点头）、`docs/**`、`evidence/v3-M8-23/**`、`tools/gates/g34*`、`tools/dev/test_baseline.txt`。未动：旧线 `ios/`、`android/`、`desktop/`；未 `git add -A`；未改既有用户文件。
- 风险与未知（每条带建议）：
  1. **锁屏/来电打断/路由未验** — 新后端 AVAudioEngine 仍需真实系统打断/路由/锁屏验证；建议条件允许时补验，不要用本地/单测替代。
  2. **定时淡出精确时长未逐秒量** — 已验 UI 状态与音频淡出至静音；建议若要精确验收，用连续 20s 分窗采集对齐 t=60/90s。
  3. **T81 尚未落码**：影响面已报，需老板点头；建议先做“播放页曲风胶囊 + 技术事实挪音源详情 + 手改/锁定 UI + GenreStore 装配”，iTunes 兜底随后；避免一次改共享组件默认行为。
  4. **新下载来自 `playbackCache`**：同上一轮，下载当前播放歌曲时文件在 `Library/Caches/Media`；建议查缓存清理是否排除已下载记录。
  5. **T77/T79 旧缺项**：本轮只读复核 681 条 `fileTruth` cover 全 has、lyrics 全非空；19 首旧无词来源/手动写回入口未逐项重查，建议交付前需要时补。
  6. **T80 公开歌单列表尚未人工精选**，A1 仅证可达；实现需守请求预算、复用 PlaylistImportEngine。
  7. **当前工作区有旧未跟踪项与 `ios-v3/README.md` 旧修改**，不要整目录 add。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §0/§3 与 `docs/dev/v3-M8-23-plan.md` §11–§13；确认本会话无活跃 goal（旧 goal `goal-a2249367-...` 已 paused）。
2. 若老板已点头 T81：按 §3.4 影响面做最小切片（先 `CoverPane`/`SourceSheet`/`GenreStore` 装配/手改锁定 UI），本地 Core/UI 测试 + 新包 + 真机证据；否则继续补 T78 设备条件（锁屏/打断/路由）或按 §3 顺序做 T80。
3. 之后按 §3 顺序：T81 UI/装配 → T80 最小切片 → T76 需求/设计；逐项更新 plan/台账/证据/KB；上下文再 >80% 时按 §13 再次交接。

## 8 旧会话 goal 状态

- 旧会话 goal：`goal-a2249367-1e1a-4b7d-a7b9-8f03ddf8271a`；状态：**paused**（上一轮已确认 phase=paused、activation=disarmed）。本承接会话 `get_goal` 返回无 goal；不自动续跑。
