# v3-M8-18 计划（2026-12-28，下载页滚动收缩手感 + 导入本地音乐即时反馈）

> 基线：`fix/m811` @ `03805480`（M8-17 已交付；手机装 r28 = 2.5.17 (20) `286c2520`）。
> 来源：老板 2026-12-28 17:19 对群里 17:17 的 91s 录屏（r28）的反馈：
> 「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」；
> 「其次，针对导入本地音乐的功能，确实可以导入了，但是及时当文件量一多，及时反馈就差了一些，会让用户以为又失败了，卡住了，是否可以先及时反馈，优化一下用户体验」。
> 已确认口径（`ask_user_question`，2026-12-28 17:35，两问均选 A）：
> - 滚动：拉长行程 + 缓动 + 每帧只重算头部（保留跟手收缩方向）；
> - 导入：保留系统选择器单入口，补即时反馈 + 修恢复（不加 App 内导入快捷入口）。
> 需求：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`（R1–R7）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 滚动缩小不丝滑 / 是否缺帧 | KB-0034（T50/T51：r25 阈值→逐帧连续收缩；`DownloadHeaderScrollPolicy` 120pt 线性 + 逐帧插值）、KB-0001（List 内 `withAnimation` 不驱动 `scaleEffect` 的教训）、KB-0016（overlay 内 `GeometryReader`）；提交 `47f1c9a3`（阈值版）、`847bce71`（T50/T51 逐帧版） | **同类变体**（方向对，观感仍生硬） | 复用唯一策略 `DownloadHeaderScrollPolicy` 与 T50 的连续 morph；差异：非缺帧，而是行程 120pt 太短 + 线性无缓动 + 每帧改整页 `@State`（含 680 行列表）→ T52 改 240pt + ease-out + 状态对象只让头部子视图重算 |
| 导入文件多时反馈差、像失败/卡住 | KB-0026（2026-12-28：`asCopy:true` 选 690 首系统整批复制、可能不回调、取消后空白 sheet）、KB-0012（C 方案；`asCopy:false`/`.folder` 本机不回调）、KB-0034（T49 单入口恢复）；设备 `import.log` 17:16:04 dismissed/cancelled（Inbox 残留 64）→ 17:16:07 presented（4s+ 无选择器）→ 17:16:19 presented → 17:16:29 callback 690 → 17:16:45 import.done dup=688 fail=2 | **旧问题同类变体**（系统复制等待是既有系统限制；App 侧新增缺口：取消后无提示、选择器未挂上无等待态、进度首帧阶段错 + 进度条归零） | 复用 `LocalLibraryModel` 的 `pickFiles/pickAndBeginImport/beginImport` 同一状态机、`LocalImportCopy` 文案唯一源、`ImportProgress`；不加第二入口、不改选择器参数/看门狗 |
| 历史闸为何没拦 | G36 R15/T50 只钉“逐帧/无阈值/无 withAnimation”，没钉“行程/缓动/每帧重算范围”；G36 T49 只钉导入入口，没钉选择器等待/取消状态与进度连续性 | — | T52/T53 增加锚点 + 红绿考试（禁回 `@State headerCollapse`、禁 `import.picker` 状态丢失、禁 `progress.fraction` 归零、禁非 acquiring 首帧） |

开工查 KB：`kb.py search 滚动` → KB-0034/KB-0025/KB-0003/KB-0015/KB-0026/KB-0006/KB-0009/KB-0031 命中；`kb.py search 缩放` → KB-0001/KB-0016/KB-0026；`kb.py search 导入` → KB-0026/KB-0012/KB-0034 等；已读 KB-0034/KB-0026/KB-0012。`kb.py search 反馈` → KB-0025/KB-0001/KB-0006 等。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - `JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift`（240pt + easeOut）、`JZCoreKit/Tests/JZCoreTests/DownloadHeaderScrollPolicyTests.swift`；
  - `JZCoreKit/Sources/JZDomain/LocalLibrary/LocalImportModels.swift`（`ImportProgress.totalFraction`）、`JZDomainTests/ImportEngineTests.swift`（断言）；
  - `JZCoreKit/Sources/JZCore/LocalImportCopy.swift`（等待/取消/多文件提示文案、`fileHint`）；
  - `JZMusicUI/.../Download/DownloadsScreen.swift`（`DownloadHeaderScrollState` + `DownloadHeaderContainer`；只重算头部）、`ImportSheet.swift`（等待/取消状态、连续进度）、`LocalLibraryModel.swift`（可观察 `isPicking`/`pickerCancelled`、首帧 acquiring）；
  - 测试/闸：`UITests/DownloadsUITests.swift`（如需）、`tools/gates/g36_m8_10_contracts.py` + `g36_m8_10_contracts_test.py`、`tools/dev/test_baseline.txt`、`Version.xcconfig`；
  - 文档/证据：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`、本计划、`docs/dev/HANDOFF.md`、`CHANGELOG.md`、`docs/knowledge/**`、`evidence/v3-M8-18/**`、`docs/dev/SESSION-LESSONS.md`（如刷新）。
- **不许动**：旧线 `ios/`；`DocumentPickerLive`（参数/清理/呈现/看门狗）；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DownloadModel` 状态机；`DownloadRow`/`SongRow`；收藏页；T49/T51 布局与入口（三点菜单只留导入本地音乐、胶囊行、多选右上）；用户 680 首库与 `Download_backup` 690 个文件；不加 App 内导入入口。
- **影响面**：下载页头部滚动（仅头部子视图重算；布局/入口不变）与导入 sheet 的状态/进度显示；`LocalLibraryModel` 新增只读可观察属性（既有调用方不受影响）；`ImportProgress` 新增纯计算属性（既有 `fraction` 保留）；`LocalImportCopy` 文案（仅导入页显示）。不超过下载模块；未改引擎/网络/播放/搜索。

## 2 任务台账（唯一真源）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T52a | 需求/口径/计划（ask_user_question 选 A/A）；历史查重；判据 R1–R7 | 完成 | 需求文档、本计划 | 老板 17:19 原话 + 17:35 选项确认；录屏/import.log 分析 | — |
| T52b | Core 滚动策略：`collapseDistance` 120→240、`progress` 加 ease-out（`easeOut(linear)`）、`easeOut` 公开纯函数；测试更新 + 新增（连续/夹紧/数值/斜率上界/easeOut 形状） | 完成 | `DownloadHeaderScrollPolicy.swift`、`DownloadHeaderScrollPolicyTests.swift` | WSL core **1823/0**（`evidence/v3-M8-18/local/core-tests.log`，基线 1820→1823） | 真机观感需录屏复测 |
| T52c | UI 滚动结构：`DownloadHeaderScrollState`（`@Observable`，`collapse` 只读 + `update(offset:)` 走 policy）+ `DownloadHeaderContainer`（本文件内，读 `state.collapse`；标题/头图卡片/胶囊行/搜索框/聚焦折叠）；`DownloadsScreen` body 仅传 state，observer 调 `headerScroll.update(offset:)`；删除 `@State headerCollapse` 与整页相关的 title 计算 | 完成（待 CI 编译/真机） | `DownloadsScreen.swift` | 本地 gates（G36 T52 锚点+考试）；CI ui-targeted/真机待跑 | Swift 6/Observation 编译只由 macOS CI 验证；真机手感 |
| T53a | Core 导入进度：`ImportProgress.totalFraction`（取回 0→50%，导入 50%→100%）+ `ImportEngineTests` 断言（0/0、acquire 0/690、acquire 690/690、import 0/690、import 345/690、import 690/690、finished>total 夹紧） | 完成 | `LocalImportModels.swift`、`ImportEngineTests.swift`、`test_baseline.txt` | WSL core **1823/0**（`evidence/v3-M8-18/local/core-tests.log`） | — |
| T53b | UI 导入反馈：`LocalLibraryModel` 暴露可观察 `isPicking`、`pickerCancelled`（取消置真；开始选择/导入清除；`clearPickerNotice()`）；`beginImport`/`importFiles` 首帧 `.acquiring`；`ImportSheet` 等待态（`import.picker.waiting`+提示、按钮禁用）、取消提示（`import.picker.cancelled`）、`ProgressView(value: progress.totalFraction)`；`LocalImportCopy` 新文案 + `fileHint` 更新 | 完成（待 CI 编译/真机） | `LocalLibraryModel.swift`、`ImportSheet.swift`、`LocalImportCopy.swift` | 本地 gates（G36 T53 锚点+考试）；CI ui-targeted/真机待跑 | 系统复制阶段本身仍是系统 UI（记 residual）；取消后重开选择器仍受系统限制（等待态 + 5s 看门狗可见） |
| T52d | 测试/闸：G36 R15/T52/T53 锚点 + 红绿考试（禁回 `@State headerCollapse`/禁 `progress.fraction`/禁缺 `isPicking`/`pickerCancelled`/`totalFraction`/`phase: .acquiring`）；`DownloadsUITests` 保持 14 条（无需改：现有 40pt 慢滚中间态断言在 240pt 行程下仍成立） | 完成 | `tools/gates/g36*` | 本地 gates **66/66**（`evidence/v3-M8-18/local/gates.log`，591.3s；G36 + 考试含 T52 5 条、T53 8 条新红例）；CI ui-targeted 待跑 | 考试假源已同步（新增策略/进度/文案假源 + 全量替换） |
| T52e | 版本/CI/出包：`Version.xcconfig` 2.5.17 (20) → 2.5.18 (21)；push；dispatch verify-fast + ui-targeted + fast-ipa；取 r29 artifact/证据 | 未开始 | `Version.xcconfig`、`evidence/v3-M8-18/ci/**` | CI 全 success；r29 IPA audit/哈希 | runner 排队（转派/重跑） |
| T52f | 真机：r29 签名安装；录屏慢滑下载页并逐帧量测头图尺寸（行程约 2 倍、中间档位更多）；导入页等待态/取消提示/再选 1 首重复文件→连续进度→结果/取消；日志与容器计数 | 未开始 | `evidence/v3-M8-18/device/**` | 截图/录屏/逐帧量测 JSON/`import.log` 摘录/容器计数 | 不选 690 首（避免系统复制风险污染数据）；如实记录系统限制 |
| T52g | 证据包 + 双裁判（功能裁判 + 证据对账）+ KB + CHANGELOG + HANDOFF + 交付 | 未开始 | `evidence/v3-M8-18/**`、`docs/knowledge/**`、`CHANGELOG.md`、`HANDOFF.md` | manifest/判据对账；双裁判 PASS；唯一最终包 | 见 §5 |

## 3 验收判据（用户可观察）

见需求文档 §4 R1–R7：慢滚下载页头部逐帧连续缩小（240pt 行程 + ease-out，无阈值/withAnimation）；只重算头部（结构闸）；回顶恢复、操作行/搜索框不变；导入页点选择文件即显示等待态并禁用按钮；取消显示「已取消选择，未导入任何文件」并可重试；选择器 5s 未挂上等待态可见、失败提示可重试；选中后首帧「正在取回 0 / N」、进度条两阶段连续 0→100% 不归零；既有结果/导入引擎/布局/入口不回归；用户数据不改。

## 4 测试计划（内环只跑受影响项）

- WSL：`bash tools/dev/verify.sh --gates-only`（33 闸 + 33 考）；`bash tools/dev/verify.sh --core-only`（JZCoreKit，新基线 1823 +1 适配器无关）。
- CI：verify-fast（gates/logic/adapters）、ui-targeted（DownloadsUITests 14 条）、fast-ipa（r29）。
- 真机：慢滑录屏（逐帧量测头图宽度/滚动偏移）；导入：打开导入页 → 点选择文件 → 等系统选择器 → 取消（X）→ 截图「已取消选择」→ 再点选择文件 → 选 1 首已入库重复文件 → 进度/「跳过重复 1 首」→ 容器计数不变；选择器未挂上/失败路径由等待态 + 5s 看门狗日志与静态闸覆盖（真机复现偶发，不谎称已验）。

## 5 KB 判定

- 开工查：KB-0034/KB-0026/KB-0012/KB-0001/KB-0016 命中并已读关键节。
- **KB 本轮：待写**（计划：新增 KB-0035「滚动驱动的头部收缩要顺滑：行程要够长 + ease-out + 每帧只重算头部子视图，不是补帧」；追加 KB-0034（T52/T53 口径 + 旧 120pt 线性口径标注被 T52 取代）、KB-0012（T53 导入等待/取消/连续进度 + asCopy 风险再证）、KB-0026（picker 未挂上 5s 等待态与取消反馈））。收尾时以 `kb.py check` 与最终编号回填。
