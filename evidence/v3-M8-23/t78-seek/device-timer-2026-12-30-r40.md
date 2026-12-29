# T78 残留：助眠定时与 AVAudioEngine（2026-12-30 01:26–01:34，r40 / b483f112）

## 被测包与环境

- iPhone 15（`00008120-0014286E36C2601E`，iOS 27.2.1），USB 在线；App 装 fast-ipa #40（head `b483f112`）。
- 本轮开始时 App 处于停止状态，重新 `launch com.jz.musichelper` 后进入发现页；助眠页全部层为关闭状态。
- 本轮只操作助眠页（开关/定时/重置），未改库数据、未删除/新增用户文件；结束后重置回“无层、无混音条”。

## 步骤与 UI 证据

1. 发现页左上菜单 → 侧栏「助眠模式」→ 助眠页。
2. 点「河流」左侧色块开关 → 混音条显示「正在播放 (1) / 河流」，暂停按钮可见（`device-shots/timer-00-layer-playing.png`）。
3. 点顶部「定时」→ 弹层选「自定义…」→ 输入 `1` →「开始」（输入 1 分钟时提示变为“到点后先淡出 30 秒再停。”，`device-shots/timer-00-custom-1min.png`）。
4. 各时刻截图：

| 时刻（设备时钟） | 顶部定时按钮 | 混音条 | 截图 |
|---|---|---|---|
| 01:28（设置后约 2.5s） | `0:58`（朱砂色倒计时） | 正在播放 (1) / 河流 / 暂停键 | `device-shots/timer-01-set-0m58.png` |
| 01:29（设置后约 1 分钟前 6s） | `0:06` | 正在播放 (1) / 河流 / 暂停键 | `device-shots/timer-02-countdown-0m06.png` |
| 01:29（到点淡出中） | `淡出中` | 正在播放 (1) / 河流 / 暂停键 | `device-shots/timer-03-fading.png` |
| 01:29（淡出结束） | 回到 `定时` | **已停止 · 1 层保留** / 河流 / 播放键 | `device-shots/timer-04-stopped-retained.png` |

第二次复测（01:32 设置 1 分钟定时）同样到点进入「淡出中」→「已停止 · 1 层保留」（`timer-05-set2-0m58.png`、`timer-06-stopped-retained-2.png`）。
测试后点重置按钮：层全部关闭、混音条消失（`timer-07-reset-restored.png`），恢复到测试前状态。

## 系统音频证据（同刻采集，非仅 UI）

采集方式：`pymobiledevice3 developer core-device display start-audio-stream <rtp> --duration N`；解码脚本：
`evidence/v3-M8-23/t78-seek/timer_audio_analyze.py`（AAC-ELD 48k，输出每 1s RMS/峰值 JSON）。

| 音频段 | 采集 | 解码时长 | RMS / 结论 |
|---|---|---|---|
| 播放中（第 1 次 100s 采集；该次只收到前约 20s 音频包） | `timer_audio.rtp` | 19.97s / 1997 包 | 每秒 RMS 0.014–0.016（持续有声），`timer_audio.analysis.json` |
| 定时停后 | `timer_stopped_audio.rtp` | 4.98s / 498 包 | **RMS 0.000000、峰值 0.00000**（全零 PCM，数字静音），`timer_stopped_audio.analysis.json` |
| 第二次定时：淡出前段（设置后约 58s 起 20s） | `timer_fade_a.rtp` | 19.98s / 1998 包 | 前 4 秒 0.0130–0.0139，随后逐秒下降 0.0122 → 0.0056，`timer_fade_a.analysis.json` |
| 第二次定时：淡出后段 + 停后（紧接 15s） | `timer_fade_b.rtp` | 14.97s / 1497 包 | 0.0018 → 0.0013 → 0.0008 → 0.0004 → 之后全为 0，`timer_fade_b.analysis.json` |
| 定时停后复采（6s） | `timer_fade_c.rtp` | 5.98s / 598 包 | 每秒 RMS 全为 0，`timer_fade_c.analysis.json` |

结论：定时到点后音频包确实按线性包络衰减到数字静音并保持静音（UI 同时进入「已停止 · 1 层保留」）。淡出曲线与 UI 状态均由真机实测；精确的 30.0s 淡出时长未做逐秒对齐测量（采集进程之间存在数秒间隙）。
原始 RTP 在 `.tmp_t78/`（未入库）；分析脚本与分析 JSON 已入库。

## 仍未验（设备条件不具备，不冒充）

- **锁屏**播放/恢复：需要锁屏再解锁（可能需机主 Face ID/密码），本轮未操作。
- **来电 / 系统音频打断**：无来电，未引入第二路真实系统音频。
- **耳机 / 蓝牙路由切换**：无耳机/蓝牙硬件接入。
- 这些是 T78 剩余回归项，不阻塞已通过的 24bit/96k seek、大文件 seek、后台、静音、本地/在线 MP3、助眠定时。
