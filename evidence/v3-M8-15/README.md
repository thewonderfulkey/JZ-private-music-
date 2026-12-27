# v3-M8-15 证据（2026-12-27 · 第四轮反馈 T40–T44 + 晚追加 T46/T47）

> **最终交付包 = r27**（最终产品代码 `d36fd8bd`；2.5.12 (15)）：
> `ipa/JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa`，6,910,588 B，
> sha256 `3f15a48aa09e47ed07d174024dccd361973bc7114596d24003fb9bf73b69e657`，
> main binary 22,860,280 B / sha256 `c1494e324c7551d96410917411c2834cbe8230550ff409fe9324776005a064ab`，
> 本地 audit 16/16（`ipa/ipa-audit-r27-local.json`），CI IPA **#27** / run `52123447270`。
> 真机已装 r27（2026-12-27 **22:49:52** `Installation succeed`，`device/install-r27.log`）。
>
> CI（head `d36fd8bd`）：verify-fast **#51** / run `52123440182` **success**
> （gates 66/66、logic **1817/0**、adapters 39/0）；UI targeted **#47** / run `52123444096`
> （scope PlayerUITests SystemSurfaceUITests DownloadsUITests）结果见 §2；IPA **#27** / run `52123447270` success。
>
> 历史包：**r26**（`9d277a5e`，T40–T43 功能 + 选择器呈现确认）`ipa/JZ-Music-v2.5.12-9d277a5-r26-ios-unsigned.ipa`
> （6,876,351 B，sha256 `3513c44c…`，audit 16/16，CI IPA #26）；**r24**（`ae49521f`，T40–T43 首次功能包）
> `ipa/JZ-Music-v2.5.12-ae49521-r24-ios-unsigned.ipa`（6,872,504 B，`073537bb…`，CI IPA #24）；
> **r25**（`765b1015`，已撤销）。
>
> 需求：`docs/requirements/2026-12-27-第四轮反馈.md`（含晚追加 T46/T47 段）；计划/台账：`docs/dev/v3-M8-15-plan.md`；
> 分支 `fix/m811`，基线 `f92fe297`。

## 0 本轮目标 / 边界

- 目标：
  - 老板 2026-12-27 11:07（第四轮）：① T40 显示更多不再“转圈 10s 报错/仍不显示”（查限流根因，结构修复）；
    ② T41 多歌手选择弹层完全不透明；③ T42 搜索缺封面（酷我搜索字段 + 同结果跨源回填）；④ T43 导入本地音乐零延迟 +
    备份全部音乐可导入（不能静默无反应）；⑤ T44 裁判盲区复盘（旧裁判只抓文档错）→ 双裁判 + 判据只从用户可观察结果来。
  - 老板 2026-12-27 晚追加：⑥ **T46** 下一首偶发加载失败，不能要人工重试/刷新；⑦ **T47**《星晴》信息但播到伴奏。
- 明确不做：旧线 `ios/`；不动 `Download_backup` 源文件；不改 403/429/cancelled 永不自动重试红线；
  不把 `.command(.next)` 意图口径改成自动跳歌（FR-PLAY-006）；不重画播放页/下载页整体 UI。
- 口径变更：T46/T47 是老板追加后允许修改播放/取流/缓存/网络状态链的结构修复，不是“增重试次数/延迟报错”的症状掩盖
  （AGENTS §0-D）。T34 的 10s 窗口、T36 的 1.5s 等待已在第三轮需求与 `v3-M8-14-plan.md` 标 SUPERSEDED（T40/T43）。

## 1 任务对照（T40–T47）

| 任务 | 实现要点 | 自动/CI 证据 | 真机 |
|---|---|---|---|
| T40 | `RequestPacingGate` 2s 节流排队（同端点串行）+ 默认 1 次瞬态重试 + 失败立即暴露（删 `ArtistMoreWindow`/`sleepForWindow`/`artistMoreRetries`）+ 每页按日缓存 + 诊断 `discover.artistSongs.ok/cache/fail`；G36 R15/T40 正反锚点；G03 修复（`waitTurn() async throws`、取消映射 `.cancelled`） | Core 1817/0、适配器 39/0、闸+考 66/66；G36/G01/G03；CI verify #51 | r24 林俊杰 20→91、陈奕迅 20→40 + 诊断 ok page=2..5 无 fail（`device/r24-t40-*`）；r26c 林俊杰 **20→280/1225**（14 页，`device/r26c-t40a-*`）；r27-t40f 林俊杰 p2..p13 12 页全成功→**249/1225**（`device/r27-t40f-p*`、`r27-t40f-final.png`；step-log `clearedCache=[]`，该轮未导出诊断）；另有 `r27-gate-00-bottom.png`（23:21:04）显示 **304/1225**（仅页面状态截图，不归因于 23:21:22 开始的 `r27-gate-step-log.json` 轮次）；**r27-t40diag 新补采**清掉 16 个 `artist-1062-p2..p17` 旧缓存后 p2..p11 10 页全成功→**211/1225**，`diagnostics-r27-t40diag.json` 含 `ok artist=1062 page=1..11`、无 fail（`r27-t40diag-*`）；**r27 真机 2s 节流排队计时**：两次 artistMusic 请求间隔 1.445s → 第二次 p1 落盘 0.840s（对照 0.369s）、`diagnostics-r27-gatepair.json` 两条 ok 时间戳 **15:48:44 → 15:48:46（2s 间隔）**（`r27-gatepair3-step-log.json`、`r27-gatepair3-ok-3.png`）；连点「显示更多」节奏受自动滚动限制约 2.6–3.4s/页（不声称 8 页/10 秒） |
| T41 | `floatingDarkSurface = Color.black`（0.97→1.0）；全宽贴底/顶部圆角/遮罩关闭保持；G36 R15/T41 锚点+红例 | Core；G36；CI verify | r24 《千里之外》周杰伦/费玉清 → 弹层纯黑不透明、背后控件不可透见、点遮罩关闭（`device/r24-t41-*`） |
| T42 | `KuwoSearchParser` 解析 `web_albumpic_short` → `https://img2.kuwo.cn/star/albumcover/…`；`SearchCoverBackfill` 同结果跨源回填（复用 `CoverMatch`、零请求、不改 `DisplayedTrack`）；`displayCoverURLs` → 搜索行封面；G36 R15/T42 | Core 1817/0（夹具 9/20、回填 4 条）；G36；CI | r24 搜「镇魂街」QQ 20 · 网易 20 · 酷我 20 · 酷狗 20；首屏 + 滚动 4 屏酷我行均有封面（`device/r24-t42-*`） |
| T43 | `DownloadMoreMenu` 应用内菜单替代 SwiftUI `Menu`；删 `waitForTransientOverlaysToDismiss` 与 1.5s 常量；present 前 `clearPickerInboxes` 清 `tmp/*-Inbox`/`Documents/Inbox` 同名残留；`present` 只调一次 + `TimeBudget.pickerPresentConfirmTimeout=5s` 确认看门狗；G36 R15/T43 | Core 1817/0；G36；CI verify #50/#51；UI #46 DownloadsUITests 11/0；UI #44 历史 2 失败已修；重复 `DownloadsUITests` 复验见 UI #47 | r24：菜单→选择器 0.6s 截图已在屏；单选 1 首 `import.done imported=1`；全选 690 `imported=679 dup=8 fail=3`（明确原因）；Music 680 / Downloads 680 completed / backup 690 未动 / Inbox 0。r26：呈现确认复验（t3 13.085 完全展开、callback 1、`imported=0 dup=1`）。**r26c 受控残留复验**（功能裁判 MUST_FIX ②）：预置 20 个同名 Inbox 占位 → `picker.inbox-cleanup removed=20` → `picker.callback 690` → `import.acquire.done files=688 fail=2` → `import.done imported=0 dup=688 fail=2`；容器 Music 680 / Downloads 680 / backup 690 / **Inbox 0**（`device/r26c-t43-*`、`import-log-r26c.txt`、`container-state-r26c.txt`、`Downloads-r26c.json`、`inbox-leftover-before.txt`） |
| T44 | `judge-v3.md` 双裁判（证据对账 + 功能裁判）+ `FUNCTIONAL_VERDICT` + M8-15 判决标准；AGENTS §0-D；KB README §5；KB-0007/0024/0026/0030/0031；G37 锚点+红例 | `kb.py check` 33 张；G37 闸+考试 | 不适用（流程/文档）；本轮按新模板双裁判 round2 审 |
| T45 | 收尾：修 G03/G36/基线换行 → 本地 verify → CI → 真机 → 证据/文档 → 双裁判 → docs/evidence 提交 push | 见 §2/§5 | 见 §3 |
| T46 | 装载/预取直载失败 → 同曲换源闭环（`PlaybackReducer.loadFailed` 拉黑 URL → 同 index 重新 resolve，≤3 条源，403/429/offline/cancelled 不换源；`StreamRejecting.setRejectedURLs` 由 `PlaybackEngine` 下发，`StreamEngine.gatherCandidates` 过滤）；`.prefetchFailed` 只重试瞬态；`.load` generation 守卫；`NetworkReachabilityObserving.offlineChanges` + `NWPathMonitor` → `.failed(.offline)` 网恢复自动 `command(.play)`（FR-SRC-008）；诊断 `playback.resolve/load.*`、`playback.failure … badSources=`、`playback.retry-on-network`、`stream.exclude-sources`；KB-0032 | Core **1817/0**（7 条新单测 + 既有 reducer/engine/stream 测试）；G06；CI verify #51 | r27：飞行模式点未缓存《红模仿》→「网络不可用，等网恢复后重试」+重试按钮、**不自动跳歌**（`device/r27-t46-28/29`）；关飞行模式后不点任何按钮 → `playback.retry-on-network` → 自动起播同一首（`r27-t46-32/33`、`diagnostics-r27-t46.json`）；装载失败路径无真机人工触发手段（单测覆盖） |
| T47 | 补源按证据排序：`SearchRescue` 按时长差升序（再按身份证据/原顺序）；`ResolvedAudio.sourceRecording/sourceTrack`；`StreamEngine` 写实际来源（platform / rescue 候选）；`MediaCacheLive.store` 写真实来源 + backend + sourceTrackKey；`MediaCacheSidecar.schemaVersion=2` 必填（旧无来源 sidecar 解码失败→不复用 `stream.cache-reject … reason=identity`）；`stream.resolved target/stage/backend/source/sourceDuration/kbps/container/bytes`；KB-0033 | Core **1817/0**（`SearchRescueTests.testRescuePrefersDurationClosestCandidateOverAccompanimentVariant`、`StreamEngineTests.testRescueAudioCarriesAlternateSourceAndCacheStoresIt`）；CI verify #51 | r27：放回旧错版缓存（4:15.36/128k）+旧 sidecar → 点《星晴》→ `stream.cache-reject reason=identity` → `stream.resolved stage=rescue backend=qq.luoyue sourceDuration=259`；播放页 **-4:19**、SourceSheet `qq.luoyue`/321kbps/9.9MB（`r27-t47-02..05`）；新缓存 10,378,741 B/4:19.40/320k LAME3.99r、sidecar `schemaVersion:2` + `sourceTrackKey=qq_001Zi7Ly4ZtVQk` + `backend=qq.luoyue`（`device/t47/r27-netease_186149.*`）；二次点播 `stream.cache` 命中（`r27-t47-09`、`diagnostics-r27-t47.json`） |

## 2 本地 / CI / 包

- 本地：`verify.sh` 判据全过（本地日志 `local/local-verify.log`：33 闸 + 33 场考试 66/66；Core 1817/0；适配器 39/0）；
  `kb.py check` **33 张**（`local/kb-check.log`）。（本地日志在最终代码上重跑后落盘。）
- CI verify-fast：**#51** / run `52123440182`（head `d36fd8bd`，**最终**）success（gates 66/66、logic 1817/0、adapters 39/0）
  `ci/verify-fast-m815-51-*`；历史 #48/#49/#50 success。
- CI UI targeted：**#47** / run `52123444096`（head `d36fd8bd`，scope PlayerUITests SystemSurfaceUITests DownloadsUITests）
  = `DownloadsUITests` **11/0 通过**；`PlayerUITests` 5/5、`SystemSurfaceUITests` 8/8 失败，失败信息均为
  `kAXErrorCannotComplete performing AXAction` / `Timed out while evaluating UI query`（模拟器 AX 无响应，
  非产品断言；同时刻模拟器整体极慢，单条 Downloads 用例 30–248s）→ 重跑 **UI #48** / run `52132216470`
  （head `d36fd8bd`，scope PlayerUITests SystemSurfaceUITests），结果见 `ci/ui-targeted-m815-48-*`；
  历史 UI #46（head 9d277a5e，DownloadsUITests）11/0 TEST SUCCEEDED；
  UI #44（head ae49521f，4 类 38 条）= 38/2（Downloads 2 条失败暴露 1s 看门狗回归，已在 r26 修复；其余 3 类 27/0）。
- CI IPA：**#27** / run `52123447270`（head `d36fd8bd`，**最终**）success → **r27**（`ci/ipa-m815-27-*`）；
  #26 → r26；#24 → r24。
- 包（本地 audit 16/16）：r27 6,910,588 B / `3f15a48a…`（main `c1494e32…`，22,860,280 B）；r26 6,876,351 B / `3513c44c…`；
  r24 6,872,504 B / `073537bb…`；r25 6,876,279 B / `86b76e1d…`（历史）。
- 版本单一源：`ios-v3/App/Version.xcconfig` = `2.5.12 (15)`。
- 本地测试基线：`tools/dev/test_baseline.txt`：`min_tests=1817`（1807→1817）、`min_adapter_tests=39`。

## 3 真机（`device/README.md` 逐项）

- 设备 iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB；安装：r24 12:46:00、r26 14:42:55、**r27 22:49:52**
  （`device/install-r24.log`、`install-r26.log`、`install-r27.log`）。
- r24 真机：T40（`r24-t40-01..09`，20→91 / 20→40，诊断 page=2..5 无 fail）、T41（`r24-t41-*`）、T42（`r24-t42-*`）、
  T43 全流程（`r24-t43-01..21`）。
- r26 真机：T43 呈现确认（`r26-t43-01..08`）；T43 受控 Inbox 残留 20→690 复验（`r26c-t43-*`、`import-log-r26c.txt`、
  `container-state-r26c.txt`、`Downloads-r26c.json`）。
- r26/r27 真机 T40：`r26c-t40a-*`（20→280/1225，14 页）；r27 分轮证据——`r27-t40f-*`（12 页 p2..p13→249/1225）、
  `r27-gate-00-bottom.png`（23:21:04 页面状态截图 304/1225，不归因于 23:21:22 的 step-log 轮次）、
  `r27-t40diag-*` + `diagnostics-r27-t40diag.json`
  （清 16 个 p2+ 缓存后 10 页 p2..p11→211/1225，诊断 p1..p11 全 ok 无 fail）。
- r27 真机 T46：`r27-t46-28/29`（离线失败态，不跳歌）→ `r27-t46-32/33`（网恢复自动起播同一首）+ `diagnostics-r27-t46.json`。
- r27 真机 T47：`r27-t47-01..09`、`r27-diag-*`、`diagnostics-r27-t47.json`、`device/t47/*`（旧错版+旧 sidecar、
  新正确缓存+新 sidecar）。

## 4 关键发现与修正

1. **T40 旧问题第三次复发**（限流）：T25/T34 在“重试次数/延迟报错”上打转，根因是酷我 `artistMusic` 按 IP 限流
   （429「超过阈值」；`evidence/v3-M8-13/device/kuwo-artist-music-429-probe.txt`）。结构修法 = 唯一 `RequestPacingGate`
   节流 + 每页缓存 + 失败立即暴露；429 仍不重试。G03 修复时 `waitTurn` 改 `async throws`，取消映射 `.cancelled`。
2. **T42 根因**：`KuwoSearchParser` 写死 `coverURL: nil` 丢弃 `web_albumpic_short`（夹具 20 条中 9 条有值）；
   兜底引擎 20 次/分预算耗尽。修法 = 解析该字段 + 同结果集跨源回填（复用 `CoverMatch` 身份闸）。
3. **T43 根因两层**：① 延迟 = 等所有 `windowLevel > .normal` 窗口到 1.5s 上限（SwiftUI Menu 临时窗口）；
   ② 全选/同名备份文件不回调 = `tmp/com.jz.musichelper-Inbox` 12-24 遗留 98 个同名 asCopy 副本。
   修法 = 应用内菜单（无临时窗口）+ 删等待 + present 前清理 Inbox 临时副本；r26 的 present 只一次 + 5s 看门狗修 UI #44 回归。
4. **T46 根因**：取流成功 ≠ 能播；`SourceBlacklist` 是死数据、预取直载失败不回退、离线失败无网恢复监听。
   修法 = 装载失败同曲换源闭环（≤3 源，403/429/offline/cancelled 不换）+ `StreamRejecting` 下发黑名单 +
   预取失败回退 + `NWPathMonitor` 离线恢复自动重试同一首；不改用户点歌不自动跳口径。详见 `root-cause/T46-playback-load-failure.md`。
5. **T47 根因**：跨平台补源取“搜索第一个过闸候选”（4:04 差内伴奏） + 播放缓存 sidecar 写目标身份自证，
   错版被永久固化。修法 = 补源按时长差/证据排序 + sidecar schema v2 记录实际来源（backend/sourceTrackKey/sourceRecording），
   旧 sidecar 不复用。详见 `root-cause/T47-xingqing-accompaniment.md`。
6. **裁判盲区**：旧裁判“不许读源码、只审 manifest”只能抓文档数字；改为双裁判 + §0-D；round1 功能裁判
   FAIL 的 3 项 MUST_FIX（T40 快节奏/2s 排队、T43 同名 Inbox 残留受控证据、T34/T36 supersede）处理结果见 §5 与 §6。

## 5 双裁判

- 证据对账裁判：`judge/verdict-evidence.json`（round1 PASS 历史 `verdict-evidence-round1.json`）；
- 功能裁判：`judge/verdict-functional.json`（round1 FAIL 历史 `verdict-functional-round1.json`）；
- 请求文档：`judge/judge-request-evidence.md`、`judge/judge-request-functional.md`（r27 / T46 / T47 版）；
- round2（2026-12-28）：证据对账 **PASS** / 功能裁判 **PASS**（0 MUST_FIX）；round1 历史保留。
- 两裁判均 PASS 才算交付。

## 6 未验 / 风险（如实登记，每条给建议）

- **T40 真机 2s 节流排队**：已用同一节流闸的两次真实 artistMusic 请求验证（陈奕迅 p1 → 1.445s 后周杰伦 p1，
  第二次落盘 0.840s 对照 0.369s；诊断两条 `ok` 15:48:44 → 15:48:46，2s 间隔）。连点「显示更多」的自动滚动节奏仍为
  约 2.6–3.4s/页（受每页需再滚 1.7–1.8 屏限制），不声称 8 页/10 秒；该节奏下 12–14 页均成功、无 429/失败/10s 等待。
- **T40 阈值**：2s 是保守值（酷我阈值未公开）；若真机仍 429，诊断会记 `discover.artistSongs.fail reason=httpStatus.429`，
  按红线不重试，只能调大 `TimeBudget.kuwoArtistMusicMinInterval` 并同步测试/G36。
- **T46 装载失败真机未触发**：AVPlayer 抛错瞬间无法稳定人工制造（单测覆盖 7 条 + 诊断字段）；真机验的是离线失败→
  网恢复自动续播、失败态不自动跳歌。`resolve` 阶段 `.noSource` 仍停失败页（未改口径）。建议：下次若再报
  「偶发加载失败」，先导出诊断区分 `playback.resolve.fail` 与 `playback.failure … badSources=…`。
- **T46 单测覆盖缺口（非产品违规）**：`PlaybackReducer.loadFailed` 分支的直接单测覆盖为 offline；403/429/cancelled
  的守卫代码存在（且 `prefetchFailed` 分支有对应单测），但未为 `loadFailed` 分支另写 403/429/cancelled 独立用例。
  建议：后续小批补 3 条 reducer 单测，不改产品行为。
- **T47 元数据全对的伴奏**：时长/身份闸无法识别（需内容指纹，本卡未做）；SourceSheet 身份结论文案未改；
  旧 sidecar（schema 无来源）全部失效，离线旧缓存需在线重解析（有意选择）。建议：保留；如再现错版，
  用诊断 `stream.resolved … source=` 对照实际来源。
- **T43 全选 690 的 3 条失败**（r24）：2 个 `.json` 不支持格式、1 首此前已单独导入过的同名 flac 报 `tempExpired`；
  8 首为目录内重复曲目被跳过。r26c 复验时 690 中 688 已存在（dup）+ 2 个 `.json` 失败（fail=2），无新增导入。
- **下载库数据**：设备现有 Music 680 首（T43 验证导入产物，约 27GB）；`Download_backup` 690 项未动。
- **UI 分层**：UI #44 在 ae49521f 上 3 类 27/0 通过；r26 只重跑受影响的 DownloadsUITests（#46 11/0）。
  r27 重跑 scope Player + SystemSurface + Downloads（#47）结果见 §2；按 `private-music-dev-loop` 内环只验
  改动影响 + 未验收项。
- 旧线 `ios/` 全局冻结未动。

## 7 文件索引

- 根因：`root-cause/T40-artist-more.md`、`T42-search-covers.md`、`T43-import.md`、
  `T46-playback-load-failure.md`、`T47-xingqing-accompaniment.md`
- 真机：`device/README.md`、`device/r24-*`、`device/r26-*`、`device/r26c-*`、`device/r27-*`、`device/t47/*`、
  `device/r27-t40diag-*`、`device/diagnostics-r24.json`、`diagnostics-r27-t40diag.json`、`diagnostics-r27-t46.json`、
  `diagnostics-r27-t47.json`、`diagnostics-r27-gatepair.json`、`diagnostics-r27-gate.json`、
  `device/import-log-*.txt`、`device/container-state-*.txt`、`device/install-*.log`
- CI：`ci/verify-fast-m815-*`、`ci/ui-targeted-m815-*`、`ci/ipa-m815-*`
- 本地：`local/local-verify.log`、`local/core-tests.log`、`local/adapter-tests.log`、`local/kb-check.log`
- 包：`ipa/JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa`（最终）；`ipa/JZ-Music-v2.5.12-9d277a5-r26-ios-unsigned.ipa`、
  `ipa/JZ-Music-v2.5.12-ae49521-r24-ios-unsigned.ipa`（历史）；`ipa/ipa-audit-r27-local.json`
- 裁判：`judge/`
- 脚本：`scripts/build_manifest.py`；manifest：`manifest.json`
