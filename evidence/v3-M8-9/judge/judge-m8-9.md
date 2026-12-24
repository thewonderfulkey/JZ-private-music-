# v3-M8-9 独立裁判结论（2026-12-25）

- 审查对象：分支 `v3/m5-library`，HEAD `992882c033cab2c2c5a50d97ccce339919174cc3`；最终包 `evidence/v3-M8-9/ipa/JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa`（2.5.6 build 8）；对比 r14 `71ef224e`。
- 方式：只读核对仓库/证据/原始 CI JSON 与日志/截图；在内存中解包核对 IPA 与 r14（不落盘）；独立重算 manifest 220 个文件的 size/SHA-256；只读运行 G33/G35 闸与 G35 考试；未操作手机、未连真机、未联网、未重跑 Swift/CI、未改源码/测试/数据/证据。仅写入本报告与 `verdict.json`。
- 复核期间 lead 重新生成了 manifest（当前 220 个文件，`generated_at=2026-12-24T19:07:16+00:00`）；本报告使用当前磁盘版本，并独立复核全部文件哈希：**220/220 与 manifest 一致，无缺失、无大小/SHA 不符**。

## §0 结论

**PASS（无 MUST_FIX）。**

本轮必需项全部独立核实：本地歌词已接入唯一 `LyricsEngine` 且**最终包二进制确实包含该修复**（`LocalLyricsAdapter`/`SidecarLocalLyricsProvider` 符号仅 r5 有、r14 为 0；真机 Maria 60 行·本地、你还要我怎样 38 行·本地）；V3–V9 证据成立；verify-fast #15、UI targeted #12 attempt 2（49/0、`TEST SUCCEEDED`）、最终 IPA #5 attempt 2 全部 head `992882c0`；IPA 6,631,248 B / `727b2da2…`、主二进制 `ded792d7…` ≠ r14 `1fc2272d…`、audit 16/16；最终 680 记录 / 680 Music / 680 Cover / 662 Lyrics、`Download_backup` 690 / 27,376,735,176 B 未变、夹具与测试记录清空。V6 候选质量问题是非阻断的历史身份内核缺口，已如实记录，需老板知情/下一轮处理，详见 §4-R1。

## §1 MUST_FIX

**无。**

### 非 MUST_FIX（不阻断交付；建议顺手修正）

1. **G35 考试用例数口径少报 1 条（文档事实错误，不影响闸结果）**
   - 位置：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md:67`、`evidence/v3-M8-9/README.md:20` 与 `:41`、`evidence/v3-M8-9/manifest.json` 的 `criteria[local-gates].detail`，均写“G35（18 红 + 2 绿）”。
   - 实际：`tools/gates/g35_local_lyrics_test.py` 共 **21 个 `_case`**：2 绿 + **19 红**（R1 4、R2 3、R3 5、R4 2、R5 1、R6 4）。我本地只读运行 `python tools/gates/g35_local_lyrics_test.py` 通过；红/绿数量是脚本结构可直接数出的。
   - 建议：改为“19 红 + 2 绿（共 21 例）”或“G35 考试通过”。这不影响 G35 真闸/通过的结论。

2. **重复错误台账状态过期**
   - 位置：`docs/ios/REPEAT-OFFENSES.md:79`（第 68 行）仍写“✅ 已铸（2026-12-25，真机待验）”。
   - 事实：最终包真机已验（Maria 60 行·本地/你还要我怎样 38 行·本地）。建议改为“已铸并真机验证（2026-12-25，992882c0 r5）”。

3. **M89 夹具“音频内容相同”的因果措辞不精确**
   - 位置：`evidence/v3-M8-9/README.md:61` 与 manifest `device.notes` 写“5 个 3 秒 M89 夹具音频内容相同被去重为 1 条”。
   - 实际：`evidence/v3-M8-9/device/final/fixtures-pushed.json` 中 M89 Test 1–5 是 **5 个不同的 SHA-256**（同为 54,779 B），FLAC 标签的 title 分别为 `M89 Test 1..5`（artist/album/时长/歌词相同）。去重走的是 `LocalDedupe` → `IdentityEngine.verdict`（歌名仅差一位数字、同歌手同时长被判 same），不是文件字节相同。`import-after-v7.log` 的 `import.done imported=1 dup=5` 结果本身成立。
   - 建议：措辞改为“同音频/同歌手同时长、标题仅序号不同，经身份引擎判为同一首，去重 5 首”。

4. **V6 真机证据未证明“缺失封面写回记录”**
   - 位置：`evidence/v3-M8-9/device/final/v6-after-record.json` 的 `displayTrack` 没有 `coverURL`（同一 schema 的 `final-records.json` 在非空时会输出 `coverURL`），`fileTruth.cover=empty`、`hasCoverSidecar=false`；`v6-downloads-with-test-record.png`（保存前）已能看到 Adele 封面，说明那是兜底展示。
   - 因此：V6 真机证明的是**保存触发、锁定保留、改后值查询**；封面写回只由 `WritebackBatchTests.testManualEditAutomaticallyMatchesMissingFieldsWithChangedRecordValues`（fake matched track 带 coverURL）覆盖。`MetadataMatchingLive` 的搜索候选当前未见 coverURL 赋值。不是本轮 MUST_FIX（V6 验收表写的是“自动匹配缺失信息”，未点名记录级 coverURL），但应如实标注覆盖深度，避免下一轮误以为真机已验封面写回。

### 非 MUST_FIX（实现边界/覆盖，沿用上一轮裁判的记法）

5. **V4 真实手指右滑未单验**：结构上只有 `.trailing`（全仓仅 `DownloadRow.swift:74` 一处 swipeActions），G33 禁 leading；最终包两种合成右滑均未出现删除，但被行按钮识别为点击打开了播放器（`v4-right-swipe-old-hid-drag.png`）。这是“误触打开播放器”的 UX 风险，不是“右滑删除”回归。建议下一轮用真实手指或 XCUITest 复核，不要改全局 `ButtonStyle`。
6. **V9 Reduce Motion 只到开关/截图/代码分支**：`rm-motion-on.png`（系统“减弱动态效果”开）、`v9-reduce-motion-lyrics.png`、`rm-restored-off.png`（已恢复关）均在；`LyricLineRow.rowScale` 在 reduceMotion 时固定 1、`LyricsList` 滚动 `animated: !reduceMotion`。未逐帧量测，如实。
7. **本地歌词仅支持带时间戳 LRC**：`final-records.json` 662 条 `hasLyricsSidecar` 且 662 条含 `[mm:ss]` 时间戳；其余 18 条无旁车。需求未要求纯文本无时间戳，列为范围边界。
8. **690 重型导入未在最终包重跑**：`git diff 71ef224e..992882c0` 只改本地歌词/文档/闸，导入与删除链路代码未变；最终包复验了系统多选入口（6 项 1 导入 5 重复）与本地歌词。复用 r14 690 证据成立（见 §3）。

## §2 V1–V9 + 本地歌词逐项核对

| 项 | 结论 | 独立核对依据 |
|---|---|---|
| 本地歌词缺口 | **通过** | `LocalLyricsSource.swift`（`LocalLyricsAdapter` 走 `LyricsParsing.lrc(source:.local)`；`SidecarLocalLyricsProvider` 用共享 `lyricsSidecarPath` + `DownloadServing` + `FileStore`）；`AppContainer+Lyrics.swift` 把本地与网络词源合并进**同一个** `LyricsEngine`；`LyricsEngine` 对 `platform == .local` 绕过 4h 缓存且不写缓存；`LyricsPane` 显示“本地”。最终包 IPA 内符号：`LocalLyricsAdapter` 35 次、`SidecarLocalLyricsProvider` 33 次、`LocalLyricsSource` 2 次；r14 均为 0。真机：Maria 60 行·本地，你还要我怎样 38 行·本地（r14 无词/旧 LRCLIB 35 行）。`LocalLyricsTests` 5 条在 CI 日志通过；`test_baseline=1706`；G35 真闸通过（考试 21 例，见 §1.1）。 |
| V1 多选文件单入口 | **通过** | `ImportSheet.swift` 只有 `import.pickFiles` 一个导入按钮；`DocumentPickerLive.swift:32-35` 为 `[.audio,.item]` + `asCopy:true` + 多选；G33 R4 考试含禁 `.folder`/`asCopy:false`/单选/`pickFolder` 的红例；最终包截图 `v6-import-sheet.png`、`v7-picker-importm89-folder.png`、`v7-import-result.png`（1 导入 5 重复）。`DownloadEntry.swift:43` 的 `.folder` 是保存位置选择，不是导入入口，不违反 V1。 |
| V2 690 全量/元数据/本地歌词/失败隔离 | **通过（重型复用 r14）** | r14 `import-after-690.log`：`picker.callback 690`、`acquire.done files=688 fail=2`、`import.done imported=680 dup=8 fail=2`，两个失败为 JSON；`records-after-690.json` 680 条、全部有 title/artists、coverURL 680；`backup-after-690.json` 690 / 27,376,735,176 B；最终包 `final-records.json` 680 条全部 `local-import`、`hasLyricsSidecar` 662、`hasCoverSidecar` 680；最终包本地歌词真机可见；封面读取在 `commitNew` 前由代码与测试保证。最终包 690 未重跑，理由成立（diff 证明导入代码未变）。 |
| V3 无未解决入口 | **通过** | UI 源文件无 `downloads.unresolved` 入口（仅 `DownloadModel` 保留后端 `retryUnresolved/copyUnresolved`）；最终包截图 `v3-downloads-no-unresolved.png` 搜索框后直接“我的下载”；UI `testDownloadsHasNoUnresolvedEntry` 在 #12 attempt 2 通过。 |
| V4 只 trailing | **通过（有 UX 风险）** | `DownloadRow.swift:74` 唯一 `swipeActions(edge:.trailing)`；G33 禁 leading；最终包左滑截图见 V5；合成右滑无删除但开播放器（见 §1.5）。真实手指未单验，不改变“无 leading 删除”的结构结论。 |
| V5 编辑在删除左 | **通过** | `DownloadRow.swift:252-267` 注释与实参：delete 声明在前（最贴右）、edit 在后（左边）；截图 `v5-left-swipe-edit-delete.png` 铅笔在左/红删除在右；`v5-metadata-editor.png` 打开编辑页；UI `testSwipeEditSitsLeftOfDelete` 通过。 |
| V6 保存触发匹配/锁定/改后值 | **通过（候选质量风险）** | `v6-before-record.json`：source `local-import`、locked `[]`；`v6-after-record.json`：source `auto-matched`、matchedPlatform `kuwo`、matchedID `326236480`、locked `["album"]`、album `那叫albumtest` 保留；`v6-editor-album-filled/after-save.png` 与 `v6-after-save.png` 对上；`WritebackBatchTests` 7/0（含改后值查询、锁定保护、保存即匹配）。风险：匹配到 Kuwo 翻唱 “Complete version originally performed by Adele”，标题被改写、时长 4:47 vs 4:45（见 §4-R1）；真机未证明记录级封面写回（§1.4）。 |
| V7 全选/筛选剪枝/删除旁车 | **通过** | `DownloadSelectionModel` + `DownloadModel.selection` 单一真源；`DownloadsScreen` 的 `onChange(of: query/selectedArtist)` 剪枝；截图 `v7-select-all-filtered-77.png`（已选 77）、`v7-filter-change-prunes-selection.png`（已选 0）；删除 M89 Test 3 前后 `after-v7-import-state.json`（records 682 / Music 682 / Cover 681 / Lyrics 663）→ `after-delete-m89-state.json`（681/681/680/662），直接证明音频+封面+歌词旁车各减 1；r14 150 条删除记录 0；UI `testEditModeSelectAllSelectsVisibleRows`、`testEditModeMultiDeleteNeedsConfirm` 通过。 |
| V8 全局点击反馈 | **通过** | 全仓 `JZFeatures/JZUI` 无 `jzPressSubtle`；G33 R10 通过（禁 `.plain/.bordered/.automatic` 白名单外）；发现页歌手卡/卡片/横幅/最近播放/我的歌单等均有 `.jzPress`；最终包 `v8-press-before/during/after.png` 与 `v8-click-feedback-artist2.mp4`（按下→歌手页）；未逐帧量测按压缩放，但结构与真机录屏/截图一致。 |
| V9 歌词交互/视觉/Reduce Motion | **通过（深度如实）** | `v9-blank-single-stays.png`（单击仍在歌词）、`v9-blank-double-returns.png`（双击回封面）；`LyricsList` 空白区仅 `onTapGesture(count:2)`，无单击退出；`LyricLineRow` proximity 缩放/透明度；`v9-maria-local-lyrics.png` 当前行突出、邻行渐淡；`rm-motion-on.png`/`v9-reduce-motion-lyrics.png`/`rm-restored-off.png` 开关开→歌词页→恢复关；`LyricsList` 滚动 `animated: !reduceMotion`、`LyricLineRow` Reduce Motion scale=1；UI `testLyricsBlankSingleTapStaysAndDoubleTapReturnsToCover` 通过。未逐帧量测（§1.6）。 |
| 最终状态/清理 | **通过** | `final-state.json`（18:39:43Z）：records 680 / Music 680 / Cover 680 / Lyrics 662；backup 690 / 27,376,735,176 B；`final-records.json` 680 条全部 completed、无 M89/Someone Like You/albumtest 测试记录、无 fileMissing；`fixture-cleanup.json` removed ImportM89 + 6 夹具、leftovers `[]`、Inbox/ImportStaging/Cache ImportStaging 均不存在；`final-downloads-680.png` 680 首。 |
| CI 与最终包 | **通过** | 见 §3；verify-fast #15、UI #12 attempt 2、IPA #5 attempt 2 全部 head `992882c0`；取消的 attempt 目标 job 0 steps（见 §3）。 |

## §3 数字与证据核对

| 项 | 独立核对结果 |
|---|---|
| 提交/分支 | HEAD `992882c033cab2c2c5a50d97ccce339919174cc3`、分支 `v3/m5-library`；`git status` 显示 `ios-v3/` 与受跟踪 `tools/` 无修改（仅历史未跟踪工具文件）；`git diff 1a13bac5..992882c0 -- ios` 为空（旧线未动）。 |
| 范围 | `git diff c8d43074..992882c0` 17 文件 = 本地歌词（含 G35/测试/文档/证据）；`git diff 71ef224e..992882c0 -- ios-v3` = 本地歌词 7 文件 + pbxproj（其余为 evidence/docs/gates）；完整轮 `1a13bac5..992882c0` 的产品文件不含 Search/Stream/Identity/Playback/Queue/Recognize/Heartbeat/Sleep/CoverResolver/Migration。最终包相对 r14 的导入/删除链路代码未变，690 复用依据成立。 |
| 版本 | IPA 内 App/Widget 均 2.5.6（8）；`Version.xcconfig` 单一源；设备 `app-version-r5.json` 2.5.6（8），signer `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`。 |
| 最终 IPA | 本地 6,631,248 B；SHA-256 `727B2DA22CCB510AD2A64D312A073B962C39EBE87375CD76D1B99693147D219A`；zip 内主二进制 21,914,928 B / `ded792d70f8a73f7fe01f178526c4047fcc597f4971b32ec4cea150b77044afd`；r14 主二进制 21,903,712 B / `1fc2272df22b6f7d555929744c43adcaa6a5fe6f33cdd1c33488784d8fc826df`；身份不同。 |
| IPA 内容 | 主二进制内含 `LocalLyricsAdapter` 35、`SidecarLocalLyricsProvider` 33、`LocalLyricsSource` 2（r14 均 0）；不止 CLI 状态，修复确实在最终包内。 |
| audit | `ipa-audit-r5.json` 与 `ipa-audit-r5-local.json`：`ok=true`、16 项检查全 `ok=true`、`issues=[]`，IPA sha/bytes 与本地一致。 |
| verify-fast | run #15 / id `51636541171` / attempt 1 / head `992882c0` / completed success；gates/logic/adapters 三 job 全 success。日志：`Executed 1706 tests, with 0 failures`；适配器“执行 14 条…0 失败”；闸“31 道闸 + 31 场考试，共 62 项”，含 G35。 |
| UI targeted | run #12 / id `51638979085` / attempt 2 / head `992882c0` / completed success；plan job head 同、UI job head 同；plan 日志 `UI_CLASSES: ALL`、`MIN_TESTS: 49`；`ui-targeted-final.log` 49 个 Test Case passed、0 failed、`Executed 49 tests, with 0 failures`、`** TEST SUCCEEDED **`；V3/V5/V7/V9 相关 UI 用例逐条 passed。 |
| UI 取消记录 | run #11：UI job canceled、**steps 0**；run #12 attempt 1：plan success、UI job canceled、**steps 0**；attempt 1 run JSON 的 conclusion 为 failure，但没有 UI 执行步骤，不构成测试失败。最终以 attempt 2 为准。 |
| 最终 IPA CI | run #5 / id `51638047802` / attempt 2 / head `992882c0` / completed success；job success；日志 checkout `992882c033…`、`** BUILD SUCCEEDED **`、版本 2.5.6(8)、audit 写入、artifact `17791017205` / 6,568,892 B；attempt 1 job canceled、steps 0。 |
| 安装 | `install-r5.log`：上传 6,631,248、全能签打包/签名/安装成功、`Installation succeed.`、`launched com.jz.musichelper`；`app-version-r5.json` 2.5.6(8)。 |
| 设备状态 | `state-before-install` / `after-install-state` / `final-state`：680 记录、Music 680、Cover 680、Lyrics 662；backup 全程 690 / 27,376,735,176 B、missing `[]`；`after-v7-import` 682/682/681/663 → `after-delete-m89` 681/681/680/662 → `after-v7-cleanup`/`final` 680/680/662。 |
| 记录内容 | 独立解析 `final-records.json`：680 条、全部 completed、676 个不同标题（正常重复）、0 条测试记录/`fileMissing`；全部 `meta.source=local-import`；`displayTrack.coverURL` 680；`fileTruth.hasLyricsSidecar` 662、含 `[mm:ss]` 662（与“662/662 全 LRC”吻合）；`hasCoverSidecar` 680。 |
| 清理 | `fixture-cleanup.json`：ImportM89 + M89 Test 1–5 + Someone Like You 全部 removed、leftovers `[]`；Documents/Inbox、Documents/ImportStaging、Documents/Cache/ImportStaging 均不存在；`final-state.test_fixtures_in_documents=[]`。 |
| manifest | 220 个文件全部存在、size 与 SHA-256 与清单一致（独立重算）。 |
| 本地闸 | 只读运行 G33（扫描 567 个 Swift 文件）通过；G35 通过；G35 考试通过（实际 21 例 = 19 红 + 2 绿，文档写 18+2，见 §1.1）。未在本地重跑 Swift 全量，读取了本地与 CI 日志 1706/0、14/0。 |

## §4 条件/残留

**无阻断交付的条件。** 以下为必须让老板知情的残留/边界：

- **R1（中高）V6 自动匹配候选质量为翻唱版**：`v6-after-record.json` 显示 Kuwo `326236480`“Complete version originally performed by Adele”，标题被改写、时长 287s vs 文件 285s；`MetadataMatchingLive` 取第一个 `IdentityEngine.verdict` 为 same 的候选，`IdentityEngine.versionBuckets` 的 cover 词表只有“翻唱/cover”，未覆盖 `Complete version / originally performed`；旧线 v2.4.204/209 有“冒充原唱的翻唱/版本版”规则，v3 未迁入。该缺口属于本轮需求 §3 明确不做的“身份判定”内核，且可复核/已如实登记；**不建议把本轮验收改成 FAIL**，但交付时必须让老板明确接受“本轮不改身份词表”，并在下一轮补版本词 + `IdentityEngineTests` + G35/新闸 + 候选降权后重新出包。若老板不接受，则它应立即升格为 MUST_FIX（最小闭合：版本词识别 + 候选排序/拒绝 + 断言 + 重跑 CI/IPA/真机 V6）。另：真机未证明记录级 `coverURL` 写回（§1.4），下一轮 V6 复验时应补一条记录值断言。
- **R2（低中）V4 合成右滑被行当点击**：无 leading 删除（结构闸已钉死），但真实手指右滑未单验；下一轮复核是否收窄行命中，不改全局 `ButtonStyle`。
- **R3（低）690 重型导入复用 r14**：`git diff 71ef224e..992882c0` 证明导入/删除代码未变；最终包复验多选入口与本地歌词。若后续再改导入链路，必须重跑 690。
- **R4（低）V9 Reduce Motion 未逐帧**：开关/恢复/歌词页截图、代码分支与 UI 用例在；不夸大为分帧结论。
- **R5（低）本地歌词仅带时间戳 LRC**：现网 662/662 均满足；纯文本需求另立。
- **R6（低，新）V6 真机封面写回覆盖不足**：见 §1.4；不影响 V6 明写的触发/锁定/改后值查询口径，但不要写成“真机已验证封面自动匹配”。

### 审查边界（未独立核验/无法核验项）

- 未连真机；设备最终状态、备份 690 文件为证据自述 + 状态 JSON 一致性核对，未逐文件连机核对。备份只能核到数量/字节/missing（`backup_remote_verify.json`），无逐文件哈希。
- 未联网查 GitHub 实时 API；CI 以归档的原始 run/job/artifact JSON 与日志核对（head、attempt、job、日志数字、artifact）。日志与 JSON 相互一致。
- 未本地重跑 `swift test`/`verify.sh`（只读环境）；本地闸仅重跑只读 G33/G35 扫描与 G35 考试；Core 1706/0、适配器 14/0 来自 CI 与本地日志。
- “证书未换”只能从安装日志/app-version 的签名身份（同一 Apple Distribution 身份）旁证，未逐证书指纹核对；无相反证据。

**最终：PASS。**
