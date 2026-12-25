# KB-0021 · 数据与状态单一真源：禁止 Feature 自存 UserDefaults/第二份 JSON/第二套存储

- **类型**：rule
- **领域**：架构 / 数据层 / 设置 / 收藏 / 下载 / 导入 / 发现
- **关键词**：第二真源, 第二源, 第二份, 两份状态, 重复保存, UserDefaults, AppStorage, 自存 JSON, 设置第二源, 收藏第二源, 下载第二源, 导入第二源, 发现第二源, player.lyricFont, legacyKey, SettingsStore, SettingKey, FavoriteModel, DownloadModel, LocalLibraryModel, 一套引擎
- **状态**：active
- **首次发现**：2026-12-14～2026-12-25（M5 片 4～M8-10 多次复发并立闸）
- **来源**：`tools/gates/g17_favorite_second_source.py`、`g18_download_second_source.py`、`g20_import_second_source.py`、`g21_settings_second_source.py`、`g22_discover_second_source.py`；`tools/gates/g21_settings_second_source.py` 头部（播放页字号 `player.lyricFont` 用 UserDefaults 自存、设置键/路径硬编码）；`AGENTS.md`「一套引擎」「不许用临时方案」；`CHANGELOG.md` v2.5.6/v2.5.7
- **关联**：候选真源：`AppContainer` 注入的唯一 model（`SettingsModel`/`FavoriteModel`/`DownloadModel`/`LocalLibraryModel`/`PlayerModel`/`DiscoverRepository`）；G17/G18/G20/G21/G22/G09/G28/G29

## 现象（过往踩坑）

- 同一个事实出现两个保存地：设置页用 `SettingsStore`，播放页却用 `UserDefaults` 自存字号（`player.lyricFont`），设置改了播放页不变/重启丢；旧键 `player.lyricFont` 被写进 legacyKey 映射表 → 变成“合法”的第二源；
- 收藏/下载/导入/发现各自在 Feature 里存一份 JSON/缓存/模型，和唯一真源对不上；旧 `Data/*.json` 目录/路径硬编码在别处；
- 换模型/换文件后“一处改了另一处不知道”，或者删数据只删了一边。

## 取证（怎么确认为真）

- G21 头部原文：`播放页字号用 UserDefaults 自存（player.lyricFont）、设置键/设置文件路径在别处硬编码的病根`；`player.lyricFont` 是 v3 私设键，任何位置（含 legacyKey）都红；legacyKey 表只放 16 个旧版键，表外键红；
- G17/G18/G20/G22 各自针对收藏/下载/导入/发现：Feature 层 `@AppStorage`/`UserDefaults`/文件路径/自建 store/缓存目录/第二份 JSON 等模式必红，并有红/绿考试；
- M8-10 manifest/README 的“发现缓存升 v2 / 设置单一实例 / 下载状态单一真源”等变更均配闸。

## 根因（为什么）

- 同一个事实出现第二个真值源 → 两份判定/两份颜色/两份队列口径，改一处漏一处；
- Feature 层图省事直接读写平台存储（UserDefaults/JSON/FileManager），绕开唯一 model/engine；
- 旧键/旧路径被当成兼容写进映射表，等于给第二源发许可证。

## 有效解法（现在怎么做 / 规则）

1. **唯一真源**：设置走 `SettingsStore` + `SettingKey`（`SettingsModel` 唯一实例）；收藏 `FavoriteModel`；下载 `DownloadModel`；导入 `LocalLibraryModel` + `ImportEngine`；发现 `DiscoverRepository`/缓存；播放 `PlaybackEngine`/`PlayerModel` 状态。Feature 只能读/调这些对象。
2. **Feature 层禁止**：`UserDefaults`/`@AppStorage`/自建 SettingsStore/硬编码设置文件路径/设置键字面量/第二份 JSON/缓存目录/旧数据目录直接读写；旧键只经 `Migration`/`legacyKey` 白名单映射一次，不许当作新键复用。
3. **发现第二套就合并**：先删第二真源/第二存储，再改功能；不要在两份状态上同步补丁。
4. **新模型/新存储**：必须走 `AppContainer` 组合根注入（唯一实例），并配静态闸 + 红/绿考试 + 单测。

## 防再犯（闸 / 结构约束）

- G17 收藏第二源、G18 下载第二源、G20 导入第二源、G21 设置第二源、G22 发现第二源（均含红/绿考试）；
- G09 第二套身份、G19 依赖方向、G28 系统面单一源、G29 导出诊断约束；
- G21 强制 `player.lyricFont` 在任何位置（含 legacyKey）必红、legacyKey 仅 16 个旧键；
- `AGENTS.md`「一套引擎」+「临时方案=第二真源」判定 + 本卡。

## 检索提示（下次遇到什么先看这张）

- “改了设置没生效/重启丢/两份数据不一致/Feature 里想用 UserDefaults/@AppStorage/自己存 JSON/自己建缓存/旧键兼容/发现两处都有 favorites 或 settings”。
- 任何要“存点东西”的需求：先找唯一 model/engine；找不到就新增一个走 AppContainer 注入，并配闸。
