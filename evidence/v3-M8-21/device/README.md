# 真机验证记录（iPhone 15 / iOS 27.2.1，USB，全能签）

## r30 = 2.5.21 (26) · 78521f5e · 2026-12-29 11:50:26 安装（`install-r30-sign.log`）

r30 含三项代码：下载弹窗 v2（T70）、下载选档跨平台补源+缓存档位（T68 第一版）、下载 Tab 未开始不展示（T69）。
安装前库记录 682 条（含 r28 留下的《别离开》`awaitingConfirmation`）；验证后清理回 681 条（无《别离开》记录/文件）。

### 验证 A：下载弹窗 v2（R1）

- `r30-01-launch.png`：启动后首页（发现），迷你播放器在播《别离开》。
- `r30-02-player.png`：播放页（QQ；下载快捷在 0.386,0.735）。
- `r30-03-panel-v2.png`：**下载弹窗 v2**——上方播放页被 0.45 遮罩压暗但可见（半遮盖）；面板全宽贴底、仅上圆角、面板区域不透明；三档为「选择音质」分组列表：128K/320K/FLAC 徽标 + 档位名 + 说明 + 下载箭头。
- 关闭路径：
  - `r30-04-mask-close.png`：点遮罩空白 → 面板关闭（回到播放页）；
  - `r30-05-panel-reopen.png`：再点下载 → 面板重新打开；
  - `r30-06-close-btn.png`：点「关闭」→ 关闭；
  - `r30-07-handle-drag.png`：下拉把手 → 关闭。
- 备注：`r30-14-tier-list-in-reopen.png` 是再次打开面板的三档列表（确认打开时默认回到选择音质态）；`r30-15-preparing-after-tap.png` 是点「无损」后「正在解析音源…」态。

### 验证 B：下载选档无损（R2）——r30 **未通过**（发现第 3 个根因）

- `r30-08-lossless-2s5.png`：点「无损」2.5s 时面板「正在解析音源…」；`r30-t68-lossless.mp4` 为同段录屏（45s 上限）。
- `r30-09-lossless-8s5.png` / `r30-10-lossless-16s5.png`：8.5s 与 16.5s 时仍弹 **「只有高品，还要下载吗？」**（expected：直接开始下载 FLAC，不再弹确认）。
- `device-downloads-r30-after-lossless-tap.json`：该条目 `quality=lossless`、`actualQualityRaw=high`、`backendName=netease.player`、`containerRaw=mp3`。
- `r30-12-diag-viewer.png`（播放诊断，最近 6 条）：
  - `11:52:20 stream.cache-below-quality qq_002hwtIV2QWZNl want=lossless`（缓存档位检查生效）
  - `11:52:21 stream.quality-below target=qq_002hwtIV2QWZNl want=lossless got=standard backend=qq.cyapi`（本平台不足触发补源）
  - `11:52:25 stream.resolved target=qq_002hwtIV2QWZNl stage=rescue backend=netease.player source=netease_1462631921 sourceDuration=249 kbps=320 container=mp3 bytes=9953325`（补源只拿到 320k）
- 根因（详见 `docs/knowledge/paths/KB-0037-...md` 追加节）：补源命中网易（4 条腿）；`resolveParallel` 按完成顺序取前 3 条验真，gdstudio 真 FLAC 是第 4 条永不被验真；前 3 条里的 320k 直接成功返回。修复 = `requireSatisfying`（下载链前 3 条不达所选档时继续验剩余候选，仍受同一 deadline；播放不变），见 r31。
- 本机精确探针（同局域网、与 App 参数一致）：gdstudio 200/0.71s → FLAC（`fLaC`，86,414,121 B）；netease.player 200/0.06s → 1 条 320k（9,953,325 B）；oiapi 200/0.07s → 1 条；meting 200/1.43s → mp3 字节。

### 验证 B2（流程回归）：只有高品确认 → 继续下载 → 完成（测试条目后续已删）

- `r30-16-confirm-lower-again.png`：取消/关闭后再点无损，仍弹「只有高品」确认。
- `r30-18-confirm-lower.png` → 点「继续下载」后 `r30-19-downloading-panel.png`（面板「下载中… 0%」，允许降档）。
- `device-downloads-r30-confirmed-completed-high.json`：完成条目 `actualQualityRaw=high`、`backendName=netease.player`、`containerRaw=mp3`、`confirmedLower=true`、`receivedBytes=9,953,325`。
- `r30-21-swipe-actions.png`（左滑出「编辑 / 删除」）→ `r30-22-after-delete-tap.png`（点删除后 681 首、无该条目）。

### 验证 C：下载 Tab 隐藏未开始项（R3）——r30 通过

- `r30-13-downloads-no-awaiting.png`：条目 `awaitingConfirmation` 时下载 Tab 不出现《别离开》（仍显示 681 首，无「进行中」分组），底栏下载角标无数字。
- `r30-19-downloading-panel.png`（点击「继续下载」后进入 downloading）。
- `r30-20-downloads-active.png`：下载 Tab 出现「进行中 · 别离开」，底栏下载角标显示 **1**。
- 清理：`device-downloads-r30-after-clean.json` 记录 681 条，无 `qq_002hwtIV2QWZNl`（《别离开》）记录；设备 `Documents/Download/Music` 无《别离开》文件。

## r32 = 2.5.21 (27) · c2712b01 · 2026-12-29 12:25:13 安装（`install-r32-sign.log`）

> r32 与 r30 的产品差异只有 `StreamEngine.swift`（下载选档前 3 候选未达所选档继续验剩余候选）、测试/闸与 `Version.xcconfig` 换行（工作流版本解析剥离 `\r`）；UI 代码未变。

- `r32-01-player.png`：播放页《别离开》（QQ），点击下载。
- `r32-02-lossless-2s5.png`：点「无损」2.5s 时「正在解析音源…」（没有「只有高品」确认框）。
- `r32-03-lossless-8s.png` / `r32-04-lossless-16s.png` / `r32-05-lossless-28s.png`：播放页显示「已下载」，无降档确认；下载完成（创建到完成约 16s，86,414,121 B）。
- `r32-06-diag-viewer.png`：播放诊断 `stream.resolved stage=rescue backend=netease.gdstudio source=netease_1462631921 sourceDuration=249 kbps=2779 container=flac bytes=86414121`。
- `device-downloads-r32-lossless-completed.json`：条目 `quality=lossless`、`actualQualityRaw=lossless`、`backendName=netease.gdstudio`、`containerRaw=flac`、`receivedBytes=86414121`、`status=completed`。
- `r32-flac-verify.txt`：拉回文件头 `66 4c 61 43` = `fLaC`、86,414,121 B、sha256 `ac05a3ac…`。
- `r32-07-downloads-completed.png` → `r32-08-swipe-actions.png` → `r32-09-after-delete.png`：测试条目左滑删除；`device-downloads-r32-after-clean.json` 681 条、无《别离开》记录。
- 录屏：`r32-t68-lossless.mp4`（约 50s）。

## r34 = 2.5.21 (28) · 4ce077c8 · 2026-12-29 13:39:41 安装（`install-r34-sign.log`）

> r34 相对 r32（c2712b01）的 diff 只改在线播放补源分流（F1）与把 `resolveRescue` 移到同文件 extension（G06）；下载选档路径逐行等价。

- 13:40–13:46 真机重验《别离开》无损**未达预期**：弹「只有高品」（`r34-01..03-lossless-*`、`r34-t68-lossless*.mp4` 是失败尝试录屏），`device-downloads-r34-upstream521-high.json`：`actualQualityRaw=high`、`backendName=netease.player`、`containerRaw=mp3`；`r34-04-diag-viewer.png`：`stream.resolved target=qq_002hwtIV2QWZNl stage=rescue backend=netease.player source=netease_1462631921 sourceDuration=249 kbps=320 container=mp3 bytes=9953325`；13:41/13:45 两次重试（`r34-05..16`）结果相同。
- 判定 = **上游 gdstudio API 故障**（`r34-upstream-outage.txt`）：13:46 本机同参只读探针 gdstudio exact 返回 `HTTP Error 521: <none>`（0.95s）；同时 netease.player 200/0.08s、oiapi 200/0.08s 正常；12:19 同一探针 gdstudio 200/0.71s 返回 FLAC。
- 清理：取消 awaiting 记录（`r34-17-after-decline.png`），`device-downloads-r34-after-clean.json` 681 条、无 `qq_002hwtIV2QWZNl`。
- 结论：r34 的无损重验被上游 521 阻断，**不写成通过**；无损下载路径的真机通过证据是 r32（同代码路径，diff 见上）。
