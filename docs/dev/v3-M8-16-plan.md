# v3-M8-16 计划（2026-12-28，手动导入：App 内文件夹导入恢复 / 系统选择器 690 首无回调）

> 基线：`fix/m811` @ `7c3e2b31`（M8-15 已交付，手机装 r27 = 2.5.12 (15) `d36fd8b`）。
> 来源：老板 12-28 08:49 群录屏 + 口述「还是没有反应且后续再次点击卡死」；目标「没有歌曲直接全部导入，有歌曲正常显示导入，最后再去重」。老板拍板 **A：恢复旧版 App 内文件夹导入**。
> 需求：`docs/requirements/2026-12-28-手动导入App内文件夹.md`（并覆盖 12-24 需求 V1/「不恢复 App 内列表」的 App 内一条）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 全选 690 无反应 / 再点空白 sheet | KB-0012（C 方案）、KB-0026 T36/T43/T44 小节、KB-0026 2026-12-28 追加；旧线 `ios/.../DownloadsTabView.swift` `ImportBrowserView`（系统选择器 + App 内文件夹导入 + “一次选 150 首以内最稳”）；CHANGELOG v2.4.49/2.4.51；12-24 需求 V1/V2 | **旧问题复发 / 同类变体**（asCopy 复制 App 自己容器批量文件慢/不回调；v3 删掉旧版 App 内直导后只剩这一条路） | 复用旧版 App 内文件夹交互；复用 v3 `ImportEngine.importFiles` / `appFolderAudioFiles` / `LocalDedupe`；不新建第二套。12-28 实测证据：`evidence/v3-M8-16/device/import-log-2026-12-28.txt`（三次 presented 全 cancelled 无 callback；Inbox 残留 64/131） |

KB 判定：本轮已更新 KB-0026（追加 2026-12-28 小节：现象/取证/根因/状态）。实现完成后补“有效解法/验证”小节并同步 KB-0012 的口径变更。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - `JZCoreKit/Sources/JZDomain/LocalLibrary/LocalLibraryModels.swift`（`LocalLibraryServing` 新增 `appFolderCandidates()`）、`LocalLibrary.swift`（实现，复用 `importer.appFolderAudioFiles()`）；
  - `JZCoreKit/Sources/JZCore/LocalImportCopy.swift`（新增 App 内导入文案）；
  - `JZMusicUI/.../Download/LocalLibraryModel.swift`（候选列表 + 刷新）、新增 `AppFolderImportSheet.swift`、`DownloadMoreMenu.swift`、`DownloadsScreen.swift`；
  - 测试：`JZCoreKit/Tests/...`（候选/去重/导入断言）、`ios-v3/UITests/DownloadsUITests.swift`（菜单入口 + 导入页出现）；
  - 闸：`tools/gates/g33_alignment_contracts*.py`、`tools/gates/g36_m8_10_contracts*.py`；
  - 文档/证据：`docs/requirements/2026-12-28-*.md`、`docs/requirements/2026-12-24-*.md`（追加 SUPERSEDED 段落）、`docs/dev/v3-M8-16-plan.md`、`CHANGELOG.md`、`docs/knowledge/**`、`evidence/v3-M8-16/**`、`ios-v3/App/Version.xcconfig`。
- **不许动**：旧线 `ios/`；`DocumentPickerLive` 的系统选择器路径（T36/T43 逻辑）；`ImportEngine` 的去重身份口径（`LocalDedupe`/`IdentityEngine`）；`LocalImportSourceLive` 的 acquire/清理逻辑；用户 `Download_backup` 文件与现有 680 首库；`importFiles` 的 staged 唯一路径；不恢复 `.folder`/`asCopy:false`/单选、不恢复 `claimAppFolderFiles` 前端直调（仍走 `importFiles(urls)`）。
- **影响面**：下载页（菜单 + 新 sheet + ImportSheet 串联）；`LocalLibraryServing` 新增方法只影响生产实现 `LocalLibrary`（测试 mock 如有需补）；导入引擎不改行为。

## 2 任务台账（唯一真源）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T48a | 需求/计划/口径变更（需求文档 + 12-24 SUPERSEDED） | 完成 | `docs/requirements/2026-12-28-手动导入App内文件夹.md`、12-24 文档追加节、本计划 | 文档 | — |
| T48b | Domain：`LocalLibraryServing.appFolderCandidates()` + `LocalLibrary` 实现（复用 `ImportEngine.appFolderAudioFiles()`） | 完成 | `LocalLibraryModels.swift`、`LocalLibrary.swift` | CI verify-fast #53 logic 绿（`cf0fecc4`，含新增断言） | — |
| T48c | Model/UI：`LocalLibraryModel.folderCandidates/refreshFolderCandidates`；新 `AppFolderImportSheet`（列表/全选/全部导入/导入所选）；`DownloadMoreMenu` 第二项；`DownloadsScreen` 串联（关闭 → 显示 ImportSheet） | 完成（真机 r21 已验） | `LocalLibraryModel.swift`、`AppFolderImportSheet.swift`、`DownloadMoreMenu.swift`、`DownloadsScreen.swift`、`LocalImportCopy.swift` | 真机 r21：菜单第二项 → 688 首列表 → 全部导入（160/688→618/688→跳过重复 688）/全选导入所选（123/688→跳过重复 688）；`evidence/v3-M8-16/device/r21/` | 空库全长导入未在真机复验（不清老板库） |
| T48d | 闸：G33 R4 口径反转（允许 App 内文件夹入口、仍禁 `.folder`/`asCopy:false`/单选/`claimAppFolderFiles` 第二套）；G36 TEST_NAMES 加新 UI 测试名；红绿考试 | 完成 | `tools/gates/g33*`、`g36*` | 本地 verify 33 闸 + 33 考 66/66（`evidence/v3-M8-16/local/gates.log`）；CI verify-fast #53 gates 绿（`ci/verify-fast-53-*`、`ci/logs-52205274328/`） | — |
| T48e | 测试：Core 候选/导入/去重/源不动断言（+2）；UI 菜单入口 → 导入页出现 | 完成 | `JZDomainTests/ImportEngineTests.swift`、`UITests/DownloadsUITests.swift` | CI #53 logic 绿（含 2 条新断言）；CI UI #50 success（`Executed 12 tests, with 0 failures`；`testMoreMenuAppFolderImportOpensFolderSheet` passed 84.848s；`ci/logs-52205277293/`） | — |
| T48f | 版本 + 出包 + 真机复验（菜单 → 列表 688 → 全部导入 → 进度 → 报告） | 完成（r21 已装 09:41:05；最终 HEAD cf0fecc4 的 r22 主二进制与 r21 相同） | `Version.xcconfig`（2.5.13/16）、`CHANGELOG.md`、`evidence/v3-M8-16/**` | CI verify-fast #53 / ui-targeted #50 / fast-ipa #22 success；r22 audit 16/16；install-r21.log；真机截图/import.log/容器状态（`device/r21/`） | 第二次 App 内导入完整 import.log 未单独归档（设备 10:47 后断开） |
| T48g | 证据包 + 双裁判 + KB 收尾 | 完成（功能裁判 PASS；证据对账 round1 FAIL(6) → round2 FAIL(1) → round3 FAIL(1) → round4 PASS） | `evidence/v3-M8-16/**`、KB-0026/0012、`docs/dev/HANDOFF.md` | 功能裁判 PASS（`judge/verdict-functional.json`）；证据对账历史 `verdict-evidence-round1/2/3.json` + 最终 PASS `verdict-evidence.json`；manifest 重生成（含判决/历史/全部证据指纹） | 工作区未跟踪文件多，禁 `git add -A` |

## 3 验收判据（用户可观察，来源=老板原话）

- A1 菜单第二项「从 JZ 音乐文件夹导入」→ 列出 Documents 下未入库的**音频**（Download_backup 690 个文件里的 688 首音频；2 个 `.json` 不列；不含 Download/Music 680；不含 Cache/Data/诊断）；可多选/全选。
- A2 点「全部导入 N 首 / 导入所选 N 首」立即出进度页（按首推进）；不弹系统选择器、不产生 Inbox 副本。
- A3 有 680 首库时全选 688 → 进度走完 688；报告 跳过重复 688（`fail=0`）；库仍 680、backup 690 不动。**真机 r21 已验。**
- A4 空库时全选 688 → 全部入库（batch 内同身份重复跳过）；新文件进库目录、backup 不动。**用逻辑断言覆盖**（不为了验证清空老板 680 首库；`testAppFolderImportWithEmptyLibraryImportsEveryCandidate`、`testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd`；12-25 同引擎真机 690→680/8/2 证据）。
- A5 「导入本地音乐」直达系统选择器（T36）与下载页其它入口/既有功能不变；导入中可取消、完成后可关闭。**真机 r21：菜单第一项直开系统选择器；关闭回下载页。**
- A6 App 内导入完全不碰系统选择器（无空白 sheet / 卡死复现）。**真机 r21 两次 App 内导入均出现进度→结果页、无空白 sheet；第一次完整 import.log 无 picker.*。**

## 4 测试计划（内环只跑受影响项）

- 本地：`bash tools/dev/verify.sh --gates-only`（G33/G36 考试）、`--core-only`（JZCoreKit swift test，新增断言）。
- CI：verify-fast（gates + logic + adapters）、ui-targeted（DownloadsUITests）、ios-v3-ipa。
- 真机（已完成）：r21 安装（2.5.13 (16)，与最终 r22 主二进制相同）→ 菜单第二项 → 列表/总数 688 → 全部导入 688 / 全选 → 导入所选 688（进度 + 报告 跳过重复 688）→ 关闭回下载页 → 菜单第一项仍直达系统选择器。空库路径不改（不删用户库），用逻辑断言覆盖；系统选择器入口已真机验证直达。

## 5 KB 判定

- 开工查：`kb.py search 导入` → KB-0026/KB-0012 命中；已更新 KB-0026 2026-12-28 小节（根因/证据）。
- 收尾：实现+真机后补 KB-0026「有效解法/验证」与 KB-0012 口径变更（App 内文件夹导入恢复，系统选择器仍为 App 外唯一入口）。
