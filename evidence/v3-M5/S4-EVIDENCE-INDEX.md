# M5 片 4（设置页 11 组）证据索引

- 被验代码：`7dfe2171`（分支 `v3/m5-library`；之后只追加证据/文档/测试脚本）
- CI：run #52（id `49336205380`）四 job 全 success；head_sha=`7dfe2171`
- 生成器：`python tools/dev/evidence_v3.py --round v3-M5 --code-sha 7dfe2171 --device-slices settings --ci-run-json evidence/v3-M5/ci/run.json --ci-jobs-json evidence/v3-M5/ci/jobs.json`
- 本索引只是导航；原始日志/截图/JSON 与 `manifest.json` 为准。本片机器判据：`manifest.json` 的 `criteria[id="device/settings"]`（26 项 checks 全 true）。

## 本地与 CI

| 项 | 文件 | 看什么 |
|---|---|---|
| 一条命令本地判据 | `local-verify.txt` | `✔ 1/2`、`✔ 2/2`、`✅ 判据全过` |
| 静态闸 + 考试 + pbxproj | `gates.txt` | **17 道闸 + 17 场考试**全绿（含本片 **G21 设置第二源**）；pbxproj 87 对象 3 target |
| 逻辑断言 | `swift-test.txt` | `Executed 555 tests, with 0 failures`、`All tests passed`；基线 `tools/dev/test_baseline.txt=555` |
| CI 四 job | `ci/run.json`、`ci/jobs.json` | gates / logic / simulator / ipa 全 success；head_sha=`7dfe2171` |
| 模拟器 37 条 UI 用例 | `simulator/build/v3-uitest.log` | 37 tests / 0 failures；`** TEST SUCCEEDED **`；含新增 `SettingsUITests` **10/10** 与 `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer` |
| IPA | `ipa/JZ-Music-v2.5.0-7dfe217-r52-ios-unsigned.ipa`（2,726,113 B） | 包内版本 2.5.0 (1)；全能签签名后装 `build/signed/JZ 音乐_2.5.0_20261215013124.ipa` |
| A-1 依赖方向演练 | `simulator/build/a1-drill-result.log` | G19 三注入 + G02 注入全红，输出「A-1 演练通过」 |

`SettingsUITests` 10 条（日志全部 passed）：
`testSettingsShowsElevenGroupsAndNoRetiredEntries`、`testAppearancePersistsAcrossRelaunchAndDarkKeepsTabsReachable`、
`testAboutShowsVersionCopyrightRetentionAndDiagnostics`、`testDownloadAndRecognizeSettingsPersistAcrossRelaunch`、
`testLyricsFontPersistsAndCacheClearNeedsConfirm`、`testPlaybackCacheClearNeedsConfirmAndZeroesUsage`、
`testPlaybackDiagnosticsPageShowsCountLastLaunchAndCopy`、`testSaveLocationOpensSharedSheetAndCloses`、
`testStorageBackupReadbackAndExportNote`、`testDataClearActionsZeroCounts`。

## 真机走查（`device/settings/`）

真机 iPhone 15（`iPhone15,4`，iOS 27.2.1），HID 真点击 + OCR + 截图，全部 `--lease lead-mtc` 串行。
顺序：PROBE → A → B1 → B2 → C1 → C2 → D1 → D2 → D3 → E1 → E2 → F1 → F2 → F3 → cleanup。
每轮含 `manifest.json`（判据 + 截图清单 + verdict）与截图；另有与轮次对应的 `snapshot.json`。

### 轮次结果

| 轮 | 判据数 | 证据 |
|---|---|---|
| PROBE | 1/1（坐标校准，不记判据） | `probe/m5set-p00..p06.png` |
| A 11 组总览 + 关于页 | **46/46** | `a/`、`a/snapshot.json`（设置默认值） |
| B1 外观立即生效（浅/深/跟随系统） | **8/8** | `b1/`、`b1/snapshot.json`（appearance=dark、cleanExit=true） |
| B2 重启保留深色 + 五 Tab | **12/12** | `b2/`、`b2/snapshot.json`（appearance=system） |
| C1 在线播歌落缓存 | **15/15** | `c1/`、`c1/snapshot.json`（播放缓存 `qq_0039MnYb0qxYhV.mp3` + `.json`；歌词缓存 12；收藏不变） |
| C2 字号双向同步 + 清空缓存 | **27/27** | `c2/`、`c2/snapshot.json`（lyricFont=system；播放缓存 []；歌词缓存 0） |
| D1 开关/识曲/保存位置 sheet | **16/16** | `d1/`、`d1/snapshot.json`（carAutoPlay=false、wifiOnlyDownload=false、backgroundDownload=false、recognizeSeconds=20） |
| D2 重启保留 + 恢复默认 | **7/7** | `d2/`、`d2/snapshot.json`（四项恢复 true/true/true/12） |
| D3 数据清理（取消→确认） | **25/25** | `d3/`、`d3/snapshot.json`（搜索/最近/识曲计数 0；收藏不变） |
| E1 临时收藏 + iCloud 读回 + 导出 | **15/15** | `e1/`、`e1/snapshot.json`、`e1/export-proof.json`（导出与 `Data/Favorites.json` 逐字节相等；ok=true） |
| E2 取消临时收藏 + 清搜索历史 | **10/10** | `e2/`、`e2/snapshot.json`（收藏=pre；搜索历史 0） |
| F1 播放诊断 + 复制 + 正常切后台 | **10/10** | `f1/`、`f1/snapshot.json`（cleanExit=true、stage=ready；记录条数 2） |
| F2 正常切后台显示 | **5/5** | `f2/`、`f2/snapshot.json`（前台：cleanExit=false、stage=ready）；随后强杀 App |
| F3 未正常退出显示 | **5/5** | `f3/`（强杀后重启：未正常退出） |
| cleanup 清理与复原 | **16/16** | `cleanup/`、`cleanup/removed-exports.json`、`post/snapshot.json` |

### `device/settings` 机器 checks（manifest 里全部 true）

- 外观：`b1_appearance_dark_persisted`、`b1_home_is_clean`、`b2_appearance_system_restored`
- 缓存/字号：`c1_playback_cache_written`、`c1_lyrics_cache_written`、`c2_playback_cache_cleared`、`c2_lyrics_cache_cleared`、`c2_font_restored_system`
- 开关/识曲：`d1_switches_and_recognize_written`、`d2_switches_and_recognize_restored`
- 数据清理：`d3_data_cleared`、`d3_favorites_untouched`
- iCloud/导出：`e1_icloud_off_persisted`、`e1_favorite_added`、`e1_export_created`、`e1_existing_exports_kept`、`e2_favorites_restored`
- 诊断：`f1_normal_background_is_clean`、`f2_after_relaunch_is_not_clean`
- 收尾：`post_favorites_restored`、`post_search_recent_recognize_zero`、`post_caches_empty`、`post_exports_cleaned`、`post_settings_defaults`、`legacy_downloads_unchanged`、`legacy_files_unchanged`

### 走查前/后设备状态（只读快照）

- pre：`favorites=["你比从前快乐"]`；`Download/Music=689`（旧版 688 + 真实下载 1）、`Cover=688`、`Lyrics=671`；旧 `downloads.json` sha256=`cd4827913fb89abe110549964288a064d0ed0a2f4f39502963e0cd4d6337af5b`。
- post：`favorites=["你比从前快乐"]`；搜索/最近/识曲历史各 0；`lyrics_cache.count=0`、播放缓存 `[]`；设置恢复默认（system/system/12/true/true/true/false）；旧 `downloads.json` sha256 与文件数不变。
- 导出：本次 `favorites-2026-12-14T18-18-15Z.json` 与更早的三份 `favorites-2026-11-29*.json` 已由 clean-exports 删除（E1 前那次清理的逐条记录见 `cleanup/removed-exports-pre-e1.json`，最后一轮见 `cleanup/removed-exports.json`）；旧 `favorite-aliases-*` / `favorite-fingerprints-*` 6 个保留，post 快照列出。
- `Data/Favorites.json` 字节数：pre 231B / sha `cb769f45…`，e2 与 post 230B / sha `8435e812…`；标题列表同为 `["你比从前快乐"]`。判据核对的是收藏标题复原，不是该文件逐字节相等（差异来自移除临时收藏后的 JSON 序列化）。

## 口径适配与诚实登记

- **中文输入**：HID 只支持 ASCII；C1/C2/E1 用拼音候选（`qingtian` → 点候选「晴天」）。搜索键盘不自动收起，键盘可见时 MiniPlayer 在约 y=0.50。
- **launch 清内存态**：每轮 `launch` 后播放/诊断内存态不保留；所以 C2 自身搜索起播验证字号双向同步；F1 先播本地《你比从前快乐》生成诊断记录；E2 用收藏页行心形取消收藏，不依赖 MiniPlayer 心形。
- **E1/E2 现场基线**：pre 已有《你比从前快乐》，改为在搜索结果行心形新增《晴天》，E2 在收藏页取消；E1 只搜索收藏、不播放，避免引入最近播放；搜索历史由 E2 清掉。
- **A 轮定位器**：第一版 `scroll_to "关于JZ音乐"` 因目标在屏幕底部（y≈0.84，超出 helper 的 0.18–0.80 接受带）误判 1 条 FAIL；改 `scroll_to "数据"` 后 46/46；未改任何判据或产品代码。
- **证据脚本口径**：`Settings.json` 实际写 camelCase（`lyricFont`/`carAutoPlay`/`wifiOnlyDownload`/`backgroundDownload`/`recognizeSeconds`/`iCloudBackup`）；`evidence_v3.py` 的 checks 已从旧 snake_case 改为实际键名，并加入 E1 新增收藏/导出、post 导出清理的精确核对（post 只允许保留 pre 的 alias/fingerprint 文件）。
- **OCR 弱项**：数字 0 偶被读成 O/全角；C2 的 `已缓存 0 首 · 0.0 MB`、D3 的 `0 首` 以 snapshot 计数 + 同屏截图为准确认（D3 的 `recent-zero` OCR 行会命中顶部 `30 首` 片段，属断言实现口径，计数以 `d3/snapshot.json` 为准）。
- **未真机覆盖**：iCloud 整机恢复演练（只验 `isExcludedFromBackup` 读回）；FR-PLAY-011 飞行模式播已缓存歌（留 M9）；识曲倒计时消费（M7）；车载续播（M8）；关于页四项与一键导出诊断（M8）；歌单导入（后续片）；自定义外部保存位置的 iCloud 排除。
- **本轮真机走查阶段未改产品代码**（只改证据/场景/文档/工具校准）；被验 App 包 = CI run #52 的 `7dfe2171`，该代码提交本身含 `fix(v3-M5): AppearanceColor 改名`（避开 macOS `ApplicationServices.RGBColor` 重名）。

独立裁判：`evidence/v3-M5/judge-s4.md`（判决见该文件）。
