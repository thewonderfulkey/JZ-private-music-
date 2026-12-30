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
| T81 | 播放页风格类别标签 | 已验（r43 + ui-targeted #86） | 需求/设计完成；**第一切片**（提交 `da96e048`）：`GenreVocabulary`（受控词表/别名/ID3 数字码/未分类）、`GenreStore`（唯一真值：本地 GENRE/手改锁定/外部只补缺/落盘 `Data/GenreStore.json`）、`LocalFileFacts.genre` + FLAC VORBIS GENRE / ID3 TCON / MP4 ©gen·gnre 读取；r41/r42 播放页胶囊/编辑/锁定/强杀持久化/音源详情真机通过；ui-targeted #84/#85 均失败在 `PlayerUITests.swift:66`（保存后弹层未关），r42 移出滚动区未解决，本轮改为保存按钮同步 dismiss + 测试等待标签刷新（见 §16）；T82 扩容已拍板并落码 |
| T82 | 曲风标签体系扩容与准确性（五类受控词表/每首目标 5 不猜/参考四平台词表/本地+iTunes+预留 Last.fm） | 已验（695e743a；CI #86/#43 + 真机 r43） | 2026-12-30 10:00 老板拍板四口径（需求 §9）；落码见 §16；Core 1892/0、adapters 47/0；未验：CI/真机 |
| T83 | 播放页曲风标签居中（当前靠左） | 已验（r48 测量） | 老板真机反馈；`FlowLayout` 加 `RowAlignment`（默认 leading）+ `CoverPane` 传 center；实测 Δ=-0.5/-1.5px（`measure-bestie.json`/`measure-hkt.json` pass:true）；需求 `2026-12-30-标签与播放模式反馈.md` |
| T84 | 曲风标签丰富且全自动（四平台平台自带字段，不手改） | 已验（r47/r48） | QQ genre/language/time_public + 酷狗 trans_param.language + 网易云专辑年份/tags + 既有 iTunes/Last.fm/本地；`GenreStore` 多来源按需合并（达目标线或曲风+语种+年代覆盖即停）、30 天 TTL、不批量、429 不重试；酷我公开搜索无标签字段不绕过；配色五类；真机 BESTie `舞曲/韩语/2010年代`、海阔天空 `粤语流行/1990年代/流行/粤语` |
| T85 | 播放默认列表循环且记住上次模式（单一真值） | 已验（r48/r49） | 默认 listLoop 既有；修旧快照 `restore` 用 snapshot.mode 覆盖 Settings 的 bug（模式只认 `SettingsStore.playMode`）；单测 `testRestoreKeepsSettingsModeAndIgnoresLegacySnapshotMode`；真机 listLoop→shuffle→重启仍 shuffle→回 listLoop→重启保持，r49 仍 listLoop |
| T86 | 助眠钢琴层末首播完改为列表循环 | 已验（r47） | `SleepPianoQueue.next/advance` 回绕；只有手动停/定时/失败/空队列停；单测更新；真机 2 首快照 toki→opus→toki 仍播放（测后恢复 167 首）；需求/设计注释同步 |
| T87 | 播放加载失败显示重试（T84 后真机复现） | 已验（r47 复现→r48 恢复） | r47 真机取证：`bili.seed.resolved -> qq_...` 后 8s `stream.nosource`/`resolve.fail noSource`；根因=曲风外部补全与取流并发抢网络（切歌瞬间 iTunes+QQ 搜索+详情）+ T46 未覆盖解析阶段；修=曲风补全等播放态 + PlaybackEngine 解析瞬态 1 次自动重试（800ms；429/403/离线/取消不重试）；Core 1920/0；需求 §6 |
| T88 | 标签更多 + 内容不足补技术标签 | 已验（r48/r49） | 内容标签 <5 时补容器/码率/平台/品质/已下载（`PlayerTechnicalFacts` 与音源详情共用）；不写假值；中性白技术标签 + 五类彩色内容标签；真机 5 标签含 MP3/320 kbps |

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

## 14 2026-12-30 T81 最小切片落码与真机验证（r41/r42）

- **落码（提交 `333455dc`，r41）**：`GenreModel`（JZMusicUI）、`GenreSheet`（曲风编辑/锁定/恢复自动）、播放页 `CoverPane` 曲风胶囊、`SourceSheet` 承接技术事实（平台/品质/已下载）+ 曲风来源/编辑；`AppContainer+Genre` 装配唯一 `GenreStore`（`Data/GenreStore.json`）+ `FeatureFactory.makeGenreModel` → `RootShellView` → `PlayerScreen`；UI 用例 `PlayerUITests.testGenreChipAndSourceDetails`；G33 锚点随 T81 移到 `SourceSheet`（含红例）。
- **修复（提交 `2af3926c`，r42）**：曲风胶囊加 `contentShape(Rectangle())` + 44pt 命中区（r41 设备上点胶囊无响应，r42 可打开）；`GenreSheet` 底部保存按钮固定不随滚动（ui-targeted #84 保存后弹层未关）。
- **真机（r42 / `2af3926c`）**：曲风胶囊显示`未分类`；点击打开编辑弹层；多选 流行+民谣→保存→播放页显示两胶囊；force-kill 重启仍保留（GenreStore.json source=user, locked=true）；再打开显示`手动锁定`+`恢复自动`；恢复自动→`未分类`。r41 验证音源详情技术事实（playbackCache/flac/876kbps/25.0MB/本地文件实测/身份结论/来源平台酷我/品质无损/已下载未下载）与来源行`手动锁定`；从音源详情编辑保存后播放页胶囊同步。测试记录已清空（GenreStore.json payload={}），误触收藏已还原。
- **CI**：verify-fast #85（`2af3926c`）success；fast-ipa #42（`2af3926c`）success；ui-targeted #84（`333455dc`）failure（保存后弹层未关）→ r42 修复；ui-targeted #85（`2af3926c`）见 `evidence/v3-M8-23/ci/`。
- **未做**：iTunes/Last.fm 外部补全（Last.fm key 未到）；本地 GENRE 真机样本（抽查 4 首下载 MP3 无 TCON，Core 单测覆盖）；词表扩容（T82 待拍板）。
- **证据**：`evidence/v3-M8-23/t81-genre/README.md` + 截图；`evidence/v3-M8-23/device/install-r41-sign.log`、`install-r42-sign.log`。
- **KB 本轮**：未更新（原因：T81 装配/UI 为常规实现；胶囊命中区修复的精确因果未隔离验证，不把猜测固化成卡；证据已归档）。

## 15 2026-12-30 09:46 老板新反馈（T82，待拍板，未落码）

- 反馈：曲风标签定义太少、分配不准（截图《晴天》显示 流行+民谣——**民谣是设备测试时手动选择的，不是自动分配**）、每首歌最少 5 个标签，要求参考四大平台（网易/QQ/酷我/酷狗）的打标体系。
- 需拍板：① 标签类别=仅曲风/流派 vs 含语言/地区、年代、情绪/场景、乐器；② 每首≥5 的口径（可靠来源不足 5 时：宁可少显示/未分类 vs 用其他可验证字段补，禁止猜）；③ 四平台是只参考其词表层级设计自有受控词表，还是每首歌读其公开标签（请求预算/只读/不改用户文件）；④ 外部来源取舍（Last.fm key 未到、iTunes、MusicBrainz/Discogs）。
- 当前 T81 代码与真机证据见 §14；T82 未动代码。

## 16 2026-12-30 T82 曲风标签体系扩容（拍板 + 落码）

- **老板拍板（10:00，经管家）**：① 曲风/流派为主 + 多类补充（语言/地区、年代、情绪/场景、乐器）；② 每首≥5 = 可验证的才补，可靠来源不足就显示实际数量/未分类，不猜不硬凑；③ 四平台只参考词表层级/命名设计自有受控词表，不逐首抓平台标签；④ 外部来源 = 本地标签 + iTunes（免 key）+ 预留 Last.fm（key 到后接），不接 MusicBrainz/Discogs。
- **词表（`GenreVocabulary`）**：162 个受控词 = 曲风 111（20 个大类 family，参考四平台常见分层）+ 语言/地区 12 + 年代 8 + 情绪/场景 20 + 乐器 11；繁体折叠（TextFold）+ iTunes 本地化流派名（华语流行乐/流行乐/摇滚乐…）+ ID3 数字码；配额总数 8（曲风≤3、语言/地区≤1、年代≤1、情绪/场景≤2、乐器≤1；`GenrePolicies` 唯一来源，UI 文案由 `quotaDescription` 生成）。
- **本地标签**：`LocalFileFacts.year`（只读）+ FLAC `DATE/YEAR`、ID3 `TDRC/TYER`、MP4 `©day` → 年代受控词（1950–2029；缺失不填）。
- **外部补全（`GenreStore` + `GenreLookupProviding`）**：只在播放页加载且未锁定、可靠标签 < 5、过 TTL（30 天）时按需查；Last.fm（有 key 才启用，`LastFMGenreLookup` 无 key 零请求）→ iTunes（`ITunesGenreLookup`，`IdentityEngine.verdict` 同录音判定；未知流派丢弃；429/失败只记诊断不重试）；外部只补缺/加标签，不删已有、不覆盖锁定；同一会话失败不重试；`GenreRecord` 新字段可选（旧 JSON 可解码）。
- **外部探针（本会话 2 次只读 GET）**：iTunes CN 对《晴天》`resultCount=0`；TW `resultCount=5`（晴天/周杰倫/葉惠美/華語流行樂/2003）→ `GenrePolicies.iTunesStorefront = "TW"`。
- **UI**：`GenreSheet` 按五类分组多选、保存按钮同步 dismiss → 异步写入（修 #84/#85「保存后弹层未关」；与 CHANGELOG 6019 保存页口径一致）；`CoverPane` 曲风胶囊改 FlowLayout（最多 8 个按需换行）；`GenreModel` 传录音种子、来源展示“本地标签 + iTunes 补全”。
- **本地判据**：Core 1892/0（基线 1880，+12）、adapters 47/0（基线 40，+7）、静态闸 66/66（G01 内联 1000 → `GenrePolicies.millisecondsPerSecond`；G06 AppContainer 401 行 → 合并回 400）；证据 `evidence/v3-M8-23/t82-genre/README.md`。
- **UI #84/#85 结果**：#84（`333455dc`）failure、#85（`2af3926c`）failure，均在 `PlayerUITests.swift:66`「曲风编辑没关掉」；日志 `evidence/v3-M8-23/ci/ui-targeted-84-log.txt`、`ui-targeted-85-log.txt`、`ui-targeted-85-artifact/v3-uitest.log`（t=114.20s 点保存后弹层仍在）。r42「移出滚动区」没有解决根因；本轮改同步 dismiss 并让测试等待由异步写入触发的胶囊刷新。
- **KB**：新增 **KB-0043**（五类词表/≥5 口径/四平台只参考/iTunes TW 店面）；`kb.py check` 通过（43 张）。
- **CI（head `695e743a`）**：verify-fast **#86 success**（gates 66/66 + logic 1892/0 + adapters 47/0）、fast-ipa **#43 success**（IPA 7,193,620 B / sha256 `A34BDCCF…` / audit 16/16）、ui-targeted **#86 success**（`PlayerUITests/testGenreChipAndSourceDetails` + `testEveryPanelOpens` = 2/0 / TEST SUCCEEDED）；证据 `evidence/v3-M8-23/ci/*-86/*-43-*`、`evidence/v3-M8-23/ipa/`。
- **真机（r43 / `695e743a`，2026-12-30 10:52–10:58）**：签名安装成功；《青花瓷》自动 iTunes 补全为 **华语流行 + 2000年代**（`GenreStore.json`: source=itunes, externalSource=itunes, releaseYear=2007, locked=false）；编辑弹层五类分组/配额提示/固定保存按钮；跨类选择（含乐器类上限 1：选二胡后其它乐器置灰）→ 保存**同步关闭**并显示 4 胶囊（locked=true, source=user）；force-kill 重启后仍保留（弹层显示手动锁定 + 恢复自动）；恢复自动后 `GenreStore.json` 回到 `{"payload":{}}`，App 已 force-kill，库 681 条未动、未改用户文件。证据 `evidence/v3-M8-23/t82-genre/device/`。
- **未验**：本地文件 GENRE 真机可用样本（Core 单测覆盖）；Last.fm 真实请求（key 未到）；全库批量补全（设计不做，只按需）；其它歌曲 iTunes 命中率抽查。
- **提交**：`695e743a`（代码/测试/文档，已 push fix/m811，CI 被验 head）→ `16cef2a3`（CI/真机证据、HANDOFF、本 plan，已 push）。

## 17 2026-12-30 T80 助眠钢琴最小切片（开工：判据先行）

### 17.1 本轮范围（最小切片）

- 要做：
  1. `SleepCategoryID.piano` + 助眠页「钢琴」分类胶囊（9 分类；静态环境音仍 84 条不变）；
  2. 1 个公开歌单源：网易 `12543759330`《【纯音乐】钢琴治愈助眠》（A1 已 200；来源配置人工精选，`curated=true`）；
  3. 公网取数复用唯一 `PlaylistImportEngine` 的四平台适配器（新增只读 `fetchPublicDraft`，不写用户 `Data/ImportedPlaylists.json`），不另写爬虫；
  4. `SleepPianoCatalogStore`：`Data/SleepPiano.json` 快照 + 24h TTL + 过期刷新；失败/空/过滤后为空保留旧快照；失败后 1h 冷却不自动重试；
  5. 纯规则 `SleepPianoRules`（时长 45s–12min、负关键词、去重、精选源标记）与 `SleepPianoQueue`（顺序/随机、不单曲循环、播完返回 false=停钢琴层）；
  6. 助眠引擎新增钢琴层（未塞进 84 条静态目录）：与白噪音同时出声；等响度/单层音量/主音量/30s 淡出/定时都走现有 `SleepMixRule`/`FaderPlanner`/`SleepEngine` 状态机；
  7. 在线取流复用唯一 `StreamEngine`（`StreamServing` 端口）：只对“当前 + 下一首”发 `resolve`（只缓存当前/下一首；不下载、不写标签、不进下载库）；离线/失败有提示且不拖垮白噪音；
  8. 钢琴播放端口 `SleepPianoPlayerPort`（JZAudio `AVPlayer` 非循环；播完事件→下一首；清单播完停钢琴层）；
  9. UI 与现有助眠一致：钢琴分类一个「助眠钢琴」卡（同款卡/迷你滑杆/音量 sheet/开关；无下载入口）；当前曲名 + 下一首 + 顺序/随机 + 播完/空态；
  10. 单测：规则/队列/TTL缓存回退/引擎叠混+音量+淡出+暂停恢复+播完停+只请求当前下一首。
- 明确不做（切片外，后续片）：3–5 个歌单源、换一批、收藏/自定义组合包含钢琴、下载/内嵌/写标签、离线整首缓存库、跨会话手动刷新 UI、锁屏下一首。

### 17.2 允许改 / 不许动 / 影响面

- 允许改：`ios-v3/Packages/JZCoreKit/Sources/JZCore/{Policies/SleepPolicies.swift,Policies/SleepPianoPolicies.swift,Policies/SleepCopy.swift,FailureCopy.swift,SleepRules.swift}`（纯规则/文案/阈值）；`JZCoreKit/Sources/JZDomain/Sleep/**`、`JZDomain/PlaylistImport/PlaylistImportEngine*.swift`、`PlaylistImport/PlaylistImportPorts.swift`；`JZMusicAdapters/Sources/JZAudio/Sleep/SleepPianoPlayerLive.swift`；`JZMusicUI/Sources/JZFeatures/Sleep/**`；`ios-v3/App/AppContainer.swift`、`App/AppContainer+Sleep.swift`；测试、`tools/dev/test_baseline.txt`、docs、evidence。
- 不许动：旧线 `ios/`、`android/`、`desktop/`；用户库/用户文件；现有 84 条环境音目录/下载/cache 语义；现有白噪音混音/定时/锁屏/组合口径（只新增钢琴层接入）；不 `git add -A`；不写临时方案/第二套爬虫/第二套混音/第二套缓存。
- 影响面：助眠页（分类条/网格/混音条/卡片）、助眠引擎状态机（phase/定时/淡出/yield/resume）、App 装配（多注入 3 个端口）、歌单导入引擎新增只读方法（不改既有 import/保存路径）。

### 17.3 验收判据（用户可观察 + 本地可验）

1. 助眠页出现「钢琴」分类胶囊，点进去有「助眠钢琴」卡，样式/交互与现有环境音卡一致（无下载按钮）。
2. 点「助眠钢琴」：先加载曲库（过 TTL 才联网；有缓存先用缓存），取到当前曲并起播；卡上显示当前曲名/歌手；可调音量、可开关、可下一首、可切顺序/随机。
3. 同时打开至少 1 路白噪音：两者同时出声；调任一方音量互不盖掉；定时到点 30s 淡出同时作用于钢琴+白噪音，淡完进保留态；暂停/恢复/重置/音乐抢占（yield）对两者一致生效。
4. 顺序/随机都不单曲循环；一首播完自动下一首；清单播完钢琴层停止（白噪音继续），再点可重来。
5. 断网/歌单 403/429/空：歌单刷新失败保留旧快照（不覆盖、不空写）；曲目取流失败给提示并停钢琴层，白噪音不受影响；离线时如果当前曲已缓存仍可播（StreamEngine 缓存命中）。
6. 钢琴只对当前/下一首发取流请求（`StreamEngine.resolve` 计数=当前+下一首），不进下载库、不写标签/不缓存整份歌单。
7. 本地：JZCore/Domain 单测 + 静态闸 66/66 通过；真机（若设备/构建允许）出包取证。

### 17.4 历史查重（0-B / 0-C）

- 已查 KB：助眠无实现卡（KB-0041 是 seek 音源问题、KB-0008 一套引擎原则）；歌单导入 KB-0023（网易 trackIds 补歌）/KB-0029（歌手清洗）与本次 `fetchPublicDraft` 复用直接相关；无重复实现。
- 已查 plan/SESSION-LESSONS/旧线：T80 前序只有需求/设计/A1 探测（§9.4/§10/§11）；旧线 `ios/` Sleep 只有环境音，无钢琴；不存在旧问题复发，属新功能。

### 17.5 落码与验证（2026-12-30）

- **提交**：`1d30f273`（最小切片主体：核心/域/适配器/UI/测试/计划）→ `5f3dee52`（busy/取消不进入冷却 + 钢琴打开时隐藏保存组合，避免存出缺钢琴的组合；最终代码 head，已 push fix/m811）。
- **本地判据**：`verify.sh --core-only` **1910/0**（基线 1892→1910，+18：`SleepPianoRulesTests` 6、`SleepPianoCatalogStoreTests` 4、`SleepPianoEngineTests` 7、`PlaylistImportEngineTests` 1）；`verify.sh --gates-only` **66/66**（G01/G06/G23/G26 等；G23 初红因 `PlaybackTarget(` 写在 SleepEngine+Piano，改为 `JZDomain/Stream/StreamTargets.swift` 唯一 helper 后绿）；日志 `evidence/v3-M8-23/t80-piano/local-core.log`。
- **CI（head 5f3dee52）**：verify-fast **#88 success**（run `52675277988`；gates 66/66 + logic 1910/0 + adapters 47/0）；fast-ipa **#45 success**（run `52675282332`；r45 = `JZ-Music-v2.5.22-5f3dee5-r45-ios-unsigned.ipa` 7,331,763 B / sha256 `766bee4f…` / audit 通过）；ui-targeted **#88 success**（run `52675286642`，`SleepUITests` **3 tests / 0 failures / TEST SUCCEEDED**；`evidence/v3-M8-23/ci/ui-targeted-88-*`）。
- **真机（iPhone 15 / iOS 27.2.1；r44 1d30f273 先验 + r45 5f3dee52 复验）**：
  - 首次进助眠页 `prefetch(.piano)` 经唯一歌单引擎拉网易源 → `Documents/Data/SleepPiano.json`（40,049 B，167 首，sourceID `netease-12543759330`）；r45 重装后 mtime 不变（TTL 内复用缓存，不重拉）。
  - 钢琴卡起播 `toki — hideyuki hashimoto`（1/167）；下一首 → `opus — 坂本龍一`（2/167）；与 `雨 → 大雨` 叠加时混音条「正在播放（2）大雨 + 助眠钢琴」（`evidence/v3-M8-23/t80-piano/device/r45-*.png`）。
  - 系统音频：钢琴单独 RMS 0.113 / >4k 比 0.0；大雨单独 0.039 / 0.1735；两者同时 0.090 / 0.0222（含雨高频特征）（`audio/features.json`）。
  - 只缓存当前/下一首：缓存起播前后 100 文件不变，新增恰为当前 toki（`netease_28679443`）+ 下一首 opus（`netease_500014`）音频+sidecar，旧 LRU 淘汰 2 首（`device/media-cache-before/after-first.txt`）。
  - 未进下载库/未改用户文件：`Downloads.json` 681 条、`Download/Music` 681 文件；`ImportedPlaylists.json` sha256 前后一致 `e434392d…`；`GenreStore.json` 仍 `{"payload":{}}`；重置混音后 App force-kill。
- **未验/边界**：末尾 167 首走完/设备定时 1min+30s 淡出/断网回放由引擎与仓库单测覆盖（设备未另跑长时）；共享 `MediaCacheLive` 仍按既有 LRU 保留旧条目（钢琴本身只 resolve/写当前+下一首，不建第二缓存）；切片外未做项见 §17.1。
- **KB**：新增 **KB-0044**（`docs/knowledge/paths/KB-0044-sleep-piano-playlist-layer.md`；`kb.py check` 44 张通过）。

## 18 2026-12-30 12:41 老板真机反馈（T83–T86）

- **需求**：`docs/requirements/2026-12-30-标签与播放模式反馈.md`（T83 标签居中、T84 标签自动丰富参考四平台、T85 模式默认列表循环+记忆、T86 助眠钢琴列表循环）。
- **历史查重（0-B/0-C）**：查 KB `标签` → KB-0043（T82 口径：五类词表/不猜/不逐首抓平台）与 KB-0026（旧版“标签居中”）；查 `CHANGELOG.md`/`SESSION-LESSONS.md` 2026-12 旧线“音质标签不居中”修复（v2 用横向滚动最小宽度居中；v3 重写后 FlowLayout 按容器宽左排 → **旧问题同类复发/回归**，本轮给 FlowLayout 增加行对齐，不另写第二套布局）。播放模式查无 KB 卡 → 新问题（旧快照 mode 覆盖设置）；助眠钢琴查 KB-0044 → 口径变更（不循环→列表循环）。
- **落码（提交 `0d023309`）**：
  - T83：`JZUI/FlowLayout.swift` 加 `RowAlignment`（默认 leading 保持搜索历史不变）；`CoverPane.swift` 标签行 `FlowLayout(spacing: 6, alignment: .center)`。
  - T84：`JZCore/GenrePlatformTags.swift`（QQ genre/language、酷狗 language、年代毫秒、核心覆盖）；`JZNetwork/Genre/PlatformGenreLookups.swift`（QQGenreLookup/KugouGenreLookup/NeteaseGenreLookup，复用 SearchEndpoints/四平台解析器/IdentityEngine，403/429 不重试）；`GenreStore` 多来源合并 + `externalSources` + `GenreSource` 新来源；`AppContainer+Genre` 注入 Last.fm→iTunes→QQ→酷狗→网易；`GenreModel` 来源展示；`CoverPane` 五类配色 + `Palette.genre*`。
  - T85：`PlaybackReducer.restore` 不再用 `snapshot.mode` 覆盖已读入的 `SettingsStore.playMode`；单测；手机实测设备 Settings 原为 `shuffle`（旧随机写入），已切回 `listLoop` 并验证 force-kill 重启保持。
  - T86：`SleepPianoQueue.next/advance` 列表循环回绕；需求/设计要求与注释同步；`SleepPianoRulesTests`/`SleepPianoTests` 更新。
- **本地判据**：Core **1915/0**（基线 1910→1915，+5）、adapters **52/0**（基线 47→52，+5）、gates **66/66**（G06 首红：GenreVocabulary 407 行 → 抽 `GenrePlatformTags.swift` 后绿）。
- **CI/真机**：待补（r46 构建后验 T83–T86；`evidence/v3-M8-23/`）。

## 19 2026-12-30 14:0x–14:50 T83–T88 真机验证与收尾（r47/r48/r49）

- **T83–T86 首轮（r47 = `5f3c73ca`）**：标签 3→4 个、模式记忆、钢琴 2 首快照列表循环；`evidence/v3-M8-23/t83-t86/device/t86-piano-*.jpg`、`install-r47-sign.log`。
- **T87/T88（r48 = `9062eae4`）**：T87 先复现 `bili.seed.resolved -> qq_...` 后 8s `stream.nosource`，清该曲 GenreStore/Media cache 后 fresh resolve 1s 成功（qq.luoyue）；T88 标签补到 5 个（含 MP3/320 kbps）；标签行居中测量 Δ=-0.5/-1.5px；模式记忆 listLoop↔shuffle 重启保持；`device/diagnostics-r47-failure-then-retry.txt`、`device/diagnostics-r48-fresh-resolve.txt`、`device/GenreStore-after-r48.json`、`device/t85-play-mode.json`、`device/measure-*.json`、r48 截图。
- **r49 = `2cadc002`**（拆 `PlaybackEngine+ResolveRetry.swift` 过 G06）：签名安装 iPhone 15，r49 仍 5 标签、模式仍 listLoop；`device/install-r49-sign.log`、`device/r49-player-5tags.jpg`。
- **CI**：verify-fast **#92 success**（run `52696051309`；gates 66/66 + logic 1920/0 + adapters 52/0）、fast-ipa **#49 success**（run `52696055092`；r49）。run/jobs/log 归档 `evidence/v3-M8-23/ci/verify-fast-92-*`、`fast-ipa-49-*`。历史 verify-fast #91 gates 失败 G06（PlaybackEngine 459 行）→ 拆分后 #92 绿。
- **r49 IPA**：`.tmp_art/49/JZ-Music-v2.5.22-2cadc00-r49-ios-unsigned.ipa`，7,362,763 B，sha256 `ed18e053ab7d2f19cb737656788e0cb504f3e3149cae44646638c2fac75bb9fd`。
- **证据包**：`evidence/v3-M8-23/t83-t86/README.md` + `manifest.json`（23 文件 sha256 + 判据 + CI/IPA）。
- **收尾**：docs/KB/evidence/工具（`tools/dev/measure_tag_row_center.py`）提交并 push；`python tools/dev/kb.py check` 47 张通过。
- **未验/边界**：T87 自动重试仅单测（真机未强制触发）；UI 回归未跑；酷我逐曲标签不做（公开无字段/需登录不绕过）；标签情绪/乐器只有 Last.fm（无 key 零请求）；未升版本/未改 CHANGELOG/未发 Release/未做双裁判。

## 20 2026-12-30 15:00–15:10 T77/T79 残留核对（旧能力逐项清单 + 手动写回入口）

- **旧线能力清单**（14 项，逐项对照旧 `ios/` DownloadManager/AudioTagEmbedder/DownloadCompanion 与 v3 `LocalLibrary+AutoFill`/`TagWriteback`/`DownloadMetadataAutoFill`）：取词/取图/写四字段/旁车/自包含跳过/部分补缺/MP3·FLAC·M4A 写回+回读/只写旁车/批量写回/手动入口全部已迁移；两处有意收窄——① 旧 `MetadataIQ.match` 不迁入自动写回（遵循 2026-12-24 口径「导入只读文件标签、不做在线自动补全整库」，匹配留在编辑保存/补全队列），② 手动写回不联网取图（取词取图由下载完成/启动回填自动负责，老板口径「自动为主、手动兜底」）；旧 `companionState` 由「只补缺 + 启动幂等回填」替换。详见 `evidence/v3-M8-23/t77-t79/README.md`。
- **手动写回入口真机 r49 复验**：下载页 → 多选 → 选 1 首 → ⋯，菜单显示「导入本地音乐」「写回所选 1 首」；截图 `evidence/v3-M8-23/t77-t79/device/downloads-more-writeback-entry-r49.png`、`downloads-select-r49.png`、`downloads-r49.png`。未执行写回，退出多选后设备无改动（`Downloads.json` 仍 681 条）。
- **库状态只读统计（r49）**：681 completed = FLAC 647 + MP3 34；origin localFile 680 + network 1；缺失封面 0、缺歌词 0、缺专辑 21（记录与文件同空；见 T76 需求/设计）。`evidence/v3-M8-23/t77-t79/library-summary-2026-12-30.json`。
- **任务台账**：T77→done、T79→done（handoff_tasks 已更新）；T76/T78/T80 仍未完成。
- **KB 本轮：未更新**（原因：复用 KB-0018「旧能力未迁移」与 KB-0039 已覆盖；本轮为逐项核对与真机入口取证，无新根因/口径/结构约束）。

## 21 2026-12-30 15:1x T76 下载库无损升级（手动批次）

- **需求/设计**：`docs/requirements/2026-12-30-下载库无损升级.md`、`docs/design/2026-12-30-下载库无损升级设计.md`（requirement-gate：复用唯一引擎，最小切片=手动批次；明确不做自动后台升级）。
- **落码**：`JZDomain/Download/LosslessUpgrade.swift`（模型/协议/规则）、`LosslessUpgradeEngine.swift`（actor 批次：resolve `.lossless` → 真无损+网络源判定 → 目标路径冲突拒绝 → 传输 → `DownloadVerifier` + 容器嗅探 → `applyLosslessUpgrade`）、`DownloadEngine+LosslessUpgrade.swift`（候选/记录交换：改记录→persist→broadcast→删旧；旧旁车仅基名变化才删）、`DownloadEngine.swift` 仅放开内部访问；`DownloadModel` 注入可选服务；`DownloadMoreMenu` 增「无损升级 N 首」；`LosslessUpgradeSheet` 进度/停止/报告；`AppContainer+Download.swift`（拆出下载工厂满足 G06；pbxproj 登记）。
- **本地判据**：Core **1933/0**（基线 1920→1933，+13 `LosslessUpgradeTests`）；G06 首红（AppContainer 607 行/401 行）→ 拆 `AppContainer+Download.swift`（pbxproj 登记）后通过。
- **CI**：verify-fast **#94 success**（run `52705508353`；gates 66/66 + logic 1933/0 + adapters 52/0）；fast-ipa **#51 success**（run `52705511990`；r51 = 2.5.22 (29) / `35501c6`，7,429,995 B，sha256 `59b03834f01544186b0990611a08b73d75437b6efa59608effe54669753e8a62`）。历史 fast-ipa #50 失败=可选 existential 类型写法（`any X?`→`(any X)?`），已修。
- **真机受控验证（r51，16:01:22 安装）**：备份 `Downloads.json`+`.bak`，注入 2 条合成记录（晴天/周杰伦/269s=可替换；T76无源测试/无人=无源）→ 多选两条 → ⋯「无损升级 2 首」→ 弹层 0/2·晴天（可停止）→ ~20s 结果「已升级 1 首 · 保留 1 首」「保留原文件：T76无源测试」。晴天记录→`周杰伦 - 晴天.flac`（fLaC/44.1k/24bit/269.75s/kuwo.yaohu/55,397,039 B/quality=lossless/container=flac/origin=network），旧 `T76 - 晴天.mp3` 已删；拉回文件 `mutagen` 读到 TITLE/ARTIST/ALBUM/LYRICS/封面 44,048 B（文件 55,443,123 B，自动回填生效）+ 新旁车；无源记录原样（T76 - 无源.mp3/standard/mp3/localFile）。清理：恢复 JSON 与 .bak、删测试音频/旁车，重开 App 681 条、测试记录 0、FLAC 647/MP3 34、用户 `周杰伦 - 晴天 2.flac` 未动。截图/摘要：`evidence/v3-M8-23/t76-lossless-upgrade/device/`。
- **实现修正**：`BackgroundDownloadTransfer` 对用户取消不发事件（cancelledByUser 提前 return）→ 引擎改用自有 `TransferWaiter`（stop 直接完成等待点并 cancel 传输），单测 `testStopCancelsTransferAndNeverApplies` 覆盖。
- **KB 本轮**：新增 **KB-0048**（无损升级口径 + 验真后交换 + 取消不发传输事件坑；`kb.py check` 48 张通过）。
- **真机待做/边界**：未对真实 34 首整批跑（避免替用户真正删旧/下载大文件）；停止/仅 Wi-Fi/目标冲突/验真失败清理仅单测覆盖；自动后台升级不做（手动入口）。

## 22 2026-12-30 16:1x T80 续做：多源 5 个公开钢琴歌单 + 换一批（池内轮换不联网）

- **口径校正**：按 `docs/requirements/2026-12-29-助眠钢琴.md` §3.3/§7「不下载/不内嵌/不写标签/不做离线整曲缓存」——旧台账 note 把这三项列为未做属误列，已按需求校正（handoff_tasks T80 更新）；`自定义组合含钢琴`、`锁屏下一首` 不在需求文档，本轮不做、待老板另行拍板。
- **历史查重（0-B/0-C）**：`kb.py search 助眠` → KB-0044（现有 T80 实现，复用并更新）；多源歌单/换一批无旧卡；旧线 `ios/` Sleep 无钢琴 → 属 T80 新切片，非旧问题复发。
- **A1 只读探测**：3 个新候选各 1 次匿名 GET（顺序、间隔 1.5s、不重试）+ 酷狗同目标 `special/info` 第 2 次（≤2/目标）；全部 200：网易 `9390820200`（trackCount 40，payload 10 + trackIds 40）、QQ `6995718306`（payload 33 首）、酷狗 `8873779`（26 首，info 也 200）；连同既有网易 `12543759330`、QQ `7796524496` → 5 源。证据 `evidence/v3-M8-23/t80-piano/multi-source/`。
- **落码（`f8b0ce0f`）**：
  - `SleepPianoCatalog.sources` 5 个 curated 源 + `fingerprint`（全部 id 顺序拼接）；快照 `sourceID` 存指纹，TTL 内源配置变化也会重拉（旧单源快照升级即重拉）。
  - `SleepPianoCatalogStore`：按源顺序串行取数（每源 1 次唯一 `fetchPublicDraft`，不并发/不重试）；每源过滤后 `SleepPianoRules.merge` 按第 N 首轮询交错 + TrackID/`IdentityEngine` 录音身份去重 + 截断 200；部分源失败保留成功源；全失败/过滤后为空保留旧快照 + 冷却 1h；任一源 403/429 立即停后续源并冷却；本地 busy/取消整轮中止不冷却。
  - 换一批：`SleepPianoPolicies.batchSize=60`；`SleepPianoQueue.nextBatch` 批跳/批末回开头/池不足两批退化下一首/单曲空池无操作；`SleepEngine.pianoNextBatch` 复用 `movePiano`（下一首、播完、换一批同一路径；只读本地快照、只对新当前/下一首取流）；`SleepPorts`/`SleepModel`/`SleepCopy`/`SleepPianoTile`/`SleepPianoSheet` 增「换一批」按钮（`sleep.piano.nextBatch`、`sleep.piano.sheetNextBatch`）。
- **本地判据**：定向 `--filter SleepPiano` **26/0**；`verify.sh --core-only` **1942/0**（基线 1933→1942，+9）；`verify.sh --gates-only` **66/66**（33 闸 + 33 考试 + pbxproj + 旧线冻结）；日志 `evidence/v3-M8-23/t80-piano/multi-source/local-core.log`；`tools/dev/test_baseline.txt` 已更新。
- **CI**：verify-fast **#95 success**（run `52713467391`；gates 66/66 + logic 1942/0 + adapters 52/0）；fast-ipa **#52 success**（run `52713471404`；r52 IPA 7,440,425 B / sha256 `b22c2f70…`）；ui-targeted **#89**（scope `SleepUITests`，run `52713620110`）见收尾记录。
- **真机（r52，16:48:05 签名安装）**：
  - 进助眠页 16:48:26 `SleepPiano.json` 刷新为 5 源快照：200 首（netease 111 / qq 63 / kugou 26），`sourceID` = 5 源指纹；前 5 首按源交错 `toki → Endless Love → Nocturne…(QQ) → 深夜的思绪(QQ) → 花海(酷狗)`（证据 `evidence/v3-M8-23/t80-piano/multi-source/device/`）。
  - 换一批：`toki`（1/200）→ `Waves That Sound Like You`（61/200）→ 与「大雨」两层共存 → `Before You Left`（121/200）仍两层；两次 `SleepPiano.json` mtime 均不变（未重拉歌单）；Media 缓存新增恰为每次的当前+下一首（`1814460094/1312097701`、`1408854372/569688251`）；弹层含「换一批」无溢出；收尾重置两层并 force-kill。
  - 数据安全：Downloads 681 条 payload 哈希前后一致（仅信封 savedAt 重写）；ImportedPlaylists 文件 sha 与旧证据一致；未下载/未写标签/未改用户歌单。
  - 未验/边界：音频分析不做（精选按元数据）；末尾回绕/定时由既有单测与 r40 定时真机证据覆盖。
  - **老板 2026-12-30 17:29 拍板**：需求文档外的两项建议（自定义组合含钢琴、锁屏下一首）**暂不做**，T80 按需求收口（handoff_tasks T80 → done）；T78 硬件三项先保留等有条件再验（仍 doing）。
- **KB 本轮**：已更新 **KB-0044**（新增「2026-12-30 多源 + 换一批」小节：源配置指纹失效重拉、多源串行/部分失败/403·429 立即停、轮询合并 + IdentityEngine 去重、换一批批跳不重拉歌单）；`kb.py check` 见收尾记录。


## 23 2026-12-30 19:16– T89/T90/T91（标签只读全自动 / 后台预取缓存 / 加载失败兜底）

- **老板原话 / 口径**：19:16「播放页的标签是可以点击且修改的……没必要人为进行修改，可以完全交给后台自动化」「标签……我想要内置，而不是每次加载歌曲都让标签有一个加载的过程」「歌曲动不动偶发性的出现加载不出来的情况，播放页会显示让点击重试……这个问题你解决了吗」；19:29 确认：① 标签「内置」= 后台预取缓存（本地库后台补齐、播放直接读、新歌后台静默补、受控逐首/403·429 立即停）；② 播放页标签全部去手动编辑、历史手改也改回自动；③ 加载失败在 r52 复现并抓播放诊断。需求 `docs/requirements/2026-12-30-标签内置与加载失败.md`（含 §2b 最小解与复用）。
- **历史查重（0-B/0-C）**：`kb.py search 标签` → KB-0043/0045/0047；`重试` → KB-0024/0032/0047；`暂无音源` → KB-0047；CHANGELOG/SESSION-LESSONS/旧线 `ios/` 无批量标签预取先例。T91 属 KB-0047 同类变体/残留（非 T46 原样复发）；T90 推翻 KB-0045「不批量抓全库」旧口径（老板 19:29 已确认后台预取）。
- **落码**：
  - **T89 只读全自动**：删除 `GenreSheet.swift`；`CoverPane` 曲风胶囊改只读（不再 Button/编辑 hint，保留 `player.genre` 标识）；`PlayerScreen`/`SourceSheet` 去编辑弹层与「编辑曲风」入口；`GenreStore` 删除 `setUserGenres/clearUserLock`，加载迁移一次性丢弃 `locked` 或 `source == .user` 记录（诊断 `genre-store:manual-migrated:N`）；`GenreModel` 删除手动方法与 `isLocked`。
  - **T90 后台预取缓存**：`GenrePolicies` 增 `rateLimitedStatuses(403/429)`、`prefetchSongPause=300ms`、`prefetchLogEvery=25`；`GenreLookupProviding.lookupOutcome` + `GenreLookupOutcome(rateLimited)`（默认回退 `lookup` 兼容替身），iTunes/Last.fm/QQ/酷狗/网易适配器 HTTP 403/429 与 `AppFailure` 齐报；`GenreStore.cachedGenres`（纯本地/缓存）+ `enrichIfNeeded`（唯一外部入口，返回 `GenreEnrichOutcome{tags,rateLimited,didLookup}`，每次查询前 `waitForExternalClearance`，查不到写 `.auto` + `externalCheckedAt`）；新增 `GenrePrefetchEngine`（唯一后台队列：逐首串行、当前曲/新歌插队、播放解析空闲前等、403/429 停整批并唤醒等待者、有查询才 300ms 让出、每 25 首记进度）；`GenreModel` 先 `cachedGenres` 立即显示，进入 playing/paused 后交队列并静默刷新（`prefetchTask` 不阻塞视图）；`AppContainer+Genre` 装配 `LibraryGenreTargetSource`（收藏+最近播放+已完成下载，TrackID 去重）+ `waitForResolveIdle` 闸；`startDownloadTasks` 启动后 `genre.prefetch.start()`；`FeatureFactory.makeGenreModel(store:prefetcher:)`。
  - **T91 加载失败兜底**：`PlaybackEngine.waitUntilResolveIdle()`（`resolveBusy` = 当前曲 `.resolving` 或下一首预取 `.resolving`；`publish()` 空闲时唤醒等待者；拆到 `PlaybackEngine+ResolveIdleGate.swift` 满足 G06）；`shouldRetryResolve` 覆盖 `.autoNext`（1 次 800ms 同曲重试后再按原口径跳歌；403/429/离线/取消/身份拒绝仍不重试；心动接续不变）；r52 压力切歌复现记录见 HANDOFF §5（0 resolve.fail/retry、5 条旧代次 stream.nosource，未复现可见失败页）。
- **本地判据**：Core **1953/0**（基线 1942→1953，+11：GenreStoreTests 净 +1 / GenrePrefetchEngineTests +6 / PlaybackEngineTests +3 / DownloadEngineTests +1）；adapters **53/0**（+403/429 rateLimited 断言）；gates **66/66**（33 闸 + 33 考试）；`kb.py check` 49 张；`tools/dev/test_baseline.txt` min_tests=1953。日志 `evidence/v3-M8-23/t89-t91/local-core.log`。
- **CI**：verify-fast **#96 success**（run `52747995819`，head `a8c934e1`）：gates 66/66 + logic 1952/0 + adapters 53/0；fast-ipa **#53 success**（run `52748000733`）：r53 7,433,316 B / sha256 `fee9d548…` audit 16/16；ui-targeted **#91 success**（run `52767269172`，scope `PlayerUITests/testGenreChipAndSourceDetails`，1 test 0 failures，98.262s）；**#90**（scope `PlayerUITests` 全类）在 40+ 分钟未出结果，被 #91 按 concurrency 取消（记录为 runner 容量；非断言失败）。
- **真机 r53（head `a8c934e1`，22:14:30 安装）**：
  - T89 只读：播放页曲风标签点按不再弹编辑（`r53-player-tag-tapped.png`）；音源详情显示「曲风/来源：QQ音乐 补全」且无「编辑曲风」入口（`r53-source-sheet2.png`）。
  - T89 迁移：预置 3 条旧记录（`kuwo_682682442` user+locked「爵士」、`kuwo_1035026` itunes+locked「摇滚」、`kuwo_611237221` user unlocked「爵士」），启动后诊断 `genre-store:manual-migrated:3`，3 条记录均变回自动（`locked:false`、`source:itunes`，非「爵士」）；播放 `雨爱 (kuwo_1035026)` 显示自动标签「华语流行/2000年代/流行/华语/FLAC」（`r53-play-new-track-1s.png`）。备份 `.tmp_t89/backup/GenreStore-before.json`。
  - T90 预取：启动后 `GenreStore` 23→51 条（+28 自动标签，`locked 0 / user 0`），诊断 `genre.prefetch:progress:done=25/50`；但**发现漏掉 681 首下载库**（见下）。
  - **★ 发现（KB-0049）**：`DownloadEngine.start()` 在 `await records.load()` 前置位 `started=true`；首屏封面解析并发调用 `downloads.items()` → `start()` 直接返回 → `machines` 未填充返回空列表；`LibraryGenreTargetSource.genrePrefetchTargets()` 拿到 0 个下载目标。修法：`startInFlight` + `startWaiters`，启动中并发 `start()/items()` 等加载完成再返回；新增单测 `testConcurrentItemsDuringStartWaitsForLoadedRecords`；需重建 r54 重验。
  - T91 压测：r53 连点下一首 8 次（最近播放队列，间隔 1.1s），无可见失败页/无 `player.retry`（`r53-stress-after.png`）；诊断 `diagnostics-2026-12-30T14-24-38Z.json`：`playback.resolve.fail=0`、`playback.resolve.retry=0`、`stream.nosource=0`（8 首均 `playbackCache` 命中，未走到网络取流）。压测时后台标签预取在跑（受 DownloadEngine 缺陷影响仅 50 首目标），真正的「网络取流 + 标签预取并发」需 r54 重验。
- **KB 本轮**：已更新 **KB-0045**（T89/T90：推翻不批量、只读/迁移、预取队列/限流/防再犯）、**KB-0047**（T90/T91：单队列+解析空闲闸+autoNext 重试+残留风险），新增 **KB-0049**（DownloadEngine 启动重入空列表，T90 真机发现）；`kb.py check` 49 张通过。
