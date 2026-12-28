# 功能裁判请求（v3-M8-16 / T48）

你是**功能裁判**（站在老板的角度找反例；只读，不改产品/证据，只写你的判决文件）。

## 老板原话与目标
- 2026-12-28：「我在手动导入歌曲的时候还是没有反应且后续再次点击卡死了，我们要的目标是：没有歌曲的时候直接全部导入，有歌曲的时候也正常显示导入，只不过最后再去重，可以查看旧版的逻辑用来参考，但是现在卡死了且没反应」。
- 老板拍板 A：下载页三点菜单加独立入口「从 JZ 音乐文件夹导入」（“导入本地音乐”仍直达系统选择器），列出 App 自己 Documents 里的音频（Download_backup 等），多选/全选/一键全部导入，复用现有导入引擎（不经系统选择器），进度从一开始就有，重复的照常走完，最后统一去重报告。

## 你要核对（逐条判据找反例）
读：`docs/requirements/2026-12-28-手动导入App内文件夹.md`（A1–A6）、`evidence/v3-M8-16/README.md`、`docs/dev/v3-M8-16-plan.md`、代码提交 `48b6f78e`（`git show --stat 48b6f78e`；重点 `AppFolderImportSheet.swift`、`DownloadsScreen.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`LocalLibrary.swift`/`LocalLibraryModels.swift`、`LocalImportCopy.swift`）、KB-0026 2026-12-28 两节、KB-0012 2026-12-28 追加。
看真机截图（本地）：`evidence/v3-M8-16/device/r21/` 下 `02-menu.png`、`05-folder-sheet.png`、`06-import-progress.png`、`07-import-mid.png`、`08-import-report.png`、`09-select-all.png`、`10-selected-progress.png`、`11-selected-report.png`、`12-folder-close-back.png`、`03-folder-sheet.png`（菜单第一项误触=系统选择器）、`container-state.json`、`import-log-after.txt`，以及修复前 `evidence/v3-M8-16/device/import-log-2026-12-28.txt`。

逐条判断 A1–A6 是否被证据支撑、有没有反例：
1. A1 菜单入口/列表 688/可全选——截图是否真的显示；
2. A2 进度页从 0→N、不弹系统选择器、无 Inbox 副本——截图/日志是否支撑（注意：06 截图是 160/688 不是 0/688，这是否可接受？进度已经显示且按首推进）；
3. A3 报告「跳过重复 688 首」、库 680、backup 690 不动；
4. A4 空库全部导入——真机未验（登记为 residual + 逻辑测试覆盖）；这是否算可接受的未验项，还是必须真机复验？（写清你的判断与理由）
5. A5 系统选择器入口不变、关闭回页；
6. A6 无空白 sheet/卡死。
另查：是否有症状掩盖（加等待/定时器/重试/只改文案）、是否有第二套导入/去重引擎、是否违反改动边界（系统选择器路径/去重身份口径/用户文件未动）。
如认为存在必须修的问题写 `must_fix`；仅纪录性说明写 `notes`。

## 输出
写到 `evidence/v3-M8-16/judge/verdict-functional.json`（UTF-8 JSON）：
```json
{"role":"functional","round":"v3-M8-16","verdict":"PASS|FAIL","must_fix":["..."],"criteria":{"A1":"PASS|FAIL|未验","A2":"...","A3":"...","A4":"...","A5":"...","A6":"..."},"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。
