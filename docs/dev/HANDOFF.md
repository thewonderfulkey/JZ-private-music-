# HANDOFF · M8-23 真机残留回归与 T77/T79/T78 证据（2026-12-30 01:20，HEAD 4b0a0ffc）

## 0 一句话状态

本轮目标：按上一轮 HANDOFF §3/§7 继续 M8-23；本轮先安装最新 r40（`b483f112`）包，补验 T78 残留（24bit/96k、后台、静音、本地/在线 MP3）、T77/T79 新下载即时写回与 3 首坏词界面，并更新 plan/台账/证据/KB。当前完成度：**T78 已验 24bit/96k、大文件 seek、后台、静音、本地/在线 MP3（未验：锁屏/定时/打断/路由）；T77/T79 新下载即时写回真机通过，启动回填替换了 2 首坏词旁车，空壳 UI 拦截通过；T81 仍只有第一切片代码（UI/装配/iTunes 未做）；T80 仍只有需求/A1；T76 未开始。** 本轮无新代码、无新包、无新 CI；HEAD `4b0a0ffc` 已 push `fix/m811`。验证证据均在 `evidence/v3-M8-23/`。

## 1 本轮目标与非目标

- 要做：在 r40（`b483f112`）包上补 T78 残留回归、T77/T79 新下载即时写回与坏词界面、逐项更新 plan/台账/证据/KB、提交并 push。
- 明确不做：本轮不写 T81/T80/T76 代码；不 `git add -A`；不动用户库（仅 1 次临时测试下载并已删除）；不伪造锁屏/定时/打断/路由证据；不做版本号/最终包/Release/双裁判。

## 2 任务台账（逐项，不得省略）

- [未开始] **T76 无损升级** — 仍只有老板口径（无真无损保留、不删；身份确认的真无损才替换并删旧）；需求/设计/落码均未做。阻塞：触发方式、Wi-Fi 约束、持久化、替换/删旧原子性。
- [已实现待验] **T77 下载完成自动内嵌/回填** — 落码 `a39cc068`。本轮 r40 真机：新下载网易 Timber（标准 128K）681→682，2.5s 内自动写回：`fileTruth.cover=has`、`hasCoverSidecar/hasLyricsSidecar=true`、记录 `coverURL` 本地旁车，MP3 `mutagen` 读到 `TIT2/TALB=Timber`、`TPE1=CDM Project`、`USLT` 3,084 字、`APIC` 306,340 B；测试下载已删除，库回 681、记录/旁车/缓存无残留。另有 r38 启动回填替换 2 首坏词旁车（眉南边 70 行/62 种、mtime 00:30:26；平凡的一天 32 行/25 种、mtime 00:30:00）。未验：旧缺项逐项清单、手动“写回所选”入口。
- [已实现待验] **T78 歌词质量闸 + seek** — 落码 `a39cc068` / `5cb67bf9`。本轮 r40 真机：24bit/96k《眉南边》seek 0:37 落点 37.094s vs 37.066s（**+0.028s**，corr 0.995）、1:30 落点 89.970s vs 90.054s（**−0.084s**，corr 0.991）；74.5MB 大文件 seek ≤0.10s 高置信对齐；后台 9s 持续播放（corr 0.98–0.997）；静音键 6s 仍按 1s/s 播放（corr 1.000）；本地 MP3《同桌的你》seek 60s +0.008s（corr 0.995）；在线 MP3《Timber》网易 320k seek 60s −0.056s（corr 0.998）。坏词：眉南边/平凡的一天旁车已正常；空壳仍 64 行/2 种，UI 显示「暂无歌词（词源内容异常，已拦截）」。**未验**：锁屏、定时、来电/系统音频打断、耳机/蓝牙路由切换。
- [已实现待验] **T79 缺失封面** — 与 T77 同一链路。本轮真机新下载 Timber 即时补封面 `Download/Cover/netease_1340890767.jpg`，记录 `coverURL` 本地化、`fileTruth.cover=has`、APIC 306,340 B；测试下载与旁车已清理，库回 681。未验：全部旧缺项逐项清单；只读复核 681 条 completed `fileTruth.cover` 全为 `has`、`lyrics` 全非空。
- [未开始（需求门/设计完成；A1 已过）] **T80 助眠钢琴** — 需求/设计在 `docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`；A1 只读探测网易 `12543759330`、QQ `7796524496` 各 1 次匿名 GET 均 200（`evidence/v3-M8-23/t80-piano/`）。代码未动：分类/层/队列/TTL 同步/过滤/缓存回退、与白噪音叠加/音量/淡出、真机、初始 3–5 歌单人工精选。
- [进行中] **T81 播放页曲风标签** — 需求/设计完成；第一切片代码 `da96e048`（`GenreVocabulary`、`GenrePolicies`、`GenreStore`、`LocalFileFacts.genre`、FLAC/ID3/MP4 GENRE 读取；Core 1880/0）。未做：播放页封面下曲风胶囊 + 技术事实挪“音源详情”、手改/锁定 UI、iTunes 兜底适配器、`GenreStore` 装配进 AppContainer/首次本地 GENRE 读取、UI 测试与真机。**落码前需先报影响面**。
- [未开始] 收尾：版本号/CHANGELOG/最终出包/双裁判/Release/飞书群（本轮无候选冻结）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **设备已装最新 r40 包**（`b483f112` / fast-ipa #40 签名包，00:51:41 安装），**App 已 force-kill 停止**。库 681 条（测试下载已清理；`Documents/Data/Downloads.json` 681；Cover/Lyrics 计数约 681/663，旁车替换不增计数）。设备状态变化：本轮正常播放更新了最近播放/历史；临时下载并删除了 `netease_1340890767.mp3`（记录/旁车/缓存均已无残留）。未修改既有用户文件。
2. **工作区**：分支 `fix/m811` @ HEAD `4b0a0ffc`（已 push）。未提交：`ios-v3/README.md` 是本轮之前就存在的修改，**不是本轮**，不要混提交；大量旧未跟踪 `.tmp-*`/`.tmp_t78/` 等不要 `git add -A`。本轮 docs/evidence/KB 已随 `4b0a0ffc` 提交。
3. **T78 残留未验**：锁屏（需解锁，可能要机主 Face ID/密码）、助眠/定时与 AVAudioEngine 同用、来电/系统音频打断（无来电/第二路音频）、耳机/蓝牙路由切换（无硬件）。需要设备条件；不要伪造。
4. **T81 下一步（优先候选）**：先报影响面（播放页/音源详情/本地标签读取/AppContainer/新增曲风编辑 UI，≥2 模块），再做最小切片：`GenreStore` 装配、播放页封面下曲风胶囊（1–3 个/未分类）、技术事实挪“音源详情”（SourceSheet 补来源平台/品质/下载状态）、手改/锁定 UI、随后 iTunes 兜底；需要新包 + CI + 真机/UI 证据。
5. **T80 最小切片**：`SleepCategoryID.piano` + 1 个公开歌单源（网易/QQ 二选一，初始 3–5 歌单人工精选）+ TTL/缓存回退 + 与白噪音叠加（复用 SleepEngine/SleepMixerLive/PlaylistImportEngine）+ 只缓存当前/下一首；真机。
6. **T76**：需求/设计（触发方式、Wi-Fi、持久化、身份闸、替换/删旧原子性）；需要老板口径或明确默认。
7. **T77/T79 残余**：手动“写回所选”入口回归、旧缺项逐项清单（当前只读核对 681 条 completed 的 fileTruth：cover 全 has、lyrics 全非空）；如需可补做。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811` @ HEAD **`4b0a0ffc`**（已 push）。此前提交链：`a39cc068` → `780240cd` → `5cb67bf9` → `1ccf496f` → `da96e048` → `f1d3eaa8` → `b483f112` → `ae145e7a` → 本轮 `4b0a0ffc`。
- 版本/构建：`2.5.22 (29)` 未改；未出新候选包/Release。设备安装的是 fast-ipa #40（run 52565128653，head `b483f112`，`JZ-Music-v2.5.22-b483f11-r40-ios-unsigned.ipa`；签名包在 `.tmp_t78/signed_r40/`，日志 `evidence/v3-M8-23/device/install-r40-sign.log`）。
- 手机：iPhone 15 `00008120-0014286E36C2601E` 在线（USB，iOS 27.2.1）；App 已停止。库 681 条 completed；本轮测试下载清理后无 `netease_1340890767` 记录/旁车/缓存。

## 5 已验证据 / 判据

- 本地：本轮未改产品代码，未重跑 Swift tests/全量 gates；只跑 `python tools/dev/kb.py check` → **42 张通过**。上一轮基线：Core 1880/0、gates 66/66、adapters 40/0（CI #82），本轮未变。
- CI：verify-fast #82（head `b483f112`，gates 66/66 + logic 1880/0 + adapters 40/0）success；fast-ipa #40（run 52565128653，head `b483f112`）success；本轮无新代码/新 CI。
- 真机（r40 / b483f112）：
  - T78：`evidence/v3-M8-23/t78-seek/device-regression-2026-12-30-r40.md` + JSON/截图；24bit/96k seek（+0.028s/−0.084s）、大文件 ≤0.10s、后台 9s、静音 6s、本地 MP3 +0.008s、在线 MP3 −0.056s。
  - T77/T79：`evidence/v3-M8-23/device/t77-t79-2026-12-30.md` + `t77-t79-new-download-2026-12-30.json` + 截图；新下载 681→682→删回 681；内嵌 TIT2/TPE1/TALB/USLT/APIC 实证；空壳 UI 拦截。
  - 坏词：`evidence/v3-M8-23/device/bad-lyrics-2026-12-30.json`；眉南边/平凡的一天旁车被启动回填替换（00:30），空壳仍坏但拦截。
- 独立裁判：未做（无候选冻结/无最终包）。

## 5b 本轮 KB

- 开工查：`kb.py search seek/后台/中断/曲风/下载/播放缓存`；读 KB-0041/KB-0039/KB-0037/KB-0033。
- **KB 本轮：已更新 KB-0041（24bit/96k、后台、静音、本地/在线 MP3 seek 真机证据）与 KB-0039（启动回填替换 2 首坏词、空壳 UI 拦截、新下载写回）；`kb.py check` 通过（42 张）。** 本轮无新增卡；未新增的原因：其余为验证结果/证据记录，已并入既有卡。

## 6 允许改 / 未动文件 / 风险

- 允许改：`ios-v3`（下载/本地库/歌词/封面/播放/助眠/播放页/曲风相关代码+测试+闸）、`tools/gates/g34*`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/v3-M8-23/**`。未动：旧线 `ios/`、`android/`、`desktop/`；未 `git add -A`；未改既有用户文件。
- 风险与未知（每条带建议）：
  1. **锁屏/定时/打断/路由未验** — 新后端是 AVAudioEngine，仍需真实系统打断/路由/锁屏验证；建议条件允许时补验，不要用本地/单测替代。
  2. **新下载来自 `playbackCache`**：下载当前正在播放的歌曲时记录 `origin=playbackCache`、文件在 `Library/Caches/Media`，标签直接写回缓存；删除记录时缓存一并清理。是否会被系统缓存清理保护尚未验证；建议查缓存清理是否排除已下载记录。
  3. **T81 尚未装配**：GenreStore 尚未进 AppContainer/无 UI，第一切片不等于功能可验收；建议下一步先报影响面再做播放页/音源详情/手改 UI。
  4. **T77/T79 旧缺项**：本轮只读复核 681 条 `fileTruth` cover 全 has、lyrics 全非空；19 首旧无词来源/手动写回入口未逐项重查，建议如交付前需要再补。
  5. **T80 公开歌单列表尚未人工精选**，A1 仅证可达；实现需守请求预算、复用 PlaylistImportEngine。
  6. **设备 App 已停；r40 包装机但版本号仍 2.5.22 (29)**；出最终包前走版本号/CHANGELOG/Release/双裁判。
  7. **当前工作区有旧未跟踪项与 `ios-v3/README.md` 旧修改**，不要整目录 add。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读本文 §0/§3 与 `docs/dev/v3-M8-23-plan.md` §11/§12；确认旧 goal paused（本会话 goal `goal-a2249367-1e1a-4b7d-a7b9-8f03ddf8271a` 已 paused，activation=disarmed）。
2. 在设备条件允许时先补 T78 剩余（锁屏/定时/打断/路由）；否则直接进入 T81：**先报影响面**（播放页/音源详情/标签读取/AppContainer/新增曲风 UI），再做最小切片并出新包/CI/真机证据。
3. 之后按 §3 顺序：T81 UI/装配 → T80 最小切片 → T76 需求/设计；逐项更新 plan/台账/证据/KB；上下文再 >80% 时按 §13 再次交接。

## 8 旧会话 goal 状态

- goal：`goal-a2249367-1e1a-4b7d-a7b9-8f03ddf8271a`；状态：**paused**（已确认 phase=paused、activation=disarmed）；旧会话不自动续跑。同一任务只允许一个新活跃会话。
