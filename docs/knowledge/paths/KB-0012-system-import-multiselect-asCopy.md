# KB-0012 · 系统导入只留一条路：多选文件 + `asCopy:true`（C 方案）

- **类型**：rule
- **领域**：下载 Tab / 系统导入 / 文件选择器
- **关键词**：导入, 本地导入, 系统文件, 文件选择器, 文件夹选择器不回调, 多选, asCopy, C 方案, ImportSheet, DocumentPicker, pickFiles, pickFolder, 690, 备份, 空包, 签名 App ID, 旧能力未迁移
- **状态**：active
- **首次发现**：2026-12-24 拍板，2026-12-25 落码（M8-9）
- **来源**：`docs/requirements/2026-12-24-下载导入与歌词交互修复.md` V1/V2；`docs/dev/v3-M8-9-plan.md` 第 28、42–44 行；`tools/gates/g33_alignment_contracts.py` R4（C 方案）；`CHANGELOG.md` v2.4.49/2.4.51（旧版结论）
- **关联**：commit `992882c0`；G33 R4；证据 `evidence/v3-M8-9/`；旧版 690 文件 backup 未改动

## 现象（用户可观察）

- 下载 Tab 的导入曾被改成“选择一个文件夹”就地导入 → 真机上**文件夹选择器不回调**（点了没反应）；
- 老板要的只有一条路：从系统“文件”里**多选歌曲**，把选中的歌一次性全部导入；不要 App 内列表/文件夹递归等第二入口。

## 取证（怎么确认为真）

- 12-24 23:45 老板拍板 C 方案；复核旧版证据后**撤回**此前“签名 App ID 不匹配导致不能导入 App 外音乐”的判断——旧版能导入 App 外音乐走的是**系统多选文件 + `asCopy:true`**（`CHANGELOG.md` v2.4.49 明确更正“选择器没修好”的结论；v2.4.51 记录全选）；
- 落码后真机包 `11c3e3c3`：系统多选文件选择器回调 3 首（`picker.callback 3`），全部走 acquire 暂存、`acquire.temp-cleanup ... ok`，`import.done imported=3`；
- 最终：690 全量导入（`Documents/Download_backup` 690 个文件，27.38 GB）成功，不截断。

## 根因（为什么）

- `asCopy:true` 的系统文件副本放在 App 的 `tmp`，iOS 约 1 分钟后会清掉（旧版 v2.4.49 记录）→ 必须“系统复制到 tmp → 立刻 acquire/复制进 `Download/Music` → 清理 temp”；
- 文件夹选择器（`.folder`）/ `asCopy:false`/单选/App 内列表都会引入“回调失败/权限/多入口”的坑，且用户只要一条路；
- 之前的诊断（签名 App ID 不匹配）没有对照旧版成功路径，是错误归因 → 先查旧线/历史结论再下根因（0-B）。

## 有效解法（现在怎么做）

- **单一入口**：`ImportSheet` 只有系统多选文件入口（`pickFiles` / `import.section.files` / `import.pickFiles`）；没有“选择文件夹”、App 内歌曲列表、文件夹递归入口；
- `DocumentPicker`：`[.audio, .item]` + `asCopy: true` + `allowsMultipleSelection = true`；
- 流程：选择器回调 → acquire 暂存（`Inbox`/导入暂存）→ 逐首读元数据/旁车/歌词 → 复制进 `Download/Music` → 清理临时 → 逐首报告失败不拖垮整批；
- **不写回/不删除** `Documents/Download_backup` 的 690 个文件；不重新导入旧 675 条记录。

## 防再犯（闸 / 结构约束）

- G33 R4（C 方案）：禁 `.folder` / `asCopy:false` / 单选 / App 内列表 / 旧认领入口；要求 `pickAudioFiles`/`pickFiles`/多选/`asCopy: true`；红绿考试；
- 真机取证：3 首回调 + 690 全量导入（日志 `picker.callback`/`acquire.temp-cleanup`/`import.done`）；
- 证据/结论留档：错误归因（签名 App ID）撤回并写入 plan。

## 检索提示（下次遇到什么先看这张）

- “导入点了没反应/选择器不回调/文件夹选择不行/只能单选/导入 690 首失败/导入入口太多/要不要换证书/asCopy 副本消失”。
- 任何系统选择器/导入路径改动：先查旧版 `CHANGELOG`（v2.4.49/2.4.51）和 `v3-M8-9-plan`，不要在没有实证前归因签名/权限。

## 追加（2026-12-28 · T48 口径变更：恢复 App 内文件夹导入作为第二个入口，SUPERSEDED「不恢复 App 内列表」）

- 老板 2026-12-28 拍板 A（r27 真机 08:47 录屏：系统选择器选 `JZ 音乐/Download_backup` 690 首 → 系统 asCopy 整批复制进 tmp Inbox，25s 未回调只剩 64 个副本；取消后再点空白 sheet；设备 `import.log` 三次 `picker.dismissed`/`outcome cancelled` 无 `picker.callback`；详见 KB-0026 2026-12-28 小节）。
- 新口径：系统选择器仍是 **App 外文件** 的唯一入口（「导入本地音乐」直达选择器、`.folder`/`asCopy:false`/单选仍禁止）；**App 自己 Documents 里的音频恢复独立入口**「从 JZ 音乐文件夹导入」（下载页三点菜单第二项 + 空态第二按钮）：`AppFolderImportSheet` 只列 Domain 候选（`LocalLibraryServing.appFolderCandidates()` ← `ImportEngine.appFolderAudioFiles()`，排除已认领路径），可多选/全选/全部导入，走 `beginImport(urls)` → `ImportEngine.importFiles(urls)` 同一条 staged 路径（不碰系统选择器/Inbox/源文件），进度从头显示、重复照常走完、最后统一去重报告。
- 闸：G33 R4 双重入口锚点 + 红绿考试（Importsheet 仍禁 App 内列表；AppFolderImportSheet 不得摸 FileManager/选择器/认领引擎）；G36 TEST_NAMES 加 `testMoreMenuAppFolderImportOpensFolderSheet`。真机 r21 证据见 KB-0026 2026-12-28「有效解法」小节（688 首全选导入 → 跳过重复 688；库 680 / backup 690 / Cache 0 / Inbox 0 不变）。
- 检索提示：「导入本地音乐还是卡/空白 sheet」「App 内音乐怎么导」「Download_backup 导入」→ 走「从 JZ 音乐文件夹导入」；不要再把系统选择器改成 asCopy:false/.folder/单选。

## 追加（2026-12-28 晚 · T49 口径再次反转：App 内文件夹导入被否决，恢复 T31 前「导入页 → 选择文件」）

> **SUPERSEDED**：上面 2026-12-28 T48 追加的「App 内文件夹导入作为第二入口」口径作废（老板：「三个点只留导入本地音乐，把从 JZ 音乐文件夹导入去掉，这是重复设计」；「点击导入音乐还是无法导入」，要求恢复「减少一层链路」之前先开导入 UI 再点选择文件的版本）。

- 新口径（T49，per `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`）：
  - 单入口：下载页三点菜单（未选中时只有「导入本地音乐」；选中时保留「写回所选」）或空态 CTA → 先打开 `ImportSheet`（「导入本地音乐」页）；用户点页内「选择文件」才弹系统选择器；选中后同页显示进度/结果；取消留在导入页、不报错；关闭回下载页。
  - 删除 `AppFolderImportSheet`、`downloads.importAppFolder`、`downloads.empty.importAppFolder`、`LocalLibraryServing.appFolderCandidates`/`LocalLibrary` 实现、`LocalLibraryModel.folderCandidates` 与 `LocalImportCopy.appFolder*`；T48 两条 Core 断言随之移除（仍 ≥ 基线 1817）。
  - 保留：`[.audio, .item]` + `asCopy:true` + 多选、`DocumentPickerLive` 的 Inbox 清理与呈现逻辑、`ImportEngine.importFiles` 同一条导入/去重引擎、T31 前已有 Domain 的 `appFolderAudioFiles`/`claimAppFolderFiles`（不暴露 UI）。
- 闸：G33 R4 改为单入口 + 禁 `AppFolderImportSheet`/`appFolderCandidates`/`downloads.importAppFolder`/`autoPick`（红绿考试同步）；G36 R15/T49 改为下载页 `showsImport = true` + `ImportSheet(model: library)`，禁 `pickAndBeginImport`/`autoPick`/`func beginImport`，`ImportSheet` 必须 `pickAndBeginImport()`；`TEST_NAMES` 更新。
- 风险仍在：系统选择器 `asCopy:true` 选 App 自己 Documents 的 690 首（27GB）仍可能长时间不回调（KB-0026 2026-12-28 事故）；本轮按老板要求恢复旧链路，真机验证以单文件/少量重复文件为准，不据此声称 690 首成功。
- 检索提示：「导入入口又改回直达了吗」「App 内导入还在吗」「为什么点导入先出导入页」→ 看 KB-0034 与本小节；不要再把入口改回直达 picker 或恢复 App 内第二入口。

## 追加（2026-12-28 晚 · T53：保留 asCopy 单入口，补即时反馈/连续进度；17:16 录屏再证 asCopy 风险）

- 2026-12-28 17:16 真机录屏 + `import.log`：`Download_backup` 全选 690 后系统整批复制，用户下滑取消（17:16:04 dismissed/cancelled，Inbox 残留 64 个半成品），再点选择文件时 17:16:07 `picker.presented` 但 4s+ 看不到选择器（5s 看门狗未到），用户切桌面重开（非崩溃）后才恢复。→ 系统 `asCopy:true` 的复制等待/偶发不回调仍是不可控限制；`.folder`/`asCopy:false` 本机不回调的旧结论不变（12-23/24 真机），不改选择器参数。
- T53 口径（老板 2026-12-28 17:35 选 A）：保留单入口，补 App 侧即时反馈：
  - `LocalLibraryModel.isPicking`（可观察）从点「选择文件」到回调/取消/失败全程为真；`ImportSheet` 立即显示「正在等待系统选择文件…」+「文件多时系统复制要等几十秒，别下滑关闭」并禁用按钮（`import.picker.waiting`）；取消后 `pickerCancelled=true` 显示「已取消选择，未导入任何文件」（`import.picker.cancelled`），按钮恢复；开始下一次选择/导入/重开导入页清除；5s 看门狗失败沿用 `pickerFailureMessage`。
  - 选中返回后 `beginImport` 首帧 `.acquiring`（「正在取回 0 / N」）；进度条用 `ImportProgress.totalFraction` 两阶段合并（取回 0→50%、导入 50%→100%）不再归零。`fraction` 保留给其他进度用。
  - 文案唯一源仍是 `LocalImportCopy`（新增 `pickerWaitingText/Hint/pickerCancelledNotice`，`fileHint` 补充多文件复制等待提示）。
- 闸：G36 R15/T53（`isPicking`/`pickerCancelled` 可观察、`if model.isPicking`、`else if model.pickerCancelled`、`totalFraction`、acquiring 首帧、禁 `progress.fraction`）；不新增 App 内入口。
- 已知保留风险：系统整批复制阶段 App 无法显示逐文件进度（选择器界面盖在上面）；若用户取消后立刻重开仍有偶发不弹（等待态 + 5s 看门狗可见，不再像死按钮）。真机验证不选 690 首（避免污染 680 首库/备份）。
