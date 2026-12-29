# 真机验证记录（iPhone 15 / iOS 27.2.1，USB，全能签）

## r38 = 2.5.22 (29) · a71f071d · 2026-12-29 15:41:29 安装（`install-r38-sign.log`）

> 本轮产品 diff（7ca7aa55..a71f071d）只改取流引擎/适配器/测试/闸/Version，UI 代码零改动。
> 操作前库计数：681 条 = 680 localFile + 1 playbackCache（《慌啥子嘛》kuwo_653932835.flac，路径指向旧容器；重装 r38 后容器 UUID 变化，该 playbackCache 记录被 App 启动清理，缓存文件仍在；localFile 680 前后不变）。

### 用户路径：《别离开》下载选无损（R4.2 / R4.3）

- `r38-01-launch.png`：安装后启动 App（发现页，迷你播放器《别离开》）。
- `r38-02-player.png`：播放页《别离开》HENRY刘宪华（QQ，4:08；下载快捷在 0.38,0.727）。
- `r38-03-panel.png`：下载弹窗（三档 128K/320K/FLAC 分组列表）。
- `r38-04-lossless-2s.png`：点「无损」2s →「正在解析音源…」（无「只有高品」确认框）。
- `r38-05-lossless-8s.png` / `r38-06-lossless-20s.png`：已下载（约 20s 内完成；无降档确认）。
- `r38-07-downloads-completed.png`：下载 Tab「已完成」出现《别离开》；我的下载 681 首 · 45 小时 36 分 · 25 GB。
- `r38-08-swipe-actions.png`：左滑显示「编辑 / 删除」→ `r38-09-after-delete.png`：点删除后 680 首 · 45 小时 31 分（测试条目已删）。
- `r38-10-diag-viewer.png`（设置 → 播放 → 播放诊断）：
  - `15:48:12 [info] stream.resolved target=qq_002hwtIV2QWZNl stage=rescue backend=kuwo.yaohu source=kuwo_ sourceDuration=248 kbps=1633 container=flac bytes=50615674`
  - `15:48:01 [info] stream.cache-below-quality qq_002hwtIV2QWZNl want=lossless`

### 数据与文件核对

- `device-downloads-r38-lossless-completed.json`：`status=completed`、`quality=lossless`、`actualQualityRaw=lossless`、`backendName=kuwo.yaohu`、`containerRaw=flac`、`receivedBytes=50615674`（`expectedBytes=totalBytes=50615674`）、`confirmedLower=false`、`fileName=HENRY刘宪华 - 别离开.flac`、`localPath=Download/Music/HENRY刘宪华 - 别离开.flac`。
- `r38-flac-verify.txt`：拉回文件（未入库）50,615,674 B、头 `664c6143`=`fLaC`、STREAMINFO 48kHz/24bit/2ch/11,940,887 samples=248.768s、sha256 `d4d94a37522c1d0bc02621d696c5d86f4f0fab44c0905d518e87c12e1a82723f`。
- `device-downloads-r38-after-clean.json`：删除后 payload 680 条（全部 localFile），无 `qq_002hwtIV2QWZNl`；设备 Music 目录该文件 stat = AFC OBJECT_NOT_FOUND（已删）。
- 库计数口径：下载后 681 = 680 localFile + 1 network；删除测试条目后 680 localFile（详见 `r38-flac-verify.txt` 末节）。

### 未验 / 说明

- 本轮未重拍在线播放/弹窗/Tab（UI 代码零改动；r30/r32 证据仍有效 + 播放预算单测锁定）。
- 「所有源都达不到所选档」真机路径未重测（单测覆盖）；高品降档确认流程沿用 r30 证据。
- 测试下载条目已清理；680 个本地文件未动。
