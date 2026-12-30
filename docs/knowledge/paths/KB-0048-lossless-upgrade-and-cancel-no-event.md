# KB-0048 · 下载库无损升级（T76）与「用户取消不发传输事件」坑

- **类型**：rule
- **领域**：下载 / 无损 / 本地库 / 取消语义
- **关键词**：无损升级, 旧 MP3 换 FLAC, 下载库无损, LosslessUpgradeEngine, 不误删, 身份闸, 真无损, 保留原文件, 取消无事件, BackgroundDownloadTransfer, didCompleteWithError, TransferWaiter, T76
- **状态**：active
- **首次发现**：2026-12-30（T76 落码 + r51 真机受控验证）
- **关联**：`docs/requirements/2026-12-30-下载库无损升级.md`、`docs/design/2026-12-30-下载库无损升级设计.md`、`evidence/v3-M8-23/t76-lossless-upgrade/`、commit `c938bf17`/`35501c6`、KB-0037（下载选档跨平台补源）、KB-0041（seek 与 FLAC）

## 现象（用户可观察）

- 下载库里 34 首旧 MP3（含 SUNO V5、翻唱/R&B）只有有损；平台上有同一录音的真无损时，用户希望一键换无损；没有真无损时必须保留原文件并告知。
- 真机 r51 受控验证：2 条测试记录（晴天=可替换、T76无源测试=无源）→ 弹层「已升级 1 首 · 保留 1 首」「保留原文件：T76无源测试」；晴天记录变 `quality/actualQuality=lossless`、`container=flac`、`backend=kuwo.yaohu`、`receivedBytes=55397039`、`origin=network`，新文件 `周杰伦 - 晴天.flac`（fLaC / 44.1k / 24bit / 269.75s）并由既有自动回填写入 TITLE/ARTIST/ALBUM/LYRICS/封面（文件 55,443,123 B）；旧 MP3 被删；无源记录保持 `T76 - 无源.mp3`/standard/mp3/localFile 原样。

## 取证（怎么确认为真）

- 真机：`evidence/v3-M8-23/t76-lossless-upgrade/device/r51-more-menu-lossless-2.png`（菜单「无损升级 2 首」）、`r51-sheet-running-0of2.png`、`r51-sheet-report-1upgraded-1kept.png`、`device-summary-2026-12-30.json`；拉回 FLAC 的 `mutagen` 读数（44.1k/24bit/2ch/269.75s、1 张 44,048 B 封面、TITLE/ARTIST/ALBUM/LYRICS）；清理后 681 条 / 测试记录 0 / 用户原有 `周杰伦 - 晴天 2.flac` 未动。
- 单测：`LosslessUpgradeTests` 13 条（Core 1933/0）：候选/真无损/保留、低于无损不下载、noSource 保留继续、离线中止、仅 Wi-Fi 蜂窝拦截、目标已存在拒绝覆盖、验真失败清残留、apply 失败清残留、停止取消不应用、进度流、DownloadEngine 记录交换/未知记录拒绝。
- 代码事实：`BackgroundDownloadTransfer.didCompleteWithError`（约 L169-174）：`cancelledByUser.remove(id) != nil` 时直接 `guard !cancelled else { return }`，**不发 `.failed` 事件**；因此只等 `transport.events()` 的等待点在用户点「停止」后会永远挂起（除非系统另有回调）。

## 根因（为什么）

1. 无损升级必须复用唯一 `StreamEngine.resolve(quality: .lossless)`（身份闸 + 跨平台补源 + 下载时间档案）与 `QualityPicker`/`DownloadVerifier`，不能自己搜歌/判音质；如果解析结果低于无损或来自本地/缓存，必须当作“没有真无损”保留而不是换错版本。
2. 原子性顺序：新文件必须在目标路径验真（`DownloadVerifier` + `StreamVerifier.sniffContainer` 必须无损）之后，才能更新记录；记录先 `persistAll()` + `broadcast()`，再删旧文件，避免中途崩溃丢歌。
3. 目标路径已存在必须拒绝覆盖（`adopt` 会覆盖），否则可能盖掉用户已有文件。
4. **取消坑**：下载传输层对用户取消不发事件（见取证）；任何等待传输结果的编排都必须有自己的等待点（`TransferWaiter`），由 `stop` 直接完成等待并 cancel 传输，不能依赖 `.failed(.cancelled)` 事件。
5. 升级成功后把 `finishedAt` 设为当前、`fileFacts=nil`，既有 `DownloadMetadataAutoFill` 观察器才能按新签名触发自动回填（歌词/封面/标签/旁车）。

## 有效解法（现在怎么做）

- `LosslessUpgradeRules`：候选 = completed + !fileMissing + localPath/fileName 有值 + 容器已知且非无损（flac/wav/ape 不动；unknown 不猜）；可用 = `audio.origin == .network && QualityPicker.satisfies(audio, want: .lossless)`；`noSource`/`identityRejected` → 保留；`offline`/`timeout`/`cellularBlocked`/`cancelled`/`httpStatus(403|429)` → 中止整批；落盘容器嗅探必须无损。
- `LosslessUpgradeEngine`（actor，逐首串行）：`seeds.seed` → `streams.resolve(quality: .lossless)` → 真无损/网络源判定 → `DownloadFileNaming` 新名 → 同路径/目标已存在拒绝 → `transport.start`（独立 `DownloadID`）→ `TransferWaiter` 等结果（自己订阅 `transport.events()` 一次，按 ID 派发）→ 验真 → `applier.applyLosslessUpgrade`；任何失败/停止只 `files.remove(newPath)`，旧文件/旧记录不动。仅 Wi-Fi 用 `settings.wifiOnlyDownload()` + `network.isCellular()`。
- `DownloadEngine.applyLosslessUpgrade`：按 `order` 找记录→检查 completed/目标不同→改 fileName/localPath/container/backend/requested·actual=.lossless/progress/origin=.network/finishedAt/fileFacts=nil→`persistAll()`→`broadcast()`→删旧路径；旧旁车只有基名变化才删。
- UI：`DownloadMoreMenu`「无损升级 N 首」（编辑态有选中只算所选候选）；`LosslessUpgradeSheet` 进度（`finished/total · 曲名`）/停止/结果（summary + 保留曲名 + 失败 `FailureCopy`）；`interactiveDismissDisabled(running)`；`DownloadModel` 可选注入服务，未注入（demo）不显示入口。
- 复跑验证：`bash tools/dev/verify.sh --core-only`（1933/0）；CI verify-fast #94 / fast-ipa #51 / r51 真机；设备受控数据步骤见 evidence README §4（先备份 `Downloads.json` 与 `.bak`，注入 2 条合成记录，测后恢复并删除测试文件，确认 681 条 / 0 测试记录）。

## 防再犯（闸 / 结构约束）

- 复用约束：不新写搜索/身份/取流/下载/写回引擎；候选/真无损/中止/嗅探全部在 `LosslessUpgradeRules` 唯一实现。
- 测试：`LosslessUpgradeTests` 覆盖“验真前不 apply / 失败只清新文件 / 停止不应用 / 目标存在拒绝 / 仅 Wi-Fi 拦截 / 离线中止 / noSource 保留”。
- 编码约束：任何等待 `DownloadTransporting` 结果的代码不得只依赖 `.failed(.cancelled)` 事件；用 `TransferWaiter` 类做法（stop 直接完成等待点）并写单测。
- 顺序约束：记录先持久化再删旧文件；禁止先删旧再回落新记录。
- 未做：**未对真实 34 首跑整批**（真机只做 2 条受控记录：1 成功替换 + 1 保留）；手动入口（无后台自动）；停止/仅 Wi-Fi/目标冲突/验真失败只由单测覆盖。

## 检索提示（下次遇到什么先看这张）

- “无损升级/旧 MP3 换 FLAC/下载库无损/升级后旧文件没删/取消升级卡住/升级目标冲突/无损升级为什么保留了” → 先看这张。
- 相关：KB-0037（下载选档跨平台补源 + 身份闸）、KB-0041（FLAC 容器/seek）、`evidence/v3-M8-23/t76-lossless-upgrade/`。
