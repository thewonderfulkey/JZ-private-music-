### v2.5.28 / 35 · M8-26：下载 Tab 首屏分页（T123）；同名歌曲身份两类问题（T124）；新增修复前范围判断规则（KB-0064）；r73 切 Tab 更卡修复（T126）（2027-01-02）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.28 / 35（**最终包 r74**：`JZ-Music-v2.5.28-f3d2e75-r74-ios-unsigned.ipa`，10798985 B，sha256 `feb4952482b614c2b2726bcdd1c4a0b1e3b9023beb9e5c7981e952c6719933a5`，audit 17/17，fast-ipa #74 / run `53267422731`；产品提交 `f3d2e756`） |
| 本版改动 | ① **下载 Tab 首屏分页（T123）**：681 首下载库不再把全部行描述一次交给 List 首帧。恢复旧版唯一分页策略（首屏 8 → 每拍 +4 补到 80 → 滑到底/点「继续加载」每次 +24）；底部继续加载行、行级 `contextMenu`/`swipeActions` 懒挂载、去行级 `.id` 改用 ForEach identity 定位；定位当前曲先扩窗；进行中组全留、搜索/全选/播放全部/删除快照仍用完整筛选结果。G36 R16 + `DownloadPagingTests` 6 + 681 首 UI 用例（`testLargeLibraryPagingFirstFrameAndLoadMore`）。② **同名歌曲身份两类问题（T124，老板 13:25 更正）**：修复「同一歌手跨语言/括号别名 + 同一录音必须判同一首」与「歌手类似/同名同封面但不同歌手或不同版本（如 studio vs SawanoHiroyuki Billboard Live 2023）必须判两首」两类问题。`IdentityEngine.singerMatches` 增拉丁转写/姓名换序/括号别名（role/version 词过滤）+ 条目覆盖；`classifyVersion(title:album:)` 看标题+专辑；新增对称 `sameRecording` 与严格 `sameRecordingExactTitle`；移除同标题+同专辑跨歌手桥接。搜索去重按歌名核心分桶后用唯一引擎分组；收藏写入/读盘/心形按身份去重（保留不同版本，轻量标题预筛避免 O(n²)）；`SearchRescue`/`StreamEngine` 缓存用双向同录音（live↔studio 都拒绝）；`CoverRules` 版本用标题+专辑；正反例测试 9 条 + G38 闸/考试。③ 上一版 T124 把 たかはしほのか 与 Honoka Takahashi 判成不同录音是错误方向（无老板确认依据），已推翻；旧 r72（15786916）作废。④ 新增 KB-0064（修复前先判断小范围实例问题还是一类问题；一类问题从底层修），同步 AGENTS §0-H 与 dev-loop skill。⑤ **T126 r73 切 Tab 更卡（老板 15:0x 录屏）**：r73 录屏逐帧实测「发现→下载」过渡冻结 0.27s；根因=T124 把收藏心形 `FavoriteModel.isFavorite(track)` 改成逐行构造 RecordingRef（classifyVersion 扫标题+专辑）+ identityKey + 同录音比较（改前 O(1)），T123 首屏补行 8→80（每拍 +4，18 拍）让下载页 body 连算 18 次且 listContent 每 body 重复 5–6 次 displayOrdered(683)。修法=新增 JZCore `FavoriteIdentityIndex`（歌名核心先分桶、桶命中才构造 RecordingRef 并走唯一 sameRecordingExactTitle、TrackID+元数据指纹记忆）+ DownloadsScreen listContent 每 body 只算一次 ordered/paged/sections/hasMore + scheduleFill 只做常量前置闸；新增 FavoriteIdentityIndexTests 7 + G38/G36 锚点红例；WSL 微基准逐行心形 46.79ms → 0.43ms、6 次排序 6.91ms → 1 次 1.25ms。 |
| 测试与闸 | 本地：WSL **2045 tests / 0 failures**（T126 后；`local/swift-test-t126.log`，含 T123 6 + T124 9 + T126 7 新测试）；gates **34 道 + 34 场考试 = 68 项全绿**（`local/gates-t126.log`，629.1s；含 G38/G36 T126 锚点与红例）；`kb.py check` **65 张**（KB-0065，`local/kb-check-t126.log`）。CI（head `f3d2e756`）：verify-fast **#127 success**（run `53267417699`，gates/adapters/logic 全 success，logic **2045/0**）；fast-ipa **#74 success**（run `53267422731`）→ **r74**（10,798,985 B，sha256 `feb49524…33a5`，audit **17/17**，主二进制 sha256 `b394a768…` ≠ r73 的 `27e67ce9…`）；ui-targeted **#115**（run `53267427441`，head `f3d2e756`，scope DownloadsUITests FavoritesUITests）**success**（第 1 次 20 条 19/1：`testEditModeMultiDeleteNeedsConfirm` 在 `downloads.edit` 上 `kAXErrorCannotComplete`，属环境失败自动重试；第 2 次 **20 tests / 0 failures / TEST SUCCEEDED**，DownloadsUITests 16/16 含 `testLargeLibraryPagingFirstFrameAndLoadMore` 445.7s，FavoritesUITests 4/4）。旧 r73（0c2c60e2，T126 前候选，10,790,229 B）与 r72 作废不出交付。 |
| 真机 / 未验 | r73 候选真机录屏（2027-01-02 14:51，`evidence/v3-M8-26/device/r73-manual-verification.md`）：T124 同歌手别名同录音合并（收藏 21 首只剩一条 LilaS 04:05）、搜索原版一条 + 其它版本/歌手保留、播放 QQ 原版 たかはしほのか ✅；同一录屏暴露 T126（切下载 Tab 过渡冻结 0.27s）。**最终包 r74 按老板要求只出一个最终包**（不再出过程包）；r74 尚未由老板真机复测，发布说明如实记录；旧 r72（15786916）/r73（0c2c60e2）不作交付。 |
| 交付 | GitHub Release **v2.5.28**（仅 r74 IPA）、main 推送与飞书交付群（只发最终包 r74）记录见 `evidence/v3-M8-26/delivery/`；双裁判判决见 `evidence/v3-M8-26/judge/`；证据 `evidence/v3-M8-26/`。Android 与 Windows 不发布。 |

### v2.5.27 / 34 · M8-25：播放页多歌手弹层的未收录歌手头像兜底为专辑封面（2027-01-02）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.27 / 34（候选包参数见 evidence/v3-M8-25/README.md；产品提交见交付记录） |
| 本版改动 | ① **多歌手弹层头像兜底（T120）**：老板 2027-01-02 00:37 截图 `IMG_5492`——播放页多歌手选择卡里 `SawanoHiroyuki[nZk]` 有头像、未收录的 `Honoka Takahashi` 只有灰字母 H。按旧版 `NowPlayingView.resolveArtist` / `ArtistSearchRules.songCover` 口径补齐：未收录或档案缺图时，按歌手名走 Domain 端口 `ArtistCoverServing`（实现 `ArtistCoverLookup`，经唯一搜索入口 `SearchServing`，不写搜索历史）找**确实挂他名字**的歌曲记录，取那张专辑封面（solo 记录优先、合唱记录兜底；无效图/歌手头像不收），再没有就用当前播放歌曲封面，最后才用名字首字；界面优先级 = 档案头像 → 搜到的挂名歌曲专辑封面 → 当前播放歌曲封面 → 首字。② **锁屏/控制中心进度与 App 内进度统一（T122）**：推进度条/点歌词/锁屏拖动 seek 后，音频返回实际落点（`settleSeek`）时补发 `.updateNowPlaying` 把锁屏 `ElapsedPlaybackTime` 同步到新位置（之前 `seekSettled` 不产生任何副作用，锁屏仍按 seek 前旧位置外推）。③ UI 走查测试编译修正（`PlayerUITests.settle` 支持等待秒数，T114 卡片预览截图走查才能跑起来）。④ 老板确认：搜索「86 不存在的战区」Avid 两行与收藏 LilaS 两条均为歌手/演唱不同的两首歌，不是 bug；搜索去重与收藏去重不设改动。其它改动沿用 v2.5.26。 |
| 测试与闸 | 本地：gates **66/66**（33 闸 + 33 场考试，608.0s；G25 曾拦 Player 直接引用 `SearchServing` → 改 Domain 端口 `ArtistCoverServing` 后全绿）、`kb.py check` **61 张**（KB-0028 追加 T120、KB-0009 追加 T122）、pbxproj 153 对象通过。CI（head `7d007fbb` / 产品 `1df36063`）：verify-fast **53171831836 success**（logic **2019/0** = 2012 + T120 6 条 `ArtistCoverFallbackTests` + T122 1 条 `testSeekSettledPushesLockScreenProgress`；gates/adapters success）、fast-ipa **53171584569 success** → **r71**（`JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`，10,754,376 B，sha256 `3bdeb0572f7fe86c5d3f1edc9fa85d61fa35c08d0c79fabb248e789f77e4bfbf`，audit **17/17**）；ui-targeted 53171590617（scope `PlayerUITests SystemSurfaceUITests`，21 条：**19 passed / 2 failed**，2 条为慢 runner 分享面板等待超时）→ `fd456d6b` 按 KB-0057 放宽等待+一次重试 → 定向重跑 **53177096257 success（2/0）**；artifact `v3-ui-card-preview` 已取回（`t114-samples/simulator-r71/`，真实 App 渲染的新卡片缺封面样张）。 |
| 真机 / 未验 | **r71 真机已验**（老板 2027-01-02 09:48–09:49 发交付群手动录屏 + 锁屏截屏；核对记录 `evidence/v3-M8-25/device/r71-manual-verification.md`、关键帧 `device/r71-manual/`）：T120 多歌手弹层未收录行头像=专辑封面（不再灰字母 H）；T122 播放页 0:33 → 拖到 3:29 → 3:59 继续走，锁屏截屏显示 4:02 / -0:28；T114 带封面卡片（LilaS：封面 200pt 居中 + 黑胶 + 朱砂 JZ + 模糊底 + 网易云音乐徽标 + 霞鹜文楷 + 底部来源·JZ 音乐）与无封面占位（甲乙丙丁：深墨底 + 描边占位 + 音符）；T116「开启后台识别」+ 说明；T117《晴天》暂停 0:09 → 识曲 → 灵动岛/结果「播放」→ 回 App 0:11→0:15 前进；T118 关 Wi-Fi + 仅 Wi-Fi 下载开 + 蜂窝时分享《晴天》《Timber》《The Saltwater Room》《シグナル》四首已缓存/正在播放歌均成功；T105 更多菜单只有分享/心动模式多不感兴趣；T108 已下载《当你》《同桌的你》直接分享成功。未在本次录屏单独复测：T118 未缓存被拦（r47 截图 `device/r47-manual-share-wifionly-rejected-t284.png` + 单测 `testUncachedShareStillBlockedByWifiOnlyOnCellular`）、T120「已收录但档案缺图」分支、卡片发送（UI 用例 109 通过）、T107 聆听中切后台 / T109-T110 其它识曲动作（r47/r63/r65/r67 已验，本轮未改该路径）、T122 暂停态 seek / 锁屏拖动（同一 reducer 路径由单测覆盖，r71 验的是播放中拖动）。 |
| 交付 | GitHub Release **`v2.5.27`**（id `507147777`，2027-01-02，仅 `JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa` 一个资产，10,754,376 B / SHA-256 `3bdeb057…77e4bfbf`）+ `main` 分支更新（产品提交 `1df36063`，文档随后提交）；证据 `evidence/v3-M8-25/`。Android 与 Windows 不发布。 |

### v2.5.26 / 33 · M8-25 收尾：分享卡片重设计（黑胶 + 霞鹜文楷）；识曲改灵动岛文案；识曲「播放」恢复播放；已缓存分享不再被仅 Wi-Fi 拦截（2027-01-01）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.26 / 33（最终包参数见 evidence/v3-M8-25/README.md；产品提交见交付记录） |
| 本版改动 | ① **分享卡片重设计（T114）**：按老板选型改成仿 App「最新单曲/我的歌单」卡片——封面缩到 200pt 居中、黑胶唱片从右侧滑出填空白（唱片纹 + 朱砂标签 JZ）；背景为封面模糊 + 深色压暗 + 暗角（随封面变化）；信息放大居中：来源徽标、歌名（霞鹜文楷 Medium，长歌名自动缩到两行）、歌手、专辑、朱砂短线；底部「来自… · JZ 音乐」居中；字体换成随包内置的霞鹜文楷 Medium（LXGW WenKai，SIL OFL 1.1，子集 9977 字 / 4.85MB，Info.plist UIAppFonts + pbxproj Resources）；缺封面走深墨底 + 占位封面；无链接/二维码/签名。② **识曲文案（T116）**：听歌识曲小卡不做、用灵动岛代替；识曲页开关「开启后台识别小卡」→「开启后台识别」、说明同步；锁屏由系统随实时活动自动呈现、不作交付目标。③ **识曲「播放」恢复（T117）**：结果页/灵动岛的「播放」在当前曲已加载且暂停时，先建队列再补 `.command(.play)` 恢复播放（`QueueStarting.playAndStart`）；列表再点当前曲仍只换队列不重新加载（T32）。④ **已缓存分享不被仅 Wi-Fi 拦（T118）**：仅 Wi-Fi 下载 + 蜂窝时先看本地/播放缓存（不触网）命中直接分享，确实需要联网取流才拦；`StreamServing.resolveLocalOrCached`。⑤ UI 测试慢 runner 五红修复：识曲 tick 1000/800→2000、分享等待 12→30s、歌词自动回位 demo 时长缝 `JZ_LYRIC_AUTO_RETURN_SECONDS`（只影响 demo，默认 4s 不变）、隐藏 Tab AX 断言改底栏选中态。 |
| 测试与闸 | 本地：gates **66/66**（33 闸 + 33 场考试）、`kb.py check` **61 张**、pbxproj 检查通过。CI（head `d1186b79`）：verify-fast **53160881922 success**（attempt 2；logic **2012/0**，attempt 1 的曲风预取测试为偶发、与改动无关）、fast-ipa **53160891681 success** → **r70**（10,748,246 B，sha256 `6476a71ba98f665e41476a79ae8cb43dd8d8c3a184a5d501a497888743a5576e`，audit **17/17**，包内含 `LXGWWenKai-Medium.ttf` + UIAppFonts）、ui-targeted **53160886655 success**（scope 4 条：歌词回到当前 / 卡片发送 / 分享歌曲 / 更多菜单分享，**4 tests / 0 failures**）。 |
| 真机 / 未验 | r47（2.5.25 (32)）手动录屏已验证 T105/T106/T108/T109/T110/T115 等；**r70（2.5.26 (33)）待老板手动录屏验证**（手动测试单 `evidence/v3-M8-25/manual-test-r48.md`）：T114 卡片新样式/缺封面占位、T116 识曲开关新文案、T117 灵动岛/结果页「播放」暂停恢复、T118 仅 Wi-Fi 下载+蜂窝分享已缓存直接成功/未缓存仍拦；测试通过前不把 T114/T116/T117/T118 视为真机已验。其他未验项见证据 README。 |
| 交付 | GitHub Release 与 `main` 更新见 evidence/v3-M8-25/README.md；Android 与 Windows 不发布。 |

### v2.5.25 / 32 · M8-25：更多菜单只留分享；分享卡片与一键自动歌曲分享；听歌识曲单轮 + 后台小卡自动弹出（2026-12-31）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.25 / 32（最终包参数见 evidence/v3-M8-25/README.md；产品提交见本版交付记录） |
| 本版改动 | ① **播放页更多菜单（T105）**：右上角改为系统原生小菜单，只保留「分享」（心动模式额外保留「不感兴趣」）；下载/音源/查看歌手/重新解析走原有入口。② **分享（T106/T108）**：分享面板含纸色卡片与歌曲两种模式；卡片 1080×1440 竖版、封面为主视觉、每首底色随封面变化、无链接/二维码；歌曲只有一个「分享歌曲」按钮——已下载任意档直发且不删，未下载与播放同一取流口径（先到先用），当前播放缓存命中复制临时副本、不重新取流，临时文件写回封面/歌名/歌手/专辑后系统分享，分享完成/取消清理临时文件，用户下载与播放缓存不删不改写；缺封面明确提示。③ **听歌识曲（T107/T109/T110/T112/T113/T115）**：单轮识别（12/15/20 秒），没听出/失败停在当前态不自动续轮，重试必须手动；本轮进行中切 Tab/开播放页不停；小卡只在 App 非 active 时经系统实时活动出现（灵动岛/锁屏），回 App 结束；小卡按阶段给动作：识别中「取消识别/查看结果」、没听出/失败「重试/查看结果」、结果「播放/收藏(已收藏)/继续识别」；识曲页「开启后台识别小卡」开关（默认开、常显说明）；识别到歌曲时自动弹开灵动岛显示歌名（实时活动提醒）；小卡倒计时用系统计时文本、只在阶段变化刷新（不再每秒刷新闪动）；App 图标长按「听歌识曲」走 SceneDelegate 冷/热启动，直接落识曲页并开始；小卡「重试/继续识别」按 iOS 限制改为回 App 识曲页开始（iOS 不允许 App 被小卡唤醒后在后台从零启动录音，老板选定方案 A）。结果页收藏心形与「继续识别」。④ 实时活动多 App 排序用 `relevanceScore`（iOS 不提供踢掉别的 App 实时活动的 API）；分享/识曲相关结构约束写进 G28 与 KB-0057。 |
| 测试与闸 | 见 evidence/v3-M8-25/README.md（本地 Core/Domain、adapters、33 闸 + 33 场考试；CI verify-fast / fast-ipa / ui-targeted；KB 判定）。 |
| 真机 / 未验 | 见 evidence/v3-M8-25/device/ 与 README（r63/r64/r65 真机：后台单轮不续轮、小卡灵动岛动作、后台取消、快捷入口冷启动落识曲并开始等）；未验项如实列在证据 README。 |
| 交付 | GitHub Release 与 `main` 更新见 evidence/v3-M8-25/README.md；Android 与 Windows 不发布。 |

### v2.5.24 / 31 · M8-24：收藏页底部不再回弹抖动；纯音乐歌词空态去掉留言框图标，只保留文字（2026-12-31）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.24 / 31（**最终包 r44**：`JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa`，7446775 B，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`，包内核验 16/16，ipa #44 / run `52888089923`；产品提交 `7201877f`；已签名安装并完成真机验证） |
| 本版改动 | ① **收藏页底部抖动（T96）**：收藏只有 5 首（与视口几乎同高，r44 实测约 6pt 可滚）时，修复前上划/按住底部仍会触发回弹；头部收缩又把回弹位移当成滚动进度，头部高度与回弹偏移互相驱动，手指按住底部一直微抖。修法：滚动收缩的输入夹回可滚动行程（内容装得下恒为 0；可滚动时忽略上下回弹；`DownloadHeaderScrollPolicy.clampedOffset` + 共享观察器），真正装得下时不回弹（`.scrollBounceBehavior(.basedOnSize)`），本例约 6pt 可滚时由 `clampedOffset` 切断回弹→头部反馈；其他列表页长内容滚动行为不变。② **纯音乐歌词空态去图标（T97）**：纯音乐空态只保留文字「该歌曲为纯音乐，没有歌词」，去掉文字上方的留言框图标（仍不显示重试按钮）；普通无词/失败仍保留图标、原因与重试。 |
| 测试与闸 | 本地：Core/Domain **1,964 / 0**（基线 1,964，+2：滚动偏移回弹两端夹紧 / 内容装得下恒 0）；静态闸与考试 **66 / 66**（G36 新增收藏页 `basedOnSize`、观察器 `clampedOffset`、纯音乐空态 `showsIcon` 锚点 + 红例）；KB **52 张**（新增 KB-0052、追加 KB-0050）。CI（head `7201877f`）：verify-fast **#101 success**（run `52888089936`；gates 66/66、logic 1,964/0、adapters 53/0）；ipa **#44 success**（run `52888089923`）；ui-targeted **#97 success**（run `52889881395`，scope=FavoritesUITests PlayerUITests DiscoverUITests；25 tests / 0 failures）；推送触发的 ALL #96 已取消。 |
| 真机 / 未验 | **r44 已装**（`7201877f`，11:09:21，`evidence/v3-M8-24/device/install-r44.log`）。T96：收藏 5 首（约 6pt 可滚动）首划滚到底一次、头部轻收 3.3pt，此后稳定段 345 帧（frame 150..494）搜索框/第二行位移 0；底部再上划位移 0、下划正常回顶；下载页 681 首长列表头部收起/回顶回归正常。T97：纯音乐《溺火（纯音乐）》歌词页只有「该歌曲为纯音乐，没有歌词」、无留言框图标与重试；普通无词《甲乙丙丁（巡演现场）》仍保留留言框图标、「暂无歌词（词源没有收录）」与「重试」。未验：T78 的锁屏、来电/系统音频打断、耳机与蓝牙路由切换（缺少硬件条件，保留）；T96 收藏多到需要滚动时的收藏页未单独录屏（偏移夹紧由 Core 单测覆盖，共享观察器由下载页长列表回归验证）；T90 全库标签预取受 iTunes 429 停批限制；T91/T95 用户最初偶发首次加载失败未复现；T76 真实 34 首整批无损升级未在真机执行。 |
| 交付 | GitHub Release **`v2.5.24`**（仅 `JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa` 一个资产，大小与 SHA-256 已核对）+ `main` 分支更新（产品提交 `7201877f`，文档随后提交）；证据 `evidence/v3-M8-24/`。Android 与 Windows 不发布。 |

### v2.5.23 / 30 · M8-23：下载库无损升级；下载完成自动写入歌词与封面；歌词质量与时长校验；本地 FLAC 精确 seek；助眠钢琴曲；曲风标签与后台预取；播放模式记忆；解析失败自动重试（2026-12-30；最终包 r42 `JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.23 / 30（**最终包 r42**：`JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa`，7444408 B，sha256 `76a46bf0c4cb8031d951852a9e8ee5f9492c392ad889143e08c9102ba5d71157`，audit 16/16，ipa #42 / run `52802792995`；产品提交 `4aa997f3`；真机 r54 已验证同一产品代码（本包在此基础上含 T93–T95）） |
| 本版改动 | ① **下载库无损升级（T76）**：下载页更多菜单新增「无损升级 N 首」，`LosslessUpgradeEngine` 逐首复用唯一取流、身份闸、传输与验真链路；只有身份确认且验真通过的真无损才替换记录并删除原文件，拿不到无损或任何失败都保留原文件；仅 Wi-Fi，403/429/离线/用户停止中止整批。② **下载完成自动写回与缺失回填（T77/T79）**：`LocalLibrary+AutoFill` 与 `DownloadMetadataAutoFill` 在下载完成和启动时只补缺失的歌词、封面、歌手、专辑；歌词经过质量与时长闸，封面走 `CoverResolver` 与图片管线，文件写回走唯一 `TagWriteback`，保留手动写回入口。③ **歌词质量与时长闸、本地 FLAC 精确 seek（T78）**：`LyricsPolicy` 拒绝连续重复、密集重复和文本多样性不足的坏词，时长差超过 4s 判为不同版本直接拒绝，不再按比例拉伸；坏词不写回文件。本地 FLAC 播放改用 `AVAudioFile` + `AVAudioPlayerNode` 采样帧后端，AVPlayer 保留给在线流与 MP3/M4A。④ **助眠钢琴曲（T80）**：助眠新增钢琴分类，接入 5 个公开钢琴歌单，TTL 缓存与失败回退；支持「换一批」、列表循环、只预取当前与下一首、与白噪音叠加及共用音量、淡出、定时。⑤ **曲风标签（T81–T84、T88–T90）**：受控词表覆盖曲风、语种、年代等五类；来源为本地文件内嵌标签与 QQ 音乐、网易云音乐、酷狗、iTunes 公开字段；`GenreStore` 为唯一存储，`GenrePrefetchEngine` 负责后台串行预取（当前曲插队、播放解析空闲让路、403/429 停批）；标签只读，旧手动锁定记录在加载时迁移为自动；不足 5 个内容标签时用容器、码率、平台等真实技术信息补位；播放页标签居中。⑥ **播放模式与解析失败（T85、T87、T91）**：播放模式只认 `SettingsStore.playMode`，旧快照不再覆盖；用户点播与自动下一首在解析瞬态下自动重试 1 次（800ms，403/429/离线/取消/身份拒绝不重试）；修复 `DownloadEngine` 启动过程中并发读取返回空列表（KB-0049）。⑦ **列表随机与纯音乐歌词（T93/T94）**：歌曲列表的「随机」改为一次性打乱本次队列，不再把播放模式改成随机（默认或用户已选的模式保持不变，打开播放页看到的仍是原模式）；纯音乐通过标题/专辑的明确版本词或曲风标签「纯音乐」识别，歌词页显示「该歌曲为纯音乐，没有歌词」，不显示重试按钮；普通歌曲没有歌词时仍说明词源原因。⑧ **搜索去重保留最完整代表（T95）**：同一录音跨平台去重时，组内保留信息最完整的一条（可用封面 > 非空专辑 > 有时长 > 有歌手，同分保持排序在前），其余平台行仍进补源/封面回填池；排序继续对现场/演唱会/翻唱/live 等版本降权，原唱录音室版本优先。实测搜索「甲乙丙丁 王俊凯」：四平台首屏唯一王俊凯版本是酷狗 2026 巡演现场录音（M4A 98 kbps、无封面、无专辑），音质/封面/歌词缺失属源侧资源限制，已记录为潜在优化点。 |
| 测试与闸 | 本地：Core/Domain **1,962 / 0**（基线 1,962，较 v2.5.22 增加 116）、适配器 **53 / 0**（增加 13）、静态闸与考试 **66 / 66**、KB **51 张**。CI（head `4aa997f3`）：verify-fast **#100 success**（run `52802792957`；gates 66/66、logic 1,962/0、adapters 53/0）、**ipa #42 success**（run `52802792995`）。UI 回归沿用 head `2b1692aa` 的 ui-targeted **#91**（`PlayerUITests/testGenreChipAndSourceDetails` 1/0）与 **#92**（`testGenreChipAndSourceDetails` + `testEveryPanelOpens` 2/0）；T93/T94 另有真机 r40/r42 验证（收藏页点随机后播放页仍显示列表循环、Settings.play_mode=listLoop；纯音乐《溺火》歌词页显示「该歌曲为纯音乐，没有歌词」且无重试按钮；普通有词《晴天》正常显示 63 行 QQ 歌词；普通无词《甲乙丙丁（巡演现场）》显示「暂无歌词（词源没有收录）」与重试），T95 有真机 r54 取证与 r42 补证（清掉播放缓存后首次联网解析成功起播、后端 `qq.cyapi` 经补源取流；「晴天」跨平台代表行可点播；歌手页显示更多 20→40 及歌手大全翻页后新增行均有封面/专辑/时长/头像）；行数据对比（录制夹具与实时录制，按产品同一封面闸复算）旧/新代表 0 组变化，规则效果仅单测覆盖，如实记录。 |
| 真机 / 未验 | r38/r40：本地 FLAC seek 落点偏差 −0.16s / −0.02s，24bit/96k、后台、静音键、MP3、助眠定时淡出通过；r47–r49：曲风标签、播放模式记忆、助眠钢琴循环、技术标签补位、解析重试；r51：受控 2 条记录无损升级 1 首、保留 1 首并清理临时记录；r52：5 个钢琴歌单与「换一批」；r53：标签只读、旧手动记录迁移、8 次压力切歌；r54：后台标签预取、iTunes 429 停批、10 次压力切歌（11 次 resolve.ok、0 fail）。未验：T78 的锁屏、来电或系统音频打断、耳机与蓝牙路由切换（缺少硬件条件）；T90 全库标签预取未在单次内补完（429 停批后下次继续）；T91 用户最初报告的偶发加载失败未在 r52–r54/r42 复现，并发让路由单测覆盖；T76 真实 34 首整批升级未在真机执行；T95 用户最初首次加载失败未复现（r42 清掉播放缓存后首次联网解析直接成功）。 |
| 交付 | GitHub Release **`v2.5.23`**（仅 `JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa` 一个资产，大小与 SHA-256 已核对）+ `main` 分支更新（产品提交 `4aa997f3`，文档随后提交）；展示文档同步重写（README、docs/README、ARCHITECTURE、QUICKSTART、RELEASE、FAQ 与本条目）；证据 `evidence/v3-M8-23/final/`。Android 与 Windows 不发布。 |

### v2.5.22 / 29 · M8-22：下载选档查全所有可查音源（《别离开》酷我妖狐腿 `kuwo.yaohu` 真 FLAC）；全源连通性测试；下载专用时间档案；在线播放不变（2026-12-29；最终包 r38 `a71f071d`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.22 / 29（**最终包 r38**：`JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa`，6,993,174 B，sha256 `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e`，audit 16/16，ipa #38 / run `52470907540`；真机 2026-12-29 15:41:29 安装 r38，验证见 `evidence/v3-M8-22/device/`） |
| 反馈来源 | 老板 2026-12-29 14:26 原话：「下载无损没有成功，所以我让你先做一个连通性测试，看我们能拿到的全部音源是否有1首或者1首以上该首歌的无损版，核心是说当我们下载音乐时，对应音乐文件音质选项要按照所有的音乐来查找和下载……要和我们的音源对齐一致」；需求 `docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md` §8；计划 `docs/dev/v3-M8-22-plan.md`；分支 `fix/m811`，基线 `7ca7aa55`（v2.5.21 r34） |
| 本版改动 | ① **全源连通性测试**（`evidence/v3-M8-21/network/connectivity-2026-12-29-1426*.json/.log`）：4 平台搜索可达（酷我官方搜索无原唱），12 条取流腿里只有 `kuwo.yaohu` 返回真 FLAC（50,615,674 B / 1633 kbps / STREAMINFO 48kHz 24bit 2ch 248.768s / `vipmusic.level=lossless`）→ 有真无损，App 返回只有高品是 bug（漏源）；补测 `evidence/v3-M8-22/network/verify-kuwo-yaohu-https.json`：妖狐 API 3.49s、http→https 后 Range 206 成功 3.27s（https 可用）。② **漏源修复**：`StreamCapabilities.searchesByMetadata`（默认 false）+ `YaohuKuwoAdapter` true；`StreamEngine` 仅下载 upgrade 分支把 `targets + metadataSearchTargets(for:already:)` 送 `resolveRescue`（对搜索未覆盖且支持按歌名+歌手元数据找歌的平台，用同一录音身份、`platformID` 空种子补查；`TrackSeed.metadataSeed(on:)` 唯一工厂，守 G23）；在线播放不扫描（D-03）。③ **同链路三个可及性根因**：妖狐 API 3.49s 超播放单腿 3s/尝试 1.5s；https Range 3.27s 超嗅探 2s/1s；`songtitle` 是长展示串，过唯一 `IdentityEngine` 判 `.different`（`containmentMinLength=4`）→ 身份标题改取歌名 `name`。下载专用时间档案 `StreamTimingProfile.playback/.download`（单腿 5s / 尝试 4s / 嗅探 5s / 嗅探尝试 4s；`downloadResolve` 15s→25s）；`StreamAdapting.candidates` 接收引擎传的 `attemptBudget`，12 条腿经 `StreamAdapterSupport` 统一转发；在线播放预算/口径不变。④ 提交 `a62f3cab`（T74）→ `a71f071d`（G23 工厂修正）；版本 2.5.22 (29) |
| 闸/测试 | 本地：gates 66/66（`local/gates-a71f071d.log`，573.0s）、Core 1846/0（`local/core-tests-a71f071d.log`）、adapters 40/0、`kb.py check` 38 张；G36 T74 锚点 + 红例（补查/能力/metadataSeed/身份字段/下载时间档案/attemptBudget/25s）。CI（head `a71f071d`）：**verify-fast #78**（run `52470907495`）success = gates 66/66 + logic `Executed 1846 tests, with 0 failures` + adapters 40/0 + A-1；**ipa #38**（run `52470907540`）success → r38（audit 16/16，`ci/logs-52470907540/`）；ui-targeted run `52481100298`（dispatch 精确子集 `DownloadsUITests PlayerUITests/testEveryPanelOpens`：16 tests / 0 failures / `TEST SUCCEEDED`；推送触发的 ALL run `52470907468` 已改派取消） |
| 真机 / 未验 | **r38 已装**（2.5.22/29 `a71f071d`，2026-12-29 15:41:29 `Installation succeed`，全能签）：播放页《别离开》→ 下载 → 选「无损」→「正在解析音源…」→ 已下载（无「只有高品」确认）；`Downloads.json` `quality=lossless`、`actualQualityRaw=lossless`、`backendName=kuwo.yaohu`、`containerRaw=flac`、`receivedBytes=50615674=expectedBytes=totalBytes`、`confirmedLower=false`；拉回文件 50,615,674 B、头 `664c6143`=`fLaC`、STREAMINFO 48kHz/24bit/2ch/11,940,887 samples=248.768s、sha256 `d4d94a37…`；诊断 `stream.resolved stage=rescue backend=kuwo.yaohu sourceDuration=248 kbps=1633 container=flac bytes=50615674`；下载 Tab 已完成 → 左滑删除测试条目，库 680 条全 localFile、无 `qq_002hwtIV2QWZNl`、设备文件已删；库计数口径见 `device/r38-flac-verify.txt`（680 localFile 前后不变；重装后原 1 条 playbackCache 记录因容器路径变化被 App 启动清理，缓存文件仍在）。未验：无损失败（所有源都无所选档）真机路径由单测覆盖；在线播放/弹窗/Tab 未重拍（UI 代码本轮未改，既有 r30/r32 证据 + 播放预算单测锁定）；UI 全量未跑（改派精确子集 16 条，见上） |
| KB | **KB-0037 追加 T74**（漏源：只补搜索命中平台；慢腿/嗅探预算超播放档案；`songtitle` 身份字段；修法、G36 锚点/红例、单测、证据路径）；`kb.py check` 38 张通过 |
| 交付 | 双裁判 PASS（功能 round3 `verdict-functional.json`、证据对账 round2 `verdict-evidence.json`；历史 round1/round2 FAIL 已修并归档为 `-round1`/`-round2`）；docs/evidence `ed50161c` → `4f516d26` → `f3dbd52c` → `16494083` → `2b6b3afd` → `877efb11` → 终态回填提交 push main；GitHub Release **`v2.5.22`**（id `502140259`，仅 r38 IPA）+ About；飞书群最终包消息 `om_x100b7c03b17e2cb4b309486c68ca7d6`、`lark_fetch_verified=true`；Android / Windows 不发布；r34/v2.5.21 不作为本轮最终包 |

### v2.5.21 / 28 · M8-21：下载弹窗第二版（0.45 半遮盖 + 全宽贴底不透明面板 + 三档分组列表）；下载选档无损（跨平台补源 + 不复用低档缓存 + 前 3 候选未达所选档继续验剩余 → 《别离开》网易 gdstudio 真 FLAC）；下载 Tab 只展示真正开始下载（2026-12-29；最终包 r34 `4ce077c8`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.21 / 28（**最终包 r34**：`JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`，6,983,910 B，sha256 `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3`，main binary 23,145,488 B `1153eddc05ad6be5c5d408973677924415f8d823f569913ddd8ddaecac3289ff`，audit 16/16，ipa #34 / run `52457218287`；真机安装 r30 + r32 + r34，验证见 `evidence/v3-M8-21/device/`） |
| 反馈来源 | 老板 2026-12-29 10:17 原话（群录屏 `12-29_100003_2197953687.mov.mov`）：「下载的功能和UI还有些需要优化 1. 在播放页点击下载弹出来的UI小弹窗太丑了……2. 录屏中正在播放的歌曲你核对一下是否真的没有无损……如果但凡能举出一个反例……就算我们的音乐软件的bug，需要修，这是一类问题 3. 当歌曲还没有下载的时候下载tab下载进行中就出现了这首歌，我的要求是还没有真正下载的时候不要在下载tab展现，只有开始下载过程中或者下载完成了才可以展现」；11:2x 追加：弹窗「像多歌手选择一样的，半遮盖，然后底部严丝合缝的，面板本身是不透明的」，三档按钮「重新设计重新排版」。需求 `docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md`（R1–R3）；计划 `docs/dev/v3-M8-21-plan.md`；分支 `fix/m811`，基线 `10c66fcb`（v2.5.20 r36） |
| 本版改动 | ① **T70 下载弹窗第二版**：`DownloadEntry` = `ZStack(alignment:.bottom)` + `Color.black.opacity(0.45)` 半遮盖（上方播放页可见但被压暗，点遮罩空白关闭，取代 v1「整屏不透明背板」）；`DownloadPanel` 仍全宽贴底、仅上圆角 `Radius.sheet`、填 `Palette.background`、`ignoresSafeArea(edges:.bottom)`（面板区域内不透明）；三档改为「选择音质」分组列表（`Palette.surface` 卡片 + 0.5pt 分隔线 + 每行 40pt 徽标 128K/320K/FLAC + 档位名 + 说明 + 下载箭头，保留 `sheet.download.tier.<raw>` 与关闭/取消/下拉把手/点遮罩关闭）。② **T68 下载无损取档（三个根因依次修复）**：`QualityPicker.satisfies`（选无损时 320k 严格低于真无损）；下载 `resolve(quality:)` 档位不足时走唯一 `SearchRescue` 跨平台补源（`resolveRescue` 并行 + `QualityPicker.best`；`TimeBudget.downloadResolve = 15s`、`downloadRescueSearch = 8s`）；低于所选档的本地/播放缓存不复用（r28 真机根因）；`resolveParallel` 新增 `requireSatisfying`——前 3 条候选未达所选档时继续验剩余候选（r30 真机根因：网易 4 条腿按完成顺序取前 3，gdstudio 真 FLAC 是第 4 条永不被验真），前 3 条已达所选档仍只验前 3（FR-SRC-007 口径不变），在线播放不传该开关（D-03 不变）。③ **T69 下载 Tab 展示口径**：`DownloadGroup.group(for:)` 仅 `downloading/verifying` → 进行中；`queued/resolving/awaitingConfirmation/cancelled` 不展示；`completed/failed` 保留；`DownloadListQuery.listed/hasListed/activeCount` 唯一口径，角标与空态复用；`DownloadStatus.isActive` 状态机语义不变。④ 版本 2.5.21 (24→28)；产品提交链 `cb23c00b`（T68/T69/v1 弹窗）→ `891a33f2`（弹窗 v2 + KB/证据）→ `78521f5e`（不复用低档缓存 + 补源搜索 8s）→ `e1241f1b`（前 3 候选未达所选档继续验剩余 + 测试基线 1841）→ `c2712b01`（Version.xcconfig 改回 LF + v3 出包工作流版本解析剥离 `\r`）→ `36b1613e`（F1 在线补源恢复首个成功即返回 + 版本 2.5.21 (28)；r33 ipa #33 未产包因 gates 的 G06：StreamEngine actor 超 400 行）→ `4ce077c8`（G06：补源解析拆到同文件 extension + F1 单测改确定性断言；最终包 r34）。⑤ **F1（功能裁判 round1 FAIL 修复）**：`StreamEngine.resolve` 第 5 步按 `upgradeForRequestedQuality` 分流——在线播放补源恢复旧口径（按 `SearchRescue` 候选顺序逐个 `resolveParallel`，首个成功立即 `resolved(stage:"rescue")` 返回，不等其余补源腿；D-03/R2.4）；下载选档仍并行解析全部补源候选并 `QualityPicker.best` 择优（`resolveRescue` 只给下载链，`requireSatisfying: true`）；新增单测 `testPlaybackRescueReturnsFirstSuccessWithoutWaitingForOtherAlternates` + G36 锚点/红例，基线 1841→1842 |
| 闸/测试 | 本地 gates：`evidence/v3-M8-21/local/gates-cb23c00b.log` = 33 闸 + 33 场考试 66/66（568.2s）；Core 1838/0（`local/core-tests-final-1838.log`，78521f5e 时点）；G36 T67/T68/T69 锚点 + 红例通过（`local/g36-gate.log`/`g36-exam.log`）；KB 38 张（`local/kb-check.log`）。最终 head `4ce077c8`：**verify-fast #75**（run `52457218435`）success = gates 66/66 + logic `Executed 1842 tests, with 0 failures` + adapters 39/0 + A-1 演练通过（`ci/verify-fast-r33-*.json`、`ci/logs-52457218435/`）；**ipa #34**（run `52457218287`）success → r34（`ci/ipa-r33-*.json`、`ci/logs-52457218287/`）；**ui-targeted run `52449424568`（#77）**（head `c2712b01`，UI 代码与 `4ce077c8` 相同——diff 仅 StreamEngine/测试/闸/Version）：`DownloadsUITests` 15 tests / 0 failures + `PlayerUITests/testEveryPanelOpens` passed，合计 16 条 `/ TEST SUCCEEDED`（`ci/ui-targeted-r32-*`、`ci/logs-52449424568/`；push 触发的 ALL run `52447296521`/`52455468631`/`52457218461` 已取消）。历史：r32 head `c2712b01` verify-fast #73（run `52447296548`，1841/0）success、ipa #32（run `52447296471`）success；r33 head `36b1613e` gates fail（G06 StreamEngine 419>400 行，run `52455468606`）、ipa run `52455468594` 未作为最终包 |
| 真机 / 未验 | **r30（2.5.21 (26) `78521f5e`，11:50:26 安装）**：下载弹窗 v2 半遮盖/贴底/不透明/三档分组列表 + 遮罩/关闭/下拉把手关闭（`r30-03/04/05/06/07`）；下载 Tab awaiting 不显示、无角标（`r30-13`：681 首、无进行中），继续下载后「进行中 + 角标 1」（`r30-19/20`），测试条目左滑删除（`r30-21/22`）；点无损仍弹「只有高品」→ `device-downloads-r30-after-lossless-tap.json` + `r30-12-diag-viewer.png`（stage=rescue backend=netease.player 320k）→ 定位候选截断根因。**r32（2.5.21 (27) `c2712b01`，12:25:13 安装）**：《别离开》选无损不再弹降档确认，约 16s 下载完成（`r32-02/03/04/05`）；`Downloads.json` `quality=lossless`、`actualQualityRaw=lossless`、`backendName=netease.gdstudio`、`containerRaw=flac`、`receivedBytes=86414121`（`device-downloads-r32-lossless-completed.json`）；拉回文件头 `66 4c 61 43` = `fLaC`、86,414,121 B、sha256 `ac05a3ac3419ab84fe2c052997da2ce8b18e67759e016f2cf84d42f97b5fede0`（`r32-flac-verify.txt`）；`r32-06-diag-viewer.png` `stream.resolved stage=rescue backend=netease.gdstudio kbps=2779 container=flac`；测试下载已清理回 681 条。**r34（2.5.21 (28) `4ce077c8`，13:39:41 安装）**：13:40–13:46 真机重验无损未达预期（弹「只有高品」、actual high/netease.player）——判定为**上游 gdstudio API 故障**：13:46 同参只读探针 gdstudio exact 返回 `HTTP Error 521`（12:19 时为 200/0.71s FLAC），同时 netease.player/oiapi 200；r34 对 r32 的 diff 只改在线补源分流（F1）与把 `resolveRescue` 移到同文件 extension（G06），下载选档路径与 r32 逐行等价；r30 A/C + r32 B 证据 + r34 上游 521 记录见 `device/README.md`、`device/r34-upstream-outage.txt`，测试记录已取消清理回 681 条 |
| KB | 新增 **KB-0037**（下载选档跨平台补源 + 缓存档位 + 前 3 候选截断）、**KB-0038**（下载 Tab 只展示真正开始下载）；更新 **KB-0026**（T67 第二次修订：0.45 半遮盖 + 面板不透明 + 三档分组列表，旧整屏不透明段落标 SUPERSEDED）、**KB-0024**（下载选档「前 3 条有成功但未达所选档」继续验剩余）、**KB-0017**（Version.xcconfig CRLF 同型第 2 次 → 工作流剥离 `\r`）；`kb.py check` 38 张通过 |
| 交付 | 双裁判 PASS（功能 round4 `verdict-functional.json`、证据 round2 `verdict-evidence.json`；历史 FAIL 均修并归档）；docs/evidence 首提交 `b682366a` push main；GitHub Release **`v2.5.21`**（id `501947023`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.21）仅 r34 IPA（6,983,910 B / sha256 `6fc55871…`）+ About 更新；飞书群消息 `om_x100b7c00a516c4a4dc255a9fb3d4483`、`lark_fetch_verified=true`；Android / Windows 不发布；r28–r33 未发群/未 Release |

### v2.5.20 / 23 · M8-20：下载页搜索对齐收藏页（点搜索保留头图/图标/按钮行、不再卡一下）；并交付 M8-19 全部内容（头部滚动收缩移植 + 收藏页 AX 修复 + 导入验证保持现状 B）；仓库展示重写 + 仅 iOS IPA 的 Release v2.5.20（2026-12-28；最终包 r36 `6f58b89c`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.20 / 23（**最终包 r36**：`JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`，6,960,575 B，sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`，main binary 23,070,256 B `a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2`，audit 16/16，fast-ipa #36 / run `52329205376`；已签名安装真机 2026-12-28 23:54:28；老板 21:30 选保持现状 B（导入不改）；发群 / GitHub Release 结果见 HANDOFF 与 `evidence/v3-M8-20/`） |
| 反馈来源（M8-20） | 老板 2026-12-28 23:34 原话：「我的收藏是很完美的！在图标进行缩放的时候无论我什么时候点击搜索都很顺畅，但是下载tab我在点击搜索的时候会给我卡一下，且不会显示图标，我想要让下载tab在进行搜索操作的时候和在我的收藏tab进行搜索时变得一样，很顺畅，点击搜索后不用隐藏图标，直接搜即可」+ 群录屏 `tools/notify/inbox/12-28_233349_1125733595.mov.mov`（30.77s，收藏页搜索保持头部；下载页 t=25s 点搜索后只剩搜索框、t=27s 恢复）。需求 `docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4）、计划 `docs/dev/v3-M8-20-plan.md`；分支 `fix/m811`，基线 `1637fe5c`。M8-19 来源见 `docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md` |
| 本版改动 | ① **T60 搜索对齐收藏页**：删除 `DownloadsScreen` 的 `DownloadHeaderContainer` 里 `if !focus.wrappedValue { DownloadHeader; DownloadActionBar }`（旧 M8-7 #6“聚焦折叠页头”口径被体验推翻，SUPERSEDED）；头图卡（含图标）/操作行/搜索框始终渲染，焦点只保留 `.focused` / `.onSubmit` / 定位与离开清焦点；不再因焦点变化整块卸载头部（图标消失 + ~150pt 布局高度突变卡一下）。G36 R15/T60 锚点（禁 `focus.wrappedValue` / `if !focus`；必须始终有 DownloadHeader/DownloadActionBar/DownloadSearchRow(focus: focus)；保留 `.focused(focus)`）+ 2 条红例 + `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`。② **M8-19 T54**（承接）：`HeaderScrollCollapseState/Observer/HeaderCollapseTextBlock` 共享一套（240pt + ease-out + 每帧只重算头部），移植到酷我/网易热歌、最新单曲、B 站榜（只缩标题）、酷我/网易歌单详情、歌手页、已导入歌单详情、收藏页；两态 AX 只暴露激活层正式 id。③ **M8-19 R5 修复 `1637fe5c`**：收藏页紧凑态仍保留唯一 `screen.favorites`（展开层/紧凑层按 collapse 切换标识 + 容器 `.contain`），G36 锚点/红例（R15/T54 共 15 条）+ `FavoritesUITests.testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`。④ **M8-19 T55**：导入卡顿取证（19:15 录屏 + 设备 import.log；`asCopy:false` 外部文件 46s 无 callback → 取消；老板选 B，产品未改导入入口/选择器）。⑤ 版本 2.5.19 (22) → 2.5.20 (23)；产品提交链 `e9faaa70` → `1637fe5c` → `6f58b89c` |
| 闸/测试 | 本地 `run_all.py` **33 闸 + 33 场考试 66/66**（`evidence/v3-M8-20/local/gates-6f58b89c.log`，600.4s）；G36 gate + 考试通过（T60 锚点 + 2 红例）；KB 35 张通过。CI（head `6f58b89c`）：**verify-fast #68**（run `52329191330`）success = gates 66/66 + logic `Executed 1823 tests, with 0 failures` + adapters 39/0 + A-1 演练通过；**ui-targeted #64**（run `52329198664`，head `6f58b89c`，DownloadsUITests）failure = 15 tests/2 failures（旧搜索过滤用例在头部保留+键盘下等结果行被挤出可视区、新用例 AX scroll-to-visible 超时）→ 测试-only `cab98faf` 改坐标点搜索+收键盘后断言（产品未改）→ **ui-targeted #65** cancelled（runner 排队 15 分钟）、#66 我方取消（改增量）→ **ui-targeted #67**（run `52342436304`，head `cab98faf`，scope 2 方法）success = 2 tests/0 failures/TEST SUCCEEDED（#64 中仅有的 2 条失败用例适配后通过；其余 13 条已在 #64 通过 → DownloadsUITests 15/15）；**ui-targeted #63**（run `52322098722`，head 1637fe5c，FavoritesUITests）success = 4/0（含收藏页 AX 用例）；**fast-ipa #36**（run `52329205376`）success → r36。历史：#62（2 方法 2/0，6f5a9552）、#61 15/2、#60 32/1 为测试修复；#65/#66 logic cancelled（macOS runner，非代码）；#67（1637fe5c）被 #68 取代；#34 cancelled；#31/#59 编译失败已由 e9faaa70 修；fast-ipa #35（r35）/ #32（r32）仅候选 |
| 真机 / 未验 | **r36 已装**（2.5.20/23 `6f58b89c`，2026-12-28 23:54:28 `Installation succeed`，iPhone 15 / iOS 27.2.1，全能签签名）：下载页展开→点搜索键盘弹出后大标题/头图卡（含向下箭头图标）/播放全部/随机/定位全部保留（`r36-02`）；输入 `a` 后头部仍在且列表过滤（`r36-03`/`r36-04b`）；滚动中间态点搜索头部保持（`r36-05`→`r36-06`）；紧凑态点搜索紧凑头/小图标/按钮行仍在（`r36-07`→`r36-08`）；回顶恢复（`r36-09`）；收藏页对照（`r36-10/11`）；录屏 `r36-t60-downloads-search.mp4`（387 帧联系表）；库 680 首 / 45 小时 31 分 / 25 GB 完好。未验/风险：T60 搜索点击未做逐帧时延量测（三态截图 + 录屏 + UI #64 + 删条件卸载的结构根因）；r36 未重拍 M8-19 全部列表缩放截图（r32 截图同产品代码，仅收藏页 AX/下载页搜索焦点后续改动）；歌手页/已导入歌单/最新单曲未拍真机；每页未逐帧量测；iOS 17 无 onScrollGeometryChange 保持展开；导入 asCopy:true 等待仍在（老板选 B） |
| KB | 产品轮已更新既有卡 **KB-0034**（T60：搜索聚焦保留头部/根因/G36+UI 锚点；旧 M8-7 #6 口径 SUPERSEDED）、**KB-0035**（T60 注记）、**KB-0012**（删无证数字/“同秒”表述）；M8-19 产品轮更新 KB-0035/KB-0012；无新增卡；交付/仓库展示/发布收尾阶段未新增（纯文档/发布整理，复用既有卡）；`kb.py check` 35 张通过 |
| 交付 | GitHub main fast-forward `f0c4fb49 → 6d0679ac`（docs/evidence + 仓库展示重写：README/ARCHITECTURE/QUICKSTART/RELEASE/FAQ/docs/images/v3）；GitHub Release **`v2.5.20`**（id `501263904`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.20）只上传 r36 IPA（1 个资产 `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa` 6,960,575 B / sha256 `7daea03b…`）+ 更新 About；飞书群发 r36（message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，`lark_fetch_verified=True`）；r32/r35 未发群/未 Release；Android / Windows 不发布 |

### v2.5.19 / 22 · M8-19：T54 下载页头部滚动收缩移植到发现榜单/详情与收藏页（共享一套状态/观察器/文字块）；T55 导入卡顿真机验证 asCopy:false 外部文件失败（产品未改导入，老板选保持现状 B）（2026-12-28；最终包 r32 `e9faaa70`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.19 / 22（**最终包 r32**：`JZ-Music-v2.5.19-e9faaa7-r32-ios-unsigned.ipa`，6,958,857 B，sha256 `6410dbf09d0f72a9c28bc378de21be875c470af16810bec5a5ae0cc25fe9801b`，main binary 23,068,096 B `78bfb7fbdf79ca843acaca6e65dc51e8bb03c8fb2e28db737e9a04897a564c05`，audit 16/16，fast-ipa #32 / run `52292655187`；已签名安装真机；老板 2026-12-28 21:30 选保持现状 B（导入不改）；本轮按最终包 r32 交付（UI #62 精确子集 2/0；发群 / GitHub Release 结果见 HANDOFF 与 evidence/v3-M8-19）） |
| 反馈来源 | 老板 2026-12-28 19:15 发布群录屏（`om_x100b7c10038cc4a4c2534615a8c645f`，67s）+ 对话：「下载tab顶部图标丝滑变小非常完美！现在把这一套东西都给其他合适的歌曲列表都应用上，比如酷我热歌，网易热歌，BiliBili热歌榜单等等，你去自行找出来适合移植的都移植应用进去，移植完告诉我你移植了哪些模块」；「导入本地歌曲的时候如果全部选中仍旧有不可忽视的停顿……停在了选取文件路径中……有没有什么办法在打开后瞬间关掉，然后在app前端显示提示……或者有什么解决方法可以不用等这么长时间」。导入：老板要求先真机验证 asCopy:false 外部文件是否能秒回，达不到预期就停下商讨。需求 `docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`、计划 `docs/dev/v3-M8-19-plan.md`；分支 `fix/m811`，基线 `b0b786e0` |
| 本版改动（T54 只动 UI/闸，未动 Core/导入/播放/网络） | ① 共享一套：新增 `JZFeatures/Discover/Shared/HeaderScrollCollapse.swift`——`HeaderScrollCollapseState`（@Observable，`update(offset:)` 走既有 `DownloadHeaderScrollPolicy` 240pt+ease-out）、`HeaderScrollCollapseObserver`（iOS 18+ onScrollGeometryChange）、`HeaderCollapseTextBlock`（onGeometryChange 实测展开高度 → 紧凑高度连续插值 + 两态交叉淡变 + 非激活层 accessibilityHidden）；`DownloadsScreen` 改用共享类型（布局/行为不变）。② 发现列表骨架：`DiscoverListScaffold` 的 `hero` 改为 `@escaping (CGFloat) -> Hero` builder，骨架持 `@State headerScroll`、列表挂共享 observer、`CollapsingHero` 是唯一读 collapse 的头部子视图；播放全部/随机/定位/搜索/计数保持固定。③ 移植页：**酷我热歌榜、网易热歌榜**（`DiscoverListTitleHeader` 展开两行→紧凑单行）、**Bilibili 全站音乐榜**（只缩标题；热歌/二创 tabs 与期数 pill 固定可点）、**最新单曲**（标题）、**酷我歌单/网易歌单详情**（`PlaylistDetailHero` 封面 112→28 + 文字两态）、**歌手页**（`ArtistDetailHero` 圆头像 88→28 + 文字两态）、**已导入歌单详情**（`ImportedPlaylistHero` 封面 96→28）、**收藏页**（`FavoritesHeaderContainer`/`FavoritesBanner`：大标题按行高压缩淡出 + 心形头图 96→28 + 紧凑「我喜欢的音乐 · N 首 · 收藏即得」；胶囊按钮行/搜索框固定）。未移植：发现首页、歌单广场/歌手大全（网格）、搜索页、最近播放（单行头）。④ 两态 AX 唯一（`collapse < 0.5` 展开层正式 id、另一层 `.expanded`/`.compact` 后缀；`>= 0.5` 反之）；`1637fe5c` 修收藏页紧凑态仍保留唯一 `screen.favorites`。⑤ 闸/考试：G36 T52 改共享状态/observer 锚点（禁 `DownloadHeaderScrollState`/`DownloadsScrollCollapseObserver`）；新增 T54 锚点（共享文字块/骨架只驱动 hero/标题与 3 个 hero/各 screen 传 collapse/收藏页容器）+ 15 条 R15/T54 红例；UI `DiscoverUITests.testChartHeaderCollapsesWithScroll`（40pt 慢滚中间态→紧凑→回顶恢复）+ `FavoritesUITests.testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`。⑥ 版本 2.5.19 (22)；提交 `78bd535d` + 编译修复 `e9faaa70`（FavoritesScreen:257 ambiguous font → 改同下载页的 `titleScale/titleOpacity` 计算属性）+ R5 AX 修复 `1637fe5c` |
| T55 导入卡顿（**产品未改，仅验证**） | 19:15 录屏 + 设备 `import.log`：`11:14:08Z presented → 11:14:18Z callback 690`（10s；视频 t=14 全选点打开、t=17 选择器下滑、t=18 取回 47/690 → 点打开到回调约 4s）、`11:14:36Z presented → 11:14:46Z callback 690`（t=44 仍停选择器、t=46 下滑、t=47 取回 68/690 → 约 6s）；回调后 App acquire 2–3s + import 15–18s（App 已有进度）。根因 = 系统 `asCopy:true` 先复制/克隆 690 个文件进 Inbox（无回调/无进度）才 `didPick`；App 拿不到「已点打开」信号、无法提前关选择器/在其上显示进度；选的是 App 自己 `JZ音乐/Download_backup`（本可直读）。真机验证 asCopy:false（diag 分支 `diag/asCopy-inplace` `5f535d15`，2.5.20/23，fast-ipa #33 success，r33 IPA 6,958,794 B）：放一首库内已有 mp3（3.6MB）到另一 App「蛋蛋不语」Documents（`jz-probe-song.mp3`，Files 可见）——**r32 asCopy:true 基线**：外部文件 `picker.callback 1` → `acquire.ok` → 「跳过重复 1 首」，records 680 不变（`import-log-tail.txt`：presented 12:21:42Z → callback 12:24:37Z；点击“打开”的时刻未留档，不称“同秒”）；**r33 asCopy:false**：`13:09:07Z presented asCopy=false` → 打开（约 13:10:50Z）后 **46 秒无 callback**、选择器停在原地 → 下滑取消 `13:11:36Z dismissed/cancelled` → 导入页「已取消选择，未导入任何文件。」。结论：**asCopy:false 本机对 App 外文件同样不回调，不是可用路径**；产品分支未改选择器参数；外部测试文件已执行删除（清理输出未在证据包留档）、r32 已装回。**老板 2026-12-28 21:30 定：保持现状 B**（A 不落码、导入入口/选择器不改；LocalSend 等外部文件照旧走系统选择器）。同轮授权删除手机下载备份 `Documents/Download_backup`：`delete-backup.log` 记录删前 backup present、Download/Music 680 个文件、`Data/Downloads.json` 680 条且 localPath 前缀全部为 `Download/Music/` → `rm` 成功 → 删后 backup absent、Music 680、records 680、Download 目录仍 Music/Cover/Lyrics；备份原始文件数/大小未在本证据包留档（不引用未证数字）；`Downloads-after-delete.json` payload 680 条（`evidence/v3-M8-19/device/`） |
| 闸/测试 | G36 gate + 考试本地全过（含 T52 共享化改写与 15 条 R15/T54 红例）；本地 `run_all.py` 在 fix/m811 上仅 G23 因变量名 `resolvedExpandedHeight` 误伤 → 改名 `expandedBlockHeight` 后 G23 通过；CI（head `e9faaa70`）**verify-fast #64**（run `52296952314`）success（gates/logic/adapters）、**fast-ipa #32**（run `52292655187`）success → r32；**ui-targeted #60**（run `52292667128`，scope Discover/Downloads/Favorites）= **32 tests / 1 failure**：Downloads 14/0、Favorites 3/0、Discover 15 条中仅新增 `testChartHeaderCollapsesWithScroll` line139 失败（40pt 慢拖在模拟器位移不足，搜索框上移 <5pt）→ 该用例首段慢拖 40→80pt（`734a7128`，只改 UITests）→ **ui-targeted #61**（run `52305338372`，整类 Discover）**15/2**（新增用例第二段位置阈值 20pt 等于实测上限 ~20pt；artist 搜索慢加载）→ 测试-only 修复 `6f5a9552`（等真实数据行、阈值 10pt、artist 先等歌手墙、UI runner 支持 Class/testMethod）→ **ui-targeted #62**（run `52314798763`，精确 2 个方法）**2/0 / TEST SUCCEEDED**；verify-fast #65（734a7128）logic job 因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；历史：verify-fast #62/#64 success、#63 logic cancelled；fast-ipa #31 / ui-targeted #59 编译失败 ambiguous font（e9faaa70 修） |
| 真机 / 未验 | **r32 已装**（2.5.19/22 `e9faaa70`，20:42:10 Installation succeed，iPhone 15 / iOS 27.2.1）：酷我热歌展开→40pt 中间态→紧凑「酷我热歌榜 · 共 100 首 · 酷我官方榜 · 每日更新」→回顶恢复（`device/r32-chart-*.png`）；B 站标题收缩 + tabs/期数 pill/操作/搜索保持（`device/r32-bili-*.png`）；酷我歌单封面 112→28 紧凑（`device/r32-playlist-*.png`）；收藏页大标题+96→28 心形+紧凑文字+按钮/搜索固定（`device/r32-favorites*.png`）；下载 tab 回归（`device/r32-downloads-*.png`）。未验/风险：ui-targeted 历史 #60 32/1、#61 15/2 均为测试断言/等待问题；测试-only 修复 `734a7128` + `6f5a9552` 后 #62 精确 2 条方法 2/0 通过（未重跑整类/全量）；歌手页/已导入歌单/最新单曲未拍真机（共享代码 + 闸 + UI 覆盖）；iOS 17 无 onScrollGeometryChange 保持展开；导入：老板已选保持现状 B（asCopy:true 系统复制等待仍在，asCopy:false 本机不可用，A 不落码）；下载备份 `Download_backup` 已按授权删除（原始备份文件数/大小未在证据包留档；正式库 680 首完好） |
| KB | 已更新 KB-0035（T54 共享化与覆盖范围）、KB-0012（T55 19:15 录屏/日志 + r33 asCopy:false 外部文件失败 + A/B 方向）；`kb.py check` 35 张通过 |

### v2.5.18 / 21 · M8-18：T52 下载页滚动收缩手感（240pt + ease-out + 每帧只重算头部）；T53 导入本地音乐即时反馈（等待/取消状态 + 两阶段连续进度）（2026-12-28；最终包 r30 `d597d183`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.18 / 21（**最终包 r30**：`JZ-Music-v2.5.18-d597d18-r30-ios-unsigned.ipa`，6,935,008 B，sha256 `9758cda4f97a3e631e586335f2c3c8c4e79dfdfe5b78d87a0f9ec6fabfc7146c`，main binary 22,970,128 B `644996a2a0f2f8514436b1e6afcf09b011bbec397dbb066cc45c09683d10b1d0`，audit 16/16，fast-ipa #30 / run `52274458670`；r29 候选因 macOS runner 15 分钟排队取消（无包）） |
| 反馈来源 | 老板 2026-12-28 17:19 对群里 17:17 的 91s 录屏（消息 `om_x100b7c16ddab14a0c4266149d324d54`）：「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」；「其次，针对导入本地音乐的功能，确实可以导入了，但是及时当文件量一多，及时反馈就差了一些，会让用户以为又失败了，卡住了，是否可以先及时反馈，优化一下用户体验」。已确认口径（ask_user_question 17:35，两问均选 A）：滚动 = 拉长行程 + 缓动 + 每帧只重算头部；导入 = 保留系统选择器单入口，补即时反馈 + 修恢复（不加 App 内导入入口、不改选择器参数/看门狗） |
| 根因 | 滚动不是“缺帧”：r28 的 `clamp(offset/120)` 线性 120pt 行程 + `@State headerCollapse` 每帧改整页 body（含 680 行 List 的 sections/ForEach）→ 真机同法录屏实测动态滚动时整屏只更新 **25/78 帧 ≈ 17.4Hz**（头图宽度仅 14 次变化/15 档），约 4–5 帧更新一次（掉帧实锤）；一次普通下滑 0.2–0.3s 就缩到底。导入不是引擎卡住：`asCopy:true` 选 690 首时系统整批复制、17:16:04 下滑取消留下 64 个半成品、17:16:07 再点 `picker.presented` 但 4s+ 不弹选择器（5s 看门狗未到），用户切桌面重开；App 侧缺口 = 取消后空白无提示、再点无等待态、进度首帧错阶段（先显示“正在导入 0/690”）且两阶段各走一遍 0→100% 像失败重来 |
| 本版改动 | ① **T52 滚动**：`DownloadHeaderScrollPolicy` 行程 120→240pt、加 `easeOut(t)=t*(2-t)`（起点跟手、终点柔和；仍无阈值/withAnimation/定时器）；`@Observable DownloadHeaderScrollState`（`collapse` 只读、`update(offset:)` 走唯一策略）+ `DownloadHeaderContainer` 只在那里读 `state.collapse`（大标题/头图卡片/胶囊行/搜索框/聚焦折叠）；`DownloadsScreen` body 不读 collapse、List 只调 `headerScroll.update(offset:)` → 逐帧只重算头部，680 行列表不再每帧重算；删除 `@State headerCollapse`/`updateHeaderCollapse`；② **T53 导入反馈**：`LocalLibraryModel` 暴露可观察 `isPicking`（点选择文件→回调/取消/失败全程）与 `pickerCancelled`（取消置真；下次选择/导入/重开导入页清除）；`ImportSheet` 等待态「正在等待系统选择文件…」+「文件多时要复制几十秒别下滑关闭」并禁用按钮（`import.picker.waiting`）、取消提示「已取消选择，未导入任何文件。」（`import.picker.cancelled`）、`fileHint` 补多文件等待提示；`beginImport`/`importFiles` 首帧 `.acquiring`（「正在取回 0/N」）；`ImportProgress.totalFraction` 两阶段合并（取回 0→50%、导入 50%→100%，不再归零）；`DocumentPickerLive` 参数/清理/呈现/5s 看门狗未动；③ **闸/测试**：G36 R15/T52/T53 锚点 + 13 条新红例（禁 `@State headerCollapse`/120pt/普通类丢 @Observable/不走状态对象/去 ease-out；禁缺 `isPicking`/`pickerCancelled`/等待/取消/`totalFraction`/回 `progress.fraction`/回 importing 首帧）；提交 `d597d183`，版本 2.5.18 (21) |
| 闸/测试 | 本地 gates **33+33=66/66**（`evidence/v3-M8-18/local/gates.log`，591.3s）、Core **1823/0**（`local/core-tests.log`；基线 1820→1823：ScrollPolicy +2、ImportProgress.totalFraction +1）、KB **35 张**（新增 KB-0035；KB-0034/KB-0012/KB-0026 追加）；CI verify-fast **#61**（run `52274448876`，head `d597d183`）success（gates/logic/adapters；#60 因 macOS runner 排队 15 分钟取消 logic → 重派成功）；ui-targeted **#58**（run `52271822954`，head `d597d183`，`DownloadsUITests` 14 条）= **14 tests / 0 failures / `TEST SUCCEEDED`**；fast-ipa **#30**（run `52274458670`，head `d597d183`）success → r30（#29 同因 cancelled）；r30 IPA audit 16/16 |
| 真机 / 未验 | **r30 已装**（2.5.18 (21) `d597d183`，2026-12-28 18:33:17 `Installation succeed`，iPhone 15 / iOS 27.2.1）：滚动同法对照（screen stream ~54fps + HID 慢滑 60 步/1.6s）：r28 基线动态窗口 25/78 帧有更新 **17.4Hz**、头图宽度 14 次变化/15 档 → r30 **56/74 帧 40.4Hz**、头图宽度 **42 次变化/43 档**（`device/scroll-before-after.json`、`scroll-r28-before/`、`scroll-r30-after/`），回顶恢复（`r30-scroll-99-after.png`；7.5s 捕获窗口只覆盖下拉收缩段约 0→0.78/列表约 127pt，240pt 行程由功能裁判按帧偏移复算吻合，回顶逐帧未在窗口内、终态+CI 覆盖）；导入：导入页新提示（`import-wait/02-import-sheet.png`）→ 点选择文件立刻等待态（`import-wait/selected/frame-0060/0080.png`）→ 取消显示「已取消选择，未导入任何文件。」（`04-cancelled-notice.png`）→ 再点成功再弹选择器（`05-picker-again.png`）→ Download_backup 选 6 首（`09-selected-6.png`）→ 点打开后等待态（`import-run/selected/frame-0080.png`）→「正在取回 0/6」（`frame-0086`）→「正在取回 2/6」（`frame-0091`）→「正在导入 3/6」进度条约 75%（`frame-0120`）→「跳过重复 6 首」（`frame-0123`、`10-result.png`）→ 关闭回下载页（`11-back-downloads.png`）；`import.log` 10:39:50 presented → 10:40:40 cancelled/outcome cancelled → 10:40:53 presented → 10:43:52 callback 6 → import.done imported=0 dup=6 fail=0（`import-log-verification.txt`）；容器 baseline vs after 一致（Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / records 680；import.log 9774→9799 行）。未验/风险：系统 `asCopy:true` 690 首整批复制等待/偶发不回调仍是 iOS 限制（本轮不选 690 首，未声称消除）；5s 看门狗失败路径真机未触发（等待态 + 既有实现 + G36 锚点覆盖）；取消后立刻重开仍可能遇到系统选择器不弹（5s 看门狗重试/失败提示，本轮未改选择器时序）；iOS 17 无 `onScrollGeometryChange` 保持展开；实测 40.4Hz 受 HID 输入 60 步/1.6s 限速；UI 只跑 targeted 14 条（未跑全量）；新歌首次入库未真机验（只导重复文件） |

### v2.5.17 / 20 · M8-17：T49 恢复「导入本地音乐页 → 选择文件」链路 + 去 App 内文件夹重复入口 + 下载页头部重排（收藏页同款胶囊按钮行 / 多选移右上 / 逐帧平滑收缩）（2026-12-28；最终包 r28 `286c2520`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.17 / 20（**最终包 r28**：`JZ-Music-v2.5.17-286c252-r28-ios-unsigned.ipa`，6,928,123 B，sha256 `a93147aa985e39e732718e539a511ba600027f70725950aa9ba7a78b5c946af7`，main binary 22,952,264 B `7c03d0d354405017eba2fc19c19944f9fc81bbd5d7becff3f25f2cc9929251d8`，audit 16/16，fast-ipa #28 / run `52252736412`；历史候选 r27 2.5.17 / 20 `4f4deee7`（T50/T51 首版；UI #56 因展开/紧凑两套文字重复暴露 AX 标识实红）、r25 2.5.16 / 19 `47f1c9a3`（阈值切换收缩 + 四等宽操作条，被老板否决）、r24 2.5.15 / 18 `262b01bc`、r23 2.5.14 / 17 `1787e66a` 均非最终包） |
| 反馈来源 | 老板 2026-12-28 对 r22（2.5.13 (16)）的六轮连续反馈：①「恢复下载tab之前新开一个UI然后点击选择文件，然后导入…三个点只留导入本地音乐，把从JZ音乐文件夹导入去掉，这是重复设计」；②「除了那三个点，定位、多选、搜索框都应该在我的下载那个图片的下面，而不是上面，参考我的收藏那个UI排版」；③「虽然已经放到了下面，但是排版太丑了…把搜索框以上的部分全部重新编排」；④「带图标的一行占地面积太大了，滑动的时候搜索框以上（连带搜索框）不会自动缩小…从顶部向下滑动时自动缩小，但是还得显示，因为还需要正常操作这些按钮」；⑤「超过一定程度直接变没了，而不是每一帧滑动，逐渐变小，直到小到一定程度再变没…是否理解我的意思」（确认口径：只缩「下载」大标题 + 我的下载头图卡片；终态保留单行摘要条 + 操作行 + 搜索框）；⑥「我不喜欢你设计的那4个按钮的重新排版，你可以参考我的收藏，把播放全部、随机、定位做的和我的收藏一样，多选放到右上角和三个点保持在同一行」；需求 `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`；计划 `docs/dev/v3-M8-17-plan.md`（T49a–g / T50a–f）；分支 `fix/m811`，基线 `d08d614a` |
| 本版改动 | ① **导入单入口（T49）**：下载页三点菜单（未选中只剩「导入本地音乐」，选中时保留「写回所选」）/空态 CTA 只置 `showsImport = true` → 先开 `ImportSheet`（关闭 + 「选择文件导入」+「选择文件」）→ 页内点「选择文件」才 `pickAndBeginImport()` 弹系统多选选择器（`[.audio,.item]`+`asCopy:true`+多选不变）→ 同页进度/结果，取消留在导入页；删除 `AppFolderImportSheet.swift`、菜单第二项、空态第二按钮、`LocalLibraryModel.folderCandidates*`、`LocalLibraryServing.appFolderCandidates`、`LocalImportCopy.appFolder*` 与 T48 两条 Core 断言；保留 `DocumentPickerLive`/`ImportEngine`/`LocalDedupe`/`IdentityEngine` 与选中写回；② **下载页头部重排（T51 终版）**：导航栏左上三点 + 右上「多选/完成」同一行；展开态 =「下载」标题 → `DownloadHeader` surface 头图卡片（80 渐变头图 + 我的下载 + 摘要）→ 收藏页同款胶囊行（`HStack(spacing: Spacing.s)`：播放全部/随机靠左、`Spacer`、定位靠右；caption 字 + surface + `Capsule()` + 横 12/纵 8 内边距，与 `FavoritesScreen.headerButton` 一致）→ 44pt 搜索框 → 列表；删除四等宽统一操作条；编辑态右上「多选」→「完成」强调色并保留底栏全选/删除/进度；③ **逐帧平滑收缩（T50）**：新增唯一策略 `JZCore/Policies/DownloadHeaderScrollPolicy.swift`（`progress(offset)=clamp(offset/120,0,1)`、`lerp`、`smoothstep`）；`onScrollGeometryChange` 每帧驱动 `headerCollapse`（删除 `headerCollapsed` 布尔与 36/8 阈值/withAnimation）；大标题按 `@ScaledMetric(.largeTitle)` 行高×(1−collapse) 连续压缩 frame + `scaleEffect(1−collapse, anchor: .bottomLeading)` + 末段（0.7→1）淡出、到 1 移除；`DownloadHeader(model:collapse:)` 连续 morph（头图 80→28、圆角/内边距 12→0、大图标随边长缩放末段交叉淡成紧凑箭头、卡片背景/描边末段溶解、展开两行 overlay 叠放与紧凑单行交叉淡变）；段距逐帧 lerp（m→s）；胶囊行与搜索框保持原大小可点可输入；iOS 17 无 API 保持展开；④ **AX 唯一标识修复（286c2520，修 UI #56 实红）**：两套文字按 `collapse >= 0.5` 只让激活那份暴露 `screen.downloads`/`downloads.count`/`downloads.duration`/`downloads.size`，另一份带 `.expanded`/`.compact` 后缀；UI 断言 `screen.downloads`/`downloads.count` 在 AX 中各恰好 1 个；⑤ **闸/测试**：G36 R15/T50/T51 锚点 + 9 条新红例；`DownloadsUITests` 14 条（新布局：多选与三点同一行/三胶囊同排定位靠右；滚动：40pt 慢滚验证标题仍在且搜索框已上移→继续滚到紧凑条→按钮/搜索框可点→回顶恢复；AX 唯一性）；Core `DownloadHeaderScrollPolicyTests` 3 条（基线 1817→1820）；`tools/dev/run_ui_tests.sh` 新增「仅 XCUITest AX 动作层失败且无 XCTAssert」→环境失败自动重试一次 + selftest 9 例；⑥ 版本 `2.5.17` / `20` 且 `Version.xcconfig` 强制 LF（fast-ipa #26 因 CRLF 读版本带 `\r` 失败，修后 #27/#28 通过）；KB-0034 追加 T50/T51、KB-0015 追加 #53/#54 与 AX 分类修复 |
| 闸/测试 | 本地 gates **33 闸 + 33 考 66/66**（`evidence/v3-M8-17/local/gates-r28.log`）、Core **1820/0**（`local/core-tests-r27.log`；基线 1817→1820）、KB **34 张**；CI verify-fast **#59**（run `52252727570`，head `286c2520`）success（gates/logic/adapters）；ui-targeted **#57**（run `52252732077`，head `286c2520`，`DownloadsUITests` 14 条）= **14 tests / 0 failures / `TEST SUCCEEDED`**；fast-ipa **#28**（run `52252736412`，head `286c2520`）success；r28 audit **16/16**；历史/候选：verify #58 / fast-ipa #27（head 4f4deee7）success、UI #56（head 4f4deee7）failure=AX 重复标识（286c2520 修→#57 绿）、fast-ipa #26 failure=Version.xcconfig CRLF（4f4deee7 修）、ui #53/#54 failure=模拟器 AX 动作错误 `kAXErrorCannotComplete`（未到断言；run_ui_tests.sh 已补分类）、#55 被取消 |
| 真机 / 未验 | **r28 已装**（2.5.17 (20) `286c2520`，2026-12-28 16:10:45 `Installation succeed`，iPhone 15 / iOS 27.2.1）：展开 `device/r28-01-expanded.png`（三点左上 + 多选右上同行、头图卡片、胶囊行播放全部/随机靠左 + 定位靠右、搜索框）→ 慢滚中间态 `r28-02-header-mid.png`（头图卡片/头图/大标题变小）→ `r28-03-header-compact.png`（继续缩到很小）→ `r28-04-header-compact-clean.png`（大标题消失、并入单行摘要条，胶囊行/搜索框仍在）→ 回顶 `r28-06-scrollback-expanded.png`；收缩态点右上多选 `r28-05-compact-edit-topright.png`（「完成」高亮 + 底栏）；导入 `r28-07-menu.png` → `r28-08-import-sheet.png` → `r28-09/10-picker*.png` → `r28-11-import-result.png`（跳过重复 1 首；`r28-import-log-tail.txt` 08:14:14Z presented → 08:15:23Z callback → import.done imported=0 dup=1 fail=0）；取消 `r28-12-picker-cancel.png` → `r28-13-after-cancel.png` 回导入页无报错（`r28-cancel-log-tail.txt` = 08:16:07Z `picker.cancelled` / `picker.outcome cancelled` 两行，08:15:54Z presented 在其前、见 `r28-import-log-tail.txt` 尾与 `r28-after-container.json` 的 import.log.tail）；容器 `r28-after-container.json` 目录计数 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 与 baseline 一致、`Downloads.json.records` 680（baseline 对该文件仅记 `"parsed"`）（import.log 8293 → 8364 行仅本轮操作）；`r28-14-back-downloads.png` 关闭导入页回下载页。未验/风险：系统选择器 `asCopy:true` 选 App 内 690 首（27GB）仍可能长时间不回调（KB-0026，未验）；新歌首次入库真机未验（Core + 12-25 同引擎证据覆盖）；滚动收缩依赖 iOS 18+ `onScrollGeometryChange`（iOS 17 保持展开不崩溃）；真机未拍录屏，逐帧观感由 4 张不同滚动偏移截图 + UI 中间态断言覆盖 |

### v2.5.13 / 16 · M8-16：T48 恢复「从 JZ 音乐文件夹导入」（系统选择器 asCopy 选 App 内 690 首无回调/再点空白 sheet）（2026-12-28；最终包 r22 `cf0fecc4`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.13 / 16（**最终包 r22**：`JZ-Music-v2.5.13-cf0fecc-r22-ios-unsigned.ipa`，6,958,733 B，sha256 `128360d0efd100e6918bf5f42ed292c9bff279a965cb250d17640c702529b876`，main binary 23,097,024 B `f2dca9dea9d6aca4bcb03f14ba70e63ceb66b919adc9fc929f8bb1ea58411595`，audit 16/16，fast-ipa #22；候选 r21 `48b6f78e` 主二进制与 r22 逐字节相同） |
| 反馈来源 | 老板 2026-12-28 08:49 发布群录屏（57s，`om_x100b7c2f6efbf8b0dd22afb16af447a`）+ 口述：「还是没有反应且后续再次点击卡死了；目标：没有歌曲直接全部导入，有歌曲也正常显示导入，最后再去重」；老板拍板 **A（恢复旧版 App 内文件夹导入）**；需求 `docs/requirements/2026-12-28-手动导入App内文件夹.md`；任务台账 `docs/dev/v3-M8-16-plan.md` T48；分支 `fix/m811`，基线 `7c3e2b31` |
| 根因 | 系统选择器 `asCopy:true` 要把选中文件全部复制进 App 的 `tmp/<bundle>-Inbox` 后才回调；选 App 自己 Documents 的 `Download_backup` 690 个（27GB）等系统整批复制——`import.log` 三次 `picker.presented` 全以 `picker.dismissed`+`outcome cancelled` 结束（无 `picker.callback`，导入引擎未启动），取消后 Inbox 留 64→131 个半成品；再点 present 出空白 sheet（KB-0026 2026-12-28） |
| 本版改动 | ① 下载页三点菜单新增第二项「从 JZ 音乐文件夹导入」（`downloads.importAppFolder`）+ 空态第二按钮（`downloads.empty.importAppFolder`）；② 新 `AppFolderImportSheet`：只读 Domain 候选（`LocalLibraryServing.appFolderCandidates()` ← `ImportEngine.appFolderAudioFiles()`，扫描 App Documents 音频并排除已认领路径），列出未入库音频（688 首；不含 Download/Music 680、不含 2 个 .json），多选/全选/「全部导入 N 首」/「导入所选 N 首」；③ 导入走同一条引擎：`beginImport(urls)` → `ImportEngine.importFiles(urls)`（复制进 `Cache/ImportStaging` → 读标签 → `LocalDedupe` 身份去重 → 新的 `commitNew` 落库），不碰系统选择器/Inbox/源文件；④ 选择页 dismiss 后下载页 `onDismiss` 再 `beginImport` + 打开 `ImportSheet` 显示按首进度/报告（重复照常走完、最后统一去重）；⑤ 系统选择器入口不变（T36/T43），`ImportSheet` 仍只做系统选择器进度/结果 |
| 闸/测试 | 本地 WSL `verify.sh --gates-only` = 33 闸 + 33 场考试 66/66 绿（G33 R4 双入口口径反转 + 6 条红例；G36 TEST_NAMES 加 `testMoreMenuAppFolderImportOpensFolderSheet`）；CI verify-fast **#53**（`52205274328`，最终 HEAD `cf0fecc4`）success（gates / logic / adapters；Core 断言含新增 `testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd`、`testAppFolderImportWithEmptyLibraryImportsEveryCandidate`）；CI ui-targeted **#50**（`52205277293`，最终 HEAD，DownloadsUITests）**success**（`Executed 12 tests, with 0 failures`；`testMoreMenuAppFolderImportOpensFolderSheet` passed 84.848s；job 日志已归档 `evidence/v3-M8-16/ci/logs-*`）；CI fast-ipa **#22**（`52205280059`，最终 HEAD）success；历史 #52（verify-fast，`48b6f78e`）success / #21（fast-ipa，`48b6f78e`）success / #49 被 #50 concurrency 取消（非失败）；KB 33 张（KB-0026 追加根因+有效解法、KB-0012 口径变更） |
| 真机 / 未验 | **r21 已装**（2.5.13 (16) `48b6f78e`，09:41:05 Installation succeed，iPhone 15 / iOS 27.2.1；r21 与最终包 r22 主二进制逐字节相同，证据适用于 r22）：菜单第二项 → 页内「共 688 首」→「全部导入 688 首」→ 进度 160/688 → 618/688 → 「跳过重复 688 首」；全选 →「导入所选 688 首」→ 123/688 → 跳过重复 688；第一次 App 内导入完整 `import.log`（01:43:18–01:43:32Z）`import.picked total=688`/`acquire.done files=688 fail=0`/`import.done imported=0 dup=688 fail=0`，期间无 `picker.*`；第二次（全选→导入所选 688）完整日志未单独归档（设备 10:47 后断开），由 `container-state.json` 尾部（01:46:15Z/01:46:26Z）与截图 09/10/11 佐证；容器 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / Data/Downloads.json 680；系统选择器仍直达（01:42:12Z presented→cancelled）。空库 680 首新歌真机导入未复验（不能清老板 680 首库；逻辑断言 + 12-25 同引擎 680/8/2 证据覆盖）。证据 `evidence/v3-M8-16/` |

### v2.5.12 / 15 · M8-15：第四轮反馈（显示更多限流根因 / 弹层完全不透明 / 搜索缺封面 / 导入零延迟与备份音乐 / 双裁判）+ T46 下一首加载失败自动换源/离线恢复 + T47《星晴》缓存来源（2026-12-27；最终包 r27 `d36fd8bd`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.12 / 15（**最终包 r27**：`JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa`，6,910,588 B，sha256 `3f15a48aa09e47ed07d174024dccd361973bc7114596d24003fb9bf73b69e657`，main binary `c1494e324c7551d96410917411c2834cbe8230550ff409fe9324776005a064ab` 22,860,280 B，audit 16/16，CI IPA #27 / run `52123447270`；最终产品代码 `d36fd8bd`（相对 r26 `9d277a5e` 仅改播放/取流/缓存/网络状态链 + 测试基线：`PlaybackReducer`、`PlaybackEngine(+Remotes)`、`StreamEngine`、`SearchRescue`、`ResolvedAudio`、`StreamRejecting`、`MediaCacheSidecar`、`MediaCacheLive`、`NetworkStatusLive`、`AppContainer`、`StreamPolicies`、`Stream`、`Ports`）；历史候选——r26 `9d277a5e`（`JZ-Music-v2.5.12-9d277a5-r26-ios-unsigned.ipa`，6,876,351 B，sha256 `3513c44c334a5f07dbbd777c6570a748675c8bf5016a0c9bfdc2598994ad02e1`，audit 16/16，CI IPA #26 / run `52069092300`；T40–T43 功能 + 选择器呈现确认）、r24 `ae49521f`（`JZ-Music-v2.5.12-ae49521-r24-ios-unsigned.ipa`，6,872,504 B，sha256 `073537bbfd4a5025fec9604bb1b38adbb737caa19ae3dfbb1911bdcd773b05e8`，audit 16/16，CI IPA #24 / run `52057223145`；T40–T43 首次功能包与真机 T40–T43 证据来源）、r25 `765b1015`（6,876,279 B，sha256 `86b76e1daaf419728a43d9d97834327117f38abe0fb5a10c6405715ec6a1b692`，audit 16/16，CI IPA #25；过早用 presentingViewController 判挂上，真机复验失败，已撤销） |
| 反馈来源 | 老板 2026-12-27 11:07 的 4 项反馈 + 裁判 Agent 质疑（`docs/requirements/2026-12-27-第四轮反馈.md`；发布群 12-27 10:54 录屏 208s）+ 老板 2026-12-27 晚追加 T46（下一首偶发加载失败，不能要人工重试/刷新）、T47（《星晴》信息对但播到伴奏）；任务台账 `docs/dev/v3-M8-15-plan.md`（T40–T47）；分支 `fix/m811`，基线 `f92fe297` |
| 本版改动 | ① **T40** 显示更多：根因 = 酷我 `artistMusic` 按 IP 频率限流（429「超过阈值」；连点 8 页/10s 触发），T25/T34 的重试+10s 窗口属症状掩盖 → 唯一 `RequestPacingGate` 2s 节流排队（同端点串行）+ 默认 1 次瞬态重试 + 失败立即暴露（删 `ArtistMoreWindow`/`sleepForWindow`/`artistMoreRetries`）+ 每页按日缓存 + 诊断 `discover.artistSongs.ok/cache/fail`；G03 修复：`waitTurn() async throws`，适配器取消映射 `.cancelled`；② **T41** `floatingDarkSurface = Color.black`（0.97→完全不透明），全宽贴底/上圆角/遮罩关闭保持；③ **T42** `KuwoSearchParser` 解析 `web_albumpic_short` → `https://img2.kuwo.cn/star/albumcover/…`（夹具 9/20）+ `SearchCoverBackfill` 同结果跨源回填（复用 `CoverMatch`、零请求、不改 `DisplayedTrack`）+ `displayCoverURLs` 接搜索行；④ **T43** `DownloadMoreMenu` 应用内菜单替代 SwiftUI `Menu`、删 `waitForTransientOverlaysToDismiss`（1.5s 延迟根因）、present 前 `clearPickerInboxes` 清 `tmp/*-Inbox`/`Documents/Inbox` 同名残留（12-24 遗留 98 个导致不回调）、`present` 只调一次 + `TimeBudget.pickerPresentConfirmTimeout=5s` 确认看门狗（UI #44 暴露 1s 看门狗在慢模拟器过早判失败；r25 的过早 presentingViewController 判挂上已撤销）；⑤ **T44** 双裁判（`judge-v3.md` 证据对账 + 功能裁判 + `FUNCTIONAL_VERDICT` + M8-15 判决标准）、AGENTS §0-D（判据只从用户可观察结果/症状掩盖=FAIL/旧判据被推翻先改判据与闸/双裁判）、KB 更新 KB-0007/0024/0026/0030/0031、G37 锚点+红例；⑥ **T46** 下一首偶发加载失败：`PlaybackReducer.loadFailed`（已 resolved 的装载/播放/预取直载失败 → 拉黑失败 URL → 同 index 重新 resolve，同曲不换歌、≤3 条源；403/429/offline/cancelled 不换源）+ `StreamRejecting.setRejectedURLs` 把坏源唯一真源同步给 `StreamEngine`（`gatherCandidates` 过滤）+ `.prefetchFailed` 只重试瞬态 + `.load` generation 守卫 + `NetworkReachabilityObserving.offlineChanges`/`NWPathMonitor` → `.failed(.offline)` 网恢复自动 `command(.play)`（FR-SRC-008）+ 诊断 `playback.resolve/load.*`、`playback.failure … badSources=`、`playback.retry-on-network`、`stream.exclude-sources`；KB-0032；⑦ **T47**《星晴》播到伴奏：根因 = 跨平台补源取“搜索第一个过闸候选”（4:15.36 伴奏，时长差 4s 仍过 12s 闸）+ 播放缓存 sidecar 写目标身份（259.4s）自证固化 → `SearchRescue` 按真实时长差（再按身份证据/原顺序）排序 + `ResolvedAudio.sourceRecording/sourceTrack`（`StreamEngine` 写实际来源：本平台 / 补源 alternate）+ `MediaCacheLive.store` 写真实来源 + `backend` + `sourceTrackKey` + `MediaCacheSidecar.schemaVersion=2` 必填（旧无来源 sidecar 解码失败 → 不复用 `stream.cache-reject … reason=identity`）+ 成功诊断 `stream.resolved target/stage/backend/source/sourceDuration/kbps/container/bytes`；KB-0033；⑧ 闸/测试：G36 R15/T40–T43 锚点与红例、G03/G36/G01 修复、基线 Core 1806→1807→**1817**（T46/T47 新增 10 条：装载失败同曲换源/3 源上限/预取直载失败回退/离线网恢复自动续播/预取失败只重试瞬态/offline·403·429 不换源/补源时长排序/补源 audio 来源与缓存来源）、适配器 39 |
| 闸/测试 | 本地 verify.sh **判据全过**（33 闸 + 33 场考试 66/66、Core **1817/0**、适配器 **39/0**、KB **33 张**；`evidence/v3-M8-15/local/`）；CI verify-fast **#51** / run `52123440182`（head `d36fd8bd`，**最终**）**success**（gates 66/66、logic 1817/0、adapters 39/0）；历史 #48/#49/#50 success；UI targeted **#44** / run `52057219971`（head `ae49521f`，4 类 38 条）= **38 tests / 2 failures**（DownloadsUITests 两条导入用例失败——r24 的 1s `not-presented` 看门狗在慢模拟器过早判失败；其余 SearchFocus 5/0、SystemSurface 8/0、Discover 14/0 通过）→ r26 修复后 **UI #46** / run `52069087955`（head `9d277a5e`，scope `DownloadsUITests`）= **11/0 TEST SUCCEEDED**；r27 再跑 **UI #47** / run `52123444096`（head `d36fd8bd`，scope PlayerUITests SystemSurfaceUITests DownloadsUITests）= DownloadsUITests **11/0**；PlayerUITests 5/5、SystemSurfaceUITests 8/8 因模拟器 AX 查询超时（kAXErrorCannotComplete / Timed out while evaluating UI query，环境异常）失败 → 重跑 **UI #48** / run `52132216470`（scope PlayerUITests SystemSurfaceUITests），结果见 `evidence/v3-M8-15/ci/`；IPA **#24**/#25/#26/**#27** / run `52123447270`（r27 最终）success；r27 本地 audit **16/16**；独立双裁判见 `evidence/v3-M8-15/judge/` |
| 真机 / 未验 | **r27 已装**（2026-12-27 22:49:52 `Installation succeed`）：T47 放回旧错版缓存（`netease_186149.mp3` 4:15.36/128k Lavf + 旧 sidecar 259.4）→ 点《星晴》→ `stream.cache-reject reason=identity` → `stream.resolved stage=rescue backend=qq.luoyue sourceDuration=259`，播放页 -4:19、SourceSheet 后端 `qq.luoyue`/321kbps/9.9MB；新缓存 10,378,741 B/4:19.40/320k LAME、sidecar `schemaVersion:2`+`sourceTrackKey=qq_001Zi7Ly4ZtVQk`+`backend=qq.luoyue`；二次点播 `stream.cache` 命中；T46 飞行模式点未缓存《红模仿》→「网络不可用，等网恢复后重试」+重试按钮不自动跳歌 → 关飞行模式不点任何按钮自动 `playback.retry-on-network` 起播同一首（诊断 `diagnostics-r27-t46.json`）；T40 r27 分轮取证：r27-t40f 林俊杰 p2..p13 12 页全成功→249/1225（step-log `clearedCache=[]`，该轮未导出诊断）、另有 `r27-gate-00-bottom.png`（23:21:04）显示 304/1225 页面状态（不归因于 23:21:22 的 step-log 轮次）、r27-t40diag 清掉 16 个 `artist-1062-p2..p17` 缓存后 p2..p11 10 页全成功→211/1225 且 `diagnostics-r27-t40diag.json` 含 `ok artist=1062 page=1..11` 共 11 条、无 fail；r27 真机 2s 节流排队：清陈奕迅/周杰伦 p1 缓存后 陈奕迅→1.445s 后周杰伦，第二次 p1 落盘 0.840s（对照 0.369s），诊断 ok 15:48:44→15:48:46（2s 间隔）无 fail（`diagnostics-r27-gatepair.json`、`r27-gatepair3-step-log.json`）；T43 r26c 受控同名 Inbox 残留 20 个 → `picker.inbox-cleanup removed=20` → 全选 690 → `picker.callback 690` → `import.done imported=0 dup=688 fail=2`，容器 Music 680 / Downloads 680 / backup 690 / Inbox 0。**r26 真机**（14:42:55 安装）：T43 呈现确认复验（t3 13.085 完全展开、callback 1、dup=1）与 T40/T43 受控复验。**r24 真机**（12:46:00 安装；T41/T42 与 T40 首轮证据）：T40 林俊杰 20→39→59→77→91、陈奕迅 20→40、诊断 page=2..5 无 fail；T41 弹层纯黑；T42 搜「镇魂街」封面齐全；T43 全流程。未验/风险：T40 连点「显示更多」的自动滚动节奏受每页需再滚 1.7–1.8 屏限制约 2.6–3.4s/页（不声称 8 页/10 秒；2s 节流排队已用同闸两次真实 artistMusic 请求真机计时证明）；T46 装载失败（AVPlayer 抛错）无真机人工触发手段（单测覆盖），`resolve` 阶段 `.noSource` 仍停失败页；T47 元数据全对的伴奏无法识别（需内容指纹，未做）、SourceSheet 身份结论文案未改、旧 sidecar 全部失效；T43 呈现确认 5s 看门狗未触发；下载库现有 680 首为 T43 验证导入产物（`Download_backup` 源 690 未动）；旧线 `ios/` 冻结未动 |

### v2.5.11 / 14 · M8-14：4 项反馈（显示更多 10s 恢复窗口 / 歌手弹层贴底不透明 / 导入直达选择器 / 酷我多转义歌手 `/`）+ 知识库每轮判定门（2026-12-27；最终包 r22 `52782929`）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.11 / 14（**最终包 r22**：`JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`，6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，main binary `62aef03766ce4d81eaa6e8ed572d28a9b0a53f0114ba6cd85b96f7cf4a703b62` 22,691,352 B，audit 16/16，CI IPA #22 / run `52004058656`；最终产品代码 `52782929`（相对 r21 `93df9db9` 只把选择器等待常量 1500ms/30ms 移入 `TimeBudget` 以过 G01，行为不变）；历史候选——r21 `93df9db9`（CI IPA #21 / run `52002595309` success，UI #41 24/0，verify #45 因 G01 内联数字失败，未下载入 evidence）、r20 `JZ-Music-v2.5.11-382823a-r20-ios-unsigned.ipa`（6,833,966 B，sha256 `5538af25d12776a7a990145469138801a9c9e43188184465fb90a39aec05a2e0`，audit 16/16，CI IPA #20 / run `51996736006`；UI #40 24/2 失败并回退）、r19 `JZ-Music-v2.5.11-1e533cb-r19-ios-unsigned.ipa`（6,833,398 B，sha256 `51205e5de612117c08258c28dfb0768da255626065c3c5076f50cb814df81bee`，audit 16/16，CI IPA #19 / run `51988974920`；T34/T35/T37 真机证据来源）、r18 `JZ-Music-v2.5.11-ca6884f-r18-ios-unsigned.ipa`（6,830,312 B，sha256 `74bc6421034e6f46752f91114a2946258459a2ef7452b78999060fa4f395395f`，audit 16/16，CI IPA #18 / run `51986404711`），均**不是最终包**） |
| 反馈来源 | 老板 2026-12-27 对 r17（2.5.10 (13)）的 4 项反馈 + 知识库本体「每轮固定判定门」要求（`docs/requirements/2026-12-27-第三轮反馈与KB判定门.md`）；任务台账 `docs/dev/v3-M8-14-plan.md`（T34–T38）；分支 `fix/m811`，基线 `b8d1bc5a` |
| 本版改动 | ① **T34** 歌手页显示更多 10s 恢复窗口：`TimeBudget.artistMoreRequest=10s` / `artistMoreAttempt=3s` / backoff 300ms、`artistMorePolicy`（最多 3 次尝试：3s×3+2×300ms=9.6s<10s）；`ArtistDetailModel` 迁 JZDomain + 注入 `sleepForWindow` + `ArtistMoreWindow.remaining`，窗口内保持 `isLoadingMore` 不露 `moreFailure`、窗口走完仍失败才显示失败文案+重试，成功立即收尾；**403/429/cancelled 永不自动重试（429 只延迟 10s 显示失败，不重试）**；② **T35** 多歌手选择弹层全宽贴底（去左右 16/底部 24、`frame(maxWidth:.infinity)`、`UnevenRoundedRectangle` 顶部 24 圆角、`ignoresSafeArea(.bottom)`）+ `floatingDarkSurface` 0.86→0.97；③ **T36** 下载 Tab 菜单/空态「导入本地音乐」直接 `pickAndBeginImport()` 弹系统选择器；`ImportSheet` 删 autoPick/转场自动弹中间态，只在选中/失败后显示进度/结果；`DocumentPickerLive` 等系统选择器 dismiss 完成再 `.picked`（`dismissingPick` 防抢 cancelled）；**最终 r21/r22 修法：先等高于 `normal` 层的可见临时窗口退场（`TimeBudget.pickerOverlayDismissTimeout=1.5s`/`pickerOverlayDismissPoll=30ms`，无临时窗口零等待）再按原路径 present**（UI #39 暴露 SwiftUI Menu action 直接 present 会被菜单退场吞掉；r20 的 host/presentingViewController 重试方案把空态 CTA 弄失败且菜单用例丢失连接（UI #40 24/2），已回退），G36 R15/T36 最终锚点+红例，KB-0026 记最终修法与无效尝试；共用 `LocalLibraryModel`/唯一导入引擎；④ **T37** 酷我搜索歌手分隔符统一 `/`：`ArtistText.escapeCode` 消费任意层反斜杠+代理对（真实夹具 `林俊杰\\\\u0026周杰伦` → `林俊杰/周杰伦`，去掉 `\/`/V 形）；⑤ **T38** 知识库每轮固定判定门：AGENTS §0-C / KB README §0f / KB-0007 规则迭代 / HANDOFF 模板 §5b / G37 契约与红绿考试；KB 更新 KB-0007/0024/0026/0028/0029；⑥ 闸/测试：G36 R15（T34/T35/T36/T37 锚点+红例）、G37 每轮判定门锚点、测试基线 Core 1792→1797（适配器 37 不变） |
| 闸/测试 | 本地 Core **1797/0**（WSL Swift 6.0.3；`local/core-tests.log`）、适配器 **37/0**（`local/adapter-tests.log`）、**33 闸 + 33 考 66/66**（`local/local-gates.log`）、G36 考试全过（含临时窗口退场锚点/红例；`local/g36-exam.log`）、KB **29 张**（`local/kb-check.log`）；CI verify-fast **#42 / run `51986386484`**（head `ca6884fd` r18 候选）success：gates 66/66、logic 1795/0、adapters 37/0；#43 / run `51988955041`（head `1e533cbd` r19 候选）success（1797/0）；#44 / run `51996732046`（head `382823a1` r20）success；#45 / run `52002590796`（head `93df9db9` r21）**failure = G01 内联数字**；**#46 / run `52004055423`**（head `52782929` 最终 r22）success：gates 66/66、logic 1797/0、adapters 37/0；IPA **#18 / run `51986404711`**（r18）success、**#19 / run `51988974920`**（r19）success、**#20 / run `51996736006`**（r20）success、**#21 / run `52002595309`**（r21）success、**#22 / run `52004058656`**（r22 最终）success；UI targeted #39 / run `51988965470`（head `1e533cbd`）= 24 tests / 2 failures（历史：菜单入口选择器退场竞态 + SystemSurface 隐藏页 hitTest 偶发）；#40 / run `51996740227`（head `382823a1`）= 24 tests / 2 failures（r20 方案破坏空态 CTA + 菜单用例 Lost connection，已回退）；**#41 / run `52002600899`（head `93df9db9`）= 24 tests / 0 failures / `TEST SUCCEEDED`**；**UI targeted #42 / run `52008312892`**（head `52782929`，scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests，最终）= **24 tests / 0 failures / `TEST SUCCEEDED`**（`evidence/v3-M8-14/ci/ui-targeted-m814-final4-*`）；独立裁判第 2 轮 **PASS（0 MUST_FIX，2026-12-27T06:03:15+08:00；第 1 轮 FAIL 3 项文档事实错误已修，历史保留）**；最终判决 `evidence/v3-M8-14/judge/verdict.json`，轮次记录 `verdict-round1/2.json`、`judge-m8-14-round1/2.md` |
| 真机 / 未验 | **r22 已装**（2026-12-27 04:37:32 `Installation succeed`，全能签自动发现当前局域网）；r21/r20（03:34:52）/r19（02:37:50）/r18（02:21:16）为历史。r22 重验 T36：菜单/空态直达系统选择器（菜单路径先等临时窗口退场，最长 1.5s，实测约 2.0s 弹出）、取消回下载页、选 1 个不支持格式文件后选择器退场才出 ImportSheet 结果页（失败文案）、页内追加选择与关闭均正常；T34/T35/T37 复用 r19 真机证据（r19→r22 产品 diff 仅 `Time.swift` 常量与 `DocumentPickerLive.swift`）：T34 周杰伦歌手页成功 20→40 首、飞行模式受控离线 0.5s/8.6s 仅转圈、10.1s 才出现失败文案、关飞行模式点重试恢复（精确 10s 边界由模型单测钉死）；T35 播放页金志文/白雪 chooser 全宽贴底、仅顶部 24 圆角、0.97 不透明、背景控件不透、点遮罩关闭；T37 搜索「千里之外」酷我多歌手行单 `/`（刘嘉佳/梅小琴、雨宗林/杨蔓、周杰伦/费玉清/许…、宋祖英/周杰伦）；**下载库数据异常（先于本轮：r19/r20/r22 下载页 0 首/0 B，Music 空目录 mtime 01:19:58，Data/Downloads.json payload=[] born 01:19:58，Download_backup 690 个原始文件仍在，早于 r18/r19/r20/r22 安装与本会话；根因未定、未修复、未动用户数据）**；T36 真机未做真实音频成功导入（库空且不写用户数据；Core/UI 覆盖）；T37 历史缓存不回溯；旧线 `ios/` 冻结未动（详见 `evidence/v3-M8-14/README.md` §6 与 `device/container-state-2026-12-27.txt`） |

### v2.5.10 / 13 · M8-13：9 项反馈（显示更多重试/播放列表定位/歌手选择卡/全选底栏/歌手清洗/删除进度/导入直达/同曲复用/预取消费）+ 真机修正 r17（2026-12-26；最终 head `34071c72` 测试-only）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.10 / 13（最终包 r17：`JZ-Music-v2.5.10-1862f1b-r17-ios-unsigned.ipa`，6,827,424 B，sha256 `a0a3eac9433253b2ac8e2e8a73dfc7fa5e263e03152da7f0e483edf9b1e50518`，audit 16/16，CI IPA #17 / run `51962530683`；应用代码 `1862f1b6`（真机修正）+ `de729c31`（首个产品提交）；最终 head `34071c72` 为测试-only（应用二进制不变=r17，见真机修正）；中间候选 r16：`JZ-Music-v2.5.10-de729c3-r16-ios-unsigned.ipa`，6,819,404 B，sha256 `debbf90fdc1b15d9830aadc2e587b391cc4e0eb270371d169ab1857fa119a59b`，audit 16/16，CI IPA #16 / run `51959853536`） |
| 反馈来源 | 老板 2026-12-26 晚对 2.5.9 之后版本的 9 条反馈（`docs/requirements/2026-12-26-第二轮9项反馈.md`）；任务台账 `docs/dev/v3-M8-13-plan.md`（T25–T33）；分支 `fix/m811`，基线 `eac55b0a` |
| 本版改动 | ① T25 显示更多瞬态自动重试（`RetryPolicies.artistMoreRetries=2`，一次点击最多 3 次尝试、`artistMorePolicy` 6s×3/总预算 20s；**403/429/cancelled 永不重试**）；② T26 播放列表先定位后显现（`QueueSheet` `positioned`+`opacity 0`→`scrollTo` 居中→0.12s 显现）；③ T27 多歌手选择弹层按旧版还原（无标题头、`ArtistChooserMetrics` 76/4 行/16、挂 `player.artist.chooser.title`）；④ T28 全选移到底栏删除按钮左侧（toolbar 删除、`DownloadDeleteBar` 44pt 次级胶囊；`1862f1b6` 加 `lineLimit(1)+fixedSize` 防换行）；⑤ T29 新增唯一 `ArtistText` 清洗入口，四平台搜索/发现/歌单导入统一（`1862f1b6` 把数组清洗扩展到非 `&` 分隔符，保留 B 站逗号口径）；⑥ T30 确认即关 + 删除进度（`DownloadDeleteProgress`/`deleteProgress`/`isDeleting`）；⑦ T31 导入本地音乐直达系统文件选择器（`ImportSheet autoPick`/`pickFiles→FilePickOutcome`；取消回下载页）；⑧ T32 再点当前歌只换队列（`canAdoptQueue`/`.adoptQueue`，不重新 resolve/load）；⑨ T33 预取真正消费（`startWithPrefetchedAudio`/`shufflePrefetchPlan`/token，窗口 1...20s，shuffle 实际下一首，repeatAll 回绕）；⑩ 闸/测试/KB：G36 R4/R13/R14 与 G01/G06 契约、测试基线 1740→1792 / 31→37、KB 新增 KB-0027/0028/0029、更新 KB-0024/0026 |
| 真机修正 | r16（`de729c31`）真机暴露两处：T28「已选 680 首」时底栏「取消全选/删除所选」按钮换行；T29 QQ 搜索行仍 `周杰伦;费玉清` → `1862f1b6` 改 `DownloadSupportViews.swift`（`lineLimit(1)+fixedSize`、收窄内边距）与 `ArtistText.sanitizedArray`（非 `&` 分隔符拆分）；r17 复验 T28 单行（`27/28`）、T29 首行 `周杰伦/费玉清` 且重复 QQ 行归并消失（`29/30`）；r17 应用改动仅 `DownloadSupportViews` 文本不换行 + `ArtistText` 数组分隔符，均已真机复验。随后 test-only `34071c72`：仅改 `ios-v3/UITests/DownloadsUITests.swift`（两条导入用例改为只验证「直达系统选择器」；模拟器远程选择器「取消」回调不可观测；取消回页由真机 r16/r17 截图覆盖），应用二进制不变=r17；UI 证据：其余类跑在 `de729c31`（app 与 r16 同），`DownloadsUITests` 最终跑在 `34071c72`（app=r17） |
| 闸/测试 | 本地 Core **1792/0**（基线 1740→1792，WSL Swift 6.0.3，`local/core-tests.log`）、适配器 **37/0**（基线 31→37，1862f1b6 后重跑 `local/adapter-tests-final.log`）、**33 闸 + 33 考 66/66**（`local/local-gates.log`）、pbxproj 140 对象 3 target、旧线冻结、KB **29 张**（`local/kb-check.log`）；CI verify-fast #39 / run `51959847153`（head `de729c31`）success、#40 / run `51963524618`（head `1862f1b6`）success、#41 / run `51972241511`（head `34071c72` 测试-only，应用产品树与 1862f1b6 相同）success（三 job 全 success；gates 66/66、logic 1792/0、adapters 37/0；run # 以 run.json 为准）；IPA #16 / run `51959853536`（`de729c31`）success、IPA #17 / run `51962530683`（`1862f1b6`）success；UI targeted r16 范围 #36 / run `51959850157`（head `de729c31`，8 类 45 条）= **45 tests / 2 failures（43/45；其余 7 类全过；DownloadsUITests 9/11）**，2 失败均为 DownloadsUITests 两条导入用例测试脚本（模拟器远程取消回调不可观测；非产品断言），test-only `34071c72` 改为只验证直达系统选择器，取消回页由真机 r16/r17 截图覆盖（如实记 43/45，不写 45/0）；最终 UI #37 / run `51972235351`（head `34071c72`，scope DownloadsUITests，应用二进制=r17 1862f1b6）= **11 tests / 0 failures / TEST SUCCEEDED**（job 日志；run 成功不产 artifact）；独立裁判第二轮 PASS（0 MUST_FIX，0 非阻塞建议，2026-12-27T01:08:11+08:00）；第一轮 FAIL 4 项已闭合（历史记录保留）；最终判决见 `judge/verdict.json`（PASS，0 MUST_FIX） |
| 真机 / 未验 | r16 `de729c31`（22:30:53 安装 `Installation succeed`，全能签 `http://192.168.2.127:8080`）：T26 15/16、T27 12/13、T31 04/05/06、T32 17/18/19、T33 20/21/t33-contact（4:03→0:00 菊花→0:01 播放）；T28/T29 暴露后由 `1862f1b6` 修；r17 `1862f1b6`（22:53:52 安装成功）复验 T28 单行（27/28）、T29 首行 `周杰伦/费玉清` 且重复 QQ 行消失（29/30）；T25 显示更多真机失败=酷我 HTTP 429 `超过阈值`，按红线不自动重试，待老板决定是否放宽红线/改数据源/冷却策略（只读探测原始响应见 `device/kuwo-artist-music-429-probe.txt`）；T30 真机未实际删除 680 首用户下载（避免破坏用户数据，由 CI UI 用例覆盖：`testEditModeMultiDeleteNeedsConfirm` 在 r16 8 类 run 中通过，该 run 43/45 的 2 失败为导入测试脚本；模型进度逻辑（实现））；T33 预取消费后不再 resolve 但 AVPlayer 装载仍需 ~1s（非真 gapless）；T29 历史日缓存/已导入歌单旧 `//` 不回溯重写；T32 `openPlayer` 空歌词时仍可能重拉歌词（音频不重载）；旧线冻结未动；最终 UI #37 run `51972235351`（head `34071c72`，DownloadsUITests）11/0 TEST SUCCEEDED（详见 `evidence/v3-M8-13/README.md` §6） |

### v2.5.9 / 12 · M8-12：12 项真机反馈（下载页/播放列表/搜索/加载兜底与重试/网易歌单全量）（2026-12-26）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.9 / 12（最终包 r15：`JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`，6,797,131 B，sha256 `02906724b16babe115ffd6a58b5d4e2c9ec629cf58b3ec317efc85bdf4af1a37`，主二进制 `a196f5cc…` 22,565,496 B；应用代码 `82913a46`（含首个产品提交 `3d5cdc0d`）；CI IPA #15 / run `51912965485`；audit 16/16） |
| 反馈来源 | 老板 2026-12-26 对 2.5.8 (11) r13 的 12 条反馈（`docs/requirements/2026-12-26-最新包12项反馈.md`）；原话见 `session-648dda8c-336b-414f-8d88-438f8cc94283` / `session-fedbe2df-3b49-48de-af00-2b18e9b98506` |
| 本版改动 | ① 下载页点行立即打开播放页（`openPlayer()` 先于 `await starter.play`），亮带只出现一次；② 播放列表打开后等转场结束把当前曲滚到可视区居中（`ScrollViewReader` + `jzOnTransitionCompleted`）；③ 删除下载页按歌手筛选按钮/弹层（搜索框替代）；④ 播放页去掉进度条下「正在加载」小字（加载态只留播放键转圈）；⑤ 发现页点搜索框：新增 `JZUI/TransitionCompletion`（UIKit `transitionCoordinator`），等 push 转场结束再聚焦键盘 + 0.45s 兜底；⑥ 新增唯一共享 `RetryPolicies`/`RetryRunner`（只重试瞬态 408/5xx/offline/timeout/decodeFailed/URLSession 瞬态码；**403/429/cancelled 永不重试**；最多 1 次 + 200ms 退避），接入 Discover/Search/Stream 四类请求；`SearchRescue` 合并 `outcome.alternates` 并受 deadline 约束；`StreamEngine` 前 3 条全败后兜底验剩余候选、补源候选改用总 deadline；⑦ 网易歌单详情复用 `NeteasePlaylistRemote`（v6→v3 + `trackIds` 每 200 批补 `api/song/detail`），发现页 limit 提到 `ImportPolicies.maxSongs=1000`（酷我仍 100），Demo 120/120；⑧ 搜索 综合/歌名/歌手/专辑 改统一圆角容器内 4 段等宽分段条（朱砂选中胶囊 + onAccent 字 + 44pt 命中，保留 `search.scope.<raw>`）；⑨ 下载页删左侧导入按钮与三点菜单的存储自检/补全进度（保留 `downloads.import` 与写回所选）；⑩ 下载页体积按 1024 进制最大适用单位（`ByteText.text`：1MB→1.0 MB、1500MB→1.5 GB、25823MB→25 GB、0→0 B）；⑪ 下载页去掉保存位置/路径展示（设置页与下载面板保留 `DownloadSaveLocationSheet`/`DownloadBreadcrumb`）；⑫ 闸/测试：G33 移除下载头路径要求、G36 R11 改写为禁止恢复下载页旧入口 + 新增 R13（T13/T14/T16/T17/T20/T21/T23/T18/T19 契约与红例）；适配器 runner 复制全部 `JZNetworkTests/*.swift`；KB 新增 KB-0023/0024/0025、更新 KB-0005。 |
| 闸/测试 | 本地：33 闸 + 33 考 66/66（355.1s）、Core 1740/0（基线 1723→1740）、适配器 31/0（基线 14→31）+ 假绿自检、pbxproj + 旧线冻结通过；KB 26 张（新增 KB-0023/0024/0025/0026，更新 KB-0005/0007）；CI verify-fast #37（run `51913512349`，head `35d0eb33` docs-only，产品树与 `82913a46` 相同）success：gates 33+33、logic 1740/0、adapters 31/0（历史 #36 因 KB-0026 文件漏提交 G37 红，已由 #37 替代）；UI targeted #35（run `51921501732`，head `3840db66`，6 类 47 条）= **47 tests / 0 failures / `TEST SUCCEEDED`**（历史 #34 run `51912959324` 45/2，两处测试脚本问题已由 test-only `3840db66` 修复，app 二进制不变）；历史 #35/#14（head `3d5cdc0d`）绿；独立裁判第五轮 **PASS（0 MUST_FIX，2026-12-26T18:15:00+08:00）**（R1–R4 FAIL 均为 docs/evidence 自洽项，已修；`judge/verdict.json`、`judge/judge-m8-12.md`） |
| 真机 / 未验 | r14（`3d5cdc0d`）已装真机并定向复验 T13–T24：T13 点行 600ms 播放页已开、T14 第 25 首队列居中、T15 搜索「周杰伦」命中且无歌手筛选入口、T16 只播放键菊花无加载小字、T17 搜索自动聚焦 + T20 四段条、T18 搜《花海》起播、T19 歌手页「显示更多」无报错、T21 首次仍 10/20（旧缓存 v1）→ 下拉刷新 20/20、T22 菜单仅导入、T23「25 GB」、T24 设置页保存位置保留；**修复缓存键 v2 后 r15（`82913a46`）装真机复验 T21 首次即 20 首完整**（`evidence/v3-M8-12/device/r15/`）；未穷举项：T18 真机走搜索入口、大歌单 20s/2MB 限制、旧 v1 缓存文件残留不读（`evidence/v3-M8-12/README.md` §6） |

### v2.5.8 / 11 · M8-11：8 项反馈 + 2 条追加口径 + 知识库本体（2026-12-25/26）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.8 / 11（应用代码提交 `5c796aec` + 测试-only 提交 `2963792b`；最终 IPA r13：`JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`，6,819,235 B，sha256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`，主二进制 `39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`，与 r12 逐字节相同） |
| 反馈来源 | 老板 2026-12-25 20:47 左右对 2.5.7 (10) 的 8 项反馈（`docs/requirements/2026-12-25-最新包8项反馈.md`）+ 22:05 歌词白底追加 + 22:15 List 行亮带追加 + 23:31 知识库本体及跨会话导入；分支 `fix/m811`，基线 `32ca5b53` |
| 本版改动 | ① 点击扩散亮带只给歌曲行（所有歌曲列表统一 52%→100%，按真实时间逐帧驱动，List 行不再只闪一下；按钮/卡片/非歌曲行恢复缩放压暗）；② 下载歌手筛选预建索引 + 弹层视觉重做 + 普通按压；③ 下载页/最近播放补定位；④ 歌手大全搜索只留最佳分一组/短拉丁不子序列/不显示假 0 粉丝；⑤ 播放页歌手点开完整歌手页（单歌手静默解析直接弹出，多歌手旧式暗色选择卡，未收录回搜索）；⑥ 歌词自动跟随无白底、仅手动滑动时屏幕中央固定白底常显；⑦ 键盘外任意触摸（点按/滑动）收键盘；⑧ 发现页侧栏按钮独占一行、标题块另起一行；⑨ 知识库本体 `docs/knowledge/` + `kb.py`/`kb_lib.py` + G37（33 闸）+ KB-0001..KB-0022；⑩ 修复 r11 UI 失败：单歌手不再经透明解析弹层（KB-0022），G36 R4 收紧 + 多歌手已收录 UI 用例；⑪ 稳定编辑多选删除用例（T11，测试-only；app 二进制不变）。 |
| 修复轮 / 历史 | 中间 r8（`85f76164`）与 r11（`717d7b1e`）未交付：r11 UI targeted run `51798604949` 44/1（`testOpenArtistOpensArtistSongSheet`：透明解析弹层在展示动画中 dismiss，后续详情 sheet 被吞）→ `5c796aec` 结构修复（单歌手 `PlayerArtistResolver.resolve` 静默解析后直接弹详情 + 标识挪普通容器）；r12（`5c796aec`）的 UI targeted run `51810139959` 44/45（SystemSurface 3 条歌手用例全绿；唯一失败 `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm` 为慢 runner 测试时序：reveal 后滚动把行滚出可点区、点击落偏）→ 测试-only `2963792b`（逐行 reveal+tap、核对已选 2 首、可点不回顶；app 二进制与 r12 逐字节相同）重出 r13 → 最终 UI / IPA / 真机以 r13 为准。 |
| 闸/测试 | 本地 33 闸 + 33 考 66/66（334.9s）；Core 1723/0；适配器 14/0 + 假绿自检；verify-fast #33 / run `51823086164`（head `2963792b`：gates 33+33 含 G37、logic 1723/0（当时基线 1717）、adapters 14/0）+ #31 / run `51810880156`（文档 head `bd97e02c`：gates 33+33 含 G37）+ #34 / run `51836906660`（head `41ebe6cd`，tools-only 基线 bump：gates 33+33 含 G37、logic 1723/0（基线 1723）、adapters 14/0）；历史 #30（`5c796aec`）success、#32（`2963792b`）logic 一次 `HeartbeatEngineTests.testObservedFailedPhaseSetsNoticeAndReplans` 慢 runner 抖动（Core 未改，重跑 #33 通过）；UI targeted #32 / run `51822434810`（head `2963792b`，6 类 45 tests / 0 failures / `TEST SUCCEEDED`）；历史 UI run `51798604949`（r11）44/1、`51810139959`（r12）44/45 见 README §3；最终 IPA #13 / run `51822430889`（BUILD SUCCEEDED、artifact `17863506544`）；本地 audit 16/16；主二进制 `39acc759…`（22,746,536 B）= r12 ≠ r11 `a3dc5efa…`、r8 `9fa4d97e…`、M8-10 r7 `d68c3b52…`；独立裁判 PASS（0 MUST_FIX；2026-12-26T03:43:00+08:00；两轮 FAIL 均为证据/文档项，已闭合；见 `judge/verdict.json`） |
| 真机 / 未验 | 最终 2.5.8 (11) r13 已安装（全能签 `Installation succeed`，数据三次一致：total 2712 files / 54,518,880,827 B，Music 680 / Cover 680 / Lyrics 662 / backup 690 / records 680）；r13 真机复验 T5 更多→查看歌手（G.E.M.邓紫棋完整歌手页）+ 启动/标题；r12（同二进制）复验 T5 播放页歌手按钮 + 更多→查看歌手 + 多歌手选择卡→杨宗纬完整页、T1 收藏/下载逐帧、T8；r11 真机 T1–T8 其余项与最终 head UI 45 条覆盖；未穷举项 / 华晨宇歌手页服务端暂时无响应 / Heartbeat 抖动见 `evidence/v3-M8-11/README.md` §6（不得声称真机全量通过）。 |

### v2.5.7 / 10 · M8-10：15 项歌单/发现/歌手/搜索交互整改（2026-12-25）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.7 / 10（最终产品提交 `32ca5b53`；IPA r7：`JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`，6,808,516 B，sha256 `dd5e82459100c67b219eef58b537bd79b140ee3c09cf2cf1e3b58a5d8bf2537b`） |
| 反馈来源 | IPA 交付群 12-25 09:49 录屏（353s）+ 老板 15 条；分支 `v3/m5-library`，基线 `0a70771f` |
| 本版改动 | ① 全 App `.jzPress` 统一亮带 + `JZRowShell` 行亮带，按高度 Capsule/卡片圆角；② 歌单广场热门/最新改等宽分段+底板+matchedGeometry；③ 网易歌单 100/页、按 total 翻页、去重/进度/到底/重试，缓存 v2；④ 播放页点歌手先查歌手大全→底部歌曲弹层，多歌手 chooser，查不到回退搜索、防重入；⑤ 全局点键盘外收键盘且不吞触摸；⑥ 歌手大全模糊搜索（原文/繁简/全角/拼音/首字母/别名/子序列）；⑦ 队列整行亮带+动态音波/暂停符/Reduce Motion；⑧ 歌词当前行白底常显；⑨ 浅色纸底 `#F4EFE5`（启动图/LaunchPaper 同步）；⑩ 导入歌单从设置迁发现侧栏；⑪ 发现标题衬线「发现」+ DISCOVER eyebrow + 细线；⑫ 下载歌手筛选紧凑入口+可搜索底部弹层；⑬ 搜索重进清词；⑭ 搜索无初词自动聚焦键盘；⑮ 任务化 HANDOFF/skill §13.1。 |
| 修复轮 | 旧候选 2.5.7 (9) / r6 因 UI #20 失败作废：UI #20（43/56、4 failures，120 分钟超时取消）暴露两条 Discover“加载中保留旧卡”用例、Heartbeat reason 和 Recognize 倒计时首值。诊断确认：Discover 是 DEBUG 慢 lane 夹具 10s 在 Intel 点击前跑完（改为 60s 窗口，目标等待 90s，断言不变）；Heartbeat 在 `JZPressSurface` 亮带 overlay 从 `GeometryReader` 移出后通过；Recognize 是测试 tick 8s 被 XCUITest 开销跑穿（30s，产品倒计时/断言不变）。 |
| 闸/测试 | 本地 32 闸 + 32 考 64/64；Core 1717/0；适配器 14/0 + 假绿自检；verify-fast #25 / run 51758996305 success（gates/logic 1717/0/adapters 14/0）；UI targeted #25 / run 51758996249（ALL 56、56 tests / 0 failures / `TEST SUCCEEDED`）；最终 IPA #7 / run 51759029680（BUILD SUCCEEDED、artifact 17837883420）；本地 audit 16/16；主二进制 `d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32` 与旧 r6 `e48b8aca…` / M8-9 r5 `ded792d7…` 不同；独立裁判 PASS（0 MUST_FIX；上轮 2 项证据/文档 MUST_FIX 已独立复核闭合；最终包真机为定向验证，未穷举风险已单独登记） |
| 真机 / 未验 | 旧候选 2.5.7 (9) / r6 真机 T1–T14 证据只作历史。最终 2.5.7 (10)：已安装 2.5.7 (10)（全能签签名成功，`Installation succeed`）；T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14 最终包真机定向复核；T4 未重走（当前曲无 artistKeyword；旧 9 单歌手 + 最终 UI 56 覆盖）；数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 装前/装后/最终一致。未穷举项见 `evidence/v3-M8-10/README.md` §6 与 `device/` 说明；不得声称真机全量通过。 |

### v2.5.6 / 8 · M8-9：下载/导入交互收口 + 本地歌词接入（2026-12-25，补记）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.6 / 8（`992882c0`；IPA r5：`JZ-Music-v2.5.6-992882c-r5-ios-unsigned.ipa`，6,631,248 B，sha256 `727b2da2…`） |
| 本版改动 | ① 本地导入歌词接入唯一 `LyricsEngine`（`LocalLyricsAdapter` + `SidecarLocalLyricsProvider`，播放页来源显示「本地」，绕过且不写网络词缓存）；② 下载/导入 V1–V9 收口：系统多选文件 + `asCopy:true`、690 全量导入、左滑编辑/删除顺序、保存触发自动匹配与锁定字段保护、全选/筛选剪枝/删除旁车、全局 `.jzPress` 点击反馈、歌词空白单击/双击与 Reduce Motion。 |
| 闸/测试 | 31 闸 + 31 考；Core 1706/0；适配器 14/0 + 假绿自检；verify-fast #15、UI targeted #12 attempt 2（49/0、`TEST SUCCEEDED`）、最终 IPA #5 attempt 2；audit 16/16；主二进制 `ded792d7…` ≠ r14 `1fc2272d…` |
| 未验/风险 | V6 自动匹配候选为翻唱版（标题被改写，锁定专辑保留）；V4 合成右滑被行按钮当作点击开播放器、真实手指未单验；V9 Reduce Motion 未逐帧量测；详见 `evidence/v3-M8-9/README.md` §6 |

### v2.5.5 / 7 · M8-8：seek/歌词/行统一/歌单广场首切（5 条真机反馈，2026-12-24）

| 项 | 值 |
|---|---|
| 包内版本 | 2.5.5 / 7（`d69986b3`；IPA r4：`JZ-Music-v2.5.5-d69986b-r4-ios-unsigned.ipa`，6,661,253 B，sha256 `d4c7ab79…`） |
| 反馈来源 | IPA 交付群 12-24 07:07 录屏（320s）+ 老板 5 条；4 条口径经管家转发拍板 |
| 本版改动 | ① 音频 `seek` 返回实际落点、reducer 用 `settleSeek` 写确认位置、在途 tick 全忽略；`PlayerModel` 单一 `displayPosition`（拖动预览/状态位置）、删自存 `seekRevision`、拖动中歌词预览、`ignoreGesture` 收手势竞态。② 歌词滚动改 `lyricAdvance` spring、当前行槽位+缩放、中线向上下渐隐。③ 下载行/识曲“其他版本”统一 `SongRow`（52/80/20/整屏亮带）；下载完成行去掉“下载完成/音质体积”行、进长按菜单+朗读；进行中/失败/文件丢失保留 footer；注入 FavoriteModel。④ 歌单广场三 lane 预载、请求态/已呈现态分离、落定才提交一次方向滑动；撤 `selectSort` 清空路径。 |
| 根因 | 两份 seek 版本号（UI/引擎）+ 音频落点不回传 + 旧 tick 可在目标容差内提前结算；下载行自绘 48pt + 恒定 footer + List 默认 inset；识曲版本行自绘 44/72；歌单广场把 loading 骨架当转场目标，加载完原地替换。 |
| 闸/测试 | 新增 G34（播放/歌词/行/广场，含红绿考试）并同步 G33 R4/R5/R9；Core 1690/0（+2 落点测试）；适配器 14/0；verify-fast #9 三绿；ui-targeted 受影响 8 类 30 条通过；IPA 审计 16/16 + 二进制与上版不同 |
| 未验 | 无真机（USB 未连）；无逐帧视觉录屏；全量 45 条 UI 中未受影响的 15 条按依赖未变复用。详见 `evidence/v3-M8-8/README.md` §4 |

### v2.4.234 / 412 · 本页搜索丢焦点（推广：6 个列表页 + 共享脚手架统一改 ScrollView + LazyVStack）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.234 / 412 |
| 2.4.233 的结果 | ✅ 收藏页真机 9/9 PASS（`x`/`y` 两字符键盘都在：0.3123 / 0.3154），视觉与改前一致 |
| 本版改动 | `SongCollectionScaffold` 由 `List` 改 `ScrollView + LazyVStack`，页头/搜索变成滚动内容第一块；6 个调用方（酷我榜、网易榜、网易歌单、新歌、歌单详情、歌手页）同步改签名；「我的歌单」页同结构改造；B 站页本来就是该结构，不动 |
| 根因 | 搜索框在 `List` 的段头里：段头是 CollectionView 的辅助视图，行一变化就被重新配置，`TextField` 丢第一响应者。调高度（2.4.230/231）、拆 Section（2.4.232）都救不了，2.4.232 已回退 |
| 闸 | 每页用例 S03–S06、S08–S10 真机复跑；CI `test13` 继续守「两字符文本」，键盘判据由 MTC 场景补 |
| 本机判据 | lint ✅（139 文件）/ UI 卫生 ✅（40 文件）/ 工程结构 ✅ |
| 真机复测 | ✅ 2.4.234 全量 8 页 PASS（19:42–19:52）：S02 收藏 9/9、S03 我的歌单 8/8、S04 酷我榜 8/8、S05 网易榜 8/8、S06 网易歌单 8/8、S08 新歌 8/8、S09 歌单详情 6/6、S10 歌手页 9/9；每页都是「`x` 后键盘 0.3123、`y` 后 0.3154」 |
### v2.4.233 / 411 · 本页搜索丢焦点（第四修：搜索框移出 List，改 ScrollView + LazyVStack）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.233 / 411 |
| 2.4.232 的结果 | ❌ 拆 Section 未修复：第二字符后键盘仍收（键帽占比 0.006）；且键盘弹起时歌曲行不渲染（视觉回归）→ 已回退 LibraryView |
| 结构对照（硬证据） | B 站榜单页搜索框在 List **外面**（`VStack { header; ScrollView { LazyVStack { rows } } }`）：两字符键盘都在（0.3154）；收藏页/酷我榜单搜索框在 List 的 Section header 里：第二字符键盘不在（0.005 / 0.0021）→ 根因是 **List 的段头会随行变化被重新配置**，TextField 丢第一响应者 |
| 改法（结构） | 收藏页先把 `List` 换成 `ScrollView + LazyVStack`：页头/搜索框仍在内容里、随列表滚走（视觉不变），但它不再是 CollectionView 的辅助视图，行增删不会重建它 |
| 闸 | S02 场景真机复跑；通过后把同一结构推广到其余 7 个本页搜索页 |
| 本机判据 | lint ✅（139 文件）/ UI 卫生 ✅（40 文件）/ 工程结构 ✅ |
| 真机复测 | ✅ S02 PASS（19:26）：`x` 后键盘在（键帽占比 0.3123）、`y` 后键盘在（0.3154）；文本 `xy`、计数行「共 3 首→筛选后」正确；截图视觉与改前一致 |

### v2.4.232 / 410 · 本页搜索丢焦点（第三修实验：段头与歌曲行拆成两个 Section）——已回退

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.232 / 410 |
| 2.4.231 的结果 | ❌ 真机复测：首字符焦点保住；**第二个字符后键盘仍收起**（`x→xy`、`f→fu` 都复现；键帽像素占比 0.306 → 0.005，`type z` 注入不进框 = 第一响应者已丢） |
| 关键更正 | 2.4.230 记录里"第二次输入正常"是**重新点了输入框**再打 `y`，不是连续输入；连续第二个字符必丢。2.4.231 的 CI `test13` 用 `typeText` 只断言文本值 `xy`，**不检查键盘**，所以一直是绿的 |
| 新工具 | `tools/dev/mtc_probe.py`（键帽占比判键盘、OCR 找控件/文字、键盘找键位）+ `tools/dev/mtc_runner.py`（先认再点，判据落 manifest）；S02 场景 `tools/dev/scenarios/mtc/S02.json` |
| 改法（结构） | 收藏页 List 拆成两个 Section：页头+本页搜索占第一个（内容为 0 高占位行），歌曲行占第二个。行增删只刷新第二个 Section，段头不再被重建，TextField 不会因行变化丢第一响应者 |
| 闸 | S02 场景固化为真机判据；复跑从 FAIL 转 PASS 才发布 |
| 本机判据 | lint ✅（139 文件）/ UI 卫生 ✅（40 文件）/ 工程结构 ✅ |
| 真机复测 | ❌ 未修复：第二字符后键盘仍收（0.006）；且键盘弹起时歌曲行不渲染 → 已回退（回退后代码回到 2.4.231 的 List 单 Section） |

### v2.4.231 / 409 · 本页搜索首字符丢焦点（第二修：段头高度必须恒定）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.231 / 409 |
| 2.4.230 的结果 | ❌ 真机仍复现：收藏页点本页搜索 → 软键盘 `x` → 键盘立刻收起（截图 `v9_x.png`）；2.4.230 只把计数行做成"常驻但空时高度 0" |
| 新证据（对照） | 歌手页（段头里同样有搜索框、**表头高度不随输入变化**）首字符焦点保持；收藏页/榜单页（计数行 0 → 一行，**段头高度变了**）必丢。2.4.229 在"第二次输入（计数行已存在、高度不变）"时也正常 → 触发条件是**段头高度变化**，不是视图增删 |
| 改法（结构） | 计数行**高度恒定**：`Text(metaText ?? " ")` 常驻，只切 `.opacity`；删掉 `.frame(height: metaText == nil ? 0 : nil)` 这个条件高度 |
| 闸（AI 亲手） | R20 加一条：计数行出现条件高度即红；考试加第 40 个样本（条件高度必须红 + 常驻绿） |
| 教训 | "视图常驻"不等于"布局不变"：List 段头只要高度变了就会重新配置，TextField 照样丢第一响应者。判据要写成"段头形状与高度都不随输入变化" |
| 本机判据 | lint 闸 ✅（139 文件）+ 考试 ✅（R1–R20，40 样本）；真机待本轮安装后复测 |

### v2.4.230 / 408 · 本页搜索首字符丢焦点（真根因：段头计数行条件插入）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.230 / 408 |
| 老板（12-12 13:41 群内录屏 + 文字） | 搜索框搜索时在我的歌单等页面还是原来的问题（2.4.229 装完仍复现） |
| 真机复现（2.4.229，逐字符） | 收藏页点本页搜索 → 软键盘点 `x` → **键盘立刻收起**、列表筛成 3 首；再点输入框（光标还在 `x` 后）→ 点 `y` → 值 `xy`、键盘保持、筛成 0 首。即：**只有空白→非空白那一下丢焦点**，后续输入正常 |
| 对照实验（决定性的） | 歌手页（周杰伦）：段头里同样有 `ListSearchField`、但**没有「共 N 首」计数行** → 首字符 `x` 输入后键盘与焦点都在（列表 1705 首筛成 0 匹配）。收藏页（有计数行）→ 必丢。第二次输入（计数行已存在）→ 正常 |
| **真根因** | `SongHeaderSearch` 的计数行是 `if let shownCount, let totalCount, let text = …` **条件插入**：首字符时这一行出现在 List 段头里，段头被重建，`TextField` 失去第一响应者。2.4.229 只把清除按钮改成常驻，没有动这一行，所以复现照旧 |
| 改法（结构） | `SongHeaderSearch` 的视图树形状固定：计数行常驻，`metaText ?? " "` + `.opacity(metaText == nil ? 0 : 1)` + `.frame(height: metaText == nil ? 0 : nil)`；不再插入/删除视图 |
| 闸（AI 亲手） | 新增 **R20**（`SongHeaderSearch` 内禁任何 `if` 条件视图；必须保留常驻透明度开关）+ 考试红/绿两样本；R19 保留（清除按钮常驻是第二道防线）。考试样本同时带两个结构，避免锚点互相误伤 |
| 教训 | 上一轮 CI（run 479）里 `test13LocalSearchKeepsFocus` **本来就是红的**：`Failed to synthesize event: Neither element nor any descendant has keyboard focus`——模拟器也能复现，只是当时被另外两条用例的失败盖过去了，没有回头修。**用例红了就是根因证据，不许当成环境问题放过** |
| 本机判据 | lint 闸 ✅（139 文件）+ 考试 ✅（R1–R20）；UI 卫生 ✅ 40 文件；pbxproj ✅ |
| CI / 包闸 / 真机 | 待本轮 CI 与真机复测后补 |

### v2.4.229 / 407 · 本页搜索首字符丢焦点 + 歌单加载窗口点随机被静默吞掉

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.229 / 407 |
| 老板（12-12 13:41 群内录屏 + 文字） | ①搜索框搜索时在我的歌单等页面还是原来的问题 ②点进歌单后会有延迟，这期间点随机按钮没有作用 |
| **根因 ①（丢焦点）** | `ListSearchField` 的清除按钮是 `if !state.typed.isEmpty` **条件插入**：输入第 1 个字符时 HStack 层级变化，TextField 被重建 → 键盘/焦点丢失，后面的字全丢；第 2 个字符时按钮已在，所以又正常。真机复现：输入 `x` 后键盘消失，再打 `y` 不进去；重新聚焦后 `x`→`xy` 正常 |
| **根因 ②（随机被吞）** | `PlaylistDetailView` 的歌单详情靠网络首拉；加载窗口里 `PlayAllButtons` 被 `.disabled`，而自定义胶囊不会自己变灰 → 看起来能点、点了没反应。加载完成后同一按钮正常 |
| 改法 ①（结构） | 清除按钮**常驻同一位置**，只用 `.opacity` / `.disabled` / `.accessibilityHidden` 表达，不再插入/移除，也不再 `.transition` |
| 改法 ②（结构） | 加载窗口内的「播放全部/随机」不再禁用：点击先记下意图（`pendingAction`）+ 显示「歌单载入中，马上开始…」；详情一到就执行；失败给「歌单没载入成功，稍后再点随机」。`PlayAllButtons` 禁用态显式降透明度，不再假装可点 |
| 闸（AI 亲手） | 新增 **R19**（`ListSearchField` 清除按钮禁条件插入/禁 transition，必须常驻透明度）+ 考试 2 样本；UI 新增 `test13LocalSearchKeepsFocus`、`test14PlaylistShuffleWhileLoading` |
| 测试清单 | 新增 `docs/ios/FULL-TEST-CHECKLIST.md`：A–N 共 13 个模块、约 130 条，每条写清「怎么点 / 看什么 / 什么算不过」，并挂上 I23/I24 两条新边界 |
| 本机判据 | lint 闸 ✅（139 文件）+ 考试 ✅（R1–R19）；SelfTest **1964 通过 / 8 条已知 zlib**；UI 卫生 ✅ 40 文件；pbxproj ✅ |
| 包闸 / CI / 真机 | 待本轮 CI 与真机走查后补 |

> **更正（2026-12-12 16:00，真机对照实验）**：上面"根因 ① = 清除按钮条件插入"只对了一半。
> 真根因是 `SongHeaderSearch` 的**计数行条件插入**导致 List 段头重建（详见 v2.4.230）。
> 清除按钮常驻仍然保留（叠加隐患），但只改它，真机复现照旧。



### v2.4.228 / 406 · B 站播放 5 个实测 bug：22 秒无源、自动跳歌、伪源、封面不同源、未提交先出结果

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.228 / 406（文件名同源 iOS MARKETING_VERSION） |
| 老板（12-12 11:56 群内录屏 + 人工实测 5 条） | ①加载太久 ②明明有歌、取流能取到却跳过 ③点播后封面和点播前不一样 ④《蓄势 ~ GEAR UP ~》时跳时能播 ⑤还没输完就自己搜索、键盘退出 |
| **根因 ①（22 秒）** | 真机 `Documents/诊断/trace.log`：旧实现是串行 8s（主腿）→8s（跨平台）→6s（无损兜底），`恋人 / 只对你有感觉 / 小跳蛙 / 爱人错过 / 雨爱` 连着 7 首各 **≈22s**（6 首 22.0s + 1 首 22.4s，实测 22026–22410ms）才报"无源"；网恢复后同一首 **0.8s** 就取到 cyapi QQ。串行把三份超时叠成一次网络抖动的 22 倍 |
| **根因 ②（自动跳歌）** | `handleNoSource()` 不分「没网」和「这首没源」，一律 `advanceAfterFailure()`。用户亲手点的歌也被切走，观感就是"明明有歌却跳了" |
| **根因 ③（伪源/蓄势）** | 11:30 trace：妖狐酷我回 **MP3 5300kbps / 94,744,628B / 自称 11843s**；探针解不出时长 → `unverified` 被当"通过"，`allowLossless` 分支又把「kbps ≥ 601」当无损 → 起播 9 秒后缓存断流。上一次《蓄势》是繁简/全角身份键问题（已修），这次是**源本身不可能存在** |
| **根因 ④（封面不同源）** | 行用 `item.cover/title/singer`；播放页用解析到的 `Song.picURL/name/singer` —— 同一个事实两个来源。12-11 只修了"行不被解析结果覆盖"，播放页这条腿没修 |
| **根因 ⑤（未提交先出结果）** | `SearchView.content` 的「没有找到」分支条件是 `songs.isEmpty`：拼音刚敲一个字母、还没回车，就先弹「没有找到「x」」，看起来像自己开始搜索；这层内容替换（`idleView`→`ContentUnavailableView`）还会把键盘一起收走。联想面板又用了 `.scrollDismissesKeyboard(.immediately)`，面板一出现/刷新内容，偏移调整也会被当成滑动 |
| 改法 ①（结构） | 取流只留**一条管线**：主腿 / 跨平台 / 真无损兜底三路**同时**跑，谁先过闸用谁（`withTaskGroup`，总时长由最长的一条决定，不再相加）；离线时 `NetworkReachability` 直接短路 |
| 改法 ②（结构） | 新增 `PlaybackFailureKind` + `PlaybackRules.shouldAdvanceAfterFailure`：没网不跳、用户点的那首不跳、只有自动续播且连续没源才跳；没网按 2/5/10/20 秒退避重试同一首，换歌/暂停即取消 |
| 改法 ③（结构） | 新增 `PlaybackSourceSanity`：MP3 物理上限 384kbps、有损 400、无损 6000；自报码率与"体积÷时长"两条都查；`isUsable(allowLossless:)` 的兜底只认真无损容器/真无损档，MP3 5300 再也不能冒充无损。平台给的 <60s 时长按垃圾值处理，不拿它反推体积 |
| 改法 ④（结构） | `BiliSongResolver.displayIdentity`：解析结果只提供音频身份（platformID/duration），**展示字段（歌名/歌手/封面）全部由榜单行覆盖**；播放页、迷你条、队列、定位从此都读同一份 |
| 改法 ⑤（结构） | 「没有找到」只在**真的提交过**且当前词就是提交词时出现；输入中显示「输入完按「搜索」」；清空同时清 `submittedKeyword`；联想面板改 `.interactively`（只认真拖） |
| 闸（AI 亲手） | 新增 **R16**（联想面板禁 `.immediately`）、**R17**（B 站必须 `displayIdentity`、禁 `store(resolved,`）、**R18**（无源必须走 `shouldAdvanceAfterFailure` + 起播必须有体积/码率闸）；考试加 3 个红样本 + 1 个绿样本 |
| 本机判据 | lint 闸 ✅（139 文件）+ 考试 ✅（R1–R18）；SelfTest **1964 通过 / 8 条已知 zlib**；mini **15/15**；`swiftc -parse` 7 个改动文件 ✅；UI 卫生 / pbxproj ✅ |
| 模拟器走查 | UI 用例 **12 条**（新增 `test11BiliRowIdentity`、`test12SearchDoesNotPrefillResult`）；CI **#477** 12/12 真跑、0 失败、0 跳过（`✅ UI 测试闸通过：12/12 真跑，0 失败，0 跳过`），闸的期望清单同步成 12，考试 8 样本全过 |
| 包闸 | ✅ CI #477：包内二进制与所有历史包不同；包内 **2.4.228 / 406**（本地 `check_ipa_identity` + `check_ipa_version` 复核） |
| 出包 | ✅ CI **#477** 三 job 全绿（logic / build / 模拟器证据）；artifact `JZ-Music-v2.4.228-2c635f1-r477-ios-ipa`（4,710,787 B / sha256 `2575346858d41d3e…`），已归档 `releases/` |
| 真机证据 | `evidence/2.4.228/device/trace-2026-12-12.log`（7 首各 ≈22s 无源：22026–22410ms + 蓄势 5300kbps 伪源）、`recording-analysis.md`、两张《雨爱》封面 crop |
| 未验 | 真机上"没网 60 秒后自动接上同一首"的观感；B 站封面逐像素对比（用例只断言歌名/歌手同源 + 截图留证） |

### v2.4.226 / 404 · Bili 榜单行"加载时那份"不再被解析结果换掉

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.226 / 404 |
| 老板（12-11 12:00 群内录屏） | 「Bilibili 二创榜《雨爱》为什么点击后封面变了？我希望的结果是封面歌曲信息歌手等从加载出来显示后始终如一」 |
| **根因** | 榜单行有**两个展示来源**：先用榜单那份（`item.cover/title/singer`），等 `BiliChartPlayback.prepare` 解析出可播原曲后，`displayCover/displayTitle/displaySubtitle` 又把整行换成匹配到的歌（`resolved[item.id]`）。解析要么在他点的那一下触发、要么预取回来 —— 观感就是"点一下封面/歌名/歌手都变了" |
| 改法（结构，不是特判） | 删掉展示层三个覆盖函数；行里直接用 `item.title` / `item.cover` / `subtitle(item)`。`resolved` 从此只用于**播放**与**定位当前播放**，展示层不存在第二个来源 |
| lint | 新增 **R9**（`BiliChartView` 禁 `resolved[item.id]?.picURL` / `?.name`）+ 1 个考试样本（违规必须红）；`REPEAT-OFFENSES` 记第 6 条 |
| 本机判据 | lint（闸 + 考试 R1–R9）✅；断言 **323 通过 / 4 已知 zlib**；`swiftc -parse` BiliChartView ✅；UI 卫生 40 文件 ✅；pbxproj ✅ |
| 包闸 | 包内二进制与所有历史包不同 ✅；包内 2.4.226 / 404 ✅ |
| 包文件 | `JZ-Music-v2.4.226-4e0253b-r440-ios-unsigned.ipa`（4,685,225 B / sha256 `c4eaca23…`），已归档 `releases/` |
| 出包 | CI **#440** 三 job 全绿（logic / build / 模拟器证据）；按新规矩 push 不发群，判据 + 裁判 PASS 后发**唯一最终包** |
| 未验 | 真机上《雨爱》点下去后行内信息是否真的一动不动（本机判据只覆盖构建/断言/截图/包闸） |

### v2.4.225 / 403 · 启动图 logo 只做一套黑图 + Bili「查看全部」直接显示

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.225 / 403 |
| 老板（12-11 11:11 群内录屏） | 「开屏现在是白色耳机变为黑色耳机，没有必要，直接显示白色背景黑色耳机就行」「Bilibili 模块点击查看全部后会有一个列表下滑的动画，没有必要，直接显示即可，切换动画不用改」 |
| **根因 ①（白耳机→黑耳机）** | 启动图阶段的 logo 走的是"会按系统深浅取图"的路径（旧框架里 `LaunchMark` 一套亮/暗、启动图又引用一份松散 PNG），跟 App 里被设置强制出来的主题不是同一个来源；同时上一版启动图快照可能还是旧的 |
| 改动 ① | 新增资产目录 `LaunchMarkSolid`（**只有一套黑色**，1x/2x/3x），启动图改引用它；删掉松散的 `LaunchMarkArt.png`（pbxproj 里 4 处引用一起清）。启动图从此不存在"两套颜色的图" |
| **根因 ②（列表下滑）** | `BiliChartView.load()` 把首屏数据填充包在 `withAnimation` 里 —— 首次出现的行自带入场动画，观感就是"点查看全部后列表往下滑一下" |
| 改动 ② | 首屏直接赋值（`selected = target; items = newItems`，无动画）；「热歌榜 / 二创榜」切换仍走 `apply` / `select` 的动画（老板认可，不动） |
| lint（AI 亲手） | 新增 **R7**（启动图引用的图必须是资产目录里的单变体图）、**R8**（`BiliChartView.load()` 禁 `withAnimation`）；闸的考试加 3 个样本（双变体红 / 单套绿 / load 动画红）；清单记第 4、5 条 |
| 顺手修工具 | `tools/dev/bump_version.py` 改成**按字节**替换 —— 前两轮它用文本模式读写，把 CRLF 的 pbxproj 整篇改成 LF（假 diff 1175 行） |
| 本机判据 | lint（闸 + 考试 R7/R8）✅；断言 **323 通过 / 4 已知 zlib**；`swiftc -parse` BiliChartView ✅；UI 卫生 40 文件 ✅；pbxproj 332 对象 ✅ |
| 包闸 | 包内二进制与所有历史包不同 ✅；包内 2.4.225 / 403 ✅；包内 `LaunchScreen` nib 引用 `LaunchMarkSolid` 且 `LaunchMarkArt` 已消失 ✅ |
| 包文件 | `JZ-Music-v2.4.225-43e636a-r439-ios-unsigned.ipa`（4,685,843 B / sha256 `97ff72c1…`），已归档 `releases/` |
| 出包 | CI **#439** 三 job 全绿（logic / build / 模拟器证据）。按 12-11 新规矩：push 只出包不发群，判据 + 裁判 PASS 后才发**唯一最终包** |
| 未验 | 真机冷启动是否还有"白耳机"——若仍有，说明 iOS 缓存的旧启动图快照没刷新（与代码无关，重装一次会重建）；Bili 首屏改成"直接出现"后的观感 |

### v2.4.224 / 402 · 浅色主题不再"先黑再白" + 联想面板从搜索框下长出

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.224 / 402 |
| 老板（12-11 10:00 群内录屏） | 「当主题是浅色的时候，打开是先黑再白，而不是直接白色主题」「搜索框的智能补全现在从屏幕最上面往下展示，我希望直接从搜索框下冒出来展示」 |
| **根因 ①（先黑再白）** | 两个颜色源：**启动图由系统画**，看的是"手机系统的深/浅"；**界面由 `.preferredColorScheme` 强制**成"App 里选的主题"。老板手机是深色、App 选浅色 → 启动图取到 `Paper` 的深色版（近黑）。逐帧亮度：0.60s 点图标 → 0.73–0.87s 纯黑 → 1.20s 全白。 |
| 改动 ① | 启动图改用**只有一套**的 `LaunchPaper` + 黑 logo（`LaunchMarkArt.png` 由白图换黑图；原来浅色系统下白 logo 在白底上根本看不见）；开屏 `SplashView` 同步用 `splashPaper` / `splashInk`；开屏阶段锁浅色（状态栏深色字），退场开始那一刻才切回用户主题。**代价（老板已选 A）**：深色主题开 App 会看到白色开屏——iOS 启动图读不到 App 内设置，只能固定一种颜色。 |
| **根因 ②（联想从屏幕顶掉下来）** | `.transition(.move(edge: .top))` 会把面板先往上挪"它自己的高度"（约 360px），动画前半段它压在屏幕最上面、盖住返回键和搜索框，滑完才落位。6.97s 那帧拍到它在屏幕顶半透明压着搜索框，7.40s 才归位。 |
| 改动 ② | 改成 `.scale(0.94, anchor: .top)` + opacity：原地从搜索框下方向下长出来，参照系是搜索框不是屏幕。 |
| lint 维护（AI 亲手，不交给脚本） | 新增 **R5**（启动图色名必须 == `splashPaper`，且该 colorset 不许有 appearance 变体）+ **R6**（`SearchTabView` 禁 `.move(edge: .top)`）；**闸的考试**加 3 个样本（变色红 / 固定绿 / move 红）；`verify.sh` 与 CI 都跑「闸 + 闸的考试」；`REPEAT-OFFENSES` 记第 2、3 条。 |
| 本机判据 | lint ✅（135 文件 + 闸考试全过）；断言 **323 通过 / 4 已知 zlib**，与基线完全一致；`swiftc -parse` 4 个改动文件 OK；UI 卫生 40 文件 ✅；pbxproj ✅ |
| 包闸 | 包内二进制 `5da3be8d…` 与所有历史包不同 ✅；包内版本 2.4.224 / 402 ✅；包内 `LaunchScreen.storyboardc` 的 nib 里查到 `LaunchPaper` ✅（说明固定色真的进包了） |
| 包文件 | `JZ-Music-v2.4.224-6fbc030-r436-ios-unsigned.ipa`（4,686,854 B / sha256 `e57e0413…`），已归档 `releases/` |
| 出包 | CI **#436**（main）双绿（logic tests + 模拟器证据），10:25 已发群（当时还是"自动发群"的老规矩） |
| 发群规矩变更 | 老板 2026-12-11 定：**中间过程不往飞书群发包**。从这版起 push 只出包留 artifact，只有「判据全过 + 裁判 PASS」后 `workflow_dispatch` + `notify=true` 发**一个最终包**；失败通知卡片保留（它不是包）。 |
| 未验 | 真机冷启动浅色主题是否真的"直接白"；**深色主题**下开屏变白、退场那 0.54s 状态栏白字压白底；联想面板新动画的手感（是否还想更"弹"或更快）；联想结果的取数/排序本轮未动。 |

### v2.4.222 / 400 · 底层栏向"切到听歌识曲"看齐

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.222 / 400 |
| 老板（12-10 21:49） | 「解决底层栏滑动的问题，向切换到听歌识曲看齐」 |
| **为什么识曲最顺** | 它最轻：建页几乎不占主线程，点下去"栏在动"和"页面出现"发生在同一拍。别的页建得慢，那一拍主线程被建页占住 → 栏的弹簧冻住 → 观感是"栏卡了一下、页面啪地跳出来"。 |
| 改动 ① 首次建页延后 100ms | 从"下一拍"（16ms）改成 **100ms**：让胶囊先把最重的那段弹簧跑完（`response 0.36s`，前 100ms 走掉约 60% 的距离），再开始建页。用户看到的是"栏先滑过去、页面随后出现"。这 100ms 里如果又切走了就不插页。 |
| 改动 ② 下载页补上首次淡入 | 此前唯一不做 `FirstVisitReveal` 的页面（第 42 轮的理由：重页逐帧重算）。现在建页已经延后、栏先跑完大半，再叠 0.18s（比别的页 0.22s 短）淡入，动画开销落在"已经建好的页重绘"上。**五页的"第一次切过去"是同一个观感。** |
| 改动 ③ 胶囊弹簧收紧 | `tabSwitch` 从 `spring(0.36, 0.80)` → `spring(0.34, 0.88)`。阻尼 0.80 会过冲约 1.5%，**跨的格数越多越明显**（设置→发现要跨 4 格，尾巴那一下的晃动远大于从识曲切出来）；0.88 后长距离和短距离观感一致，一口气滑到、只留极轻收尾。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj ✅；包闸：二进制与所有历史包不同 ✅；包内版本 2.4.222 / 400 ✅ |
| 包文件 | `JZ-Music-v2.4.222-167f284-r426-ios-unsigned.ipa`（4,691,841 B / sha256 `101f83b4…`），已归档 `releases/` |
| 出包 | CI **#426**（main）双绿，21:59 已发群 |
| 未验 | 真机上"首次切到下载"是否真的不再冻栏；下载页 0.18s 淡入是否会拖帧 |

### v2.4.221 / 399 · 开屏退场改串行（耳机先安静退场，再顶开纸底）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.221 / 399 |
| 老板（12-10 20:35） | 「开屏到发现页的过渡体感有些凌乱，是否还有什么简约高级的过渡」 |
| **"凌乱"的判断** | 上一版退场是**两个大动作同时做**：耳机一边放大 3.4 倍一边淡出、纸底一边被洞从中心顶开。两件都占满屏幕的运动叠在一起，眼睛不知道看哪儿。**放大那一下尤其抢戏**——耳机边缘扫过整屏，比"页面出现"更显眼，观感就成了"logo 炸开、页面顺带露出来"。 |
| 改动 | 改成**串行**，同一时间只有一件事在动：<br>· 前 40%：耳机**淡出 + 缩到 0.94**（不放大）；<br>· 从 32% 起：纸底才被洞顶开，发现页从中心露出来；<br>· 两段重叠 8%（约 43ms），不留"先停一下再动"的断层；<br>· 总时长 0.62 → **0.54s**。<br>放大那一笔整个删除（`exitScale` 也删了）。 |
| 备选（若还不满意，说一句就换） | **A 纯交叉淡变**（0.35s，无位移无遮罩，最安静）；**B 耳机向下缩退 + 页面从下轻推**（0.45s，有方向感，但会牵动整棵视图树，之前卡过）；**C 只保留洞**（耳机瞬间消失）。当前选的是"串行 + 保留洞"，是"撑开感"与"干净"之间最平衡的一档。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；包闸：二进制与所有历史包不同 ✅；包内版本 2.4.221 / 399、`LaunchMarkArt.png` 与 nib 引用都在 ✅ |
| 包文件 | `JZ-Music-v2.4.221-75aed1f-r425-ios-unsigned.ipa`（4,691,580 B / sha256 `794d0075…`），已归档 `releases/` |
| 出包 | CI **#425**（main）双绿，21:18 已发群（#424 那次卡了三十多分钟没出包，重新推了一次） |
| 未验 | 真机观感（0.54s 下"耳机退场 → 页面顶开"的节奏是否真的更干净） |

### v2.4.220 / 398 · 启动图改读 bundle PNG（storyboard 取不到 Assets.car）+ B站预取另一期

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.220 / 398 |
| 老板（12-10 20:19） | ①B站切换不流畅、会"卡一下子"；②开屏空隙缩小了但仍未和网易云一样无缝；③看录屏 |
| **根因 ①（B站卡）** | 录屏逐帧量：`12.47–13.40s` 画面 **0.93 秒完全不动**（帧间 diff 全是 0.00），之后才开始淡变。那段时间在等 `periods()` + `chart()` 两个网络请求 —— **切 tab 本来不该碰网络**。 |
| 改动 ① | 加 `ChartPayload` 内存缓存（5 分钟 TTL）。`load()` 拿完当期后立刻 `prefetchTheOther()` 把另一期也拉好；`switchKind` **先查缓存**，命中就直接 `apply`（淡变立刻开始），不命中才走网络。 |
| **根因 ②（启动图仍不显示）** | v2.4.219 的包里 `LaunchScreen.storyboardc` 的 nib **确实引用了 `LaunchMark`**（已核字节），但启动屏上仍是一片空纸（录屏 `3.63–4.07s` 中心 `icon=0`，只有纸底色）。→ **storyboard 在"启动屏快照"阶段取不到 Assets.car 里的图**。 |
| 改动 ② | 把同一枚耳机导出成 **`LaunchMarkArt.png`（450×450，白色）直接放 bundle 根目录**，storyboard 改引用它；pbxproj 挂进 Resources。这是 LaunchScreen 最原始也最稳的取图方式，**不经过 asset catalog 编译**。包内已核：`Payload/JZMusicHelper.app/LaunchMarkArt.png` 存在、nib 里是 `LaunchMarkArt`。 |
| 还没解决的 | **"无缝展开"还差最后一环**：桌面图标里耳机几乎撑满图标，而启动页/开屏是 150pt（占屏 38%），图标放大到全屏时耳机要缩小 2.6 倍。这轮先保证"图真的出来"，大小对齐要看到真机这一版之后再调（`SplashView.markSize` 与 storyboard 的 150 要同步改）。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj ✅；storyboard XML ✅；包闸：二进制与所有历史包不同 ✅；包内 `LaunchMarkArt.png` + nib 引用 ✅ |
| 包文件 | `JZ-Music-v2.4.220-0c45687-r423-ios-unsigned.ipa`（4,692,061 B / sha256 `94fd0ced…`），已归档 `releases/` |
| 出包 | CI **#423**（main）双绿，20:29 已发群 |
| 未验 | 启动屏真机是否真的有耳机；B站切 tab 是否真的 0 等待；桌面图标→启动页的耳机大小跳变 |

### v2.4.219 / 397 · 启动屏改 storyboard（包里已核到 storyboardc）+ B站切页改纯淡变

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.219 / 397 |
| 老板（12-10 19:28） | ①B站切换好丑、"直接找一个适配的动画得了"、切换不齐；②启动依旧有大空隙、和网易云差别很大，要求逐帧比对 |
| **启动空隙：逐帧比对的结果** | 19:28 录屏 `2.30s` 点图标 → 图标放大到 `2.43s` → **`2.43–2.90s` 全黑 0.47 秒**（mean 15.5，屏幕中心 `icon=0`，一个像素的图形都没有）→ `2.97s` 起变白。**这就是"硬空隙"：启动屏只有底色、没有耳机。** |
| 为什么前两版没修好 | v2.4.217 只给了 3x；v2.4.218 补齐了 1x/2x/3x 六份 —— 但**两版用的都是 `UILaunchScreen` 的 `UIImageName` 这条路，系统都没吃上图**。这轮不再赌它。 |
| 改动（启动屏） | 换成 `LaunchScreen.storyboard`：`Paper` 纸底 + `LaunchMark` 耳机 150pt 居中，与 `SplashView` 第一帧同一张画面。pbxproj 挂进 Resources，`Info.plist` 改 `UILaunchStoryboardName = LaunchScreen`。**包内已核：`Payload/JZMusicHelper.app/LaunchScreen.storyboardc/` 真实存在（2 个 nib），`UILaunchStoryboardName` 已生效、旧的 `UILaunchScreen` 已移除。** |
| **B站动画：踩过的三版** | ①每行各自 `offset + opacity` → 参差；②照抄广场的 `.move` 整块滑 → 这一页行高不齐（有的一行副标题、有的两行），滑动中新旧块高度不同更乱；③自叠两层 → 行直接叠在一起（24s 那帧 03/05 行只剩编号）。 |
| 改动（B站） | 按老板"直接找一个适配的"：**纯交叉淡变**。只换 `shownKind`，转场是 `.transition(.opacity)` —— 没有任何位移，所有行在同一个 opacity 动画里同步淡出淡入，结构上不可能不齐。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj 320 对象 ✅；storyboard XML 可解析 ✅；包闸：二进制与所有历史包不同 ✅；包内 launch 产物与版本见上 |
| 包文件 | `JZ-Music-v2.4.219-891702a-r422-ios-unsigned.ipa`（4,656,346 B / sha256 `12fec222…`），已归档 `releases/` |
| 出包 | CI **#422**（main）双绿，19:45 已发群 |
| 备注 | 本轮 GitHub 的 HTTPS 代理节点回了 502，push 推不上去；改用 SSH（`git remote` 已切成 `git@github.com:…`）后正常。后续都走 SSH |
| 未验 | 启动屏真机接缝；B站淡变手感 |

### v2.4.218 / 396 · B站换回广场同构（不再叠两层）+ 启动图补齐三档 + Banner 解码尺寸

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.218 / 396 |
| 老板（12-10 18:57） | ①B站切换被改坏了；②启动画面依旧有硬空隙；③（追加）BANNER 图片也很模糊 |
| **根因 ①（B站被改坏）** | 上一版"自己叠两层"的做法在 `List` 的 Section 里叠出了问题 —— 录屏 **24.0s** 那一帧：03 / 05 行只剩编号、04 行的"譬如我"和"小跳蛙"**重叠在一起**。两层各自 `VStack` 的高度不同，ZStack 对齐后错位；行内容也被裁掉一部分。 |
| 改动 ① | **换结构，不换写法**：B站不再用 `SongCollectionScaffold`（里面是 `List`），改成和广场**完全同构** —— 固定头部 + `ScrollView` 顶层一整块 `.id(shownKind)` + `.transition(.move + .opacity)`。方向仍是"先落 `slideForward`、下一拍再换 `shownKind` 和数据"。头部由"吸顶"变"常驻"（吸顶后本来也一直停在顶部，视觉等价）。 |
| **根因 ②（启动空隙）** | 上一版 `UIImageName = LaunchMark` 只给了 **3x** 一份。不完整的 scale 会让 `UILaunchScreen` 取不到图，启动屏退回成"只有纸色"—— 也就是从点图标到我们的耳机出现之间那段空白。 |
| 改动 ② | 补齐 **1x / 2x / 3x × light / dark 六份**（`gen_launch_mark.py` 一次生成）。包内已核：`Assets.car` 里 `LaunchMark-light`、`LaunchMark-dark`、`LaunchMark-light@2x`、`LaunchMark-dark@3x` 都在，`UILaunchScreen = {Paper, LaunchMark, 不避让安全区}`。 |
| **根因 ③（Banner 模糊）** | `CoverImageCache` 全 App 都按 **300px** 解码 —— 那是"列表里 52pt 封面"的尺寸（52×3=156px，300 有富余）。可 BANNER 是**通栏**：393pt × @3x ≈ **1179px**，用 300px 的图去铺等于放大近 4 倍。 |
| 改动 ③ | `image(for:)` 加 `maxPixel` 参数（默认仍 300，其它页面不受影响），不同尺寸走不同缓存键（`#px` 后缀，HTTP 不带 fragment 所以服务器收到的 URL 不变）。Banner 用 `BannerRules.maxPixel = 1400`。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj ✅；包闸：二进制与所有历史包不同 ✅；包内版本 2.4.218 / 396 ✅；六份启动资产在 `Assets.car` 里都搜得到 ✅ |
| 包文件 | `JZ-Music-v2.4.218-f52320a-r421-ios-unsigned.ipa`（4,653,907 B / sha256 `e1665f1d…`），已归档 `releases/` |
| 出包 | CI **#421**（main）双绿，19:09 已发群 |
| 未验 | 启动屏接缝（只能真机）；B站新结构下的滚动/定位/头部常驻；Banner 在 1400px 下的内存（一张约 7MB 解码，轮播 8 张进内存约 56MB —— 若发现内存吃紧，下轮降到 900） |

### v2.4.217 / 395 · 启动图接上开屏耳机（消除点击到图标的空隙）+ B站切页改双层同步对滑

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.217 / 395 |
| 老板（12-10 18:28 / 18:30 两段录屏 + 文字） | ①广场的切换动画"非常完美就是我想要的"；②B站"完全按照歌单广场的切换动画去做，整体换"；③开屏先解决一个：点图标到显示 app 图标之间有**空隙**，网易云没有 |
| **根因 ③（开屏空隙）** | `Info.plist` 的 `UILaunchScreen` 只有一句 `UIColorName = Paper` —— 系统启动屏是**一张没有耳机的空纸**。于是"点图标"到"我们的耳机画出来"之间有一段什么都没有。网易云没有这段，是因为它启动页本身就是完整的品牌画面（红底 + 音符）。 |
| 改动 ③ | 加 `UIImageName = LaunchMark`：把开屏那枚耳机按**同一位置、同一大小**画成两份资产（浅色=黑、深色=白，对齐 `Color(.label)`，用 Asset 的 luminosity 变体切换）→ 系统启动屏与 SwiftUI 开屏第一帧是同一张画面。生成脚本 `tools/ios/gen_launch_mark.py`（从 `SplashMarkPath` 的点阵画，4× 超采样抗锯齿，墨量自检 42.4%）。 |
| **根因 ②（B站）** | 上一版照抄成 `.id` + `.transition`，但这边内容在 **`List` 的 Section 里**（广场是 `ScrollView` 里的一整块），懒加载的 Section 内容换身份时不一定走转场 —— 所以看着"还是没换"。 |
| 改动 ② | 不再依赖容器对 transition 的支持：自己叠两层。旧层（切换前的快照，**带已解析的歌**，所以滑出时标题不会跳）从 0 滑到一侧并淡出，新层从另一侧滑回 0 并淡入，两件事在**同一个 `withAnimation`** 里（`Tokens.Motion.pageSwap` 0.26s，与广场同一个常量）。同时撤销上一版给 `SongCollectionScaffold` 加的 `scrolls` 开关（回到 `List`，其余 8 页行为不变）。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；包闸：二进制与所有历史包不同 ✅；包内 `UILaunchScreen = {Paper, LaunchMark, 不避让安全区}` ✅；`Assets.car` 里 `LaunchMark-light` / `LaunchMark-dark` 都在 ✅ |
| 包文件 | `JZ-Music-v2.4.217-1a3ada0-r420-ios-unsigned.ipa`（4,621,243 B / sha256 `40e5dac3…`），已归档 `releases/` |
| 出包 | CI **#420**（main）双绿，18:43 已发群 |
| 未验 | **启动屏接缝只能在真机上验**（`UILaunchScreen` 的渲染由系统做）；B站双层对滑的手感；两层叠在一起时的列表高度差 |

### v2.4.216 / 394 · 开屏退场（用时间驱动）+ 广场回上一版幅度只修方向 + B站整块滑

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.216 / 394 |
| 老板（12-10 18:10 录屏） | ①开屏完全静态、没有最后耳机放大的过渡；②广场每一个切换幅度都太大，**上一版幅度刚好**，只是网易→酷我时网易的歌单消失方向反了；③B站切换非常不整齐，要"上一版歌单广场的切换动画"；④查清楚再出包 |
| **根因 ①（开屏）** | 18:10 录屏逐帧量：`1.40s` 还是完整耳机页，`1.47s` 就是**完全展开的发现页**，中间 **0 个过渡帧**。原因是那个 `2.4.214` 起就有的写法：`withAnimation(0.62) { splashReveal = 1 }` 同一个值同时驱动 ①开屏的洞 ②耳机放大 ③**整棵 RootTabView 的 `scaleEffect(0.94→1)`** —— 5 个 NavigationStack 每帧重绘，一帧的成本就把主线程打满，中间帧全被丢，等能渲染时动画已过期，直接落终值。**所以这个放大从来没被看到过，不是这版才坏的。** |
| 改动 ① | 退场**不再经过 `withAnimation`、也不再碰整棵树**：`SplashView` 内部用 `TimelineView(.animation)` 每帧按"从开始到现在的秒数 / 0.62"算进度（时间驱动，不存在动画事务丢失；v2.4.214 的进场动画就是它驱动的，实测流畅），只重画开屏那一层（一块纸 + 一枚形状）。整树 `scaleEffect` 删掉 ——"从耳机中间撑开"由洞本身表达。 |
| **根因 ②（广场）** | 上一轮我把这里改成"先滑出 430pt → 等 180ms → 再滑入 430pt"。录屏 `71.0s` 那一帧直接证实：只剩"酷我/网易"标签和"1,757 张"，**卡片墙整片空白** —— 那 180ms 里内容是全透明的。总时长 0.44s（上一版 0.26s），所以"幅度太大、像被扫空"。 |
| 改动 ② | 回到 `.transition(.move + .opacity)` 的**同步**过渡（旧的滑出与新的滑入同时进行，0.26s）。方向靠"**先改 `slideForward`、下一拍再换内容**"修好 —— `.transition` 的 removal 读的是旧视图上一次 body 求值时的配置，所以方向必须在移除之前落地。 |
| **根因 ③（B站）** | 上一版给**每一行**各自 `offset(72pt)` + `opacity`：几十行各自动画、还被 `List` 的内边距裁切，观感就是参差地抖一下（5fps 抽样整段 diff 只有 8，而广场是 30–40，等于几乎没有"滑"）。想在 `List` 里做整块滑也不行 —— 实测整列偏移 460pt 时 `List` 会把滑出可视区的行回收，屏幕空 0.15s。 |
| 改动 ③ | 整块动：唯一一个 `VStack` 挂 `.id(shownKind)` + 同一套 `.transition`（方向同样"先落方向、下一拍再换"）。为此给 `SongCollectionScaffold` 加了 `scrolls` 开关 —— B站榜用 `ScrollView + LazyVStack`（一期只有 20–30 行，不需要 List 的虚拟化，也不会回收），**其余 8 个列表页仍是 `List`，行为不变**。吸顶头补了 `stickySectionBackground()`。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj ✅；包闸：二进制与所有历史包不同 ✅；包内版本 2.4.216 / 394（app + widget）已核 |
| 包文件 | `JZ-Music-v2.4.216-0869190-r429-ios-unsigned.ipa`（4,580,438 B / sha256 `b1918948…`），已归档 `releases/` |
| 出包 | CI **#419**（main）logic tests + build 双绿，18:25 已发群 |
| 未验 | 真机上手感；`ScrollView` 容器的 B站榜**布局**（行高/吸顶/定位）是本次最大的风险点 —— 这一页第一次不用 `List` |

### v2.4.215 / 393 · 开屏真静态 + B站/广场切页方向与闪动 + Tab 内容交叉淡变

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.215 / 393 |
| 老板（12-10 17:44 录屏） | ①B站切换不需要菊花加载、出现的词条会闪、切换方向也不对；②歌单广场 网易→酷我 那一下动画不对，让我对照 酷我→网易 那段看；③开屏还是原样，没换静态；④底层栏的动画继续 |
| 改动 | · **开屏真静态**：删掉 `TimelineView` 逐帧动画，直接画 `SplashTimeline.still`（一枚画完的耳机标），停 0.60s 交给上一版的退场（耳机放大 2.4× + 纸底被洞里顶开 + 发现页 94%→100%）。<br>· **B站丢菊花**：头部那个 `ProgressView` 删了——切 tab 只是换一份已经在内存里的榜单，转圈既不表示进度又闪一下。<br>· **B站方向**：方向符号改正（往后切 = 旧的往左退、新的从右进；反向自动镜像）。原来 `+dir` 写反了。<br>· **B站不再空屏**：460pt 整列位移 → `rowShift` 72pt + 交叉淡变。**实测 460pt 时 `List` 会把滑出去的行回收，屏幕空 0.15s**（录屏 25.43s 那一帧整片黑），比不滑还糟。<br>· **B站词条不再一批批跳**：整期解析改成"全部问过一遍才一次性替换 `resolved`"（原来每 3 首回调一次就把标题/封面换一批）。<br>· **广场方向**：不再用 `.transition(.asymmetric)`——它的 removal 读的是**旧视图上一次 body 的** `slideForward`，所以反向切换时旧的往左退、新的也从左边进（两片同向追尾）。改成显式 `slide(to:sort:)`：选中态立即、内容晚 180ms、方向只由这一次点击算。<br>· **广场纵向不抽**：热门/最新那一行永远占位，网易名下淡出而不是整行消失（原来切过去卡片墙会往上跳 40pt）。<br>· **底层栏**：已建好的页切过去补一次 `tabContent` 交叉淡变（首次插入仍在动画事务外，不碰第 41 轮那条）。 |
| 本机自测 | `swiftc -parse` 9 文件 OK；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅；mini 断言 9/9（静态开屏的"每一拍都落位 / 没有残留声波 / 停 0.4–0.9s / 比逐帧版短"）；SelfTest 新增 5 条同口径断言 |
| 包文件 | `JZ-Music-v2.4.215-72d3e99-r428-ios-unsigned.ipa`（4,571,455 B / sha256 `67b36a20…`），已归档 `releases/` |
| 包内版本 | 2.4.215 / 393（app + widget 均已核） |
| 包闸 | 二进制与所有历史包不同 ✅；包内可搜到本轮新串「轻点跳过开屏」「SlideSwitchMetrics」✅ |
| 出包 | CI **#418**（main）logic tests + build 双绿，18:06 已发群 |

**没做 / 要你定的**

- **底层栏**：这包只做了"已建好页面之间的交叉淡变"。如果你要的是**页面跟着手指横滑**（像小红书那样左右推），那是结构性改造（要把 5 个页面放进可横向偏移的容器），单独一包做。
- **B站为什么只滑 72pt**：不是偷懒，是 `List` 的限制（见上面的实测）。如果你要"像广场那样整屏滑"，得把 B站榜从 `List` 换成 `ScrollView + LazyVStack`——它会动到 9 个列表页共用的 `SongCollectionScaffold`，属于另一类风险。

### v2.4.214 / 392 · 滑动方向修正 + B站对齐广场 + 网易标（1024 源重提）+ 开屏「耳机放大撑开页面」

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.214 / 392 |
| 老板（12-10 17:15） | ①B站切换不满意，要像（修好的）歌单广场；②广场 酷我→网易方向对、网易→酷我方向反了，热门/最新同理；③网易标让我自己找大图重画；④底层栏切换动画不够丝滑（是栏的动画，不是页面）；⑤开屏静态可以，但要"耳机放大、发现页从耳机中间撑开，且不能卡" |
| 改动 | · **广场方向**：`slideForward` 跟选择顺序走 —— 酷我→网易 / 热门→最新 = 新的从右进、旧的往左出；反向则整体镜像。来源用自定义 Binding 在赋值前定方向，排序用 FilterPill 闭包定。<br>· **B站对齐广场**：从"小位移"改成**整屏滑出 → 换数据 → 滑入**（±460pt，出 0.2s / 进 0.26s），节奏与广场一致；连点仍只认最后一次。<br>· **网易标**：从 App Store **1024×1024 官方图标**重提（笔画约 700px，此前源只有 125px）→ 单连通 + 一个内孔、亚像素级边缘；96pt 下不再是"手绘毛边"。<br>· **开屏**：保留静态；退场改成「耳机放大 2.4× + 纸底被一个从圆心长大的洞顶开 + 发现页从 94% 涨到 100%」。全程只有 opacity / scale / mask，都是合成层，不做布局重算。 |
| 没做 | **底层栏动画**：现在是"首次访问才建页 + 之后保活 + 交叉淡变"，切识曲丝滑是因为它最轻。要定位到底是首次构页、还是交叉淡变本身，得跑一次 Instruments；不靠猜改。下一轮单独做。 |
| 本机自测 | swiftc -parse 11 文件 OK；UI 卫生 40 文件 ✅；网易标在 SVG 里按 96/200pt 核对过（边缘干净、小旗/内圈都在） |
| 包文件 | `JZ-Music-v2.4.214-953543e-r427-ios-unsigned.ipa`（4,581,992 B / sha256 `f24b28f4…`），已归档 `releases/` |
| 包内版本 | 2.4.214 / 392（widget 在） |
| 出包 | CI **#417**（main）logic tests + build 双绿，17:40 已发群（#415/#416 是改到一半主动取消的，群内没有中间包） |

### v2.4.213 / 391 · 播放列表点开即居中 + 分段切换改滑动 + Banner 走封面缓存（不再黑屏）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.213 / 391 |
| 老板（12-10 16:44 录屏 + 文字） | ①播放列表点开还滑一小段才居中 ②B站热歌榜/二创榜、歌单广场酷我/网易、热门/最新，切换要**滑动**不要渐变 ③底层栏对齐"听歌识曲"的丝滑 ④网易标要像官方图 ⑤Banner 黑屏是不是没缓存 ⑥开屏墨迹 + 首次安装卡，静态还是动态 |
| 改动 | · **播放列表**：去掉滚动动画与延时；先瞬间落位，落位后再显示列表（`positioned`），第一帧就是居中。<br>· **B站切 tab/切期**：旧内容滑出 → 换数据 → 新内容滑入（整列一起 offset；连点只认最后一次）。<br>· **歌单广场**：酷我/网易、热门/最新 都换成左右滑动转场。<br>· **Banner**：不再用 `AsyncImage`（独立的 URLSession 缓存，翻页常重拉，占位在深色下就是"黑"）；改走全 App 同一套 `CoverImageCache`（内存 + 磁盘）+ 整组预取 + 加载完淡入。 |
| 本轮**没做**（如实说） | · **网易标**：试了三版（轮廓平滑 / 中心线等宽描边 / 参数化重画），都还没超过你给的官方图；源图里笔画只有 125px，抠出来边缘是毛的。**不硬塞**，下一轮专门做（需要一张更大的 logo 图，或我按你给的图逐段对曲线）。<br>· **底层栏切换"断层"**：要动根视图（把 5 个 tab 常驻不重建），会牵扯各页状态与内存，属于另一类风险，单独一包做。<br>· **开屏**：静态/动态是取舍题，见下面单独说明。 |
| 本机自测 | swiftc -parse 11 文件 OK；UI 卫生 40 文件 ✅；一套引擎 135 文件 ✅；pbxproj 318 对象 ✅ |
| 包文件 | `JZ-Music-v2.4.213-27c58b6-r424-ios-unsigned.ipa`（4,573,603 B / sha256 `a8501a85…`），已归档 `releases/` |
| 包内版本 | 2.4.213 / 391（widget 在） |
| 出包 | CI **#414**（main）logic tests + build 双绿，17:01 已发群 |

**开屏怎么办（要你定）**

- 现在的"墨迹"来自：开屏动画帧数多 + 首次安装时 App 还在建第一屏，动画和首屏抢主线程。
- **方案 A（静态，最稳）**：开屏只留静态品牌页（logo + 名字），首屏好了再淡出 0.2s。首次安装不再卡，代价是没有动画。
- **方案 B（动态但不卡）**：保留动画，但 ①把动画时长压到 1.2s 内 ②用 `Canvas`/`TimelineView` 画（不逐帧改视图树）③首次启动检测到"冷启动"时直接跳到静态末帧。工作量约 1 个包。
- 我的建议：**先 A 保体验，再把 B 作为增强**；两版都做的话，先 A 出包。

### v2.4.212 / 390 · 网易标重画 + B站切 tab 不闪（期数第一行、按钮第二行）+ 播放列表自动定位 + 声纹动起来 + 全 App 动画补缺

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.212 / 390 |
| 老板（12-10 16:20 录屏 + 文字） | ①网易热歌榜的 logo 太潦草（酷我的可以）②B站热歌榜/二创榜切换闪、不丝滑，还要"扫描整个软件缺动画的地方加上"③播放列表点开不定位到正在播放那首、声纹是静态的 ④B站期数按钮第一行、播放全部/随机第二行 |
| 改动 | · **网易标重画**：先细化取中心线（失败：小旗丢了）→ 改用「轮廓填充 + 环形滑动平均平滑」；边缘顺了、小旗和粗细都在。酷我的不动。<br>· **B站切 tab/切期**：不再先清空 `items` 再铺骨架；旧内容留在屏幕上，新数据到了整体淡入（0.28s），胶囊旁给一个小进度点；连点只认最后一次结果（自增 token）。<br>· **B站排版**：期数胶囊单独第一行，播放全部/随机第二行（按老板 16:20 的口径，撤掉上一版"同一行"）。<br>· **播放列表**：进来先滚到正在播放那一行（居中、0.28s）；正在播放的序号换成三根各自呼吸的柱子，暂停时仍是暂停图标。<br>· **动画扫描**（全 App 现有 / 缺失 / 本轮加 / 故意不加）见下方清单。 |
| 动画扫描结论 | **已有**：TabBar 选中胶囊（matchedGeometry）、分段选择器、播放页（22 处）、识曲（16 处）、全局按压反馈、收藏切换、定位高亮、Banner。<br>**本轮新增 6 处**：①B站切 tab 淡入 ②播放列表自动定位 ③声纹呼吸 ④收藏心 `symbolEffect(.bounce)`（全 App 所有列表行）⑤搜索清除键缩放淡入 ⑥下载页歌手筛选胶囊弹簧过渡。<br>**扫到但故意不加**：迷你播放条出现（通常被播放页盖住，看不见，且 RootTabView 有"别把整页插入算进动画事务"的教训）；列表行逐行进入（几百行会拖慢滚动）；下载页首次淡入（已明确不做，重页掉帧）。 |
| 本机自测 | swiftc -parse 11 文件 OK；UI 卫生 40 文件 ✅；一套引擎 135 文件 ✅；pbxproj 318 对象 ✅；网易标新轮廓在 SVG 里按 96/200pt 渲染核对过 |
| 包文件 | `JZ-Music-v2.4.212-a533fc0-r423-ios-unsigned.ipa`（4,564,676 B / sha256 `5da994f0…`），已归档 `releases/` |
| 主二进制 | 17,430,808 B / sha256 `5e07a676…`，与所有历史包不同 ✅ |
| 包内证据 | `QueuePlayingBars` / `switchKind` 等新符号在包内 ✅ |
| 出包 | CI **#413**（main）logic tests + build 双绿，16:33 已发群 |

### v2.4.211 / 389 · 两榜改用收藏页排版 + 平台标按官方形状重画 + 补回被 209 弄丢的两处信息块（取代 v2.4.210）

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.211 / 389 |
| 为什么有这一版 | v2.4.210 发出后老板装上看了一圈，三条：①榜单页的 logo **太小、排版不对**（要「我的收藏 / 我的歌单」那套 96pt 方块卡的排法）；②两个 logo **形状不对** —— 网易云是「一笔画」那个形、酷我是酷我音乐 App 的 K，「背景不要照抄，要适配我们的主题」；③复核对齐 208 时发现 209 拆模板把「最新单曲」「网易歌单」的信息块留成了死代码，界面上消失了。 |
| 改动 | · 榜单页头部换成收藏页那套：**96pt 方块标 + 右边标题与副行 + 两个键在下一行靠左** + 搜索框<br>· 平台标重画：形状从官方图标**矢量化**（网易云：白色一笔画「外圈 + 右上小旗 + 中心小圈」；酷我：橙色 K + 外圈 + 左上蓝音符），用 Catmull-Rom 化成平滑曲线；**底色不抄**红圆底/黄底，换成本项目 `paperElevated` + 一层很淡的品牌色晕<br>· 酷我外圈补齐右下缺口（官方 App 图标那处缺口是「HiFi」角标压出来的，真 logo 是闭合的）<br>· 最新单曲 / 网易歌单：补回信息块（信息在按钮上方）<br>· 发现页两块榜单模块：删掉网易那行「每日更新」，与酷我逐项同构 |
| 本机自测 | swiftc -parse 11 文件 OK；UI 卫生 40 文件 ✅；一套引擎 135 文件 ✅；形状/配色先在 SVG 里按 96pt 渲染核对过（两个标都能认出来、没有自交破洞） |
| 包文件 | `JZ-Music-v2.4.211-fa547f3-r422-ios-unsigned.ipa`（4,546,484 B / sha256 `819e17a7…`），已归档 `releases/` |
| 主二进制 | 17,321,808 B / sha256 `5ddb6f44…`，与所有历史包不同 ✅ |
| 包内证据 | 新符号 `SongActionRow` / `ChartPlatformMark` / `BrandMarkShape` / `BrandMarkRingShape` / `SongHeaderStack` 都在；旧模板参数 `metaText` 已不在 ✅ |
| 出包 | CI **#412**（main）logic tests + build 双绿，16:03 已发群 |

> 说明：为这一版推过三次 CI（#409 / #410 / #411）都在出包前**主动取消**（改到一半发现还差东西），群里只发出过 #412 这一包。

### v2.4.210 / 388 · 头部改成「零件 + 每页定制」：酷我/网易两榜同脸（平台标在播放全部前）、B站期数完整且同排、我的歌单封面卡（方案 B）+《雨爱》断言

> ⚠️ 已被 **v2.4.211** 取代：本包漏回「最新单曲 / 网易歌单」两处信息块（详见上一节）。已装 2.4.210 的话请换 2.4.211。


| 项 | 值 |
|---|---|
| 包内版本 | 2.4.210 / 388 |
| 包文件 | `JZ-Music-v2.4.210-6b3a2cc-r408-ios-unsigned.ipa`（4,535,251 B / sha256 `30611df1…`），已归档 `releases/` |
| 主二进制 | 17,280,648 B / sha256 `62e6f584…`，与所有历史包不同 ✅ |
| 包内证据 | 新符号 `SongActionRow` / `ChartPlatformMark` / `SongHeaderStack` / `SongHeaderCaption` / `SongHeaderSearch` 都在；旧模板参数 `metaText` 已不在 ✅ |
| 出包 | CI **#408**（main）logic tests + build 双绿，15:42 已发群 |
| 本机自测 | swiftc -parse 11 文件 OK；mini 断言 **4/4**（雨爱四连）；UI 卫生 40 文件 ✅；一套引擎 135 文件 ✅；pbxproj 318 对象 ✅；CI 编译 **#407**（audit-check 分支，只编译不发群）✅ |
| 实机验证 | 待老板：①酷我/网易两榜头部是同一张脸，平台标在「播放全部」前、按钮靠左不再空一块 ②B站期数胶囊**完整**且与两键同一行 ③我的歌单：封面 + 歌单名 + 信息完整，两个键也完整 ④《雨爱》播的是杨丞琳原唱，列表里不再出现「(高品质男声)」 |

**老板（12-10 15:07 文字）**

> 放弃 session-7518a168… 中完全全局的改动，改用部分全局部分定制的方式，这样主题大概一样但是每个页面又有特色区分，
> 一些按钮的默认设置比如随机的设定，播放全部的设定，定位的设定要保持不变
> 酷我热歌榜和网易热歌榜这两个模块的 UI 界面，功能模块等各个方面都保持一致，除了歌曲不一样之外
> 现在不是播放全部前有一个空隙吗，做一个类似下载页和我的收藏页那样的一个整块方形小标志 logo 放前面，
> 酷我的用酷我的 logo，网易的用网易的 logo；B站不管保持现状，不过得把不同期的筛选按钮文案显示完整且要和播放全部/随机同一行
> 我的歌单：既想要让播放全部和随机按钮显示完全，又想让歌单的信息显示完整

**判断（为什么上一版的「完全全局」不成立）**

- 毛病不在"共用"，而在**布局也被模板决定了**：`extra` / `leading` / `metaText` / `showsPlayAll`
  四个开关替 9 个页面决定"谁在按钮左边、谁在按钮上面"。加第 5 个页面就要给模板加第 5 个开关。
- 208 里那块"空隙"的真因：页面把 `HStack { Spacer(); 两个键 }` 当成标题塞进模板，模板外层又有一个
  `Spacer()` —— 两个可伸缩 Spacer 平分剩余宽度，按钮就停在中间偏右。

**改动**

1. `SongListHeader.swift` 拆成零件：`SongActionRow`（`[前置件] 播放全部 随机`，永远靠左）/
   `SongHeaderCaption` / `SongHeaderSearch` / `SongHeaderStack`（只管间距与纸底）；删掉那套全局模板。
   按钮行为、搜索、定位、行样式、间距仍然只有一套。
2. 新增 `ChartPlatformMark`：44pt **自绘**平台标 —— 酷我蓝底白 K、网易红底白音符
   （仓库没有官方 logo 素材；不塞官方图，深色底也清楚，零体积）。文字用相对字号 + `minimumScaleFactor`
   收进方块，跟随 Dynamic Type。
3. 酷我热歌榜 / 网易热歌榜：**同一张脸**，只换标与文案里的平台名。
   副行统一「共 N 首 · XX官方榜 · 每日更新」；网易导航固定写「网易热歌榜」
   （以前取接口榜名，进页面先显示「网易热歌榜」、加载完跳成「热歌榜」）。
4. B站：期数胶囊从"按钮靠右、胶囊靠左"改成与两个键**相邻同一行**，`minimumScaleFactor(0.85)`
   空间不够时等比缩小、**不省略**；按老板要求不加平台标。
5. 我的歌单（方案 B）：96pt 封面 + 歌单名（≤2 行）+「N 首 · 平台 · 创建者」（≤2 行）+ 按钮 + 搜索，
   文案一个字没改，只是允许折行——导航栏那种单行标题放不下长歌单名。
6. 我的收藏 / 歌单详情：去掉 **16+16 双份**左右边距（以前内容比下面搜索框还多缩进一格）。
7. 其余：最新单曲 / 网易歌单 / 歌单详情接新零件；歌手页本来就是自拼头部，未动。
8. `SelfTest` 补《雨爱》三条断言（版本类 / 同曲判定 / 原唱不被误伤）；
   新增 `tools/dev/r395_mini_assertions.swift`（四连，本机 4/4）。

**边界**

- 未动：`PlayAllButtons` 行为与外观、定位、搜索、行样式、取流链、下载页
- 209 那笔里的版本闸（`NameMatch.variantCJK` 的「男声/女声」「高品质/母带」）**保留**，本次只补断言
- 风险：9 页头部重写，观感只能真机过；B站一行宽度很紧（375pt 屏约 334/343）；
  品牌色块可能和「纸 + 朱红」主题打架（不满意可改淡版：白底 + 彩色符号）
- 未验：真机（本机无模拟器）；我的歌单吸顶头部变高（多了 96pt 封面）后的滚动可视面积

### v2.4.209 / 387 · 头部改成「全局模板」（按钮永远靠左、前面不放任何信息）+ 期数胶囊显示全且同一行 + 男声翻唱被版本闸拦

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.209 / 387 |
| 本机自测 | swiftc -parse 全部改动文件 OK；同清单编译 BUILD_EXIT=0；mini 断言 **39/39**；一套引擎闸 ✅；UI 卫生 40 文件 ✅ |
| 实机验证 | 待老板：①各页「播放全部/随机」都在最左、前面没有任何文字 ②B站榜期数胶囊**完整显示**且与两个键同一行 ③《雨爱》播的是杨丞琳原唱、列表里不会再出现「(高品质男声)」 ④酷我榜底色和其它页一致 |

**老板（12-10 14:41 截图 + 14:47 文字）**

> 播放全部和随机设置为靠左，现在这个样子很丑
> 我们 session-7518a168… 对话中展示的《雨爱》是不带（高质量男声）这几个字的，所以你需要查看接口返回的
> 是否确实是带这几个字的，如果是那说明我们拿到的歌曲还是错的，如果不是，那么说明从接口返回到展示这一链路有问题
> 我的歌单中，播放全部按钮前还有信息，且按钮要重新靠左，你需要改的是全局模板，然后应用到全部，现在依然有部分不是全局生效的
> Bilibili全站音乐榜中点击查看全部后，不同期的那个筛选按钮也没有显示全，我要显示全且还和播放全部以及随机在同一行

**取证**

- **接口实测**（各 1 次，串行）：网易 `雨爱/杨丞琳/260s`（干净）；酷我**第 6 条就是 `雨爱 (高品质男声)/杨丞琳`**
  → 接口确实返回了这条男声翻唱，是"挑哪条"的问题，不是展示链
- 我的版本闸只认「男声版 / 女版」，`(高品质男声)` 不含那三个字 → 漏网；`高品质` 也不在标记表里
- 全局模板：9 个页面各自把「名字/计数」放在按钮左边（或自己拼按钮），所以只有部分页面靠左

**改动**

1. `NameMatch.variantCJK`（全局版本闸）补两组标记：
   · `lang` 加「男声 / 女声」；· 新增 `quality`：高品质 / 高音质 / 高保真 / 至臻 / 母带
   → `雨爱 (高品质男声)` 现在会被判为"多出版本类"直接拒，原唱那条才会被选中
2. `SongListHeader` 改成**唯一的全局模板**（取代各页自拼）：
   · `extra` —— 页面自己的信息块（封面/标题/副行），**永远渲染在按钮上方**
   · `leading` —— 与按钮**同一行**的前置控件（B站榜的期数胶囊），`fixedSize` 不截断
   · 按钮行只有「播放全部 / 随机」，**靠左**；`metaText` 靠右（"共 N 首"这类）
3. 9 个页面全部改用模板：B站榜、酷我热歌榜、网易热歌榜、网易歌单、我的歌单、最新单曲、歌单详情、我的收藏（我的歌单/最新单曲等页面原本把「名字+副行」放在按钮左边，现在信息块上移、按钮回到最左）
4. B站榜：期数胶囊从"自己一行"移进模板 `leading` 槽 → 与两个键同一行、完整显示

**边界**

- 未动：取流链、身份判定（除版本闸新增标记）、播放/队列、下载
- 风险：`quality` 标记会让"高音质/母带"这类重制版在全局都被当成版本类（与"只放原曲"一致，但少数以"母带"命名的正式发行可能被拒）
- 未验（需真机）：9 个页面头部在窄屏下的换行；期数胶囊在超长期数名时是否仍完整

### v2.4.208 / 386 · 显示=实际取流那条（根治雨爱）+ 榜单页底色统一 + 删重复标题 / 按钮按 HIG 重排

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.208 / 386 |
| 本机自测 | swiftc -parse 全部改动文件 OK；同清单编译 BUILD_EXIT=0；mini 断言 **35/35**；一套引擎闸 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①B站榜《雨爱》行的封面/歌名/歌手，与播放页完全一致（听到的就是看到的）②酷我热歌榜不再是纯黑整页，和网易/B站同底色 ③各榜单顶部不再重复显示名字 ④播放全部/随机 两个键位置、字号、高度统一 |

**老板（12-10 14:24 录屏 + 文字）**

> 现在杨丞琳的《雨爱》又变成了错误的音乐，歌曲和封面歌曲信息完全不一致，重复的问题，重点
> 其次，榜单歌曲列表页偶尔出现了颜色和背景不一致的情况
> 再次，每个榜单中明明最上面居中写了名字，但是播放全部前面还是多余的放置了名字，这个没有必要直接删，
> 然后用相关 skill 把播放全部和随机的位置排版字体大小重新调整

**录屏取证（41s，逐帧 + 像素取样）**

- 3.3s B站榜：定位已出现 ✅、第 5 名《海阔天空》不再误标"没找到原曲" ✅
- 10.0s 第 18 名「雨爱 · 杨丞琳 · 思绪回到那年秋」→ 11.3s 播放页「雨爱 · 杨丞琳 / 128kbps · **缓存** / -4:21」，
  听到的是另一条录音
- 像素取样：酷我热歌榜整页 `(0,0,0)`，网易/B站是纸色 `(15,14,12)` → 上一轮删外壳时把 `.background` 一起删了

**根因（三条）**

1. **雨爱**：前两版是「显示取榜单、取流取候选」。只要候选挑错一条（翻唱/盗版），
   界面显示的是榜单那张封面，耳朵听到的是另一条——两边永远对不上，而这已经第三次。
2. **底色**：页面底色原来由每个页面自己挂 `.background`，这轮迁移 3 个页面时漏掉 → 纯黑。
3. **重复标题**：酷我/网易榜单页头部自己又画了一遍榜单名，而导航栏已经居中显示。

**改动**

- `TrackSeedMatch.rebuild`：**显示身份一律取"实际取流的那条"**（歌名/歌手/专辑/封面），
  只有它没封面时才用榜单图兜底 → "看到的"= "听到的"，这一类问题永久消失；
  解析挑错也会立刻在列表里暴露（直接显示那条真名），而不是靠耳朵发现
- `BiliChartView` 行：解析完成后直接用解析结果渲染（歌名/歌手/专辑/封面），没解析出来才显示榜单信息
- `SongCollectionScaffold`：页面底色统一在骨架里挂一次（`Tokens.Palette.paper`）
- 酷我热歌榜 / 网易热歌榜：删掉头部重复的榜单名与副行，只留两个键
- `PlayAllButtons`：按 HIG 复核——可点区域 **44pt**（原来 compact 只有 30pt）、
  文案 `.subheadline.semibold`、图标 `.footnote.semibold`、间距 6pt；主键实心朱红 / 次键描边

**边界**

- 未动：取流链、搜索、下载、队列、其它页面布局
- 风险：显示改成真源后，B站榜某些行会显示平台原名的长写法（这是"看到=听到"的代价，
  也是能立刻发现"解析挑错"的机制）
- 未验（需真机）：雨爱现在选到哪条；两个键在窄屏是否仍一行放得下

### v2.4.207 / 385 · 「定位」变成所有榜单/歌单页的通用件 + 列表页壳合并成一套

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.207 / 385 |
| 提交 / CI | 9b003b2（含 4eb726a / b59c4cc）· CI #403 ✅（#401/#402 两次编译红已修） |
| 产物 | JZ-Music-v2.4.207-9b003b2-r403-ios-unsigned.ipa · 4,531,975 B · sha256 0c1c25fc317f5795… |
| 主二进制 | 17,257,016 B · sha256 74753ef61c7609ab…（与所有历史包不同 ✅） |
| 包内证据 | 符号 `SongCollectionScaffold` / `nowPlayingLocator` / `listContent` / `chartRowsSection` 都在 ✅ |
| 本机自测 | swiftc -parse 9/9（改到的全部视图）；同清单编译 BUILD_EXIT=0；mini 断言 35/35；一套引擎闸 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①网易热歌榜右上角有「定位」，点一下滚到正在播放那行并闪一下 ②B站榜（热歌榜+二创榜）右上角也有「定位」 ③网易歌单页同样有 ④酷我热歌榜/最新单曲/歌单/收藏/歌手页与以前一致 ⑤列表滚动、吸顶、行间距没有变化 |

**老板（12-10 文字）**

> 现在定位我发现只有酷我热歌榜才有，网易热歌榜和 Bilibili 全站音乐榜没有，所以定位这个功能也是一个全局功能，
> 只要有榜单这个东西就应该有定位，所以也加上，然后顺便把刚才全局公用的 9 处你建议的合并，共同出一个包

**根因**

「定位」一直不是通用件：`SongLocator` / `LocateNowPlayingButton` / `.locateToast` 三个零件早就有了，
但**每个页面要手接三行**。6 个页面接了，网易热歌榜 / 网易歌单 / B站榜漏了 —— 和这轮之前
"播放列表只有一首"、"随机没复刻"是同一类病：**同一件事靠每个页面自己记得**。

**改动**

- `SongListHeader.swift` 新增两个通用件：
  · `.nowPlayingLocator(locator, current:songs:proxy:)` —— **一条修饰符**接上定位（按钮 + 失败轻提示）
  · `SongCollectionScaffold` —— 列表页统一外壳：`ScrollViewReader` + `List` + 吸顶 + 纸底 + 定位 + 离开清搜索
- 7 个页面改用这套外壳：B站榜、网易热歌榜、网易歌单、酷我热歌榜、最新单曲、歌单详情、歌手页
  · 其中 **网易热歌榜 / 网易歌单从 `LazyVStack` 换成 `List`**（第 84 轮的老教训：懒加载栈上跨行定位会冻结 5–11 秒）
  · 这三个页面因此**第一次有了「定位」**
- 行 id 与定位对齐：B站榜的行 id 用"解析出来的 `Song.id`"，没解析出来的行用榜单条目 id，
  这样定位滚到的一定是正在播放那一行

**没合并的 2 处（如实记）**

- `LibraryView`（我的收藏）：列表上还挂着"回到上次停留位置"（`scrollPosition` + `onAppear` 恢复锚点），
  那不是通用壳的部分；硬塞进去要么给骨架加开关，要么破坏恢复逻辑 —— 建议单独一包处理。
- `MyPlaylistViews`（我的歌单）：toolbar 里有按"有没有歌单"切换的条件分支，同理。

这两个页面**功能与以前完全一致**（都已有定位），只是没换成统一外壳。

**边界**

- 未动：取流链、身份判定、播放引擎、下载、各页面的取数与分页逻辑
- 风险：List 化之后行间距/分隔线依赖 `.songListRow()`，已在每个新 List 的行上补齐（含骨架/空态/无匹配/让位行）
- 未验（需真机）：三处新按钮的定位落点、List 化后的滚动观感

### v2.4.206 / 384 · B站榜「播放全部/随机」逐行复刻酷我+网易热歌榜 + 歌名判据回到全局口径

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.206 / 384 |
| 提交 / CI | 0ed84f7（含 124e667 / 51e6ce5）· CI #400 ✅（#398 手工取消、#399 编译红已修） |
| 产物 | JZ-Music-v2.4.206-0ed84f7-r400-ios-unsigned.ipa · 4,574,916 B · sha256 a3b112b3e0c7e605… |
| 主二进制 | 17,639,488 B · sha256 2fd7cacfa0d7b362…（与所有历史包不同 ✅） |
| 包内证据 | 符号 `TrackSeedResolver` / `BiliChartResolveCache` / `playAllAction` 都在二进制里 ✅ |
| 本机自测 | swiftc -parse 6/6；同清单编译 BUILD_EXIT=0；mini 断言 **35/35**；一套引擎闸 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①「随机」抽一首直接播、**不打开播放页**、停在榜单看悬浮条 ②「播放全部」从第 1 名起播并打开播放页 ③热歌榜第 05《海阔天空》能播、不再出现「没找到原曲」 ④行副行只有「歌手 · 专辑」，后面没有任何附加文字 |

**老板（12-10 12:54 录屏 + 文字）**

> 播放全部和随机按钮的功能完全复刻酷我热歌榜和网易热歌榜的
> 随机按钮不用弹出来播放页
> 其次，海阔天空就在那里放着，不可能取不到歌一定是有问题的，且取流播放不是用的全局的吗，全局怎么可能找不到
> 海阔天空专辑后还写着：没找到原曲，我们的格式是第一行歌名，第二行歌手+专辑，用"·"分割没问题，但是到此为止了，后面不要加任何东西
> 请你完全参考网易热歌榜和酷我热歌榜去调整，不一样的只是歌曲信息榜单而已，剩下的其他功能完全一致

**录屏取证（31s，逐帧）**

- 9.5s 热歌榜 第234期 20 首：第 05 名「海阔天空 · Beyond · 乐与怒 · **没找到原曲**」——四家都有的老歌被判无源
- 3.5s / 17s / 25s 悬浮条先后是「海屿你」「雨爱」「Call your name」——随机起点已经不再固定第 1 名（上一包的修复生效）

**根因（两处，都是我前两包引入的）**

1. **《海阔天空》误杀**：我把"平台标注的原唱/翻唱"当成**一票否决**，又把歌名判据写成
   "身份键必须完全相等"。平台标注本身会错（原唱被标成翻唱、或指向别的条目），
   而"完全相等"对 `BEYOND / Beyond（黄家驹）` 这类写法也太窄 → 整首歌被判"没找到原曲"。
2. **随机没复刻**：两榜的随机是 `player.replaceQueue(list, shuffle: true)`（**不打开播放页**、不记播放）；
   我这边自己写了一版"随机 = 起播 + 开播放页"，行为自然不一致。

**改动**

- 歌名判据改回**全局 `NameMatch.titleEvidence`**（v2.4.117 定的口径：完全相同 / 短名≥4字被包含 / 相似度≥0.75），
  版本类、歌手两道硬闸不动；
- 平台原唱标注从"一票否决"改成**排序垫底**（`grade`：原唱 0 / 无标注 +1 / Live +2 / 翻唱 +4），
  永远是"先挑原唱，实在只有翻唱才用翻唱"；
- 搜索加一层兜底：前几档都搜不到时**只搜歌名**（歌手闸仍在，不放宽身份）；
- 播放全部 / 随机 / 点行**逐行复刻两榜**：
  · 播放全部 → `play(visibleSongs, at: 0)`：记一次播放 → `RowTap.afterHighlight` 里起播 + 打开播放页
  · 随机 → `player.replaceQueue(visibleSongs, shuffle: true)`：**不打开播放页、不记播放**
  · 点行 → `play(visibleSongs, at: index)`
- 行副行恢复为「歌手 · 专辑」，**后面不加任何东西**（去掉"没找到原曲"标注）
- 进页面 `prepare()` 预解析整期，点播放时队列就是整期（不再"先播一首慢慢补"）
- 按钮边界：进页面预解析还没出第一批时，「播放全部」走"先解析再起播"兜底、「随机」只踢一下解析——**任何情况下随机都不打开播放页**

**边界**

- 未动：取流链、播放引擎、下载、酷我/网易两个榜单页（它们本来就是参照物）
- 未验（需真机）：《海阔天空》现在能否选到官方那条；`Beyond（黄家驹）` 这类写法的实际命中

### v2.4.205 / 383 · B站榜随机真随机 + 播放页弹出瞬间不再"没有歌" + 淘汰"跳过 N 首"提示

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.205 / 383 |
| 本机自测 | swiftc -parse 6/6；同清单编译 BUILD_EXIT=0；mini 断言 **31/31**（新增 3 条随机起点）；一套引擎闸 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①二创榜点「随机」不再是第 1 名（且不会抽到正在播的那首）②点「播放全部/随机」播放页弹出瞬间不再出现"没有歌曲/跳过 N 首"③热歌榜 + 二创榜各验一遍④行上出现"没找到原曲"的那些才是真没源 |

**老板（12-10 12:39 录屏 + 文字）**

> 播放全部和随机按钮也都该是全局通用的，现在酷我和网易榜单都是对的，但是这个 Bilibili 新模块随机还是和播放全部一样
> 且，有个很不起眼的 bug，当我从热歌榜点击全部播放或者随机会在播放页弹出来那一瞬间显示读完 30 首没有歌曲，
> 切换到二创榜单点击播放全部或者随机也是同样的 bug

**录屏取证（52s，逐帧）**

- 0.8s 二创榜点「播放全部」→ 1.0s 播放页弹出，播的是第 01 名「要抱抱」（319kbps 缓存）
- 12s 切到网易热歌榜（对照：那一页的「播放全部/随机」是分开的两种行为，随机不会固定第 1 名）
- 26.7s 切到热歌榜 第234期 20 首 → 29.4s 回列表时 mini 条是「Call your name」（热歌榜第 01 名）
- 32s 回二创榜点「播放全部」→ mini 条又是「要抱抱」（第 01 名）
- 结论：两个按钮都从第 1 名开始（`startAt: 0` 写死）；而"读完 30 首却没有歌"是**先播一首、其余 29 首才在后台补**
  的那段过渡态（队列当时只有一首），补完/失败时又弹了一条"跳过了 N 首"

**根因**

1. `playAll(shuffle:)` 两个分支都传 `startAt: 0`，`shuffle` 只是起播后切了播放模式——起点从头到尾没变过
2. 点播时是"先解析点中那首 → 起播 → 剩下 29 首后台一批批 append"：
   播放页弹出那一刻队列里只有 1 首，队列里没解析完的又被算成"跳过"，于是同时出现
   "队列像空的"和"跳过 N 首"两种观感

**改动**

- `BiliChartPlayback` 新增 `prepare(items:onProgress:)`：**进页面就在后台把整期解析好**（3 路并发、写缓存），
  同时把"没找到原曲"的条目 id 回调给界面
- `play(...)` 改成按"从起点开始的榜单顺序"用**已解析好的整期**一次组队列，只有预解析还没跑到的少数条目才后台 append
- 随机走**全局唯一口径 `ShuffleStart`**（和收藏/搜索/其它榜单同一套语义：整期里随机、不抽正在播的那首）
- **淘汰"跳过 N 首"提示**：解析失败改成行上标注「没找到原曲」（副行里，看得见、不打断）；
  只有"你点的那一首真没搜到"才给一条 1.4 秒轻提示
- 离开页面取消预解析任务（`onDisappear`）

**边界**

- 未动：取流链、`TrackSeed` 身份判定、播放引擎、下载、酷我/网易两个榜单页（它们本来就是对的）
- 代价：进 B站榜页面会多一轮后台解析（有缓存，切期才重新跑）；换来点播瞬间队列就是完整的
- 未验（需真机）：预解析在弱网下要多久；两个榜「随机」的实际观感

### v2.4.204 / 382 · 点击特效演得完 + 冒充原唱的翻唱被拒

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.204 / 382 |
| 提交 / CI | d7dab5a · CI #396 ✅ |
| 产物 | JZ-Music-v2.4.204-d7dab5a-r396-ios-unsigned.ipa · 4,561,412 B · sha256 3461423a025a74b3… |
| 主二进制 | 17,582,392 B · sha256 033b4065e4a18b50…（与全部历史包不同 ✅） |
| 出包闸 | check_ipa_identity → 与所有历史包都不同 ✅；包内证据「首没找到原曲，已跳过」在二进制里 ✅ |
| 本机自测 | 同清单编译 BUILD_EXIT=0；mini 断言 **28/28**（新增 5 条翻唱/版本版判定）；一套引擎闸 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①点任意一行，按压高亮**演完**再弹播放页（连续点也成立）②二创榜《雨爱》播的是杨丞琳录音室原版 ③两个榜各点一次「播放全部」，确认只有轻提示、不弹窗、不关播放页 |

**老板（12-10 12:18 录屏 + 文字）**

> 我的点击特效在点击过一次之后，显示不完，播放页就开始提前弹上来
> 二创页的《雨爱》播放的歌曲是错的，歌曲文件很明显是盗版的
> （追问后确认：音质很烂，**不是杨丞琳原唱**，但确实是《雨爱》这首歌）

**根因（两处）**

1. **点击特效被截断**：v2.4.203 加的解析缓存让"点第二遍"变成瞬时完成，
   `player.play` + `router.showPlayer` 立刻执行 → 行里的按压高亮当场被清掉。
   全球口径本来就有 `RowTap.afterHighlight`（高亮演完再动全局对象），这条路径没用它。
2. **《雨爱》播成盗版翻唱**：它歌名对得上、歌手字段也被标成杨丞琳，
   版本闸（看标题里的 Live/DJ…）/歌名键/歌手三道闸全部放行。
   能分辨的只有**平台自己的标注**：真原唱至少有一家标 `original`，冒充的标 `cover`（别人翻的）
   或 `variant`（现场/伴奏/节目版）——而这道标注从来没进过解析链。

**改动**

- `BiliChartPlayback`：起播 + 开播放页放进 `RowTap.afterHighlight`（全局唯一延时口径，与其它列表一致）
- `TrackSeedMatch`：
  - 新增两条拒收：平台标 `cover` → 直接拒；榜单是裸名原唱、候选被标 `variant`（Live/伴奏/节目版）→ 拒
  - `grade` 从"只看歌手"改成"歌手是否完全一致 + 两个加分项（平台标原唱 / 专辑一致）"，
    同一批候选里**先挑被标原唱、专辑对得上的那条**
- mini 断言从 23 条加到 28 条（真原唱要收、翻唱要拒、榜单自己是 Live 时不误杀）

**边界**

- 未动：取流链、播放引擎、下载、缓存策略、其它榜单页
- 风险：`original` 标注来自平台投票，个别冷门歌可能没有标注（= 不罚分，不影响收录）；
  若某首歌**全网只有翻唱**，现在会"没找到原曲"而不是拿翻唱凑数（这是老板定的口径）
- 未验（需真机）：雨爱是否选到官方那条；两个榜"播放全部"的跳过数量

### v2.4.203 / 381 · 「跳过 N 首」不再弹窗、点歌不再重搜整期

| 项 | 值 |
|---|---|
| 包内版本 | 2.4.203 / 381（`build.gradle.kts` + pbxproj 4 对字段都已改） |
| 本机自测 | swiftc -parse 6/6；一套引擎闸 ✅；UI 卫生 40 文件 ✅；mini 断言 23/23（与 v2.4.202 同一套，本包未改判定口径） |
| 实机验证 | 待老板：①点任意一首（二创榜 + 热歌榜**都要**）不再弹任何弹窗、播放页不被关 ②同一期点第二首歌明显变快（第二次不联网） ③只有「播放全部/随机」才可能出现一条 1.4 秒自己消失的轻提示 |

**老板（12-10 12:00 录屏 + 文字）**

> 明明取流取到了歌曲，且和封面歌曲信息一致，为什么要给我自动弹出跳过，关闭了播放页，
> 而且每一首都是在二创歌曲里，热歌榜倒是没有遇到但是不敢肯定，所以都要检查一遍

**录屏取证（33s，逐帧）**

- 1.2s 点第 10 名「咏春」→ 2.4s 播放页；4.2s 回列表；5.0s **弹出模态框「整期 30 首里 1 首没找到原曲，已跳过」**
- 16s 点「我乘着风飞过来」→ 320kbps 命中缓存；19.8s **再次弹同一个模态框**
- 3s/9s 播放页「勇气 · 梁静茹」封面正常、名字干净（v2.4.202 的身份修复有效）
- 结论：不是取流/身份的问题，是**我把"不再静默跳过"做成了模态弹窗**，而且点任何一首歌都会触发

**根因（两处，都是 v2.4.202 引入的）**

1. `BiliChartView` 用 `.alert(...)` 承载提示：模态框打断操作，并且把刚弹出的播放页顶掉
2. `BiliChartPlayback` 点**单行**也会解析整期 29 首（没缓存），其中任意一首失败就报一次；
   同一期点第二次仍从头再搜一遍 → 反复搜、反复弹

**改动**

- `BiliChartView`：`.alert` 改成 `ToastView` 轻提示（1.4 秒自动消失、不吃点击、不关播放页）
- `BiliChartPlayback`：新增 `reportSkips`——只有「播放全部 / 随机」传 true；
  **单点一首歌一律不提示**（老板：点了歌就放歌）
- 新增 `BiliChartResolveCache`（进程内，按 `music_id`）：同一期只解析一次，点第二首秒开；
  **只缓存成功**，不缓存失败（网络抖一下不该让一首歌永久不可播）
- 两个榜（热歌榜 / 二创榜）走的是同一段 `play(at:)` / `playAll` 代码，只有条目数不同
  （二创 30 / 热歌 20），所以这个修复对两个榜同时生效

**边界**

- 未动：取流链、身份判定（`TrackSeed`/`NameMatch`）、播放引擎、下载、其它模块的提示机制
- 未验（需真机）：两个榜各点一遍"播放全部"后实际"跳过"数量；缓存命中后的点击耗时

### v2.4.202 / 380 · B站榜与识曲统一走全局引擎（一套引擎）+ 静态闸

| 项 | 值 |
|---|---|
| 提交 | 见 `git log`（本轮） |
| CI | 推送后自动跑（logic tests → 工程/界面/一套引擎三道闸 → 编译 → 出包闸） |
| 包内版本 | 2.4.202 / 380（两处都已改：`build.gradle.kts` + pbxproj 的 4 对字段） |
| 本机自测 | swiftc 同清单编译 BUILD_EXIT=0；mini 断言 23/23；一套引擎闸门 ✅；UI 卫生 40 文件 ✅；pbxproj 318 对象 ✅ |
| 实机验证 | 待老板：①B站榜点「勇气」= 同名干净版、封面不空、播放页与榜单同一首歌 ②点「我乘着风飞过来」不再变成 DJ 阿若版 ③识曲点任意一首，播放列表是该列表（不是 1 首） |

**老板（12-10 11:21 两条录屏 + 文字）**

> 新模块 Bilibili 中封面和歌名显示的信息和拿去请求的信息不一样，导致找不到歌跳过了。
> 封面和歌名以及歌手的信息和用 API 请求取流的歌曲要完全能对得上，要一致，
> 这个问题我们之前犯过，这个改动也要是全局可以应用的才行。
> 听歌识曲的播放列表依旧只有一首，已经 3 次了……这些重复出现的问题，需要根治，
> 全局的一些设置要应用到该音乐软件的所有模块。

**录屏取证（42s + 10s，逐帧）**

- 0s 二创榜第 56 期 30 首；15s 点第 06 名「我乘着风飞过来 / 洪辰,宁恒宇」
- 18s 播放页变「我乘着风飞过来 (DJ 阿若版)」——榜单是原唱，播成了 DJ 版
- 3s/10s 点第 08 名「勇气 / 梁静茹」，播放页是「勇气-《侠女闯天关》电视剧片尾曲 | …」，
  封面空白、时长 `--:--`——显示与取流是两条记录
- 10s 尾帧停在识曲页，「最近识过」5 条

**根因（同一个病：新模块自己造了一套）**

1. `BiliChart.swift` 手写 `same()`：歌名 `contains` 互含即算同一首，绕过 v2.4.117 立的全局身份引擎
   → DJ 版、带剧名的长名都能过闸；且"谁先过闸用谁"，不排身份
2. 榜单行画的是 B站 的 `title/singer/cover`，播放交给另一条 API 记录 → 显示与取流两套身份
3. `BiliChartPlayback` 用 `compactMap` 把解析失败的条目**静默丢出队列** = 老板说的"跳过了"
4. `RecognizeView.play()` 走 `player.playSingle(song)` = `play(queue: [song])`，三个入口全走它
   → 播放列表永远 1 首。`cadac57` 那次"播放范围统一"是逐个手改 8 个页面，识曲不在名单里，
   且没有闸门 → 同一个 bug 换个月又长出来

**改动**

- 新增 `Services/TrackSeed.swift`：榜单条目 → 可播 Song 的**唯一**解析器
  （复用 `SearchQueryVariants` 搜索词 + `NameMatch` 版本闸/身份键/歌手 + 身份优先排序）
  显示身份取榜单、取流身份取真源 → 列表/播放页/队列/下载/缓存看到的是同一条歌
- `BiliChart`：删掉自己那套 `same()`，改调 `TrackSeedResolver`；解析失败不再静默吞，
  整期跑完报「跳过 N 首」
- `PlaybackRules` 新增 `QueueScope`：点行 = 这一列当队列；识曲三个入口改走它
- `tools/ios/check_engine_hygiene.py`（新，已进 CI）：R1 禁单曲岔路 / R2 禁绕过全局身份挑歌 /
  R3 禁再新增一套歌名归一化
- 重构（老板批准 A 案，只合并底座、不动阈值）：`CoverResolver` ×3、`SourceAdapters` ×1
  的手拼「歌名 空格 歌手」统一改成 `Song.searchKeyword`
- `docs/ios/ONE-ENGINE.md`（新）：唯一引擎地图 + 5 套歌名口径"为什么不能合并"的对照表
- 断言：`tools/dev/r394_mini_assertions.swift` 23 条（DJ 版被拒 / 剧名长名被拒 / 同名收 /
  繁简全角收 / 歌手零交集拒 / 改写后 platformID 不变 / 队列整列）

**边界**

- 未动：`AudioPlayer` 播放/预取/切歌、`DownloadManager`、`URLResolver`、`SearchService` 内部、
  `NameMatch` 任何阈值、下载/左滑/收藏/歌单/导航
- 未验（需真机）：B站榜实际能播多少首、识曲整列切歌手感

### v2.4.201 / 379 · B站榜一行头部 + 整期队列 + 全局预取/封面修复

| 项 | 值 |
|---|---|
| 提交 | aaa3bd1 |
| CI | #393 ✅（attempt 2；attempt 1 又是 macOS 跑机容量不足） |
| 产物 | JZ-Music-v2.4.201-aaa3bd1-r393-ios-unsigned.ipa · 4,551,418 B · sha256 5cea2d7f5bc603c6… |
| 主二进制 | 17,564,888 B · sha256 087fe4c2699bafe7…（v2.4.200 是 17,577,176 B / 94de4a90…，不同 ✅） |
| 包内版本 | 2.4.201 / 379 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | swiftc -parse 9/9；UI 卫生 40 文件；CI logic tests success |
| 实机验证 | 待老板：①期数+两键一行 ②发现页点行=整期队列 ③切歌封面立刻换 ④我的歌单切歌不再干等 ⑤点歌无菊花 |

**老板（12-10 01:07 录屏 + 文字）**

> 期数筛选框和"播放全部/随机"被挤到两行，要放一行（可以压按钮，但文字要完整）
> 发现页点 B站模块后播放列表只显示那一首 —— 老问题，要全局解决
> 同步做 P3 全局无缝 + 修 bug：录屏复现"我的歌单无法秒切"和"切歌不换封面"
> 点歌不需要加载菊花，播放页直接弹出

**录屏取证（153s，逐帧）**

- 1:53 歌名/歌手已换「ギターと六月の花束」，封面仍是上一首「Believe in you」
- 2:16 封面变占位音符，且不再恢复（MP3 / 预取 / 音质待测，0:00 / -3:22）

**根因**

1. 一行问题：期数胶囊与 `PlayAllButtons` 分属两个 Section 行
2. 队列只有一首：发现页点行时用 `play([song])`，把"点中的那首"当成了整份队列
3. 预取不生效：时长未知时 `remaining = 0 - currentTime` 恒为负，20~30 秒窗口永远命中不了；且预取失败一次就放弃
4. 封面不换：`loadCover` 换歌时没清旧图；新图加载失败没有重试/兜底

**改动（全部落在共享层）**

- `PlayAllButtons(compact:)`：只缩内边距与高度，字号文字不动；其余 10 个调用点默认值不变
- `BiliChartPlayback`（新）：先播点中那首 → 其余 3 路并发解析 → `appendToQueue` 补进同一队列；发现页与详情页共用
- `AudioPlayer`：时长未知时"已播 ≥60 秒"兜底触发预取；预取失败 5 秒后重试一次
- `CoverImageCache`：封面加载失败 400ms 重试一次；最后兜底直接用 `song.picURL`
- `NowPlayingView`：换歌当下先清 `coverImage`
- B站榜：点歌去掉菊花；期数+两键合并一行

**说明**

- 队列/预取/封面三处修复都在全局层，后续新模块只要复用这三条路径即可，不需要各写一遍
### v2.4.200 / 378 · B站榜行距对齐 SongRow + 发现页点行直接播 + 补本页搜索/点击特效

| 项 | 值 |
|---|---|
| 提交 | d88415b |
| CI | #392 ✅（一次过） |
| 产物 | JZ-Music-v2.4.200-d88415b-r392-ios-unsigned.ipa · 4,553,440 B · sha256 91d5fd35c07b18ab… |
| 主二进制 | 17,577,176 B · sha256 94de4a90c89639ab…（v2.4.199 是 17,526,128 B / deaaeeb1…，不同 ✅） |
| 包内版本 | 2.4.200 / 378 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | swiftc -parse 5/5；UI 卫生 40 文件；CI logic tests success |
| 实机验证 | 待老板：①榜单行是否不再挤 ②点行有无按压高亮 ③发现页点行是否直接播 ④本页搜索/计数是否出现 |

**老板（12-10 00:38 截屏 + 文字）**

> 相比之前酷我和网易点击全部后展示的宽度，现在还是有点略显拥挤
> 在发现页直接点击 Bilibili 全站音乐榜的时候并没有直接播放音乐而是跟点开查看全部一样
> 进入榜单后点击没有应用全局点击特效
> 具体还有什么细节是网易热歌榜和酷我热歌榜有的但是 Bilibili 全站音乐榜没有的可以补上

**根因**

- 行距：现有榜单行是 `SongRow` 口径——封面 52（`Tokens.Size.songRowArtwork`）、行高 72（`songRowHeight`）、上下各 4pt；B站行写的是 46 / 56 / 0 → 观感挤
- 发现页行：写成了 `NavigationLink` → 只能跳详情；另两块是 `Button` 直接播
- 点击特效：漏了 `RowTapFlash.shared.flash` + `.tapFlashRow(id)`
- 细节缺口：另两榜详情页有「本页搜索 + N 首计数 + 搜不到提示」，B站页没有

**改动**

- 详情行改为 `SongRow` 同款尺寸/字号（52 封面、72 行高、上下 4pt、`FontRole.songTitle/songSubtitle`）
- 详情行补点击特效：`RowTapFlash` + `.tapFlashRow`
- 发现页模块行：`NavigationLink` → `Button` 直接播；解析期间行尾菊花；搜不到轻提示
- 详情页补 `SongListHeader` 三件套：本页搜索 / 共 N 首 / 播放全部+随机；有搜索词时播放范围=筛选结果（与另两榜一致）
- 补 `ListNoMatchRow` 搜不到提示

**补不了的（客观限制）**

- 收藏爱心 / 平台胶囊 / 时长：都需要先有可播 `Song`，而 B 站接口只给曲目身份、不给音频；解析发生在点播那一刻
### v2.4.199 / 377 · B站榜单版式对齐现有两榜（名次配色 / 行距 / 往期按钮）

| 项 | 值 |
|---|---|
| 提交 | f4cf8ab |
| CI | #391 ✅（attempt 6；前 5 次都是 macOS 跑机容量不足被系统取消，runner 为空、0 step，非代码问题） |
| 产物 | JZ-Music-v2.4.199-f4cf8ab-r391-ios-unsigned.ipa · 4,544,573 B · sha256 c1a83ae4cc10aee3… |
| 主二进制 | 17,526,128 B · sha256 deaaeeb16ef4eb52…（v2.4.198 是 17,434,200 B / c9ecc317…，不同 ✅） |
| 包内版本 | 2.4.199 / 377 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | swiftc -parse 5/5；UI 卫生 40 文件；CI logic tests success |
| 实机验证 | 待老板：①名次配色与酷我/网易一致 ②行距松开 ③往期胶囊按钮可发现 ④两个 tab 不顶边 |

**老板（12-09 22:46，两张截屏）**

> 发现页的数字颜色和酷我以及网易的不一样，我想要保持一致
> 点击查看全部后出现很多UI问题：①每一首歌非常拥挤，可以参考网易云榜单和酷我榜单 ②「往期」这个按钮太隐蔽了且样式也不好看

**根因**

- 模块行自造了一套：灰色单数字、没有 `%02d`、右侧放热度文字 → 与 `DiscoverSongRow`（`%02d` + 前三名朱砂 + 右侧播放图标）不一致
- 详情页行没有 `pageMargin`（`songListRow()` 会把系统内边距清零，行必须自己带）、没有 `minHeight` → 贴边 + 挤在一起；右侧热度被裁
- 「往期」只是一行小字按钮，贴右边缘

**改动**

- 模块行 / 详情行统一为 `DiscoverSongRow` 口径：`%02d` 名次（前三朱砂）、封面 46、`body.medium` 歌名、`caption` 副行、右侧 `play.fill`、行高 ≥56
- 详情行补 `.padding(.horizontal, pageMargin)`；列表用 `songListSurface()`
- 「往期」改成胶囊按钮 `第N期 · 日期 ▾`（带边框 + chevron）
- 两个大按钮换成 `TextSegmentedTabs`（歌单广场同款）
- 行尾「万热」暂时去掉（拥挤/截断主因）；数据仍在模型里

**已知**

- 飞书群那次「发到飞书群」步骤报 success，但群里那一条没拉到（本包改用 CI artifact 下载）—— 待查
### v2.4.198 / 376 · 发现页接入 B站全站音乐榜（热歌榜 / 二创榜，只放原曲）

| 项 | 值 |
|---|---|
| 提交 | f04a27c |
| CI | #390 ✅ |
| 产物 | JZ-Music-v2.4.198-f04a27c-r390-ios-unsigned.ipa · 4,532,552 B · sha256 c4e2f8c7ad8be2b9… |
| 主二进制 | 17,434,200 B · sha256 c9ecc317afb3b4cc…（v2.4.197 是 17,015,008 B / de230122…，不同 ✅） |
| 包内版本 | 2.4.198 / 376 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | 5 个改动文件 `swiftc -parse` 全过；UI 卫生 40 文件；`check_pbxproj` 316 对象通过 |
| 实机验证 | 待老板：①模块位置 ②两个按钮文字完整 ③往期能切 ④点行能播 ⑤播放全部/随机 |

**老板（12-09 22:26）**

> 开始P2，出包

**接口（实测，见 work/bili-music-chart/report.md）**

- 热歌榜 = `list_type 1`（20 条，周五 18:00 换期）
- 二创榜 = `list_type 3`（30 条，周二 18:00 换期）
- `all_period` 取期数、`music_list?list_id=` 取曲目；无登录 / 无 cookie / 无签名 / 无 Referer
- 接口不给音频地址 → 播放走四平台搜索匹配

**改动**

- 新增 `Services/BiliChart.swift`：模型 + 网络（期数缓存 6h、曲目按期缓存）+ `BiliSongResolver`（歌名 + 歌手双匹配，宁可不播也不放错歌）
- 新增 `Services/BiliChartFeed.swift`：发现页模块状态，失败 / 空数据 → 整块隐藏
- 新增 `Views/BiliChartView.swift`：详情页（两个按钮 / 往期 / 播放全部 / 随机 / 行点播）
- `DiscoverView`：模块插在网易热歌榜与歌单广场之间；首屏加载与下拉刷新各加一趟
- `JZMusicHelperApp`：注入 `BiliChartFeed`
- `project.pbxproj`：三个新文件按现有 ID 规律加入（手写工程，已过 check_pbxproj）

**风险**

- 四平台匹配命中率未验证：日语歌 / 多人合唱 / Live 版可能搜不到 → 提示"没搜到原曲"，不凑数
- `mv_cover` 为空的老期会显示占位封面
- 发现页模块行点击是**进详情页**，不是直接播（避免发现页出现转圈行）

**未做**

- P3（全局无缝预取）尚未开始
### v2.4.197 / 375 · 封面取图加全局并发闸（写死 4 张）

| 项 | 值 |
|---|---|
| 提交 | abc69ca |
| CI | #389 ✅ |
| 产物 | JZ-Music-v2.4.197-abc69ca-r389-ios-unsigned.ipa · 4,435,926 B · sha256 029d89cbb66911ec… |
| 主二进制 | 17,015,008 B · sha256 de230122f3ab6d68…（v2.4.196 是 04424057…，不同 ✅） |
| 包内版本 | 2.4.197 / 375 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | UI 卫生通过（39 文件）；服务层改动，无纯逻辑断言 |
| 实机验证 | 待老板：①广场三列下滑仍不闪退 ②封面出现速度能接受（4 路并发）③播放页大图不被列表挤掉 |

**老板（12-09 21:1x）**

> 测试过P1了，没问题，没有闪退，但是不确定别人的手机是否会闪退，因此可以写死一个请求封面的并发数量限制，一次最多请求n个封面，这样就不会导致爆栈闪退了，以后再修改兼容性也会非常好

**现状（不是"没做"，是"只做了一半"）**

- 已有 `ImageDecodeGate`（上限 2）只闸**全图兜底解码**（一张 4000×4000 = 64MB）
- 正常取图链（网络 + 300px 解码）**完全不限并发**：一屏 9 张就是 9 个请求同时起

**改动**

- 新增 `CoverFetchGate`：全 App 封面「网络 + 解码」并发上限 **4**（`static let limit`，写死，只改这一个数）
- `CoverImageCache.image(for:)` 网络分支过闸：30ms 轮询、最多等 10 秒；等不到只放弃本次（下次出现会重试），不标永久失败
- 与 `decode` 同一纪律：**轮询，不用 continuation**（v2.4.194 的崩溃教训）

**风险**

- 4 路并发会让「首屏封面全部出现」略慢；真机若明显变慢，把 `limit` 调到 5–6 即可
- 播放页大图与列表封面共用这道闸，极端情况下播放页大图可能排队
### v2.4.196 / 374 · 歌单广场改一行三列（P1）

| 项 | 值 |
|---|---|
| 提交 | 4536839 |
| CI | #388 ✅ |
| 产物 | JZ-Music-v2.4.196-4536839-r388-ios-unsigned.ipa · 4,435,355 B · sha256 4dfa0096f5c0e8c1… |
| 主二进制 | 17,012,968 B · sha256 0442405774f90889…（与 v2.4.195 的 42f06e22… 不同 ✅，尺寸相同、字节有变） |
| 包内版本 | 2.4.196 / 374 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | UI 卫生通过（39 个界面文件）；纯视图改动，未跑 mini 断言 |
| 实机验证 | 待老板：①三列密度 ②两行标题不被截断 ③播放量角标不糊封面 ④滑一屏不闪退 |

**老板（12-09 20:40）**

> 微调一下我们点击查看全部后的样子，现在是一行 2 个歌单如图1，太大了，变成一行 3 个类似图2

**改动**

- `PlaylistSquareView.columns` 2 → 3 列（第 3 列不留尾间距，与「歌手大全」同款）
- 骨架屏 6 → 9 格（三行铺满，出数据不跳）
- `PlaylistGridCard` / `NeteasePlaylistGridCard` 标题 `subheadline`→`footnote`、副行 `caption`→`caption2`
- 注释「双列卡」→「三列卡」

**风险**

三列后一屏可见封面从约 5 张变约 9 张；v2.4.193 刚修过「广场下滑闪退 = 封面解码并发过高」，本包需重点验证滑动是否复现。

**未做**

- P2（B站榜单模块）、P3（全局预取）尚未开始
- 仓库里 180 个未跟踪临时文件未清理（含 2 个乱码文件名），建议单独一轮加 `.gitignore`
### v2.4.195 / 373 · 定位到正在播放不再卡死：歌曲列表统一 List + 一次定位拆两拍（瞬移到位 → 软弹簧滑进正中）

| 项 | 值 |
|---|---|
| 提交 | dcc1015 |
| CI | #387 ✅ |
| 产物 | JZ-Music-v2.4.195-dcc1015-r387-ios-unsigned.ipa · 4,435,610 B · sha256 6325f1e49183a3e0… |
| 主二进制 | 17,012,968 B · sha256 42f06e22fe9f53de…（v2.4.194 是 16,677,800 B / 8143f714…，不同 ✅） |
| 包内版本 | 2.4.195 / 373 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅；包内有 `LocateGlide` / `songListRow`（新代码真的进包） |
| 本机自测 | `r84_mini_assertions.swift` 13/13；62+1 文件 swiftc 编译通过；UI 卫生 / 工程结构通过 |
| 实机验证 | 待老板：①歌单第 600+ 行点定位 ≤1 秒且看得见滑行 ②收藏/下载同样有滑行 ③各页吸顶头部与行对齐、行距不变 |

**老板（12-09 17:41，83 秒录屏）**

> 我的收藏和下载定位正常，但定位到滑到那个地方的动画似乎没有。最严重的是我的歌单，
> 播放某一首歌时滑动到播放的那一首歌会卡死，必须等待。这个问题怎么解决，怎么让定位系统只用一套。

**量出来的现象（不是"看着卡"）**

录屏 2495 帧逐帧差分，两段"画面零变化"：

- `27.63 → 32.97s` **冻 5.33 秒**（画面还停在旧的第 39–44 行）→ `33.1s` **瞬间跳**到第 237–242 行
  → 再 **冻 6.23 秒** 到 39.3s。合计 **11.56 秒**。
- `70.53 → 74.63s` 冻 4.10 秒 → 跳到第 662–667 行 → 再冻 4.37 秒。合计 **8.47 秒**。

冻结时**连迷你条、封面、文字一个像素都不动** → 主线程整段被占，不是"滚得慢"。

**根因（两条，互相独立；此前是"三套系统"）**

| 页面 | 容器 | 定位表现 |
|---|---|---|
| 下载 tab | `List`（系统表格） | 秒到（O(1)，一直没事） |
| 收藏 / 歌单 / 榜单 / 每日新歌 / 歌手页 / 搜索 | `LazyVStack` | 跨度一大就整屏冻结 |
| 收藏页额外一份 `.scrollPosition` 记停留位置 | 第三套 | 与定位抢位置 |

1. **卡死**：`LazyVStack` 为了让 `scrollTo(目标)` 有坐标，必须把中间**每一行都先造出来**。
   跨 200 行就是秒级主线程停顿（真机 16–58ms/行），冻结时画面停在旧内容上。
2. **没动画**：`SongLocator.pin()` 裸调 `proxy.scrollTo`，没有 `withAnimation`；同一位置还
   贴 4 次（0/60/160/340ms）——那是给 `LazyVStack` 落点不准打的补丁，观感就是"瞬移 + 二次拉扯"。

**这一版（一套系统）**

1. **容器统一**：六个页面 `LazyVStack` → `List`。行统一走 `.songListRow()`
   （清内边距 / 行底色 / 分隔线），容器统一走 `.songListSurface()`（plain + 隐藏系统底色）。
   行不再挂 `.id()`：identity 直接用 `ForEach` 的 id（下载页第 42 轮教训：每帧多算身份很贵）。
2. **定位拆两拍**（`Services/LocateGlide.swift`，纯逻辑、CI 钉着）：
   ① 无动画瞬移到「目标上方 7 行」——`List` 上 O(1)，跨多少行都不卡；
   ② 下一拍 `24ms` 后用软弹簧（`smooth 0.38s`）把最后 7 行滑进正中。
   距离本来就近时观感是"轻轻上抬再落定"。**去掉 4 次重贴**（会打断第②拍动画）。
3. **收藏页"回到上次停留"**走同一条 `scrollTo`（不再依赖 `.scrollPosition` 回填），
   点行时另补记锚点。
4. 定位按钮传给定位器的是**筛选后的可见行**：命中行号 = 实际会滚到的行号
   （搜了搜索词时不再"报第 N 首却滚到别处"）。

**回归门**

- 允许改：6 个列表页的滚动容器 + `SongLocator` 的滚动编排 + 收藏页停留位置恢复。
- 未动：`SongRow` 行样式、`SongListHeader` 头部样式、播放/下载/搜索取数链路、下载页。
- 已验：全量逻辑编译（BUILD_EXIT=0）、`r84` 13/13、工程结构、UI 卫生、包内版本与二进制、
  包内新符号。
- 未验（需实机）：`List` 化后的行距/吸顶对齐、行点按反馈、收藏页"回到上次停留"在
  `List` 上是否仍按原样恢复。

### v2.4.194 / 372 · 歌单广场下滑闪退：封面解码限并发 + 退掉全尺寸兜底，翻页加闸，诊断能定位死前现场

| 项 | 值 |
|---|---|
| 提交 | 9d1edb2 |
| CI | #386 ✅ |
| 产物 | JZ-Music-v2.4.194-9d1edb2-r386-ios-unsigned.ipa · 4,379,757 B · sha256 1d4dbc3f4f1bebbd… |
| 主二进制 | 16,677,800 B · sha256 8143f7141ff1c6d8…（v2.4.192 是 16,618,872 B / d37f72f0…，不同 ✅） |
| 包内版本 | 2.4.194 / 372 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅；包内有 `ImageDecodeGate` / `DecodeGauge` / `diagnostics.breadcrumb` |
| 本机自测 | `r385_mini_assertions.swift` 10/10；62 文件 swiftc 编译通过；UI 卫生 / 工程结构通过 |

**老板（12-07 15:33，诊断包）**

> 软件分发给别人后，在歌单广场下滑时 app 闪退了。

**根因（从诊断包读到的事实，不是猜）**

- 崩溃窗口 `15:29:07`（回前台）→ `15:29:11`（重新启动），4 秒内进程消失，中间没有 `→ background`。
- `signal-TRAP/SEGV/ABRT/BUS.log` **四个都是 0 字节**。这四个文件是 `CrashReporter.install()`
  启动时预创建的空文件，handler 只在真收到信号时写 1 字节 + 栈 → **四种信号一个都没触发**。
- 没有 `crash-*.log`（NSException 也没收到）；没有 `perf.log`（主线程没卡）。
- 崩前最后一次内存采样 104MB；历史峰值 188MB（12-02）都没崩。

→ 代码没崩，是**系统直接 SIGKILL**。最可能是下滑时同时解码几十张封面，其中几张走了
`downsample` 里"缩略图失败 → `UIImage(data:)`"的全尺寸兜底（一张 3000×3000 就是 36MB），
峰值顶穿被 jetsam 秒杀。这也解释"自己测没事、发给别人就崩"——别人机器内存更小。

**这一版**

1. `CoverImageCache`：兜底**不再整图解码**。先换 `kCGImageSourceSubsampleFactor` 重试
   （另一条 ImageIO 路径，峰值只有整图 1/16），仍不行才走"解全图 → 立刻缩到 300px"，
   且这一步必须过 `ImageDecodeGate`（同时最多 2 张，**排队不丢弃**，最多等 30s）。
   **封面不降级、不返回占位图**——坏图本来解不出来是事实，不是我们主动放弃。
2. `SquareFeed`：翻页加"已请求页"闸（同一页只请求一次）；第一页 `adopt` 也按 id 去重。
   `dedup` / `merge` / `shouldRequest` 抽成 `KuwoPlaylist.SquareMerge` 纯函数并钉进 CI 断言。
3. **诊断系统重做**（这次"没有栈"的教训）：
   - `SplashView` 改成**先 `reportLastRun()` 再 `mark("splash-start")`**。原来顺序反了，
     `reportLastRun` 读到的是本次刚写的那条 → 两次崩溃都显示"最后阶段=splash-start @本次启动时间"，
     这条证据等于没有。
   - 新增 `诊断/state.log`：**每秒覆盖写**一行现场快照（页面 / 列表条数 / 来源 / 解码闸水位 / 内存）。
     SIGKILL 不给收尾机会，能拿到的"最后一秒"只能靠它。
   - 新增 `诊断/ui.log`：行为面包屑（页面进出、广场翻页开始/结束/失败、解码兜底、排队超时）。
   - 下次启动时把"上次现场"+"上次动作"抄进 `trace.log` 开头，诊断包第一段就能看到死前在干嘛。

**改动面**：`CoverImageCache` / `SquareFeed` / `KuwoPlaylist` / `PlaylistSquareView` /
`SplashView` / `LaunchBreadcrumbs` / `DownloadManager`（CrashReporter 段）/ `SelfTest` / 版本号两处。
**没动**：播放链、下载链、搜索链、共享按钮样式、其它页面。

**请验三条**

1. 歌单广场**一直往下滑**（跨 3 页以上、来回滑）不再闪退；
2. 封面**照常显示**（不出现空白/占位）；
3. 真再闪退的话，诊断包里 `trace.log` 开头会有
   `上次现场：页面=… 列表=… 解码=…跑/…等 内存=…MB`——把那个发我，能直接定位。

> ⚠️ 群里 15:56 那个 **v2.4.193（r385）是过程包**，请装 **v2.4.194（r386）**。

---

### v2.4.192 / 370 · 歌单广场来源改成文字标签切换：居中 + 竖线分隔 + 短下划线

| 项 | 值 |
|---|---|
| 提交 | 02e3169 |
| CI | #384 ✅ |
| 产物 | JZ-Music-v2.4.192-02e3169-r384-ios-unsigned.ipa · 4,361,915 B · sha256 d85c1bcdfed4dda7… |
| 主二进制 | 16,618,872 B · sha256 d37f72f068540679…（与 191 不同） |
| 包内版本 | 2.4.192 / 370 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r382_mini_assertions.swift` 14/14；UI 卫生 / 工程结构通过 |

**老板（11:39，两截屏）**

> 现在的依旧不满意。首先，酷我和网易切换要居中，其次我希望做成类似第二张截屏上方
> 关注 推荐 那样的切换形式，只不过需要在中间加个"|"，UI 样式美化一下，切换动画不变。

**为什么上一版不行**：第六十六轮做的是"胶囊轨道 + 浅色滑块"，在这个深色页面上轨道和背景
几乎同色，滑块又和「热门 / 最新」的选中胶囊长得一样 —— 看起来还是"两枚胶囊"，只是紧了点。

**这一版（照小红书顶部「关注 / 推荐」）**

- 去掉胶囊/轨道/滑块，只剩**文字**；选中 = 提亮 + 加粗（`Color.primary` + semibold），
  未选中 = `secondary` 压到 72%。
- 选中下面一截 **18×2 的朱砂短下划线**（和参考图同一种指示器）。
- 两个标签之间一根 **0.5×13 的细竖线**（16% 白，两边各 14pt）——就是老板要的"|"。
- 整排**居中**（`frame(maxWidth: .infinity, alignment: .center)`）。
- 触控区仍保证 44pt 高（HIG）。
- **切换动画一个字没改**：还是第六十六轮那条 `spring(response: 0.36, dampingFraction: 0.87)`，
  减弱动效时仍退化成 `easeOut(0.15)`；文字明暗/下划线都跟着它过渡。

**改动面**：`Components.swift` 的 `SlidingSegmentedControl` → `TextSegmentedTabs`（整体替换），
`PlaylistSquareView.sourceChips` 换成它。**没动**：热门/最新胶囊、卡片网格、两路数据、其它页面。

---

### v2.4.191 / 369 · 歌单广场来源切换：两枚胶囊 → 一个分段滑块（羽化边缘 + 软弹簧）

| 项 | 值 |
|---|---|
| 提交 | 7ffd769 |
| CI | #383 ✅ |
| 产物 | JZ-Music-v2.4.191-7ffd769-r383-ios-unsigned.ipa · 4,363,678 B · sha256 66a42690b9ede341… |
| 主二进制 | 16,620,768 B · sha256 8b51a9d86ce3df66…（与 190 不同） |
| 包内版本 | 2.4.191 / 369 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r381_mini_assertions.swift` 11/11；UI 卫生 / 工程结构通过 |

**老板（11:24）**

> 网易 酷我 这按钮太丑了，可以做成 酷我 | 网易 这样滑动的 UI 切换模式吗，羽化一下边缘，
> 柔化一下切换动画。调用设计相关的 skill。

**设计依据（HIG + SwiftUI 动画技能）**

- 「酷我 / 网易」是**视图模式**切换 → 用 segmented control（**一个**控件、一块滑块）；
  「热门 / 最新」是**筛选** → 继续用胶囊。两种控件不再长得一样，层级一眼分开。
- 动效：`spring(response: 0.36, dampingFraction: 0.87)` —— 软、不弹；减弱动效时退化成
  `easeOut(0.15)`（只有淡入/位移，不放大）。
- 边缘羽化：轨道描边用 `LinearGradient`，中段 10% 白、**两头渐变到透明**，不画满一圈硬线；
  滑块带一层同色柔光（`shadow 16% / radius 7`），边缘是化的，不是一刀切。
- 触感：切换给 `Haptics.tabChanged()`（selection 反馈，和底部 Tab 同一套）。
- 无障碍：选中项带 `.isSelected` trait。

**改动面**：新增 `SlidingSegmentedControl`（`Components.swift`，通用组件）+
`PlaylistSquareView` 的 `sourceChips` 换成它。**没动**：热门/最新胶囊、卡片网格、
网易/酷我两路数据、以及其它任何页面。

---

### v2.4.190 / 368 · 最近播放补「查看全部」+ 歌单广场加「酷我 / 网易」来源

| 项 | 值 |
|---|---|
| 提交 | bafb7a4（785ca10 只是"点歌不挪行"的收尾） |
| CI | #381 ✅ / #382 ✅ |
| 产物 | JZ-Music-v2.4.190-785ca10-r382-ios-unsigned.ipa · 4,349,685 B · sha256 32b58f2e9de3cc78… |
| 主二进制 | 16,578,368 B · sha256 cd4de7163855201f…（与 189 不同） |
| 包内版本 | 2.4.190 / 368 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r380_mini_assertions.swift` 16/16；UI 卫生 / 工程结构通过 |

**老板（11:07）**

> ① 最近播放模块没有查看全部的按钮，需要加上，否则实际上说的展示最近50个其实并无法展示。
> ② 歌单广场中第一行是酷我的，第二行是网易的，然而查看全部似乎只能展示酷我的，无法展示网易的，
>    这个没有融进去。我希望点进去查看全部，在歌单广场和热门/最新之间加一个选项，酷我/网易。

**① 最近播放**

- 模块只露 `prefix(8)`，库里有 50 首（`LibraryStore.Limits.recent = 50`），剩下的没有入口。
- 现在标题行右侧加「查看全部」→ 新页 `RecentPlaysView`（定义在 `DiscoverView.swift` 里，
  不新增工程文件）：整行 `SongRow` 列出全部 50 首，点一首就把**整份最近播放**当队列起播。
- 这一页**不调** `recordPlayed`：它会把刚点的那首挪到第 1 行，用户点的行会当场跳走、
  亮带也跟着跳（第一次实现踩了这个坑，785ca10 修掉）。

**② 歌单广场 查看全部**

- 顶部多一排**来源**：酷我 / 网易；酷我下仍保留热门 / 最新。
- 网易数据走 `DiscoverFeed.neteasePlaylists`（30 张，当天只拉一次），
  双列卡（新增 `NeteasePlaylistGridCard`），点进去是通用歌单页 `NeteasePlaylistView`。
- 下拉刷新按来源分流（酷我拉排序页、网易拉歌单）。

---

### v2.4.189 / 367 · 短按反馈全局统一：所有列表行改成"点成功才亮"（滑动不误闪）

| 项 | 值 |
|---|---|
| 提交 | f707747 |
| CI | #380 ✅ |
| 产物 | JZ-Music-v2.4.189-f707747-r380-ios-unsigned.ipa · 4,328,189 B · sha256 fbc6e92cacfe4371… |
| 主二进制 | 16,479,624 B · sha256 7c2d4f0698964066…（与 188 不同） |
| 包内版本 | 2.4.189 / 367 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r379_mini_assertions.swift` 11/11；UI 卫生 / 工程结构通过 |

**老板（10:44）**

> 现在下载 tab 中的情况我非常的满意……上下滑动不会触发短按反馈。
> 相比我的收藏和搜索返回结果界面上下滑动反馈，我的收藏和搜索返回结果以及听歌识曲
> 上下滑动还是会触发短按反馈动画，我想要让下载 tab 的情况设置为全局。

**为什么别的页面滑动会闪**：那些行用 `.rowPressToPage`，亮带由 `isPressed` 驱动 ——
手指一落下就亮（还顺手关掉了 List 的 `delaysContentTouches`，好让 `isPressed` 立即到）。
所以**上下滑动时手指经过哪一行，哪一行就亮一下**，而且那个开关还是左滑失效的老病根。

**修法（下载页一个字没动）**：把那套"点成功才亮"抽成全局机制

- `RowTapFlash`（单例）：记住"刚点的是哪一行"，0.36s 后清掉；同一行连点用 token 重播。
- `.tapFlashRow(id)`：行的背景层，命中时才画 `TapFlashBand`（参数与下载页同一套：
  52%→100% / 0.16s、0.10s 到 18%、0.17s 淡掉）。
- 行动作里先 `RowTapFlash.shared.flash(id)`，行样式一律 `.buttonStyle(.plain)`。
- 覆盖 11 个页面 15 处行：搜索结果 / 收藏 / 排行 / 网易榜 / 网易歌单 / 新歌 /
  歌单详情 / 歌手详情 / 识曲（两个列表）/ 播放页（歌词行 + 播放队列）/ 我的歌单（NavigationLink 用 simultaneousGesture 上报）。
- 下载页继续用它原来的 `TapFlashBand` + `showTapFlash`，**没动**。

**护栏**：`check_ui_hygiene.py` 的 R5 从"只查下载页"扩到**全 App**——
任何页面再写 `.buttonStyle(.rowPress*)` 直接红；`RowPressButtonStyle` 标注退役（无调用点）。

**顺带**：`ScrollTouchFix` 已无调用点，全 App 不再关 `delaysContentTouches`（左滑的老病根彻底消失）。

---

### v2.4.188 / 366 · 下载页"点了没反馈"修复：系统样式 + 行动作回放亮带（左滑保持）

| 项 | 值 |
|---|---|
| 提交 | e7b5d3b |
| CI | #379 ✅ |
| 产物 | JZ-Music-v2.4.188-e7b5d3b-r379-ios-unsigned.ipa · 4,307,487 B · sha256 c3c7f63138634d86… |
| 主二进制 | 16,347,464 B · sha256 55173b59ed2d615d…（与 187 不同） |
| 包内版本 | 2.4.188 / 366 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r378_mini_assertions.swift` 15/15；UI 卫生 / 工程结构通过 |

**问题（老板 01:48 录屏）**：下载 tab 的行**短按完全没有点击反馈**；收藏、首页、识曲都正常。

**根因**：v2.4.186 为了让左滑能拖，把下载页那几行的 `delaysContentTouches` 留着（不关）。
但"触摸犹豫"正是 `isPressed` 来得晚的原因——快速点按（80~150ms）根本等不到它，
亮带自然一帧都没画。之前有长按亮区兜着，长按下线后就彻底空了。

**修法（不动任何手势）**

- 下载行改用系统默认样式 `.buttonStyle(.plain)`（不挂行按压样式 → 不会去关触摸犹豫 → 左滑照旧）。
- 点下去（Button action 执行）那一刻，用 `TapFlashBand` **把同一段短按亮带回放一次**：
  52% → 100%（0.16s）+ 0.10s 到 18%，再 0.17s 淡掉——参数和别的列表**完全同一套**。
- 同一行连点用 `tapToken` 递增重新触发，不会"闪一次就没了"。

**护栏**：`check_ui_hygiene.py` 新增 R5——下载页任何行出现 `.buttonStyle(.rowPress*)` 直接红。

---

### v2.4.187 / 365 · 全局下线长按（动画只留短按 + 删掉所有长按菜单）

| 项 | 值 |
|---|---|
| 提交 | 27f583d |
| CI | #378 ✅ |
| 产物 | JZ-Music-v2.4.187-27f583d-r378-ios-unsigned.ipa · 4,300,324 B · sha256 f5de5d66eb3a69f3… |
| 主二进制 | 16,333,368 B · sha256 51d6c574cf3911e0…（与 186 不同） |
| 包内版本 | 2.4.187 / 365 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r377_mini_assertions.swift` 12/12 |

**老板（01:37）**："这个音乐软件不需要长按生效的功能，全部删掉，尽可能精简。"

**删掉的（长按才有的东西）**

| 位置 | 原来 | 现在 |
|---|---|---|
| 全局按压动画 | 短按 18% + 长按亮区（0.30s 门槛/33%→100%/0.80s/松手 0.30s） | **只有短按一层**，长按那套连同 `PressWashGeometry`、自定义 `Shape` 全删 |
| 搜索结果行 | 长按 → 下载…/收藏 | 删（行内红心收藏；下载走播放页） |
| 我的收藏行 | 长按 → 下载…/取消收藏 | 删（行内红心；下载走播放页） |
| 下载页 正在下载 / 失败 行 | 长按 → 取消 / 重试 / 删除 | 删（左滑里都有） |
| 我的歌单行 | 长按 → 删除歌单 | 删；改成**歌单详情页工具栏垃圾桶**（带确认） |
| 助眠 自定义组合卡 | 长按 → 删除组合 | 删；改成卡片右上角 **✕** |
| 助眠 声音卡名字 | 长按 → 下载面板 | 改成**点名字**（文案同步改为"点名字可以下载到本地"） |

**护栏**：`check_ui_hygiene.py` 新增 R4——`.contextMenu` / `onLongPressGesture` 一律红。

**顺带**：左滑那几行保留系统的触摸犹豫（`delaysContentTouches` 不关），这是 v2.4.186 定的口径。

---

### v2.4.185 / 363 · 左滑真凶（根级 buttonStyle）+ 短/长按分界 0.30s + 亮带收尾改回"满弧出界齐边"

| 项 | 值 |
|---|---|
| 提交 | f1b4cd8（断言修正 ab7aad4） |
| CI | #376 ✅（#375 因本轮新写的一条断言写错红了一次） |
| 产物 | JZ-Music-v2.4.185-ab7aad4-r376-ios-unsigned.ipa · 4,310,373 B · sha256 8f8e665bd8e9c4ca… |
| 主二进制 | 16,374,576 B · sha256 d89167617b27e5b7…（与 184 的 c049c4b2 不同） |
| 包内版本 | 2.4.185 / 363 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r375_mini_assertions.swift` 13/13；全量编译 0 错；UI 卫生 / 工程结构检查通过 |

**老板报的三条（2026-12-07 00:59 录屏）**

> ① 长按曲线扩散到全部词条时后面和 LP 的显示并不一致，上个版本和上上个版本的长按扩散动画非常好，
> 但是由于添加了一个东西导致下载 tab 无法左滑修改歌曲信息和删除按钮
> ② 现在这个最新版本也没有恢复下载 tab 的修改歌曲信息和删除功能，还是无法左滑
> ③ 判定这是长按还是短按的时间区间太小了，有时候明明是短按判定为长按，直接显示长按点击反馈动画

**② 左滑真凶：根级 `.buttonStyle(.press)`，不是绘制越界**

| 版本 | 根级 `.buttonStyle(.press)` | 下载 tab 左滑 |
|---|---|---|
| v2.4.172 `013691c` | **有** | **坏**（当时记的是"根级 buttonStyle 盖到 List"） |
| v2.4.173 `4698eed` | **删掉** | **恢复**（这就是当时修的） |
| v2.4.175 `709723f` | **又加回来** + 左滑按钮打 `.buttonStyle(.plain)` 补丁 | 补丁无效，从这里起一直坏 |
| v2.4.183 `16dc57c` | 有 | 坏（被误判成 `.clipped()`） |
| v2.4.184 `045d70f` | 有 | 还是坏 |

`RootTabView.body` 的 `.buttonStyle(.press)` 会把自定义 ButtonStyle 灌进整棵环境树，
`List` 的 `swipeActions` 按钮也继承了它 → 左滑动作整排失效。
184 撤掉 `.clipped()` 没用，因为压根不是绘制的问题。

修法：**不动全局**（其它页按压反馈一个像素不变），只在下载页那个 `List` 子树里
`.buttonStyle(.borderless)`（列表的默认按钮样式），并去掉左滑按钮上那个没用的 `.plain`。

**③ 短/长按分界：0.08s → 0.30s**

长按亮区原来在按下 **0.08s** 就登场（照 LP"按下 0.10s 就有 33% 亮区"量的），
但 LP 那一下是它自己的长按手势；我们是按下就铺，而正常人一次轻点就是 80~150ms
—— 等于**每次轻点都会把长按亮区放出来**。现在 0.30s 之内松手 = 纯短按，
亮区根本不出现；亮区之后那条 0.80s / easeInOut 的生长曲线**一个数没动**。

**① 亮带收尾：恢复 182/183 的"满弧 + 圆头出界"齐边**

184 为了"不越界"，把终点夹在行内、并让弧半径在最后 12% 收成 0 ——
于是扩散到最后会看到"圆头往回收、快贴边时再啪一下变齐"，LP 没有这一拍
（它的前缘是跑过屏幕边缘被切掉的，所以一直贴着边）。
现在：弧半径**全程恒定**，长满时左右各超出行 `overshoot = 弧内缩 + 8pt`，
让弧的圆头落到行外 → 可见部分就是齐边矩形。不再用 `.clipped()`。

**断言（改了口径就改断言）**

- 反转："任何进度都不越出行" → "前半程两端在行内 / 长满超出量 > 弧内缩 / 弧半径全程恒定"
- 反转："长按亮区比底色更早出现" → "门槛 0.30s、轻点不触发"
- 新增：按下到长满 ≈ 1.10s（0.30 + 0.80）

**影响面**

| 允许改 | 未动 |
|---|---|
| `LayoutRules.swift`（PressTiming 门槛 + PressWashGeometry 几何） | `RootTabView`（根级按压样式原样保留，其它页不受影响） |
| `Components.swift`（`PressWashShape` 画法） | `DownloadManager` / `SearchService` / `AudioPlayer` / 下载与播放链 |
| `DownloadsTabView.swift`（List 按钮样式 + 左滑按钮去 `.plain`） | 其它 8 个列表页的按压与左滑行为 |
| `SelfTest/main.swift` + 版本号 | 行高、配色、字号、`RowTap` 0.30s 弹页延迟 |

---

### v2.4.184 / 362 · 长按亮区定稿 + 修回归：亮带画到行外曾把下载 tab 左滑弄坏

| 项 | 值 |
|---|---|
| 提交 | 045d70f（注释同步 9001154） |
| CI | #374 ✅ |
| 产物 | JZ-Music-v2.4.184-045d70f-r374-ios-unsigned.ipa · 4,311,826 B · sha256 36381885c1851245… |
| 主二进制 | 16,380,144 B · sha256 c049c4b2356c8657…（与 183 的包不同） |
| 包内版本 | 2.4.184 / 362 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r371_mini_assertions.swift` 10/10；全量编译 0 错；UI 卫生 / 工程结构检查通过 |

**这一串（v2.4.181 → 184）做了什么**

| 版本 | 内容 |
|---|---|
| 181 | 长按亮区 0.08s 就出现、一出现就 33% 宽、中心放在 0.41（手指常按的标题一带） |
| 182 | 两端改成**弧**（半径 85pt，末段收成直角）、长满放慢到 0.80s easeInOut |
| 183 | 亮区亮度按**对比度**对齐 LP：0.31 → 0.37（我们行背景是 14，LP 是 0） |
| 184 | **修回归**：亮带几何夹回行内 + 几何护栏断言 |

**老板反馈的回归**

> 长按和短按的点击反馈动画已经 OK 了……只是检查还影响了我们之前的什么功能：
> 现在下载 tab 又没办法左滑修改歌曲信息和删除了。

**根因（对比两版构建确认）**：f28c395 把亮带**画到行外**再 `.clipped()`。
绘制越界会盖到行右侧滑出来的操作区，裁剪又改变了这一层的呈现方式，
List 的 `swipeActions` 因此不再响应。f74d08b 之前路径夹在行内时，左滑是正常的。

**修法（动画一个数没动）**

- 几何抽成 `PressWashGeometry`（纯函数）：左右边界**永远夹在行 rect 内**，不越界、不裁剪。
- "长满要齐边"改用**弧半径在最后 12% 收成 0**：起手是曲线端，长满时是齐边矩形，两个诉求同时满足。
- 新增 5 条 SelfTest 护栏（21 个进度点不越界 / 长满盖住整行 / 起手 33%/52% / 弧半径归零 / 弧内缩 13px）。

**全局影响面（v2.4.175 → v2.4.184 只碰了 4 个文件）**

`Views/Components.swift`（只有按压亮带）、`Services/LayoutRules.swift`（PressTiming +
PressWashGeometry）、`SelfTest/main.swift`、`project.pbxproj`（版本号）。
`DownloadsTabView` / `SearchService` / `SearchAdapters` / `DownloadManager` / `AudioPlayer` /
`RootTabView` / `LibraryView` 一行没动；`ScrollTouchFix`、`RowTap` 的 0.30s 弹页延迟也没动。

**已验 / 未验**

- 已验：全量编译 0 错、mini 10/10、UI 卫生、工程结构、包内版本、主二进制与上版不同、身份闸。
- 未验：**真机左滑（请重点验）**；其余列表页按压、搜索触发、播放/下载链路。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.180 / 358 · 长按改成「亮区持续长大 0.50s」，短按一个数没动

| 项 | 值 |
|---|---|
| 提交 | f05d633 |
| CI | #368（logic tests + build 都通过；群里 00:04 收到包即证明打包成功） |
| 产物 | JZ-Music-v2.4.180-f05d633-r368-ios-unsigned.ipa · 4,310,492 B · sha256 b3f785b62593fa1f… |
| 主二进制 | 16,381,224 B · sha256 bb5fe740bce9b1ad…（与 179 的包不同） |
| 包内版本 | 2.4.180 / 358 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r368_mini_assertions.swift` 13/13；全量编译 BUILD_EXIT=0（仅本机 zlib 桩 4 条失败） |

**老板这一轮的原话**

> 短按我觉得已经可以了，但是长按的点击反馈还没有优化好，且我们实现的短按效果似乎真的是复刻不是按照
> LP 的方式做的，LP 的方式应该就是长按的方式加快了速度，因此我们将长按加进去后，按照加速的方式
> 修改短按应该就可以完美复刻。

**我的反驳（有逐帧证据）：LP 的短按不是长按加速版**

| | 短按（LP 0.70~1.05s 五次） | 长按（LP 6.05~8.35s） |
|---|---|---|
| 层数 | **只有 18% 一层**（灰 45），周围是纯 0 | 18% 整行底 + **31% 亮区**（灰 79） |
| 亮区 | 全程没有 31% | 0.13s 就出现，宽度 33% → 57% → 77% → 93% → 100% |
| 峰值亮度 | 18% | 31% |

如果短按是长按加速，0.14s 的短按结束时应该停在 31%、中途能看到亮区——实测没有。
所以：**短按 = 这套动画只跑了第一层（18% 底铺满）就松手；长按 = 第一层铺满后，第二层亮区再往外长。**
这一轮**短按一个数都没改**（起手 52% / 0.16s / 18% / 0.17s 淡出原样）。

**长按改了什么**

- v2.4.179：0.16s 铺满 18% → **原地**跳到 31%，按住那一秒画面没有任何位移 → "没优化好"。
- v2.4.180：底层铺满（0.16s）之后，亮区（再叠 0.159，合起来 31%）**从中间往外长，0.50s 长满**；
  松手两层一起淡（0.30s）。按住时一直有位移，和 LP 的 0.55~0.64s 同一量级。
- 视图层新增 `PressWashShape(startRatio:)` 的第二个实例（startRatio = 0），直角、前缘竖直。

**已验 / 未验**

- 已验：全量编译 0 错、mini 13/13、UI 卫生 + 工程结构检查、包内版本 2.4.180/358、
  主二进制与上一版不同、身份闸通过。
- 未验：真机长按手感（亮区长大速度 0.50s 是否刚好）；短按是否和 179 完全一致；搜索触发与左滑。
- 只调这几个数：`washFill 0.50`（亮区长满时长）、`washFillStart`（=0.16，开始长大的时刻）、
  `washFillAlpha`（由 0.31 反推，改亮度就改 `washAlphaHold`）。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.179 / 357 · 行亮带改「直角 + 宽度 easeInOut、亮度单独快入」

| 项 | 值 |
|---|---|
| 提交 | 166dd1b |
| CI | #367 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.179-166dd1b-r367-ios-unsigned.ipa · 4,309,763 B · sha256 7c6536448cc01345… |
| 主二进制 | 16,380,008 B · sha256 a2748ef6055efc5f…（与 178 的包不同） |
| 包内版本 | 2.4.179 / 357 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r367_mini_assertions.swift` 10/10；全量编译 BUILD_EXIT=0（仅本机 zlib 桩 4 条失败） |

**老板这一轮的原话**

> 已经很接近理想效果了，但是体感上依旧有区别……肉眼上看起码不是圆角，其次动画的展示我们略显死板。

**把 23:22 的录屏和 LP 参考片放同一把尺子上量出来的两条差异**

| 维度 | LP | v2.4.178（上一版） | 结论 |
|---|---|---|---|
| 边 | 慢速铺开时前缘几乎竖直（68px 高只差 5px）；满宽时顶行 0–539，**直角** | `RoundedRectangle(8)`：满宽时顶行 4–535，移动的边还带圆角，缩放又把圆角压扁 | 改成直角 |
| 宽度曲线 | 53% → 65% → 89% → 97% → 100%（慢起步、中段加速） | 66% → 80% → 91% → 97% → 100%（第 1 帧就弹到 66%） | `easeOut` → `easeInOut` |
| 亮度曲线 | 首帧 69%、第 3 帧 100%（比宽度先到位） | 首帧 52%、第 4 帧才 100%（和宽度同一条曲线） | 亮度单独 0.10s `easeOut` |

**只动按压视觉这一处**

- `Components.swift`：`RoundedRectangle(8).scaleEffect(x:)` 换成 `PressWashShape`（`Shape` + `animatableData`），
  直接按进度算矩形宽度——**直角、前缘是一条竖直直线**，高度始终整行。
- 宽度和亮度**分两拍提交**（一次 `withAnimation` 里改两个值会被 SwiftUI 合并成一条曲线，
  那就又回到"板子和光一起动"）。宽度 `easeInOut 0.16s`，亮度 `easeOut 0.10s`。
- `PressTiming`：`washExpand 0.15→0.16`、新增 `washAlphaIn 0.10`、删掉 `washCornerRadius`。
- `SelfTest` 断言同步（新增"亮度比宽度先到位"）；按钮缩/压暗、全局根样式、`ScrollTouchFix`、
  左滑 `.plain`、`RowTap` 弹页 0.30s、后端/搜索/下载——全部没动。

**已验 / 未验**

- 已验：全量编译 0 错、mini 10/10、CI 逻辑测试 + 打包、包内版本 2.4.179/357、
  主二进制与上一版不同、身份闸通过。
- 未验：真机手感（直角是否对、起手是否还"弹"、亮度是否比宽度先亮）；搜索触发与左滑。
- 还差的话按这个顺序报：① 起手太猛/太软 → `washExpand` 曲线；② 亮度不够"先亮" → `washAlphaIn`；
  ③ 边还是圆 → 告诉我，我把 Shape 改成显式矩形（现在就是直角）。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.178 / 356 · 行按压改成 LP 的「单层亮带，从中间向两边铺开」

| 项 | 值 |
|---|---|
| 提交 | 368d8f3 |
| CI | #366 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.178-368d8f3-r366-ios-unsigned.ipa · 4,305,408 B · sha256 866bbbf661982761… |
| 主二进制 | 16,371,480 B · sha256 093e91233120c95b…（与 177 的包不同） |
| 包内版本 | 2.4.178 / 356 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r366_mini_assertions.swift` 14/14；全量编译 BUILD_EXIT=0（仅本机 zlib 桩 4 条失败） |

**老板这一轮的原话**

> LP 的点击反馈动画不是两层，是 1 层（没有点击高亮后再次扩散，就是直接 1 层高亮扩散），
> 且高亮扩散是从中间处向两边扩散，不是我们现在中间向上下扩散。

**把 12-04 的 LP 参考片（10.07s / 302 帧 / 30fps）重新逐帧量过**

| 项 | LP 实测 | v2.4.177（上一版） |
|---|---|---|
| 层数 | **1 层**：整块同一个灰度（短按 45/255≈18%，按住 79/255≈31%） | 2 层：整行底 18% + 中心核心 15% |
| 方向 | **只往左右**：高度 413–472px 全程不变；宽度 284→352→483→525→540（53%→65%→89%→97%→100%） | 径向缩放：宽和高一起放大 |
| 短按节奏 | 0.73s 起手 → 0.87s 铺满（0.14s）→ 0.90s 开始淡 → 1.07s 归零（0.17s） | 底 0.20s 淡入，核心 0.20s 快扩，0.20s 淡回 |
| 长按节奏 | 按住 ~0.25s 后同一层 45→79 提亮；松手 0.30s 淡掉 | 核心 0.45s 慢扩，松手 0.33s 淡回 |
| 亮带形状 | 整行高的圆角矩形（圆角约 7pt） | 整行 + 径向渐变圆 |

**只动按压视觉这一处**

- `Components.swift`：删掉「整行底 + RadialGradient 核心」的 ZStack，换成一条
  `RoundedRectangle(8).fill(primary).scaleEffect(x: 0.52→1, y: 1)` 的**单层亮带**；
  高度由行本身决定，永远不变，所以不可能再出现“向上下扩散”。
- `LayoutRules.PressTiming`：`washStartWidth 0.52` / `washExpand 0.15` /
  `washAlphaTap 0.18` / `washAlphaHold 0.31` / `holdLiftDelay 0.25` /
  `tapFade 0.17` / `holdFade 0.30`；旧的 ripple 参数（两层、径向、羽化）整套删除。
- `SelfTest`：断言改成“单层 + 横向 + 节奏”，共 15 组；旧 ripplePlan 断言随代码一起删。
- 按钮缩 0.95/压暗 0.78、全局根 `.buttonStyle(.press)`、`ScrollTouchFix` 只挂行、
  左滑 `.plain`、`RowTap` 的 0.30s 弹页延迟——**全部没动**；后端/搜索/下载一行没碰。

**已验 / 未验**

- 已验：全量编译 0 错、mini 14/14、CI 逻辑测试 + 打包、包内版本 2.4.178/356、
  主二进制与上一版不同、身份闸通过。
- 未验：真机上手感（铺开方向/亮度/短按 0.35s 总长、按住提亮）；搜索触发、左滑编辑删除。
- 如果还差，只报是哪一项，只调这几个数：起手 52% / 铺开 0.15s / 短按 18% /
  按住 31% / 淡出 0.17 和 0.30 / 提亮延时 0.25s。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.177 / 355 · LP 两层短/长按扩散：底 18% + 核心 15%，短 0.20 / 长 0.45

| 项 | 值 |
|---|---|
| 提交 | aaae2e0 |
| CI | #365 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.177-aaae2e0-r365-ios-unsigned.ipa · 4,304,532 B · sha256 7bd3d08409d36756… |
| 主二进制 | 16,369,560 B · sha256 a7d471af81d2a309…（与 176 的包不同） |
| 包内版本 | 2.4.177 / 355 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 12/12；全量编译 BUILD_EXIT=0 |

**这次按“层次 + 短/长按”重做，不是只调亮度**

- 第一层：整行均匀底 **18%**，0.20s 淡入。
- 第二层：中心柔光 **15%**，从 **0.36 倍**扩到盖满整行——这就是 LP 的“扩散感”。
- 短按：核心先按慢节奏起步，松手后 **0.20s 快速铺满**；再等 0.02s，**0.20s 淡回**。
- 长按：核心用 **0.45s 慢慢扩散**；松手后先把剩余扩散走完，再 **0.33s 淡回**。
- 仍然没有每行 `DragGesture`/`GeometryReader`；`ScrollTouchFix` 只挂行，不挂搜索框/工具栏。
- 全局根 `.buttonStyle(.press)`、行 `.rowPress`、左滑 `.plain` 结构不变；后端/搜索/下载一行没动。

**为什么上一版不对**

- v2.4.176 只有单层均匀 18%：亮是亮了，但没有“核心从小扩到满”的扩散，所以体感还是不像 LP。
- v2.4.175 是单层 + 中心热斑，而且 160ms 最短可见把 200ms bloom 截断，实测只有 +13.7（LP +35.5）。

**已验 / 未验**

- 已验：全量编译 0 错、mini 12/12、CI 逻辑测试 + 打包、包内版本/二进制/身份闸。
- 未验：真机短按扩散、长按慢扩散、亮度/时长是否刚好；搜索触发、左滑是否仍正常。
- 如果还差，只调这四个数：底 18%、核心 15%、短 0.20/长 0.45、淡回 0.20/0.33；结构不再改。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.176 / 354 · LP 行亮带调成“均匀 18% + bloom 走完再淡”

| 项 | 值 |
|---|---|
| 提交 | 8583fd5 |
| CI | #364 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.176-8583fd5-r364-ios-unsigned.ipa · 4,302,453 B · sha256 d48a54022e52f1f7… |
| 主二进制 | 16,345,472 B · sha256 68a69f4cb0c14efd…（与 175 的包不同） |
| 包内版本 | 2.4.176 / 354 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 12/12；全量编译 BUILD_EXIT=0 |

**逐帧比对（30fps 原始帧）**

| | 基线 | 峰值 | 增量 | 观察 |
|---|---|---|---|---|
| LP 参考 22:07 | 24.3 | 59.8 | **+35.5** | 行左/中/右 45/45，均匀亮带，约 0.3s |
| v2.4.175（22:28） | 26.5 | 40.2 | **+13.7** | 只有约 2 帧，中心偏亮、边缘弱 |

根因不是颜色，是**亮带没涨满就开始淡**：行 bloom 0.20s，但最短可见只有 0.16s；快速点按 160ms 就切回淡出，亮带只到约一半。加上中心 core 让中心过亮、边缘偏弱，更像热斑而不是 LP 的整行亮带。

**这次只改动画**

- 行：去掉中心 core，改成**整行均匀 18%**；
- bloom：**0.20s 涨到满**；
- 最短可见：**0.22s**（必须走完 bloom 再淡）；
- 淡回：**0.18s**；
- 按钮：缩 0.95 / 压暗 0.78 不变；
- 全局根样式、行 `.rowPress`、`ScrollTouchFix` 只挂行、左滑 `.plain`：都不变；
- 后端/搜索/下载：一行没动。

按我们的行背景算，满 18% 约 +43 亮度，和 LP 的 +45 对齐。

**已验 / 未验**

- 已验：全量编译 0 错、mini 12/12、CI 逻辑测试 + 打包、包内版本/二进制/身份闸。
- 未验：真机 LP 体感、亮度是否偏亮/偏暗、0.40s 总时长是否合适、左滑是否仍正常。
- 如果还差：只调 18% / 0.20 / 0.22 / 0.18 这四个数，不动结构。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`。

### v2.4.175 / 353 · 全局 LP 两层按压：整行 18% 底 + 中心 bloom，去掉每行手势

| 项 | 值 |
|---|---|
| 提交 | 709723f |
| CI | #363 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.175-709723f-r363-ios-unsigned.ipa · 4,304,280 B · sha256 853a54caf3eaf6b4… |
| 主二进制 | 16,348,560 B · sha256 3f381f9b6fa2379d…（与 174 的包不同） |
| 包内版本 | 2.4.175 / 353 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 12/12；全量编译 BUILD_EXIT=0 |

**逐帧比对**

- 参考：群里 22:07 的 `ScreenRecording_12-04-2026 22-56-52_1.mp4`（Light Player）。
- LP 的行反馈是**整行亮带 + 中心 bloom**，短按约 0.3s；我们 22:06 的 v2.4.174 是 15% 平铺 wash，确实太弱。
- 新实现按 LP 实测参数：
  - 行：整行底 **18%** + 中心 bloom **15%**（叠加中心约 **31%**）；
  - 扩散 **0.20s**、淡回 **0.20s**，最短可见 **160ms**；
  - 按钮：缩 **0.95** / 压暗 **0.78**，按下 0.14s 紧 spring、松手 0.30s 慢 spring。

**稳定性设计（针对旧版卡顿/搜索不触发）**

- **不再每行挂 `DragGesture` / `GeometryReader` / `RippleFill`**：旧版虽然像 LP，但每行一个手势会抢搜索/列表滚动，长列表也卡。
- bloom 从**行中心**起，不从手指落点起；用少一个手势换稳定。整行底才是 LP 的主要体感。
- `ScrollTouchFix` 只挂**行**，不挂搜索框/工具栏，解决 List 快速点按的 `isPressed` 投递，同时不影响搜索触发。
- **真正全局**：`RootTabView` / `NowPlayingView` / `DownloadSheet` 根级 `.buttonStyle(.press)` 统一普通按钮；行用 `.rowPress` 覆盖成整行亮带。
- 系统左滑按钮显式 `.buttonStyle(.plain)`，避免全局样式盖坏下载 tab 的编辑/删除。

**保留**

- v2.4.174：下载 title-only 全源搜索（仅下载）；v2.4.173：重复弹窗去「使用本地文件」、下载左滑；v2.4.172：搜索单行/160ms。

**已验 / 未验**

- 已验：全量编译 0 错、mini 12/12、CI 逻辑测试 + 打包、包内版本/二进制/身份闸。
- 未验：真机 LP 体感、快速点按、列表滚动是否不卡、搜索是否百分百触发、下载左滑是否仍正常。
- 风险：bloom 中心起，不是手指落点；如果体感仍差这一点，下一步只在行内加“落点”而不恢复每行 DragGesture。
- **后台播放闪退**：仍未修；需要 `诊断/crash-*.log` / `stderr.log` 或 iOS `.ips`，没有日志不猜。

### v2.4.174 / 352 · 下载补 title-only 全源搜索 + 快速点按反馈恢复

| 项 | 值 |
|---|---|
| 提交 | dd53b15 |
| CI | #362 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.174-dd53b15-r362-ios-unsigned.ipa · 4,295,356 B · sha256 0a44a2f44fbf4897… |
| 主二进制 | 16,303,584 B · sha256 c6128303cb4eeb95…（与 173 的包不同） |
| 包内版本 | 2.4.174 / 352 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 12/12；全量编译 BUILD_EXIT=0 |

**问题 1：See You Again 只有酷我/酷狗那条能下无损，QQ 那条不能**

根因不是“只搜 QQ”，而是**下载搜索词不够**：

- `SearchQueryVariants.queries` 对没有括号的歌名只生成一条 `"See You Again Wiz Khalifa/Charlie Puth"`；
- `candidateList` 又只取前 2 条；
- 酷我/酷狗对带斜杠的长词返回很差，所以 QQ 那条的跨源候选里只有网易 320k；
- 搜索页当时用的是 `see you again`，所以能搜到酷我那条。

修法：

- 新增 `SearchQueryVariants.downloadQueries`，在普通 queries 后补一条**只搜歌名**的兜底；
- 下载取前 **4** 条搜索词；**播放/搜索页仍走原 `queries` + 前 2 条**（有断言保证不增加播放搜索词）。
- 这样 QQ 那条也会用 `See You Again` 去问酷我/酷狗，应该能拿到和酷我那条一样的 FLAC。

**问题 2：下载 tab 只有长按有反馈**

根因：快速点按时 `List` 的 `delaysContentTouches` 让 `isPressed=true` 撑不到渲染；上一版把旧的 `ScrollTouchFix` 删了，所以只剩长按。

修法：

- 在 `PressFeedbackSurface` 上重新挂 0×0 的 `ScrollTouchFix`（只关 `delaysContentTouches`，不挂 DragGesture、不改滚动识别）；
- 保留 160ms 最短可见 + `onAppear` 初始按压态；
- 仍然不是根级 `.buttonStyle`，只作用于显式 `.press`/`.rowPress`，避免再盖到 List 左滑。

**保留**

- v2.4.173：重复弹窗去掉「使用本地文件」；下载每行都挂 `swipeActions`（编辑/删除）。
- v2.4.172：搜索单行排版 + 160ms 最短可见。
- v2.4.171：下载 QQ `shc + c.y` 两条腿、全源无无损才 320k。

**已验 / 未验**

- 已验：全量编译 0 错、mini 12/12、CI 逻辑测试 + 打包、包内版本/二进制/身份闸。
- 未验：真机 QQ 那条是否真的拿到酷我 FLAC；下载 tab 快速点按反馈、左滑是否仍正常；其他页面按压覆盖。
- 如果 QQ 那条仍无无损：请把下载失败面板的「取源诊断」截图发群里（这次会带搜索词/候选/闸门原因），我按诊断再加平台级直查或放宽/收紧对应闸门。

**后台播放闪退**

- **仍未修**：没有崩溃日志，不能猜。
- 请发：`文件 › JZ 音乐 › 诊断` 里最新 `crash-*.log` / `stderr.log` / `life.log`；或 iOS `设置 › 隐私与安全性 › 分析与改进 › 分析数据` 里搜 `JZMusicHelper` 的最新 `.ips`。

### v2.4.173 / 351 · 去掉多余“使用本地文件” + 恢复下载左滑/编辑/删除 + 修下载行按压

| 项 | 值 |
|---|---|
| 提交 | 4698eed |
| CI | #361 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.173-4698eed-r361-ios-unsigned.ipa · 4,292,513 B · sha256 6a44da50c218eb37… |
| 主二进制 | 16,279,032 B · sha256 226ba9f364804ef4…（与 172 的包不同） |
| 包内版本 | 2.4.173 / 351 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 9/9；全量编译 BUILD_EXIT=0 |

**按老板 21:30 截屏 + 文字反馈修三处**

1. **重复弹窗不再显示「使用本地文件」**：删掉该按钮，也删掉“可以直接用本地文件，不用再下载”这句；只保留「仍然下载（两份并存）/ 覆盖本地（删旧再下）/ 取消」。
2. **下载 tab 左滑编辑/删除恢复**：`DownloadRowActions` 原来只有 `armed` 里的行才挂 `swipeActions`，部分已完成行没挂上；现在**每行都挂**，不再靠 `armed` 门控。
3. **下载行点击反馈恢复**：`PressFeedbackSurface` 补了 `onAppear` 初始按压态（List 复用/首帧时 `onChange` 不会补发 `isPressed=true`）；同时去掉根级 `.buttonStyle(.press)`，避免它盖到 `List` 的系统左滑按钮。

**保留（未回退）**

- 搜索行单行排版 + 标题 `minimumScaleFactor(0.85)`（v2.4.172）。
- 按压 160ms 最短可见（v2.4.172）。
- 下载全源：QQ `shc + c.y` 两条腿（仅下载）、本地重复弹窗、全源无无损才 320k 降档（v2.4.171）。

**已验 / 未验（按新回归规则）**

- 已验：全量编译 0 错、mini 9/9、CI 逻辑测试 + 打包、包内版本/二进制/身份闸。
- 未验：真机下载左滑点击、下载行按压、重复弹窗实际文案、播放页/其他页面次要按钮的按压覆盖——需要装 173 实机确认。
- 风险：去掉根级 `.buttonStyle` 后，个别没有显式 `.press` 的次要按钮可能回到系统默认反馈；发现哪个告诉我，我给它补显式 `.press`，不再用根级覆盖 List。

**后台播放闪退**

- **未修**：目前没有崩溃日志，不能靠猜。
- 请发：`文件 › JZ 音乐 › 诊断` 里最新的 `crash-*.log` / `stderr.log` / `life.log`；或 iOS `设置 › 隐私与安全性 › 分析与改进 › 分析数据` 里搜 `JZMusicHelper` 的最新 `.ips`。
- 有日志才能区分：CoreAudio/AVFoundation 断言、坏本地文件、内存被系统杀（jetsam）、还是后台任务到期。

### v2.4.172 / 350 · 修 v2.4.171 的 UI 回归：搜索行恢复单行 + 按压补 160ms 最短可见

> **v2.4.171 作废**：21:16 录屏显示两处回归，请直接覆盖安装 v2.4.172，不要再用 171。

| 项 | 值 |
|---|---|
| 提交 | 013691c |
| CI | #360 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.172-013691c-r360-ios-unsigned.ipa · 4,295,507 B · sha256 5af2d64a2ec53dfc… |
| 主二进制 | 16,315,600 B · sha256 fa7b8c127d1afadd…（上一版 0f2b6f6 的包不同） |
| 包内版本 | 2.4.172 / 350 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 9/9；全量编译 BUILD_EXIT=0 |

**v2.4.171 的两处回归（录屏 21:16）**

1. **搜索结果排版大乱**：v2.4.171 把标题/歌手都改成两行，行高被撑高后又和右侧平台/时长/红心挤在一起；首行被顶部状态条切掉，整页显得拥挤。
   → v2.4.172 **恢复单行标题 + 单行歌手**；标题加 `minimumScaleFactor(0.85)`，长标题优先缩小，而不是硬截成 `See You...`。
2. **点击反馈“没了”**：v2.4.171 直接拿 `configuration.isPressed` 做动画；快速点按时 true→false 可能落在同一帧，画面来不及亮。
   → v2.4.172 **加回 160ms 最短可见**：仍然只留一套 `PressFeedbackButtonStyle`，仍然不挂 `ScrollTouchFix`、不挂每行 `DragGesture`；滚动归系统，点击归按钮。

**保留 v2.4.171 的下载全源修复**

- 下载时 QQ **`shc` + `c.y` 两条腿合并**（按 mid 去重）；搜索页/播放仍只走 `shc` 快腿。
- 本地已有同一条录音 → 弹窗新增 **「使用本地文件」**，不再逼用户“仍然下载”后再被告知没无损。
- 全部源都没有无损，才走 320k 降档提示。

**待实机验证四条**

1. 搜 `see you again`：排版恢复单行，不再首行被切/挤压；长标题略缩小。
2. 点搜索、下载、播放页按钮：每一下都有可见反馈（按下缩/暗，或整行亮 160ms）。
3. 截屏那首歌：本地已有 FLAC 时，另一个入口点下载应先弹「使用本地文件」；若仍要下载，广搜应能找到无损；全无才 320k。
4. 下载 tab 滚动应比 v2.4.171 顺（每行不再挂 DragGesture/ScrollTouchFix）。

**风险与未知**

- 160ms 最短可见仍是本地 Task 计时；若真机极快点按仍看不到，下一步改帧驱动。它不再抢滚动手势。
- `c.y` 是否真返回有效 mid 还没实测（本会话请求预算 2/2）；v2.4.172 只是把两条腿都放进候选池。
- 搜索标题的 `minimumScaleFactor(0.85)` 是“尽量少截断”，不是保证 100% 完整；极长标题仍可能省略。

**回滚**：`git revert 013691c` 会回到 v2.4.171 的坏 UI，不建议；要回旧版请直接装 v2.4.170。

### v2.4.170 / 348 · 下载兜底按候选档位预检（320k 不再被“无损”规则误杀）

| 项 | 值 |
|---|---|
| 提交 | 0bddc47 |
| CI | #357 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.170-0bddc47-r357-ios-unsigned.ipa · 4,316,477 B · sha256 dd3b57b6eb22b106… |
| 主二进制 | 16,372,984 B · sha256 59eba414e2aa878b…（上一版 47a7da052153974e…） |
| 包内版本 | 2.4.170 / 348 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 6/6 通过；SelfTest 同步（CI 跑） |

**截屏抓到的真因（20:13 四张图）**

- App 实际用的 QQ `id=004PgwF51nV0bL`（不是之前测的 `0015PIgd3dVsjL`）。
- 候选 **17 条全是 meting 网易 320k**（9,183,652 B），没有一条 FLAC/QQ/落月。
- 每一条都被 **“无损只有 8MB（229s 的歌应 ≥15MB）”** 拒掉——因为
  `DownloadPreflight.check` 用**用户选的档位（无损）**去校验所有候选；
  320k 候选全被无损的 15MB 规则误杀，`passing` 为空，兜底也就 `第0名 —`。

**修法**

- 预检改成按**候选自己的档位**做：320k 用 320k 的规则，128k 用 128k 的规则；
  只有“目标档”才用 `want` 的规则。`picked` 仍然只认 `quality == want`。
- 结果：点无损但只有 320k 时，面板会明确显示「只有 高品 320k」并让你确认下载，
  不再说“没有可用音源”。

**这版不做什么**

- 不会把 320k 冒充无损；候选里没有 FLAC 就是没有。若这首歌必须无损，
  下一步要单独测 `004PgwF51nV0bL` 的落月源/换源，不是回退能解决的。
- 保留 v2.4.169 的本地文件循环修复、取源诊断、无损最小体积闸。

**待实机验证三条**

1. 对《See You Again》点「无损 FLAC」：面板应显示「只有 高品 320k」，确认后能下载；不再“没有可用音源”。
2. 若某首歌确实有 FLAC 候选：仍然优先无损，不受这次兜底影响。
3. 之前那条本地 FLAC：不再 0:00 循环；应提示“本地文件损坏，已改在线播放”或直接在线起播。

**回滚**：`git revert 0bddc47`（若你更想回到 v2.4.167 + 搜索提速，也可以直接装旧包/回退分支）。

### v2.4.169 / 347 · 修“本地文件 0:00 换源循环” + 下载取源诊断

| 项 | 值 |
|---|---|
| 提交 | d5038e0 |
| CI | #356 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.169-d5038e0-r356-ios-unsigned.ipa · 4,315,272 B · sha256 e4a3dfa85d4d5e92… |
| 主二进制 | 16,372,984 B · sha256 47a7da052153974e…（上一版 d644dcf5cd03ecac…） |
| 包内版本 | 2.4.169 / 347 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_download_fix_2026_12_06.swift` 4/4 通过；SelfTest 同步（CI 跑） |

**问题 1：本地文件 0:00 + 一直“已换源”**

录屏 19:42：点「酷狗 3:49」那条 → 播放页 `FLAC / 本地 / 本地播放`，进度 **0:00**，
底部反复“播放失败（源可能已失效），已换源”。

根因：`handleCachedFileFailure` 只保护 `"播放缓存"`；`"本地文件"` 失败后走
`rejectSource → beginLoad → loadCurrent`，又优先命中同一个本地文件，形成死循环。

修法：
- `handleDownloadedFileFailure`：把下载文件标失败、清本地路径缓存、改在线一次。
- `DownloadManager.markLocalFileBroken`：条目落 `.failed`，文件不删（下载页可见/可删）；
  `rowFacts` 对 `.failed` 返回 `filePath: nil`，不会再把坏文件塞回来。

**问题 2：下载无损说“四家都取不到音源”**

实测反证：落月对 mid `0015PIgd3dVsjL` 返回 **798kbps / 22,898,323 B / fLaC /
44.1kHz·16bit / 229.53s**——**不是没无损**。App 失败原因未钉死：可能是落月共享账号
风控冷却，或 App 用的 mid 不同（另一个候选 mid 落月回 `110000`）。

修法：
- 失败面板保留 `plan.debug`（含 `id=<platformID>`、`冷却中：…`、候选/身份闸/预检原因），
  可长按复制；按钮改「重试」；文案不再写死“四家都取不到”。
- `PlaybackTrace` 同步记录「下载取源」，设置 → 播放诊断能直接看到。

**问题 3：截断的无损文件会被标“已下载”**

`DownloadIntegrityRules.check` 增加 `isLossless` 最小体积闸：时长 ≥120s 且文件 <10MB → 拒，
上游不给 Content-Length 时也能拦住截断的 FLAC。

**待实机验证三条**
1. 复现 19:42 的操作：点那条已下载的酷狗 FLAC → 不再 0:00 循环；应提示“本地文件损坏，已改在线播放”或直接在线起播。
2. 下载无损：失败面板应出现「取源诊断」，首行有 `id=…`；若显示“冷却中：落月 QQ”，等 5 分钟点「重试」；仍失败就把诊断截图发群里。
3. 正常无损下载：22.9MB 级别的 FLAC 能完成并播放；<10MB 的“无损”会被拒。

**说明**：落月是共享账号，会 `110001` 风控；客户端不能绕过风控，只能把原因说清 + 让你重试。
**回滚**：`git revert d5038e0`。

### v2.4.168 / 346 · QQ 搜索改成「移动端点 2s → 网页 3s → meting 2s」

| 项 | 值 |
|---|---|
| 提交 | bc7ef03 |
| CI | #355 ✅（logic tests + build 都成功） |
| 产物 | JZ-Music-v2.4.168-bc7ef03-r355-ios-unsigned.ipa · 4,309,285 B · sha256 c59b8a82e1a662e3… |
| 主二进制 | 16,348,992 B · sha256 d644dcf5cd03ecac…（上一版 91159ee38f165d0b…） |
| 包内版本 | 2.4.168 / 346 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r_qq_mobile_2026_12_06.swift` 18/18 通过；SelfTest 同步（CI 跑） |

**问题**：QQ 搜索原来第一腿是 `c.y.qq.com/.../client_search_cp`，超时 7s；
`SearchService` 每平台只有 8s，第一条一卡，meting 兜底只剩 1s → 用户看到「QQ 超时」；
而且搜索页要等四个平台都完成才排序，QQ 一卡整页都慢。

**改法**：

1. 第一腿换成 QQ 官方移动搜索 `shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp`（2s，
   `p/n/w + format=json + from=android`）；本机实测 369ms（桌面 UA）/ 499ms（App 的 iPhone UA），20 条/页。
2. 原 `c.y` 降为第二腿（3s），meting 第三腿（2s）；总 7s，给外层 8s 留 1s。
3. **只有第 1 页走 `shc`**；翻页直接走已验证的 `c.y`（`shc` 分页未验）。
4. 两条腿共用 `parse`：`code == 0` 且 `data.song.list` 非空才算成功，「200 但 0 条」不再当成功。
5. 历史：desktop 端 2026-11 就换过 `search_for_qq_cp`，iOS 一直没搬；这次是补移植，不是回滚。

**待实机验证三条**
1. 搜「晴天」「稻香」「周杰伦」：QQ 行应很快出 20 条，不再长时间转圈/「超时」。
2. 搜索结果点「查看更多」翻第 2 页：结果不重复、能继续往下。
3. 封面仍正常（QQ 封面走 `albummid` 拼 `y.gtimg.cn`，本次未改）。

**回滚**：`git revert bc7ef03`（恢复 `c.y` 7s 首腿 + meting 8s）。

### v2.4.167 / 345 · 歌手档：名单精确匹配 + 区分大小写（只有搜索框这一处）

| 项 | 值 |
|---|---|
| 提交 | 5446163 |
| CI | #354 ✅ |
| 产物 | JZ-Music-v2.4.167-5446163-r354-ios-unsigned.ipa · 4,307,766 B · sha256 a20bde189f846cd3… |
| 主二进制 | 16,344,408 B · sha256 91159ee38f165d0b…（上一版 d8e21f49319e3e6d…） |
| 包内版本 | 2.4.167 / 345 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 28/28 通过；SelfTest 同步（CI 跑） |

老板 15:12 录屏：歌手档里混进了 `星輝抵达`（鸣潮先约电台/bai…）、`SHINING LINE`（Raki, Aine…）、
`ダイヤモンド`（松永あかな、木…）；另有 `魔怔舔狗小曲 / Waka`（大写）也被当成同一个。

**三条口径（老板 15:12 + 15:33 拍板）：**

1. **不要求主歌手**：`Raki、Aine、waka` 这种他在名单里的歌要保留——他确实参与了。
2. **一个字母不一样都不通过，大小写也要判**：只做繁→简，不转小写、不转全角。
   `waka` / `Waka & X` / `Raki、Aine、waka` 通过；`Waka`（大写）、`ＷＡＫＡ`（全角）、
   `Waka Flocka` 不通过。
3. **只有搜索页「歌手」档这么比**：`ArtistSearchRules.fold`（繁→简 + 小写）保持原样，
   歌手大全、播放页点歌手、同名去重等全部不受影响。

> 关于 `Waka`：那是**同名的另一个账号**（唱中文梗曲），不是日本那位 waka。
> 以前把大小写折叠成同一个人，所以混了进来；现在大小写不同就判为不同。

**残留（说明清楚，不修）：** 两个**完全同名同大小写**的不同歌手仍然分不开——那只能靠平台给的
歌手 id（我们只有酷我的）。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：`Waka`、`ＷＡＫＡ`、`Waka Flocka` 那些都不再出现；
   `Raki、Aine、waka` 这类他在名单里的保留。
2. 搜 `Waka`（大写）：只出大写那条。
3. 其他一切照旧：歌手大全搜「黄霄云」仍能出、播放页点歌手仍正常。

### v2.4.166 / 344 · 歌手档严格匹配 + 修「再次跳转落到空白搜索页」

| 项 | 值 |
|---|---|
| 提交 | e3716bb（含 c74eed6 的代码） |
| CI | #353 ✅（#352 因 SelfTest 两条旧期望值红了一次，已修） |
| 产物 | JZ-Music-v2.4.166-e3716bb-r353-ios-unsigned.ipa · 4,307,179 B · sha256 cf37f8a03ec194ed… |
| 主二进制 | 16,344,128 B · sha256 d8e21f49319e3e6d…（上一版 dc1782689f86065d…） |
| 包内版本 | 2.4.166 / 344 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 23/23 通过；SelfTest 同步（CI 跑） |

**① 歌手档从"包含"改成"严格"**（老板 14:09 截屏：`Mia Martina/Waka Flocka` 靠名字里含 waka 混进来）

- 歌手串按 `/ & 、` 拆开，任一段**等于**关键词才算；繁→简 + 大小写归一。
- 歌名 / 专辑**保持包含**（`ルナ` 与 `ルナ (月亮)` 是同一首歌的两个平台版本，严格会把后者筛掉）。
- 综合保持模糊。文案改成「只看歌手是「waka」的 · N 首」。

**② 「在搜索页时再次跳转却跳出来了」**（老板 14:12 录屏）

根因：**发现页和搜索页都在监听 `pendingSearch`**。播放页点歌手走兜底时
`searchForArtistName` 写 `pendingSearch` → 发现页 `openSearchIfIntentAsked()`
立刻 `showSearch = true`，**又推了一个全新的搜索页**（新实例 `@State` 全空）；
旧搜索页同时也收到了这个词并消费掉。播放页一收，露出来的就是那个空白新页 —— 看起来像"被弹出来了"。

- 加 `AppRouter.searchPageDepth`：搜索页 `onAppear` +1 / `onDisappear` -1，
  发现页只在 `searchPageDepth == 0` 时才程序化 push。
- 兜底：记 `AppRouter.lastArtistJump`，万一还是开了新实例，8 秒内把关键词 + 范围还原
  （`SearchJumpRules.window`），不会再停在搜索首页。
- 过了窗口就不还原——用户自己重新打开搜索，不该复活旧词。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：`Mia Martina/Waka Flocka` 不再出现，只剩真叫 waka 的。
2. 在搜索结果页点一首歌 → 播放页点歌手（走兜底）→ 收起播放页：应回到**同一条搜索**（歌手档、还是那个词），不再是空白搜索页。
3. 歌名/专辑档不受影响（`ルナ` 仍能搜到 `ルナ (月亮)`）。

### v2.4.165 / 343 · 搜索三档统一成同款列表（歌手档按歌手字段筛）

| 项 | 值 |
|---|---|
| 提交 | dc7b0c2 |
| CI | #351 ✅ |
| 产物 | JZ-Music-v2.4.165-dc7b0c2-r351-ios-unsigned.ipa · 4,301,700 B · sha256 ca40d75ad6becd77… |
| 主二进制 | 16,324,600 B · sha256 dc1782689f86065d…（上一版 493a32206ee4f33d…） |
| 包内版本 | 2.4.165 / 343 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 17/17 通过；SelfTest 同步改口径（CI 跑） |

老板 13:45 截屏：搜 `waka` 切「歌手」，出来 **24 个完全不相干的人**（播客号「鸣潮先约电台」、
说唱歌手、Manga 头像）——酷我对"查不到这个名字"会退回一堆模糊歌手，比歌曲列表更让人迷路。

**按老板口径改（原话：「只要歌手有 waka 就展示，无论歌名是什么；展示结果和综合的样式一样」）：**

- 四档**长得一模一样**：都是同一款歌曲列表，只是筛的字段不同。
- 歌手档：歌手字段含关键词就留下；歌名/专辑档：分别筛歌名/专辑名（繁→简 + 大小写归一）。
- 删掉上一版的「歌手卡片 / 唯一命中直列歌」那套（真机上更难用）。
- 播放页「未收录」跳搜索仍然落到歌手档，现在看到的就是"歌手名含这个名字"的歌。

**代价（已确认并写进 docs/requirements/2026-12-05-搜索范围.md）：**
同名不同人分不开——同一个名字下的不同歌手会一起出现。换来的是四档样式一致、结果一定是歌、能直接播。

**待实机验证三条**
1. 搜 `waka` 切「歌手」：每条结果的歌手字段都含 waka，样式和综合档一样，不再是头像墙。
2. 「歌名」「专辑」档同理，各筛各的字段。
3. 播放页点「未收录」歌手 → 搜索页以歌手档打开，看到"歌手名含这个名字"的歌。

### v2.4.164 / 342 · 搜索范围（综合/歌名/歌手/专辑）+ 同名歌手去重

| 项 | 值 |
|---|---|
| 提交 | eb65618 |
| CI | #350 ✅ |
| 产物 | JZ-Music-v2.4.164-eb65618-r350-ios-unsigned.ipa · 4,334,101 B · sha256 9716315f6cbd549e… |
| 主二进制 | 16,472,184 B · sha256 493a32206ee4f33d…（上一版 f8231a82523daeb4…） |
| 包内版本 | 2.4.164 / 342 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r342_mini_assertions.swift` 15/15 通过；SelfTest 加 11 条（CI 跑） |

老板 13:17 截屏 + 录屏，两件事。

**① 搜索只有综合档，`waka` 这种通用名搜出来一屏各国的同名歌手**

- 搜索页新增四档：**综合**（原样）/ **歌名**、**专辑**（本地按字段收窄，繁→简归一）/
  **歌手**（先认人再列内容）。
- 歌手档（老板拍板"唯一就直列歌，多位先选人"）：
  - 酷我档案**唯一命中** → 直接列他的歌（可播），列表上方一张他的卡片可进歌手页；
  - **多位同名** → 先给歌手卡片挑（和歌手大全同一套格子）；
  - **一位都没有** → 明说"酷我没查到这位"，并给「改用综合搜索」。
- 播放页「未收录」歌手点下去 → 搜索页以**歌手档**打开（`router.pendingSearchScope`）。
- 需求档案：`docs/requirements/2026-12-05-搜索范围.md`（结论 A 做；条件：歌手档必须"先认人"，
  否则同名不同人分不开，增量归零）。

**② 同一位歌手出现两行**

`R!N/Gemie` 是**双人组合的名字**（名字里天然带 `/`），按 `/` 拆成 `R!N`、`Gemie` 两段后
两段都解析到同一位歌手 → 两行同名同头像。现在按**解析出来的歌手 id 去重**
（名字段数 ≠ 人数；未收录行 id 为空，各自保留）。

**已知上限**：歌手档只认酷我档案。酷我没收录的歌手（很多日系）依然查不到人，
这时候只能退综合搜索 —— 下一版若要覆盖，再加网易的歌手搜索（`type=100`）。

**待实机验证四条**
1. 搜 `waka` 切「歌手」档：出歌手卡片或直列他的歌，不再是各国 Waka 混排。
2. 切「歌名」档搜同一词：每条歌名都含这个词；「专辑」档同理。
3. 《Saving Us》点歌手：只出两行（R!N/Gemie、SawanoHiroyuki[nZk]），不再重复。
4. 播放页点一位「未收录」歌手 → 搜索页以「歌手」档打开。

### v2.4.163 / 341 · 点歌手：歌里有几位就几行（未收录也占一行）

| 项 | 值 |
|---|---|
| 提交 | 6f09719 |
| CI | #349 ✅ |
| 产物 | JZ-Music-v2.4.163-6f09719-r349-ios-unsigned.ipa · 4,290,633 B · sha256 2246d087ad15090f… |
| 主二进制 | 16,284,096 B · sha256 f8231a82523daeb4…（上一版 64c7c34b0258726b…） |
| 包内版本 | 2.4.163 / 341 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r341_mini_assertions.swift` 10/10 通过；SelfTest 加 6 条（CI 跑） |

老板 12:49 录屏：`Aqu3ra/月見ヤチヨ (cv.早見沙織)/超かぐや姫！` 三位歌手，点播放页只弹 2 行。

**根因**：`openCurrentArtist` 是"查到档案才加一行"（`guard let best = bestMatch(...) else { continue }`），
查不到的歌手直接跳过 → 整行消失。第 3 位「超かぐや姫！」是企划名，酷我没有它的歌手档案
（酷我自己给这首歌挂的也只有「Aqu3ra&早見沙織」两位），于是列表只剩两行。

**改法：**

- 名单以**歌里写的歌手**为准（`uniqueTapNames`：繁简去重、保持顺序、上限 12），歌里有几位就几行。
- 卡片**先出、档案逐行补**（行尾转圈），不再让歌手名干等；查到就换成酷我那一份（真名/真头像/真曲目数）。
- 查不到的标「未收录」，头像按老板拍的口径：
  搜他的名字 → **优先他自己 solo 记录那张图** → 其次他参与的合唱记录 → 都没有就用
  **当前播放这首歌的封面** → 再没有就用名字首字。
  （只认确实挂他名字的记录：搜到的第一首如果没挂他，那张脸可能是别人的。）
- 点「未收录」那行走**搜索**（不进歌手大全）；点有档案的照旧进歌手页。

**待实机验证三条**
1. 《星降る海》点歌手：应出 **3 行**（Aqu3ra / 早見沙織 / 超かぐや姫！）。
2. 点「超かぐや姫！」那行：不进歌手大全，直接给搜索结果的页。
3. 普通两位歌手的歌（如「周杰伦、袁咏琳」）：照旧两行、都能进歌手页，没有多余的空行。

### v2.4.162 / 340 · 歌手搜索统一走档案 + 选人窗去掉"大窗"

| 项 | 值 |
|---|---|
| 提交 | 87d9cc3 |
| CI | #348 ✅ |
| 产物 | JZ-Music-v2.4.162-87d9cc3-r348-ios-unsigned.ipa · 4,283,023 B · sha256 b888855398c13f42… |
| 主二进制 | 16,248,360 B · sha256 64c7c34b0258726b…（上一版 0d1ee92a5b74defb…） |
| 包内版本 | 2.4.162 / 340 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r340_mini_assertions.swift` 17/17 通过；SelfTest 加 14 条（CI 跑） |

老板 11:35 录屏 + 原话：「搜索'黄霄云'搜不到，搜索'黄霄雲'又能搜到了但是头像怎么是错的，
点进去歌曲又是对的；而从《侧脸》播放页点击名字跳过去列表又是对的、头像也是对的。」
以及：「选人弹窗好看了很多，但整个窗口非常大、透明度很高，我只想在下面弹一个小窗口。」

**① 一个现象两个根因（都在"搜歌反推"这条腿上）**

| # | 根因 | 修法 |
|---|---|---|
| 1 | 名字比较只做小写/去标点，**不做繁→简**：库里存「黄霄雲」，敲「黄霄云」→ 一条都匹配不上 | `ArtistSearchRules.matchScore` 改走 `fold`（繁→简 + 小写 + 去标点） |
| 2 | 头像取 `web_artistpic_short` = **那条歌记录的配图**，不是歌手头像；合唱记录会把主唱/封面套到另一位头上；曲目数恒 0；artistid 是歌记录里挂的那个号（同名衍生号） | 搜索腿改 `ft=artist` 歌手档案 + `rankProfiles`；真头像 / 真曲目数 / 官方 id |

- `ArtistFeed.search`：先档案（`ft=artist`）、后兜底（`ft=music` 反推）；两条腿都报错才显示"这次没搜成"。
- `rankProfiles`：只留最好一档（精确 > 前缀 > 包含）→ 同名去重留曲目多的 → 曲目数降序；
  名字全对不上（拼音/英文名）保留接口原序，不把人生吞。
- 兜底那条不再贴歌记录头像，只从"单人记录"取；合唱记录宁可留空（界面走名字首字）。
- 结果副标题：外文名 > 「N 首」 > 「歌手」——N 现在是真值（以前恒显示"歌手"）。

**② 选人窗**

上一版在 sheet 里又铺了一层 `Color.black.opacity(0.45)`，它跟 sheet 一样大（几乎全屏），
所以看着是"一扇非常大、还很透的窗"。已删除——系统自带整屏压暗仍在
（逐帧量过：状态栏区域亮度 29.6 → 19.4，说明暗底本来就是全屏的），屏幕上只剩底部卡片。
卡片最多露 4 行（320pt），多了窗内滑；点外面 / 下滑都能关。

**实测（2026-12-05，2 次只读 GET，未重试）**
`ft=artist&all=黄霄云`（简体）→ TOTAL=72，第一条 `ARTIST=黄霄雲 / ARTISTID=256643 /
SONGNUM=642 / ALBUMNUM=131 / PICPATH=240/s4s38/49/4259532615.jpg`，与播放页那一页一致。

**待实机验证三条**
1. 歌手大全搜「黄霄云」（简体）能出，头像就是她、副标题「642 首」。
2. 点进去那页与从播放页点歌手进去的是同一页（642 首 / 131 张专辑 / 同一份热门顺序）。
3. 播放页点多位歌手：底部只有一张小卡（不再是全屏透明大窗），5 位以上窗内可滑，
   点外面或下滑都能关。

### v2.4.161 / 339 · 合唱选人弹窗重做（真实头像 + 去标题/取消 + 紧凑）

| 项 | 值 |
|---|---|
| 提交 | 784e7cd |
| CI | #347 ✅ |
| 产物 | JZ-Music-v2.4.161-784e7cd-r347-ios-unsigned.ipa · 4,279,495 B · sha256 49d62910a0108cf0… |
| 主二进制 | 16,243,200 B · sha256 0d1ee92a5b74defb… |
| 包内版本 | 2.4.161 / 339 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r339_mini_assertions.swift` 9/9 通过 |

老板五条：去标题 / 补头像 / 去取消 / 行高均匀 / 弹窗压低且多了可滚动。

**头像根因**：原来的"搜歌手"用 `ft=music` **搜歌反推**歌手——没有头像、`musicNum=0`（所以显示"0 首"）。
改用酷我的**歌手搜索** `client=kt&ft=artist&rformat=json`：实测
「一棵小葱」170 首、「张曦匀」462 首，`PICPATH` 都在。该接口返回**单引号伪 JSON**，
解析走已有的 `KuwoParser.extractAbsList`（`JSONSerialization` 会失败）。

| 项 | 做法 |
|---|---|
| 头像 | 三级兜底：① 歌手头像 → ② 该歌手第一首歌的**专辑封面** → ③ 当前播放歌曲封面；统一走 `RemoteArtwork` |
| 标题 | 去掉 |
| 取消 | 去掉；改成**全屏透明 sheet + 底部卡片**，点卡外/下滑关闭 |
| 行高 | 76pt 固定、头像 52，均匀 |
| 高度 | 按人数自适应，上限 420，超出卡内上下滑 |

### v2.4.160 / 338 · 合唱选人改用原生底部 sheet（修"只剩取消"）

| 项 | 值 |
|---|---|
| 提交 | b8ebe2a |
| CI | #346 ✅ |
| 产物 | JZ-Music-v2.4.160-b8ebe2a-r346-ios-unsigned.ipa · 4,272,863 B · sha256 9d34e34722fc458d… |
| 主二进制 | 16,214,568 B · sha256 f88140e01d639319… |
| 包内版本 | 2.4.160 / 338 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |

老板：合唱选人弹窗有显示 bug（功能正常）。录屏（10:46）里只看到一块通栏面板 + "取消"，
标题和歌手行**没渲染出来**。

**根因**：上一版用"自绘 overlay + 手动定位 + 自绘圆角"，在播放页这一层（全屏 cover + 自定义手势/偏移）
布局不可靠——`VStack` 的内容没画出来，只剩最后一个按钮。

**改法**：换成**原生 detent sheet**，布局交给系统：

| 项 | 做法 |
|---|---|
| 高度 | `.presentationDetents([.height(72 + n×62 + 56)])`，随人数变 |
| 外观 | 圆角 22、深色背景、拖拽指示条 |
| 选人 | 先记 `pendingArtistAfterChooser`，`onDismiss` 里再打开歌手页（两个 sheet 不同时弹） |

内容不变：标题 + 每位（首字头像 / 名字 / 多少首 / 箭头）+ 取消。

### v2.4.159 / 337 · 兜底搜索不弹键盘 + 合唱选人底部弹窗

| 项 | 值 |
|---|---|
| 提交 | e9db777 |
| CI | #345 ✅ |
| 产物 | JZ-Music-v2.4.159-e9db777-r345-ios-unsigned.ipa · 4,274,352 B · sha256 510528c74bb4df19… |
| 主二进制 | 16,230,728 B · sha256 3310af716261b52f… |
| 包内版本 | 2.4.159 / 337 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |

老板两条：
1. 兜底进搜索时**键盘自动弹**；
2. 合唱（≥2 位歌手）**默认找第一个**，没区分。

| 问题 | 修法 |
|---|---|
| 键盘 | `AppRouter.suppressSearchFocus`：兜底搜索前置位；`SearchTabView` 的"晚 0.3s 自动聚焦"读到就跳过并复位。用户点输入框照常弹。 |
| 合唱 | 逐个名字查：命中 1 位 → 直接进；**≥2 位 → 播放页底部自定义小卡**（头像 / 名字 / 多少首 / 取消，点卡外收起）；0 位 → 搜索。 |

小卡是自绘的（暗底 + 圆角 22 + 发丝边），不用系统 action sheet，和播放页的质感一致。

### v2.4.158 / 336 · 播放页点歌手 → 歌手页（找不到退回搜索）

| 项 | 值 |
|---|---|
| 提交 | 1795e51 |
| CI | #344 ✅ |
| 产物 | JZ-Music-v2.4.158-1795e51-r344-ios-unsigned.ipa · 4,251,429 B · sha256 b7209194a4b361f1… |
| 主二进制 | 16,112,576 B · sha256 0860ad72d6660da2… |
| 包内版本 | 2.4.158 / 336 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r336_mini_assertions.swift` 15/15 通过 |

老板：播放页点歌手看不到他的歌 → 跳到"歌手大全"里这位歌手的页；**找不到就用歌手名去搜索**。
两个都是现有模块，不新造。

| 步骤 | 实现 |
|---|---|
| 歌手名 | 从 `Text` 改成 `Button`，`.linkPress` 反馈（亮起 + 淡胶囊底 + 缩 0.97，无触觉） |
| 找歌手 | `KuwoArtist.fetchArtists(keyword:)` → `ArtistSearchRules.bestMatch` |
| 命中 | `sheet` 打开同一个 `ArtistDetailView`（与"发现 → 歌手 → 点进去"完全一致） |
| 没命中 | 收起播放页 → 切发现 → `router.pendingSearch = 歌手名` → 现有搜索页消费并执行 |

**归一化（老板追加：繁简/外文/译名是同一个歌手）**：
`fold = ICU Traditional-Simplified 繁→简 + 小写 + 去标点`，同时比 `name` 与 `alias`；
「周杰倫 / 周杰伦」「Jay Chou / 周杰伦」「Taylor Swift / 泰勒·斯威夫特」都能对上。
**没把握返回 nil**——宁可走搜索，也不乱开别人的歌手页。

### v2.4.157 / 335 · 一次改齐：通栏直角 + 松手立即淡出

| 项 | 值 |
|---|---|
| 提交 | 1a04313 |
| CI | #343 ✅ |
| 产物 | JZ-Music-v2.4.157-1a04313-r343-ios-unsigned.ipa · 4,232,910 B · sha256 24fddcf7d76a3348… |
| 主二进制 | 16,036,992 B · sha256 e8f4211c03bd5e39… |
| 包内版本 | 2.4.157 / 335 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r335_mini_assertions.swift` 8/8 通过 |

老板："不要一次只做一个，一次改好，最终整体看效果比对。"

两处都是**量出来确定不同**的，一起改：

| 项 | LP 实测 | 我们（旧） | 现在 |
|---|---|---|---|
| 轮廓 | 通栏直角：逐 y 扫边缘左右都到 0/539，上下角无缩进 | 16pt 圆角，顶/底各缩进 12px | **cornerRadius 16 → 0** |
| 松手 | 8.05s 当帧开始淡，8.42s 归零 | 铺满后再停 0.10s 才淡 | **holdBeforeFade 0.10 → 0** |

其余一个没动：底 0.59 / 核心 0.50 / 起手 0.29 / 羽化 0.80 / 长按 0.45s / 淡出 0.33s / 短按 0.20+0.20+0.30。

> 更正：上一轮报告里"我们亮度只有 23/255"是**采样采到高亮带外面**（y=572 已在带子下沿之外）。
> 纵向量测实际是 74~78，与 LP 的 79 一致——亮度这条早就对了。

### v2.4.156 / 334 · 短按也放慢成 0.20s bloom（对齐 LP 的最后一处）

| 项 | 值 |
|---|---|
| 提交 | 26021b1 |
| CI | #342 ✅ |
| 产物 | JZ-Music-v2.4.156-26021b1-r342-ios-unsigned.ipa · 4,232,518 B · sha256 42ce943302344e7e… |
| 主二进制 | 16,036,992 B · sha256 c40abd8688061225… |
| 包内版本 | 2.4.156 / 334 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r334_mini_assertions.swift` 10/10 通过 |

老板："虽然逐渐接近……但还有区别。"

逐帧复测（这次在 00:53 录屏里抓到 0.60–1.13s 一段真正的静止长按）：
**长按路径已经和 LP 对齐**——底 0.2s 淡入、核心 0.29C 起、0.45s 铺满、0.33s 退，全部与 LP 实测一致。
唯一没对齐的是**短按**：0.08s 铺满 + 0.11s 淡回 = "闪一下"；LP 是同样慢慢开一朵。

| 参数 | v2.4.155 | v2.4.156 |
|---|---|---|
| `fastRipple`（短按铺满） | 0.08s | **0.20s** |
| `shortFade`（短按淡回） | 0.11s | **0.20s** |
| `rowActionDelay`（弹页） | 0.22s | **0.30s** |

**口径变化**：0.20 + 0.20 = 0.40 > 0.30 → 恢复延续到弹页之后，由播放页接管。
断言从"恢复必须在弹页前走完"改成"**铺满**必须在弹页前走完（≥2 帧）"。

### v2.4.155 / 333 · 复刻 Light Player：整行底 + 核心两层

| 项 | 值 |
|---|---|
| 提交 | 5fd6412 |
| CI | #341 ✅ |
| 产物 | JZ-Music-v2.4.155-5fd6412-r341-ios-unsigned.ipa · 4,233,180 B · sha256 891c6536959a7caf… |
| 主二进制 | 16,036,992 B · sha256 96a946093e44575f… |
| 包内版本 | 2.4.155 / 333 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r333_mini_assertions.swift` 11/11 通过 |

老板确认 v2.4.154 的双闪 + 恢复已好，开始复刻 Light Player。

重看 LP 原片（22:57）后**修正了模型**：不是"一层宽羽化"，是**两层**——

| 层 | LP 实测 | v2.4.155 |
|---|---|---|
| 整行底 | 0 → 45/255 ≈ 18%，约 0.2s 淡入 | `baseWash 0.59 × highlight`，0.20s 淡入 |
| 核心圆 | 79/255 ≈ 31%，自身 alpha ≈ 0.15；首帧半径 ≈0.29C、亮度 ≈88%；边缘羽化 ~20% | `coreWash 0.50`、起手 0.3625（unit 0.29）、opacity 0.90、`solidStop 0.80` |
| 铺满 | ~0.45s | 0.45s easeOut |
| 淡出 | ~0.33s | 0.33s |

两层合计：`0.177 + 0.15 × (1-0.177) ≈ 0.30`。

**为什么之前一直不对**：把 LP 的"整行底"误读成"宽羽化"（0.38）——于是核心被糊成一片，
既没有边也没有层次。现在边缘收回 0.80（羽化 20%），底单独成层。

### v2.4.154 / 332 · 修长按双闪 + 点歌条恢复高亮

| 项 | 值 |
|---|---|
| 提交 | 58ebdb0 |
| CI | #340 ✅（排队被抢占两次，等了约 28 分钟） |
| 产物 | JZ-Music-v2.4.154-58ebdb0-r340-ios-unsigned.ipa · 4,231,477 B · sha256 758bc9fab669d9a7… |
| 主二进制 | 16,032,344 B · sha256 829c5c74574b5d96… |
| 包内版本 | 2.4.154 / 332 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r332_mini_assertions.swift` 6/6 通过 |

老板两条反馈："长按的时候会闪烁两次" + "Light player 会在点击后高亮后恢复"。

#### 一、长按双闪（根因：一段动画两个启动源）

```
onChange(isPressed) 先到 → activeOrigin = nil → 从**行中心**起圆
DragGesture 后到        → pressID += 1 重建   → 又从**手指处**重长
```

两段生长就是"闪两次"。修法：

- 按下时若**还没有落点** → `pendingStart = true` 挂起，不创建圆；
- 手势给到落点 → 立刻在手指处起步（只此一次）；
- 下一轮 runloop 还没等到 → 退回中心起步（极少数情况）；
- 松手时还没起步（极快点按）→ 直接放弃，不补闪。

#### 二、点歌条恢复

| 项 | v2.4.153 | v2.4.154 |
|---|---|---|
| `.rowPressToPage` | `handsOffToPage: true`（亮着等播放页盖） | **false（淡回 0.11s）** |
| 序列 | 铺满 → 一直亮 → 页面盖住 | 铺满 0.08 → 淡回 0.11 → 页面 0.22 弹 |

其余一个没动：羽化 0.38 / 起手 0.30×0.38 / 亮度 0.35 / 长按 0.45s / 淡出 0.33s。

#### 三、还差的（下一轮候选）

Light Player 有一层 **≈18% 的整行底**（0.2s 淡入）+ 31% 的核心；我们只有核心，
所以看起来"只有一团光在动"，缺"整行被托起来"的层次。候选：补 `baseWash ≈ 0.55 × highlight`、0.18s 淡入。

### v2.4.153 / 331 · 修「扩散消失」——起手缩放漏乘羽化比例（坐标系 bug）

| 项 | 值 |
|---|---|
| 提交 | cd0df77 |
| CI | #339 ✅ |
| 产物 | JZ-Music-v2.4.153-cd0df77-r339-ios-unsigned.ipa · 4,230,785 B · sha256 883915f85de3d008… |
| 主二进制 | 16,031,672 B · sha256 f18bb5741f57914c… |
| 包内版本 | 2.4.153 / 331 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r331_mini_assertions.swift` 11/11 通过 |

老板："没有扩散的视觉效果了。"

**真因是坐标系，不是参数**：`RippleFill` 把圆画到 `cover / 0.38` 那么大，
`scaleEffect` 乘的是**画布半径**；直接拿 `rippleStartScale = 0.30` 当缩放，
实际起手 = 0.30 ÷ 0.38 ≈ **0.79 倍行宽** —— 第一帧就像整条灰带糊上来，圆没有"长"的过程。

| 项 | v2.4.152 | v2.4.153 |
|---|---|---|
| 起手画布缩放 | 0.30（错） | **0.30 × 0.38 = 0.114** |
| 起手实心核心 | 0.79 × 行宽 | **0.30 × 行宽** |
| 羽化 / 亮度 / 长按时长 / 短按编排 | — | **一个没动** |

新增 `PressTiming.rippleStartUnitScale` 把坐标系写进纯函数，断言钉住 0.114，
下次再改羽化比例时不会又漏乘一次。

### v2.4.152 / 330 · 按压高亮对齐 Light Player（宽羽化 + 淡入 + 前快后慢）

| 项 | 值 |
|---|---|
| 提交 | 8f7aaf5（+ 1c1e744 修 CI 标定） |
| CI | #338 ✅（#337 因旧断言标定失败，已修） |
| 产物 | JZ-Music-v2.4.152-1c1e744-r338-ios-unsigned.ipa · 4,230,930 B · sha256 83fbd84846874738… |
| 主二进制 | 16,031,672 B · sha256 c1fd227e7f2790b2… |
| 包内版本 | 2.4.152 / 330 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r330_mini_assertions.swift` 14/14 通过 |

老板给了最终参考（Light Player 录屏，22:57），逐帧量完发现：**亮度早就对，差的是形状和节奏**。

| 维度 | 参考 | 我们（v2.4.151） |
|---|---|---|
| 填充亮度 | 27~31% 白 | 30% ✅ |
| 边缘 | 宽羽化（核心→背景跨约半屏） | 硬边 ❌ |
| 首帧亮度 | 最终亮度的 ~28%，0.2s 淡入 | 78%，一按就亮 ❌ |
| 铺满 | ~0.45s，前快后慢（easeOut） | 0.55s，easeInOut（前慢） ❌ |
| 松手淡出 | ~0.35s | 0.40s |

| 参数 | v2.4.151 | v2.4.152 |
|---|---|---|
| 圆形 | 实心硬边 | 径向渐变：实心到 0.38，再渐隐到 1.0 |
| 绘制半径 | `cover` | `cover / 0.38` |
| 起手半径 | 0.24 | **0.30** |
| 起手不透明度 | 0.78 | **0.35**（随铺满一起淡入） |
| 长按曲线 | easeInOut | **easeOut** |
| 长按铺满 | 0.55s | **0.45s** |
| 长按淡出 | 0.40s | **0.33s** |
| 短按编排 | 0.08 铺满 / 0.11 恢复 / 0.22 弹页 | **一律不动** |

**CI 插曲**：#337 挂在一条老断言上——长按从 0.55 改 0.45 后，200ms 时的进度从 0.36 变成 0.417，
超过旧上界 0.40。行为没坏，是标定值变了；上界改到 0.50，并把这条 200ms 用例补进 `r330`。

### v2.4.151 / 329 · 按压高亮回到「实心扩散圆」（修"生硬"）

| 项 | 值 |
|---|---|
| 提交 | eef48b9 |
| CI | #336 ✅（logic-tests + Xcode 构建 + 出包闸） |
| 产物 | JZ-Music-v2.4.151-eef48b9-r336-ios-unsigned.ipa · 4,228,549 B · sha256 fb4c34e2535c8077… |
| 主二进制 | 16,030,136 B · sha256 0201670aaaa28acb…（比 v2.4.150 小 1,536 B） |
| 包内版本 | 2.4.151 / 329 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r329_mini_assertions.swift` 10/10 通过 |

老板："现在这版略显生硬，不如上一版的第二层扩散。"

v2.4.150 把两层砍成一层时，**顺手把圆也改了**：柔边渐变 + 起手 45% 半径 + 100% 亮度。
结果按下那一帧直接是一大块柔光，没有"从指尖长出去"的过程——这就是"生硬"。

这一轮**只回滚圆**，45% 整行灰块保持删除（第四十七轮的决定不变）：

| 改动 | v2.4.150 | v2.4.151 |
|---|---|---|
| 整行 45% 灰块 | 已删 | **保持删除** |
| 圆形 | 径向渐变（柔边） | **实心圆**（`Circle().fill(color)`） |
| 起手半径 | 0.45 | **0.24** |
| 起手不透明度 | 1.0 | **0.78** |
| 绘制半径 | `cover / 0.68` | `cover` |
| 时间轴 | 短按 0.08s / 长按 0.55s | **不动** |

行为口径（没动）：短按铺满 0.08s → 0.11s 淡回（会弹播放页的行不做恢复，亮到被盖住）；
长按 0.55s 铺满 + 停 0.10s + 0.40s 退。

### v2.4.150 / 328 · 按压态改成「单层柔光」＋ 起播放回延后（修"一闪而过"）

| 项 | 值 |
|---|---|
| 提交 | 21529f6 |
| CI | #335 ✅（logic-tests + Xcode 构建 + 出包闸） |
| 产物 | JZ-Music-v2.4.150-21529f6-r335-ios-unsigned.ipa · 4,230,702 B · sha256 2827047b87d4307f… |
| 主二进制 | 16,031,672 B · sha256 672ecafed4747c53…（比 v2.4.149 大 14,880 B） |
| 包内版本 | 2.4.150 / 328 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r328_mini_assertions.swift` 8/8 通过 |

两件事一起修。

#### 一、按压态：两层 → 一层（老板："直接亮 45% 显得杂乱，不简约高级"）

按下那一帧原来同一行里有 **两种灰 + 一道硬边**：
- 45% 的整行底色 → 0.30 × 0.45 = **0.135 白**（硬边、无过渡）
- 里面压一颗更亮的圆 → **0.30 白**（差近一倍，`Circle().fill` 没有羽化）

| 改动 | 值 |
|---|---|
| 整行底色 `baseWash` | **删除**（两层叠色是"杂乱"的来源） |
| 扩散圆起手半径 `rippleStartScale` | 0.24 → **0.45**（一碰就是小半行） |
| 扩散圆起手不透明度 `rippleStartOpacity` | 0.78 → **1.0**（单一色调，变的只有面积） |
| 边缘 | `Circle().fill(纯色)` → **径向渐变**：实心到 `rippleSolidStop = 0.68`，再羽化到 0 |
| 圆的绘制半径 | `cover / 0.68`（让"实心部分"正好等于盖满半径 → 铺满时整行均匀，柔边落在行外，不会四角发淡） |
| 填充时长 | 短按 0.08s easeOut 不变；长按 0.55s 慢铺满不变 |

#### 二、起播放回"延后那一拍"（修"一闪而过，复现率挺高"）

**录屏逐帧量到的证据**（12:47 那条 21 秒，下载页，30fps）：

| 帧 | 时间 | 那一行增量 | 发生了什么 |
|---|---|---|---|
| f229 | 7.600s | **+42.16** | 高亮出现，圆还在长大 |
| f230 | 7.633s | **+42.21** | 继续长大（还处在"按下"阶段） |
| f231 | 7.667s | **+42.22** | 继续长大 |
| f232 | 7.700s | **−1.06** | **一帧归零，没有任何过渡帧** |
| f240 | 7.967s | — | 播放页起滑（正好 220ms 后，和代码一致） |

关键：**f232 这一帧，迷你条的歌名同时变了**（像素差 23.81，其它帧 0.2~0.5）。
歌名变 = `player.play(...)` 真正执行的那一帧。

所以不是"动画太快没演完"，是**被功能动作当场清掉的**：第四十五轮把起播提前到点按当帧
（"耳朵比眼睛快"），而 `player` 是全局 EnvironmentObject，`play()` 一执行就发变更通知、
整页重算，行里的按压高亮状态被一起清掉。播放页照旧 220ms 后才弹，于是看到的就是"闪一下"。

**改法**：`player.play(...)` 放回 `RowTap.afterHighlight` 里（12 个点歌入口全改）；
只动 `recentSongs` 的 `recordPlayed` 仍然立刻做。代价是声音晚 220ms —— 那本来就是
v2.4.147 的行为，老板之前没抱怨过，而"演不完的反馈"更亏。

#### 备注

- 新断言钉住三件事：起手不透明度 == 1（单一色调）、起手半径 ≥ 0.35、柔边起点在 (0.4, 1)。
- 时间轴（0.08s 铺满 / 点歌条亮到被播放页盖住 / 不弹页的行 0.11s 淡回 / 长按整段）全部保持第四十六轮口径。
- 如果这版还有残留"闪"，下一步就把 `recordPlayed` 也一起延后 —— `LibraryStore` 同样会发通知让整页重算。

### v2.4.149 / 327 · 去掉点歌条「高亮之后的恢复」，亮到被播放页盖住再无声清掉

| 项 | 值 |
|---|---|
| 提交 | 036f0d1 |
| CI | #334 ✅（logic-tests + Xcode 构建 + 出包闸） |
| 产物 | JZ-Music-v2.4.149-036f0d1-r334-ios-unsigned.ipa · 4,228,539 B · sha256 8cd60d34311f33bf… |
| 主二进制 | 16,016,792 B · sha256 74c3d7b1d2aec0f5…（比 v2.4.148 大 160 B） |
| 包内版本 | 2.4.149 / 327 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r327_mini_assertions.swift` 8/8 通过 |

**老板（2026-12-04 12:15）**：「我现在又觉得这个点击高亮之后恢复不太好，针对现有的点击反馈动画，
只把高亮后恢复的动作去掉，我看看效果。」

**做法：不是删掉恢复，是把"有没有东西接管"这个条件显式化。**

| 行 | 铺满之后 | 理由 |
|---|---|---|
| 点歌条（会弹播放页的 12 个入口） | **不做恢复**。高亮一直亮着，等播放页把它盖住，再在看不见的时候**无动画清掉**（`fade == 0`） | 恢复动画和播放页上滑是两次动作，叠在一起显碎 |
| 歌词行 / 搜索联想行 / 歌单行 / 播放列表行（4 个入口） | **保留 0.11s 淡回** | 它们没有页面接管，去掉恢复就变成"亮着突然消失"的硬切，那是退步 |

时间轴（点歌条）：

```
0 ─[铺满 80ms]─ 80 ─────── 一直满亮 ─────── 220 ─▶ 播放页开始上滑
                                                └ 340ms 无动画清掉（此刻这一行已被盖住）
```

`handoffToPage = rowActionDelay(0.22) + pageCoversRow(0.12) = 0.34s`。
`pageCoversRow` 来自第四十五轮那次录屏实测：播放页从起到把这一行盖住是 3~4 帧（约 0.10~0.12s）。
清的时刻必须晚于它，否则会看到行"突然一暗"。

**代码锚点**：

- `PressTiming.ripplePlan(elapsed:handsOffToPage:)` 多一个开关；`handoffToPage` / `pageCoversRow` 两个常量
- `RowPressButtonStyle.handsOffToPage` + `.buttonStyle(.rowPressToPage)` 新快捷方法
- `RipplePressModifier`：`plan.fade == 0` 时不走 `withAnimation`，直接 `glow = 0`
- 12 个点歌入口从 `.rowPress` 换成 `.rowPressToPage`；其余 4 个 `.rowPress` 原样不动

**没动的**：起手底色 45%、起手圆 24%/78%、填充 0.08s easeOut、长按整段、滑动防误亮。都保持第四十五轮口径。

**新断言**（`ios/SelfTest/main.swift`）：点歌条 `fade == 0`、清的时刻晚于"弹页 + 盖住"、填充仍是 0.08s；
不弹页的行 `fade == 0.11` 照旧。比较"差值与盖住时长"时用 `1e-9` 容差——
`0.22 + 0.12` 在二进制里不等于 `0.34`，不留容差这条断言会假红。

### v2.4.148 / 326 · 点击反馈重排：起手当帧有感 + 铺满立刻恢复 + 起播提前

| 项 | 值 |
|---|---|
| 提交 | f9242f2（前置 dfcabd6） |
| CI | #333 ✅（logic-tests + Xcode 构建 + 出包闸）· #332 已取消（跑的是没有"滑动防误亮"的中间版） |
| 产物 | JZ-Music-v2.4.148-f9242f2-r333-ios-unsigned.ipa · 4,228,481 B · sha256 7cda3954a6b9c1b8… |
| 主二进制 | 16,016,632 B · sha256 dde07b7207d37844…（比 v2.4.147 大 3,048 B） |
| 包内版本 | 2.4.148 / 326 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 本机自测 | `r326_mini_assertions.swift` 12/12 通过（zlib 桩仍让官方 SelfTest 在歌词解密那节中止，本轮口径用 mini harness 验） |

**老板（2026-12-04 11:18 录屏，14 秒）**：点歌条"手感有点延迟"。他拆解为三件事——
填充略慢、没有回到点击前状态的恢复动画、铺满后才弹播放栏。**要求总时长不变**，
恢复只能从"原来的空档"里挤，不能把弹播放页往后推。

**逐帧量出来的真实现状**（540×1168 / 30fps，行带 y=530–632，以第一次点击为 0ms）：

| 时刻 | 实测 |
|---|---|
| 0ms | 触点冒出一颗 **半径 ≈15px、白色只有 12%** 的小圆 —— 深色列表上几乎等于没变化 |
| +100ms | 铺满整行（像素增量 3 帧到顶） |
| +100~+300ms | **满亮静止 6~7 帧，像素变化 0.01~0.05（等于没动）** |
| +300ms | 播放页开始上滑，**同一帧**高亮才开始变暗 → 恢复被整个盖住，老板永远看不到 |
| +333ms | 播放页盖住这一行 |

结论：**"延迟"不在填充时长（实测只要 3 帧），在起手那两帧几乎没信息**；
恢复动画其实一直在（0.40s 淡出），只是和播放页同帧开始、被盖住。

**这一轮把 220ms 预算重新分配（总时长一分不增）**：

```
现在  0 ─[填充120]─ 120 ─[满亮静止100]─ 220 ─▶ 播放页起滑
                                            └ 同时 400ms 淡出（永远看不到）

改后  0 ─[填充80]─ 80 ─[恢复110]─ 190 ─[静30]─ 220 ─▶ 播放页起滑
```

| # | 改动 | 锚点 |
|---|---|---|
| ① | **起手当帧有感**：按下瞬间整行先铺 `baseWash=45%` 的底色（不做动画），扩散圆起点从 6% 半径 / 40% 不透明度提到 **24% / 78%** | `Components.swift` 的 `RipplePressModifier` 背景层 |
| ② | **填充曲线换 easeOut**（前段发力），短按 120ms → **80ms** | `RippleFill.frontLoaded` |
| ③ | **铺满立刻恢复**，中间不再停 `holdBeforeFade`；短按恢复 **110ms**（长按仍是 0.40s） | `PressTiming.ripplePlan` 新增 `fade` 字段 |
| ④ | 恢复在 190ms 结束，播放页仍 **220ms** 弹，中间留 30ms 让眼睛看到"已恢复" | `PressTiming.shortTapTotal` |
| ⑤ | **起播提前**：`player.play` + `recordPlayed` 不再跟着延后，只有"开播放页"延后 220ms（12 个点歌入口全改） | `RowTap` 注释改口径 + 11 个 View + `DownloadsTabView` |
| ⑥ | **滑动防误亮**（本轮自查追加）：起手底色让"滑动列表"也会亮 45%，加"位移 > 8pt 即当滑动、立刻收掉" | `RipplePressModifier` 落点手势 |

**⑥ 为什么必须有**：起手从"看不见的暗点"变成"整行亮 45%"之后，手指一碰就滑（滚动列表）
会让整行闪一下。以前这个误亮一直存在，只是因为起手太暗没人发现。这是 ① 的必然副作用，
所以同一轮补上。

**为什么不按"延后整包"继续**：第三十九轮把"播放 + 记最近 + 开播放页"一起延后 220ms，
但真正会盖住行高亮的只有"开播放页"。`recordPlayed` 只动 `recentSongs`（独立列表），
不改当前列表顺序，不会打断高亮；`player.play` 的取流本来就在 `beginLoad` 的后台 Task 里。
所以声音可以立刻起——耳朵比眼睛快，这是"延迟感"最省力的解法。

**长按整段不动**：老板明说"长按没有问题"。`ripplePlan` 里 `elapsed ≥ 0.22` 的分支
保持第三十九轮口径（慢速铺满 0.55s + 停 0.10s + 0.40s 退），mini 断言里专门钉了一条防回归。

**新增/改写的断言**（`ios/SelfTest/main.swift`，section 改名为「按压反馈的时间轴」）：

- 起手底色 `0.2 < baseWash < 1`、起手半径 `> 0.06`、起手不透明度 `> 0.40`（肉眼可见）
- 短按铺满就退：`waitBeforeFade == fastRipple`（不再 `+ holdBeforeFade`）
- `shortTapTotal ≤ rowActionDelay`，且两者相差 `≥ 1/60s`（留一帧空档）
- 长按 `waitBeforeFade` 与 `fade` 仍是老值（防被这轮改坏）

### v2.4.147 / 325 · 歌手大全加搜索（搜歌反推歌手，点进去还是完整曲库）

| 项 | 值 |
|---|---|
| 提交 | e76da27 |
| CI | #331 ✅（logic-tests + Xcode 构建 + 出包闸） |
| 产物 | JZ-Music-v2.4.147-e76da27-r331-ios-unsigned.ipa · 4,228,135 B · sha256 c8c5f47821eb9c06… |
| 主二进制 | 16,013,584 B · sha256 1b8052bd5558282b…（比 v2.4.146 大 92,976 B） |
| 包内版本 | 2.4.147 / 325 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 包内证据 | 「搜索歌手名字或拼音」「没找到这位歌手」「点进去是完整曲库」「试试全名、别名或拼音」都在主二进制里 ✅ |

**老板（2026-12-02 16:56 截屏）**：歌手大全「8,766 位 · 按粉丝排序」+ 分类 chips + 热门/A–Z，
整页没有搜索入口。要「搜索歌手」。

**两条酷我歌手搜索路实测判死**（各 1 次只读 GET）：

| 路线 | 结果 |
|---|---|
| `www.kuwo.cn/api/www/search/searchArtist` | 200 但 `The request is illegal`；首页只发风控 cookie `Hm_Iuvt_…`，不给 `kw_token` → 要绕风控，不做 |
| `search.kuwo.cn/r.s?ft=artist` | TOTAL=55，但前 30 条全是「周杰伦子(微唱)」「周杰伦中文网」这类粉丝团号，官方歌手一条没有 |
| `wapi.kuwo.cn/api/www/search/searchArtist` | 404，端点不存在 |

**采用的腿**：搜歌（`search.kuwo.cn/r.s?ft=music`，与 `KuwoSearchAdapter` 同端点同参数）。
每条记录带 `ARTISTID` / `allartistid` / `ARTIST` / `AARTIST` / `web_artistpic_short`，
用歌手 id（与歌手大全同一个：周杰伦 = 336）反推出歌手，点进去复用 `ArtistDetailView`，
拿到的是 `artistMusic` 的**完整曲库**，不是搜到的那几十首。

**纯逻辑（`ArtistSearchRules`）**：转义还原（合唱的 `&` 被转义**两层**）→ 合唱按位置拆 id →
归一化（`G.E.M. 邓紫棋` → `gem邓紫棋`）→ 档位（完全同名 > 前缀 > 包含 > 只命中外文名）→
按 id 去重 → **非完全同名且只挂 1 首的一律丢**（压「周杰伦子(微唱)」这类粉丝号）→ 上限 24 位。

**界面**：搜索框吸顶（Section header），300ms 防抖 + 新输入取消上一轮 + 回来再校关键词；
搜索时收起 chips 与 A–Z，meta 改「找到 N 位歌手 · 点进去是完整曲库」；加载/没命中/失败三态各有说法；
结果行副标题用外文名（搜歌接口不给粉丝数），歌手页不再显示「0粉丝」。

**两处刻意不按旧口径**：

1. 本页**不写** `.onDisappear { search.clear() }`（其他列表页都写）——从搜索结果点进歌手页再返回时
   它也会触发，会把搜索词和结果清掉；真正退出页面时 @State 本来就会销毁。
2. 搜索结果**不是**「官方歌手全表」，是「有歌被搜到的歌手」；meta 写清，不冒充。

**断言**：SelfTest 新增一节（约 20 条：转义还原/合唱拆分/档位/去重/降噪/头像/端点）；
本地 r325 mini 23/23、真实响应（95,640 B）解析 8/8。

**已知边界**：搜不到「酷我曲库里没有歌」的歌手；只挂 1 首又不是全名时按降噪丢掉
（例如搜「Lara」不会出「Lara梁心颐」，搜全名才会）。

**请验**：①歌手大全顶部搜「周杰伦」→ 出本人，点进去 1700+ 首；②搜「jay」也出周杰伦；
③清空 → 回到 8,766 位原列表；④点进歌手再返回 → 搜索词还在。

---

### v2.4.146 / 324 · 原唱名只认平台的「翻唱指向」，不再拿同名的别的歌充数

| 项 | 值 |
|---|---|
| 提交 | 8942fd0（本地同内容 fe753c4） |
| CI | #329 ✅（logic-tests + Xcode 构建） |
| 产物 | JZ-Music-v2.4.146-8942fd0-r329-ios-unsigned.ipa · 4,199,198 B · sha256 6a32eedd3a4a8b6b… |
| 主二进制 | 15,920,608 B · sha256 9082d0a642eed29e…（比 v2.4.145 大 1,080 B） |
| 包内版本 | 2.4.146 / 324 |
| 出包闸 | check_ipa_identity → 与全部历史包不同 ✅ |
| 备注 | 本机 DNS 把 github.com 污染成 57.155.223.240，git push 连续失败；改走官方 Git Data API 推送（`api.github.com` 未被污染），推上去的树号与本地逐位一致 |

**真机（v2.4.145）**：识曲落到「曲肖冰 / 谁」是对的，但卡片写「翻唱 · 原唱：蔡健雅」，
「其他版本」第一条也是蔡健雅《谁》标着原唱。

**事实核对（网易 song/detail）**：

| 条目 | 事实 |
|---|---|
| 蔡健雅《谁》 | id 208900，《若你碰到他》2009，`originCoverType=1` —— 是**另一首歌** |
| 曲肖冰《谁》 | 酷狗 277s，`trans_param.is_original=2`；酷狗**只说"是翻唱"、没说是谁的翻唱**；网易没有她这条 |
| 王贰浪《谁》 | `originSongSimpleData` → 原唱 **廖俊涛**（唯一一条能指向他的平台链路） |
| 廖俊涛《谁 (Live版)》 | 566436427，《这个人创作LIVE现场辑》254s —— 原唱确实是现场版 |

**根因**：上一轮为了"别让卡片只写翻唱两个字"，在 `mainBadge` 里加了"从「其他版本」挑一条
标了原唱的行，把它的歌手当原唱"。而「其他版本」的池子只按**核心歌名**收，
《谁》底下蔡健雅那首**别的歌**就混进来 → 补出了「原唱：蔡健雅」。

**修法三处**：

1. 删掉"从版本行补歌手名"的猜测；
2. 新增 `OriginalRules.consensusOriginalArtist`：只在平台明确写了"这是 X 的翻唱"的条目里投票，
   **票必须唯一才认**；出现第二个歌手 = 同名不止一首歌 → 不写名字（卡片只显示「翻唱」）；
3. 「其他版本」池按「**同歌手 或 共识原唱本人**」收窄 —— 蔡健雅/谢雨欣/小柯/许哲珮 这些
   同名的别的歌挡在外面；廖俊涛《谁 (Live版)》留下并标「原唱(Live)」（形态闸沿用 v2.4.144）。

**断言**：SelfTest 新增 r324（14 条：两张票 → 不写名字；蔡健雅被挡掉；已有原唱名不覆盖）；
本地 r323 mini 31/31 无回归。

---

### v2.4.145 / 323 · 识曲不再打分：官方顺序即结论

| 项 | 值 |
|---|---|
| 提交 | 6bb735c |
| CI | #328 ✅（logic-tests + Xcode 构建） |
| 产物 | JZ-Music-v2.4.145-6bb735c-r328-ios-unsigned.ipa · 4,195,807 B · sha256 bd7f8d8ee1677950… |
| 主二进制 | 15,919,528 B · sha256 acca9760f18441c3… |
| 包内版本 | 2.4.145 / 323 |
| 包内取证 | `RecognizeScore` 在；**`memberScore` 已不存在**（打分真删了） |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**真机**：放曲肖冰《谁》连识 4–6 次，出来的是「在你眼中我是谁 / 予秀」「Who Are You in
My Eyes / Tang Dancard」「谁 (Live) / 旺仔小乔」，每次不一样，没有一次是曲肖冰。

**取证**：从录屏抽 12 秒音频直接打指纹接口，3 段里 3 段都返回了「曲肖冰 / 谁 / 277s」
（一次第 1、一次第 2、一次第 4）——通道没问题，是我们的排序把它踢走的。

**旧打分在真机上必错**（实算）：廖俊涛巡演版 83（原唱 +45、专辑 +15、位次 +7）／
DJ男友 34、车载 32（有专辑就 +15）／**曲肖冰 277s（正在放的那条）−29**（翻唱 −30、
专辑名==歌名 −20）。三条规则叠起来 = 正确答案垫底。

**改法**（老板拍板："官方排序过，我们没有用户数据，不如人家准"）：整段删掉
`memberScore` / `fuse`（身份聚类）/ `RecognizeJudge` / 双通道 +50。新结构三步：

1. `RecognizeScore.ordered`：酷狗 `data[]` 原序直接用；酷狗空才用网易；都空 = 没听出来。
2. `resolveVersions`：按官方顺序**并发**解析成可播 Song，第一条解析成功的当主结果
   （解不出来才顺延——"能不能播"的兜底，不是重新排序）。
3. 「其他版本」= 其余候选 + 同名搜索补齐，按录音去重。

**保留**：`RecognizeResolveRules.pick` 的身份+时长闸（防 1:48 剪辑）、`OriginalRules`
的原唱/翻唱标注（只标注，不参与选哪条）。

---

### v2.4.144 / 322 · 原唱标签加「录音形态」闸（片段/现场/录音室）

| 项 | 值 |
|---|---|
| 提交 | 6483801（主体 ae5e549 + 断言跟上新口径） |
| CI | #327 ✅（logic-tests 1851 条 + Xcode 构建） |
| 产物 | JZ-Music-v2.4.144-6483801-r327-ios-unsigned.ipa · 4,206,918 B · sha256 1f61abd0f7f4b984… |
| 主二进制 | 15,944,704 B · sha256 e2ea4db0e627bd0a… |
| 包内版本 | 2.4.144 / 322 |
| 包内取证 | `OriginalForm` / `songGroups` / `片段` 都在包里 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**老板两张截图（v2.4.143）**：搜「谁」一屏四个「原唱」，且 **1:25 的剪辑（夏末吧厅）挂原唱排第一**。

**先核事实**：那几条是**六首不同的歌**（廖俊涛 2017 / 谢雨欣 1999 / 小柯 2001 / 许哲珮 /
陆途·池澜 / 曾至锋），各自都是各自那首的原唱 —— 语义没错，错在排序和形态。四处一起改：

| # | 问题 | 修法 |
|---|---|---|
| ① | 六首同名歌被当成一首，六个原唱一起前置 | `promote` 分组键：核心歌名 → `identityKey`（歌名 + 歌手集合） |
| ② | 85 秒剪辑继承了 254 秒现场辑的原唱 | `inherit` 桶内再过 `NameMatch.sameRecording`（版本类+歌手+歌名证据+时长 ≤4s） |
| ③ | 现场版、节目片段、剪辑全叫「原唱」 | 新增 `OriginalForm`：片段（<90s 或比参照短 40s+）/ 现场（现场·巡演·第N期·live…）/ 录音室 |
| ④ | 同一首歌三四条都挂原唱 | 同一首歌只留一条 `primary`（非片段 > 平台标原唱 > 非 Live > 更长），去重后再选一次 |

**文案**：`原唱` / `原唱(Live)` / `版本` / `片段` / `翻唱`；识曲卡片同步（原唱就是现场版时写「原唱(Live)」）。

**"同一首歌"用并查集**：核心歌名相同 **且歌手有交集**。只用歌名会把六首《谁》并成一首（上一轮
的错）；只用「歌名+歌手集合」又会把小柯独唱 260s 与小柯·老狼 225s 当成两首。

**老数据兼容**：`OriginalInfo` 新增 `form` / `primary` 用 `decodeIfPresent`——v2.4.143 写下的
downloads.json / 收藏 / 歌单照常解码（有专门断言）。

**顺带确认**：廖俊涛《谁》四个源里**没有录音室版**（网易只有 LIVE 现场辑 254s；QQ 全是
明日之子/巡演/变速/片段；酷狗 223s 那条自己标 4「原唱但非该录音室版本」；酷我他名下没这首）。
所以识曲点播到现场版不是规则错，是源里就没有。

---

### v2.4.143 / 321 · 下载不再抢主线程 + 「原唱」只认平台的票

| 项 | 值 |
|---|---|
| 提交 | 1faa9e1（修编译）+ c8517fb（主体） |
| CI | #325 ✅（logic-tests + Xcode 构建） |
| 产物 | JZ-Music-v2.4.143-1faa9e1-r325-ios-unsigned.ipa · 4,190,168 B · sha256 5b4eccba4bc36c2a… |
| 主二进制 | 15,886,504 B · sha256 28e9bbc3c1e1931f… |
| 包内版本 | 2.4.143 / 321 |
| 包内取证 | `originSongSimpleData` / `DownloadActivity` / `翻唱 · 原唱：` 都在包里 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

三件事一起做（老板 2026-12-01 拍板：全落 + 确认翻唱但不知原唱时写「翻唱」+ 这轮出包）。

**① 下载过程中页面不管干什么都卡**

根因：进度每回调一次就 `items[idx] = item`（`@Published`），于是
①`items.didSet` 把 `revision` +1，下载页两个以 revision 为 key 的缓存（整表过滤/排序、
歌手聚合）每一拍全部失效 → 664 条重算一遍；
②根外壳订阅整个 `DownloadManager` 只为算底栏角标 → 每次进度重绘 5 个常驻 Tab；
③完成收尾在主线程读文件头（256KB）。

修法：进度按 0.35s 合并 + 纯进度写入不进 revision/不重算缓存（`progressOnlyWrite`）；
角标拆成 `DownloadActivity`（只装一个 Int），根外壳不再订阅 `DownloadManager`；
缓存命中时"正在下载"那几条用最新 items 现取（否则进度条会冻住）；
落盘收尾的读头/解容器搬到 delegate 后台队列。验收看 `诊断/perf.log` 的 `maxGap`。

**② 识曲把翻唱标成原唱（《谁》/葵葵子）**

根因是**恒真式**：`mainIsOriginal` 用「resolved 歌手 == 候选歌手」证明原唱，而 resolved
本来就是按这个条件筛出来的。删掉该判据，改 `OriginalRules.recognizeBadge`：只认平台标注。
证据本来就在我们已经在打的请求里——网易 `song/detail` 的 `originCoverType` +
`originSongSimpleData`（`fillCovers` 以前只取 `album.picUrl`）、酷狗搜索的
`trans_param.is_original`（以前只取 `union_cover`）。零新增请求。
「其他版本」的原唱标签也改成只认平台票（不再要求"原唱歌手 == 候选歌手"）。

**③ 搜索不优先、不标原唱**

`Song` 加 `original` 字段；QQ/酷我没有这两个字段 → `OriginalRules.inherit` 按
「核心歌名 + 歌手集合」把网易/酷狗的结论推广到同一条录音的副本；
`OriginalRules.promote` 把**同一首歌**的确认原唱前置（不改跨歌打分，不动无关结果）；
搜索行加「原唱 / 翻唱」小标签（复用 `SongRow` 的十几个页面不传就不显示）。

口径：确认原唱 →「原唱」；确认翻唱且知道原唱 →「翻唱 · 原唱：X」（卡片）/「翻唱」（行）；
确认翻唱但不知道原唱 →「翻唱」；**没有任何外部证据 → 不标**。

断言：`ios/SelfTest` 新增 r322（27 条）+ `tools/dev/r322_mini_assertions.swift` 本地 27/27。
已知边界：网易自己的分类也不全对（`谁 (男女扎心合唱)/夏夜清风` 被它标成原唱）→
这套信号只用于标注和同曲内排序，绝不删结果。

**教训**：本地 WSL 的 swiftc 放过了 `dict[key] = (a, b, c)`（元组赋给结构体值），
Xcode 的 swiftc 直接报错——本地编译绿不等于包能出，CI 那道闸不能省。

---

### v2.4.142 / 320 · 设置页恢复普通点按：撤掉根视图 tap 收键盘手势

| 项 | 值 |
|---|---|
| 提交 | 0e9ca8b |
| CI | #323 ✅（62 文件逻辑断言 + Xcode 构建） |
| 产物 | JZ-Music-v2.4.142-0e9ca8b-r323-ios-unsigned.ipa · 4,131,767 B · sha256 455ec393ba7a8b25… |
| 主二进制 | 15,740,456 B · sha256 50e8b405ee65c6ff… |
| 包内版本 | 2.4.142 / 320 |
| 包内取证 | 根视图 TapGesture 已撤；`KeyboardDismiss` 收键盘仍在；旧 `ScrollPanGuard` 符号不在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**现象**（2026-11-30 老板，v2.4.141）：设置页「导入歌单」「播放诊断」「保存位置」等
`NavigationLink` 要长按才进；普通点按不进去。

**根因**：v2.4.128（996408c）在根视图加了 `simultaneousGesture(TapGesture())` 做
“点键盘以外任何地方收键盘”。这个全局 tap 与 `Form` / `NavigationLink` 的 tap 竞争：
快速点按先被父手势吃掉，只有长按（父 tap 失败）才轮到 `NavigationLink`。

**修法**：撤掉根视图 `TapGesture`；键盘仍由 `KeyboardDismiss.install()` 的
`keyboardDismissMode = .onDrag` 在滚动时收；搜索/导入等页自己的 `onSubmit` / `dismiss` 保留。

**代价**：点空白处不再收键盘（滚动仍收）；当前优先保证设置页普通点按。

**验证**：CI #323 ✅ + `check_pbxproj` / `check_ui_hygiene` / 全量编译；待实机：
①设置页「导入歌单」「播放诊断」「保存位置」普通点按即进，点下有高亮；
②其他页面的按钮点按正常；③滚动时键盘仍能收。

---

### v2.4.141 / 319 · 撤销全局滚动闸门：下载/设置按钮恢复灵敏

| 项 | 值 |
|---|---|
| 提交 | f0b5339 |
| CI | #322 ✅（62 文件逻辑断言 + Xcode 构建） |
| 产物 | JZ-Music-v2.4.141-f0b5339-r322-ios-unsigned.ipa · 4,134,378 B · sha256 d27e85c46ed800cd… |
| 主二进制 | 15,750,048 B · sha256 9bd8ad0668841f0a… |
| 包内版本 | 2.4.141 / 319 |
| 包内取证 | `ScrollPanGuard` / `showsHighlight` / `PressFeedbackRules` 均已不在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**现象**（2026-11-30 老板）：下载、设置两个 tab 的按钮大量点不动 / 非常不灵敏。

**根因**：v2.4.128（996408c）为了“滑动列表不点亮按压反馈”，在根视图挂了
`DragGesture(minimumDistance: 8)` + `ScrollPanGuard`。全 App 的触摸都被它旁听；
`panning` 一置上，`.press` / `.rowPress` 不亮；轻微移动先被当成拖动，按钮的 tap
更容易被取消。长列表、密按钮的下载/设置最明显。

**修法**：按老板口径**撤销全局手势**：

- 删掉根视图的 `simultaneousGesture(DragGesture)`；
- 删 `ScrollPanGuard.swift` / `PressFeedbackRules`，`.press` / `.rowPress` 恢复只看 `isPressed`；
- 删对应 CI 断言、workflow 文件清单、pbxproj 引用；
- 保留 `KeyboardDismiss` 的收键盘旁听——它不是这次来源。

**代价**：滑动列表时行会重新亮一下（v2.4.127 的行为）；老板已确认取消。

**验证**：CI #322 ✅ + `check_pbxproj`（308 对象）/ `check_ui_hygiene`（39 文件）/ 全量编译通过；
待实机：①设置页开关/清空/导航行点击正常；②下载行按钮点击正常；③滚动仍能滚、不误触。

---

### v2.4.140 / 318 · 识曲：主结果歌手硬闸 + 卡面显示 resolved + title-only 版本

| 项 | 值 |
|---|---|
| 提交 | 959e730 |
| CI | #321 ✅（logic tests 63 文件 + build unsigned ipa） |
| 产物 | JZ-Music-v2.4.140-959e730-r321-ios-unsigned.ipa · 4,139,631 B · sha256 4120e4abda343a6e… |
| 主二进制 | 15,784,416 B · sha256 9780f065dfe69eff… |
| 包内版本 | 2.4.140 / 318 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**现象**（2026-11-29 老板 4 张截图，v2.4.139）：

- 《潮汐》：B站是 `潮汐 (Natural) / 安苏羽、傅梦彤 / 3:32`；JZ 卡面是
  `潮汐 / 小青芽 / ACG 合辑 / 酷狗 178s`，下面「其他版本」全是一颗糖、暴躁默这类同名翻唱，
  没有原唱。
- 《5:20AM》：卡面 `5:20AM(活凤版) / 礼崩乐不坏 / 网易 193s`；点播放后播放器变成
  `5:20AM (河南话原版) / 夜晚助眠屋 / 酷我 / 3:11`，名字歌手全换。

**根因（两类，不是一处）**：

- 第一类是**候选/搜索**：指纹通道匹配到的候选本身就是翻唱；`resolveVersions` 又用
  「歌名 + 候选歌手」搜索（`潮汐 小青芽`），原唱被挡在结果集外。
- 第二类是**主结果 gate**：`RecognizeResolveRules.pick` 的 `titleOnly` 第一支
  `normTitle` 相等就放行，没有 `singerMatches`。两首去掉括号都是 `520am`，
  时长 193 vs 191 只差 2s，另一个歌手的翻唱过闸；卡面显示候选、播放/封面用 `resolved`。

**修复**：

- `titleOnly` 两个分支都要求 `NameMatch.singerMatches`；没有同歌手版本 → `resolved = nil`，
  不给播放键，退「其他版本」，绝不自动播另一个翻唱。
- 结果卡标题/歌手/专辑/封面/播放键统一用 `resolved`；候选只留在「识别依据」；
  `resolved` 为空显示候选 +「找不到同一版本，试试其他版本」。
- 卡面加「翻唱/版本」标签：通道标翻唱（`isOriginal == 2`）、歌名带版本后缀、或专辑是
  合辑/翻唱集；正常录音室歌曲仍标「原唱」。
- 加一次**核心歌名**的 title-only 搜索，`mergeSearchResults` 按 `recordingKey` 去重合并，
  把原唱（如 `安苏羽、傅梦彤`）放进「其他版本」；上限 6 → 10。候选是翻唱时不再用候选歌手
  给任何一行打「原唱」。

**不做**：不自动把 title-only 结果里的原唱抬成主结果——没有歌手锚点时只能靠专辑/热度猜，
容易猜错；主结果保留"听到的那条"，用标签说清楚。

**验证**：CI #321 ✅ + 本地 mini 12/12（时长闸门回归 5 条、歌手硬闸 2 条、合并 2 条、
翻唱标签 3 条）；`check_ui_hygiene` / `check_pbxproj` 通过。

**待实机验证**：①《5:20AM》卡面与播放器同名同歌手；没有同歌手版本时没有播放键、
有提示；②《潮汐》卡面标「翻唱/版本」，「其他版本」里能找到 安苏羽、傅梦彤 原版并播放；
③普通歌曲仍能正常播放，不被误标「翻唱」。

---

### v2.4.139 / 317 · 识曲主结果加时长闸门（同名剪辑不再被当正版播放）

| 项 | 值 |
|---|---|
| 提交 | 67fb630 |
| CI | #320 ✅（logic tests 63 文件 + build unsigned ipa） |
| 产物 | JZ-Music-v2.4.139-67fb630-r320-ios-unsigned.ipa · 4,133,461 B · sha256 a13701b41195fd3b… |
| 主二进制 | 15,758,400 B · sha256 6182ce3cd80de95a… |
| 包内版本 | 2.4.139 / 317 |
| 包内取证 | `RecognizeResolveRules` 符号在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**现象**（2026-11-28 老板录屏，v2.4.138）：B站《夜曲》识曲，卡面是正确的
《夜曲》/ 周杰伦 / 十一月的萧邦 / 酷狗 226s；但播放器放的是《夜曲 - A35》1:48，
封面占位，识曲历史第一条也是《夜曲 - A35》。

**根因**：`RecognizeView.resolveVersions` 选主结果只看歌名/歌手/裸名，`songs.first`
取了搜索列表第一条《夜曲 - A35》108s；`StudioPick.isCleanTitle` 不认 "A35"（不在版本词表），
所以剪辑过了闸。真正的 3:46（226s）就在同一列表里，「其他版本」还给它标了原唱。
播放/封面/历史都用这个 `resolved`，卡面标题/专辑却来自识别候选 → “识别对、播放错”。

**修复**：新增 [RecognizeResolveRules.swift](ios/JZMusicHelper/Services/RecognizeResolveRules.swift)（纯函数）：

- 候选与搜索结果的时长都已知时，差必须 ≤ **5s**；
- 通过的条目里选**时长最接近**的，不再取列表第一条；
- 一条都不过闸 → 退 `StudioPick.originalVersion`（「其他版本」那套时长/原唱规则）；
  再没有 → `resolved = nil`，结果卡不给播放键，宁可不播也不播错；
- 时长未知不硬拒，但排序排最后。

封面/识曲历史跟着正确主结果走；旧历史里已经记错的条目不会自动消失（id 不同，
新结果覆盖不了它），清一次识曲历史即可。CI 5 条断言 + 本地 mini 5/5。

**待实机验证**：①B站《夜曲》→ 卡面有封面、播放器标题/时长是 3:46、历史第一条是正版；
②再找一首“同名剪辑排在前面”的歌复验；③外部音箱/另一台设备仍正常。

---

### v2.4.138 / 316 · 识曲统一麦克风：去掉外部/机内切换，B站后台外放可录

| 项 | 值 |
|---|---|
| 提交 | b7db300 |
| CI | #319 ✅（logic tests 62 文件 + build unsigned ipa） |
| 产物 | JZ-Music-v2.4.138-b7db300-r319-ios-unsigned.ipa · 4,131,231 B · sha256 a9a74ef2f03c3cfb… |
| 主二进制 | 15,757,296 B · sha256 cddcfaceb1e0b6ae… |
| 包内版本 | 2.4.138 / 316 |
| 包内取证 | 新文案「手机外放，或靠近正在外放的音箱」「确认声源还在放、手机是外放」均在；旧「机内音源要外放」「外部音源」均不在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅（注意：先别把新包放进 releases 再比，会自己撞自己） |

**老板实测（v2.4.137）**：外部模式 B站后台能播放、有声音，但识别不到；机内模式 B站能播放，
但被会话压成没声，识别不到。结论：两个模式本质都是麦克风听空气，分模式没有意义。

**改了什么**：

- 去掉「外部/机内」切换、`SettingsStore.recognizeSource`、结果卡音源行、历史「· 机内」标签。
- `AudioCapture.start()` 统一成 `.playAndRecord + .mixWithOthers + .defaultToSpeaker`，mode **`.default`**；
  激活后 `overrideOutputAudioPort(.speaker)`。不再用 `.record`（独占输入，会掐对方后台声），
  也不再用 `.measurement`（实测会把对方播放压成没声）。
- 收尾切可混音 `.playback`，不掐对方；JZ 真起播时 `NowPlayingCenter.ensurePlaybackSession()` 抢回独占。
- 后端完全不动：酷狗 + 网易 → `RecognizeScore.fuse`。

**边界**：对方 App 自己把音频会话设成不可混音时，系统仍会静音它，麦克风方案救不了，
只能真内录（ReplayKit 广播扩展）；戴耳机/蓝牙/AirPlay 麦克风听不到；环境吵/音量小会掉识别率。

**待实机验证**：①B站后台放有声音的视频 → 回 JZ 点麦克风 → B站声音不断 → 6~9 秒出结果；
②另一台设备/音箱仍能识；③识完 B站 还在放；④戴耳机时提示"麦克风听不到"，不硬录。

---

### v2.4.137 / 315 · 识曲加「外部 / 机内音源」切换（机内 = 混音录音听本机外放）

| 项 | 值 |
|---|---|
| 提交 | 845c711 |
| CI | #318 ✅（logic tests 63 文件 + build unsigned ipa） |
| 产物 | JZ-Music-v2.4.137-845c711-r318-ios-unsigned.ipa · 4,145,953 B · sha256 3f7491d0002a2a2a… |
| 主二进制 | 15,824,152 B · sha256 f04885967de5f833… |
| 包内版本 | 2.4.137 / 315 |
| 包内取证 | 「先在别的 App 里放歌」「机内音源要外放」「手机外放，别锁屏」均在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**需求**（2026-11-28）：老板要在识曲页加一个「机内音源」切换，默认「外部音源」，
两种音源不要混为一谈；先上便宜版（本机外放旁录），确认最终仍是酷狗+网易融合。

**做了什么**：

- `RecognizeSourceRules.swift`（纯规则，CI 12 条断言）：默认外部、两段文案、耳机/蓝牙拦截、静音阈值。
- `SettingsStore.recognizeSource`（`rec_source`，默认 external，切过记住）。
- `AudioCapture.start(source:)`：外部保持 `.record`；机内 `.playAndRecord + .mixWithOthers + .defaultToSpeaker`，
  另一个 App 继续用手机扬声器放，麦克风听扬声器。收尾切成可混音 playback，不掐对方；
  JZ 真起播时 `NowPlayingCenter.ensurePlaybackSession()` 抢回独占。
- `RecognizeView`：识曲页顶部两段切换；机内 idle/聆听/没听出来文案；点开始前用当前输出端口拦耳机/蓝牙；
  结果卡「音源：机内/外部」；识曲历史副行补「· 机内」。
- **后端一行没动**：酷狗 + 网易双通道、`RecognizeScore.fuse`、结果页/其他版本全部不变。

**边界**：这是"麦克风听手机扬声器"，不是真内录。戴耳机/蓝牙/AirPlay 不行（已拦）；
B站/抖音这类切到 JZ 就暂停的视频 App 不行（听不到声音）；环境太吵不行。
真内录（后台也能收、戴耳机也行）要 ReplayKit 广播扩展，另开一轮。

**待实机验证**：①外部模式对着另一台设备仍正常；②网易云后台放歌 → 切机内 → 6~9 秒出结果，
结果卡有「音源：机内」且「识别依据」有酷狗/网易；③机内识别完，网易云还在放；
④戴耳机点机内 → 应被拦住并提示切外部；⑤外部/机内各识一首，历史里机内那条带「· 机内」。

---

### v2.4.136 / 314 · 身份闸：外文歌手的译名不再把「唯一有源的腿」当成别的歌扔掉

| 项 | 值 |
|---|---|
| 提交 | 4d5601（主体：译名桥 + 诊断三态）+ 1b36394（收紧成「专辑硬条件」，CI #316 红） |
| CI | #316 ❌（「两边都对不上 → 不认」误收《茶花开了》）→ **#317 ✅** |
| 产物 | JZ-Music-v2.4.136-1b36394-r317-ios-unsigned.ipa · 4,130,970 B · sha256 422fcdfd49105454… |
| 主二进制 | 15,757,432 B · sha256 0086b4cde4c1699c… |
| 包内版本 | 2.4.136 / 314 |
| 包内取证 | 搜索引擎一条都没回来 / 妖狐酷我身份不符 / 也没有可用源 / 取流腿全空 均在 |
| 出包闸 | 本地 check_ipa_identity.py → 与全部历史包不同 ✅ |

**现象**（2026-11-28 老板录屏 + 诊断包）：BANNER 点进网易歌单「一周韩语上新 | 温柔凝视内心最深处」，
第 04 首《BABY ANGEL / 林娜琏》一直转圈「音质待测」，17.4 秒后自己跳到下一首。
诊断包里 `trace.log` 记的是同一天稍早那次（另一张 50 首歌单的第 16 首）——**同一首歌，一天跳过两次**。

**根因**（真字节取证，不是猜）：

| 腿 | 实测返回 | 结论 |
|---|---|---|
| 网易官方 player/url | code=404，320k/128k/无损都空 | 空 |
| oiapi 网易 | code=0 但 items[0].url=null | 空 |
| meting 网易 | HTTP 200 回空体 | 空 |
| gdstudio 网易 | HTTP 200，url 空 | 空 |
| **妖狐酷我** | **真 FLAC 740kbps，专辑 NA-sty 与网易一致** | **有源，被身份闸扔掉** |
| QQ cyapi | fcg_pyq_play 假链，Range 实测 403 | 空 |
| 酷狗 playInfo | errcode=0 但 url 空 | 空 |
| 落月 QQ | code=110001 风控（q=4/8/10 全档） | 空 |

网易把这首歌的歌手写成「林娜琏」（`song/detail` 实测只有这一位），妖狐写成「NAYEON (TWICE)」。
两边零交集 → `NameMatch.sameRecording` 判成"别的歌" → **唯一吐得出直链的那条腿被扔掉**；
跨平台候选里 QQ 的「娜琏 (나연)」能过闸但取流是假链，酷狗的「NAYEON (TWICE)」同样被判死。
无损兜底那一步因为源已被扔，什么都捞不到 → 整首无源 → 自动跳过。

**为什么是一类**：BANNER 点进去的都是网易运营的**外语上新歌单**，网易给外国歌手统一用中文译名，
酷我/酷狗用英文原名。同一张歌单 7 首实测：网易官方全 404，其余 6 首全靠 QQ 一条腿活着——
QQ 一不给（新发行/付费曲常这样），整首就跳。不是一首歌的运气问题。

#### A. 身份闸：放宽**只有歌手这一维**（`NameMatch.singerMismatchBridgedByTitle`）

判据（全部成立才放行，比现有 `.albumDuration` 译名通道更硬）：
① 歌名身份键**完全相等**（繁简/全角/标点已折平；不是包含、不是相似度）；
② 版本类照旧在最前面拦（Live/伴奏/翻唱/粤语版进不来）；
③ **两边专辑都必须有值且一致**（唯一放行通道，没有\「时长差不多就算\」的兜底）。CI #316 撞红过一条老断言：源名《茶花开了，该回家了(说唱版-王睿卓&加木)》/「小酒」vs 候选《茶花开了，该回家了》/「别的歌手」，两边 normTitle 都剥掉括号、歌名键相等、时长也一样，只有专辑能把\「同名不同录音\」分开——所以专辑是硬条件。
妖狐适配器内部那道身份校验也改成**同一个函数**（不另立一套口径），它原来是最先扔掉源的地方。

#### B. 诊断：把「为什么没源」说成三句话，而不是一句

- `firstValidated` 以前把适配器的错误一律写成「超时/失败」，原因被吞掉——这轮排查就是被这个带偏的。
  现在区分「超时」与「失败：<原因>」，妖狐的「身份不符」能直接出现在 `trace.log` 里。
- `跨平台` 那句「无可用候选（搜索为空 / 身份闸全丢）」拆成三态：
  搜索空 / 闸全丢（带 3 条被丢样本 `歌名/歌手/时长`）/ **候选有货但取流腿全空（带每条腿的原因）**。
- `无损兜底` 这一步以前空手而归**一行不留**，现在无论结果都留一句。

#### 断言

- `ios/SelfTest/main.swift` 新增 `r317BannerArtistAssertions()`：真机那一对要认；同名同时长但专辑不同（翻唱）拒；
  双边无专辑即拒（专辑硬条件）；歌名键相等但歌手不同的《茶花开了，该回家了》防回归；Live 照拦；**防回归《众》≠《侧脸》**、同专辑里的另一首也拒；
  诊断三态各有一句。
- 本地 mini：`tools/dev/r317_banner_artist_mini.swift` —— 13/13 通过。
- 探针（一次性，留档）：`tools/probes/probe_babyangel_2026_11_28.py`、
  `probe_query_slash_2026_11_28.py`、`probe_stream_legs_2026_11_28.py`、
  `probe_playlist_paid_2026_11_28.py`、`probe_legs_dead_2026_11_28.py`、
  `probe_babyangel_5legs_2026_11_28.py`、`probe_yaohu_key_2026_11_28.py`。

#### 待实机验证三条

1. BANNER 歌单里那首《BABY ANGEL》点进去**能出声**（会走无损兜底，用的是酷我那份 FLAC）；
2. 别的歌不受影响：随便点一首常规歌，起播不该变慢；
3. 万一再遇到无源的歌，播放诊断里 `跨平台` 那行要能看出是哪一种情况。

---

### 出包记录（v2.4.135 / 313）· 开屏就是开屏 + 按视觉顺序分批请求 + 闪退面包屑 + 网易歌单可重试

| 项 | 值 |
|---|---|
| 提交 | `d6d3667`（主体）+ `489d855`/`cf5d9e8`（修编译 + 视觉顺序） |
| CI | #313 ❌ → #314（同提交重跑）→ **#315 ✅** |
| 产物 | `JZ-Music-v2.4.135-cf5d9e8-r315-ios-unsigned.ipa` · 4,121,289 B · sha256 `e83172253e4cb9b5…` |
| 主二进制 | 15,732,840 B · sha256 `b44d1fe920c3a79d…` |
| 包内版本 | 2.4.135 / 313 |
| 包内取证 | `LaunchBreadcrumbs` / `DownloadNotifications` / `上次启动停在` / `网易歌单暂时取不到` 均在 |

#### 老板四个疑问的结论（写进代码注释了）

1. **通知权限框从哪来**：`JZMusicHelperApp.init` 第一行请求的，唯一用途是「下载完成提醒」
   （`DownloadManager.notifyCompletion`）。与灵动岛/锁屏常驻无关（工程无 ActivityKit）。
   **已改**：第一次真正开始下载时才问（`DownloadNotifications`，`DownloadFlow.start` 调用）。
2. **网易接口"国内不通"是我猜的，收回**：探测是从澳大利亚发出的（本机时区 Adelaide），200 正常。
3. **分批请求**：老板判断正确，且关键不是"少发"而是"别在开屏那 1.7 秒里发 + 分批"。
4. **系统版本**：最低 iOS 17.0，他能装就是 17+，不成立；17.x 小版本差异无法排除。

#### A. 开屏就是开屏
- 去掉"首次装包不等开屏"的例外 → 一律等开屏退场再发请求；
- 分批请求，**顺序 = 发现页从上到下**：BANNER → 歌手大全 → 最新单曲（酷我→网易）→
  酷我热歌榜 → 网易热歌榜 → 歌单广场（酷我→网易）；最近播放/我的歌单是本地数据不占这一趟；
- 冷启动网络峰值从"9 路并发"降到"同一时刻 1 路"。

#### B. 闪退定位（面包屑）
- `LaunchBreadcrumbs`：`app-init` → `splash-start` → `splash-done` → `discover-load-*` → `discover-load-done`；
  每次写 UserDefaults + 播放诊断；开屏起笔时记录"上次停在哪 + 是否正常退到后台"。
- 设置 → 播放诊断新增「上次启动停在」一行。
- **诊断上限 200 → 2000 条**（老板要求放开）。

#### C. 网易歌单失败可见可重试
- `.failed` 不再 `EmptyView()`：显示「网易歌单暂时取不到 + 原因 + 重试 + ✕」；
  ✕ = 本次运行不再显示（老板：多次重试不行允许手动关掉）。
- `DiscoverFeed.neteasePlaylistFailure` 记失败原因，成功清空；`retryNeteasePlaylists()` 强制重拉。
- 失败原因同时进播放诊断。

#### 清理
- 删除 `loadKuwoDaily/loadNeteaseDaily/loadDaily`（换成分阶段后无调用）；下拉刷新仍走 `refreshAll()`。

#### CI #313 的编译错误（教训）
- 回前台那处仍调用改名后的 `loadEverything()`；`hideNeteaseRow` 状态因为脚本锚点不在该文件而**静默跳过**。
  教训：脚本式改动必须**校验替换点是否真的命中**（这次 MISS 只打印了字符串，没有阻断提交）。

### 出包记录（v2.4.133 / 311）· 回到实时过滤，只保证"永远能一键清除"

| 项 | 值 |
|---|---|
| 提交 | `33fd4c5` |
| CI | **#312 ✅** |
| 产物 | `JZ-Music-v2.4.133-33fd4c5-r312-ios-unsigned.ipa` · 4,109,654 B · sha256 `1d3b2f76f18284ef…` |
| 主二进制 | 15,664,336 B · sha256 `2a81e558ba242cab…` |
| 包内版本 | 2.4.133 / 311 |
| 包内取证 | `ListSearchState` / `ListNoMatchRow` / `清空搜索词，恢复整页列表` 均在 |

#### 老板最终口径（覆盖前一版的"提交式"）

- **实时过滤**：边打边筛，不设提交闸；
- **不能卡死**：搜索框常驻（吸顶）+ 自带 ✕ + 空结果给「清除搜索」，任何情况一键回全量；
- 切 Tab / 返回不残留（`.onDisappear { search.clear() }`）。

#### 改法（最小）

`ListSearchState` 由"两段式"改回"实时一份"：
- `typed` = 输入框文字，**就是过滤依据**；
- `committed` 改成计算属性 `{ typed }`（各页面的 `search.committed` 调用一行没动，语义自动回到实时）；
- `submit()` 保留为空实现（键盘「搜索」键仍可点，只是不再需要它才生效）；
- `clear()` 清空 → 立即回全量。

#### 各页空态是否吃掉搜索框（本轮结论）

| 页面 | 2.4.130 时 | 现在 |
|---|---|---|
| 我的收藏 | **会吃掉**（整页空态替换，无入口清除）← 老板录屏就是这条 | 已修：头部常驻 + 「清除搜索」 |
| 我的歌单详情 / 酷我歌单 / 网易歌单 / 酷我榜单 / 网易榜单 / 最新单曲 / 歌手页 | 不会（头部在 Section header 里），但列表区一片空白、无清除入口 | 统一补「没有匹配 + 清除搜索」 |

#### 教训

"输入即过滤 vs 回车才过滤"是产品口径，不是技术选择：老板要的是**实时**，要修的是**死路**。
上一版把两件事绑在一起改（既改提交式、又修空态），方向错了；本轮只修死路、保留实时。

### 出包记录（v2.4.132 / 310）· 本页搜索改成"提交式" + 空结果不再死路

| 项 | 值 |
|---|---|
| 提交 | `3cbfd5b`（提交式改造）→ `e8f8342`/`975823c`/`46f3edf`（三修编译） |
| CI | #308 ❌ #309 ❌ #310 ❌ → **#311 ✅** |
| 产物 | `JZ-Music-v2.4.132-46f3edf-r311-ios-unsigned.ipa` · 4,109,626 B · sha256 `d7ab11c396fb6474…` |
| 主二进制 | 15,665,504 B · sha256 `a5e247f1c1ec9097…` |
| 包内版本 | 2.4.132 / 310 |
| 存取证 | `ListSearchState` / `ListNoMatchRow` / `清空搜索词，恢复整页列表` 都在（短串受小字符串优化影响，用类型名+长串取证） |

#### 老板纠正的两条 bug

① **还没按回车就自动搜索**（敲「zh」列表立刻空）→ 改成提交式；
② **没有歌时无法返回**（卡空态、无清除入口）→ 头部常驻 + 「清除搜索」。

修法：
- `Services/ListSearchState`（纯 Foundation，CI 可断言）：`typed`（只改文字）/ `committed`（回车后才生效），
  `submit()` / `clear()`；
- `ListSearchField`：`.submitLabel(.search)` + `.onSubmit { submit(); KeyboardDismiss.dismiss() }`，
  清除按钮同时清两份；
- 8 页统一：我的收藏 / 我的歌单详情 / 酷我歌单 / 网易歌单 / 酷我榜单 / 网易榜单 / 最新单曲 / 歌手页；
  全部过滤只看 `committed`，并加 `.onDisappear { search.clear() }`（返回/切 Tab 不残留关键词）；
- 空结果：头部（含搜索框）常驻，列表区给「没有匹配「zh」的歌」+「清除搜索」；
- 口径不变：播放全部/随机/点行 = 当前已提交的筛选结果；无筛选 = 整页。

断言：r299（9 条）+ r298（6 条）+ SelfTest 同名函数。

#### CI 三连红的根因（都是"脚本式改动"的副作用，记录教训）

| run | 错误 | 根因 |
|---|---|---|
| #308 | `cannot find 'query'` ×4 + 表达式推断超时 ×2 | 批量替换漏了 `{ query = "" }` 闭包；新加的 `if noMatch(...)` 又把 ViewBuilder 表达式撑长 |
| #309 | `isNoMatch` 在卡片结构体里找不到 `visibleSongs`/`search` | 脚本把属性插到文件里**第一个** `var body`（那是卡片视图）而不是目标结构体 |
| #310 | `search` 不在作用域（`MyPlaylistsView`） | `.onDisappear` 插到文件里**第一个** `.navigationTitle`（列表页），而不是详情页 |

教训：多结构体文件里按"第一个锚点"插入 = 必错；这类批量改动应先按 `struct` 边界定位，再校验**插入点所属结构体**。

### 出包记录（v2.4.131 / 309）· 修「搜不到时头部被空态顶掉」

| 项 | 值 |
|---|---|
| 提交 | `82a3d21`（修法）+ `76eb0e9`（修编译：if let 里误用可选链） |
| CI | #306 ❌（1 处编译错误）→ **#307 ✅** |
| 产物 | `JZ-Music-v2.4.131-76eb0e9-r307-ios-unsigned.ipa` · 4,100,561 B · sha256 `7dd265bc626df556…` |
| 主二进制 | 15,579,592 B · sha256 `64e19d9cf8a74f90…`（与所有历史包不同） |
| 包内版本 | 2.4.131 / 309 |

#### 真机 bug（老板 18:24 录屏，2.4.130）

我的收藏输入「zh」没命中 → 整个头部（标题卡 + 播放全部/随机 + 搜索框）被空态替换，
搜索词留在 `@State`、没有入口清除 → 卡在「还没有收藏的歌」出不来。

根因：`Views/LibraryView.swift:47` 用「筛选后为空」当「本页没有内容」，
而 `emptyState` 里既无搜索框也无清除入口。

修法：
- 新增 `Services/SongListRules`（纯逻辑）：`showsChrome` / `noMatch` / `trulyEmpty`
- `LibraryView`：只有"真没收藏"才整页空态；有收藏但搜不到时头部常驻，
  列表区显示 `ListNoMatchRow`（「没有匹配「zh」的歌」+「清除搜索」按钮）
- 其余 7 页（我的歌单详情 / 酷我歌单 / 网易歌单 / 酷我榜 / 网易榜 / 最新单曲 / 歌手页）
  头部本来就在 Section header 里（搜索框不会消失），本轮统一补上"没命中"提示行
- 断言：r298 六条 + SelfTest 同名函数，把「query 非空且结果为空 ⇒ 头部/搜索框仍在」钉成契约

#### 字节取证的新发现（记录，防止下次误判）

iOS 包内验证"新代码进去了"时，**短于 16 字节的中文串查不到**：Swift 小字符串优化会把
它们内联进指令（例：「清除搜索」12 字节、「酷我热歌榜」15 字节 都 MISS）。
可靠做法：查**长串**（如「清空搜索词，恢复整页列表」）或查**类型名**（`ListNoMatchRow`）。
本次两者都命中，证明修复确实在包里。

### 出包记录（v2.4.130 / 308）· 歌单列表三件套 + 键盘全局收 + 播放范围统一

| 项 | 值 |
|---|---|
| 提交 | `870244d`（版本号）+ `5960113`（修编译） |
| CI | #303 ❌（Xcode 编译 7 处，全部修完）→ **#304 ✅** |
| 产物 | `JZ-Music-v2.4.130-5960113-r304-ios-unsigned.ipa` · 4,089,429 B · sha256 `c857482bcfd3cb5b…` |
| 主二进制 | 15,513,608 B · sha256 `1cb6c92826f231af…`（与所有历史包不同） |
| 包内版本 | 2.4.130 / 308 |
| 包内证据 | `搜索本页歌曲、歌手、专辑` / `共 ` / `筛选后` 都在二进制里 |

#### 内容（老板段一/段二）

- 全局键盘：根视图 `simultaneousGesture(TapGesture)` 收键盘（不吞点击）+ 窗口内所有
  `UIScrollView.keyboardDismissMode = .onDrag`（键盘弹出时重扫）+ Sheet 用 `.dismissKeyboardOnTap()`
- 歌单列表头部三件套：`PlayAllButtons`（原有）+ `ListSearchField`（新）+ 吸顶
  （`LazyVStack(pinnedViews: [.sectionHeaders])`），7 页接入；下载页三件套本就齐，只把
  `.searchable` 改常驻（`navigationBarDrawer(displayMode: .always)`）
- 收藏页删掉导航栏重复搜索框；「共 N 首」只在筛选时显示（「共 N 首（筛选后 · 全部 M 首）」）
- 播放范围统一：**筛选生效时 = 筛选后的列表**（证据：下载页 `scopeSongs` 既有口径），
  7 页的 播放全部/随机/行点击 全部对齐；空查询时行为与改动前逐字一致
- 随机语义核对：`replaceQueue(shuffle:)` 内部走 `ShuffleStart.index` 真随机挑一首（排除在播）→
  8 页一致，换 `PlayAllButtons` 零差异

#### CI #303 的 7 处编译错误（已修，教训记录）

| 错误 | 根因 | 修法 |
|---|---|---|
| `argument 'placement' must precede 'prompt'` | `.searchable` 参数顺序写错 | 改成 `text:placement:prompt:` |
| `missing arguments for 'onShuffle','title'` | `SongListHeader` 的闭包参数没有默认值，`showsPlayAll:false` 的页面跳不过去 | 给 `onPlayAll/onShuffle` 加默认 `{}` |
| 5 页 `unable to type-check this expression in reasonable time` | `Section { 大块 ForEach(Button(SongRow…)) } header:{…}` 在 `pinnedViews` 里是超大单个表达式 | 把**行体**抽成 `chartRow/newSongRow/playlistRow/importedRow` 小函数（结构/样式/逻辑不动）；网易歌单页另把 Section 拆成 `sectionContent/stickyHeader` |

教训：**SwiftUI 视图层没有本地编译闸门**时，超长表达式与参数顺序这两类错误只能等 CI 打包暴露。

### 出包记录（v2.4.129 / 307）· 全局「点/滑收键盘」+ 歌单列表头部三件套（播放全部 / 随机 / 本页搜索，吸顶）

| 项 | 值 |
|---|---|
| 提交 | `46786e4` |
| CI | **r302 ✅** |
| 产物 | `JZ-Music-v2.4.129-46786e4-r302-ios-unsigned.ipa` · 4,091,588 B · sha256 `1e1a7e3fbfe83376…` |
| 主二进制 | 15,603,504 B（与所有历史包不同） |
| 包内版本 | 2.4.129 / 307 |
| 包内证据 | `搜索本页歌曲、歌手、专辑`（新搜索框的 placeholder）在二进制里 |

#### 一、键盘：一处能力（不是每页各写）

- **点击**：根视图 `simultaneousGesture(TapGesture)` —— 只旁听不抢，点歌/点行照常，同时 resignFirstResponder
- **滑动**：窗口内所有 `UIScrollView` 的 `keyboardDismissMode = .onDrag`；
  在 `keyboardWillShow` / `window didBecomeVisible` 时重扫（滚动视图是懒创建的）
- **Sheet**：`.dismissKeyboardOnTap()` 单独挂，已挂到「编辑歌曲信息」
- 返回手势/滚动不受影响（两个手势都是 simultaneous）

#### 二、歌单列表头部三件套

新增 `ListSearchField` + `SongListHeader`（复用 `PlayAllButtons`，不另造）。
接入 4 页，均为「播放全部/随机（原有）+ 搜索（新加）+ 吸顶」：

| 页面 | 备注 |
|---|---|
| 我的收藏 | 原有手写播放/随机按钮保留，新加搜索 + 吸顶 |
| 我的歌单详情（导入歌单） | 同上 |
| 酷我歌单详情 | 同上 |
| 网易歌单详情 | 同上 |

搜索规则 `SongListFilter`（10 条断言）：歌名/歌手/专辑任意命中、繁简全角折平、空查询=全部；
搜索只改显示、不改队列（点行仍按整张歌单起播）。

**未接**：下载页（`DownloadsTabView`，数据模型是 `DownloadItem` 而非 `Song`，需独立改造）、
榜单页/最新单曲整页/歌手页（已有播放全部/随机，缺本页搜索，接法相同）——等下一段指令。

### 出包记录（v2.4.128 / 306）· 搜索联想五点体验修正 + 全局「滑动不点亮按压反馈」

| 项 | 值 |
|---|---|
| 提交 | `996408c` |
| CI | **r301 ✅** |
| 产物 | `JZ-Music-v2.4.128-996408c-r301-ios-unsigned.ipa` · 4,057,265 B · sha256 `34cf3ec6778d69cf…` |
| 主二进制 | 15,401,504 B（与所有历史包不同） |
| 包内版本 | 2.4.128 / 306 |

老板对着 2.4.127 真机的五点反馈，逐条：

| # | 反馈 | 改动 |
|---|---|---|
| ① | 联想弹出把搜索框往上挤、挡住返回按钮 | 联想改成**盖在结果上的浮层**（`ZStack`+`transition`），搜索框位置一帧不动 |
| ② | 弹出没有动画，突然出现 | `.transition(.opacity + .move(.top))` + `Tokens.Motion.panelSwap` |
| ③ | 联想框不能上下滑动 | `ScrollView + LazyVStack`，最高 330pt，卡片式（圆角/描边/阴影） |
| ④ | 手指离开键盘就该收键盘，别挡着联想 | `.scrollDismissesKeyboard(.immediately)`；连带把"联想是否显示"从键盘焦点解耦（`suggestActive`），否则一滑就消失 |
| ⑤ | 滑动时不要触发点击反馈，只有真点击才亮；点完仍要完整高亮再弹播放页 | 新增 `PressFeedbackRules` + `ScrollPanGuard`（根视图 `simultaneousGesture` 广播"手指在拖"）；`.press/.pressSubtle/.rowPress` 的高亮统一走这条规则；抬手后 60ms 复位防闪 |

注意点：⑤ 是**全局**改动——所有列表、卡片、榜单行、下载行的按压高亮都受它影响，
但只改"什么时候亮"，不改"亮多久"（`PressTiming` 最短可见 + `RowTap.afterHighlight` 的高亮铺满流程原样保留）。

### 出包记录（v2.4.127 / 305）· 删「猜你喜欢」+ 智能搜索 v1（输入联想）

| 项 | 值 |
|---|---|
| 提交 | `252b74f`（删猜你喜欢）/ `664e956`（智能搜索） |
| CI | r299 ✅（删除验证）· **r300 ✅**（智能搜索） |
| 产物 | `JZ-Music-v2.4.127-664e956-r300-ios-unsigned.ipa` · 4,041,668 B · sha256 `fdfddc1f0647affe…` |
| 主二进制 | 15,307,480 B · sha256 `36ac326480703f80…`（与所有历史包不同） |
| 包内版本 | 2.4.127 / 305 |
| 包内证据 | 二进制里**已无**「猜你喜欢」字样（模块真的删掉了） |

#### ① 删「猜你喜欢」（老板：不要了，推荐只保留心动模式）

整块删除（不是隐藏）：
- `DiscoverView`：body 调用、整个 `guessSection`、换一批/理由/列数辅助、`.task` 与 `onChange` 里的刷新调用、头部结构注释
- `DiscoverFeed`：`guessSongs/guessState/guessRound/GuessCache/cachedGuess/saveGuess/refreshGuess/
  refreshGuessIfStale/nextGuessRound/primeFromCaches` 里的预载
- `DiscoverCards`：`GuessChip`
- 心动模式走自己的链，未受影响

#### ② 智能搜索 v1：输入联想（老板选定 A 方案）

- 规则（16 条断言）：中文/假名 1 字起联想；拉丁 2 字母起；过垃圾过滤；跨平台去重（键含**版本类**，
  否则《晴天 (Live)》会被并进《晴天》）；副标题去重；最多 8 条
- 服务：只用两条最快的腿（酷我文本 + QQ soso）并发、各 2.5s
- UI：防抖 280ms；结果回来校验"当前输入还是不是它"；点一条=用歌名直接搜；提交后自动收起

#### ③ 两个会话盘点结论

- `session-1d3b1729`（发现页 2.0）：Task 1–5b、7 全部落地，新碟按老板要求废弃；
  唯一剩余「榜单页来源切换」——实现为酷我/网易两个独立页面，老板确认保持两页。
- `session-1bda5be2`（v2.4.121 封面/时长/档位/下载）：当轮全部落码出包，无遗留。

### 出包记录（v2.4.126 / 304）· 猜你喜欢改双列小胶囊（设计稿确认后落码）+ 开屏再放慢并空一拍起笔

| 项 | 值 |
|---|---|
| 提交 | `0e3be32`（版式+开屏）/ `e04fd0e`（总时长断言） |
| CI | **r298 ✅**（r297 红在一条过严的开屏断言上，已按新节奏改成"量位移"） |
| 产物 | `JZ-Music-v2.4.126-e04fd0e-r298-ios-unsigned.ipa` · 4,054,814 B · sha256 `0a5016a74b3b570a…` |
| 主二进制 | 15,351,184 B · sha256 `3fd033f9ed96d77d…`（与所有历史包不同） |
| 包内版本 | 2.4.126 / 304 |

#### ① 猜你喜欢：先设计、后落码（老板："设计好我看行不行再落码，我更喜欢小一点"）

设计稿归档：`docs/design/2026-11-27-guess-style-mock.png`（三版并排 + 高度实测）
- A 一行横滑小卡（高 ≈132）
- B 三行紧凑列表（高 ≈178）
- **C 双列小胶囊（高 ≈118）← 老板选定**

落码：`GuessChip`（34pt 封面 + 歌名 + 理由小字），双列网格、两行四首。
上一版 164pt 两列大卡（高 ≈560）整块删除（`GuessCard` / `guessCardSide` / `guessCardCount` 一并清掉）。

#### ② 开屏"还是一下子全量、太快"

两个原因都改：
- **时间太短**：`entrance` 0.34s → **0.62s**（前 160ms 12% / 300ms 45% / 460ms 75%）
- **第一帧就已经在计时**：启动那 100~200ms 帧还没呈现，用户看到的第一帧其实是 t≈0.15s 的"半成品"
  → 新增 `startDelay = 0.12s` 空一拍（干净白纸）再起笔
- 其余拍子重排：耳罩 0.46/0.52、声波 0.70、轻顶 0.74、退场 1.22，总长 1.46 → **1.64s**（含空拍 1.76s）
- 空档复量：最长静止 **25ms**（<1 帧）

断言变化：新增 `startDelay` 区间与"总时长 ≤1.85s"；把"声波必须紧邻落笔"改成
"落笔→出声之间耳罩仍在长（量位移）"——开屏放慢后原来的紧邻要求已不成立，但画面上仍无静止缝。

### 出包记录（v2.4.125 / 303）· 标题精简 + 猜你喜欢换版式 + 这几轮改动一次带上

| 项 | 值 |
|---|---|
| 提交 | `10a1401` |
| CI | **r296 ✅**（逻辑断言 + Xcode 编译 + 出包闸 + 发群 全绿） |
| 产物 | `JZ-Music-v2.4.125-10a1401-r296-ios-unsigned.ipa` · 4,056,583 B · sha256 `4bbb162ff6c2a802…` |
| 主二进制 | 15,370,880 B · sha256 `7d000dbba41294bb…`（与所有历史包不同） |
| 包内版本 | 2.4.125 / 303 |
| 包内证据 | `已全部加载`（歌手页分页）、`这个歌单暂时取不到`（通用歌单页）在二进制里；`关闭推荐横幅` **已不在**（BANNER 关闭按钮按老板要求删掉了，正好反证） |

老板 2026-11-27 下午：

#### ① 热门音乐 → 「酷我热歌榜」
- 标题四个字替换；小字「酷我热歌榜 · 每日更新」整条删除（`hotMeta` 及其"四平台合并"措辞一并清掉）
- 下面已有「网易热歌榜」，两块标题对齐

#### ② 猜你喜欢换版式
现有版式盘点：榜单=三行一页列表行；最新单曲=横滑宽卡；最近播放/歌手=横滑方卡/圆头像；广场=横滑竖卡。
改成**两列卡片网格 + 理由小标**（封面右下 sparkles，歌名/歌手/「因为你在听 X」分行），
一屏 6 张、不再分页（要更多点「换一批」）。

#### ③ 这一包同时带上（此前几轮）

| 内容 | 断言 |
|---|---|
| 上传者垃圾音频过滤（变速/DJ/剪辑，六处出口） | r294（21 条） |
| 最新单曲两家合并 / 网易热歌榜第二行 / 歌单广场两条腿 | r292（12 条） |
| 封面原曲兜底（变速/改编不再灰封面） | r293（16 条） |
| 开屏 smootherstep + 空档 58ms→17ms | splash 断言 6 条 |
| 歌手页「显示更多」/ 歌手大全 12 个 / BANNER 常驻不可关 | r290(16) / r288(14) |
| 歌名身份键（繁简/全角）修《蓄势》跳过 | r287（14 条） |

### 出包记录（v2.4.124 / 302）· 开屏起手丝滑 + 130ms 空档填平 + 耳罩去弹

| 项 | 值 |
|---|---|
| 提交 | `7a4751a` |
| CI | **r291 ✅**（新增 6 条开屏断言在完整自测里全过） |
| 产物 | `JZ-Music-v2.4.124-7a4751a-r291-ios-unsigned.ipa` · 3,989,620 B · sha256 `d10316e58675a081…` |
| 主二进制 | 15,022,808 B · sha256 `8fd8ac7e…`（与 r290 的 `27eca06f…` 不同，真带新代码） |
| 包内版本 | 2.4.124 / 302 |

老板 2026-11-27 下午：「耳机出现的太突兀，不够丝滑」+「那 130ms 也一起修了」。

**两个问题不是同一件事**（本轮最重要的判断）：

| 现象 | 本质 | 数字 |
|---|---|---|
| 一出现就"太猛" | 起手的**速度曲线**：旧淡入是 `easeOut` 0.24s，起点就是最大速度 | 前 64ms 不透明度就到 **61%**，而落笔才 2% |
| 中段"停一下" | 两拍之间的**空档** | 头梁 0.58 画完、声波 0.60 才起，模型最长静止 **58ms**（旧曲线在真机录屏里量到 130ms） |

改动：

- 新增 `smootherstep`（两端速度都为 0），开场淡入改用它、0.24 → **0.34s**：
  前 64ms **4.9%**、前 160ms 44.5%、前 240ms 84.5%
- 耳罩弹簧 `0.40/0.72` → `0.52/0.86`：过冲 4% → <0.5%，不再"啪一下贴上来"；
  起手 0.30/0.36 → 0.34/0.40（先见形，再长耳罩）
- 声波 0.60 → **0.58**（落笔一结束就出声）、轻顶 0.66 → 0.62
- 模型实测：最长静止窗 **58ms → 17ms**（30fps 下不到一帧）

新增断言：起手 64ms ≤15%、160ms <50%、smootherstep 两端收住、耳罩最大落位 ≤1.02、
最长静止 <50ms、声波必须在头梁画完时开始。

### 出包记录（v2.4.123 / 301）· 歌手页「显示更多」+ 歌手大全露 12 个 + BANNER 常驻 + 开屏卡顿量测与修复

| 项 | 值 |
|---|---|
| 提交 | `92e8bb8` |
| CI | **r290 ✅** |
| 产物 | `JZ-Music-v2.4.123-92e8bb8-r290-ios-unsigned.ipa` · 3,988,974 B · sha256 `fa1fa2802de459f3…` |
| 主二进制 | 15,022,808 B → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.123 / 301 |
| 包内证据 | `已全部加载`（新增的分页到底文案）在二进制里 |
| 断言 | r288（BANNER 14 条）、r290（歌手分页 16 条）；本地 54 个文件编译通过 |

#### ① 歌手页只显示几十首（老板：周杰伦 1706 首）

实测（本机 `artistid=336`）：`artistMusic?artistid=&pn=&rn=` 本来就支持翻页，`data.total = 1706`，
`pn=1` 与 `pn=2` 返回**不同的歌**；我们以前只取第一页 50 首 —— 所以永远停在 50。

改动：`KuwoArtist.SongsPage`（total + items）、`ArtistPaging`（hasMore / 进度文案 / 追加去重 /
"这页全是旧的"=到底）、歌手页底部「显示更多」（加载中转圈、失败重试、`已显示 50 / 1706`，
新歌追加在下面不跳回顶部）。

#### ② BANNER 常驻不可关

老板："我不希望能关，这当作一个新的模块" → 去掉右上角 X、`DiscoverFeed` 的"今天关过"、
`BannerRules.isHidden`；断言同步改。

#### ③ 歌手大全 5 → 12 个

仍横滑，「查看全部」保留。

#### ④ 开屏"时不时卡顿"的量测（1080p/30fps 录屏，五次启动按白纸第一帧对齐）

| 现象 | 判读 |
|---|---|
| 每次启动都在**同一偏移**（≈0.37–0.47s）静止约 130ms | 时间轴自己的空档（"落笔完成→耳罩进来"），所有人都一样，不是抖动 |
| 开头 0.13–0.33s 的停顿**只在部分启动出现**（100–200ms） | 启动那一下的主线程竞争 → 这才是"时不时"的来源 |

首页是**在开屏底下照常挂载**的（当初为避免二次白屏），所以发现页在动画那 1.5 秒里同时拉网络、
解图、搭首帧；本轮新增的 BANNER 网易首页请求也在那一趟里，正好加重竞争。

修复：新增 `LaunchGate` —— 开屏退场时发信号，发现页**等它再发请求**；
只在"手上有缓存内容"时等（刚装好第一次开、无缓存就照旧立刻加载，不拿骨架换流畅）；
BANNER 当天缓存也移出 `init`，不在启动那一帧解码。

### 出包记录（v2.4.122 / 300）· 歌名身份键（繁简/全角）+ 发现页 BANNER 与通用歌单页

| 项 | 值 |
|---|---|
| 提交 | `bc52b86`（身份键）+ `194b794`（BANNER/歌单页）+ `eadaca9`（banner 不压类别词） |
| CI | r287（`bc52b86`，修复）✅ · r288 被 GitHub 取消（runner 未分配，非代码问题）· **r289（`eadaca9`，完整）✅** |
| 产物 | `JZ-Music-v2.4.122-eadaca9-r289-ios-unsigned.ipa` · 3,975,538 B · sha256 `8a8c0cd4a11d3851…` |
| 主二进制 | 14,960,536 B → 出包闸通过（与所有历史包都不同） |
| 包内版本 | 2.4.122 / 300 |
| 包内证据 | `关闭推荐横幅` / `这个歌单暂时取不到` / `点一下打开这个歌单` / `discover_banner_cache_v1` / `无可用候选（搜索为空 / 身份闸全丢）` 都在二进制里 |
| 断言 | r287 14 条 + r288 16 条；本地 52 个文件编译通过，mini 全绿 |

#### ① 真机 bug：《蓄势 ~GEAR UP~》整首被跳过（老板 11-27 03:16 录屏 + 诊断包）

现象（诊断包 `trace.log`，同一首歌反复出现）：

```
03:15:37.513 resolve 开始  蓄势 ~GEAR UP~
03:15:37.772 候选 gdstudio 网易 超时/失败 258ms
03:15:37.910 候选 oiapi 网易 超时/失败 396ms
03:15:38.053 候选 网易官方 超时/失败 538ms
03:15:39.546 候选 妖狐酷我 超时/失败 2032ms
03:15:42.234 候选 meting 网易 超时/失败 4720ms
03:15:46.850 resolve 结束 9336ms 无源   → 播放器 goTo 下一首
```

逐通道实测（本机复现，不是猜）：

| 通道 | 结果 |
|---|---|
| 网易 `enhance/player/url`(4920985) | `code=404` / `url=null`（版权不可播） |
| gdstudio | `url: ""` |
| oiapi | `url: null`，`pay: true` |
| meting | HTTP 200 但 **0 字节**（已知陷阱） |
| **QQ** `mid=002OlB7d1uMgtF` | 《蓄勢 ～ GEAR UP ～》/ 采风乐坊 / **142s**（有源） |
| **酷狗** `hash=a3b29a67…` | 同上，星海实测 `206` + `bytes 0-2047/2286498` + ID3（128k，真能播） |

根因：身份层用 `normTitle` 比歌名——**不认繁简与全角**。
池子里采风乐坊挂着 6 首不同的歌 → `looksLikeUploader` 判成「频道号/上传者」→
上传者收紧要求歌名**严格相等** → 唯一能播的 QQ / 酷狗两条被丢掉 → 整首无源 → 跳过。

这是一类问题（繁中/日文歌名、全角标点、游戏影视配乐艺人），不是一首歌。

改动：
- `NameMatch.identityKey`（= `FavoriteRules.titleKey`：NFKC + 繁转简 + 去标点，只留字母数字）
- `normTitle` 改用 **NFKC**（全角 `～`/`ＡＢＣ` 折半角）
- `titleMatches` / `titleEvidence` / 上传者收紧的严格相等 统一比 `identityKey`
- `AudioPlayer` 跨平台那一步失败也留一行 trace（以前全静默，诊断分不清「没候选」还是「全被拒」）

断言 r287：14 条，含四条防回归（《众》≠《侧脸》、晴天≠Live、发如雪≠粤语版、译名专辑通道）。

#### ② 发现页 2.0：BANNER + 通用歌单页（新碟已废弃，后续模块继续）

- `BannerRules`（纯逻辑）：0 条不渲染、1 条不自动轮播、循环回绕、只留站内可跳、关闭只关当天；
- `DiscoverBanner`：4s 自动 + 手滑 + 右上角关闭 + 指示点；
- `NeteasePlaylistView`：通用歌单页（banner 的落点；以后广场卡片/榜单页共用）；
- 网易取歌端点修正：v1 `playlist/detail` 现在回 0 首 → 改走 `v3`（字段 `dt`/`ar`/`al`），v1 兜底；
- 3 个新文件进手写 pbxproj（新脚本 `tools/dev/register_pbxproj.py`，check 278 对象）。

断言 r288：12 条。

### 出包记录（v2.4.121 / 299）· 只废酷我封面 + 时长一把尺子 + 档位不静默降级 + 下载判死名单/先探头部

| 项 | 值 |
|---|---|
| CI | **r266**（`2b4f6e0`）✅；r263 被 GitHub 取消（runner 未分配）、r264 断言 2 红、r265 Xcode 编译 4 红（都修完了） |
| 产物 | `JZ-Music-v2.4.121-2b4f6e0-r266-ios-unsigned.ipa` · 3,884,287 B · sha256 `d879c19e876cadb5…` |
| 主二进制 | 14,562,048 B · sha256 `394d4324c105eda1…` → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.121 / 299 |
| 包内证据 | `下载前探头部判死` / `不是这首歌，没下载` / `下过、不是这首歌` / `（目标 320k）` / `等切走后后台补档` 都在二进制里 |
| 断言 | 官方 SelfTest 1547→（本轮新增 4 节）；本机 mini `r263` **27/27** |

**老板 11-25 23:47 录屏（8 分 39 秒，v2.4.120 实测）确认的四条 + 两条优化**，逐条对应：

#### ① 封面：只废酷我的封面 API（音频照用）

依据（本机普查 `tools/probes/cover_census.py`，225 张）：

| 入口 | 样本 | 方图率 | 中位边长 | 人眼结论 |
|---|---|---|---|---|
| QQ `y.gtimg.cn` | 60 | 100% | 300 | 全干净 |
| 网易 `p1/p2.music.126.net` | 60 | 98% | 1550 | 干净（1 张合集拼图） |
| 酷狗 `imge.kugou.com` | 60 | 100% | 500 | 干净 |
| **酷我 `img1.kuwo.cn/wmvpic`** | 45 | **0%** | **182** | **全是 324×182 影视截图/字幕卡** |

- `KuwoSearchAdapter` 的 `picURL` 一律 nil；`KuwoPlaylist.release` 不吃 `pic/albumpic/pic120`；
- `CoverResolver` **删掉 `rid_pic` 这一站**（不删等于绕一圈又回酷我）；
- 酷狗 `singerimg/…/softhead`（歌手头像）也判坏图（实测《断了的弦》5 条候选里 2 条是它）；
- iTunes 兜底**带店**（tw → hk）：不带店搜华语实测 0/25。

兜底覆盖率实测：QQ 严格匹配 24–25/25（只有《阿刁》因候选叫「阿刁 (Live)」而落空）。

#### ②③ 时长：一把尺子（老板：歌是对的、时间头是错的）

- 本地/缓存起播前用 `LocalAudioFacts` 解出**可信总长**（`trustedDurationSec`）；
- `adoptDuration` 有可信总长时**不采纳 `item.duration`**（那是文件头，会骗人）；
- 「到点收尾」必须有可信总长，**在线流彻底不触发**；
- 播放器结束通知时若 `总长 − 实际位置 > 2s`，把总长纠正成实际位置（《星辰大海》头 4:20 / 真 3:27 那种）；
- 播放页那行红字「文件 X · 曲目 Y（可能不是这首歌）」**撤掉**，只留「播放诊断」；
- 可信总长生效时同样触发一次歌词重取（和目标时长差 >8s 才真跑）。

#### ⑥⑧ 档位：320k 优先、不静默降级

- 起播窗口 1.6 → **2.6s**；只拿到低档时**再多等 1.2s**（`startLowTierGrace`）看 320k/无损能不能补上来；
- 缓存命中且 <300k：登记 `cacheUpgradePending`，**等这首歌被切走之后**后台重取高档、替换缓存
  （本次不换 item —— 那正是 11-22 被叫停的卡顿来源）；下次播就是高档；
- 胶囊不再并排「96 kbps / 高品 320k」，改成「320k 档」或「实测 96k（目标 320k）」；
- 下载兜底**只往下不越级**（`fallbackPreference`：点 320k 没货给 128k，不再塞一份无损）；
- 档位名带实测码率：`标准 128k（实测 96k）`（下载行按「总字节 ÷ 时长」现算）。

#### ①⑩ 下载：判死名单 + 先探头部

- `DownloadRejections`：指纹 = `songID | host | 总字节`（CDN 直链带 token，URL 每次都变），持久化 7 天；
  `DownloadResolver.plan` 直接跳过，并写进诊断；「文件不完整」不记（网络断不是"不是这首歌"）；
- `DownloadHeadProbe`：确认候选后先 Range 取前 256KB；FLAC/WAV 的头里带 STREAMINFO，
  时长差 >1.5s **当场判死**（不再"下到 93%、27MB 走两分钟才白等"）；
  服务器不认 Range（回 200）或头里没长度（mp3 无 Xing / m4a 的 moov 在尾）→ 不拦。

**边界（本轮没做）**：没碰心动模式/白噪音/开屏；没做"播放中换 item 升档"；没放宽身份闸；
失败记录"自己消失"那条没动（老板没圈）。


### 出包记录（v2.4.120 / 298）· 下载落盘后校验「身份 + 完整性」——《众》下成另一首歌的 FLAC

| 项 | 值 |
|---|---|
| CI | **r262**（`d97550e`）✅（r261 因主线程隔离编译失败，已修） |
| 产物 | `JZ-Music-v2.4.120-d97550e-r262-ios-unsigned.ipa` · 3,865,594 B · sha256 `3a27a659…` |
| 主二进制 | 14,494,928 B · sha256 `c04423c1…` → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.120 / 298 |
| 包内证据 | `DownloadIntegrityRules` / `cacheIdentityOK` / `streamURL` / `matchedName` / `fileDurationSec` 都在二进制里 |
| 断言 | SelfTest 新增「下载校验」1 节；本机 mini `r261` 12/12 |

**老板 21:29 录屏 / 23:0x 确认**：下载的"无损 FLAC"根本不是《众》，是黄霄雲**另一首歌**
（播放页红字：文件 3:17 · 曲目 3:35，差 18 秒）；同一文件 VLC 能播、我们放不了。

**为什么它能进库（三层都漏）**
1. 字节校验在上游不给 Content-Length 时直接 `return true`（`DownloadGuard.isComplete` 的 `expected > 0` 短路）；
2. 文件名是我们用「歌手 - 歌名」拼的，错文件看起来和真的一模一样；
3. 从来没人拿**文件自己头里的长度**和**曲目时长**对过一次。

**产品口径**：宁缺勿错——拿不到可靠文件就标「无可靠源」，不落盘、不标"已下载"。

**改法**
- 新增 `DownloadIntegrityRules`（纯判定）：容器能否认出 → 文件自报长度能否解出 →
  字节是否够 → **长度差 ≤1.5 秒** → **来源候选歌名是否就是这首歌**；任何一条不过就删文件 +
  `status=failed` + `errorMessage="无可靠源：…"`。
- `LocalAudioFacts` 扩成"容器 + 长度"（下载与播放**读同一个文件头**，口径不再漂移）。
- `DownloadItem` 记候选身份（`matchedName/Singer/PlatformID/Duration`）+ 落盘实测 `fileDurationSec`。
- `DownloadManager.finish()` 在标"已下载"**之前**跑这道校验；通过才改名入库。

**判据对照（实测）**

| 文件 | 自报长度 | 曲目 | 结论 |
|---|---|---|---|
| 网易官方 FLAC | 215.45s | 215.5s | 差 0.05 → 通过 |
| 错的那份 | 197s（3:17） | 215.5s | 差 18 秒 → **拒** |
| 同歌手另一首（时长接近） | 215.2s | 215.5s | 由"来源候选歌名"拦 |
| 流式 FLAC（头里没总长） | 解不出 | — | **拒**（读不出可信长度） |

**边界**：没动播放链（320k 优先 / 同曲换源 / 预取），没动下载 Tab 首帧分批。

**待实机验证（老板亲自测）**
1. 下载《众》：应下到**网易官方 FLAC**（47,977,837 B），行上出现「文件实测 3:35」，播放页**不再**出现 3:17 红字。
2. 若某次又摸到错文件：列表应直接显示 **「无可靠源：文件只有 3:17、曲目 3:35（差 18 秒）—— 不是这首歌，已删除」**，磁盘上不留文件。
3. 在线播《众》：走新增的「网易官方」通道（320k mp3）；之前那份坏 FLAC 若还在，会被长度闸门跳过、改走在线。
4. 老文件想彻底干净：删掉那首重下。
### 出包记录（v2.4.118 / 296）· oiapi 的直链在 `data.items[]` 里——《众》彻底没源的真凶

| 项 | 值 |
|---|---|
| CI | **r259**（`c423754`）✅ |
| 产物 | `JZ-Music-v2.4.118-c423754-r259-ios-unsigned.ipa` · 3,857,191 B · sha256 `0ac55f39…` |
| 主二进制 | 14,471,688 B · sha256 `a6e710e8…` → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.118 / 296 |
| 包内证据 | `streamURL` / `oiapi` 在二进制里 |
| 断言 | SelfTest 新增「oiapi 响应形状」1 节；本机 mini `r259` 8/8 |

**老板原话（21:02）**：《众》现在根本加载不出来了。

**录屏逐帧读数（17 秒）**：点《众》→ 播放页只有「高品 320k（无损仅下载）」一个胶囊
（= **一条源都没拿到**），进度 0:00 / -3:35，解析转圈几秒后结束，标题仍是《众》，没有报错行。

**根因（2.4.117 没改坏，只是把老洞暴露了）**
《众》在四个平台里只剩 **oiapi 网易** 一条源（m4a · 215.46s · 2,627,357 B · ≈98kbps）。
这条通道从 2026-11-16 接进来起**一次都没成功过**：
- oiapi 实际返回 `{"code":0,"data":{"items":[{"url":"http://…"}]}}`（`data` 是**字典**）；
- App 的 `OiapiNeteaseAdapter` 只认 `data as? [[String: Any]]`（数组）→ 永远抛「未返回 URL」；
- 当年把这句当成了"通道失效"，写进注释。

所以《众》以前"能播"其实是跨源串到了同歌手的《侧脸》；身份闸（2.4.117）堵住串歌之后，
它就真的零源了。

**实测（2026-11-25 21:0x）**

| 歌 | id | oiapi | 结论 |
|---|---|---|---|
| 众 | 1865532803 | `data.items[0].url` **有值** | 通道健康，是解析写错 |
| 侧脸 | 3433441542 | 有值 | 同上 |
| 晴天 | 186016 | `url: null` | 版权受限，这条确实没有 |

m4a 盒子：`ftyp → moov(41200) → free → mdat`，`mvhd` 215.455s → 起播前的「文件自己的索引」闸门判 **match**。

**改法**
- 解析抽成纯函数 `OiapiNeteaseAdapter.streamURL(from:)`：认 `data.items[0].url`（现行）/ `data[0].url`（老形状）/ 根 `url`；`null`、空 items、空字典 → 空串。
- 其余闸门（容器 / 码率 / 身份 / 时长）一律不动。
- 断言：SelfTest 新增一节（3 种形状 + null + 空 items + 空字典）；`tools/dev/r259_mini_assertions.swift` 另含身份闸回归。

**副作用（好的那一面）**：oiapi 这条网易通道从死代码变成可用 —— 以后"只有它能出"的受限歌都有救。

**待实机验证三条**
1. 《众》：点开能在几秒内出声（码率如实标 **标准档**，这条只有 98kbps，不再假装 320k）；总长 3:35。
2. 切走再回来：《众》走缓存秒开，且**仍是同一首**（不再变《侧脸》）。
3. 随便点几首别的歌：串歌没有回来；真没源的歌仍然停在那一首报"没源"，不跳同歌手的另一首。
### 出包记录（v2.4.117 / 295）· 身份闸根治「标题封面是这首、出声是另一首」

| 项 | 值 |
|---|---|
| CI | **r258**（`faca1f3`）✅ |
| 产物 | `JZ-Music-v2.4.117-faca1f3-r258-ios-unsigned.ipa` · 3,856,650 B · sha256 `d9423fb5…fe216` |
| 主二进制 | 14,471,528 B · sha256 `e082b12e…` → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.117 / 295（`com.jz.musichelper`，minOS 17.0） |
| 包内证据 | `titleEvidence` / `cacheIdentityOK` / `originTag` / `matchedName` 都在二进制里 |
| 断言 | SelfTest 1530+ 全绿（含新增 6 节）；本机 mini 断言 25/25 |
| ⚠️ 装完首轮 | **播放缓存会一次性清空**（旧条目没有身份，判断不了是不是这首歌）→ 前几首会重新下载 |

**老板原话（20:07）**：播放的是黄霄云的《众》，解析出来的歌是黄霄云的《侧脸》；要根治，"用这首歌的信息去匹配歌曲的时候就要做到跟封面、歌手、歌曲名一致"。

**真字节取证**

| 项 | 结果 |
|---|---|
| 录屏音频 vs《侧脸》真音频 | 音纹命中 **36.9%**（12s 后每 4 秒窗口 76–82%，对齐点恒定） |
| 录屏音频 vs《众》真音频 | 1.14%（噪声）；另两首基线 0.51% / 0.86% |
| 时长三方对照 | 列表 **03:35**（众 215.5s）/ 播放页 **3:38**（=218s，侧脸 217.89s）/ 网易官方 App 03:35 |
| 播放页胶囊 | `MP3 / 网易 / 高品320k`，**没有 kbps** → 走的是「播放缓存」分支（platform 抄歌曲自己的平台、kbps=0） |
| 离线复现当前口径 | 候选池 76 → 过闸 6 → 第一名 = **侧脸·落月 QQ 321kbps**（众只有 oiapi 98kbps m4a） |

**根因（一句话）**：`NameMatch.sameRecording` 只看「歌手 + 时长 ≤4s + 版本类」，歌名不参与否决；
众 215.5 vs 侧脸 217.8 只差 2.3 秒 → 判成"同一条录音" → 320k 的错歌排到 98kbps 的对歌前面 →
整首落盘进「众」的缓存（条目只记 songID）→ 从此每次都错，拷问"为什么删缓存就好"。

**同一堵墙的第四/五个洞**：11-22《下一个天亮》→ 频道号；11-21 周杰伦跨源 → 翻唱；11-20 连点 → 迟到结果。
这次是"歌手对、歌名不同、时长接近"，前三道闸全放行。

**改法（五条）**
1. **歌名证据回到硬条件**（`NameMatch.titleEvidence`）：归一化相等 / 短名包含 / 相似度 ≥0.75；译名案改走「专辑一致 + 时长差 ≤1 秒」窄通道（真数据 `연애의 조건 (Love Options)` 含 `Love Options`）。
2. **身份排在音质前面**（`Score.identity` 第 0 位）：同一首歌内部才比音质（320k → 128k，符合"无损只用于下载"）；错歌哪怕 320k 也排在最后。
3. **缓存/下载条目带身份**（`StreamSource.matched*` → `Entry.matched*` + `measuredDurationSec`）：命中时复核歌名证据 + 文件长度，不符即删条目删文件重解析；升级时旧条目（无身份）一次性清空。
4. **时长闸门 ±5 秒 → ±1.5 秒**（>2 秒判不是同一份；1.5–2 秒灰区允许播但不认）。众/侧脸 差 2.39 秒从此卡住。
5. **界面说实话**：胶囊区分 `缓存 / 预取 / 本地`（不再用歌曲平台冒充来源）+ 有码率就显示；播放页在"文件长度≠曲目长度"时给一行 ⚠️；「音源详情」新增「匹配身份」（结论 / 实际匹配 / 候选时长）。

**待实机验证三条**
1. 《众》（我喜欢的音乐第 175 行）：标题/封面/歌词仍是众，**出声也必须是众**；播放页总长变成 3:35（不再是 3:38）。
2. 装完第一次点歌：缓存那首会重新下载（正常）；之后切走再回来不再抖、不再"已换源"。
3. 随便点几首**新歌/受限歌**：不会再出现"这首歌手是 A、歌名也对，但唱的是 A 的另一首"；真没源时停在那一首报"没源"，不自动换成同歌手的别的歌。

### 出包记录（v2.4.116 / 294）· 缓存过的歌再回来「0:00 卡死、反复已换源」——缓存文件后缀不是真容器

| 项 | 值 |
|---|---|
| CI | **r255**（`2239923`）✅ |
| 产物 | `JZ-Music-v2.4.116-2239923-r255-ios-unsigned.ipa` · 3,833,469 B · sha256 `ca596581…f7beefe` |
| 主二进制 | 14,406,040 B · sha256 `91a6c314…` → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.116 / 294 |
| 包内证据 | `isPlayableExtension` / `removeOtherFiles` 在二进制里 |
| ⚠️ 别装 | **2.4.112–2.4.115**（缓存写进去了，但读的那一头坏了） |

**主人话（19:06，29 秒录屏）**：搜歌 → 播（进度条底色那条浅色带很快走到尾 = 真的整首下完了）→ 切下一首 → 按上一首回来 → **一直抖、放不出来**，橙字「播放失败（源可能已失效），已换源」反复刷；**缓存一删立刻好**。

**录屏逐帧读数**（关键指纹在音质胶囊上）
| 时刻 | 屏幕 | 含义 |
|---|---|---|
| 18.2s | `MP3 / 320 kbps / 酷狗` | 走网络取流（带真实码率） |
| 19.0s | 进度条整条变亮 | 整首已落盘（0.8 秒下完）—— 你说"白条走到尾"是对的 |
| 23.2s → 24.0s | 转圈 → `M4A / 97 kbps / QQ` | 按了下一首，解析后起播 |
| 26.2s | 回到王铮亮，胶囊变成 **`AUDIO` / 无码率 / 酷狗** | **= 走的是"播本地缓存文件"那条分支** |
| 26.3s → 结束 | `0:00` 不动 + 橙字「播放失败（源可能已失效），已换源」 | 缓存文件读不出来 → 被当成源失效 |

**根因（读侧，不是写侧）**
缓存命中后走"把本地文件直接交给 AVFoundation"，而落盘文件统一起名 `p_<hash>.audio`。
边下边播那一遍能放，是因为格式是**我们在字节层里声明的**（`public.mp3`）；播本地文件时没人声明，
AVFoundation 只能按扩展名判类型，`.audio` 不是任何音频容器 → item 一起来就失败。
失败又被当成"源失效"去换源 → 换源再命中同一个坏文件 → **无限抖**。"缓存一删就好"就是这条分支终于没被走。

**改法**
- 缓存文件按**真容器**起名（`.mp3/.m4a/.flac/.wav/.ogg`）：`fileBase` + `fileExtension` 两个纯函数，索引里的 `container` 直接给；
- **升级自救**：`load()` 丢掉后缀不可播的历史条目（v2.4.112–115 的 `p_xxx.audio`）并删文件——否则装上新包点开那首已缓存的歌还是同一个 0:00；
- **坏缓存文件自愈**：缓存命中的 item 失败时**不许换源**，而是当场同步删掉这条缓存再回网络重取一次；第二次还坏就停下说人话（一首歌只许回退 1 次）；
- 「播放缓存」补进本地文件豁免名单（以前漏了，缓存播放还要被 ±25 秒的接口时长二次判，是同一类死循环的另一个入口）。

**断言**：新增 `tools/dev/r255_cache_assertions.swift` **17/17 全绿**（后缀映射 / 事故后缀 `.audio` 必须判不可播 / 本地源识别 / 回退上限）；`r251` 老的 **32/32** 回归全绿；CI `logic-tests` 绿。

**待实机验证（三条）**
1. 原路再走一遍：搜歌 → 播 → 切下一首 → 按上一首回来。**第一次点就应该出声**，胶囊应显示 `MP3/FLAC/M4A` 而不是 `AUDIO`；
2. 同一首来回切 3 次，每次都正常起播（第二次起多半直接命中缓存）；
3. 飞行模式播已缓存的歌能放。
> 如果还抖：把「设置 → 播放诊断」里 `缓存文件坏`、`索引闸门`、`时长不符` 这几行发我。

### 出包记录（v2.4.115 / 293）· 回到缓存过的歌「一直抖、放不出来」——半截 .part 续写了别的文件

| 项 | 值 |
|---|---|
| CI | **r254**（`1abc3ce`）✅ |
| 产物 | `JZ-Music-v2.4.115-1abc3ce-r254-ios-unsigned.ipa` · 3,831,958 B · sha256 `7a139d6c…84669490` |
| 主二进制 | 与所有历史包不同 → 出包闸通过 |
| 包内版本 | 2.4.115 / 293 |
| ⚠️ 别装 | 2.4.114 / r253（同一批代码的上一版，带这个 bug） |

**主人话（18:46，23 秒录屏）**：随便搜一首（不走本地）→ 第一次正常取流、正常播放、也缓存了 → 切下一首 → 再返回刚才那首 → **一直抖、放不出来**。

**录屏逐帧读数**（`tools/probes/_r254_times.py` 裁播放条）：
| 时刻 | 屏幕 |
|---|---|
| 6.5s / 8.0s / 11.0s | `0:00 / -4:12` + 橙字 **「播放失败（源可能已失效），已换源」**，反复出现 |
| 18.5s | 同一句 + 界面重影（同一帧里两套控件） |
| 21–22s | 终于到 `1:27 / -2:45`（歌是《不凡2024》王铮亮，4:12） |

**根因（两条，都是"一个 .part 文件被多个写者/多个文件共用"）**
1. **半截 `.part` 没有身份**：切走再回来会重新解析，拿到的可能是**另一个后端/另一个版本**，旧代码直接从 `.part` 尾巴续写 → 两个文件的字节混进同一个文件 → 播放器读到垃圾 → `item failed` → 换源 → 又是同一个中毒的 `.part`，于是永远抖（录屏里那句"已换源"就是旧路径的报错）。
2. **同一首歌可能有两个写者**：预取建一个会话、播放又建一个，两个会话往同一个 `.part` 写，字节交错。

**改法**
- 起播前的 `probe` 一次拿两样：文件索引时长（±5 秒闸门）+ **首 4KB 的 SHA256**；
- `.part` 必须带 sidecar 身份，**指纹一致且不比新源长**才允许续写；没有身份/指纹不同/旧文件更长 → 删掉从 0 重下；
- 同一首歌**只允许一个会话**（新的播放会话先取消旧的）；预取一律不续写旧半截；
- **失败时删掉中毒的 `.part`**（否则每次重试都在续它，永远好不了）；`cancel()` 关掉文件句柄。

**断言**：新增 `PlaybackCacheRules.canResume` 6 条（本机 32 条全绿），CI `logic-tests` 绿。

**待实机验证**：① 录屏里这条路再走一遍（播 → 切下一首 → 返回）：第一次点了就应该出声，不再停在 0:00 反复"已换源"；
② 反复来回切 3 次同一首，每次都能正常起播；③ 断网仍能放已缓存的歌。

### 出包记录（v2.4.114 / 292）· 播放缓存（整首落盘 + 断流续拉）+ 文件索引 ±5 秒闸门 + 去掉"到点切歌"
### 出包记录（v2.4.114 / 292）· 播放缓存（整首落盘 + 断流续拉）+ 文件索引 ±5 秒闸门 + 去掉"到点切歌"

| 项 | 值 |
|---|---|
| CI | **r253**（`23a8b45`）✅ |
| 产物 | `JZ-Music-v2.4.114-23a8b45-r253-ios-unsigned.ipa` · 3,823,685 B · sha256 `9f8e81d9…86b28400` |
| 主二进制 | 14,373,704 B → 出包闸通过（与所有历史包不同） |
| 包内版本 | 2.4.114 / 292 |
| 包内证据 | `PlaybackCache` / `PlaybackCacheRules` / `CacheSession` / `public.mpeg-4-audio` / `playback_cache_limit` 都在 |
| ⚠️ 别装 | **2.4.113 / r252**（`6497eb9`）是同一批代码的上一版，缺"字节层起不来自动退回直连"这道保险，装了请换这一版 |

**起因**：老板报「联网播放歌没唱完就自己切下一首，不是 100% 复现」，并明确怀疑"时长拿到手就定死，到点就切"。
查下来确实是：v2.4.93 加的「到点收尾」在 [AudioPlayer.swift:1576-1585](ios/JZMusicHelper/Services/AudioPlayer.swift#L1576-L1585)，
判据只有 `currentTime >= duration - 0.05`，而那个 `duration` 是**起播时锁死的一次读数**——
本地文件有精确时长打底，在线流就是 AVFoundation 的估算值，估短了就在歌没唱完时切走。

**本机复现/取证**（`tools/probes/`）：
- `repro_early_cut_2026_11_25.py`：把那段判定按行搬出来重放 —— 锁到 240s 就在 240.0s 切，音频还剩 29.8s；同曲换源换到更长一版时提前 7.9s 切。
- `probe_declared_vs_actual_2026_11_25.py`：22 首真实在线音频（18 mp3 + 4 QQ m4a）容器声明与解码真长误差 ≤0.08s
  → **音频本身没问题，问题就在"我们锁死的那个数"**。

**这一版怎么改的（老板 11-25 定的口径，一次落完）**

1. **在线播放走我们自己的字节层**（`AVAssetResourceLoader` + `jzcache://`）：播放器不再直连 CDN，
   取到流就整首落盘、边落边播。断流/403 时换一条新 token **续写同一个文件**，播放器只感觉"读得慢"，
   不报错、不换 item、不重载（`PlaybackCache.swift`）。
2. **新 token 必须过"同一份文件"校验**：总长 + 首段 SHA256 指纹，两样都不符就换下一条；
   全都对不上就**停**（不播错的、不跳下一首、不从 0 重播）。
3. **起播前过"文件自己的索引 + ±5 秒"闸门**（原 ±25 秒）：mp3 Xing / m4a mvhd / flac STREAMINFO 都能解；
   解不出算"未知"（播，但不显示百分比、不判播完），解出且对不上就不播这一条。
   参照时长不合理（<60s / >15min）时不启用闸门，免得历史接口的垃圾秒数把好源全判死。
4. **删掉在线流的"到点收尾"**：只有 `durationVerified`（本地精确 / 整首落盘 / 索引校验通过）才允许。
5. **播放缓存**：独立设置项「可缓存歌曲数量」（默认 50，5~300，旁边显示约 XX MB），
   放 `Application Support/PlaybackCache`（不进 iCloud 备份）；
   满了**头进尾出**——按进缓存时间排队，新歌进、最早缓存的那首出，总量恒定；
   正在播的那首永不淘汰；设置页可一键清空。与「下载」完全分开，不会互相挤。
6. **预取从"只解析 URL"改成"整首落盘"**：下一首切过去就是本地读，零等待、零断流。
7. **防变砖保险**：万一自定义 scheme 在某个系统版本上被拒（一秒都没出声），自动退回直连并在本次运行里关掉缓存层；
   播到一半断流的仍按老板口径停住，不偷偷换源。

**断言**：新增 `PlaybackCacheRules` / `MediaIndexRules` 共 26 条（索引解析 / ±5 秒闸门 / 同一份文件 / 头进尾出），
CI `logic-tests` 已把新文件加进编译列表；本机 `tools/dev/run_r251_cache_assertions.sh` 全绿。

**待实机验证**：① 那几首"后半段被切"的歌能不能完整唱完；② 随便拖几首，落点仍然准；
③ 断网/切飞行模式，已缓存的歌照放、正在放的那首不断；④ 第二首起切歌零等待；
⑤（反面）把某首改成"库里只有不同版本"的，应该停在原地提示，而不是播错的。

### 出包记录（v2.4.111 / 289）· 助眠三处交互（晚停歌 / 隐藏歌曲迷你条 / 修恢复卡住）
### 出包记录（v2.4.111 / 289）· 助眠三处交互（晚停歌 / 隐藏歌曲迷你条 / 修恢复卡住）

| 项 | 值 |
|---|---|
| CI | **r250**（`30914c7`）✅ |
| 产物 | `JZ-Music-v2.4.111-30914c7-r250-ios-unsigned.ipa` · 3,762,403 B · sha256 `f2eb5b0c…77a4f817` |
| 主二进制 | 14,189,280 B / `89a500787014ce59` → 出包闸通过 |
| 包内版本 | 2.4.111 / 289 |
| 包内证据 | `sleepPageVisible` / `releaseSession` / `yieldToMusic` 三串都在 |

**主人话（13:26，附 117 秒录屏）**：① 进助眠页就暂停歌曲太早，想改成点了白噪音才停；② 助眠页里不该显示歌曲的悬浮条；③ 退出助眠想恢复歌曲会卡住。

**① 停歌时机**：`DiscoverView` 处理 `pendingSleep` 时原来会 `player.toggle()` 停歌。打开页面 ≠ 要放白噪音，删掉这句；互斥只留在 `onWillStart`（助眠真开口那一刻）。

**② 迷你条串页**：`MiniPlayerOverlay` 只判断 `player.hasCurrentSong`，不知道当前是助眠页。新增 `AppRouter.sleepPageVisible`（SleepView `onAppear`/`onDisappear` 置位），迷你条加 `&& !sleepPageVisible`。反方向本来就安全——助眠的播放条只画在助眠页自己的视图里。

**③ 恢复歌曲卡住（上一版引入的）**：`yieldToMusic()` 让位时连会话一起 `setActive(false)`，而让位又是被“音乐开始播”触发的 —— 音乐刚激活会话就被撤掉，等于刚点火就拔油管，AVPlayer 状态停在播放但渲染不出声。改为 `yieldToMusic(releaseSession:)`，由音乐触发时传 `false`：只停自己的引擎、清卡、把“占着会话”的标记让出去，真实会话留给音乐。

**待实机验证**：① 正在放歌 → 进助眠页，歌**继续放**；点第一个白噪音时才停；② 助眠页里没有歌曲迷你条，退出后歌曲迷你条回来；③ 退出助眠 → 点播放恢复歌曲，不再卡住。

### 出包记录（v2.4.110 / 288）· 重置键 + 锁屏卡不切回音乐

| 项 | 值 |
|---|---|
| CI | **r249**（`0a80ccd`）✅ · 同批还有一个 r248（2.4.109，只有重置、没有锁屏修复），**装 r249 这份** |
| 产物 | `JZ-Music-v2.4.110-0a80ccd-r249-ios-unsigned.ipa` · 3,758,635 B · sha256 `78d45c88…757544b3` |
| 主二进制 | 14,158,336 B / `db603870fb01a001` → 出包闸通过 |
| 包内版本 | 2.4.110 / 288 |
| 包内证据 | `yieldToMusic` / `onWillStart` / `resetAll` / `arrow.counterclockwise` 四串都在 |

**主人话 ①（13:01）**：「缺个重置键，点了一套组合想全部取消，得一个分类一个分类进去点。」

**主人话 ②（13:0x，附锁屏截屏）**：「进助眠放白噪音，息屏锁屏显示的是助眠模式的调节键；退出助眠去正常放歌，锁屏还是白噪音没切回来。」

**① 重置**：引擎新增 `resetAll()`——清空 `activeIDs`、每条音量回落 0.7，节点交给包络淡出收尾；
底部「正在播放」条右侧加一个回转箭头圆钮（只在有选中时出现）。定时不跟着重置。

**② 锁屏不切回（根因）**：互斥只做了半边。进助眠页会暂停音乐，但**反方向没有**——
音乐开播时没人叫助眠让位。助眠一直占着音频会话（`isSleeping == true`），
而 `NowPlayingCenter.update()` 里 `guard !SleepAudioEngine.shared.isSleeping else { return }`
把音乐的锁屏信息直接吞掉，锁屏就永远停在「助眠模式 · 雨打帐篷 + 篝火」。

改法：`SleepAudioEngine.yieldToMusic()`（放引擎与会话、清卡，**保留**层记忆）；
`NowPlayingCenter.update()` 在音乐真的开播时调它让位；新增 `onWillStart` 回调，
外壳里挂「助眠要开口先停歌」，补上另一半互斥。

**待实机验证**：① 助眠里点重置 → 全部取消、音量回默认；② 助眠放完去听歌 → 锁屏切回歌名；
③ 再从助眠点播放 → 歌会被停掉、锁屏切回助眠。

### 出包记录（v2.4.108 / 286）· 套用组合后不出声（真根因）

| 项 | 值 |
|---|---|
| CI | **r246**（`beb5899`，代码改动在 `42bc860`）✅ |
| 产物 | `JZ-Music-v2.4.108-beb5899-r246-ios-unsigned.ipa` · 3,752,156 B · sha256 `69119099…6432 8e0` |
| 主二进制 | 14,144,216 B / `ac035ada8e412394` → 出包闸通过 |
| 包内版本 | 2.4.108 / 286 |
| 包内证据 | `checkmark.circle.fill` / `MiniSlider` / `SleepPresetStore` 三串都在 |

**主人话（11-25 05:0x）**：「定时后点组合还是不出声，用相关 skill 找根因。」

**真根因（上一版修错了地方）**：`SleepAudioEngine.apply(_:)` 只负责“哪几层该开”，**从不负责“把播放拉起来”**。
定时到点后 `isPlaying = false`、引擎已 `stop()`、会话已释放，但 `activeIDs` 仍保留那 3 层（“保留记忆”的设计）。
这时点一套**层数完全相同**的组合（雨夜 ↔ 大雨+雷声+雨打窗），每一条都命中 `activeIDs.contains` → 只走
`applyVolumes()`，一次 `switchOn` / `resume` / `ensureEngine` 都没调用 → 不报错、不出声、底部栏也不变。

**录屏证据**：04:44 那条录屏逐帧看（2.8–4.8s，每 0.1s 一帧），底部栏一直「已停止 · 3 层保留」、▶ 从没变过，
且**全片没有出现过上一版新加的橙色报错条** —— 说明 `ensureEngine()` 那条代码根本没被执行，问题在另一条路径。

**为什么“多戳几次有时恢复”**：点单条声音走 `toggle()`（里面 `stoppedByTimer` 分支会 `resume()`）；
点别的组合里含没加载过的冷层会走 `prepareAndStart()`（那里有 `ensureEngine()`）。只有“点同一套组合”这条路彻底静默。

**改法**：`apply()` 结尾清 `stoppedByTimer` + 若不在播就 `resume()`；`resume()` 起不来时明确提示
「声音没能启动，点一下重试」；删掉 `apply()` 里永远匹配不到的死循环。

**顺带**：音量滑杆圆点改不透明（未开启时原来用 55% 透明度的 secondary，看着发灰）；下载完成标记从朱砂箭头改成**绿色对勾**。

**CI 插曲**：r244（打包 job 被 cancelled）、r245（连逻辑测试都被 cancelled，15 分钟没拿到机器）——
`cancelled` 不触发失败通知，群里一条消息都没有。r246 重试后正常。

**待实机验证**：① 定时到点后点**同一套组合**立刻出声；② 音量圆点不再透明；③ 下载过的是绿色对勾。

### 出包记录（v2.4.107 / 285）· 定时/全关之后点声音不出声

| 项 | 值 |
|---|---|
| CI | **r243**（`620b288`）✅ |
| 产物 | `JZ-Music-v2.4.107-620b288-r243-ios-unsigned.ipa` · 3,752,445 B · sha256 `ee713e7d…5ed20f05` |
| 主二进制 | 14,144,128 B / `be60979b18f3a766` → 出包闸通过 |
| 包内版本 | 2.4.107 / 285；包内 0 个音频文件 |

**主人话（11-25 04:30）**：「定时自然停之后再次播放其他声音没有声音，但系统声音是有的——是不是动了 App 的媒体音量？多点几次能恢复；先把问题说清楚，不用落码。」

**根因**（不是系统音量，代码从没碰过 `MPVolumeView`）：
`SleepAudioEngine.switchOn` 里「这层之前播过」的**快捷分支只做了 `schedule + play`，没有 `ensureEngine()`**。
而定时收尾 `finishTimerStop()` 和「全部关掉」都会 `stopEngine()` + `deactivateSession()`。
于是再点一个已加载过的声音，等于把音频排进一台**停着的引擎**：`isPlaying = true`、界面显示在播、零采样输出。

「多点几次能恢复」是因为某一次点到了**没加载过的冷层**，冷层走 `prepareAndStart()`，那里有 `ensureEngine()`；引擎一被拉起，之前排进去的节点也跟着响了。第一次测试「怎么点都没声」是那一轮全是热层。

**改法**：
1. `switchOn` 热层分支先 `ensureEngine()`，起不来就回滚层状态并提示，不再假装在播；
2. `ensureEngine()` 失败时把 `engineRunning` 留成 `false`（以前 `try?` 吞掉、状态留着「已启动」，一次失败就永久哑）；
3. `activateSession()` 改成返回 `Bool`，失败把原因显示出来；
4. `prepareAndStart` / `resume` 都在**成功之后**才置 `isPlaying` / `stoppedByTimer`。

**顺带**：卡内音量滑杆换成自绘迷你版（轨道 3pt、圆点 11pt）——系统 `Slider` 最小档 `.mini` 的圆点对 74pt 高的卡片来说还是偏大。

**待实机验证**：① 定时到点静音后，点任意已播过的声音能立刻出声；② 手动关掉所有层后再点开也能出声；③ 卡内音量圆点手感合适、能拖动。

### 出包记录（v2.4.106 / 284）· 助眠：自定义定时 / 自定义组合 / 卡片式音量 / 噪声修复

| 项 | 值 |
|---|---|
| CI | **r242**（`cca5be5`）✅ |
| 产物 | `JZ-Music-v2.4.106-cca5be5-r242-ios-unsigned.ipa` · 3,749,081 B · sha256 `a5e38277…c9c17530` |
| 主二进制 | 14,117,032 B / `6d90cada6f4cd921` → 出包闸通过 |
| 包内版本 | 2.4.106 / 284；包内 **0 个音频文件** |
| 包内证据 | `SleepPresetStore` / `SleepLibrary` / `moodist.mvze.net` / `fileExtension` 四串都在 |

**主人话（11-25 03:0x）**：「自定义定时没有，加上；自定义搭配组合没有，加上（用户自定义命名并自动加进组合）；每个声音单独的音量配置没有，加上，参考图片重新调 UI；连带着噪声打不开一起修，出包。」

**改了什么**：
1. **噪声打不开**——根因是扩展名：Moodist 84 条里只有噪声那 3 条是 `.wav`，我把落盘名写死成 `<id>.mp3`，RIFF 内容顶着 mp3 后缀，`AVAudioFile` 用 MP3 解析器读 → 抛 `dta?`（1685348671）。改成按源路径的扩展名存取。
2. **报错常显**——`lastError` 只能点掉，现在 4 秒自动消失。
3. **自定义定时**——四档之外加「自定义…」，1–720 分钟，到点仍 30 秒淡出。
4. **自定义组合**——组合条末尾一张虚线卡「存下当前混音」，弹框命名即存（同名覆盖），排在内置组合后面，长按可删；`UserDefaults` 持久化。
5. **卡片式 + 卡内音量**——4 列圆钮换成 2 列横向卡片：左图标块（点了开关）+ 名字 + 卡内滑杆，音量不用再长按。

**CI 插曲（重要）**：r239/r240/r241 三连「失败」其实都不是编译错误——`logic-tests` job 的 `timeout-minutes: 10` 在 macOS 排队 + 冷编译下超时，job 被判 `cancelled`、打包被 `skipped`，而 **cancelled 不触发 `failure()`，所以群里一张卡都没有**。已把上限放宽到 35 分钟，r242 一次过。

**待实机验证**：① 噪声分类点得开；② 卡里拖滑杆能单独调音量；③ 定时「自定义…」能起；④ 存一条组合后杀掉 App 再进来还在。

### 出包记录（v2.4.103 / 281）· 助眠模式 v2（Moodist 声音 + URL）

| 项 | 值 |
|---|---|
| CI | **r238**（`3eed49e`）✅ · r237（`fc989c3`）失败，见下 |
| 产物 | `JZ-Music-v2.4.103-3eed49e-r238-ios-unsigned.ipa` · **3,703,854 B** · sha256 `5a6f4e25…3d7512f` |
| 主二进制 | 13,902,312 B / `f58b6416f9c983f5` → 出包闸通过 |
| 包内版本 | 2.4.103 / 281 |
| 包内证据 | `SleepLibrary` / `SleepAudioEngine` / `moodist.mvze.net` 三串都在；**包内 0 个音频文件** |

**结论：包体回到 3.5 MB。** 84 条声音一条都没打进包，全部按 URL 取。

**主人话（11-25）**：「完全采用 Moodist，每一个声音都是一个 url，可以把这些所有声音内置；UI 参考 moodist.mvze.net 重新设计；点助眠模块出来的是新页面而不是全屏覆盖；独立声音和搭配组合都要放进去；顺便修侧边栏太靠顶。」

**落码**：
- `SleepCatalog`：84 条（8 分类）+ 6 套内置组合，中文名全部翻译；`SleepSound.baseURL` 一个常量换自建 CDN。
- `SleepLibrary`：两层存储——播放缓存（`Caches`，200 MB LRU，点一下就能响）/ 用户下载（`Application Support`，永不自动清理，排除 iCloud 备份）。播放优先级 **用户下载 > 播放缓存 > 网络**，下过之后完全不发请求。
- `SleepAudioEngine`：AVAudioEngine 多轨、双 `AVAudioFile` 交替排队做无缝循环、每层独立音量、定时 15/30/60/90 到点 30 秒淡出并保留层记忆。
- `SleepView`：分类横滑 + 4 列图标网格 + 底部正在播放条；下载角标、长按调音量/下载；**push 进导航栈**（底部五格栏还在）。
- 侧边栏：`ignoresSafeArea` 从整块面板挪到只作用于背景，内容回到安全区。

**r237 失败原因**（已修）：中间版 `SleepCache.swift` 里 `guard let url = sound.url` 之后又写了 `let url = try await task.value`，`invalid redeclaration of 'url'`。该文件已被 `SleepLibrary.swift` 取代。

**待实机验证**：① 点圆钮**不闪退**且出声（这是上一版栽的地方）；② 侧边栏标题在状态栏下面；③ 长按某条声音 → 下载 → 飞行模式下仍能播。

### 出包记录（v2.4.102 / 280）· 助眠模式

| 项 | 值 |
|---|---|
| CI | **r236**（`d41188b`）✅（首次 r235 `1ca85e1` 也编译通过，但包 32 MB 被飞书拒收，见下） |
| 产物 | `JZ-Music-v2.4.102-d41188b-r236-ios-unsigned.ipa` · 26,811,104 B · sha256 `fae05dbe…cb36d3aa` |
| 主二进制 | 13,667,880 B / `132902b0eeea31ff` → 出包闸通过（与全部历史包不同） |
| 包内版本 | 2.4.102 / 280（app + widget 均核对） |
| 素材 | `SleepLoops/` 8 条 m4a（fire/lake/sea/stream/rain/wind/plants/forest）· 22.63 MB |
| 群消息 | 00:13:30 包 |

**主人话**：加一个白噪音助眠模块；8 类音源从拆解的那条 10 小时伴眠样片里取；每类做成循环、可任意叠加、每层独立音量；发现页左上角加 ☰，侧边栏里进「助眠模式」。

**素材**：从 10 小时母带按声音类型各挑一段（避开转场、取最贴近该类平均状态的窗口），做 **4 分钟严格无缝环**：80 Hz 四级高通 → 对齐 -20 LUFS → 软拐点限幅（只压最后 4 dB）→ 峰值 -3 dBFS → 取 248 s、尾巴 8 s 等功率叠进开头。实测接缝跳变 0.12–2.54×（相邻样本差的中位数），无咔。

**落码**：`SleepAudioEngine`（AVAudioEngine 八轨、双 `AVAudioFile` 交替排队做样本级无缝循环、30 Hz 包络淡变、定时 15/30/60/90 到点 30 秒淡出、中断/拔耳机、叠加时 1/√n 恒定响度）；`SleepCatalog`；`SleepView`（圆钮网格 + 底部条 + 长按调音量）；`DiscoverSidebar`（☰ + 抽屉）；`AppRouter` 两个 flag；`RootTabView` 挂全屏 + 进助眠先暂停歌曲；`NowPlayingCenter` 在助眠占会话时让路。

**踩到的坑（值得记）**：5 分钟素材打出来 IPA 32 MB，**飞书文件消息上限 30 MB**（实测 20 MB 通过、32 MB 回 `234006`），而 `lark.py` 把上传异常 `except` 掉、回退 webhook、照旧 `print("OK")` exit 0 —— CI 全绿、群里什么都没有。修了两处：素材缩到 4 分钟（22.63 MB，整包 25.6 MB）；`lark.py` 超 30 MB 直接判错，「带文件但没送达」一律 exit 2。

**待实机验证**：① 发现页左上角 ☰ → 侧边栏 → 助眠模式进得去；② 点两层以上同时响，且单层长按能调音量；③ **连续放 4 分钟以上听接缝**（跨过循环点不应有咔）。

### 出包记录（v2.4.101 / 279）

| 项 | 值 |
|---|---|
| CI | **r234**（`7afcd27`）✅ |
| 产物 | `JZ-Music-v2.4.101-7afcd27-r234-ios-unsigned.ipa` · 3,533,491 B · sha256 `fbd3e3ac…dac2159d` |
| 主二进制 | 13,198,160 B / `829839a9d86b9d6e` → 出包闸通过（与全部历史包不同） |
| 包内版本 | 2.4.101 / 279（app + widget 均核对） |
| 群消息 | 15:59:03 包 |

**主人话**：15:47 截屏——页头朱红主键只剩「▶ …」，按钮文案被省略；要按钮文字全部显示，按钮前面的歌单文案可以省略。

**根因**：`PlayAllButtons` 没有定宽约束。页头是「标题/副行 + Spacer + 一对键」的 HStack，副行（`meta`）还没有 `lineLimit`，会折成两行先吃宽度；按钮被压缩后 `lineLimit(1)` 就画成省略号——所以「播放全部」变「▶ …」，而更短的「随机」还有地方放。

**改法**：整对键 `fixedSize(horizontal:)` + `layoutPriority(1)`（任何情况下不压缩，文字完整显示）；五个页头的副行加 `lineLimit(1)`——要截断就截断标题/副行（老板允许省略），不截按钮；`SectionHeader` 右侧动作（换一批 / 全部）和「定位」键同样加定宽。

**待实机验证**：① 导入歌单页头主键完整显示「播放全部」；② 榜单 / 每日新歌 / 歌单详情 / 歌手页同样完整；③ 歌单名很长时代替被截断的是标题与副行，按钮仍然完整。

### 出包记录（v2.4.100 / 278）

| 项 | 值 |
|---|---|
| CI | **r233**（`a864d71`）✅ |
| 产物 | `JZ-Music-v2.4.100-a864d71-r233-ios-unsigned.ipa` · 3,529,997 B · sha256 `86d2b930…c6447f5b` |
| 主二进制 | 13,165,848 B → 出包闸通过（与全部历史包不同，尤其不同于 v2.4.99 的 `5bedd592…`）；包内含 `ShuffleStart` 与新无障碍文案 |
| 包内版本 | 2.4.100 / 278（app + widget 均核对） |
| 群消息 | 15:43:53 包 + 说明卡 |

**主人话**：上一版的页头「随机」是完美的——点一下从列表里随机挑一首，连点多次每次重挑；现在七个页面全都变成"放第一首"，再点又回到当前那首，而且每次还弹播放页。随机键不必弹播放页。

**根因**：`replaceQueue(_, shuffle: true)` 只做 `mode = .shuffle`，起播下标永远是默认的 `0`。① 每页都从第一首开始放；② 再点一次目标仍是第 0 首、而它正在播 → `shouldReuseCurrentSong` 命中 → `adoptQueue` 直接返回（不换歌、不重播），看起来就是"又回到当前这首"。这个入口从 11-16 P1 起就是这样，v2.4.99 把它铺到五个新页面才集体暴露。

**改法**：新增纯函数 `ShuffleStart.index(ids:currentID:randomIn:)`——等概率抽候选，按 **id** 排除正在播的那首（导入歌单里同一首重复出现也排除；只有一首/整份同 id 才退回它）；`replaceQueue` 在 shuffle 时先抽签再起播（`startAt` 改可选，调用方仍可显式指定）；七个页面点「随机」不再弹播放页（停在列表看底部悬浮条），「播放全部」不变；Siri「从收藏里随机起播」记录的是真正抽到的那首。

**断言**：官方 SelfTest 新增 7 条（排除当前 / 候选铺满 / 连点必换 / 只有一首 / 重复 id / 空列表）；本轮迷你断言 `tools/dev/r233_mini_assertions.swift` 11 条全绿。

**待实机验证**：① 任意歌单首页点「随机」→ 起来的是列表里**任意**一首（多试几次，不该总是第一首），且**不弹播放页**、底部悬浮条立刻变；② 连点三次「随机」→ 三次都是不同的歌（不会停在当前这首）；③ 点「随机」后再按播放页「下一首」→ 继续随机，按「上一首」→ 回到刚才随机到的那首。

### 出包记录（v2.4.99 / 277）

| 项 | 值 |
|---|---|
| CI | **r232**（`18e678c`）✅ |
| 产物 | `JZ-Music-v2.4.99-18e678c-r232-ios-unsigned.ipa` · 3,531,222 B |
| 主二进制 | 13,186,800 B / `5bedd592de2d8f5f` → 出包闸通过；包内含 `PlayAllButtons` |
| 包内版本 | 2.4.99 / 277（已核对） |
| 群消息 | 15:24:04 包 + 说明卡 |

**主人话**：只有「我的收藏」和「下载页」有随机按钮，导入的歌单首页没有，类似的首页全都加上。

**改法**：抽 `PlayAllButtons`（朱红主键「播放全部」+ 描边「随机」，同尺寸、一起禁用），替换五个页头里那段一模一样的单按钮：导入歌单 / 我的歌单详情 / 歌单详情 / 榜单 / 每日新歌 / 歌手页。随机走 `player.replaceQueue(_, shuffle: true)`，与收藏、下载页同口径。

**待实机验证**：任意歌单首页出现「播放全部 + 随机」；点随机 → 打乱开播、模式显示随机。

### 出包记录（v2.4.98 / 276）

| 项 | 值 |
|---|---|
| CI | **r231**（`deaf109`）✅ |
| 产物 | `JZ-Music-v2.4.98-deaf109-r231-ios-unsigned.ipa` · 3,542,022 B |
| 主二进制 | 13,264,704 B / `55bae0838ee0c98b` → 出包闸通过 |
| 包内版本 | 2.4.98 / 276（已核对） |
| 群消息 | 15:09:57 包 + 说明卡 |

**主人话**：随机播放 A→B，按上一首却切到 C；要的是回到 A。

**根因**：随机模式的 `previousIndex` 直接复用 `nextIndex`（同一个随机函数），按"上一首"等于又随机了一首。

**改法**：`ShuffleHistory`（纯逻辑 + 断言）—— 前进时记下"从哪首来的"并清空前进路线；上一首从记录里取、同时把当前塞进前进路线；返回后再按下一首优先走回原路，走空才重新随机。换队列 / 换模式清空。

**待实机验证**：A→B 后上一首回 A；再下一首回 B；连续回退沿原路；退到底给提示。

### 出包记录（v2.4.97 / 275）

| 项 | 值 |
|---|---|
| CI | **r230**（`c976dc2`）✅（r229 自测失败：我写的幂等断言不成立，已改） |
| 产物 | `JZ-Music-v2.4.97-c976dc2-r230-ios-unsigned.ipa` · 3,539,758 B |
| 主二进制 | 13,261,296 B / `2b5a9c5bac0664db` → 出包闸通过 |
| 包内版本 | 2.4.97 / 275（已核对） |
| 群消息 | 14:58:21 包 + 说明卡 |

**主人话**：下载页新歌显示在最上面，实际却在最下面 —— 列表循环时"下一首"倒着放上一首。

**根因**：显示层用 `DownloadItem.newestFirst`（新→老），播放队列却取自 `DownloadManager.completedSongs`（落库顺序，老→新），两边顺序相反。

**改法**：`scopeSongs` 直接用展示顺序（同一份 completed + `DownloadArtistFilter.filter` + `newestFirst`），「播放全部」与点单曲共用；队列取全部已下载（不受首屏分页影响）。`completedSongs` 加警告注释（只用于存在性判断）。

**断言**：新下载排最上面 / 同一秒后入先显示 / 已排好的再排不变。

**待实机验证**：播最上面那首 → 下一首是它下面那首（不再倒着放）。

### 出包记录（v2.4.96 / 274）

| 项 | 值 |
|---|---|
| CI | **r228**（`3770246`）✅ |
| 产物 | `JZ-Music-v2.4.96-3770246-r228-ios-unsigned.ipa` · 3,539,174 B |
| 主二进制 | 13,260,984 B / `05d68291da1f9a02` → 出包闸通过；包内可查到 `PreferPreciseDurationAndTiming` |
| 包内版本 | 2.4.96 / 274（已核对） |
| 群消息 | 14:41:38 包 + 说明卡 |

**实测（14:35 录屏，音频对齐）**：拖到 4:00 后屏幕 4:01、音频 3:27（差 35 秒）；但回读 `currentTime` 报的是 4:00 —— **时钟与声音错开，回读发现不了**，所以上一包的"回读重跳"无效。

**根因**：本地文件用 `AVPlayerItem(url:)` 建播放项，AVFoundation 默认**不读** FLAC 自带的 SEEKTABLE，按"字节 × 平均码率"估算位置；该文件尾段码率偏离均值，估偏 35 秒。VLC 走 libFLAC 的索引，所以一直准。

**改法**：`makeItem(url:)` 对本地文件用 `AVURLAsset(url:options:[AVURLAssetPreferPreciseDurationAndTimingKey: true])`（系统提供的"精确时长/索引"开关），远程流不加。

**待实机验证**：同一个 4:00 连拖三次应听到同一句。

### 出包记录（v2.4.95 / 273）

| 项 | 值 |
|---|---|
| CI | **r227**（`5735248`）✅ |
| 产物 | `JZ-Music-v2.4.95-5735248-r227-ios-unsigned.ipa` |
| 主二进制 | 13,260,664 B / `7f432784fec07d98`（v2.4.94 是 13,256,784 B）→ 出包闸通过 |
| 包内版本 | 2.4.95 / 273（已核对） |
| 群消息 | 14:26:17 包 + 说明卡 |

**老板实测**（v2.4.94 录屏，音频对齐量出来的）：同一个 4:00 连拖三次 → 3:29 / **2:06（准）** / 3:57；VLC 每次都对。

**原因**：松手时读的是界面状态里的 `dragSeconds`（异步刷新），拿到的是拖动**前段**的旧值 —— 第一次从 3:26 拖到 4:01，落点停在 3:29（手指早 6 秒的位置）。

**改法**：
1. `onEnded` 用 `value.location.x` 当场换算秒数，不读界面状态；
2. `issueSeek` 跳完回读 `currentTime()`，偏差 >0.4 秒重跳（`SeekVerify`，最多 2 次，带断言）；
3. item 未就绪先等就绪再发 seek。

**待实机验证**：同一个 4:00 连拖三次应听到同一句；2:06 仍准；4:12 正常结束。

### 出包记录（v2.4.94 / 272）

| 项 | 值 |
|---|---|
| CI | **r226**（`4d3bcc6`）✅ |
| 产物 | `JZ-Music-v2.4.94-4d3bcc6-r226-ios-unsigned.ipa` · **3,535,943 B** |
| 主二进制 | 13,256,784 B / `a78caaa6acb04e8d`（v2.4.93 是 13,240,240 B）→ 出包闸通过 |
| 包内版本 | 2.4.94 / 272（已核对） |
| 群消息 | 13:57:41 包 + 说明卡 |

**主人话**：时长和音频对不上；同一时刻 VLC 放的是结尾、我们还在高潮。

**实测证据**（两段录屏音频与真实文件对齐，相似度 0.98）：
- VLC 屏幕 4:01 → 音频 4:01（241.5s）
- JZ 屏幕 4:01 → 音频 3:27（207.2s）；30s→3:49；44s→4:03；**恒定差 33.8 秒** → 4:12 的歌到 4:46 才结束
- 两段 0:01 处完全一致 → 同一个文件

**根因**：拖动时条按「当时的总长」显示（0.821 × 293 = 4:01），松手时 seek 按「换过的总长」再乘一次（0.821 × 252 = 3:27）—— 同一根手指被两把尺子算了两遍，差值 = 0.821 × 41 ≈ 33.7 秒，与实测 33.8 秒吻合。

**改法**：拖动当场换算成**绝对秒数** `dragSeconds`，显示与跳转共用；松手直接 `seek(toSeconds:)`；seek 完成回读真实位置，偏差 >2 秒即以播放器为准。

**待实机验证**：① 拖到中间落 2:06；② 拖到 4:01 是尾声；③ 4:12 正常结束切歌。

### 出包记录（v2.4.93 / 271）

| 项 | 值 |
|---|---|
| CI | **r225**（`494ee29`）✅ |
| 产物 | `JZ-Music-v2.4.93-494ee29-r225-ios-unsigned.ipa` · **3,534,200 B** |
| 主二进制 | 13,240,240 B / `ee01e31800f2e16c`（v2.4.92 是 13,328,912 B）→ 出包闸通过 |
| 包内版本 | 2.4.93 / 271（已核对）· 插件已嵌入 |
| 群消息 | 13:32:32 包 + 说明卡 |

**主人话**：正确时长是 4:12 不是 4:47；一拖进度条时长就变，VLC 放多少次都对，问题一定在我们。

**真文件体检**（老板给的《不凡2024》）：48 kHz / 24 bit / 块 4096；STREAMINFO `total_samples=12,102,400` → **252.133 s = 4:12**；本机全解码数样本 **252.133 s，误差 0.000**；尾部无 ID3v1/APE；内嵌歌词 `[length:04:12]`。→ **文件头是对的，4:47 是我们造的。**

**改法（只做减法 + 锁死）**：
1. `duration` 起播时按文件头定一次即冻结（`durationLocked`），seek 也不改；
2. `TrackEndRules`：位置到达文件头长度即判播完（不是砍尾巴，文件里只有这些音频）；
3. 删除 `DurationTruth` 整套（解码/可跳区间/播完兜底/缓存/拖动闸门/那行小字）及对应断言；
4. 启动时清理遗留后台文件 `DurationTruth.json`、`DurationBackup/`。

**本机验证**（真文件，总长按 4:12）：0/25/50/75/99% 五个落点，两种 seek 方式取到的音频字节完全一致、五段互不相同 → 文件支持精确 seek，落点 = 比例 × 4:12 成立。

**待实机验证**：① 拖到条中间落在 2:06；② 拖完总长仍是 4:12；③ 播到 4:12 正常结束切歌。

### 出包记录（v2.4.92 / 270）

| 项 | 值 |
|---|---|
| CI | **r224**（`0531c61`）✅（r223 编译失败：`store(url:seconds:source:confirmed:)` 少传 `source`，已修） |
| 产物 | `JZ-Music-v2.4.92-0531c61-r224-ios-unsigned.ipa` · **3,557,298 B** · sha256 见 releases/ |
| 主二进制 | 13,328,912 B / `2c744122215858a2`（v2.4.91 是 13,236,800 B）→ 出包闸通过 |
| 包内版本 | 2.4.92 / 270（已核对）· 包内含 `DurationTruthStore` / `TrueDuration` / `DurationTruth.json` |
| 群消息 | 03:36:15 包 + 说明卡 |

**主人话**：《不凡2024》条上 4:12，实际放到 4:47 才结束，拖动还是不对 —— 只给问题，不落码。

**根因**：v2.4.91 把总长换成 `AVPlayerItem.duration`，但那是**容器声明的值**（4:12），不是音频真长（4:47）。同一个播放器自己的两个数差 35 秒 —— 上一包只是把"假来源"从我们自己的库换成了播放器的声明值。

**改法（三条证据 + 缓存 + 拖动闸门）**：
1. 真值来源按**证据强度**排序：3 播到真结尾时播放头的位置 > 2 播放器可跳区间末位 > 1 解码到 EOF > 0 声明值；**弱证据不许覆盖强证据**（`durationSourceRank`）。
2. `DurationTruthStore`：键 = 路径 + 大小 + 修改时间，一个文件只量一次，文件一变自动重测；已确认的直接用，零成本。
3. 拖动：未确认真长的歌，拖动前最多等 1.2 秒拿实测值再算落点（`measuredWithin`）。
4. 播放页在声明与实测差 >1 秒时显示一行小字「时长以音频为准 4:12 → 4:47」。

**待实机验证**：①《不凡2024》显示 4:47 且出现那行小字；②拖到条中间落在歌的正中间；③条到 100% 时歌正好结束。

### 出包记录（v2.4.91 / 269）

| 项 | 值 |
|---|---|
| CI | **run 3**（`6ffe6db`）✅ |
| 产物 | `JZ-Music-v2.4.91-6ffe6db-r3-ios-unsigned.ipa` · **3,532,365 B** · sha256 `3df4f9a7580ac192…` |
| 主二进制 | 13,236,800 B / `a6a20e8577a12ba1`（v2.4.90 是 13,351,520 B / `394edf38…`）→ 出包闸通过，不是空包 |
| 包内版本 | 2.4.91 / 269（已核对）· 插件 JZWidgets 已嵌入 |
| 群消息 | 02:47:27 包 + 说明卡 |

**主人话**：进度条拖到哪就该从哪放 —— 这是最基础的功能，系统播放器准，JZ 不准。

**根因**：进度条的分子（已播时间）问的是播放器，分母（总长）却是 `max(接口元数据, 自己标定的 measuredDuration)`，而且"只许变大、不许被播放器真值改小" —— 两把尺子。拖动落点 = 比例 × 这个数，分母一歪，拖到哪儿都偏；文件比这个数长时条提前 100%、剩余钉在 -0:00、歌还在唱（录屏 62–75s、174–184s 两段为证）。

**改法**：总长只由 `item.duration` 写入（`adoptDuration` 可增可减），起播瞬间用接口时长占位；拖动落点 = 比例 × 总长（`SeekTargetRules`，删掉 0.5 秒尾巴）。

**删除**（净 −726 行）：`DurationCalibration` / `FlacDurationHeader` / `DurationRepairRules` / `DownloadItem.measuredDuration` / `adoptMeasuredDuration` / `detectDurationOverrun` / `measureCurrentTrackInBackground` / 全库校准与还原修头 / 下载页两个按钮与进度条 / 相关自检断言。

**CI**：打包任务 `timeout-minutes` 30 → 90（GitHub 把排队时间也算进去，13:18 那次"失败且无日志"是它自己杀的）。

**通知**：`lark.py` 加 `clean_text`，修掉"截断日志带孤立代理字符 → json 编码抛错 → 失败卡片静默丢失"。

**待实机验证**：① 拖到中间，条上时间 = 歌里位置（同曲用系统播放器对）；② 条到 100% 时歌正好结束；③ 拖到最右端直接到结尾。

### 出包记录（v2.4.90 / 268）

| 项 | 值 |
|---|---|
| CI | **r216**（`520e5f2`）✅（r213/r214/r215 三次失败：`currentPlayingSongID` 是**存储属性**却写进了 `extension`，已修） |
| 产物 | `JZ-Music-v2.4.90-520e5f2-r216-ios-unsigned.ipa` · **3,568,064 B** · sha256 `de95a977…` |
| 主二进制 | 13,351,520 B · sha256 `394edf38…`（v2.4.89 是 `6ecf592a…` / 13,255,840 B → **不是空包**） |
| 包内版本 | 2.4.90 / 268（app + JZWidgets）✅ |
| 包内证据 | `DurationCalibration` / `FlacDurationHeader` / `DurationRepairRules` / `measuredDuration` 四个符号都在包里 |
| 分发 | 飞书群 22:36:10 收到包（CI 自动发） |
| 顺带 | CI 的失败卡片现在会**直接带 `xcodebuild` 的 error 行**（本机 Windows 看不到 runner 日志，v2.4.90 连挂两次就是这么瞎的） |

---

## iOS v2.4.90（268）· 2026-11-23（真实时长：672 首全量实测 + 修 FLAC 头，拖动才准）

老板 2026-11-23 的口径（在 v2.4.89 之后重新对齐）：
**「拖拽进度条的目的是让歌曲跳到那个点继续放，不是超过进度条就切歌。核心原则是准，跟用歌词快进快退一样。
所有歌都要真实准确的数字，以后新歌也要。量完能不能把文件头也修好？」**

所以 **v2.4.89 的两条都撤回**：不"越界即判播完"、不"拖到最右端留 0.5 秒"。
真正要修的是**总长本身不准**（《半岛铁盒》元数据与容器都写 5:19，解码出来 ≥5:32）。

| 块 | 做法 |
|---|---|
| 量准 | `DurationCalibration.measureTrueDuration`：**解码到 EOF 数帧**（`AVAudioFile` 的 `length` 也是读头，跟着错）；只读，不改文件 |
| 落库 | `DownloadItem.measuredDuration`（不动 `song.duration`——那是"同一条录音"身份闸 ±4 秒用的） |
| 显示统一 | 列表行时长、播放页总长、剩余时间、拖动落点全部用实测值；`resetProgress` 起播总长 = `max(元数据, 实测)` |
| 入口 | **检查文件对齐 → 自动接着校准时长**（老板指定）。对齐只读元数据（秒级），校准要解码整首（672 首约十几到几十分钟），各自独立进度条、可中途停止 |
| 修文件头 | **只修 FLAC**（老板定）：只改 STREAMINFO 里 36 bit 的 `total_samples`，即**那 5 个字节**；音频帧、元数据块头一个字节都不碰（块头 CRC-8 只覆盖块头，所以依然有效）。新增 `FlacDurationHeader`（纯字节逻辑，CI 断言） |
| 备份/回滚 | 写前只备份**被改的那 34 字节 + 偏移**（672 首全库 <1MB，整文件备份是 24GB），写后**回读校验**，不一致自动写回原值；⋯ 菜单新增「还原时长修复」一键回滚 |
| 新歌 | 下载/导入完成后随批量校准；**起播时**若还没量过，后台立刻量（不阻塞起播），量完差 >1 秒就当场把条改对 |
| 播到真结尾 | 真 EOF 时把 `currentTime` 记成真实长度并修头——这一条兜住"解码器也停在短头"的那一类文件 |
| 越界（残余情况） | 只把条按当前进度撑开 + 记一条「总长偏短」诊断、触发后台量长；**绝不切歌、绝不砍尾巴** |

验证：mini `tools/dev/r_flac_header_mini_assertions.swift` **19/19**（合成 FLAC 头的解析/改值/高 4 位保留/
边界/文案）+ `r_duration_overrun_mini_assertions.swift` **15/15**；同批进 `ios/SelfTest/main.swift`；
三道静态闸 + `swiftc -parse` + 全量 selftest 编译 `BUILD_EXIT=0`。

待实机验证：①点「检查文件对齐」→ 自动进入「正在校准时长」，跑完弹报告（实测成功 / 修了文件头 各多少首）；
②《半岛铁盒》列表时长与播放页总长**都变成 5:32**，拖到 50%/90% 落点准（≤1 秒）；③播到 5:32 真结尾才切歌；
④点「还原时长修复」→ 那几首退回 5:19（文件头改回去了）。

**已知边界（说清楚，不糊）**：如果某个 FLAC 的**头写短了、而且解码器也停在那个短值**，
批量校准会量成"和头一样"从而判成不用修；这类文件在**完整听一次**之后（真 EOF 那条路）会自动
记下真实长度并修头。其余文件批处理一次到位。

---
### 出包记录（v2.4.89 / 267）

| 项 | 值 |
|---|---|
| CI | **r212**（`9613836`）✅ 一次过（含全量 SelfTest） |
| 产物 | `JZ-Music-v2.4.89-9613836-r212-ios-unsigned.ipa` · **3,537,601 B** · sha256 `dc121e0e…` |
| 主二进制 | 13,255,840 B · sha256 `6ecf592a…`（v2.4.88 是 `da85aabd…` / 13,236,632 B → **不是空包**） |
| 包内版本 | 2.4.89 / 267（app + JZWidgets）✅ |
| 包内证据 | `TrackDurationRules` / `detectDurationOverrun` / `adoptMeasuredDuration` / `measuredDuration` 四个符号都在包里 |
| 分发 | 飞书群 21:40:52 收到包（CI 自动发） |

---

## iOS v2.4.89（267）· 2026-11-23（拖动进度条后"唱完了还在唱"：坏头 FLAC 的总长比音频短）

老板 21:18 录屏（装 v2.4.88）：下载页播《半岛铁盒》，拖动进度条之后时间条和音频对不上，
"明明都唱完了还在唱"。

逐帧量出来的证据（每秒取样，播放页）：

| 录屏 | 已播 | 剩余 |
|---|---|---|
| 2s | 0:01 | -5:18（起播总长就是 5:19） |
| 3s / 4s / 5s | 3:18 / 4:39 / 4:57 | 拖到 62% / 87% / 93%——**百分比与手指位置一致，拖动没算错** |
| 24s | 5:19 | **-0:00（条到头）** |
| 26s → 37s | 5:21 → 5:32 | -0:00，**音轨实测这段一直有声音，没有静音** |
| 37.5s | — | 真 EOF 才切到《美人鱼》 |

下载列表里这首歌自己写的就是 `本地 · 无损 FLAC · 05:19`，所以不是元数据 vs 容器打架：
**是容器声明 5:19、实际能解出 ≥5:32**（坏头 FLAC，多出约 13 秒）。

| 根因 | 说明 |
|---|---|
| 越界后没有出路 | `installTimeObserver` 里的兜底是「每 0.5 秒把 `duration` 抬 0.5 秒」。注释原文就是「老板 r66：明明进度完了还在唱」——**r66 那次的修法正是这次症状的来源**：它只让数字继续涨，进度条永远 100%、剩余永远 -0:00，歌要硬唱完那 13 秒 |
| 总长只信声明 | 本地文件明明能记下"真实播到过哪"，却每次都从元数据重新开始，于是每次都错 |

修法（老板 2026-11-23 拍板 A 案）：

| 改动 | 内容 |
|---|---|
| 越界即判播完 | 连续两拍 `currentTime > duration + 2s` → 认定这一首播完，走 `handleTrackFinished()`（该切就切），并记一行诊断「越界播完 · 歌名 · 声明 Ns / 实测 Ms」 |
| 记住实测长度 | 量到的长度写进 `DownloadItem.measuredDuration`（**不动 `song.duration`**，那个字段参与"同一条录音"身份闸 ±4s，改了会牵连去重/换源） |
| 第二次起播就准 | `resetProgress` 起播总长 = `max(元数据, 实测)`；并且这一首之后不信 `item.duration` 的短值（`trustsMeasuredDuration`） |
| 拖到最右端 | ≥99.5% 不 seek 到总长本身（AVPlayer 会 clamp 到末尾），留最后 0.5 秒让它自然收尾 |
| 纯规则 | 四条口径抽成 `TrackDurationRules`（`PlaybackRules.swift`）：起播总长 / 越界判定 / 实测长度 / 拖动目标 |

验证：mini `tools/dev/r_duration_overrun_mini_assertions.swift` **15/15**；同批进 `ios/SelfTest/main.swift`；
三道静态闸 + `swiftc -parse` 通过；全量 selftest 编译 `BUILD_EXIT=0`。

待实机验证：①《半岛铁盒》播到 5:19 之后**约 2 秒内自动切下一首**，不再"条到头还在唱"；
②再放一次同一首，进度条总长应变成 ~5:32（第二次起播就准）；③拖到最右端不会卡在 100%；
④普通歌（总长本来就对）不受影响，不会被提前砍尾巴。

---
### 出包记录（v2.4.88 / 266）

| 项 | 值 |
|---|---|
| CI | **r211**（`2a595f0`）✅ 一次过 |
| 产物 | `JZ-Music-v2.4.88-2a595f0-r211-ios-unsigned.ipa` · **3,532,572 B** · sha256 `a3570734…` |
| 主二进制 | 13,236,632 B · sha256 `da85aabd…`（v2.4.87 是 `1def271a…` / 13,247,232 B → **不是空包**） |
| 包内版本 | 2.4.88 / 266（app + JZWidgets）✅ |
| 包内证据 | 含本次新增字面量「不在下载里」；`ListLocate.pair` 符号在包里 |
| 分发 | 飞书群 21:12:35 收到包（CI 自动发） |

---

## iOS v2.4.88（266）· 2026-11-23（「定位到正在播放」在下载页滚不过去）

老板 20:57 录屏（装 v2.4.87）：点「定位」之后筛选确实切回「全部」了，**但列表没滚到正在播放那首**；
筛着同歌手时也一样没反应。两个根因都在同一个按钮里：

| # | 根因 | 证据 |
|---|---|---|
| ① | `locate` 的两个入参**不同源不同序**：`songs: downloads.completedSongs`（全库 + **落库顺序**，老→新）配 `rowIDs: finished.map(\.id)`（**显示顺序**，新→老，且已按歌手筛选）。下标在 `songs` 里算、拿去 `rowIDs` 取行：顺序相反时滚到**镜像行**；筛了歌手后两者长度不同，越界后 `scrollTo` 静默空转 | `ListLocate.index` 只看 `songs`，`NowPlayingLocate.swift:74-77` 用同一个下标取 `rowIDs` |
| ② | 清筛选与"撑行数 + 滚"挤在同一拍：`onChange(of: artistFilter)` 把 `visibleLimit` 打回首帧 8 行，刚撑开的行又没了 → 目标行没被建出来 → 滚不动 | 真机表现正是"切回全部了但没滚过去" |

①还是 **v2.4.73（2026-11-22「下载列表改成新的在最上面」）** 留下的：列表反了序，`completedSongs` 没跟着反。
这一轮加了歌手筛选把它从"滚到别处"恶化成"完全不动"，才被看出来。

| 项 | 改动 |
|---|---|
| 两列同源同序 | 新增纯函数 `ListLocate.pair(_ items:)`：一次产出 `songs` + `rowIDs`，调用点只准用它（写错两列就编译不过） |
| 先切后滚 | 清筛选后 `DispatchQueue.main.async` 再走 reveal + scroll，避开分页被打回首帧 |
| 不乱清筛选 | 当前这首不在下载里时**保持筛选不动**，只提示「《X》不在下载里」 |
| 补上高亮 | 下载页以前**从没挂** `.locatedFlash`（其它 8 个列表页都有），所以滚对了也看不出定到哪；现在标出来闪一下 |
| 顺带一致 | 筛着歌手时点某一首，队列也用筛选后的那份（跟「播放全部」同一口径，不然点一首之后又跳到别人名下） |

验证：mini `tools/dev/r_artist_filter_mini_assertions.swift` **23/23**（新增 5 条定位配对断言：同长 / 顺序原样 /
下标取到同一行 / 反序一起反 / 筛选子集同样对齐）；同批进 `ios/SelfTest/main.swift`；三道静态闸 + `swiftc -parse` 通过。

待实机验证：①不筛选点「定位」→ 滚到正在播放那首并闪一下；②筛着**同歌手**点「定位」→ 原地滚到它，筛选不变；
③筛着**别的歌手**点「定位」→ 切回全部 + 滚到它 + 闪一下；④筛着歌手点某一首 → 之后连着放的都是这位歌手。

---
### 出包记录（v2.4.87 / 265）

| 项 | 值 |
|---|---|
| CI | **r210**（`796fbc7`）✅（logic-tests + 界面卫生 + pbxproj + 爱心闸门 + 出包闸一次过） |
| 产物 | `JZ-Music-v2.4.87-796fbc7-r210-ios-unsigned.ipa` · **3,530,517 B** · sha256 `daeb0cd8…` |
| 主二进制 | 13,247,232 B · sha256 `1def271a…`（v2.4.86 是 `307e6389…` / 12,962,280 B → **不是空包**） |
| 包内版本 | 2.4.87 / 265（app + JZWidgets）✅ |
| 分发 | 飞书群 20:50:28 收到包（CI 自动发） |

---

## iOS v2.4.87（265）· 2026-11-23（下载页按歌手筛选：只做歌手一个维度）

老板：「下载 tab 中有很多重复的内容，比如同歌手、同专辑、同风格等，我现在如果就想听那一个歌手
下载到本地的歌曲……没有筛选统计好的歌单和选项」。**定稿只加歌手一个维度**（专辑/风格这一轮不做）——
歌手名他已经逐首人工校对过（"每一首歌的歌手名称都是对的"），而专辑大量为空、`Song` 模型里根本没有 genre
（`ID3Tags.Fields` 只读 title/artist/album/cover/lyrics）。

| 项 | 内容 |
|---|---|
| 入口 | 下载页头部一条横滑歌手胶囊：`全部 664` + 条数最多的前 12 位 + `全部歌手 ⌄`（可搜歌手名，带"一共多久"） |
| 选中后 | 头部小字变「周杰伦 · 37 首 · 2 小时 41 分 · 486 MB」，分区标题变「周杰伦（37）」，列表原地只剩这位歌手 |
| 播放 | **「播放全部 / 随机」跟着筛选走** —— 筛了歌手就是"把这位歌手下载的歌全放一遍" |
| 与搜索 | 并且关系，可叠加 |
| 定位 | 筛着别的歌手时点「定位到正在播放」，会先把筛选退回「全部」再滚过去（否则又是"点了没反应"） |

口径（纯函数 `DownloadArtistFilter`，钉在 `Services/NameMatch.swift`，CI 断言）：

| 规则 | 取值 | 为什么 |
|---|---|---|
| 归并键 | 只做**空白归一**（全角空格 / 不间断空格 / 零宽 / BOM / 连续空格） | 手改的名字最常见的脏法，不归一会出现"周杰伦"和"周杰伦 "两位 |
| 合唱 | `周杰伦&袁咏琳` 保持**独立一项**，不并进"周杰伦" | 名字是人校对过的，自动拆分会把人工结论改掉 |
| 繁简 | `周杰倫` ≠ `周杰伦` | 同上 |
| 空歌手 | 归「未知歌手」，**不隐藏** | 隐藏等于丢歌 |
| 聚合范围 | 只数 `completed`（在飞 / 失败不进歌手清单） | 否则数字每秒都在跳 |
| 排序 | 条数降序 → `localizedStandardCompare` 升序 | 必须稳定，否则列表来回跳 |

防卡（这个库 664 首）：歌手清单按 `downloads.revision` 由 `DownloadsArtistIndex` **只算一次**；
逐首归并键缓存在 `DownloadsSearchCache.artistKeys`；切筛选手动把 `visibleLimit` 打回 `firstFrame`
（否则从"某歌手"切回"全部"会把上一轮的几百行预算原样套上）；筛选变化时 `picked` / `armed` 跟着收缩。

验证：纯逻辑 18 条断言（`tools/dev/r_artist_filter_mini_assertions.swift`，本机 WSL **18/18**），
同一批进 `ios/SelfTest/main.swift`；`check_ui_hygiene` / `check_pbxproj` / `check_favorite_heart` 三道全绿；
`swiftc -parse` 通过。**真机未验**。

待实机验证：①点几个歌手胶囊，切换是否即时；②筛一位歌手点「播放全部」，放的是不是这位歌手；
③「全部歌手」里搜一个生僻名字；④筛着某人点「定位」，是否自动切回全部再滚过去。

---
### 出包记录（v2.4.86 / 264）

| 项 | 值 |
|---|---|
| CI | **r209**（`c06373e`）✅（含新增的「收藏爱心观测契约」闸门） |
| 产物 | `JZ-Music-v2.4.86-c06373e-r209-ios-unsigned.ipa` · **3,484,091 B** · sha256 `42f0ee2c…` |
| 主二进制 | 12,962,280 B · sha256 `307e6389…`（v2.4.85 是 `8b5d316a…` → **不是空包**） |
| 包内版本 | 2.4.86 / 264（app + JZWidgets）✅ |
| 分发 | 飞书群 02:01:58 收到包（CI 这次一次就送到了） |

---

## iOS v2.4.86（264）· 2026-11-23 02:04（爱心点了不变红：视图丢了对收藏的订阅）

老板录屏（01:45，v2.4.85）：热门音乐 → 查看全部 → 点爱心，**收藏真的加上了/取消了**（我的收藏里能看到），
可那一行的爱心只是抖一下、始终不变红（也不变空心）。

**真因不是收藏逻辑，是视图丢了对 `favorites` 的订阅。**
`@Observable` 的订阅粒度是「这次 body 求值里读过哪些属性」；`LibraryStore.isFavorite` 为了性能挂了一张
**非观察**的判定缓存，命中时一个属性都不读就直接 `return` → 那一行从此不再重画。收藏页因为直接读
`favorites`，所以从来没坏过（这也是为什么"实际效果对、图标不对"）。

| 项 | 之前 | 现在 |
|---|---|---|
| 判定函数 | 命中缓存直接 return（零可观察读取） | 先把 `favorites.count` 当参数交给 `FavoriteObservation.cached` —— **读取是结构性的**，不靠注释提醒，也不会被优化掉 |
| 受影响的行 | 榜单查看全部 / 搜索 / 歌手页 / 歌单详情 / 最新单曲 / 我的歌单（全部只靠 `isFavorite`） | 同上，一行代码全修好；迷你条与播放页的爱心同源受益 |
| 闸门 | 无 | `tools/ios/check_favorite_heart.py` 进 CI：`isFavorite` 必须真读 `favorites`、6 个挂爱心的列表页必须接在 `library.isFavorite` 上、不许把收藏状态塞进 `@State`（旧写法下这条闸门**实测会红**） |

证据链（不靠"看着像"）：

1. 复现探针（WSL 里真跑 `Observation`）：旧写法 `withObservationTracking` 的回调**触发 0 次**，新写法触发 1 次 —— 数据变了、界面收不到通知，正是老板看到的样子；
2. `ios/SelfTest` 新增 5 条断言（旧写法必须 0 次、新写法必须 >0、判定器三种边界）；
3. mini `tools/dev/r209_mini_assertions.swift` **8/8 全绿**（含"冷缓存能通知"的对照，解释为什么只有"已经渲染过的行"会坏）；
4. 界面卫生、pbxproj、爱心闸门三条本机检查全过。

待实机验证：①热门音乐→查看全部，点几首爱心 → **立刻**变红；②再点一下 → 立刻变空心；③顺手在搜索结果、歌手页、歌单详情、最新单曲、我的歌单各点一次，同样即时。

---
### 出包记录（v2.4.85 / 263）

| 项 | 值 |
|---|---|
| CI | **r208**（`60c57bc`）✅ |
| 产物 | `JZ-Music-v2.4.85-60c57bc-r208-ios-unsigned.ipa` · **3,486,092 B** · sha256 `bf04ed15…` |
| 主二进制 | 12,962,280 B · sha256 `8b5d316a…`（v2.4.84 是 `7df91599…` → **不是空包**） |
| 包内版本 | 2.4.85 / 263（app + JZWidgets）✅ |
| 分发 | 飞书群 01:00 收到包（CI 那步报成功但群里没落，本地补发一次） |

---

## iOS v2.4.85（263）· 2026-11-23 01:00（多选处理栏：没选歌不出现 + 与两条底栏严丝合缝）

老板截图（00:42，v2.4.84）：下载 tab 点了多选、**一条都没选**，底下就顶着一条
「选择要处理的歌 · 编辑 · 删除」的灰条；而且那条灰带跟播放悬浮栏之间还露着一条黑缝（列表里的歌从缝里透出来）。

| 要求（老板原话） | 之前 | 现在 |
|---|---|---|
| 没选歌时不要出现处理栏 | 一进多选就出现，两个键全禁用 | **选中至少 1 首才出现**（`BatchSelection.isBarVisible`），取消最后一首就收起 |
| 跟播放悬浮栏严丝合缝 | 底边离迷你条卡片上沿 8pt（`listBottomInset`=64 而卡片上沿=56），缝里露出下面的歌 | 底边 = **56**，正好压在卡片上沿（`batchBarBottomInset(playing:true)`） |
| 没播歌时跟底层栏严丝合缝 | 离底层栏 24pt 的"呼吸" | 底边 = **0**，直接坐在底层 Tab 栏上沿 |

顺带三处：

- 迷你条底衬高度 `56+4` → **56**：以前卡片上面还多垫 4pt，处理栏贴 56 时要么被它隔开、要么被它盖住 4pt，怎么算都有缝；现在卡片贴顶、底衬正好等于卡片，`MiniPlayerMetrics.barCardTop` 就是那条接缝（五个 Tab 都少了这 4pt 上留白，顺手看一眼前面几页）。
- 处理栏底色 `.regularMaterial`（半透明，底下的歌会透上来）→ **`paperElevated`**（和迷你条同一块纯色）；左右内缩 `Spacing.xs` 与卡片同宽，底两角不圆、顶两角用卡片圆角 —— 读起来是"迷你条上面长出来的一条"。
- 列表末尾让出的高度现在把处理栏算进去（在播歌 56+52=108、没播歌 52），滚到底最后一条不会被处理栏压住。

断言：`ios/SelfTest/main.swift` 新增 10 条（出现时机 5 + 接缝口径 5），mini `tools/dev/r208_mini_assertions.swift` 14 条全绿；界面卫生 / pbxproj 检查通过。

待实机验证：①进多选、一条不选 → 底下**没有**处理栏；②选一首 → 处理栏"从迷你条底下钻出来"，与播放条同宽、贴合无缝；③暂停播放后再选歌 → 处理栏贴底层栏，中间**不露**列表。

---
### 出包记录（v2.4.84 / 262）

| 项 | 值 |
|---|---|
| CI | **r207**（`6e70740`）✅ |
| 产物 | `JZ-Music-v2.4.84-6e70740-r207-ios-unsigned.ipa` · **3,483,298 B** · sha256 `d87ad9e1…` |
| 包内版本 | 2.4.84 / 262（app + JZWidgets）✅ |
| 分发 | 飞书群 00:17:10 收到包 |

---

## iOS v2.4.84（262）· 2026-11-23 00:10（开屏「从纸里浮出来」）

老板：「开屏整个过程刚开始略显突兀，像是突然出现。」

00:07 那条 66 秒录屏逐帧看，开头确实是"硬着出现"：系统启动转场一收，第一帧就是硬边墨迹，
而且按 `easeOut` 的落笔在前 100ms 就画了 **43%** —— 弧是"跳"出来的，不是"长"出来的；
两只耳罩的透明度 0.087s（3 帧）就满，落下像"啪"一下。

| 改动 | 之前 | 现在 |
|---|---|---|
| 进场 | 无（第一帧就硬着出现） | **新增 `entrance` 拍 0–0.24s**：透明度 0→1、scale 1.04→1、下移 4pt→0 |
| 落笔曲线 | `easeOut`（前 100ms 画 43%） | **`1.9t² − 0.9t³`**（前 100ms 画 3%；f'(0)=0 起笔轻，f'(1)=1.1 收尾不拖） |
| 耳罩透明度到位 | 0.087s | **0.19s**（"浮"上来而不是"弹"出来） |
| 总长 | 1.46s | 1.46s（不变） |
| 最长静止窗 | 67ms | 67ms（不变） |

依据：`swiftui-animation` 技能（入场用 ease 系、避免突兀位移、Reduce Motion 仍走纯透明度）。
断言新增 4 条（第一帧几乎不可见 / 柔化 0.3s 内完成 / 头 100ms 画不到 1/10 / 收尾不拖），mini 20 条全绿。

---

### 出包记录（v2.4.83 / 261）

| 项 | 值 |
|---|---|
| CI | **r206**（`3fb2409`）✅ |
| 产物 | `JZ-Music-v2.4.83-3fb2409-r206-ios-unsigned.ipa` · **3,483,444 B** · sha256 `c33587d5…` |
| 主二进制 | 12,933,912 B · sha256 `ebc5b879…`（v2.4.82 是 `dc23f530…` → **不是空包**） |
| 包内版本 | 2.4.83 / 261（app + JZWidgets）✅ |
| 分发 | 飞书群 23:54:11 收到包；23:5x 说明卡已发 |

---

## iOS v2.4.83（261）· 2026-11-22 23:45（去重后的《英雄》+ 写回灰点 + 开屏收尾）

### 一、《英雄》被去重之后每次播放等 1-2 秒

26 秒录屏逐帧对出来的事实：**同一条歌有两个身份** ——
下载列表里那条写着「无损 FLAC · 26 MB」，播放页却显示「M4A · 97 kbps · QQ」，
也就是点中的是**被并走那条的 `Song.id`**。去重只删了下载记录，收藏/最近播放里还留着那条的 id
→ 播放时按 id 找不到本地文件 → 回落联网取流，那 1-2 秒就是这么来的。

| 改动 | 位置 |
|---|---|
| `Plan` 新增 `winnerOf`（loser → 幸存那条，带链式归并展开） | `DuplicateSweep` |
| 去重后把 loser 的 song 换成 winner（收藏 / 最近播放 / 识曲历史，重复行并掉） | `LibraryStore.remapDedupedSongs` |
| 幸存那条没文件、被并走那条有文件 → **文件接管**给 winner（只改指针、不搬字节），不再删掉世上唯一那份音频 | `DownloadManager.applyDedupe` |

### 二、写回一直是灰点、重新写回也没用

`SongFileState` 新增 `.fileMissing`（红点）：记录还在、音频已经不在了，行上直接说「文件已不在」，
不再只剩一个说不清的灰点（`fileState` 优先返回它；`FileTruth.label` 同步文案）。

### 三、开屏再收两帧（上一轮的 A 方案）

| 拍 | v2.4.82 | v2.4.83 |
|---|---|---|
| 头梁 | 0–0.62 | 0–**0.58** |
| 耳罩 | 0.34 / 0.40 | **0.30 / 0.36**（压住落笔尾巴那 2 帧） |
| 声波 | 0.66–1.20 | **0.60**–1.20 |
| 退场 | 1.10–1.52 | **1.04–1.46** |
| 总长 | 1.52s | **1.46s** |

模型复算：最长静止窗 116ms → **67ms**（30fps 下 2 帧）；CI 断言 <150ms 仍绿。

### 四、关于"第一次装包之后总会卡一下"

首次启动的额外开销是真的（系统侧首次渲染管线 + 我们自己的首启维护 + 图片/封面缓存全空）。
这版没动 `LibraryStore` 的首帧同步读盘（挪走会让收藏页在前 1 秒空着，风险大于收益），
下一版如果首启还卡，优先动它。

---

### 出包记录（v2.4.82 / 260）

| 项 | 值 |
|---|---|
| CI | **r205**（`5a98338`）✅ |
| 产物 | `JZ-Music-v2.4.82-5a98338-r205-ios-unsigned.ipa` · **3,472,636 B** · sha256 `6b459efb…` |
| 主二进制 | 12,912,960 B · sha256 `dc23f530…`（v2.4.81 是 `dc096a74…` → **不是空包**） |
| 包内版本 | 2.4.82 / 260（app + JZWidgets）✅ |
| 分发 | 飞书群 23:29:51 收到包；23:3x 说明卡已发 |

---

## iOS v2.4.82（260）· 2026-11-22 23:23（开屏不再卡在固定一帧）

老板：「开屏动画还是在固定的一帧卡，只不过延迟了一些」。

### 一、先把「第一次为什么不卡」查清楚了

翻完 11-18 开屏上线到现在的全部会话 + 历史录屏（`tools/probes/` 逐帧量）：

| 结论 | 证据 |
|---|---|
| **不是代码把开屏改坏了** | `SplashTimeline.swift` 从 11-18（`b5e84ee`）到 v2.4.81 只有 1 个 commit；`SplashView.swift` 只动过一次（`c0ecb55`，给减弱动效包 ZStack，跟时序无关） |
| **不是「歌导多了」直接把开屏弄卡** | 歌多拖慢的是**片头**（第一帧之前的同步重活：`applyBackupExclusion` 枚举 5000 文件、664 条 `downloads.json` 解码、旧目录搬家、补料续抓）。这些在 v2.4.81 已挪走；23:04 录屏里片头已是顺的 |
| **「卡在固定一帧」从第一天就在** | 11-19 20:07 录屏（开屏上线第二天、`v2.4.41` 批量导入还没上）同一位置同样冻 **267ms**；22:35（v2.4.80）冻 **330ms**；23:04（v2.4.81）冻 **300ms** |

### 二、真凶：时间轴自己留了 300ms 空档

- 声波透明度 `0.55 × (1 − easeOut(local))`，`easeOut` 让 `local` 在 0.15s 就冲到 0.9 → 名义 0.66–1.32，**实际 0.98s 就只剩 4%**；
- 轻顶 0.98s 结束；退场 1.30s 才起；
- → 1.042–1.30 共 **258ms** 画面上什么都不动（录屏全分辨率逐帧差最大 20–58/255、变化像素 556–5851 = 真静止）。

模型复算与录屏对上了：`tools/probes/splash_timeline_model.py` 输出 258ms，录屏实测 300–367ms，同一相位。

### 三、改法

| 拍 | 旧 | 新 |
|---|---|---|
| 出声（两道波） | 0.66–1.32，透明度 0.1s 就淡没 | **错开**：0.66–1.20 / 0.80–1.20，透明度 `0.62×(1−p)^1.1` 整拍匀速淡出 |
| 轻顶 | 0.66–0.98 | 0.66–1.02 |
| 退场 | 1.30–1.72 | **1.10–1.52（总长 1.72 → 1.52s）** |
| 起拍 | `start = Date()` 在 View 构造时取（首帧已画 26% 头梁） | 首帧可见时（`onAppear`）才起拍 |

曲线（`easeOut` / `spring` / `thump` / 声波透明度）从视图搬进 `SplashTimeline`（纯函数），
新增 `longestStillWindow()` + 3 条断言：**全程不许停（最长静止窗 < 150ms；改后 92ms = 30fps 下 3 帧）**。

自测：WSL mini（`tools/dev/r252_splash_mini.swift`）16 条全绿；UI 卫生 32 文件过；pbxproj 246 对象过。
待实机验证：① 冷启动全程无停顿 ② 两道声波看得见 ③ 减弱动效分支不卡。

---

### 出包记录（v2.4.81 / 259）

| 项 | 值 |
|---|---|
| CI | **r204**（`c999713`）✅（r203 同一轮，被我 here-string 吃掉 `$0` 弄坏一行，没出包） |
| 产物 | `JZ-Music-v2.4.81-c999713-r204-ios-unsigned.ipa` · **3,472,561 B** · sha256 `c8cf34bb…` |
| 主二进制 | 12,906,544 B · sha256 `dc096a74…`（v2.4.80 是 `a9139b13…` → **不是空包**） |
| 包内版本 | 2.4.81 / 259（app + JZWidgets）✅ |
| 包内文案 | `fileMissing` / `scheduleLaunchMaintenance` 在二进制里 ✅ |
| 分发 | 飞书群 22:50:58 收到包；22:5x 说明卡已发 |

---

## iOS v2.4.81（259）· 2026-11-22 22:40（死记录不再报错 + 开屏不被启动重活拖住）

老板两条：① 合并前写回过一次、合并后文件没了，之后每次写回都报「一首失败：文件不存在」；
② 开屏动画总卡一下，新装包第一次最严重。

### 一、死记录（记录在、文件没了）

1. `DownloadItem.fileMissing`（Optional，旧 `downloads.json` 照常解码）：
   写回 / 检测发现文件不在时打标；`SongInfoWriteRules.needsWrite` 见到标记直接跳过
   —— 不再重试、**不再进「未对齐」名单**。
2. 报告口径：写回多一句「有 N 首的记录还在、本地文件已经不在了（多半是整理重复或手动删掉留下的旧记录）—— 已跳过」；
   检测摘要多一项「文件已不在 N」。
3. **根因兜底**：整理重复删文件前先算「还有没有幸存记录指向同一路径」。
   同一份文件被导两次（`song.id` 不同）时，以前会把 winner 的文件一起删掉 —— 这就是"合并后文件没了"的来源。

### 二、开屏卡顿（都是第一帧之前 / 开屏期间的同步重活）

| 原来 | 现在 |
|---|---|
| `applyBackupExclusion` 在 `App.init` 里同步跑（枚举最多 5000 个文件、逐个 `setResourceValues`） | 开屏后 5 秒 + 全局 `utility` 队列 |
| 收藏指纹扫描立刻跑 | 3 秒后 |
| `downloads.json`（近 1 MB / 664 条）在主线程解码 | 后台线程解码，解完回主线程发布（空列表正好被开屏挡着；带 `items.isEmpty` 守卫防覆盖） |
| 旧目录迁移、补料续抓在 `init` 里 | 分别推迟 1.6s / 4s |
| `CarAudioAutoPlay.attach`（激活音频会话，占主线程几十毫秒）在 `onAppear` | 推迟 1.4s，开屏动画走完再挂 |

断言：SelfTest 新增 2 条（文件已不在 → 不要求写 / 不进待写名单）→ 本机 **312 条绿**；UI 卫生通过。

**踩坑**：用 PowerShell here-string 写代码时 `$0` 会被 PowerShell 吃掉（变成空），
生成 `contains(.id)` / `.compactMap { .localPath }` 这种语法合法但类型错误的代码 ——
`swiftc -parse` 查不出来，只有 CI 的 xcodebuild 会报。以后改 Swift 代码一律用 edit 工具，不用 here-string 拼。

---

### 出包记录（v2.4.80 / 258）

| 项 | 值 |
|---|---|
| CI | **r202**（`edaeaf2`）✅ |
| 产物 | `JZ-Music-v2.4.80-edaeaf2-r202-ios-unsigned.ipa` · **3,466,018 B** · sha256 `68fd6154…` |
| 主二进制 | 12,886,800 B · sha256 `a9139b13…`（v2.4.79 是 `bccbf703…` → **不是空包**） |
| 包内版本 | 2.4.80 / 258（app + JZWidgets）✅ |
| 包内文案 | `SongInfoWriteRules` / `flacMetadataLength` 在二进制里 ✅ |
| 分发 | 飞书群 22:10:52 收到包；22:1x 说明卡已发 |

---

## iOS v2.4.80（258）· 2026-11-22 22:06（写回/检测：只写没对齐的 + 只读元数据区 + 列表一次更新）

老板：一多，新下载的歌写回时会把以前已经写回的再写一遍；写回过程中下载页卡得跟 PPT 一样。

**三处根因**

| 根因 | 说明 |
|---|---|
| 目标是**全部** completed 歌 | 664 首每首都重读 + 重写 + 回读校验（FLAC 每首读两遍 16 MB 前缀 ≈ 21 GB I/O）→ "新的写回"必然把老的一起重写 |
| 逐首改主线程列表 | 每首写完 `items[idx].fileTruth = …` → `items.didSet` 重算全表缓存签名 + 行状态表重建 + 可能落库 → 664 次全表扫 |
| 进度逐条刷新 | 一次刷新整页重排行高；检测同样 |

**改法**

1. `SongInfoWriteRules`（纯函数，进 SelfTest）：**上次已确认对齐的不再碰**。写回入口只取"没对齐 / 没状态"的那批，
   报告第一行写「跳过了 N 首上次已对齐的」。改过信息的歌由 `applySongMetadata` 把 `fileTruth` 置 `nil`，
   所以不会被"已对齐"永久挡住。
2. `AudioTagEmbedder.readFields` 的 FLAC 分支：先 parse 元数据块长度（块头 1 字节标志 + 3 字节长度），
   **只读真正需要的那几 KB~几 MB**，不再整读 16 MB 前缀。检测/导入/写回三处都受益。
3. 写回与检测的列表更新改成**最后一次性**（一次 `items` 变更 + 一次 `persist`）；进度**节流**到每秒最多 5 次。

断言：SelfTest 新增 5 条（无状态要写 / 已对齐跳过 / 没对齐还要写 / pending 只挑 A、C / 跳过数只算有文件的）；
本机 **310 条绿**（zlib 那节照旧中止）；UI 卫生 32 个文件通过。

---

### 出包记录（v2.4.79 / 257）

| 项 | 值 |
|---|---|
| CI | **r201**（`fc72000`）✅（r200 是同一轮，`cancelCompanion(itemID:)` 写错参数标签，没出包） |
| 产物 | `JZ-Music-v2.4.79-fc72000-r201-ios-unsigned.ipa` · **3,463,474 B** · sha256 `d6bac041…` |
| 主二进制 | 12,868,840 B · sha256 `bccbf703…`（v2.4.78 是 `965d2258…` → **不是空包**） |
| 包内版本 | 2.4.79 / 257（app + JZWidgets）✅ |
| 包内文案 | `DuplicateSweep` 在二进制里 ✅ |
| 分发 | 飞书群 21:53:21 收到包；21:5x 说明卡已发 |

---

## iOS v2.4.79（257）· 2026-11-22 21:44（下载页「⋯」精简 + 整理重复不再卡 10 秒）

老板配菜单截屏，三条：

| # | 反馈 | 处理 |
|---|---|---|
| 1 | 有「导入本地音乐」就没必要再有「从 JZ 音乐文件夹导入」 | **下线后者**（入口 + sheet + state；`ImportBrowserView` 代码留着，要恢复加回一个 Button 即可） |
| 2 | 「整理重复」点一下卡死约 10 秒才弹详情 | **重写**：纯函数切桶 + 后台比对 + 批量落库（见下） |
| 3 | 「补全信息」不准也没效果，不如逐首「修改信息 → 保存」的自动匹配 | **下线该按钮**，连同它那个「1.2 秒后扫 662 个文件统计缺口」的后台任务一起删；`SongMetadataEditor → MetadataMatcher` 那条自动匹配链**一个字没动** |

**整理重复为什么慢**：主线程 O(n²)——664 首 ≈ 22 万次 `FavoriteRules.isSameRecording`
（每次繁简映射 + 两轮正则），且每合并一条就 `remove(itemID:)` 一次（每次重建全表缓存 +
整份落库 ≈1 MB JSON）。

**改法**：
1. 新增 `DuplicateSweep.plan`（纯函数，进 SelfTest）：按时长 **4 秒一桶**，只和「同桶 / 前后各一桶 /
   时长未知」里**已保留**的条目比；候选按保留顺序排序后再比 —— 与旧实现「取第一个命中」逐条等价。
2. `dedupeSameRecording` 改 `async`：比对跑 `Task.detached`，主线程只做一次批量删除
   （一次 `items` 变更 + 一次落库 + 一次缓存作废）。
3. 磁盘删除抽成 `deleteFiles(of:)`，单条删除与批量共用；菜单里跑的时候显示「正在整理重复…」并禁用。

断言：SelfTest 新增 **9 条**（同类只留一条 / 留 kbps 高的 / 不同歌不同歌手不合并 / 非 completed 不参与 /
时长未知可合并 / kbps 相同留先出现的 / 600 首规模不误合并）→ 本机 305 条绿。

**踩坑**：`cancelCompanion` 的参数没有外部标签（`cancelCompanion(_:)`），我写成 `cancelCompanion(itemID:)`
导致 r200 编译失败。`swiftc -parse` 只查语法，查不出参数标签 —— 这类只能靠 CI 的 xcodebuild。

---

### 出包记录（v2.4.78 / 256）

| 项 | 值 |
|---|---|
| CI | **r199**（`cfdfc63`）✅ |
| 产物 | `JZ-Music-v2.4.78-cfdfc63-r199-ios-unsigned.ipa` · **3,511,197 B** · sha256 `3ae142e5…` |
| 主二进制 | 13,126,584 B · sha256 `965d2258…`（v2.4.77 是 `db628c71…` → **不是空包**） |
| 包内版本 | 2.4.78 / 256（app + JZWidgets）✅ |
| 分发 | 飞书群 21:26:46 收到包；21:2x 说明卡已发 |

---

## iOS v2.4.78（256）· 2026-11-22 21:20（把「音频」和「旁车/缓存」拆开对账）

老板清完 `.Trash` 后再发报告：磁盘 26.74 GB · 记录 26.5 GB · **未被认领 232.3 MB**，
他说“既不是缓存也不是 trash”。逐项核对：

| 项 | 字节 |
|---|---|
| Library（缓存 / 偏好 / 数据库） | 134.5 MB |
| 封面 + 歌词旁车 | ≈ 95 MB |
| 根目录配置 json | 1.4 MB |
| 诊断日志 | 1.2 MB |
| **合计** | **≈ 232 MB** |

**是我的口径问题**：旧实现拿“整个下载目录（26.6 GB，含 Cover/Lyrics）”去减“记录里的音频（26.5 GB）”，
于是封面/歌词那一百来兆被算成“没有记录的”。**不是残留**。

**改法**：
1. 分区拆成 `音频（Music）` / `封面（Cover）` / `歌词（Lyrics）` / `下载目录里其它`；音频单独记一条；
2. 汇总改成「磁盘合计 / 音频合计 / 记录合计 / **音频 − 记录** / 旁车与其它」，
   只有「音频 − 记录 > 0」才标红（那才是 Music 里没人认领的歌，会落到“孤儿音频”一节）；
3. 导入暂存的字节并入总数（之前漏算）；
4. 复制报告同步改。

---

### 出包记录（v2.4.77 / 255）

| 项 | 值 |
|---|---|
| CI | **r198**（`5cc7241`）✅（r197 是同一轮，我改注释时把两个声明挤进注释行尾 → 编译失败，没出包） |
| 产物 | `JZ-Music-v2.4.77-5cc7241-r198-ios-unsigned.ipa` · **3,508,679 B** · sha256 `fc13a55a…` |
| 主二进制 | 13,126,352 B · sha256 `db628c71…`（v2.4.76 是 `0925f9a6…` → **不是空包**） |
| 包内版本 | 2.4.77 / 255（app + JZWidgets）✅ |
| 包内文案 | `.Trash` / `clearTrash` 都在二进制里 ✅ |
| 分发 | 飞书群 21:13:09 收到包；21:1x 说明卡已发 |

---

## iOS v2.4.77（255）· 2026-11-22 21:00（那 18 GB 的真凶：「文件」App 废纸篓）

老板发来 v2.4.76「存储自检」报告，一读就结案：

```
磁盘合计 45.09 GB · 记录 664 首 26.5 GB · 未被认领 18.59 GB
歌曲（Download）：26.6 GB（1974 个文件）
诊断日志：1.2 MB      .Trash：18.26 GB（803 个文件）   ← 真凶
Library：134.5 MB     tmp：95.1 MB
导入暂存 0 / 写标签临时文件 0 / 孤儿音频 0
```

**机制**：在「文件」App 里删掉 JZ 音乐目录下的东西时，Files **不是真删**，而是把文件挪进
App 容器的 `Documents/.Trash`；Files 浏览页**不显示点开头的目录**，iOS 却照样算进 App 占用。
我们自己的代码从来不用废纸篓（`removeItem` 直接 unlink），所以这 803 个是用户在 Files 里手删留下的
（多半是早期那份旧 `Music` 目录/重复副本）。

**改法**：
1. `StorageAudit` 增加 `.Trash` 统计；「按目录」里显示中文名；
2. 自检页顶部单列一节 + 「清空废纸篓（释放 X）」按钮（二次确认）；
3. `StorageAudit.clearTrash()` 只删 `Documents/.Trash` 里的东西；复制报告加一行。

**顺带**：r197 是我改注释时把 `let referenced = ...`、`@discardableResult` 挤进注释行尾导致编译失败
（`cannot find 'referenced' in scope`）。之后本地用 `swiftc -parse` 把 7 个改动文件全过一遍再推。

---

### 出包记录（v2.4.76 / 254）

| 项 | 值 |
|---|---|
| CI | **r196**（`94d3c40`）✅（r195 是同一轮，我改 CI 清单时漏了续行符 → 逻辑自测失败、没出包） |
| 产物 | `JZ-Music-v2.4.76-94d3c40-r196-ios-unsigned.ipa` · **3,502,898 B** · sha256 `708134f1…` |
| 主二进制 | 13,109,568 B · sha256 `0925f9a6…`（v2.4.75 是 `ab82c518…` → **不是空包**） |
| 包内版本 | 2.4.76 / 254（app + JZWidgets）✅ |
| 包内文案 | `StorageAudit` / `StorageAuditSheet` / `StorageAuditRules` 都在二进制里 ✅ |
| 分发 | 飞书群 20:51:58 收到包；20:5x 说明卡已发 |

---

## iOS v2.4.76（254）· 2026-11-22 20:40（存储自检：空间被谁占了）

老板：Light Player 的 20 多 G 导入 JZ 之后删了 Light Player，**JZ 从 20 多 G 变成 40 多 G**
（截屏 44.96 GB），而下载页自己只算得出 664 首 / 26.5 GB，差 18 GB 找不到。

**判断**：iOS「设置」只统计 App 容器，所以那 18 GB 一定还在 **JZ 自己的容器里**，
只是不属于任何一条下载记录；而且这三类在「文件」App 里都不显眼：

| 类别 | 怎么来的 | 为什么看不见 |
|---|---|---|
| `tmp/` 里的导入副本 | 从别的 App 导入时，系统先把选中文件抄进我们 App 的 tmp，抢完再删自己那份；中途取消 / 40s 抢取预算用完就留下 | Files 不显示 tmp |
| `Documents/ImportStaging/` | 同上，是"抢"到自己目录的副本；进程被杀就留下 | 英文目录名，容易被忽略 |
| `.tags-*` / `.embed-*` | 写标签时先生成隐藏临时文件再原子替换；进程被杀就留下 | 点开头 = 隐藏文件 |

**这一版**：下载页 ⋯ →「存储自检（空间被谁占了）」

1. 按目录列占用（下载根 / ImportStaging / Inbox / 诊断 / Library / tmp）；
2. 磁盘合计 vs 记录合计对账 → 直接给出「没被记录认领」多少；
3. 三类残留各自列出 + 一键清理（tmp 只清 1 小时前的，正在下载的不动；孤儿音频二次确认）；
4. 右上角「复制」把整份报告复制出来（老板可直接发群，我按报告给结论）。

纯规则在 `StorageAuditRules`（CI 断言 10 条），量盘在 `StorageAudit`（后台枚举，只读元数据）。

**顺带**：往 CI 的 swiftc 文件清单插文件时把上一行续行符挤掉了（r195 报 `_main` undefined），
已修；这次把 `StorageAuditRules.swift` 也加进了 logic-tests 的文件清单。

断言：本机 296 条绿（zlib 那节照旧中止）；UI 卫生 32 个文件、pbxproj 246 个对象通过。

---

### 出包记录（v2.4.75 / 253）

| 项 | 值 |
|---|---|
| CI | **r193**（`9499d5c`）✅ |
| 产物 | `JZ-Music-v2.4.75-9499d5c-r193-ios-unsigned.ipa` · **3,441,387 B** · sha256 `78787929…` |
| 主二进制 | 12,787,032 B · sha256 `ab82c518…`（v2.4.74 是 `a05211fd…` → **不是空包**） |
| 包内版本 | 2.4.75 / 253（app + JZWidgets）✅ |
| 包内文案 | `pickImportedFields` / `lyricsText` 都在二进制里 ✅ |
| 分发 | 飞书群 18:50:43 收到包；18:5x 说明卡已发 |

---

## iOS v2.4.75（253）· 2026-11-22 18:43（重新导入自动读文件里内嵌的标签）

老板 18:37 录屏：信息已经全部内嵌进音频文件了，**再导入却要手动进「歌曲信息 → 以文件为准」**；
列表显示的是文件名（`红色高跟鞋 [网易_妖狐酷我]`），封面也是空的。

**根因**：导入解析只问 `AVURLAsset.commonMetadata`，而 **AVFoundation 读不了 FLAC 的 Vorbis Comment**
（真机整批无损正是 FLAC）→ 歌名/歌手/专辑/封面全空 → 退回文件名兜底。
而「以文件为准」走的是我们自己的 `AudioTagEmbedder.readFields`（mp3 ID3 / flac Vorbis+PICTURE / m4a），
所以只有手动那一下才读得到。

**改法**：
1. `localMetadata`：AVFoundation 之后补一次 `readFields`（**只在系统少给东西时才多读**，mp3/m4a 不额外付 I/O），
   补上歌名/歌手/专辑/**封面**/**歌词**。
2. 字段取舍抽成纯函数 `ImportRules.pickImportedFields`：**标签优先，文件名只兜底**，并如实标 `filenameGuess`
   （决定 `metaSource`，也决定要不要允许"歌名/歌手对调再搜一次"）。
3. 文件里带词 → 导入时一并写 `Lyrics` 旁车，播放页不用再联网取词。
4. 自带歌名+歌手+封面 → `isSelfContained` 判真 → 标「已内置（未联网）」，不跑补料。

断言：SelfTest 新增 **7 条**（标签优先 / 文件名兜底 / 半标签 / 空白标签 / 自带完整闸）；
本机 286 条绿（zlib 那节照旧中止）；UI 卫生通过。

**验证注意**：**同一份文件**再导入会被"同一文件（sha256）"去重跳过（既有行为），
验证要用一份还没入库的文件，或先删掉原条目。

---

### 出包记录（v2.4.74 / 252）

| 项 | 值 |
|---|---|
| CI | **r192**（`762518e`）✅ |
| 产物 | `JZ-Music-v2.4.74-762518e-r192-ios-unsigned.ipa` · **3,440,325 B** · sha256 `c290cf6c…` |
| 主二进制 | 12,786,288 B · sha256 `a05211fd…`（v2.4.73 是 `7e9a5e09…` → **不是空包**） |
| 包内版本 | 2.4.74 / 252（app + JZWidgets）✅ |
| 包内文案 | `DownloadsSearchCache` / `blob` / `appliedQuery` 都在二进制里 ✅ |
| 分发 | 飞书群 18:23:05 收到包；18:2x 说明卡已发 |

---

## iOS v2.4.74（252）· 2026-11-22 18:16（下载页搜索：每敲一个字母就卡）

老板：下载 tab 663 首时，搜索框每输入一个字母就卡。

**根因（两条叠加，都在过滤侧，不在键盘）**

1. `LibrarySearch.rank()` 是"每首歌 × 每个字段 × **每次求值**"各归一化一次
   （`FavoriteRules.titleKey` = 繁简映射 + NFC + 两次正则 + 小写过滤），连**查询词本身**
   也在每首歌里被重复归一化。663 首 4 个字段 ≈ 2650 次/遍。
2. `ongoing / finished / failed` 三个 computed 在 body 里被求值多次（分页、表头文案、全选、
   arm、定位…），每次都是全表 `filter` + 一次 `sort`（v2.4.72 还给 finished 加了倒序排序）。
   → 敲一个字母 = 好几轮全表扫描 × 几千次归一化 ≈ 几万次字符串运算。

**改法（三步）**

1. `LibrarySearch.blob(song:fileName:)`：歌名/歌手/专辑/文件名各归一化**一次**拼成一串
   （U+0001 分隔，跨字段不会拼出误命中）；之后只做 `contains`。查询词也只 `key()` 一次。
   逐词与老口径对照（SelfTest 断言 6 组），命中/不命中结论完全一致。
2. `DownloadsSearchCache`：按 `(items 的 revision, 生效搜索词)` 整批缓存三份列表，同一帧只算一次。
   `revision` 由 `DownloadManager.items.didSet` 递增 —— "下载完成"这种**条数不变**的变更也会失效。
   每首歌的归一化串另做一层缓存（元数据改过才重算）。
3. 输入 200ms 防抖：`query` 驱动输入框实时回显，`appliedQuery` 才用于过滤；
   `.task(id: query)` 自动取消上一拍 —— 连敲 6 个字母只筛 1 次。

断言：SelfTest 新增 13 条（本机 279 条绿，zlib 那节照旧中止）；mini 15/15；UI 卫生通过。

**同一根因的下一步**：「我的收藏」页的搜索还是老的 `rank()` 全表口径（`LibraryView.filteredFavorites`），
收藏量上千时会同样卡 —— 这轮没动它（老板报的是下载页），下一轮可以照这套改。

---

### 出包记录（v2.4.73 / 251）

| 项 | 值 |
|---|---|
| CI | **r191**（`b8a5e44`）✅ |
| 产物 | `JZ-Music-v2.4.73-b8a5e44-r191-ios-unsigned.ipa` · **3,432,710 B** · sha256 `c7bbb00c…` |
| 主二进制 | 12,746,368 B · sha256 `7e9a5e09…`（v2.4.72 是 `d7a2c661…` → **不是空包**） |
| 包内版本 | 2.4.73 / 251（app + JZWidgets）✅ |
| 分发 | 飞书群 18:08:07 收到包；18:0x 说明卡已发 |

---

## iOS v2.4.73（251）· 2026-11-22 17:57（新下载的歌立刻能横拉）

老板 17:57 录屏：刚下完的那首在下载页最上面，**横拉没反应**；过一会儿（切走再回来 / 继续加载之后）
又突然能拉了。

**根因**：下载页为省性能，左滑按钮"按需挂"——只有进了 `armed` 集合的行才挂
（`DownloadRowActions(enabled:)`）。`armed` 原来只由四条路径喂：列表级 `.onAppear`、
`visibleLimit` 变化、`fillStep`、`loadMore`。而**"下载完成"只是把条目从 `ongoing` 挪进 `finished`**：
`items.count` 不变、`visibleLimit` 也不变 → 四条一条都不触发 → 新行画出来了却没挂手势，
要等下一次 arm 才恢复。

上一版把新歌排到列表最上面，这条老问题才第一次被看见（以前新歌沉在 663 首最底部，没人去拉它）。

**改法**：
1. 行级"露脸即挂"：`completedRow` 的 `.onAppear` 把 id 排进 `pendingArm`，下一拍合并成
   **一次**状态变更再 `armed.formUnion`（一屏几十行也不会各写一次状态）。
2. 另加 `.onChange(of: paged.finished.count)`：下载完成会让已下载多一行，当场 arm —— 做到"当场可拉"。

断言：SelfTest 新增 1 条（首屏第一行就是最新那首）；本机 266 条绿（zlib 那节照旧中止）；
UI 卫生 31 个文件通过。

---

### 出包记录（v2.4.72 / 250）

| 项 | 值 |
|---|---|
| CI | **r190**（`e6fd664`）✅（r189 是同一轮的中间提交，出包前已 `cancelled`，没进群） |
| 产物 | `JZ-Music-v2.4.72-e6fd664-r190-ios-unsigned.ipa` · **3,432,457 B** · sha256 `1f7161d6…` |
| 主二进制 | 12,730,880 B · sha256 `d7a2c661…`（v2.4.71 是 `0db2e02b…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.72` / `CFBundleVersion 250`（app + JZWidgets）✅ |
| 包内文案 | `newestFirst` / `startPick` 都在二进制里 ✅ |
| 分发 | 飞书「音乐软件开发」群 17:51:08 已收到包；17:5x 说明卡已发 |

---

## iOS v2.4.72（250）· 2026-11-22 17:45（下载列表新的在最上面 + 开头卡顿：起播后不再换源）

老板 17:36 的录屏 + 两条口述反馈。

**一、下载列表顺序**

`DownloadItem.newestFirst`：只在**展示层**倒序——新的在最上面；时间相同的（同一批导入、同一秒完成）
按"后入先显示"，两次渲染之间顺序稳定。**落库顺序不动**（去重、缓存签名、补料队列、删除下标都按它算），
所以这次只动了一个 computed 属性 + 两个 filter。

**二、开头 10 秒的卡顿**

真因：**"起播后升档"**。酷狗官方 128k 与星海酷狗 320k 实测都在 0.9–1.1s 回来（同一量级，谁先到看运气），
128 常常先到 → 先以 128 起播 → `schedulePlaybackUpgrade` 在后台跑完整排名 → `swapToBetterSource`：
`player.replaceCurrentItem` **+ seek 回原进度**。缓冲从 0 重来，就是那一下卡；而它触发时进度已经走了
1–5 秒（取决于 plan 多久回来），所以正好落在"开头 10 秒"。3 次里 2 次有，是因为有时 320 先到、压根不换。

改法：**起播之前一次挑好，起播之后不换 item**。

1. 新增 `DownloadResolver.startPick`（窗口 1.6s）：本平台后端里挑最高档——
   320k 一到立刻起播（和以前一样快）；拿不到 320k 才等满窗口用手上最高的那条。
2. `resolveStream` 第①步换成 `startPick`；第②步保留老的"先到先用（6s）"作兜底——
   **不能直接跳 plan**：plan 要等跨源候选（最长 15s），慢后端会把"3s 能起播"拖成 15s（11-20 的老毛病）。
3. `schedulePlaybackUpgrade` 的调用注释掉（实现保留，回滚 = 放开那一行）。

代价：极少数拿不到 320k 的歌，起播最多慢 0.6s。

断言：SelfTest 新增 **13 条**（本机 265 条绿，zlib 那节照旧中止）；mini **13/13**；UI 卫生 31 个文件通过。

---

### 出包记录（v2.4.71 / 249）

| 项 | 值 |
|---|---|
| CI | **r188**（`69e6c26`）✅ |
| 产物 | `JZ-Music-v2.4.71-69e6c26-r188-ios-unsigned.ipa` · **3,426,423 B** · sha256 `97e05d75…` |
| 主二进制 | 12,708,464 B · sha256 `0db2e02b…`（v2.4.70 是 `b7208821…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.71` / `CFBundleVersion 249`（app + JZWidgets）✅ |
| 包内文案 | 「频道号/上传者」「只认歌名一致」「looksLikeUploader」都在二进制里 ✅ |
| 分发 | 飞书「音乐软件开发」群 17:30:47 已收到包；17:3x 说明卡已发 |

---

## iOS v2.4.71（249）· 2026-11-22 17:26（频道号/上传者不认亲：《下一个天亮》不再串成别的歌）

老板 16:28 的录屏：《下一个天亮》**播到一半变成另一首**，标题还写着原名，听歌识曲与下载也有概率跳。

**根因**（真字节取证，不是猜）：候选身份闸 `NameMatch.sameRecording` 只认「歌手 + 时长 ±4s」，
歌名不否决（2026-11-19 为《연애의 조건》译名案定的口径）。这首歌的「歌手」是频道名
`我的音乐调频`，名下几十首互不相干的歌、时长都撞在 4 分钟上下：

| 候选 | 歌手 | 时长 | 老口径 |
|---|---|---|---|
| 怎么会狠心伤害我 | 我的音乐调频 | 263s | **过闸**（差 0）|
| 简单爱 | 我的音乐调频 | 267s | **过闸**（差 4）|
| 下一个天亮 | 覆予 / 郭静 / 颜人中 … | 263/266/250 | 拒（歌手不同）|

40 条候选里**只有那两条别的歌**进了闸。录屏音轨实测：8–12s 是《下一个天亮》@0.0s（chroma 0.94），
13–29s 是《怎么会狠心伤害我》@4.5s（chroma **0.99**，从换源那一刻的进度接着放）。

**改法（老板拍板的 B 方案）**：

1. `NameMatch.looksLikeUploader`：整池子判「这个歌手是不是频道号/上传者」——
   名下 ≥3 首互不相同、且**一首都没对上源歌名**。真人歌手（他自己的歌就在池子里）与译名案都不命中。
2. `SameSongCrossResolver.sameSong(src:cand:uploaderLike:)`：命中时只认**歌名归一化一致**的候选
   （译名/副标题在括号里，`normTitle` 会剥）。播放升档、下载换源、跨平台补源**三处同时生效**。
3. 识曲：主结果必须歌名对得上，删掉「完全不校验身份」的 `?? songs.first` 兜底。
4. 诊断留痕：`plan()` 的 debug 会写「歌手认作频道号/上传者 → 只认歌名一致，挡掉 X」。

预期：这首歌起播仍是酷狗 128k，升档只会换成**酷狗自己的 320k**（星海酷狗按 hash 直取，不过候选闸）；
下载无损拿不到时明说「最高可得 320k」，不会再把别人的歌写进这个文件。

断言：官方 SelfTest 新增 9 条（本机跑到 252 条绿，zlib 那节照旧中止）；mini **11/11**；
UI 卫生 31 个文件、pbxproj 240 个对象均通过；真实候选池复测 40 条 → 旧口径 2 条 → 新口径 **0** 条。

---

### 出包记录（v2.4.70 / 248）

| 项 | 值 |
|---|---|
| CI | **r187**（`003650d`）✅（r186/v2.4.69 出包前已 `cancelled`，没进群） |
| 产物 | `JZ-Music-v2.4.70-003650d-r187-ios-unsigned.ipa` · **3,424,320 B** · sha256 `92ee6b04…` |
| 主二进制 | 12,707,208 B · sha256 `b7208821…`（v2.4.68 是 `0f3243d6…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.70` / `CFBundleVersion 248`（app + JZWidgets）✅ |
| 包内文案 | 「该歌曲是纯音乐」已在二进制里 ✅ |
| 分发 | 飞书「音乐软件开发」群 15:24:26 已收到包 |

---

## iOS v2.4.70（248）· 2026-11-22 15:22（第二池补口子：时长一致、歌手名不同的候选）

v2.4.69 出包前自查发现第二池筛得太窄：`nearMissPool` 里还留着 `diff > ±4s` 这个条件，
于是《우주를 줄게》那类**时长完全一致、只是平台把歌手写成中文名（脸红的思春期）**的候选
根本进不了第二池——而它正是这条路径最该救的那一类。

改成只看三条：**歌名 ≥90 + 版本类一致 + 时长差 ≤25%**，歌手一律交给词头 `[ar:]` 去证。
（英文版/纯音乐版这类"另一个版本"仍被版本类闸挡在外面，不会被顺手贴上去。）

`r186`（v2.4.69）已 `cancelled`，没进群；请装 **v2.4.70（r187）**。
断言：本机 mini **29/29**（新增"时长一致但歌手字段对不上也进第二池"1 条）。

---

## iOS v2.4.69（247）· 2026-11-22 15:20（A 方案：词头自证 + 纯音乐识别）

老板 15:04 的 `诊断.zip` 证明 v2.4.68 已经把那 9 首都送进了取词（`lyrics-only`），
失败原因逐首都在日志里，而且**不是"没有源"**：候选词就在那儿，是身份闸把它挡在门外。

| 歌 | 词源里有什么 | 之前为什么没收 |
|---|---|---|
| 海屿你 | 大头针 288s，58 行，词头 `[ar:大头针][ti:海屿你][total:288000]` | 音源 278s，差 10s > ±4s |
| 우주를 줄게 | 脸红的思春期 213s，66 行，词头 `[ar:볼빨간사춘기 (脸红的思春期)]` | 搜索候选的歌手是中文名 → 歌手分 0 |
| 溺火 | 最接近音源（166s）的那版是《溺火 (氛围纯音乐)》161s | 本来就是纯音乐 |

这一版（A 方案）：

1. **第二候选池**（`LddcMatch.nearMissPool`）：歌名 ≥90、版本类一致、只差时长的候选进池
   （**不看搜索里的歌手字段**——同一个歌手平台写成中文名/原文名的太多了）；
2. **词头自证**（`LddcMatch.headerDurationOK`）：取到词后必须 `[ti:]/[ar:]` 过身份闸
   **且** `[total:]` 与音源时长差 ≤ **8%** 才收；没写 `total` 的不收（没有证据宁可空着）；
   收下的会按词头总时长做线性对齐（和现有 `alignedToAudio` 同一条路），并标「词头自证」；
3. **纯音乐识别**（`LddcMatch.closestIsInstrumental`）：失败时看"最接近音源时长的同名版本"，
   是 `纯音乐/伴奏/off vocal` → 空态直接写 **「该歌曲是纯音乐，没有歌词」**（老板点名《溺火》）；
4. 这条路径**不改**原严格池的判定，严格池先跑、跑空才进第二池，回滚 = 删一段。

预期：海屿你、우주를 줄게 补上；溺火变成"纯音乐没有歌词"的说明；
剩下 6 首（锁的英文版、烟花易冷的 Sam 版、圣山张冠李戴、淘金小镇 Eng、Numb、shØut/前前前世）
确实是别的版本/没有词，仍空着。

断言：第 57 轮新增 8 条（词头 8% 边界、第二池筛选、纯音乐识别），本机 mini **28/28**。

---

### 出包记录（v2.4.68 / 246）

| 项 | 值 |
|---|---|
| CI | **r185**（`f23d822`）✅（r184 出包前已 `cancelled`，那一版没进群） |
| 产物 | `JZ-Music-v2.4.68-f23d822-r185-ios-unsigned.ipa` · **3,417,539 B** · sha256 `c2c469d7…` |
| 主二进制 | 12,699,968 B · sha256 `0f3243d6…`（v2.4.66 是 `47c184e2…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.68` / `CFBundleVersion 246`（app + JZWidgets）✅ |
| 分发 | 飞书「音乐软件开发」群 14:48:12 已收到包 |

---

## iOS v2.4.68（246）· 2026-11-22 14:45（v2.4.67 的止损：只补词不能把歌名/歌手/专辑删了）

v2.4.67 的 `fillLyricsOnly` 里犯了一个会伤文件的错：`writeTags` 传了**只有 lyrics 的 Fields**。
可 `FlacTags.rewritingMetadata` / `ID3Tags` 的做法是"把 TITLE/ARTIST/ALBUM/UNSYNCEDLYRICS
从旧标签里剔掉，再按传入值重写"——只传词，等于把歌名/歌手/专辑从 FLAC 文件里删掉。

修法：先 `readFields` 把文件里**现有那一套**读出来，只改 `lyrics` 一项再写回。
`ios/SelfTest` 已有"不许顺手删别的帧/别的 Vorbis 键"的断言，这一版不新增，靠它兜住。

**v2.4.67（r184）作废，请装 v2.4.68（r185）。**

---

## iOS v2.4.67（245）· 2026-11-22 14:37（643 之后还差 19 首：`file-first` 把"没词"也当完整跳过了）

老板 14:37 的截屏：`Cover 662 · Lyrics 643 · Music 662`（638 → **+5**），14:37 的 `诊断.zip` 里
`resume | 18 首待补` 之后分成三拨：

| 拨 | 首数 | 日志 | 真相 |
|---|---|---|---|
| 补上了 | 5 | `lyrics | 寒鸦少年… | 66 行` / 水星记 54 / 我们俩 59 / 烟火里的尘埃 36 / 6.5 33 | 洗名字生效 |
| 被跳过 | 9 | `file-first | 海屿你 / 圣山 / 锁 / 烟花易冷 / 穿过星空拥抱你 / Numb / shØut / 前前前世 / 淘金小镇（Eng.）` | **v2.4.54 的"自带就不联网"只看歌名+歌手+封面，不看歌词** → 这批被整批跳过，根本没取词 |
| 真没词 | 4 | 我不难过 / Letting Go / Simon（SUNO 改编，时长差 6–68s、版本类不同）+ 溺火（时长差 29s） | 按口径就该空着 |

这一版：

1. **`file-first` 加上第四个条件**：歌名/歌手/封面/**歌词**四项都齐才跳过；
   **只差词 → 走新加的 `fillLyricsOnly`**：只取词、写 `Lyrics/` 旁车、能写标签就补 `USLT`，
   **不重新匹配、不覆盖歌名/歌手/封面**（老板 v2.4.54 的要求一条不少）。
2. `LyricSearchQuery` 再补一档：歌手字段是空的时候，从「歌名-歌手-上传者2」里认出中段
   （《溺火-特污兔-Dirtyrabbit2》那条日志里 `查词名纠正为「溺火-特污兔 / 」` 就是它）。
3. 取词诊断笔记从 `static` 改成**每次一份**（14:35 的日志里《我不难过》那行混进了《Letting Go》
   的候选，是并发 4 条链共用一个盒子造成的）——下一轮的 `lyrics |` 行可以逐首相信。

预期：649 / 662（再补「海屿你 / 圣山 / 锁 / 烟花易冷 / 穿过星空拥抱你 / Mood」6 首），
剩下的 13 首全是翻唱/无词源。

断言：本机 mini **20/20**（新增"歌手为空也能认出中段"1 条）。

---

### 出包记录（v2.4.66 / 244）

| 项 | 值 |
|---|---|
| CI | **r183**（`e88a4cc`）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.66-e88a4cc-r183-ios-unsigned.ipa` · **3,411,726 B** · sha256 `473be83d…` |
| 主二进制 | 12,680,216 B · sha256 `47c184e2…`（v2.4.65 是 `fd69174c…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.66` / `CFBundleVersion 244`（app + JZWidgets）✅ |
| 分发 | 飞书「音乐软件开发」群 14:28:11 已收到包 |

---

## iOS v2.4.66（244）· 2026-11-22 14:20（补一个口子：`.done` 但没词的歌也要能自愈）

v2.4.65 出完包马上发现还差一步：老板库里那 24 首早就跑满了旧的"3 次上限"，
状态是 `.done`、`companionNextAt = nil`。v2.4.65 的续抓只认 `pending / running / failed`，
**这 24 首仍然只能靠手动点「补全信息」**——今天 13:43 那次点了却被系统挂起，等于没救。

这一版补两处：

- `completeCompanion` 放弃时不再把 `companionNextAt` 置 nil，而是留 **1 小时冷却**
  （`CompanionRetryRules.cooldownAfterGivingUp = 3600`）；
- `resumeCompanionBackfill` 加 `case .done`：`Lyrics/<基名>.lrc` 确实不在、额度还在、冷却已到
  → 回前台自动排一次（每小时最多一次，不会打爆网络）。

效果：装完什么都不用点，回前台就会把 24 首挨个再试；能取到的（预计 11 首）会自己补上，
`Lyrics/` 数量跟着涨；真没词源的 13 首最多每小时试一次、12 次后彻底停。

断言：新增 1 条（冷却 = 3600），本机 mini **19/19**。

---

### 出包记录（v2.4.65 / 243）

| 项 | 值 |
|---|---|
| CI | **r182**（`243db3f`）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.65-243db3f-r182-ios-unsigned.ipa` · **3,411,220 B** · sha256 `305c65df…6f51b868` |
| 主二进制 | 12,680,216 B · sha256 `fd69174c28e8eca2…`（v2.4.64 是 `836fa1f0…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.65` / `CFBundleVersion 243`（app + JZWidgets 一致）✅ |
| 包内符号 | `persistFetchedLyrics`、`CompanionRetryRules`、「查词名纠正为」都在 ✅ |
| 分发 | 飞书「音乐软件开发」群 14:16:32 已收到包 |

---

## iOS v2.4.65（243）· 2026-11-22 13:43（24 首没词：洗名字 + 断点续抓 + 播放落盘）

老板 13:43 的截屏（`Music 662 · Lyrics 638`）+ 13:44 的 `诊断.zip`：662 首里 **24 首 `lyrics=empty`**。
`diagnose` 结论（不是"API 少一个源"）：

| 类 | 首数 | 例子 | 原因 |
|---|---|---|---|
| 歌名就是文件名 | 5 | 寒鸦少年-华晨宇-wy_1305366556、水星记-郭顶-wy_441491828、我们俩-郭顶-wy_85571、烟火里的尘埃-华晨宇-wy_29004400、溺火-特污兔-Dirtyrabbit2 | 拿这种名字去搜，酷狗回的是别人的歌 → 身份闸全拒 |
| 有词但文件空 | 5 | 海屿你（58 行）、穿过星空拥抱你（54）、圣山（64）、锁（R&B女生版）（80）、烟花易冷(R&B)（46） | 一次取词失败就 3 次封顶 → 永远不再试 |
| 版本类不同被拦 | 1 | Mood (Remix\|Explicit) | 候选是 Remix 版；本轮已 `matched:qq`，下轮走官方 id |
| 词源真没有 | 13 | SUNO V5 的 9 首 + Numb / shØut / 前前前世Slow Ver / 우주를 줄게 | 本来就没有这一版的词 |

本版三件改动：

1. **取词前洗名字**（`LyricSearchQuery`，`LyricsCleaning.swift`）：剥 `-歌手-wy_123456`、`Converted with FlexClip`、
   `中文歌名-上传者2` 这类后缀；**只改搜索用名**，库里显示的歌名/歌手/`platformID`/旁车基名一个字节不动。
   命中时来源标签会多一段「· 已纠名」。
2. **补全断点续抓**（`DownloadManager` + `RootTabView`）：
   - 重试 3 → **12 次**，退避 2s/8s/30s/2min/10min/30min/1h（`CompanionRetryRules`，CI 有断言）；
   - `resumeCompanionBackfill()` 以前**只有定义没人调**，等于断点续抓从没生效；现在接在回前台；
   - 顺带把 `companionState == nil` 且 `Lyrics/` 确实没旁车的老条目也捡起来；
   - 每首落一行 `lyrics | 歌名 | N 行 / 无 · 原因`，下一轮能直接点名。
3. **播放取到词就落盘**（`AudioPlayer.adoptLyrics` → `DownloadManager.persistFetchedLyrics`）：
   以前旁车只在补料那一步写，播放时取到的词只进内存 →「看到过歌词、文件夹里没有」。

断言：第 55 轮新增 18 条（取词名清洗 12 条 + 重试口径 6 条），本机 mini **18/18**；
官方 SelfTest 编译通过（BUILD_EXIT=0），运行仍止步于既有的「歌词解密 zlib 桩」，与上一轮一致。

---

### 出包记录（v2.4.64 / 242）

| 项 | 值 |
|---|---|
| CI | **r181**（`139294c`）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.64-139294c-r181-ios-unsigned.ipa` · **3,406,729 B** · sha256 `50cc958c…175af72f18`（取前 8 后 6） |
| 主二进制 | 12,661,960 B · sha256 `836fa1f0fddb6bd2…`（v2.4.63 是 `fea6c54b…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.64` / `CFBundleVersion 242` ✅ |
| 包内符号核对 | 「已内置（未联网）」「跳过联网」都在 ✅ |
| 分发 | 飞书「音乐软件开发」群 04:06:50 已收到包 |

---

## iOS v2.4.64（242）· 2026-11-22 03:53（文件里自带完整信息 → 导入后不联网）

老板看到 662/662 全绿后问：「这样下次导入后就可以自动解析不用再一个个换封面了对吗，
也不用请求 api 联网查询了，会优先查找文件内置的信息」。

- **已经成立的一半**：导入本来就解析标签、把内嵌封面抽成 `Cover/` 旁车（v2.4.54 起）。
- **没成立的一半**：导入后仍会把每首塞进「补全队列」联网搜 QQ、取词、取图，匹配结果还可能盖掉手动改的值。

这一版改掉（`DownloadCompanion.LocalTagRules.isSelfContained`）：

| 时机 | 新规则 |
|---|---|
| 导入落地后 | 读一次文件自己的标签：歌名 + 歌手 + 封面都在 → `companionState = .done`、备注「已内置（未联网）」、**不入补全队列** |
| 补料队列运行时 | 再判一次（兜住老库/断点续抓），命中直接返回，**不发任何请求**，日志 `file-first | 歌名 | 文件里已自带完整信息，跳过联网` |
| 「补全信息」手动点 | 仍会把"文件里还没有词"的带上跑一遍（他点了就是要词） |

专辑缺失不影响判定；歌词缺失也不会自动联网。

断言：第 54 轮 8 条，本机 **90/90**。
### 出包记录（v2.4.63 / 241）

| 项 | 值 |
|---|---|
| CI | **r180**（`16683db`）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.63-16683db-r180-ios-unsigned.ipa` · **3,404,689 B** · sha256 `0138f2a9…32fb46c8` |
| 主二进制 | 12,660,328 B · sha256 `fea6c54b8b82d579…`（v2.4.62 是 `2d641609…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.63` / `CFBundleVersion 241` ✅ |
| 包内符号核对 | `容器=`、`扩展名不符`、`读不出文件头` 都在 ✅ |
| 分发 | 飞书「音乐软件开发」群 03:44:29 已收到包 |

---

## iOS v2.4.63（241）· 2026-11-22 03:35（按文件头识别容器）

老板贴回来的「未对齐明细」14 首里，13 首是**五个字段全 missing**——不是没写进去，是**连读都读不出来**。
只有两种可能：① 扩展名 `.flac`、内容其实是 mp3/m4a（r120 踩过同一个坑）；② 文件不在本地。

这一版不再相信扩展名：`DownloadCompanion.AudioSniff` 看文件头（`fLaC` / `ID3…` / `ftyp` / `OggS` /
`RIFF…WAVE` / `MAC ` / 裸 MPEG 帧），识别出什么就用什么写；认不出就**如实说"读不出文件头（文件可能不在本地）"**。
逐首日志多一段 `容器=flac ext=.flac（扩展名不符）`。

断言：第 53 轮 10 条，本机 **82/82**。
### 出包记录（v2.4.62 / 240）

| 项 | 值 |
|---|---|
| CI | **r179**（`dcb21c9`）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.62-dcb21c9-r179-ios-unsigned.ipa` · **3,399,225 B** · sha256 `ea19e2e9…019cac4f` |
| 主二进制 | 12,641,616 B · sha256 `2d641609b255f905…`（v2.4.61 是 `e3fbe5d5…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.62` / `CFBundleVersion 240` ✅ |
| 包内符号核对 | 「查看明细」「只重跑这些」「复制」「song-info \| 」都在 ✅（「未对齐」「title=」是 ≤15 字节的短字面量，Swift 内联进指令，探针查不到属正常） |
| 分发 | 飞书「音乐软件开发」群 02:46:32 已收到包 |

---

## iOS v2.4.62（240）· 2026-11-22 02:35（逐字段状态 + 逐首日志 + 未对齐清单 + 流式写盘）

老板的反馈：「有些是没有歌词内嵌成功的，有些内嵌成功了，有些歌曲没有专辑（这个有时候正常），
但是都显示是绿的」——绿点把五件事糊成一件。

### 一、逐字段状态（`SongFileTruth`）

歌名 / 歌手 / 专辑 / 封面 / 歌词，各自四种结论：

| 结论 | 含义 |
|---|---|
| `ok` | 文件里有，且和列表（封面/歌词则和旁车）一致 |
| `differs` | 文件里有，但是旧值（比如封面还是旧图） |
| `missing` | 应该有，文件里没有 |
| `empty` | 这一项本来就没有（没有专辑、没有歌词）——**不算问题** |

圆点只有**五个字段全 ok/empty** 才绿。编辑页「文件里现在是」每行带图标与中文说明。

### 二、逐首日志（`诊断/metadata.log`）

```
song-info | 晴天 | replaced | title=ok artist=ok album=ok cover=ok lyrics=missing | 歌词没写进文件
```

成功也记。下次发 `诊断.zip` 可以直接点名到字段。

### 三、写完回读校验

写完立刻从文件里再读一遍比对；writer 自报成功但读回来不一致 → 记失败（"以为写进去了"不会变成绿点）。

### 四、未对齐清单

弹窗多一个「查看明细（N 首）」：名单 = 歌名 + 原因 + 逐字段明细；可**整段复制**；可**只重跑这些**。

### 五、流式写盘

mp3 / flac 改成「写新标签 → 1MB 分块拷音频 → 体积校验 → 原子替换」，不再整首进内存
（02:14 那次真机峰值 815MB，`诊断/life.log` 实测）。

断言：本机 **72/72**（33 ID3 + 20 FLAC + 19 对齐判定）。
### 出包记录（v2.4.61 / 239）

| 项 | 值 |
|---|---|
| CI | **r178**（`e6245d4`）✅ logic-tests + build **一次过**（r177 红的那条旧断言已修） |
| 产物 | `JZ-Music-v2.4.61-e6245d4-r178-ios-unsigned.ipa` · **3,359,155 B** · sha256 `faf16590…be2583b5` |
| 主二进制 | 12,444,384 B · sha256 `e3fbe5d55604ef7f…`（v2.4.59 是 `8255c646…` → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.61` / `CFBundleVersion 239` ✅ |
| 包内符号核对 | 「检查文件对齐（封面/标签/歌词）」「正在检查文件对齐」「文件里现在是」「以文件为准（覆盖列表）」「文件已对齐」「只在旁车」「绿点」**全在** ✅ |
| 分发 | 飞书「音乐软件开发」群 02:11:36 已收到包 |

---

## iOS v2.4.61（239）· 2026-11-22 02:02（A 方案：文件是真相 + 对齐状态可见）

老板拍板「继续按 A 方案往下走」。这一版不含新格式，只把**口径**和**可见性**做出来。

### 一、谁说了算（写进代码与文档的硬口径）

| 层 | 角色 | 说明 |
|---|---|---|
| 音频文件里的标签 | **真相** | mp3 的 ID3、flac 的 Vorbis Comment + PICTURE、m4a 的 metadata |
| `Cover/` `Lyrics/` 旁车 | **缓存** | App 读得快、跨容器可用；丢了可以重建 |
| `downloads.json` | **路引** | 路径/收藏/来源/状态；显示仍读它，但可以用「以文件为准」一键覆盖 |

判定是纯函数 `DownloadCompanion.FileTruth.state(...)`，四种结果：
`inSync`（文件里就是这一套）/ `sidecarOnly`（只有旁车）/ `missing`（连图都没有）/
`unsupported`（容器写不了标签）。

### 二、看得见的三个地方

1. **下载页每行**：时长左边一个小圆点 —— **绿**=文件已对齐 · **灰**=只在旁车 · **橙**=没封面 ·
   **淡灰**=容器不支持。VoiceOver 读中文说明。
2. **「⋯」→ 检查文件对齐（封面/标签/歌词）**：只读扫全库（并发 4），结果写进记录、圆点立刻更新；
   弹窗报 `文件已对齐 X · 只在旁车 Y · 没封面 Z · 容器不支持 W`。
3. **编辑歌曲信息页**：新增「文件里现在是」—— 歌名/歌手/专辑/封面/歌词 原样列出（读文件，不是读记录），
   对照上面的输入框；按钮「以文件为准（覆盖列表）」把文件里的值覆盖到列表，并把文件里的图/词
   同步成旁车。**A 方案的"以文件为准"是能点到的，不是口号。**

写回成功时会顺手把该首标成"已对齐"，不用再跑一次检查。

### 三、顺带修掉的 r177 失败

`ios/SelfTest/main.swift` 里那条 `只能写旁车的容器：flac/ogg/wav` 是第 50 轮之前的口径；
这一轮拆成 `flac 也是能内嵌的容器` + `只能写旁车：ogg/wav`。r177 红的就是它。

断言：第 48/49 轮 33 条 + 第 50 轮 FLAC 20 条 + 第 51 轮对齐判定 7 条 = **60 条**，本机 60/60。
### 出包记录（v2.4.59 / 237）

| 项 | 值 |
|---|---|
| CI | **r176**（`42122a1`，run 44912493214）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.59-42122a1-r176-ios-unsigned.ipa` · **3,309,038 B** · sha256 `f78ac071…d48d3b61` |
| 主二进制 | 12,230,872 B · sha256 `8255c64680f698b9…`（v2.4.58 是 `490a62bb…` / 12,191,232 B → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.59` / `CFBundleVersion 237` ✅ |
| 包内符号核对 | 「把歌曲信息写进音频文件（封面/歌名/歌手/专辑）」「把现在显示的歌曲信息写进音频文件？」「正在写回歌曲信息」「歌曲信息已写回文件」**全在** ✅ |
| 分发 | 飞书「音乐软件开发」群 00:58:35 已收到包 |

---

## iOS v2.4.59（237）· 2026-11-22 00:47（同一个按钮：歌名/歌手/专辑/时长/封面/歌词一起写进文件）

老板在 v2.4.58 出包后立刻追问：

> 那现在是否可以同时把封面、歌名、歌手、专辑还有音频信息一起通过这个按钮写入音频文件，直接改动音频本地文件的信息。

### 一、怎么扩的

`DownloadCompanion.ID3Artwork`（只换封面）→ **`ID3Tags`**（整套字段）：

| 帧 | 内容 | 说明 |
|---|---|---|
| TIT2 / TPE1 / TALB | 歌名 / 歌手 / 专辑 | `Song` 上显示什么就写什么 |
| TLEN | 时长（毫秒） | 标准帧，播放器能读到 |
| APIC | 封面 | 仍是"前端显示的那张" |
| USLT | 歌词 | 有旁车 `.lrc` 就跟文件同步；没有就**不动**文件里已有的词 |

其余帧（年份 TDRC / 流派 TCON / 音轨 TRCK / 版权…）**原样搬**；音频体一个字节不改。
编码：v2.4 用 UTF-8；**v2.3 纯 ASCII 用 latin1，含中文一律 UTF-16 + BOM**
（v2.3 标准没有 UTF-8，硬写就是方块/乱码 —— 这条有断言钉着）。

### 二、不写"码率/格式"的原因

码率、容器、体积都不是标签，是从音频字节算出来的属性；写进备注字段只会让播放器里多一行
看不懂的字。时长（TLEN）是标准帧，所以写了。下载页那一行（`actualPort`/`actualNote`）
继续负责显示码率与格式。

### 三、顺带修好的一处口径

补料（`fillCompanion` 第 ⑤ 步）原来走 `embedMP3`/`embedM4A` **整条重建标签**（会抹掉
不认识的帧）。现在先走同一条 `writeTags`（保留未知帧），只有它判"处理不了"（v2.2 标签等）
才退回整条重建 —— 否则老板刚写回的年份/流派会被下一次补料抹掉。

### 四、断言

`ios/SelfTest/main.swift` 换新一节 **33 条**：字段往返（歌名/歌手/专辑/时长/封面/歌词）、
未知帧保留、音频体不变、只给封面时不动文字字段、空字段=不动、无标签新增、
v2.3 中文 UTF-16、v2.2 与 unsync 拒绝。本机 swiftc 6.0.3（WSL）实跑 33/33，CI 同样编译并跑。
### 出包记录（v2.4.58 / 236）

| 项 | 值 |
|---|---|
| CI | **r175**（`fe2085e`，run 44911569158）✅ logic-tests + build **一次过** |
| 产物 | `JZ-Music-v2.4.58-fe2085e-r175-ios-unsigned.ipa` · **3,297,081 B** · sha256 `e7b0cc1f…92d47086` |
| 主二进制 | 12,191,232 B · sha256 `490a62bb13f2c503…`（v2.4.57 是 `e2bc577b…` / 12,049,664 B → **不是空包**） |
| 包内版本 | `CFBundleShortVersionString 2.4.58` / `CFBundleVersion 236` ✅（pbxproj 4 处都改了） |
| 包内符号核对 | 「把封面写进音频文件（对齐内置封面）」「把现在显示的封面写进音频文件？」「正在写回封面」「封面已写回文件」「只写了旁车」**全在** ✅ = 新代码真进包了 |
| 分发 | 飞书「音乐软件开发」群 00:33:21 已收到包 |

---

## iOS v2.4.58（236）· 2026-11-22 00:17（封面写回音频文件：把"前端显示的那张图"写进文件本身）

老板在 IPA 交付群发截屏（文件 › JZ 音乐 › Download：`Cover 642 · Lyrics 638 · Music 662`）+ 一句：

> 我已经把导入的歌曲所有封面都替换内置了，那么本地的后台文件封面并没有和前端内置的对齐，我希望对齐，先把封面和歌曲对齐，自动把内置的封面下载下来替换原有文件中该歌曲的封面，如果该歌曲后台文件中没有封面那么直接添加进去并建联就行了。

### 一、为什么会"对不上"（两条路各走各的）

| 面 | 真实来源 | 什么时候写 |
|---|---|---|
| 前端显示 | 旁车 `Cover/<基名>.jpg`（`SongArtwork` 先读它，没有再走 `picURL` / `CoverResolver` 兜底） | 导入时 / 补料取到图时 |
| 音频文件内嵌 | mp3 的 ID3 `APIC` 帧 / m4a 的 artwork 元数据 | **只在下载完成或补料那一次** |

老板后来在「编辑歌曲信息」里换的封面只写了**旁车**（`MetadataCoverImage.writeSidecar`），
文件里内嵌的还是旧图、或者根本没有 —— 截屏里 `Cover 642 ≠ Music 662` 也说明有 20 首连旁车都没有。

### 二、这一版怎么对齐（两步一起做，不等"下次下载"）

1. **建联**：没有旁车 → 用 `song.picURL`（地址也没有就 `CoverResolver` 兜底链：酷我 rid → QQ 严格匹配 → iTunes）
   下到图就写 `Cover/<基名>.jpg`；
2. **写回**：把**同一张图**写进音频文件本身 —— mp3 只换 `APIC` 帧，m4a 换 artwork 元数据（passthrough 不重编码）。

| 约束 | 做法 | 为什么 |
|---|---|---|
| 不许顺手删歌词 | 只删/加 `APIC`，其余帧原样搬 | 老板库里 638 首有词，662 个文件跑一遍不能"对齐封面顺手清词" |
| 音频体一个字节不改 | 新标签 + 原文件标签之后的原始字节 | "能放"这件事不能赌 |
| 解析不了就不碰 | v2.2 / unsync / 扩展头 / footer / 帧长度越界 → `nil`，原文件保持 | 宁可不换，也不写坏能放的歌 |
| 失败保留原文件 | `.align-<uuid>` 临时文件 + 体积/ID3 头校验 + 原子替换 | 中途被杀也不留半截音频 |
| 不重复写 | 文件里第一张封面字节 == 目标图 → 跳过 | 662 首能省多少 IO 省多少 |

结果分六项报：**替换 / 新增 / 本来一致 / 没图 / 格式不支持 / 失败**；列表顶部有进度条与「停止」。

### 三、入口

| 场景 | 入口 | 做什么 |
|---|---|---|
| 把已经换过的那批一次对齐 | 下载页「⋯」→ **把封面写进音频文件（对齐内置封面）** | 全库跑一遍（并发 3，一拍一拍来） |
| 以后单首换封面 | 编辑歌曲信息 → 选图 → 保存 | 写完旁车**立刻**把这一首写回文件（后台，不挡关页面） |

### 四、断言与边界

- CI `logic-tests` 新增一节 28 条（v2.4 换封面/保留标题歌词/音频体不变 + v2.3 老标签 + 无标签新增 +
  v2.2 与 unsync 拒绝 + 空图不写），macOS 上全绿；本机 WSL swiftc 6.0.3 同样 28/28。
- flac / wav / ogg 这类容器**只写旁车**（没有可靠写法），会计进「格式不支持」。
### 出包记录（v2.4.57 / 235）

| 项 | 值 |
|---|---|
| CI | **r174**（`e232c73`，run 44898623312）✅ success，一次过 |
| 产物 | `JZ-Music-v2.4.57-e232c73-r174-ios-unsigned.ipa` · **3,259,060 B** · sha256 `0ab95f38…d2cf12` |
| 主二进制 | 12,049,664 B · sha256 `e2bc577baa21c734…`（与所有历史包**不同**，出包闸通过） |
| 包内版本 | `CFBundleShortVersionString 2.4.57` / `CFBundleVersion 235` ✅（pbxproj 4 处都改了） |
| 包内符号核对 | `DownloadRowSwipe` / `trailingOrder` / `renderedIDs` / `allIDs` / 「歌曲信息」✅ 都在；`删除下载`（原长按菜单那一条）**已消失** ✅ = 长按菜单真的下线了；「编辑歌曲信息」（编辑页标题）仍在 ✅ |
| 分发 | 飞书「音乐软件开发」群 21:55:51 已收到包 |

---
## iOS v2.4.57（235）· 2026-11-21 夜（下载页两个 bug：长按唤不出「歌曲信息」+ 一行两个删除键）

老板在 IPA 交付群连发一条 25 秒录屏（`11-21 21:16`，装的是 v2.4.56 / r173）和一张截屏（`21:35`）：

1. 录屏 + 一句「有部分歌曲无法通过长按唤出修改歌曲详细信息，但是其他歌曲可以正常长按唤出」；
2. 截屏 + 一句「现在每个歌曲都有两个删除键……把歌曲信息那个按钮换到左边那个删除键上」。

拍板：走 **B 方案** —— 编辑入口改成**显式按钮**，长按菜单整个下线；删除只留一个。

### 一、根因（两个，都是第 42 轮「交互懒挂载」的遗留）

**① 长按唤不出，不是「歌曲」的差异，是「行序号」的差异。**

左滑/长按不是无条件挂的，挂在 `armed` 集合上（`DownloadsTabView.swift` 的 `completedRow` →
`DownloadRowActions(enabled:)`，`if enabled` 才挂 `.contextMenu`）。而 `armed` 只由 `armVisibleRows()` 喂：

| 调用点 | 结果 |
|---|---|
| `.onAppear`（`visibleLimit = 8`） | 8 行预算里先给失败区 2 行（`failedQuota(8, …) = max(1, 8/4) = 2`）→ **只 arm 到前 6 首已下载** |
| `fillStep` | 第一句 `guard …, !PerfProbe.hadLongGap`：本轮只要出现过一次 >150ms 卡顿就整段停手。这台机器 662 首 + 第 44 轮后台补料并发 4，几乎必然已经为真 → **一次都没补、也就一次都没 arm** |
| `loadMore` | 这轮没被触发 |
| **`revealRowForCurrentSong()`（「定位」）** | 把 `visibleLimit` 从 8 一路撑到 **104**，**却不调用 `armVisibleRows()`** —— 全文件唯一一条「涨行数但不 arm」的路径 |

于是列表能显示 84 首（104 行预算 − 20 条失败记录，正是截屏与录屏里的「已显示 84」），
其中只有**前 6 首**挂了菜单。老板的录屏逐帧对得上（cv2 抽帧 + 行高亮/菜单面板特征）：

| 行 | 歌 | 按住 | 弹菜单 |
|---|---|---|---|
| 3 / 4 / 5 | 终会与你同行 / Head Above Water / 我恨明月不照我 | 433–533 ms | ✅ |
| 6 / 8 / 9 / 10 / 11 / 14 | 蔡健雅 / 冬眠 / 那天下雨了 / 庞麦郎 / 跳楼机 / 汪苏泷 | **833–1533 ms（全程静止）** | ❌ 只有高亮 |

按压时长 ≥0.8s 仍不出菜单，所以不是「按太短」，也不是「手指在滑」——**那几行根本没有挂交互**。

**② 一行两个删除键：同一行挂了两份 `.swipeActions`。**

`ForEach(paged.finished)` 里一份（旧的）、`DownloadRowActions` 里一份（第 42 轮搬进去时没删旧的），
SwiftUI 把两份都排了出来。两处调的是同一个 `downloads.remove(itemID:deleteFile:true)`
（删记录 + 删文件），所以两个键的功能**完全一样**，不是显示错位。

### 二、改动

- **新增 `DownloadRowSwipe`（`Models/DownloadItem.swift`）**：左滑按钮的顺序/文案/图标只定义一次。
  `trailingOrder = [.delete, .edit]` —— SwiftUI 尾侧按声明顺序**从右边缘往左**排，
  所以删除贴右边缘，「歌曲信息」落在它左边（老板指定：占原先多出来的那个删除位）。
  只有 `.delete` 是 `role: .destructive`，编辑是灰底（不再是两个红块）。
- **`DownloadRowActions`**：删掉 `.contextMenu`（长按菜单下线），只留一份 `.swipeActions`，
  按 `DownloadRowSwipe.trailingOrder` 做 `ForEach`。
- **`ForEach(paged.finished)`**：删掉重复的那份 `.swipeActions`。
- **arm 兜底**：新增 `.onChange(of: visibleLimit) { armVisibleRows() }`，让 `armed` 恒等于
  `paged.allIDs`；`armVisibleRows()` 改走新加的 `DownloadListPaging.renderedIDs(...)` /
  `DownloadPageSlices.allIDs`，不再在视图里另写一遍 `slices(...)`。
  「定位」那条路以后也不会漏 arm。
- 版本：`MARKETING_VERSION 2.4.57` / `CURRENT_PROJECT_VERSION 235`（pbxproj 4 处）+
  `build.gradle.kts` `versionCode 235 / versionName 2.4.57`。

### 三、门禁与断言

- 新断言 15 条：`tools/dev/r174_mini_assertions.swift`（本机 WSL 跑，**15/15 通过**）+
  同内容进 `ios/SelfTest/main.swift`（CI 第一道门）。钉住：只有一个删除键、歌曲信息在左、
  只有删除是破坏性、`armed` 与 `paged.allIDs` 同源、arm 只增不减、
  「8 行预算 → 失败 2 + 已下载 6」「104 行预算 + 20 条失败 → 已下载 84」这两条算账。
- `python tools/ios/check_pbxproj.py` ✅（240 对象 / 2 target）
- `python tools/ios/check_ui_hygiene.py` ✅（31 个界面文件）
- 本地全量 `run-selftest.sh`：`BUILD_EXIT=0`（词解密的 4 条 zlib 断言仍是本机桩的老问题，与本轮无关）

### 四、这一包请验证四条

1. 任意一行左滑，只有**一个**红色「删除」，它左边是灰色「歌曲信息」；
2. 点「歌曲信息」→ 编辑页（歌名/歌手/专辑/原文件名/封面）能打开；
3. 第 7 行往后、以及滚到「已显示 84」末尾随便挑一首，左滑都还能出这两个按钮（不再只有前 6 首）；
4. 编辑后保存：立刻关页、列表封面与信息都变（别把 v2.4.55 的修复改回去）。

---
### 出包记录（v2.4.56 / 234）

| 项 | 值 |
|---|---|
| CI | **r173**（`d16017c`，run 44882735611）✅ success，一次过 |
| 产物 | `JZ-Music-v2.4.56-d16017c-r173-ios-unsigned.ipa` · **3,255,642 B** · sha256 `5dbc459f…` |
| 主二进制 | 12,032,472 B · sha256 `36c517f89e80ad1d…`（与所有历史包**不同**，出包闸通过） |
| 包内版本 | `CFBundleShortVersionString 2.4.56` / `CFBundleVersion 234` ✅ |
| 包内符号核对 | 红心的无障碍标签「取消收藏」已**消失** ✅；「收藏」「我的收藏」仍在 ✅（收藏功能没被误删）；「编辑歌曲信息」「正在补全专辑/封面/歌词」仍在 ✅ |
| 分发 | 飞书「音乐软件开发」群 18:33:13 已收到包 |

---

## iOS v2.4.56（234）· 2026-11-21 傍晚（下载页去掉红心/收藏）

老板原话：「下载页的所有歌曲不需要放置爱心，收藏功能」。

- `DownloadRow` 删掉 `showsFavorite / isFavorite / onFavorite` 三个入参与右侧爱心按钮（含它的
  `Haptics.favorite()`、`withAnimation(Tokens.Motion.favorite)`、`library.toggleFavorite`）；
  `DownloadsTabView` 里因此不再需要 `@Environment(LibraryStore.self)`，一并撤掉。
- **收藏功能本身不动**：入口仍在「我的收藏」、搜索页、榜单、歌手页、歌单详情（`SongRow(showsFavorite: true)`），
  下载页只负责"我下载了什么"。
- 副作用（正向）：行右侧最宽的那个内嵌按钮没了，副行「歌手 · 专辑」多出宽度（配合上一轮 `layoutPriority(1)`）。
- 这是纯视图改动，没有新增纯逻辑，所以本轮不加迷你断言；门禁跑 `check_ui_hygiene.py`（31 文件 ✅）
  与 6 个改动文件 `swiftc -parse` ✅，编译由 CI 兜。

---

### 出包记录（v2.4.55 / 233）

| 项 | 值 |
|---|---|
| CI | **r172**（`b65fb0f`，run 44881228405）✅ success，一次过 |
| 产物 | `JZ-Music-v2.4.55-b65fb0f-r172-ios-unsigned.ipa` · **3,260,933 B** · sha256 `47c99f3e…4c08668` |
| 主二进制 | 12,056,104 B · sha256 `0bd38bb777132cf6…`（与所有历史包**不同**，出包闸通过） |
| 包内版本 | `CFBundleShortVersionString 2.4.55` / `CFBundleVersion 233` ✅（两处都改了） |
| 包内符号核对 | `markingCoverLanded` / `CoverLanded` / `layoutPriority` / 「已保存，正在补全专辑/封面/歌词」✅；`` `原文件名` `` 是 `LabeledContent` 标题（LocalizedStringKey，不落明文 cstring）——同现象见 v2.4.54 的「当前来源」「手填锁定」，源码在、CI 编译通过 |
| 分发 | 飞书「音乐软件开发」群 18:13:14 已收到包 |

---

## iOS v2.4.55（233）· 2026-11-21 傍晚（编辑歌曲信息三件事：封面不显示 / 保存不关页 / 看不到原文件名）

老板在 IPA 交付群发录屏（`11-21 17:54`，28 秒，装的是 v2.4.54 / r171）+ 三条要求：
① 手动改完歌曲信息点保存，**封面在编辑页明明加载出来了、保存后列表那一行还是音符占位**；
② **点保存后还停在编辑页**，"属实是用户体验不好"；
③ 编辑时**显示原文件名**，方便照着改。

### 一、根因（录屏逐帧 + 代码）

拿 cv2 把 28 秒录屏按 1fps 抽了 29 帧（本机有 cv2 / imageio_ffmpeg，不必再靠截图猜），关键三帧：

| 时点 | 看到什么 |
|---|---|
| t=2.0s | 列表行 `レイラ / 40mP miri · …` + **音符占位封面** |
| t=13.5s / 19.0s | 编辑页**有封面（落日图）**、专辑 `レイラ`，底部还写着「已保存，并按新名字补全了专辑/封面/歌词。」 |
| t=24.5s | 回到列表，同一行**封面仍是占位、副行仍被截成 `40mP miri · …`** |

| 现象 | 根因 | 位置 |
|---|---|---|
| 编辑页有图、列表行没图 | `SongArtwork` 的 `.task(id:)` 只认 `song.id#coverRevision`，而**真正换图的两条路径都不 +1 代次**：`MetadataMatcher.merge` 换 picURL、补料把图写进 `Cover/<基名>.jpg`。`ForEach` 里的行 identity 不变 → `.task` 从不重跑 → `@State image` 永远 nil。编辑页是**新视图**（跑一次就有图），所以只有它正常 | `Components.swift` `SongArtwork`、`MetadataMatcher.merge`、`DownloadManager.completeCompanion` |
| 磁盘有图也不刷新 | 行状态表 `rowFacts` 不是 `@Published`，补料写完封面重建后**没人通知列表重算取图指纹** | `DownloadManager.rowFacts` |
| 保存后停在原地 | `save()` 里 `await rematch(...)` 跑完**根本不 `dismiss()`**，只在表单底部写一句话；而"补全"其实只是**入队**，图还没落盘 → 老板看到的就是"一切都停在原地" | `SongMetadataEditor.save` |
| 专辑"看不到" | 数据没丢，是**被右侧音质小字挤没了**：`本地 · 无损 FLAC · 27.3 MB` 不限宽，把「歌手 · 专辑」压成 `40mP miri · …`（副行里那个 `·` 还在，说明专辑字段有值） | `DownloadsTabView.DownloadRow` |

### 二、改动（6 文件）

1. **`SongArtwork` 取图指纹**：`id#代次#picURL#本地旁车封面路径` 四段合一 —— 三个封面来源任一变化都重取，
   不再只靠"代次"这一个开关（老行也能自己换图）。
2. **`MetadataMatcher.merge`**：picURL 变了 → `coverRevision + 1`（同一张图再匹配**不**抖）。
3. **`MetadataMatcher.markingCoverLanded`（新，纯逻辑）+ `MetadataWriter.coverLanded`**：补料把图落盘后
   代次 +1、清 `coverStale`、**不加锁**（补料不算"用户换封面"），并写回四处快照。
4. **`DownloadManager`**：`rowFacts` 改 `@Published`（行状态表落地那一拍让列表重算指纹）；
   `completeCompanion` 在 `coverOK` 时调 `coverLanded`（`sameMetadata` 会跳过"元数据没变只是取到图"的情形，
   所以必须单独补一次）。
5. **`SongMetadataEditor.save()`**：改成**同步**——先把字段/自选封面写进列表 → **立刻 `dismiss()`** →
   联网匹配与补图补词全转后台；结果用列表页 `flash()` 轻提示回话（"已保存，正在补全专辑/封面/歌词"）。
6. **编辑页新增「文件」段**：只读显示**原文件名**（等宽字体、可选中），老板照着改；不显示/不允许改文件名
   （旁车 LRC/封面按基名关联）。
7. **`DownloadRow` 左列 `.layoutPriority(1)`**：「歌手 · 专辑」优先拿宽度，右侧音质/大小放不下时自己截断。

### 三、断言（`tools/dev/r172_mini_assertions.swift`，16 条全过）

picURL 变 → 代次 +1；同一张图再匹配 → 代次不动；`markingCoverLanded` → 代次 +1 / 清 stale / **不加锁** /
出处不变；手改专辑 → 锁住且自动匹配不覆盖；只改歌名 → 专辑仍可自动补；恢复自动 → 解锁。
另跑：`check_ui_hygiene.py` ✅ 31 个界面文件、`check_pbxproj.py` ✅ 240 对象、6 个改动文件 `swiftc -parse` ✅。

---

### 出包记录（v2.4.54 / 232）

| 项 | 值 |
|---|---|
| CI | **r171**（`7c6b12e`，run 44879256985）✅ success |
| 首次失败 | r170（`c3ddb6d`）：`Song.swift: cannot find type 'MetaProvenance'` —— 双 target 源文件不同步，已由 `7c6b12e` 拆出 `Models/SongMeta.swift` 修复 |
| 产物 | `JZ-Music-v2.4.54-7c6b12e-r171-ios-unsigned.ipa` · **3,254,053 B** · sha256 `44740822…f4d8a54d` |
| 主二进制 | 12,017,800 B · sha256 `907b845b347b26ad…`（与所有历史包**不同**，出包闸通过） |
| widget | `JZWidgets.appex` 162,952 B，与 r169 **完全一致**（`JZWidgets.swift` 不引用 `Song`，`Song/SongMeta` 被 dead-strip，属预期） |
| 包内符号核对 | `MetaProvenance` / `MetaSource` / `MetaField` / `SongMeta` / `MetadataMatcher` / `MetadataWriter` + 「补全信息」「编辑歌曲信息」「用现在的名字重新联网匹配」均在主二进制 ✅ |
| 分发 | 飞书「音乐软件开发」群 17:48:19 已收到包 |
---

## iOS v2.4.54（232）· 2026-11-21 深夜（导入歌：元数据联网匹配 + 手动编辑 + 补料队列）

老板两轮拍板（现象 → 根因）：
① 导入后封面 6/662、歌词 503/662；② 下载页副行写着「本地导入 · 无损 FLAC」，
被读成"歌手 = 本地导入、专辑 = 无损 FLAC"（实际是 `DownloadRow.subtitle` 的信息位错位，
`Song.singer/album` 从来是标签值）；③ 导入链路**从来没有联网匹配**这一步。

### 一、根因（代码 + 真机日志）

| 现象 | 根因 | 位置 |
|---|---|---|
| 封面 6/662 | 补料只认 `song.picURL`，导入时 `picURL = nil` → **0 次封面请求**；`Cover/` 那 6 个是内嵌封面抽的 | `DownloadManager.fillCompanion` / `fetchCoverData` |
| 歌词 503/662 | 662 条取词链同时开跑（无并发闸门），每首只试一次 + 8s 死线，失败不重试不落盘 | `startCompanionFill` |
| 歌手/专辑"像占位" | 下载页瘦行把"来源·音质·大小"放在了歌手位；v2.4.52 的同一页右边还是真歌手 | `DownloadsTabView.DownloadRow` |
| 元数据是假值 | 无 tag 时 `parseFileName` 固定按「歌手 - 歌名」拆，老板库里两种命名混着 → 拆反 | `NameMatch.parseFileName` |
| 改不了/补不了 | 没有任何"补抓/编辑"入口；重导按 hash 跳过，不会重触发 | — |

### 二、改动（699+/98−，13 文件 + 3 新文件）

1. **`Song` 加 `meta`（MetaProvenance）**：出处 `tag / filenameGuess / matched / manual / unmatched` +
   **字段级锁** + 命中 id + 置信分 + `coverRevision`；`Song.with(...)` 造新实例，`platformID` 永不变。
2. **`MetadataMatcher`（新，纯逻辑）**：A/B 两解（仅本地导入 + 猜的歌手才允许对调）→ 打分
   歌名 0.5 / 歌手 0.25 / 专辑 0.1 / 时长 0.15 → 硬闸门（歌名 ≥0.85、歌手不冲突、时长差 ≤8s）
   → 阈值 **≥0.85 自动写 / 0.6–0.85 待确认 / <0.6 留空**。
3. **`MetadataWriter`（新）**：唯一写回通道 —— 四处快照（downloads.json / 收藏 / 导入歌单 / 播放队列）+ 三处缓存
   （CoverImageCache 的 `file://` key、rowFacts、NowPlayingCenter 的封面判重）一起刷；播放器靠通知收。
4. **补料队列**：并发 **4** + 3 次退避（2/8/30s）+ 状态落盘（`companionState/Attempts/Reason`）+ **冷启动断点续抓**；
   导入只入队，不再 662 并发。
5. **封面**：匹配到的 albummid 图优先，失败再走 `CoverResolver`（酷我 rid → QQ 严格匹配 → iTunes 最后）。
6. **歌词**：本地导入歌补到 QQ songmid 后走**官方词（①b 位置不变，r74 顺序不动）**。
7. **B6**：下载页副行改回「歌手 · 专辑」，音质/大小移到右侧小字。
8. **手动编辑**：长按行 → Sheet（歌名必填 / 歌手 / 专辑 / 相册封面 / 重新匹配 / 恢复自动）；
   批量多选 → 只改歌手/专辑；改过的字段锁住，自动匹配不再覆盖。
9. **补全入口**：下载页「⋯ → 补全信息（未匹配 N · 缺封面 N · 缺歌词 N）」；**`诊断/metadata.log`** 每首一行。

### 三、自测

- 纯逻辑（WSL swiftc，`tools/dev/r2k4d54_mini_assertions.swift`）：**36 条断言全绿**
  （A/B 拆解 4 / 打分 7 / 阈值边界 4 / 硬闸门 3 / 写回锁定 5 / 手动编辑 6 / 封面代次 1 / 恢复自动 3 / 其它 3）。
- 真机前实测（同一份源码在 Linux 跑真实 QQ 搜索）：
  `Avril Lavigne / When You're Gone` → **auto 0.95（A/B 对调命中）**；
  `到此为止 / 徐佳莹` → auto 0.95；`炎 / LiSA` → auto 0.88；
  `Converted with FlexClip`（AI 剪辑产物）→ **reject（不误配）**。
- `python tools/ios/check_pbxproj.py` / `check_ui_hygiene.py` 均通过；3 个新文件已注册进 pbxproj 与 CI 逻辑测试清单。

### 四、没动的东西（回归口径）

- 下载页 **首帧 8 行 + 分块补行**（`DownloadListPaging` 未改）；行内只多了右侧一个小 VStack，
  缺口计数延后 1.2s 且在线程池里查，不进首帧。
- 播放链（≤320k / 同曲换源 / 占位闸门）**一行未动**；`AudioPlayer` 只加了"元数据写回"的接收方法。
---

## iOS v2.4.53（231）· 2026-11-21 晚（下载 Tab：首帧压到 8 行 + 分块补行 + 交互懒挂载）

老板真机（v2.4.52 / 230，`诊断/perf.log` 六次）：
`t0→t1=507–813ms`、`maxGap=676–952ms`、`rows=80`、`file=0 / fallback=0 / art=5`。
**耗时全在"页面插入 + 首屏行构建"**（80 行 ≈ 7–10ms/行），磁盘/封面/逐行列目录已被排除。

### 出包（v2.4.53 / 231）

| 项 | 值 |
|---|---|
| CI | **待跑**（本轮只做本地提交，push / 触发 CI / 发群由老板侧执行） |
| 产物 | 待 CI 产出 `JZ-Music-v2.4.53-<sha7>-r<run#>-ios-unsigned.ipa` |
| 包内 | `2.4.53 (231)`（`project.pbxproj` 4 处 + `build.gradle.kts` 同步） |
| 分发 | 待老板 push 后自动发群 |

### 一、根因（真机 perf.log 实测，不是推算）

| 观测 | 数值 | 说明 |
|---|---|---|
| `t0→t1` | **507 / 554 / 573 / 598 / 604 / 813 ms** | 点按钮 → 页插入 + 首屏行建完 |
| `t0→t3` | 与 `t0→t1` 几乎相等 | 页面"出现"那一刻就是建行建完那一刻 |
| `maxGap` | **676 / 697 / 724 / 787 / 805 / 952 ms** | 主线程最长阻塞（老板体感的"卡死"） |
| `rows` | 80 | 上一版的首屏行数 → 约 7–10ms/行 |
| `file` / `fallback` / `art` | 0 次 / 0 次 / 5 次 | 磁盘、逐首列目录、封面都已排除 |

`maxGap` 比 `t0→t3` 还大 100–350ms，说明**首帧之后还有一段阻塞**（List 首次布局 + 首次进页的 0.22s 淡入逐帧重算）。

### 二、改了什么（按老板拍板的修正方案，七条）

| # | 改动 | 位置 |
|---|---|---|
| 1 | **首帧只建 8 行**（不是 80），之后每拍 +4 行补到 80；一旦本轮出现过 >150ms 长停顿就停止自动补，交给「继续加载」 | `DownloadsTabView.swift` / `DownloadItem.swift`（`firstFrame` / `fillTarget` / `fillChunk` / `nextFillLimit`） |
| 2 | **页面插入再推迟一拍**：点 Tab 只改选中态（栏动画先走），下一拍才 `visited.insert` + `shownTab`；并去掉 `\|\| router.tab == tab` 的兜底（它才是"点下就建页"的真凶） | `RootTabView.swift`（`shownTab` / `reveal(_:)`） |
| 3 | **去掉 `.id(item.id.uuidString)`**：行 identity 直接用元素自身的 `UUID`，`ScrollViewReader` 也改认 UUID（`SongLocator` 加 UUID 重载） | `DownloadsTabView.swift` / `NowPlayingLocate.swift` |
| 4 | **`swipeActions` / `contextMenu` 懒挂载**：只给"露过脸"的行挂（`armed` 集合），且与 `visibleLimit` 在同一次状态变更里更新，不额外多一次整页渲染 | `DownloadsTabView.swift`（`DownloadRowActions`） |
| 5 | **行视图瘦身**：下载页专用 `DownloadRow`（封面 48 + 歌名 + 副行 + 时长 + 红心），去掉平台胶囊与名次槽那一组布局修饰 | `DownloadsTabView.swift`（`DownloadRow`） |
| 6 | **打点补全**：`t0→选中` / `t0→t1` / `t0→t2`（body 求值）/ `t0→t3` / `t0→首行` + `evals`（body 求值次数），并把 `t1→t2` 那个恒为 `-` 的口径改掉 | `DownloadManager.swift`（`PerfProbe`）/ 各视图调用点 |
| 7 | 保留 P0-3 行状态预计算 / P0-4 按 id 失效 / P1-1 目录索引（真机 `file=0/fallback=0` 已证明有效） | 未改动 |

另外两条配套：
- **「继续加载」步长 80 → 24**（真机 7–10ms/行，一次加 80 行就是 600ms 卡顿）；
- **下载页不做首次淡入**（`FirstVisitReveal` 的 0.22s 会让重页逐帧重算，是 `maxGap` 比 `t0→t3` 大的来源之一）；
- 失败区配额补边界：首帧只有 8 行时，失败区最多 2 条（否则 245 条失败会把歌全挤出首屏）。

### 三、自测

| 项 | 结果 |
|---|---|
| 新增纯逻辑断言（r169 mini harness） | **21 / 21 通过** |
| 官方 SelfTest（CI 同款文件清单） | 编译通过（`BUILD_EXIT=0`；运行仍止步于既有的 zlib 桩 4 条，非本轮引入） |
| `check_ui_hygiene.py` / `check_pbxproj.py` | ✅ / ✅ |
| 语法解析（`swiftc -parse`，9 个文件） | ✅ 全通过 |

### 四、装包后的验收（看 `诊断/perf.log` 下一行）

- `t0→t1` **≤150ms**、`maxGap` **<100ms**、`rows` ≤15（首帧 8 行）；
- 回发现再进下载页仍接近 0（保活路径没被破坏）；
- 662 行滚动到底能继续加载（每次 +24）；左滑删除 / 多选 / 重试正常；
- 按钮"变小 / 标签重叠"不再出现（建页不再占住动画帧）。

## iOS v2.4.52（230）· 2026-11-21 晚（下载 Tab 首屏：分页 + 行状态预计算 + 切页移出动画事务）

老板（11-21 15:40 录屏，下载页 **662 首 · 26.47 GB**）："本地导入到几百上千首后，点「下载」Tab 卡 2–3 秒"，
并给了一条线索——"点「下载」那一瞬间，底部 Tab 栏里那个「下载」按钮会明显变小一下"。

### 出包（v2.4.52 / 230）

| 项 | 值 |
|---|---|
| CI | **待跑**（本轮按老板要求只做本地提交，push / 触发 CI / 发群由老板侧执行） |
| 产物 | 待 CI 产出 `JZ-Music-v2.4.52-<sha7>-r<run#>-ios-unsigned.ipa` |
| 包内 | `2.4.52 (230)`（`project.pbxproj` 4 处 + `build.gradle.kts` 同步改） |
| 分发 | 待老板 push 后自动发群 |

### 一、根因（本机微基准实测，脚本 `.build/bench_download_tab.swift`，Swift 6.0.3 / N=662）

| 量什么 | 实测 | 结论 |
|---|---|---|
| `downloads.json` 全量解码（662 条 / 495 KB） | **9.6 ms** | 只在启动发生一次，**不是**卡顿来源 |
| 一次 body 的 6 遍全量扫描 | **0.3 ms** | 可忽略 |
| 662 次 `firstIndex`（O(N²)） | **0.4 ms** | 可忽略 |
| 662 次 `fileExists` | **0.3 ms** | 可忽略 |
| 662 次体积格式化 | **1.0 ms** | 可忽略 |
| **每首列一次目录（662 个文件）** | **2278 ms** | ⚠️ 唯一到秒级的磁盘口径（单次 3.4ms） |

**根因不是"数据重算"，是"整页视图重建"**：切 Tab 时 `DownloadsTabView` 首次插进 `RootTabView` 的 ZStack，
而这次插入发生在**切 Tab 的同一个动画事务里**（`JZTabBar` 的 `withAnimation` + ZStack 上的 `.animation(value: router.tab)`）——
662 行已下载 + 245 条失败记录的 `List` 必须在动画第一帧之前建好，主线程被占死；
底部栏自己的按压回弹/胶囊弹簧停在中间帧，就是老板看到的"按钮变小一下"。

### 二、改了什么（六项，全部按老板拍板的 P0-1…P1-1）

| # | 改动 | 位置 |
|---|---|---|
| P0-1 | 页面插入移出切 Tab 的动画事务：`withAnimation` 只包栏自身（改成栏上的 `.animation(_:value:)`），ZStack 不再按 `router.tab` 做动画 | `JZTabBar.swift` / `RootTabView.swift` |
| P0-2 | 下载页首屏只建 80 行（失败区最多占 1/4，正在下载全显示），滚到底/点「继续加载」追加 80 行，带"已显示 N / 总 M"反馈与搜索未加载提示；左滑删除/多选/重试全部保留 | `DownloadsTabView.swift` / `DownloadItem.swift`（`DownloadListPaging`） |
| P0-3 | 行状态后台预计算：`[song.id: (filePath, coverPath)]`，目录只列一次，渲染路径零磁盘 | `DownloadManager.swift`（`rowFacts`）/ `DownloadItem.swift`（`DownloadRowFacts`） |
| P0-4 | `items.didSet` 不再 `removeAll()`：按签名（状态/路径/文件名）只摘掉真变了的歌 | `DownloadManager.swift` |
| P1-1 | `findExistingAudioFile` 建基名索引 + 5 秒 TTL，写盘/删除/导入后主动作废 | `DownloadManager.swift` / `DownloadItem.swift`（`DownloadFileIndex`） |
| 打点 | t0 点按钮 → t1 页插入提交 → t2 body 求值 → t3 列表首帧；t4 封面查询次数、t5 逐首列目录次数、t6 主线程最大停顿（100ms 看门狗），写 `诊断/perf.log` | `DownloadManager.swift`（`PerfProbe`）/ 各视图调用点 |

**没有动**（老板的硬约束，也是 v2.4.48 的成果）：`persist` 后台写 + 0.6s 节流、`localFileCache`/`localCoverCache` 内存缓存、
`CoverImageCache` 后台降采样解码；没有把 `List` 换成 `LazyVStack`；没碰发现页/歌词/播放链路。

### 三、自测

| 项 | 结果 |
|---|---|
| 新增纯逻辑断言（r168 mini harness） | **27 / 27 通过**（分页预算 15 条 / 目录索引 7 条 / 缓存签名 5 条） |
| 官方 SelfTest（CI 同款文件清单） | 编译通过；运行在本机 WSL 仍止步于「歌词解密 zlib 桩」那 4 条既有失败（与上一轮相同，非本轮引入） |
| `check_ui_hygiene.py` | ✅ 30 个界面文件 |
| `check_pbxproj.py` | ✅ 231 个对象 / 2 个 target |
| 语法解析（`swiftc -parse`，8 个改动文件） | ✅ 全通过 |

**待真机补最后一格**：装这一包后点一次「下载」，把 `诊断/perf.log` 里那行 `tab=downloads …` 带回来。
读法：`t0→t1` 慢 = 容器/动画；`t1→t2`/`t0→t3` 慢 = 整页构建；`fallback` 几十上百 = 逐行碰磁盘。

## iOS v2.4.51（229）· 2026-11-21 晚（导入：先抢进自己的暂存再解析 —— 修掉"全选 664 首、245 首失败"）

老板："我在导入歌曲的时候，系统层面有 600 多首歌，但是导入后有 200 多个导入失败。"

### 出包（v2.4.51 / 229）

| 项 | 值 |
|---|---|
| CI | run **#167**（`edf2c38`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.51-edf2c38-r167-ios-unsigned.ipa` · **3,033,299 B** · sha256 `7840d4a1133cb551df311d5afe8b8d2fd10009ad2f69abccdce00341e71d67c2` |
| 包内 | `2.4.51 (229)` · 主二进制 **11,240,080 B / `d93df5d8…`**（r166 是 `02c13c9c…`，不同 ✅） |
| 包内核对 | `ImportStaging` / `停止抢取` / `抢取失败` / `没赶上` / `读不到文件内容` / `一次选 150 首以内` 都在包里 |
| 分发 | 飞书群已收到（15:25:50）· `releases/` 已留档 |

### 一、根因（`诊断/import.log` 实证，两轮都是同一堵墙）

老板 14:34 那轮全选 Light Player 的 **664 首（约 27 GB）**，结果 `导入 419 · 不支持 3 · 读取失败 245`。
拿到的证据链：

| 证据 | 数字 |
|---|---|
| 崩点 | **第 59 秒**（13:32 那轮 v2.4.46 也是第 59 秒） |
| 崩点前 | 444 / 419 首，**0 失败** |
| 崩点后 | 219 / 244 首，**全失败**，每首 ~70 ms 就失败 |
| 第一条失败的系统原文 | 「未能打开文件…**因为它不存在**」（ENOENT，不是空间、不是权限） |
| 设备剩余空间 | **303.15 GB**（512 GB 机）→ 不是写满 |
| 内存 | 71 → 200 MB 平稳，无崩溃、无 jetsam |
| Core Audio 兜底 | **0 次成功**（连文件头都打不开） |
| 两轮失败集合 | 219 首完全重合、第 2 轮多 25 首（第 2 轮更慢→59 秒内少跑 25 首） |

**根因：系统选择器 `asCopy: true` 的副本放在 App 的 `tmp` 里，iOS 约 1 分钟后会清掉它（前台也清）。**
我们按「整文件 SHA-256 → AVURLAsset 读时长 → copyItem」逐首跑，664 首要 ~95 秒，必然跨过这条线；
清理之后手里那批 URL 全指向空气，于是 245 首统一报"读不出时长"。**歌本身是好的**——老板实测
《张杰 - 天下》（50.1 MB）单导秒进、111 首一批全进，与此完全吻合。

### 二、改了什么

| # | 改动 | 为什么 |
|---|---|---|
| 1 | 回调一进来先 **copy 进 `Documents/ImportStaging`**（同卷 APFS 克隆，几百个文件几秒），再算哈希/时长/入库 | 抢完之后系统清 tmp 与我们无关了；解析不再受 1 分钟窗口约束 |
| 2 | 抢取阶段带 **40 秒预算** + **连续 5 个 ENOENT 即停**（`ImportGrabRules`，纯逻辑） | 不许空转 245 次；停下来把实话写进报告 |
| 3 | 失败原因写**系统原话**（`domain/code + localizedDescription`），不再统一写成"读不出时长" | 上一轮就是这句话把 ENOENT 藏了两轮 |
| 4 | 入库用 `moveItem`（同卷改名），跨卷退回 `copy + 删暂存` | 少一次整文件拷贝，自选保存位置在 iCloud 时也不会坏 |
| 5 | 报告新增「**没赶上 N 个（系统清理了临时副本）**」+ 建议一次选 150 首以内 | 失败要说清是哪一类，并给下一步 |
| 6 | 修掉旧实现里 **667 次 `startAccessingSecurityScopedResource` 从不 stop** 的令牌泄漏（展开改成开一次/抄一次/立刻关） | 沙盒扩展配额是有限资源，不能这么占 |
| 7 | 进度分「**正在取回** x/y」与「**正在导入** x/y」两段 | 抢取与解析各自计时，否则数字会突然跳回 1/664 |
| 8 | `ImportStaging` 加进 `browserHiddenNames` | 暂存目录不能出现在导入浏览器/全容器扫描里 |

### 三、断言

`tools/dev/r167_mini_assertions.swift` **22/22**（时间预算 39.9/40/75 秒、连续 4/5 个不存在、
ENOENT 码 4/260 vs EACCES 257、两种文案、暂存目录隐藏）；
`ios/SelfTest/main.swift` 新增 19 条（CI 跑，logic-tests 绿；本机 WSL 的 zlib 桩让全量自测停在前面的歌词解密，属已知）；
`check_ui_hygiene.py` / `check_pbxproj.py` 通过；改动文件 `swiftc -parse` 通过。

### 四、待老板实机验证三件事

1. **一次全选 664 首**（Light Player 整个文件夹）→ 预期不再卡在 419 首，进度先「正在取回」再「正在导入」；
2. 若还有失败，把 `文件 › JZ 音乐 › 诊断` 里的 **`import.log`** 发群 —— 这一版每条失败后面都有系统原话，
   一眼能分"文件不存在 / 没权限 / 真的坏"；
3. 111 首那种小批仍然正常（回归）。

---

## iOS v2.4.50（228）· 2026-11-21 晚上（下载页多选：全选 + 批量删除）

老板："给下载 tab 加一个可以多选的按钮，支持批量处理，多选后支持全选进行删除等操作。"

### 出包（v2.4.50 / 228）

| 项 | 值 |
|---|---|
| CI | run **#166**（`321cbf4`）· logic-tests ✅ · build ✅ · **出包闸 ✅**（r165 是同一功能的首次提交 `7812e6b`，发现批量操作条会被迷你条盖住，取消后 amend 重跑，未发包） |
| 产物 | `JZ-Music-v2.4.50-321cbf4-r166-ios-unsigned.ipa` · **3,026,270 B** · sha256 `96a77eab1e2895ad108b0d83b8466a8fe4596cc378e9e1c653e8b0fafd6b196e` |
| 包内 | `2.4.50 (228)` · 主二进制 **11,215,632 B / `02c13c9c…`**（r164 是 `0df2f2b1…`，不同 ✅） |
| 包内核对 | 「选择要处理的歌」「删除选中的」「删除（文件一起删掉）」都在包里 |
| 分发 | 飞书群已收到（14:31:46）· `releases/` 已留档 |

### 交互

| 位置 | 行为 |
|---|---|
| 顶栏右侧新增 **☑️ 多选** 按钮（`checklist` 图标） | 进入多选态；此时右上变成「全选 / 取消全选」+「完成」 |
| 多选态点任意一行 | 勾选 / 取消（已下载行不再播放；红心临时隐藏，避免和"点整行勾选"抢手势） |
| 底部操作条 | 「已选 N 首」+ **删除**（空选时禁用）；删除前弹确认"文件一起删掉、删了找不回来" |
| 删除执行 | 正在下载的先叫停（否则记录删了任务还在跑），再删记录 + 音频 + 歌词/封面旁车 |
| 全选的语义 | 只作用于**当前可见**（受搜索过滤）的行；已经全选再点 = 取消这些；搜索过滤掉的其它选择**保留**不动 |
| 条目变化 | 删歌/导入后自动清理已消失的选择，不会"删到看不见的东西"；列表清空时自动退出多选 |

### 实现要点

- 勾选逻辑抽成纯 `enum BatchSelection`（`isAllSelected` / `togglingAll` / `toggling` / `pruning`），
  视图只负责画 —— CI 能钉语义（尤其"取消全选只移除可见项"这条）；
- `SongRow` 增加可选参数 `isSelected: Bool?`：nil = 平时不占位，非 nil = 显示勾选圈；
  无障碍提示随之变（"轻点播放" → "轻点选择 / 取消选择"）；
- 正在下载 / 失败两种行（不是 `SongRow`）在 `rowHeadline` 里加同一个勾选圈，并给整行 `onTapGesture`。

### 断言

`tools/dev/r166_mini_assertions.swift` **12/12**；`ios/SelfTest/main.swift` 新增 10 条（CI 跑）；
`check_ui_hygiene.py` / `check_pbxproj.py` 通过；改动文件 `swiftc -parse` 通过。

---

## iOS v2.4.49（227）· 2026-11-21 晚上（系统选择器回到导入主入口；选择器的临时副本自动清掉）

### 出包（v2.4.49 / 227）

| 项 | 值 |
|---|---|
| CI | run **#164**（`fe414c7`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.49-fe414c7-r164-ios-unsigned.ipa` · **3,001,263 B** · sha256 `87bde3d5ae4a852a471bbab5e6e7be5bc5f549bf3cdc4a6f4c6a2a62f6f046e1` |
| 包内 | `2.4.49 (227)` · 主二进制 **11,056,656 B / `0df2f2b1…`**（r163 是 `38789093…`，不同 ✅） |
| 包内核对 | 「选择文件导入」「从「文件」里选（推荐这条）」「从「JZ 音乐」文件夹导入」「导入本地音乐（选择文件）」都在包里 |
| 分发 | 飞书群已收到（14:14:08）· `releases/` 已留档 |

### 一、先纠错：v2.4.48 的归因错了

两件事必须记下来，免得下次又照错的结论做产品：

1. 上一版我在 CHANGELOG/回复里写"系统选择器在这台机器上没修好"，并据此把它降级成「其他方式」——
   **老板实测是用系统选择器导成功的**。所以那个结论是错的，已按他的口径改回来；
2. r162 那次"点击打开没反应"，也不能再归因给"选择器死了"。最可能是 **`asCopy: true` 正在复制文件**：
   系统会先把选中的文件复制进 App 的 `Documents/Inbox` 或 tmp，大文件/一次选几十首要等几秒到几十秒，
   这段时间界面看着像僵住 —— 表现就是"点了没反应"。

**这版把系统选择器放回主入口**：
- 下载页空态的大按钮「导入本地音乐」→ **直接弹系统文件选择器**（一步到位）；
- 三个点菜单第一项「导入本地音乐（选择文件）」→ 同样直接弹（菜单收起后延迟 0.3s，避免抢帧）；
- 「从「JZ 音乐」文件夹导入…」降为备用（菜单第三项 / 导入面板第二段），不再是主路径；
- 界面上写明用法：点「打开」后如果像没反应，是系统在复制，**等它一下、别反复点**，一次十几首最稳。

### 二、顺手解决"一份歌占两份空间"

`asCopy: true` 的流程是：系统复制 → `Inbox`/tmp → 我们再复制进 `Download/Music`。
导入完成后新增清理：`isPickerStagingFile` 只在 **`Documents/Inbox/`** 与 **`NSTemporaryDirectory()`**
两个前缀下删掉那份临时副本；用户在 `文件 › JZ 音乐` 里自己的文件绝不碰（这一条写成注释钉在代码里）。

### 三、下次"没反应"能自己说清

`诊断/import.log` 现在会记「picker: 用户点了「选择文件导入」」→「picker: 已呈现」→「picker: 回调 N 个」，
每行都有时间戳：点「打开」到回调之间隔了多久，一眼能算出来。如果下次又"没反应"，把这个 log 发我，
就能区分"根本没回调"（系统层）还是"回调等了 30 秒"（复制慢）。

### 断言

本轮只动入口与清理逻辑（无新增纯逻辑），沿用 r165 的 14 条 `ByteText` + r164 的 9 条导入文案断言；
`check_ui_hygiene.py` / `check_pbxproj.py` 通过；改动文件 `swiftc -parse` 通过。

---

## iOS v2.4.48（226）· 2026-11-21 晚上（导入：系统选择器降级为"其他方式"；下载页卡顿；体积改自适应 GB/MB/KB）

老板三条反馈：① "导入功能又退化回原来的样子，点击打开没反应"；② "打开下载 tab 或者导入的时候会卡一下"；
③ "把下载那里的内存显示改成自适应单位"。

### 出包（v2.4.48 / 226）

> **更正（见 v2.4.49）**：本节"系统选择器从来没修好"的结论是错的 —— 老板实测用系统选择器导成功过。
> v2.4.49 已把选择器放回主入口。

| 项 | 值 |
|---|---|
| CI | run **#163**（`36a94dc`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.48-36a94dc-r163-ios-unsigned.ipa` · **2,995,423 B** · sha256 `2a1e6747779a539aa9fc0399fce24e8575bc255fcc175e0653e1d88a7a98f2d2` |
| 包内 | `2.4.48 (226)` · 主二进制 **11,020,544 B / `38789093…`**（r162 是 `b1764647…`，不同 ✅） |
| 包内核对 | 「打开「文件」App（去放歌）」「其他方式：系统文件选择器」「正在扫描「JZ 音乐」」都在包里 |
| 分发 | 飞书群已收到（14:05:10）· `releases/` 已留档 |

### 一、"又退化了"其实是：**系统选择器从来没修好，而它一直在界面上**

先把事实摆清楚（`git diff r161 r162 -- ios/` 只有 5 个文件，**没有一处碰过选择器或浏览器**）：
v2.4.46 能用的是**内置文件夹列表 / 共享进来**两条路；v2.4.47 那次改的是"失败原因文案 + 时长兜底"，
不涉及入口。但导入面板里一直留着「还是用系统文件选择器…」，点进去还是那个 4 轮都没通的按钮
（`.fileImporter`、UIKit 模态、`asCopy: true` 全试过，全是"点了不回调"）→ 看起来就像"又退化了"。

**这版的处置**：把它从主位置挪到最下面的「其他方式：系统文件选择器…」，并明写
"这条依赖系统选择器，点「打开」没反应是这台机器上系统没把结果交回来，不是文件的问题"。
同时把主路径做到不用找路：
- 新增 **「打开「文件」App（去放歌）」** 按钮（`shareddocuments://`）——放歌少一步；
- 空目录时的文案改成一句话给两条路（放进 `文件 › JZ 音乐` / 长按 →「共享」→「JZ 音乐」）；
- 顶部说明同样写清这两条路。

### 二、卡顿：找到三处主线程上的重活（都是这次才修的）

| # | 位置 | 原来 | 现在 |
|---|---|---|---|
| 1 | `DownloadManager.appendOrUpdate` → `persist()` | **每次**条目变化都在主线程 `JSONEncoder().encode(items)` + 原子写整个 `downloads.json`。导入 100 首 = 100 次全量编码 + 100 次写盘，列表越大越卡 | 节流（0.6s 内合并成一次）+ 编码/写盘挪到后台串行队列；删除条目与进后台/退出前 `flushPersist()` 立刻落盘 |
| 2 | `localFileURL` / `localCoverURL` | 下载页**每一行封面**都会调：线性扫 `items`（O(N)）+ 1–3 次 `fileExists` → N 行就是 O(N²) + 上千次磁盘 stat | `song.id → 路径` 两级缓存，`items` 的 `didSet` 里自动失效；命中时只做一次 `openScope` |
| 3 | `CoverImageCache.image(forFile:)` / `image(for song:)` | 从行的 `.task`（主线程）里同步读 jpg + 降采样；`image(for song:)` 还用 `UIImage(data:)` 全尺寸解码 | 读盘 + 降采样 `Task.detached`，统一走降采样（顺带省内存） |

另外导入浏览器：目录扫描 + 每个文件的体积 `stat` 从 body/主线程挪到后台（`scan` + `scanToken` 防串），
体积在扫描时就存进 `Entry`，滚动/重绘不再碰磁盘。

### 三、体积单位：>1GB 用 GB，<1MB 降级（升级同理）

新增 `ByteText.human(_:)`：≥1GB → `GB`（两位小数，整数不显示 `.00`）、≥1MB → `MB`（一位）、
≥1KB → `KB`（整数）、否则 `B`。替换了四处各写各的 `%.1f MB`：
- 下载页头部「N 首 · 体积」（原来永远 MB）；
- 下载/导入行副标题 `DownloadItem.sizeText`（**原来 <1MB 直接返回空串**，现在给 KB）；
- 下载面板的体积预估 `DownloadGuard.sizeText`；
- 导入浏览器里的文件体积。

### 断言

`tools/dev/r165_mini_assertions.swift` **14/14**；`ios/SelfTest/main.swift` 新增 11 条（CI 跑）；
`check_ui_hygiene.py` / `check_pbxproj.py` 通过；7 个改动文件 `swiftc -parse` 通过。

---

## iOS v2.4.47（225）· 2026-11-21 下午（导入：失败原因写在弹窗里；时长读不出时用 Core Audio 兜底）

老板反馈：导入通了，但**有些歌导入失败**；并问「重复导入会不会又进一遍」「全选会不会自动只导音乐文件」。

### 出包（v2.4.47 / 225）

| 项 | 值 |
|---|---|
| CI | run **#162**（`c42e071`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.47-c42e071-r162-ios-unsigned.ipa` · **2,983,285 B** · sha256 `cc6c578c6224d62169ec23bfef52c8875558b2dfa0f6cabd92c4ac146e97bdb5` |
| 包内 | `2.4.47 (225)` · 主二进制 **10,962,888 B / sha256 `b1764647…`**（r161 是 `284bd710…`，不同 ✅） |
| 包内核对 | 「系统本身没有解码器」「认不出这些文件的容器」「Core Audio 兜底成」「读不出时长（可能没下载完」都在包里 |
| 分发 | 飞书群已收到（13:49:27）· `releases/` 已留档 |

### 一、回答两个问题（代码口径）

**1. 已经导入过的歌会不会再导一遍？不会，有两道闸**（`DownloadManager.importAudioFiles`）：

| 闸 | 判据 | 结果 |
|---|---|---|
| 同文件 | 文件字节 SHA-256 相同（分块读，几百 MB 不吃内存） | 计入「跳过同文件 N 个」，不落盘 |
| 同一首 | `FavoriteRules.isSameRecording`（歌手 + 歌名 + 时长容差，认译名/连字符差异） | 已有音质 ≥ 新的 → 计入「跳过重复歌曲」；新的更高 → **替换掉低音质那条**（老板 2026-11-21 定的"同曲留最高音质"） |

同一批里重复的文件也算（导入成功后立刻进 `known`）。两个前提要说清：① 只跟**下载列表里还在的**记录比 —— 把那条记录删了再导，会重新进来；② 下载来的记录 `contentHash = nil`（还没算过哈希），跨"下载 → 导入"只靠第二道闸。

**2. 全选会不会自动只导音乐？会。**
- 内置浏览器里，非音频文件**根本不会出现在列表**（`ImportRules.browserKind` 把 `.lrc` / 图片 / `.json` / 压缩包判成 `.other` 直接过滤），点「全选本页」只选 `.audio`；
- `ape / wma / dsf / ogg / opus / tta` 这类"是音频但 iOS 没解码器"的会**列出来但灰掉、选不了**，并写明原因；
- 「扫描整个 JZ 音乐」只取 `ImportRules.playableExtensions`（mp3/m4a/m4b/aac/flac/wav/aiff/aif/caf/alac）；
- 系统选择器那条路（`asCopy`）允许选任意文件，这类会在结果里记为「不支持 N 个」，未知扩展名还会**按文件头嗅探**（mp3/flac/m4a/wav），改了名的照样能导。

### 二、这次改了什么（针对"有些歌导入失败"）

1. **失败原因直接写进弹窗**（以前只有文件名，看不出为什么）：新增 `ImportReport.failureReasons`，
   弹窗现在长这样——
   ```
   导入 12 首 · 跳过同文件 3 个 · 不支持 2 个 · 读取失败 1 个
   不支持（ape/wma）2 个：A.ape、B.wma
   这些格式 iOS 系统本身没有解码器（ape / wma / dsf / ogg…），导进来也是无声，所以直接跳过了。
   读取失败 1 个：C.m4a
   原因：m4a 读不出时长（可能没下载完、文件损坏，或是加密包）
   ```
   名字超过 6 个用「…（还有 N 个）」收尾；是否说"系统没解码器"由
   `ImportRules.hasOnlyUndecodableExtensions` 判定（混杂着认不出的容器时改成"认不出容器/可能是加密包"）。
2. **时长读不出时不再一票否决**：`AVURLAsset` 拿不到 duration 的（部分 VBR mp3、头不全的 wav/m4a）
   再用 **Core Audio `AVAudioFile`** 兜底（只读文件头，大文件也快）。兜底成功会写
   `诊断/import.log`：`AVURLAsset 读不出时长，Core Audio 兜底成 152s · xxx.mp3`。
3. 浏览器底部说明改成正面回答"全选只导音乐"这件事（写在界面上，不用问人）。

### 断言

`tools/dev/r164_mini_assertions.swift` **9/9**；`ios/SelfTest/main.swift` 新增 5 条（CI 跑）；
`check_ui_hygiene.py` / `check_pbxproj.py` 通过；改动文件 `swiftc -parse` 通过。

---

## iOS v2.4.46（224）· 2026-11-21 下午（导入：不再把系统选择器当唯一入口；三个点/导入按钮真的常驻）

### 出包（v2.4.46 / 224）

| 项 | 值 |
|---|---|
| CI | run **#161**（`d635603`）· logic-tests ✅ · build ✅ · **出包闸 ✅**（r160 是首个提交 `2796f1d`，因当时还在补 `.onOpenURL` 而主动取消，未发包） |
| 产物 | `JZ-Music-v2.4.46-d635603-r161-ios-unsigned.ipa` · **2,981,435 B** · sha256 `458be9291f5c4a4c37fd5838941bc95b648634b52c6627ae7ee813586a4a8f20` |
| 包内 | `2.4.46 (224)` · 主二进制 **10,961,416 B / sha256 `284bd710…`**（r159 是 `a2f5e3ed…`，不同 ✅） |
| 包内核对 | `CFBundleDocumentTypes` = 音频文件 · `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` = true · 新文案「导入本地音乐」「文件 › JZ 音乐」「扫描整个」「怎么放歌进来」「picker: 请求打开系统选择器」「browser: 全容器扫描」都在包里 |
| 分发 | 飞书群已收到（13:27:51）· `releases/` 已留档 |

### 一、上一版为什么"看着改了、实际没改"（先纠错，再修）

v2.4.45 的 CHANGELOG 写了"**空态也有「导入本地音乐」按钮，工具栏常驻**"，但代码里两件事都没做到：

| 上一版的声称 | 代码里的实际 |
|---|---|
| 工具栏常驻 | 「⋯」Menu 仍写在 `list` 的 `.toolbar` 里，而空页面走的是 `Group` 的另一个分支 → **空状态下整条工具栏不存在** |
| 空态有导入按钮 | 按钮是 `ContentUnavailableView`（`EmptyStateView`）**后面**再跟一个 `Button`。`ContentUnavailableView` 会吃满剩余高度，把后面的按钮顶到屏幕外（老板 13:10 的截图正是"只有标题 + 一句说明，底下什么都没有"） |

所以老板这轮反馈"还是没有三个点、没有导入按钮"是**准确的**，不是他装错包。

**这版的做法**
- 工具栏（三个点：导入 / 整理重复）从 `list` 提到 `body` 的 `Group` 上，两个分支共用 → 有歌没歌都有；
- 空态的导入按钮改用 `EmptyStateView(action:)`，由 `ContentUnavailableView` 自己渲染（居中，不会被顶出屏幕），
  外层再套 `ScrollView`，AX5 大字号也不会截断；页面里写明"导入位置：文件 › JZ 音乐"。

### 二、导入：系统选择器的「打开」在这台机器上**不回调**，所以主路径改成 App 自己的文件夹

三次尝试、三条不同的呈现路径，死在同一个按钮上：

| 时间 | 方式 | 结果 |
|---|---|---|
| 2026-11-19 | 保存位置：SwiftUI `.fileImporter`（选文件夹） | 「打开」不回调 → 当时改成"App 内列表选文件夹"，成了 |
| 2026-11-21 v2.4.43 | 导入：SwiftUI `.fileImporter` | 同上，没反应 |
| 2026-11-21 v2.4.45 | 导入：UIKit 模态 `UIDocumentPickerViewController(asCopy: false)` | 仍然没反应 |

`.fileImporter` 与"UIKit 模态 present"是两套完全不同的呈现/回调机制，都死在「打开」上 ⇒
**不是我们的 delegate 写错，也不是文件加密，是系统那层没把选择结果交回来**（老板说"像系统层面的"，判断正确）。
这与 2026-11-19「保存位置」的结论一致，当时的解法就是"别依赖系统选择器"。

**这版的做法（主路径不再经过系统选择器）**
1. 新增 `ImportBrowserView`：**内置文件浏览器**，根目录 = 本 App 的 Documents（就是「文件 › JZ 音乐」，
   `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace` 早就开着）。可进子文件夹、多选、全选本页、
   「扫描整个 JZ 音乐并导入」（递归、跳过 `诊断` 与 `Download/Music`）；
2. **「用 JZ 音乐打开 / 共享到 JZ 音乐」**（第三条路）：`Info.plist` 声明了音频 `CFBundleDocumentTypes`，
   `AppDelegate.application(_:open:)` 收文件（逐条回调攒 0.4s 批量导入）。在「文件」App / LocalSend /
   微信 / 隔空投送里选中歌 →「共享」→「JZ 音乐」，完全不经过选择器；
3. 系统选择器降级成"还想试一下"的次选入口：`asCopy: true`（让系统**复制**到临时目录，不走"就地打开"
   那套安全作用域协商）+ 顶层 VC 被占用时重试 3 次 + **每一步写 `诊断/import.log`**
   （请求 / 顶层 VC / 是否被占用 / 已呈现 / 回调 / 取消 / 放弃），下次一复现就知道死在哪一步。
4. 第三条入口要接两个回调：SwiftUI 是 scene-based，系统多半走场景回调（`.onOpenURL`），
   `AppDelegate.application(_:open:)` 未必会来 → 两处都接，统一进 `enqueueOpenIn`
   （0.4s 攒批 + 按路径去重，批量 20 首不会并发跑 20 次导入）。

### 断言

新增 `ImportRules` 的浏览器规则（分类 / 隐藏名单 / 排序 / 体积文案）：
- `ios/SelfTest/main.swift` 新增 16 条（CI 跑）；
- 本地 mini `tools/dev/r163_mini_assertions.swift` **22/22**；
- `check_ui_hygiene.py` / `check_pbxproj.py` 通过；三个改动文件 `swiftc -parse` 通过。

---

## iOS v2.4.45（223）· 2026-11-21 下午（闪退真根因：SwiftUI 观察图；导入：系统选择器必须模态呈现）

### 出包（v2.4.45 / 223）

| 项 | 值 |
|---|---|
| CI | run **#159**（`0cf869c`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.45-0cf869c-r159-ios-unsigned.ipa` · **2,928,859 B** · sha256 `c2494d14b3ac8871c9d461e707bbbf2048850a28583e96c290cbe6a2e1143630` |
| 包内 | `2.4.45 (223)` · 主二进制 **10,795,680 B / sha256 `a2f5e3ed…`**（r158 是 `e9aff9ae…`，不同 ✅） |
| 分发 | 飞书群已收到（13:06:59）· `releases/` 已留档 |

`ObservationIgnored` 是宏属性，不会作为字符串出现在二进制里（正常）；`DocumentPickerPresenter`、`导入本地音乐` 都在包内。

### 一、闪退：**不是音频、不是内存，是 SwiftUI AttributeGraph 在 flushTransactions 里 abort**

`诊断/signal-ABRT.log` 的栈（backtrace 已生效）：

```
abort
AttributeGraph   AGSubgraphGetGraph
AttributeGraph   ...
SwiftUICore      GraphHost.flushTransactions
libswiftObservation.dylib ...
```

**根因**：`LibraryStore.isFavorite(_:)` 是在 view body 里逐行调用的，而它每次都会写一个缓存
`favoriteMatchCache`；这个属性属于 `@Observable` 类 → 等于**在视图更新过程中改动被观察状态**
→ SwiftUI 的观察图冲突 → `abort()`。

这也解释了复现条件："播放 + 搜索 + 下滑"最容易崩（播放每 0.5 秒都在推 observable，body 重算频率最高，
`isFavorite` 被调用的次数最多）；只搜索不播放，压力小很多。

**修法**：`favoriteMatchCache`（以及 `dismissedPairs`、`mergeUndo` 这两个纯内部状态）标 `@ObservationIgnored`
—— 缓存不参与观察图，body 里写它不再触发无效化。

### 二、导入：系统文档选择器必须**模态呈现**（前两版都错在呈现方式）

老板的观察是对的：**不是文件加密**，纯音频文件同样点不动「打开」。而且"和改下载保存路径那次一样的毛病"
—— 两次都是把系统 picker 当 SwiftUI 的 sheet/fileImporter 用。

系统 `UIDocumentPickerViewController` 的正确用法只有一种：**由 UIKit 模态 present，并强引用 delegate**。
前两版分别是：
1. `.fileImporter`（菜单动作里直接 present，委托连线被吞）；
2. 把 `UIDocumentPickerViewController` 作为 `.sheet` 的内容（picker 不是模态呈现，"打开"变成死按钮）。

**这版**
- 新增 `DocumentPickerPresenter`：从 key window 的顶层 VC `present(picker)`，`alive` 静态强引用 delegate，
  `didPickDocumentsAt` 里先 `dismiss` 再回调；
- 触发前延迟 0.28s，避开菜单收起动画；
- **空态也有「导入本地音乐」按钮**，工具栏常驻（以前没下载记录时连「⋯」都没有）。

### 断言

本地 mini **66/66**；全量编译通过。

---

## iOS v2.4.44（222）· 2026-11-21 下午（SIGABRT 取证补齐 + 连点保护 + 导入原因可解释）

### 出包（v2.4.44 / 222）

| 项 | 值 |
|---|---|
| CI | run **#158**（`2aaefe4`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.44-2aaefe4-r158-ios-unsigned.ipa` · **2,925,682 B** · sha256 `594317da2449b9db0dabeed6d0715d2f39b163a7d978845a41d0e7607eadebd3` |
| 包内 | `2.4.44 (222)` · 主二进制 **10,786,536 B / sha256 `e9aff9ae…`**（r157 是 `d3b231b3…`，不同 ✅） |
| 分发 | 飞书群已收到（12:45:26）· `releases/` 已留档 |

包里已确认含：`freopen`（stderr 捕获）、`backtrace`、`signal-TRAP`、`import-sniff.log`、`lastImportReport`。

### 一、闪退：抓到信号了 —— **SIGABRT**

`诊断/signal-ABRT.log` 有内容（TRAP/SEGV/BUS 全空），`life.log` 显示 12:27:36 启动 → 12:29:18 重新启动，
中间**没有 `→ background`、没有 `crash-*.log`**，内存峰值 174MB。→ 不是内存、不是 ObjC 异常，是 **C 层 abort/断言**。

`trace.log` 里崩前动作：**1 秒内连点 6 首**（`goTo →23/101/87/16/117/52`），每点一次 = 后台任务拆装 + 换 AVPlayerItem
+ 取消/重建歌词任务；随后播了 19 秒，进程消失。SIGABRT 的具体断言文本只写 **stderr**，所以上一版拿不到。

**这版补齐取证 + 消除触发条件**
1. **stderr 重定向**到 `诊断/stderr.log`（`freopen`）—— CoreAudio/AVFoundation 的 `Assertion failed: …` 会原样落盘；
2. **信号处理器补栈**：预分配 64 帧缓冲，`backtrace` + `backtrace_symbols_fd`（异步信号安全）写进 `signal-*.log`；
3. **后台任务复用**：`beginResolveBackgroundTask` 已有任务就复用，不再每次 `end/begin` 拆装；
4. 切歌链路保持原有代次校验（迟到的 resolve 会被丢弃，不写状态）。

### 二、导入：`.lexClip` 是对方 App 的容器，且"没反应"是我们自己的 bug

录屏里对方目录的文件名全是 `…lexClip` —— Light Player 自己的封装格式，不是标准音频；
我们的嗅探（`fLaC/ID3/ftyp/RIFF`）认不出来 → 全部判"不支持"。

更关键的是**提示根本没弹**：上一版把结果写进 `Task.detached` 里的 View `@State`（值拷贝，写不回去）。

**这版**
1. 导入结果挂到 `DownloadManager.@Published lastImportReport`，**一定弹提示**；
2. 提示里写清楚：多少个文件、什么格式、并说明"别的 App 的容器（如 `.lexClip`）通常是加密的，本 App 无法直接导入"；
3. 新增 `诊断/import-sniff.log`：每个被拒/被嗅探的文件记 `文件名 + 前 16 字节十六进制 + 判定`——
   下次一导就知道 `.lexClip` 到底是"改名 m4a"还是"加密容器"（后者按约定只提示、不硬导）。

### 断言

本地 mini **66/66**；全量编译通过。

---

## iOS v2.4.43（221）· 2026-11-21 中午（去重转人工审核 + 下载页排版 + 导入换系统选择器 + 崩溃取证）

### 出包（v2.4.43 / 221）

| 项 | 值 |
|---|---|
| CI | run **#157**（`274bdc0`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.43-274bdc0-r157-ios-unsigned.ipa` · **2,921,912 B** · sha256 `e6ce86fe571495f53196d370e5ac390370e0908462ea4ae4cd3ee9035e682259` |
| 包内 | `2.4.43 (221)` · 主二进制 **10,767,712 B / sha256 `d3b231b3…`**（r155 是 `f246b13b…`，不同 ✅） |
| 分发 | 飞书群已收到（12:26:10）· `releases/` 已留档 |

CI 这轮只挂了一次（#156：`SettingsView` 缺 `@State exportNote`，我补丁顺序写错——先插了按钮再判断"是否已存在"，判断提前命中），补上后 #157 一次过。

### 先说 life.log 的结论：闪退不是内存

`life.log` 里出现两次"进程突然消失"：**11:59:21 → 12:00:04 新启动**、**12:04:17 → 12:05:47 新启动**，
两次都**没有 `→ background`、没有任何日志**，而内存峰值只有 **202MB**（4GB 机型 jetsam 阈值是 GB 量级）。
→ 这是**信号级崩溃（SIGTRAP/SIGSEGV/SIGABRT）**，不是内存被杀（之前"封面内存"那条已修，也确实不是它）。

### ① 收藏去重：宽规则 + 人工审核（老板拍板）

- 自动合并仍是高置信（歌名键相同 / 包含 / 相似度 ≥0.75 + 时长 ±4s）；
- **人工审核入口**：收藏页顶部「**疑似重复 X 首**」（X = 涉及歌曲数），点开逐组：**合并（留音质更好的）** / **不是同一首**；
- 宽口径：同歌手（token 有交集）+ 时长差 ≤3s +（歌名键相同 / 互相包含 / 相似度 ≥0.3）→ 全部进人工列表；
- 「不是同一首」写否定缓存，审完变 0、重启不丢；合并可撤销；
- 修歌手分隔符：`|` 与 `\`（酷我那种 `周杰伦\\|&张惠妹` 以前会拆成 `周杰伦|`）；
- 设置 → 存储 →「**导出收藏数据（排查重复用）**」：把 favorites / aliases / fingerprints 复制到 `诊断/`。

### ② 下载 tab「播放全部」被挤成两行

根因：上一版插入"导入进度条"时，把 header 的 `.listRowInsets(EdgeInsets())` 抢到了进度条上，
header 于是按默认 16pt 内边距排版（少了 32pt）→ 文字折行。现在 header 修饰符归位、进度条独立成行。

### ③ 导入：仍点不动「打开」→ 换掉 SwiftUI 的 fileImporter

r155 已经把导入挪到后台线程，但进度条一次都没出现 → 选择的完成回调根本没触发（presentation 问题）。
现在改成自己包的 `UIDocumentPickerViewController`（显式 delegate：`didPickDocumentsAt` 立刻回传 URL 并 dismiss），
从独立 sheet 呈现，`shouldShowFileExtensions = true`；导入仍在 `Task.detached` 里跑，进度条 + 取消照旧。

### ④ 崩溃取证（这次要拿到栈）

- **信号标记**：预创建 `诊断/signal-TRAP.log` / `signal-SEGV.log` / `signal-ABRT.log` / `signal-BUS.log`，
  每个信号一个预打开 fd，handler 里只 `write` 一个字节（异步信号安全，不做字符串拼接）；
- **PlaybackTrace 实时落盘** 到 `诊断/trace.log`（每行一条，200KB 轮转）——崩了内存里那 200 条会一起消失，
  落盘之后能看到"崩之前最后在做什么"；
- **搜索翻页上限 400 行**（12:04 那次翻到了 QQ300/网易150/酷我222/酷狗300 ≈ 972 行）。

下次复现后，把 `诊断` 里的 `signal-*.log` + `trace.log` + `life.log` 发出来即可定案。

### 断言

本地 mini **66/66**；全量（去掉 zlib 那节）除既有桩外无失败。

---

## iOS v2.4.42（220）· 2026-11-21 凌晨（修三条：崩溃内存 / 去重包含关系 / 导入卡死）

老板 03:18–03:30 在群里报的三条，全部定位到代码级根因并修掉。

### 出包（v2.4.42 / 220）

| 项 | 值 |
|---|---|
| CI | run **#155**（`ef62007`）· logic-tests ✅ · build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.42-ef62007-r155-ios-unsigned.ipa` · **2,908,239 B** · sha256 `576514c51702a2e6e01185ef1a98236f032da9d6f93a3599eb50c1d95e91738b` |
| 包内 | `2.4.42 (220)` · 主二进制 **10,701,464 B / sha256 `f246b13b…`**（r151 是 `4302a40d…`，不同 ✅） |
| 分发 | 飞书群已收到（04:25:09）· `releases/` 已留档 |

这一轮 CI 折腾了 5 次（#152–#155），都是真编译错误，逐个修：
1. `CoverImageCache` 里内存警告观察者注册在 `init` 中段 → 成员未初始化完不能捕获 `self`；
2. 导入重写时把 `expandImportTargets` 连带删掉了；
3. `MainActor.run { self.xxx }` 单表达式返回类型推断失败 → 改成显式 `let x: T = await MainActor.run { ... }`；
4. `NSSetUncaughtExceptionHandler` 要 C 函数指针，闭包里引用静态成员算"捕获上下文" → 改成文件级函数；
5. 中途还有两次 runner 被系统 cancel / 排队 20 分钟，与代码无关。

**下一步取证**：再复现"翻搜索结果 → 回桌面"时，去 `文件 › JZ 音乐 › 诊断` 拿 `life.log`
（每 10 秒一条内存曲线）和 `crash-*.log`；最后一条内存如果接近上限且之后断档 = jetsam，其余情况看 crash 文件。

### ① 播放中翻搜索结果，约 90–100 秒后 App 瞬间回桌面

**根因**：封面内存无界，被 iOS 以 jetsam 杀掉（录屏里无任何报错、无转场，是进程被杀的特征）。
- `CoverImageCache` 的 NSCache 成本写死成 `64×64×4 = 16KB`，与真实解码大小无关 → 60MB 成本上限形同虚设；
- 全仓**没有降采样**：500×500 封面解码 1MB、1080 的 4.6MB，300 张 = 120MB–1.4GB；
- 搜索页每"查看更多"一页 +80 张封面，导入/下载写进 `Cover/` 的旁车还是**原图**（解码 9–36MB）。

**修法**
- 封面统一 `CGImageSourceCreateThumbnailAtIndex` **降采样到 300px**（不先解全图，内存峰值最低）；
- NSCache 按**真实解码字节**计费，上限降到 120 张 / 40MB；收到内存警告立即清空；
- 下载/导入写 `Cover/` 旁车前先压到 600px；
- 修一处我上轮引入的硬崩：`upgradeCoversToAlbum` 在 `await` 之后继续用等待前抓的下标写列表 → 期间收藏一变就 `Index out of range`，现在 await 后重新查下标；
- 顺手加**取证**：`诊断/life.log` 每 10 秒记内存曲线 + 前后台切换，`诊断/crash-*.log` 记未捕获异常（设置里无入口，走「文件 › JZ 音乐 › 诊断」）。

### ② 「手写的从前」vs「手写的从前-优酸乳为爱告白广告曲」没去重

**根因**：长副标题把歌名相似度摊薄到 `5/17 ≈ 0.29`，远低于 0.75；二级字节指纹又因两家码率不同（酷我 320k vs QQ ~97kbps）天然不相等。

**修法**：歌名判定加**包含关系**——归一化后短标题（≥4 字）被长标题包含、且长标题多出 ≥3 字、
版本类一致、歌手有交集、时长 ±4s、两边专辑都有时必须一致 → 判同一条录音。
断言覆盖：这对能合并；专辑不同/时长差 30s/三字名/两字名/Live 都不合并。

### ③ 导入：文件都能选中，点「打开」多少次都没反应

**根因**：导入在**主线程**做重量级 IO——`Task { @MainActor in importAudioFiles }` 里 `sha256Hex`
把整个文件读完算哈希、`copyItem` 复制整个文件（录屏里 95MB/73MB 那些），每首串行、无进度。
主线程一堵，系统文件选择器的「打开」回调没人处理 → 表现为"点多少次都没反应"。

**修法**
- 导入整体改成 `Task.detached` 执行，`items` 只在 `MainActor.run` 里读写；
- 列表顶部加**导入进度**「正在导入 3/20：文件名」+ 取消；
- 两个 `.alert` 合成一个（同一视图挂多个 alert 会互相吞事件）；
- 选择器放开成 `[.item]`（对方 App 的自定义扩展名也能选），格式判定交给我们；
- 未知扩展名按文件头嗅探（`sniffHead`）→ 识别成音频就用正确扩展名导入；
- `.fileImporter` 的 failure 分支不再静默，弹出错误。

### 断言

本地 mini **66/66**；全量 SelfTest（去掉 zlib 那节）除既有 KCL 桩外无失败。

---

## iOS v2.4.41（219）· 2026-11-21 凌晨（批量导入本地音乐 + 离线资料库 + 下载/收藏搜索 + 下载去重 + iCloud 备份开关）

老板 2026-11-21 的需求原话："批量导入已经下载好的歌曲文件；有网时它是音乐软件，没网时它是音乐壳子；
导入的歌要能根据音乐找封面、歌词下载到对应文件夹；专辑等信息要显示无误；下载 tab 也要去重；
下载 tab 和收藏 tab 各加一个搜索。"

### 出包（v2.4.41 / 219）

| 项 | 值 |
|---|---|
| CI | run **#151**（`6cac383`）· logic-tests ✅（1086 条断言）· build ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.41-6cac383-r151-ios-unsigned.ipa` · **2,892,481 B** · sha256 `49275a8d89aaba6e78c3180ec1b98a498f7860b7c0a9c42b39bd106c6512774e` |
| 包内 | `2.4.41 (219)` · 主二进制 **10,651,064 B / sha256 `4302a40d…`**（与 r148 的 `1e497c74…` 不同 ✅） |
| 分发 | 飞书群已收到（03:09:36）· `releases/` 已留档 |

过程里踩的两坑（已在本轮修掉）：

1. CI #149 挂在 `invalid escape sequence`（断言里多写了一个反斜杠）——本地 `swiftc -parse` **查不出**转义错误，必须真的编译一遍（本地全量 `run-selftest.sh` 的 `BUILD_EXIT` 不能丢）；
2. CI #150 挂在 1 条老断言：`MusicPlatform.allCases` 多了 `.local` 之后把"本地"排到了**下载换源次序第一** → 已改成排最后（本地不是网络源）。

### 一、批量导入（新的离线底座）

| 项 | 做法 |
|---|---|
| 入口 | 下载 tab 左上「⋯」→「导入本地音乐…」，支持**多选音频 + 整个文件夹**（文件夹递归展开） |
| 落盘 | 与下载**完全同一套目录**：`Download/Music`（音频）、`Download/Lyrics`、`Download/Cover`，靠**基名**一一对应 |
| 标签解析 | `AVURLAsset` 读 标题/歌手/专辑/时长/内嵌封面；**标签优先**，缺的才用文件名推（并在解析里标明是推测） |
| 乱码修复 | ID3v2.3 的中文常被标成 ISO-8859-1（`ÖÜ½ÜÂ×`）→ 按 latin1 取字节、用 GB18030 重解；只在"原串无 CJK 且重解出 CJK"时替换 |
| 不支持格式 | APE/WMA/DSD/OGG 等 iOS 放不了 → 导入结果里明确列出，不静默吞 |
| 去重（两层） | ① 同一文件：SHA-256 相同 → 跳过；② 同一首（同一条录音）：只留**音质更高**的一条，旧的连文件带旁车一起删 |
| 基名唯一 | 撞基名自动加 ` (2)` —— 旁车靠基名对应，撞了会串歌（静默错，最危险） |
| 后台补齐 | 导入后异步跑下载同款 `startCompanionFill`：找歌词写 `.lrc`、找封面写 `.jpg`、mp3/m4a 内嵌 ；内嵌封面先抽出来写旁车，保证**离线第一眼就有图** |

### 二、下载 tab

- **本地搜索**（`.searchable`）：歌名 / 歌手 / 专辑 / 文件名，繁简归一，全本地不联网
- **导入的行**在副标题前标「本地导入 · 」
- **整理重复**：「⋯」→「整理重复（同曲留最高音质）」→ 确认后同曲只留码率最高的一条，其余连文件带旁车删除，并报告合并条数与释放空间
- **下载前询问**：要下的歌本地已有（同一条录音）→ 弹「本地已有《晴天》」：仍要下载（两份并存）/ 覆盖本地（删旧再下）/ 取消

### 三、收藏 tab

- **本地搜索**：歌名 / 歌手 / 专辑，命中强度排序（精确 > 前缀 > 包含 > 歌手/专辑），搜索跑在**去重后**的列表上

### 四、iCloud 备份

- 设置 → 存储 →「iCloud 备份」**默认关**；关掉后对下载根目录及其中已有文件逐个设 `isExcludedFromBackup`（启动时也补设一次）
- 文案写明代价：关掉不占 iCloud、不拖慢备份，但**重装/换机会丢本地文件**（在线收藏与歌单不受影响）

### 五、代码层

- `MusicPlatform` 新增 `.local`（本地导入）；`DownloadItem` 新增 `origin`（`import`）与 `contentHash`
- 纯逻辑全部可断言：`ImportRules`（文件名解析 / 基名清洗与唯一 / 可播扩展名）、`LibrarySearch`（tab 内搜索）
- 内嵌复用已有的 `AudioTagEmbedder`（mp3 ID3v2.4 / m4a metadata，先临时文件+校验再原子替换）

### 六、断言与待验

- 本地 mini 断言 **61/61**（本地全量仍卡在既有 zlib 桩）
- 待真机验：①导入一个文件夹，歌出现在下载页且能离线播；②点开有封面（内嵌或旁车）；③有网时歌词/封面自动补齐；④同一首再点下载会问「本地已有」；⑤两个 tab 搜索能过滤；⑥设置里关掉 iCloud 备份后，文件仍在「文件」App 可见

---

## iOS v2.4.40（218）· 2026-11-21 凌晨（酷狗取流 + 网易 meting + QQ 兜底换成真的 + 出包闸）

> 先说一句最要紧的：**v2.4.39 的两个包（r146/r147）里没有上一轮的修复代码**。
> 三个 IPA 的主二进制 sha256 完全相同（`35b718132347121c…`，9,980,152 B）：r145(2.4.38) = r146 = r147。
> 因为 `34fcf43` / `5841733` / `f06f766` 对 `ios/` 的改动分别是 **空**、只有 `project.pbxproj` 版本号、**空**，
> 那 583 行（占位闸门 / 加密包闸门 / ikun / 星海 / 熔断）一直躺在工作区没提交。
> 所以老板 00:42 那段录屏里"还是播占位、周杰伦没恢复"是**必然**——那两包的行为等于 v2.4.38。
> 本版把那 583 行连同新源一起提交，并加了"包内二进制必须与上一版不同"的 CI 闸。

### 出包（v2.4.40 / 218）

| 项 | 值 |
|---|---|
| CI | run **#148**（`12bf508`）· logic-tests ✅ · build unsigned ipa ✅ · **出包闸 ✅** |
| 产物 | `JZ-Music-v2.4.40-12bf508-r148-ios-unsigned.ipa` · **2,750,694 B** · sha256 `07f3bd5acf7b86c534d3bcb1425e099bf5f93fc35f26571e6737a9fd48afa22e` |
| 包内 | `2.4.40 (218)` · 主二进制 **10,088,688 B / sha256 `1e497c74…`**（与上一版 `35b71813…` 不同 ✅） |
| 分发 | 飞书群已收到（01:07:08）· `releases/` 已留档 |
| 自测 | 本地 mini 断言 **24/24**（zipped 全量卡在既有 zlib 桩）；CI 全量断言走 macOS 真 zlib |

包内已确认含新通道的字符串：`yy.zddyr.top` / `source=kg` / `api.qijieya.cn/meting` / `server=tencent` / `vkeys.cn`。

### 本版新增（都是为了"失败了自动跳过、找对那一首"）

| 改动 | 依据（2026-11-21 本机实测） |
|---|---|
| **新增酷狗取流** `XinghaiKugouAdapter`（zddyr `source=kg`，128k/320k/flac） | 酷狗官方 `playInfo` 至今 `errcode=1002`、没有 url → 酷狗此前**根本没有原生取流**。新通道 3/3 真音频，320k = 10,792,943 B，接口 0.82–1.02s，首字节 77–181ms，支持 seek |
| **新增网易 meting 取流** `MetingNeteaseAdapter`（qijieya `type=url` 直吐字节） | 网易只有 gdstudio 一条活后端。meting 6/6 命中 320k，与 gdstudio 完全独立域；失败时回 `200 + text/html + 0 字节`，所以加「容器 + ≥1MB」双闸 |
| **QQ 搜索兜底换成真的**（meting `server=tencent`） | `gdstudio` 的 `source=tencent` 实测 **400/503**（它只支持 netease）→ 原兜底是死代码。meting tencent 返回的 `url` 里就是真 songmid（`0039MnYb0qxYhV`），1.2–2.0s |
| QQ 官方搜索超时 4s → **7s** | 本机 4/4 成功但 1.5–2.0s，4s 在蜂窝网必误报"超时"（`SearchService` 外层是 8s，留 1s 余量） |
| 落月 vkeys `110001` **先重试一次**再熔断 | 风控是逐次的：夜曲第 1 次 110001、隔 400ms 重试即成功；以前第一次失败就锁 5 分钟，等于把周杰伦堵死 |
| **CI 出包闸** `tools/ios/check_ipa_identity.py` | 包内二进制 sha256 与 `releases/*.ipa` 任一相同就 fail —— 专治"版本号变了、代码没进包" |

### 周杰伦实测矩阵（晴天 / 夜曲 / 稻香）

| 通道 | 结果 | 体积 | 耗时 |
|---|---|---|---|
| 酷我 `anti.s` | 3/3 **占位提示音** 181,521 B | — | 1.8–2.3s |
| ikun `wwwweb source=kw` | 3/3 真音频（320k / flac） | 8.9–10.8MB / 26–55MB | 0.9–4.2s |
| **酷狗 `zddyr source=kg`（本版新增）** | 3/3 真音频 | 320k 8.9–10.8MB；flac 26–31MB | **0.82–1.02s** |
| 落月 vkeys（QQ） | 2/3（夜曲 110001，重试即好） | 320k 8.9–10.8MB | 0.4–1.5s |
| cyapi（QQ） | 0/3 无 url（杰威尔这批它给不出流） | — | 0.5s |
| 网易 gdstudio（跨源补位） | 有声音但**是翻唱**（「晴天 (原唱 周杰伦)」RyaVocal） | 10,831,725 B | 0.5–0.8s |

→ 结论：周杰伦能拿到的两条路是 **ikun（酷我 rid）** 与 **酷狗 zddyr（kugou hash）**，都是精确 id，不会错歌；
网易那条是翻唱，靠身份闸（歌手 + 时长）拦掉。

### 待真机验证（三条）

1. 周杰伦《晴天》/《夜曲》点播放 → **出声的是歌**，不是「当前音乐只在酷我最新手机端才能播放」；
2. 搜索「孤勇者」→ 点**酷狗**那一条 → 1 秒内出声，音质标 320k；
3. 搜索页 QQ 不再显示 `⚠️超时`（若仍超时，说明 7s 还不够，把当时的网络告诉我）。

---

## iOS v2.4.39（217）· 2026-11-21 凌晨（周杰伦不再播那句提示音：内容闸门 + QQ 搜索兜底 + 多源 + 熔断）

老板 2026-11-20 23:04 在飞书群发的截屏/录屏：周杰伦的歌点开"播放"的是
**「当前音乐只在酷我最新手机端才能播放」**，同时搜索页写着 `QQ ⚠️超时 · 网易 10 · 酷我 20 · 酷狗 20`。
要求：全部一起修，但**先不出包**（已按此执行，代码落完等拍板才出）。

### 出包（v2.4.39 / 217）

| 项 | 值 |
|---|---|
| CI | run **#147**（`5841733`）· logic-tests ✅ · build unsigned ipa ✅ |
| 产物 | `JZ-Music-v2.4.39-5841733-r147-ios-unsigned.ipa` · **2,727,201 B** · sha256 `39e245851a7818041cadee3eb732a45d569b6794449a088bebd8cd12e49e4709` |
| 包内 | `2.4.39 (217)` / minOS 17.0 / 1 个 appex（`JZWidgets.appex`）· bundle `com.jz.musichelper` |
| 分发 | 飞书群已收到（00:43:55）· `releases/` 已留档 |

过程里踩到的坑（第二次了，已写进技能）：CI #146（`34fcf43`）**文件名是 v2.4.39、包里还是 2.4.38 (216)**
—— CI 只从 Android 的 `versionName` 取**文件名**，包内版本来自 Xcode 工程的 `MARKETING_VERSION`。
`5841733` 把 `project.pbxproj` 的 4 处（app/widget × debug/release）一起同步后才对。
群里那条 `r146` 的包代码与 `r147` 完全相同，只是"设置-关于"会显示 2.4.38，**以 r147 为准**。

> 2026-11-21 00:42 老板又发了一段 2 分钟录屏（旧包 v2.4.38 的行为）：
> 周杰伦《那天下雨了》播出来 `MP3 · 6 kbps · 酷我`、进度 `-0:10`，底部写着
> 「拿到的音频时长 11s 与曲目 223s 不符（±25s），已换源」——**这正是本轮要消掉的症状**：
> 占位提示音能起播，全靠时长闸门事后补救。新包应在取流阶段就判它是占位、直接换源。

### 根因（实测，不是推测）

1. 那句话**不是 App 的文案，是酷我服务端塞的一段占位音频**：
   `antiserver.kuwo.cn/anti.s` 对周杰伦（杰威尔）这批歌统一回 **181,521 B / 434 帧 / ≈11.3 s**
   （md5 `43fe5f6460e49afdf0bc2340012fe7b5`）。抽样 10 首热门曲 **8 首命中同一个文件**；
   同一条接口对非受限歌（稻香 DJ 版）给的是 4,542,609 B / 283.9 s 的整首。
2. 这段提示音**过了当时所有闸门**：`StreamVerifier` 认 `audio/mpeg`、206、有 Content-Range；
   `PlaybackQualityRules.isPlayable` 只看"非无损 + 码率 < 601"，而它按 344 s 算出来只有 **4 kbps** → 当成有效源起播。
3. 酷我本来唯一能出原唱的通道是**妖狐（只回 FLAC）**，被 v2.4.33 的「在线播放 ≤320k」整条挡住；
   官方 anti.s 又只给提示音 → 酷我这条路只剩那句人话。
4. QQ 兜底之所以没接住：**QQ 搜索**（`c.y.qq.com/soso/...`）在真机上会卡住，
   接口用默认 15 s 且**没有兜底**（网易早就因为 r123 加了 4 s 上限 + gdstudio 兜底，QQ 一直没加）。
   搜索一超时 → 跨平台候选里 QQ 0 条 → "QQ 兜底"整条失效。
5. 另外纠正一条历史误判：v2.4.38 撤掉落月时的结论"落月被风控、不能当机会性后端"**只对 v2 成立**。
   v2 `/v2/music/tencent/geturl` 恒回 `code=503`；**v3** `/music/tencent/song/link` 是好的：
   晴天 q=8 → 10,792,943 B（真 320k）、q=10 → 55,397,039 B（flac），`data.url` 才是直链（`data.link` 是网页）。

### 改法（四件事）

**① QQ 搜索不再一击致命**
官方 4 s 上限，超时/空结果 → gdstudio 的 `source=tencent` 兜底（与网易同口径）。
`QQSearchAdapter.songs(fromQQ:)` 抽成纯函数，CI 可断言。

**② 内容闸门（不认 URL，认字节）**
`PlaybackQualityRules.isPlaceholder`：体积算出的有效码率 < 32 kbps，或命中 150–210 KB 的
"提示音体积窗口" → 判不可用。`StreamEncryptionRules` 把 `.mgg` / `O4M–O8M` 判定统一给所有后端
（以前只有落月有，cyapi 漏了）。坏源按 **内容指纹（体积+时长）** 记，不再只按 URL ——
占位音频每次都给新 token 的新 URL，只按 URL 去重永远认不出来。

**③ 多源（老板"多条取流器"的初衷）**

| 后端 | 平台 | 实测（2026-11-20 23:2x–23:4x） |
|---|---|---|
| `ikun 酷我`（`c.wwwweb.top/music/url`，按 rid） | 酷我 | 3 首 × 2 档 × 2 轮 **6/6**；晴天 320k **10,792,943 B**、flac 55,397,039 B |
| `星海酷我`（`yy.zddyr.top/lx/api`，按 rid） | 酷我 | 6/6，但**只给 FLAC**（跳板 +1.1–1.7 s）→ 只做兜底/下载 |
| `落月 QQ`（改成 **v3** `song/link`） | QQ | 晴天 320k/flac 各 2/2；大鱼 flac 2/2；七里香、大鱼 320k **0/2**（`110001` 风控） |

**④ 后端熔断 + 无损兜底阶梯**
`BackendHealth`：403 → 冷却 15 min、`110001` → 5 min、503 → 2 min，冷却期内不再叫它
（妖狐被我连续探测打挂后 25 min 未解封，就是这条的由来）。
播放链顺序：`≤320k → 完整排名 → 跨平台 → 无损兜底 → 2 s 后重试`，
每一步都过「占位/加密/指纹」三个闸门。

### 为什么无损兜底不会把"播完卡住"带回来

历史结论（2026-11-19 心动模式、2026-11-20 B 批）：
`IOS-BACKGROUND-ADVANCE.md` §1 的真因是 **先 pause 再异步取源 + 全程无 `beginBackgroundTask` + 等齐三个后端**，
而且"**无损必须现拉远端流，那就是卡顿来源**"。所以这次：

- 常规路径（第一遍 `firstPlayable`、完整排名、跨平台）**仍然只收 ≤320k**，`isPlayable` 一行没改；
- 无损只在第 ④ 步、且①②③全空时（周杰伦这类）才放开，跑在已开的 30 s 后台任务里；
- 预取（剩 20–30 s 解析下一首）照旧 → 正常连播时下一首 URL 早已解析好，播完直接换 item，空档 0；
- 时长 ±5 s 闸门、同曲最多换 3 条、坏源 URL + 指纹都保留。

### 断言

官方 SelfTest 新增 5 节（占位闸门 / 无损兜底 / 后端熔断 / 落月 v3 信封 / 多源注册表）。
本机 WSL 的 zlib 桩跑不完官方 SelfTest（历史环境问题，歌词解密那节就中止），
所以另写了一份 `tools/dev/r146_mini_assertions.swift`：用同一批源文件编译，**33 条全绿**。
## iOS v2.4.38（216）· 2026-11-20 晚（QQ 源回滚：「落月」下线，恢复只用 cyapi）

老板 2026-11-20 晚：真机反馈 **QQ 音乐源直接听不了、被风控**，要求换回原来的 QQ 源。

### 改法：只删一行注册

`SourceRegistry.all` 里去掉 `LuoyueQQAdapter(),` —— QQ 恢复成只有 `cyapi` 一条后端，
即 v2.4.35 及之前的行为。**不动**播放调度、不动 UI、不动缓存。

`LuoyueQQAdapter` 这份实现和它的 12 条断言**保留**（纯逻辑：档位映射 / `.mgg` 闸门 / 信封解析），
落月一旦恢复，加回一行即可启用。

### 为什么「并发上场、输了当没它」这个设计没兜住

当初的假设是：它挂了就退化成 cyapi，用户最多听回 97 kbps。真机上出问题的是更坏的一种：

- 它的上游是公共共享账号，被风控时**大部分**返回 `HTTP 200 + {"code":503}` /
  `{"code":110001,"cookie异常：账号被风控无法获取"}` —— 这类确实被 `parse` 挡住了；
- 但**有概率仍回 200 + 一条 URL**，而且它比 cyapi 快得多（中位 160 ms vs ~1 s），
  于是必然赢下 `firstPlayable` 的竞速；
- 那条 URL 过了 `StreamVerifier`（Range 206、容器认得出），**到真正播放时却已经不可用**。
  结果就是「后端报告成功、人听着没声」，而同曲换源要等播放器先失败一次才触发——体验上就是"QQ 听不了"。

结论：**这种"回 200 但链接已死"的上游，不能当机会性后端用**。要重启必须改成只用于下载、
不参与播放竞速，并且加"取流后立刻试播/校验"的前置检查。

### 断言

SelfTest 仍是 **964 条**（`LuoyueQQAdapter` 的 12 条保留，测的是纯逻辑，不联网）。

### 出包

| 端 | 产物 | 体积 | 校验 |
|---|---|---|---|
| iPhone | `JZ-Music-v2.4.38-6293652-r145-ios-unsigned.ipa`（CI #145，双 job 全绿） | 2,727,185 B | sha256 `6a14fc95…c8a60`；包内 `2.4.38 (216)` / minOS 17.0 / 1 个 appex |
| Android | 未出包（只改了 iOS 取流注册表） | — | `versionName 2.4.38` / versionCode 216 仅作版本线同步 |
| Windows | 未出包 | — | 桌面版仍是 2.1.95 版本线 |

飞书群已收到包，包留档在 `releases/`。本轮未发 GitHub Release。

## iOS v2.4.37（215）· 2026-11-20（「定位」按钮的图标不再像下载）

老板 2026-11-20：「现在定位跳到当前播放那个按钮有点像下载，可以换一下。」

### 根因：符号选进了下载家族（不是位置的问题）

本 App 的下载语义已经占满了 `arrow.down.*`：`LibraryView` / `NowPlayingView` / `SearchTabView` 三处
「下载…」菜单项用 `arrow.down.circle`，下载 Tab 用 `arrow.down.circle.fill`。而定位按钮原来用的
`arrow.down.to.line.compact` 就是「箭头落到一条基准线上」——在 iOS 里正是下载 / 存到文件的意思。
它跟下载按钮长得像一家人，是符号错，不是位置错。

### 改法

- 图标 `arrow.down.to.line.compact` → **`scope`（准星）**：语义就是「对准 / 定位」，
  且与下载、搜索（`magnifyingglass`）、收藏（`heart`）、心动（`sparkles`）都不重样。
- 点击区补到 **44pt**（HIG 最小触摸目标）：视觉仍是 30pt 浅朱砂胶囊，只把 `.contentShape` 撑大
  ——原来手指在导航栏上容易点到旁边没反应。

### 位置：确认留在右上角（老板拍板）

评估过「网易云式右下角」，结论是不动，理由三条：

1. 这 8 个页面的右上角，定位按钮是**唯一**的 item，换位置不是为了解决拥挤；
2. 浮层和红心抢的是**同一个角**，调边距解决不了——只能拿"列表底部永久多一条 44pt 空白"去换；
3. iOS 自己的「回到列表开头」是点状态栏（屏幕最上），"跳转"类动作偏上并不违和。

真要改右下角，配方已记在本文件上一轮的讨论里：浮在迷你条上沿 + 列表底部加 44pt 真占位
（复用 `MiniPlayerSpacer` / `MiniPlayerClearance`；r78 已证明 overlay 必须显式占位），
成本是 8 个页面各改一段。等真出现"够不到"的反馈再做。

### 未动

播放页歌词那颗「回到当前」还是同一个箭头符号——它旁边有完整的三个字兜着，不会被读成下载；
两处要不要统一，等老板定。

### 出包

| 端 | 产物 | 体积 | 校验 |
|---|---|---|---|
| iPhone | `JZ-Music-v2.4.37-a11a11e-r144-ios-unsigned.ipa`（CI #144，双 job 全绿） | 2,731,755 B | sha256 `7fed6fdd…b7a143`；包内 `2.4.37 (215)` / minOS 17.0 / 1 个 appex |
| Android | 本轮未出包（只改了 iOS 界面） | — | `versionName 2.4.37` / versionCode 215 仅作版本线同步 |
| Windows | 本轮未出包 | — | 桌面版仍是 2.1.95 版本线 |

逻辑自测 **964 条断言 / 0 失败**（本轮无新增断言——换图标是视觉改动，没有可判定的口径）。
飞书群已收到包，包留档在 `releases/`。本轮未发 GitHub Release。

### 顺手修掉的推送配置（与本次功能无关）

老板反馈"出包要我反复点 GitHub 账户"。查下来是 `credential.helper = manager` 被注册了两次
（`D:/Git/etc/gitconfig` 系统级 + `C:/Users/17948/.gitconfig` 全局级），git 每次鉴权会调用 GCM 两次，
需要补授权时就连着弹两次。已删掉全局那份，并钉住 `credential.https://github.com.username = thewonderfulkey`
（GCM 不再问"用哪个账户"）。workflow 本身没有 `environment` / required reviewers，
#140–#144 的 `triggering_actor` 全是本人账号，构建从来不需要人工批准。

## iOS v2.4.36（214）· 2026-11-20（QQ 补真 320k/flac：新增「落月」机会性后端）

老板 2026-11-20 让解析一个外部 LX 音源脚本（星澜 StellarWave v4.0.2），判断能不能融进来、顺便做连通性测试。
实测结论是**不整体融入**（完整数据见 `docs/api/星澜音源StellarWave-解析与连通性测试报告.md`），
只把其中唯一有价值的一样东西搬进来：**QQ 的真实 320k / FLAC 取流**。

### 为什么只搬这一样

我们 QQ 侧只有 `cyapi` 一条后端，实测 **3,283,546 B / ~97 kbps**（UI 已如实标「标准 128k」）；
同一个 songmid 走落月（`api.vkeys.cn`）给 **10,792,943 B / 真 320 kbps**，无损档 55,397,039 B。
这是 QQ 侧唯一的音质短板，也是那份脚本里唯一「我们没有、且实测真能用」的能力。

其余全部不采纳：那份脚本 6 平台 53 个后端里实测只有 4 个平台活着（咪咕 0/4、汽水 0/2），
22 个「平台×档位」组合真能播 14 个；它自称的两条主线路当天都是废的
（落月账号被风控、云记对所有平台一律回 `APP_UPGRADE_REQUIRED`），
尾部 10 个后端在 18 次取流里一次都没执行（`Promise.any` 前三并发 + 顺序兜底）。

### 改法：一个适配器，靠现有并发架构「赢了就上、输了当没它」

新增 `LuoyueQQAdapter`（`SourceAdapters.swift`），注册进 `SourceRegistry.all` 一行。
不改播放调度、不改 UI、不碰缓存：

- `URLResolver.collect` 是 task group 并发 → 它慢、它挂都**不拖慢 cyapi**；
- `firstPlayable` 先到先用 → 首播仍由 cyapi 一秒内出声，不牺牲起播速度；
- 已有的 `schedulePlaybackUpgrade` 在 ≤320k 内补档 → 这个 320k 会在起播后自然被捞上来；
- `backendTrust` 不给它加权（聚合接口级），排在妖狐 / 酷狗官方之后。

### 三个必须挡住的坑（都写成断言了）

1. **它的失败也是 HTTP 200**：`{"code":503}`、`{"code":110001,"message":"cookie异常：账号被风控无法获取"}`。
   `APIClient` 只看状态码会当成成功，所以 `LuoyueQQAdapter.parse` 自己判 `code`。
2. **QQ 加密容器**：实测《大鱼》320k 回的是 `.mgg`（`O8M` 前缀）——HTTP 200、11,698,595 B、
   Content-Range 正常，但任意偏移都没有容器头，第三方播放器放不出声。取流侧直接拒。
3. **档位按实测报**：实测出现过「要 flac 回 320k mp3」，一律走 `QualityFacts.of` 按真实字节定档，
   不让 UI 写「无损」而实际是 320k。

### 断言

`ios/SelfTest/main.swift` 新增「落月 QQ 适配器」小节 12 条：档位映射 6/8/10 三条、
加密包闸门四条（`.mgg` / `O4M` / 正常 flac / 正常 mp3）、信封解析五条
（成功 / 被风控 / 503 / 无 url / data 直接是字符串）。

### 回滚

删 `SourceRegistry.all` 里那一行即可，零副作用——它挂掉对主链本来就无影响。

### 本轮只出 iOS

Android / Windows 的取流层**还没镜像**这条后端（下一轮补）。`android/app/build.gradle.kts` 的
`versionName`/`versionCode` 同步到 2.4.36 / 214 只是因为 **iOS 的包名版本是从 Android 的 versionName 读的**
（见 `ios-ipa.yml` L223 的注释）——不同步的话会打出「文件名 v2.4.35、包里是 2.4.36」的包。

### 出包

| 端 | 产物 | 体积 | 校验 |
|---|---|---|---|
| iPhone | `JZ-Music-v2.4.36-4ede6b7-r143-ios-unsigned.ipa`（CI #143，双 job 全绿） | 2,731,679 B | sha256 `c5896e96…6b824c`；包内 `2.4.36 (214)` / minOS 17.0 / 1 个 appex |
| Android | 本轮未出包（功能未镜像） | — | `versionName 2.4.36` / versionCode 214 仅作版本线同步 |
| Windows | 本轮未出包（功能未镜像） | — | 桌面版仍是 2.1.95 版本线 |

逻辑自测 **964 条断言 / 0 失败**（CI `logic-tests`；v2.4.35 是 952，本轮新增 12 条）。
飞书群已收到包，包也留档在 `releases/`。本轮未发 GitHub Release（与 r140 / r141 同口径）。

> 过程记录：第一次推的是 `896b9c3`（CI #142），包名仍写成 `v2.4.35`——当时只改了 iOS 的
> `MARKETING_VERSION`，没注意包名取的是 Android 的 `versionName`。`4ede6b7` 补上 Android 侧版本号后
> 重新出包（#143）才是本版正式产物。
## iOS v2.4.35（213）· Android · Windows · 2026-11-20（连点歌不再乱抢：只播最后点的那一首）

老板 2026-11-20：「快速点了歌 A、歌 B、歌 C，最终所有歌都在请求，封面和歌词显示的是歌 C，
但这时候 A 的请求到了或者 B 的请求到了，直接开始播放——根本不是我想听的 C。希望最后只播 C，
前面的请求直接忽略。」不是 100% 复现。

### 根因：三端是同一类缺陷——取流回来就起播，没有任何"这一轮还算不算数"的校验

点一首歌 → 起一轮取流（同平台后端 / 妖狐 / 跨平台补位，最长十几秒）→ 拿到 URL 就 `play`。
界面状态（`currentSong` / 封面 / 歌词）在**点下去那一刻**就换成了新歌，**取流协程却各跑各的**：

- 连点 A→B→C 时有三轮取流同时在跑，**谁先回来谁就起播**；
- 界面的封面/歌词早就是 C，A 的请求迟到回来照样 `PlayerManager.play` / `replaceCurrentItem`，
  于是"看着是 C、出声是 A"；
- 上一轮的重试、无源自动跳歌也会跟着迟到生效（更乱）。

三处代码形状几乎一样：iOS `AudioPlayer.loadCurrent()` 在 `await resolveStream(...)` 之后直接用结果；
Android / Windows 的 `AppState.resolveAndPlayIfNeeded` 在 `resolveSourceOnce(...)` 之后直接起播。
原来的 `resolvingSongKey` / `isResolving` 只能挡住"同一首歌重复发起"，挡不住"上一首歌迟到"。

### 改法：每轮取流一个代次，回来先核对，不是最新那轮就整个丢掉

- **统一规则**：每轮取流开始 `+1` 代次（iOS `PlaybackRules.isCurrentLoad` 是纯函数，有断言），
  同时**取消上一轮**（旧请求不再白等网络）；`await` 回来先比代次，不相等就 `return`——
  不写 `lastPlayedKey` / `currentSource`、不改状态行、不起播、也不触发无源自动跳歌。
- **iOS**：新增 `loadToken` / `loadTask`，起播入口统一走 `beginLoad()`（原来 6 处裸 `Task { await loadCurrent() }`）；
  `loadCurrent` 在取流回来、起播之前核对「代次 + 未取消 + 还是这首」；
  `start(item:song:source:)` 再兜一道「出声的必须是当前显示这一首」（本地文件 / 预取 / 换源这些同步分支也走同一处）。
- **Android / Windows**：`AppState` 新增 `playIntent` / `resolveJob`，取流协程里三处用到 `intent != playIntent`
  （成功起播前、重试循环末尾、无源自动跳歌前后）。界面状态行只由最新那一轮写。

### 效果

连点 A→B→C：A、B 的请求被取消；万一它们已经回来了，也只是被丢掉（日志留一行 `resolve 丢弃 / resolve stale`）。
只有 C 起播，封面、歌词、出声三者始终是同一首。

### 验证

- iOS：`swiftc` 类型检查通过（CI 同文件清单），新增 4 条 SelfTest 断言（代次相同才放行 / 迟到的 A、B 丢弃 /
  同曲换源换轮同样丢弃），独立小跑 5/5；本机全量 selftest 仍在 KRC zlib 那段提前退出（Linux 桩，老问题）。
- Android：`compileReleaseKotlin` 通过；Windows 桌面：`compileKotlin` 通过。
- 缺口：无真机 / 无模拟器，三端的"连点"只能在真机上按 30 秒自查确认（见下）。

### 30 秒自查

在任意列表里 1 秒内连点三首不同的歌（比如 A、B、C），等 5 秒：
出声的必须是 C，且播放页封面/标题/歌词都是 C；进度条从 0:00 正常走，不再出现"放到一半突然换人"。

### 出包（三端同一版本线 v2.4.35 / 213）

| 端 | 产物 | 体积 | 校验 |
|---|---|---|---|
| iPhone | `JZ-Music-v2.4.35-ac43cdd-r141-ios-unsigned.ipa`（CI #141，双 job 全绿） | 2,727,027 B | sha256 `f190320e…cf9345`；包内 `2.4.35 (213)` / minOS 17.0 / 1 个 appex |
| Android | `releases/JZ音乐助手-v2.4.35.apk` | 29,875,521 B | `aapt2`：`com.jz.musichelper` / versionCode 213 / versionName 2.4.35 / minSdk 26 |
| Windows | `releases\windows\JZ Music-2.4.35-portable.exe`（单文件便携版） | 145,597,440 B | payload 指纹 `227ae760`；`JZ Music-v2.4.35-windows-x64.zip` 138.8 MB 一并留档 |

逻辑自测 **952 条断言 / 0 失败**（CI `logic-tests`），其中这轮新增 4 条（代次相同才放行、迟到的 A/B 丢弃、同曲换源换轮同样丢弃）。
本轮未发 GitHub Release（与 r140 同口径），三端包留在 `releases/` 与飞书群。
## iOS v2.4.34（212） · 2026-11-20（所有列表页加「定位到正在播放」）

老板 2026-11-20：歌单和列表越存越多，当前播的那首在第几行要自己滑很久。这一版给**每一个歌曲列表页**
加了右上角「定位」：点一下滚到正在播放那一行并闪一下；当前歌不在这张列表里就浮一句轻提示。
设计与口径见 `docs/ios/IOS-LOCATE-NOW-PLAYING.md`。

### 覆盖 8 个列表页

我的收藏 / 下载（已下载段）/ 搜索结果 / 榜单「查看全部」/ 最新单曲「查看全部」/
歌单广场详情 / 我的歌单详情 / 歌手页「热门歌曲」。

**故意不加**：发现页的横滑模块（六个模块各自成排，一颗按钮定位到哪个都说不清）、
歌手大全与歌单广场（列的是歌单/歌手，没有"某一首在第几行"）、播放页「播放列表」（本来就标着当前项）。

### 判定口径（`ListLocate`）

- ① `Song.id` 精确命中；同一首出现两遍取第一处。
- ② 跨平台按"同一条录音"认：**版本类相等 + 歌名归一化相近 + 歌手交集 + 时长 ≤4s**。
- 比 `NameMatch.sameRecording` 更严：不允许"歌手 + 时长对上、歌名不同"被判成同一首
  （同歌手两首时长相近会把用户定位到隔壁行）；原唱 ↔ Live ↔ 伴奏互不定位。
- 译名不同的同一首**不认**（宁可提示"不在这个列表"，也不跳错行）。
- `SelfTest` 新增 13 条断言钉住以上每一条。

### 交互

- 滚动用播放页歌词「回到当前」同款做法（0/60/160/340ms 各贴一次），避开 `LazyVStack` 远跳不居中。
- 高亮：朱砂淡底 + 左侧竖条，1.6s 后淡出；Reduce Motion 下降级为淡入淡出。
- 提示：没在播放 / 不在此列表 / 列表还是空的，三种说法分开，不弹窗、不改播放。
- VoiceOver 播报「已定位到第 N 首：歌名」；按钮有 44pt 命中区与完整标签。

### 其它

- 下载页的行按 `DownloadItem.id` 认（同一首歌可以有两档音质，`song.id` 会撞）。
- 新增 `Services/ListLocate.swift`、`Views/NowPlayingLocate.swift`，并登记进手写 pbxproj 与 CI 的 selftest 编译清单。

**出包**：CI #140（`df24c0c`）· `JZ-Music-v2.4.34-df24c0c-r140-ios-unsigned.ipa` · 2,727,238 B ·
sha256 `33a14bc273e85fc4229d6c7d28f7cc8ca174fbc46525623093e60cb451c1f350` · 包内 `2.4.34 (212)` / minOS 17.0 / 1 个 appex。
（逻辑自测 13 条新断言 + 未签名 IPA 两段全绿；飞书群已收到包。本轮没发 GitHub Release，
包只在飞书群与本地 `releases/` 归档；README 里的下载表仍指向 v2.4.33。）

## iOS v2.4.33（211） · 2026-11-20（在线播放降到 320k、无损只给下载；后台播完不换歌修掉；广场歌单详情加缓存）

老板 2026-11-20 拍板的两批改动，一次提交、一次出包。诊断过程与证据见 `docs/ios/IOS-BACKGROUND-ADVANCE.md`。

### A 在线播放降档（≤320k，无损只用于下载）

- 播放链档位从 `.lossless` 改成 `.high`（`PlayerEngine.playbackQuality`），下载默认档仍是无损。
- **FLAC/WAV 不进播放链**：新 `PlaybackQualityRules.isPlayable` 按「容器 + 实测码率」过滤（≥601kbps 也算无损）；
  排名按实测码率 320 > 256 > 128，码率算不出的垫底。`SelfTest` 新增 12 条断言钉住这几个门槛。
- 下线 `scheduleQualityUpgrade`（它会偷偷把播放链升到 FLAC），换成 `schedulePlaybackUpgrade`：
  只在 ≤320k 之内补更高码率；已经在 320 档就不再白跑一轮 15s 的完整排名。
- **补「酷我官方」后端**（`KuwoOfficialAdapter`，`anti.s?rid=`）：妖狐酷我只回 FLAC（实测 740k），
  按新口径会被过滤掉，而酷我歌的播放链只有它一条——不补的话歌单广场 / 热门音乐 / 最新单曲会全部没声。
  实测官方接口回 **129kbps mp3**（audio/mpeg，2,302,801 B / 143s），正是"≤320k 的那一条"；
  更高码率交给起播后的跨平台升档（`br=320` 服务端不认，回的是约 181KB 残片，不要用）。
- A5：删掉两处 `deadSongKeys.insert`（`rejectSource` 与 `handleNoSource`）——单条源失败不再升级成整首歌失败。
- A6：**同曲换源**——播放失败先在同一首歌内换下一条候选（`rejectedSourceURLs` 记下坏 URL，取流链自动跳过），
  `pendingRestoreSeconds` 把进度 seek 回原位；换满 3 条（`PlaybackRules.maxSameSongSwitches`）才跳歌并明说。
- A7：播放页胶囊与设置页如实写「高品 320k（无损仅下载）」；本地文件（含下载的 FLAC）照实写「本地播放」。

### B 后台播完不换下一首

- B1 **预取下一首 URL**（`PrefetchRules`：剩余 20–30 秒触发；随机模式先钉住下一首下标，
  预取和真正换曲用同一个），播完直接 `replaceCurrentItem` + `play()`，空档目标 ≤0.3s。
  只预取 URL，**不预取音频字节**（瓶颈是取源决策，不是下载）。
- B2 `beginBackgroundTask` 包住跨曲取源（30 秒，配对 `endBackgroundTask`，到期回调里自清）。
- B3 回前台自愈 `recoverIfStalled()`（用户自己暂停 / 来电打断 / 已判定无源，三种情况不碰），
  并修掉 `toggle()` 里 `if isResolving { return }` 导致的"回前台点播放没反应"。
- B4 自然播完这条路径**不先暂停**（`goTo(pauseFirst: false)`）；"换曲先暂停"只保留给用户手动切歌（r71 原意）。
- 取流改**先到先用**（`DownloadResolver.firstPlayable`）：第一个过「身份闸 + ≤320k」的候选立刻用，
  不再等齐三个后端（实测三个 primary 后端从没有一次在 1.8s 内等齐：gdstudio 0.4–0.9s、oiapi 1.4–2.1s、妖狐 2.0–4.9s）。
- 新增「设置 → 播放诊断」（`PlaybackDiagnosticsView`）：最近 200 条
  `didPlayToEnd / goTo / resolve 起止 / item ready / play`，每条带时间戳与 `applicationState`，可复制、可清空。

### C 广场歌单详情缓存

- `Caches/playlist-details/<pid>.json` + `Codable`，读取顺序 内存 → 磁盘 → 网络，TTL 24 小时；
  **回前台不自动刷新**，只有下拉刷新才重取；页头写「刚刚 / x 分钟前 / x 小时前更新」。
- 导入的「我的歌单」不动（它本来就是内存 + `Documents` 快照、零网络）。
- 诊断页显示 `KuwoPlaylist.detailNetworkCalls`：缓存命中时这个数不涨，就是"再来一次 0 请求"的直接证据。

**版本**：iOS 2.4.33（211），Android versionCode 211 / versionName 2.4.33 同步（本期 Android 无改动）。

**出包**：CI #138（`44ec0a8`）· `JZ-Music-v2.4.33-44ec0a8-r138-ios-unsigned.ipa` · 2,660,408 B ·
sha256 `98cdb71dcc4cb012ccfe20df1d2074801e40c8df708b2817370846e25ec8a083` · 包内 `2.4.33 (211)` / minOS 17.0 / 1 个 appex。
（逻辑自测 + 接口实测 + 未签名 IPA 三段全绿；飞书群已收到包。）

**同一轮顺手修的《DARK ARIA》跳过**：老板报的「网易导入歌单里 泽野弘之《DARK ARIA》一点就被跳过」——
实测这首歌在四家都有源（网易 gdstudio 首选是 24bit/48k「超清母带」FLAC，28.5MB，整首解码通过、时长 141.744s 与元数据一致），
**断点在播放层**：旧 `rejectSource()` 失败后直接 `goTo(下一首)`，同一首的其它源一次都不试。A5 + A6 之后：
单条源失败不再把整首歌判死，先在同曲内换源；而播放链已不许 FLAC 进（A），这首歌会直接走 320k mp3。

## iOS v2.4.32（210） · 2026-11-19（修：周杰伦《青花瓷》没词——④ 按名字搜不到，改按平台 id 直取官方词）

老板反馈《青花瓷》加载不出歌词。复现与定位：

- 你歌单里这首是网易云 `id=185811`（239s）。**词源本身有词**：网易官方按 id 能拿到 65 行、
  酷狗 KRC 44 行、LRCLIB 有 239s 同步词——不是"没有歌词"。
- 断点在取词链：① 只对酷我歌生效；**④ 网易云兜底是按「歌名+歌手」重新搜**，而周杰伦的歌
  2021 年已从网易云**搜索索引**下架——实测搜「青花瓷 周杰伦」前 15 条全是翻唱、身份闸全拒。
  于是这首只能靠 ②酷狗 / ③LRCLIB；它们一旦超时/被网络拦（8 秒总预算），整首就没词。

修法：新增 **①b 平台官方词（按 id）**——网易（`/api/song/lyric?id=`）与 QQ
（`fcg_query_lyric_new?songmid=`）在平台 id 精确时直接问官方，各 1 个请求、不搜索。
它不改变 r74 定的 ①②③④ 相对顺序，只是不让"按名字猜"的 ④ 去猜平台已经有的 id。
实测：网易 `185811` → 65 行；QQ `002qU5aY3Qu24y` → 44 行。

**版本**：iOS 2.4.32（210），Android versionCode 210 / versionName 2.4.32 同步（本期 Android 无改动）。

## iOS v2.4.31（209） · 2026-11-19（验证：重新导入同一歌单 = 替换旧快照）

老板验证项：网易云歌单更新后重新导入，会不会变成两条？

结论：**会替换，不会新增**。导入合并规则从 `MyPlaylistStore.add` 里抽成纯函数
`PlaylistImport.replacing(_:with:)`：按 `ImportedPlaylist.id`（平台 + 歌单号）先删旧再插新，
替换后排在列表最前、`importedAt` 换新（心动模式导入通道的权重按新时间重算）。

歌单号来自链接、与歌单内容无关：实测 `163cn.tv/blnw8qCg` 两次都落到 `id=7547299268`，
短链 / 网页 / App 分享三种入口解析出同一个号，所以"换个入口再导入"同样是替换。

**新增断言**（SelfTest「导入歌单：重新导入 = 替换」）：同链接两次导入 id 相同、替换后只剩一条、
留下的是新快照（歌曲与 importedAt 都换新）、不同歌单号各占一条、同号不同平台算两条。

**已知边界**（已写进 `IOS-PLAYLIST-IMPORT.md`）：酷狗新版 `gcid_xxx` 链接与老版数字链接把不同
形态的 id 当 `sourceID`，同一张酷狗歌单用**两种不同形态**的链接各导一次会被当成两条
（同一形态重复导入仍是替换）；网易 / QQ / 酷我不存在这个问题。

**版本**：iOS 2.4.31（209），Android versionCode 209 / versionName 2.4.31 同步（本期 Android 无改动）。

## iOS v2.4.30（208） · 2026-11-19（心动模式第五通道「导入歌单」；猜你喜欢新用户隐藏）

两条都是老板 2026-11-19 的口径：

**① 心动模式加「导入歌单」权重，也能按导入歌单推荐**

- 画像从四通道变**五通道**：下载 **1.00** > 收藏 **0.80** > **导入歌单 0.70** > 搜索 **0.60** > 播放 **0.40**；
  膝点 120（一张几百首的大歌单不会把收藏/搜索压死），按导入时间 **30 天半衰期**老化。
- 导入歌单同时是①级「旧爱位」的候选来源：`HeartbeatEngine.playlistCandidates` 直接取本地快照，
  零网络、歌自带平台 id；48 小时内听过的不进；理由写「来自你导入的《歌单名》」。
- 结果：没下载/收藏/搜索、**只导了几张歌单**的用户也能跑心动模式——新歌位按歌单里的 top 歌手召回，
  旧爱位播放歌单里的歌。下载/收藏过的歌理由仍优先显示下载/收藏（证据不被歌单盖掉）。
- 跨歌单重复的歌只算一次；候选的 `known` 档位 72（比收藏 85 弱一档：整张歌单不一定首首都爱听）。

**② 猜你喜欢改成和「我的歌单」一样的显示逻辑**

- 没有最近播放（纯新用户）时**整块隐藏**：不占位、不留标题、不再显示"多听几首会长出来"的空态条；
- 听完第一首歌后 `onChange(recentSongs)` 触发 `refreshGuessIfStale`，模块自动出现；
- 有历史但这一轮没挑出歌时只给一行「暂时没有合适的推荐」，不再用空态引导误导。

**验证**：新增断言——五通道权重顺序、导入歌单进画像（top 歌手/口味向量）、下载权重仍压过导入、
歌单理由文案、72 档加成、下载理由优先、无导入时画像仍为空。

**版本**：iOS 2.4.30（208），Android versionCode 208 / versionName 2.4.30 同步（本期 Android 无改动）。

## iOS v2.4.29（207） · 2026-11-19（修：网易「我喜欢的音乐」729 首只导进来 6 首）

老板真机反馈：导入网易云「我喜欢的音乐」（分享短链 `163cn.tv/blnw8qCg`）显示成功，但只有 6 首。

**根因在网易接口层，不是链接识别 / 解析**：短链跟 302 落到
`y.music.163.com/m/playlist?id=7547299268&userid=7953262700`，id 取得对；再请求
`api/v6/playlist/detail` 返回：

```text
name=我喜欢的音乐  specialType=5  privacy=0  trackCount=729  tracks=6  trackIds=729
```

歌单是公开的（privacy=0），元信息与 `trackIds`（729 个）都拿得到，唯独 `tracks` 被截成 6 首
——匿名访问「我喜欢的音乐」时接口只给试听预览。旧代码只读 `tracks`，接口给 6 首就只导入 6 首。
这和"需要登录"不矛盾：公开歌单不登录也能读，被截断的是歌曲数组。

**修法**：`tracks` 不满 `trackIds` 时，按缺的 id 批量补 `api/song/detail?ids=[...]`
（实测一次 200 个 id 正常、约 620 KB/4 s；500 个会回空数组），再按歌单顺序合并。
补回来的单曲字段是 `artists / album / duration(ms)`，与歌单详情的 `ar / al / dt` 不同名，
解析层两种都认。导入大歌单时导入页显示"正在读取歌单…大歌单要十几秒"。
新增断言：trackIds 读取、两种单曲字段、按序合并/跳过取不到的 id、补歌 URL 编码。

**版本**：iOS 2.4.29（207），Android versionCode 207 / versionName 2.4.29 同步（本期 Android 无改动）。

## iOS v2.4.28（206） · 2026-11-19（导入歌单：QQ / 网易 / 酷我 / 酷狗）

老板想做"导入歌单"：给一个分享链接，把别家的歌单搬进来。先验证可行性，四家都实测通了（匿名、
无登录、无 cookie）：

| 平台 | 接口 | 实测 |
|---|---|---|
| QQ | `c.y.qq.com/.../fcg_ucc_getcdinfo_byids_cp.fcg?...&disstid=<id>`（必须带 `Referer: y.qq.com`） | 老板给的《2001-2010》回 102 首 |
| 网易 | `music.163.com/api/v6/playlist/detail?id=<id>&n=1000&s=8` | 热歌榜回 200 首（`n` 上限 1000） |
| 酷我 | 复用 `KuwoPlaylist`（wapi `playListInfo`，分页 100） | 310 首歌单可读满 |
| 酷狗 | `mobiles.kugou.com/api/v3/special/{info,song}?specialid=<id>` | 83 首；新版 gcid 链接先从 H5 页抠 `specialid` |

落地：

- **入口只在设置页**「导入歌单」（粘贴链接 / 从剪贴板粘贴；失败用 `StatusLine` 说人话；
  已导入列表可左滑删、可清空）。设置「歌单」分组只显示一个入口 + 已导入个数。
- **发现页「我的歌单」模块只在导入过以后出现**：没导入时最近播放下面直接就是最新单曲，
  中间不加东西、不加标题。出现时位置在「最近播放」与「最新单曲」之间，模块样式对齐最新单曲
  （横滑宽卡：左半封面、右半同图糊底 + 白字），右上角「查看全部」→ 我的歌单整页。
- 点某个歌单进详情页，版式对齐「热门音乐 → 查看全部」：页头（名字 + `N 首 · 平台 · 创建者`
  + 播放全部）+ 统一 `SongRow` 带名次；**零请求零 loading**（本地快照）。
- **加载一次后写死**：导入时把歌名/歌手/专辑/时长/封面/平台歌曲 id 全存进
  `Documents/my_playlists.json`，之后进详情、播放、下载都不再请求歌单接口（`ImportedPlaylist`）。
  一次最多 1000 首 / 10 页；同一链接重复导入＝覆盖。
- 解析口径：QQ 用 `songmid`、封面拼 `T002R300x300M000{albummid}`；网易 `dt` 毫秒转秒、`id=0` 丢掉；
  酷狗 `filename` 拆「歌手 - 歌名」、封面 `{size}`→400；四家统一按 `Song.id` 去重、http→https。

**验证**：`ios/SelfTest/main.swift` 新增「导入歌单：链接识别」「四家解析（纯函数）」两节约 30 条断言；
`docs/ios/IOS-PLAYLIST-IMPORT.md` 记录了四家实测、链接形态与三条已知边界（私密歌单读不到、
网易超 1000 首截断、酷狗 gcid 依赖页面结构）。

**版本**：iOS 2.4.28（206），Android versionCode 206 / versionName 2.4.28 同步（本期 Android 无改动）。

## iOS v2.4.27（205） · 2026-11-19（心动模式真机反馈修复：自动跳歌 / 切歌卡 10 秒 / 种子权重）

老板真机录屏（87 秒，v2.4.26 r131）三条问题，逐条修：

**① 切到《淋雨一直走》后没动它自己跳走了**

两个原因叠在一起：

- **后台升档换源**：心动曲目从预取的 320k 本地文件起播后，又按老链路跑了一次"无损升档"，
  `swapToBetterSource` 会 `replaceCurrentItem` 换成远端流。新 item 要重新缓冲，而且那条远端源一旦
  失败/时长对不上，就走 `rejectSource` → 自动跳下一首。**现在心动曲目不做升档**（见取舍）。
- **迟到的播完通知**：切歌瞬间旧 item 的 `didPlayToEndTime` 可能晚到，`handleTrackFinished` 会再推进一首。
  现在结束通知必须满足两个条件才处理：**是当前正装着的那个 item**，且**距上次主动切歌 > 1.2 秒**。

**② 切下一首明显卡一下（《EXCUSE ME》也卡）**

- **预取改成两段式**：原来 `makePick` 要等整首下载完才返回，所以"下一首"常常还没就绪，切歌只能现场解析
  （1-8 秒）。现在**解析完（≈2-4 秒）就算可用**，`upcoming` 立刻有候选；整首落盘在后台继续，
  落盘后回填 `localURL`。用户提前按下一首时走已解析的 `streamURL`，不再等下载。
- **缓存清理加 10 分钟宽限**：原来"当前 + 待播"之外的缓存立刻删，切歌那一瞬间"即将播放"的那首可能
  正被 `AVPlayer` 打开，删掉就播放失败 → 跳歌。现在 10 分钟内的文件一律不动。
- 心跳预取任务按歌曲 id 去重，播放器取走时立即取消，省流量。

**③ 不该按"当前播放的歌"切歌**

- 种子相似度权重 **0.22 → 0.06**；腾出来的份额给"口味余弦 0.30→0.34""歌手亲和 0.18→0.26"。
- **召回不再把种子歌手当查询词**：只有画像为空（冷启动）时才用种子歌手。
- 种子当推荐理由的门槛 55 → 70（几乎同源才说"和《X》同风格"）。
- 理由优先级改为 下载 > 收藏 > 搜索 > 常听歌手 > 种子 > 探索；切进心动时的文案从"以《X》为种子"
  改成中性的"正在按你的口味选歌…"。
- 录屏里"BESTie → 周杰伦 → BESTie"的来回，就是种子歌手进召回后又被播放历史反向强化的闭环，现已拆掉。

**版本**：iOS 2.4.27（205），Android versionCode 205 / versionName 2.4.27 同步（本期 Android 无改动）。

## iOS v2.4.26（204） · 2026-11-19（心动模式：播放页第四种播放模式）

老板口径：只做 iOS；四通道权重 **下载 > 收藏 > 搜索 > 播放**；新旧比例在设置页做成滑杆；
要有「不感兴趣」；没数据时用热门兜底（"什么算热门"要有定义）。

**播放模式（第四态）**

- `PlayMode` 加 `heartbeat`，循环顺序 `单曲 → 列表 → 随机 → 心动 → 单曲`；`nextIndex/previousIndex`
  在心动下是 **index ± 1**，末尾返回 nil（不取模回到开头）。
- 心动模式的 `queue` 变成"本次会话队列"（已播 + 当前），新歌追加、index 跟过去——
  上一首 / 播放列表 / 桌面歌词全部天然可用。

**算法（`HeartbeatRules`，纯函数，CI 断言）**

- 四通道画像：先**软饱和**再加权（`W·(1−e^(−n/K))`，K=5/8/10/30）。不饱和的话 500 条播放一定压死
  3 条下载，权重顺序名存实亡。已有断言钉「30 次播放输给 3 次下载」。
- 时间衰减半衰期：下载 60 天 / 收藏 45 天 / 搜索 10 天 / 播放 14 天；播放质量按「已听秒 / 总时长」0.3~1.0；
  搜索只有「搜完真的听了」才算满权重。
- 打分：`0.30 口味余弦 + 0.22 种子相似 + 0.18 歌手亲和 + 0.12 旧爱 + 0.06 平台序 + 0.06 新鲜 + 0.06 搜索命中`。
- 惩罚：本会话放过 / 不感兴趣 / 同歌手 20 首内 ≥3 次 = 硬过滤；同歌手最近 2 首 ×0.3；7 天内听过 ×0.15；
  与最近 5 首风格标签不相交 ×0.55（治"风格突兀"）。
- MMR 打散；新旧调度用 Bresenham 图案（1/3 → 新新旧，第 1 首永远新），旧爱池排除 48 小时内听过的。

**链路**

- 起播 2 秒后开始规划（避开本曲取流）→ 召回（种子歌手 / 画像 top 歌手 / 一条搜索词，并发搜）→ 排序 →
  n1、n2 解析并整首落盘 → 播完**本地文件直接起播** → 再补一首。稳态每听一首只多下 1 首。
- 没赶上预取时：等最多 10 秒 → 现场只解析流地址（不下载）→ 四级梯子 → **退回队列顺序**
  （列表继续 / 只有一首就重播），理由条提示「暂无新歌，先按列表继续」。只有连续 3 首无源才真停。

**冷启动 / 兜底（"热门"的定义）**

- 「大家都在听」= **酷我官方热歌榜的名次**（与发现页「热门音乐」同一个榜，按日更新）。取前 60 →
  只留原版（去 Live/翻唱/伴奏）+ 同歌手 ≤2 → 前 20；剔除 7 天内听过的、不感兴趣的。
- 不用接口播放量（缺失/不可信）、不用"多平台都搜得到"（偏向老歌）、不用站内统计（单机只有一个人）。
- 四级梯子：个性化（冷启动先试种子歌手）→ 热歌榜 → 自家资料库（允许重播）→ 内置精选池搜索。

**界面**

- 播放页标题下一行：推荐理由 + 「不感兴趣」；菜单里也有「不感兴趣」。
- 播放列表顶部「即将播放 · 心动模式」：可点播、可 ✕（不感兴趣）。
- 设置页「心动模式」：熟悉度滑杆（0~0.6，默认 1/3）+ 不感兴趣计数 + 一键恢复。
- 锁屏副标题显示「心动模式」。

**配套**

- `LibraryStore` 新增 `favoriteDates` / `searchDates`（老用户按列表顺序回填近似时间，升级不丢收藏）。
- `SettingsStore.heartbeatOldShare`（键 `heartbeat_old_share`）。
- SelfTest 新增 31 条断言；`logic-tests` 的 `swiftc` 清单加入 `HeartbeatRules.swift`。
- iOS `MARKETING_VERSION 2.4.26 / CURRENT_PROJECT_VERSION 204`（原来还停在 2.4.11/189），
  Android `versionCode 204 / versionName 2.4.26` 同步——本期 Android 无功能改动。

**边界**

- 无缝是 L1：下一首整首在本地，但 `AVPlayer.replaceCurrentItem` 仍有几十毫秒启动间隙，不是真 gapless。
- 30 秒切歌目前只降该次播放的质量分，没有形成"这个歌手老被切"的显式惩罚（入口留着）。
- 文档：[docs/ios/IOS-HEARTBEAT.md](docs/ios/IOS-HEARTBEAT.md)、[docs/design/心动模式-设计方案.md](docs/design/心动模式-设计方案.md)。

## iOS + Android v2.4.25（203） · 2026-11-19（下载链改成「全收集 → 淘汰 → 打分 → 取第一」）

老板口径纠正：**"并发首发、先到先播"只属于播放链，下载链不许**。旧实现就是谁先回来用谁，
而 QQ·cyapi 的 97kbps m4a 往往第一个回来，于是"选了无损只下到 128k"。

**下载链（forDownload）**

- **收集**：本平台后端 + 妖狐 + 跨源候选（网易 gdstudio/oiapi、酷狗、QQ）全部并发发出，
  总预算 **15s**，到期就用已收到的候选（`DownloadResolver.collect`，逐任务按剩余预算超时，不丢部分结果）。
- **身份闸（淘汰制，不是打分）**：歌手 token 交集 + 时长 ≤4s + 版本类一致；副标题/译名放行。
  不过的直接淘汰，不参与排名。
- **打分排序**：① 档位（无损 ≥800k > 320k > 256k > 128k）→ ② 版本匹配（原唱 > 官方 Live > 其它）
  → ③ 时长贴近 → ④ 来源可靠性（实测有体积/码率、Range 正常、**官方 CDN 直链 > 聚合接口**）
  → ⑤ 响应速度（**只在同分时**用）。
- **取第一 → 下载前校验**（体积 >0 / 后缀与容器一致 / 无损 ≥15MB 且 ≥3MB）→ 不过就退第二名，
  仍然只能是被身份闸放行的同曲同版本。
- **诊断**：弹层单列「第 N 名 … 分[档/版/时/可靠]」的完整排名表 + 「选中 第 N 名」。

**播放链（起播速度优先，另一套策略）**

- 本平台 + 妖狐并发，**质量窗口 1.8s**：窗口内收到的候选里取分最高的先起播；
  窗口内没有源才等完整排名。
- 起播后台继续跑下载链排名，**档位更高才替换**（保留播放进度，同一首只换一次）。

**配套修正**

- **妖狐搜索串 = 核心歌名 + 主歌手**：原来把「(恋爱的条件) (LOVE OPTIONS)BESTie (베스티)」整串拼进去，
  妖狐先命中 `(INST)` 伴奏版（23,473,944 B）；改成「연애의 조건BESTie」后返回的是**原唱无损**
  （26,251,814 B，与 QQ 搜索里的 `sizeFlac` 一字节不差）。
- **妖狐版本防线改用"版本类"判定**：`(LOVE OPTIONS)` 这类官方英文副标题放行；`(Inst.)` / `(Live)` /
  `(粤语版)` 仍然拦。
- `StreamSource.rangeOK`（Optional，旧数据解码兼容）：Range 支持度进入可靠性评分。
- SelfTest 新增 8 条：档位优先于速度 / 无损档判定 / 26MB 过校验 / 2.4MB 判失败 /
  后缀 flac 装 mp3 判失败 / 妖狐搜索串两条。

**验收（《연애의 조건 / BESTie / 194s》，本机实测候选 + 新算法）**

| 排名 | 后端 | 容器/码率/体积 | 档/版/时/可靠 | 判定 |
|---|---|---|---|---|
| **1（选中）** | **妖狐酷我** | FLAC 1082kbps 26,251,814 B | 1000/300/100/110 | 无损 |
| 2 | gdstudio 网易 | FLAC 1087kbps 26,361,898 B | 1000/300/100/90 | 无损 |
| 3 | cyapi QQ | M4A 97kbps 2,359,755 B | 200/300/100/90 | 标准 |

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.25-b94679d-r129-ios-unsigned.ipa`（2,343,142 B） | `aff51039…8f6f3417` |

CI **#129 / `b94679d` / logic tests 绿（SelfTest 退出码 0）+ IPA 已进群**。
（#127 因排名引擎重写时误删 `DownloadResolver.isExact` 红过一次，同轮已补回；
顺手给 logic-tests 加了失败日志推飞书——之前它失败时群里一片安静。）

## iOS + Android v2.4.24（202） · 2026-11-19（同曲判定按老板口径重写 + 检索不再"非空即成功"）

**2.4.23 真机（14:48 截图，同一首歌《연애의 조건》）**：仍是「只有 标准 128k」。
关键线索是那句 `网易检索 官方 10(237ms) 收0丢3`，丢的三条是《爱情转移》陈奕迅 259s、
《富士山下》259s、《爱情转移·2023》223s，而源曲是 194s —— **官方回的 10 条根本不是这首歌**。
r125 顺着"10 条被身份校验拦了"去放宽同曲判定，方向打偏了。

**两条根因（本机实测复核）**

1. `NeteaseLookup` 把"返回非空"当检索成功：官方一回 10 条就 `return`，
   gdstudio / meting 两条兜底**从未执行**（弹层 debug 里永远只有「官方…」就是这个原因）。
2. 同曲判定要求"歌名归一化相等"，把《恋爱的条件》与《연애의 조건 (Love Options)》判死。
   而酷我妖狐对这首歌**确实有一条真无损原唱**：`car-er.kuwo.cn/…/F000001DUfbk2K0Pzn.flac`，
   Content-Range 总长 **26,251,814 B**，与 QQ 搜索里同曲的 `sizeFlac` **一字节不差**（1082kbps）。

**改法**

- **同曲判定重写**（`NameMatch.sameRecording`）：歌手优先（无交集直接拒）→ 时长 ≤4s 硬闸门 →
  歌名只做辅助（译名/副标题不同也放行）。版本类（live / 伴奏 / inst / remix / 翻唱 / 纯音乐 / dj /
  演唱会 / 粤语版 …）仍然拦，`(LOVE OPTIONS)`、`(恋爱的条件)` 这类**译名/副标题不算版本**。
  `NeteaseLookup.relaxedSame` 不再单开一套规则，直接复用同一口径。
- **`NeteaseLookup.lookup(keyword:src:)`**：验收标准改成「至少 1 条通过同曲判定」，
  不通过才继续 gdstudio → meting；每个源都输出「返回几条 / 收下几条 / 耗时」。
- **诊断留痕（弹层单列、不截断）**：源曲元数据 / 网易**实际请求 URL（解码后）** /
  网易响应前 3 条「歌名|歌手|时长」/ 妖狐结果。降级那句人话不再塞 240 字细节
  （旧实现正好把妖狐那轮切掉，三轮都没定案）。
- **`APIClient.encode` 去掉 `?? s` 危险兜底**：编码失败退化为逐字节百分号编码，
  绝不把未编码原文塞进 URL（否则 `URL(string:)` 一失败，整个检索就变成"0 条"，日志还看不出来）。
- **SelfTest 新增 10 条断言**：译名不同判同一首 / `(Inst.)` 拒 / 别的歌拒 / 粤语版拒 /
  时长差 11s 拒 / `(LOVE OPTIONS)` 不算版本 / `(Inst.)` 归 inst / 两个平台差 1s 通过 …

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.24-31ac764-r126-ios-unsigned.ipa`（2,334,034 B） | `5b5efe4f…a9bd624c` |

CI **#126 / `31ac764` / logic tests 绿（SelfTest 退出码 0 = 全部断言通过，含新增 10 条）**。

## iOS + Android v2.4.23（201） · 2026-11-19（检索到 10 条却全被同曲判定拦掉）

**2.4.22 弹层的关键信息**：「网易检索 **官方10(431ms)**」——检索本身在真机上成功了（431ms 拿到 10 条），
但候选分布仍是「QQ3/酷狗 3」、网易 0。也就是说这 10 条全部被 `sameSong` 的身份校验丢掉了。

**两条改法**

1. `NameMatch.normTitle` / `singerTokens` 先做 Unicode NFC 归一：韩文/日文歌名在两端可能一边 NFC
   一边 NFD（"연애의 조건" 的 NFD 是 ᄋᆢᆫ애…），字节不同、人看着一样，不归一化就会把同曲判成不同曲。
2. 新增 `NeteaseLookup.relaxedSame`：专用检索本身就是拿「歌名 + 歌手」去搜的，所以对它的候选放宽一档——
   歌名归一化后必须相同（或差 ≤2 字且互相包含），歌手 token 有交集、或候选无歌手信息就放过；
   歌名不同的 DJ/翻唱/别的歌一律不当同曲。
3. 诊断补全：被丢掉的候选连「歌名|歌手|T/S|时长」和**源曲元数据**一起写进弹层，note 上限 160→240 字。

**本机验证**：`plan` 仍拿到 3 条网易无损；诊断输出「官方7(493ms) 收4丢3：…|Ts|319 …」，
丢掉的正是《动感旋律版》这类 DJ 变体——说明放宽后挑中的仍是原唱。

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.23-c19f31d-r125-ios-unsigned.ipa`（2,327,638 B） | `fab2ab51…d5600290` |
| Android | `JZ-Music-v2.4.23.apk`（29,875,521 B） | `a59ce5dc…21eb27e5` |

CI **#125 / `c19f31d` / 805 条断言全绿**。
## iOS + Android v2.4.22（200） · 2026-11-19（网易检索单独成链 + 耗时诊断）

**2.4.21 弹层给的线索**：候选分布「QQ3/酷狗 3」——网易 **0**；连 gdstudio 兜底也没出候选。

**按老板要求反查了 APK**：把 `JZ-Music-v2.4.21.apk` 的 dex 拆出来提取全部接口串，
和 iOS 侧逐条对照——`gdstudio / oiapi / cyapi / music.163.com / search.kuwo.cn / getSongInfo / yaohud`
**完全一致，没有 iOS 缺的隐藏通道**。所以"照搬 APK"拿不到新东西：两端逻辑本来同源，
差的是运行时（手机上搜索/取流这层跑不通，落到了 8s 平台预算上）。

**改法**

- 新增 `NeteaseLookup`：下载换源单独跑「网易 id 检索」，三源各自独立超时
  ① 官方 `/api/search/get`（4s）② gdstudio 搜索（6s）③ meting 搜索 `api.qijieya.cn`（6s）
- meting 返回项没有 id，只有 url → 新增纯函数 `neteaseId(fromMetingURL:)` 从 query 抠 id
- `candidateList` 把检索结果并入候选（按 key 去重），`candidateSummary` 会显示网易条数
- 诊断带耗时：「网易检索 官方7(1331ms)/gdstudio0(6002ms)/meting0(6001ms)」——能区分超时与 0 条
- 妖狐（酷我通用兜底）预算 12s→20s

**本机验证**：网易检索「官方7」1.3s；plan 仍拿到 3 条网易无损；候选分布「QQ1/网易4/酷狗3」。

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.22-43c9844-r124-ios-unsigned.ipa`（2,325,703 B） | `3aefaf6e…bce232de` |
| Android | `JZ-Music-v2.4.22.apk`（29,875,517 B） | `cc43d34c…bffcd4df` |

CI **#124 / `43c9844` / 799 条断言全绿**。
## iOS + Android v2.4.21（199） · 2026-11-19（网易候选搜不到 → gdstudio 搜索兜底）

**2.4.20 弹层给的线索**：「跨源失败（酷狗·酷狗官方:解析失败(errcode 10) ×3）」——失败列表里**没有网易**。
6 条跨源候选全来自 QQ/酷狗，说明问题不在取流，而在**搜索根本没搜到网易条目**。

**根因**：跨源找网易 id 靠官方 `music.163.com/api/search/get`。它在真机上对 iOS 这侧会回空 / 405 / 卡住；
而 `searchAll` 给每个平台的预算只有 8s，官方一卡，网易整平台被判空，任何兜底都来不及跑。

**改法**

- 官方搜索超时 15s→4s、补封面 3s（把 8s 预算留给兜底）
- 官方没结果 → `NeteaseSearchAdapter.gdstudioSearch`（`types=search&source=netease`，与取流同域）
- gdstudio 搜索不返回时长 → 候选 `duration=0`（`sameSong` 跳过时长闸门）；取流侧用接口自报
  `br`/`size` 定档（新增 `QualityFacts.quality(container:kbps:)`，探测失败也不再整条后端判死）
- 诊断增强：降级弹层写候选分布「跨源试 8 条（QQ1/网易4/酷狗3）」
- SelfTest：兜底映射（去重 / 丢无 id / artist 归一 / duration=0）、接口自报码率定档

**本机验证**（真实网络）：兜底搜索拿到 10 条（含 BESTie 27867073 / 29027620）；`duration=0` 取流仍判
`q=lossless / fmt=flac / 1086kbps`；完整 plan 拿到 3 条网易无损。

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.21-9b74c39-r122-ios-unsigned.ipa`（2,319,132 B） | `19aa097d…30f09f2a` |
| Android | `JZ-Music-v2.4.21.apk`（29,875,517 B） | `5ee188ad…ec53caa3` |

CI **#122 / `9b74c39` / 795 条断言全绿**。
## iOS + Android v2.4.20（198） · 2026-11-19（真机探测链修复：2.4.19 仍只能 128k）

**老板反馈**：装 2.4.19 后《연애의 조건》还是找不到 flac。新弹层自带的诊断给了关键信息——
「本平台 1 条（QQ·标准 128k）· 跨源试 6 条 · 妖狐失败」：跨源确实打了，但网易/酷我这两路
（都要经过 `StreamVerifier.inspect` 探测直链）在真机上全灭；只有一次性 GET 的 cyapi QQ 成功。

**根因**：iOS 的 `URLSession.bytes(for:)` 对着 126.net / 酷我 CDN 会"连接成功但读不到字节"，
`inspect` 返回 nil → 适配器抛错 → 整条后端被判"没源"。本机/WSL 有自己的 Foundation 桩，跑不出这个现象，
所以 2.4.19 的修复（容器识别 + 档位口径 + 换源顺序）虽然都是真问题，却没修到这一层。

**改法（三条独立路径，任一条通就能定档）**

| 路径 | 做法 |
|---|---|
| ① peek | 自己接 `URLSessionDataDelegate`，收到 ≥16 字节立刻 cancel（不拉整首 25MB，也不依赖 bytes(for:)） |
| ② 再 peek | 换一次连接，覆盖边缘节点抖动；外面再套硬超时，delegate 不回调也不会挂住流程 |
| ③ HEAD | 只读 `Content-Length` + `Content-Type`，容器认不出也能靠码率反推档位 |

- Referer 按域名给：126.net→music.163.com、酷我→kuwo.cn、酷狗→m.kugou.com、QQ→y.qq.com（以前一律 music.qq.com，部分 CDN 会 403）
- `inspect` 超时 12s→5s；下载侧单后端 18s、整轮 45s（接口取 URL 的时间要留出来）
- `resolveResult` 记录每个后端失败原因（超时 / 解析失败 / HTTP 403），降级弹层直接列出「本平台后端失败（…）· 跨源失败（…）」
- Android 同步按域名 Referer

**本机验证**（真实网络，同一首）：5s 拿到 3 条网易无损，容器识别为 **flac**（2.4.19 时代是 unknown/mp3）——
说明 peek 这条路径真的读到了容器头。

| 平台 | 文件 | sha256 |
|---|---|---|
| iPhone | `JZ-Music-v2.4.20-4d6af59-r121-ios-unsigned.ipa`（2,313,963 B） | `14548d5d…bfcbfe819` |
| Android | `JZ-Music-v2.4.20.apk`（29,875,521 B） | `f3007ed1…8dbeba549e` |

CI **#121 / `4d6af59` / 787 条断言全绿**。
## iOS + Android v2.4.19（197） · 2026-11-19（下载音质不误降级 + 热门音乐换榜）

> 这一版把上一版（2.4.18，仅 iOS 下载修复）也含在内；两端同为 2.4.19（197）。

### ① 下载音质：《연애의 조건》有无损却被判"只能 128k"

**老板真机**：安卓能下网易无损（26MB `.flac`），iOS 弹层写"没有无损 FLAC，最高可得标准 128k"，来源 QQ·cyapi·97kbps。

**先确认上游**：直接拉 `kbangserver / gdstudio`，网易对这首确实给真 fLaC（25.1MB，br=740 与 999 都是），
iOS 的解析代码也能解析出 `pub`/100 首——问题在我们自己的判定与换源顺序。

**两条根因**

1. `QualityFacts.of()`（显示成哪一档）只认容器；`matches()`（算不算命中）却认「码率≥600 也算无损」。
   126.net 的部分 fLaC 前面挂了 ID3v2，`sniffHead` 只看偏移 0 的 `fLaC` → 判成 unknown/mp3 → 档位掉 320k。
2. 下载换源的候选排序里，无损档按「同平台优先」：QQ 三条 128k 先解析，网易真无损排在后面，
   真机预算一紧就"还没轮到就收工"。

**改法**

- `StreamVerifier.sniffHead`：头 16 字节内**任意位置**找 fLaC/OggS/RIFF/ftyp；ID3/帧同步只在认不出容器时才当 mp3
- `QualityFacts`：`of()` 与 `matches()` 共用 `losslessFloorKbps=601` / `highBandKbps=256...600` / `standardBandKbps=48...255`
- `StreamVerifier.inspect`：Range 请求最多试两次；两次都读不到容器头但体积已知 → 交给码率反推（不再整条后端判死）
- `SameSongCrossResolver.downloadPlatformRank`：下载换源按平台能力排序（无损 网易→酷我→酷狗→QQ；320k/128k 网易优先）
- `DownloadResolver.Plan.notes`：降级弹层写明各阶段实况（本平台几条 / 跨源试几条 / 妖狐结果）
- Android 同步：`sniffHead` 前缀识别、`of()` 601kbps 无损门槛、下载换源平台排序

**实测**（本机真实网络）：改前 18s、只有 320k/128k；改后 **6s 拿到 3 条网易无损**（1087~1095kbps / 26MB），`fallback` 为空。

### ② 热门音乐停在 11-17 不动（今天 19 号）

**先确认上游**：`ksong.s?type=bang&id=16` 现在返回 `pub=2026-11-19`、100 首、首条《慌啥子嘛 (赵本山版)》；
iOS 解析路径跑通（`DiscoverRules.hotModuleSongs` 取到 21 首），`latestPublishedDate` 也是 2026-11-19。
**所以不是接口没更新，是客户端没去核对。**

**根因**：换榜核对是「每个进程只查一次」（`didRevalidateHot`）。iOS App 可以在后台挂好几天，
发现页 Tab 又是保活的（`RootTabView` 只建一次，`DiscoverView.task` 不会重跑）→ 进程不重启就永远不核对。

**改法**

- `DiscoverRules.needsHotRevalidate`（纯函数）：跨本地日必查；同一天最多每 600s 查一次
- `DiscoverFeed` 用 `lastHotRevalidateAt / lastHotRevalidateDay` 取代 `didRevalidateHot`
- `RootTabView` 在 `scenePhase == .active` 时补一次 `loadHotIfNeeded()`（回前台就能换榜）
- `refreshHot` 失败时若手上已有榜单内容则保留，不再被"种子词兜底"覆盖（避免网络抖一下真榜变混排）

**产物**

| 平台 | 文件 | 版本 | sha256 |
|---|---|---|---|
| iPhone | `JZ-Music-v2.4.19-9fe66f5-r120-ios-unsigned.ipa`（2,300,363 B） | 2.4.19 / 197 | `fabe7440…f17c956e8` |
| Android | `JZ-Music-v2.4.19.apk`（29,875,521 B） | 2.4.19 / 197 | `f59f3b3c…7161fe72` |

两个包都已挂到 [最新 Release](https://github.com/thewonderfulkey/JZ-private-music-/releases/latest)，
旧的 2.4.17 包已移除。CI **#120 / `9fe66f5` / 780 条断言全绿**（2.4.18 是 #119 / 775 条）。

## iOS v2.4.18（196） · 2026-11-19（下载音质修复，已被 2.4.19 取代）

- 只含上面 ①（下载音质）的 iOS 部分；Android 与 ② 在 2.4.19 里。
## Android v2.4.17（195） · 2026-11-19（版本号与 iOS 对齐 + 两处修正）

**为什么发这一版**：iOS 线已经走到 2.4.17（195），而 Release 里 Android 还是 2.1.95（153）。
两端本来就是同一套「搜索 → 换源 → 取流 → 歌词」代码，版本号分开没有好处，所以统一到 **2.4.17（195）**。

**改了什么**

| 项 | 说明 |
|---|---|
| 版本号 | `versionName` 2.4.17 / `versionCode` 195，与 iOS 一致；签名不变（debug 证书），可直接覆盖安装 |
| 设置页文案 | 修掉「高品 320k **320k**」重复：档位名本身已带码率（标准 128k / 高品 320k / 无损 FLAC），不再额外补后缀。桌面版 `SettingsScreen.kt` 同步修（同一段代码） |
| 构建 | `assembleDebug` 之前编不过（`RECOG_TEST_HOOK` 只在 release / smoke 两个 buildType 里定义），补上 debug 的编译期常量（false） |

**产物**：`JZ-Music-v2.4.17.apk`（29,875,521 B，sha256 `eb10818c…45aa7e08`，md5 `9e8b1974…e516e9`）
已挂到 [最新 Release](https://github.com/thewonderfulkey/JZ-private-music-/releases/latest)，并移除了旧的 2.1.95 APK；
仓库 `releases/` 同步换成这一份（命名从「JZ音乐助手-v…」改成与 iOS 一致的 `JZ-Music-v…`）。

**验证**：本机 `assembleRelease` 成功；装进 Pixel 5 模拟器实测 versionName=2.4.17 / versionCode=195，
设置页显示「标准 128k / 高品 320k / 无损 FLAC」（不再重复），README 的 Android 截图也已换成修好的这一张。
## iOS 第四十轮补丁 5 · 2026-11-19 02:4x（「去看下载」真的退出播放页并切到下载 Tab）

**来源：老板 r116 真机反馈**

> "点击下载后提示查看下载，点击后还停留在播放页，虽然后面已经到下载页了，但是没有自动退出播放页。"

**根因**：那个按钮只调了 `flow.dismiss()`（关下载弹层）。播放页是**盖在根视图上的全屏模态**，
弹层只是播放页里的一张 sheet——关掉 sheet，人当然还在播放页里；而且当时也没有任何代码切 Tab。

**改法**（`DownloadSheet.startedView`）：一颗按钮做三件事

1. `flow.dismiss()` —— 关下载弹层；
2. `router.showPlayer = false` —— **退出播放页**；
3. `router.tab = .downloads` —— 切到下载 Tab。

两处 `DownloadSheet` 的呈现（根外壳 / 播放页）都补了 `.environment(router)`，`NowPlayingView`
也补了 `@Environment(AppRouter.self)`，避免缺环境。

**验证**：typecheck 0、27 个 Views 解析通过、pbxproj/UI 卫生通过；
CI **#117 / `cad8b4a` / 761 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60e8aba768a4c3255deb0ef0fb7`）；
IPA `JZ-Music-v2.4.17-cad8b4a-r117-ios-unsigned.ipa`（2,296,109 B，sha256 `929e919f…6513af2d`，
版本 2.4.17 / 195，插件已嵌入）。
（#117 第一次跑是 macOS runner 把 logic-tests 挂掉后判失败，已 rerun，日志与产物以 rerun 为准。）

版本 2.4.17（195）。

## iOS 第四十轮补丁 4 · 2026-11-19 02:0x（下载：进度条收尾即消失 / 恢复左滑删除 / 旧 Music 搬家并删掉）

**来源：老板 r115 真机三条反馈 + 两张截图**

> "下载好了之后为什么还保留进度条，没有自动消失"
> "后台文件既然全都存在 Downloads 中了，为什么还留着 Music 文件夹，可以删了"
> "现在下载界面无法删除歌曲了，也得改" / "不仅无法下载歌曲了，点播也没了，直接变成了照片"

| 问题 | 根因 | 改法 |
|---|---|---|
| 下载完进度条还挂着 | 上一版把列表换成 `ScrollView` + 无底色行后，**"正在下载"与"已下载"的判定只靠 status**，收尾那一帧（progress=1.0、status 还没落成 completed）会画出一条满格进度条；而且已下载行没有兜底 | 进度条只在「`status == .downloading` **且** `progress < 99.9%`」时画；**已下载行任何情况下都没有进度条**（只有 `SongRow`：封面/歌名/歌手/平台/时长/❤） |
| 下载页删不掉歌 | 换成 `ScrollView` 后**左滑删除没了**，删除只剩长按菜单（很难碰到） | 换回 `List(.plain)`：行背景透明 + 分隔线隐藏（观感仍是收藏页那种干净列表），**恢复左滑删除/重试/取消**，长按菜单保留 |
| 旧 `Music` 文件夹还在 | 目录结构改到 `Download/Music·Lyrics·Cover` 后，旧文件夹没人处理 | `DownloadManager.init` 里**自动搬家**：按扩展名把 `.lrc`→`Lyrics`、`.jpg`→`Cover`、音频→`Music`，同步改 `downloads.json` 的绝对路径；**搬空后删掉旧 `Music`**（只搬不删文件） |
| "点播没了、只剩封面" | 记录里的 `localPath` 指向的旧路径已经不在（文件被搬走/删掉），播放器找不到本地文件就退回在线解析，界面上只剩封面 | `localFileURL` **自愈**：路径失效时按"文件名 → 同基名"在 `Download/Music`（以及旧 `Music`）里找回文件并写回记录，再播放 |

**验证**：typecheck 0、27 个 Views 解析通过、pbxproj/UI 卫生通过、761 条断言口径未变；
CI **#116 / `1e7bd6f` / 761 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60e817ff88a4b09ae7df0823cbf`）；
IPA `JZ-Music-v2.4.16-1e7bd6f-r116-ios-unsigned.ipa`（2,296,782 B，sha256 `332b029d…a70d743`，
版本 2.4.16 / 194，插件已嵌入）。

**验收**：下完一首 → 进度条随下载结束消失、行变成"封面/歌名/歌手/平台/时长/❤"；
左滑任一已下载行 → 出现"删除"；重开 App 后 `文件 › JZ 音乐` 里**只有 `Download`**（旧 `Music` 已被搬走并删掉）；
点已下载的歌能出声（不再只有封面）。

版本 2.4.16（194）。

## iOS 第四十轮补丁 3 · 2026-11-19 01:4x（下载分目录 Download/Music·Lyrics·Cover；下载页与收藏页统一版式）

**来源：老板截图（下载后 3 个文件挤在一个文件夹）+ 两条口径**

> "歌曲的下载路径就是 文件>JZ 音乐 > Download > Music，歌词的下载路径是 文件>JZ 音乐 > Download > Lyrics，
> 封面的下载路径是 文件>JZ 音乐 > Download > Cover"
> "下载界面和我的收藏保持一致吧，别弄什么每一首歌的背景什么的。"

**① 目录分成三个（`Download › Music / Lyrics / Cover`）**

| 之前 | 现在 |
|---|---|
| 音频 + `.lrc` + `.jpg` 全挤在同一个文件夹（截图里就是 3 个文件并排） | 根目录 `Documents/Download`，下面三个同级子目录：音频进 `Music`、歌词进 `Lyrics`、封面进 `Cover`；**基名仍然一致**（`歌手 - 歌名 [平台_后端]`），所以"哪首词/哪张图属于哪首歌"依旧只靠基名推导，删除时一一对应 |

- `DownloadCompanion` 改为按目录写/读旁车（`lyricsURL(in:baseName:)` / `coverURL(in:baseName:)` /
  `writeSidecars(…lyricsDirectory:coverDirectory:)`）；**旧版同目录旁车仍能读回**（离线播放不会突然没词没图），
  删除时新旧位置一起清，不留孤儿文件。
- 设置页「保存位置」页写明三个子目录；换根目录后子目录在新根下自动建出来。
  旧版 `Music` 目录不再出现在可选列表里（它只是历史文件夹，选它会在里面再套一层）。

**② 下载页换成和「我的收藏」同一套版式**

- 原来是 `List(.insetGrouped)`，一行一行都被分组背景包成小卡片（老板："别弄什么每一首歌的背景"）。
- 现在是 `ScrollView + LazyVStack`：顶部 96×96 渐变头图（`我的下载` / 首数 / 体积 / 播放全部 / 随机），
  下面每行是 `SongRow`（封面 / 歌名 / 歌手 / 平台 / 时长 / ❤），**行本身没有底色**；
  保存位置只留一行小字（路径 + `Music · Lyrics · Cover`）。
- 正在下载 / 失败的行同样无底色，只多一条进度或一行黄字原因；删除 / 重试 / 取消收进长按菜单
  （与收藏页的操作方式一致）。播放全部 / 随机 走整列已完成下载。

**验证**：本机 **14/14** 分目录断言（真实文件 IO：写进 Lyrics/Cover、读回、旧布局回退、删除）+ **34/34** 路径文案断言、
typecheck 0、27 个 Views 解析通过、pbxproj/UI 卫生通过；
CI **#115 / `8003308` / 761 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60e8407f60a4c0e5d987b89fb26`）；
IPA `JZ-Music-v2.4.15-8003308-r115-ios-unsigned.ipa`（2,281,671 B，sha256 `d7f8f9be…7c9cb8`，
版本 2.4.15 / 193，插件已嵌入）。#114（`771990b`，仅少一处列表过滤）已取消，群里只有这一包。

**验收**：下载一首新歌 → 文件 App 进 `JZ 音乐 › Download`，应看到 `Music` / `Lyrics` / `Cover` 三个文件夹，
音频在 `Music`、`.lrc` 在 `Lyrics`、`.jpg` 在 `Cover`；下载页应是"头图 + 一行行歌"，没有卡片底色。
老下载仍能在原 `Music` 文件夹里播，词图照旧。

版本 2.4.15（193）。

## iOS 第四十轮补丁 2 · 2026-11-19 00:5x（保存位置：不再依赖系统「打开」按钮）

**来源：老板真机录屏（`3994505025.mov`，47 秒）+ 一句关键纠正**

> "不是点了没用，是点了也没关下去，那是我手动关的。"

**把录屏逐帧看完了，事实是这样**

1. 设置页那行已经是整条路径 `文件 › JZ 音乐 › Music`（上一包的修复生效了）；
2. 点「选择文件夹…」进系统选择器 → 一路 浏览 → 我的 iPhone → JZ 音乐 → Music（文件夹为空）；
3. 点右上角「打开」：**选择器没有任何反应、也不关闭**，最后是老板自己下滑关掉的。

也就是说系统选择器在这台机器上**根本没有完成选择**（连 dismiss 都没发生），不是我们的完成回调丢了 URL。
再修回调、再换 UI 都治不了这颗按钮。

**改法：把这条路整个换掉，不再引导用户去点它**

| 之前 | 现在（`DownloadLocationView`） |
|---|---|
| 「选择文件夹…」→ 系统选择器（「打开」点了不动） | **列出「文件 › JZ 音乐」下已有的文件夹**（默认 `Music` 在最前），点一下选中 → 点 **「保存」** 立刻生效 |
| — | 「新建文件夹…」：输名字 → **创建并保存**（建在 App 自己的 Documents 下，永远有写权限） |
| 「恢复默认」 | 「恢复默认（文件 › JZ 音乐 › Music）」保留 |

- 保存前仍然**真写一个探针文件再删掉**（`DownloadLocation.isWritable`），写不进去当场弹提示。
- `DownloadLocation` 新增"App 内子文件夹"这条路（`download_folder_name` 为权威值）；旧版本真存成过的
  安全书签仍然兼容，页面会显示它、也能一键恢复默认。
- 新文件夹名清洗抽成 `DownloadPathRules.sanitizedFolderName`（空 / `.` / `..` 拒掉，`/` 换 `_`），
  CI 3 条断言钉住；路径文案仍是整条面包屑 + 绝对路径小字。

**验证**：本机 **32/32** 断言、typecheck 0、27 个 Views 解析通过、pbxproj/UI 卫生通过；
CI **#113 / `bd17e26` / 754 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60ef268734a4b0ec6d154cb8b96`）；
IPA `JZ-Music-v2.4.14-bd17e26-r113-ios-unsigned.ipa`（2,263,385 B，sha256 `38befe39…d944ea0`，
版本 2.4.14 / 192，插件已嵌入）。

**已知取舍**：这条路只能选 App 自己的「文件 › JZ 音乐」下面的文件夹（可以新建任意名字），
选不了 iCloud Drive / 别的 App 的目录——因为那条路必须经过那个「打开」按钮。
如果一定要 iCloud，下一轮我换 `UIDocumentPickerViewController` 的**导出（存储）模式**再试一版。

版本 2.4.14（192）。

## iOS 第四十轮补丁 · 2026-11-19 00:xx（保存位置：整条路径 + 选择后「保存到这里」）

**来源：老板真机反馈（第四十轮包 r110）**

> "可配置的位置只有打开按钮，没有保存按钮，怎么就算路径设置好了也没办法更改现在是，
> 其次，设置页面显示的只有一个 Music，我要把完整的路径显示出来，像之前版本一样。"

**两个问题分开修**

| 问题 | 原因 | 改法 |
|---|---|---|
| 设置页只显示一个 `Music` | 那一行取的是 `url.lastPathComponent`，把整条路径截成了一个名字 | 改成**整条面包屑**：`文件 › JZ 音乐 › Music` / `iCloud Drive › 我的音乐` / `文件 › 别的目录 › 子目录`；下面再加一行**绝对路径**小字。面包屑规则抽成纯函数 `DownloadPathRules`（CI 8 条断言钉住） |
| "只是打开、没有保存"，改不了 | 上一版点一行就弹系统选择器，而对文件夹系统只有「打开」那个按钮；**选完之后没有第二步确认**，界面上看不到任何变化，失败也只藏在一行橙色小字里 | 新增 `DownloadLocationSheet`：① 当前在哪（面包屑 + 绝对路径）② 「选择文件夹…」③ 回来写明「将要保存到这里 …」，点 **「保存到这里」** 才真正改（旁边是「不换了」）；「恢复默认」也在这页 |

**顺手加固**

- 保存时**真写一个探针文件再删掉**（`DownloadLocation.isWritable`）：只读的 iCloud 共享、别的 App 的容器
  会当场弹提示，而不是等下一首歌下载完才说"文件写入失败"。
- 书签建不出来 → 直接弹 alert 说清楚（换「文件 › JZ 音乐」下的或 iCloud 里的文件夹）。
- 已保存的书签打不开（文件夹被删/移走）→ 设置页显示橙色提示"下载暂时回到默认位置"（以前是静默回退）。
- 下载页顶部那行面包屑同步改成整条路径。
- 设置页那一行按普通设置行渲染（不整行变成链接色）。

**验证**：本机 **29/29** 断言（新增 8 条路径文案）、typecheck 0、27 个 Views 解析通过、pbxproj/UI 卫生通过；
CI **#112 / `f8929f5` / 751 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60ef49499ca0c062319a1eee49e`）；
IPA `JZ-Music-v2.4.13-f8929f5-r112-ios-unsigned.ipa`（2,264,919 B，sha256 `520e1737…41c293`，
版本 2.4.13 / 191，插件已嵌入）。#111（`ecc1bce`，仅少一个配色细节）已取消，群里只有这一包。

版本 2.4.13（191）。

## iOS 第四十轮 · 2026-11-18 23:xx（设置页瘦身：9 项下线；新增车载自动播放 + 保存位置可配）

**来源：老板口述（设置页 + 车载）**

> "现在这个音乐软件的设置页面有些太乱太杂了，有些设置选项是不需要展示的……"
> "额外需要添加的选项是车载 car play，当连接车载蓝牙之后自动播放歌曲，至于播放什么歌曲，
> 可以接着上次没播完的接着放，如果上次没有放歌，那就自动选择热门歌单上的歌曲放。"

**下线的九项（行为改回固定口径，不再可配）**

| 下线项 | 现在 |
|---|---|
| 音质偏好 | 恒从**无损**起取，拿不到由 `SourcePicker` 逐级降（无损 > 320k > 128k） |
| 无源自动换源 | 恒开（3 轮，间隔 2s / 2.5s / 3s） |
| 跨平台补源 | 恒开（`SameSongCrossResolver`） |
| 无源自动跳过 | 恒开 |
| 连续跳过上限 | 恒 **3 首**（`PlaybackRules.autoSkipLimit`） |
| 逐字动画 | **按词决定**：词里带毫秒级逐字时间（KRC/QRC）就逐字染色，只有行级就整行 |
| QQ 歌词源（实验） | 内置并行参与（2.5s 上限，不拖主链） |
| 默认偏移 / 清空偏移 | 默认恒 0；播放页「慢一点 / 快一点」照旧按单曲记 |
| 识别前暂停本机播放 | 恒暂停（不暂停收到的就是自己放的歌） |

**新增**

- **可缓存歌曲数量**（设置 › 歌词）：歌词缓存上限 50–1000 首、步进 50、默认 200（原来是写死的 200）。
  `LyricsService` 直接读同一个键，`LyricsCacheRules` 负责夹紧（0/负数回默认、超界夹住）。
- **车载自动播放**（设置 › 播放，默认开）：监听音频路由——**车机**（`carAudio`）或**蓝牙音频**
  （A2DP/HFP/LE）连上且当前没在播，就自动开始。播什么：① 刚才只是暂停 → 接着这首继续；
  ② 否则读上次播放快照，**播过 ≥3 秒、离结尾还 ≥8 秒、上一轮不是自然播完** → 从断点续播；
  ③ 都没有 → 放**热门**（酷我热歌榜）。USB 声卡/耳机不算，正在播时不重头播；
  断开照旧暂停（顺带把断点落盘）。快照＝当前这首 + 往后最多 50 首 + 位置，10 秒/换歌/暂停/退后台各落一次。
  边界写实话：**真 CarPlay 界面**要 Apple 审批的 `carplay-audio` 权限，自签包没有；本版做的是同一个行为
  （上车就响），**进程被上滑杀掉后**要先打开一次 App 才会自动响。
- **保存位置可配**（设置 › 下载）：默认仍是 `Documents/Music`（「文件 › JZ 音乐 › Music」）；
  可点开系统文件夹选择器另选（存安全书签），书签失效/目录被删自动退回默认，外部目录在进程内保持访问权限。
  换位置只影响**之后**的下载，已下好的文件不动。

**验证**：本机 21/21 新断言（车载判定 / 续播边界 / 缓存上限）、typecheck 0、26 个 Views 解析通过、
`check_pbxproj` 与 `check_ui_hygiene` 通过；
CI **#110 / `f38f37e` / 743 条断言全绿** / `build-ipa` 成功、飞书已收到包
（file_key `om_x100b60ee3fd5a8acb3a949d9e60f778`）；
IPA `JZ-Music-v2.4.12-f38f37e-r110-ios-unsigned.ipa`（2,241,826 B，sha256 `1cdcf034…6ebb0a`，
版本 2.4.12 / 190，插件已嵌入）。

真机验收三条（详见 [docs/ios/IOS-SETTINGS.md](docs/ios/IOS-SETTINGS.md) §5）：
设置页只剩必要项；连车机自动接着放/没放歌就放热门；换保存位置后新下载进新文件夹、「恢复默认」能回退。

版本 2.4.12（190）。

## iOS 第三十九轮 · 2026-11-18 23:xx（悬浮栏不再打断高亮：短按 0.12s 铺满，点歌动作延后 0.22s）

**来源：老板真机录屏（22:36 的 `107904901.mov`）**

> "点击完还没高亮动画显示完，播放悬浮栏就弹起了……看起来还是一旦松手立刻就停止高亮扩散了。"

**根因**

- 点歌条的"播放 + 记最近 + 开播放页"在松手瞬间执行；悬浮栏/全屏播放页一起来，
  行高亮的 `RippleFill` 就被视图更新打断/覆盖了。
- 短按的快速铺满是 0.16s，比动作慢，所以看起来"松手就停"。

**修法**

- 短按快速铺满 **0.16s → 0.12s**；铺满后仍停 0.10s。
- 新增 `RowTap.afterHighlight`（`Services/AppRouter.swift`）：把点歌条的
  "播放 + 记最近 + 开播放页"整体延后 **0.22s**（> 0.12 + 0.10），让高亮先铺满、停留，
  再弹悬浮栏/播放页；连点会取消上一条待执行，避免排队连播。
- 9 处点歌入口统一走它：收藏、搜索、榜单、歌手、歌单、最新单曲、下载、识曲、发现； 
  "播放全部/随机"、迷你条、快捷指令不延迟。
- 时序示意更新：`docs/ios/mockups/press-timing.png`（短按 0.12s 铺满、0.22s 后才弹栏/页）。

**验证**：本机时序断言 12/12；typecheck 0、26 个 Views 解析通过；
CI **#109 / `e32a5de` / 722 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.11-e32a5de-r109-ios-unsigned.ipa`（2,227,105 B，sha256 `b01e46d2…6fbb`，
版本 2.4.11 / 189，插件已嵌入）。#108 是同一份代码的行尾 churn 版，已取消。

版本 2.4.11（189）。

## iOS 第三十八轮 · 2026-11-18 22:xx（短按也要完整铺满高亮，只是更快）

**来源：老板澄清**：

> "无论是长按还是点按，都要完整显示高亮，而不是像现在录屏里点按只是显示长按的一部分。
> 点按之后预期是整个歌曲条目都显示高亮，动画跟长按一样，只不过短按扩散得更快、长按更慢。"

**问题**：r106 只保证了"短按亮一下"，短按松手时高亮只铺到一半就淡出——不是完整动画。

**修法**

- `PressTiming` 新增 `ripplePlan(elapsed:)`：
  - **短按**（<0.22s）：松手瞬间从当前进度换一块 **0.16s** 的快速高亮，把整条铺满；
  - **长按**：让 **0.55s** 的慢速高亮自己走完；
  - 两种都铺满 100% 后，统一停 0.10s 再 0.40s 渐隐。
- `RippleFill` 支持 `startProgress` + `duration`：短按从当前进度接着长，不会闪回 0 重来。
- 普通按钮仍是最短可见 160ms + 缩放/压暗（短按也完整显示按下态）。

**验证**：本机时序断言 11/11；typecheck 0、26 个 Views 解析通过；
CI **#107 / `553f273` / 721 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.10-553f273-r107-ios-unsigned.ipa`（2,223,439 B，sha256 `963a29c7…85bf`，
版本 2.4.10 / 188，插件已嵌入）。

版本 2.4.10（188）。

## iOS 第三十七轮 · 2026-11-18 22:xx（短按也必须有反馈：最短可见时长 + 关掉 ScrollView 延迟触摸）

**来源：管家转发老板真机反馈（21:24 录屏）**

- 长按的点击反馈已经 OK，但**短按（快速点一下）几乎仍然没有反馈**；
- 老板要求：短按的点击瞬间也要有长按那种效果，哪怕只是"亮一下 + 缩一下"，必须看得见。

**根因**

- SwiftUI 的 ScrollView 背后是 UIScrollView，默认 `delaysContentTouches = true`：快速点按时
  `isPressed` 的 true 态可能撑不到渲染就被松手覆盖；
- 0.14s 的下压动画还没起帧就被回弹覆盖，肉眼就是"没反应"。

**修法**

- 新增 `PressTiming`（`LayoutRules.swift`，纯函数，6 条断言）：普通按钮最短可见 **160ms**、
  列表行 **220ms**；`holdAfterRelease(elapsed:minVisible:)` 算松手后还要补多久。
- `PressFeedbackButtonStyle` 包一层 `PressVisual`：本地 `shown` 状态，按下立刻 true；松手时不足最短
  时长就用**可取消的 Task** 补齐，再按 `pressDown` / `pressUp` 令牌回落；再次按下会取消旧定时器。
- `RowPressButtonStyle` / `RipplePressModifier` 同样补齐 220ms；新增 `ScrollTouchFix`（1×1
  `UIViewRepresentable`）找到所在 `UIScrollView` 并设 `delaysContentTouches = false`，按下当帧就进
  `isPressed`；长按超过最短时长后行为不变。
- Reduce Motion：普通按钮不做缩放、改用更强的压暗；列表行不做扩散、整块 0.20s 淡入。
- 验收用的录屏需要真机：本机没有 Mac/iPhone，无法录制装机画面；下面附确定性时序断言与 CI 结果，
  装包后请连续快速点按 10 次验证。

**验证**：本机 PressTiming 6/6、typecheck 0、26 个 Views 解析通过；
CI **#106 / `36fa37f` / 715 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.9-36fa37f-r106-ios-unsigned.ipa`（2,222,226 B，sha256 `227c4e75…f2a0`，
版本 2.4.9 / 187，插件已嵌入）。
时序示意（非真机录屏）：`docs/ios/mockups/press-timing.png`，生成脚本 `tools/ios/gen_press_timing_chart.py`。

版本 2.4.9（187）。

## iOS 第三十六轮 · 2026-11-18 21:xx（修 r104：长按后高亮卡住、短按无反馈）

**来源：老板真机（r104）+ 群消息**

1. 长按的时候高亮符合目标了，但松手后高亮回不到原状；
2. 短按（普通点击）干脆一点反馈都没有。

**根因**：r104 把"亮/灭"交给 `DragGesture` 的 `onChanged`/`onEnded`。手势在 ScrollView / Button
的竞争里会被取消：短按的 `onChanged` 可能根本没来 → 没反馈；长按的 `onEnded` 没来 → 高亮卡住。

**修法**：

- 亮/灭只信 `ButtonStyle.isPressed`（系统保证按下、松手各一次）；`DragGesture` 只负责记落点，
  落点没来时用条目中心兜底；按压中途才拿到落点时重启一次亮斑，让它改从手指处长。
- 松手淡出改成一个**可取消的 `Task`**（0.08s 等待 + 0.40s 渐隐）；下一次按下会取消上一轮淡出，
  快速连点不会被拖暗。
- 播放页歌词行从 `onTapGesture` + 自定义手势改成 `Button` + `.rowPress`，跟歌曲行走同一条可靠路径。
- 高亮外观不变：落点小亮斑 → 0.50s 慢慢扩满、亮到 30%，松手慢慢退。

**验证**：本机解析 26 个 Views、typecheck 0（无新增纯逻辑断言，仍 709 条）；
CI **#105 / `b11b74d` / 709 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.8-b11b74d-r105-ios-unsigned.ipa`（2,212,652 B，sha256 `691fb5f4…e1e1`，
版本 2.4.8 / 186，插件已嵌入）。

版本 2.4.8（186）。

## iOS 第三十五轮 · 2026-11-18 20:xx（发现页歌单广场置底 + 按压高亮从落点慢慢扩散）

**来源：老板（飞书群 20:16 的 44s 录屏 + 文字）**

1. 发现页模块顺序改成：**歌手大全 → 最近播放 → 最新单曲 → 猜你喜欢 → 热门音乐 → 歌单广场**；
2. 点击高亮"点击了多次，并不是那种点击高亮"：要**按住之后慢慢亮、从落点开始扩散、渐变再慢一些**。

**1. 发现页顺序**

- `DiscoverView` 的 `LazyVStack` 顺序调整，搜索入口仍在最上；加载 / 缓存 / 探测逻辑一行没动。
- 装机文档 `IOS-DISCOVER.md` 的 6 件事同步改口径。

**2. 按压高亮：从落点慢慢扩散**

- 不再用 `ButtonStyle.isPressed` 驱动视觉——它在 ScrollView 里会被 UIKit 的
  `delaysContentTouches` 拖一下，所以"还是不及时"。
- 改 `simultaneousGesture(DragGesture(minimumDistance: 0))`：手指落下当帧拿到落点。
- 按下瞬间在落点放一颗 **6% 大小、40% 亮度**的亮斑，然后 **0.50s `easeInOut`**
  一边长大一边亮到 30%、铺满整条；松手 **0.40s** 渐隐；拖动 >10pt 视为滚动，立刻收掉且不触发点击。
- 歌曲行 / 卡片 / 最近识过 / 其他版本走 `.rowPress`；**播放页歌词行**改 `.rippleTap`，同一套落点扩散。
- 多次点击每次都从新落点重新长，不会叠成一块不动的灰条。

**验证**：本机解析 26 个 Views、typecheck 0（无新增纯逻辑断言，仍 709 条）；
CI **#104 / `4b9ffc7` / 709 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.7-4b9ffc7-r104-ios-unsigned.ipa`（2,212,416 B，sha256 `87857ac0…80d2`，
版本 2.4.7 / 185，插件已嵌入）。

版本 2.4.7（185）。

## iOS 第三十四轮 · 2026-11-18 18:xx（青花瓷放成 DJ 版 + 点击高亮放慢到 Light Player 节奏）

**来源：老板 18:36 的 85s 录屏（`3565921306.mov`）**

1. 点《青花瓷》放出来不是原唱，是翻唱 / DJ 版；
2. 点击高亮"太快，肉眼看不清"，要求照 Light Player 一比一复刻。

**1. 青花瓷 → DJ 版**

- 录屏取证：播放页标题/歌手是《青花瓷》/周杰伦（封面还是《我很忙》），但进度条
  `0:19 + 3:44 = 4:03`，原唱是 `3:59`；源 chip 是酷狗。
- 根因在跨源补源 `SameSongCrossResolver.sameSong`：源是干净原唱时，只拦「变体 + 时长差 >3s」。
  酷狗《青花瓷 (DJ Wave版)》242s 与 239s 只差 3s，正好放行；`candidateList` 又把「同平台」
  排在「原唱」前面，同平台 DJ 版先被解析，跨平台的 QQ 原唱反而排在后面。
- 修法：
  ① 干净原唱只能换到干净原唱（`isCleanTitle + !isLiveAlbum`），任何 Live / DJ / 翻唱候选直接拒；
  ② 候选排序改成「干净原唱 → 档位 → 同平台 → 时长最接近 → studioScore」；
  ③ 宁可报无源，也不偷偷换版本。
- 6 条断言（703 → 709）：DJ Wave 242s 拒、Live 拒、换到另一条原唱可、270s 同名拒、
  Live 源可升级原唱、DJ 源受时长闸门拦；`strictDurationDiffSec` 删除（不再需要）。

**2. 点击高亮放慢（逐帧对齐 Light Player）**

- 逐帧取 Light Player（85s 录屏 36.2–38.2s、540×1168、30fps）的行底色亮度：
  36.43s 开始亮 → 36.67s 到满（**涨 0.24s**）；按住期间满亮；37.47→37.87 退干净（**退 0.40s**）；
  满亮时底色约 RGB 79/255，即 **~31% 白**（旧版 22% 偏暗）。
- `RowPressButtonStyle`：涨 0.22s / 退 0.40s、亮色 30%、圆角 16；缩放仍 0.30s spring 快速回弹。
- 旧版高亮和缩放共用一条 0.30s 动画，所以"啪"一下就没了；现在两件事分开走。

**验证**：本机 typecheck 0、26 个 Views 解析通过、新断言 6/6（本地全量仍在 KRC zlib 段停）；
CI **#103 / `a6a62fb` / 709 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.6-a6a62fb-r103-ios-unsigned.ipa`（2,203,369 B，sha256 `8813efd2…fda1`，
版本 2.4.6 / 184，插件已嵌入）。

版本 2.4.6（184）。

## iOS 第三十三轮 · 2026-11-18 18:xx（识曲「其他版本」原唱规则重做 + 点击改高亮不震动）

**来源：老板真机反馈（飞书群 17:49 截图 + 17:50 的两段录屏）**

1. 识曲《阁爱你一摆》的「其他版本」里，六条**不同的歌**（我的未来不是梦 / 敢傻敢冲 / 浪子的路 …）
   全被打了「原唱」；
2. Light Player 点歌曲条目有明显亮色反馈，我们的 App 点击几乎没特效、只有震动：
   **不要震动，要高亮**。

**1. 原唱规则**

- 根因两层：搜索关键词是「歌名 + 歌手」，对高产歌手会返回一堆**同歌手的别的歌**；
  旧标签只看这一行自己的「裸名 + 同歌手」，没校验「是不是同一首歌」，于是全部命中。
- 新增 `StudioPick` 纯函数（`Services/StudioPick.swift`）：
  `normalizedCoreName`（核心名 + 繁简折叠 + 去标点）、`sameSongVersions`（严格同曲）、
  `recordingKey` / `dedupeRecordings`（跨平台同一条录音只留一条）、`excludingRecording`（剔除主结果那条）、
  `isOriginalRecording`（同曲 + 裸名 + 同歌手 + 时长 ±15s）、`originalVersion`（最多只挑一条）。
- UI（`Views/RecognizeView.swift`）：主结果卡在 `resolved` 是原唱录音时直接标「原唱」；
  「其他版本」只列同一首歌，且最多一条原唱；「阁爱妳一摆」与「阁爱你一摆」按同一首处理。
- 11 条新断言：繁简折叠、同歌手别的歌被过滤、跨平台去重、翻唱/Live/Remix 不被合掉、
  主结果录音从列表剔除、主卡是翻唱时唯一原唱被标出、原唱判定四种反例。

**2. 点击反馈：高亮，不震动**

- 删掉全部 31 处 `Haptics.tap()`（含点歌 `play()` 里的 `playbackToggle`）——普通点击、点歌、点卡片
  不再震动；保留播放/暂停、切歌、收藏、识曲结果、下载完成这些真正改变状态的触觉。
- `RowPressButtonStyle`：按下亮色 12% → **22%**（OLED 纯黑上才看得出来），按下 40ms 亮起、
  松手 0.30s 渐隐；scale 0.99 → 0.985；列表行、最近播放卡、最近识过、其他版本统一。
- 设计口径同步到 `docs/ios/IOS-UI-DESIGN.md` §6.1 / §6.2。

**验证**：本机解析 26 个 Views 文件通过、typecheck 0、新断言 11/11（本地全量仍在 KRC zlib 段停）；
CI **#101 / `4e412f4` / 703 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.5-4e412f4-r101-ios-unsigned.ipa`（2,203,096 B，sha256 `ea471015…3807`，
版本 2.4.5 / 183，插件已嵌入）。

版本 2.4.5（183）。

## iOS 第三十二轮 · 2026-11-18 17:0x（动效与点击反馈全面优化：Light Player 底栏 + 识曲重做）

**来源：老板「查看给我发 ipa 包的那个飞书开发群……里面有 Light Player 的最新实测录屏，我喜欢这个软件的点击反馈，以及切换底层栏的动画，我希望把我现在音乐软件 iOS 的动画和点击反馈全都优化一遍，尤其是听歌识曲的动画，点击识曲是渐变，太丑且不符合功能」**

录屏取自群里 16:28 的 `3146922431.mov`（31s、540×1168，已下到 `.build/inbox/`），逐帧确认两件事：

- **点击反馈**：按下当帧整行铺一层高亮 + 内容轻缩，松手用比按下更慢一档的 spring 顶回；
- **底栏切换**：选中项从一排图标里"长"成带文字的胶囊，切换时胶囊滑到下一个槽位、文字只淡入，
  内容整屏 0.985→1 交叉淡变（不是系统 tab bar 的 tint 变色）。

**改了什么**

- **新 `Views/JZTabBar.swift` + 重写 `RootTabView`**：5 Tab 改自绘栏（58pt 纸底 + 0.5pt 分割线、
  朱砂 10% 胶囊、`matchedGeometryEffect` 滑动、图标 `symbolEffect(.bounce)`、下载角标、
  VoiceOver 完整标签、Dynamic Type 上限 xxLarge）。Tab 内容改 visited-set 常驻容器：首次进入才建
  `NavigationStack`（识曲页的 wasm WKWebView 不在启动时创建），切换 0.26s 交叉淡变，push 栈与滚动位置保留。
  设备侧补丁（#100）：选中的 Tab 即使还没进 visited 也立即渲染，避免 onChange 晚一帧闪白。
- **新 `Views/RecognizeStage.swift` + `Services/RecognizeMotion.swift`**：识曲从"整页 0.6s 渐变"
  改成三拍——聆听（三圈声波 1.5s/圈、24 根径向电平条、12 秒倒计时环）/ 辨认（204pt 雷达弧 1.1s/圈 +
  `waveform` 变量色）/ 结果（0.55s 成功脉冲 + 勾；没听出来、失败 ±6pt 抖 3 下 + 斜杠）。
  文案只做 6pt 上浮淡入，结果卡 0.42s spring 从下顶上来；全部尊重 Reduce Motion（只留倒计时环与 0.15s 淡变，
  光晕与中心圆也不再跟随电平缩放）。
- **触觉补齐**：开始聆听 medium、辨认 light、出结果 success、没听出来 warning、失败 error；切 Tab
  selection 只给一下；失败/成功触觉从业务层收进舞台，避免双响。
- **全局按压**：`PressFeedbackButtonStyle` 0.94/0.72 → 0.95/0.78，下落 0.14s、松手 0.30s；
  `RowPressButtonStyle` 高亮 0.10 → 0.12、scale 0.99；`MediaCard` 从 `onTapGesture` 改 Button
  （原来点大卡片没有任何"被按住"的画面）。
- **播放页**：封面 ↔ 歌词等 6 处 0.26s `easeInOut` → `Tokens.Motion.panelSwap` spring；播放/暂停、
  收藏/下载/歌词、播放模式图标走 `contentTransition(.symbolEffect(.replace))` + bounce；迷你条入场换 spring。
- **新增 14 条纯函数断言**（声波错峰/透明度、电平条上下界、倒计时夹紧、雷达周期、脉冲、抖动幅度、
  同心圆顺序、频谱不压环、减弱动效时长），CI 断言 678 → 692。

**视觉预演**：`docs/ios/mockups/motion-rework.html` / `.png`（识曲 6 拍 + 底栏 3 态），
生成脚本 `tools/ios/gen_motion_mockup.py`，数值与 `RecognizeMotion.swift` 同步；
设计口径写进 `docs/ios/IOS-UI-DESIGN.md` §6.1 / §6.3。

**验证**：本机 typecheck 0、`-parse` 0、UI 卫生 27 个界面文件、识曲动效隔离自测 14/14；
CI **#99（`3a61fad`）先绿**，随后补了两处设备侧修正（底栏首帧不闪白、减弱动效不做缩放）再跑 **#100
（`cd8c176`）/ 692 条断言全绿** / `build-ipa` 成功、飞书已收到包；
IPA `JZ-Music-v2.4.4-cd8c176-r100-ios-unsigned.ipa`（2,194,726 B，sha256 `278d7997…3e69`，版本 2.4.4 / 182，插件已嵌入）。

版本 2.4.4（182）。

## iOS 第三十一轮 · 2026-11-18 16:1x（清理：编辑精选死代码全删，Widget 维持现状）

**来源：老板「今日精选不用加了，维持现状就行了，原来的编辑精选逻辑已经可以完全删了」「现在还有什么剩下的收尾工作」**

第三十轮把「编辑精选」整页下线后，还留着一批只有测试在引用的死代码。这一轮清干净：

**删掉**

- `Models/BakedSeedSongs.swift`（19KB 预生成映射：120 首歌名→真实 Song）与其生成脚本
  `tools/ios/gen_baked_seeds.py`、`tools/ios/filter_baked_seeds.py`；
- `Services/ResolvedSongCache.swift`（`Documents/resolved_songs.json` 解析缓存 + 负缓存）；
- `DiscoverRules.pickByRecency`（编辑精选"最久没展示优先"的轮换）；
- 对应的 24 条断言（BakedSeed 9 / 负缓存与键 5 / 缓存键 4 / pickByRecency 6），**702 → 678**；
- pbxproj 4+4 处引用（203 对象）、CI `logic-tests` 与本地 harness 文件清单里的两行。

**保留**

- `DiscoverCatalog` 的 4 类池子（华语经典/粤语/OST/欧美）与 `hotSeedWords`：前者是**主屏幕
  Widget「今日精选」**每天取 3 首的数据源，后者是热门音乐的种子词兜底；
- Widget **不动**（老板决定维持现状），注释与文档改成"只给 Widget 用"，不再暗示 App 里有编辑精选。

**顺手修的**

- `ChartSongsView` 文件头还写着"编辑精选里那个榜单模块"，改成"热门音乐 → 查看全部"；
- `IOS-DISCOVER.md` §4 / 文末的编辑精选取舍段落标注"已下线"；
- 方案稿 R4 行标成已完成，Widget 决定写进"已拍板"。

**验证**

- 本机：typecheck 0、`-parse` 0、UI 卫生 25 个界面文件、pbxproj 203 对象 / 2 target；
- CI **#98 / `c0c201a` / 678 条断言全绿** / `build-ipa` 成功、飞书已收到包；
  IPA `JZ-Music-v2.4.3-c0c201a-r98-ios-unsigned.ipa`。
- 包体：少了一个 19KB 源码文件 + 一套运行时缓存类（编译进包的字符串也一起没了）。

版本 2.4.3（181）。

**还剩下的收尾（不是代码问题）**

1. **文档口径**：`IOS-IA-SCREENS.md`、`IOS-FEATURE-PARITY.md`、`IOS-ROLLOUT.md`、`P0-SHELL.md`
   仍按"编辑精选"描述发现页，需要一次文档同步；
2. **Android / Windows 桌面端**：两端的编辑精选还在（这次只动 iOS），要不要对齐是另一个项目；
3. **Widget 接真数据**：要 App Group + 付费签名，目前故意不做。

## iOS 第三十轮 · 2026-11-18 15:4x（发现页「歌单广场 + 歌手大全」：编辑精选下线）

**来源：老板「现在我想要把编辑精选换成歌单广场和歌手大全，这个方案可以怎么设计，UI 怎么改更好看」
「两条一次做完，曲风筛选可以不做」「要『当天新上架的歌单立刻能看到』，可以加一个 rn=1 探测」**

编辑精选的底座是 2026-11-17 之前"四家都没有歌单接口"的旧结论，这个前提早被酷我推翻。这一轮把它
整块下线，换成两块真数据：**歌单广场**（1754 张热门 / 9086 张最新）与**歌手大全**（8849 位）。
方案、5 屏预览稿与接口实测都在 `docs/ios/IOS-SQUARE-ARTIST-PLAN.md`。

**版式（390pt，按方案稿 1:1 落）**

- 歌单广场：横滑 132×132 封面、圆角 12、间距 12，封面左下「🎧 91.2万」播放量角标（黑 42% + 白字 11），
  歌名 15/500 两行；标题行「歌单广场 · 1754 张 · 查看全部」。
- 歌手大全：5 个 64 圆头像（gap 8，352 = 390−32）、名字 12.5/500、粉丝 11 tertiary。
- 广场整页：热门/最新 胶囊 chips（选中墨色实心）+ 双列封面墙（宽度跟容器，不写死 171）+ 30/页自动加载。
- 歌单详情：112 头图 + 歌名/创建者/「104 首 · 91.2万播放」+ 播放全部（朱砂实心，一屏唯一实心色）
  + 统一 `SongRow`；**这些歌自带 rid，点开就是歌**，不再有旧页"占位行 → 正式行"的等待。
- 歌手大全页：分类 chips（全部/华语/欧美/组合/日韩男/日韩女/日韩组合，映射酷我 category id）
  + A–Z 字母条（选中墨色 + 朱砂下划线）+ 三列 88 头像 + 「8849 位 · 按粉丝排序」（不冒充字母序全表）。
- 歌手页：88 头像 + 「166.4万粉丝 · 1707 首」+ 播放全部 + 热门歌曲 50 行。

**数据（全部匿名、https、无签名）**

- 广场列表 `getRcmPlayList`（hot 1754 / new 9086）；详情 `playListInfo` 带 rid/封面/`userName`；
- 歌手列表 `artistInfo`（8849，支持 `category` + `prefix` 叠加）；歌曲 `artistMusic`（周杰伦 1707 首）；
- 数字统一 `CountFormat.short`（≥1 亿→亿、≥1 万→万、整数倍去 `.0`），有 5 条断言；
- **曲风筛选不做**：按标签取歌单（`getTagPlayList`）匿名返回 `total: 0`，不做假筛选。

**缓存（"当天只拉一次 + 跟酷我刷新节奏一致"）**

- 两个模块的第一页并进发现页那一趟：`loadEverything()` = `DiscoverFeed.loadDaily()` +
  `SquareFeed.loadIfNeeded()` + `ArtistFeed.loadIfNeeded()` 并发；下拉刷新 / 回前台四块一起重取。
- 歌单 / 歌手接口没有 `pub` 这类服务端日期，锚点用**本地日**；另加老板要的 `rn=1` 探测：
  `SquareFeed.probeNewestIfNeeded()` 比"最新歌单首条 id"，变了才重取第一页（约 1KB，节流 30 分钟）。
- 缓存键 `kw_square_v1_hot` / `kw_square_v1_new` / `kw_artists_v1_<category>`；第 2 页起只在内存。

**删掉的**

- `EditorPlaylistView`（整个页面）、`DiscoverFeed` 的预取/换一批/resolve/shownDays；
  `BakedSeedSongs` / `ResolvedSongCache` 先留在包里（只被断言引用），R4 再清。
- **Widget 不动**（老板问的那条）：`JZWidgets` 是「今日精选」，靠"数据全在扩展自己的包里"才能在
  免费自签下跑；换成「今日新歌」要读主 App 缓存 → 要 App Group + 对应 provisioning，自签会失败。
  这轮先保留，下一轮把标题改成「每日三首」、去掉"编辑精选"的暗示。

**验证**

- 本机单编 **35/35**（广场解析 / 详情顺序与 `userName` / 数字缩写 / 当天缓存 / 歌手解析与分类 / 字母条），
  typecheck 0、`-parse` 0、UI 卫生 25 个界面文件、pbxproj 207 对象；
- CI **#97 / `7737029` / 702 条断言全绿**（667 + 35）/ `build-ipa` 成功、飞书已收到包；
  IPA `JZ-Music-v2.4.2-7737029-r97-ios-unsigned.ipa`。
- 版式预览稿（真数据）：`docs/ios/mockups/square-artists.html` + 5 张 PNG。

版本 2.4.2（180）。R4 待清：`BakedSeedSongs` / `ResolvedSongCache` 死代码与 Widget 口径。

## iOS 第二十九轮 · 2026-11-18 15:2x（发现页「最新单曲」：网易云「艺人新动向」式横滑卡）

**来源：老板「之前说建议排期可以融进来的是图片中的内容。现在第一轮，先只融进来最新单曲，样式做成开发群录屏网易云『你关注的艺人新动向』的那个样式，同样留一个查看全部的按钮，同样保持加载一次当天不再加载除非第二天刷新，和酷我的接口保持同进度，添加在现有音乐软件模块的最近播放和猜你喜欢之间」**

群里那段录屏（`46295530.mov`，13s）逐帧看完才动的手：标题左边一叠圆头像 + 「你关注的艺人新动向」，
下面一排**横滑宽卡**——左半方形封面、右半同一张封面糊开压暗，卡上「新单曲」角标 / 歌名 / 歌手 /
「收录于《专辑》」/ 右下播放三角。这一轮就按这个版式做「最新单曲」，位置在最近播放与猜你喜欢之间。

**数据（酷我官方歌单，匿名、https、无签名）**

- 歌单 `1082685104`「每日最新单曲推荐」（酷小编），total **653** 首，`rn` 上限 **100**
  （给 300 也只回 100），`pn` 翻页；接口 `wapi.kuwo.cn/api/www/playlist/playListInfo`；
- 每条真带 `rid` / `name` / `artist` / `album` / `duration`(秒) / `songTimeMinutes` /
  `pic`(https 封面) / `releaseDate` —— 卡片上的「收录于《专辑》」不是编的；
- 两个坑都写成了断言：① 这页的 `duration` 与 `songTimeMinutes` 100/100 一致，但仍保留
  「mm:ss 优先、差 >5s 才覆盖」的兜底（`ksong.s` 有 `duration=4` 的先例，播放侧 ±25s 闸门
  会拿它当期望值）；② 歌单顺序**不是**严格按发行日（第 7 首是 10-11、第 12 首是 2025-08-24），
  所以按 `releaseDate` 倒序重排、同日保原序、缺日期排最后。

**版式 / 交互**

- 卡 300×100（`@ScaledMetric`，AX5 跟着长）、圆角 12、间距 12、整排横滑；模块露 12 张，
  标题右侧「查看全部」进 100 首整页（统一 `SongRow` + 播放全部）；
- 标题左边那叠圆头像用**前三首的封面**代替（我们没有人家的关注关系，视觉上是同一件事）；
- 点任意一张卡 = 以这一排 12 首为队列起播（与最近播放同口径，不是单曲循环）。

**加载 / 缓存（老板要的"同进度"）**

- `DiscoverFeed.loadDaily()` 把**热门音乐 + 最新单曲合成一趟**（并发），共用本地日边界；
- 当天已有缓存 → 一个请求都不发（`kw_playlist_cache_v1_1082685104`，`init` 同步读盘，
  第一帧就有卡，不闪骨架）；
- 跨天 / 下拉刷新 / 回到前台（`scenePhase == .active`）才重取；手上有昨天那页时不亮骨架，
  取不到就继续显示旧的，失败态只在"一条都没有"时出现。

**验证**

- 本机单编 **16/16**（`KuwoPlaylist` 解析 / 排序 / 当天缓存有效期），typecheck 0、`-parse` 0；
- CI #96 / `901165a` / **667 条断言全绿**（651 + 本轮 16）/ `build-ipa` 成功、飞书已收到包；
  IPA `JZ-Music-v2.4.1-901165a-r96-ios-unsigned.ipa`（约 1.9 MB）。
- 版式预览稿（真数据）：`docs/ios/mockups/new-songs-v1.html`，PNG 同目录。

版本 2.4.1（179）。下一轮按老板那张表继续：歌单广场 + 歌手大全（`getRcmPlayList` / `artistInfo` / `artistMusic`）。

## iOS 第二十八轮 · 2026-11-18 14:0x（开屏动画：让图标自己"戴上"）

**来源：老板「根据这个音乐软件的图标设计一个开屏动画，并添加进音乐软件」**

图标是一副耳机，所以开屏不另造图形，让它把三个动作做完：**① 落笔**（头梁沿着自己的弧度长出来）
→ **② 戴上**（两只耳罩自下弹入、微微外倾 6° 再收正，右耳罩晚 0.06s）→ **③ 出声**（两道朱砂声波从耳罩外侧荡开，
图标轻顶 1.04），然后纸底淡出、首页从 0.985 涨到 1 交叉接上。1.72s，**冷启动一次**，点任意处立刻跳过。

做对了三件容易被糊过去的事：

- **形状不是手画的近似图**：`tools/ios/gen_splash_mark.py` 直接从 `AppIcon.png` 描轮廓
  （二值化 → 5 块连通域 → Moore 边界跟踪 → RDP 化简），再拿"多边形栅格化后盖住了原图多少墨"自检
  （覆盖率 0.986，差的正是抗锯齿那半像素）。换图标重跑脚本即可，开屏不会画成"另一副耳机"。
- **头梁是"长出来"的，不是淡入的**：一块弧心在 (120,98)、半径 330 的扇形遮罩从 152° 扫到 385°，
  前端是垂直于头梁走向的一刀——所以墨看起来是沿着弧走，而不是整块浮出来。
- **退场不是黑屏一下**：图标 1.30–1.58 先走（不留淡影压在新出现的封面上），纸底 1.30–1.72 淡出，
  首页 1.36 起交叉淡入。

时间轴抽成纯数据 `Services/SplashTimeline.swift`（不 import SwiftUI，CI 能编），15 条断言钉住每一拍的先后
（见 `ios/SelfTest/main.swift`「开屏动画时间轴」一节）；视图只管画，`Views/SplashView.swift`。
减弱动效下不做落笔/弹入/声波，图标直接是完整的，停 0.35s 淡出 0.30s（0.65s）。开屏期间首页
`allowsHitTesting(false)` + `accessibilityHidden(true)`，免得读屏把底下的整页念一遍。

预览稿（浏览器直接打开，可拖时间轴定格）：`docs/ios/mockups/splash-icon-v1.html`。

验证：本地 harness **15/15**、WSL 全量 typecheck `TYPECHECK_EXIT=0`、`swiftc -parse` 三个新文件 0 error、
UI 卫生 20 个界面文件通过、pbxproj 189 对象 / 2 target 通过。版本 2.4.0（178）。
- **出包**：CI run #95 / `c0ecb55` / **651 条断言全绿**（636 + 本轮 15）/ `build-ipa` 成功、飞书已收到包；
  IPA `JZ-Music-v2.4.0-c0ecb55-r95-ios-unsigned.ipa`（1,925,451 B），
  二进制里 grep 得到「轻点跳过开屏动画」，确认开屏代码真的进了包。
  过程：先推 `b5e84ee` 后发现减弱动效分支的 `Group` 修饰符是按子视图生效（读屏会把「JZ 音乐」念两遍），
  取消那次 run、改成 ZStack 再推。

## iOS 第二十七轮 · 2026-11-18 13:4x（封面兜底：坏地址不再被记住 / 加 iTunes 公共兜底）

**来源：13:04 两张截屏（华语经典、影视 OST）——青花瓷、夜曲、凉凉 三行没有封面**

查出两个真 bug，都是"兜底其实没兜住"：

1. **酷我搜索对这些歌不返回 `MVPIC`**，只能走 `rid_pic`；而 `rid_pic` 给出的地址**有些本身就是 404**
   （实测凉凉 rid=36960604 → `img4.kuwo.cn/pic_music/…/300821514.jpg` 404；青花瓷/夜曲的能加载）。
2. 更关键：**解析出的地址没验证就写进了缓存**。坏地址一旦被记住，以后每次都直接返回它，
   于是下一级兜底（QQ → …）永远不会被尝试——这就是"固定的几首永远没封面"。

修法：

- `CoverResolver` 记录**坏地址黑名单**（`markDead`，持久化）：`CoverImageCache` 确认某地址加载失败时拉黑它，
  并清掉缓存里的同名记录，下次自动降到下一级；
- 封面链补一级 **iTunes 公共兜底**（`ITunesCover`：无需 key、https）。⚠️ 必须**严格匹配**——
  实测 iTunes 搜「青花瓷 周杰伦」首条是《屋顶》，只取第一条会把别人的封面贴上来（比没有更糟）；
  现在要求「核心歌名相等/包含 + 歌手片段相等」才收，否则返回 nil 落占位图；
- 顺手：`DiscoverFeed.resolve(seed:)` 在歌名+歌手都对上的候选里**优先时长正常的录音室原版**
  （截屏里出现过「丑八怪 00:31」这种 31 秒片段版，播放侧 ±25s 闸门会直接判坏源）。

断言 +7（iTunes URL/放大/严格匹配三例 + 名字不符不收 + 版本后缀可匹配），本地 harness **44/44**、
typecheck `EXIT=0`。版本 2.3.9（177）。
- **出包**：CI run #93 / `2ff6065` / **636 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.9-2ff6065-r93-ios-unsigned.ipa`（1,897,625 B），已发飞书群。
  过程：这轮 CI 连挂 8 次，原因是**我把 `ITunesCover.swift` 加进了本地 CI 清单却没提交那个 yml**
  （`cannot find 'ITunesCover' in scope`）；补提交后首跑即绿。教训：改了 `.github/workflows/*.yml`
  要跟代码一起 commit，本地 typecheck 用的是本地清单，发现不了这种漏提交。

## iOS 第二十六轮 · 2026-11-18 13:1x（编辑精选"固定那几首反复加载"的根因：缓存键对不上）

**来源：12:53 的 36 秒录屏（四个模块来回滑），现象确实是"固定几首"每次都要重来一次**

根因找到了：**存进去的键和查出来的键不是同一串**。
- 池子里写的是「海阔天空 / Beyond」，四平台搜出来的 Song 是「海阔天空 (Live) / **BEYOND**」；
- 类似还有带版本后缀（`(Live)`）、多歌手顺序不同（「张碧晨 杨宗纬」vs「杨宗纬&张碧晨」）；
- `ResolvedSongCache.key` 只做小写去空白，差一点就 miss —— 而 `prefillFromCache` 查的是**种子的键**，
  所以这些歌每次进页面都重新解析（正好解释了"为什么需要重新加载的总是那几首"）。

修法两条（都围绕"键"）：
1. **落盘时同时按种子键存一份**：`store(song, seedName:, seedSinger:)`；
2. **查不到时做模糊兜底**：`fuzzyLookup(name:singer:)` 用「核心歌名（剥版本后缀）+ 歌手片段」在已缓存条目里找，
   救历史数据（之前存错键的那些）。

断言 +4（种子键/平台原名/模糊命中/不误伤），本地 harness **40/40**、typecheck `EXIT=0`。
版本 2.3.8（176）。
- **出包**：CI run #90 / `ab3c029` / **625 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.8-ab3c029-r90-ios-unsigned.ipa`（1,889,642 B），已发飞书群。

## iOS 第二十五轮 · 2026-11-18 13:0x（热门音乐改为"跟着酷我换榜"）

- 老板："热门音乐不用按本地日期强刷，按和酷我接口同时换就行。"
- **缓存有效性不再看"我们这边的哪一天"，改看服务端返回的 `pub` 日期**：
  · 探测只用 `ksong.s?rn=1`（约 **1.5 KB**，返回里带 `pub`），比整页 100 首的 ~120 KB 便宜得多；
  · `pub` 与本地记录一致 → **一个整页请求都不发**（进"查看全部"也一样，直接用缓存）；
  · `pub` 变了 → 才重取整页，并把新日期记进缓存（`HotCache.chartDate`）。
  · 每次启动只核对一次，回发现页不会反复探测。
- 兜底数据（种子词四平台合并）没有服务端日期，仍按本地日重算。
- 顺带核实：本轮实测酷我 `ksong.s` 的 `pub` 仍是 **2026-11-17**——服务端自己还没换榜，
  所以这两天即便重取也是同一批歌；页面上的榜单日期就是服务端给的那个值。
- 断言更新（`cachedPageAnyDay` / 按 `pub` 命中），本地 harness **37/37**，typecheck `EXIT=0`。
- 版本 2.3.7（175）。
- **出包**：CI run #89 / `7ca788a` / **621 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.7-7ca788a-r89-ios-unsigned.ipa`（1,885,329 B），已发飞书群。

## iOS 第二十四轮 · 2026-11-18 12:4x（第一轮：歌词——标签与歌词终于共用一个时钟 / 第二轮：本地日 + 负缓存 + 封面落盘）

**来源：12:23 的两段录屏（歌词测试 / 模块加载测试），机器人拉下来逐帧看**

### 第一轮 · 歌词（黄昏 / 如愿）

录屏钉死了真正的矛盾：**进度标签和歌词各用一套时间**。

| 画面 | 说明 |
|---|---|
| 拖到 **1:46**，高亮却是 **0:41** 那一行 | 歌词按"真实位置"算（seek 还没落地），标签却已经显示目标 |
| 点歌词跳到 **1:49**，标签却回到 **1:20** | 标签被 0.5 秒一次的时间观察者**写回了 seek 前的旧值** |

两种方向都出现过——因为 `currentTime` 会被观察者反复覆盖，而歌词走的是 `preciseTime` + 乐观窗口。
用户拿标签当基准看歌词，自然"立刻就变得不准"。

修法：**让标签和歌词共用一个时钟**。新增 `PlayerEngine.displayTime` / `displayProgress`，
内部复用 `LyricsUXRules.seekClockSource`：seek 未落地时用目标位置、落地（±1.2 秒）或窗口（8 秒）到期
用真实位置。播放页的进度条、两端时间、无障碍值、迷你条那条细线**全部改用 `displayTime`**——
标签显示的时间和高亮那一行从此在任何时刻都一致。

### 第二轮 · 加载与缓存

- **酷我热榜"11-18 还显示 11-17"**：根因是"今天"用的是 **UTC 日**（`timeIntervalSince1970/86400`），
  澳大利亚 UTC+10:30 要到本地 ~10:30 才翻页。现在改成**本地日历 0 点**切天（`DiscoverRules.today`），
  热门 / 猜你喜欢 / 榜单 / 歌单都会在本地 0 点后重取。
  （另：实测酷我 `ksong.s` 现在返回的 `pub` 仍是 **2026-11-17**——服务端自己也还没换榜，
  所以今天即便重取也可能仍是同一批歌，这点不是我们的缓存问题。）
- **编辑精选"多次进出还是会重新加载"**：给解析失败加**当日负缓存**（`ResolvedSongCache` 里
  `failed: key → day`），当天不再为同一首反复搜索；跨天自动失效。
- **封面"加载完下次还要再加载"**：发现页加载完后的后台预取（`prefetchEditorSeeds`）现在
  解析成功会**顺手把封面写进磁盘缓存**（`CoverImageCache`：内存 → 磁盘 → 网络），
  进歌单页时封面就是本地 IO。
- 断言 +6（本地日 ±1 天、负缓存当天生效/跨天失效等）；本地 harness **37/37**；typecheck `EXIT=0`。
- 版本 2.3.6（174）。
- **出包**：CI run #88 / `da1f8e9` / **620 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.6-da1f8e9-r88-ios-unsigned.ipa`（1,880,443 B），已发飞书群。

## iOS 第二十三轮 · 2026-11-18 05:2x（歌词跳转窗口放宽 / 欧美热单逐行加载的真正原因 / 换一批有反馈 / 卡片去掉彩色）

**来源：04:23 的 2 分 16 秒录屏（机器人拉下来逐帧看）+ 本轮反馈**

- **歌词跳转错行：上一版只修了一半**。录屏里他拖到 **3:21**，高亮显示的是 **3:15** 那一行，
  4 秒后自己又追上——这是"乐观窗口只有 1.5 秒"：真机 seek 落地要 2~4 秒，窗口一到就切回**旧位置**
  （于是先显示错误的一行），落地后再弹回来。现在窗口放宽到 **8 秒**：期间一直用目标位置
  （不冻住、也不回退），播放头落到目标 ±1.2 秒内立刻切回真实位置。进度条拖动与点歌词共用同一时钟。
  （上一段 9 分钟录屏里"0:49 显示 1:36 那一行"是更早的实现，同一根因的两个阶段。）
- **"所有编辑精选模块都一行行加载、欧美热单最多"——找到真正原因**：`BakedSeedSongs` 的**键没转小写**，
  而查表用的是 `ResolvedSongCache.key`（小写）。中文歌看不出问题，**英文歌全部 miss**：
  欧美热单 30/30 全落空（所以它最多），华语 29/30 只有一首慢（所以它最少）——和他的观察完全对上。
  同时发现两个数据质量坑并修掉：
  · 只按歌名兜底会配到**别人的翻唱**（晴天→"金布袋"、隐形的翅膀→"小刚"）→ 生成器**强制歌手匹配**；
  · 搜索里混着 25~60 秒的**片段**和 Live/KTV/钢琴版 → 生成器加**时长下限 120 秒**，
    另用 `tools/ios/filter_baked_seeds.py` 按「歌手对得上 + 专辑非现场 + 时长够」三道闸再过一遍。
  重新生成后覆盖 **102/120**（欧美热单从"实际 0 首命中"变成 29/30、华语 25、粤语 25、影视 23），
  剩下 18 首在**发现页加载完后后台预取**进 `ResolvedSongCache`（`DiscoverFeed.prefetchEditorSeeds`），
  用户真正点进歌单时基本都是现成的——不会再"一行行从文字变歌"。
- **「换一批」有反馈**（老板："点完要有个小弹窗提醒，否则不知道有没有更新"）：新增 `ToastView`
  （1.4 秒自动消失、不吃点击），编辑精选与猜你喜欢换完后各弹一条「…已换一批」，并配成功触感。
- **编辑精选卡去掉花里胡哨**（老板："不用带那么多颜色，略微高一点，保持长方形"）：
  色条从四个类别色统一成**墨色 28%**，尺寸 170×64 → **186×78**。
- **"第二天会不会更新"：代码核对过，正常；顺手补严了两个跨天边界**（老板说只检查不用修）：
  隔天冷启动本来就会重取；补的是"App 挂着跨过 0 点"——`DiscoverFeed.hotDay`、猜你喜欢缓存里的 `day`、
  `ChartSongsView.pageDay` 三处现在都比对日期，发现页与榜单页会按新的一天重取。
- 最近播放保持实时（本地写，不走网络）。
- 版本 2.3.5（173）。
- **出包**：CI run #87 / `9cdc809` / **615 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.5-9cdc809-r87-ios-unsigned.ipa`（1,877,630 B），已发飞书群。
  （首轮 logic tests 又因 runner 容量排队被 cancel，`ci_auto.py` 自动重跑第 2 次通过。）

## iOS 第二十二轮 · 2026-11-18 04:0x（歌词跳转彻底重做 / 编辑精选直接是歌 / 当天缓存收口）

**来源：老板 9 分 27 秒录屏（机器人从群里拉到本机逐帧看）+ 四条文字反馈**

先记一件流程上的事：录屏以前读不到，是因为 `dsh_im_group_*` 只在"会话本身来自那个群"时可用。
这次改用**机器人凭据**（`.lark/secret.env`）走 Open API 拉群消息，把 03:25 那条
`media`（567 秒 / 97 MB）下到 `.build/inbox/`，再用 OpenCV 抽帧逐张核对——下面第 1 条就是靠画面钉死的。

- **歌词跳转（点歌词 / 拖进度条）瞬间对不上——根因在录屏里被钉死**：
  画面在**位置 0:49** 时，高亮显示的是《黄昏》**1:36** 那一行（"爱情进入永夜"），
  也就是"高亮跳到了 47 秒之后"。原因：`AVPlayer.seek` 的完成回调**提前返回**（回调说完成了，
  但 `currentTime()` 还是旧值），旧实现一看回调就解保护，40ms 的 ticker 立刻拿**旧位置**重算，
  于是高亮/滚动直接跳到几十秒外那一行，并一直错到播放头追上。
  现在改成**显式歌词时钟**（`LyricsUXRules.seekClockSource`，纯函数 + 6 条断言）：
  seek 后 **1.5 秒乐观窗口内用目标位置**；播放头落到目标 ±1.2 秒内（真落地）或窗口到期才切回
  真实位置；**任何时刻都给出一个位置，绝不 return 冻住**（旧实现兜底 10 秒 = 冻 10 秒）。
  进度条拖动与点歌词走同一条时钟，与歌曲无关 → 所有歌一致。
- **编辑精选"一步到位是歌"**：新增 `BakedSeedSongs`——把 4 个预置歌单里 **108/120 首**的
  「歌名+歌手 → 酷我 rid / 专辑 / 时长 / 封面」**写死进包**（生成脚本 `tools/ios/gen_baked_seeds.py`，
  三种查询参数合并候选 + 只要原版 + 专辑名过滤 `tools/ios/filter_baked_seeds.py`）。
  进页面先同步铺 `ResolvedSongCache`（用户实际解析过的）→ 再铺包内数据，**正常用户看到的就是整页
  SongRow（封面/歌手·专辑/时长/收藏）**，零搜索；`DiscoverFeed.resolve(seed:)` 也先查它，点歌不再等搜索。
  剩下 12 首（隐形的翅膀/明年今日/沧海一声笑/My Heart Will Go On/画心/默 等）照常走运行时搜索。
- **猜你喜欢加页数**：6 首（2 页）→ **12 首（4 页）**，歌手取样 3 → 4；热门仍是 21 首（7 页）。
- **当天缓存收口**（老板细节 1/2/4）：热门 21 首、猜你喜欢 12 首、榜单页 100 首、
  编辑精选每张歌单——当天命中缓存后**一个请求都不发**；跨天或手动「换一批」才重取。
  最近播放仍然实时（本地写，不走网络）。
- 断言 +14（歌词时钟 6 + 写死数据 8）；本地 harness **34/34**；typecheck `EXIT=0`；pbxproj 181 对象。
- 版本 2.3.4（172）。
- **出包**：CI run #86 / `8577278` / **614 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.4-8577278-r86-ios-unsigned.ipa`（1,866,365 B），已发飞书群。
  （runner 又排了 ~10 分钟队，`.build/ci_auto.py` 自动盯梢 + 被取消就重跑。）

## iOS 第二十一轮 · 2026-11-18 01:5x（打开即用：缓存落盘 / 歌词跳转不再退回上一句 / 名次不再折行）

**四条反馈：一个排版 bug、一个歌词老问题、两处"什么都要加载"**

- **名次"100"被折成两行**（老板：热门音乐最后一行数字 100 横向不够换了行）：
  名次槽 20 → 26pt，并加 `lineLimit(1)` + `minimumScaleFactor(0.8)`，
  `SongRow.leadingRank` 与 `DiscoverSongRow.rank` 两处都改（三位数 + 大字号都不会再折）。
- **点歌词快进/后退之后高亮与滚动"退回上一句、从此不对"**（老板反复提的老问题）：
  根因不是 seek 没落地，而是 **`indexAt` 的口径是「行时间 ≤ 位置」**——真机 seek 常落到目标
  **之前**几百毫秒（关键帧对齐），于是"点下去钉住的这一行"和"下一拍按位置算出来的上一句"打架。
  现在加了一条与歌曲无关的规则（`LyricsCleaning.lyricSeekHoldDecision`，纯函数 + CI 断言）：
  **播放头还没走到被点那一行之前，高亮与滚动都钉在它上面；走到了立刻交还正常推导**。
  规则不看平台/时长/是否逐字，所以所有歌表现一致；拖进度条 / 换歌 / 重取歌词都会清掉这个钉子。
- **打开软件到处在加载 → 改成"加载一次，长期不用再加载"**（老板第 3 点）：
  · `DiscoverFeed` 在 **init 里同步预载当天缓存**，发现页第一帧就有热门与猜你喜欢，不再先闪骨架屏；
  · 热门/上榜数据一天定死：`KuwoChart` 整页写进当天缓存，进榜单页**一个请求都不发**（跨天自动失效）；
  · 猜你喜欢加了当天 + 「最近播放指纹」缓存（`DiscoverRules.guessSignature`），
    同一批输入当天不再重算，指纹变了才在后台换一批；
  · **封面加了磁盘缓存**（`CoverImageCache`：内存 → 磁盘 → 网络，Caches/cover-images，
    600 张上限按最后访问淘汰）——冷启动封面直接读盘，不用再等网络/rid_pic。
- **编辑精选不再"整页重新加载"**（老板第 4 点，"能写死的写死"）：
  新增 `ResolvedSongCache`（Documents/resolved_songs.json，「歌名+歌手 → Song」长期落盘，800 条上限）。
  进歌单页先**同步铺**磁盘里已有的映射（封面/歌手/专辑/收藏立刻就有），只对缺的那几首去搜；
  解析成功即落盘，下次冷启动也是秒开。
- 断言新增 11 条（歌词跳转窗口 5 + 缓存口径 6）；本地单编 harness **30/30 通过**；
  WSL typecheck `TYPECHECK_EXIT=0`。
- **没有做"把 120 首预置歌解析结果直接写死进包"**（虽然老板说"能写死的写死"）：
  试了 `tools/ios/gen_baked_seeds.py`，但 `search.kuwo.cn/r.s` 对同一查询会**轮换返回不同候选**，
  严格匹配只能命中约 90/120；没命中的一旦写死成错版本，封面/专辑/**时长**全错
  （时长错误会直接打穿 ±25s 闸门）。所以本轮先用"首次解析 + 长期落盘"达到同样体感，
  生成脚本留在 `tools/ios/` 里等接口稳定再接。
- 版本 2.3.3（171）。
- **出包**：CI run #85 / `7947793` / **606 条断言全绿** / `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.3-7947793-r85-ios-unsigned.ipa`（1,857,731 B），已发飞书群。
  过程：run #84 先在 `xcodebuild` 报 `APIClient.md5Hex` 不存在（`md5Hex` 其实在 `enum Digest` 上，
  而 `CoverImageCache` 依赖 UIKit、不在本地 typecheck 清单里——和上一轮 `.hot` 同一类盲区，已改成 `Digest.md5Hex` 并记一笔）；
  run #85 首轮因 GitHub runner 容量（页面明示 macOS arm64 排队）两次排队后自动 cancel，重跑第 2 次才拿到机器。

## iOS 第二十轮 · 2026-11-18 00:5x（悬浮栏封面不换 / 热歌榜并入热门音乐 / 榜单与歌单页的"太细"）

**一个 bug + 两处版式；编辑精选回到 4 张池卡**

- **Bug：切歌后悬浮栏封面不换**（老板：半壶纱播完、切到奢香夫人时，悬浮栏封面还停在上一位）。
  根因在 `SongArtwork`：`.task(id: song.id)` 换歌时确实重跑了，但 `load()` 第一行
  `if image != nil { return }` 直接返回，`@State image` 就一直是上一首那张图。
  列表行会随列表重建，所以看不出来；悬浮栏是常驻视图，一试就露。
  修法：每次 id 变都重新取图，取图期间旧图先留着（不闪占位），取到再替换，
  并用 `Task.isCancelled` 挡住"换歌过程中返回的旧结果"覆盖新图。
- **酷我热歌榜并入热门音乐**（老板："换到热门音乐中，原来的逻辑作为兜底，优先用热歌榜，
  保持热门音乐的样式，还是保持那个页数"）：`DiscoverFeed.refreshHot` 改成
  ① 先拉酷我官方热歌榜（100 首里取前 21）→ ② 拿不到才回落到原来的种子词四平台合并。
  样式、3 行一页、7 页、行样式一律不动；副标题说实话——用榜时「酷我热歌榜 · 每日更新」，
  回落时「四平台合并 · 每日更新」。热门缓存升到 v2（否则当天还会显示旧的 21 首）。
  名次口径抽成纯函数 `DiscoverRules.hotModuleSongs`（只截前 21，**不重排**），CI 有断言。
- **榜单页"太细"**：不再用发现页那套紧凑行（副行只有歌手），改回**全 App 统一行样式** `SongRow`
  ——52pt 封面 / 歌名 / 歌手·专辑 / 平台胶囊 / 时长 / 收藏心，名次用新加的 `leadingRank` 放在行首
  （前三名朱砂）。旧的种子词榜单页 `HotChartView` 随之删除（`tools/ios/remove_pb_file.py` 做了 pbxproj 清理）。
- **编辑精选的歌单页"纯文字"**（老板："剩下 4 个页面，里面都是纯文字，没有封面、没有歌手、没有收藏"）：
  进页面就在后台把 20 首**逐首解析成真实 Song**（并发 3，解析出一首填一格），
  填到哪行哪行就换成 `SongRow`——封面、歌手·专辑、平台、时长、收藏心全都有；
  没解析到/搜不到的行留占位行（同样 52pt 封面槽，换行不跳），失败的行尾仍有橙色感叹号。
  顺带：点播放 / 补队列都复用已经解析出来的结果，同一首不会被搜两遍。
- 断言新增 4 条（热门模块截取口径）；本地单编 harness **23/23 通过**；WSL typecheck
  `TYPECHECK_EXIT=0`；UI 卫生检查通过（18 个界面文件，少掉已删除的 HotChartView）。
- 版本 2.3.2（170）。
- **出包**：CI run #83 / `64ee44f` / **595 条断言全绿**（本轮新增 4 条）/ `build-ipa` 成功、插件已嵌入；
  IPA `JZ-Music-v2.3.2-64ee44f-r83-ios-unsigned.ipa`（1,826,938 B），已发飞书群。
  首次跑到 `build-ipa` 前又在 macOS runner 队列里等了约 5 分钟（本周第二次遇到排队），未失败。

## iOS 第十九轮 · 2026-11-17 23:5x（编辑精选加真榜单 / 酷我封面那两成补上）

**发现页第一次有了"平台真榜"；酷我没有 MVPIC 的歌不再全靠跨平台猜封面**

来源：复核一份三家音乐 App 的逆向报告后，挑出两条能落在现有架构上的（其余接口按报告结论**不采纳**：
酷我 H5 歌词端点实测反向、`mobi.s`/`anti.s` 只给片段或占位曲）。

- **编辑精选一排末尾加一个榜单模块**（`KuwoChart.swift` + `ChartSongsView.swift`）：
  卡名「酷我热歌榜」，副行「官方榜 · 每日更新」，点进去是整榜 100 首（带名次 + 播放全部 + 整榜起播）。
  与编辑池的根本差别：榜单曲**已经带平台 id（酷我 rid）**，点行不用再四平台搜索，直接进队列。
  - 数据：`wapi.kuwo.cn/api/pc/bang/list`（36 个叶子榜）+ `kbangserver.kuwo.cn/ksong.s`（100 首/榜），
    匿名、无签名、**https 直连即通**，不需要 ATS 例外。
  - 两个坑写进文件头：① 两级 id——目录 `id`(489927) 喂给 `ksong.s` 只回 `{}`，必须用 `sourceid`(16)；
    ② 曲长在 `song_duration`（189）不在 `duration`（4/1/41 这类值），用错会打穿 ±25s 时长闸门。
  - 可播性：本机取 3 个榜各 6 首走妖狐酷我，**18/18 拿到无损直链**，所以不加「试听」标记、不动播放引擎。
- **封面兜底链加一环：酷我同平台按 rid 取图**（`CoverResolver` 的 `rid_pic` 分支，排在 QQ 兜底之前）：
  ① 先按 rid 取（`artistpicserver/pic.web`）→ ② 取不到才跨平台 QQ 严格匹配 → ③ 都没有落占位。
  这条同时修掉两个面：榜单 100 行**一个封面字段都没有**，以及原来那约两成没有 `MVPIC` 的酷我搜索结果
  （此前全靠"去 QQ 猜"，同名不同专辑就贴错图）。
  `rid_pic` 响应三个坑逐条处理：`http` 升 `https`（ATS 严格）、`img1.kwcdn.kuwo.cn` 换 `img1.kuwo.cn`
  （该域**不提供 https**，TLS 直连失败；同路径在 img1/2/4 上 200 且字节一致）、`/starheads/`
  （个别 rid 返回歌手头像）直接拒收。
- **本地验证**：新口径单编 harness（`.build/swiftcheck/run-r80.sh`）**19/19 通过**；
  WSL `typecheck` `TYPECHECK_EXIT=0`；UI 卫生检查通过；pbxproj 179 对象 / 2 target。
  顺带把 `.build` 里两个本地校验脚本的文件清单对齐到 CI（它们缺 `NeteaseLyrics`/`LrclibLyrics`、
  多一个已删除的 `PlaybackActivityModel`，此前跑不出可信结果）。
- CI 断言新增 18 条（榜单解析 10 + `rid_pic` 规则 8），口径见 `docs/ios/IOS-DISCOVER.md` §2.1。
- 版本 2.3.1（169）。Android / 桌面端未同步（这两端的 `CoverResolver` 仍是旧的三步链，榜单模块未加）。
- **出包**：CI run #82 / `40a7b87` / **591 条断言全绿**（本轮新增 18 条）/ `build-ipa` 成功、
  插件已嵌入；IPA `JZ-Music-v2.3.1-40a7b87-r82-ios-unsigned.ipa`（1,827,376 B），已发飞书群。
  过程记录：run #80 是 `xcodebuild` 真编译错误（`hot` 声明在 `KuwoChart` 枚举上，视图里写 `.hot`
  是在 `KuwoChart.Chart` 上找隐式成员——本地 typecheck 不含视图文件，只有 CI 能报，已挪进 `Chart` 并补注释）；
  run #81 首次跑到 `build-ipa` 时 macOS runner 排队 15 分钟被 GitHub 侧 cancel（不是编译失败），重跑后绿。
  另外把 Android `versionName`/`versionCode` 对齐到 2.3.1(169)——iOS 的 artifact 名取自 Android 那个字段，
  不同步就会出现「安装是 2.3.1、文件名是 2.3.0」。

## iOS 第十八轮整改 · 2026-11-17 21:3x（模块去阴影=纯色背景 / 识曲历史可点播放）
**发现页与迷你条一起走"无阴影、无描边、纯色底"；识曲历史那几行终于能点了**

- 老板 r78 截屏（我们 vs 网易云）：「我们的模块每个后面还带着阴影，不够纯粹，显得很 low，
  我希望不要有阴影，就是纯色的背景」。
- 实测本工程里**没有任何卡片投影**（`shadow` 只在播放页封面和迷你条上），他说的"阴影"是
  **模块后面那块浅灰纸卡底**——网易云的模块是"标题 + 行"直接铺在纯色背景上，我们每个模块
  还套了一层 `paperElevated` 圆角板。所以这一轮把这块板去掉：
  · 猜你喜欢 / 热门音乐：撤掉 `paperElevated` 圆角底，三行一页的分页器与行原样；
  · 编辑精选横滑卡：撤掉底，只留左边那条类别色块；
  · 猜你喜欢空态：撤掉 0.6 透明底；
  · 行内那 8pt 内缩一并撤掉（否则文字比区块标题多缩 8pt，看着歪），统一吃外层 `pageMargin`；
  · 迷你条：`.regularMaterial` 半透明材质 → **纯色不透明** `paperElevated`，去掉描边、去掉投影
    （r78 铺的同色纸底还在，缝依旧严丝合缝）。
- 识曲页「最近识过」：以前只是 `SongRow` 的静态行，**点上去什么都不发生**。现在整行可点，
  与其他版本/结果卡走同一个 `play(_:)`：起播这首 + 记一次播放 + 打开播放页。
- 版本 2.3.0（168）。

## iOS 第十七轮整改 · 2026-11-17 21:0x（发现页去边框 / 悬浮栏不再透光 / 《你好，再见》为什么没词）
**滚动时机确认已修好；发现页全部描边撤掉；迷你条贴底并铺同色底填缝**

- 老板 r77 截屏确认：**来回切歌词、滚动的时机已经准了**（第十六轮那两处改动生效）。
- 发现页去掉**全部描边**（老板："每一个模块的边框太重，切深色特别丑"）：
  搜索入口胶囊 0.08 / 列表卡 0.06 / 编辑精选卡 0.06 三处 `strokeBorder` 全撤，只留 `paperElevated`
  纸卡底；尺寸、间距、命中区、分页器、点击行为一律不动。
- 迷你播放条与 Tab 栏之间那条缝：条子是浮层，下面的留白没有任何底色，列表从那滚过去就露出来
  （老板："中间还透过看到了下面的歌曲"）。现在条子**下留白归零、贴住 Tab 栏**，
  并在条子下面铺一条与页面同色（`Paper`）的底，高度 = 条子 + 上留白，缝彻底没了。
- 《你好，再见》为什么还是没词——**这首歌真的没有原唱歌词**，不是没取到：
  · 把酷狗搜出来的 **20 条候选逐条扫了一遍**：常力俊 244s 那条对应的歌词只有
    《你好再见 / Butter / 244s》，它的 KRC 词头明写 `[ti:你好再见][ar:Butter]`，**是另一首歌**
    （歌词「作词 关手 / 作曲 凯伦吗」对不上，正文也完全不同）；
  · 酷我按名/按歌手搜都没有这个人（`搜索 常力俊` 0 条）；LRCLIB 404；
    网易云的 244s 条目只有 2 行元数据（`作词/作曲`，没有正文）；
  · QQ 网页链**找得到**这首歌（songmid 001sm3vU2MTwuu / 244s），但歌词接口返回 `-1901`（要登录态）。
  → 按老板 r74 的口径「宁可空着，也不贴另一版」，这首就该空着。空态文案现在会说清这一点。
- 顺手加固与可读性：
  · 酷狗 `krcs` 通道原来只要求「标题×0.5 + 歌手×0.5 ≥ 50」（等于主要看标题）。
    这次《你好，再见》恰好 44.4 分被挡掉了，但同形状换个更接近的歌名就会放过 → 现在与主链同口径
    （歌手 ≥ 90、标题 ≥ 50），并把被拒的候选写进诊断；
  · 新增 `LddcLyrics.MissKind`（没搜到候选 / 全是别的版本 / 候选对但接口没返回），
    空态文案据此换话：不再一律说"四个源都没取到词"。
- 本机 WSL 单编新口径 8/8 通过；版本 2.2.9（167）。

## iOS 第十六轮整改 · 2026-11-17 20:5x（快进/后退后歌词不准 / 有的歌没词）
**seek 改成「等 AVPlayer 真落地」；取词链改成兜底源提前预热 + 酷狗两通道并行，每档都有预算**

- 老板 r76 录屏（7:39，12 首）逐帧核对：9 首播到/点开，词源是 曾经的你 47 行 `LDDC·逐字`、
  爱情转移 66 行 `LRCLIB`、那天下雨了 55 行 `酷我`、暮色回响 80 行 `LDDC·逐字`、晴天 42 行 `LRCLIB`、
  蒲公英的约定 29 行 `酷我`、七里香 32 行 `LRCLIB`，《你好，再见》空态。
- 空态那行诊断是关键证据：「候选 20 条（最高 100 分），前 2 次都没取到词，酷狗取词两条通道都没成
  （lyrics.v1 + krcs）」——**搜到了、也选对了**，断在"下这份词"这一跳。
- 本机实测（同一出口）：录屏里 9 首**全部有词**（酷狗 46~80 行）；对酷狗取词主机连打 100 次，100 次成功。
  → **词源够，不是源不够；也不是打分规则没写好**。老板不用再去找音乐源。
- 真正断的两处：① 酷狗两条通道是**串行**的，真机上通道 1 一挂就等满 8 秒超时，通道 2 还没发出去就撞上
  整条链的 8 秒死线；② LRCLIB / 网易云是**串行兜底**，② 把 8 秒吃掉之后它们永远轮不上
  （网易云里明明有《你好，再见》的 1006 字同步词）。
- 取词链修法（①②③④ 的顺序一字不动，只改并发结构）：
  · ③ LRCLIB / ④ 网易云**提前开跑**，主链失败时结果通常已经在手上；
  · ② 酷狗单独 **5.5 秒预算**，超了止损交给后面，不再吃光 8 秒；单个酷狗请求 2.5 秒、搜索 3 秒；
  · 酷狗两条通道（`lyrics.kugou.com/v1` + `krcs.kugou.com`）**并行抢答，各 3.5 秒封顶**，最坏 3.5 秒出结果；
  · 取词宿主 https 快速失败（<1.2 秒，典型是 TLS 被掐）时，**同一主机的 http 再试一次**（歌词是公开数据，Info.plist 本来就有 `NSAllowsArbitraryLoads`）；
  · 网易云补浏览器 UA + Cookie（裸请求常回 405），主域名不通再换 `interface.music.163.com`；
  · 空态画出来之后 **1.5 秒静默再试一次**（不占首屏时间，成功就当"词自己出来了"）。
- 快进/后退后不准的根因：`AVPlayer.seek` 是异步的，而保护窗以前**写死 0.7 秒**。真机上远端流 seek 常要
  1~2 秒 → 窗一过，40ms 的 ticker 立刻拿**旧位置**把刚设好的高亮拽回上一句，seek 落地后再弹回目标句；
  这一下还会把 `lastCenteredIndex` 记错，后面每句单行滚动都按这个错位走——所以"一跳就不准，而且不会自己好"。
  现在改由 `player.seek(to:completionHandler:)` 的**完成回调**解除保护（兜底上限 10 秒），落地后按实际位置纠正。
- 滚动：远跳/跳转后从"下一拍补一次"改成 **0 / 40 / 140 / 320ms 连贴四次**（无动画）；用户一滑就立刻放弃，
  不跟手指抢。`lastCenteredIndex` 只在贴中之后记账。
- 空态诊断改成**逐源**写清「哪个源、几毫秒、断在哪一环」，下一轮不用再猜。
- 本机 WSL 单编新口径 **14/14 通过**；端到端真实接口跑通；全量断言交给 CI。

## iOS 第十五轮整改 · 2026-11-17 17:5x（发如雪粤语版 / 七里香 Live 词 / 滚动时机 / QQ 实测）
**取词链改成「酷我官方优先 → 酷狗逐字（身份闸）→ LRCLIB → 网易云」，8 秒硬超时；时间轴一律不拉伸**

- 老板 r74 截图（16:41/16:43）证据：《发如雪》`74 行 · LDDC · 逐字` 正文是
  **「发如雪 (粤语版) - 常颖杰」**；《七里香》`58 行 · LDDC · 逐字` 正文是 **「七里香 (Live)」**。
  两首播的都是原唱。
- 实测根因（都是"退到下一个候选"造成的）：
  · 酷狗里有 `发如雪 / 常颖杰 / 299s`（标题一字不差、时长一样）→ 标题 100 + 歌手 33.3 = **66.7 分**，过 55 线；
    它的 KRC 正好是 74 行粤语版，词头 `[ti:发如雪][ar:常颖杰]`；
  · `七里香 (Live) 302s` → 73.1 分、时长只差 3s，也进池；它的词 58 行。
- 取词顺序按老板拍板重排：**酷我平台歌曲 → 酷我官方 getlyric（musicId 精确、1 个请求）** →
  其余/空词 → **酷狗逐字（过身份闸）** → LRCLIB → 网易云。QQ 保留但降级（设置页开关，默认关，
  作为并行候选、2.5 秒上限，不挡主链）。
- 新增身份闸（每份词都过，否则判废）：**歌手 ≥90 分** · **版本类一致**（原版↔原版、Live↔Live、
  封面/伴奏/混音/花絮/粤语版各成一类）· **时长 ≤4s** · **词自报身份**（`[ti:]`/`[ar:]` 或首行）。
- 回退**不许跨歌手、不许跨版本类**：池里只留身份闸通过的候选，首选失败先重试一次，仍失败空着并写明原因。
  实测这让 20 条候选里 19 条被挡掉，只剩原版。
- **全链 8 秒硬超时**（对齐安卓 `withTimeoutOrNull(8000)`），去掉"整条链重跑一次"。
- 滚动严格对齐：`scrollLeadMs` 220 → **0**；`alignedToAudio` **不再按总长拉伸**（恒等）；
  单曲偏移仍在，但**换歌词来源时自动归零**（不同来源时间轴基准不同）。
- 取词耗时可见：来源标签末尾带毫秒（如 `LDDC · 逐字 · 1.8s`），老板在真机上一眼能看到。
- 本地取词服务（vendored，不入库）已在上轮修好；本轮未动。

## iOS 第十四轮整改 · 2026-11-17 16:1x（发如雪"歌词完全错误" / 本地 LDDC 服务 / 直接走 LDDC）
**《发如雪》那 51 行「酷我」是「发如雪 拍摄花絮」的字幕文案；删掉按名字猜的酷我兜底，原版永远优先**

- 老板 r73 录屏（320s）逐帧核对：《那天下雨了》55 行 LDDC 逐字、《曾经的你》47 行 LDDC 逐字、
  《晴天》63 行 LDDC 逐字都对；只有《发如雪》是 `51 行 · 酷我`，正文第一句
  「本字幕由QQ音乐独家AI字幕技术生成」，后面是专辑介绍口播——**不是歌词**。
- 实测根因：酷我里周杰伦《发如雪》**没有正片**（20 条候选全是 伴奏/DJ版/拍摄花絮/霍元甲/现场版/升2），
  旧链第 3 步"按名字去酷我兜底"挑中了 118s 的「拍摄花絮」专访视频，取了它的 51 行字幕；
  而这一步排在 LRCLIB（113 行正确同步词）之前，等于把正确的源挡住了。
- 取词链收敛成四步：**LDDC（酷狗，逐字）→ 酷我官方词（仅当这首歌本身就是酷我那一版）→ LRCLIB → 网易云**。
  删掉 `kuwoFallback`（按名字搜酷我）整段——它就是错词的源头，也是老板说的"代码越来越多"的一部分。
- 新增四条硬口径（纯函数，SelfTest 直接断言）：
  ① **原版优先、变体垫底**（`LddcLyrics.rank`）：查询里没有的版本标记（live/伴奏/花絮/访谈…）只能排在
  原版后面。打分公式一个字没改——「发如雪 拍摄花絮」标题 54.5 + 歌手 100 = 77 分，公式本身拦不住。
  ② 查询自己带 (Live) 时，Live 候选不算"多出来的标记"，照常第一（老板要的"歌名带 live 优先 live 词"）。
  ③ 按名字搜的源（LRCLIB / 网易云）**一律不收变体**：宁可没词，也不贴另一版。
  ④ 正文闸门：前 12 行出现「本字幕由 / AI字幕 / 本视频 / 点击订阅…」→ 拒收（`commentaryReason`）。
- 酷狗搜「歌名 歌手」一条候选都过不了线时，**只用歌名再搜一次**（LDDC `auto_fetch` 的原样行为）。
- 取词后若 KRC/QRC 文件头写了歌名、与候选歌名标题分 <40 → 判为"下到别人的词"，换下一个候选。
- 本地取词服务 `services/lddc/code/LDDC/lyrics_api_server.py` 一并重写：它以前直接取 `results[0]`，
  实测「七里香 周杰伦」在网易云第一条是「七里香 (女声版)」、在 LRCLIB 第一条是歌手写作 GM Lyric 的上传。
  现在改用 LDDC 自己的打分 + 55 分/±4s/最多 3 个候选，并按老板要求返回**最适配**的那一条。
- 代码继续变小：LyricsService 186→142 行（删 kuwoFallback/upgrade），NeteaseLyrics 57→79（并进统一口径）。
- 版本 2.2.6（164）。验证见 `docs/ios/IOS-PRODUCT-FIXES.md` 第十四轮。
## iOS 第十三轮整改 · 2026-11-17 15:3x（发如雪依旧没词 / 七里香取错 / 直接走 LDDC）
**取词只剩 LDDC 那一套（删掉自造的版本/时长扣分与三/四档兜底）；另加一条独立源 LRCLIB**

- 《发如雪》的真相在诊断里：`候选 20 条（酷狗 20），取词成功 0/4 份（两轮），酷狗取词两条通道都没成`
  —— 候选和打分都进了池，断在**下载歌词**这一步（PC 通、手机不通）。所以补的是源，不是规则：
  新增 `Services/LrclibLyrics.swift`（公开接口、无签名、不受酷狗限流影响，只要带时间轴的词），
  实测《发如雪》299s、《七里香》297s、《晴天》270s 都有同步歌词。
- 《七里香》取错：酷我兜底以前只按歌名/歌手/时长挑，不看歌词正文，结果贴上了
  「2024 嘉年华世界巡回演唱会台北站」那份。现在酷我/网易云/LRCLIB 都过 `contentVersionRejection`
  （歌词前两行自报是演唱会/live/伴奏的一律拒收），酷我兜底还会逐条试前 3 个候选。
- 按老板口径重写取词：`LddcMatch` 只留 LDDC auto_fetch 公式（标题×0.5 + 歌手×0.5、标题<30 −35、及格 55）
  + 时长差 >4s 硬门槛；删掉版本惩罚/时长扣分/三档四档池/文件头验收。
  `LddcLyrics.pickBest` 改成"分数降序逐个取词，最多 3 个"，第一个拿到就是答案；默认不再打 QQ（实测 2001）。
- 版本偏好不再另写规则：LDDC 的标题分里 tag 相同有 +30，所以歌名带 (Live) 时 Live 候选天然排第一。
- 代码反而变小：LddcLyrics 778→568 行、LddcMatch 440→358 行，新增 LrclibLyrics 121 行。
- 版本 2.2.5（163），SelfTest 529 → 512（删掉的是已废弃口径的断言，新增 LRCLIB/正文版本/时长门槛）。

## iOS 第十二轮整改 · 2026-11-17 15:0x（发如雪还是没词 / 别的歌滚动又不准 / 换曲先暂停）
**发如雪：20 条候选只发了 1 个取词请求（0/1 份）→ 补第二轮取词 + 单次重试 + 酷狗第二条通道**

- 老板截图给出的诊断：`候选 20 条（酷狗 20 / QQ 0），取词成功 0/1 份`。候选是有的（原版 299s、满分 100），
  断在取词：池子只放 >55 分的候选，20 条里只有原版过线，那一个请求失败就整首空了。
- 取词第二轮：第 1 轮一份词都没拿到 → 再补 3 个「标题 ≥40 且歌手 ≥40」的候选
  （`plausibleSameSong`；现场版可进，别的歌/别的歌手进不来）。
- 单次取词失败重试一次（隔 300ms 换 mid）；酷狗新增第二条通道 `krcs.kugou.com`（不同主机/限流池，
  实测能解出《发如雪》79 行）；两条都失败时空态会写「酷狗取词两条通道都没成」。
- 查明 QQ 源长期是 0 条（同参数实测返回 `req.code=2001`，换 Android 那套 search_id 也一样）。
- 别的歌"滚动又不准"的两个根因：① 歌词偏移是**全局一个数**（调一首会推走所有歌）；
  ② r70 的第 4 档把酷我官方词顶成了 Live/醇享版的词。改法：偏移按单曲记（Song.id，0 也存）
  + 升级时一次性把旧全局值归零；兜底档 LDDC 排在酷我官方/网易云之后，且不许升级逐字，
  标签写 `LDDC · 兜底`。
- 换曲先暂停：新增 `stopCurrentForSwitch()`（只暂停、不换 item），`play(queue:)` / `goTo()` 起播前都先调；
  判定抽成 `PlaybackRules.shouldPauseBeforeSwitch`；解析期间 `toggle()` 不再把上一首播起来。
- 版本 2.2.4（162），SelfTest 513 → 529。

## iOS 第十一轮整改 · 2026-11-17 14:4x（《发如雪》整首没词）
**不是打分误杀：真实候选里原版是满分 100；断的是取词链 → 补重试 / 诊断 / 第 4 档 / 网易云兜底**

- 用酷狗 14:4x 真实返回的 20 条候选跑打分 harness：`发如雪 / 周杰伦 / 299s` = 标题 100 + 歌手 100
  = **满分 100**，第一顺位；分档 1/1/2 条，不可能"整首没词"。断点在**取词链**（那一次双源候选为 0）。
- 失败原因现在带诊断：`（候选 0 条（酷狗 0 / QQ 0），重试后又 0+0 条）` 或 `（候选 20 条…取词成功 0/3 份）`
- 两处重试：搜索层（双源全空 → 0.8s 重搜）+ 整链层（失败后 1.2s 再跑一遍完整链）
- 第 4 档保险：前三档全空但确实有候选 → 按基础分取前 3 名硬取（`isAnyTier`）
- 第四条源：新增 `NeteaseLyrics`（网易云歌词兜底，按歌名+歌手+时长选，排除版本标记候选）
- 修掉 r68 引入的"酷我歌取两次 LDDC"（现在只取一次，降低限流概率）
- 版本 2.2.3（161）

## iOS 第十轮整改 · 2026-11-17 下午 14:1x（真机 1 条：选到「醇享版」词）
**歌词候选打分重做：版本标记扩容 + 时长差进分数 + 正文自报版本 + 三档兜底**

- 老板判断对了：《发如雪》拿到的词，正文第一行就写着「发如雪（醇享版）- 周杰伦」。
  旧逻辑有两处漏洞：版本标记表里没有「醇享版/母带/hi-res」这类音质版标记（-0 分），
  时长差只用来"同分时排先后"、不进分数（醇享版比原版长 13 秒，却照样 77 分过线）。
- 新打分：`最终 = max(0, 基础 − 版本惩罚 − 时长惩罚)`；版本标记表扩到 14 组（含醇享/母带/重制/hi-res/
  杜比/24bit/TV版）；时长差 ≤3s 不扣、4–8s −10、9–20s −25、>20s −40。
  《发如雪》醇享版从 77 分掉到 **17 分**，原版仍 100 分。
- 验收多一道：歌词**正文前两行**也扫版本标记（KRC 首行常是「歌名（版本）- 歌手」）。
- 三档兜底：>55 正常 / ≥20 且歌手≥50 兜底 / 歌手≥80 且 >0 最后兜底（错版本可以排最后，但绝不整首没词）。
- 取词改用**真正在放的音频时长**；取完发现真实时长与取词目标差 >8 秒 → 重取一次（每首最多一次）。
- 可解释性：「音源详情 → 歌词」显示命中说明（候选标题、目标/候选时长、各档分数、走了哪档兜底）。

## iOS 第九轮整改 · 2026-11-17 下午 13:5x（真机 2 条）
**播放列表重做 / 快进后歌词不准 + 没有逐字**

- 播放列表：系统 List 原样 → 重做（封面 + 序号/波形 + 当前项朱砂 + 「正在播放」胶囊；
  头部写清「N 首 · 播放模式 · 约 X 分钟」+ 圆形关闭键；去分隔线与导航栏）
- 逐字：酷我官方词只有行级时间（《那天下雨了》= `55 行 · 酷我`），《枫》= `46 行 · LDDC · 逐字`。
  现在官方词之后再试 LDDC KRC，行数 ±25% 内就升级成逐字那份（4 秒硬超时，超时先用官方词）
- 快进/快退后不准：`AVPlayer.seek` 是异步的，保护窗内 ticker 会拿旧位置把高亮拽回去；
  远距离 `scrollTo` 在 LazyVStack 里又常常不居中。现在引擎有 `seekNonce` + 0.7 秒保护窗，
  歌词面板跳完强制两段式重排一次
- 证据面：「音源详情 → 当前歌词行」新增 行时间 / 播放位置 / 偏差

## iOS 第八轮整改 · 2026-11-17 中午 13:2x（真机 3 条）
**歌词「晚」的真根因（词的时间轴被 ×1.06 拉长）/ 进度条提前到头 / 点搜索卡顿 / 标签竖排**

- 歌词晚：`alignedToAudio` 拿「最后一行 + 3 秒」当歌曲总长，把整轴按 ×1.06 拉长
  （酷我官方词没有总长字段）→ 60s 处晚 3.6 秒、200s 处晚 12 秒。现在**没有总长就一律不拉伸**，
  只有 KRC/QRC 文件头真写了 `[total:]` 才在 0.88…1.12 内对齐
- 进度条：`duration` 只在 `readyToPlay` 读一次，远端流那一刻常是 indefinite → 永远停在元数据时长。
  改成 KVO + 每拍对齐 + 超长自适应 + 结尾冻结真实时长；时长防线 5s → 25s（多一段尾奏不再被判坏源）
- 发现页点搜索卡：入口改 NavigationLink（不再每次重算发现页的翻页容器），键盘延后 0.3s 弹出
- 搜索结果右侧标签竖排：尾部一组 fixedSize + layoutPriority，宁可歌名省略也不让胶囊/时长换行
- 音源详情新增「时长」分区（实际播放时长 / 元数据 / 差值），给下一轮留证据面

## iOS 第七轮整改 · 2026-11-17 中午（真机 10 项）
**封面兜底 / 歌名歌手放大 / 歌词滚动提前量 / 切换不闪黑 / 双击空白回封面 / 下滑更灵敏 / 搜索分页 / 行距 / 点击反馈 / 下线实时活动**

- 封面：播放页与锁屏卡也走 `CoverResolver` 兜底（以前只读 `picURL`，网易/酷我的歌就"列表有图、点进去没图"）
- 播放页：歌名 `title2 → title(28)`、歌手 `subheadline → title3(20)`
- 歌词滚动：滚动比高亮**提前 220ms**（`scrollLeadMs`）+ 动画 0.38→0.28 秒，不再"唱出来才滑过去"；高亮口径不动（仍是 APK 的 `line.timeMs <= position`）
- 封面↔歌词：改成**一棵视图树** + 手势掩码 + 封面图状态化，切换不再先黑一下（顺带淡入）
- 双击：背景 / 歌词行间留白 / 顶部歌名，双击都能回封面；点某一句仍然只是跳转
- 下拽关闭：阈值 110/280 → **56/170**，最小拖动 24 → 8；歌词页仍然完全不挂这个手势
- 搜索：「查看更多结果」分页（四个平台都支持翻页），跨页按 `dedupeKey` 去重，到底显示总条数
- 行样式：封面 48→52、行高 60→72、内容行距 3，搜索结果/我的收藏/识曲/精选/榜单**去分隔线**
- 点击反馈：`.press` 加重（0.94/0.72）＋新增 `.rowPress`（按下整条铺高亮、淡出带拖尾），下载行从 `onTapGesture` 改成 Button
- 实时活动**整体下线**（锁屏黑卡 + 灵动岛），只留系统自带的透明锁屏播放卡；设置里的开关与 Info.plist 的 `NSSupportsLiveActivities` 一并去掉


## iOS 第六轮整改 · 2026-11-17 凌晨 03:xx（真机 7 项）
**播放页铺满 / 小字去掉 / 歌词取得到且对得上 / 最近播放整列 / 同曲不重播 / 键盘收回 / 悬浮条严丝合缝**

- 播放页：改「封面撑满型」——整列高度钉成屏高，段间等权 Spacer 均分富余；封面按屏高放大（吃富余），
  进度条下方不再空一大截；暂停键下面那行「音源 cyapi QQ …」小字去掉，只在出错时出现一行橙色提示
- 歌词（**根因**）：上一轮把「±4s 候选过滤 + 版本标签惩罚 + 文件头验收」做成了三道硬门槛，
  实测 蓝莲花/后来/倔强/我不配 一个候选都不剩 → 整首没词。现在三道闸全改软（时长只排序、
  惩罚只排序、验收改成"优先选通过的，全不通过就用排名最高的"），另加**酷我兜底**与
  **时间轴按音源时长线性对齐**（`…·已对齐 ×1.34` 会写在歌词页顶部）
- 歌词页：空态去掉圆角卡片（不要框）；双击顶部歌名/曲目信息那一片回封面；空态多一行失败原因
- 队列：点「最近播放」里的一首 = 整列最近播放当队列（不再"来来回回就这一首"）
- 同一首：点正在播的这首不再重新解析/重头播，只把播放列表换成这次点的整列并弹播放页
- 搜索页：点历史记录后键盘自动收回
- 悬浮条：占位正好等于条子高度（64），去掉各页额外的 32pt 底 padding；下载/设置改用
  `safeAreaInset` 真实让位 → 最后一条紧贴条子上沿

## iOS 第五轮整改 · 2026-11-17 凌晨（真机 9 项）
**播放页留白与标签居中 / 播放列表整列 / 歌词判版本 / 全屏歌词 / 歌词手感 / 下载内嵌词图 / 悬浮栏不再挡列表**

- 播放页：标题与功能键之间改成有上限留白（50~64pt，多出的高度落底部）；音质标签居中
- 播放列表：从下载页/精选歌单点歌即把整列当队列（列表循环真的会往下走）
- 歌词：解析歌词文件头的 `[total:]`/`[length:]` 做**版本验收**，另加 live/现场/翻唱等版本标签惩罚；七里香不再拿到 live 词
- 歌词页：双击封面是**整页歌词**（无卡片边框、功能键行收起）；滑过之后停 4 秒才回当前行；点击只认文字本身；歌词模式禁用整页下拽收起
- 下载：歌词与封面一起存（旁车 + m4a/mp3 内嵌），离线也有词有图；删除下载时一一对应删掉
- 迷你播放条：safeAreaInset → 浮层 + 每个列表末尾占位，各 Tab 与搜索结果的最后一条不再被挡住

## iOS 第三轮整改 · 2026-11-16 深夜（真机 4 项）
**切 Tab 停歌 / 双击封面歌词 / 歌词切行对齐 APK / 顺·下载按钮与下拽关闭**

- 切 Tab 歌被暂停：识曲页走 `onDisappear → AudioCapture.stop()` 会无条件重开会话（先 setActive(false)），把播放会话掐断 → 只在真的在录时收尾，且不再 setActive(false)
- 播放页：**双击封面看歌词、双击歌词回封面**（对齐 APK/Light Player），点某句仍可跳转
- 歌词切行：**照抄 APK `indexAt`**（`line.timeMs <= position`），逐字时间只做行内染色；25Hz + 用户偏移保留
- 控制行恢复「图标 + 文字」：播放模式（列表循环/单曲循环/随机播放）/ 上一首 / 播放 / 下一首 / 下载；**整页下拽即关闭**

## iOS 第二轮整改 · 2026-11-16 晚（真机 6 项）
**灵动岛残影 / 播放页观感 / 点击反馈 / 歌词对时 / 我的收藏 / 下载**

- 退出后台不再留实时活动：退后台且未播放即收、`willTerminate` 全量收、下次启动扫一遍收；设置里可整体关掉
- 播放页重做：模糊封面铺底 + 大封面 + 半透明歌词卡 + 白色播放键（沉浸式）
- 点击反馈：新增 `PressFeedbackButtonStyle`（按下 0.97 + 压暗 + 回弹），26 处 `.plain` 全部替换 + 触觉补齐
- 歌词对时：切行改 25Hz + `preciseTime`，行高亮改用第一个字的起点，另给 ±600ms 用户偏移（设置 + 播放页现场微调）
- Tab：资料库 → **我的收藏**，顺序改为 发现 / 我的收藏 / 识曲 / 下载
- 下载：选完音质直接开下（仅降级才二次确认）；修掉"临时文件被系统删导致下载失败"；落盘后按文件头复验档位（不再出现"标着无损实为 320k"）

## iOS 体验整改 · 2026-11-16（真机录屏 7 项）
**发现页 / 播放页 / 歌词 / 搜索**

- 发现页：搜索搬到最上方（不再占 Tab）；编辑精选 160×160 方块 → 170×64 长方形卡（对齐 APK）；猜你喜欢/热门音乐改「三行一页」翻页列表卡
- 播放页：sheet → `fullScreenCover` 真满屏；歌词从"点封面才出现"改成常驻面板（空态给重试）
- 歌词为空的真凶：酷狗三个端点写的是 `http://`，被 iOS ATS 拒掉（-1022），整条酷狗源在真机上是死的 → 换 https + Info.plist 补 ATS 例外
- 迷你播放条：补收藏/上一首/下一首；挂载从 TabView 挪到每个 NavigationStack，不再盖住 Tab 栏
- 搜索：跨平台去重（归一化歌名+歌手，先排序再 distinct，对齐 APK v2.1.10）；歌手字段的字面量 `\u0026` 统一清洗
- 口径与装机清单见 `docs/ios/IOS-PRODUCT-FIXES.md`

## v2.1.95 · Windows 桌面版（2026-11-16）
**PC 端首发：同一套引擎，原生桌面程序**

- 新增 Windows 桌面版（Compose Desktop）：四平台搜索 / 多后端取流 / 逐字歌词 / 下载 / 托盘常驻 / 单实例
- 「更换下载位置」改为应用内纸墨风选择器（替换系统 JFileChooser）；盘符根目录禁止当下载目录
- 发布口径统一：Release 只放 `JZ-Music-v<版本>.apk` + `JZ-Music-v<版本>-windows-x64.exe` + GitHub 自动生成的 Source code；
  不再上传安装器 / 带 portable 后缀的副本 / 自打源码 zip（见 `docs/RELEASE.md` §7）
- README 改成面向普通用户：能做什么 / 亮点 / 稀缺 / 核心难点；工程细节归到 `docs/`

## v2.1.95 · 2026-11-12
**四个界面细节**

- 识曲页「最近识过」改 LazyColumn + Arrangement.Bottom（+weight），末尾让位 84→64dp，与播放悬浮栏严丝合缝
- 去掉搜索头「N 平台并发」（四平台后会折行）
- 酷我时长：DURATION 是秒数，之前按 mm:ss 解析 → 全 --:--；现在按秒解析
- 搜索结果右列定宽对齐：时长 42dp 右对齐、平台标签 44dp 居中

设备实测：QQ 50 / 网易 50 / 酷我 41 / 酷狗 30，酷我显示 04:52、04:17；冒烟全 PASS；静态 28 项全 PASS。
## v2.1.94 · 2026-11-12
**六项修复（两处真凶）**

- 原唱印收紧：歌手匹配 + 裸名 + 无版本词 + 正式专辑 + 时长正常，五条同时满足才印（Live/DJ/演唱会版不再误标）
- 酷我搜索修复：splitTopLevel 把 {} 吞掉导致记录全部解析失败（一直 0 条）；补引号感知、rn=50、变体兜底
- 酷狗接入：搜索换宿主 mobiles.kugou.com 并重新注册；新增 KugouPlayInfoAdapter（hash 直查）→ 4 平台
- 网易云封面：搜索后补 /api/song/detail 拿 lbum.picUrl
- 识曲期间禁止自动起播：PlayerManager 播放闸门（缓存切源/自动连播/兜底重试一并拦住）
- 结果卡：同批候选有别的歌手时提示可换

设备实测：platforms=4 QQ=50 NETEASE=50 KUWO=41 KUGOU=30；冒烟 22 项全 PASS；静态 50 项全 PASS。
# CHANGELOG

> 完整逐版说明在 `docs/changelog/`（v2.1.26 起每版一篇 note）。
> 这里只记主线：能影响用户行为、或改过判定口径的版本。

## v2.1.93 · 2026-11-12
**识曲可自动化测试 + 现场收录版不再抢位**

- 新增 `smoke` 构建变体：内置两段真实 PCM 样本，`am start -e jz_test_pcm <样本>` 即可在模拟器里
  跑完「两条通道 → 统一打分 → 结果卡」；正式包不含该入口与样本（编译期开关 + 独立 assets）
- 修 `is_original=4`（现场/综艺收录的原唱）被当未知：现在 −8，配合现场专辑 −28，不再抢录音室版
- 冒烟覆盖到识曲：晴天（酷狗 83 胜）、我们都一样（网易 40，双通道互证，张杰/明天过后 90 分）

## v2.1.92 · 2026-11-12
**识曲：双通道统一打分，不再"酷狗有结果就返回"**

- 两条通道都跑满窗口（12/15/20 秒档），候选按「核心歌名 + 第一歌手」归并后统一打分
- 证据维度：酷狗 `is_original`、歌名裸名、专辑是否正式发行、时长互证、双通道互证、通道内位次
- 修复：酷狗把歌认成翻唱时结果直接错到底（张杰《我们都一样》一直播成翻唱）
- 顺带：网易指纹固定取前 12 秒；网易通道最多等 7 秒
- 结果卡新增「识别依据：酷狗 xx ／ 网易 xx → 采用谁」

## v2.1.91 · 2026-11-12
识曲接入网易 `audio/match`：端上 afp 引擎（WebView）生成本地指纹，与酷狗互为兜底；时长档位收成 12/15/20。

## v2.1.90 · 2026-11-12
「原唱」判定 D 口径：只标一处小印；综艺/现场版要用「同歌手 ≥2 张正式专辑 + 时长 ≤3s 互证」才认定。

## v2.1.89 · 2026-11-12
识曲起播改「歌名 + 第一位歌手」检索；命中综艺/现场版时不锁定翻唱歌手，在同曲录音室版里择优。

## v2.1.88 · 2026-11-12
同曲判定改「核心歌名」（剥 feat./后缀）；平台行标出各平台条数；修酷我英文关键词大小写。

## v2.1.87 · 2026-11-12
补齐酷我封面（MVPIC）与酷我官方歌词接口（行级时间），取不到再回退 LDDC 双源。

## v2.1.86 · 2026-11-12
识曲结果页重做：方角纸签、朱砂小印、单一主操作、「其他版本 / 同批候选」书页式标题。

## v2.1.85 · 2026-11-11
识曲严格歌手匹配 + 「其他版本」入口 + 播放缓存（整首落盘后切本地源续播）。

## v2.1.80–v2.1.84 · 2026-11-11
听歌识曲从 0 到可用：酷狗指纹闭环 → 作用域/权限误报修复 → 采集口径与静音判据修复 → 独立 Tab + 直接起播 → 取消交互/50 条历史/时长四档。

## v2.1.74–v2.1.79 · 2026-11-11
桌面歌词：悬浮窗上线 → 死锁修复 → 墨边纸签 → 逐字染色/工具条/三纸色 → 去进度条 + 真实逐字时间（KRC/QRC）。

## v2.1.67–v2.1.73 · 2026-11-09
息屏连播修复链（前台服务 → WAKE_LOCK → 电池白名单 → 曲终闹铃）；平板/横屏三套版式。

## v2.1.63 · 2026-11-09
字体回归（霞鹜文楷 + 马善政），包体涨到 29.6MB。

## v2.1.50–v2.1.62 · 2026-11-08
开场动画（水墨山水分层，4s）与首页改版（热门分页、板块顺序）。

## v2.1.0–v2.1.49 · 2026-11-03 ~ 11-06
水墨山水重构、音源整改、点击反馈、无损下载修复（27MB FLAC）。

## v2.0.x · 2026-11-01
水墨 UI 改版（39 项功能基线不丢）、搜索黑胶封面修复、热门原唱口径。

## v1.x · 2026-10-28 ~ 10-31
从 0 到可用：四平台搜索/取流/下载、歌词多源交叉验证、简繁清洗、封面体系、首页改版。


