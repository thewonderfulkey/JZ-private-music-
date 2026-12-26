# v3-M8-14 证据（2026-12-27 · 4 项反馈 + 知识库每轮判定门 · 2.5.11 (14) 最终包 r22 / `52782929`）

> 状态：最终交付包 = **2.5.11 (14) r22**（最终产品代码 `52782929`；相对 r21 `93df9db9` 只把选择器等待常量 1500ms/30ms 从 `DocumentPickerLive` 移入 `TimeBudget`，行为不变）。候选历史：`93df9db9` = r21（等 SwiftUI Menu 临时窗口退场修法；UI #41 24/0；verify #45 因 G01 内联数字失败）、`382823a1` = r20（host/presentingViewController 重试尝试；UI #40 24/2 失败并回退）、`1e533cbd` = r19（T34/T35/T37 真机证据；UI #39 24/2 暴露菜单退场竞态）、`ca6884fd` = r18 中间包，均仅历史。最终包 `evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，main binary 22,691,352 B / sha256 `62aef03766ce4d81eaa6e8ed572d28a9b0a53f0114ba6cd85b96f7cf4a703b62`，本地 audit 16/16，CI IPA #22 / run `52004058656`）。
> CI：verify-fast **#46** / run `52004055423`（head `52782929`）success（gates 66/66、logic 1797/0、adapters 37/0）；UI targeted **#42** / run `52008312892`（head `52782929`，scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests）= 24 tests / 0 failures / `TEST SUCCEEDED`；IPA **#22** / run `52004058656` success。
> 真机：r22 已装（2026-12-27 04:37:32 `Installation succeed`）并重验 T36；T34/T35/T37 复用 r19（02:37:50 安装）证据（r19→r22 产品 diff 只有 `Time.swift` 常量 + `DocumentPickerLive.swift`，详见 `device/README.md`）。独立裁判：**第 2 轮 PASS（0 MUST_FIX，2026-12-27T06:03:15+08:00）**；第 1 轮 FAIL 的 3 项文档事实错误已修（历史保留），最终判决见 `judge/verdict.json`。
> 需求：`docs/requirements/2026-12-27-第三轮反馈与KB判定门.md`；计划/台账：`docs/dev/v3-M8-14-plan.md`；分支 `fix/m811`，基线 `b8d1bc5a`。

## 0 本轮目标 / 边界

- 目标（老板 2026-12-27，r17 之后 4 项反馈 + KB 判定门）：
  1. **T34** 歌手页「显示更多」：10s 恢复窗口内自动重试且不出现「刚才没取到，点重试」；满 10s 仍失败才显示失败文案+重试；403/429/cancelled 永不自动重试（429 只延迟显示失败，不是重试）；
  2. **T35** 播放页多歌手选择弹层：全宽贴底（只留顶部 24 圆角、忽略底部安全区）+ 不透明度 0.97，背后控件不透出；
  3. **T36** 下载 Tab 导入本地音乐：菜单/空态点入口**直接**弹系统文件选择器（去掉 autoPick 中间页）；选中后才打开 ImportSheet（进度/结果），取消留在下载页，追加选择可用；选择器退场完成后再回调 `.picked`；
  4. **T37** 酷我搜索歌手分隔符与其他源统一为 `/`（根因是多层反斜杠转义 `\\\\u0026` 残留导致 `\/` 看起来像 V 形）；
  5. **T38** 知识库本体每轮固定判定门与汇报规则（AGENTS §0-C / README §0f / KB-0007 / HANDOFF 模板 §5b / G37）。
- 明确不做（需求文档非目标）：不改 403/429/cancelled 永不自动重试红线；不改下载状态机/存储格式/用户数据；不改播放器/取流/搜索/身份引擎；不重画播放页整体 UI；不删除历史 KB 卡。

## 1 关键发现与修正

1. **T34 10s 窗口的模型化**：`ArtistDetailModel` 与 `DiscoverListPhase` 从 JZMusicUI 迁入 **JZDomain**，新增可注入 `sleepForWindow`；`ArtistMoreWindow.remaining(elapsed:window:)` 是唯一窗口计算；失败时窗口剩余时间内保持 `isLoadingMore=true`、不置 `moreFailure`，窗口走完仍失败才置 `moreFailure`；成功立即收尾。`ArtistDetailModelTests` 用注入 sleeper 确定性验证（窗口内保持加载/不露失败、成功不等待），Core 1797/0。原真机根因：r17 截屏立刻显示失败；单次只读探测确认酷我同一端点曾返回 HTTP 429 `超过阈值` → **按红线不重试，只延迟 10s 显示失败**。
2. **T36 的退场竞态（三层经过，最终修法）**：
   - 第一层（r19 `1e533cbd`）：`DocumentPickerLive` 在选中后等 `dismiss(animated:completion:)` 完成再 `finish(.picked(picked))`，并用 `dismissingPick` 拦截交互式关闭抢先 `.cancelled`；下载页入口 `beginImport` → `library.pickAndBeginImport()` 直接弹系统选择器；`ImportSheet` 删掉 `autoPick`/`didAutoPick`/`jzOnTransitionCompleted`，只在选中/失败后作为进度/结果页出现。
   - 第二层（UI #39 暴露）：从 SwiftUI `Menu` 的 action 里直接 UIKit `present(UIDocumentPickerViewController)` 时，菜单正在退场，UIKit 可能直接忽略这次 present 且不报错（`presentingViewController` 保持 nil）；慢模拟器上菜单入口不弹选择器（空态 Button 正常）。r20 `382823a1` 试图只从主窗口（`windowLevel == .normal`）取宿主并用 `presentingViewController != nil` + 有限次重试：在模拟器把空态 CTA 也弄失败，菜单用例还丢失连接（UI #40 24/2），**已回退**（教训写入 KB-0026）。
   - 最终修法（r21 `93df9db9`，r22 `52782929` 常量提取）：`DocumentPickerLive.pickAudioFiles()` 先等高于 `normal` 层的可见临时窗口全部消失（`TimeBudget.pickerOverlayDismissTimeout=1.5s`、`pickerOverlayDismissPoll=30ms`，无临时窗口零等待；`func waitForTransientOverlaysToDismiss() async`），再按原路径从 key-window 顶层 VC 宿主 present（保留 0.3s×3 busy 重试与 1s 未挂上检查）。G36 R15/T36 最终锚点 + 红例；r22 把 1500ms/30ms 移入 `TimeBudget` 以过 G01。
3. **T35 结构修正**：`PlayerArtistSheet` 去掉左右 16 / 底部 24 留白，`.frame(maxWidth: .infinity)`，`UnevenRoundedRectangle` 顶部 24 圆角 + `.ignoresSafeArea(edges: .bottom)`，`floatingDarkSurface` 0.86 → 0.97；保留点外部关闭与 `player.artist.chooser.title` 标识。
4. **T37 根因**：真实夹具 `kuwo_search.json` 的 ARTIST 是 `林俊杰\\\\u0026周杰伦`（4 个反斜杠）；旧 `decodeUnicodeEscapes` 只消费一层，残留 `\` 与 `/` 拼成 `\/`（看起来像 V）。修 `ArtistText.escapeCode` 消费任意层反斜杠 + 支持代理对；`decodeUnicodeEscapes` 不残留反斜杠；真实夹具断言 `artistLine == 林俊杰/周杰伦`（其他源同为 `/`）。
5. **真机数据异常（先于本轮，未修复）**：r19/r20/r22 下载页显示 0 首 / 0 B；`Documents/Download/Music` 为空（mtime `2026-12-27 01:19:58`），`Documents/Data/Downloads.json` payload=[]（born `01:19:58`），`Download_backup` 690 个原始文件仍在，`Documents/.Trash` 2439 条（mtime 12-24 未动）。该时刻早于 r18（02:21:16）、r19（02:37:50）、r20（03:34:52）、r22（04:37:32）安装及本会话开始；本轮未删除/恢复用户数据，根因未确定，详见 `device/container-state-2026-12-27.txt` 与 §6 residual。

## 2 本地 / CI / 包

- 本地 Core：**1797 tests / 0 failures**（基线 1792→1797；WSL Swift 6.0.3；`local/core-tests.log`，源 `build/m814-core-full.log`，02:17:17）。
- 本地适配器：**37 tests / 0 failures**（基线 37→37；`local/adapter-tests.log`，01:58；含假绿自检）。
- 本地 gates：**33 闸 + 33 场考试 66/66**（`local/local-gates.log`，146.5s）；G36 考试全部通过（`local/g36-exam.log`，重跑于 r22 收尾）；`kb.py check` **29 张路径卡通过**（`local/kb-check.log`，重跑于 r22 收尾）；pbxproj/旧线冻结/G37 由 CI verify-fast gates job 覆盖。
- 测试基线：`tools/dev/test_baseline.txt` `min_tests=1797`、`min_adapter_tests=37`。
- 知识库：本轮更新 **KB-0007**（每轮固定判定门+规则迭代）、**KB-0024**（10s 窗口/429 只延迟显示 + ArtistDetailModelTests/迁 Domain）、**KB-0026**（T36 覆盖 T31 autoPick + DocumentPickerLive 等退场完成 + 等临时窗口退场最终修法 + r20 无效尝试）、**KB-0028**（T35 全宽贴底 0.97 + frame maxWidth）、**KB-0029**（T37 双重转义 V 形）；`index.json` 登记，共 29 张。
- CI verify-fast：**#42 / run `51986386484`（ca6884fd，r18）success**（gates 66/66、logic 1795/0、adapters 37/0）；**#43 / run `51988955041`（1e533cbd，r19）success**（1797/0）；**#44 / run `51996732046`（382823a1，r20）success**；**#45 / run `52002590796`（93df9db9，r21）failure = G01 内联数字**（1500ms/30ms 写在 `DocumentPickerLive`）；**#46 / run `52004055423`（52782929，r22 最终）success**：gates 66/66、logic 1797/0、adapters 37/0（`ci/verify-fast-m814-final4-*`）。
- CI IPA：**#18 / run `51986404711`（ca6884fd）success** → r18 中间候选；**#19 / run `51988974920`（1e533cbd）success** → r19 候选；**#20 / run `51996736006`（382823a1）success** → r20（失败尝试）；**#21 / run `52002595309`（93df9db9）success** → r21（UI #41 24/0，verify #45 G01 红）；**#22 / run `52004058656`（52782929）success** → **r22 最终包**（`ci/ipa-m814-final4-*`；日志 `VERSION: 2.5.11`）。
- CI UI targeted：**#39 / run `51988965470`（1e533cbd，r19）** = 24 tests / 2 failures（`testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent` 菜单退场吞选择器 + `testRecognizeIntentStartsListening` 隐藏页 hitTest 偶发）；**#40 / run `51996740227`（382823a1，r20）** = 24 tests / 2 failures（`testEmptyDownloadsShowsImportCallToAction` 空态 CTA 被破坏 + 菜单用例 Lost connection；r20 方案已回退）；**#41 / run `52002600899`（93df9db9，r21）** = 24 tests / 0 failures / `TEST SUCCEEDED`；**#42 / run `52008312892`（52782929，r22 最终）** = **24 tests / 0 failures / `TEST SUCCEEDED`**（`ci/ui-targeted-m814-final4-*`；DownloadsUITests 两个导入用例通过，SystemSurfaceUITests `testRecognizeIntentStartsListening` 通过）。
- 包：r18 `6,830,312 B` / sha256 `74bc6421034e6f46752f91114a2946258459a2ef7452b78999060fa4f395395f`；r19 `6,833,398 B` / sha256 `51205e5de612117c08258c28dfb0768da255626065c3c5076f50cb814df81bee`；r20 `6,833,966 B` / sha256 `5538af25d12776a7a990145469138801a9c9e43188184465fb90a39aec05a2e0`；r21 IPA #21 已成功但未下载入 evidence（仅 CI 记录）；**r22 `6,837,573 B` / sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`（audit 16/16，最终包）**；主二进制 r22 `62aef037…`（22,691,352 B）≠ r20 `0c35e6a8…`（22,667,424 B）≠ r19 `7374216a…`（22,666,504 B）≠ r18 `a3f73e0f…`（22,657,528 B）。（r18/r19/r20 均 audit 16/16。）
- 版本单一源 `ios-v3/App/Version.xcconfig` = `2.5.11 (14)`。

## 3 真机（r22 = 最终包；r19 候选）

- 设备：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；手机/电脑同一 Wi-Fi；全能签自动发现当前局域网。
- 安装：**r22 04:37:32** `Installation succeed`（`device/install-final.log`）；r20 03:34:52（`install-r20.log`）；r19 02:37:50（`install-r19.log`）；r18 02:21:16（`install-r18.log`，中间候选）。r19→r22 产品差异：**仅** `Time.swift`（新增 `pickerOverlayDismissTimeout`/`pickerOverlayDismissPoll` 常量）+ `DocumentPickerLive.swift`（等临时窗口退场）。
- **T34**：成功路径：周杰伦歌手页显示更多 20→40 首（`device/final-t34-07/08`）；失败窗口（飞行模式受控离线）：0.5s 仅转圈（mtime 02:51:30.004）、8.6s 仍仅转圈（02:51:38.849）、10.1s 才出现「已显示 40 / 1705 · 刚才没取到，点重试」（02:51:40.629）；关飞行模式后点重试恢复追加（`final-t34-20/21`）。精确 10s 边界由 `ArtistDetailModelTests` 钉死。
- **T35**：播放页《千里之外 (Live)》金志文/白雪点歌手 → 全宽贴底、顶部 24 圆角、0.97 不透明、背景控件不透出；点遮罩关闭（`device/final-t35-04/05`；对照 r17 旧图 `evidence/v3-M8-13/device/13-t27-chooser.png`）。
- **T36（r22 重验，`device/final-r22-t36-*`）**：菜单 →「导入本地音乐」→ 等待菜单临时窗口退场（1.1s 截图还在等，2.0s 选择器已弹出；`final-r22-t36-02→03/04`，无 ImportSheet 中间页）；取消回下载页（`05`）；空态 CTA 同样直达（`06`）；选 1 个不支持格式文件 → 选择器退场完成后才出现 ImportSheet 结果页并显示失败文案（`07`）；页内追加选择再次弹选择器（`08`）→ 取消回结果页（`09`）→ 关闭回下载页（`10`）。r19/r20 历史证据保留在 `device/`。
- **T34/T35/T37 证据来自 r19**（`final-t34-*`、`final-t35-*`、`final-t37-*`），r19→r22 只改 `Time.swift` 常量与 `DocumentPickerLive.swift`，上述路径代码未变（`final-fix-scope` 判据）。
- **T37**：搜索「千里之外」酷我多歌手行显示单斜杠 `/`：刘嘉佳/梅小琴、雨宗林/杨蔓（`final-t37-qianli-scroll-1`）、周杰伦/费玉清/许…（`scroll-2`）、宋祖英/周杰伦（`scroll-4`）；周杰伦歌手页内酷我 千里之外 周杰伦/费玉清（`final-t34-07`）；无 `\`/`∨`/`//`。
- 计时口径：截图文件墙钟 mtime；录屏仅作过程补充（mp4 fps 元数据不可靠，未用于计时）。

## 4 任务对照（T34–T38）

| 任务 | 实现要点 | 自动/CI 证据 | 真机 |
|---|---|---|---|
| T34 | `TimeBudget.artistMoreRequest=10s`/`artistMoreAttempt=3s`/backoff 300ms；`artistMorePolicy` 最多 3 次尝试（3s×3+2×300ms=9.6s<10s）；`ArtistDetailModel` 迁 JZDomain + 注入 `sleepForWindow` + `ArtistMoreWindow.remaining`；窗口内保持加载不露失败；403/429/cancelled 永不重试 | Core 1797/0（ArtistDetailModelTests 2 + ArtistMoreWindow 1 + RetryPoliciesTests）；G36 R15/T34；CI verify-fast #46 logic 1797/0、adapters 37/0 | r19 离线受控：0.5s/8.6s 仅转圈→10.1s 失败文案→手动重试恢复；成功 20→40 首（`device/final-t34-*`）；r19→r22 代码未变（复用） |
| T35 | `PlayerArtistSheet` 去左右 16/底部 24，`.frame(maxWidth:.infinity)`，`UnevenRoundedRectangle` 顶部 24 圆角，`.ignoresSafeArea(.bottom)`；`floatingDarkSurface=0.97`；保留点外部关闭与标识 | G36 R15/T35；CI verify-fast #46 + UI #42 | r19 chooser 全宽贴底+0.97 不透明，点遮罩关闭（`device/final-t35-*`）；r19→r22 代码未变（复用） |
| T36 | `DownloadsScreen.beginImport`→`pickAndBeginImport()`；`ImportSheet` 去 autoPick/中间态；`LocalLibraryModel` pick/beginImport 共用 prepare/finish 与唯一导入引擎；`DocumentPickerLive` 等 dismiss 完成再 `.picked`，`dismissingPick` 防抢 cancelled；**最终：先等高于 normal 层的可见临时窗口退场（`TimeBudget.pickerOverlayDismissTimeout=1.5s`/`pickerOverlayDismissPoll=30ms`）再按原路径 present**（r20 的 host/presentingViewController 重试方案已回退） | G36 R15/T36（最终锚点+红例）；CI verify-fast #46 + UI #41 24/0 + UI #42（final） | r22 菜单/空态直达选择器（菜单路径等待最多 1.5s）、取消回下载页、选中后 ImportSheet 结果页、追加选择、关闭（`device/final-r22-t36-*`）；r19/r20 历史保留 |
| T37 | `ArtistText.escapeCode` 消费任意层反斜杠+代理对；`decodeUnicodeEscapes` 不残留；真实夹具断言 `林俊杰/周杰伦` | Core 1797/0（ArtistTextTests + SearchParsingTests）；G36 R15/T37；adapters 37/0 | r19 酷我多歌手行单 `/`（刘嘉佳/梅小琴、雨宗林/杨蔓、周杰伦/费玉清/许…、宋祖英/周杰伦）；r19→r22 代码未变（复用） |
| T38 | AGENTS §0-C / README §0f / KB-0007 规则迭代 / HANDOFF 模板 §5b / G37 锚点与红绿考试；kb_lib 校验 | `kb.py check` 29 张；G36/G37 考试；本地 + CI #46 gates 66/66 | 不适用（流程/文档） |

## 5 独立裁判

- 判决文件：`judge/verdict.json`（以及 `judge_history` 中历轮 `verdict-round*.json` / `judge-m8-14-round*.md`，若有）；manifest 的 `judge`/`judge_history` 由 `scripts/build_manifest.py` 动态读取。
- 第 1 轮（2026-12-27T05:59:01+08:00）：**FAIL**（3 项 MUST_FIX 均为文档事实错误，已全部修复：r22 安装时间 04:37:32、T39 最终 RUN 改 IPA #22、真实夹具反斜杠 8→4；产品/CI/真机/KB 核心证据全部通过）；报告 `judge-m8-14-round1.md`、判决 `verdict-round1.json`（历史保留）。
- 第 2 轮（2026-12-27T06:03:15+08:00）：**PASS（0 MUST_FIX）**；3 项 MUST_FIX 逐项复核已修、T34–T38 结论一致、manifest 指纹/CI/本地/KB 一致；报告 `judge-m8-14-round2.md`、判决 `verdict-round2.json`；最终判决 `judge/verdict.json`（round 2，final，PASS，0 MUST_FIX）。

## 6 未验 / 风险（如实登记，每条给建议）

- **下载库数据异常（先于本轮，未修复）**：r19/r20/r22 下载页 0 首 / 0 B；`Documents/Download/Music` 为空（mtime 01:19:58），`Data/Downloads.json` payload=[]（born 01:19:58），`.bak` 1 条；`Download_backup` 690 个原始文件仍在；`Favorites/Settings` 等其他数据仍在。清空时刻早于 r18/r19/r20/r22 安装与本会话，根因未确定；本会话未删除/恢复任何用户文件。建议：保留现场，由老板决定是否从 `Download_backup` 恢复（导入会写入新记录）或排查 01:19:58 的清空来源（需看当时安装/操作记录）。**不要把它当成 r19/r20/r22 引入的回归，也不要擅自恢复/清空。**
- **T34 的 429 红线**：429 不自动重试，只发 1 次请求并等满 10s 显示失败（延迟暴露失败）；若老板希望 429 也恢复，需要改红线/加冷却源（另立需求、评审代价）。
- **T34 窗口内重试上限 3 次**：快速失败时 ≤3 次尝试后不再发请求，只保持加载到 10s；这是为不制造高频请求的折中。若要求 10s 内持续重试，需扩展时间窗策略并与红线一起评审。
- **T36 真机未验成功导入**：当前库为空且不擅自写入用户数据；真机验证了失败路径/退场时序/追加选择/取消（r22）；真实成功导入由 Core 导入引擎测试 + `DownloadsUITests` 覆盖。建议：等老板决定恢复下载库后再用真实文件做一次成功导入复核（不会影响原文件）。
- **T36 菜单等待代价**：有可见临时窗口时最多等 1.5s（`TimeBudget.pickerOverlayDismissTimeout`），r22 真机菜单入口点击后约 2.0s 才弹出选择器（1.1s 仍在等）。建议：后续按菜单窗口精确识别缩短等待（本轮不再改，避免再引入波动）。
- **T37 历史数据**：历史发现日缓存/已导入歌单的旧脏歌手不回溯；缓存按日过期。建议：等缓存自然过期（或清缓存）。
- **UI 历史失败**：UI #39（r19）24/2 = 菜单入口选择器退场竞态（已在 r21/r22 修复并真机复验）+ `SystemSurfaceUITests.testRecognizeIntentStartsListening`（搜索入口 isHittable；Shell/Recognize/Discover 代码自 `de729c31` 起未改，属隐藏 Tab hitTest 的测试偶发项）；UI #40（r20）24/2 = r20 的 host/presentingViewController 重试方案破坏空态 CTA 并让菜单用例 Lost connection（已回退）。最终 UI 以 #42 为准。**建议：若 #42 再现 SystemSurface 偶发，按已有 flake 记录只重跑该类，不改产品；若 Downloads 导入用例失败，先看 `ci/ui-targeted-m814-final4-*` 日志定位。**
- **verify #45（r21）G01 红**：1500ms/30ms 内联在 `DocumentPickerLive` 触犯 G01；r22 把两个常量移入 `TimeBudget`（值不变）后 verify #46 绿。**建议：时长/阈值一律进 `TimeBudget`，不要内联。**
- 旧线 `ios/` 冻结未动。

## 7 交付状态 / 文件索引

- 最终包：`ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（r22，audit 16/16）；r21/r20/r19/r18 仅历史，不交付。
- 关键文件：`device/README.md`（T34–T37 真机逐项，r22 T36 重验）、`device/container-state-2026-12-27.txt`（数据异常取证）、`ci/*`（verify-fast #42–#46、IPA #18–#22、UI #39–#42）、`local/*`（Core/适配器/gates/KB/G36）、`scripts/build_manifest.py`、`manifest.json`、`judge/*`。
- manifest：`criteria` 全部 OK、`pending_fields` 为空、`files` 指纹与磁盘一致（生成后校验）。
