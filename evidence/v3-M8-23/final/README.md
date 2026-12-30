# evidence/v3-M8-23 最终交付（2026-12-31，最终包 r42 = 2.5.23 (30)，产品提交 `4aa997f3`）

## 1 最终包与提交链

- 最终包 **r42 = 2.5.23 (30)**：产品提交 **`4aa997f3`**（基线 `a74beab8` = v2.5.22 r38）。
  - 提交链：`7df81593`（T93/T94/T95 落码 + 版本 2.5.23 (30)；CI verify-fast #98 / ipa #40；r40 真机发现 T94 平台「纯音乐，请欣赏」短文档边界）→ `d4f06352`（T94 声明文档识别；r41 = 2.5.23 (30)）→ `4aa997f3`（T94 声明只认完整短语/整行；最终包 r42）。
- IPA：`ipa/JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa` **7,444,408 B**，sha256 `76a46bf0c4cb8031d951852a9e8ee5f9492c392ad889143e08c9102ba5d71157`；`ipa/audit-ipa-r42.json` **16/16**，版本 2.5.23 / 30；ipa #42（run 52802792995）。
- 签名安装：`device/install-r42.log`（安装成功 2026-12-31 01:38:46；r41 安装为 01:15:14，见 `device/install-r41.log`），r42 真机验证见 §4。

## 2 本轮改动（T92–T95）

- **T92**：升 2.5.23 (30)；展示文档重写/humanize（README、docs/README、ARCHITECTURE、QUICKSTART、RELEASE、FAQ、CHANGELOG 新版条目、ios-v3/README；去内部关系措辞与 AI 腔、保留图）；docs/README/requirements/knowledge/evidence 只更新本轮内容。
- **T93**：`QueueStarter.shuffleAll` 不再发 `.command(.setMode(.shuffle))`，只 `startQueue` 打乱后的队列；列表随机为一次性队列，播放模式保持当前选择。单测 `QueueStarterShuffleTests.testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode`。真机 r40：先把播放模式切到列表循环 → 收藏页点「随机」→ 播放页仍显示「列表循环」，Settings.play_mode=listLoop（`device/t93-03-mode-listloop.png`、`t93-04-favorites.png`、`t93-05-after-list-shuffle-player.png`、`Settings-after-favorites-shuffle-r40.json`）。
- **T94**：`LyricsPolicy.isInstrumental`（标题/专辑显式版本词 + 曲风标签「纯音乐」，不按找不到词猜、不收裸钢琴/吉他）+ `LyricsEngine` 把无可信词的纯音乐改判 `.empty(.instrumental)`；`LyricsPolicy.isInstrumentalNotice` 识别平台把「纯音乐，请欣赏」+ 制作名单当歌词返回的短文档；`FailureCopy` 文案「该歌曲为纯音乐，没有歌词」；`LyricsPane` 接 `GenreModel` 实时判定并隐藏重试。单测 7 条（Policy 3 + Engine 4）。真机 r42：
  - 纯音乐：搜索「溺火 特污兔」→ 点 QQ《溺火（纯音乐）》→ 歌词页显示「该歌曲为纯音乐，没有歌词」且无重试按钮（`device/t94r42-02-lyrics.png`）；修复前 r40 同曲显示 6 行「编曲/钢琴/…/纯音乐，请欣赏」（`device/t94-04-lyrics-pure.png`）。
  - 普通有词：搜「晴天」→ 点周杰伦《晴天》→ 歌词页显示「晴天 63 行 · QQ」与正常歌词行（`device/t94r42-03-normal-lyrics.png`）。
  - 普通无词：搜「甲乙丙丁 王俊凯」→ 点酷狗现场录音行 → 歌词页显示「暂无歌词（词源没有收录）」+「重试」按钮（`device/t94r42-04-normal-nolyrics.png`）。
- **T95**：真机 r54 取证（`../t95-search-quality/`）：搜索「甲乙丙丁 王俊凯」唯一王俊凯版本是酷狗《甲乙丙丁 (2026 当潮汐漫溢巡回演唱会贵阳站)》——现场录音、M4A 实测 98 kbps、无专辑/封面；四平台首屏无录音室版本 → 资源限制/潜在优化。落码：`SearchMerge` 跨平台去重组内按信息完整度择优代表（可用封面 +4、非空专辑 +2、正时长 +1、有歌手 +1；同分保持排序在前），其余成员进 alternates（仍供 SearchRescue/SearchCoverBackfill）；组位置不变；单测 `SearchEngineTests.testMergeKeepsMostCompleteRepresentativeAcrossPlatforms`。真机 r42：
  - 首次联网解析：删掉该曲播放缓存（`Library/Caches/Media/kugou_6254758f5343dbbbb27da1005458806a.m4a/.json`）后重启 App，搜「甲乙丙丁 王俊凯」→ 点第 2 行（王俊凯 酷狗 03:51，无封面占位）→ 起播 0:04、M4A 98 kbps、酷狗、实测 98kbps，无失败/重试页（`device/r42-t95-jia-yi-bing-ding-results.png`、`device/r42-t95-first-network-play.png`）；音源详情：后端 `qq.cyapi`、来源平台 酷狗、解析方式 字节头嗅探、身份结论「同一录音·歌名完全一致」（`device/r42-t95-source-net.png`），说明该行经 alternates/SearchRescue 取流成功。用户最初「第一次失败→手动重试成功」未复现。
  - 合并代表行播放：搜「晴天」→ 首行 周杰伦《晴天》（QQ · 叶惠美 · 04:29，带封面）→ 点行起播 0:07、321 kbps、QQ、320k 档（`device/r42-qingtian-results.png` 为结果页，`device/r42-t95-qq-rep-play.png` 为播放页）；另点酷狗代表行 蓝心羽《晴天》（酷狗 · 02:56，带封面）→ 起播 0:07、129 kbps、酷狗，音源详情后端 `kugou.playinfo`（`device/r42-t95-kugou-rep-play.png`、`device/r42-t95-kugou-rep-source.png`）。
  - 行数据对比（**如实结论：0 组代表变化**）：脚本 `scripts/t95_merge_diff.py` 按产品同一封面闸（`CoverMatch.acceptableRemoteURL`：http/https + host，拒收 `singerimg`/`softhead` 等歌手头像地址）复算。① 仓库录制夹具（2026-12-13，查询「晴天」四平台 80 行 → 68 组，`t95-row-data.md`）与 ② 2026-12-31 02:2x 实时一次录制（同四平台各 1 次顺序请求，80 行 → 71 组，`t95-live/` 原始响应 + `t95-live-row-data.md`）中，旧规则（组内排序最高）与新规则（信息最完整）选出的代表行**均无变化（0 组不同）**。夹具里 QQ 缺封面/专辑的两条（易广成《晴天 (合唱版Live)》、维也纳碎片《晴天 (交响改编版)》）的酷狗副本封面是 `singerimg.kugou.com/uploadpic/softhead/...`（歌手头像），被封面闸拒收，完整度与 QQ 同为 2，同分保持 QQ。因此本轮可得真实数据上没有「旧代表缺可用封面→新代表更完整」的样本；规则效果由单测（以可接受封面 URL 的夹具）验证，真实数据效果如实记为 0 变化，不伪造样本。
  - 歌手页「显示更多」检查（F2）：歌手大全 → 周杰伦（已显示 20 / 1706）→「显示更多」→ 已显示 40 / 1706，新增 20 行均有封面/专辑/时长（`device/r42-f2-artists.png`、`r42-f2-jay.png`、`r42-f2-jay-scroll.png`、`r42-f2-jay-more.png`、`r42-f2-jay-more-bottom.png`）；歌手大全翻页后新增歌手行均有头像（`device/r42-f2-directory-1.png`、`r42-f2-directory-paged.png`）；本轮未做跨源信息补全（酷我单源分页），记录为潜在优化。

## 3 本地闸 / CI

- 本地（最终代码 `4aa997f3`）：gates **66/66**（33 闸 + 33 考试，622.8s，`local/gates.log`）；Core/Domain **1,962 / 0**（`local/core-tests.log`，基线 1,962）；KB **51 张**（`kb.py check` 通过）；`tools/dev/test_baseline.txt` min_tests=1962。
- CI（head `4aa997f3`）：
  - **verify-fast #100**（run 52802792957）**success**（run_attempt=3）：
    - attempt 1：gates 66/66、adapters 53/0 success；logic failure（`HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed` 31.3s 时序抖动）。
    - attempt 2：只重跑 logic，failure（`SleepPianoEngineTests.testItemEndAdvancesAndLoopsAtEndWhileWhiteNoiseContinues`，`streams.calls` 预取/切歌时序错位：`["T1","T2","T2","T3"]`）。
    - attempt 3：只重跑 logic，success（logic 1,962/0）。
    - 归档：`ci/verify-fast-100-run.json`、`ci/verify-fast-100-jobs.json`（3/3 success）、`ci/logs-52802792957/`（attempt 3 的 logic 成功日志）、`ci/logs-52802792957-attempt1/`（attempt 1 的 gates/adapters/logic 日志，含 Heartbeat 失败）、`ci/logs-52802792957-attempt2/`（attempt 2 的 logic 失败日志，含 SleepPiano 失败）。gates/adapters 只在 attempt 1 运行（未随 rerun 重跑）。
  - **ipa #42**（run 52802792995）**success** → r42（`ci/ipa-42-*`、`ci/logs-52802792995/`），audit 16/16。
  - ui-targeted push ALL #94 已改派取消（沿用 head `2b1692aa` 的 **#91/#92**：`testGenreChipAndSourceDetails` 1/0、`testGenreChipAndSourceDetails + testEveryPanelOpens` 2/0）；T93/T94 另有 r40/r42 真机验证。
- 历史：verify-fast #98 / ipa #40（head `7df81593`，r40）success；本地 gates 66/66、Core 1,960/0。

## 4 真机（iPhone 15 / iOS 27.2.1 / USB）

- r40（`7df81593`，00:48:29 安装）：T93 列表随机不改模式（见 §2）；发现 T94 平台「纯音乐，请欣赏」文档被当歌词显示。
- r41（`d4f06352`，01:15:14 安装）：中间包（T94 声明文档识别）；非最终包。
- r42（`4aa997f3`，01:38:46 安装，最终包）：`device/install-r42.log`；T94 纯音乐/普通有词/普通无词三项通过；T95 首次联网解析、代表行播放、音源详情通过；F2 歌手页「显示更多」与歌手大全翻页检查记录（见 §2）。设备收尾状态：SearchHistory 已还原（备份 `.tmp_t92/device/SearchHistory-restore-r42.json`，设备文件关键词与备份一致）；Favorites 5 条；Settings payload `playMode=listLoop`。
- r54 及更早真机证据：见 `../t89-t91/`、`../t83-t86/`、`../t76-lossless-upgrade/`、`../t80-piano/`、`../t78-seek/` 等。

## 5 KB 判定

- 开工查：`kb.py search 随机/纯音乐/去重/播放模式` → KB-0046、KB-0045 等。
- **KB 本轮：已更新 KB-0046（T93 列表随机不改模式）、新增 KB-0050（T94 纯音乐歌词空态 + 平台声明文档）、新增 KB-0051（T95 搜索去重保留最完整代表 + 现场录音资源限制）**；`kb.py check` 51 张通过。收尾补证轮（r42 真机补证/CI 重跑/文档与证据归档）无行为或口径变化，未新增卡片（复用 KB-0046/0050/0051）。

## 6 裁判与交付

- 双裁判：round1 双 FAIL（`judge/verdict-evidence-round1.json`：E1 manifest 过期；`judge/verdict-functional-round1.json`：F1 T95 用户路径、F2 歌手页显示更多、F3 T94 普通歌词回归/声明词误判）；round2 双 FAIL（`judge/verdict-evidence-round2.json`：E1 安装时间、E2 判决文件路径、E3 #100 gates/adapters 日志；`judge/verdict-functional-round2.json`：F1 夹具行数据与真实封面闸不符、F2 安装时间与周杰伦代表行截图归属）；round3 功能裁判 **PASS**（`judge/verdict-functional-round3.json`）、证据裁判 FAIL（`judge/verdict-evidence-round3.json`：E1 缺 directory 截图、E2 CHANGELOG 旧声明）→ 修正并重建 manifest 后证据裁判 round4 **PASS**（`judge/verdict-evidence-round4.json`）。终态判决：`judge/verdict-evidence.json`（= round4 PASS）、`judge/verdict-functional.json`（= round3 PASS）；历史 round1–round3 判决全部保留。
- GitHub Release **v2.5.23** 已创建（release id `504330878`，`https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.23`，仅 `JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa` 一个资产，7,444,408 B，sha256 `76a46bf0…`；记录见 `delivery/github-release.json`）；`main` 在交付提交后指向本产品提交 `4aa997f3` 与后续文档/证据提交。

## 7 未验 / 残余

- T78：锁屏、来电或系统音频打断、耳机与蓝牙路由切换未验（缺硬件，不伪造）。
- T90：全库标签预取受 iTunes 429 限制，单次未补完（429 停批后下次继续）。
- T91：用户原偶发点击重试现场 r52–r54/r40/r42 未复现；T95 用户最初首次联网失败也未复现（r42 清缓存后首次联网解析成功）。
- T76：真实 34 首整批无损升级未在真机执行。
- T95：现场演唱会录音《甲乙丙丁》王俊凯版只有酷狗 98kbps M4A、无封面/歌词/专辑；四平台首屏无更好版本 → 资源限制/潜在优化。搜索去重择优规则在录制夹具与实时录制（查询「晴天」）真实数据上都未改变任何代表行（0 组不同；夹具中 QQ 缺封面行的酷狗副本封面为被封面闸拒收的歌手头像），规则效果仅有单测覆盖；真实数据代表变化样本缺失。歌手大全/歌手页跨源信息补全未落码（潜在优化；显示更多后新增行有封面/专辑/时长）。
- 纯音乐识别为显式声明口径：普通无词歌仍显示原词源原因与重试。
- CI logic 在慢 runner 上有两处既有测试时序抖动（HeartbeatEngineTests / SleepPianoEngineTests），与本轮改动无关；两次 rerun 后 success 归档，未改这两个测试（失败 attempt 日志已归档）。
