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
| T40 | 歌手页显示更多：查清限流根因，结构修复（不靠延长报错） | 已完成（已验；r27-t40f 12 页→249、另有 r27-gate-00-bottom.png 304/1225 页面状态截图（不作轮次归因）、r27-t40diag 清 16 个 p2+ 缓存后 10 页→211 且诊断 artist=1062 page=1..11 全 ok 无 fail；r27 真机 2s 节流排队计时：两条 ok 15:48:44→15:48:46 + 第二次落盘 0.840s 对照 0.369s） | `JZCore/Policies/RequestPacing.swift`、`Time.swift`、`RetryPolicies.swift`、`JZDomain/Discover/{ArtistDetailModel,DiscoverRepository}.swift`、`DiscoverAdapters.swift`、测试、G36 | 本地 Core 1807/0、适配器 39/0、33 闸+33 考 66/66；CI verify-fast #48；真机 r24 林俊杰 20→39→59→77→91、陈奕迅 20→40；诊断 `discover.artistSongs.ok page=2..5` 无 fail（`evidence/v3-M8-15/device/`） | 2s 节流间隔是保守值，阈值未公开；429 仍不重试（红线） |
| T41 | 多歌手选择弹层完全不透明（0.97→1.0） | 已完成（已验） | DesignTokens/PlayerArtistSheet/G36 | 真机 r24 《千里之外》周杰伦/费玉清 chooser 纯黑不透明、遮罩关闭（`device/r24-t41-*`）；G36 R15/T41；CI UI #44 | 视觉待后续整体 UI 迭代 |
| T42 | 搜索行缺封面根因（酷我搜索封面字段）并修复 | 已完成（已验） | KuwoSearchParser/SearchEngine/SearchCoverBackfill/Search UI/G36 | 夹具 9/20 断言 + 回填单测；真机 r24 搜「镇魂街」首屏 + 滚动 4 屏酷我行均有封面（`device/r24-t42-*`） | CoverPolicy 预算未改（本轮靠解析+回填收口） |
| T43 | 导入本地音乐零延迟 + 备份全部音乐无法导入 | 已完成（已验） | DownloadMoreMenu/DocumentPickerLive/LocalLibraryPolicies/DownloadsScreen/G36 | 真机 r24：菜单→选择器 0.6s 截图已在屏；单选 1 首 imported=1；全选 690 imported=679 dup=8 fail=3（明确原因）；Music 680 / Downloads 680 completed / backup 690 未动 / Inbox 0 | 2 个 json 不支持 + 1 首已导入 tempExpired（明确文案）；导入写入用户库 680 首 |
| T44 | 裁判 Agent 盲区复盘 + 结构改进（功能裁判/撞破式复核） | 已完成（round1 证据对账 PASS / 功能裁判 FAIL 3 项已闭合；round2 双 PASS 落盘） | judge-v3.md、AGENTS §0-D、KB-0030/0031/0007/0024/0026、G37 | `kb.py check` 33 张通过；G37 锚点+红例；round1 历史 + round2 `judge/verdict-evidence.json`（PASS）/ `judge/verdict-functional.json`（PASS）均在盘；请求文档已更新为 r27/T46/T47 版 | 裁判仍需人工校准判据来源 |
| T45 | M8-15 收尾（CI/IPA/真机证据/独立裁判/KB） | 已完成（r27 已装；CI #51/#27 绿；UI #47 Downloads 11/0 + AX 环境失败 → UI #48 13/0 TEST SUCCEEDED；manifest 21/21、pending_fields 空；双裁判 PASS；docs/evidence 收尾提交） | evidence/、CHANGELOG、HANDOFF | CI verify-fast #51 success（gates 66/66、logic 1817/0、adapters 39/0）、IPA #27 success（r27 audit 16/16）、UI #48 success（13/0）；真机 r27 完成 T40/T46/T47 复验（含 r27-t40diag 诊断补采）；manifest 21/21；docs/evidence 提交 push | 工作区未跟踪文件多，禁 `git add -A` |
| T46 | 下一首偶发加载失败（不能要人工重试/刷新） | 已验（r27 真机离线恢复自动续播 + Core 1817/0；装载失败由单测） | `JZCore/PlaybackReducer.swift`（loadFailed）、`JZDomain/Playback/PlaybackEngine.swift`（黑名单下发 / load generation 守卫 / 网络恢复订阅）、`PlaybackEngine+Remotes.swift`、`JZDomain/Stream/StreamEngine.swift`（StreamRejecting / 候选过滤）、`JZCore/Stream.swift`、`JZDomain/Ports.swift`、`JZMusicAdapters/Sources/JZAudio/NetworkStatusLive.swift`、`App/AppContainer.swift`、测试 | 本地 Core 1817/0；单测 7 条（装载失败同曲换源 / 3 源上限 / 预取直载失败回退 / 离线网恢复自动续播 / 预取失败只重试瞬态 / 403·429·offline 不换源）；KB-0032；诊断字段 `playback.resolve/load.*`、`playback.failure badSources=`、`playback.retry-on-network`、`stream.exclude-sources`；r27 真机：离线失败不跳歌→关飞行模式自动 `playback.retry-on-network` 起播同一首（`device/r27-t46-28/29/32/33`、`diagnostics-r27-t46.json`） | 装载失败无法真机人工制造（7 条单测覆盖）；`.noSource` 仍停失败页（残）；App 被杀则内存失败态丢失 |
| T47 | 《星晴》信息对但播到伴奏 | 已验（r27 真机旧缓存被拒→qq.luoyue 4:19.40 + schema2 sidecar + stream.cache） | `JZDomain/Stream/SearchRescue.swift`（按时长差/证据排序）、`StreamEngine.swift`（sourceRecording/sourceTrack + stream.resolved + cache-reject）、`JZCore/Stream.swift`、`JZCore/Policies/StreamPolicies.swift`（schema=2）、`JZMusicAdapters/Sources/JZAudio/{MediaCacheFiles,MediaCacheLive}.swift`、测试 | 只读取证：旧缓存 `netease_186149.mp3` 4:15.36/128k/Lavf56.41.100，sidecar 目标 259.4s 自证；r27 真机放回旧错版缓存→`stream.cache-reject reason=identity`→`stream.resolved stage=rescue backend=qq.luoyue sourceDuration=259`→新缓存 10,378,741 B/4:19.40/320k + schema2 sidecar；二次点播 `stream.cache` 命中（`device/r27-t47-*`、`device/t47/*`、`diagnostics-r27-t47.json`）；Core 1817/0；KB-0033 | 补源首个候选问题由排序修复；若某源只返回错版且无正确候选，仍需内容指纹（本卡未做）；旧 sidecar 全部失效 |

## 3 验收判据（用户可观察）

1. T40：歌手页点「显示更多」在正常网络下能加载出下一页（连续点也不掉进「点一下重试」）；不再有 10 秒“转圈后才报错”的假等待；真机 + 单测 + 闸。
2. T41：多歌手选择弹层背景完全不透明（背后播放控件不可透见），其余（全宽贴底、顶部圆角、遮罩关闭、标识）保持。
3. T42：搜索「镇魂街」等含酷我结果的长列表里，结果行不再大面积空白封面（酷我自带字段优先、缺失用同一结果集内其它源的同曲封面回填、最后才走有限兜底）。
4. T43：点「导入本地音乐」选择器**立即**弹出（无等待）；在系统选择器里进入网易云音乐备份目录、选「全部音乐」能完成导入或给出明确可理解的失败原因（不能静默无反应）。
5. T44：裁判模板明确“只审证据”的局限，新增功能裁判（可读 diff/代码/真机证据，围绕用户原话找反例），本轮用它复核。

## 4 状态行 / 本轮 KB

- 2026-12-27 11:20：接单；读录屏；历史查重；真机容器只读取证（Discover 缓存 20 首/页、import.log 11:01–11:04 十次选择器无回调）；并行调查 T42/T43/T44。
- 2026-12-27 12:00：T40–T44 落码提交 `3841c608`（2.5.12 (15)）；CI verify-fast gates 红于 G03 4 处 `try?`。
- 2026-12-27 12:28：修 G03（`RequestPacingGate.waitTurn() async throws` + 适配器显式映射 `.cancelled`；`LocalLibraryPolicies` do/catch）、G36 T40 新签名锚点、基线/文档换行归一；本地 verify 全过（33 闸 + 33 考 66/66、Core 1807/0、适配器 39/0）；提交 `ae49521f` 并 push。
- 2026-12-27 12:46：CI verify-fast **#48 success**（gates 66/66、logic 1807/0、adapters 39/0）；IPA **#24 success** → r24 下载 + audit 16/16 → 真机安装 `Installation succeed`。
- 2026-12-27 12:47–12:58：真机 r24 完成 T40–T43 定向验证（`evidence/v3-M8-15/device/README.md`）：T40 林俊杰 20→39→59→77→91、陈奕迅 20→40，诊断 `discover.artistSongs.ok page=2..5` 无 fail；T41 弹层纯黑不透明；T42 搜「镇魂街」酷我行均有封面；T43 菜单→选择器 0.6s 截图已在屏，单选 1 首导入成功，全选 690 导入 679 / 重复 8 / 失败 3（明确原因），库 680 首、backup 690 未动。
- 2026-12-27 13:48：CI UI targeted **#44**（head `ae49521f`，4 类 38 条）= **38/2**：DownloadsUITests 两条导入用例失败（空态 CTA / 菜单导入后 90s 选择器未出现；r22 同用例通过）→ 定性为 r24 去掉 1.5s 等待后 `DocumentPickerLive` 1s `not-presented` 看门狗在慢模拟器上过早判失败。
- 2026-12-27 14:10–14:42：`765b1015`（r25）尝试“presentingViewController 建立即挂上+下一帧有限重试”，真机复验 r25 反而 12 次重试在同一主队列轮次误判失败（`import.log` `retry ignored-present ×12` → `failed not-presented`）→ 撤销；`9d277a5e`（r26）改为 present 只调一次（零等待）+ `TimeBudget.pickerPresentConfirmTimeout = 5s` 看门狗（挂上即结束；5s 仍没挂上才有限重试一次）；本地 G03/G36/G01 过；CI verify-fast **#50 success**（gates 66/66、logic 1807/0、adapters 39/0）；IPA **#26 success**（r26 audit 16/16）；真机 r26 安装 14:42:55，T43 复验：菜单→选择器 t3 截图 13.085 完全展开、单首回调 `picker.callback 1`、`import.done imported=0 dup=1`（已导入过）→ 结果页「跳过重复 1 首」；容器 Music 680 / Downloads 680 / backup 690 未动 / Inbox 0。
- 2026-12-27 下午：UI targeted #46（head `9d277a5e`，scope DownloadsUITests，11 条）**11/0 TEST SUCCEEDED**；随后产品继续修 T46/T47（`d36fd8bd`）并进入 r27 收尾（见 §5）。
- 本轮 KB：**已更新 KB-0007、KB-0024、KB-0026（追加选择器 present 确认看门狗教训）、KB-0030、KB-0031**（31 张，`kb.py check` 通过）。

## 5 收尾状态（2026-12-28 00:3x）

- d36fd8bd（T46/T47）已提交并 push origin/fix/m811；本地 verify 重跑中（33 闸+33 考、Core 1817/0、适配器 39/0、KB 33 张）。
- CI（head d36fd8bd）：verify-fast #51 / run 52123440182 success（gates 66/66、logic 1817/0、adapters 39/0）；IPA #27 / run 52123447270 success（r27 6,910,588 B / sha256 3f15a48a… / audit 16/16）；UI #47 / run 52123444096（scope PlayerUITests SystemSurfaceUITests DownloadsUITests）结果以 evidence/v3-M8-15/ci/ui-targeted-m815-47-* 为准。
- 真机 r27（22:49:52 安装）：T47 旧错版缓存被拒→重新解析 qq.luoyue 4:19.40→新 schema2 sidecar→二次播放 stream.cache；T46 飞行模式失败（网络不可用，等网恢复后重试）→关飞行模式自动 playback.retry-on-network 起播同一首；T40 分轮取证：r27-t40f 12 页 p2..p13→249/1225（clearedCache=[]，该轮未导出诊断）、另有 r27-gate-00-bottom.png 304/1225 页面状态截图（不归因于 23:21:22 的 step-log 轮次）、r27-t40diag 清 16 个 p2..p17 缓存后 p2..p11 10 页→211/1225 且 diagnostics-r27-t40diag.json artist=1062 page=1..11 全 ok 无 fail；证据见 evidence/v3-M8-15/device/README.md。
- 本轮 KB：已更新 KB-0032（T46 播放装载失败/离线恢复）、KB-0033（T47 补源时长排序 + 缓存来源身份 schema v2）；共 33 张，kb.py check 通过。
- 2026-12-27 23:37：UI #47（head d36fd8bd，Player+SystemSurface+Downloads）= DownloadsUITests 11/0；Player 5/5、SystemSurface 8/8 失败（kAXErrorCannotComplete / Timed out while evaluating UI query，模拟器 AX 无响应，环境异常）→ 已重派 UI #48（run 52132216470，scope PlayerUITests SystemSurfaceUITests）复核；本地 verify.sh 全量重跑通过（33 闸+33 考 66/66、Core 1817/0、适配器 39/0，local 日志已更新）；kb.py check 33 张。
- 2026-12-27 23:50：T40 真机 2s 节流排队补证（r27）：重启 App 清内存 model、清 47/336 的 p1 缓存；点陈奕迅 → 1.445s 后点周杰伦 → 陈奕迅 p1 0.369s、周杰伦 p1 0.840s、落盘距陈奕迅 tap 2.285s；diagnostics-r27-gatepair.json 两条 ok 15:48:44 → 15:48:46（2s 间隔）无 fail；证据 device/r27-gatepair3-step-log.json、r27-gatepair3-ok-3.png。
- 2026-12-28 00:08–00:10：T40 真机补采（r27）`r27-t40diag`：清 16 个 `artist-1062-p2..p17` 旧缓存 → p2..p11 10 页全成功（0.18–0.31s/页）→ 211/1225；导出 `diagnostics-r27-t40diag.json`（16:10:10Z，31 条）含 `discover.artistSongs.ok artist=1062 page=1..11` 共 11 条、无 fail；`r27-gate-00-bottom.png`（23:21:04，304/1225）已明确仅页面状态截图、不归因于 23:21:22 的 `r27-gate-step-log` 轮次。manifest `device-t40` 判据更新并验证通过。
- 2026-12-28 00:12–00:26：UI #48（run 52132216470，head d36fd8bd，scope PlayerUITests SystemSurfaceUITests）**13/0 TEST SUCCEEDED**；manifest builders 补 `files`/`deleted_files`/`docs` 指纹、修正 `ci-ui-targeted`（#47 Downloads 11/0+AX 环境失败 + #48 13/0）与 UI 判据，最终 manifest **criteria 21/21、pending_fields 空**。
- 2026-12-28 00:27：独立双裁判 round2 **双 PASS（0 MUST_FIX）**落盘 `judge/verdict-evidence.json`、`judge/verdict-functional.json`；round1 历史保留；功能裁判非阻断说明（r27-gate 304 归因、T46 loadFailed 单测缺口）已修正/登记 residual。docs/evidence 收尾提交（本文件）随后 `git add`（显式路径）→ commit → push origin/fix/m811。**M8-15/T40–T47 全部完成。**
