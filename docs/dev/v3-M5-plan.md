# v3-M5 施工计划：收藏 + 下载 + 导入

> **片 1 交付状态（2026-12-14 01:22）**：PASS。代码 `0da1d6ee`；CI run #49136185882（r33）四 job 全绿
> （模拟器 13 条 UI 用例 0 失败，含收藏 5 条）；真机 12/12（收藏/取消/重启保留/最近播放/三处心形一致）；
> 证据包 `evidence/v3-M5/`（`judge.md` 为独立裁判 PASS；第 1 轮 FAIL 是解包时区，已修并留档）。
>
> **片 2 交付状态（2026-12-14 17:27）**：PASS。代码 `90b75d81`；CI run #49241733966（r38）四 job 全绿
> （`DownloadsUITests` 8 条 0 失败、21 条 UI 用例全绿；386 条断言 0 失败；15 道闸 + 15 场考试含 **G18 下载第二源**）；
> 真机七轮 a/b/c/d/e/f/g 全 PASS（下载三档 → 低档先问 → 完成 → 本地播放 / 重启保留 / 文件丢失→重新下载 /
> 去重 / 锁屏后台完成 47.6%→100% / 左滑删除含文件 / 搜索结果长按入口）；证据包 `evidence/v3-M5/manifest.json`
> （被验代码 `90b75d81`），片 2 判决见 `evidence/v3-M5/judge-s2.md`（第 1 轮 FAIL 修复后第 2 轮 PASS，
> 补录屏后第 3 轮 PASS）。
> **诚实缺口**：完成通知未观察到（需求口径「权限可拒不影响」）；保存位置换目录、未解决清单弹层只有模拟器证据。
> **已补**：FR-DL-010 真机断网分支由机主 37s 录屏取证（飞行模式、无 Wi-Fi/蜂窝，点已完成行后音频连续 32.75s），
> 见 `evidence/v3-M5/device/downloads/offline-playback/`。
>
> **片 3 交付状态（2026-12-14 23:00）**：**PASS**。代码 `b60e9190`（分支 `v3/m5-library`）；CI run #49
> （id `49302856533`，run_attempt 2）四 job 全绿：gates（16 闸 + 16 考试 + pbxproj）、logic（**477 断言 0 失败**，
> 基线 464→477，0 skip）、simulator（**26 条 UI 用例 0 失败**，含新增批量写回弹层用例）、ipa（r49 未签名包 2,501,684 B）。
> 真机走查 12 轮全 PASS：A 17/17、B 3/3、Q 4/4、Q2 2/2、C 18/18、D 15/15、E 10/10、F 10/10、G 10/10、H 11/11、I 16/16、C2 23/23；
> 证据包 `evidence/v3-M5/manifest.json`（`code-sha b60e9190`，6 条 criteria 全 ok；`device/import` 195 张截图、
> 222 个证据文件），独立裁判 PASS 见 `evidence/v3-M5/judge-s3.md`；导航 `evidence/v3-M5/S3-EVIDENCE-INDEX.md`。
> 真机走查中修掉的真问题：导入按钮/报告在长列表末尾够不着、存储自检会误删旧版 688 首未迁移歌曲、
> `.Trash`/隐藏临时文件扫不到、批量写回缺进度/停止/报告 UI 且弹层宽度 bug、ID3 UTF-16 剥尾 0 导致写回失败、
> 只改歌名伪造封面旁车。判据表 §1.6，文件归属 §1.9；G20 导入第二源闸 + 40 条考试入列。
> **诚实缺口**：系统文件选择器未真机选文件；批量写回「停止」进行中态未截到（停止语义由 `WritebackBatchTests` 证明）；
> 相册选封面未真机点；删除记录不回收旁车/补全队列任务（已知限制）；清理测试数据时误删旧版《晴天》两个旁车已恢复
> （`device/import/INCIDENT-legacy-companions-restored.md`，不能保证逐字节一致）；首次 I 轮清空旧 `.Trash` 9 个诊断包。
>
> **片 4（设置页，11 组）交付状态（2026-12-15）**：**PASS**。代码 `7dfe2171`（分支 `v3/m5-library`）；本机判据全绿（17 闸 + 17 考试，含 G21；`swift test` **555 断言 0 失败**，基线 477→555）；CI run #52（id `49336205380`，attempt 3，macOS 排队被取消后自动重试）四 job 全绿：gates / logic（555/0）/ simulator（**37 条 UI 用例 0 失败**：原 26 + 新增 `SettingsUITests` 10 + `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer` 1；耗时 1069s）/ ipa（`JZ-Music-v2.5.0-7dfe217-r52-ios-unsigned.ipa` 2,726,113 B；全能签签名后 `build/signed/JZ 音乐_2.5.0_20261215013124.ipa`）。
> 真机走查：13 轮 + cleanup 全 PASS（A 46/46、B1 8/8、B2 12/12、C1 15/15、C2 27/27、D1 16/16、D2 7/7、D3 25/25、E1 15/15、E2 10/10、F1 10/10、F2 5/5、F3 5/5、cleanup 16/16；`device/settings` 26 checks 全 true、post 状态复原、旧数据未动）；证据包 `evidence/v3-M5/manifest.json`（`code-sha 7dfe2171`，6 条 criteria 全 ok，731 张截图），独立裁判 PASS 见 `evidence/v3-M5/judge-s4.md`，导航 `evidence/v3-M5/S4-EVIDENCE-INDEX.md`。
> 老板 2026-12-14 拍板范围：歌单组只放说明行（歌单导入 IMP 是后续片，不放占位入口）；心动模式组只做熟悉度滑杆（不感兴趣计数/恢复等 M7 心跳引擎）；关于页本轮做版本/构建号/版权声明/数据保留规则/诊断条数，完整「一键导出诊断」（FR-MULTI-004）与关于页四项（FR-MULTI-006）仍留 M8。
> 诚实缺口：iCloud 整机恢复、FR-PLAY-011 飞行模式播缓存、识曲倒计时消费、车载续播、关于页四项/一键导出诊断、自定义外部保存位置备份排除未在本片真机覆盖；心动滑杆真机按默认值读回、未拖动；E1/E2 因 pre 已有收藏改为搜索结果新增/收藏页取消《晴天》；C1/C2/E1 中文输入走拼音候选；F1 先播本地歌生成诊断记录；详见 `docs/dev/v3-M5-S4-device-checklist.md` §4。

> 依据：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §12 M5 行（预估 3 片）、§4.10–4.12、§5.5、
> 需求 §5.8/§5.9/§5.10/§5.14；判据口径同 M4（每片：判据先红 → 实现 → 本片判据 + 相邻面回归 → 证据包 + 独立裁判 PASS）。
> 上一里程碑 M4 已 PASS（`evidence/v3-M4/judge.md`），基线 `min_tests=336`（实测 339）。

## 0 范围与切片

架构预估 3 片；本计划拆 **4 片**（把「设置页 11 组」从导入里分出来，避免一片里塞两类风险）。

| 片 | 交付 | 不做（留给后面） |
|---|---|---|
| **S1 收藏域** | `LibraryStore` 收藏/最近/识曲历史（唯一可写 + `FavoriteState` 投影 + 原子写/备份/降级）；收藏页（头图/首数/播放全部/随机/本页搜索/定位/空态）；最近播放页 + 发现页入口；心形四处一致（播放页/搜索结果/MiniPlayer/收藏页）；收藏快照展示一致；收藏栏 Tab 落地 | 疑似重复复核（FR-FAV-003，S 级，登记 M9）；识曲历史 UI（M7 产出后才有点击来源） |
| **S2 下载** | `DownloadReducer` 全事件表 + `DownloadEngine` 状态落盘（queued/resolving/downloading/verifying/completed/failed/cancelled）；下载页三组 + 搜索 + 歌手筛选；行操作（取消/删除含文件/重试/编辑多选）；唯一入口 `DownloadFlow`；三档 + 低档先问；95% 体积 + 容器复核 + 失败删残file + 不自动重试；仅 Wi-Fi 拦截；去重；文件丢失标记；本地播放；未解决清单；保存位置；后台会话 + 完成通知 | 断点续传（明确不做，架构 §4.11 已否） |
| **S3 导入/写回** | 文件选择器多选导入 + App 目录浏览；读标签（歌名/歌手/专辑/时长/封面/歌词）；`MetadataCompletionQueue`（有状态/预算/失败上限/落盘恢复）；元数据编辑 + `ManualOverrides` 锁定；对齐检查；`TagWriterPort` 写回（音频体一字节不改 + 回读校验 + 不支持容器只写旁车）；批量写回进度/停止；本地与在线去重；`StorageAudit` 存储自检 | 歌单导入（IMP 系列，架构里独立模块，登记后续片） |
| **S4 设置页** | 11 组设置页（外观/播放/存储/歌单/心动/歌词/播放缓存/识曲/下载/数据/关于）；外观三档立即生效；歌词/播放缓存条数与清空；下载开关；数据清理二次确认；关于页版本号 + 诊断条数 | Widget/Intents/车载（M8） |

## 1 S1 退出判据（本片判据表）
| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| S1-1 | 收藏只有一个写入口、一个状态源 | `LibraryStore` 是唯一可写收藏；`FavoriteState` 投影；新闸 **G17 收藏第二源**（Features 层自持收藏数组 / 自建 FavoriteStore / 直写收藏文件必红，带考试） | FAV-001 |
| S1-2 | 心形四处实时一致 | 播放页心形 → 搜索结果 / MiniPlayer / 收藏页同时变；`FavoritesUITests.testHeartSyncsAcrossEverySurface` | FAV-001 |
| S1-3 | 收藏页可用 | 头图 + 首数 + 列表 + 播放全部 / 随机 / 本页搜索 / 定位 + 空态引导；`FavoritesUITests` | FAV-002 |
| S1-4 | 最近播放上限 50、最新在前、去重前移、整列队列、可清空、发现页有入口 | `LibraryStoreTests.testRecentPlaysCapAndDedupe…` + `RecentPlaysUITests` | FAV-004 |
| S1-5 | 展示一致（收藏存快照，四个界面同字段） | 单元：快照往返逐字段相等；UI：收藏页与播放页同一首字段一致 | FAV-007 |
| S1-6 | 持久化：杀进程不丢、坏文件降级不崩 | 单元：新实例重载 / 损坏文件 / 备份恢复；真机：收藏 3 首 → 杀进程 → 重开仍在 | FAV-008 |
| S1-7 | 识曲历史存储（上限 50 / 清空） | `LibraryStoreTests`（UI 留 M7） | FAV-006 |
| S1-8 | 搜索历史仍 20/去重/清空（相邻面回归） | 既有 `LibraryStoreTests` 全绿 | FAV-005 |
| S1-9 | 断言数只增不减 | `min_tests` 抬到本片实测值；0 skip | NFR-TEST-002 |
| S1-10 | 模拟器 UI 用例全绿 + 真机收藏冒烟（收藏/取消/收藏页/杀进程保留） | CI simulator job + `evidence/v3-M5/device/` | FAV-001/008 |

## 1.5 S2 退出判据（下载片）

> 架构 §4.11 的状态表补一态 `awaitingConfirmation`：FR-DL-002「只拿到低档必须先问」必须在
> 提交字节**之前**停住，UI 需要一个可观察的暂停态；其余七态不变。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| S2-1 | 下载入口唯一（播放页 / 结果行 / 收藏页 / 下载页） | 四入口共用 `DownloadModel` + `DownloadPanel`；新闸 **G18 下载第二源**（Features 不许构造 `DownloadEngine(`、记录路径只许 Domain 写、状态字面量只许 Codec 落盘）+ UI 用例（播放页入口） | DL-001 |
| S2-2 | 三档 + 只拿到低档先问 | `DownloadReducerTests`（低档 → `awaitingConfirmation`，确认前无传输）+ `DownloadEngineTests`（确认前 `transport.started` 为空）+ UI 三档按钮 | DL-002 |
| S2-3 | 状态机全事件表 + 状态落盘 | `DownloadReducerTests` 全事件/非法迁移/冷启动；`DownloadEngineTests` 完成后新 store 重载仍 completed | DL-004 |
| S2-4 | 完整性：实收 ≥ 声明 95%、容器头复核、假 200/加密/占位拒收、失败删残file | `DownloadEngineTests`（短文件、HTML、删残file）+ `DownloadPolicies.sizeTolerance` | DL-004 |
| S2-5 | 失败不自动重试、左滑手动重试 | `DownloadEngineTests`（failed 后 started 仍为 1；retry 后为 2）+ UI 左滑重试 | DL-004 |
| S2-6 | 后台下载 + 完成通知（权限可拒不影响） | 后台传输端口 + `DownloadNotifierLive`；真机锁屏 2 分钟进度前进/完成 | DL-005 |
| S2-7 | 仅 Wi-Fi：蜂窝下拦截且不产生流量 | `DownloadEngineTests`（cellular + wifiOnly → `.rejected(.cellularBlocked)`，started 为空） | DL-006 |
| S2-8 | 文件名 `歌手 - 歌名.ext` + `Download/Music`、容器按文件头 | `DownloadEngineTests` 文件名；真机 AFC 看目录与扩展名 | DL-007 |
| S2-9 | 下载页主体：头图（首数/体积/保存路径）+ 播放全部/随机 + 三组 + 搜索 + 歌手筛选（并且） | `DownloadQueriesTests` + `DownloadsUITests`（三组/搜索/歌手） | DL-008 |
| S2-10 | 行操作：取消（进行中）/删除含文件（已完成）/重试（失败）/编辑多选 + 二次确认 | `DownloadsUITests`（左滑三态、批量删除）+ 真机 | DL-009 |
| S2-11 | 点已完成行播本地文件，断网可播 | 真机：飞行模式下点已完成行起播 | DL-010 |
| S2-12 | 保存位置：可选/新建/恢复默认；改位置只影响之后；不可写回默认并提示 | `DownloadEngineTests`（delegate + 只读目录拒绝）+ UI 保存位置 sheet | DL-011 |
| S2-13 | 进度条只在下载中出现，已完成行永不显示 | `DownloadsUITests`（已完成行无 `downloads.row.progress`） | DL-012 |
| S2-14 | 去重：已有/正在下载不产生第二条记录 | `DownloadEngineTests`（双击同 id、已完成 → alreadyDownloaded、记录数 1）+ 真机连点 | DL-013 |
| S2-15 | 未解决清单：可查看、整段复制、只重跑这些 | `DownloadQueriesTests` + `DownloadsUITests`（sheet 含失败与文件丢失） | DL-014 |
| S2-16 | 记录-文件一致：文件被删/移走标「文件丢失」并可重下 | `DownloadEngineTests`（refreshFilePresence）+ 真机 AFC 删文件后刷新 | DL-015 |
| S2-17 | 断言数只增不减 | `min_tests` 抬到本片实测值；0 skip | NFR-TEST-002 |
| S2-18 | 模拟器 UI 用例全绿 + 真机下载冒烟 | CI simulator job + `evidence/v3-M5/device/downloads/` | DL-001/005/007/010 |

## 1.6 S3 退出判据（导入/写回片）

> 口径来源：架构 §4.12（本地导入与写回）、§4.13 不含（歌单导入留后）、§6.2（`Data/MetadataQueue.json` 是补全队列唯一落盘）；
> 需求 §5.10 FR-LIB-001~008 + FR-DATA-004（存储自检）。
> **列表口径**：导入的曲目进 `Data/Downloads.json`（下载记录是「本地文件列表」唯一真值源，S2 已定）——
> 导入不新建第二份列表文件；`LocalLibrary` 只负责标签/补全/编辑/写回/对齐，不持列表。
> **写回口径**：`TagWriterPort` 只替换标签帧，音频体字节不变；纯逻辑（容器解析/重建）放可测层，平台层只做文件 I/O 与时长探测。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| S3-1 | 导入入口唯一（系统选择器多选 + App 目录浏览）；有进度、可取消、不残留 | `ImportServing` 唯一入口；新闸 **G20 导入第二源**；`ImportEngineTests`（11 用例）；UI `ImportMetadataUITests`（入口/关闭）；真机 A 轮（App 目录导入 5 首，17/17）。**缺口**：系统「选择文件」选择器仅模拟器点开入口 | LIB-001 |
| S3-2 | 导入后读标签（歌名/歌手/专辑/时长/封面/歌词）；缺失项进补全队列 | `ImportEngineTests` 逐字段（全有/全空/部分）+ 读标失败保留；真机 A/D 读标签、缺失进补全 | LIB-002 |
| S3-3 | 补全队列有状态（pending/processing/done/failed）+ 预算 + 失败上限 + 落盘恢复；不是常驻全量重跑 | `MetadataCompletionQueueTests`（12 用例）；真机 Q/Q2：5 pending attempts 0 → 一轮后 attempts 1/no-match 仍 pending → 重启后仍 5 pending（`MetadataQueue.json` 落盘核对） | LIB-002 |
| S3-4 | 元数据编辑：歌名必填/歌手/专辑/封面（相册选）；手填锁定不被自动匹配覆盖；保存即时生效 | `MetadataOverridesTests`（12 用例）；真机 C 轮编辑+锁定落盘；真机 C2 轮《晴天》重新匹配**真的命中**（qq matchedID）后锁定歌名仍是`晴天X`。**缺口**：相册选封面未真机点 | LIB-003 |
| S3-5 | 对齐检查：逐字段显示 一致/不一致/缺失/空；「以文件为准」用文件覆盖列表 | `AlignmentCheckerTests`（11 用例）；真机 D 轮：改 Y → 不一致 → 以文件为准 → 一致/列表回到`导入测试二`；真机发现并修「只改歌名伪造封面旁车」 | LIB-004 |
| S3-6 | 写回只替换标签帧、**音频体一字节不改**；失败保留原文件；写完回读校验；自报成功但读回不一致记失败 | `TagWritebackTests`（24 用例：mp3/flac/m4a 音频体逐字节相等、stco +delta、回读/失败注入、ffmpeg 真夹具 ID3 UTF-16 回归）；真机 E 轮 `writeback-proof.json`（AFC 拉回：audio body sha256 相等、ffmpeg 读 title=`导入测试一X`、时长不变） | LIB-005 |
| S3-7 | 不支持的容器（ogg/wav/ape）只写旁车并明确告知，不假装成功 | `TagWritebackTests.testWavIsSidecarOnly`；真机 F 轮：`只写旁车 1 首`，wav sha256 不变，lrc 旁车落盘（`f/sidecar.json`） | LIB-006 |
| S3-8 | 批量写回/批量编辑：进度可见、可停止；停止后已完成项保留 | `WritebackBatchTests`（4 用例：批量全写 + 停止后已完成保留、不开始下一首）；`BatchWritebackSheet`（进度/停止/结果）；UI `testBatchWritebackEntryOpensSheetAndShowsReport`；真机 G 轮批量写回 2 首（`g/writeback-proof-{2,3}.json`）。**缺口**：小文件瞬间完成，真机截不到进行中态；停止由 Domain 单测证明 | LIB-007 |
| S3-9 | 本地与在线同一首去重（复用 `NameMatch` 原语，不新造相似度口径） | `LocalDedupeTests`（9 用例）；G20 抓第二套相似度；真机 H 轮：本地文件与在线来源记录《你比从前快乐》同元数据 → `跳过重复 1 首`、记录数仍 6 | LIB-008 |
| S3-10 | 存储自检：各目录占用/孤儿/废纸篓/导入暂存/tmp；安全清理（二次确认），列表歌曲不受影响 | `StorageAuditRules` + `StorageAuditTests`（8 用例：旧版记录保护、读坏保守跳孤儿、四类判定、隐藏/阈值）；UI `testStorageAuditSheetShowsDirectoriesAndCloses`；真机 I 轮前后快照：四类均非零（约 2.3MB）→ 0，旧版 688/688 仍在、新记录 6 不变、只少 2MB 孤儿；`.Trash` 与隐藏 `.jz-tag-*.tmp` 可扫 | DATA-004 |
| S3-11 | 断言数只增不减、0 skip | `test_baseline.txt` 464 → **477**（实测 477，0 失败） | NFR-TEST-002 |
| S3-12 | 模拟器 UI 用例全绿 + 真机导入/编辑/写回冒烟（AFC 拉回文件第三方可读、时长不变） | CI simulator job（26 条 UI 用例）+ `evidence/v3-M5/device/import/`（A/B/Q/Q2/C/D/E/F/G/H/I/C2 全 PASS + 只读拉回核对） | LIB-001/005 |

### 1.6.1 「音频体一字节不改」取证口径（S3-6 的硬定义）

| 容器 | 音频体定义 | 断言 |
|---|---|---|
| mp3 | 去掉 ID3v2 头 + 尾部 ID3v1 后的全部字节 | 写回前后 audio body sha256 相等 |
| flac | `metadata` 块链结束（最后一个 block 的 last-flag）之后的全部字节 | 同上；另 `STREAMINFO` 帧不变 |
| m4a | `mdat` atom 的 payload 全部字节 | 同上；另 `stts/stsc/stsz` 逐字节不变；`stco/co64` **只允许每个偏移整体 +同一个 delta**（moov 变长导致 mdat 位移，这是容器结构位移，不是音频数据变化），delta 必须等于新 mdat payload 起点 − 旧起点 |
| wav/ogg/ape | 不支持原地写 → 只写旁车，文件本身 sha256 不变 | 文件 sha256 相等 + `sidecarOnly` |

> fixture：`tools/dev/make_tag_fixtures.py` 用 ffmpeg 生成 1 秒正弦波（mp3/flac/m4a/wav 各 <80KB）提交进仓库，
> 测试与证据生成器共用同一份，不靠「现场下载」。

## 1.7 S4 退出判据（设置页，11 组）

> 口径来源：需求 §5.14 FR-SET-001~014、FR-APP-011、FR-LYR-011、FR-DATA-005、FR-MULTI-002；架构 §4.16、§5.13、§6.2。
> 老板 2026-12-14 拍板（本轮范围）：**歌单组只放说明行**（歌单导入 IMP 是后续片，不放占位入口）；**心动模式组只做熟悉度滑杆**
> （不感兴趣计数/恢复等 M7 心跳引擎）；关于页本轮做版本/构建号/版权声明/数据保留规则/诊断条数，完整「一键导出诊断」
> （FR-MULTI-004）与关于页四项（FR-MULTI-006）仍留 M8；存储组保留 iCloud 备份开关（FR-SET-010，控制系统 iCloud 备份是否
> 包含下载/导入文件），不做 App 级备份/同步/多档案（FR-SET-014 / D-23）。
> 已有能力复用：歌词缓存 `LyricsCacheStore`、播放缓存 `MediaCacheLive`、收藏/最近/搜索/识曲历史 `LibraryStore`、
> 下载 `DownloadModel`、诊断 `DiagnosticsLive`（只写端口 + 展示读口）、设置 `SettingsStore`（唯一写实例）。
> **缺口登记**：歌单导入（IMP 后续片）；心动不感兴趣计数/恢复（M7）；识曲聆听时长消费（M7）；车载自动播放消费（M8）；
> 完整导出诊断文件与关于页四项（M8）。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| S4-1 | 11 组齐全且顺序固定（外观/播放/存储/歌单/心动模式/歌词/播放缓存/识曲/下载/数据/关于）；无 9 项下线开关；无 App 级备份/同步/多档案入口 | `SettingsUITests`（11 组标题、歌单说明、9 项下线文案不出现）+ 新闸 **G21 设置第二源**（Feature 层 UserDefaults/@AppStorage、自建 SettingsStore、直写 Settings.json、设置键字面量必红，带考试） | SET-001/012/014 |
| S4-2 | 外观三档立即生效 + 重启保留；明/暗两套纸墨朱砂令牌，正文对比度 ≥4.5:1；深色下 5 个 Tab 与弹层可读 | `AppearanceThemeTests`（明/暗对比度、三档映射）+ UI 用例（切深色/浅色/跟随系统、重启保留、深色下五 Tab 可达）+ 真机三档截图 + 重启保留 | SET-002、NFR-UI-002/003/005 |
| S4-3 | 歌词：字号三档与播放页同一真值源（立即同步、重启保留）；缓存首数 50–1000 步进 50 默认 200；已缓存首数；清空二次确认→归零 | `SettingsPoliciesTests`（范围/步进/换算）+ `LyricsCacheStoreTests` 回归 + UI 用例（字号、步进、清空确认）+ 真机：设置改字号→播放页生效；清空后已缓存 0 首 | SET-003、LYR-006/011、SET-013 |
| S4-4 | 播放缓存：首数 5–300 步进 5 默认 50；已缓存首数+MB（唯一文案 `ByteText`）；清空二次确认→归零；**写入接线**：播放解析成功后异步整首落缓存（下载入口不缓存；落盘后再验体积/容器/非 HTML/非加密）；**写入缺口登记**：M3 只接了读缓存，`StreamEngine` 从未调 `cache.store`（S4 真机前发现，老板 2026-12-15 拍板本轮接上） | `MediaCacheUsageRulesTests`（口径：有音频+侧车的有效条目计数；字节只算音频本体）+ `StreamEngineTests`（播放解析写缓存 / 下载档位解析不写 / 本地文件不写）+ UI 用例 + 真机：播一首在线歌→已缓存 1 首·MB→清空归零→`Library/Caches/Media` 空 | SET-004、PLAY-011 |
| S4-5 | 识曲聆听时长 12/15/20 分段：立即写入设置、重启保留 | `SettingsPoliciesTests` + UI 用例（切换后重开仍是所选项） | SET-005 |
| S4-6 | 下载：仅 Wi-Fi / 后台下载开关写入设置并被下载引擎即时读取（`DownloadSettingsAdapter` 每次读设置，无缓存）；已下载数；保存位置入口复用下载页同一 sheet + 同一 `DownloadModel` | `DownloadEngineTests`（已有 Wi-Fi/后台回归）+ UI 用例（开关+保存位置 sheet）+ 真机保存位置 sheet 与开关落盘 | SET-006、SET-013 |
| S4-7 | 数据清理：清空搜索历史/最近播放/识曲历史，显示条数，二次确认；清空后计数归零、对应页面为空；不影响收藏 | `LibraryDataAdminTests`（计数/清空/收藏不受影响）+ UI 用例（确认弹窗、归零）+ 真机清空后搜索页/最近播放页为空 | SET-007 |
| S4-8 | 心动模式：熟悉度滑杆写 `.heartbeatOldShare`（0–0.6 步进 0.05 默认 1:3）并显示「约 N 首里 1 首旧」 | `SettingsPoliciesTests`（clamp/换算）+ UI 用例（滑杆存在、换算文案）+ 真机设置落盘 | SET-008 |
| S4-9 | 播放：车载自动播放开关+说明文案（值落盘）；播放诊断页：最近 200 条、可复制、显示上次启动阶段（`Data/LaunchState.json` 持久化，区分正常切后台/未正常退出） | `LaunchStateStoreTests`（记录/重启/上一轮/干净退出/坏文件）+ `DiagnosticsReadingTests` + UI 用例（打开诊断页、复制、条数、上次启动）+ 真机：杀进程重开显示未正常退出、切后台后显示正常 | SET-009 |
| S4-10 | 存储：iCloud 备份开关真实作用于 `Documents/Download`（`isExcludedFromBackup`）并可读回；后果文案随开关变化；导出收藏数据到 `诊断/favorites-*.json`（文件 App 可见，内容与 `Data/Favorites.json` 一致） | `BackupPoliciesTests` + `FavoritesExporterTests`（导出内容一致/缺源报错/文件名）+ UI 用例（开关、导出提示）+ 真机：读回状态与开关一致、拉回导出文件逐字节相等 | SET-010 |
| S4-11 | 关于：版本号 + 构建号（`2.5.0 (1)`，来自 Info.plist 单一源）+ 版权声明 + 数据保留规则三句 + 诊断条数 | `AppVersionTests`（格式化）+ UI 用例（关于页文案）+ 真机截图核对包内版本 | SET-011、MULTI-002 |
| S4-12 | 设置唯一实例：全 App 只有 `AppContainer` 构造的一份 `SettingsStore`；Feature 层经模型读写；播放页字号无 UserDefaults 第二源 | G05（已有）+ **G21 设置第二源**（20+ 红/绿样本考试）+ `SettingsStoreTests` 回归 + `PlayerModel` 字号由设置驱动 | SET-013、NFR-ARCH-013 |
| S4-13 | 断言数只增不减、0 skip | `test_baseline.txt` 477 → 本片实测值（新增 Domain/Core 用例） | NFR-TEST-002 |
| S4-14 | 模拟器 UI 用例全绿 + 真机设置页走查（11 组/外观/歌词/缓存/下载/数据/关于/诊断/导出/备份/保存位置）+ 相邻面回归（深色下 5 Tab、播放/搜索/收藏/下载页） | CI simulator job（新增 `SettingsUITests`）+ `evidence/v3-M5/device/settings/` | SET-001~014 |

## 1.8 S4 文件归属（并行写盘不重叠）

| 线 | 拥有文件 | 包 |
|---|---|---|
| 契约 + 集成（主 Agent） | `JZCore/Policies/SettingsPolicies.swift`（步进/换算）、`JZCore/Policies/LaunchPolicies.swift`、`ExportPolicies.swift`、`BackupPolicies.swift`、`JZCore/FailureCopy.swift`、`JZDomain/Settings/SettingsAdminPorts.swift`、`JZDomain/Settings/LaunchStateStore.swift`、`App/AppContainer.swift`、`FeatureFactory.swift`、`JZMusicApp.swift`、`RootShellView.swift`、`project.pbxproj`、`test_baseline.txt`、`docs/**`、`tools/dev/evidence_v3.py`、`tools/dev/device_settings_evidence.py`、`tools/dev/scenarios/mtc/M5_SET_*.json` | — |
| A 域与平台端口 | `JZCore/MediaCacheUsageRules.swift`、`JZDomain/Settings/FavoritesExporter.swift`、`JZDomain/Library/LibraryModels.swift` + `LibraryStore.swift`（`LibraryDataAdmin`）、`Tests/JZDomainTests/SettingsAdminTests.swift` + `LaunchStateStoreTests.swift` + `FavoritesExporterTests.swift` + `MediaCacheUsageRulesTests.swift` + `LibraryDataAdminTests.swift`、`JZMusicAdapters/Sources/JZPlatform/DiagnosticsLive.swift`、`BundleVersionLive.swift`、`PasteboardClipboardLive.swift`、`BackupExclusionLive.swift`、`JZMusicAdapters/Sources/JZAudio/MediaCacheLive.swift` | JZCoreKit + JZMusicAdapters |
| B 设置页 UI | `JZFeatures/Settings/**`（`SettingsModel`、`SettingsScreen`、`PlaybackDiagnosticsModel`、`PlaybackDiagnosticsScreen`、`AboutScreen`）、`UITests/SettingsUITests.swift` | JZMusicUI |
| C 外观 + 字号统一 | `JZCore/Policies/AppearancePolicies.swift`、`Tests/JZCoreTests/AppearanceThemeTests.swift`、`JZUI/DesignTokens.swift`、`JZFeatures/Player/PlayerModel.swift`、`UITests/PlayerUITests.swift`（字号同步用例） | JZCoreKit + JZMusicUI |
| D 闸 | `tools/gates/g21_settings_second_source.py` + `_test.py`、`g10_diagnostics_read.py`（读 API 名单 + 考试）、`tools/gates/run_all.py`、`tools/gates/README.md` | — |

## 1.9 S3 文件归属（并行写盘不重叠）

| 线 | 拥有文件 | 包 |
|---|---|---|
| 契约（主 Agent，先落） | `JZCore/Policies/LocalLibraryPolicies.swift`、`JZDomain/LocalLibrary/LocalLibraryModels.swift`（含端口）、`JZCore/Download.swift` 的 `DownloadItem` 元数据字段、`JZDomain/Download/DownloadModels.swift` 的 Codec 映射、`JZDomain/LocalLibrary/LocalIndex.swift` | JZCoreKit |
| A 导入 | `JZDomain/LocalLibrary/ImportEngine.swift`、`Tests/JZDomainTests/ImportEngineTests.swift` | JZCoreKit |
| B 补全/对齐/去重 | `JZDomain/LocalLibrary/MetadataCompletionQueue.swift`、`AlignmentChecker.swift`、`LocalDedupe.swift`、`MetadataOverrides.swift` + 对应 Tests | JZCoreKit |
| C 写回纯逻辑 | `JZDomain/LocalLibrary/TagContainers/*.swift`（ID3/FLAC/MP4 解析重建）、`TagWriteback.swift`、`Tests/JZDomainTests/TagWritebackTests.swift`、`tools/dev/make_tag_fixtures.py`、`Fixtures/Tags/*` | JZCoreKit |
| D 平台 | `JZPlatform/LocalLibraryLive.swift`（文件 I/O/目录扫描/读标）、`JZPlatform/TagWriterLive.swift`（移植写入口）、`JZPlatform/StorageAuditLive.swift` | JZMusicAdapters |
| E UI | `JZFeatures/Downloads/ImportSheet.swift`、`MetadataEditorScreen.swift`、`WritebackSheet.swift`、`StorageAuditSheet.swift`、`AlignmentList.swift`、`UITests/ImportMetadataUITests.swift` | JZMusicUI |
| F 闸 | `tools/gates/g20_import_second_source.py` + `_test.py`、`tools/gates/run_all.py` 一行 | — |
| 集成（主 Agent） | `AppContainer.swift`、`FeatureFactory.swift`、`DownloadsScreen.swift` 入口、`project.pbxproj`、`test_baseline.txt`、`docs/**` | — |

## 2 文件归属（并行写盘不重叠）

| 线 | 拥有文件 | 包 |
|---|---|---|
| 契约（主 Agent，先落） | `JZCore/Policies/LibraryPolicies.swift`、`JZDomain/Library/LibraryModels.swift` | JZCoreKit |
| A 域 | `JZDomain/Library/LibraryStore.swift`（含原搜索历史迁入）、`Tests/JZDomainTests/LibraryStore*Tests.swift` | JZCoreKit |
| B 收藏/最近 UI | `JZFeatures/Library/**`（`FavoriteModel`、`FavoritesScreen`、`RecentPlaysScreen`、`LibraryHeader`） | JZMusicUI |
| C 闸 | `tools/gates/g17_favorite_second_source.py` + `_test.py`、`tools/gates/run_all.py` 一行 | — |
| 集成（主 Agent） | `App/AppContainer.swift`、`FeatureFactory.swift`、`RootShellView.swift`、`SearchResultRow.swift`、`MiniPlayerBar.swift`、`CoverPane.swift`、`DiscoverPlaceholder.swift`、`UITests/FavoritesUITests.swift`、`project.pbxproj`、`test_baseline.txt`、`docs/**` | — |

## 3 关键契约（先落，后并行）

- `FavoriteState { ids: Set<TrackID>, revision: Int }` —— 只读投影，唯一状态源。
- `FavoriteReading / FavoriteWriting`：读、写、`favoriteChanges() -> AsyncStream<FavoriteState>`。
- `RecentPlayRecording`：`recordPlay` / `recentPlays`（最新在前，上限 50，TrackID 去重前移）/ `clearRecentPlays`。
- `RecognizeHistoryRecording`：上限 50，M7 接 UI。
- 收藏条目存 `DisplayedTrack` 快照 + `addedAt`；任何界面不再二次解析改写（FR-FAV-007）。

## 4 风险

| 风险 | 处置 |
|---|---|
| 两套收藏状态（旧版病根） | `FavoriteState` 唯一投影 + G17 闸；UI 只读模型、不持集合 |
| 收藏页/最近页复制一套行组件 | 共用 `SongRow`（本片抽出，搜索行改用同一行） |
| Swipe/编辑态改坏共享列表 | 收藏页本片不做左滑；左滑只留给 S2 下载页 |
| 坏文件导致启动崩 | `JSONFileStore` 已有 `.bak` + `unrecoverable` 降级；补坏文件用例 |
| 识曲历史没有产出方 | 本片只落存储 + 测试，UI 与产出登记 M7 |

## 5 真机走查发现（2026-12-14，iPhone 15 / iOS 27.2.1）

| # | 现象 | 根因 | 修法 |
|---|---|---|---|
| 1 | 真机（系统深色模式）下「最近播放 / 收藏 / 搜索结果 / 队列」列表是**黑底**，`Palette.primaryText` 深色字几乎看不见 | `List` 自带系统底色，M2 起就没盖住；模拟器用例只看元素存在、不看对比度 | 新增 `JZUI/jzListBackground()`（`scrollContentBackground(.hidden)` + `Palette.background`），5 处 List 全部接上；`JZMusicApp` 在 S4 外观三档落地前强制 `.preferredColorScheme(.light)`，避免系统深色把弹层/列表底色再翻黑 |
| 2 | 无 | 首次心脏点击未落盘：真机用固定坐标点 MiniPlayer 心形时，mini 条位置随内容变化，第一版脚本点空（`Favorites.json` 未生成） | 证据脚本改为「最近播放 → 点行起播 → 点 mini 心形」并在点击后用 AFC 读 `Documents/Data/Favorites.json` 复核，不靠截图猜 |

