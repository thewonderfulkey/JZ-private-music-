# v3-M8-15 计划（2026-12-27，第四轮反馈：显示更多 / 弹层不透明 / 搜索封面 / 导入延迟与备份音乐 / 裁判盲区）

> 基线：`fix/m811` @ `f92fe297`（M8-14 已交付；手机已装 r22 = 2.5.11 (14) `52782929`）。
> 来源：老板 2026-12-27 11:07 反馈（4 项 + 裁判 Agent 质疑）；发布群最新录屏 12-27 10:54（208s，`om_x100b7c3390c0c8a4b4fec0f250f7b60`，本地 `.tmp-m815/lark/12-27_105424_2526741011.mov.mov`）。
> 需求：`docs/requirements/2026-12-27-第四轮反馈.md`。

## 0 历史查重（0-B / 0-C 先查再做）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| T40 显示更多重试仍失败、错误被延长 10s | T25（重试 2 次）、T34（10s 恢复窗口）、KB-0024；M8-13 真机单次探测 429 证据 `evidence/v3-M8-13/device/kuwo-artist-music-429-probe.txt` | **旧问题复发**（第三次；前两次都在重试次数/文案时机上打转，没有处理限流根因） | 前两次把“失败后多试几次/晚点显示”当修复；本次视为 workaround 并查限流源头。旧闸（G36 R13/R14/R15 T34）只钉了“最多 3 次、10s 窗口”，没有钉“请求节奏/不连点”。 |
| T41 多歌手弹层完全要不透明 | T27/T35、KB-0028 | 同类变体（口径升级 0.97→1.0） | 只改唯一令牌 `floatingDarkSurface`（全仓库仅 PlayerArtistSheet 使用）与 G36 锚点 |
| T42 搜索有结果无封面 | KB-0008（一套封面引擎）、`GATE-API-INVENTORY.md` §3.1（酷我 MVPIC 约两成缺失）、CHANGELOG v2.4.120（废 wmvpic），无旧卡覆盖“酷我搜索封面字段被丢弃 + 兜底预算” | **新问题**（同类变体：浏览/歌手页无封面旧问题，但搜索行的根因不同） | 真实夹具 `kuwo_search.json` 20 条中 `web_albumpic_short` 9 条非空、`MVPIC` 1 条；`KuwoSearchParser` 固定 `coverURL: nil`；Recorder 兜底 20 次/分、60 次/启动 |
| T43 导入延迟 + 备份全部音乐无法导入 | T31/T36、KB-0026；`evidence/v3-M8-14/device/README.md`（r22 真机菜单路径实测约 2.0s 弹出）；手机 `Documents/诊断/import.log` 11:01–11:04 十次 `picker.presented` 无 `picker.callback` | **旧问题复发**（延迟来自 `waitForTransientOverlaysToDismiss` 的 1.5s 等待）；导入无回调为新现象 | 本次要结构上消除等待（不再等菜单临时窗口）；并真机复现「网易云音乐备份」文件选择/导入失败 |
| T44 裁判 Agent 只找到文档事实错误 | `tools/dev/judge-v3.md`（铁律：不许读源码、只审 manifest）、M8-14 两轮判决（3 项 MUST_FIX 全是文档数字）、KB-0007 | **新问题**（流程机制缺口） | 裁判=证据对账员，不验用户场景；改进：增加“功能裁判”角色 + 撞破式复核 + 判据必须取自用户现象 |

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - 显示更多：`JZCore/Time.swift`、`JZCore/Policies/RetryPolicies.swift`、`JZCore/Policies/DiscoverPolicies.swift`（如有常量）、`JZDomain/Discover/{ArtistDetailModel,DiscoverRepository}.swift`、`JZMusicAdapters/.../Discover/DiscoverAdapters.swift`、`JZMusicAdapters/.../Discover` 中 Kuwo 请求节流、`JZMusicUI/.../Discover/Detail/ArtistDetailScreen.swift`、对应测试；
  - 弹层：`JZUI/DesignTokens.swift`（`floatingDarkSurface`）、`PlayerArtistSheet.swift`；
  - 搜索封面：`JZDomain/Search/Parsing/KuwoSearchParser.swift`、`JZDomain/Search/SearchEngine.swift`（或等价同结果回填点）、`JZCore/Policies/CoverPolicies.swift`（如需）、对应测试；
  - 导入：`JZPlatform/DocumentPickerLive.swift`、`JZMusicUI/.../Download/{DownloadsScreen,LocalLibraryModel,ImportSheet}.swift`、`JZDomain/LocalLibrary/*`（如导入解析）、`JZMusicAdapters/.../Import*`、对应测试；
  - 闸/流程/文档：`tools/gates/g36*`、`tools/dev/judge-v3.md`、`docs/dev/v3-M8-15-plan.md`、`docs/requirements/2026-12-27-第四轮反馈.md`、`CHANGELOG.md`、`docs/knowledge/**`、`evidence/v3-M8-15/**`、`ios-v3/App/Version.xcconfig`。
- **不许动**：旧线 `ios/`；下载状态机/存储格式/用户数据（不恢复/删除 `Download_backup`）；播放/取流/搜索/身份引擎口径；403/429/cancelled 永不自动重试红线（只允许“不把请求打到限流”的结构节流，不允许对 429 重试/换源绕限流）；已删除的导入入口；不得删既有测试标识。

## 2 任务台账（唯一真源）

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T40 | 歌手页显示更多：查清限流根因，结构修复（不靠延长报错） | 进行中 | 待定（见上） | 真机复现 429/限流 → 修复后录屏连点加载；单测+闸 | 节流参数与酷我阈值 |
| T41 | 多歌手选择弹层完全不透明（0.97→1.0） | 进行中 | DesignTokens/PlayerArtistSheet/G36 | 真机截图对比；G36 锚点 | 视觉无需整体重画 |
| T42 | 搜索行缺封面根因（酷我搜索封面字段）并修复 | 进行中 | KuwoSearchParser/SearchEngine/CoverPolicy | 真实夹具断言；真机搜索「镇魂街」逐行看封面 | 其它源/其它页面回归 |
| T43 | 导入本地音乐零延迟 + 网易云备份全部音乐无法导入 | 进行中 | DocumentPickerLive/DownloadsScreen/Import 链 | 真机点击到选择器计时；真机选中备份文件导入结果；import.log | 菜单退场竞态不能回退 |
| T44 | 裁判 Agent 盲区复盘 + 结构改进（功能裁判/撞破式复核） | 进行中 | judge-v3.md、流程文档、KB | 新裁判模板自检；本轮用它审 | 不改产品代码 |
| T45 | M8-15 收尾（CI/IPA/真机证据/独立裁判/KB） | 未开始 | evidence/、CHANGELOG、HANDOFF | 所有必须项 PASS + 裁判 PASS | 工作区未跟踪文件多，禁 `git add -A` |

## 3 验收判据（用户可观察）

1. T40：歌手页点「显示更多」在正常网络下能加载出下一页（连续点也不掉进「点一下重试」）；不再有 10 秒“转圈后才报错”的假等待；真机 + 单测 + 闸。
2. T41：多歌手选择弹层背景完全不透明（背后播放控件不可透见），其余（全宽贴底、顶部圆角、遮罩关闭、标识）保持。
3. T42：搜索「镇魂街」等含酷我结果的长列表里，结果行不再大面积空白封面（酷我自带字段优先、缺失用同一结果集内其它源的同曲封面回填、最后才走有限兜底）。
4. T43：点「导入本地音乐」选择器**立即**弹出（无等待）；在系统选择器里进入网易云音乐备份目录、选「全部音乐」能完成导入或给出明确可理解的失败原因（不能静默无反应）。
5. T44：裁判模板明确“只审证据”的局限，新增功能裁判（可读 diff/代码/真机证据，围绕用户原话找反例），本轮用它复核。

## 4 状态行 / 本轮 KB

- 2026-12-27 11:20：接单；读录屏；历史查重；真机容器只读取证（Discover 缓存 20 首/页、import.log 11:01–11:04 十次选择器无回调）；并行调查 T42/T43/T44。
