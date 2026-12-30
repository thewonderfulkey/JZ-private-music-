# T77/T79 · 下载完成自动内嵌/回填 + 缺失封面 · 旧能力逐项核对与真机入口取证（2026-12-30）

> 范围：T77（下载完成自动内嵌歌词/封面/歌手/专辑，回填旧库只补缺，保留手动写回）、T79（缺失封面统一取图并回填）。
> 设备：iPhone 15 / iOS 27.2.1；App r49 = 2.5.22 (29) / 产品 head `2cadc002`。
> 本文件补齐交接待验项「旧缺项逐项清单」与「手动『写回所选』入口」；不新增产品代码。

## 1 旧线能力逐项核对（旧线只读：`ios/JZMusicHelper/Services/DownloadManager.swift`、`AudioTagEmbedder.swift`、`DownloadCompanion.swift`）

| # | 旧能力（旧线位置） | v3 对应实现（位置） | 结论 / 证据 |
|---|---|---|---|
| 1 | 下载完成后自动取词（`fillCompanion` L1125 → `LyricsService.fetch`） | `LocalLibrary+AutoFill.swift` L10 `autoFillMetadata` → 唯一 `LyricsEngine`（过质量闸/时长闸） | 已迁移。r40 真机新下载 Timber：`USLT` 3,084 字（`evidence/v3-M8-23/device/t77-t79-2026-12-30.md`） |
| 2 | 下载完成后自动取图并压缩（旧 maxPixel 600） | `autoFillMetadata` → 唯一 `CoverResolver.cover(for:)` + `RemoteImageLoading`（`LocalLibraryPolicies.Writeback.autoFillCoverMaxPixel = 1024`） | 已迁移（清晰度更高）。r40 真机 Timber `APIC` 306,340 B image/jpeg + 旁车 |
| 3 | 写回歌手/专辑/歌名到文件（`Fields`） | `TagFieldSet(title:artist:album:lyrics:coverData:)` → 唯一 `TagWriteback` | 已迁移。r40 真机回读 `TIT2=Timber`、`TPE1=CDM Project`、`TALB=Timber`；单测 `WritebackBatchTests` |
| 4 | 写旁车 `Download/Lyrics/<基名>.lrc`、`Download/Cover/<基名>.jpg`（`DownloadCompanion.writeSidecars` L86） | `LocalLibraryPolicies.Writeback.*SidecarPath` + `LocalLibrary.writeSidecars` | 已迁移。r40 下载新增 2 旁车；r38 启动回填 Cover 680→681、Lyrics 662→663 |
| 5 | 文件已自包含就跳过联网（`DownloadCompanion.LocalTagRules` L1339 `isSelfContained/isFullySelfContained`，`fillCompanion` 首段） | `autoFillMetadata` 先读 facts+旁车：有可信词不再取词、有内嵌/旁车封面不再取图、`missingTag` 才可写；启动 `needsAutoFill` 只挑缺项 | 已迁移（按字段判断，比旧版更细）。单测 `testBackfillOnlyTouchesItemsMissingMetadata`（完整项不重写） |
| 6 | 部分自包含只补缺（旧 `fillLyricsOnly` L1079） | 歌词/封面/字段三条取数分支互相独立，缺哪项取哪项 | 已迁移。单测 `testAutoFillRejectsBadLyricsAndStillWritesCover`（坏词不写、封面仍写） |
| 7 | 写回 MP3/FLAC/M4A，音频体不变、回读校验、失败保留原文件 | `TagWriteback` + `TagContainerEditor`（MP3 ID3v2 / FLAC Vorbis+PICTURE / M4A ilst；`audioBodyUnchanged` + 回读字段校验） | 已迁移且更严格。M5-S3 真机 E 轮 ID3 字节级取证；r40 MP3 写回真机；单测 `TagWritebackTests` |
| 8 | 不支持的容器只写旁车、不假装成功（旧 `AudioTagEmbedder` 返回 `.unsupported`） | `TagContainerEditOutcome.sidecarOnly`（wav/ogg/ape/aac/unknown）→ `writeSidecars` | 已迁移。M5-S3 真机 F 轮（wav 只写旁车、wav sha256 不变） |
| 9 | 批量「写回 song info」进度/停止/报告/跳过已对齐（`writeSongInfoToFiles` L3118、`writeSongInfoStep` L3303） | `LocalLibrary.writeback` + `BatchWritebackSheet`（进度/停止/报告、停止后已完成保留） | 已迁移。M5-S3 真机 G 轮 2 首；单测 `testBatchWritebackWritesEveryTargetAndReportsCounts`、`testStopKeepsCompletedItemsAndDoesNotStartRemaining` |
| 10 | 手动入口 | `DownloadMoreMenu` 的「写回所选 N 首」（`downloads.writebackSelected`） | 保留且真机复验入口存在（§2） |
| 11 | 旧 `MetadataIQ.match` 在 `fillCompanion` 里自动匹配元数据 | v3 自动写回不调用匹配；匹配保留在「编辑保存/重新匹配」(`LocalLibrary.rematch`) 与导入补全队列（`MetadataCompletionQueue`） | **有意不迁入自动写回**：v3 口径「导入只读文件标签、不做在线自动补全整库」（`docs/requirements/2026-12-24-下载导入与歌词交互修复.md` §3）；下载记录自带平台元数据。现有 681 条中 21 条缺专辑（含 9 首 SUNO），记录与文件均为空；无匹配结果时不猜。 |
| 12 | 旧手动批量写回顺带补取缺失封面（`writeSongInfoStep` L3303） | v3 手动写回只写记录字段 + 已有旁车（`LocalLibrary.writeback` → `tagFields(for:)`）；取词取图统一由下载完成/启动回填自动负责 | **有意收窄**：老板口径「自动为主、手动兜底」；自动回填失败时下次启动仍会只补缺重试。单测 `testWritebackSkipsBadLyricsSidecarButKeepsGoodOnes` 守住坏词不写 |
| 13 | 旧 `companionState`（pending/running/done/confirm/failed）落盘态与确认 UI | v3 不落盘逐条补全状态；下载完成订阅 + 启动只补缺（`DownloadMetadataAutoFill`，按记录签名去重） | **设计替换**：v3 以「只补缺 + 启动幂等回填」实现自动重试，不需要人工确认队列；未迁移确认 UI，符合老板「尽量不需要人工手动操作」 |
| 14 | 旧封面压缩上限 600px | 新 `autoFillCoverMaxPixel = 1024` | 参数变更，非缺项 |

结论：旧版下载后自动补全链路（取词/取图/写旁车/内嵌/回读校验/批量写回/只写旁车）全部有 v3 对应实现与证据；两处旧行为（自动在线匹配、手动写回顺带取图）是**有意收窄/由自动链路接管**，已在上表写明依据；不构成 T77/T79 的遗留缺项。

## 2 手动「写回所选」入口真机取证（r49）

- 路径：打开 App → 底部 Tab「下载」→ 右上「多选」→ 选中 1 首（《眉南边》）→ 左上「⋯」。
- 观察到菜单两项：「导入本地音乐」「**写回所选 1 首**」（未执行写回，避免改动用户文件；选中态与入口见截图）。
- 截图：`device/downloads-r49.png`（下载页 681 首）、`device/downloads-select-r49.png`（多选态）、`device/downloads-more-writeback-entry-r49.png`（菜单含「写回所选 1 首」）。
- 功能验证：M5-S3 真机清单 E/F/G 轮（写回/只写旁车/批量写回进度与停止）已验；本轮 r49 复验入口仍在，未改此链路代码。查看后已点「完成」退出多选，设备未改动任何记录/文件（`Downloads.json` 仍 681 条）。

## 3 库状态只读统计（2026-12-30 15:02，r49）

见 `library-summary-2026-12-30.json`（只含结构统计，不含歌词正文）：
- completed 681：容器 FLAC 647 / MP3 34；origin localFile 680 + network 1。
- 缺失封面 0、缺失歌词（fileTruth.lyrics 空）0；缺失专辑记录 21（文件同为 empty）。
- 非无损（容器非 flac/wav/ape）34 首 = T76 的候选集合（见 T76 需求/设计）。

## 4 未验 / 风险

- 本轮未逐首播放 19 首无词（旧证据：坏词 3 首，其中 2 首已修复、1 首 `空壳` 仍被质量闸拦截，UI 显示「暂无歌词（词源内容异常，已拦截）」）。
- 自动写回依赖网络获取词/图；离线时保留旧文件、下次启动只补缺重试（`needsAutoFill` 按 fileFacts 判断）。未在真机模拟长时间断网下多次启动的请求计数。
- 21 条缺专辑未在线匹配（见 §1 #11，口径有意）；如需补专辑，应走「编辑保存自动匹配」或另行拍板是否开启全库自动匹配。
- 旧版「写回后未对齐清单/重试未解决」等 UI 文案未在 v3 迁移（v3 有 `BatchWritebackSheet` 报告）；属 UI 形态差异，不影响文件写回能力。
