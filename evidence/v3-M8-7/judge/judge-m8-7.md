# v3-M8-7 独立裁判结论（2026-12-23，第二轮复核）

> 审查对象：分支 `v3/m5-library`，HEAD `27a17d54`（首轮审查 head `b4a65954`）。提交链：`ebf8898a`（主体）→ `cd641e66`（审查修复）→ `be7fa76` → `7077766` → `a830952` → `2ee549b0` → `b4a65954` → **`27a17d54`（M1/M2 闭合，仅关注释/文档/证据/G33 说明 + gates 自检）**。
> 本轮复核方式：只读仓库/证据/CI API + 本机只读复跑（gates、WSL swift test）+ 新证据截图逐张查看/哈希核对。未操作手机，未改源码/测试/数据。
> 复核时点：2026-12-23 06:08–06:15（Asia/Shanghai）。首轮报告见本文件 git 历史（`27a17d54` 之前版本）。

---

## §0 结论

**条件 PASS（非最终 PASS，暂不可交付）。**

- 首轮两项 MUST_FIX（M1 证据索引/口径不实；M2 `asCopy:true` 半恢复导致注释与 G33 R4 契约矛盾）已在 **`27a17d54`** 闭合，且产品行为未变（`ios-v3` 改动 49 行**全部是注释**，非注释改动 0 行）；本轮**无新 MUST_FIX**。
- 本地复核：`python tools/gates/run_all.py` **29 道闸 + 29 场考试全 PASS**（复核期间，119.8s）；WSL `verify.sh --logic-only` **1688/0**（基线 1688，日志时间 06:13:07）+ **适配器 14/0**。
- **仍未闭合的只有 CI 与最终包**：新主工作流 **run #125**（head `27a17d5`，macos-15-intel）写报告时 **in_progress**（gates/logic 06:12 开始；simulator/ipa 未开始）。#124（b4a6595）已被取消、未四绿；fast #8（b4a6595）已成功产出 IPA，但不是主工作流最终包。
- 按请求口径：C1（#125 四绿）/C2（最终 IPA）闭合前不写 PASS；C3/C4 本轮已闭合。

---

## §1 MUST_FIX

### 本轮 MUST_FIX：无

首轮 M1/M2 的闭合核验如下。

### M1（证据诚实性）——已闭合（`27a17d54`）

| 首轮问题 | 复核结果 |
|---|---|
| `t6_search_focused.png`/`t6_search_y.png` 与 `t6_downloads_top.png` 逐字节相同，却声称“键盘弹起/页头折叠/结果可见” | 已删除三张重复/无效图（含 `t6_search_before.png`）；新增 `t6_search_focus_r5.png`（421,647 B，SHA-256 `E30182F620B7…`）与 `t6_search_y_r5.png`（429,958 B，`0945B926B3CE…`）。我逐张查看：**04:41**，第一张键盘弹起、96 卡/摘要/歌手条已折叠、列表行顶到搜索框下；第二张输入 `y` 后结果 **星晴 / STAY (Explicit)** 可见。两张与旧图、互相之间均不同哈希。**搜索聚焦折叠页头现为 r5 真实证据**（r7 的离页弃焦点仍按未验处理） |
| README §13.4 称 I10 在 r7 复验（实际 05:13 录于 r5）；请求 §3 称 I11 在 r7（实际 05:02） | README §0/§13.4、checklist、FR-TRACE、evidence README 全部改为真实分工：**r5** = I2-Bili、I3、I5、I6 结构/搜索聚焦折叠、I7、I8、I9、I10、I11；**r7** = I1、I2 收藏行、I4、I6 的 680 首与文案。与截图时钟（04:40–05:13 / 05:25–05:32）一致 |
| 引用了不存在的 `focus_before_tab.png`、`row_switch_rec.png`、`next_switched_rec.png` | `focus_before_tab.png` 改引 `t6_downloads_680.png`（内容相同）；补齐 `t10_switch/row_switch_rec.png`（4,156,651 B，05:12，播放器「星晴 0:04」）与 `next_switched_rec.png`（516,105 B，05:12，下载列表 + 迷你条仍为「来自天堂的魔鬼」） |
| baseline「先复制 ~7GB 后被系统收起」写成事实 | 已改为**推断（非日志事实）**：日志只能证明 presented→dismissed/cancelled 无 callback，无字节数、无法区分系统收起与交互关闭 |
| FR-TRACE M8-7 证据列「（待）」与状态列「通过」矛盾；审查修复整行标「真机通过」 | 证据列逐行写 r5/r7（无「待」）；审查修复行改为「部分真机通过（I6 搜索折叠 r5、I8、I9、I10；次按钮外观、FilterPill 44pt、离页弃焦点未单独真机复测；UI 用例待 CI）」 |
| `post-install/counts.json` 无版本字段却用来证版本 | 新增 `post-install/version.txt`（2.5.4 / build 6），README 改为 counts + version.txt + 安装日志共同证明 |
| `test_baseline.txt:44` 1685、workflow 注释 149 | 已改 1688、已加「M8-7 新增 1 条（共 150）」；`FR-TRACE:765`「App 内认领 5000」改为「不设上限（M8-7）」 |

> 残留小疵（不影响结论）：`post-install/version.txt` 把安装时间写成 `2026-12-23T05:24Z`，实际安装日志是 05:24 **本地**（=21:24Z）；`next_switched_rec.png` 实际是切换前列表画面（切换后画面在 `row_switch_rec.png`），文件名略误导；`docs/ios/SIMULATOR-VERIFY-MATRIX.md:184` 仍写「App 内认领 5000」（另一份历史文档，未在 M1 清单内）。建议下次顺手改，不阻塞。

### M2（结构与边界：`asCopy:true` 口径）——已闭合（`27a17d54`）

| 首轮问题 | 复核结果 |
|---|---|
| 6 处注释仍写 `asCopy:false`（LocalImportModels/LocalLibrary/LocalLibraryModels/LocalLibraryLive/LocalLibraryModel/ImportSheet） | 全部改为 `asCopy:true` 真实语义：选择器返回系统临时副本 → 库外逐首暂存；App 内只走「App 内已有音乐」就地入口；`performPickedImport` 的库内分支标注为**防御性保留**（`ImportEngine.swift` / `+FileProcessing.swift` 同步） |
| `LocalLibraryLive.acquire` 与 M8-6 语义不一致、G33 R4 却禁 `moveItem` | 选方案 A（不改行为）：注释与需求单 §1.2 明确「只复制不 move、不依赖临时副本生命周期」，`acquire` 的无预算/无上限、逐首 copy 成为**显式契约**；G33 R4 docstring 与两条 message 改为 `asCopy:true` 理由（`tools/gates/g33_alignment_contracts.py:33-37, 345-354`），断言保持不变（`asCopy: true`、`copyItem`、禁 `moveItem`） |
| 代码是否有行为变化 | **没有**。`git diff b4a6595..27a17d5 -- ios-v3` 共 49 行改动，**非注释行 0 行**（已逐行过滤核对）；`DocumentPickerLive`/`Playback*`/`ImportEngine` 逻辑未动 |
| 一致性 | 代码中仅剩 2 处 `asCopy:false` 字样：`DocumentPickerLive.swift:13` 与 `ImportSheet.swift:9`，均为「asCopy:false 真机 didPick 不回调」的**历史事实说明**，与最终 `asCopy:true` 不矛盾 |

> 仍需注意的残留风险（非 MUST_FIX，已写进需求单交付说明）：选方案 A 后，系统选择器若被用来选很大一批库外文件，没有 M8-6 的 40s 预算/连续缺失熔断，且会「系统临时副本 + 再复制一份」；这是已记录的契约取舍，不是未说明的回归。若后续想恢复 M8-6 的预算/熔断，需改闸并补真机小批证据。

### 非 MUST_FIX（建议 / 需老板知情）

- **S1（#1 产品口径）**：「App 内 688 全选 + 记录系统限制」**诚实且可交付**（App 内 481 导入/207 重复/0 失败有日志+截图+计数；Files 887 在 asCopy true/false 下均无 didPick 有日志）。但需求单 §1.2 已新增「交付说明必须写明 #1 路径变更」——**这条必须在最终交付时照做**；橙色「选择文件」仍可选到 App 内 887 首并复现系统限制（后续可评估弱化/隐藏，本轮不做）。
- **S2（额外修的两项）**：「离页弃搜索焦点」r7 未完整复测（已如实标注，不在 11 条内）；「搜索聚焦折叠页头」现由 r5 新证据支撑。
- **S3（残留数字/命名）**：见 M1 末尾的小疵（version.txt 时区标注、`next_switched_rec` 命名、`SIMULATOR-VERIFY-MATRIX.md:184` 5000）。
- **S4（I10 音频）**：系统录屏+麦克风外录无内部音轨（已写明）；0.65s 静音段我已用 WAV 独立复算成立。

---

## §2 逐项核对表（第二轮）

| # | 实现（代码） | 真机证据（r5/r7） | 判定 | 备注 |
|---|---|---|---|---|
| 1 | ImportEngine 统一 `runBatch`（无 200/5000 上限）+ `DocumentPickerLive asCopy:true` + ImportSheet 文案 | r7：App 内 688 全选（95/688→导入 481/重复 207/0 失败/0 溢出，21:25:19Z）；Downloads 199→680；选择器选 1 首 `callback 1 → external=1 → dup=1`（21:28:50Z） | ✅（App 内路径）；Files 887 = 已定性限制 | 产品口径变更已写入需求 §1.2，需在交付说明告知老板 |
| 2 | `JZRowShell` 唯一整行亮带；R10 白名单 3 + 逃逸 5 | r7 收藏行 120/240ms（05:32）；r5 B 站期数行（05:02） | ✅ | 证据分工已更正 |
| 3 | 联想 `.scale(0.94, anchor:.top)`；Reduce Motion 只淡入 | r5（04:58，过渡帧贴搜索框下沿） | ✅ | r5 |
| 4 | 删除 resolvingRow 迷你 `ProgressView` | r7（05:31，中央菊花、进度条下无 mini） | ✅ | r7 |
| 5 | 三榜删行间 Divider、行改 `JZRowShell` | r5（04:58，无横线） | ✅ | r5 |
| 6 | 大标题折叠 + List 首行页头 + 搜索抽屉 + 工具栏入口 | r5：top/scrolled1/2（04:40）+ **search focus（04:41，键盘弹起、页头折叠）** + 输入 y 结果（04:41）；r7：680 首/文案（05:29） | ✅ | 首轮缺口已补齐（r5 真实截图） |
| 7 | 文字分段 tab + 排序胶囊 + 方向滑 | r5（04:59 + transition 帧/视频） | ✅ | r5 |
| 8 | seek 令牌/串行/最新覆盖 + tick 容差 | r5（05:04，2:28→2:30→2:32 续播） | ✅ | r5 |
| 9 | 歌词空白回封面 + 滚动聚焦/时间 + 两步 seek | r5（05:04–05:07，t9d 三连图 + 录屏） | ✅ | r5 |
| 10 | `start()` 先 pause 再 resolve；heartbeat next 先 pause | r5（05:12–05:13，WAV：52.95–53.55s 静音→53.60s 新歌；`row_switch_rec.png` 星晴 0:04） | ✅ | 首轮 r7 高报已更正为 r5 |
| 11 | B 站去「往期」，期数 pill 打开 sheet | r5（05:02，无往期 + 期数 sheet） | ✅ | 首轮 r7 说法已更正为 r5 |

**未验/限制（现状）**：
- 系统 Files 选择器 887 全选仍不可用（iOS 限制；asCopy true/false 均无 didPick），App 内 887 首走 App 内列表——如实。
- 离页弃搜索焦点未在 r7 完整复测——如实（不属 11 条）。
- 未逐项重跑 M8-6 全量回归矩阵——如实。
- UI 用例（共 150 条）需 CI simulator 证明——待 #125。
- 测试数据保留（481 首入库、Photos 留录屏、录屏控制已移除、全能签保持开启）——如实。

---

## §3 证据/数字核对

### 提交与代码边界
- 分支 `v3/m5-library`，HEAD `27a17d54db8484ed7c3cc9c4f598693e2ab8790b`；`a830952..b4a65954` 仅 `PlaybackEngineTests` +2 行；`b4a65954..27a17d54` 的 `ios-v3` 49 行全部为注释（非注释 0 行）→ **产品代码仍等价 `a830952`**。
- `ios/` 旧线自 `c17c8602` 起 0 改动；`ios-v3` 无新增生产文件（无新模块）。
- 版本 `ios-v3/App/Version.xcconfig`：2.5.4 / build 6。

### 包与 audit
- r7 IPA：6,649,713 B，SHA-256 `c0b7b0d087667f9278429e5b24233c84155e56d7075b4e78fdde80cfd7734f79`（我复算，与 `ipa-audit-a830952.json` 一致；audit ok，16 项）。
- r5 IPA 仅 audit：6,647,065 B，`779c3cf7…`。
- 注意：两者来自 fast workflow；**最终包以主工作流 #125 产物为准**。

### 本地判据（第二轮，我独立跑的）
- `python tools/gates/run_all.py` → **29 + 29 全 PASS**（复核期间，119.8s）。
- `wsl -d Ubuntu bash tools/dev/verify.sh --logic-only` → **Executed 1688 tests, with 0 failures**（日志时间 06:13:07，基线 1688）；**适配器 14/0**；适配器假绿自检通过。
- UI 用例函数数 **150**（workflow 注释已补「共 150」）。

### 证据数字（与首轮一致，复核通过）
- pre：199 已认领 / 887 文件 / 688 未认领；import.done `imported=481 dup=207 fail=0 cancelled=false missed=0 overflow=0`（21:25:19Z）；post：680/887/207；选择器 r7：`callback 1 → classify external=1 → imported=0 dup=1`。
- I10 WAV 复算（44.1kHz 单声道 15.000s，50ms 窗）：片段 5.90s 仍 0.26–0.31；5.95–6.55s 为 0.0044–0.0051；6.60s 起 0.02–0.04 → 与原视频 52.90s / 52.95–53.55s / 53.60s 吻合。
- 新增证据哈希：`t6_search_focus_r5.png` 421,647 B `E30182F620B7…`；`t6_search_y_r5.png` 429,958 B `0945B926B3CE…`；`row_switch_rec.png` 4,156,651 B `9485677A75C7…`；`next_switched_rec.png` 516,105 B `A78759D4B3E0…`。
- 证据引用完整性：README/checklist 中仅剩少量缩写/历史说明性引用（`shots/launch.png` 为 checklist §0 的通用占位；`t6_downloads_top/scrolled1/2.png` 为缩写；`t6_search_focused/y.png` 仅出现在“已删除”说明中），无缺失证据文件。

### CI（GitHub API，2026-12-23 06:14 CST）
- **run #124**（b4a6595）：**cancelled**（未四绿）。
- **run #125**（id 51182438298，head `27a17d5`）：**in_progress**；gates（22:12:19Z 起）、logic（22:12:18Z 起）进行中；simulator/ipa 未开始。
- **fast run #8**（b4a6595）：success（有 artifact，但不是主工作流最终包）；**fast run #9**（27a17d5）in_progress。
- 工作流仍仅 runner 标签（macos-15-intel）+ timeout（logic 60 / simulator 240 / ipa 60）+ 注释；构建/测试步骤未变 → CI 基础设施变更，不影响交付口径。

---

## §4 条件闭合记录

| 项 | 内容 | 状态 |
|---|---|---|
| C1 | 主工作流 **#125**（head `27a17d5`）四 job 全绿：gates / logic（1688/0 + 适配器 14/0）/ simulator（150 UI 用例 0 失败 0 skip）/ ipa | **待**（写报告时 gates+logic 进行中） |
| C2 | **最终 IPA**（主工作流 #125 产物）：v2.5.4 build 6，audit ok，sha256/字节数记录并入库/发群 | **待** |
| C3 | M1 证据索引/口径更正 | **已闭合（27a17d5）**——见 §1 M1 |
| C4 | M2 `asCopy:true` 注释/G33 R4 口径统一（无行为变更，gates+swift test 复跑） | **已闭合（27a17d5）**——见 §1 M2 |
| C5 | 交付说明向老板明确 #1 路径变更 + 未验项（离页弃焦点、M8-6 全量回归；搜索聚焦折叠已由 r5 证据支撑） | **待（最终交付时）** |
| C6 | 若主工作流容量仍不可用而改用 fast 包：需书面记录决策、等价性（产品代码 = a830952）与 sha256，并取得明确接受；不得默认替代 | **待（仅 C1 做不到时）** |

> 闭合预期：C1/C2 等 #125 自然完成（simulator 走 macos-15-intel、上限 240min）；C5 随最终交付说明完成。C1–C5 全部闭合后本轮转 **PASS**。

---

## §5 独立性声明

- 本裁判未参与本轮实现；两轮审查期间未修改任何源码/测试/数据，未操作手机；唯一写入文件为本文件。
- 本轮结论基于 `27a17d5` 的代码/文档/证据、新证据截图逐张查看与哈希、本机只读复跑、GitHub API 只读查询。CI #125 未完成，因此仍为**条件 PASS**。
