# HANDOFF · M8-23 落码与 T78 seek 真机复测（2026-12-30 00:40，HEAD b483f112 + 未提交 docs）

## 0 一句话状态

本轮目标：老板 2026-12-29 六项优化（T76–T81）继续落码，按 HANDOFF §3/§7 先跑 CI 编译验证本轮改动，再推进 T78 seek / T80 / T81 / T76。当前完成度：**T77/T79 自动补全已落码且真机启动只补缺观察到（《别离开》封面+歌词）；T78 歌词闸已落码，T78 seek 后端已落码 + 真机同刻复测通过（−0.16s / −0.02s，旧 AVPlayer −5.1/+7.5s 不再复现）；T80 A1 只读探测通过（网易/QQ 公开歌单均 200、无 token）；T81 第一切片已落码（受控词表+GenreStore+本地 GENRE 读取，Core 1880/0）；T76 仍未开始；T81 UI/外部补全与 T80 最小切片未做。** CI：verify-fast #79/#81/#82 全绿、fast-ipa #38/#40 编译成功（#39 的 `AVMetadataKey.commonKeyGenre` 失败已修，head `b483f112` 的 verify-fast #82（gates 66/66 + logic 1880/0 + adapters 40/0）与 fast-ipa #40 均 success）。版本号/最终包/Release/双裁判未做。

## 1 本轮目标与非目标

- 要做：T78 seek 修复（KB-0041：本地 FLAC 改 `AVAudioFile`+`AVAudioPlayerNode`，**不做** seektable 规范化/回填）；先 CI 编译验证本轮落码；推进 T80 A1、T81 词表/GenreStore/GENRE 读取；T76 未开始。
- 明确不做：旧线 `ios/`、`android/`、`desktop/`；不 `git add -A`；不做 seektable 规范化/回填；未获身份确认不删用户文件；本轮无版本号/无最终包/无 Release。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 需求/设计/落码均未做；老板拍板：无身份确认的真无损保留现状不删、有确认的真无损才替换并删旧；未来下载降档选项本轮不动。阻塞/待定：触发方式、Wi-Fi 约束、持久化、替换/删旧原子性；设备 34 首 MP3 含 9 首 `SUNO V5` 与多首翻唱/R&B。老板已拍板口径见 plan §9.1。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 落码 `a39cc068`（`LocalLibrary+AutoFill`、`DownloadMetadataAutoFill`、AppContainer 注入）。真机 `5cb67bf9` 包启动后只读观察：Cover 680→681、Lyrics 662→663，《别离开》coverURL 指本地旁车、`hasCoverSidecar=true`、`hasLyricsSidecar=true`、lyrics 827 字（`evidence/v3-M8-23/device/backfill-2026-12-30.md`）。未验：新下载完成即时写回、3 首坏词界面拦截、全部旧缺项清单。
- [已实现待验] **T79 缺失封面** — 同 T77 链路；《别离开》缺封面已在真机补成本地旁车。未验：新下载即时补封面。
- [已实现待验] **T78 歌词质量闸 + seek** — 歌词：`a39cc068`（`LyricsPolicy.qualityIssue`、`isDurationCompatible` 宁缺勿错不拉伸、缓存复核、坏词不进写回）。seek：`5cb67bf9`（`JZAudio/LocalLosslessAudioPlayer.swift` + `AudioPortLive` 本地 FLAC 分流 + `JZCore/Policies/LocalLosslessPlaybackPolicies.swift` + G34 R6 锚点/红例 4 条；Core 注意 1880/0）。真机 2026-12-30 00:29 安装 `5cb67bf9`（fast-ipa #38 签名包）：同刻截屏+系统音频互相关（corr 0.998–0.999）：`load(at:37)` 预期 38.74 ↔ 实测 38.58（**−0.16s**）；播放中点进度条到 1:07（目标 67.51s）落点 **67.49s**（**−0.02s**）；旧 AVPlayer −5.1/+7.5/−12.1s 不再复现（`evidence/v3-M8-23/t78-seek/device-verify-2026-12-30.md`）。未验：24bit/96k《眉南边》、大文件 seek 延时计时、后台/锁屏/定时/打断/路由回归、在线 MP3/AVPlayer 真机回归。
- [未开始（需求门/设计完成；A1 已过）] **T80 助眠钢琴** — 文档：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`。A1 只读探测（2026-12-30，各 1 次匿名 GET，共 2 次外部请求，无 token/Cookie）：网易 `12543759330`《【纯音乐】钢琴治愈助眠》HTTP 200 / trackCount 168；QQ `7796524496`《舒缓助眠｜带您进入梦乡的钢琴曲》HTTP 200 / payload 30 首（`evidence/v3-M8-23/t80-piano/`）。未做：分类/层/队列/TTL 同步/过滤/缓存回退、与白噪音叠加/音量/淡出、真机、完整初始歌单名单人工精选。
- [进行中] **T81 播放页曲风标签** — 需求/设计：`docs/requirements/2026-12-29-播放页曲风标签.md`、`docs/design/2026-12-29-播放页曲风标签设计.md`。**第一切片已落码 `da96e048`**：`JZCore/GenreVocabulary.swift`（受控词表/别名/ID3 数字码/最多 3/未分类）、`GenrePolicies.storePath=Data/GenreStore.json`、`JZDomain/Genre/GenreStore.swift`（唯一真值：用户锁定 > 本地 GENRE > 外部只补缺；`storeExternal` 不覆盖）、`LocalFileFacts.genre`（Codable 兼容）、FLAC VORBIS GENRE / ID3 TCON / MP4 ©gen·gnre 读取；测试 +18（GenreVocabularyTests 5 / GenreStoreTests 8 / GenreTagReadTests 5），Core 1880/0。`b483f112` 移除不存在的 `AVMetadataKey.commonKeyGenre` 兜底（GENRE 只走自有解析）。未做：播放页封面下曲风胶囊、技术事实挪“音源详情”、手改/锁定 UI、iTunes/Last.fm 适配器、真机/UI 验收。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **CI 已全绿（head `b483f112`）**：verify-fast #82（run 52565119226；gates 66/66 + logic 1880/0 + adapters 40/0）与 fast-ipa #40（run 52565128653）均 success；无需再复核（run/jobs JSON 在 `evidence/v3-M8-23/ci/`）。
2. **提交本轮 docs/evidence/KB**：当前工作区有本轮未提交的 `docs/dev/HANDOFF.md`、`docs/dev/v3-M8-23-plan.md`、`docs/knowledge/**`（KB-0041/0042、index）、`evidence/v3-M8-23/**`（README、ci/、device/、t80-piano/、t78-seek 新增 md/脚本）；不要 `git add -A`（仓库有大量 `.tmp_*`/旧未跟踪项）。提交并 push `fix/m811`。
3. **T78 残留真机回归**：24bit/96k FLAC（《眉南边》）播放/seek、大文件 seek 延时、后台/锁屏/静音/定时/来电打断/耳机路由切换；在线 MP3/AVPlayer 真机回归。需要新包（head ≥ `b483f112`）时按 CI fast-ipa artifact → `python tools/dev/qn_sign.py pipeline <ipa> --out .tmp_t78/signed` 签名安装；注意当前设备装的是 `5cb67bf9` 包（不是 `b483f112`）。
4. **T77/T79 残留真机验收**：新下载完成即时写回触发（FLAC/MP3 标签/旁车/记录 coverURL 本地）、3 首坏词（眉南边/平凡的一天/空壳）界面不应显示坏词、手动“写回所选”仍可用、离线封面可见。
5. **T81 后续**：播放页曲风胶囊 + 技术事实挪“音源详情”（影响面 ≥2 模块，落码前先报影响面）；手改/锁定 UI；iTunes 兜底适配器（Last.fm 等 key）；`GenreStore` 装配进 AppContainer 与本地文件 GENRE 首次读取触发；测试/闸/真机。
6. **T80 最小切片**：`SleepCategoryID.piano` + 1 个公开歌单源（如网易 12543759330 / QQ 7796524496 二选一，初始名单再人工精选 3–5 个）+ TTL/缓存回退 + 与白噪音叠加（复用 SleepEngine/SleepMixerLive/PlaylistImportEngine）+ 只缓存当前/下一首；真机。
7. **T76**：补需求/设计（触发方式、Wi-Fi、持久化、身份闸、替换/删旧原子性）。
8. 收尾未做：版本号/CHANGELOG/最终出包/双裁判/Release/飞书群（本轮无包无 release）；Linux 本地 gates 全量未在本轮重跑（只跑了 G01/G03/G06/G27/G34 + G34 考试；CI #79/#81 gates 66/66 已绿）。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ HEAD `b483f112`（已 push；origin/fix/m811 同步）。本轮提交：`a39cc068`（T77/T79/T78 歌词落码）→ `780240cd`（docs/evidence/KB）→ `5cb67bf9`（T78 seek 后端）→ `1ccf496f`（StreamEngine 保序修 CI 偶发）→ `da96e048`（T81 第一切片）→ `f1d3eaa8`（G06 回 400 行）→ `b483f112`（移除 commonKeyGenre）。
- 未提交：本轮新写的 docs/evidence/KB（见 §3.2）。
- 版本/构建：`2.5.22 (29)` 未改；未出新候选包/Release。已下载并签名安装到设备的临时包：fast-ipa #38（run 52560020786，head `5cb67bf9`，iPad/iPhone 未签名 IPA → 全能签签名 `JZ 音乐_2.5.22_20261230002931.ipa`，安装日志 `evidence/v3-M8-23/device/install-t78-sign.log`）。
- 手机与真机状态：iPhone 15 `00008120-0014286E36C2601E` 在线（USB，iOS 27.2.1）；设备当前装的是 `5cb67bf9` 包（版本号仍 2.5.22 (29)，**不是** `b483f112`）；App 已 `device_kill_app.py` 停止；《别离开.flac》未被本会话改动（仍原始稀疏 FLAC 38,191,962 B，sha256 `9bbf5af7…`）；设备 `Downloads.json` 681 条（680 localFile + 1 network）、Cover 681、Lyrics 663（启动回填加 1 封面/1 歌词）。参考音频/截图/RTP 在 `.tmp_t78/`（未入库）。

## 5 已验证据 / 判据

- 本地（WSL Swift 6.0.3）：Core/Domain **1880/0**（2026-12-30 00:08，含 7 条 LosslessPolicy + 18 条 Genre + 1 条 StreamEngine 保序回归；之后 `b483f112` 只改 `LocalLibraryLive.swift`（JZPlatform，不在 JZCoreKit 测试范围），未再跑 Core）；`tools/dev/test_baseline.txt` min_tests=1880；`python tools/dev/kb.py check` → 42 张通过；G01/G03/G06/G27/G34 + G34 考试通过（`b483f112` 前后已跑；全量 gates 66/66 见 CI #79/#81 gates）。
- CI：verify-fast **#79**（780240cd）success（gates 66/66 + logic 1854/0 + adapters 40/0）；verify-fast **#80**（5cb67bf9）gates/adapters success、logic failure（StreamEngine 偶发，已修 KB-0042）；verify-fast **#81**（f1d3eaa8）**全绿**（Core 1880/0）；fast-ipa **#38**（5cb67bf9）**success**（Xcode device Release 编译 + 出包闸）；fast-ipa **#39**（f1d3eaa8）failure（`AVMetadataKey.commonKeyGenre` 不存在）→ `b483f112` 修；**verify-fast #82 / fast-ipa #40（b483f112）结果未取**。run/jobs JSON 在 `evidence/v3-M8-23/ci/`。
- 真机：`5cb67bf9` 包（2026-12-30 00:29:51 安装）——T78 seek 同刻复测（`t78-seek/device-verify-2026-12-30.md`）：load(at:37) −0.16s、播放中 seek 到 1:07 −0.02s（旧 AVPlayer −5.1/+7.5/−12.1s 不复现）；T77/T79 启动只补缺（`device/backfill-2026-12-30.md`）：Cover 680→681、Lyrics 662→663、《别离开》本地旁车+lyrics 827 字。
- 独立裁判：未做（本轮无候选冻结/无最终包）。

## 5b 本轮 KB

- 开工查：`kb.py search 候选 / 时序 / 下载选档`（命中 KB-0024/0037/0033/0015/0007/0022）。
- **KB 本轮：已更新 KB-0041（落码 + CI 编译 + 真机复验数字，状态由待落码→已落码待部分回归）+ 新增 KB-0042（verify 任务组按完成顺序返回导致下载同档候选抖动；CI #80/本地偶发根因与保序修法）**；KB-0040 保持 superseded；`kb.py check` 通过（42 张）。
- T80 A1 探测与 T81 第一切片属于功能/一次性探测，无新非显然根因，不另写卡（T81 GENRE 读取/T CON 数字码属于实现口径，归需求/设计/测试）。

## 6 允许改 / 未动文件 / 风险

- 允许改：`ios-v3`（下载/本地库/歌词/封面/播放/助眠/播放页/曲风相关代码+测试+闸）、`tools/gates/g34*`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/v3-M8-23/**`。未动：旧线 `ios/`、`android/`、`desktop/`；旧 `changelog` 未改；未 `git add -A`。
- 风险与未知（每条带建议）：
  1. **fast-ipa #40 / verify-fast #82 结果未知** — 建议先核对全绿再开新功能；失败先看 artifact（`LocalLibraryLive.swift` 的 `commonKeyGenre` 已移除，其它 T81 代码未被 Xcode 编译验证过——T81 新增 Core/Domain 文件只在 Linux 编译，iOS 端 `GenreStore`/`GenreVocabulary` 尚未经 Xcode 编译）。
  2. **设备装的是 `5cb67bf9` 包**（不含 `b483f112` 的 commonKeyGenre 修正，也不含 T81 修正后的 JZPlatform 代码；T78/T77/T79 验证有效）— 建议后续新包重新签名安装再补验 T81/真机回归。
  3. T78 seek 残留：24bit/96k 其它 FLAC、大文件 seek 延时、后台/锁屏/定时/打断/路由、在线/MP3 未真机回归 — 建议按设备风险点逐条补验；AVAudioEngine 与 SleepMixerLive 同为 AVAudioEngine，睡眠混音仲裁下先后启动（arbiter 让位时 sleep mixer stopAll），并发同时运行的担忧需真机确认（本轮未验睡眠与本地 FLAC 同用）。
  4. T77/T79 启动回填在真机只看到《别离开》一个缺口被补（Cover/Lyrics +1）；19 首无词/3 首坏词/旧 680 的逐项结果未核对 — 建议只读比对修复前后记录/旁车清单；自动补全的网络请求预算/耗时尚无真机计时。
  5. T81 `GenreVocabulary` 的别名/ID3 映射是首版；Last.fm key 未到、iTunes CN 覆盖差；`GenreStore` 尚未装配进 AppContainer/没有 UI 入口 — 建议先做播放页胶囊+音源详情+手改入口最小切片，再考虑外部补全。
  6. T80 A1 只证明了网易/QQ 公开歌单端点匿名 200（2 次请求），全量曲目需要现有引擎的 song/detail 批量请求，成本/分页未测；初始歌单人工精选名单未定 — 建议实现时只用现有 `PlaylistImportEngine` 并记录请求预算。
  7. 设备 App 已停，但安装了开发用同版本号包；后续出最终包前注意版本号/CHANGELOG/Release 流程与真机当前数据（681 条/旁车数变化）。
  8. 大文件限制：`LocalLosslessAudioPlayer` 已按 `UInt32.max` 帧分块排程，但超长文件/多段未真机测；`AVAudioEngine` 中断恢复走“重建图+从 cachedFrame 续播”，真机未验。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §0/§3/§5 与 `docs/dev/v3-M8-23-plan.md` §11；`kb.py search` 查 KB-0041/0042；确认旧会话 goal 无/paused（本会话无 goal）。
2. 先核对 CI（head `b483f112`）：verify-fast #82（run 52565119226）与 fast-ipa #40（run 52565128653）是否全绿；然后提交工作区未提交的本轮 docs/evidence/KB（按路径 add，不要 `git add -A`）并 push。
3. 之后按 §3 顺序：T78 残留真机回归（需新包则 fast-ipa artifact + `qn_sign.py pipeline`）→ T77/T79 真机验收 → T81 UI/装配 → T80 最小切片 → T76 需求/设计。

## 8 旧会话 goal 状态

- goal：无（未创建；`get_goal` 为 null）；状态：none；旧会话不自动续跑。新会话开工前确认旧会话已停；同一任务只允许一个活跃会话。
