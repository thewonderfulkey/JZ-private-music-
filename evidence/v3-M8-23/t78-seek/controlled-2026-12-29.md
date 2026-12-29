# T78 seek 受控复测（2026-12-29 22:40–23:15，iPhone 15 / iOS 27.2.1 / r38）

结论先说：**同一首 FLAC 把 seektable 从 25 点加密到 249 点（1s/点、音频帧逐字节不变）后，seek 落点偏差完全没变（仍 −5.1s）**；零容差（exact）seek 也不修。原 KB-0040「稀疏 seektable 导致落点偏差」的根因被证伪，改为 **KB-0041：AVPlayer/CoreMedia 播 FLAC 忽略 SEEKTABLE、按平均码率估算落点，`currentTime` 报目标时间而实际解码在别处**。所有探针只读参考文件；设备上被替换的《别离开.flac》已还原（sha256 9bbf5af7…，与原始一致）。

## 方法（同时刻 UI/音频，不依赖点击→出声延迟）

- 真机系统音频：pymobiledevice3 `start-audio-stream`（AAC-ELD 48k stereo，RTP → PCM 解码）。
- `ui_content_probe.py`：在**同一条采集时间轴**上先起音频采集，读 RTP 包并记录首尾包时刻；在指定时刻用 ScreenCaptureService 截屏并记录截屏时刻。分析时取截屏时刻对应的采集窗口（1.0s）与参考 FLAC 16k 单声道做原始波形互相关，找内容位置（corr 0.98–1.00 视为有效）。
- 参考音频：真机只读拉取的同一文件（`.tmp_t78/bielikai_ref.flac`、`.tmp_t78/meinan_ref.flac`，临时文件未入库）。
- seektable 改写：`flac_frames.c`（FLAC 帧扫描、输出每帧 sample/offset/block）→ `seektable_rewrite.py` 生成 1s/点 SEEKTABLE、只改 metadata 块；校验：全部 249 个点与帧表一致；音频帧 sha256 不变；ffmpeg 全曲解码 PCM sha256 与原始一致；ffmpeg `-ss 37`（fast 与 accurate）都精确返回 37.0s。
- 设备替换：`device_flac_swap.py` push 到同一路径（应用重启后重新加载），测完还原原始文件并核对 sha256。

## 结果（UI 与同一时刻实际音频内容）

| 文件 / 场景 | seek 目标 | 截屏 UI | 同刻音频内容 | 偏差 |
|---|---|---|---|---|
| 《别离开》原始稀疏（25 点），暂停 seek→播放 | 0:37 | 0:45 | 39.91s（3s 后 42.89s） | **−5.1s**（两帧一致） |
| 《别离开》密 seektable（249 点），同一路径 | 0:37 | 0:45 | 39.85s（3s 后 42.78s） | **−5.1s**（与稀疏相同） |
| 《别离开》密 seektable，播放中拖到 1:07 | 1:07 | 1:09（3s 后 1:12） | 76.52s | **+7.5s**（音频比 UI 快） |
| 《别离开》密 seektable，从快照位置 0:37 恢复（`load(at:)`→零容差 seek） | 0:37 | 0:45 | 32.92s（3s 后 35.95s） | **−12.1s** |
| 对照《眉南边》（202 点、24bit） | 0:37 | 2:13 | 132.27s（3s 后 135.28s） | −0.7s（基本对齐） |

- 每次截屏间隔 3s 测到的偏差一致 → 偏移是稳定的，不是测量抖动。
- 密 seektable 与零容差 seek 都不修；ffmpeg 按同样 seektable 定位精确 → 文件/seektable 合法，问题在 AVPlayer/CoreMedia 的 FLAC 随机定位。
- 公开旁证（仅旁证，非本次结论依据）：CoreMedia 对 FLAC 忽略 SEEKTABLE 按码率估算；AVAssetReader 同样错，AVAudioFile 采样级准确：
  - https://github.com/lklynet/aurral/issues/2505
  - https://github.com/nsgo-dev/nsgo/pull/28
  - https://github.com/krisfur/flackbird/pull/57
  - https://github.com/superuser404notfound/AetherEngine/issues/946

## 下一步（修法方向，未落码）

- 本地 FLAC 播放改为 `AVAudioFile` + `AVAudioPlayerNode`（AVAudioEngine）按采样帧定位，`playerTime` 作为真实时钟；AVPlayer 保留给在线流/MP3/M4A。`AudioPortLive` 仍是唯一音频入口与事件出口（KB-0009 单一真源不变）。
- 用本目录 `ui_content_probe.py` 在真机复验拖动 0:37 / 1:07 误差 ≤0.5s，并测大文件 seek 延迟。
- **不落** seektable 规范化/回填（已证伪，避免无效 IO）。

## 本目录脚本（可复跑）

- `seektable_rewrite.py` + `flac_frames.c` + `wsl_scan.sh`：帧扫描与密 seektable 生成/校验（WSL clang 编译）。
- `device_flac_swap.py`：App 容器文件 hash/pull/push（受控替换与还原）。
- `ui_content_probe.py`：同刻截屏 + 系统音频采集（可带定时 tap）。
- `analyze_probe.py`、`rtp_audio_probe.py`、`seek_probe_driver.py`：RTP 解码、互相关、点击时序探针（后者依赖点击→出声假设，本次仅作辅助）。
