# KB-0041 · AVPlayer/CoreMedia 播 FLAC 的 seek 落点与 currentTime 不一致（忽略 SEEKTABLE、按码率估算）；加密 seektable/精确 seek 都不修，AVAudioFile 采样级准确

- **类型**：bug（平台行为 / 根因更正）
- **领域**：播放 / 本地文件 / FLAC / seek
- **关键词**：拖进度对不上, 进度条对不上, 歌词对不上, seek 落点, FLAC, AVPlayer, CoreMedia, SEEKTABLE, seektable, 稀疏, 落点偏差, 拖动音频跳错, 别离开, 眉南边, AVAudioFile, AVAudioPlayerNode, AVAssetReader, currentTime 不准, 进度条和声音不一致, 无损 seek
- **状态**：active
- **首次发现**：2026-12-29
- **取代**：KB-0040（原判「FLAC seektable 稀疏导致落点偏差、加密 seektable 可修」已被真机受控复测推翻）
- **关联**：`evidence/v3-M8-23/t78-seek/controlled-2026-12-29.md`（受控复测数字）；`seektable_rewrite.py`、`flac_frames.c`、`ui_content_probe.py`、`analyze_probe.py`；`docs/dev/v3-M8-23-plan.md` §9；KB-0009（seek 单一真源）

## 现象（用户可观察）

- 播放本地 FLAC 时，拖动进度条后进度条/歌词按目标时间走，耳朵听到的音频却落在别的秒数；偏差方向、大小会随目标位置和入口（加载续播 / 播放中拖动）变化（本次实测 -12.1s ~ +7.5s）。
- 同一台设备上《眉南边》（96k/24bit，202 个 seekpoint）实测基本对齐（-0.7s），《别离开》（96k/16bit，25 个 seekpoint）偏差数秒到十余秒；MP3 表现正常。

## 取证（怎么确认为真）

- 真机 iPhone 15 / iOS 27.2.1 / r38；系统音频通过 pymobiledevice3 `start-audio-stream`（AAC-ELD 48k）采集；在**同一条采集时间轴**上同时截屏并记录截屏时刻（`ui_content_probe.py`），把采集 PCM 与同一 FLAC 的 16k 单声道参考做原始波形互相关（`corr ≈ 0.98–1.00`）。截屏里的 UI 进度（0:45 / 1:09 / 1:12…）与同一时刻音频内容位置直接对比，不依赖点击到出声的延迟假设。
- 受控实验（同一首《别离开》，只改字节、音频帧逐字节不变；`seektable_rewrite.py` 生成，`ffmpeg` 解码 PCM 哈希一致）：
  - 原始稀疏（25 点）：seek 到 0:37 后播放，UI 0:45 时音频内容 **39.91s**（另有 3s 后一帧 42.89s，偏差同为 −5.1s）；即音频比 UI 慢约 5.1s。
  - 换成密 seektable（1s/点、249 点，`audio sha256` 不变、ffmpeg fast/accurate `-ss 37` 都精确返回 37.0s）：同路径 seek 到 0:37，UI 0:45 时音频内容 **39.85s**（偏差 −5.1s，**与稀疏完全一样**）。
  - 密的文件在播放中拖到 1:07：UI 1:09 时音频内容 **76.52s**（音频比 UI 快约 **+7.5s**）。
  - 密的文件从快照位置 0:37 恢复播放（走 `AudioPortLive.load(at:37)` → `seek(exactly: true)` 零容差）：UI 0:45 时音频内容 **32.92s**（偏差约 −12.1s）。
  - 对照《眉南边》（202 点、24bit）：UI 2:13 时音频内容 132.27s（约 −0.7s，基本对齐）；两帧间隔 3s 的偏差一致。
- 结论：**seektable 密度不是决定因素**，精确 seek（零容差）也不修；`AVFoundation` 的 `AVPlayer.currentTime` 会报目标时间，实际解码从错误帧开始。与公开报告一致：CoreMedia 忽略 FLAC 的 SEEKTABLE、按平均码率估算落点；`AVAssetReader` 同样错，而 `AVAudioFile` 能在指定帧精确读（见检索提示里的上游 issue）。
- 原 KB-0040 的录屏 +10s 现象本身为真，但把它归因到 seektable 稀疏是错误推断（没有做受控实验前）；加密 seektable 后偏差不变，已证伪。

## 根因（为什么）

- iOS 的 AVPlayer/CoreMedia 对 FLAC 的随机定位不按 SEEKTABLE/帧表精确取样：它按码率/字节估算目标位置，然后把请求的时间直接当作时钟（`currentTime`），于是出现「进度/歌词走 UI 时间、声音在别处」且偏差随目标位置变化。
- App 层 `AudioPortLive` 用 AVPlayer 的 `currentTime()` 作为落点确认（`seek(to:)` 返回 currentTime；`applyInitialPosition` 精确 seek 也只影响 AVPlayer 自己的时间线），无法识别真实解码落点。容差 `0.4s` 只约束 AVPlayer 返回的时间值，不能约束真实声音。
- 写入密集 seektable 只是改了容器元数据，无法改变 CoreMedia 忽略 seektable 的事实；把误差归因于 seektable 属于把相关性当因果。

## 无效/错误尝试（避免重走）

- 不要给 FLAC 重写/加密 seektable 期望修好 seek（本次已实测：加密前后偏差相同，且 ffmpeg 验证 seektable 文件本身是正确合法的）。
- 不要把 `AVPlayer.seek(..., toleranceBefore: .zero, toleranceAfter: .zero)` 当成修复（`load(at:)` 走的零容差路径仍 −12.1s）。
- 不要按歌名/文件特判加歌词偏移、不要换 MP3/降档、不要加重试/等待（症状掩盖）。
- 不要用 `AVAssetReader` + timeRange 证明落点正确（同样会从错误位置开始）。

## 有效解法（已落码 2026-12-30，待真机复验）

- 本地 FLAC（至少 96k/16bit 这类 AVPlayer 不可靠的文件；建议所有本地无损）改为 **AVAudioFile/AVAudioPlayerNode（AVAudioEngine）** 播放：`scheduleSegment(startingFrame:frameCount:)` 按采样帧定位，`playerTime(forNodeTime:)` 作为真实播放时钟；`AVAudioFile` 支持 FLAC 且被公开实测为采样级准确（注意大文件 seek 可能有阻塞，需真机测拖动延迟）。
- 其它来源（在线流、MP3/M4A）继续用 AVPlayer；`AudioPortLive` 保持唯一音频入口，按文件类型选择后端，不另造第二套播放引擎/状态机（KB-0009 的单一真源不变）。
- **落码（提交 `5cb67bf9`，2026-12-30）**：
  - 新增 `ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/LocalLosslessAudioPlayer.swift`：`AVAudioFile` + `AVAudioPlayerNode` + `AVAudioEngine`；`load` 在建 `AVPlayerItem` 之前分流本地 `.flac`（`LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(url:)`）；`scheduleSegment` 分块（`UInt32.max` 帧上限）、采样帧 seek 返回换算落点、`playerTime` 计算位置、0.5s tick、播完 `.ended`、配置变化重建图并从最后位置恢复；引擎只在 `play` 时启动（FR-PLAY-014）。
  - 帧/秒换算唯一口径：`JZCore/Policies/LocalLosslessPlaybackPolicies.swift`（夹紧/取整/位置/剩余帧；7 条单测 `LocalLosslessPlaybackPolicyTests`）。
  - `AudioPortLive` 的本地路径事件仍经同一个 `EventBroadcaster<AudioPlayerEvent>`；`AudioPlayerPort` 仍只有一个实现；AVPlayer 分支（在线/MP3/M4A/本地非 FLAC）行为不变。
  - 编译/测试：CI fast-ipa **#38**（run `52560020786`，head `5cb67bf9`）Xcode device Release 编译 + 出包闸通过；Core/Domain 全量 1880/0（WSL Swift 6.0.3，2026-12-30）；G34 新增 R6 锚点 + 4 条红例（本地 FLAC 必须先分流、后端必须含 AVAudioFile/AVAudioPlayerNode/scheduleSegment/playerTime 且不得回退 AVPlayer）。
  - 真机复验（2026-12-30，`5cb67bf9` 包，iPhone 15/iOS 27.2.1，证据 `evidence/v3-M8-23/t78-seek/device-verify-2026-12-30.md`）：同刻截屏+系统音频 RTP 互相关（corr 0.998–0.999）——
    - 暂停 0:37 续播（`load(at:37)`）：预期 38.74s ↔ 实测 38.58s（**−0.16s**）；
    - 播放中点进度条到 1:07（轨道几何目标 67.51s）：落点 **67.49s**（**−0.02s**）；3s 内容推进与时间差一致；
    - 旧 AVPlayer 的 −5.1s / +7.5s / −12.1s 不再复现。
  - 残留未验：24bit/96k 其它 FLAC（《眉南边》）、大文件 seek 延时计时、后台/锁屏/定时/打断/路由回归、在线 MP3/AVPlayer 真机回归。
- 用同一套 `ui_content_probe.py` + `analyze_probe.py` 在真机复验：本地 FLAC 拖动 0:37 / 1:07 后 UI 与音频内容误差 ≤ 0.5s；同时回归在线 MP3/无网/后台/锁屏/定时。

## 2026-12-30 01:00 真机补充回归（r40 / b483f112）

- 24bit/96k《眉南边》本地 FLAC：seek 0:37 落点 **37.094s** vs 目标 37.066s（**+0.028s**，corr 0.995）；seek 1:30 落点 **89.970s** vs 90.054s（**−0.084s**，corr 0.991）。
- 74.5MB 大文件 seek：tap 记录时刻后 0.05s 已有目标内容（corr 0.874）、0.10s corr 0.982（tap 记录含 0.06s 按压），≤0.10s 达高置信对齐，无卡顿。
- 后台 9s：内容按 1s/s 推进（10.38→17.38s，corr 0.98–0.997）；静音键 6s：内容 16.46→23.46s（corr 1.000），静音键不中断本地 FLAC。
- AVPlayer 分支：本地 MP3《同桌的你》seek 到 60s 落点 59.969s vs 59.962s（+0.008s，corr 0.995）；在线 MP3《Timber》网易 320k 落点 59.911s vs 59.968s（−0.056s，corr 0.998）——本地 FLAC 分流未带坏 AVPlayer。
- 仍未验：锁屏、来电/系统音频打断、耳机/蓝牙路由切换（需要机主/硬件条件，本轮不冒充）。证据：`evidence/v3-M8-23/t78-seek/device-regression-2026-12-30-r40.md`。

## 2026-12-30 01:34 助眠定时真机补验（r40 / b483f112）

- 助眠页「河流」开层 → 定时 → 自定义 1 分钟：`0:58` → `0:06` → `淡出中` → `已停止 · 1 层保留`（定时按钮回「定时」、播放键可见）；测试后重置回无层状态。
- 系统音频采集（`timer_audio_analyze.py`）：播放段每秒 RMS 0.014–0.016；淡出段逐秒线性下降（0.0130→0.0056→0.0018→0.0004）；停后 5s/6s 采集全零 PCM（RMS 0.000000，数字静音）——证明定时停不是只改 UI。
- 精确 30.0s 淡出时长未逐秒对齐（采集进程间有数秒间隙）；锁屏、来电/系统音频打断、耳机/蓝牙路由切换仍未验。
- 证据：`evidence/v3-M8-23/t78-seek/device-timer-2026-12-30-r40.md`、`device-shots/timer-*.png`、`timer_*_audio.analysis.json`。

## 防再犯（闸 / 结构约束）

- 已落 G34 **R6**（`tools/gates/g34_m8_8_contracts.py` + `_test.py`）：`AudioPortLive` 必须在构造 `AVPlayerItem` 之前按 `LocalLosslessPlaybackPolicy` 分流本地 FLAC；`LocalLosslessAudioPlayer.swift` 必须含 `AVAudioFile(forReading:)`/`AVAudioPlayerNode()`/`scheduleSegment(`/`playerTime(forNodeTime:` 且禁止出现 `AVPlayer`/`AVPlayerItem`（4 条红例考试）。
- `jzCore` 换算单测锁定夹紧/取整/位置/剩余帧；`test_baseline.txt` 只增不减（1880）。
- 真机证据必须同时有 UI 时间与音频内容位置（本卡的 `ui_content_probe` 方法）。

## 检索提示（下次遇到什么先看这张）

- 「拖进度后歌不是那个时间点」「进度/歌词对但声音不对」「本地 FLAC 拖动偏差」「下载无损拖动错位」「AVPlayer FLAC seek」「seektable 加密没用」→ 先看这张；不要先改 seektable。
- 上游参考（公开 issue，仅作旁证）：`https://github.com/lklynet/aurral/issues/2505`、`https://github.com/nsgo-dev/nsgo/pull/28`、`https://github.com/krisfur/flackbird/pull/57`、`https://github.com/superuser404notfound/AetherEngine/issues/946`。
- 相关：KB-0009（seek 单一真源）、KB-0040（已取代）、KB-0039（歌词坏词）。
