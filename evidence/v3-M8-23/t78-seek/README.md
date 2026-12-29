# T78 录屏取证（2026-12-29 18:49 录屏）

> **2026-12-29 晚更正**：本文件的「稀疏 seektable → 落点偏差」归因已被真机受控复测推翻（加密 seektable 后偏差不变）；新结论见 `controlled-2026-12-29.md` 与 KB-0041（AVPlayer/CoreMedia 播 FLAC 忽略 SEEKTABLE、`currentTime` 与实际落点不一致）。本文件保留为原始录屏取证与数字来源。

- 源录屏：`tools/notify/inbox/12-29_184917_175444175.mov.mov`（154s，540x1168，30fps，带系统音频）。
- 帧：1fps 抽帧 → OCR 进度时间；音频：ffmpeg 16k mono；对齐：`align_probe.py`（40 带 log-mel + 差分，滑动窗口互相关，窗口 ±1.5s，16ms hop），参考音频来自真机只读拉取的同一文件（`Documents/Download/Music/HENRY刘宪华 - 别离开.flac`、`银临 - 眉南边 2.flac`、`CDM Project - Timber.mp3`；也核对过 `Library/Caches/Media/qq_002hwtIV2QWZNl.mp3`、`netease_1340890767.mp3`，结果一致）。
- 工具：OCR `tools/probes/ocr_timeline.py`；seektable `flac_seektable_probe.py`（真机只读 `fopen/fread` 读 647 首 FLAC 头部 64KB）。

## UI 时间 vs 录音里实际歌曲内容位置

| 录屏帧 | UI 显示 | 音频内容对应参考位置 | 结论 |
|---|---|---|---|
| f_017（约16s） | 0:35 | 45.8s | 约 +10.8s |
| f_020（约19s） | 0:38 | 48.8s | 约 +10.8s |
| f_026（约25s） | 0:40 | 50.9s | 约 +10.9s |
| f_029（约28s） | 0:43 | 53.9s | 约 +10.9s |
| f_032（约31s） | 1:07 | 76.8s | 约 +9.8s |
| f_035（约34s） | 2:08 | 138.3s | 约 +10.3s |
| f_039（约38s） | 3:29 | 208.4s | 基本一致 |
| f_044–f_067（眉南边 本地，202 seekpoints ~1s） | 0:03/0:11/0:26 … | 3.1/11.1/26.1 | 一致 |
| f_086（Timber 网易320k MP3） | 2:11 | 130.1 | 一致 |
| f_098（Timber） | 3:00 | 180.7 | 一致 |

（偏移在 0:38–2:08 区间稳定约 +10s，与《别离开》FLAC 的 seektable 点间隔约 10s 吻合；3:30 附近目标贴近 seekpoint 时基本一致。）

## FLAC seektable 密度（真机 647 首只读抽样）

| 间隔 | 数量 |
|---|---|
| 无 seektable | 145 |
| ≤1s | 76 |
| ≤3s | 74 |
| ≤12s（约 10s/点） | 352 |

- 《别离开》（新下载 flac）：96kHz/16bit/2ch、248.77s，25 个 seekpoint（0, 9.98, 19.97, 29.99, 39.98, 49.96, … 240.0s）。
- 《眉南边》（本地 flac）：96kHz/24bit/2ch、201.13s，202 个 seekpoint（约 1s/点）。

## 复现命令（本机）

```
python tools/dev/device_app_files.py com.jz.musichelper cat "Documents/Download/Music/HENRY刘宪华 - 别离开.flac" > .tmp_t78/bielikai_ref.flac
ffmpeg -i <录屏> -ac 1 -ar 16000 -vn .tmp_t78/rec.wav
python evidence/v3-M8-23/t78-seek/align_probe.py .tmp_t78/rec.wav
python evidence/v3-M8-23/t78-seek/flac_seektable_probe.py
```

## 备注

- 录屏里 `qq_002hwtIV2QWZNl.mp3` 播放缓存 mtime=17:49，未被 18:46 播放 touch；17:49 已下载本地 flac（code `createdAt=820230570`），StreamEngine 先查本地文件，故 18:46 播放的是该 flac（待用真机诊断日志再确认一次流/本地路径）。
- 18:49 录屏中 f_015/f_019/f_023/f_037/f_041 等帧处发生拖动/换歌，边界帧不纳入稳定段判定；上表是稳定段。
- 音频文件本身受版权保护，未入库；只入库读取/对齐脚本与数字。
