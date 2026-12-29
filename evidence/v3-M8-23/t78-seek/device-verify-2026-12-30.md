# T78 seek 修复真机验证（2026-12-30 00:29–00:33，iPhone 15 / iOS 27.2.1）

结论：本地 FLAC 改 `AVAudioFile`+`AVAudioPlayerNode` 后，**同一套同刻截屏+系统音频互相关方法**测得：
- 零容差读位置续播（`load(at:37)`）预期 38.74s ↔ 实测音频内容 **38.58s**（偏差 **−0.16s**）；
- 播放中点进度条到 1:07（几何换算目标 **67.51s**）后开始播放落点 **67.49s**（偏差 **−0.02s**），3s 后内容推进 2.88s 与时间差 2.883s 一致；
- 对照旧后端（AVPlayer，`controlled-2026-12-29.md`）：同曲同方法 −5.1s / +7.5s / −12.1s。**旧偏差不再复现**。相关系数 corr=0.998–0.999。

## 被测包

- CI fast-ipa **#38**（run `52560020786`，head `5cb67bf9`，`JZ-Music-v2.5.22-5cb67bf-r38-ios-unsigned.ipa`，7,035,097 B）；包含 T78 seek 后端 + T77/T79 自动补全 + T78 歌词质量闸。
- 全能签签名 + pymobiledevice3 安装：2026-12-30 00:29:51 `Installation succeed`，启动 `com.jz.musichelper`。日志：`evidence/v3-M8-23/device/install-t78-sign.log`。
- 设备原文件未动：《别离开.flac》仍是原始稀疏 FLAC（38,191,962 B，sha256 `9bbf5af7…`）。

## 方法

- 采集：`evidence/v3-M8-23/t78-seek/ui_content_probe.py`（pymobiledevice3 系统音频 RTP AAC-ELD 48k + 同刻 ScreenCaptureService 截屏，同一 loop 时间轴；`--taps` 在同一条时间轴上点播放/点进度条）。
- 分析：`analyze_shots.py` —— 取每个截屏 `capture_time` 时刻的 1s 采集窗，与参考 FLAC（`.tmp_t78/bielikai_ref.flac`，16k 单声道）做波形互相关找内容位置（corr≥0.998 视为有效）。
- 参考音频/截图/RTP 在 `.tmp_t78/v2_load37/`、`.tmp_t78/v2_seek67/`（含版权音频，未入库）。

## 实验 A：暂停在 0:37 续播（load(at:37) 零容差路径）

- 进入播放页时 App 由快照恢复为暂停 0:37；`ui_content_probe.py --seconds 6 --shots 2.0 5.0 --taps 0.5 0.5 0.897`（0.5 归一化 x/y 为播放键）。
- 实际 tap capture=0.742s；shot0 capture=2.480s，截屏 UI **0:38**，同刻音频内容 **38.58s**。
- 预期内容 = 37.0 + (2.480 − 0.742) = 38.74s → 偏差 **−0.16s**（≤0.5s）。
- shot1（capture=5.569s）UI **0:41**（与时间推进一致）。

## 实验 B：播放中点进度条到约 1:07

- 播放中（当时约 1:13）`ui_content_probe.py --seconds 6 --shots 2.0 5.0 --taps 0.8 0.290 0.802`。
- 进度条命中几何：轨道左右 `Spacing.l=16pt`、屏幕宽 393pt → 轨道 [16, 377]pt，宽 361pt；tap x=0.290 → 113.97pt → fraction=(113.97−16)/361=0.2714；文件时长 248.768s → 目标 **67.51s**。
- 实际 tap capture=1.022s；shot0 capture=2.596s：
  - 截屏 UI **1:08**（左时间按 1 秒取整、进度 tick 0.5s，显示有不到 1s 的刷新粒度）；
  - 同刻音频内容 **69.06s** → 推算 tap 时刻内容 = 69.06 − (2.596 − 1.022) = **67.49s** → 相对目标 **−0.02s**。
- shot1 capture=5.479s：UI **1:11**，音频内容 **71.94s**（间隔 2.883s 内容推进 2.88s → 无漂移）。

## 未验 / 残留

- 《眉南边》（96k/24bit FLAC）等其它本地 FLAC 未逐一复测（同一后端；AVAudioFile 支持 24bit/96k 待后续抽查）。
- 大文件 seek 等待时长未专门计时（本次 38MB/249s 文件点进度条后 UI 无卡顿、下一次 tick 内起播）。
- 后台/锁屏/定时/打断/路由切换回归未做；在线 MP3/AVPlayer 分支本次未在真机重新走一遍（代码路径未改，Core 全量 1880/0 通过）。

## 后续补充（01:00 r40 / b483f112 包）

- 24bit/96k《眉南边》seek、后台播放、静音键、本地/在线 MP3（AVPlayer）seek 已在 r40 包上复测通过；详见 `device-regression-2026-12-30-r40.md`。
- 仍需补验：锁屏、定时、来电/系统音频打断、耳机/蓝牙路由切换（原因见该文件「仍未验」）。
