# v3-M8-27 计划（2027-01-02：T127 同录音换名识别 + T129 搜不到 LilaS 调查 + T130 下载重复确认）

> 状态：进行中（T127/T130 已落码 + 本地 WSL 测试；T129 只读调查完成、不改产品代码；T131 已落码待提交/CI；T127 macOS 实测读音推翻原假设，已按实测修正跨文字紧近似并通过 WSL 定向测试）。本片是 **2.5.29 (36) 最终包** 的收口片：在 M8-26 的 T123（下载 Tab 分页）/T124（同名身份两类）/T126（切 Tab 更卡）/T128（转写调研）基础上，完成老板后续追加的 T127 / T129 / T130 / T131，**只出一个最终包**（老板 2027-01-02 15:0x「先不用给我出过程包了，所有的问题台账全部做完之后给我出一个最终包即可」；其后 17:5x / 19:35 / 20:20 / 22:5x 追加 T127 下轮、T129、T130、T131）。
>
> 需求来源：老板 17:5x（T127 范围 C + 「先查免费转写接口」→ T128 报告 `docs/dev/2027-01-02-转写与别名库调研.md`）；19:35–19:5x（T129 搜 `LilaS` 找不到 mizuki（瑞葵）版）；20:20（T130 旧版约定：下载已存在歌曲弹完整词条 + 确认是否还要下载，并要求反思为何被遗忘入 KB）。

## 0 历史查重（0-B / 0-C）

- T127：KB `名字`/`别名`/`转写` → KB-0063（身份两类 + 2027-01-02 17:5x 范围边界）、KB-0064（实例 vs 一类）、KB-0065（心形热路径）；T128 调研（系统词典 CFStringTokenizer、`.toLatin` 对日文汉字是中文拼音）；旧线 `ios/` 无同型实现。**归类：一类问题**（`IdentityEngine.addNameKeys` 只覆盖假名/拼音，任何含日文汉字的歌手名都会重现）→ 从共享 `IdentityEngine` 修。
- T129：KB-0063；`evidence/v3-M8-26/t129/README.md`；四家平台只读搜索（QQ/网易/酷狗/酷我各 1 次，limit 50）**均无 mizuki（瑞葵）版 LilaS**；网易专辑 API 返回 `code=-462`（要求绑手机）→ 按红线硬停、不再请求。**归类：非 App 合并 bug**（平台目录无该版本；T124 合并 QQ/网易录音室原版正确）。不改产品代码。
- T130：KB-0018（旧能力未迁移）、KB-0063、KB-0064、KB-0065；旧实现 `ios/JZMusicHelper/Services/DownloadFlow.swift:104–137`、`JZMusicHelperApp.swift:117–136`、`DownloadManager.localDuplicate(of:)`；v3 `DownloadEngine.enqueue` 只按 TrackID。**归类：一类问题**（所有下载入口共有的「已存在确认」约定缺失；不得按歌名/入口特判）→ 共享规则 `DownloadDuplicateRules` + 唯一 `IdentityEngine.sameRecordingExactTitle` + 引擎入口 + 面板词条视图 + 闸/测试。

## 0.1 允许改 / 未动 / 影响面

- 允许改：
  - T127：新增 `JZCore/JapaneseReading.swift`；`JZCore/Identity.swift`（`addNameKeys` 接入读音键）；新增 `JZCore/IdentityAliases.swift`（T124/T127 别名规则拆文件满足 G06，含系统词典读音键与罗马音近似紧规则）；`JZCoreTests/IdentityJapaneseReadingTests.swift`；G38 锚点/红例 + `g38` 考试；需求 `docs/requirements/2027-01-02-同录音换名识别T127.md`。
  - T130：新增 `JZDomain/Download/DownloadDuplicate.swift`、`DownloadEngine+Duplicate.swift`；`DownloadEngine.swift`/`DownloadPorts.swift`/`DownloadVerification.swift`；`JZCore/FailureCopy.swift`（重复删除失败文案/码）；`JZFeatures/Download/DownloadModel.swift`、`DownloadPanel.swift`、新增 `DownloadDuplicateView.swift`；`JZCoreKit/Tests/JZDomainTests/DownloadDuplicateTests.swift`、`DownloadFakes.swift`；G18 锚点/红例 + 考试；需求 `docs/requirements/2027-01-02-下载重复确认.md`。
  - 收口：`ios-v3/UITests/DownloadsUITests.swift`（T123 分页 UI 断言：footer 双入口记录、不提前 break；T130 新用例）；`ios-v3/App/Version.xcconfig`（2.5.29 (36)）；G36/G38 锚点/考试；`tools/dev/test_baseline.txt`；CHANGELOG/README/RELEASE/QUICKSTART/ARCHITECTURE/ios-v3 README/plan/HANDOFF/KB/evidence/v3-M8-27。
- 未动：T124 版本/歌手两类判定结构（除 T127 追加读音键与罗马音近似）；搜索排序/完整度择优；下载状态机 `DownloadMachine`、记录格式 `DownloadRecordCodec`、落盘格式；播放队列；分页口径（8/80/+4/+24）；分享下载（T108）不加重复确认；旧线 `ios/`。
- 影响面：唯一 `IdentityEngine`（搜索合并、收藏去重/心形、补源/缓存/下载选档/封面版本）新增日文读音键与拉丁多词名近似；下载入口全部经 `DownloadModel.request` → 重复确认；下载文件命名（并存第二份唯一文件名）。

## 1 T127：同录音换名识别（日文汉字名 ↔ 英文罗马音）

### 1.1 根因

`IdentityEngine.addNameKeys` 的拉丁键来自 `simplified.applyingTransform(.toLatin)`（ICU）：假名→罗马音正确；**日文汉字→中文拼音**（如 米津玄師→`mi jin xuan shi`），与英文罗马音（Kenshi Yonezu）无交集；系统自带日文读音词典未用。

### 1.2 判据（用户可观察）

- R1 同一首：同一录音、歌手名一边是日文汉字一边是罗马音（例：米津玄師 ↔ Kenshi Yonezu；宇多田ヒカル ↔ Hikaru Utada）：搜索合并为一条（另条进 alternates）、收藏去重/心形同步、补源/缓存复用同一录音。
- R2 不误合：不同歌手/相似歌手、studio vs live、现场专辑不同版本仍判两首、不串音；同读音不同汉字歌名不靠读音猜合（本轮歌名不启用读音键）。
- R3 中文译名：本轮不猜、保留两行。
- R4 性能：读音键只在 `addNameKeys`（身份比较）计算；`FavoriteIdentityIndex` 仍先按歌名核心分桶（T126 不回归）。
- R5 离线/体积：不联网、不打包词典、无新依赖、不硬编码歌手名/罗马音。
- R6 平台回退：macOS/iOS 用系统词典；Linux（WSL）无 CoreFoundation 词典时回退现有 `.toLatin`（返回空、不崩）。
- R7 罗马音非标准读法：系统词典读音与官方罗马音只差一个字母时（如 げんし→genshi vs 官方 Kenshi），只允许「拉丁多词名：同词数 + 至少一词全等 + 其余长度≥4 且编辑距离≤1」的紧近似（单 token 不近似）。

### 1.3 修法

- 新增 `JZCore/JapaneseReading.swift`（唯一读音入口）：iOS/macOS 用 `CFStringTokenizer`（`ja_JP`、`kCFStringTokenizerAttributeLatinTranscription`）逐 token 取拉丁转写，仍含汉字的 token 跳过（不猜）；归一化（小写/去变音/只留字母数字）；Linux `#else` 返回空。
- `IdentityEngine.addNameKeys` 追加 `JapaneseReading.latinWords(raw)` 的别名键（复用 `addWordKeys` 的最多 3 词换序 + 空格分词键）。
- `IdentityEngine.groupMatches` 追加 `matchesRomajiVariant`（紧约束，见 R7）+ `isOneEditApart`；别名规则整体拆到 `IdentityAliases.swift`（G06 规模上限）。
- 测试：`IdentityJapaneseReadingTests` 5 条（系统词典/回退、现有 `.toLatin` 不回归、汉字↔罗马音正例、罗马音近似紧规则、反例不回归）；Apple 分支打印实测读音（`T127 JapaneseReading.latinWords(米津玄師) = ...`），供 macOS CI 日志核对。
- 闸：G38 增 T127 锚点（Identity 必须调 `JapaneseReading.latinWords`；JapaneseReading 必须用 `CFStringTokenizerCreate` + `kCFStringTokenizerAttributeLatinTranscription` + Apple 限定 + `#else` 回退；禁止硬编码示例歌手名/罗马音；禁止其它 Sources 绕过 IdentityEngine）+ 10 条红例考试。

## 2 T129：搜不到 LilaS 的 mizuki（瑞葵）版

- 结论：**不是 App 合并 bug，不改产品代码**。四家平台搜索目录（QQ/网易/酷狗/酷我各 1 次只读，limit 50）均无 mizuki 版 LilaS；官方目录与官网证实录音室原版 = Honoka Takahashi（たかはしほのか），mizuki 版是 Billboard Live 2023 现场翻唱；JZ 只接四家在线搜索/取流。
- T124 合并 QQ（たかはしほのか）/网易（Honoka Takahashi）录音室原版符合平台元数据；「网易行听像 mizuki」无元数据可复现（r75 录屏里网易本地文件 04:06 Honoka Takahashi FLAC 1764；老板在 r75 00:72 左滑删除了两条 LilaS 本地文件，手机离线）。
- 证据：`evidence/v3-M8-26/t129/README.md` + 4 平台搜索 JSON（含网易专辑 API `-462` 验证拦截记录）；KB-0063 追加 T129。

## 3 T130：下载已存在歌曲的完整词条确认（恢复旧版约定）

- 需求：`docs/requirements/2027-01-02-下载重复确认.md`。
- 纯规则 `JZDomain/Download/DownloadDuplicate.swift`：`DownloadDuplicateRules.matches`（只收已完成且文件在；同 TrackID 或唯一 `IdentityEngine.sameRecordingExactTitle`；按完成时间新→旧）、`prompt`（是否展示/展示哪条/命中数）、`details(for:)`（封面、歌名、歌手、专辑、时长、音质/格式、大小；缺项 nil 不编造）、`DownloadDuplicatePrompt.plan(for:)`（取消/并存/覆盖路由）。
- 引擎唯一入口：`DownloadServing.duplicateEntries(for:)`、`enqueueKeepingBoth`（新建记录/新 `DownloadID`/`DownloadFileNaming.uniqueFileName` 第二份不覆盖）、`enqueueReplacingDuplicates(deleteIDs:)`（确认后先 `blockedByNetwork`；只删同录音已完成条目 + 旁车 + 记录；删除失败返回 `FailureCopy` 可见失败不发起新传输）；既有 `enqueue` 语义（同 TrackID 已完成→`.alreadyDownloaded`）不变。
- 模型/界面：`DownloadModel.request` 先查重 → `panelPhase = .duplicate(prompt)`（不自动收起）；`resolveDuplicate` 按纯 `plan` 路由；`DownloadPanel` + 新增 `DownloadDuplicateView` 展示完整词条 + 三按钮（「仍然下载（两份并存）」「覆盖本地（删旧再下）」「取消」，AX 标识 `sheet.download.duplicate.*`）。
- 闸/测试：G18 追加 T130 锚点/红例（视图不得自判身份/硬编码；规则必须调 `IdentityEngine.sameRecordingExactTitle`；三个引擎入口与三按钮必须存在）；`DownloadDuplicateTests` 16 条（同 TrackID、括号歌名、歌手别名、live/instrumental/不同歌手不弹、并存两份、覆盖只删同录音、删除失败、WiFi-only 确认后拦截且不先删旧、取消无副作用等）。
- 复盘（KB）：旧版约定没进 v3 需求/验收表；下载入口把身份口径简化成 TrackID；闸只防第二源不防旧约定缺失；旧代码在冻结旧线没按分支对照。KB 卡 + KB-0018 补「旧入口按分支对照」。

## 3.5 T131：识曲灵动岛收口（老板 2027-01-02 22:5x 新增）

- 需求：`docs/requirements/2027-01-02-识曲灵动岛收口.md`（老板口径 + iOS 限制 + 验收 + 真机未验清单）。
- 已落码（工作树，待提交）：
  - `JZCore/Policies/RecognizeActivityPolicy.swift`：`snapshot(..., retryWindowOpen:)`，noMatch/failed 只在 45 秒重试窗口内发布（到期/释放 → nil）；新增纯策略 `RecognizeRetryWindowPolicy`（`seconds=45`、`ticks=45`、`shouldHold(after:sessionActive:allowed:)`）。
  - `JZCore/RecognizeActivity.swift`：`RecognizeActivityAction` + `RecognizeActivitySnapshot.actions`（result=[play, continueRecognition]；noMatch/failed=[retry, viewResult]；listening/resolving=[cancel, viewResult]；无收藏）；`shows*` 只读 `actions`。
  - `JZCore/RecognizeCopy.swift`：去掉 `activityFavorite/activityFavorited`；新增 `activityLockLine(title:)`（成功锁屏极简一行）。
  - `JZCore/Time.swift`：`TimeBudget.recognizeRetryWindow = 45s`、`recognizeActivityTermination = 2s`。
  - `JZDomain/Recognize/RecognizeEngine.swift` + 新文件 `RecognizeEngine+RetryWindow.swift` + `RecognizePorts.swift`：失败/没听出且 App 非前台 + 开启后台识别 → 会话与采集引擎保活 45 秒（注入 1 秒节拍）；窗口内 `start()` 复用已激活会话（跳过 beginSession，startCapture 只清 PCM）；到期/回 App/关后台识别/取消/成功立即释放；`retryWindowUpdates()` 推窗口状态；`setBackgroundRetryAllowed`。
  - `JZMusicUI/Recognize/RecognizeModel.swift`：订阅 `retryWindowUpdates()`，`syncBackgroundRetryAllowed()`（!appActive && backgroundRecognitionEnabled），窗口开闭驱动发布。
  - `App/JZIntents.swift`：`RetryRecognitionIntent` 回后台（`openAppWhenRun=false` + `LiveActivityIntent` + `AudioRecordingIntent` + `postAndWaitForHandling`）；`AppIntentRouter` 的 `.retryRecognition` 不再切页/切 Tab；成功「继续识别」用前台 `StartRecognitionIntent`。
  - `App/AppDelegate.swift` + `App/RecognizeActivityPublisherLive.swift`：`applicationWillTerminate` → `endAllOnTermination()`（≤2s 等待 end 所有识曲活动）；启动清理保留；强杀无回调（iOS 限制）。
  - `Widget/JZWidgets.swift`：动作行只遍历 `snapshot.actions`（去收藏）；成功锁屏极简一行（图标+歌名/已识别）；其它阶段锁屏保持进度/重试卡。
  - `tools/gates/g28_system_single_source.py` + 考试：后台 Intent 白名单改为 `RetryRecognitionIntent` + `CancelRecognitionIntent`（false + LiveActivityIntent，重试加 AudioRecordingIntent，仅 `postAndWaitForHandling`）；新增红例（重试改 true / 改回 post / 缺协议）。
  - 测试：`RecognizeActivityTests` +4、`RecognizeEngineTests` +6、`RecognizeFakes.SteppingRecognizeClock`。WSL 定向 IdentityJapaneseReadingTests 已过；全量待跑。
- 旧版本核查：`evidence/v3-M8-27/t131/old-version-check.md`（旧 iOS/Android/Windows 都没有实时活动/灵动岛；v3 首次 ActivityKit 是 M8-25 `db00cc33`；旧版本没有「杀进程关岛」能力可抄）。
- 未决：WSL 全量 + run_all 闸 + CI（fast-ipa 编译 Widget/App/T131；ui-targeted 识曲/设置/系统面类）；真机未验（后台 45 秒节拍、后台 Live Activity Intent 复用保活会话启动新一轮、成功锁屏极简一行、强杀残留/启动清理）如实写 residual。

## 4 验证与交付计划

- 本地：WSL `swift test --package-path ios-v3/Packages/JZCoreKit`（预期 2068 tests / 0 failures：M8-26 的 2046 + T127 5 + T130 16 + 其它补充）；`run_all.py` 全量闸（预期 68 项全绿，含 G01/G06/G18/G36/G38 + 考试）；`python tools/dev/kb.py check`。
- CI（最终 head）：verify-fast（gates 68/68、logic 全量、adapters）；fast-ipa → **最终包 r76**；ui-targeted（DownloadsUITests、FavoritesUITests 等受影响类；含 T123 分页断言修正与 T130 用例）。
- 真机：最终包含 M8-26 已核对的 r75 真机证据（T123/T124/T126：`evidence/v3-M8-26/device/r75-manual-verification.md`）+ T127/T130 的用户路径验证（待最终包安装；如缺真机如实登记，由 UI/单测+闸覆盖）。
- 证据：`evidence/v3-M8-27/`（README、manifest、CI run/jobs/日志、本地日志、需求、KB）；双裁判（证据对账 + 功能，见 `tools/dev/judge-v3.md`）。
- 交付：版本 **2.5.29 (36)**；GitHub Release v2.5.29（唯一最终 IPA）；飞书交付群（只发一个最终包）；push main；台账 T123/T124/T126/T127/T129/T130 done。

## 5 KB 本轮

- T127：**KB-0063 追加 T127 实测修正**（verify #132：系统词典实测 `yonetsu/gen/shi`；整名读音 ↔ 拉丁换序连写的跨文字紧近似规则、正反例、限制）。
- T129：KB-0063 追加（四平台目录事实；平台没有的版本不能靠身份规则找回；先查平台目录再查 App）。
- T130：新增 KB-0066（旧约定被重写遗忘的复盘 + DownloadDuplicateRules/IdentityEngine/G18 防再犯）+ KB-0018 补「旧入口按分支对照」。
- T131：**KB-0059 追加 T131**（动作集合去收藏、成功锁屏极简一行、45 秒保活后台重试、正常终止清理/强杀无回调限制、旧版本核查）；index 更新 KB-0059/KB-0063 摘要与 changes；`kb.py check` 通过（66 张）。

## 6 待确认 / 风险

- T127：**已实测并修正**——verify #132（head b0c31eb1）macOS logic 日志 `T127 JapaneseReading.latinWords(米津玄師) = ["yonetsu", "gen", "shi"]`，原断言 4 条红；已改 `readingCore` + `IdentityAliases` 跨文字紧近似 + 新单测（Linux 也过）。待新 head CI 复跑 macOS 实测断言。
- T130 真机：新面板/词条需要真机或模拟器 UI 证据（CI ui-targeted）；真实删文件/并存两份的文件系统行为由单测 + 引擎测试覆盖。
- T129 若老板仍复现「网易行像 mizuki」：需其播放页来源/音质/时长或播放诊断。
- T131 真机未验：后台 45 秒节拍、后台 Live Activity Intent 复用保活会话启动新一轮、成功锁屏极简一行视觉、强杀残留/启动清理（老板手机离线；如实写 evidence residual，不冒充已验）。
