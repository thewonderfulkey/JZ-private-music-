# v3-M8-23 证据（2026-12-29，HEAD a74beab8 + 未提交改动）

本轮是「M8-23 六项优化（T76–T81）续做」：先做真机受控验证，再落 T78 歌词质量闸/T77/T79 自动补全，补 T80/T81 需求门与设计，T76 未开始。**本轮没有新包/新版本/CI 运行；App 构建与真机新功能验收未做。**

## 真机受控验证（T78 seek，已证明旧归因错误）

- 详见 `t78-seek/controlled-2026-12-29.md`、`t78-seek/README.md`、KB-0041。
- 同一首《别离开》FLAC：原始 25 点稀疏 vs 重写为 249 点（1s/点、音频帧逐字节不变、PCM 一致、ffmpeg fast/accurate seek 37.0s 精确）→ 真机同刻截屏+系统音频 RTP 互相关：
  - 稀疏 25 点：UI 0:45 ↔ 音频 39.91s（−5.1s）
  - 密 249 点：UI 0:45 ↔ 39.85s（**仍 −5.1s**）
  - 密文件播放中拖到 1:07：UI 1:09 ↔ 76.52s（+7.5s）
  - 密文件快照 0:37 恢复（`load(at:)` 零容差 seek）：UI 0:45 ↔ 32.92s（−12.1s）
  - 对照《眉南边》202 点：UI 2:13 ↔ 132.27s（−0.7s）
  - 每次两帧间隔 3s 偏差一致 → 稳定偏移，非测量抖动。
- 结论：AVPlayer/CoreMedia 播 FLAC 忽略 SEEKTABLE、按码率估算落点（KB-0041）；密 seektable/零容差 seek 均不修；**不做** seektable 规范化/回填。设备上的《别离开.flac》已还原原始文件（38191962 B，sha256 9bbf5af7…）。

## 本地静态/逻辑验证（已做）

- Core/Domain（WSL Swift 6.0.3，`JZCoreKit`）：`Executed 1854 tests, with 0 failures`（round7 最终代码；round5 同样 1854/0；日志在 `.tmp_t78/core_test_round7.log`，临时文件未入库）。测试增量：`LyricsPolicyTests` 内容质量闸/时长闸/宁缺勿错/网络回退；`LyricsParsingTests` lrcText；`LyricsEngineTests` 版本不匹配拒词/容差不拉伸；`WritebackBatchTests` 坏词不写回/自动补全/只补缺。`tools/dev/test_baseline.txt` min_tests 1846→1854。
- 静态闸：`python tools/gates/run_all.py` → **全绿 33 道闸 + 33 场考试 = 66 项**（用时 604.7s；首轮 4 红 G01/G03/G06/G35 已修并单独复跑通过；最终全量输出在 `.tmp_t78/gates_round2.log`）。
- KB：`python tools/dev/kb.py check` → ✅ 41 张路径卡（新增 KB-0041；KB-0040 superseded；KB-0039 增补落码小节）。

## 本轮落码（未构建/未真机验收）

- T78 歌词：`LyricsPolicy.qualityIssue`（连续同文≥20 / 相邻同文≤300ms 重复≥5 / 非空≥16 且不同文本≤max(3,n/8)）、`isDurationCompatible`（>4s 判不同版本拒绝；**删除比例拉伸**）、`isTrustworthy`；`LyricsEngine` 缓存复核 + 本地坏词回退网络；空态 `rejectedByQuality`/`rejectedByDuration` + FailureCopy；`LocalLibrary` 写回前坏词过滤。
- T77/T79：`LocalLibrary+AutoFill`（下载完成/启动只补缺；歌词唯一 LyricsEngine 过质量/时长闸；封面唯一 CoverResolver+RemoteImageLoading 写旁车；记录 coverURL 指向本地旁车；唯一 TagWriteback；保留手动写回）+ `DownloadMetadataAutoFill`（启动回填 + 下载完成事件去重触发）+ AppContainer 注入并启动；`LyricsParsing.lrcText` 唯一 LRC 渲染。
- 需求/设计（T80/T81）：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/requirements/2026-12-29-播放页曲风标签.md`；`docs/design/2026-12-29-助眠钢琴设计.md`、`docs/design/2026-12-29-播放页曲风标签设计.md`（T80 老板追加 3 条已写入）。

## 未验 / 下一步

- App/CI 构建（verify-fast/fast-ipa）未跑；T77/T79/T78 歌词新功能未装真机验收；旧 680 回填未在真机实跑。
- T78 seek 修复（AVAudioFile+AVAudioPlayerNode 后端）未落码；T76 未开始；T80/T81 实现未开始。
- 本目录 `t78-seek/` 含可复跑的取证脚本（`seektable_rewrite.py`、`flac_frames.c`、`wsl_scan.sh`、`ui_content_probe.py`、`analyze_probe.py`、`device_flac_swap.py`、`rtp_audio_probe.py`、`seek_probe_driver.py`）与 `controlled-2026-12-29.md`；参考音频/截图/RTP 在 `.tmp_t78/`（未入库，含版权音频）。

## 2026-12-30 续做（CI / 真机 / T80 / T81）

- CI（commit `5cb67bf9` / `f1d3eaa8` / `b483f112`）：
  - verify-fast #79（780240cd）success（gates 66/66 + logic 1854/0 + adapters 40/0）。
  - verify-fast #80（5cb67bf9）：gates/adapters success，logic failure = 已知偶发 `StreamEngineTests` l2≠l1 → 根因/修法见 KB-0042（提交 `1ccf496f`，G06 回 400 行 `f1d3eaa8`）。
  - verify-fast #81（f1d3eaa8）：全绿（Core 1880/0，基线 1880）。
  - fast-ipa #38（5cb67bf9，run 52560020786）：device Release 编译+出包闸 success（T78 seek 后端首次 Xcode 编译通过）。
  - fast-ipa #39（f1d3eaa8）：failure = `AVMetadataKey.commonKeyGenre` 不存在 → 移除该兜底（`b483f112`）；verify-fast #82（全绿：gates 66/66 + logic 1880/0 + adapters 40/0）与 fast-ipa #40（success）已通过（head b483f112）。
  - run/jobs JSON 归档 `ci/`。
- 真机（iPhone 15 / iOS 27.2.1，安装 `5cb67bf9` 的 fast-ipa #38 签名包，00:29:51）：
  - **T78 seek 修复验证通过**（`t78-seek/device-verify-2026-12-30.md`）：同刻截屏+系统音频互相关（`ui_content_probe.py` + 新 `analyze_shots.py`，corr 0.998–0.999）：暂停 0:37 续播预期 38.74 ↔ 实测 38.58（−0.16s）；播放中点进度条到 1:07 落点 67.49 vs 目标 67.51（−0.02s）；旧 AVPlayer −5.1/+7.5/−12.1s 不再复现。
  - **T77/T79 启动只补缺回填**（`device/backfill-2026-12-30.md`）：Cover 680→681、Lyrics 662→663；《别离开》coverURL→本地旁车，hasCoverSidecar/hasLyricsSidecar=true，lyrics 827 字。
- **T80 A1**（`t80-piano/README.md` + `summary.json`）：网易 `12543759330`、QQ `7796524496` 各 1 次匿名 GET 均 200（无 token/Cookie；共计 2 次外部请求）；完整曲目/公告名单未做。
- **T81 第一切片**：`GenreVocabulary`（受控词表/别名/ID3 数字码/3 上限/未分类）+ `GenreStore`（本地 GENRE/手改锁定/外部只补缺/Data/GenreStore.json）+ `LocalFileFacts.genre` 与 FLAC VORBIS GENRE / ID3 TCON / MP4 ©gen·gnre 读取；测试 +18，Core 1880/0。
- **KB**：新增 KB-0042（verify 完成顺序→同档候选抖动）；更新 KB-0041（落码/CI 编译/真机复验）；42 张通过。
- **未验/下一步**：fast-ipa #40 结果；真机 T78 残留（24bit/96k/后台/锁屏/定时/打断/路由）与 T77/T79 新下载即时写回/坏词界面；T81 UI/外部补全；T80 最小切片；T76 需求设计。

## 2026-12-30 01:00 续测（r40 / b483f112）

- 安装 fast-ipa #40 签名包（2026-12-30 00:51:41，日志 `device/install-r40-sign.log`）；设备数据保留。
- **T78 残留回归**（`t78-seek/device-regression-2026-12-30-r40.md`）：24bit/96k《眉南边》seek 0:37 落点 +0.028s、1:30 −0.084s（corr 0.991–0.995）；74.5MB 大文件 seek ≤0.10s 达高置信对齐；后台 9s 连续播放；静音键 6s 仍播放（corr 1.000）；本地 MP3《同桌的你》seek +0.008s、在线 MP3《Timber》seek −0.056s（AVPlayer 分支）。
- **T77/T79 新下载即时写回**（`device/t77-t79-2026-12-30.md`）：下载网易 Timber（标准 128K）后 681→682，记录 `coverURL` 本地旁车、`hasCoverSidecar/hasLyricsSidecar=true`；`mutagen` 读到 `TIT2/TPE1/TALB/USLT/APIC`（封面 306,340 B、歌词 3,084 字）；测试下载已删除，库回到 681、记录/旁车/缓存文件均无残留。
- **坏词当前状态**：眉南边（70 行/62 种，旁车 00:30:26 替换）、平凡的一天（32 行/25 种，00:30:00 替换）为启动回填修复；空壳仍为 64 行/2 种，UI 显示「暂无歌词（词源内容异常，已拦截）」。
- **未验**：锁屏、定时、来电/系统音频打断、耳机/路由切换；T81 UI/外部补全；T80 最小切片；T76 需求设计。KB：更新 KB-0041/KB-0039（本轮真机证据）；`kb.py check` 通过。

## 2026-12-30 12:41–14:50 T83–T88 真机反馈修复（r47–r49）

- 详见 `t83-t86/README.md` 与 `t83-t86/manifest.json`。
- 产品 head `2cadc002`：T83 标签居中（Δ=-0.5/-1.5px）、T84 四平台自动标签（BESTie 舞曲/韩语/2010年代；海阔天空 粤语流行/1990年代/流行/粤语）、T85 播放模式单一真值+记忆、T86 助眠钢琴列表循环、T87 暂无音源（延后标签补全+解析瞬态 1 次 800ms 自动重试）、T88 技术标签补位。
- CI：verify-fast #92 success（gates 66/66 + logic 1920/0 + adapters 52/0）、fast-ipa #49 success（r49 = 2.5.22 (29)，7,362,763 B，sha256 `ed18e053…`）；归档 `ci/verify-fast-92-*`、`ci/fast-ipa-49-*`。
- 真机：r47（T83–T86）→ r48（T87/T88 深度验证）→ r49（复验仍 5 标签/模式 listLoop）；截图/JSON/诊断在 `t83-t86/device/`。
- KB：新增 KB-0045/0046/0047，更新 KB-0043/0044/0032；47 张通过。
- 未升版本、未发 Release/飞书群、未做双裁判（本轮无 Release 交付）。
