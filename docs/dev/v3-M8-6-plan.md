# M8-6 对齐修复计划（v1.0，老板已拍板 2026-12-21）

> 日期：2026-12-21（Asia/Shanghai）；分支 `v3/m5-library`；基线 `812304d2` / v2.5.2(4) / r102。
> **状态：v1.0 已拍板（2026-12-21 14:50）；r103 落码；r104 真机回访 + 裁判首轮修复；r105 修裁判 R1/R2；r106 真机回归修复 + 真机复验与清理（真机证据复用至 r116）；r107–r112 修 CI 测试/逻辑偶发；r113 只改 UITests（revealRow 回顶 + Bilibili 底部 `scrollToBilibiliBottom`），gates/logic/ipa 绿、simulator 148/149（Sleep 准备窗口）；r114 只改 UITests（`JZ_SLEEP_DELAY_MS` 1200→6000），gates/logic/ipa 绿、simulator 148/149（`openBilibiliPage` 残留 frame/isHittable 读取）；r115 只改 UITests（`openBilibiliPage` 全程只读 exists + 停稳后 tap），gates/logic/ipa 绿、simulator 147/149（两条 Discover 懒加载瞬态消失）；r116 只改 UITests（`scrollToHomeElement` 扫到后统一 settle + 新增 `homeElement` 回顶重扫），CI run `51026584918` 最终 run_attempt 6 四绿（该 run 多次 rerun：attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；gates/logic attempt 4、ipa attempt 5、simulator attempt 6；`Executed 149 tests, with 0 failures`、0 skipped；r116 IPA 6,594,293 B / `cbcc9ae6…` / audit 16/16；可执行 `D78A8ADD…` 同 r106）；r113 真机复验完成、r114/r115 最终包真机安装确认、r116 未再装（手机断开，主程序同）；r116 文档/manifest 已回填，新独立裁判最终 PASS；最终包已发 IPA 群（见 verdict 发送记录）。**
> **施工回填（2026-12-21）**：7 条工作流全部落码并冻结；`swift test` **1655 / 0 failures**；`run_all.py` **29 闸 + 29 考 = 58/58 绿**（新增 G33 对齐契约门 38 红+2 绿+1 skip；G26 R10 入口唯一）；UI 用例 **149 条**（旧 136 + 13）；`min_tests=1655`；新增 App 文件 3 个已登记 pbxproj（`AppContainer+Cover.swift`/`AppContainer+PlaylistImport.swift`/`DemoPlaylistImport.swift`）；`DownloadEntry` 保存位置仍旧 `.fileImporter`（无关导入，未动）；`localCoverLocator` 已接下载旁车；`JZ_DEMO_EMPTY_DOWNLOADS=1` 仅 DEBUG 用于空下载 CTA 判据。**未验**：CI 编译/149 UI、真机 34 项、独立裁判（见 `docs/requirements/FR-TRACE.md` M8-6 节、`docs/dev/v3-M8-6-device-checklist.md`、`evidence/v3-M8-6/`）。
> 需求：`docs/requirements/2026-12-21-歌单导入.md`（requirement-gate：A 做）；真机清单：`docs/dev/v3-M8-6-device-checklist.md`。
> 调研输入：`work/m8-6-list-audit.md`、`m8-6-sleep-audit.md`、`m8-6-import-audit.md`、`m8-6-playlist-import-audit.md`、`m8-6-cover-audit.md`、`m8-6-pm-audit.md`。录屏：`.tmp_m8_6/feedback_1221.mp4`（12-21 12:39–12:44，303s）。

---

## 0 本轮目标与边界

**目标**：按老板 12-21 反馈 + PM 视角全量比对，修复“和旧版没对齐”的结构性问题，并在架构内完成：列表/反馈/心形、搜索联想/历史、助眠入口/首播、本地导入、四平台歌单导入、封面兜底、未点名差异；真机 + 土豆姐五件套 + 独立裁判 PASS 后交付。

**允许改**：`ios-v3/**`（UI/Features、JZCore/JZDomain/JZNetwork/JZPlatform/JZAudio、App 接线、UITests）、`tools/**`（证据/闸，按需）、`docs/**`、`evidence/**`。
**不许动**：旧版 `ios/`（冻结只读）；既有已交付功能口径（除本轮明确修正的 UI-S2 基准：行高 72/94→80、心形 22→16/20、平台胶囊全名→短名）；不引入第二套搜索/取流/播放队列/身份/封面缓存；不动用户旧版数据文件（除非拍板迁移）；不加临时特判/定时器补丁。
**影响面**：共享行组件、列表容器、搜索模型、助眠引擎/资产、导入引擎/UI、Discover/Settings/Root 路由、封面图片管线、播放页/MiniPlayer/队列/下载/识曲；全量 UI 用例与真机回归。

---

## 1 详细待完善点（按根因分组）

### A. 歌曲列表与点击反馈（老板第 3/4/6 条）

**根因（已实测/源码几何）**
- A1 行高契约没有由行组件拥有：旧版 `SongRow` 总高 **80**（内容 72 + 上下 4×2）且所有 List 行 inset 清零；v3 只取 72，混用 `List`（默认上下约 11 → **≈94**）与 `ScrollView`（**72**），同一行组件在收藏/最近差 22pt。→ “要么窄、要么宽”。
- A2 词条被挤压：平台胶囊用全名（网易云音乐 68 / 酷我音乐 58 / QQ音乐 51）而旧版用短名（网易 36 等），叠加标题前间距 8→12；标题可用宽少 **26–36pt**（普通行 161→125/135，榜单 127→91/101）。另：rank 两套（22 无补零/28 补零 vs 旧 26 `%02d`）、标题无 `layoutPriority`、首页模块条件隐藏封面槽、首页模块参数（槽 56/封面 44/无 play/标题 regular/副行 13）均与旧版（60/46/有 play/medium/12）不同。
- A3 收藏心形：旧版列表行/迷你条 **16pt**（命中 44）、播放页 **20pt**；v3 全部 22pt（`Typography.title`），列表/迷你线性 +37.5%、面积 ×1.89。
- A4 反馈归属错误：亮带画在行主体 `JZRowButton` label 背景，爱心是外层兄弟；旧版整行 Button（含爱心）挂 `tapFlashRow`。v3 覆盖率：List ≈65.6%、收藏 ≈85.6%、识曲版本 ≈75%、下载 ≈47%、队列 0%、首页模块 0%。→ “扩散到爱心处就不扩散”。

**改造方案（一套行引擎）**
- A-1 统一行契约：`SongRow` 拥有整行；总高 80、内容左右 inset 20（16 页边 + 4 行内）、封面 52/圆角 8、标题 17、副行 15、rank 26 `%02d`、平台短名、时长 `minWidth 36`、尾部间距 8、心形 16/20、命中 44；`ChromeVisualTuning`/`VisualPoliciesTests` 同步改语义并锁死。
- A-2 统一 `JZRowShell`：整行亮带 + 底层整行 Button（含爱心下方区域）+ 顶层心形 overlay（兄弟命中，非嵌套）；点心形只触发收藏/心形 press，不播行；点行体亮带铺满整行 80pt（含心形下方）；保留 0.30s 全局动作门与 Reduce Motion。
- A-3 统一 `SongListSurface`（List 页零 inset/隐藏分隔/统一背景；ScrollView 页不再各自补 padding），所有标准列表接入：搜索、收藏、最近、歌手页、榜单整页、歌单详情、最新单曲、B 站整页、识曲历史、导入歌单详情。
- A-4 发现首页模块行回旧版契约：固定 46 封面槽（无图也占位）、rank 26 `%02d`、槽 60、标题 17 medium、副行 12、尾部 play 三角（B 站热度保留为替代）、整行 `.press`/行壳反馈；移除条件隐藏封面。
- A-5 队列/下载/识曲“其他版本”纳入行壳：队列回旧版可见结构（序号/当前、44 封面、15/12、时长/正在播放、全行亮带）；下载行整行（含状态）反馈；识曲版本徽标/时长进反馈容器；首页模块有反馈。
- A-6 平台短名唯一源：新增 `PlatformText.shortName`（酷我/QQ/网易/酷狗/本地/B站）；`SongRow`、搜索状态行、列表统一调用；`ShareText.displayName` 只留分享/事实胶囊/错误文案。
- A-7 B 站整页：默认保留 v3 爱心+热度，但去平台胶囊（或按拍板），标题可用宽不再被挤到 ~104pt；若拍板回旧版则去爱心/胶囊，保留热度/play。
- A-8 封面槽统一由封面组件提供（见 F），行布局不再按有无 URL 分叉。

**判据**
- **L-1** 标准列表行总高=80、内容起点=20、封面 52；收藏/最近/搜索/歌手/榜单/歌单/最新/B站/识曲历史/导入歌单逐屏截图与 UI frame 断言一致；无 72/94 两套。
- **L-2** 平台胶囊显示短名（网易/QQ/酷我/酷狗/本地/B站）；在 393pt 屏，普通行标题可用宽 ≥161pt、榜单整页 ≥127pt（或按旧版截图核对）；`吴宗宪 · 吴…`、`周杰伦 · J III M…`、`给我一首歌的…`、`还是会…` 不再比旧版更早截断；长专辑按拍板。
- **L-3** 点行体亮带覆盖整行 100%（含心形区域与全部 80pt）；点心形只切换收藏、不播行（UI 断言 + 60fps 真机录屏）；列表页上下不留 22pt 空白；模块行/队列/下载/识曲版本有反馈。
- **L-4** 心形可见尺寸：列表/迷你 16、播放 20；命中区 ≥44；截图/几何断言；收藏页 96/34 头图不动。
- **L-5** 全量 UI 回归（更新滚动辅助/行高相关断言）0 failed / 0 skipped；旧版/新版并排截图与录屏留证。

### B. 搜索联想与搜索历史（新增第 9/10 条）

**根因**
- B-1 联想“有引擎但看不到”：`SearchModel.phase` 初始 `.idle`，输入时仅当 `phase.showsOutcome` 才转 `.typing`；`SearchScreen` 只在 `.typing` 渲染联想浮层 → 从空搜索页输入永不显示。另建议行只有标题、无旧版歌手副行；`shouldSuggest`（CJK≥1/拉丁≥2）未生效；旧版浮层覆盖在内容之上。
- B-2 历史胶囊用 `LazyVGrid(.adaptive(minimum: 88))` → 3 列 118pt，短词间出现巨大空隙；旧版是 `FlowLayout(spacing: 8)` 紧凑排布，`subheadline 15`、padding 12×7、0.08 描边。

**改造方案**
- B-1 修正状态机：只要输入非空且与已提交词不同，就进入可联想态并显示建议（从 idle 亦然）；提交/清空/选建议后收起；保留防抖（280–300ms，单处策略）与 2.5s 预算；`shouldSuggest` 进策略并单测；建议项扩展为标题 + 歌手副行（复用搜索候选字段），点击即提交搜索并写历史；建议浮层覆盖内容（不再替换历史/结果）。
- B-2 新增 `FlowLayout`（JZUI 或 Search 目录，唯一实现）并改 `SearchHistoryChips`：紧凑流式、间距 8、旧版字号/内边距/描边；标题行与“清空”44 命中区对齐旧版；长词换行不溢出。
- B-3 回归：空输入只显示历史；输入不提交时不出结果；提交后结果/状态行/定位/翻页不变。

**判据**
- **S-1** 从空搜索页输入 ≥1 CJK 或 ≥2 拉丁字符，≤300ms+请求预算内出现 ≤8 条联想（标题+歌手）；单拉丁字符不请求；空白不联想。
- **S-2** 点建议→立即搜索并显示结果、历史新增；继续编辑→联想再次出现；提交/清空→联想收起；结果态点“定位”/翻页/范围切换不回归。
- **S-3** 历史胶囊按 8pt 间距左到右紧凑换行，无 88pt 网格大空隙；长词完整换行；截图对照旧版；“清空”可用。
- **S-4** UI 用例（SearchFocus/Search 相关）更新并全过；真机截图/录屏。

### C. 助眠入口与首次播放（老板第 1/2 条）

**根因**
- C-1 发现页月亮是 v3 新增（M7-S3 D4）；旧版与老板 12-21 口径均为“只留侧栏入口”；FR-SLEEP-001/旧测试/场景仍按月亮。
- C-2 单层首次点击慢的机制旧版也有：必须整文件下载→校验→缓存→AVAudioFile×2→启动引擎→0.5s 淡入；源同为 `moodist.mvze.net`（本机取样 TTFB 1.83s/总 3.47s）。**v3 可确定倒退**：预设/恢复把冷层**串行**准备（逐条 `await prepareLayer`），旧版逐层 `Task` 并发 → 组合首声被第一条冷层堵、全层=各层之和、最坏 3×30s；单层“没听过的声音”仍整文件下载。UI 把 `.preparing` 显示成「正在播放（N）」；`turnOn` 在 `await acquire` 后才登记 active，快速双击可能重复。
- C-3 预热缺失：进页/切分类不预取；M7 真机证据无 `playable:remote` 冷缓存首播，判据无首声延迟项。

**改造方案**
- C-1 入口唯一化：删 `DiscoverScreen` 月亮/`onOpenSleep`/`discover.sleep.button`/`SleepCopy.sleepEntryLabel`；侧栏为唯一入口；保留侧栏行内 `moon.zzz.fill` 与定时 `moon.zzz`；同步 UI 测试/步骤/场景/文档/闸；旧 D-S01 证据标 superseded。
- C-2 冷层并行：抽单一 `prepareColdLayers`（`withTaskGroup`）供 `applyPreset` 与 `resumePlayback`；保持单层失败隔离/取消 token/owner 只释放一次/首层就绪即响；修 `turnOn` 重入登记竞态。
- C-3 加载态如实：`.preparing` 且无层出声 →「正在加载（N）」/等价（文案进 `SleepCopy`，a11y 加载中）；有声后才「正在播放」；失败/离线照旧真实；保留 30s 预算（如真机常撞失败再议）。
- C-4 预取/预热（按拍板）：`SleepAssetStoring.prefetch` 复用同一取流/校验/缓存/LRU；只写 cache、不亮下载、不占 owner、失败静默、并发 ≤2；进页预热当前分类，可选加 6 套内置组合层；切分类预热该分类；同 id 点播与预取共享 in-flight；离线跳过；demo 默认 no-op、测试开关可观测。
- C-5 计时诊断：`sleep.prepare:timing`/`sleep.preset:timing`/`sleep.warmup:*`（注入 clock）；真机录屏音轨测 T0→首声，N≥20 报 P50/P95。
- C-6 入口文档：iPad/后续统一侧栏；不新增设置项。

**判据**
- **Z-1** 发现页无月亮/无 `discover.sleep.button`/无“助眠”按钮；侧栏唯一入口可进 `screen.sleep` 并返回；无死标识/死文案；UI + 真机。
- **Z-2** 3 层冷组合：3 个取流均并发启动（gate 断言）；首层就绪即响，不等慢层；全层 ready ≤1.5×单层冷；单层失败不影响其余；全失败 owner 只释放一次；恢复路径同样并行；双击同卡不重复。
- **Z-3** 加载期文案不得是「正在播放」；spinner/加载文案 ≤200ms 出现、成功/失败后消失；a11y 可读；失败不假播。
- **Z-4** 预热（若采纳）：进页前 0 请求；预热仅写 cache、不标 downloaded/不占 owner/失败静默/并发≤2/同 id 请求=1；预热后点播 0 额外请求且首声 P95 ≤1.0s；30s 内当前分类≥80% 落缓存（网络基线）；点播不被预热阻塞；离线 0 请求。
- **Z-5** 暖缓存首声 P95 ≤1.0s；冷单层 P95 ≤3s 常见/≤8s 最差（按真机网络基线如实报告）；冷组合首声 ≤单层冷；最坏失败 ≤30s；离线首次提示 ≤1.0s。
- **Z-6** SleepUITests 更新后全绿、DiscoverUITests 全绿；G26/G27 更新；真机入口 + 冷/暖 + 组合计时证据。

### D. 下载页导入本地音乐（老板第 5 条）

**录屏逐帧复核（0.05s 抽帧/按压 bbox）**：140.50–144.90s「打开」按钮出现 5 次按下态（89×58→峰值 108×69、变亮），选择器全程未收起、**无回调**；146.7s 才改点「Music ⌄」标题（147.0s 弹路径菜单），149.1s 下拉关闭；150s 回 ImportSheet 无进度/报告/错误；下载页仍 0 首。→ **App 完全没收到 URL**；直接根因是 v3 用回 SwiftUI `.fileImporter`（在 sheet 内、旧重载无 `onCancellation`、无日志），旧版 v2.4.43 就因此失败并最终换成 **UIKit `UIDocumentPickerViewController(forOpeningContentTypes:asCopy:true)` 顶层模态**；v3 计划自述 picker 真机未验。另有 v3 回退的 R1–R7。

**根因**
- D-1 P0 数据安全：重名只查记录不查盘；`adopt` 遇同名先删后放；取消/回滚直接 `remove(localPath)` → 可覆盖/删除用户已有文件（尤其 App 目录来源）。
- D-2 P0/P1 批量：外部 picker 无“先全抢进 staging”阶段，逐首 stage→解析；旧版 60s 临时副本失效根因未根治；200 上限，溢出被误标“存不进 App 目录”；700 首必坏。
- D-3 P1 安全作用域：`ImportEngine` 在 stage 前用 `DownloadFileWriter.exists/size` 摸源 URL；`LocalImportSourceLive.stage` 的 `fileBytes` 也在 `startAccessing` 之前 → 外部/iCloud 文件先失败。
- D-4 P1 黑箱：`stage` 把所有 NSError 吞成 `import-stage`；picker `.failure` 统一文案；无持久化 import 日志（仅 200 条内存环）。
- D-5 P1 格式/UTType：`.item` 允许任意文件；扩展名表与可播容器/UTType 不一致；ape/ogg 宣称支持但旧版明确不支持。
- D-6 P1 读标：只用 AVFoundation，读不了 FLAC Vorbis Comment/歌词/封面；`missingFields` 恒含 lyrics → 每首进补全队列；有标签缺失时歌名/歌手退化。
- D-7 P1 入口/可读性：App 目录列表已含那两首但用户以为要“选择文件”；禁用态「导入所选 0 首」文字几乎不可见；App 目录无“全选/仅未认领”；入口语义重叠。
- D-8 P1 缺“共享到 JZ 音乐”兜底（旧版有）；D-9 P2 App 目录扫描范围/自定义保存位置；D-11 旧 688 下载→0 记录（迁移，见拍板）。

**改造方案（一套导入引擎）**
- D-1 所有权与命名：导入源区分 `.external`（先抢进 staging，可移动/回滚删）与 `.inPlace`（App 内已有文件，不复制/改名/删）；命名集合 = 记录 ∪ 盘上 ∪ 本批；`adopt` 目标已存在→显式冲突/换唯一名，**禁止 remove 覆盖**；回滚只删本轮新建文件。
- D-2 选择器换成旧版验证过的 UIKit `UIDocumentPickerViewController(forOpeningContentTypes:asCopy:true)` 适配器（Platform 层，`FilePicking` 端口；顶层 VC 模态、占用重试、多选、显示扩展名、取消/失败回调、日志）；**移除 SwiftUI `.fileImporter`**；若真机仍有异常再按 A/B 对照，但不保留双路径。外部选择的全部 URL 在 Platform `acquire` 内先全抢进 staging（优先 move 同卷/临时副本，预算 40s、连续 ENOENT 停），再逐首校验/读标/落盘；超限/临时副本过期给明确分组与“分批”指引。
- D-3 安全作用域：源 URL 的一切 I/O 只在 Platform `acquire` 内、`startAccessing` 之后；`ImportEngine` 不再用 `DownloadFileWriter` 摸源 URL；iCloud 未下载/无权限映射真因。
- D-4 错误与日志：扩展失败分类（unsupported/tooLarge/unreadable/permission/iCloud/tempExpired/batchOverflow/diskFull/storageFailed/duplicate/cancelled/busy）；文案全部进 `FailureCopy`；`Documents/诊断/import.log` 持久化 picker/acquire/fail/done（带 NSError domain/code）；picker 取消不报错。
- D-5 格式：`supportedExtensions` 与 `StreamPolicies.playableContainers` 对齐并由同一表生成 UTType（去 `.item`）；ape/ogg 按拍板明确支持或拒绝；未知扩展按文件头嗅探。
- D-6 读标唯一：导入改用 `TagContainerEditor.readFacts`（mp3/flac/m4a/wav）+ AVFoundation 补时长；封面字节写旁车；歌词写 `.lrc`/facts；仅真缺字段入补全；FLAC/MP3/FLAC 中文标签与封面可读。
- D-7 UI：App 目录入口重定位为「App 内已有音乐·认领」（只列未认领、不复制不改名、全选/搜索/已导入标记）；「选择文件」为外部导入唯一路径（保留 `.fileImporter` 先修结构，真机若不回调再换 `UIDocumentPicker(asCopy:true)`）；按钮禁用态可读、空态不显示空胶囊；进度分“取回/导入”两阶段；报告置顶分组+逐条真因/下一步；`ForEach` 用 UUID；列表 Lazy。
- D-8 “共享到 JZ 音乐”：按拍板；默认本轮不做，登记缺口（避免半截 Open-In）。
- D-9 旧曲库：与迁移拍板联动；未认领旧文件可经 App 目录认领；不做隐式迁移。

**判据**
- **I-1** 外部 Files 选择 1 MP3 + 1 FLAC（放在 App 外）→ 点“打开”后 ≤1s 进度；导入成功、报告/列表可见、文件落 `Download/Music`、可播、封面/标签/歌词正确；`import.log` 有 picker.callback/acquire/done。
- **I-2** App 目录认领 2 首：列表只列未认领；全选/单选；按钮可见可点；导入后列表出现；**不复制/不改名/不删源**（文件 inode/列表不变）；再开不再列或标已导入。
- **I-3** 重名安全：`Download/Music` 预置同名未入库文件（内容 B）；外部导入同标签文件（内容 A）→ B 哈希不变，A 用唯一名或跳过并提示；取消/失败不删 in-place 源。
- **I-4** 源 URL 只在 acquire 内（scope 之后）被摸；单测：假 files 对源路径全部失败仍可经 acquire 成功；外部路径不因 preflight 变 `.unreadable`。
- **I-5** 批量：150 首全进；>上限明确 `batchOverflow` 并指引分批（不误标 storageFailed）；先抢阶段有 40s 预算/连续缺失熔断；无 60s 过期假失败。
- **I-6** 错误分类逐项可见（unsupported/tooLarge/unreadable/permission/iCloud/disk/tempExpired/duplicate/cancel）；cancel 不弹错；报告逐条真因+下一步；`import.log` 留 NSError。
- **I-7** FLAC/MP3 读标走自有解析器；封面旁车/歌词写入；不因 lyrics 恒缺把每首塞补全；无标签文件有合理退路。
- **I-8** 模拟器 UI（App 目录导入/按钮可读/报告/空态/取消）+ 真机 D1–D10 最小集（外部 1/2 首、取消、App 目录、覆盖保护、错误、重复、导入后链路）；证据含录屏+log+pull+哈希。
- **I-9** 旧下载/收藏/最近/歌单是否迁移按拍板；未迁移项如实登记，不把迁移缺口伪装成导入失败。

### E. 歌单导入 + 我的歌单（老板第 7 条）

**现状**：旧版四平台完整闭环（链接/分享文案→短链→解析→快照→`my_playlists.json`→发现模块/整页/详情/设置导入/删除；详情零网络；心动第五路）；v3 只有预留位，无引擎/适配器/UI；旧 `my_playlists.json` 1 个歌单 733 首仍在设备，未迁移；`importedAt` 旧值 2001 纪元秒 vs reader 按 Unix 解释（会错 31 年）；设置页仍是“功能上线后可用”。

**方案**（按 `m8-6-playlist-import-audit.md` §4，一套引擎）
- E-1 纯规则 `ImportRules`/`ImportPolicies`/`ImportCopy`：URL 提取、host/path 白名单（拒单曲/专辑/歌手页）、QQ/网易/酷我/酷狗 ID、短链白名单、gcid、时间归一化、替换/去重/上限 1000；文案/错误码进 JZCore。
- E-2 唯一 `PlaylistImportEngine`（JZDomain，actor）：唯一写 `Data/ImportedPlaylists.json`；复用 `PlaylistSnapshot`（更名 `ImportedPlaylist` + alias）、`JSONFileStore`、`DownloadRecordCodec.displayTrack`、`Track`；短链展开用 `HTTPResponse.finalURL`；四适配器插件；单次导入/原子保存/成功才发布/失败不覆盖旧快照；同平台同 ID 替换最新在前；删除/清空/进度/取消/busy；坏文件不静默覆盖。
- E-3 四适配器：酷我复用 `DiscoverEndpoints.kuwoPlaylist`+`KuwoPlaylistParser`；QQ 旧 `fcg_ucc_getcdinfo_byids_cp`；网易 v6 `playlist/detail`+trackIds/`song/detail` 200 批量；酷狗 numeric `special/info`+`special/song` + gcid H5 解析 `specialid`；解析器放 JZDomain + 夹具（QQ/Kugou 探针已 200/102 与 83 首；网易/酷我复用 M6 证据；短链未测，需真机验证）。
- E-4 UI：设置→歌单→导入歌单（替换占位）；`ImportPlaylistScreen`（粘贴/剪贴板/导入/进度/成功/错误/支持范围/已导入删除/清空确认）；发现页“我的歌单”模块（仅非空、D-09 最近后最新前、横滑卡、查看全部）；`MyPlaylistsScreen`（全部/空态）；`ImportedPlaylistDetailScreen` 复用 `DiscoverListScaffold`（hero/搜索/定位/播放全部/随机/心形/行队列 `origin:.myPlaylists`/删除确认；零网络）；`DiscoverSectionContent.myPlaylists` + loader + `onChanged` 刷新；设置/详情/模块同步。
- E-5 迁移/时间（按拍板）：修 `MigrationEngine`/`ImportedPlaylistSnapshotReader` 时间归一化；旧歌单可见性按第 5 问选择（默认建议：接线只迁移 `.importedPlaylists`，或完整迁移按拍板；不造第二来源）。
- E-6 封面：导入快照填 `picURL`/歌单封面；空则首曲/固定占位；不逐首搜索（封面兜底见 F；可复用，但导入不额外联网）。
- E-7 测试/闸：纯规则/解析夹具/引擎/存储/UI（demo 注入，不影响无导入隐藏）；短链 fake transport；真实四平台真机；新闸（Features 不构造引擎/不读文件、Network 不写、旧 `my_playlists.json` 只许迁移/legacy、链接/端点常量单一源）；文档/FR-TRACE。

**判据**
- **P-1** 四平台长链/分享文案/hash/`gcid`/短链识别正确；旧版 14 条 link 断言 + 单曲/专辑/歌手页反例全过；短链仅白名单 host、302 落地再识别、403/429 停。
- **P-2** 四家夹具字段正确（QQ 102、酷我分页、网易 trackIds/批量、酷狗 numeric+gcid）；引擎统一截断 1000、按 TrackID 去重、同平台同 ID 替换最新在前；部分失败不覆盖旧快照。
- **P-3** 存储 round-trip/备份恢复/坏文件明确失败不静默覆盖；保存失败不假成功；重载一致；`importedAt` 归一化正确（旧 ref 秒→Unix）。
- **P-4** 设置入口→导入页→粘贴→进度→成功/失败文案→已导入列表/删除/清空；发现模块仅非空出现、位置正确、导入/删除后刷新；我的歌单整页/详情/播放全部/随机/点行整列/搜索/定位/收藏/删除；详情断网仍可用、0 歌单请求。
- **P-5** 旧歌单（如批准迁移）升级后可见、733 首完整、心动第五路时间正确；不产生第二真值源。
- **P-6** 真机：四平台各一真实公开歌单导入成功并播放；短链至少一条；重导入替换；删除/清空；重启保留；失败样例人话提示；证据（截图/JSON/请求数/录屏）。
- **P-7** 新闸 + 考试 + 变异红证；既有闸全绿；文档/追溯回填；独立裁判。

### F. 封面兜底（老板“无封面”+ 列表）

**根因**：v3 无 `CoverResolver`；`RemoteImage` 只读 `track.coverURL`；酷我榜/网易搜索/酷我搜索本就 nil；收藏/最近/播放页快照 nil 永驻；模块行 nil 时隐藏封面槽。旧版用跨源严格匹配 `CoverResolver`（QQ→酷狗→网易→iTunes，3 并发、缓存、死链 TTL）+ `CoverImageCache` 重试；封面展示用固定槽占位。

**方案**（按 `m8-6-cover-audit.md` 定稿）
- F-1 一套 `CoverEngine`：JZCore 纯匹配规则（复用 `IdentityEngine`/`RecordingRef` 严格歌名+歌手+版本，不另写包含匹配）、JZDomain 端口 `CoverResolving`、JZNetwork/Platform live 实现（复用现有四家搜索适配器，顺序/超时/并发 3/内存+磁盘缓存/死链 TTL/单飞）；缓存键 `title|artist`；不碰账号/cookie。
- F-2 `TrackArtwork` 视图：固定槽位（行 52 / 模块 46 / 卡 104 / 播放页等），先读已有 URL，失败/为空则走 `CoverResolver`，再占位；播放页/MiniPlayer/最近卡/收藏/搜索结果/导入歌单/本地导入统一接入；`RemoteImage` 只负责加载。
- F-3 请求预算：仅对可见缺失封面触发；并发 ≤3；每源超时 ~2.5s；成功/失败缓存；不重试风暴；不阻塞列表；离线/失败占位；可配开关（如请求过多可关闭）。不新造第二套缓存/身份。
- F-4 行布局绝不因无封面隐藏槽（A-4/A-8）。

**判据**
- **F-1** 《你比从前快乐》《两难》、酷我热歌榜、发现最近卡、播放页/MiniPlayer 等有封面（旧版能补的都应补到）；或若确实无匹配，显示统一占位且槽位不跳；不出现错歌封面（严格身份闸；单测反例）。
- **F-2** 模块行酷我/网易/B站都固定 46 槽、文字起点一致；列表行无封面不缩不跳。
- **F-3** 缓存命中不再请求；死链标记 TTL；并发≤3；单源超时；离线失败不崩不假图；请求数/耗时证据（真机诊断/日志）。
- **F-4** 单测：匹配通过/拒绝（不同歌手、现场/翻唱、DJ/片段、长短标题）；缓存/死链/单飞；UI/真机截图对照（旧版 vs 新版）。

### G. PM 未点名差异（`m8-6-pm-audit.md` 已并入）

**Top 10（按影响）**
- **G-1 搜索提交后键盘不收起**：`SearchHeader` 显式 `focused = true`，结果被压到 ~1.5 行；旧版提交先收键盘。修：显式提交（按钮/回车）后 `focused = false`；更新 `SearchFocusUITests`；真机确认。
- **G-2 平台长名**：已并入 A-6（行胶囊 + 播放页事实胶囊都改短名；`ShareText.displayName` 保留分享）。
- **G-3 下载页空态丢导入 CTA**：空态只有“还没有下载的歌”；导入藏在右上角无文字「⋯」。修：空态恢复「导入本地音乐」主按钮 + 引导；非空态可在保存位置行右侧加「导入」入口（或菜单文字化）；导入页/空态文案对齐旧版。
- **G-4 下载保存位置重复路径**：`JZ 音乐/Download/Music › Download/Music`，弹层只见 `Download/Music`。修：单一 breadcrumb 生成器：`JZ 音乐 › Download/Music`（自定义时目录名），头部/弹层/设置统一。
- **G-5 发现榜单行退化**：已并入 A-4（固定 46 槽、play 三角、medium、槽 60、rank 26）。
- **G-6 计数自相矛盾/重复**：歌手页头部「共 20 首」vs 底部「已显示 20 / 1705」；网易榜「共 100 首」重复两行。修：`DiscoverListScaffold.countRow` 由页面传口径；歌手页显示已加载/总数或隐藏；header 已有总数时不再重复；筛选时保留「筛选后/全部」。
- **G-7 下载行信息层级**：右列只剩状态点+时长，音质/体积/“下载完成”落到底部第三行。修：回旧版右列两行（状态点+时长 / 音质·体积），状态行保留独立命中区；已完成去掉“下载完成 · ”；保 `downloads.row.status` 断言。**需拍板**。
- **G-8 搜索状态行暴露内部口径**：去掉「合并 80 条 · 去重 7 条」，回旧版四家短名+条数，失败/空显式；需要总数写「共 N 首」（`rows.count` 口径）。
- **G-9 名次两套**：已并入 A-1（`%02d`、宽 26、右对齐）。
- **G-10 最新单曲**：标题前 3 个叠放 22pt 圆头像；卡片右下 play 三角；面板可回模糊封面底（注意深色对比）；meta 回标题同行“每日更新”。修/或按拍板。

**次优先（S1–S8）**
- S1 下载页缺“定位当前播放”（旧版有，收藏页已有）；建议复用 `JZListLocator` 接到下载页。
- S2 设置「外观」组标题与行内标签重复；改行内标题为「主题」或去重。
- S3 发现搜索胶囊「四家一起找」由珊瑚强调色变次色；改 `Palette.accent`。
- S4 侧栏仍是直角纯色面板，旧版圆角 20/阴影/纸浮底（U23）；可按旧版补。
- S5 写回入口过深（编辑多选→⋯→写回）；建议编辑态底栏加「写回(N)」或 ⋯ 加「写回全部…」；**需拍板**。
- S6 搜索历史层级：已并入 B-2（恢复 sectionTitle 标题 + FlowLayout + 15pt）。
- S7 下载首行上方偶发珊瑚细线（证据不足，列待复现，不定性）。
- S8 识曲/助眠/关于/侧栏录屏未打开：由各专项 + 真机走查补。

**本轮建议**：Top 10 全修（除 G-7 按拍板、G-10 微调）+ S2/S3/S6；S1/S4/S5 视时间/拍板纳入或登记下一轮。不扩成全量重做。

### H. 旧数据迁移（待拍板，可能触及 M9 边界）

- 盘上旧数据：`Documents/downloads.json` 688 首（27.38GB，`Download/Music` 688 个文件）；`favorites.json` 252 首；`recent_songs.json` 50 首；`my_playlists.json` 1 个歌单 733 首。v3 新记录目前空（Downloads/Favorites 空、Data/ImportedPlaylists 缺）。
- 方案 A（建议最小）：只恢复旧歌单（E，支撑“导入歌单”）+ 新导入；旧下载/收藏/最近留给 M9；在交付说明如实写。
- 方案 B：本轮正式接线迁移（至少旧歌单；或全部 4 类）；动启动/迁移 UI/数据，风险大但体验完整。
- 方案 C：都不迁（旧歌单也不可见）；用户重新导入。

---

## 2 判据总表（验收口径）

| 域 | 判据 | 证据 |
|---|---|---|
| A 列表/反馈/心形 | L-1…L-5 | 本机单测/UI frame/截图/60fps 录屏/真机 |
| B 搜索联想/历史 | S-1…S-4 | 单测/UI/真机截图 |
| C 助眠入口/首播 | Z-1…Z-6 | 单测/UI/真机计时/录屏/诊断 |
| D 本地导入 | I-1…I-9 | 单测/UI/真机录屏/log/pull/哈希 |
| E 歌单导入 | P-1…P-7 | 单测/fixture/UI/真机四平台/新闸/裁判 |
| F 封面 | F-1…F-4 | 单测/UI/真机截图/诊断 |
| G PM 未点名 | 待并入 | 待并入 |
| 全局 | 现有 28 闸+28 考 / logic 基线只增不减 / UI 全量 0 failed 0 skipped / IPA 审计 / 旧线冻结 / 独立裁判 | CI 四绿 + 证据包 |

---

## 3 待老板拍板（一次问清；推荐在前）

1. **列表对齐范围**：A 全部歌曲列表（标准行 + 发现首页模块 + 队列 + 下载 + 识曲版本 + B站整页）【推荐】 / B 仅标准行 + 发现首页模块（队列/下载/识曲版本下一轮）。
2. **词条完整**：A 对齐旧版（80pt、短平台名、单行副行；长专辑仍可能省略号，但可用宽恢复旧版）【推荐】 / B 副行最多 2 行、行高自适应（长词条完整，但行高不再恒定 80） / C 副行只显示歌手。
3. **收藏心形**：A 精确旧版：列表/迷你 16、播放 20【推荐】 / B 折中 18/18/20 / C 保持 22。
4. **封面兜底**：A 恢复统一跨源兜底（会为无封面歌多发搜索请求；并发 3/缓存/严格身份）【推荐】 / B 只固定占位，不再搜索（酷我热榜等仍无图） / C 只播放页/收藏补，列表不补。
5. **助眠预取**：A 组合并行+加载态+进页预热当前分类和 6 套内置组合层（约 10–20MB/首进；蜂窝也预热）【推荐】 / B 只预热当前分类（约 6–11MB） / C 不预热，仅并行+加载态（单层冷首次仍数秒） / D 仅 Wi-Fi 预热（你现在手机走蜂窝热点，不会触发）。
6. **旧数据**：A 只迁旧歌单（733 首）+新导入；旧下载/收藏/最近留给 M9【推荐】 / B 本轮把旧歌单+688 下载+252 收藏+50 最近一起迁移 / C 都不迁（旧歌单也不可见，需重新导入）。
7. **PM 未点名项**：A Top 10 全修 + S2/S3/S6（推荐）/ B 只修 Top 10 中 P1（G-1/G-3/G-4/G-6/G-8）+ 明确项，其余列下一轮 / C 本轮完全不碰 PM 未点名项。另：S1 下载定位、S4 侧栏外观、S5 写回入口是否也本轮做？（默认：S4 顺手做；S1/S5 时间允许再做，否则登记）
8. **搜索提交后键盘**：A 对齐旧版，提交即收起【推荐】 / B 保留键盘方便连续改词。

**拍板结果（2026-12-21，全部按推荐）**：1A 全部歌曲列表纳入；2A 对齐旧版 80pt + 短平台名 + 单行副行；3A 心形 16/16/20；4A 恢复统一跨源封面兜底；5A 预热当前分类 + 6 套内置组合层（蜂窝也预热）；6A 只迁旧歌单 733 首，下载/收藏/最近留 M9；7A PM Top 10 全修 + S2/S3/S6（S1/S4/S5 登记下一轮）；8A 搜索提交即收键盘。

---

## 4 实施分工与写入边界（拍板后启动）

> 原则：共享文件先到先得；跨人改动先发消息；一次只动一类风险（UI/交互 vs 导入/网络 vs 助眠/播放），分开提交、分开出包/验证。

| 工作包 | 负责人 | 主要写入 | 依赖/交接 |
|---|---|---|---|
| UI 行契约 + 列表/反馈/心形/首页模块/队列/下载/识曲版本 | `list-impl` | `JZUI/RowButton.swift`、`JZUI/DesignTokens.swift`、`JZCore/VisualPolicies.swift`、`Library/SongRow.swift/FavoriteButton.swift/FavoritesScreen/RecentPlaysScreen`、`SearchResultRow`、`DiscoverCards/DiscoverPagedRows/DiscoverHomeSections/DiscoverBilibiliSection`、`DiscoverListScaffold`、`Recognize*`、`DownloadRow`、`QueueSheet`、`MiniPlayerBar`、`QuickActionsRow`、相关 tests | 与 cover 交接 `TrackArtwork`；与 playlist-ui 交接 DiscoverHomeSections；与 sleep 交接 DiscoverScreen（sleep 先做入口） |
| 搜索联想/历史 | `search-impl` | `SearchModel/SearchScreen/SearchHistoryChips/SearchHeader`、新 `FlowLayout`、`SearchEngine.suggest`/`Suggestion`、相关 tests | 独立；仅改 Search 文件 |
| 助眠入口/并行/加载态/预取 | `sleep-impl` | `DiscoverScreen`（仅入口）、`RootShellView`（入口参数）、`RootViewModel`、`Sleep*`、`SleepCopy`、`SleepUITests`、G26/文档相关 | 先完成入口移除并通知；再并行/预取 |
| 本地导入 | `import-impl` | `JZDomain/LocalLibrary/**`、`JZPlatform/LocalLibraryLive/DownloadFileWriter`、`LocalLibraryModel/ImportSheet`、`TagContainerEditor`（读标）、`FailureCopy`、import tests/UI | 独立；与 cover 在封面旁车交接 |
| 歌单导入核心 + 四适配器 | `playlist-core` | 新 `JZCore/ImportRules/Policies/Copy`、`JZDomain/PlaylistImport/**`、`JZNetwork/PlaylistImport/**`、`HTTPResponse.finalURL`、`ImportedPlaylistSnapshotReader`/Migration 时间、tests | 冻结接口；与 UI 用 `PlaylistImportServing`、`ImportedPlaylist`、`ImportedPlaylistSummary` 契约 |
| 歌单导入 UI + 接线 | `playlist-ui` | 新 `PlaylistImportModel/ImportPlaylistScreen/MyPlaylistsScreen/ImportedPlaylistDetailScreen/DiscoverHomeMyPlaylistsSection`、`DiscoverHomeSections/DiscoverScreen/DiscoverModels/AppContainer+Discover/Settings*/RootShellView/JZMusicApp/FeatureFactory`、UI tests | 依赖 core 接口；与 sleep 交接 RootShellView/DiscoverScreen；与 list 交接 DiscoverHomeSections |
| 封面引擎 + TrackArtwork | `cover-impl` | 新 `CoverRules/CoverResolverLive/TrackArtwork`、`RemoteImage` 相关、App 注入、`RecentCard`/`Player`/`MiniPlayer`/`Recognize`/导入歌单接入、tests | 先交付 `TrackArtwork` API 给 list-impl；App 注入与 playlist-ui 交接 |
| PM 未点名修 | `pm-impl` | 待报告；避开已分配文件，先报清单再领 | 报告后定 |
| 集成/构建/真机/裁判/交付 | lead | 冲突裁决、全量 verify、CI、IPA、真机、证据、裁判、发群 | — |

**冻结合约（实现前由 lead 写进各任务）**：
- `TrackArtwork(track: DisplayedTrack, side: CGFloat, cornerRadius: CGFloat, fallbackURL: String? = nil, identifier: String? = nil)`（JZFeatures/Shared 或 JZUI+JZDomain 兼容位置）；内部先 `RemoteImage` 再 resolver 兜底。
- `CoverResolving` 协议 + `CoverQuery`（title/artistLine/album/platform/directURL）在 JZCore；live 在 JZNetwork（需用搜索适配器；如 JZNetwork 内已有适配器可直接用；若需 JZPlatform 则调整 target 依赖，先报 lead）。
- `PlaylistImportServing`（start/summaries/playlist(id:)/importLink/remove/removeAll/updates/importProgress）+ `ImportedPlaylist`/`ImportedPlaylistSummary` 在 JZDomain；UI 只依赖接口。
- `SongRowLayout` 常量与 `JZRowShell` 在 JZUI/JZCore；list 页只调用不复制。
- 搜索 `Suggestion` 扩展字段须兼容现有调用/测试（默认值）。

---

## 5 验证与交付（土豆姐五件套）

1. **边界表/功能地图/评测集**：更新 `docs/ios/SIMULATOR-VERIFY-MATRIX.md`（本轮新增：行高/反馈/心形、搜索联想/历史、助眠入口/首播/预热、导入安全/批量/读标、歌单四平台/模块/详情、封面；回归矩阵）。
2. **判据先红后绿**：各模块先补断言/UI 用例并确认当前红；再落码；再跑受影响项（最终候选按验收台账补齐，见 `private-music-dev-loop`）。
3. **本机闸**：`bash tools/dev/verify.sh`（28 闸+28 考 + Swift 测试 + 基线只增不减）；新增闸（列表/短名/封面槽/歌单导入）+ 考试 + 变异演练。
4. **CI 四 job**：gates / logic / simulator（UI 全量 0 failed 0 skipped）/ ipa；IPA 审计；出包闸三件套（工作区干净、commit 动 iOS、主二进制与上一版不同）。
5. **真机**（USB + 全能签无线传输，串行排队）：
   - 装最终候选包；新建/清理测试数据后按判据跑：发现/列表/反馈/心形（60fps 录屏）；搜索联想/历史；助眠入口/冷/暖/组合计时（录屏音轨 + 诊断）；本地导入（外部 1/2 首、App 目录认领、取消、错误、覆盖保护、批量、FLAC）；歌单导入（四平台 + 短链 + 重导入 + 删除 + 重启 + 断网详情）；封面（你比从前快乐/两难/酷我热榜/最近/播放页）；PM 未点名项。
   - 保留旧数据不碰（除批准的测试文件/迁移）；证据：截图/录屏/诊断/容器 JSON/哈希。
6. **证据包** `evidence/v3-M8-6/`：criteria 命令+退出码+日志、git、截图/录屏 sha+captured_at、declarations；`manifest.json`。
7. **独立裁判**（未参与开发）：盲审 manifest/证据，PASS 才交付；FAIL 按 MUST_FIX 修，只重跑受影响/未验收项，最终交付按验收台账补齐。
8. **交付**：最终 IPA 归档 `releases/` + `CHANGELOG.md`；仅在判据全过 + 裁判 PASS 后由 `tools/notify/lark.py --file <最终 IPA>` 发 IPA 发布群（workflow 没有 `notify` 输入；沿用 run102 实发口径），发后 `lark_fetch` 复核；更新 FR-TRACE/计划/索引/README；如实列未验/缺口。

---

## 6 风险与未知（初版）

- 列表行高改 80 会影响大量 UI 滚动辅助/可见行数断言；需完整跑模拟器（约 90 分钟）并逐条修辅助，不改行为判据。
- 封面兜底会增加搜索请求（每条缺失最多 4 源）；若真机出现请求风暴/卡顿，需降级为仅特定页面或缓存预取；需网络预算。
- 助眠预取改变缓存状态，M7 真机证据/UI 断言（缓存 MB）需重基线；30s 冷单层仍受 CDN TTFB 限制（真机 3.47s 样本）；若老板要求冷单层 ≤1s，需要镜像/内置（另行拍板）。
- 歌单导入四平台接口/短链存在外部变化风险（酷狗 gcid H5 5.4s、QQ/网易短链未复测；403/429 即停）；真机若某平台不可用，按失败明确提示、不伪造成功，并登记。
- 本地导入批量/大文件（27GB 旧曲库）不测试全量搬运；严格不碰老板旧 700 首（除唯一测试名/App 目录认领只读小样本）。
- 迁移若选 B 会动 M9 边界/启动顺序，风险大；建议 A（只旧歌单）或等 M9。
- PM 未点名项可能超出本轮可交付范围；P0/P1 纳入、P2 登记，避免无限扩面。

---

## 7 r104 修复循环（2026-12-21 17:15–18:15；commit `d7e1fb37`）

触发：① 老板真机回访新问题（播放页背景只铺安全区/没占满整屏；下载页保存位置截断）；② 独立裁判 r103 首轮 FAIL（M1–M9）。

| 项 | 修复 | 验证 |
|---|---|---|
| 新问题 N1 播放页整屏 | `PlayerBackdrop` 从 `page.background` 提到 `PlayerScreen.root` 根层 ZStack + `.ignoresSafeArea()`（保留歌词态双击回封面） | G33 R9 + 3 红样本；r104 模拟器截图（待 artifact）；真机（老板 18:11 豁免） |
| 新问题 N2 下载路径截断 | `locationRow` 间距/内边距收紧 + 路径 `minimumScaleFactor(0.85)`+`layoutPriority(1)` | G33 R9；r104 模拟器截图/代码；真机（老板豁免） |
| 裁判 M1 QQ taoge | QQ 分支允许 `taoge.html`（仍只认 id/disstid/songlistid；拒 songDetail 等）；taoge 长链/分享文案/短链落地测试 | `PlaylistImportRulesTests`/`PlaylistImportEngineTests`；1658/0；真机（老板豁免） |
| 裁判 M2 助眠首层先响 | `prepareLayer` 成功即 `updateTicker()`；`SleepEngineTests` 在慢层仍 preparing 时 `advance(0.2)` 断言首层 mixer 音量 >0 | 1658/0；真机组合录屏（老板豁免） |
| 裁判 M3 锁屏封面串图 | 新增 `NowPlayingArtworkPolicy`（title/artist/album/artworkURL 四元组匹配）；provider 先过策略；3 条单测（r105 改 URL 归一 + 补本地旁车测试，共 4 条） | `NowPlayingArtworkPolicyTests` 4（r105 CI 通过）；真机锁屏（老板豁免） |
| 裁判 M4 下载行亮带 | `JZRowShell`/`JZRowButton` 可选 footer（不进主 Button 朗读），亮带罩主行+尾注；`DownloadRow` 状态条作 footer | G33 R9（`footer: AnyView(statusLine)`+红样本）；UI 用例 r116 149/0/0 通过；真机亮带 r106 复验（r104 豁免已撤回） |
| 裁判 M5 恰好 1000 | Kuwo/Kugou 收满 1000 先判 total ≤ maxSongs 不标截断；适配器测试加 1000/1001 边界 | 适配器测试 14 条；入 CI logic |
| 裁判 M6 适配器测试 | 迁入 `ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/`（14 条）；`tools/dev/run_adapter_tests.sh` 最小 JZNetwork 包执行；接入 `verify.sh --logic-only`；`min_adapter_tests=14` | **r104 CI 失败+假绿**（macOS：缺 `.macOS(.v14)` + bash 3.2 `$EXIT）` unbound/trap；CI 日志 09:52:45 实证）→ **r105 修**：`${EXIT}`、trap 保码、`.macOS(.v14)`、失败打印日志、verify 校验成功汇总、`run_adapter_tests_selftest.sh`（999 必红）、workflow paths/日志 artifact；本机 14/0 + 自检过；**r105 CI logic 已证 14/0 + 自检** |
| 裁判 M7 身份 | r104 commit `d7e1fb37`；新 CI run `50773385577`；IPA `JZ-Music-v2.5.3-d7e1fb3-r104-ios-unsigned.ipa`（6,595,771 B，sha256 `3A922AE0…`，audit 16/16） | `evidence/v3-M8-6/ci/r104/`、`ipa/ipa-audit-r104.json` |
| 裁判 M8 文档/证据 | manifest/verdict/cleanup；矩阵/FR/README/REPEAT 回填；Cover 拆分 12；首声改「UI 2.4s 进入正在播放（首声未录音）」；M-G5 改待复审；REPEAT 重号/19 修正；老板豁免登记 | `evidence/v3-M8-6/`、各文档 |
| 裁判 M9 CI 149 | r104 simulator 被 r105 按 concurrency 取消；最终以 **r105** 149/0/0 + `v3-uitest.log` + `v3-simulator-evidence` 归档为准 | `ci/r105/`（待补） |

**老板豁免（2026-12-21 18:11）**：新包真机复验与清理本轮不补（原话选项：「不方便，先用模拟器/代码/单测证据，真机这轮不补」）；所有 r104 新修复/真机补验项如实标「未验（老板豁免）」，以代码+单测/闸+模拟器证据为准。

**下一轮入口（登记）**：S1/S4/S5（搜索失败态/范围/翻页/清空等真机细项）、原唱/翻唱徽标、行 inset 单源 `SongListSurface`、播放页背景消费 `CoverResolution`、封面预算口径（2 腿 vs iTunes 2 次 HTTP）、App 认领重复项/报告可见性、旧下载/收藏/最近迁移（M9）。

### r105 复修（2026-12-21 18:35–18:45；裁判复审 R1/R2）

- **R1 适配器 CI 假绿**：r104 CI logic 真实通过 1658/0；适配器 14 条在 macOS 失败（生成包缺 `.macOS(.v14)`），且 `$EXIT）` 被 bash 3.2 并入变量名 + EXIT trap 吞退出码 → 脚本 0 假绿。r105 修：`${EXIT}`、`cleanup(){ local status=$?; ... exit $status; }`、生成包 `.macOS(.v14)`、失败打印 `adapter-tests.log` tail、`verify.sh` 校验「执行 N 条适配器测试」汇总、`run_adapter_tests_selftest.sh`（基线 999 必红）、workflow paths + 失败 artifact 含 `adapter-tests.log`。本机 `verify.sh` exit 0（1659 + 14 + 自检）；**r105 CI logic 已证**（`执行 14 条适配器测试（基线 14），0 失败` + `✔ 适配器 runner 自检：基线不满足时必红（exit 1）` + `✅ 判据全过`）。
- **R2 M3 本地旁车误拒**：`NowPlayingArtworkPolicy` 原串比对会误拒含空格/CJK 的本地旁车（`PlaybackEngine` 用 `URL(string:)` 百分号编码）；r105 改为 `item.artworkURL == current.coverURL.flatMap { URL(string: $0) }`，补本地旁车空格/CJK/`file://` 测试；1658→1659。
- r104 的 simulator（149）因 r105 推送按 concurrency 取消；最终以 r105 run 四绿（含 149/0/0）为准。

### r106 修复循环（2026-12-21 21:00–21:10；老板重新接手机后真机复验发现）

- r105 真机复验：**N1 整屏背景成立**（状态栏/底部不再是纯黑；`02-player` 顶部 y=100 采样 `(53,81,115)` vs r103 `(0,0,0)`；`y=2480` `(20,27,35)` vs `(0,0,0)`）；**N2 保存位置完整**（`14-downloads`：`保存位置 > JZ 音乐 > Download/Music` 一行可见，导入/编辑同排）。A/B：r103 顶栏 chevron/更多/收藏/音源正常。
- **r106 新问题（r105 引入）**：播放页顶栏 chevron/更多与快捷行「收藏/音源」**消失**（居中标题/下载/歌词/播放键仍可见）→ 根因：N1 把 `PlayerBackdrop` 放成根层 ZStack 兄弟，把 `GeometryReader` 宽度撑到约 2× 屏宽，两侧元素被挤出屏幕（居中元素看似正常；纯单测/像素看不出）。
- **r106 修**：`PlayerScreen.root` 改回 `GeometryReader { page }` 结构，背景挂**根层 `.background(PlayerBackdrop(...).ignoresSafeArea())`**（不参与布局、可铺到状态栏/Home Indicator）；G33 R9 扩：禁 `PlayerBackdrop` 进 `page`、禁根层 `ZStack { PlayerBackdrop`，考卷改 41 红+1 绿+1 skip；REPEAT 新增 41。
- 真机复验：r106 IPA 装回后核对 chevron/更多/收藏/音源、整屏背景、下载路径；详见 `evidence/v3-M8-6/device/README.md` §8。

**r105 CI simulator 结果（run `50782777355`，`completed/failure`，18:59–21:11）**：147/149 通过，2 条失败均为**测试代码问题**，r106 已修：
1. `SleepUITests.testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads`：期望「缓存 21.0 MB」，实际「缓存 21 MB」（`ByteText.megabytes` 整数不带小数；真机 r103 亦「缓存 35 MB」）→ 断言改 21/25 MB。
2. `DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows`：「无 IMP 时不应出现我的歌单」失败 → 同一 `app` 实例的 `launch()` 只累加 `launchEnvironment`，前序 `testMyPlaylistsModule...` 的 `JZ_DEMO_PLAYLIST_IMPORT=1` 泄漏进离线用例；`launch()` 改每次重置 `{JZ_DEMO, JZ_SKIP_SPLASH}` + extras。
- r105 simulator artifact `v3-simulator-evidence` 的 `player-cover.png` 显示 4 个快捷按钮与顶栏都在（模拟器背景黑、封面未参与布局），**真机封面加载后**才出现 r106 修的宽度溢出——说明该回归只有真机 + 真实封面可复现。
- r105 的 `v3-uitest.log`、simulator 日志、`v3-simulator-evidence.zip` 归 `evidence/v3-M8-6/ci/r105/`；**r105 不作最终证据**。


**r106 真机复验 + 清理（2026-12-21 20:44–22:03；老板重新接手机）**：
- r105 真机：N1 整屏成立（顶部 y=100 `(53,81,115)` vs r103 `(0,0,0)`；底部 `(20,27,35)` vs `(0,0,0)`）；N2 路径完整；**暴露新回归**：顶栏 chevron/更多 + 快捷行收藏/音源出屏（根层 ZStack 背景撑宽页面）。r106 改根层 `.background(PlayerBackdrop(...).ignoresSafeArea())` + G33 R9 扩；真机 `02-player` 四键/顶栏全回、chevron 可关。
- r106 真机：N1/N2 成立；M1 QQ taoge → 102 首（替换置顶）；M2 雨夜预设 ~0.35s 进入正在播放（3）；M4 录屏 f18 亮带整行 `x≈35..835,y≈1340..1546` 含状态条 `y≈1500..1539`；M6 gcid → 418 首、逐条删 4 个测试歌单（留网易 733）、同 id 重导替换；点状态条延迟进播放页。
- r105 CI 149 失败 2 条测试 bug（Discover `launchEnvironment` 泄漏、Sleep 缓存 21.0 MB 格式）→ r106 修；r116 149/0/0 最终通过。
- 清理（22:00–22:03）：测试歌单 5→1（网易 733）、测试下载 2→0、`JZ-test.ipa`/`M86测试`/根夹具/`诊断`/`.Trash`/`Cache`/test Data 删除；旧 5 JSON 哈希 = pre、`Download/Music` 688；重启无 mini player、发现页干净（`50-clean-home.png`）。详见 `evidence/v3-M8-6/device/post/cleanup.md`。

### r107 修复循环（2026-12-22 00:10–00:25；r106 CI 149 失败 3 条测试 → 只改 UITests）

r106 CI `50810913269`：gates/logic/ipa 绿；simulator **failed**（21:43:48–23:50:34，127min）：`Executed 149 tests, with 3 failures`、146 通过、0 skipped。三条均为 **UI 测试代码问题**，产品源码零改动（r106 真机证据可复用；r107 IPA 与 r106 应用代码相同）：
1. `SleepUITests.swift:146` 第三处「缓存 25.0 MB」→「缓存 25 MB」（`ByteText` 整数不带小数；127/136 已改，漏第 146 行）。
2. `DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows`：**根因不是 env 泄漏**（r106 日志证明旧进程已 terminate、`JZ_DISCOVER_FAIL=all` 生效）；真因是前序「我的歌单」demo 用例播放的 `Demo 我的歌单曲 NNN` 落库 `RecentPlays`，离线页「最近播放」合法显示它，全局 `hasText("我的歌单")` 误命中。修：排除最近播放区块（`ignoringRecent: true`）+ 直接断言 `discover.section.myPlaylists` / `discover.myPlaylists.card` 不存在；`testModulesAppearInD09Order` 同步收窄。
3. `testBilibiliPeriodSheetSwitchesPeriod`：`scrollFromTopToHittable` 对懒加载中 frame 无效的元素读 `isHittable` 抛 `Activation point invalid`；新增 `isHittableSafely`（exists + frame 宽高>0/坐标有限才读 isHittable），无效继续小步滚。
- 另：`tools/dev/phone_tool.py paste` 修 `PasteboardService.set`→`set_text`（非产品；r106 真机 taoge/gcid 粘贴用）。
- 待：push r107 → 新 run gates/logic/ipa/simulator 149/0/0；r106 失败证据保留在 `ci/r106/`；最终 manifest 以 r107 为 product commit、r107 IPA 为准，真机证据注明 r106/r107 应用代码相同。


### r108 修复循环（2026-12-22 02:35–02:50；r107 CI 149 失败 2 条 → 只改 DiscoverUITests 辅助）

r107 CI `50844060960`：gates ✅（00:19）、logic ✅（00:23）、ipa ✅（00:44；r107 IPA 6,594,348 B / `D64E5680…` / audit 16/16；`JZMusicHelper` sha256 同 r106 `D78A8ADD…`）；**simulator failed**：`Executed 149 tests, with 2 failures`（147 通过/0 skipped）：
- `testBilibiliPageSearchNoMatch`（`DiscoverUITests.swift:2344`）：`isHittableSafely` 在 `exists` 后读 `frame` 时元素已卸载 → `No matches found`；
- `testShuffleDoesNotAutoOpenPlayer`（:2416）：`revealAndTap` 对底部懒加载 `discover.viewAll.kuwoHot` 直接读 `isHittable` → `Activation point invalid`。
- r106 失败的 BilibiliPeriod / offline / Sleep 三条在 r107 均通过（证明 r107 修法有效）；r107 暴露的是**同一类测试辅助竞态**在底部懒加载模块的另两个点。
- r108（只改 `ios-v3/UITests/DiscoverUITests.swift`）：`stableFrame`（exists→等 0.4s→再 exists→读 frame；坐标无效返回 nil）；`isHittableSafely` 基于它；`scrollFromTopToHittable` 两遍扫描（下扫→回顶→再下扫）；`revealAndTap` 不再直接读 `target.frame/isHittable`；`revealMyPlaylistsCard`/`tapArtistsChip` 同步；`assertNoForbiddenModules` 的「我的歌单」排除最近播放。产品代码不变（r106 真机/清理证据继续复用）。
- 待：push r108 → 新 run 149/0/0。


### r109 修复循环（2026-12-22 02:42–02:55；r108 CI logic 偶发红 + Discover 残留辅助）

r108 CI `50870036084`（head `9a0584de`）：gates ✅；**logic failed**：`Executed 1659 tests, with 1 failure`——`HeartbeatPlayRecorderTests.testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted`（HeartbeatSignalStoreTests.swift:410「新曲已开 open」）；simulator/ipa **skipped**（被 logic 挡下，未跑）。属既有测试等待竞态（切歌后 A 关闭事件落盘 vs B 开 open 两段异步；`waitEvents(store,1)` 后直接读 `hasOpenEvent`；本机 11/11 过）。
- r109（只改测试，产品零改动）：
  1. `HeartbeatSignalStoreTests.swift:409` 断言前改 `await hasOpen(recorder)`（waitUntil `hasOpenEvent`）；本机 `swift test --filter HeartbeatPlayRecorderTests` 11/11。
  2. 按裁判建议把 Discover 残留直接 `frame/isHittable` 换安全版：`hittableElement`/`hasHittableElement`/`scrollToHittable` 过滤用 `isHittableSafely`；`revealBySmallDrag`/`reveal` 用 `stableFrame`；`revealMyPlaylistsCard` 循环用 `isHittableSafely`。
  3. r108 的 149 未跑（跳过），r109 新 run 重新等 149/0/0；产品代码同 r106，真机/清理证据复用。


### r110 修复循环（2026-12-22 05:25–05:55；r109 simulator 仅 1 条 Downloads 慢 runner 红）

r109 CI `50872021742`：gates ✅、logic ✅（1659/0 + 14/0 + 自检；Heartbeat 等待修复通过）；**ipa job 被 GitHub 取消**（零 step、从未分到 runner，非手动/concurrency；simulator 结束后需 rerun 单 job）；simulator **failed 1 条**：`Executed 149 tests, with 1 failure`（148 通过、0 skipped）——`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable`「没有温柔行」（97.8s；r106 69.6s / r107 65.5s 同用例均过）。**r108/r109 的 Discover 辅助加固全部生效**：r107 的 BilibiliPageSearchNoMatch/Shuffle 与 r106 的 BilibiliPeriod/offline/Sleep 均通过。
- r110（只改 `DownloadsUITests.revealRow`）：先等 `downloads.search` + 至少一行出现，`stableFrame`/`isHittableSafely` 判定与纠偏；回顶 8 步、扫描 `swipes+6` 步；不依赖单次快照。产品零改动（仍同 r106）。
- 待：push r110 → 新 run 四 job；若 simulator 149/0/0 且 ipa 绿（注意 ipa 若再被 runner 取消则 rerun 单 job），文档/manifest 收口后裁判最终 PASS。


### r111 修复循环（2026-12-22 05:35–05:45；r110 logic 偶发 + r110 编译错误）

r110 CI `50902684058`：gates ✅；**logic failed**（`Executed 1659 tests, with 1 failure`：`HeartbeatEngineTests.testDiagnosticsCoverPickPlanPrefetchFallbackDislikeRestoreColdstartMode` 读 `heartbeat.plan:done` 抢跑）；ipa/simulator skipped（未跑 149）。另 r110 的 `DownloadsUITests.revealRow` 改写**误删 `listBand()`/`dragList`**（`swiftc -parse` 只查语法未查符号；gates/logic 不编译 UITests，simulator 才会暴露）→ 本轮一并修。
- r111（只改测试，产品零改动）：
  1. `HeartbeatEngineTests`：`testDiagnosticsCover...` 的 `waitForUpcoming(1)` 后加 `waitForPlanningIdle()`；`testPlanRunsAfterTrackStart...`、`testFallbackWaitThenLivePlan...` 的 `plan:done` 断言前同样加；本机 `HeartbeatEngineTests` 38/38。**注意**：`testShortlistFallsThroughToNextCandidate`/`testPoolFallsThrough...` 不能加（等待会让 lookahead 再跑一轮，prefetch 计数 2→4、6→9；已回退并本机验证）。
  2. `DownloadsUITests`：恢复 `listBand`/`dragList` 原实现；`revealRow` 保留 r110 的等布局 + `stableFrame`/`isHittableSafely`；`target.isHittable` 改 `isHittableSafely`。
- 待：push r111 → 新 run；gates/logic/ipa/simulator 全绿；ipa 若再被 runner 取消则 simulator 结束后 rerun 单 job。


### r112 修复循环（2026-12-22 08:00–08:15；r111 simulator 2 条测试红）

r111 CI `50905119592`：gates ✅、logic ✅（1659/0 + 14/0 + 自检）、ipa ✅（r111 6,594,369 B / `A081CD8F…` / audit 16/16；可执行 `D78A8ADD…` 同 r106）；**simulator failed 2 条**（147 通过、0 skipped）：`DiscoverUITests.testNeteaseSubRowCloseKeepsSquareNeteaseSource`（`scrollToHomeElement` 返回后 `.exists` 瞬态 false）、`DownloadsUITests.testSwipeDeleteCompletedRow`（`revealRow("温柔")` 又红；r109 是 `testStatusLine...` 同句）。产品零改动。
- r112（只改 `ios-v3/UITests`）：
  1. `DownloadsUITests.revealRow`：去掉 210pt 窄带约束，只要求 `isHittableSafely`；方向按行中心相对屏心中点；保留等布局/稳定 frame；扫描 `swipes+10` 步（窄带导致拖一下从带下跳到带上、循环不收敛）。
  2. `DiscoverUITests`：两处 `scrollToHomeElement("discover.square.card")` 后改 `waitForExistence(6)` + 未到再扫 + `waitForExistence(10)`。
- 待：push r112 → 新 run 四绿；simulator 预计 ~10:15–10:30。


### r113 修复循环（2026-12-22 10:15–10:30；r112 simulator 2 条测试红）

r112 CI `50929414136`（attempt 2）：gates/logic/ipa ✅（r112 IPA 6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…` 同 r106）；**simulator failed 2 条**（147 通过、0 skipped）：`DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（r112 `revealRow` 去窄带时误删初始回顶；重试后目标在上方 → 一路向下滚）、`DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`（底部 `viewAll.bilibiliChart` 在 `stableFrame` 读 frame 抛快照异常——**同一底部懒加载元素第三次红**）。产品零改动。
- r113（只改 UITests）：
  1. `DownloadsUITests.revealRow`：恢复「先回顶 8 步」，再进入 isHittable 收敛循环（保留去窄带 + 稳定 frame + 屏心方向）。
  2. `DiscoverUITests`：新增 `scrollToBilibiliBottom()`（滚动中只读 exists → 停 1.2s → `waitForExistence`；失败则回顶再滚一次）；`testBilibiliModule...` 与 `openBilibiliPage` 改用它；`scrollFromTopToHittable` 删除（退役）。
- 结果：CI run `50953641121` attempt 1 gates/logic/ipa ✅；simulator `Executed 149 tests, with 1 failure`（148 通过、0 skipped；失败 `SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying` 第 109 行；r112 两条均 passed；完整日志 `evidence/v3-M8-6/ci/r113/v3-uitest.log`）→ r114 只改该用例延迟。


### r114 修复循环（2026-12-22 12:50–；r113 simulator 1 条测试红）

r113 CI `50953641121`（attempt 1）：gates/logic/ipa ✅（gates 29+29+pbxproj+旧线冻结/自检；logic 1659/0 + 14 适配器/0 + 自检；ipa r113 6,594,321 B / `EE31E165…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**simulator failed 1 条**（148 通过、0 skipped）：`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`（`SleepUITests.swift:109`「preparing 期间绝不能显示『正在播放』：正在播放（1）」，27.7s；同日 r107/r109/r111/r112 同用例 21.4–25.0s 通过）。根因：用例用 `JZ_SLEEP_DELAY_MS=1200` 制造 preparing 窗口，窗口内要做 3 次 XCUITest 查询；第 105/107 条已通过说明「正在加载（1）」与卡片「加载中」都出现过，慢 runner 下第 109 条前 1.2s 已到期、状态合法变为 playing。r112 的两条失败用例在 r113 均通过（`testBilibiliModuleDisplayIdentityAndQueue` passed；`testRetryFailedRowLeavesFailedGroup` passed 73.381s）。产品零改动。
- r114（只改 UITests）：`SleepUITests` `JZ_SLEEP_DELAY_MS` 1200 → 6000（留足 preparing 三条断言窗口；等待「正在播放（1）」timeout 8s 仍够）。
- 结果：CI run `50977384329` attempt 1 gates/logic/ipa ✅；simulator `Executed 149 tests, with 1 failure`（148 通过、0 skipped；失败 `DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`：`openBilibiliPage` 停稳后仍读底部 `viewAll` 的 `isHittable`/`stableFrame`，第 2357 行 frame 抛快照异常；r113 的 Sleep 准备窗口修复在该轮通过）→ r115 只改 `openBilibiliPage`。完整日志 `evidence/v3-M8-6/ci/r114/v3-uitest.log`。


### r115 修复循环（2026-12-22 15:25–；r114 simulator 1 条测试红）

r114 CI `50977384329`（attempt 1，head `5f783a05`）：gates/logic/ipa ✅（gates 29+29+pbxproj+旧线冻结/自检；logic 1659/0 + 14 适配器/0 + 自检；ipa r114 6,594,301 B / `c8800fca…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**simulator failed 1 条**（148 通过、0 skipped）：`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`（`openBilibiliPage` 停稳后仍对 `discover.viewAll.bilibiliChart` 读 `isHittable`/`stableFrame`（`DiscoverUITests.swift:2357` 读 frame 抛 `Failed to get matching snapshot`）；同一底部懒加载元素第 4 次（r106 Period / r107 PageSearch / r112 Module / r114 PageKindSwitch））。r113 的 Sleep 准备窗口修复在 r114 通过（`testPreparingShowsLoadingCopyAndAccessibilityThenPlaying` passed），r112 两条在 r113 通过。产品零改动。
- r115（只改 UITests）：`openBilibiliPage` 去掉 `viewAll.isHittable`/`stableFrame` 循环；`scrollToBilibiliBottom()` 后固定多滚 2 小步 + 停 1.2s → 只读 `exists` → `tap`；首次 wait 失败则回顶再只读 exists 扫一次。
- 结果：CI run `50999616910` attempt 1 gates/logic/ipa ✅；simulator `Executed 149 tests, with 2 failures`（147 通过、0 skipped；失败 `DiscoverUITests.testNeteaseSubRowFailureRetries` 与 `DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`：`scrollToHomeElement` 返回后懒加载 section 被回收；r114 的 Bilibili PageKindSwitch 与 r113 的 Sleep 准备窗口在该轮通过）→ r116 只改该辅助。完整日志 `evidence/v3-M8-6/ci/r115/v3-uitest.log`。


### r116 修复循环（2026-12-22 17:50–；r115 simulator 2 条测试红）

r115 CI `50999616910`（attempt 1，head `50493f64`）：gates/logic/ipa ✅（gates 29+29+pbxproj/旧线冻结/自检；logic 1659/0 + 14 适配器/0 + 自检；ipa r115 6,594,331 B / `4824ae19…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 13/16 同 r106；r115 最终包 15:55:43 全能签安装真机确认，数据保留）；**simulator failed 2 条**（147 通过、0 skipped）：`DiscoverUITests.testNeteaseSubRowFailureRetries`（第 1728 行「子行失败不应影响酷我卡片」，`scrollToHomeElement` 返回后 squareCard 瞬态消失；r111 同症状第 2 次）与 `DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`（第 466 行「发现页没有歌单广场查看全部入口」，同一 helper 返回后 viewAll 瞬态消失）。r114 的 Bilibili PageKindSwitch 用例在 r115 通过；r113 的 Sleep 用例继续通过。产品零改动。
- 根因：首页 `LazyVStack` section 首次进 AX 树可能只是视口外预取，`scrollToHomeElement` 检测到 `exists` 后即返回，停稳后该 section 被回收 → 调用方马上 `.exists`/`waitForExistence` 失败。
- r116（只改 UITests）：`scrollToHomeElement` 扫到目标后统一 `settleHomeTarget`（再小滚 2 步 + 停 1.2s，仍存在才返回）；新增 `homeElement`（目标不存在→回顶重扫最多两轮；目标已在树→先 settle 再返回）；两条红用例 + 同模式歌单广场 viewAll/子行 5 处改用 `homeElement`。
- 结果：CI run `51026584918` 最终 run_attempt 6 四绿（该 run 多次 rerun：attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；gates/logic 于 attempt 4 成功（19:12:12–19:15:36 / 19:22:08–19:26:29）、ipa 于 attempt 5 成功（19:43:22–19:47:54）、simulator 于 attempt 6 成功（19:59:07–22:22:24；UI 20:11:24–22:20:55）；attempt 1–6 记录见 `ci/r116/attempts/`，归档日志取自贡献成功的 attempt 4/4/5/6）；simulator `Executed 149 tests, with 0 failures`、0 skipped、`TEST SUCCEEDED`（测试执行 7646.893s，约 127 分钟）；r115 的 subrow retry / playlist detail 两条通过；归档 `evidence/v3-M8-6/ci/r116/v3-uitest.log`。
- 真机：r113 真机复验（2026-12-22 11:44–11:55；安装/版本/数据保留、点行整行反馈、心形不播行、歌手页行高、最新单曲/B 站整页、搜索联想提交、网易新链接导入 200 首后删除恢复、清理）；r114 最终包安装确认与补验（心形命中区/详情内搜索空态）；r115 最终包安装/启动/数据保留确认（15:55；见 `device/README.md` §9/§10/§11、`device/r113/README.md`、`device/r114/README.md`、`device/r115/README.md`）；r116 只改 UITests、主程序同 r115/r114/r113/r106、手机断开未再装。
