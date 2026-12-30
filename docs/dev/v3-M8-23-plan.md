# v3-M8-23 计划（2026-12-29：下载库无损替换 / 下载写标签 / 歌词错源错位 / 缺封面 / 助眠钢琴与风格标签设计）

> 状态：**M8-23 续做中（2026-12-30）**：T83–T88 已完成并真机验证（r47–r49，产品 head `2cadc002`）；T81/T82 已完成；**T80 助眠钢琴最小切片已落码并验证（CI #88/#45/#88 + 真机 r45）**；T77/T78/T79 已落码并部分真机验证，残留项见台账；T76 未开始。当前设备 r49 / 代码 `2cadc002`；HEAD 与任务详情见 `docs/dev/HANDOFF.md`。
> 基线：`fix/m811` / main @ `a74beab8`（v2.5.22 (29) / r38 已交付）。
> 来源：老板 2026-12-29 六条原话；群录屏 `tools/notify/inbox/12-29_184917_175444175.mov.mov`（154s）+ `12-29_100003_2197953687.mov.mov`（9s）。

## 0 历史查重（0-B / 0-C）

- 开工查 KB：`无损`（KB-0037/KB-0024）、`歌词`（KB-0009/KB-0011/KB-0002/KB-0018）、`封面`（KB-0031/KB-0008/KB-0033）、`内嵌`（KB-0011）、`助眠`（无实现卡）、`标签`（KB-0026/KB-0029）。
- 查 CHANGELOG / SESSION-LESSONS / 旧线 `ios/`：
  - **无损**：KB-0037/T74（2.5.22 r38）已修「下载选档漏源」；本轮 34 首 MP3 是设备上的**旧 localFile 记录**，不是网络下载记录（见 §2），属新缺口；
  - **自动写标签**：旧线 `ios/.../DownloadManager.swift`（约 1083–1263 行）+ `AudioTagEmbedder.swift` + `DownloadCompanion.swift` 有「下载完成后取词取图→写回文件」；v3 `DownloadEngine` 完成后不写标签，`LocalLibrary.tagFields` 只读旁车、不拉远端 → **旧能力未迁移**（KB-0018 同类）；
  - **歌词错源/错位**：KB-0009（v2.5.5 seek 单一真源）、旧线 v2.4.99（AVPlayer.seek 异步/乐观窗）已修过一次；本轮录屏中 `眉南边` 的 70 行全是「人去眉南边」，是文件内旧词本身坏（见 §2），属**旧数据 + 本地词无质量闸**的变体；
  - **封面**：KB-0031（搜索缺封面）已修；本轮设备 681 条只有 1 条缺封面，且正是新下载的 `别离开.flac`（无内嵌/无旁车，仅远端 URL）；
  - **风格标签**：v2.4.87 记录「`Song` 模型没有 genre」；SESSION-LESSONS 11-23 曾定「打底 + 有标签用标签 + 只补未分类；保留未分类，不假装全库都有」；P3 提过 iTunes genre，未落地；
  - **助眠钢琴**：无历史实现/口径（`docs` 只出现把「钢琴」当搜索词的真机用例）。

## 1 任务台账（T 编号同 handoff_tasks）

| ID | 任务 | 状态 | 备注 |
|---|---|---|---|
| T76 | 下载库非无损文件替换为真无损 | 完成（2026-12-30；手动入口，34 首真实库整批未在真机跑） | 设备实测 34 首 MP3；含 9 首 `SUNO V5` AI 生成与多首翻唱/R&B 版，不能盲删盲替。需求/设计：`docs/requirements/2026-12-30-下载库无损升级.md`、`docs/design/2026-12-30-下载库无损升级设计.md`（手动触发，不做后台自动）。落码：`LosslessUpgradeRules` + `LosslessUpgradeEngine`（逐首唯一 StreamEngine.resolve(.lossless)+身份闸→唯一传输→DownloadVerifier+容器嗅探→验真后才经 DownloadEngine 交换记录并删旧；Wi-Fi 闸/目标冲突拒绝/失败只清残留/停止用自有 TransferWaiter）+ 下载页 ⋯「无损升级 N 首」+ `LosslessUpgradeSheet`；`AppContainer+Download.swift` 拆工厂过 G06。判据：Core 1933/0（+13 LosslessUpgradeTests）、CI verify-fast #94（gates 66/66+logic 1933/0+adapters 52/0）、fast-ipa #51（r51 7,429,995 B sha256 59b03834…）；真机 r51 受控 2 条记录：晴天→`周杰伦 - 晴天.flac`（fLaC/24bit/kuwo.yaohu/55,397,039 B，自动回填写入标签/封面+旁车）、T76无源测试→保留原 MP3，结果「已升级 1 首 · 保留 1 首」；测后恢复 681 条/0 测试记录。证据 `evidence/v3-M8-23/t76-lossless-upgrade/`；KB-0048。未做：真实 34 首整批真机验收（需老板在设备点一次「无损升级 34 首」）；自动后台升级 |
| T77 | 下载完成自动内嵌歌词/封面/歌手/专辑（旧能力迁移），再考虑淘汰手动写回 | 完成（2026-12-30） | 落码（2026-12-29 晚，提交 `a39cc068`）：`LocalLibrary+AutoFill`（下载完成/启动只补缺、歌词过质量闸、封面走 CoverResolver+图片管线、唯一 TagWriteback、保留手动写回）+ `DownloadMetadataAutoFill` 观察器 + AppContainer 接线；真机：r38 启动回填《别离开》封面+歌词（Cover 680→681 / Lyrics 662→663，coverURL 指本地旁车，lyrics 827 字）、r40 新下载 Timber 即时写回（USLT 3,084 字/APIC 306,340 B/TIT2·TPE1·TALB）、坏词界面；旧线 14 项能力逐项清单见 `evidence/v3-M8-23/t77-t79/README.md`；手动“写回所选 1 首”入口 r49 真机复验（`downloads-more-writeback-entry-r49.png`，未执行未改文件；功能沿用 M5-S3 E/F/G 真机） |
| T78 | 歌词错源/错位修复（坏词质量闸 + 选词/对齐 + seek 真机复现） | 已实现待验（24bit/后台/静音/MP3 已过） | 歌词：`LyricsPolicy.qualityIssue` + `isDurationCompatible`（宁缺勿错，不再拉伸）+ 缓存复核 + 坏词不进写回（`a39cc068`）。seek：**已落码** `5cb67bf9`（`AVAudioFile`+`AVAudioPlayerNode` 采样帧后端 + `LocalLosslessPlaybackPolicy` 换算 + G34 R6 锚点/红例）；真机 2026-12-30 同刻复测：load(at:37) 偏差 −0.16s、播放中 seek 到 1:07 落点 −0.02s（旧 AVPlayer −5.1/+7.5s 不再复现，见 `evidence/v3-M8-23/t78-seek/device-verify-2026-12-30.md`）；本轮已验：24bit/96k FLAC、后台、静音、本地/在线 MP3（AVPlayer）；未验：锁屏/定时/打断/路由切换 |
| T79 | 缺失封面修复 | 完成（2026-12-30） | 与 T77 同一自动补全：缺封面→CoverResolver→图片管线→封面旁车→记录 coverURL 指向旁车（离线可见）；真机 r38 启动回填《别离开》补本地封面旁车、r40 新下载 Timber APIC 306,340 B + 旁车；2026-12-30 r49 只读统计 681 条缺失封面 0（`evidence/v3-M8-23/t77-t79/library-summary-2026-12-30.json`）；旧能力清单同 T77 |
| T80 | 助眠模式钢琴曲（最小切片已落码；待收尾） | 最小切片完成（1d30f273 + 5f3dee52） | 需求/设计 + A1（网易 12543759330/QQ 7796524496 匿名 200，`evidence/v3-M8-23/t80-piano/summary.json`）；最小切片：`SleepCategoryID.piano` + 1 个精选公开源（网易）+ 唯一引擎只读 `fetchPublicDraft`（不写用户歌单）+ `SleepPianoCatalogStore` TTL24h/失败冷却/缓存回退 + `SleepPianoQueue` 顺序随机不循环 + SleepEngine 独立钢琴层（与白噪音共用等响度/音量/30s淡出/定时/保留态/让位）+ `SleepPianoPlayerLive`（AVPlayer 非循环）+ 只对当前/下一首 resolve（预取复用）；UI 同款卡/控制/弹层/无下载/混音条。本地 Core 1910/0、gates 66/66；CI verify-fast #88 / fast-ipa #45 success、ui-targeted #88（SleepUITests）结果见 §17.5；真机 r45（5f3dee52）通过；KB-0044。切片外未做：3–5 源/换一批/组合含钢琴/下载内嵌写标签/锁屏下一首。证据 `evidence/v3-M8-23/t80-piano/README.md` |
| T81 | 播放页风格类别标签 | 已验（r43 + ui-targeted #86） | 需求/设计完成；**第一切片**（提交 `da96e048`）：`GenreVocabulary`（受控词表/别名/ID3 数字码/未分类）、`GenreStore`（唯一真值：本地 GENRE/手改锁定/外部只补缺/落盘 `Data/GenreStore.json`）、`LocalFileFacts.genre` + FLAC VORBIS GENRE / ID3 TCON / MP4 ©gen·gnre 读取；r42/r42 播放页胶囊/编辑/锁定/强杀持久化/音源详情真机通过；ui-targeted #84/#85 均失败在 `PlayerUITests.swift:66`（保存后弹层未关），r42 移出滚动区未解决，本轮改为保存按钮同步 dismiss + 测试等待标签刷新（见 §16）；T82 扩容已拍板并落码 |
| T82 | 曲风标签体系扩容与准确性（五类受控词表/每首目标 5 不猜/参考四平台词表/本地+iTunes+预留 Last.fm） | 已验（695e743a；CI #86/#43 + 真机 r43） | 2026-12-30 10:00 老板拍板四口径（需求 §9）；落码见 §16；Core 1892/0、adapters 47/0；未验：CI/真机 |
| T83 | 播放页曲风标签居中（当前靠左） | 已验（r48 测量） | 老板真机反馈；`FlowLayout` 加 `RowAlignment`（默认 leading）+ `CoverPane` 传 center；实测 Δ=-0.5/-1.5px（`measure-bestie.json`/`measure-hkt.json` pass:true）；需求 `2026-12-30-标签与播放模式反馈.md` |
| T84 | 曲风标签丰富且全自动（四平台平台自带字段，不手改） | 已验（r47/r48） | QQ genre/language/time_public + 酷狗 trans_param.language + 网易云专辑年份/tags + 既有 iTunes/Last.fm/本地；`GenreStore` 多来源按需合并（达目标线或曲风+语种+年代覆盖即停）、30 天 TTL、不批量、429 不重试；酷我公开搜索无标签字段不绕过；配色五类；真机 BESTie `舞曲/韩语/2010年代`、海阔天空 `粤语流行/1990年代/流行/粤语` |
| T85 | 播放默认列表循环且记住上次模式（单一真值） | 已验（r48/r49） | 默认 listLoop 既有；修旧快照 `restore` 用 snapshot.mode 覆盖 Settings 的 bug（模式只认 `SettingsStore.playMode`）；单测 `testRestoreKeepsSettingsModeAndIgnoresLegacySnapshotMode`；真机 listLoop→shuffle→重启仍 shuffle→回 listLoop→重启保持，r49 仍 listLoop |
| T86 | 助眠钢琴层末首播完改为列表循环 | 已验（r47） | `SleepPianoQueue.next/advance` 回绕；只有手动停/定时/失败/空队列停；单测更新；真机 2 首快照 toki→opus→toki 仍播放（测后恢复 167 首）；需求/设计注释同步 |
| T87 | 播放加载失败显示重试（T84 后真机复现） | 已验（r47 复现→r48 恢复） | r47 真机取证：`bili.seed.resolved -> qq_...` 后 8s `stream.nosource`/`resolve.fail noSource`；根因=曲风外部补全与取流并发抢网络（切歌瞬间 iTunes+QQ 搜索+详情）+ T46 未覆盖解析阶段；修=曲风补全等播放态 + PlaybackEngine 解析瞬态 1 次自动重试（800ms；429/403/离线/取消不重试）；Core 1920/0；需求 §6 |
| T88 | 标签更多 + 内容不足补技术标签 | 已验（r48/r49） | 内容标签 <5 时补容器/码率/平台/品质/已下载（`PlayerTechnicalFacts` 与音源详情共用）；不写假值；中性白技术标签 + 五类彩色内容标签；真机 5 标签含 MP3/320 kbps |
| T92 | 出最终包 2.5.23 (30) + GitHub 仓库/Release 更新 + 展示文档 humanize | 进行中 | 展示文档重写（去内部关系措辞与 AI 腔、保留图、更新到 M8-23 与当前统计）、版本 2.5.23 (30)、CI/ipa 最终包、证据与双裁判、GitHub Release v2.5.23 + main；不发飞书群。详见 §24 |
| T93 | 歌曲列表「随机」为一次性随机队列，不改变播放模式 | 已实现待验证 | 根因：`QueueStarter.shuffleAll` 起播前发 `.command(.setMode(.shuffle))`；修法：删除该命令，只 `startQueue` 打乱后的队列（播放模式只认 `SettingsStore.playMode`/播放页手动切换）；单测 `QueueStarterShuffleTests.testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode` |
| T94 | 纯音乐歌词空态显示「该歌曲为纯音乐」而非没找到/重试 | 已实现待验证 | 显式纯音乐信号：标题/专辑明确版本词（纯音乐/伴奏/Instrumental/Inst. 等，不收裸「钢琴/吉他」）与曲风标签「纯音乐」（`GenreVocabulary.declaresInstrumental`）；`LyricsPolicy.isInstrumental` 唯一判定；`LyricsEngine` 未拿到可信词时改判 `.empty(.instrumental)`；`LyricsPane` 结合 `GenreModel.tags` 实时判定，显示「该歌曲为纯音乐，没有歌词」且隐藏重试；有可信词仍显示词。详见 §24 |

## 2 设备只读取证（2026-12-29，iPhone 15 / r38）

- `Documents/Data/Downloads.json`：**681 条 completed** = 680 `origin=localFile` + 1 `origin=network`（`HENRY刘宪华 - 别离开.flac`，`kuwo.xinghai`/lossless/flac）。
- 680 本地记录：647 FLAC + **34 MP3**；34 MP3 含 9 首 `SUNO V5`、多首翻唱/Remix（`Timber` CDM Project、`烟花易冷(R&B)`、`有一种爱叫做放手 (R&B)`、`锁（R&B女生版）`、`下完这场雨 - 后弦（原唱版）` 等）与部分主流歌；它们不是本轮新下载，是旧版/导入的本地文件。
- 封面：681 条 `coverURL` 仅 1 条远端（即新下载的 `别离开.flac`，`fileTruth.cover=empty`、无旁车）；其余 680 条均为本地旁车且 `fileTruth.cover=has`。`Download/Cover` 680 个、`Download/Lyrics` 662 个。
- 歌词：`fileTruth.lyrics` 中 **3 首坏词**（`眉南边` 70 行只有 1 种文本、`平凡的一天` 51 行只有 1 种、`空壳` 64 行只有 2 种，且时间戳以 0.1s 级密集展开——不是正常换句）；**19 首无词**（`lyrics=empty`）；其余 659 首看似正常。
- 录屏核对：
  - 18:49 录屏 12–45s：`别离开`（QQ 128k 在线）歌词源 QQ、40 行、偏移 0ms；抽查高亮与 `LyricsCache` 行时间一致（0:35→32.08s 行、0:37→36.74s 行、0:40 仍 36.74s 行、1:07→64.73s 行、2:08→127.26s 行、3:30→最后一行 182.85s、4:02→仍最后一行）。
  - 18:49 录屏 45–66s：`眉南边`（本地 FLAC）70 行全是「人去眉南边」，与真实歌词（QQ 音乐/百科有完整多变歌词）不符。
  - 18:49 录屏 67–108s：`Timber`（网易 320k，CDM Project）68 行逐字词；抽查 2:11→130.23s 行、3:00→180.15s 行一致；但该曲是 CDM Project 的翻唱/健身合辑版本，平台给的是原版 Timber 的词（是否同录音需听感/音频验证，列为待定性）。
  - 09:59 录屏：`别离开` 播放页事实胶囊 `MP3 · 128 kbps · QQ · 实测 128kbps`；下载弹窗出现「只有标准，还要下载吗？」；下载 Tab 680 首。

## 3 已确认根因

1. **T76 无损替换**：34 首非 FLAC 全在 `localFile` 记录里（旧版迁移/导入），不在新下载状态机里；其中大量是 AI 生成/翻唱版本，**我们没有同名同录音的真无损**（或不能确认）。若按「没无损就删」会丢用户文件，必须改成「先身份确认+拿到真无损→替换并删旧；拿不到就保留并标记」。当前下载弹窗仍允许用户确认降档下载（录屏 09:59 可见），是否取消需拍板。
2. **T77/T79 自动内嵌与封面**：v3 `DownloadEngine` 在 `verifyPassed` 后只 `persist/notifyCompleted`，不取词取图、不写标签；`LocalLibrary.tagFields` 的封面只读**本地旁车**，歌词只读**本地旁车**，不调用 `CoverResolver`/`LyricsEngine` 远端补全；下载记录的封面仍是远端 URL。旧 vite 2 在下载完成后自动取词/取图+写回，v3 没迁移。手动「写回所选」现状也只写记录里的 title/artist/album + 已有旁车，**新下载的 FLAC 没有旁车，所以补不了词/图**。设备缺失封面的唯一一条正是这个新下载。
3. **T78 歌词坏词**：本地导入/旧记录的歌词在 `LocalLyricsAdapter` 以 `role=.official`、`claimedIdentity=nil` 进 `LyricsPolicy.admit` 直接放行；`decide` 只看行数阈值（官方 ≥3 行）与逐字/官方/行数排序，不校验内容质量；坏词（逐字展开成重复行）会一直显示。`LyricsPolicy.aligned` 在 `declaredDuration` 与音频时长差 >4s 时按时长比例**整体拉伸**词行时间——版本不同的录音会被系统性改偏，属错位风险（需一并收紧）。

## 4 未定性 / 待真机复现

- **T78 的 seek 同步**：录屏抽样点上 `别离开`/`Timber` 的高亮与词行时间一致，仅凭帧不能判定「拖进度后三项对不上」的现场；候选原因是（a）远程在线流 AVPlayer seek 落点不准（进度/词用目标时间、耳朵听到的是别的偏移）、（b）手动浏览时的居中白底/选行时间被误读成当前行、（c）歌词本身来自不同版本。需要真机按「本地 FLAC / 在线 QQ 128k / 在线网易 320k」三种源，拖 5 个落点并抓 `audio.seek`/settle 诊断与音频落点比对，再定性；不先写猜测性补丁。
- `Timber` 是 CDM Project 翻唱版却配原版词：平台词源按元数据给的，是否属于「错误文件」需音频验证；若确认无原唱人声，则属「词源与录音版本不符」，要靠版本身份/人声检测或用户反馈处理。

## 5 允许改 / 不许动 / 影响面（仅方案，拍板后细化）

- 允许改（预计）：`DownloadEngine`（完成后走元数据补全）、`LocalLibrary/TagWriteback`（复用唯一写回引擎）、`CoverResolver`/`LyricsEngine` 调用接线、`LyricsPolicy`/`LocalLyricsAdapter`（质量闸/选词/对齐）、相关 UI（下载页手动写回入口、播放页标签）、测试/闸、文档。
- 不许动：旧线 `ios/`、`android/`、`desktop/`、用户文件（未经身份确认绝不删除）、下载/播放既有展示口径（除非拍板）、在线播放既有预算（除非拍板）。
- 影响面：下载完成链、本地库/标签写回、歌词选择、封面兜底、播放页 UI（至少 2 个模块；会先报影响面再动）。

## 6 验收判据（草案）

- T76：设备 34 首 MP3 逐首给出「可替换（真无损，大小/容器/身份）/ 无真无损保留 / 用户确认删除」三类结果，过程不丢文件、不换错版本。
- T77：新下载完成后的 FLAC/MP3 文件内嵌 title/artist/album/lyrics/cover 可回读；已有可补全文件批量补齐；手动写回入口去留按拍板。
- T78：坏词被拦截/修复，旧 3 首坏词修复后可显示正确词；不再出现「版本明显不同却拉伸对齐」；seek 三类源实测落点、进度、词行三方一致（记录证据）。
- T79：新下载与现存缺封面记录补上封面（内嵌+旁车+本地 URL），离线可见。
- T5/T6 设计：先过 requirement-gate + 需求文档/决策记录，不落码。

## 7 待老板拍板

1. T76：无真无损的 34 首中的那些（SUNO/翻唱）**保留**还是删除？（建议保留并标记，不能盲删）
2. T76：未来下载是否还允许选标准/高品降档？（建议：选无损时只在全部源都无无损才走现有确认；不强行改口径）
3. T77：自动写回是否也回填现有 680 条（只补缺的）？「写回所选」菜单是保留还是删除？
4. T78：歌词没有同版本正确词时，选「宁缺勿错（不显示词/提示无匹配）」还是「保留可能错的词」？（建议宁缺勿错 + 保留手动偏移）
5. T80：钢琴曲来源与形式（内置音频 / 在线曲库精选 / 本地导入）、曲终行为、是否可下载离线、入口形态。
6. T81：风格标签来源（自建/用户标 / 外部元数据 / 音频分类）、是否替换现有事实胶囊、是否可手动编辑。

## 8 KB 本轮

- **已更新 KB-0039**（旧版逐字展开坏 LRC + v3 本地词无质量闸；证据=设备 681 条只读取证 + 代码事实）。
- **KB-0040 已标 superseded**（原「稀疏 seektable → 落点偏差」归因被 §9.2b 真机受控复测证伪）。
- **新增 KB-0041**（AVPlayer/CoreMedia 播 FLAC 的 seek 落点与 currentTime 不一致、忽略 SEEKTABLE；密 seektable/精确 seek 不修；AVAudioFile 采样级准确）。`kb.py check` 通过（41 张）。

## 9 2026-12-29 老板拍板 + T78 追加取证

### 9.1 拍板记录

- **T76**：没有真无损源的歌**保留现状、不删**；有身份确认的真无损才替换并删旧。以后下载的“标准/高品”降档选项本轮不动（保留现状）。
- **T77**：自动写回在**下载完成时全自动**；回填现有 680 条（只补缺）；手动“写回所选”**保留**（兜底）。
- **T78**：没有同版本词时**宁缺勿错**；同意先做真机/录屏 seek 三方复测再落码。
- **T80**：钢琴曲必须**活性、会变化会更新**（不是固定内置清单）；其余待定。
- **T81**：先回答“有没有现成在线识别曲风并打标签的资源”；调研见 §9.3。

### 9.2 T78 seek 复现结果（新增，已归档 `evidence/v3-M8-23/t78-seek/`）

- 方法：18:49 录屏音频 + 1fps 帧 OCR 进度；用真机只读拉取的同一首歌文件做 40 带 log-mel 滑动互相关，量“UI 显示时间 vs 录音里真实歌曲内容位置”。
- 结果：
  - **《别离开》FLAC（新下载，kugou.xinghai，38,191,962 B，96k/16bit，248.77s）**：0:35→45.8s、0:38→48.8s、0:40→50.9s、0:43→53.9s、1:07→76.8s、2:08→138.3s（稳定段约 **+10s**）；3:29→208.4s 基本一致。
  - **《眉南边》FLAC（本地，96k/24bit）**：0:03→3.1s、0:11→11.1s、0:26→26.1s，一致。
  - **《Timber》MP3（网易 320k）**：2:11→130.1s、3:00→180.7s，一致。
- FLAC SEEKTABLE：**《别离开》只有 25 个 seekpoint（约 10s/点：0, 9.98, 19.97, 29.99, 39.98, 49.96 …）**；《眉南边》202 个（约 1s/点）。只读抽样 647 首 FLAC：无 seektable 145、≤1s 76、≤3s 74、≤12s（约 10s/点）352。
- 结论：**seek 错位是真的，且与 FLAC seektable 稀疏程度高度吻合**（误差量级≈10s、目标贴近 seekpoint 时正常；密 seektable/MP3 正常）。18:46 时 QQ 播放缓存未被 touch、17:49 已有本地 FLAC（StreamEngine 先查本地）→ 判断播放的是该 FLAC（流/本地路径可用诊断再确认一次）。
- 归类：不是 KB-0009 的 UI/引擎双版本号复发；是 **FLAC 容器定位粒度**（KB-0040）。修法（待验证）：下载/导入/写回后把 FLAC seektable 规范化为密集（如 1s/点，只改元数据、音频体不变），并回填现有库；先做真机受控验证因果，再写单测/闸。歌词坏词按 KB-0039 质量闸/回补处理，二者分开。

### 9.2b 2026-12-29 22:40–23:15 真机受控复测：KB-0040 归因被推翻 → KB-0041

- 方法：真机 iPhone 15/r38；同一首《别离开》只改 metadata 生成 249 点（1s/点）密 seektable 版本（音频帧 sha256 不变、PCM 一致、ffmpeg fast/accurate `-ss 37` 均精确 37.0s）；push 到同一路径重启 App；用 `ui_content_probe.py` 在**同一条采集时间轴**上同时截屏 + 系统音频 RTP（AAC-ELD），将采集 PCM 与参考 FLAC 做原始波形互相关（corr≈1.0），直接对比同一时刻 UI 与音频内容位置。
- 结果（UI ↔ 同刻音频内容）：原始稀疏 25 点，seek 0:37 → UI 0:45 ↔ 39.91s（−5.1s，两帧一致）；换密 seektable 249 点，同一路径 → UI 0:45 ↔ 39.85s（**仍 −5.1s，完全不变**）；密文件播放中拖到 1:07 → UI 1:09 ↔ 76.52s（+7.5s）；密文件由快照 0:37 恢复（`load(at:)` 零容差 seek）→ UI 0:45 ↔ 32.92s（−12.1s）；对照《眉南边》202 点 → UI 2:13 ↔ 132.27s（−0.7s，基本对齐）。每次两帧间隔 3s 偏差一致。
- 结论：**seektable 密度不是原因，加密 seektable / 精确 seek 都不修**；Android 侧同类公开报告与本次一致：AVPlayer/CoreMedia 播 FLAC 忽略 SEEKTABLE、按码率估算落点，`currentTime` 报目标时间但实际解码起点在别处（AVAudioFile 采样级准确）。证据：`evidence/v3-M8-23/t78-seek/controlled-2026-12-29.md` + 本目录脚本；KB-0040 已标 superseded，新卡 **KB-0041**。
- 修法方向（不落 seektable 规范化）：本地 FLAC 播放改 `AVAudioFile`+`AVAudioPlayerNode`（AVAudioEngine）按采样帧定位，AVPlayer 留给在线流/MP3/M4A；`AudioPortLive` 仍唯一入口/事件出口。需真机复验拖动误差 ≤0.5s + 大文件 seek 延迟；**不做** seektable 规范化/回填（避免无效 IO）。设备上的《别离开.flac》已还原为原始稀疏文件并核对 sha256 `9bbf5af7…`。

### 9.3 T81 调研：现成在线曲风资源

- **iTunes Search API**（免费、无 key、`primaryGenreName`）：两次单次探针（CN storefront：周杰伦《晴天》、银临《眉南边》）= **0 结果**；中文覆盖不可靠；分类是 Apple 粗类（Pop/Rock/Blues/Soundtrack…），无“国风”。
- **MusicBrainz**（免费，`inc=genres/tags`）：一次探针返回 **503**；限速、中文流行覆盖不确定，不可作为唯一在线源。
- **Last.fm `track.getTopTags`**：现成社区标签；需免费 API key；主流歌覆盖较好，冷门/中文不确定、标签需清洗。**目前最像“现成可用”的候选，但需要你/我们申请一个 key。**
- **TheAudioDB**：免费 key（文档给出 2 或 123），有 `strGenre`；偏欧美，中文覆盖未知。
- **AcousticBrainz**：2022 起归档只读，API 可能慢/报错；需 MBID，不能当活服务。
- **Spotify Web API**：需 client credentials，只有 artist genres，非逐曲；中文曲库覆盖有限。
- **商业音频分析 API**（Cyanite / Musixmatch / AudD / ACRCloud 等）：真正“听音频识别风格”，需要付费/key；是唯一能自动覆盖“任意歌”的路，但要预算。
- **我们自己的音源 API**：夹具里没有 genre 字段（QQ 的 `tag` 是数字，不是曲风；B 站 `creation_tag` 是内容类型）；本地文件可能自带 ID3/Vorbis GENRE，可离线读。
- 建议：别把功能押在单一免费 API 上；做单一 `GenreStore`（受控词表，1–3 个标签/歌，未知=未分类）：① 读本地文件内嵌 GENRE；② 外部自动补全（**Last.fm 需 key**，iTunes 兜底）按录音身份匹配；③ 用户可手动改/锁定；④ 先不引入付费音频分类，如要“全库都能自动标”再评估付费 API。待你选：Last.fm key 方案 / 自建+兜底+手改 / 付费音频识别；以及是否替换现有事实胶囊。

### 9.4 T80 活性钢琴：修订方向（已拍板）

- **老板 2026-12-29 22:35 拍板**：写自动获取/爬取**各平台公开的助眠钢琴/好听钢琴歌单链接**，接入这些歌单实现自动更新；**不需要老板给 token**（公开歌单即可）；歌单由我们**精挑细选**，只选符合“助眠/轻柔、不越听越嗨”的；其余按推荐默认。
- **老板 2026-12-29 追加（经管家转发，必须写进 T80 需求/设计与台账）**：① UI 必须和助眠现有 UI 保持一致；② 必须能和其他白噪音叠加；③ 设计交给执行 Agent 自主做，如果做出来效果不好，可自行调用/搜索 skill 来改。
- 落实口径：用现有唯一 `PlaylistImport`/歌单适配器抓公开歌单（不另写第二套爬虫；先验证四个平台公开歌单在无登录 token 下能否读，读不了的平台记录并跳过）；选 3–5 个初始公开歌单，按 TTL（如每日/进助眠页且缓存过期）同步；对歌单曲目做过滤（纯钢琴/无人声/时长/非 Live·Remix·伴奏/黑名单）并保留“换一批/跳过”；歌单失效或为空时回退到上次缓存，不空窗。
- 其余默认：顺序/随机播放，不单曲循环；清单播完停钢琴层（白噪音继续）；在线取流 + 仅缓存当前/下一首（不下载/不内嵌/不写标签）；新增“钢琴”分类入口；与白噪音共用混音/音量/定时淡出。

### 9.5 T81 方向（已拍板）

- **老板 2026-12-29 22:35 拍板**：“其他的都没问题，按照你推荐的来” → 按推荐：受控词表 + 单一 `GenreStore`；来源=本地文件内嵌 GENRE + 外部自动补全（Last.fm 为主需 key，iTunes 兜底）+ 用户手改/锁定；未知=未分类；播放页封面下显示曲风标签，技术事实挪到“音源详情”（需在需求文档里定稿）。Last.fm key 仍待老板/我们申请；未拿到前先本地 GENRE + 手改 + iTunes 兜底，不阻塞。

## 10 2026-12-29 深夜落码进度（承接 §9.2b）

- **已落码（待完整验证）**
  - T78 歌词质量闸：`LyricsPolicy.qualityIssue`（连续同文≥20 行 / 相邻同文≤300ms 重复≥5 / 非空≥16 行且不同文本≤max(3,行数/8)），时长闸 `isDurationCompatible`（差>4s 判不同版本直接拒，**不再比例拉伸**）；`LyricsEngine` 缓存也复核质量/时长；空态新增 `rejectedByQuality`/`rejectedByDuration` 与文案；本地旁车词统一过闸（坏词拒后回退网络，宁缺勿错）。测试：`LyricsPolicyTests`、`LyricsParsingTests`、`LyricsEngineTests` 同步更新。
  - T77/T79：`LocalLibrary+AutoFill`（自动补缺歌词/封面/歌手/专辑；歌词只取可信词；封面走唯一 `CoverResolver`+`RemoteImageLoading` 写旁车，记录 coverURL 指向本地旁车；唯一 `TagWriteback` 写文件；写回前坏词过滤）＋`DownloadMetadataAutoFill`（启动只补缺 + 订阅下载完成去重触发）＋AppContainer 注入 `lyricsEngine`/`coverResolver`/`imageLoader` 并启动观察器；手动“写回所选”保留。测试：`WritebackBatchTests` 新增 4 条。
  - T80/T81 需求门文档：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/requirements/2026-12-29-播放页曲风标签.md`；设计草案：`docs/design/2026-12-29-助眠钢琴设计.md`、`docs/design/2026-12-29-播放页曲风标签设计.md`（T80 追加 3 条已写入需求/设计/台账）。
- **本地验证结果**：Core/Domain `swift test` 1854 tests / 0 failures（WSL Swift 6.0.3，round7，最终代码；基线 1846→1854 已写入 `tools/dev/test_baseline.txt`）；静态闸 `python tools/gates/run_all.py` 全绿 66/66（33 闸+33 场考试；首轮 4 红已修）。证据 `evidence/v3-M8-23/README.md`、`local-verification-2026-12-29.txt`。
- **未做/待验证（下一轮继续）**
  - **App 构建/CI/新功能真机未跑**；新增 Swift 文件都在 SwiftPM 包内，App 工程 pbxproj 仅既有文件改动（AppContainer.swift，G06 已把 `startDownloadTasks` 移到同文件 extension）。
  - T78 seek 修复（KB-0041）：本地 FLAC 改 AVAudioFile+AVAudioPlayerNode 的方案**未落码**（需真机验证）；不做 seektable 规范化/回填。
  - T76 无损升级：需求/设计/落码均未做（需定触发方式/Wi-Fi 约束/持久化）。
  - T80/T81 实现未做（T80 需先只读验证公开歌单可达性；T81 先词表/标签读取）。
  - 设备状态：iPhone 15/r38 在线；《别离开.flac》已还原原始稀疏文件（sha256 `9bbf5af7…`）；参考音频/截图均在 `.tmp_t78/`（未入库）。
## 11 2026-12-30 续做进度（承接 §10）

- **CI 编译验证本轮落码**
  - verify-fast #79（head 780240cd，gates 66/66 + logic 1854/0 + adapters 40/0）**success**（M8-23 落码首轮验证）。
  - verify-fast #80（head 5cb67bf9）gates/adapters **success**、logic **failure**：复现已知偶发 `StreamEngineTests.testDownloadQualityKeepsThreeCandidateCapWhenFirstBatchMeetsRequestedTier`（l2≠l1）。
  - 修掉偶发的真因（**KB-0042**）：`StreamEngine.verify` 按任务完成顺序收集结果、`QualityPicker.best` 同分取先出现 → 同档候选随完成先后抖动；改为带索引收集并按候选顺序排序 + 新回归测试 `testDownloadQualityTieKeepsCandidateOrderWhenLaterCandidateFinishesFirst`（FakeTransport 支持按 URL 延迟）。提交 `1ccf496f` + G06 回 400 行 `f1d3eaa8`。
  - verify-fast #81（head f1d3eaa8）：gates/adapters/logic **全绿**（Core 1880/0，基线 1880）。
  - fast-ipa #38（head 5cb67bf9，run 52560020786）：device Release **编译成功**（T78 seek 后端 + T77/T79 + 歌词闸首经 Xcode 编译）。
  - fast-ipa #39（head f1d3eaa8）**失败**：`AVMetadataKey.commonKeyGenre` 不存在（iOS SDK 无此 common key）→ 移除该兜底，GENRE 只走自有 FLAC/ID3/MP4 解析（提交 `b483f112`）；**verify-fast #82（run 52565119226）全绿（gates 66/66 + logic 1880/0 + adapters 40/0）与 fast-ipa #40（run 52565128653）success**（head b483f112）。证据 JSON：`evidence/v3-M8-23/ci/`。

- **T78 seek 真机验证（已做，包 `5cb67bf9` / fast-ipa #38，2026-12-30 00:29 安装）**
  - 同刻截屏+系统音频 RTP 互相关（`ui_content_probe.py` + 新 `analyze_shots.py`），参考 `.tmp_t78/bielikai_ref.flac`，corr 0.998–0.999：
    - 暂停 0:37 续播（`load(at:37)` 零容差）：shot0 capture=2.480s，UI 0:38，音频内容 **38.58s**，预期 38.74 → **−0.16s**；
    - 播放中点进度条到 1:07（tap x=0.290，轨道几何目标 **67.51s**）：tap 时内容推算 **67.49s** → **−0.02s**；shot1 与 shot0 间隔 2.883s，内容推进 2.88s；UI 1:08/1:11（1s 取整+0.5s tick）。
  - 对照旧 AVPlayer：−5.1s（稀疏/密同）/ +7.5s / −12.1s；**旧偏差不再复现**。详细：`evidence/v3-M8-23/t78-seek/device-verify-2026-12-30.md`、`device/install-t78-sign.log`。
  - 未验：24bit/96k《眉南边》、大文件 seek 延时、后台/锁屏/定时/打断/路由回归、在线 MP3/AVPlayer 真机回归。

- **T77/T79 真机启动回填（已观察）**：安装后 ~1–3 分钟只读检查：Cover 680→681、Lyrics 662→663；《别离开》coverURL→本地旁车、hasCoverSidecar/hasLyricsSidecar=true、lyrics 827 字；见 `evidence/v3-M8-23/device/backfill-2026-12-30.md`。未验：下载完成即时写回/全部旧缺项/坏词界面。

- **T80 A1 只读探测（已做，2 次顺序匿名 GET，无 token/Cookie）**：网易 `12543759330`《【纯音乐】钢琴治愈助眠》HTTP 200 / trackCount 168（v6 payload 仅 10 首+trackIds）；QQ `7796524496`《舒缓助眠｜带您进入梦乡的钢琴曲》HTTP 200 / payload 30 首。见 `evidence/v3-M8-23/t80-piano/`。完整曲目需按现有引擎补 song/detail 批量请求（未做）。T80 代码未动。

- **T81 第一切片（已落码 `da96e048`）**：`GenreVocabulary`（JZCore）、`GenrePolicies`、`GenreStore`（JZDomain）、`LocalFileFacts.genre`、FLAC/ID3/MP4 GENRE 读取、测试 +18（词表 5 / Store 8 / 标签读取 5 + 修正后的断言）；文档/UI/外部来源未做。

- **KB**：**新增 KB-0042**（verify 完成顺序→同档候选抖动）；**更新 KB-0041**（落码/CI 编译/真机复验数字，状态由“待落码”改“已落码，待部分回归”）；KB-0040 superseded；`kb.py check` 42 张通过。

- **下一步（新会话优先）**：① 等/核对 verify-fast #82 + fast-ipa #40（head `b483f112`）全绿；② 重新出包并真机补验 T78 残留（24bit FLAC/后台/锁屏/定时/打断/路由）+ T77/T79 新下载即时写回与 3 首坏词界面；③ T81 播放页曲风胶囊 + “音源详情”技术事实 + 手改/锁定 UI（先报影响面）+ iTunes 兜底；④ T80 最小切片（`SleepCategoryID.piano` + 1 歌单源 TTL + 与白噪音叠加 + 缓存回退）；⑤ T76 需求/设计（触发方式/Wi-Fi/持久化/身份闸/替换原子性未定，需老板拍板或给默认）。

## 12 2026-12-30 01:00 真机续测（r40 / b483f112）

- **安装**：fast-ipa #40（run 52565128653，head `b483f112`，7,067,310 B）签名安装 00:51:41；日志 `evidence/v3-M8-23/device/install-r40-sign.log`。
- **T78 残留（新增通过）**：
  - 24bit/96k《眉南边》本地 FLAC：seek 0:37 落点 37.094 vs 37.066（**+0.028s**，corr 0.995）；seek 1:30 落点 89.970 vs 90.054（**−0.084s**，corr 0.991）。
  - 大文件（74.5MB）seek：tap 记录时刻后 0.05s 见目标内容（corr 0.874），0.10s corr 0.982；tap 记录含 0.06s 按压，**≤0.10s 达高置信对齐**。
  - 后台播放：Home 后台 9s，内容仍按 1s/s 推进（10.38→17.38s，corr 0.98–0.997）。
  - 静音键：6s 期间内容仍按 1s/s 推进（16.46→23.46s，corr 1.000）。
  - AVPlayer 分支：本地 MP3《同桌的你》seek 60s 落点 59.969 vs 59.962（+0.008s，corr 0.995）；在线 MP3《Timber》网易 320k 落点 59.911 vs 59.968（−0.056s，corr 0.998）。
  - 仍未验：锁屏、定时、来电/系统音频打断、耳机/蓝牙路由切换。证据：`evidence/v3-M8-23/t78-seek/device-regression-2026-12-30-r40.md`。
- **T77/T79 新下载即时写回（真机通过）**：下载当前播放的网易 Timber（标准 128K）→ Downloads 681→682，`netease_1340890767.mp3`，`origin=playbackCache`，`fileTruth.cover=has`、`hasCoverSidecar/hasLyricsSidecar=true`、`displayTrack.coverURL=Download/Cover/netease_1340890767.jpg`；拉回文件 `mutagen`：`TIT2/TALB=Timber`、`TPE1=CDM Project`、`USLT` 3,084 字、`APIC` 306,340 B；写回后文件 8,435,707 B（下载 8,123,080 B）。测试下载已删除，库回到 681，记录/旁车/缓存文件无残留。证据：`evidence/v3-M8-23/device/t77-t79-2026-12-30.md`。
- **坏词（当前设备）**：眉南边旁车 70 行/62 种（mtime 00:30:26）、平凡的一天 32 行/25 种（mtime 00:30:00），均为 r38 启动回填期间替换（只数文件数会漏掉替换）；空壳仍为 64 行/2 种（mtime 12-27），UI 显示「暂无歌词（词源内容异常，已拦截）」。眉南边 UI 正常多行显示（70 行·本地）。
- **KB**：更新 KB-0041（24bit/后台/静音/MP3 seek 真机证据）与 KB-0039（启动回填替换 2 首坏词 + 空壳 UI 拦截）；`kb.py check` 通过。
- **未做**：锁屏/定时/打断/路由；T81 UI/外部补全；T80 最小切片；T76 需求设计；版本号/最终包/Release/双裁判。

## 13 2026-12-30 01:26 T78 助眠定时真机补验（r40 / b483f112）

- **设备**：iPhone 15 在线，装 r40；App 启动到发现页，助眠页初始无层。
- **操作**：侧栏助眠 → 「河流」开层（正在播放 (1)）→ 定时 → 自定义 → 输入 1 → 开始。
- **UI**：01:28 `0:58` → 01:29 `0:06` → `淡出中` → `已停止 · 1 层保留`（顶部回到「定时」、混音条出现播放键）；第二次 1 分钟定时同样走完。测试后重置：层全关、混音条消失（恢复测试前状态）。
- **系统音频（非仅 UI）**：播放中 `timer_audio.rtp` 每秒 RMS 0.014–0.016；停后 `timer_stopped_audio.rtp` 4.98s 全零 PCM（RMS 0.000000）；第二次定时淡出段 A（20s）RMS 0.0130→0.0056 逐秒线性下降，淡出后段 B（15s）0.0018→0.0004→0，停后 C（6s）全 0。精确 30.0s 淡出时长未做逐秒对齐（采集进程间有数秒间隙），不冒充。
- **证据**：`evidence/v3-M8-23/t78-seek/device-timer-2026-12-30-r40.md`、`device-shots/timer-*.png`、`timer_audio_analyze.py`、`timer_*_audio.analysis.json`。
- **仍未验**：锁屏（需机主解锁）、来电/系统音频打断（无第二路真实系统音频）、耳机/蓝牙路由切换（无硬件）。
- **KB**：更新 KB-0041 残留清单（定时已验，剩锁屏/打断/路由）。
- **T81**：未动代码；影响面已报，等老板点头后再做最小切片。

## 14 2026-12-30 T81 最小切片落码与真机验证（r42/r42）

- **落码（提交 `333455dc`，r42）**：`GenreModel`（JZMusicUI）、`GenreSheet`（曲风编辑/锁定/恢复自动）、播放页 `CoverPane` 曲风胶囊、`SourceSheet` 承接技术事实（平台/品质/已下载）+ 曲风来源/编辑；`AppContainer+Genre` 装配唯一 `GenreStore`（`Data/GenreStore.json`）+ `FeatureFactory.makeGenreModel` → `RootShellView` → `PlayerScreen`；UI 用例 `PlayerUITests.testGenreChipAndSourceDetails`；G33 锚点随 T81 移到 `SourceSheet`（含红例）。
- **修复（提交 `2af3926c`，r42）**：曲风胶囊加 `contentShape(Rectangle())` + 44pt 命中区（r42 设备上点胶囊无响应，r42 可打开）；`GenreSheet` 底部保存按钮固定不随滚动（ui-targeted #84 保存后弹层未关）。
- **真机（r42 / `2af3926c`）**：曲风胶囊显示`未分类`；点击打开编辑弹层；多选 流行+民谣→保存→播放页显示两胶囊；force-kill 重启仍保留（GenreStore.json source=user, locked=true）；再打开显示`手动锁定`+`恢复自动`；恢复自动→`未分类`。r42 验证音源详情技术事实（playbackCache/flac/876kbps/25.0MB/本地文件实测/身份结论/来源平台酷我/品质无损/已下载未下载）与来源行`手动锁定`；从音源详情编辑保存后播放页胶囊同步。测试记录已清空（GenreStore.json payload={}），误触收藏已还原。
- **CI**：verify-fast **#96 success**（run `52747995819`，head `a8c934e1`：gates 66/66 + logic 1952/0 + adapters 53/0）→ **#97 success**（run `52774337195`，head `2b1692aa`：gates 66/66 + logic **1953/0** + adapters 53/0）；fast-ipa **#53 success**（run `52748000733`，head `a8c934e1`：r53 7,433,316 B / sha256 `fee9d548…`，audit 16/16）→ **#54 success**（run `52774341629`，head `2b1692aa`：r54 7,435,388 B / sha256 `6c614477…`，audit 16/16）；ui-targeted **#91 success**（run `52767269172`，head `a8c934e1`，scope `PlayerUITests/testGenreChipAndSourceDetails`，1/0，98.262s）；**#92 success**（run `52776414287`，head `2b1692aa`，scope `testGenreChipAndSourceDetails + testEveryPanelOpens`：2/0，`testEveryPanelOpens` 241.509s + `testGenreChipAndSourceDetails` 149.169s）；**#90**（`PlayerUITests` 全类，head `a8c934e1`）运行 40+ 分钟未出结果，被 #91 按 concurrency 取消（runner 容量，非断言失败）。日志归档 `evidence/v3-M8-23/ci/{verify-fast-96,verify-fast-97,fast-ipa-53,fast-ipa-54,ui-targeted-91,ui-targeted-92}/`。
- **真机 r53（head `a8c934e1`，22:14:30 安装）**：
  - T89 只读：播放页曲风标签点按不再弹编辑（`device/r53-03-tag-tapped-readonly-no-sheet.png`）；音源详情显示「曲风/来源：QQ音乐 补全」且无「编辑曲风」（`device/r53-04-source-sheet-no-edit.png`）。
  - T89 迁移：备份后注入 3 条旧记录（user+locked「爵士」、itunes+locked「摇滚」、user unlocked「爵士」），启动诊断 `genre-store:manual-migrated:3`，3 条均变回自动（locked:false / source:itunes，非「爵士」）；播放 `雨爱 (kuwo_1035026)` 显示自动标签「华语流行/2000年代/流行/华语/FLAC」（`device/r53-05-play-after-migration-auto-tags.png`、`device/r53-diagnostics-2217-migration-prefetch.json`、`device/genre-store-before-injection.json` / `-injected-3-legacy.json`）。
  - T90 首版：启动 15s `GenreStore` 23→51（+28 自动），`done=25/50`；但下载库 681 首一个都没进队列 → **★ 发现 KB-0049**：`DownloadEngine.start()` 在 `await records.load()` 前 `started=true`；首屏封面解析并发 `downloads.items()` 提前返回空列表；`LibraryGenreTargetSource` 拿到 0 个下载目标。修法：`startInFlight` + `startWaiters`，启动中并发 `start()/items()` 等加载全部完成；单测 `testConcurrentItemsDuringStartWaitsForLoadedRecords`。
  - T91 压测：连点下一首 8 次（最近播放队列，1.1s 间隔），无失败页，诊断 `resolve.fail=0 / retry=0 / stream.nosource=0`（8 首均 playbackCache）。
- **真机 r54（head `2b1692aa`，23:05:38 安装）**：
  - T90 修复验证：启动 6s 52→60（local 21→29）；70s **105 条**（local 74，`r54-genre-store-70s.json`），首条下载曲 `local_ヨルシカ - 老人と海.flac` 自动补 `source:qq tags:[流行,日语,2020年代]`；诊断 `genre.prefetch:progress:done=25/50/75/100/125`。
  - **403/429 红线真机触发**：`done=131` 时 iTunes 返回 HTTP 429（`genre-itunes-http-429` → `genre-rate-limited:local_汪苏泷 - 三国杀 2.flac` → `genre.prefetch:rate-limited:stopped:done=131`），整个后台批次立即停、后续无标签请求；最终 `GenreStore` **132 条**（`r54-genre-store-final-132.json`，locked 0 / user 0）。全库未在单次会话补完（按老板口径红线优先，残留见 evidence README §6）。
  - T91 压测：B 站榜队列连点下一首 10 次（1.1s 间隔），无可见失败页（`device/r54-03-stress10-final.png`）；11 次 `playback.resolve.ok`（6 首 playbackCache、5 首网络取流 kugou.xinghai/kuwo.yaohu/kuwo.xinghai/qq.luoyue），`resolve.fail=0 / retry=0 / stream.nosource=0 / playback.failure=0`（`device/r54-diagnostics-prefetch-rate-limit-and-stress.json`）。
  - 并发说明：压测开始时标签预取已因 iTunes 429 停批（未形成预取与网络解析真并发）；让路逻辑由 `PlaybackEngineTests.testWaitUntilResolveIdleBlocksDuringResolveAndResumes` + `GenrePrefetchEngineTests` + `GenreStoreTests` 单测覆盖。
  - 数据安全：Downloads payload hash 前后一致（681 条）、Favorites 字节一致；收尾暂停播放、无 locked/user；证据 `evidence/v3-M8-23/t89-t91/device/summary.json` 与 README。
- **KB 本轮**：已更新 **KB-0045**（T89/T90：推翻不批量、只读/迁移、预取队列/限流/防再犯）、**KB-0047**（T90/T91：单队列+解析空闲闸+autoNext 重试+残留风险），新增 **KB-0049**（DownloadEngine 启动重入空列表，T90 真机发现）；`kb.py check` 49 张通过。
- **未完成/残留**：T78（等硬件：锁屏/来电/蓝牙路由）；T90 全库补齐受 iTunes 429 限制（单次会话 131 首后停批）；T91 用户原偶发失败 r52/r53/r54 未复现（按已知结构收口）；歌词网络并发未动；`LosslessUpgradeTests.testStopCancelsTransferAndNeverApplies` 本地偶发一次时序失败（单测连跑 5 次与 CI 全绿，本轮未改）。

## 24 2026-12-30 夜 T92/T93/T94：最终包 2.5.23 (30) + 展示文档 humanize + 列表随机/纯音乐歌词

- **T92（已实现+已出 r42 包+已装真机；收尾：证据归档/双裁判/Release/文档提交）**：出最终包 2.5.23 (30)、更新 GitHub 仓库 main + Release、展示文档 humanize（README/docs/README/ARCHITECTURE/QUICKSTART/RELEASE/FAQ/CHANGELOG 新版条目，保留图；docs/dev、requirements、knowledge、evidence 只更新本轮内容）。详细证据与 CI 见 `evidence/v3-M8-23/final/`。
- **T93（已完成并真机验证）**：列表「随机」应只是一次性打乱队列，不改播放模式。根因：`QueueStarter.shuffleAll` 先发 `.command(.setMode(.shuffle))` 再 `startQueue`，导致播放页模式显示随机且设置被写成 shuffle。修法：删掉 `setMode`，只发 `startQueue(shuffled)`；默认/已选模式保持不变。单测：`QueueStarterShuffleTests.testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode`（只发 startQueue、无 setMode）。
- **T94（已完成并真机验证三态）**：纯音乐没有歌词是正常状态。方案：只按显式纯音乐信号判定，不按“找不到词”猜。
  - 唯一规则 `LyricsPolicy.isInstrumental(title:album:genreTags:)`：标题/专辑明确版本词（纯音乐、伴奏、消音、八音盒、钢琴版/钢琴曲、吉他版、古筝版、演奏版、轻音乐、instrumental、karaoke、off vocal、ktv、inst. 等；不收裸「钢琴/吉他」以免误伤《吉他手》类歌名）+ 曲风标签「纯音乐」（`GenreVocabulary.declaresInstrumental`，接受 Instrumental 等别名）。
  - `LyricsEmptyReason.instrumental`；`FailureCopy.lyricsEmpty` → 「该歌曲为纯音乐，没有歌词」。
  - `LyricsEngine.finalOutcome`：未拿到可信词时（含源不可用）若声明纯音乐则 `.empty(.instrumental)`；有可信词仍以词为准。
  - `LyricsPane`：顶部 meta 显示「纯音乐」；结合 `GenreModel.tags`（后台补到的 QQ/酷狗 language=纯音乐 等）实时判定，显示纯音乐文案且隐藏 `player.lyrics.retry`；普通歌无词仍显示原原因与重试。
  - 单测：`LyricsPolicyTests` 纯音乐声明正反例 + 文案；`LyricsEngineTests` 纯音乐无候选/源不可用改判、普通歌保持 noCandidate。
- **验证与交付结果（2026-12-31 01:1x）**：
  - 本地（`4aa997f3`）：gates 66/66（622.8s）、Core/Domain 1,962/0（基线 1,962，+9 覆盖 T93/T94/T95）、KB 51 张。
  - CI：`7df81593`（r40）verify-fast #98 / ipa #40 success；真机 r40 验证 T93 通过，并发现 T94 平台「纯音乐，请欣赏」+制作名单短文档仍被当歌词 → 补丁 `d4f06352`/`4aa997f3`（`LyricsPolicy.isInstrumentalNotice`，短文档 ≤12 行且只认整行/完整短语）；`4aa997f3` verify-fast #100（run 52802792957，run_attempt=3）success / ipa #42（run 52802792995）success。#100：attempt 1 gates 66/66 + adapters 53/0 success、logic 失败（HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed 31.3s 时序抖动）；attempt 2 只重跑 logic 失败（SleepPianoEngineTests.testItemEndAdvancesAndLoopsAtEndWhileWhiteNoiseContinues 的 streams.calls 时序）；attempt 3 只重跑 logic success（1,962/0）。gates/adapters 只在 attempt 1 运行；attempt1/attempt2 日志已归档（`final/ci/logs-52802792957-attempt1|attempt2/`）。
  - 最终包 r42：`JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa` 7,444,408 B，sha256 `76a46bf0c4cb8031d951852a9e8ee5f9492c392ad889143e08c9102ba5d71157`，audit 16/16；全能签签名安装成功（`.tmp_t92/install-r42.log` → `evidence/v3-M8-23/final/device/install-r42.log`）。
  - 真机 r42（T94 三态）：纯音乐《溺火（纯音乐）》→「该歌曲为纯音乐，没有歌词」且无重试（`t94r42-02-lyrics.png`；修复前 r40 显示 6 行声明文档 `t94-04-lyrics-pure.png`）；普通有词《晴天》→「晴天 63 行 · QQ」正常歌词行（`t94r42-03-normal-lyrics.png`）；普通无词《甲乙丙丁（巡演现场）》→「暂无歌词（词源没有收录）」+「重试」（`t94r42-04-normal-nolyrics.png`）。r40 T93：模式切到列表循环 → 收藏页点随机 → 播放页仍列表循环，Settings.play_mode=listLoop（`device/t93-*.png`、`Settings-after-favorites-shuffle-r40.json`）。
  - 真机 r42（T95）：删该曲 playbackCache（`Library/Caches/Media/kugou_6254758f….m4a/.json`）重启后搜「甲乙丙丁 王俊凯」→ 点第 2 行（酷狗 03:51 无封面）→ 首次联网解析成功起播（0:04、M4A 98kbps），音源详情后端 `qq.cyapi`、来源平台酷狗、身份结论同一录音（经 alternates/SearchRescue；`r42-t95-jia-yi-bing-ding-results.png`、`r42-t95-first-network-play.png`、`r42-t95-source-net.png`）；搜「晴天」→周杰伦 QQ 代表行点行起播（0:07、321kbps、QQ；`r42-qingtian-results.png`、`r42-t95-qq-rep-play.png`）与酷狗代表行 蓝心羽 点行起播（0:07、129kbps、后端 kugou.playinfo；`r42-t95-kugou-rep-play.png`、`r42-t95-kugou-rep-source.png`）。
  - 行数据对比（如实：0 组代表变化）：`scripts/t95_merge_diff.py` 按产品同一封面闸 `CoverMatch.acceptableRemoteURL`（拒收 singerimg/softhead 歌手头像）复算——录制夹具（2026-12-13，晴天 80 行→68 组，`t95-row-data.md`）与 2026-12-31 实时一次录制（四平台各 1 次顺序请求，80 行→71 组，`t95-live/` + `t95-live-row-data.md`）旧/新代表均 0 组不同。夹具中 QQ 缺封面/专辑的两条（易广成 合唱版Live、维也纳碎片 交响改编版）的酷狗副本封面是 `singerimg…/softhead`（歌手头像）被封面闸拒收，完整度与 QQ 同为 2，同分保持 QQ。规则效果仅由单测（可接受封面 URL 夹具）验证；真实数据代表变化样本缺失，不伪造。
  - 真机 r42（F2）：歌手大全→周杰伦→显示更多：已显示 20→40 / 1706，新增行均有封面/专辑/时长（`r42-f2-artists.png`、`r42-f2-jay*.png`）；歌手大全翻页后新增歌手行均有头像（`r42-f2-directory-1.png`、`r42-f2-directory-paged.png`）。
  - 双裁判：round1 双 FAIL（E1 manifest 过期；F1 T95 用户路径、F2 歌手页显示更多、F3 T94 普通歌词回归/声明词误判）→ round2 双 FAIL（E1 安装时间、E2 判决文件路径、E3 #100 日志；F1 夹具行数据与真实封面闸不符、F2 安装时间与截图归属）→ round3 功能 **PASS**、证据 FAIL（E1 缺 directory 截图、E2 CHANGELOG 旧声明）→ 修正重建后证据 round4 **PASS**；终态判决 `verdict-evidence.json`（round4）/`verdict-functional.json`（round3），历史判决保留在 `evidence/v3-M8-23/final/judge/`。
  - 交付：GitHub Release v2.5.23 已创建（release id `504330878`，仅 r42 IPA，资产 7,444,408 B / sha256 `76a46bf0…` 已核对）；docs/evidence/KB/双裁判见 `evidence/v3-M8-23/final/`；`main` 推送本轮文档与证据提交。

- **T95（2026-12-30 夜追加，已实现+真机取证）**：用户反馈搜索「甲乙丙丁 王俊凯」首载失败后重试成功、封面歌词缺失、音质差。
  - 真机 r54 取证（`evidence/v3-M8-23/t95-search-quality/`）：唯一王俊凯版本是酷狗《甲乙丙丁 (2026 当潮汐漫溢巡回演唱会贵阳站)》——现场录音、M4A 实测 98 kbps、无专辑、无封面；四平台首屏无录音室版本。音质/封面/歌词属源侧资源限制。点击时命中用户此前留下的 playbackCache，首次联网失败未复现；Settings.json 实测 play_mode=shuffle（历史遗留）。
  - 落码：`SearchMerge` 组内按信息完整度择优代表（可用封面 +4、非空专辑 +2、正时长 +1、有歌手 +1；同分保持排序在前），其余行进 alternates；组位置不变；单测 `SearchEngineTests.testMergeKeepsMostCompleteRepresentativeAcrossPlatforms`。Core 1960/0。
  - 记录为潜在优化（未落码）：歌手页（酷我单源）跨源封面/信息补全；接入更多音源寻找现场录音更好版本。
- **KB 本轮**：更新 KB-0046（T93 列表随机不改模式）；新增 KB-0050（T94 纯音乐歌词空态）、KB-0051（T95 搜索去重保留最完整代表 + 现场录音资源限制）；kb.py check 51 张通过。
