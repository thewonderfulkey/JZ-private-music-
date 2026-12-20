# v3-UI 阶段 2 · 证据索引（进行中；2026-12-20 21:32 建）

> 状态：**阶段 2 进行中，未交付**。本索引只写「已落码 / 已推 / 已跑 CI / 未验」；在「全量 UI 0 failed / 0 skipped + 证据归档 + 独立裁判 PASS」之前，不写「通过 / 已交付」。
> 计划：[`docs/dev/v3-UI-phase2-plan.md`](../../docs/dev/v3-UI-phase2-plan.md)；阶段 1 证据：[`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`](../v3-UI-S1/S1-EVIDENCE-INDEX.md)；老板指南：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)。

## 1 分支与提交

- 分支：`v3/m5-library`（`v3/ui-stage2` 已并入：merge `8cf3a0c5`）。
- **已推**（远端 `origin/v3/m5-library` = `77d15672`，2026-12-20 21:36 推）：

| 提交 | 内容 | CI 结果 |
|---|---|---|
| `01ee6c48` / `6fb6ae85` / `cec84bf9` | P6 点行/播放全部自动开页（随机不开；识曲无例外）；R4 下载行整行命中区；R5 跨行连点只留最后一次；R6 调参恢复默认按当前块；R11 清理 | run89（`cec84bf9`）：**122 过 / 2 败**（B 站第 5 行——分支没有小步拖动修法；R4 新用例断言写「已完成」，实际文案 `FailureCopy.downloadDone`「下载完成」） |
| `fd08dc15` / `d6db7314` / `18151617` / `d7fe07aa` | 收藏页 U51 大标题「我的收藏」+ 96 渐变头图；下载页 U55 96 头图 + 摘要（曲数·时长·体积，`DownloadListQuery.completedSeconds` + 单测）+ 歌手胶囊条；头图按钮 `.jzPress`；B 站第 5 行小步拖动 `revealBySmallDrag` | 合并进 `8cf3a0c5`（run90 被 run91 取消） |
| `8cf3a0c5` | merge `v3/ui-stage2` → `v3/m5-library`（3 个文档冲突已按两边最新内容解决） | run90 取消 |
| `4905f2fc` / `c6d88bbb` | U62 识曲四拍触觉（model→stage 同步）/ 结果卡入场 0.42/0.86 / 舞台图标 replace+stagePop；下载开始触觉；P7 双击歌词空白/加载空态/黑底回封面 + 用例 | run91（`d3d23e85`）：gates ✅ logic ✅ **ipa 编译失败**——`DiscoverListScaffold.swift:276 cannot find 'locateNotice' in scope`（删状态漏了一处赋值）；simulator 被 run92 取消 |
| `d3d23e85` | R4 用例文案改「下载完成」+ 上两行合批 | 同 run91 |
| `b5f9b4c3` | 修 `locateNotice` 残留 + **搜索页 U32/U34/U36/U37** + **U19/U53**（`JZToast`、`JZListLocator`、`ListLocate` 引擎、收藏/发现/搜索定位）+ U70/U68 危险色与遮罩 | run92：gates ✅ logic ✅ ipa ✅；**simulator 未跑完就被 run93 取消**（同分支推送）→ 无 UI 结论 |
| `77d15672`（+ 本表其余本地笔） | 搜索联想条数去重、队列弹层 detent、助眠触觉/按压/切换动画、最近行心形、设置清空系统 `.alert`（用例重写）、识曲结果卡对齐、S2 索引、文档 | **run93 pending**（21:36 推；run92 由并发取消） |

- **随 `77d15672` 一起推送**（2026-12-20 21:36；run93 验证中，推前闸 28+28 绿）：

| 提交 | 内容 |
|---|---|
| `c5980505` | 搜索联想条数复用 `SearchPagingPolicy.suggestionLimit`（删掉页面里重复的 8） |
| (recog-card) | U61 识曲结果卡对齐（64 封面/行内播放键/17 标题）——随本索引更新提交 |
| `84fa575f` | U47/U68 队列弹层 `.medium/.large` + 拖动条 + 纸底（旧版 `PlayerQueueSheet` 同款） |
| `f40f2c1c` | U64 助眠触觉 11 处（定时/关定时、整类下载/清缓存、应用/删组合、开层/关层、重置混音、保存组合） |
| `2507a1a7` | U29 最近播放行心形常显（`FavoriteModel` 同源）+ 用例 `testRecentRowHeartsShowFavoriteState` |
| `da988431` | U63/U64 助眠 14 处 `.plain`→`.jzPress`；分类条/网格 `stateAnimation` 过渡（Reduce Motion 直切） |
| `57be08a4` | U70 清空二次确认改系统 `.alert`（删 `SettingsConfirmOverlay`；`SettingsUITests` 4 组 + `RecognizeUITests` 1 组重写；`settings.confirm*` 标识删除） |
| `c4763aeb` / `dc12a403` / `315bb2bd` / `25a28ce5` | 文档（计划状态行 / FR-TRACE 回填） |

## 2 阶段 2 逐项落地（诚实口径：已落码 ≠ 已验）

| U 项 | 状态 |
|---|---|
| U19 Toast | **部分**：`JZToast` 组件 + 定位失败 Toast 1.8s（收藏/发现列表/搜索）；收藏 2.4s、发现 flash 1.4s、其它 Toast 来源未接 |
| U29 最近心形常显 | 本地已落（`2507a1a7`，待 run93） |
| U32–U34 / U36–U37 搜索 | 本地已落（随 `b5f9b4c3` 已进 run92）：U33 徽章（数据缺）不做；U37 历史「流式胶囊」仍是自适应网格 |
| U47 队列弹层 | 队列 detent 本地已落（`84fa575f`）；**下载面板开始下载后 1.8s 自动收起已落本地（`624a1c1f`，旧版 DownloadSheet 同款；失败/待确认/选档不动）**；更多=系统 Menu、音源 sheet 未做 |
| U51–U53 收藏/最近 | U51 头图 + U53 定位（高亮/滑行/VoiceOver/Toast）已落；**U52 滚动位置记忆未做** |
| U55–U60 下载 | U55 头图/摘要/歌手胶囊已落；U56 质量行/文件状态点、U57–U60 视觉未做 |
| U61–U62 识曲 | U62 触觉/入场/图标 replace 本地已落（`4905f2fc`）；**U61 部分本地已落：结果卡 64 封面 + 行内 32pt play.circle（44 命中区）+ 17 semibold 标题（`Typography.cardPlaySymbol`）**；标题 34 已在下页；历史/其它版本/「第一次用？」视觉未复核 |
| U63–U64 助眠 | 触觉/按压/分类过渡已落（本地）；视觉细节复核未做 |
| U65–U67 设置/关于 | 大标题/卡片/危险红/系统 `.alert` 已落（`57be08a4` 本地）；关于/诊断其它视觉未复核 |
| U68 弹层统一 | 遮罩 0.45 已落（设置/下载确认/下载面板）；sheet detent 只做了队列；圆角/纸底/更多=Menu 未做 |
| U70 危险动作 | 危险色 + 系统确认已落；**剩余危险确认**：下载删确认（自绘）、最近清空（系统 alert 已有）、侧栏/其它删除入口未统一核对 |
| U71 文案 | 保持 v3 文案 |
| U12/U18 无障碍/Reduce Motion | 新增代码已 gate Reduce Motion（识曲/P7/定位/助眠）；**全量走查 + AX5 大字 + 44pt 未做** |
| P6/P7/P12 | P6 已落；P7 本地已落；P12 余项：收藏滚动记忆、其它列表定位/Toast、Tab 保活（U21）未做 |
| U21 Tab 保活 | **未做**（风险最高：现有用例断言「非当前 Tab 的 screen.* 不存在」） |
| U25–U28 / U31 发现页 | **部分（本地未推，`5280870e`）**：U24 搜索胶囊右侧「四家一起找」（`DiscoverCopy.searchCapsuleHint`）；U28 失败三角 `Palette.warning`（橙）；U27 定位高亮/滑行已随 `ListLocate` 落到发现列表。**未做**：U25 热歌/B 站 3 行分页 + 圆点（测试现断言首页 21 行存在，要改用例）、U26 榜单 96 品牌标、U28 其余空/骨架视觉、U31 模块顺序不改 |
| 调参定稿 / 正式包 | **未做**：老板 `ui-tuning.json` 未到；`JZ_UI_TUNING` 隔离与 R7 正式包隔离待做；最终证据 `evidence/v3-UI-S2/` 待补 CI 四绿 + 截图 + 真机 + 裁判 |

## 3 未验 / 风险（本索引随每轮更新）

1. **run92 未出结果**：它验证 `b5f9b4c3`（搜索页新头、Toast/定位、危险色）。它的 simulator 是这些代码的首次 UI 验证；此前 run91 因编译错没有 UI 结果。
2. **本地 6 个代码提交 + 4 个文档提交未进 CI**：`c5980505` `84fa575f` `f40f2c1c` `2507a1a7` `da988431` `57be08a4`（+ docs）。其中系统 `.alert` 确认改了 25 行 UI 用例断言，队列 detent 可能影响 Heartbeat 用例点击，最近行心形可能影响 `recent.row` 断言，助眠 `.jzPress` 可能影响 Sleep 用例的即时点击。
3. **真机 0 验**：阶段 2 所有视觉/触觉/手势都只有代码 + 闸 + CI 模拟器（待）；真机触觉/亮带/双击/下滑/调参 JSON 落盘仍未验。
4. **独立裁判**：阶段 2 尚无独立裁判；阶段 1 裁判（`evidence/v3-UI-S1/judge-stage1.md`，19:07）是「有条件可交付」，条件（run86 0/0）未满足。
5. **旧 run86 simulator 产物仍未抓到**：GitHub artifact 直连两次被网络重置；只有 job 控制台（119 started / 117 passed / 2 failed、`launch/splash.png` + `tuning/{cover,lyrics,chrome}.png` 文件名）。抓全前不写「截图已归档」。
