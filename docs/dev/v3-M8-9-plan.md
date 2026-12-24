# v3-M8-9 计划（2026-12-24，下载导入 / 下载 Tab / 点击反馈 / 歌词）

> 分支 `v3/m5-library`；基线 `1a13bac5`（v2.5.5 build 7）。
> 需求单：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md`。
> 状态：**最终候选 `992882c0`（r5）已产出并完成机器/真机取证；UI #12 attempt 2 与最终 IPA 均 success；独立裁判 **PASS（0 MUST_FIX，风险见证据包）**；见 `evidence/v3-M8-9/judge/`。**

## 0 目标与边界

- V1~V9 见需求单；本轮不改搜索/取流/播放内核。
- 允许改：`ios-v3/Packages/JZCoreKit/**`、`JZMusicAdapters/JZAudio|JZPlatform/**`、`JZMusicUI/JZFeatures/{Download,Discover,Library,Player,Shell}/**`、`JZMusicUI/JZUI/ButtonStyles.swift`、`ios-v3/UITests/**`、`ios-v3/App/AppContainer*.swift`、`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj`、`tools/gates/g33*`、`tools/gates/g35*`、`tools/dev/test_baseline.txt`、`docs/**`、`evidence/**`。
- 不许动：旧 `ios/`；搜索/取流/身份/播放内核；歌单导入/助眠/识曲业务；`SongRow` 默认视觉。
- 影响面：导入链路（下载 Tab 导入/进度/结果）→ 下载列表；`MetadataEditorScreen` → 保存/匹配；下载行 → 左滑/长按/编辑；Discover 卡片 → 首页/歌手/歌单广场点击反馈；`LyricsList`/`LyricLineRow` → 播放页歌词。

## 1 分组与文件

| 组 | 条目 | 文件 | 状态 |
|---|---|---|---|
| A 导入 | V1/V2 | `LocalImportModels`/`LocalLibrary`/`ImportEngine*`/`LocalLibraryLive`/`LocalImportSourceLive+Files`/`DocumentPickerLive`/`ImportSheet`/`LocalLibraryModel`/`LocalImportCopy` | C 方案落码；Core 单测 1699/0；G33 60/60；最终包真机已验证（见 2026-12-25 完成行） |
| B 下载 Tab | V3~V7 | `DownloadsScreen`/`DownloadRow`/`DownloadModel`/`DownloadSelectionModel`/`DownloadHeader`/`DownloadPanel`/`MetadataEditorScreen`/`LocalLibrary+Writeback` | 落码；Core 单测通过；最终包 UI/真机已验证（见 2026-12-25 完成行） |
| C 点击反馈 | V8 | Discover 卡片/歌手/歌单/横幅/最近播放 + `ButtonStyles`/`VisualPolicies`/`MyPlaylistsScreen` | 落码；G33 收窄规则通过；最终包真机已验证（按住/松开截图 + 录屏） |
| D 歌词 | V9 | `LyricsList`/`LyricLineRow`/`PlayerStyle`/`PlayerUITests` + 本地旁车词源 `LocalLyricsAdapter`/`SidecarLocalLyricsProvider` + G35 | 本地歌词缺口已补；G35 通过；最终包真机/UI 已验证 |
| E 闸/文档/交付 | 全部 | `tools/gates/g33*`、`tools/gates/g35*`、`test_baseline.txt`、`docs/**`、`evidence/**` | 完成（证据/裁判 PASS） |

> 最终候选 `992882c0`（r5）已产出并完成最终包/CI/真机验证；下表各组状态是落码阶段记录，最终验收以 `evidence/v3-M8-9/README.md` 为准。

## 2 判据

- V1 多选文件单入口（C 方案）：ImportSheet 只有系统多选文件入口（`pickFiles`/`import.section.files`/`import.pickFiles`），无 App 内列表/文件夹入口；DocumentPicker 仅 `[.audio, .item]` + `asCopy:true` + 多选；picker URL 一律先抢进 staging，Inbox/tmp 副本按规则清理；G33 R4 新契约 + 考试。
- V2 全量导入 + 嵌入元数据：`ImportEngineTests` 4 条目录导入用例（库内/库外/混合/空目录）+ 既有读标/旁车；真机 690 首导入取证。
- V3 未解决入口：UI 不存在 `downloads.unresolved`；后端 `DownloadModel.copyUnresolved/unresolvedText` 保留。
- V4 只左滑：`DownloadRow` 仅 `.swipeActions(edge: .trailing)`；G33 静态闸禁 leading。
- V5 编辑在删除左：`.completed` trailing 内 delete 声明在前、edit 在后；真机左滑截图。
- V6 自动匹配：`WritebackBatchTests` 3 条（改后记录值查询/锁定不被覆盖/保存即匹配）；真机编辑保存后封面/专辑/歌手补齐。
- V7 全选：`DownloadSelectionModel`（唯一 selection 真源）+ `downloads.selectAll`；UI 用例 + 真机全选删除。
- V8 全局点击：全仓无 `jzPressSubtle`；G33 `DiscoverHomeChartSection` 内仍走 `JZRowShell`，外侧卡片可 `.jzPress`；真机点击录屏。
- V9 歌词双击退 + 视觉：`LyricsList` 空白双退出；`LyricLineRow` proximity 缩放/透明度；`PlayerUITests` 双击用例；真机录屏。

## 3 状态行

- 2026-12-24 22:15：三条并行落码完成；WSL Swift Core/Domain 1697/0；静态闸 60/60；`import.pickFolder` / `downloads.selectAll` / `downloads.row.edit` / `editor.saving` 新标识已对齐。下一步：CI verify-fast + ui-targeted + IPA，真机删空下载并导入 `Download_backup` 690 首，最后出唯一最终包 + 证据/裁判。
- 2026-12-24 23:26：真机已清空 675 条旧下载、已把 690 个文件（27.38 GB）推到 `Documents/Download_backup`；但系统文件夹选择器被全能签签名 App ID 不匹配卡住（详见 `docs/dev/HANDOFF.md`）。老板追加：查旧版系统层级导入方案、提高上下文折叠交接规则优先级。**会话交接：新会话在 `Private_music` 工作区分组，先读 HANDOFF.md 再继续。**
- 2026-12-24 23:45：**老板拍板按 C 方案**。复核旧版证据后撤回上一条“签名 App ID 不匹配”判断：旧版能导入 App 外音乐，走的是系统多选文件 + `asCopy: true`（`CHANGELOG.md` v2.4.49 明确更正“选择器没修好”的结论；v2.4.51 记录全选 Light Player 664 首，245 首因系统约 1 分钟清 tmp 临时副本失败，后改回调先抢进 ImportStaging）；v3 改成 `.folder` + `asCopy:false`，进入这台手机一直不工作的“就地选择”模式——归类为**同类变体/设计回归，不是证书变化**。下一步：更新需求单 V1/V2 与判据（红）→ 改 G33 R4/考试 + FilePicking/DocumentPickerLive/ImportSheet/LocalLibrary（多选文件 + asCopy:true，处理 Inbox/tmp 归属与清理）→ 真机分级验证（1–3 → 150 → 690 首）→ V1–V9 → CI/证据/裁判。历史查重规则已落 skill：`~/.dsh/skills/private-music-dev-loop/SKILL.md` §0-B + 项目 `AGENTS.md` 0-B。**会话交接：新会话在 Private_music 工作区分组，先读 HANDOFF.md 再继续。**
- 2026-12-24 23:58：**C 方案已落码，判据先红后绿**。需求单 V1/V2/§3/§4/§5 改为多选文件 + `asCopy:true` 单一入口并更新历史查重；G33 R4 重铸（禁 `.folder`/`asCopy:false`/单选/App 内列表/旧认领入口；要求 `pickAudioFiles`、`pickFiles`、`Inbox/tmp` 清理、逐首安全作用域、`.externalStaged` 单文件展开、`inPlace: []`、40 秒/连续 5 ENOENT 规则）；新增/改写 ImportEngine 与 ImportPolicy 单测，WSL Core **1699/0**（基线 1697→1699）；静态闸 **30+30 全绿**；`test_baseline.txt` 更新；`LocalImportSourceLive+Folder.swift` 改名 `+Files.swift`；新增 `REPEAT-OFFENSES` 第 65 行。**待做：commit/push + CI（verify-fast/UI/IPA）→ 真机 1–3 → 150 → 690 首 → V1–V9 证据/裁判。**
- 2026-12-25 00:30：**C 方案包 11c3e3c3 真机 3 首通过**：系统多选文件选择器回调 3 首（`picker.callback 3`），全部走 acquire 暂存、`acquire.temp-cleanup ... ok`，`import.done imported=3`；Inbox/ImportStaging 不存在、`Download/Music` 3、`Download_backup` 690 未动（`evidence/v3-M8-9/device/import/`）。**但发现封面丢失**：3 首 FLAC 本地确有 32817 B 内嵌封面，日志却是 `import.cover-data-missing`；根因 `finishExternal` 先 `commitNew` move staging 再读封面。已修（先读封面再 move）+ `testCoverBytesAreReadBeforeCommitMovesStagingFile`，WSL Core **1700/0**（基线 1699→1700），提交 `e02bcdb7` 并推送；`REPEAT-OFFENSES` 第 66 行。CI：fast IPA for `e02bcdb7` 编译中、verify-fast/UI 排队；3 条旧记录已从 App 内删除（`records-after-delete-3.json` count=0）；`Documents/Import150` 已放入 150 个真实音频（2,995,601,065 B，大小一致；未碰 Download_backup）。**待做：新包重装 → 重验 1–3 封面 → 150 → 删 150 导入记录与 Import150 → 690 全选（预计 688 音频导入 + 2 个 json 不支持，报告如实）→ V1–V9 → CI/证据/裁判。**
- 2026-12-25 01:18：**最终候选包 `71ef224e`（r14）**：fast IPA success（sha256 `BFF4E71D...\E134A20B`）、verify-fast success；安装并真机验证。删除 3/150 条记录均把 Music/Cover/Lyrics 清到 0（修复 `DownloadEngine.delete` 旁车残留，`REPEAT-OFFENSES` 第 67 行，WSL Core 1701/0）。690 文件（Download_backup）× 全选：**导入 680、跳过重复 8、失败 2（两个 JSON 不支持）**；`import.log`：`acquire.done files=688 fail=2`、`import.done imported=680 dup=8 fail=2`；记录 680 全部有歌名/歌手、封面 680、歌词 662；Inbox/ImportStaging 不存在；`Download_backup` 690 / 27,376,735,176 B 未变。证据 `evidence/v3-M8-9/device/import/`（36/37 截图、`import-after-690.log`、`records-after-690.json`、`Downloads-after-690.json`、`backup-after-690.json`）。**未完成**：本地歌词播放页缺口（`LyricsEngine` 无本地源，见 HANDOFF §2）；V3–V9 最终包逐条取证、证据包 manifest、独立裁判；UI targeted 仍 queued。**下一步见 HANDOFF：若继续本会话则修本地歌词/补 V3–V9/证据裁判；否则按 0-A 交接。**
- 2026-12-25 01:35：**本地歌词缺口修复落码**（承接会话，分支 `v3/m5-library`）。§0-B 查重：旧线 `DownloadManager.localLyrics` + `AudioPlayer`“本地歌词优先”（`4e9b09d9`）有、v3 M4 `LyricsEngine` 只有网络词源；归类=同类变体/旧能力未迁移。690 证据中 662 条有词且 662/662 都带 LRC 时间戳。新增 `LyricsSourceID.local`、`LocalLyricsAdapter`（`LyricsParsing.lrc` + `LyricsEngine` 同一管道）、`SidecarLocalLyricsProvider`（TrackID→下载记录→共享 `Lyrics/<基名>.lrc`→`FileStore`）；`LyricsEngine` 本地曲目绕过/不写网络词缓存；`AppContainer+Lyrics.swift` 装配本地+网络词源；播放页来源显示「本地」。新增 `LocalLyricsTests` 5 条、G35 闸+G35 考试、`REPEAT-OFFENSES` 第 68 行。**待做**：全量 Swift/适配器/31 闸、commit/push、final CI（UI targeted 在 71ef224e run 51629268608 是 queued 15 分钟后被取消，未跑任何 UI 用例，需最终 commit 重收）、真机装新包验证本地歌词与 V3–V9、证据包/裁判。
- 2026-12-25 03:05：**最终候选 `992882c0`（r5）完成**。本地歌词接入 `LyricsEngine`（Maria 60 行·本地；你还要我怎样 38 行·本地）；`LocalLyricsTests` 5、G35（19 红 + 2 绿，共 21 例）、Core 1706/0、适配器 14/0；verify-fast #15 success；UI targeted #12 attempt 2 **49 tests / 0 failures / TEST SUCCEEDED**；ios-v3-ipa #5 attempt 2 success（2.5.6 (8)，6,631,248 B，sha256 `727B2DA2…47D219A`，主二进制 `ded792d7…` ≠ r14）；audit 16/16；真机安装 2.5.6 (8)，V3–V9 已取证，最终 680/680/662，backup 690 / 27,376,735,176 B 未变，测试夹具/记录/ImportM89 已清。证据 `evidence/v3-M8-9/README.md`、`manifest.json`、`ipa/`、`device/final/`；**独立裁判 PASS（0 MUST_FIX）**（judge/）。残留风险：V6 自动匹配选到翻唱候选（旧 v2.4.204/209 身份规则未迁入 v3 词表）、V4 合成右滑被行当点击、690 重型导入复用 r14、Reduce Motion 未逐帧量测、本地歌词仅带时间戳 LRC。
