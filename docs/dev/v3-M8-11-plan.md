# v3-M8-11 计划（2026-12-25，最新包 8 项反馈修复）

> 基线：`final/m810-v10` @ `76e4ccfc`（产品 `32ca5b53` / 2.5.7 (10)）。当前手机已装 **2.5.7 (10)**。
> 来源：老板 2026-12-25 晚 8 条反馈（本轮先真机复现，再优化）。
> 需求：`docs/requirements/2026-12-25-最新包8项反馈.md`。

## 0 历史查重

| 症状/需求 | 历史命中 | 归类 | 本轮差异/复用 |
|---|---|---|---|
| T1 点击反馈范围 | M8-10 T1 `e6336ee9` 把亮带扩到所有 `.jzPress` 与所有 `JZRowShell`；旧版只有歌曲行 `TapFlashBand` | 同类变体（需求收窄） | 老板明确：扩散反馈只给歌曲行；按钮/卡片/非歌曲行恢复缩放压暗；**2026-12-25 追加**：List 行内 `withAnimation` 驱动 `scaleEffect` 不生效（收藏是 ScrollView 才正常），肉眼只是整行闪一下 → 改为 `TapFlashTimeline` 真实时间逐帧自驱动，List/ScrollView 一致 |
| T2 下载歌手筛选 | M8-10 T12 新增弹层；旧版 `ArtistPickerSheet` 为 List + `.searchable`；旧版 `LibrarySearch.key` | 体验问题 | 保留可搜索弹层逻辑；预计算歌手索引消除每次按键 ICU 归一化；重做视觉；行改用普通按压 |
| T3 下载定位 | 旧版 `DownloadsTabView` 有 `LocateNowPlayingButton`（toolbar）；v3 FR-TRACE 记“未落：下载列表定位” | 旧能力未迁移 | 复用 `JZListLocator` / `ListLocate`；toolbar 补定位；最近播放列表同样补定位 |
| T4 歌手大全搜索 | 旧版 `ArtistFeed.search` 先 `fetchArtistProfiles`+`rankProfiles`（只保留最佳分并排序），子标题显示别名/曲数/“歌手”，不显示粉丝；v3 M8-10 改为保所有模糊命中并显示 0 粉丝 | 旧口径被改坏 | 恢复旧版最佳分过滤与展示口径；预计算查询/目标键 |
| T5 播放页歌手页 | 旧版 `NowPlayingView.openCurrentArtist`：sheet 内 `NavigationStack` + 完整 `ArtistDetailView`（88 头像/别名/meta/播放全部/随机/搜索/定位/歌曲列表）；多歌手旧版是暗色底部选择卡 | 旧样式未迁移 | 改为详情 sheet 复用 v3 `ArtistDetailScreen`；多歌手保持旧式暗色选择卡；保留 `player.artist.*` 标识兼容 |
| T6 歌词白底 | M8-10 T8 需求明确“当前行白底常显、焦点行跟随中心连续切换”；本轮老板改为“滚动开始后白底固定在屏幕中间常显”；当日追加“自动跟随不带白底，只有手动滑动才出现白底” | 需求变更 + 追加 | 自动跟随：行/中央均无白底；手动浏览：只显示屏幕中央固定圆角白底（不跟行/不消失）；离开手动即消失 |
| T7 键盘点外收起 | M8-10 T5 只挂 `UITapGestureRecognizer`，拖动/滑动不触发 | 同类变体 | 改为窗口级触摸观察手势，键盘外任意触摸（含滑动）立即 resignFirstResponder；输入框/键盘不触发 |
| T8 发现标题 | M8-10 T11 标题与侧栏按钮同排；旧版是系统大标题 + toolbar 侧栏按钮 | 排版问题 | 侧栏按钮单独一行，标题块另起一行左对齐，保留衬线标题与 DISCOVER 眉题 |

## 1 允许改 / 不许动 / 影响面

- 允许改：`JZUI/ButtonStyles.swift`、`JZUI/TapFeedback.swift`、`JZUI/RowButton.swift`、`JZUI/KeyboardDismiss.swift`；`SongRow.swift`；下载页/歌手筛选/最近播放/歌手大全/歌手详情/播放页歌手弹层/歌词/发现页标题/根壳相应调用点；对应单测、UI 测试、闸 G36（及新增 G37）、文档/证据。
- 不许动：旧线 `ios/`（只读对照）；搜索/取流/身份/播放队列/下载状态机内核；DownloadManager / SearchService / AudioPlayer / 下载存储格式；证书/签名；用户内容数据；DSH 配置。
- 影响面：共享的 `JZPressButtonStyle` / `JZRowShell` 改动会波及全 App 按钮/行（本轮目标正是收窄反馈范围）；`KeyboardDismiss` 波及所有键盘输入；`ArtistSearchRules` 波及歌手大全搜索与播放页歌手查找；歌词/发现页仅对应页面。一次只动这一类风险，出最终包前做真机回归。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T1 | 扩散反馈仅歌曲行；所有歌曲列表统一为收藏同款；按钮恢复缩放压暗；亮带按真实时间自驱动（List 行也铺宽，2026-12-25 追加） | 已实现已验证 | ButtonStyles/TapFeedback/TapFlashTimeline/RowButton/SongRow | G36 + 单测 + 真机录屏逐帧 | 共享按钮观感全 App；行内隐式动画在 List 失效 |
| T2 | 下载歌手筛选搜索性能 + 样式重做 + 普通按压 | 已实现已验证 | DownloadArtistPickerSheet/DownloadQueries/ArtistSearchPolicies | 单测索引 + UI 测试 + 真机 | 弹层布局/键盘 |
| T3 | 下载 tab 与最近播放等歌曲列表补定位 | 已实现已验证 | DownloadsScreen/DownloadSupportViews/RecentPlaysScreen/RootShellView/DiscoverHomeSections | G36 + UI 测试 + 真机 | 过滤下定位/滚动 ID |
| T4 | 歌手大全搜索错误选项与 0 粉丝修复 | 已实现已验证 | ArtistSearchPolicies/DiscoverRules/ArtistDirectoryScreen/ArtistDirectoryCard | 单测 + UI + 真机 zhoujielun | 英文/拼音别名命中 |
| T5 | 播放页歌手详情改旧版完整歌手页样式；多歌手旧式选择卡 | 已实现已验证 | PlayerArtistSheet/PlayerScreen/ArtistDetailScreen/ArtistDetailHero/RootShellView | UI 测试 + 真机 | 旧测试标识/主题 |
| T6 | 歌词手动滑动白底固定在屏幕中央常显；自动跟随不带白底（当日追加） | 已实现已验证 | LyricsList/LyricLineRow/新增 LyricsHighlightPolicy | 单测 + 闸 G36 + UI + 真机录屏 | Reduce Motion/4s 回位 |
| T7 | 键盘显示时键盘外任意触摸（含滑动）即收起 | 已实现已验证 | KeyboardDismiss/RootShellView | UI 滑动用例 + 真机 | 不吞按钮/输入框 |
| T8 | 发现页标题与侧栏按钮重新排版 | 已实现已验证 | DiscoverScreen | UI 测试 + 真机截图 | 首屏高度 |
| T9 | 项目知识库本体（路径卡 + 索引 + 查询/校验工具 + 规则/闸）+ 跨会话知识导入（老板 23:31 及深夜追加） | 已实现已验证 | docs/knowledge/**、tools/dev/kb.py、kb_lib.py、tools/gates/g37*、run_all.py、AGENTS.md、HANDOFF-TEMPLATE、skill | `kb.py check` + G37（闸+考试）+ 全闸 33+33 | 规则必须挂到 AGENTS 开场 + 裁判核对 |
| T10 | 修复 UI run 51798604949 唯一失败项：更多→查看歌手（单歌手）转场竞态；多歌手补「已收录→详情」UI 用例 | 已实现已验证 | PlayerScreen/PlayerArtistSheet/SystemSurfaceUITests/G36 R4 | G36 闸+考试；Core；UI 45 条；真机 T5 | 弹层转场时序（KB-0022） |
| T11 | 修复 UI run 51810139959 唯一失败项（测试-only）：编辑多选删除用例慢 runner 滚动/点击落偏（逐行 reveal+tap、核对已选 2 首、可点不回顶） | 已实现已验证 | ios-v3/UITests/DownloadsUITests.swift（app 二进制不变 = r12） | 最终 UI 45/0；r13 主二进制 = r12 | Intel 慢 runner 测试时序（KB-0015 追加） |

## 3 验收判据（用户可观察）

1. 所有歌曲列表（收藏/下载/最近播放/最新单曲/酷我榜/网易热歌/B站榜/歌手歌曲/歌单详情/搜索）点歌曲行：收藏同款 52%→100% 扩散亮带；点随机、播放全部、发现页 3 个榜单卡片、歌单广场切换等不再出现该亮带，只有普通按压。
2. 下载歌手筛选：输入不再卡顿；界面干净统一；歌手行点击是普通按压，不出现扩散亮带。
3. 下载 tab 有定位按钮，能滚动到当前播放并高亮/提示；最近播放歌曲列表同样有定位。
4. 歌手大全搜索“zhoujielun”只保留周杰伦等最佳匹配，不再有“周杰伦微博台/周杰伦的歌”；搜索卡不显示“0 粉丝”（显示别名或曲数）。
5. 播放页点歌手：全屏 sheet 内是完整歌手页（88 头像/别名/meta/播放全部/随机/搜索/定位/歌曲列表），多歌手先旧式暗色选择卡。
6. 歌词手动滑动时，屏幕中央白色圆角底固定不动；滑动中不消失/不跟行跳；离开手动浏览白底消失。**自动跟随播放时歌词不带任何白色背景**（2026-12-25 追加）。
7. 键盘弹出时，键盘外点按、滑动、点击按钮都会收起键盘；点输入框改光标不收起。
8. 发现页侧栏按钮单独在上，标题“发现”+DISCOVER 另起一行，不挤压。

## 4 状态行

- 2026-12-25 21:00：真机复现全部 8 项；落计划与任务台账；开始 T1。
- 2026-12-25 21:07：Core 单测 1721/0 绿（新增歌手最佳分/索引/歌词白底策略断言）。
- 2026-12-25 21:14：实现提交 `85f76164`（2.5.8 / 11）；推送 `fix/m811`；手动派发 verify-fast / UI targeted（6 类 44 条）/ IPA。
- 2026-12-25 21:17：本地全闸 32+32 64/64 绿；verify-fast CI 三 job 绿（gates/logic/adapters）；待 UI 与 IPA 编译结果。
- 2026-12-25 21:56：真机（已装 2.5.8(11)/85f7616）验证 T5 单歌手详情页（完整歌手页 + 关闭）与 T6 手动滑动中央固定白底（录屏逐帧）。
- 2026-12-25 22:05：老板追加 T6 口径「自动跟随歌词不带白底，只有手动滑动才出现白底」：删行内白底 + LyricsHighlightPolicy 只保留 showsCenterPlate(manual)；G36 R7 与考试同步改为禁止行内白底/自动白底。
- 2026-12-25 22:18：老板指出 List 行点击只闪一下、与收藏扩散不一致 → 真机录屏逐帧对比（收藏 vs 下载/歌单详情）：收藏页 ScrollView 亮带 52%→100% 铺宽，List 行 `withAnimation` 驱动 `scaleEffect` 不生效（只整行瞬间闪一下，alpha 淡出正常）。修复：新增 `TapFlashTimeline`（JZCore 纯时间线）+ `JZTapFlashBand` 按真实时间 16ms 自驱动 + `JZRowShell` 只递增 `flashToken`；G36 禁止亮带再用 `withAnimation`；Core 1723/0，本地全闸 64/64。旧 CI（`dd0d5046`）作废，重新派发。实现提交 `717d7b1e`（当时为最终候选；后因 UI run `51798604949` 44/1 被取代，历史）。
- 2026-12-25 22:33：r11 候选 `717d7b1e`（历史）的 r11 IPA 下载并审计 16/16（sha256 `ec2073bf…`）；全能签安装成功（`Installation succeed`，数据前后一致）；真机复验：T1 收藏/下载/Bilibili 全站榜（List）行亮带均逐帧中心先暗、边缘后暗 52%→100%，发现页榜单行无亮带；T2/T3/T4/T5/T6/T7/T8（详见 `evidence/v3-M8-11/device/final/`，r11 历史）。
- 2026-12-25 23:31：老板立**知识库本体**最高优先级（发现即记“路径”，跨模型/脱离 DSH 也能用）：落地 `docs/knowledge/`（README/index.json/paths/templates）、`tools/dev/kb.py` + `kb_lib.py`、G37「知识库本体契约」闸 + 红/绿考试（注册进 `run_all.py`，33 闸 + 33 考）、`AGENTS.md` §0-C、`HANDOFF-TEMPLATE`「本轮 KB」、skill 顶部 §0-C；首批路径卡 KB-0001（List 亮带只闪一下 + 时间线自驱动）/KB-0002（歌词白底口径）/KB-0003（键盘外触摸收键盘）/KB-0004（歌手搜索口径）/KB-0005（下载筛选索引）/KB-0006（真机逐帧量测法）/KB-0007（本流程）。
- 2026-12-25 23:45（老板深夜追加「跨会话知识也导入本体」）：从 CHANGELOG / v3-M*-plan / evidence / SESSION-LESSONS / gates README / 历史会话整理 14 张跨会话路径卡 KB-0008～KB-0021（一套引擎、seek 单一真源、SongRow 行统一、本地歌词接入、C 方案导入、网易分页、纸色令牌、Intel UI 时序坑、overlay GeometryReader、交付口径、旧能力迁移、真机/模拟器证据口径、闸体系、数据单一真源），`index.json` 带 `source`；`kb.py check` 21 张通过；G37 闸/考试通过；本地全闸 33+33 66/66。
- 2026-12-25 23:47：取 UI targeted run `51798604949`（head `717d7b1e`）结果：**44 tests / 1 failure**（`SystemSurfaceUITests.testOpenArtistOpensArtistSongSheet`，点更多→查看歌手后 15s 没出现 `player.artist.sheet`；Downloads 11 / Discover / Favorites 3 / Player 5 / SearchFocus 5 / SystemSurface 其余 6 通过）。真机 r11 复现同路径「更多→查看歌手→陈壹千完整歌手页」可用（`evidence/v3-M8-11/device/final/t5-more-artist2.png`），归类为**同类变体（SwiftUI 弹层转场时序）**：T5 给单歌手套了透明解析弹层，演示数据即时解析在展示动画中 dismiss → 后续详情 sheet 被吞；且 `player.artist.sheet` 挂在 NavigationStack 上不稳。对照旧线 `ios/JZMusicHelper/Views/NowPlayingView.swift` `openCurrentArtist`（单歌手静默解析后直接 `artistTarget`，多歌手 chooser `onDismiss: openPendingArtist`）。
- 2026-12-25 23:50：T10 结构修复（产品提交 `5c796aec`，推送 `fix/m811`）：单歌手不弹解析弹层，`PlayerArtistResolver.resolve`（唯一入口，`loadArtistSearch` + `bestMatch`）静默解析 → 直接 `artistDetail` 弹完整歌手页（`isResolvingArtist` 防重入）；多歌手 chooser 保留；`player.artist.sheet` 标识移到包 NavigationStack 的 ZStack；G36 R4 加 `PlayerArtistResolver.resolve`/`isResolvingArtist`/`enum PlayerArtistResolver` 要求 + 红例；新增 UI `testMultiArtistChooserPicksFoundArtistAndOpensDetail`；G36 闸+考试通过；重派 verify-fast（`51810133627`）/ IPA（`51810136811`）/ UI targeted（`51810139959`，6 类 45 条）。KB-0022 入库。
- 2026-12-26 01:30：UI targeted #31（run `51810139959`，head `5c796aec`，6 类 45 条）结果 **44 passed / 1 failed**：SystemSurface 3 条歌手用例（含 r11 失败用例与新增多歌手已收录用例）全部通过；唯一失败 `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`（「晴天没删掉」，300.25s）：测试自身 `revealRow` 两次回顶+滚动耗时约 200s，先 reveal 两行再一起 tap，第二次滚动把第一行滚出屏幕后点击落偏 → 选中的不是晴/稻两行；同一 app 代码/同一测试在 r11 run `51798604949` 通过，Downloads 其余 10 条在本次也通过；归类为慢 runner 测试时序（KB-0015），非 T10/T5 产品回归。修法（测试-only，提交 `2963792b`，app 二进制不变）：逐行 reveal+tap + 核对「已选 2 首」+ `revealRow` 目标已可点时不回顶；重派 verify-fast（`51822426677`）/ IPA（`51822430889`，r13）/ UI targeted（`51822434810`，6 类 45 条）。
- 2026-12-26 03:20：最终验证链完成：verify-fast #33（run `51823086164`，head `2963792b`）绿（gates 33+33 含 G37、logic 1723/0（当时基线 1717）、adapters 14/0；#32 Heartbeat 抖动保留历史）；#34（run `51836906660`，head `41ebe6cd`，tools-only 基线 bump）绿（gates 33+33 含 G37、logic 1723/0（基线 1723）、adapters 14/0）；UI targeted #32（run `51822434810`，head `2963792b`，6 类 45 条）= **45 tests / 0 failures / `TEST SUCCEEDED`**（r11 `51798604949` 44/1、r12 `51810139959` 44/45 保留历史）；IPA #13（run `51822430889`，head `2963792b`）r13 包 `JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`（6,819,235 B，sha256 `fb7cce37…`，主二进制 `39acc759…` 与 r12 逐字节相同，audit 16/16）；最终包 r13 已装真机并复验 T5 更多→查看歌手 + 启动/标题（r12 同二进制 T5 单/多歌手 + T1 收藏/下载逐帧 + T8）；KB-0015 追加 T11 慢 runner 测试时序案例；r13 已发群（2026-12-26 03:37，文件消息 `om_x100b7dd82ea1dca0b244f424b9ef1cc`、说明卡 `om_x100b7dd82ebff4a4b023e1b417e5e14`；inbox sha256 `fb7cce37…`）；裁判首轮 FAIL（5 项证据/文档）→ 已修复 → 复核 FAIL（2 项：KB-0022 漏改、终态文档）→ 已修复待最终复核；docs/evidence 提交与 manifest 在裁判 PASS 后完成（见 `manifest.json`）。
- 2026-12-26 03:43：独立裁判最终复核 **PASS（0 MUST_FIX，at 2026-12-26T03:43:00+08:00；首轮 FAIL 5 项证据/文档 → 修复 → 复核 FAIL 2 项（KB-0022 漏改、终态文档）→ 修复 → PASS）**；交付顺序：r13 发群 03:37（早于 PASS，包已独立核实正确）→ 裁判 PASS 03:43 → docs/evidence 提交 → manifest → 裁判复核 manifest。
- 2026-12-26 03:53：T12 交付收尾：manifest 首轮复核 FAIL 4 项（MF-M1 r11 `ui_history.run_number` 31→30、MF-M2 criteria 死链改权威日志、MF-M3 #31 基线 1717、MF-M4 HANDOFF 提前写终态）→ 修复生成器/HANDOFF（C3 `5a26d3f9`）并重生成 + 提交首轮 judge 判决（C4 `481e1160`）→ manifest 复核第二轮 **PASS（0 MUST_FIX，at 2026-12-26T03:53:00+08:00，HEAD 481e1160，docs_evidence_commit 5a26d3f9）**；终态 docs + 最终 manifest 提交后 T1–T12 全完成。
