# v3-M8-16 证据包（T48：恢复 App 内文件夹导入）

- 轮次：v3-M8-16（分支 `fix/m811`，基线 `7c3e2b31`，首版产品提交 `48b6f78e`）
- 版本：2.5.13 (16)
- 需求：`docs/requirements/2026-12-28-手动导入App内文件夹.md`；计划：`docs/dev/v3-M8-16-plan.md`
- 来源：老板 2026-12-28 08:49 发布群录屏（`om_x100b7c2f6efbf8b0dd22afb16af447a`，57s）+ 口述；老板拍板 A（恢复旧版 App 内文件夹导入）。

## 0 根因取证（修复前）

- `device/import-log-2026-12-28.txt`：2026-12-28 00:47:16Z–00:48:43Z（本地 08:47–08:48）三次 `picker.presented`，全部以 `picker.dismissed` + `picker.outcome cancelled` 结束，**无 `picker.callback`**；后两次 present 前 `picker.inbox-cleanup removed=64`、`removed=131`（系统 asCopy 正往 tmp Inbox 复制 690 首 = 27GB，未完成）。
- 录屏逐帧（本地 `.tmp_video_1228/frames`）：30.0s 全选 → 30.1s 选择器退回浏览态、勾选清空 → 31.0s 回选择态 → 36.8s 下滑关闭 → 50.1–55.7s 空白 sheet。
- 对照 12-27：13:31:39Z present 11 分钟未回调（留 64 个 Inbox 副本）；13:47:01Z present → 13:47:32Z `picker.callback 690` 成功（`import.done imported=0 dup=688 fail=2`）。空闲 ~250GiB、Jetsam 最重进程为其它 App（非本 App）。
- 详见 KB-0026 2026-12-28 两节（根因 + 有效解法）与 KB-0012 2026-12-28 口径变更。

## 1 实现

- `LocalLibraryServing.appFolderCandidates()` ← `ImportEngine.appFolderAudioFiles()`（扫描 App Documents 音频、按记录 localPath 排除已认领；一套扫描规则）。
- `LocalLibraryModel.folderCandidates / folderCandidatesLoaded / refreshFolderCandidates()`。
- 新 `AppFolderImportSheet`（只读 Domain 候选；列表/大小/全选/取消全选/全部导入 N 首/导入所选 N 首；标识 `folderImport.*`）。
- `DownloadMoreMenu` 第二项「从 JZ 音乐文件夹导入」（`downloads.importAppFolder`）；`DownloadsScreen` 空态第二按钮 `downloads.empty.importAppFolder`。
- 导入走同一条引擎：`library.beginImport(urls)` → `ImportEngine.importFiles(urls)`（复制进 `Cache/ImportStaging` → 读标签 → `LocalDedupe` 身份去重 → 新的 `commitNew` 落库；不碰系统选择器/Inbox/源文件）；选择页 dismiss 后下载页 `onDismiss` 再 `beginImport` + 展示 `ImportSheet`。
- 系统选择器入口不变（T36/T43）。

## 2 验收判据对账（用户可观察）

| ID | 判据 | 结果 | 证据 |
|---|---|---|---|
| A1 | 下载页三点菜单第二项「从 JZ 音乐文件夹导入」→「导入 JZ 音乐文件夹」页列出 App 内未入库音频（688 = Download_backup 690 里的音频；2 个 .json 不列；不含 Download/Music 680）；显示总数/文件名/大小；可全选 | PASS（真机 r21） | `device/r21/02-menu.png`、`05-folder-sheet.png`、`09-select-all.png` |
| A2 | 点「全部导入 688 首」/「导入所选 688 首」立即出进度页（0→N），不弹系统选择器、不产生 Inbox 副本 | PASS（真机 r21：160/688 → 618/688；123/688 → 688/688；期间 import.log 无 picker.*，Inbox 0） | `06-import-progress.png`、`07-import-mid.png`、`10-selected-progress.png`、`device/r21/import-log-after.txt`、`container-state.json` |
| A3 | 有 680 首库时全选 688 首：进度走完 688；报告「跳过重复 688 首」；库仍 680、Download_backup 690 不动 | PASS（真机 r21：`import.done imported=0 dup=688 fail=0`；Music 680 / Cover 680 / Lyrics 662 / backup 690 / Data/Downloads.json 680） | `08-import-report.png`、`11-selected-report.png`、`import-log-after.txt`、`container-state.json` |
| A4 | 空库时全选 688 首：全部入库（8 首同批重复跳过） | 逻辑断言覆盖（真机 680 首库为老板数据未清空） | `ImportEngineTests.testAppFolderImportWithEmptyLibraryImportsEveryCandidate`、`testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd`（CI verify-fast #52 logic 绿） |
| A5 | 「导入本地音乐」仍直达系统选择器（T36）；关闭按钮回下载页；系统选择器导入路径不变 | PASS（真机 r21：菜单第一项误触时直开系统选择器「我的 iPhone」；`picker.presented` 01:42:12Z → `picker.cancelled` 01:42:33Z；关闭回 680 首下载页） | `03-folder-sheet.png`（实为系统选择器）、`12-folder-close-back.png`、`import-log-after.txt` |
| A6 | 不再出现空白 sheet/卡死（App 内导入完全不碰系统选择器） | PASS（真机 r21 两次 App 内导入均无 picker.* 日志、无空白 sheet） | `device/r21/import-log-after.txt` |

判据补充（工程）：

- 本地：`bash tools/dev/verify.sh --gates-only` → 33 闸 + 33 场考试 66/66 绿（WSL，571.6s；G33 R4 双入口新锚点 + 6 条红例、G36 TEST_NAMES 新测试名）。
- CI verify-fast **#52**（run `52202880501`，head `48b6f78e`）success：gates / logic / adapters 全绿（含新增 2 条 Core 断言）。
- CI ui-targeted **#49**（run `52202883421`，head `48b6f78e`，scope DownloadsUITests，含 `testMoreMenuAppFolderImportOpensFolderSheet`）：见 `ci/` 归档。
- CI fast-ipa **#21**（run `52202886076`，head `48b6f78e`）success → `ipa/JZ-Music-v2.5.13-48b6f78-r21-ios-unsigned.ipa`（6,958,740 B，sha256 `4586c5d525330a848dee48de5e9243dff57e6d4f6cbebc08a645d5521582ed0f`，主二进制 23,097,024 B `f2dca9dea9d6aca4bcb03f14ba70e63ceb66b919adc9fc929f8bb1ea58411595`），`ipa/audit-r21.json` 16/16 通过。
- 真机安装：`device/install-r21.log`（全能签 pipeline，**09:41:05 Installation succeed**，已启动 App）。
- 真机：r21 = 2.5.13 (16)（`48b6f78e`），iPhone 15 / iOS 27.2.1。

## 3 允许改 / 未动 / 风险

- 允许改：`LocalLibraryModels.swift`、`LocalLibrary.swift`、`LocalImportCopy.swift`、`LocalLibraryModel.swift`、`AppFolderImportSheet.swift`（新）、`DownloadMoreMenu.swift`、`DownloadsScreen.swift`、`ImportEngineTests.swift`、`DownloadsUITests.swift`、`tools/gates/g33*`、`tools/gates/g36*`、`Version.xcconfig`、需求/计划/知识库/CHANGELOG/证据。
- 未动：旧线 `ios/`；系统选择器 `DocumentPickerLive` 路径；`ImportEngine` 去重口径（`LocalDedupe`/`IdentityEngine`）；`LocalImportSourceLive` acquire/清理；`Download_backup` 690 个文件与用户 680 首库；`claimAppFolderFiles` 旧认领接口（仍不暴露给 UI）。
- 未验/风险：
  1. 空库全量（680 新歌）真机路径未复验——不能清老板 680 首库；由 Core 断言 + 12-25 系统选择器同引擎 680/8/2 证据覆盖。建议：如老板愿意提供空库设备/重置后环境再实机跑一次。
  2. 系统选择器选 App 内文件仍会触发 iOS asCopy 整批复制（本入口已提供替代路径；系统选择器推荐只用于 App 外文件）。建议：后续如再遇到，引导用「从 JZ 音乐文件夹导入」。
  3. 导入 688 首重复的耗时约 14s（acquire 3s + 处理 11s；`import.log` 01:43:18Z→01:43:32Z），进度条可见、可取消；非性能回归。
  4. 最终交付包以最终 HEAD 的 CI fast-ipa 为准；若最终 HEAD 仅注释/测试/文档变化，主二进制与 r21 逐字节相同则复用真机证据。
