# HANDOFF · M8-23 落码中（2026-12-29 深夜，HEAD a74beab8）

## 0 一句话状态

本轮目标：老板 2026-12-29 六项优化（T76–T81）继续落码。当前完成度：**T78 歌词质量闸/时长闸已落码并通过 Core 测试 + 静态闸全绿；T77/T79 自动补全/回填代码已落并通过 Core 测试 + 静态闸；T78 seek 根因经真机受控复测改判为 AVPlayer/CoreMedia FLAC seek 问题（KB-0041，原 seektable 方案证伪、不落码）；T80/T81 需求门+设计草案已写，代码未动；T76 仍未开始**。**App 构建/CI/新功能真机验收均未跑**（本会话只跑了本地 Core 测试 1854/0、静态闸 66/66、真机只读取证/受控验证）；候选包/版本未出。证据：`evidence/v3-M8-23/README.md`、`evidence/v3-M8-23/t78-seek/controlled-2026-12-29.md`、`evidence/v3-M8-23/local-verification-2026-12-29.txt`；日志 `.tmp_t78/core_test_round*.log`、`.tmp_t78/gates_round2.log`；KB 41 张（新增 KB-0041，KB-0040 标 superseded，KB-0039 增补）。

## 1 本轮目标与非目标

- 要做什么：
  - T76 下载库非无损文件替换真无损（老板拍板：无真无损保留现状不删；有身份确认的真无损才替换并删旧；未来下载降档选项本轮不动）。
  - T77 下载完成自动内嵌歌词/封面/歌手/专辑；回填现有 680 条只补缺；手动“写回所选”保留。
  - T78 歌词错源/坏词 + 拖进度 seek 错位；宁缺勿错（无同版本词不显示错词/不拉伸）。
  - T79 缺失封面（与 T77 同链）。
  - T80 助眠钢琴（老板拍板 + 追加 3 条：自动抓公开助眠钢琴歌单且自动更新、不要 token、人工精选；UI 与助眠现有 UI 一致；必须能和其他白噪音叠加；设计由执行 Agent 自主，可自行调用/搜索 skill 改；顺序/随机不循环、播完停钢琴层、只缓存当前/下一首、不下载/不内嵌/不写标签、新“钢琴”分类、共用混音/音量/定时淡出）。
  - T81 播放页封面下风格标签（受控词表+单一 GenreStore；本地 GENRE + Last.fm/iTunes 兜底 + 手改/锁定；未知=未分类；技术事实挪“音源详情”）；Last.fm key 未到不阻塞。
- 明确不做：旧线 `ios/`、`android/`、`desktop/` 不改；不 `git add -A`（仓库里有大量 `.tmp_*`/音频/用户库/旧未跟踪证据）；未经身份确认不删用户文件；不做付费音频分类；不做 seektable 规范化/回填（已证伪）。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 改动：无；验证：—；证据：无；风险/阻塞：触发方式/Wi-Fi 约束/持久化未定；设备 34 首 MP3 含 9 首 SUNO/AI 与翻唱/R&B，必须身份闸，查不到就保留。老板已拍板“无真无损保留、有真无损替换并删旧”。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 改动：`ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/LocalLibrary+AutoFill.swift`（新）、`.../LocalLibrary/DownloadMetadataAutoFill.swift`（新）、`LocalLibrary.swift`（注入 lyrics/cover/images、tagFields 优先旁车封面 + sanitizedLyrics 坏词闸）、`LocalLibraryModels.swift`（`MetadataAutoFilling` 协议）、`ios-v3/App/AppContainer.swift`（注入 lyricsEngine/coverResolver/imageLoader；启动观察器；startDownloadTasks 移到同文件 extension 以满足 G06）、`LyricsParsing.lrcText`（新，唯一 LRC 渲染）、`LocalLibraryPolicies.Writeback.autoFillCoverMaxPixel`；测试：`WritebackBatchTests` +4 条（坏词不写回/好词保留/自动写回/坏词拒仍写封面/只补缺）。验证：Core 1854/0 已过（见 §5；最新一轮见下）。未做：App 构建/CI/真机、旧 680 实际回填计数证据。风险：自动补全为网络路径，需真机核验启动回填耗时/仅补缺行为/手动写回保留。
- [已实现待验] **T79 缺失封面** — 改动：同 T77 自动补全（`CoverResolver`→`RemoteImageLoading`→`Download/Cover` 旁车→记录 `track.coverURL` 指向本地旁车；tagFields 优先本地旁车；回填只补缺）；验证：Core 测试（T77 用例覆盖）；未做：构建/真机、旧 680 回填证据。
- [进行中] **T78 歌词错源/错位 + seek 修复** — 歌词部分已落码：`LyricsPolicy.qualityIssue`（长同文≥20 行/相邻同文≤300ms 重复≥5/非空≥16 行且不同文本≤max(3,行数/8)）、`isDurationCompatible`（差>4s 不同版本直接拒，**不再比例拉伸**）、`isTrustworthy`；`LyricsEngine` 本地/网络统一过闸、坏本地词回退网络、缓存命中复核；空态 `rejectedByQuality`/`rejectedByDuration` + 文案；写回前坏词过滤。测试：`LyricsPolicyTests`、`LyricsParsingTests`、`LyricsEngineTests`、`WritebackBatchTests`。**seek 部分未落码**：受控复测（KB-0041）推翻 KB-0040 seektable 归因（同一首 FLAC 25→249 点密 seektable 后 UI/音频仍 −5.1s；播放中拖 1:07 偏差 +7.5s；精确 seek 也 −12.1s；对照《眉南边》−0.7s），真因=AVPlayer/CoreMedia 播 FLAC 忽略 SEEKTABLE、按码率估算落点；修法待落：本地 FLAC 播放改 `AVAudioFile`+`AVAudioPlayerNode` 按采样帧定位（AVPlayer 留给在线/MP3/M4A），**不做** seektable 规范化/回填；验收：`ui_content_probe.py` 真机复验拖动误差 ≤0.5s + 大文件 seek 延迟。
- [未开始（需求门/设计已完成）] **T80 助眠钢琴** — 文档：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`（含老板追加 3 条、复用 PlaylistImportEngine/SleepEngine/SleepMixerLive/现有助眠 UI、最小切片、验收、非目标）；未做：只读验证公开歌单可达性（A1，守预算/不绕 403/429）、钢琴分类/层/队列/TTL 同步/过滤/缓存回退、与白噪音叠加/音量/淡出、真机。
- [未开始（需求门/设计已完成）] **T81 播放页曲风标签** — 文档：`docs/requirements/2026-12-29-播放页曲风标签.md`、`docs/design/2026-12-29-播放页曲风标签设计.md`；未做：受控词表/GenreStore、本地 GENRE 读取（FLAC/ID3/MP4）、播放页封面下曲风展示 + 技术事实挪“音源详情”、手改/锁定、iTunes 兜底/Last.fm（key 未到不阻塞）、测试真机。影响面≥2 模块，落码前先报影响面。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **验证当前批次**：先重跑最终本地判据并保存结果：
   - Core：`wsl bash -c 'cd /mnt/d/Projects/Private_music && export PATH=/home/zhou/swift/usr/bin:/usr/bin:/bin && export GIT_CEILING_DIRECTORIES=/mnt/d/Projects/Private_music/ios-v3/Packages && swift test --package-path ios-v3/Packages/JZCoreKit'`（必须加 `GIT_CEILING_DIRECTORIES`，否则 WSL 的 `git status` 在 /mnt/d 上会卡几分钟；不要用 `verify.sh` 的 describe 前置，同因）。
   - 静态闸：`python tools/gates/run_all.py`（首次 66 项红 4：G01/G03/G06/G35 已修，四道闸+考试单独通过；全量复跑进行中，见 §5）。
   - 然后走 App 构建/CI（`verify-fast`/`fast-ipa`）— 本会话未跑；AppContainer 的改动尚未经 Xcode 编译。
2. **T78 seek 修复（架构改动，先报影响面）**：在 `AudioPortLive`（唯一音频入口）里为本地 FLAC 增加 `AVAudioFile`/`AVAudioPlayerNode`（AVAudioEngine）后端，采样帧定位、`playerTime` 真实时钟、统一 `AudioPlayerEvent`；保留 AVPlayer 给在线/MP3/M4A；不要新增第二套播放状态机（KB-0009 单一真源）；用 `evidence/v3-M8-23/t78-seek/ui_content_probe.py` 真机复验拖动 0:37/1:07 误差 ≤0.5s、大文件 seek 延迟、后台/锁屏/睡眠/定时回归。**不要**做 seektable 规范化/回填（KB-0041 已证伪）。
3. **T77/T79/T78 歌词真机验收**：装包后核验：新下载完成自动写回（FLAC/MP3 标签可回读、封面/歌词旁车存在、记录 coverURL 本地）；旧 680 只补缺（不重写完整项）；坏词不进文件且界面不显示（3 首坏词回退网络/宁缺勿错）；手动写回仍可用；离线封面可见。
4. **T76**：补需求/设计（触发方式、Wi-Fi 约束、持久化检查结果、身份闸、替换/删旧原子性），老板拍板口径见 §1；再落码+测试+真机。
5. **T80/T81**：按需求/设计草案落码；T80 先做公开歌单只读探测（A1）与最小切片（1 源 + 白噪音叠加 + 共享音量/淡出/定时），T81 先做词表/GenreStore/标签读取。
6. 收尾未做：版本号/CHANGELOG/最终出包/双裁判/证据包/提交（本轮无包无 release）；所有改动尚未 `git commit`/push。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ HEAD `a74beab8`（v2.5.22 (29) r38 已交付）；**本轮改动未提交**（无新包/无新 release）。
- 主要未提交文件（**不要 git add -A**）：
  - 产品代码（已修改）：`ios-v3/App/AppContainer.swift`；`ios-v3/Packages/JZCoreKit/Sources/JZCore/{FailureCopy,Lyrics,LyricsParsing,LyricsPolicy}.swift`；`.../Policies/{LocalLibraryPolicies,LyricsPolicies}.swift`；`.../JZDomain/LocalLibrary/LocalLibrary.swift`、`LocalLibraryModels.swift`；`.../JZDomain/Lyrics/{LocalLyricsSource,LyricsEngine}.swift`；测试 `Tests/JZCoreTests/{LyricsParsingTests,LyricsPolicyTests}.swift`、`Tests/JZDomainTests/{LyricsEngineTests,WritebackBatchTests}.swift`；`tools/dev/test_baseline.txt`。
  - 产品代码（新增）：`.../JZDomain/LocalLibrary/LocalLibrary+AutoFill.swift`、`.../JZDomain/LocalLibrary/DownloadMetadataAutoFill.swift`。
  - 文档/证据（新增/修改）：`docs/requirements/2026-12-29-助眠钢琴.md`、`2026-12-29-播放页曲风标签.md`；`docs/design/2026-12-29-助眠钢琴设计.md`、`2026-12-29-播放页曲风标签设计.md`；`docs/dev/v3-M8-23-plan.md`（仍为未跟踪，§10 为本轮进度）；`docs/knowledge/paths/KB-0039…`（增补）、`KB-0040…`（标 superseded）、`KB-0041-avplayer-flac-seek-ignores-seektable.md`（新）；`docs/knowledge/index.json`；`evidence/v3-M8-23/t78-seek/` 新增脚本与 `controlled-2026-12-29.md`；`docs/dev/HANDOFF.md`（本文件）。
  - 其他上一轮遗留未跟踪项（`.tmp_*`、`evidence/v3-M7/...`、`archive/apk`、`ios-v3/README.md` 修改 等）与本轮无关，不要混提交。
- 手机与真机状态：iPhone 15 `00008120-0014286E36C2601E` 在线，r38 已装；本轮真机只做只读取证/受控换文件测试，**《别离开.flac》已还原为原始稀疏文件**（38191962 B，sha256 `9bbf5af793a0aafa86b2b01fa98adba104056df4e4be8ca30868edb6e5265542`），App 已 force-kill 停止播放；无新包装机。参考音频/截图/探针 RTP 在 `.tmp_t78/`（未入库，含受控实验副本 `bielikai_dense.flac`、`bielikai_ref.flac`）。

## 5 已验证据 / 判据

- Core（WSL Swift 6.0.3，`JZCoreKit`）：**round7 1854 tests / 0 failures**（2026-12-29 23:46，最终代码，含本轮全部改动+测试；此前 round5 亦 1854/0；round6 曾出现 1 条与本次改动无关的 StreamEngine 时序用例偶发失败 `testDownloadQualityKeepsThreeCandidateCapWhenFirstBatchMeetsRequestedTier`，单测重跑通过（`core_test_round6_recheck.log`），随后 round7 全量 0 failures）。`tools/dev/test_baseline.txt` 已更新 1846→1854（含注释）。
- 静态闸：首次全量 66 项 62 绿 / 4 红（G01 内联 60_000、G03 三处 `try?`、G06 AppContainer 409 行、G35 缓存锚点行）；已修并单独跑过 G01/G03/G06/G35+各自考试全绿；**最终全量 `python tools/gates/run_all.py` = 全绿 33 道闸 + 33 场考试 = 66 项（604.7s）**；摘要见 `evidence/v3-M8-23/local-verification-2026-12-29.txt`。
- App 构建/CI：**未跑**（verify-fast/fast-ipa 未触发）；真机：本轮只读受控验证（见下），新功能未装机验证。
- 真机受控验证（seek）：`evidence/v3-M8-23/t78-seek/controlled-2026-12-29.md` — 原始稀疏《别离开》UI 0:45↔39.91s（−5.1s）；密 seektable 同路径 0:45↔39.85s（仍 −5.1s）；密文件播放中拖 1:07：UI 1:09↔76.52s（+7.5s）；密文件快照 0:37 恢复（零容差）：UI 0:45↔32.92s（−12.1s）；对照《眉南边》：UI 2:13↔132.27s（−0.7s）；两帧间隔 3s 偏差一致。→ KB-0041（KB-0040 superseded）。设备文件已还原并核对 sha256。
- KB：`python tools/dev/kb.py check` 通过（41 张）。

## 5b 本轮 KB

- 开工查：`kb.py search 无损/歌词/封面/内嵌/助眠/标签`（见 plan §0）。
- **KB 本轮：新增 KB-0041**（AVPlayer/CoreMedia 播 FLAC 的 seek 落点与 currentTime 不一致、忽略 SEEKTABLE；密 seektable/精确 seek 不修；AVAudioFile 采样级准确；含真机受控复测数字与上游旁证）；**KB-0040 标 superseded**（原“稀疏 seektable”归因被证伪，保留历史）；**KB-0039 增补落码小节**（质量闸/时长闸/写回闸/测试）。`kb.py check` 通过（41 张）。T80/T81 的需求/设计文档不改变知识口径，不新增卡；本轮不沉默跳过。

## 6 允许改 / 未动文件 / 风险

- 允许改（按老板拍板）：`ios-v3` 中下载/本地库/歌词/封面/播放页/助眠相关代码 + 测试 + 闸 + 文档；`docs/**`、`evidence/v3-M8-23/**`、`CHANGELOG.md`。未动：旧线 `ios/`、`android/`、`desktop/`；用户文件未经身份确认未删；音频/用户库未入库；未 `git add -A`。
- 风险与未知（每条带建议）：
  1. **AppContainer/新增文件未经过 Xcode 编译** — 建议下一轮先跑 verify-fast（或本机 xcodebuild），再真机；若编译失败优先看 `LocalLibrary+AutoFill` 的 Swift 6 actor 隔离/`MetadataAutoFilling` 协议可见性。
  2. 自动补全在启动时可能对 ~23 个缺项发网络请求，无 UI 进度；**风险=用户刚启动就联网/耗时** — 建议真机测启动后 5–10s 行为与日志 `metadata.backfill-done selected=`，并在网络差时确认失败不写坏数据。
  3. 自动补全网络请求的预算/身份/限流：封面走 CoverResolver（已有预算/缓存），歌词走 LyricsEngine（每源 2.5s/总 8s）；但旧 680 回填若同时逐首触发可能放大约 20 首请求；建议串行（现状为串行）并观察耗时/失败缓存。
  4. `LocalLibrary.tagFields` 现在优先读取旁车封面（即使 `coverURL` 是远端）；对只有远端 URL 且无旁车的记录不受影响；真机需核对封面显示/对齐不误报。
  5. T78 seek 修复是共享 `AudioPortLive` 改动（音乐播放/后台/锁屏/睡眠仲裁）；建议单独作为一类风险提交与出包，按影响面先报（至少播放、睡眠混音、后台/锁屏、预取）。
  6. T80 公开歌单可达性/风控未实测（A1）；建议只读单探针、遇 403/429/验证码立即停并记录，失败平台跳过；T81 Last.fm key 未拿到，先用本地+iTunes+手改。
  7. 设备上《别离开.flac》已还原；`.tmp_t78/bielikai_dense.flac` 是实验副本，不要误当产品文件提交。
  8. G06 已为 AppContainer 腾行（startDownloadTasks 挪到同文件 extension 顶部）；如继续加线会再超 400，建议后续拆到 `AppContainer+*.swift` 并登记 pbxproj。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §3 与本文件 §5；看 `.tmp_t78/core_test_round6.log`、`core_test_round6_recheck.log`、`.tmp_t78/gates_round2.log`，必要时按 §3 命令复跑 Core/闸确认全绿（注意 `GIT_CEILING_DIRECTORIES`）。
2. 先做 T78 seek 修复或先做真机/CI 验证（建议顺序：先跑 CI 验证本轮已落后再把 T78 seek 作为独立风险片实现；用 `evidence/v3-M8-23/t78-seek/ui_content_probe.py` 验收 ≤0.5s）。
3. T77/T79/T78 歌词真机验收 → T76 需求/落码 → T80/T81 按需求/设计落码；每项更新 plan/台账/证据/KB；上下文 >80% 再交接（`ceo_new_session(project:"Private_music")`）。

## 8 旧会话 goal 状态

- goal：无（未创建/`get_goal` 为 null）；状态：none；旧会话不自动续跑。新会话开工前确认旧会话已停；同一任务只允许一个活跃会话。
