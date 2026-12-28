# v3-M8-17 计划（2026-12-28，恢复导入旧链路 + 下载页头部排版）

> 基线：`fix/m811` @ `d08d614a`（M8-16 已交付；手机装 r22 = 2.5.13 (16)）。
> 来源：老板 2026-12-28 口述反馈（r22 后）：恢复 T31「减少一层链路」之前的导入交互；三点菜单只留「导入本地音乐」；下载页定位/多选/搜索框移到「我的下载」头图下方（参考收藏页）。
> 需求：`docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`；作废 T48 App 内入口 UI（12-28 手动导入文档已加 SUPERSEDED 段）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 导入点不动/仍无法导入 | KB-0026（T31/T36/T43/T48 小节）、KB-0012；提交 `de729c31`（T31 autoPick）、`ca6884fd`（T36 直达）、`48b6f78e`（T48 App 内入口）；T31 前测试 `de729c31^:ios-v3/UITests/DownloadsUITests.swift` | **口径变更（回到 T31 前）**，不是新 bug | 复用旧 `ImportSheet` 交互（入口先开页，页内「选择文件」才弹 picker）与旧 UI 用例；系统选择器参数/清理逻辑不动 |
| 三点菜单两个导入重复 | KB-0026 2026-12-28 T48 追加、KB-0012 T48 追加；`48b6f78e` 提交 | 需求变更（老板否决重复设计） | 删除 T48 新增的 UI/Model/Domain 端口/文案/测试；保留选中时的「写回所选」既有能力 |
| 定位/多选/搜索框要在头图下 | 收藏页 `FavoritesScreen`（固定 header：标题 → 头图 → 按钮行 → 搜索框 → 列表）；下载页 `DownloadSearchRow` 原在 `safeAreaInset(.top)`、定位/编辑在 toolbar trailing | 新问题（布局口径） | 复用收藏页固定 header 结构；`DownloadHeader` 头图/摘要/播放全部/随机保留，定位/多选改为同款胶囊按钮行，搜索框放按钮行下方；G07 要求搜索框不进 List/if |

开工查 KB：`python tools/dev/kb.py search 导入` → KB-0026/KB-0012 命中；`kb.py search 下载页` → KB-0026/KB-0005 命中；已读 KB-0026/KB-0012 全文。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - `JZMusicUI/.../Download/DownloadsScreen.swift`（导入入口与布局）、`DownloadMoreMenu.swift`、`DownloadHeader.swift`（按钮样式可复用）、`LocalLibraryModel.swift`（移除 T48 字段）、删除 `AppFolderImportSheet.swift`；
  - `JZCoreKit/.../LocalImportCopy.swift`（移除 T48 文案）、`LocalLibraryModels.swift`/`LocalLibrary.swift`（移除 T48 端口）；
  - 测试：`JZDomainTests/ImportEngineTests.swift`（移除 T48 两条）、`UITests/DownloadsUITests.swift`；
  - 闸：`tools/gates/g33_alignment_contracts*.py`、`tools/gates/g36_m8_10_contracts*.py`；
  - 文档/证据：`docs/requirements/2026-12-28-*.md`、`docs/dev/v3-M8-17-plan.md`、`docs/dev/HANDOFF.md`、`CHANGELOG.md`、`docs/knowledge/**`、`evidence/v3-M8-17/**`、`Version.xcconfig`。
- **不许动**：旧线 `ios/`；`DocumentPickerLive`（选择器参数/asCopy/清理/呈现逻辑）；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DownloadModel` 下载状态机；`DownloadRow`/`SongRow`；收藏页；用户 680 首库与 `Download_backup` 690 个文件；不恢复 `.folder`/`asCopy:false`/单选/旧认领入口。
- **影响面**：下载页 UI（菜单、空态、头部布局、导入 sheet 入口）与导入页注释；移除 T48 的 App 内入口链路（UI/Model/Domain 端口/测试/闸）；`LocalLibraryServing` 协议收缩只影响 `LocalLibrary` 与 UI 模型；导入引擎行为不变；收藏页未动。

## 2 任务台账（唯一真源）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T49a | 需求/口径/计划：恢复旧导入链路、去掉 App 内入口、下载页头部排版；历史 T48 需求加 SUPERSEDED | 完成 | `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`、`docs/requirements/2026-12-28-手动导入App内文件夹.md`、本计划 | 文档已提交 `1787e66a` | — |
| T49b | 代码：下载页入口/空态回到 `showsImport = true`（先开 ImportSheet）；ImportSheet「选择文件」走 `pickAndBeginImport`；移除 AppFolderImportSheet/菜单项/空态按钮/Model 字段/Domain 端口/文案/测试 | 完成 | `DownloadsScreen.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`LocalLibraryModels.swift`、`LocalLibrary.swift`、`LocalImportCopy.swift`、删 `AppFolderImportSheet.swift`、`ImportEngineTests.swift` | 本地 Core 1817/0；静态闸 33+33 66/66；CI verify-fast #54/#56 success；真机 r23/r24/r25 实际导入（`dup=1`）；详见 `evidence/v3-M8-17/README.md` | 系统选择器 asCopy 选 690 首仍可能不回调（历史事实，老板已知情并要求恢复旧链路） |
| T49c | 布局：固定头部（`下载` 标题 → `我的下载` 头图卡片 → 四等宽统一操作条（播放全部/随机/定位/多选）→ 搜索框 → 列表），三点留导航栏 leading；编辑态文案 `多选/完成`；**追加**：列表向下滚动时头部自动收缩（标题隐藏 + 头图卡片变单行摘要条，操作条与搜索框保留可用），回顶恢复展开 | 完成（r25 历史；四等宽操作条与阈值收缩被老板否决 → 见 T50c/T50d） | `DownloadsScreen.swift`、`DownloadHeader.swift`（r25 版） | r24/r25 真机 `device/r24-01..06`、`r25-01..09` 留作历史 | 已由 T50 取代，不再交付 r25 |
| T49d | 测试与闸：恢复 T31 前两条导入 UI 用例（开 ImportSheet、关闭回页）；新增菜单/空态无 App 内入口断言、头部控件在头图下方断言、滚动收缩断言、导入页点选择文件弹系统选择器断言；更新 G33 R4、G36 R15/T49、TEST_NAMES 与红绿考试 | 完成（r25 历史；新布局断言见 T50d） | `DownloadsUITests.swift`、`tools/gates/g33*`、`tools/gates/g36*` | 本地 33 闸 + 33 考 66/66（历史 `local/gates-final.log` 534.1s）；历史 CI verify-fast #56 success；UI #53/#54 均因模拟器 AX 环境错误失败（未到断言，见 T50d） | 模拟器 AX 动作层抖动 → `run_ui_tests.sh` 分类补强（T50d） |
| T49e | 文档/KB/版本：需求（R1–R7 + 老板反馈原话）/计划/CHANGELOG、KB 新卡（KB-0034）+ 追加（KB-0026/KB-0012/KB-0015）+ r28 AX 唯一标识教训、版本 2.5.16 (19) → 新布局最终 2.5.17 (20) | 完成 | `docs/requirements/2026-12-28-*.md`、本计划、`CHANGELOG.md`、`docs/knowledge/**`、`docs/dev/HANDOFF.md`、`Version.xcconfig` | `kb.py check` 34 张通过；CHANGELOG 顶部 v2.5.17/20（含 T49+T50）；README/裁判请求/manifest builder 已按 r28 更新 | — |
| T49f | 本地验证 + CI：gates/core/adapters、verify-fast、ui-targeted（DownloadsUITests）、fast-ipa | 完成（最终 head `286c2520`） | 无 | 本地 gates **66/66**（`local/gates-r28.log` 547.4s）、Core **1820/0**（`local/core-tests-r27.log`）；CI verify-fast **#59**（52252727570）、ui-targeted **#57**（52252732077，14 tests/0 failures/TEST SUCCEEDED，日志 `ci/ui-targeted-57-v3-uitest.log`）、fast-ipa **#28**（52252736412）全 success | 本地 Swift 仅 WSL 可用；CI runner 排队 |
| T49g | 真机验证（布局/菜单/ImportSheet/选择文件/导入报告）+ 证据包 + 双裁判 + HANDOFF + 提交 push | 完成（r28 真机/证据齐；功能裁判 PASS；证据对账 round1 FAIL 7 项→round2 FAIL 2 项已修→round3 PASS 0 MUST_FIX；docs/evidence 收尾提交随 HANDOFF 一并 push） | `evidence/v3-M8-17/**`、`docs/dev/HANDOFF.md` | r28 真机 `device/r28-01..14`/容器/日志；`ipa/audit-r28.json` 16/16；manifest（判据 14/14）；证据对账历史 `verdict-evidence-round1.json` / `-round2.json` / `-round3.json`（PASS） | 设备 USB 在线；不动用户 680 首库/690 个备份 |
| T50a | 需求/口径/计划：平滑收缩（只缩大标题+头图卡片，终态保留单行摘要条+操作行+搜索框）+ 收藏页同款胶囊按钮行 + 多选移导航栏右上 | 完成 | 需求 R4/R5/R7 + 反馈原话；本计划；台账 T50/T51 | ask_user_question 已确认口径（2026-12-28） | — |
| T50b | Core 策略：`DownloadHeaderScrollPolicy`（progress/lerp/smoothstep）+ 3 条 Core 断言；基线 1817→1820 | 完成 | `JZCore/Policies/DownloadHeaderScrollPolicy.swift`、`JZCoreTests/DownloadHeaderScrollPolicyTests.swift`、`tools/dev/test_baseline.txt` | WSL `verify.sh --core-only` = 1820 tests / 0 failures（`local/core-tests-r27.log`） | — |
| T50c | UI 代码：DownloadHeader 连续 morph（80→28、圆角/内边距/字号交叉淡变、卡片末段溶解、仅激活文字暴露正式 AX 标识）；DownloadActionBar 改收藏页同款胶囊行（播放全部/随机靠左、定位靠右）；DownloadsScreen 逐帧 `headerCollapse`（policy.progress）+ 大标题高度/缩放/淡出 + 段距插值 + 导航栏右上「多选/完成」 | 完成 | `DownloadHeader.swift`、`DownloadsScreen.swift` | 本地 G01/G07/G12/G33/G36+G36 考试通过；r28 真机 `device/r28-01/02/03/04/05/06` 验证逐帧中间态/紧凑态/回顶/右上编辑态；CI UI #57 通过 | iOS 17 无 onScrollGeometryChange 保持展开 |
| T50d | 测试/闸：G36 R15/T50/T51 锚点与红绿考试；DownloadsUITests 新布局断言 + 渐进收缩中间态断言 + AX 唯一性；`run_ui_tests.sh` 识别 XCUITest AX 动作层环境失败自动重试一次（#53/#54 同型）+ selftest 9 例 | 完成 | `tools/gates/g36*`、`DownloadsUITests.swift`、`tools/dev/run_ui_tests.sh` | G36 + G36 exam 通过；run_ui_tests selftest 9/9 通过；CI UI #57（head `286c2520`）= 14 tests / 0 failures / TEST SUCCEEDED（#56 的 AX 重复标识实红已在 `286c2520` 修） | — |
| T50e | 版本/CI/出包：2.5.17 (20) → 最终 r28；本地 33 闸+33 考、Core；CI verify-fast / ui-targeted / fast-ipa | 完成（head `286c2520`） | `Version.xcconfig`、文档 | gates-r28 66/66（547.4s）、Core 1820/0；CI verify-fast #59（52252727570）、ui-targeted #57（52252732077）、fast-ipa #28（52252736412）全 success；r28 IPA 6,928,123 B / sha `a93147aa…` / audit 16/16 | 历史 #26 CRLF 失败已修（4f4deee7）；#56 实红已修（286c2520） |
| T50f | 真机验证（滚动逐帧收缩截图、胶囊按钮行、多选右上、导入/取消不回归）+ 证据包（v3-M8-17 最终 r28）+ 双裁判 + CHANGELOG 2.5.17 + HANDOFF + 提交 push | 完成（r28 真机 16:10:45 已装并验完；manifest（判据 14/14）；功能裁判 PASS；证据对账 round3 PASS；docs/evidence 收尾提交随 HANDOFF 一并 push） | `evidence/v3-M8-17/**`、`docs/dev/HANDOFF.md`、`CHANGELOG.md` | `device/r28-01..14`、`device/install-r28.log`、`ipa/audit-r28.json`、`manifest.json`、`judge/` 判决文件与历史 | — |

## 3 验收判据（用户可观察）

见需求文档 §3 R1–R7：三点菜单只留导入本地音乐（选中时写回保留）；入口先开导入页；页内「选择文件」才弹系统多选选择器，选中后本页显示进度/结果、取消不报错；下载页展开态为导航栏左上三点 + 右上「多选」同一行 → 「下载」标题 → 「我的下载」头图卡片 → 收藏页同款胶囊按钮行（播放全部/随机靠左、定位靠右，不再用四等宽条）→ 44pt 搜索框 → 列表；编辑态「多选」→「完成」与底栏/左滑不回归；列表向下滚动时「下载」大标题 + 头图卡片逐帧连续收缩（唯一策略 `DownloadHeaderScrollPolicy.progress`，无阈值/无 withAnimation 跳变）至单行摘要条，胶囊按钮行与 44pt 搜索框保持原大小可点可输入，回顶逐帧恢复展开；既有系统选择器/导入引擎/去重口径不变；用户数据不改。

## 4 测试计划（内环只跑受影响项）

- WSL：`bash tools/dev/verify.sh --gates-only`（G33/G36 新契约 + 考试；全部 33 闸）；`bash tools/dev/verify.sh --core-only`（JZCoreKit 测试，T48 两条移除后仍须 ≥1817/0）。
- CI：verify-fast（gates/logic/adapters）、ui-targeted（DownloadsUITests 14 条）、fast-ipa。
- 真机：r? 安装后验证新布局（截图、frame/元素位置）、三点菜单、入口 → ImportSheet → 选择文件 → 系统选择器 → 选择 1 个已入库重复文件 → 进度/报告「跳过重复 1 首」→ 下载库/备份数量不变；滚动收缩/收缩态多选/回顶恢复。不选 690 首（避免再次 asCopy 大批复制风险，且老板要求恢复旧链路，不声称 690 首已验）。

## 5 KB 判定

- 开工查：KB-0026/KB-0012/KB-0005 命中；本轮属口径再次变更 + T48 被否决 + 下载页布局口径（r23→r24→r25 滚动收缩）+ 模拟器 AX 环境失败（kAXErrorCannotComplete）判别 → 触发 KB 更新。
- **KB 本轮：已更新 KB-0034（新增：T49 导入入口第三次反转 + 下载页固定头部/滚动收缩路径卡；追加 T50/T51：阈值切换改逐帧连续收缩 + 收藏页同款胶囊按钮行 + 多选右上；r28 `286c2520` AX 唯一标识修复与 r27 `accessibilityHidden` 无效教训；旧 T49 四等宽/阈值/compact 口径标 SUPERSEDED）、追加 KB-0026（T49 口径 + r25 滚动收缩并标被 T50/T51 取代）、KB-0012（T48 被否决、恢复导入页→选择文件，T49 追加已在 `1787e66a`）、KB-0015（模拟器 AX `kAXErrorCannotComplete` 环境失败判别、#53/#54 均失败的事实与 `run_ui_tests.sh` AX 分类修复）；`kb.py check` 34 张通过。**
