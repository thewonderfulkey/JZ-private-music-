# v3-M8-7 独立裁判结论（2026-12-23）

> 审查对象：分支 `v3/m5-library`，HEAD `b4a65954`；主体 `ebf8898a` + `cd641e66` + `be7fa76` + `7077766` + `a830952` + `2ee549b0` + `b4a65954`（`a830952..b4a65954` 只改了 1 个测试文件 2 行，产品代码等价 `a830952`）。
> 审查方式：只读仓库文件 + 本机只读验证（gates、WSL swift test、WAV RMS 复算、截图/哈希核对）+ GitHub Actions API（run #124 / fast run #8）。未操作手机，未改任何源码/测试/数据。
> 审查时点：2026-12-23 05:45–05:56（Asia/Shanghai）。

---

## §0 结论

**条件 PASS（非最终 PASS，暂不可交付）。**

11 条反馈均有实现且真机证据总体成立（#6 的「搜索框聚焦折叠页头」子项除外）；本地判据经独立复跑全绿（gates 29 道 + 29 考；WSL `swift test` 1688/0、基线 1688；适配器 14/0）；`a830952` 之后产品代码未变。但本轮仍有 **2 项 MUST_FIX**（M1 证据索引/真机口径有不实之处；M2 `asCopy:true` 只恢复了选择器标志，注释与 G33 R4 契约仍按 `asCopy:false` 写，和 `/asCopy:true` 实际实现自相矛盾）未闭合，且 **CI #124 未完成**（gates 已绿，logic 进行中，simulator/ipa 未开始），**最终 IPA 尚未产出**。按请求 §5「未闭合项不得写 PASS」，先给条件 PASS；§4 闭合后转 PASS。

---

## §1 MUST_FIX

### M1（证据诚实性）`device/README.md` 与 checklist 把未拍到的行为写成已验；r5/r7 分工被夸大

**证据位置与事实：**

1. `evidence/v3-M8-7/device/README.md:57` 写：
   > `t6_search/t6_search_focused.png` / `t6_search_y.png`（r5）：点搜索框键盘弹起、首行页头折叠、结果（星晴/STAY）可见。
   
   但这两张图与 `t6_downloads/t6_downloads_top.png` **逐字节相同**（三者 SHA-256 均为 `FF67F64494C466739DE5644997BE91721ACBE9AC87BEE2B7012D615B23665AEE`）。图上是 04:40、199 首、**未弹键盘、未进搜索、无结果行**的下载页首屏。`docs/dev/v3-M8-7-device-checklist.md:48` 的 I6「搜索抽屉折叠页头（`t6_downloads/`、`t6_search/`）」同样没有对应证据。
   结论：`cd641e66` 加的「搜索框聚焦折叠页头」在 r5/r7 均**没有真机证据**，属于把未验写成已验。

2. `device/README.md:104`（§13.4）写「r7 上复验/补拍了 I1、I2 收藏行、I4、**I10** 和 I6 文案」。但 I10 的录屏 `t10_switch/audio_analysis.txt:2` 自述 `creation_time 2026-12-22T21:13:17Z`、操作约 05:12:48；r7 安装时间是 **05:24:13**（`device/install/qn-pipeline-a830952.log`，r5 为 04:39:29，见 `qn-pipeline.log`）。I10 是 **r5 证据**，不是 r7 复验。请求 §3 还写了 I11 在 r7 复验，但 `t11_bili/*` 截图时钟为 **05:02**（r5），同样不是 r7。

3. 证据索引引用了不存在的文件：`device/README.md:23` 的 `focus_before_tab.png`、`:84` 的 `row_switch_rec.png` / `next_switched_rec.png` 在 `evidence/v3-M8-7/device/` 内均找不到（内容分别可由 `t6_downloads_680.png`、I10 音频分析支撑，但引用本身不成立）。

4. `device/README.md:27` 写 baseline「先复制 ~7GB 后被系统收起且无 didPick」。`baseline/import.log` 只能证明 `picker.presented 17:34:29Z → picker.dismissed 17:38:14Z / cancelled`；日志里没有复制字节数，也没有区分「系统收起」与「用户下滑关闭」（`picker.dismissed` 来自 `presentationControllerDidDismiss`，它只对应交互式关闭）。「~7GB / 系统收起」是推断，不能当已观测写。

5. `docs/requirements/FR-TRACE.md:782-791` 的 M8-7 表「证据」列仍写「真机 I2/I3…（待）」，同表「状态」列却写「真机通过」；`:792` 把含「下载搜索聚焦折叠页头」的审查修复整行标成「真机通过」。`device/README.md:14` 表把「r7 安装后 版本 2.5.4 build 6」归到 `post-install/counts.json`，但该 JSON 里没有版本字段（版本只能由安装日志/audit 证明）。

**为什么必须**：本轮交付门就是「真机逐条通过 + 独立裁判 PASS」。请求明确要求核对 r5/r7 区分、系统选择器 887 限制、离页焦点未复测、I3/I5–I9 来自 r5 等是否诚实。现在证据索引里有**逐字节重复的假截图引用**和对 r7 复验范围的高报，不能带着这份索引判 PASS。

**最小闭合方式（不改产品代码）**：
- 更正 `device/README.md` §6、§13，`docs/dev/v3-M8-7-device-checklist.md` I6、I10/I11 行，`docs/requirements/FR-TRACE.md` M8-7 表（证据列去「待」、状态列如实；审查修复行拆分已验/未验）：把「搜索框聚焦折叠页头」标为**未验**（或删掉该子项宣称），删掉/替换缺失文件引用，`t6_search_focused.png`/`t6_search_y.png` 注明是重复截屏、不可作为 I6 搜索证据；r5/r7 分工改为「r7 只复验 I1、I2 收藏行、I4、I6-680 文案；I3/I5/I6-搜索/I7/I8/I9/I10/I11 与 I2-Bili 取自 r5」；baseline 的「~7GB/系统收起」标注为**推断**。
- 若要保留「搜索聚焦折叠页头」的已验结论，需在 r7 上补拍真实截图（键盘弹起、页头折叠、结果可见），或由 CI simulator 的 UI 用例证明（当前 `DownloadsUITests` 没有这条断言）。补证前一律按未验交付说明。

### M2（结构与边界）`asCopy:true` 只改了 DocumentPickerLive，注释/暂存逻辑/G33 R4 仍按 `asCopy:false` 写

**证据位置与事实：**

1. `DocumentPickerLive.swift:40-41` 已恢复 `asCopy: true`，`:13-17` 注释与证据一致（asCopy:false 选 1/3/887 不回调）。这点没问题。
2. 但本轮的 6 处产品注释仍写 `asCopy:false` 语义（均为本轮 `ebf8898a` 改成、`7077766` 未回改）：
   - `ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/LocalLibraryLive.swift:7-10`（「`asCopy:false` 的 security-scoped URL」「选择器不再让系统整批复制，没有临时副本过期问题」）、`:135`、`:178`（「选择器 asCopy:false 返回的是用户源文件」）；
   - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/LocalImportModels.swift:25`；
   - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/LocalLibrary.swift:82-83`；
   - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/LocalLibrary/LocalLibraryModels.swift:331`；
   - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/LocalLibraryModel.swift:82-84`；
   - `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/ImportSheet.swift:10`（还写「库目录内就地认领」作为 picker 结果路径）。
3. `LocalLibraryLive.acquire` 已不再实现 M8-6 验证过的选择器临时副本处理：删掉了 `isPickerStagingFile` → `moveItem` 路径、40s 抓取预算、连续 5 个 ENOENT 熔断；现在一律 `copyItem`、无时间/数量上限（`LocalLibraryLive.swift:104-201`）。而 `asCopy:true` 下选择器返回的是**系统自己复制到 tmp 的临时副本**（`LocalLibraryLive` 注释本身也承认 M8-6 是这么用的），不是用户源文件。
4. `tools/gates/g33_alignment_contracts.py:37,349-352` 的 R4 现在强制 `copyItem(at: url` 且**禁止** `moveItem(at: url`，理由写「选择器返回的源文件只许复制，绝不 move/删除」「真机 iOS 27.2.1：asCopy:false … 库外由 App 在 security scope 内逐首暂存」。这套理由在 `asCopy:true` 下不成立，且把 M8-6 验证过的做法判成违规。
5. 后果：最终产品在选择器路径上并不等于「M8-6 验证的实现」——`asCopy:true` + 再复制一遍（双份临时副本）、无预算/熔断，`performPickedImport` 的「库内就地认领」分支对选择器已不可达（`asCopy:true` 返回 tmp 路径）；一旦用户从系统选择器选很大一批库外文件，M8-6 的防临时副本失效保护也没有了。

**为什么必须**：请求 §4.2 明确把「`asCopy:true` 恢复与 M8-6 验证一致」「G33 R4/R10 与新代码一致」「注释是否与证据相符」「无第二口径」列为 MUST_FIX 维度。当前代码、注释、闸契约三处互相矛盾，会让下一个 Agent 照抄一个错误口径（项目「一套引擎/不许临时方案/注释只留 1%」硬规则）。

**最小闭合方式（二选一，写清即可）**：
- **A（推荐，不动行为）**：把上述 6 处注释改为 `asCopy:true` 事实（选择器返回 App 自有临时副本；库外逐首复制进 staging；App 内歌曲只走「App 内已有音乐」列表，picker 不再有库内就地分支），并把 `ImportSheet` 头注释的 picker 路径同步；把 G33 R4 的 `copyItem`/禁 `moveItem` 理由改成真实口径并说明「为何选择只 copy（不碰来源）」；`performPickedImport` 的库内分支要么注明只防御性保留，要么收窄到唯一入口。只改注释/闸说明，不必重跑真机，但需重跑 gates+swift test。
- **B（恢复 M8-6 语义）**：在选择器路径恢复 `isPickerStagingFile → move` + 40s 预算 + 5 ENOENT 熔断（保留已取消上限的 in-place 路径），同步改 R4 闸与注释；因行为变更，需补一次 r7/新包的「选择器选 1 首/小批」真机证据。

### 非 MUST_FIX 建议（不阻塞，但应处理/告知）

- **S1（产品口径风险，#1）**：橙色主按钮仍是「选择文件」，而系统选择器里仍能看到并全选 `JZ 音乐/Download/Music` 的 887 首；老板原来的操作路径仍可复现「转圈无下文」。UI 文案已明确引导「App 内已有歌请在下方直接全选认领」，且 App 内 688 全选的日志/截图/计数证据充分（见 §2/§3），**我认为「App 内 688 全选 + 记录系统限制」是诚实且可交付的口径调整，不构成 MUST_FIX**；但这是需求单 §1.2 事后写入的产品决策，交付说明必须明确告诉老板「#1 的实现路径已从 Files 选择器改为 App 内列表」，并由老板知情。建议后续评估：对 App 内可识别路径的选择结果给出显式提示/禁用大批量，或在选择器入口上进一步遮蔽 App 内目录（代价：UI 改动 + 重新出包）。
- **S2（额外修的两项不属 11 条）**：`a830952` 的「离页弃搜索焦点」已如实标未验；「搜索聚焦折叠页头」证据不实（见 M1）；交付说明里把两条都列为未验/不在 11 条内。
- **S3（陈旧数字/表述）**：`tools/dev/test_baseline.txt:44` 仍写「M8-7 = 1685」，实际 `min_tests=1688`（只看 `^min_tests=`，不影响判据）；`.github/workflows/ios-v3.yml:112` 注释「共 149」条 UI 用例，实际 150（新增 `testHeaderScrollsAwayWithList`）；`FR-TRACE.md:765` 仍写「App 内认领 5000」（上限已取消）。一并顺手改掉，避免下一个裁判再核一遍。
- **S4（I10 音频）**：系统录屏+麦克风是外录，不含内部音频轨；0.65s 静音段/无重叠我已用 WAV 独立复算成立（见 §3）。这一限制已在 README 写明，无需动作。

---

## §2 逐项核对表

| # | 实现（代码） | 真机证据（r5/r7） | 判定 | 备注 |
|---|---|---|---|---|
| 1 | ImportEngine 统一 `runBatch`（去掉 200/5000 上限、库内就地/库外暂存）；`DocumentPickerLive asCopy:true`；ImportSheet 文案 | r7：App 内 688 全选 95/688 进度 → 报告「导入 481，跳过重复 207」；`import.done ... overflow=0`（21:25:19Z）；Downloads 199→680；选择器选 1 首 `picker.callback 1 → external=1 → imported=0 dup=1`（21:28:50Z） | ✅（App 内路径）；系统 Files 887 = 已定性限制 | 请求原话是 Files 全选 887；现口径为 App 内列表（需求 §1.2 已记录）。诚实，但需老板知情（见 S1） |
| 2 | `JZRowShell` 唯一整行亮带；61 处 `.plain` 等统一到 `.jzPress*`；G33 R10 白名单 3 + 显式逃逸 5 | r7：收藏行 120/240ms 亮带（05:32）；r5：B 站期数行亮带（05:02） | ✅ | 收藏行为基准；按钮/卡片缩放压暗保留 |
| 3 | `SearchScreen` `.scale(0.94, anchor:.top)` + opacity；Reduce Motion 只淡入 | r5：`t3_suggest_frame_top.png` 过渡帧顶边贴搜索框下沿（04:58） | ✅ | 仅 r5（产品代码 r7 未改） |
| 4 | `ProgressPane` 删除 resolvingRow 迷你 `ProgressView`，保留中央菊花+文案 | r7：`t4_after_750ms/2250ms.png`（05:31）中央菊花、进度条下无 mini | ✅ | 仅 r5/r7 同代码 |
| 5 | `DiscoverHomeSections`/`DiscoverBilibiliSection` 删行间 Divider、行改 `JZRowShell` | r5：`t5_kuwo_netease_charts.png`、`t5_bili_chart.png`（04:58）无横线 | ✅ | 仅 r5 |
| 6 | `navigationTitle(.large)` + List 首行 `DownloadHeader` + `safeAreaInset(.top)` 搜索行 + 工具栏入口 | r5：top/scrolled1/scrolled2（04:40）；r7：`t6_downloads_680.png`（05:29，680/45:31/25888MB） | ⚠️ 主结构 ✅；**搜索聚焦折叠页头未验（M1）** | 大标题折叠、页头滚走、排布、搜索抽屉位置有证据；搜索聚焦的截图是重复首屏 |
| 7 | `DiscoverTextSegmentedTabs` + `DiscoverFilterPill` + `.id(source-sort)` + `.asymmetric` 方向滑；Reduce Motion 只淡入 | r5：`t7_square_kuwo/netease.png`（04:59）、`t7_transition_1..3.png`、`t7_back_kuwo.mp4` | ✅ | 仅 r5 |
| 8 | `pendingSeekToken/seekRevision`、`seekSettled`、`applyTick` 容差、`performSeek` 串行最新覆盖；暂停不清令牌 | r5：`t8b_seek_120ms/520ms/1520ms/3520ms.png`（05:04，2:28→2:30→2:32，歌词一致续播） | ✅ | 仅 r5 |
| 9 | `LyricLineRow` 文字命中区+聚焦底/时间；`LyricsList` 0.18s settle + 0.35s 冷却 + 两步点击 + 空白回封面 + seekRevision 退出预览 | r5：`t9_blank_tap_to_cover.png`、`t9_scrolled.png`、`t9d_before/after_tap1/after_tap2.png`（05:04–05:07）、`t9_two_step_tap2.mp4` | ✅ | 仅 r5 |
| 10 | `PlaybackReducer.start()` 在 playing 先 `.pause` 再 `.resolve`；engine 顺序执行 + generation guard；heartbeat next 等 provider 前先 pause | r5：`t10_switch/audio_analysis.txt` + WAV（05:13 录屏；旧歌 52.90s→52.95–53.55s 静音→53.60s 新歌） | ✅（r5）；r7 复验说法不实（M1） | 我独立复算 RMS 与文件一致（见 §3） |
| 11 | `BiliChartScreen` 移除 `discover.bili.periods`，保留期数 pill；`BiliPeriodSheet` 行 `JZRowShell`；UI 用例改点 pill | r5：`t11_bili_chart.png`（无往期）、`t11_period_sheet.png`（05:02） | ✅（r5）；请求称 r7 复验不实（M1） | 仅 r5 |

**未验/限制是否如实**：
- 系统 Files 选择器 887 不可用：如实（r5 asCopy:false 1/3/887 无回调；baseline asCopy:true 887 无 didPick）。但「系统先复制 ~7GB 后被系统收起」是推断（M1）。
- 离页弃搜索焦点在 r7 未完整复测：如实（README §13.3）。
- 未逐项重跑 M8-6 全量回归矩阵：如实（checklist R 行）。
- I3/I5–I9 取自 r5：如实；但 I10/I11 的 r7 复验被高报（M1）。
- 测试数据保留（481 首入库、Photos 留录屏、录屏控制已移除）：如实。

---

## §3 证据/数字核对

### 提交与代码边界
- 分支 `v3/m5-library`；提交存在且顺序正确：`ebf8898a`（00:59 主体）→ `cd641e66`（02:43 审查修复）→ `be7fa76`（04:16 编译修复）→ `7077766`（04:55 asCopy 恢复/文案/G33）→ `a830952`（04:56 离页弃焦点）→ `2ee549b0`（05:38 证据/文档/CI）→ `b4a65954`（05:44 测试竞态，仅 `PlaybackEngineTests` +2 行）。
- `git diff a830952..b4a65954 -- ios-v3` 只有 `Tests/JZDomainTests/PlaybackEngineTests.swift` 2 行（setup 等 `audio.playing`）；**产品代码等价 a830952** 成立。
- `ios/`（旧线）在 `c17c8602..HEAD` 改动 0 个文件；`ios-v3` 无新增生产文件（无新模块）。
- 版本 `ios-v3/App/Version.xcconfig`：MARKETING_VERSION=2.5.4，CURRENT_PROJECT_VERSION=6。

### 包与 audit
- r7 IPA `evidence/v3-M8-7/ipa-fast/JZ-Music-v2.5.4-a830952-r7-ios-unsigned.ipa`：6,649,713 bytes，SHA-256 `c0b7b0d087667f9278429e5b24233c84155e56d7075b4e78fdde80cfd7734f79`（我复算与 `ipa-audit-a830952.json` 一致；audit ok=true，16 项含 bundle id、widget、URL scheme、无 entitlements/App Group、版本一致）。
- r5 IPA 只有 audit（`ipa-audit.json`）：6,647,065 bytes，SHA-256 `779c3cf7…`，与 `device/README.md` 一致；r5 包本体不在仓库。
- 注意：这两份都来自 **fast workflow**（run #7 / 之前的 fast 构建），**不是主工作流最终包**；最终包待 CI #124。

### 本地判据（我独立跑的，2026-12-23 05:47–05:54）
- `python tools/gates/run_all.py` → **29 道闸 + 29 场考试全部 PASS**（121.8s）；G33 考试单独跑也 PASS。
- `wsl -d Ubuntu bash tools/dev/verify.sh --logic-only` → **Executed 1688 tests, with 0 failures**；基线 1688（`^min_tests=` 读到 1688）；**适配器 14/0**；适配器假绿自检通过。
- 基线与现状：`test_baseline.txt` 末尾 `min_tests=1688` 正确；`:44` 的「M8-7 = 1685」是陈旧注释（不影响判据）。
- UI 用例函数数 **150**（Discover 44、Downloads 17、Favorites 11、Heartbeat 8、ImportMetadata 5、JZMusicHelper 1、Player 6、Recognize 12、SearchFocus 7、Settings 13、Sleep 14、Splash 3、SystemSurface 8、Tuning 1）；M8-6 为 149，本轮新增 `testHeaderScrollsAwayWithList`（CI simulator 证明，未完成）。

### 导入数字
- `pre/data-snapshot.json`：当前源 `Data/Downloads.json` 199 条（已认领 199）、`Download/Music` 887 个文件、未认领 688；旧 `Documents/downloads.json` 688 条。
- `device/import.log`：
  - `2026-12-22T20:42:47Z picker.presented`（r5 asCopy:false）后无 `picker.callback`，直到 `20:55:45Z picker.dismissed/cancelled`（1/3/887 均无回调）。
  - `2026-12-22T21:25:19Z import.done imported=481 dup=207 fail=0 cancelled=false missed=0 overflow=0`（App 内 688 全选；21:25:19Z = 05:25:19）。
  - `21:28:50Z picker.callback 1 → outcome picked 1 → import.classify total=1 inPlace=0 external=1 → acquire.ok → import.done imported=0 dup=1 fail=0 cancelled=false missed=0 overflow=0`（r7 选择器小批）。
- `post-import/counts.json`：Downloads.json 680 条、Download/Music 887、unclaimedEstimate 207；与 199+481=680、688−207=481 自洽；`post-install/counts.json` 199/887/688（版本未写在该 JSON，见 M1）。
- 截图：`i1b_after_tap_1500ms.png` 显示「正在导入 95 / 688 · 黄霄雲 - 以我之躯.flac」；`i1b_after_tap_21500ms.png` 显示「导入 481 首，跳过重复 207 首」；`t6_downloads_680.png` 显示 680 首 / 45 小时 31 分 / 25888 MB。

### I10 音频（独立复算）
- 用 Python 解码 `t10_switch_audio_clip.wav`（44.1kHz 单声道 15.000s，50ms 窗 RMS）：片段 5.90s 仍 0.26–0.31；**5.95–6.55s 为 0.0044–0.0051**（约 0.65s）；**6.60s 起 0.02–0.04**（新歌前奏）。片段自原视频 47s 起 → 对应 52.90s / 52.95–53.55s / 53.60s，与 `audio_analysis.txt` 完全一致；旧歌停止后新歌才起，无重叠。旁证：系统录屏+麦克风外录，不含内部音轨（已写明）。

### r5/r7 时间线
- r5 安装 04:39:29（`install/qn-pipeline.log`）；r7 安装 05:24:13（`install/qn-pipeline-a830952.log`）。
- 05:2x–05:32（r7）：I1（05:25/05:28）、I2 收藏行（05:32）、I4（05:31）、I6-680（05:29）。
- 04:40–05:13（r5）：I2-Bili（05:02）、I3（04:58）、I5（04:58）、I6-搜索（04:40，且截图重复无效）、I7（04:59）、I8（05:04）、I9（05:04–05:07）、I10（05:13）、I11（05:02）。

### CI（GitHub API，2026-12-23 05:55 CST）
- **run #124**（id 51177679853，workflow `iOS v3`，event push，head `b4a65954`，created 21:44:11Z）：
  - `gates`：**success**（21:44:19Z → 21:47:55Z）。
  - `logic`：**in_progress**（21:44:15Z 开始，写报告时仍在「Core/Domain 断言」步骤）。
  - `simulator` / `ipa`：尚未开始（needs logic）。
- **fast run #8**（id 51177679528，head `b4a65954`）：`fast-ipa` in_progress；按 workflow 注释只留 artifact，不替代最终交付。
- 前序 run：`#122`（a830952）cancelled、`#123`（2ee549b0）cancelled、`#120`（be7fa76）logic cancelled —— 与「arm64 标准池排队被取消」一致。
- 工作流改动：`.github/workflows/ios-v3.yml` 仅把 logic/simulator/ipa 的 `runs-on` 改为 `macos-15-intel`，timeout 35→60 / 160→240 / IPA 60 不变；构建/测试步骤无变化，**是 CI 基础设施变更，不改变交付口径**。fast workflow 同为 macos-15-intel。
- **最终四绿与最终 IPA 均未产出 → 待 CI 闭合**；不得用 fast run 的 r7 IPA 冒充最终包。

---

## §4 条件闭合记录

| 项 | 内容 | 状态 |
|---|---|---|
| C1 | 主工作流 **#124**（HEAD `b4a6595`）四 job 全绿：gates / logic / simulator（150 UI 用例 0 失败 0 skip）/ ipa | **待**（写报告时 gates 绿、logic 进行中、simulator/ipa 未开始） |
| C2 | 主工作流 **最终 IPA**：v2.5.4 build 6，audit ok（bundle id `com.jz.musichelper`、widget `com.jz.musichelper.widgets`、URL scheme `jzmusic`、无 entitlements/App Group），记录最终 sha256 与字节数并入库/发群 | **待** |
| C3 | **M1**：按 §1 更正 `device/README.md`、`docs/dev/v3-M8-7-device-checklist.md`、`docs/requirements/FR-TRACE.md`（r5/r7 分工、搜索聚焦折叠页头≠已验、缺失文件引用、baseline 推断标注、证据列去「待」） | **待** |
| C4 | **M2**：按 §1 二选一统一 `asCopy:true` 口径——改 6 处注释 + G33 R4 理由/断言，或恢复 M8-6 选择器暂存语义并重验；重跑 gates + swift test | **待** |
| C5 | 交付说明向老板明确：#1 实现路径由「Files 全选 887」改为「App 内已有音乐全选 + 记录系统限制」；离页弃焦点、搜索聚焦折叠页头、M8-6 全量回归未验；本轮不进 11 条结论 | **待** |
| C6 | 若主工作流因 runner 容量仍无法四绿而改用 fast workflow 包：需书面记录决策与等价性（a830952 产品代码 = b4a6595，仅测试文件 +2 行）、包 sha256 与老板/lead 明确接受；**不得默认替代** | **待（仅当 C1 做不到时）** |

> 闭合方式建议：C1/C2 等 CI 自然完成即可（simulator 走 macos-15-intel，预计数小时，超时 240min）；C3/C4/C5 是文档/注释/交付说明层面的收尾，**不改变 11 条功能结论**，但按请求口径在闭合前不得写 PASS。
> C4 若选择行为改动（恢复 move/预算），需补选择器小批真机证据；否则只重跑本地 gates + swift test 并更新 CI（若改到 ios-v3 会触发新 run，最终包以新 run 为准）。

---

## §5 独立性声明

- 本裁判未参与本轮实现；审查期间未修改任何源码/测试/数据，未操作手机；唯一写入文件为本文件。
- 所有结论基于仓库证据、本机只读验证与 GitHub API 只读查询；未复现的部分明确写「待/未验」，未用推断替代证据。
- 审查时 CI #124 尚未完成，本结论为**条件 PASS**；C1–C5 全部闭合后方可转 PASS。
