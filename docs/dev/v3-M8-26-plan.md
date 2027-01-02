# v3-M8-26 计划（2027-01-02：T123 下载 Tab 打开延迟 — 分页/首屏窗口）

> 状态：进行中（T123）。需求来源：老板 2027-01-02 原话「打开 app 后切到下载 tab 会有明显的延迟，我猜测是因为下载 tab 歌曲太多，因此你是否可以查明原因，如果是的话是否可以用旧版本的方法，一次加载 8 首，划到底部的时候再加载一次」。历史对照：旧线 `ios/JZMusicHelper/Models/DownloadItem.swift` 的 `DownloadListPaging` + `Views/DownloadsTabView.swift`（commit `41b90e20`，v2.4.53，真机 perf 日志已证明同型延迟在「页面插入 + 首屏行构建」）；KB-0018（旧能力未迁移）。

## 0 历史查重（0-B / 0-C）

- KB：`kb.py search 下载 延迟`（39 张，无下载 Tab 首屏分页卡）、`kb.py search 分页`（KB-0013/0023/0018/0026，KB-0018=旧能力未迁移）；KB-0049 只讲启动并发 items 空列表。
- 历史：`CHANGELOG.md:6148–6190 / 6208–6248`、`docs/dev/SESSION-LESSONS.md:470–486` 记录 v2.4.52/53（2026-11-21）老板真机 perf 日志（v2.4.52/230，662 首、245 条失败）：`t0→t1=507/554/573/598/604/813ms`、`maxGap=676–952ms`、`rows=80`、`file=0`、`art=5`；结论：耗时在「页面插入 + 首屏行构建」（80 行 ≈ 7–10ms/行），磁盘/列目录/封面已排除；修法（`41b90e20`）= 首屏 8 行 + 每拍 +4 补到 80 + 「继续加载」+24 + swipe/contextMenu 懒挂载 + 去行级 `.id` + 新 Tab 延迟一拍建页 + 步长 80→24。
- git：`git log --oneline -S "DownloadListPaging" -- ios/JZMusicHelper` 命中 `41b90e20` 等；v3 首次加入 `DownloadsScreen` 是 `22c5d4a8`（2026-12-14，M5 片 2），初版就没有 `visibleLimit`/分页，`git log -S "visibleLimit" -- ios-v3` 为空。
- 归类：**旧问题复发（同型）+ 旧能力未迁移**（v3 重写丢失旧版分页/首屏窗口与懒挂载）。
- 差异：v3 模型全 App 共享、启动任务已 `downloadService.start()` 读全量记录并对账文件（不在切 Tab 时读盘）；`List` 仍是懒容器（不能换 LazyVStack，旧版 v2.4.195 有教训）；v3 每行带 `.contextMenu`/`swipeActions`/显式 `.id`；首访建页在 Tab 动画中；回访经 `RootShellView.syncTabOnReentry` 全量对账 681 个文件。
- 复用旧修复：`DownloadListPaging` 策略（首屏 8 / 补行 4 到 80 / 继续加载 24）+ 懒挂载 + 去 `.id`。

## 1 根因（只读调查 + 旧版实测证据）

1. **主因（最高置信）**：`DownloadsScreen.listContent` 把 `model.sections` 的 681 行一次性交给 `List`（`ForEach(section.items)`，DownloadsScreen.swift:282-307），首帧要建 681 行行描述；每行 `.contextMenu`（:298-300）、`DownloadRow` 内 `swipeActions`（DownloadRow.swift:74-78）、显式 `.id(item.id.rawValue)`（:306）。旧版实测 80 行已要 0.5–0.8s，681 行即秒级。`List` 的 cell body 仍懒执行（`TrackArtwork` 只在可见 cell 触发），但行描述与修饰器在首帧构造，成本仍在。
2. **放大项**：`model.sections` 每次 body 至少求值两次（`isEmpty` 与 `ForEach`），每次 `visibleItems` 过滤 + `groups` 排序（O(n log n)），v3 无缓存；`favorites?.isFavorite` 在 body 读，收藏变化会重算整个列表。
3. **次要/需如实说明**：首次进入 `DownloadsScreen.task` 会再调 `model.refreshFilePresence()`（`DownloadEngine.start()` 启动时已对账过一次；回访由 `RootShellView.syncTabOnReentry` 再对账）；旧版实测 662 次 stat 约 0.3ms，`DownloadFileWriter.exists` 只是 `FileManager.fileExists`（不读内容/不列目录），且不在 MainActor；不能证明是秒级来源，**不作为本轮主修**（若新证据显示占比大再按结构改触发时机/合并，不做特判）。
4. **非当前根因**：`records.load()` 全量 JSON 解码在启动任务里完成（不在切 Tab 时重复）；`enqueue`/`items()` 并发等待整次 start（KB-0049）只影响「启动未完成就早切」的条件性延迟。

## 2 判据（用户可观察）

- R1：681 首下载库，冷启动后首次切到下载 Tab，**首屏只建 8 行**（不把 681 行/全部窗口一次交给 List）；首屏不出现秒级卡顿。
- R2：首屏自动分块补行到 **80 行**（每拍 +4，旧版口径）；列表底部出现「已显示 X / Y 首」+「继续加载 N 首（还有 M 首没显示）」，滑到底（行 onAppear）自动加载下一次或点按钮加载。
- R3：滑到底/点「继续加载」每次 **+24 首**（不超过总数），不重复、不丢行、不闪回顶部。
- R4：进行中组始终全部显示（不占窗口预算）；已完成 → 失败的组序不变；窗口只决定渲染哪些行。
- R5：搜索/筛选变化后窗口重置为首屏 8 并重新补行；「播放全部/随机/点行」队列、编辑全选、定位、删除快照仍用**完整筛选结果**，不因窗口缩水。
- R6：定位当前曲若目标不在窗口内，先扩窗到能包含目标再滚动（不报「不在列表」）。
- R7：左滑/长按菜单只对露过脸的行懒挂载，但已露脸的行左滑（取消/删除/重试）与长按菜单（信息/编辑/对齐）必须可用（旧版 v2.4.73 曾因此回归）。
- R8：既有下载页行为不回归：三组/头图/搜索/多选全选/批量删除/左滑编辑/头部逐帧收缩与回顶/标题栏/空态/导入/点行播放/当前曲定位。

## 3 允许改 / 未动 / 影响面

- 允许改：`ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadPaging.swift`（新增纯策略，唯一分页口径）+ `DownloadQueries.swift`（若需要）；`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`、`DownloadRow.swift`（可选：`showsSwipeActions` 参数）、`DownloadSupportViews.swift`（继续加载行）；`ios-v3/App/DemoDownload.swift`、`AppContainer+Download.swift`（仅 DEBUG+demo 大库夹具 `JZ_DEMO_DOWNLOAD_COUNT`）；`ios-v3/UITests/DownloadsUITests.swift`；`JZCoreKit/Tests/JZCoreTests/`（分页单测）；G36/闸锚点与红例；测试基线；版本/文档/证据/KB。
- 不许动：下载主流程/状态机/记录与文件语义、`DownloadGroup` 展示口径与组序、播放队列/身份/取流/搜索引擎、旧线 `ios/`（只读）、其他页面；不换 `LazyVStack`；不新增第二套排序/分组/计数口径；不改 `ShareCopy.cardHint` 文案（记下轮）。
- 影响面：下载页视图层（窗口渲染 + 懒挂载 + 底部分页行）、`DownloadRow` 一个可选参数（默认 true 保持既有调用方）、DEBUG demo 夹具、UI 用例。

## 4 实现计划

1. `JZCore/DownloadPaging.swift`：`DownloadListPaging`（`firstFrame=8 / fillTarget=80 / fillChunk=4 / pageStep=24`；`page(_:limit:)` 进行中全留 + 其余前 limit；`hasMore`、`nextLimit`、`nextFillLimit`、`shownCount`、`limitRevealing(index:in:)`）；复用 `DownloadListQuery.sortedAll/groups`，不另写分组/排序。
2. `DownloadsScreen`：`@State visibleLimit = firstFrame`；按 `DownloadListPaging.page(sortedVisible, limit:)` 计算窗口行；底部继续加载行（`downloads.paging`/`downloads.loadMore` 标识，onAppear 防重入自动加载 + 按钮）；`onAppear` 分块补行到 fillTarget（`DispatchQueue.main.async` 逐拍，旧版同款；非定时器业务逻辑）；`onChange(of: model.query)` 重置窗口并补行；定位先扩窗再滚动；去行级 `.id` 改用 ForEach identity + `scrollTo(item.id)`；`armedRows` 懒挂载 `.contextMenu` 与 `swipeActions`（onAppear 批量 flush，旧版同款）。
3. DEBUG demo 大库：`JZ_DEMO_DOWNLOAD_COUNT=681` 生成 681 条已完成记录（只 DEBUG+demo）；UI 用例测首屏窗口/继续加载/搜索/全选/定位/头部；同时记录点 Tab→首行出现的耗时打印到日志（前后对比用）。
4. 单测：JZCore `DownloadPagingTests`（首屏 8、进行中全留、组序、+24 不越界、搜索后总数/重置、revealLimit、窗口不改变播放/全选范围）；如可行测 `DownloadEngine.start`/`refreshFilePresence` 681 条的 exists 次数（语义不变）。
5. 闸：G36 加锚点（策略常量只一份在 JZCore、DownloadsScreen 不得回退 `ForEach(model.sections)` 全量、必须使用 `DownloadListPaging`、继续加载行与懒挂载存在）+ 红例；更新测试基线。
6. 验证：WSL swift test（JZCoreKit）、`python tools/gates/run_all.py`、`kb.py check`；CI verify-fast / ui-targeted（DownloadsUITests + 新用例）/ fast-ipa（新版本 r72 = 2.5.28 (35)）；证据 `evidence/v3-M8-26/`；双裁判 PASS；Release v2.5.28。

## 5 KB 本轮（计划）

- 新增 KB（下载 Tab 首屏分页/旧能力未迁移：现象、取证（旧版 perf 日志 + v3 代码位置）、根因、有效解法（首屏 8/补行 4→80/+24/懒挂载/去 `.id`）、防再犯（G36 锚点 + 单测 + UI 681 夹具）），并关联 KB-0018。

## 6 待确认 / 风险

- **分页口径**（已向老板提问，等待回答）：旧版实际是「首屏 8 → 自动按块补到 80 → 滑到底 +24」；老板原话是「一次加载 8 首，划到底部再加载一次」。当前按旧版口径实现（推荐），若老板选字面口径只需把 `fillTarget=8`、`pageStep=8`（参数化，不改结构）。
- 681 行行描述成本在模拟器/真机上的实际占比需 UI 用例耗时对比；若实测显示 `refreshFilePresence` 或首访建页动画占大头，则分页不写「已根治」，按 §1-3 的结构改法继续。
- 懒挂载若造成左滑/长按回归（旧版 v2.4.73 教训），必须补 UI 用例并修好，不放行。
