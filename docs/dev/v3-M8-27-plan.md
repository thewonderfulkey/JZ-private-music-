# v3-M8-27 计划（2027-01-02：T127 同录音换名识别 + T129 搜不到 LilaS 调查 + T130 下载重复确认）

> 状态：进行中（T127/T130 已落码 + 本地 WSL 测试；T129 只读调查完成、不改产品代码）。本片是 **2.5.29 (36) 最终包** 的收口片：在 M8-26 的 T123（下载 Tab 分页）/T124（同名身份两类）/T126（切 Tab 更卡）/T128（转写调研）基础上，完成老板后续追加的 T127 / T129 / T130，**只出一个最终包**（老板 2027-01-02 15:0x「先不用给我出过程包了，所有的问题台账全部做完之后给我出一个最终包即可」；其后 17:5x / 19:35 / 20:20 追加 T127 下轮、T129、T130）。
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

## 4 验证与交付计划

- 本地：WSL `swift test --package-path ios-v3/Packages/JZCoreKit`（预期 2068 tests / 0 failures：M8-26 的 2046 + T127 5 + T130 16 + 其它补充）；`run_all.py` 全量闸（预期 68 项全绿，含 G01/G06/G18/G36/G38 + 考试）；`python tools/dev/kb.py check`。
- CI（最终 head）：verify-fast（gates 68/68、logic 全量、adapters）；fast-ipa → **最终包 r76**；ui-targeted（DownloadsUITests、FavoritesUITests 等受影响类；含 T123 分页断言修正与 T130 用例）。
- 真机：最终包含 M8-26 已核对的 r75 真机证据（T123/T124/T126：`evidence/v3-M8-26/device/r75-manual-verification.md`）+ T127/T130 的用户路径验证（待最终包安装；如缺真机如实登记，由 UI/单测+闸覆盖）。
- 证据：`evidence/v3-M8-27/`（README、manifest、CI run/jobs/日志、本地日志、需求、KB）；双裁判（证据对账 + 功能，见 `tools/dev/judge-v3.md`）。
- 交付：版本 **2.5.29 (36)**；GitHub Release v2.5.29（唯一最终 IPA）；飞书交付群（只发一个最终包）；push main；台账 T123/T124/T126/T127/T129/T130 done。

## 5 KB 本轮

- T127：KB-0063 追加（系统词典读音键 + 罗马音近似紧规则 + 中文译名不做 + Linux 回退）；或新增 KB-0066。
- T129：KB-0063 追加（四平台目录事实；平台没有的版本不能靠身份规则找回；先查平台目录再查 App）。
- T130：新增 KB-0066（旧约定被重写遗忘的复盘 + DownloadDuplicateRules/IdentityEngine/G18 防再犯）+ KB-0018 补「旧入口按分支对照」。

## 6 待确认 / 风险

- macOS `CFStringTokenizer` 实测读音需 CI verify 日志核对（`T127 JapaneseReading.latinWords(米津玄師) = ...`）；若为 genshi（预期），由罗马音近似紧规则匹配 Kenshi Yonezu；若不是 yonezu/genshi 形态，按实测调整断言并在证据里写明。
- T130 真机：新面板/词条需要真机或模拟器 UI 证据（CI ui-targeted）；真实删文件/并存两份的文件系统行为由单测 + 引擎测试覆盖。
- T129 若老板仍复现「网易行像 mizuki」：需其播放页来源/音质/时长或播放诊断。
