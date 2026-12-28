# HANDOFF · M8-16 / 2.5.13 (16)（2026-12-28，最终产品提交 `cf0fecc4`）

## 0 一句话状态
本轮目标：T48 手动导入无反应/再点卡死 → 老板拍板 A，恢复旧版「从 JZ 音乐文件夹导入」（独立入口，同一条导入引擎；系统选择器仍直达 App 外文件）。
完成度：**T48a–T48g 全部完成**（产品提交 `48b6f78e`；最终 HEAD `cf0fecc4`，仅注释+一条空库断言差异）。最终包 **r22**（`cf0fecc4`，2.5.13 (16)）；真机装 r21（`48b6f78e`，与 r22 主二进制逐字节相同 `f2dca9de…`）；真机 688 首全部导入/全选导入均成功，报告「跳过重复 688 首」，库 680 / backup 690 / Cache 0 / Inbox 0 不变。CI：verify-fast #53 success、ui-targeted #50 success（12 tests / 0 failures，含新用例 84.848s passed）、fast-ipa #22 success。本地 33 闸 + 33 考 66/66（`local/gates.log`）。**双裁判 PASS**：功能裁判 PASS（`judge/verdict-functional.json`）；证据对账 round1 FAIL(6)→round2 FAIL(1)→round3 FAIL(1)→round4 PASS（`judge/verdict-evidence.json`，历史 round1/2/3 归档）。收尾：docs/evidence 提交 + push（本文件写入后执行）。

## 1 本轮目标与非目标
- 要做：老板 12-28 08:49 录屏（系统选择器选 Download_backup 690 首无回调→再点空白 sheet）的根因修复；目标「没有歌曲直接全部导入，有歌曲正常显示导入、最后再去重」。
- 明确不做：不改系统选择器路径（T36/T43）；不恢复 `.folder`/`asCopy:false`/单选；不新建第二套导入/去重引擎；不动用户 680 首库与 Download_backup 690 个文件；不删旧线 `ios/`。

## 2 任务台账（唯一真源 = `docs/dev/v3-M8-16-plan.md`）
- [完成] T48a 需求/计划/口径变更：`docs/requirements/2026-12-28-手动导入App内文件夹.md`、12-24 需求追加 SUPERSEDED 节。
- [完成] T48b Domain：`LocalLibraryServing.appFolderCandidates()` + `LocalLibrary.appFolderCandidates()`（复用 `ImportEngine.appFolderAudioFiles()`）。
- [完成] T48c Model/UI：`LocalLibraryModel.folderCandidates/folderCandidatesLoaded/refreshFolderCandidates()`；新 `AppFolderImportSheet.swift`；`DownloadMoreMenu` 第二项（`downloads.importAppFolder`）；`DownloadsScreen` 空态第二按钮（`downloads.empty.importAppFolder`）+ onDismiss 串联 ImportSheet；`LocalImportCopy` 新文案。
- [完成] T48d 闸：G33 R4 双入口口径 + 新锚点/红绿考试；G36 TEST_NAMES 加 `testMoreMenuAppFolderImportOpensFolderSheet`。
- [完成] T48e 测试：Core +2（`testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd`、`testAppFolderImportWithEmptyLibraryImportsEveryCandidate`）；UI `testMoreMenuAppFolderImportOpensFolderSheet`。
- [完成] T48f 版本/出包/真机：`Version.xcconfig` 2.5.13 (16)；fast-ipa #22 → r22；r21 已装真机 09:41:05；真机截图/import.log/容器状态在 `evidence/v3-M8-16/device/r21/`。
- [完成] T48g 证据包 + 双裁判 + KB + HANDOFF：功能裁判 PASS；证据对账 round4 PASS（历史 round1/2/3 归档）；manifest 已重生成；docs/evidence 提交 + push 为本会话最后一步。

## 3 未完成 / 阻塞 / 半成品
- 无未完成任务、无阻塞、无半成品（产品树自 cf0fecc4 未再改；仅 docs/evidence 收尾提交）。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；产品 HEAD `cf0fecc4`；版本 `2.5.13 (16)`；最终包 r22：`evidence/v3-M8-16/ipa/JZ-Music-v2.5.13-cf0fecc-r22-ios-unsigned.ipa`（6,958,733 B，sha256 `128360d0efd100e6918bf5f42ed292c9bff279a965cb250d17640c702529b876`，main binary 23,097,024 B `f2dca9dea9d6aca4bcb03f14ba70e63ceb66b919adc9fc929f8bb1ea58411595`，audit 16/16；IPA 被 `.gitignore` 忽略只留本地）。候选 r21（`48b6f78e`）主二进制相同。
- 手机：iPhone 15 / iOS 27.2.1，USB 在线；装 **r21 = 2.5.13 (16)**（09:41:05，`device/install-r21.log`），与最终包 r22 主二进制相同；容器 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / `Data/Downloads.json` 680；App 当前停在下载页。
- 旧会话 goal：无。

## 5 已验证据 / 判据
- 修复前根因：`evidence/v3-M8-16/device/import-log-2026-12-28.txt`（08:47–08:48 三次 picker.presented 全 cancelled 无 callback；inbox-cleanup removed=64/131）+ 录屏逐帧（`.tmp_video_1228/`）。
- 真机 r21：`device/r21/02-menu.png`（菜单两项）、`05-folder-sheet.png`（共 688 首）、`06/07`（160/688→618/688）、`08-import-report.png`（跳过重复 688 首）、`09-select-all.png`（已选 688）、`10`（123/688）、`11`（跳过重复 688）、`12`（关闭回 680 首下载页）、`03-folder-sheet.png`（菜单第一项=系统选择器仍直达）、`import-log-after.txt`（App 内导入 `import.picked total=688`/`acquire.done 688 fail=0`/`import.done imported=0 dup=688 fail=0`，期间无 picker.*）、`container-state.json`。
- 空库路径：逻辑断言覆盖（真机未验，不能清老板 680 首库；已在 README/需求/CHANGELOG 写 residual）。
- CI：verify-fast **#53**（`52205274328`，head cf0fecc4）success（gates/logic/adapters）；ui-targeted **#50**（`52205277293`，head cf0fecc4，DownloadsUITests）success；fast-ipa **#22**（`52205280059`）success；历史 #52/#21（48b6f78e）success；#49 被 #50 concurrency 取消（非失败）。CI JSON 归档 `evidence/v3-M8-16/ci/`。
- 本地：`verify.sh --gates-only`（WSL）33 闸 + 33 考 66/66（571.6s）。
- 独立裁判：功能裁判 **PASS**（`judge/verdict-functional.json`）；证据对账 round1 FAIL(6) → round2 FAIL(1) → round3 FAIL(1) → **round4 PASS**（`judge/verdict-evidence.json`；历史 `verdict-evidence-round1/2/3.json`；manifest.judge_evidence_history 已列）；请求文档 `judge-request-evidence.md` / `judge-request-functional.md`。
- manifest：`evidence/v3-M8-16/manifest.json`（`files` 117 条指纹，`product_commit=cf0fecc4`，含裁判历史/CI 日志/录屏帧/根因探针/local gates log；IPA 二进制不入仓库，只记本地哈希）。
- 设备 10:47 后断开（USB）；真机操作已全部完成，无需再连。第二次 App 内导入完整 import.log 未单独归档（residual 已登记，第一次完整日志 + container-state 尾部 + 截图佐证）。

## 5b 本轮 KB
- 开工查：`kb.py search 导入`、KB-0026/KB-0012 命中。
- **KB 本轮：已更新 KB-0026（2026-12-28 根因 + 有效解法两节：真机 r21 688 首全部导入/全选导入、容器不变、闸/测试）+ KB-0012（2026-12-28 口径变更：恢复 App 内文件夹导入、系统选择器仍 App 外唯一入口）；`kb.py check` 33 张通过。**

## 6 允许改 / 未动文件 / 风险
- 允许改（本轮）：`LocalLibraryModels.swift`、`LocalLibrary.swift`、`LocalImportCopy.swift`、`LocalLibraryModel.swift`、`AppFolderImportSheet.swift`（新）、`DownloadMoreMenu.swift`、`DownloadsScreen.swift`、`ImportEngineTests.swift`、`DownloadsUITests.swift`、`tools/gates/g33*`、`tools/gates/g36*`、`Version.xcconfig`、`CHANGELOG.md`、需求/计划/知识库/证据。
- 未动：旧线 `ios/`；`DocumentPickerLive` 系统选择器路径；`ImportEngine`/`LocalDedupe`/`IdentityEngine` 去重口径；`LocalImportSourceLive` acquire/清理；`Download_backup`、用户 680 首库；`claimAppFolderFiles` 旧认领接口仍未暴露 UI。
- 风险与未知（每条给建议）：
  1. 空库 680 首新歌真机导入未复验（不能清老板库）；逻辑断言 + 12-25 同引擎 680/8/2 证据覆盖。建议：如老板提供空库设备/重置环境再实机跑一次。
  2. 系统选择器选 App 内文件仍走 asCopy 整批复制（已由 App 内入口替代）。建议：同类反馈直接引导「从 JZ 音乐文件夹导入」。
  3. 688 首重复导入约 14s（acquire 3s + 处理 11s），进度可见可取消。建议：不改。
  4. 最终 HEAD（docs/evidence 提交）会晚于产品提交 cf0fecc4；产品树自 cf0fecc4 未变。建议：后续以产品提交为准复算证据指纹。
  5. 工作区未跟踪文件多，禁 `git add -A`；只显式加 `evidence/v3-M8-16/**`、`docs/**`、`CHANGELOG.md`（以及需要时的测试文件）。

## 7 新会话第一件事（≤3 条）
1. 读 `docs/dev/v3-M8-16-plan.md` 的 T48 台账与 `evidence/v3-M8-16/judge/verdict-*.json`，确认双裁判 PASS；
2. 若 T48g 尚未提交：`git add` 显式加 `evidence/v3-M8-16/**`（不含 ipa/ 被忽略文件）、`docs/dev/HANDOFF.md`、`docs/dev/v3-M8-16-plan.md`、`CHANGELOG.md`、KB 文件 → `git commit` → `git push origin fix/m811`；
3. 之后回到老板反馈驱动的新轮次（不要再改本轮已完成的产品行为）。

## 8 旧会话 goal 状态
- goal：无；本会话无 active goal，不自动续跑。
