# v3-M4 施工计划：歌词 + 播放页全貌

> **交付状态（2026-12-13 22:02）**：PASS。代码 `a4391c07`；CI run #29 四 job 全绿（含播放页 UI 用例 8/8）；
> 真机冒烟 8/8（逐字 / 普通 / 点行 seek + 回到当前）；证据包 `evidence/v3-M4/`（`judge.md` 为独立裁判 PASS）。

> 依据：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §12 M4 行、需求 §5.5/§5.6、FR-TRACE。
> 老板 2026-12-13 拍板：① 下载在 M4 就做通（前台单档，M5 再做后台/管理/下载页）；② 模拟器全量 + 真机 3 条歌词冒烟；③ 允许每个歌词源 1 次请求抓夹具。

## 1 范围

| 片 | 交付 | 不做（留给后面的片） |
|---|---|---|
| 1 歌词引擎 | `LyricsEngine` 六源 + 每候选身份闸 + 逐字/行级 + 行数阈值 + 时长对齐 + 4h 缓存 + 单曲偏移 + 空/失败三态 | 桌面歌词/锁屏歌词（不做）、翻译人工校对 |
| 2 播放页 | `PlayerScreen` 容器 + 9 面板（封面/进度/控制/歌词/队列/音源/下载/更多/分享）+ 迷你条打开/关闭 + 歌手档搜索 + 搜索页无源置灰/定位当前 | 收藏心形（M5）、识曲/心动条目（M7） |
| 2.5 下载 | `DownloadEngine` 前台单档：选档 → 解析 → 落盘 → 记录 → 本地可播；降档必须先问 | 后台会话、三档并发、下载页、管理动作（M5） |

## 2 退出判据（判据表）

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| C1 | 取词单一入口；8s 硬超时；同曲并发只发一次请求 | `LyricsEngineTests`（并发共享 + 截止时刻） | LYR-001 |
| C2 | 每条候选过身份闸；同名不同版本互不污染 | `LyricsPolicyTests` + `LyricsEngineTests` | LYR-002/009 |
| C3 | 逐字优先于行级；官方 ≥3 行、名字搜 ≥6 行 | `LyricsPolicyTests` | LYR-003、D-02 |
| C4 | 缓存 4h TTL、带身份、错词不入缓存、上限可配 | `LyricsCacheTests` | LYR-006/009 |
| C5 | 对齐按来源声明时长换算并记录比例；无依据不拉伸 | `LyricsPolicyTests` | LYR-010 |
| C6 | 偏移按单曲记忆、换歌不串 | `LyricsOffsetTests` | LYR-005 |
| C7 | LRC/KRC/QRC 解析（真 KRC 夹具、合成 QRC、逐字绝对时间、损坏判定、繁简） | `LyricsParsingTests` + `InflateTests` | LYR-003/008 |
| C8 | 六源响应解析 + 酷狗签名向量 | `LyricsAdapterParsingTests`（录制夹具） | LYR-002 |
| C9 | 加载中/暂无歌词（带原因）/失败（带重试）三态 | `LyricsEngineTests` + `PlayerModel` 用例 | LYR-007 |
| C10 | 播放页 9 面板全可开；无死按钮 | `PlayerPanelUITests` | PLAY-017 |
| C11 | 双击封面切歌词；当前行强调；点行 seek；滚开出现回到当前 | `PlayerLyricsUITests` | LYR-004 |
| C12 | 偏移三键、字号三档、Reduce Motion 跳行 | `PlayerLyricsUITests` + 单元 | LYR-003/005/011 |
| C13 | 队列弹层 = 整列、当前项高亮、点行切歌 | `PlayerQueueUITests` | PLAY-003/017 |
| C14 | 音源详情字段齐全、无直链 | `SourceSheetTests` + UI | SRC-010 |
| C15 | 下载三档；只拿到低档先问；真落盘；本地可播 | `DownloadEngineTests` + UI | DL-002/003 |
| C16 | 分享文案无链接/签名 | `ShareTextTests` | PLAY-016 |
| C17 | 播放页点歌手 → 歌手档搜索 | `PlayerArtistUITests` | SRCH-014 |
| C18 | 无音源置灰、点只提示；定位当前 | `SearchRowStateTests` + UI | SRCH-012/013 |
| C19 | 新增三道闸（G06 规模 / G12 令牌 / G15 文案）带考试 | `tools/gates` | NFR-ARCH-011/UI-002/MULTI-007 |
| C20 | 断言数 ≥ 225 + 本片新增；0 skip | `verify.sh` + `test_baseline.txt` | NFR-TEST-002 |
| C21 | 真机 3 条：逐字歌 / 普通歌 / 点行 seek 回当前 | `evidence/v3-M4/device/` | LYR-003/004 |

## 3 文件归属（并行写盘不重叠）

| 线 | 拥有文件 | 包 |
|---|---|---|
| A 歌词内核 | `Sources/JZCore/Lyrics*.swift`、`Inflate.swift`、`Tests/JZCoreTests/Lyrics*Tests.swift`、`InflateTests.swift` | JZCoreKit |
| B 引擎 | `Sources/JZDomain/Lyrics/**`、`Tests/JZDomainTests/Lyrics*Tests.swift` | JZCoreKit |
| C 词源 | `Sources/JZDomain/Lyrics/Parsing/**`、`Sources/JZNetwork/Lyrics/**`、`Tests/JZDomainTests/LyricsParsing*Tests.swift`、`Tests/JZDomainTests/Fixtures/Lyrics/**` | JZCoreKit + JZMusicAdapters |
| D 播放页 | `Sources/JZFeatures/Player/**`、`Sources/JZUI/*`、`UITests/Player*UITests.swift` | JZMusicUI |
| E 下载 | `Sources/JZDomain/Download/**`、`Sources/JZAudio/Download*`、`Tests/JZDomainTests/Download*Tests.swift` | JZCoreKit + JZMusicAdapters |
| 集成（主 Agent） | `App/AppContainer.swift`、`FeatureFactory.swift`、`Package.swift`、`project.pbxproj`、`test_baseline.txt`、`tools/gates/**`、`docs/**` | — |

## 4 并行方式

- A / D 先开（契约已在 `JZCore/Lyrics.swift` + `JZDomain/Lyrics/LyricsPorts.swift`）。
- B / C / E 各自独立 worktree 分支，基于 A 合入后的主干；合并由主 Agent 逐条 `git merge` + 全量判据。
- 真机操作串行，只由主 Agent 执行。

## 5 风险

| 风险 | 处置 |
|---|---|
| KRC/3DES 移植错（解出来是乱码） | 用旧线真 KRC 夹具 + 旧线 DES 向量；解不出 63 行就红 |
| 六源接口格式漂移 | 抓一次真实响应做夹具；解析失败按"本源无词"，不崩 |
| 播放页面数多导致文件超 600 行 | G06 闸 + 每面板一文件 |
| 下载与 M5 撞车 | `DownloadEngine` 是唯一引擎，M5 只在其上加 reducer/会话/页面 |
| UI 用例依赖网络 → flaky | `JZ_DEMO` 演示注入（仅 DEBUG），用例不联网 |
