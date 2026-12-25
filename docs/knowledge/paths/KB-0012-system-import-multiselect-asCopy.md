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
