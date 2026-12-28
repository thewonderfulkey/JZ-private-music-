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
| T49b | 代码：下载页入口/空态回到 `showsImport = true`（先开 ImportSheet）；ImportSheet「选择文件」走 `pickAndBeginImport`；移除 AppFolderImportSheet/菜单项/空态按钮/Model 字段/Domain 端口/文案/测试 | 完成（待 CI/真机） | `DownloadsScreen.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`LocalLibraryModels.swift`、`LocalLibrary.swift`、`LocalImportCopy.swift`、删 `AppFolderImportSheet.swift`、`ImportEngineTests.swift` | 本地 Core 1817/0；静态闸 33+33 66/66；CI verify-fast #54 success；详情见证据 | 系统选择器 asCopy 选 690 首仍可能不回调（历史事实，老板已知情并要求恢复旧链路） |
| T49c | 布局：固定头部（`下载` 标题 → `我的下载` 头图卡片 → 四等宽统一操作条（播放全部/随机/定位/多选）→ 搜索框 → 列表），三点留导航栏 leading；编辑态文案 `多选/完成` | 完成（真机 r23 初版后按反馈重排；待 r24 CI UI/真机） | `DownloadsScreen.swift`、`DownloadHeader.swift`（`DownloadHeader` 卡片化 + `DownloadActionBar` 四等宽操作条 + 44pt 搜索框） | 本地 G33/G36 闸与考试过；真机 r23 截图验证功能与旧排版，r24 重排后待复验 | 键盘弹起时列表可视区（搜索聚焦时隐藏头图/操作条，搜索框保留，沿用旧口径） |
| T49d | 测试与闸：恢复 T31 前两条导入 UI 用例（开 ImportSheet、关闭回页）；新增菜单/空态无 App 内入口断言、头部控件在头图下方断言、导入页点选择文件弹系统选择器断言；更新 G33 R4、G36 R15/T49、TEST_NAMES 与红绿考试 | 完成（待 CI UI） | `DownloadsUITests.swift`、`tools/gates/g33*`、`tools/gates/g36*` | 本地 33 闸 + 33 考 66/66；CI verify-fast #54 gates success；ui-targeted #51 进行中 | UI 模拟器选择器呈现慢（90s 超时沿用旧用例） |
| T49e | 文档/KB/版本：需求/计划/CHANGELOG、KB 新卡（口径变更 + 布局）、`Version.xcconfig` 2.5.14 (17) | 进行中（CHANGELOG/HANDOFF 收尾） | 文档、`docs/knowledge/**`、`Version.xcconfig` | `kb.py check` 34 张通过；`Version.xcconfig` = 2.5.14 (17) 已进产品提交 | — |
| T49f | 本地验证 + CI：gates/core/adapters、verify-fast、ui-targeted（DownloadsUITests）、fast-ipa | 进行中（verify-fast #54 success；ui #51/fast-ipa #23 进行中） | 无 | 证据 `evidence/v3-M8-17/` | 本地 Swift 仅 WSL 可用；CI runner 排队 |
| T49g | 真机验证（布局/菜单/ImportSheet/选择文件/导入报告）+ 证据包 + 双裁判 + HANDOFF + 提交 push | 未开始 | `evidence/v3-M8-17/**`、`docs/dev/HANDOFF.md` | 真机截图/日志/容器状态；manifest；裁判两份判决 | 设备 USB 在线但可能随时断开；不动用户 680 首库/690 个备份 |

## 3 验收判据（用户可观察）

见需求文档 §3 R1–R6：三点菜单只留导入本地音乐（选中时写回保留）；入口先开导入页；页内「选择文件」才弹系统多选选择器，选中后本页显示进度/结果、取消不报错；下载页头图下方依次是定位/多选按钮行与搜索框（参考收藏页固定头部）；既有下载/多选/删除/系统选择器/导入引擎行为不变；用户数据不改。

## 4 测试计划（内环只跑受影响项）

- WSL：`bash tools/dev/verify.sh --gates-only`（G33/G36 新契约 + 考试；全部 33 闸）；`bash tools/dev/verify.sh --core-only`（JZCoreKit 测试，T48 两条移除后仍须 ≥1817/0）。
- CI：verify-fast（gates/logic/adapters）、ui-targeted（DownloadsUITests + ImportMetadataUITests）、fast-ipa。
- 真机：r? 安装后验证新布局（截图、frame/元素位置）、三点菜单、入口 → ImportSheet → 选择文件 → 系统选择器 → 选择 1 个已入库重复文件 → 进度/报告「跳过重复 1 首」→ 下载库/备份数量不变；若设备允许，再验证一次取消返回导入页。不选 690 首（避免再次 asCopy 大批复制风险，且老板要求恢复旧链路，不声称 690 首已验）。

## 5 KB 判定

- 开工查：KB-0026/KB-0012/KB-0005 命中；本轮属口径再次变更 + T48 被否决 + 下载页布局口径 → 触发 KB 更新（在 KB-0026/KB-0012 追加 SUPERSEDED/T49 小节，或新增 KB-0034 记录本轮口径与有效解法；收尾前 `kb.py check`）。
