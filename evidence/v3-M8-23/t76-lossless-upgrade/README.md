# T76 · 下载库无损升级 · 证据（2026-12-30，产品 head `35501c6` / r51）

> 需求：`docs/requirements/2026-12-30-下载库无损升级.md`；设计：`docs/design/2026-12-30-下载库无损升级设计.md`。
> 老板口径（2026-12-29）：没有真无损源的歌保留现状、不删；有身份确认的真无损才替换并删旧；现有降档下载选项不动。本轮按最小解定为**手动入口**（下载页 ⋯「无损升级 N 首」），不做后台自动升级。

## 1 实现（复用唯一引擎）

- `JZDomain/Download/LosslessUpgrade.swift`：`LosslessUpgradeRules`（候选：completed+文件在+容器已知且非无损；可用：network 源 + `QualityPicker.satisfies(.lossless)`；保留/中止口径；容器嗅探必须无损）+ 替换/报告/进度模型 + `LosslessUpgradeApplying` / `LosslessUpgradeServing`。
- `LosslessUpgradeEngine.swift`：逐首串行批次。`seeds.seed` → 唯一 `StreamEngine.resolve(quality: .lossless)`（身份闸/跨平台补源/下载时间档案）→ 输出必须 `.network` 且 `.lossless` → `DownloadFileNaming` 新名 → 拒绝同路径/目标已存在 → 唯一 `DownloadTransporting` → `DownloadVerifier` + `StreamVerifier.sniffContainer` 必须无损 → `applyLosslessUpgrade`；失败/停止只删本次新下载残留。Wi-Fi 闸（`wifiOnlyDownload`+`isCellular`）；403/429/离线/超时/取消中止整批；noSource/identityRejected 记“保留”。
- `DownloadEngine+LosslessUpgrade.swift`：候选列表 + 成功后的记录交换（改记录→`persistAll`→`broadcast` 触发既有自动回填→再删旧文件；旧旁车基名不同才删）。`DownloadEngine.swift` 仅把 6 个成员从 private 放开给同模块扩展；既有状态机语义未改。
- UI：`DownloadMoreMenu` 增「无损升级 N 首」（编辑态有选中只算所选候选）；`LosslessUpgradeSheet` 进度/停止/结果；`DownloadModel` 注入可选 `LosslessUpgradeServing`；`AppContainer+Download.swift`（下载工厂从 AppContainer 拆出满足 G06，pbxproj 登记新文件）。`LosslessUpgradeSheet` 运行中禁下拉关闭。
- 取消不依赖系统回调：`BackgroundDownloadTransfer` 对用户取消不发事件（`didCompleteWithError` 里 cancelled 提前 return），所以引擎用自有 `TransferWaiter`，`stopLosslessUpgrade()` 直接完成等待点并 cancel 传输（否则等待会挂起）。

## 2 本地判据

- Core（WSL Swift 6.0.3，`verify.sh --core-only`）：**1933 tests / 0 failures**（基线 1920→1933；+13 `LosslessUpgradeTests`：规则候选、成功后验真才 apply、低于无损保留不下载、noSource 保留继续、离线中止、仅 Wi-Fi 蜂窝拦截、目标已存在拒绝覆盖、验真失败清残留、apply 失败清残留、停止取消不应用、进度流、DownloadEngine 记录交换、未知记录拒绝）；日志 `.tmp_t76/core2.log`、`build/verify-logic.log`。
- 静态闸：G06 首红（AppContainer 607 行 / 401 行）→ 拆 `AppContainer+Download.swift` 后通过；再未单独跑本地全量 gates，以 CI verify-fast #94 gates 66/66 为准。
- 适配器：未改 JZNetwork；CI #94 adapters 52/0。

## 3 CI（产品 head `35501c6`）

- verify-fast **#94 success**（run `52705508353`）：gates 66/66 + logic **1933/0** + adapters **52/0**；归档 `../ci/verify-fast-94-*`。
- fast-ipa **#51 success**（run `52705511990`）：r51 = `JZ-Music-v2.5.22-35501c6-r51-ios-unsigned.ipa`，7,429,995 B，sha256 `59b03834f01544186b0990611a08b73d75437b6efa59608effe54669753e8a62`；归档 `../ci/fast-ipa-51-*`。
- 历史：fast-ipa #50 失败 = `AppContainer+Download.swift:37` 可选 existential 写法（`any X?` → `(any X)?`），已修在 `35501c6`。

## 4 真机受控验证（iPhone 15 / iOS 27.2.1；r51 于 16:01:22 签名安装）

### 4.1 受控数据（不碰用户原歌）

- 先备份设备 `Downloads.json` 与 `.bak`；额外注入 2 条合成记录（都指向同一份 9,864,712 B 测试 MP3 的副本），排在已完成最前（createdAt 最大）：
  - `晴天 / 周杰伦 / 叶惠美 / 269s`（`T76 - 晴天.mp3`）——用于验证可替换路径；
  - `T76无源测试 / 无人 / 测试专辑 / 200s`（`T76 - 无源.mp3`）——用于验证“无真无损保留”。
- 设备列表显示 **683 首**，前两行为这两条（`device/r51-downloads-683-top-two-test.png`）。

### 4.2 操作与结果

- 下载页「多选」→ 选两条 → ⋯ → 菜单出现「导入本地音乐 / 写回所选 2 首 / **无损升级 2 首**」（`device/r51-more-menu-lossless-2.png`）。
- 点「无损升级 2 首」→ 弹层 0/2 · 晴天、停止按钮（`device/r51-sheet-running-0of2.png`）；约 20 秒后结果卡：**「已升级 1 首 · 保留 1 首」**、**「保留原文件：T76无源测试」**（`device/r51-sheet-report-1upgraded-1kept.png`）。
- 只读取出 `Downloads.json`（`device/device-summary-2026-12-30.json`，不含歌词正文）：
  - 晴天记录：`fileName=周杰伦 - 晴天.flac`、`localPath=Download/Music/周杰伦 - 晴天.flac`、`quality=lossless`、`actualQualityRaw=lossless`、`containerRaw=flac`、`backendName=kuwo.yaohu`、`receivedBytes=55397039`、`origin=network`、`status=completed`；
  - 无源记录：`fileName=T76 - 无源.mp3`、`quality=standard`、`containerRaw=mp3`、`origin=localFile`、字节不变——**原文件与记录原样保留**；
  - 旧 `T76 - 晴天.mp3` 已被删除；`T76 - 无源.mp3` 仍在。
- 拉回升级后的 FLAC：文件头 `fLaC`、`mutagen` 读到 44,100 Hz / 24 bit / 2ch / 269.75s；标签 `TITLE=晴天`、`ARTIST=周杰伦`、`ALBUM=叶惠美`、`LYRICS`、`APIC(picture)` 1 张 44,048 B；**文件 55,443,123 B**（下载后由既有自动回填写入歌词/封面，记录 `receivedBytes` 保留下载字节数 55,397,039）；同时生成旁车 `Download/Cover/周杰伦 - 晴天.jpg`、`Download/Lyrics/周杰伦 - 晴天.lrc`——T77/T79 自动回填链路对新 FLAC 生效。
- **清理恢复**：杀 App → 恢复 `Downloads.json` 与 `.bak` 原备份 → 删除 `T76 - 无源.mp3`、`周杰伦 - 晴天.flac`、对应新旁车（不存在的 `T76 - 晴天.mp3` 等无需删）→ 重开 App：**681 completed、测试记录 0、容器分布 FLAC 647 / MP3 34、Music 681 / Cover 681 / Lyrics 663**；用户原有 `周杰伦 - 晴天 2.flac` 等未动。

## 5 未验 / 边界

- **未在真机对真实 34 首 MP3 跑整批**（避免替用户真正删旧/下载大文件；只做了 2 条受控记录：1 成功替换 + 1 保留）。真实 34 首仍是 34 首 MP3（库已恢复）。需要在设备上由老板点一次「无损升级 34 首」做最终验收/保留名单。
- 停止按钮、仅 Wi-Fi 蜂窝拦截、目标已存在、验真失败清理残留：单测覆盖，未逐项真机触发。
- 手动触发（无后台自动）；旧版“标准/高品”降档口径未改。
- 升级成功的文件由既有自动回填写标签（已经真机看到 FLAC 标签/封面），但自动回填发生在升级后异步，验证时等待了列表刷新（~20s 内完成）。
- KB：见 plan/HANDOFF 的 KB 判定（新增 KB-0048 记录无损升级口径与“用户取消不发传输事件”坑）。
