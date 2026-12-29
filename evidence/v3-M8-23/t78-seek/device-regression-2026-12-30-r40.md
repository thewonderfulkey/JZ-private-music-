# T78 真机残留回归（2026-12-30 00:51–01:10，iPhone 15 / iOS 27.2.1）

## 被测包

- fast-ipa **#40**（run `52565128653`，head `b483f112`，`JZ-Music-v2.5.22-b483f11-r40-ios-unsigned.ipa`，7,067,310 B）。
- 全能签签名 + pymobiledevice3 安装：2026-12-30 00:51:41 `Installation succeed`，随后启动。签名/安装日志：`evidence/v3-M8-23/device/install-r40-sign.log`。
- 设备数据保留；库计数：681 条（1 条为 `origin=playbackCache` 测试下载在 01:10 临时出现，已删除并复核回到 681）。

## 方法

- 与 `device-verify-2026-12-30.md` 同一套同刻取证：`ui_content_probe.py`（系统音频 RTP AAC-ELD 48k + 同刻截屏）或 `seek_audio_capture.py`（音轨连续采集）；`analyze_shots.py` / `analyze_probe.py` 将采集 PCM 与设备同一文件的 16k 单声道参考做原始波形互相关。
- 参考文件在 `.tmp_t78/`（未入库）：`meinan_ref.flac`（96k/24bit，201.12675s）、`tongzhuo_ref.mp3`（320 kbps，270.94204s）、`timber_ref.mp3`（320 kbps，203.04980s）。
- 进度条几何换算：屏幕宽 393pt，轨道 `[16, 377]pt`；`target = ((x_norm*393 - 16)/361) * duration`。

## 结果

| 项目 | 目标/条件 | 实测 | 偏差 / 结论 | corr |
|---|---|---|---|---|
| 本地 24bit/96k FLAC《眉南边》播放中 seek 到 0:37 | 37.066s（tap 1.191s，shot 2.607s） | 内容 38.51s（shot 时刻）→ 落点 **37.094s** | **+0.028s** | 0.995 |
| 本地 24bit/96k FLAC《眉南边》播放中 seek 到 1:30 | 90.054s（tap 1.039s，shot 2.610s） | 内容 91.54s（shot 时刻）→ 落点 **89.970s** | **−0.084s** | 0.991 |
| 大文件（74.5MB）seek 延时 | tap 到目标内容出现 | tap 记录时刻 0.05s 后已见目标内容（89.974s，corr 0.874）；0.10s 后 corr 0.982；tap 记录含 0.06s 按压 | **≤0.10s 达到高置信对齐**，无卡顿 | — |
| 后台播放 | 播放《眉南边》→ Home 后台 9s → `launch keep_existing` 回前台 | 后台中 t=3s 内容 10.38s → t=10s 内容 17.38s（7s 内容推进 7s）；仅 t=6 安静窗 corr 0.270，相邻 0.982/0.997 | 后台持续播放 | 0.98–0.997 |
| 静音键 | 播放《眉南边》中按静音键，6s 后恢复 | t=1s 内容 16.46s → t=8s 内容 23.46s（每秒 +1s） | 静音键不影响播放 | 1.000 |
| 本地 MP3《同桌的你》（AVPlayer 分支）seek 到 1:00 | 59.962s（tap 1.023s，shot 2.543s） | 内容 61.49s → 落点 **59.969s** | **+0.008s** | 0.995 |
| 在线 MP3《Timber》网易 320k（AVPlayer 分支）seek 到 1:00 | 59.968s（tap 1.039s，shot 2.628s） | 内容 61.50s → 落点 **59.911s** | **−0.056s** | 0.998 |

## 证据文件

- 分析 JSON：`u24_seek37.shots.json`、`u24_seek90.shots.json`、`u24_seek90.seek_latency.json`、`mp3_seek60.shots.json`、`online_seek60.shots.json`、`bg2.analysis.json`、`mute.analysis.json`。
- 截图：`device-shots/u24_seek37-shot0.png`（UI 0:38）、`u24_seek90-shot0.png`、`mp3_seek60-shot0.png`、`online_seek60-shot0.png`。
- 原始 RTP/参考音频在 `.tmp_t78/`（含版权音频，未入库）。

## 仍未验（本轮未做，不冒充）

- **锁屏**播放/恢复（需要锁屏+解锁；解锁可能需要机主 Face ID/密码，本轮未操作）。
- **定时**（助眠/定时器与 AVAudioEngine 同用，未做）。
- **来电/系统音频打断**（无来电/未用第二路音频触发）。
- **耳机/蓝牙路由切换**（无耳机/蓝牙硬件接入，未做）。
- 这些未验项不阻塞已通过的 24bit、后台、静音、本地/在线 MP3（AVPlayer）路径；它们属于 T78 残留回归，仍需后续按设备条件补验。
