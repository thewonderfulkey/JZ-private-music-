# evidence/v3-M8-20（2026-12-28 夜，最终交付候选 r36 = 2.5.20 (23)）

> 本轮（M8-20 / T60）：老板 2026-12-28 23:34 对「我的收藏 vs 下载」搜索交互的对比反馈 +
> 群录屏 `tools/notify/inbox/12-28_233349_1125733595.mov.mov`（2026-12-28 23:33:49，30.77s）。
> 本包同时作为 **M8-19 交付轮（发群 / GitHub main 重写 / 仅 iOS IPA 的 Release）** 的最终证据包：
> 接续 `evidence/v3-M8-19/`（round1 双裁判 FAIL 与修正保留在那里），最终产品提交链：
> `e9faaa70`（M8-19 T54 头部滚动收缩共享化移植 + T55 导入验证）→ `1637fe5c`（R5 收藏页紧凑态 AX）→
> **`6f58b89c`**（M8-20 T60 下载页搜索聚焦保留头图/图标/操作行 + 版本 2.5.20 (23)）。
> 设备：iPhone 15 / iOS 27.2.1 / USB `00008120-0014286E36C2601E`；手机与电脑同一 Wi-Fi（未用个人热点）。

## 1 本轮问题 / 根因 / 修法（T60：下载页搜索对齐收藏页）

- 老板原话：「我的收藏是很完美的！在图标进行缩放的时候无论我什么时候点击搜索都很顺畅，但是下载tab我在点击搜索的时候会给我卡一下，且不会显示图标，我想要让下载tab在进行搜索操作的时候和在我的收藏tab进行搜索时变得一样，很顺畅，点击搜索后不用隐藏图标，直接搜即可」
- 录屏现象（30.77s）：收藏页 t=6/12/18 点搜索时大标题「我的收藏」、96 心形头图卡、播放全部/随机/定位按钮行都保留；下载页 t=25s 点搜索后大标题「下载」、头图卡「我的下载」（含图标）、按钮行**整块消失只剩搜索框**，t=27s 键盘收起后恢复。
- **根因（源码实测）**：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift` 的
  `DownloadHeaderContainer.body` 用 `if !focus.wrappedValue { DownloadHeader(...); DownloadActionBar(...) }`
  按搜索焦点条件卸载整块头图/操作行（M8-7 #6 旧口径「聚焦折叠页头」）。`@FocusState` 一变就卸载整块视图并让上方布局高度突变（约 150pt），
  表现为图标消失 + 点击瞬间卡一下；收藏页 `FavoritesHeaderContainer` 没有焦点条件，所以始终顺滑、图标常驻。
- **口径变更**：旧 M8-7 #6「搜索聚焦折叠页头」被老板真机体验推翻（SUPERSEDED，需求 `docs/requirements/2026-12-23-播放歌词与界面反馈修复.md` 顶部已注记）；
  新需求 `docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4）：搜索聚焦时**保留**大标题/头图卡/图标/操作行，直接搜（与收藏页一致）。
- **修法（结构上消除）**：删除 `if !focus.wrappedValue` 条件，`DownloadHeader` 与 `DownloadActionBar` 始终渲染（与收藏页同构）；
  `@FocusState searchFocused` 只保留 `.focused(focus)` / `.onSubmit` 收键盘 / 定位与离开页清焦点，不再控制头部显隐。没有加定时器/动画/阈值。
- **闸 / 测试**：G36 R15/T60 锚点（`DownloadsScreen.swift` 禁 `focus.wrappedValue` / `if !focus`；必须始终有
  `DownloadHeader(model: model, collapse: headerCollapse)`、`DownloadActionBar(`、`DownloadSearchRow(model: model, focus: focus)`；
  `DownloadHeader.swift` 保留 `TextField(...$model.query)` + `.focused(focus)`）+ 2 条红例（条件隐藏头部、丢焦点绑定）；
  `TEST_NAMES` 钉住 `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`
  （点搜索→键盘→大标题/头图/播放全部/随机/定位仍在→`screen.downloads` 唯一→输入 `beat` 仍筛出 Yesterday→头部仍在）。
- 版本：`ios-v3/App/Version.xcconfig` 2.5.19 (22) → **2.5.20 (23)**。

## 2 本地验证

- 全量本地闸：`local/gates-6f58b89c.log` = **33 道闸 + 33 场考试 66/66**（用时 600.4s，exit 0，含 G36 新增 T60 锚点/红例）。
- G36 gate：`local/g36-gate.log` PASS；G36 红绿考试：`local/g36-exam.log` = `G36 考试：全部通过`。
- KB：`local/kb-check.log` = `35 张路径卡` 通过。
- Core 1,823 条 / 适配器 39 条：本机 Windows 不跑 swift；由 CI verify-fast #68 的 logic/adapters 覆盖（Core 本轮未改）。

## 3 CI（最终 head `6f58b89c`）

- 归档脚本：`scripts/fetch_ci.py`（curl 版）、`scripts/fetch_fast_ipa.py`；CI 元数据在 `ci/`。
- **verify-fast #68**（run `52329191330`，head `6f58b89c`，2026-12-28T15:45:25Z 触发）= **success**：
  gates「全绿：33 道闸 + 33 场考试，共 66 项；用时 81.8s」+「A-1 演练通过」；
  logic「Executed 1823 tests, with 0 failures」；adapters「执行 39 条适配器测试（基线 39），0 失败」（`ci/verify-fast-68-*.json`、`ci/logs-52329191330/`）。
- **fast-ipa #36**（run `52329205376`，head `6f58b89c`）= **success**；
  r36 IPA `ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa` **6,960,575 B**、
  sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`；
  主二进制 **23,070,256 B** / `a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2`；
  `ipa/audit-fast-ipa-36.json` **16/16 ok**、版本 2.5.20 / 23（`ci/fast-ipa-36-*.json`、`ci/logs-52329205376/`）。
- **ui-targeted #64**（run `52329198664`，head `6f58b89c`，scope `DownloadsUITests`）= **failure**：15 tests / 2 failures——`
  testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent` 在头部保留+键盘弹出后等结果行（结果被键盘挤出可视区）、
  新用例 `testSearchKeepsHeaderBannerAndActionBarLikeFavorites` 在初始加载中 `search.tap()` 触发模拟器 AX `kAXScrollToVisible` 超时（`kAXErrorCannotComplete`）。
  → 测试-only 修复 `cab98faf`：两条用例改为坐标点搜索框（不等 AX scroll-to-visible）、输入后用既有「点键盘外收键盘」手势收起键盘再断言过滤行/头部保留（产品代码未改，r36 二进制仍由 `6f58b89c` 构建）。日志 `ci/logs-52329198664/`。
- **ui-targeted #65**（run `52339393696`，head `cab98faf`，scope `DownloadsUITests`）= **cancelled**（macOS runner 排队 15 分钟未获取，非代码/测试失败；`ci/ui-targeted-65-*`、`logs-52339393696/`）。
- **ui-targeted #66**（run `52342298929`，head `cab98faf`，scope `DownloadsUITests`）：全类重跑启动后我方取消（改为只重跑受影响 2 方法增量；`ci/ui-targeted-66-*`）。
- **ui-targeted #67**（run `52342436304`，head `cab98faf` test-only，scope = `DownloadsUITests/testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent` + `DownloadsUITests/testSearchKeepsHeaderBannerAndActionBarLikeFavorites`）= **success**：`Executed 2 tests, with 0 failures` + `TEST SUCCEEDED`（`ci/ui-targeted-67-*.json`、`ci/logs-52342436304/`）。#64 的 13 条通过 + #67 的 2 条（仅有的 2 条失败用例测试-only 适配后）= **DownloadsUITests 15/15 在当前产品（6f58b89c）通过**；产品代码未因测试修复改变。
- **ui-targeted #63**（run `52322098722`，head `1637fe5c`，scope `FavoritesUITests`）= **success**：4 tests / 0 failures / TEST SUCCEEDED（含 `testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`；`evidence/v3-M8-19/ci/ui-targeted-63-*`、`ci/logs-52322098722/`）。
- 历史/替代（未写成绿）：verify-fast #64（e9faaa70）success；#65/#66 logic cancelled（macOS runner 未获取，gates/adapters success，非代码）；
  #67（1637fe5c）logic 排队时被新提交的 #68 取代；fast-ipa #35 = r35 候选（1637fe5c，未发布）、#32 = r32 候选（e9faaa70，被 R5 作废）；#34 cancelled；#31/#59 编译失败已由 e9faaa70 修；
  ui-targeted #62（2 方法 2/0，head 6f5a9552）、#61（15/2）、#60（32/1）为测试断言/等待问题修复历史。

## 4 真机（r36 = 2.5.20 (23)，2026-12-28 23:54:28 安装成功）

- 签名安装：`device/install-r36-sign.log`（`qn_sign.py pipeline`：上传 → 全能签签名 → 安装 → `Installation succeed.` → `launched com.jz.musichelper`；签名 IPA `JZ 音乐_2.5.20_20261228235401.ipa` 在 `.tmp_signed_m820_r36/` 未入库）。
- T60 搜索对齐收藏页（截图时间 23:54–23:59，均晚于安装）：
  - `device/r36-01-downloads-expanded.png`（下载页展开：大标题「下载」+「我的下载」头图卡（含向下箭头图标）+ 播放全部/随机/定位 + 搜索框）
  - `device/r36-02-search-focused-expanded.png`（**点搜索框、键盘弹出后：大标题/头图卡（图标）/三个按钮/搜索框全部保留**，与收藏页一致）
  - `device/r36-03-search-typed-a.png`（输入 `a` 时头部仍在）、`device/r36-04b-after-outside-tap.png`（点键盘外收键盘后：列表已按 `a` 过滤（STAY (Explicit)/aLIEz/LIKE THAT…），头部仍在）
  - `device/r36-05-mid-scroll.png`（慢滑 140pt 中间态：标题缩小、卡片收缩中）→ `device/r36-06-search-focused-mid.png`（**中间态点搜索：头部保持、键盘弹出**）
  - `device/r36-07-compact.png`（紧凑摘要条「我的下载 · 680 首 · 45 小时 31 分 · 25 GB」+ 小图标 + 操作行 + 搜索框）→ `device/r36-08-search-focused-compact.png`（**紧凑态点搜索：紧凑头/小图标/按钮行仍在、键盘弹出**）
  - `device/r36-09-restored-top.png`（回顶恢复展开；搜索词 `a` 仍在过滤列表）
  - `device/r36-10-favorites-expanded.png` / `device/r36-11-favorites-search-focused.png`（收藏页对照：搜索时大标题+心形卡+按钮行保留）
  - `device/r36-t60-downloads-search.mp4`（屏幕录制）+ `device/r36-t60-downloads-search-contact.jpg`（387 帧抽 12 帧联系表：搜索聚焦前后头部不消失）；`device/r36-12-before-rec.png`（录制前状态）、`device/r36-13-final-clean.png`（重启清空搜索词后的干净下载页，库 680 首/45h31m/25 GB 完好）。
- 之前 M8-19 的列表头部收缩真机截图仍在 `evidence/v3-M8-19/device/r32-*.png`（r32 = e9faaa70；r36 相对它的产品差异只有收藏页紧凑 AX（1637fe5c）与下载页搜索焦点（6f58b89c））。
- 未拍真机：歌手页、已导入歌单详情、最新单曲（共享同一套 HeaderScrollCollapse 文字块 + Hero + G36 锚点）；未对每页做逐帧量测；T60 搜索点击未做逐帧时延量测（用三态截图 + 录屏 + UI 测试证明头部不再被条件卸载/消失）。

## 5 M8-19 round1 must_fix 修正 / 双裁判

- round1 判决（历史保留）：`evidence/v3-M8-19/judge/verdict-evidence-round1.json`（FAIL 5 项）、`verdict-functional-round1.json`（FAIL 2 项：R5 收藏页 AX、R7 证据缺口）。
- R5 产品修复 `1637fe5c`：`FavoritesScreen` 两态 AX（展开层/紧凑层各按 collapse 暴露唯一 `screen.favorites`）+ G36 锚点 + 1 条红例（R15/T54 共 15 条）+ `FavoritesUITests` 第 4 条；UI #63 4/0；本地 gates 66/66（`evidence/v3-M8-19/local/gates-1637fe5c.log`）。
- round1 文档 must_fix 修正：evidence README 旧稿更新 + §7；删除无支撑的 690 文件/25.50 GiB/残留 0/“同秒”声称（需求 §6、CHANGELOG v2.5.19 条目、KB-0012）；KB 口径统一；plan T54 状态/红例数（15）对齐。详见 `evidence/v3-M8-19/README.md` §7。
- 测试-only `cab98faf`（UI 用例适配 T60 新遮挡关系；产品代码未改）；
- 功能裁判 round2（`verdict-functional-round2.json`，**PASS**，0 must_fix）先于证据裁判完成；其 notes 里提到的旧版证据请求「#65 15/0」文本已在证据裁判复核前改成真实链（#64 13/15 + #65 cancelled + #66 cancelled + #67 2/0；`verdict-evidence-round2-fail1.json` 保留证据裁判首轮 FAIL 5 项与修正）。
- **最终候选（r36）双裁判（round2）均 PASS（0 must_fix）**：
  - 功能裁判：`judge/verdict-functional-round2.json` = **PASS**（R1–R4 与 M8-19 承接 R1–R7 全 PASS；真机三态/录屏逐帧核对头部无卸载；仅记录性 residual）。
  - 证据裁判：`judge/verdict-evidence-round2-fail1.json`（首轮 FAIL 5 项：请求/文档 CI 链残留、HANDOFF/plan 旧句、R7 清理口径、README 最新证据链接）→ 修正；`judge/verdict-evidence-round2-fail2.json`（次轮 FAIL 2 项：manifest R3 的 #63 证据路径应为 EV19 + builder 同步）→ 修正并重建 manifest；`judge/verdict-evidence-round2.json` = **PASS**（0 must_fix；manifest files 133/133 哈希/字节一致，所有 criteria 证据路径存在，CI/IPA/真机/文档/KB/round1 must_fix 全部独立复核）。
  - 判决副本：`evidence/v3-M8-19/judge/verdict-evidence-round2.json`、`verdict-functional-round2.json`。

## 6 KB

- 本轮产品口径变更：更新既有卡 **KB-0034**（追加 T60/M8-20：搜索聚焦不再折叠头图/操作行——推翻 M8-7 #6；根因/修法/G36 锚点/UI 用例）、
  **KB-0035**（追加 T60 注记，旧“搜索聚焦折叠”描述标历史）、**KB-0012**（删去未入库的备份规模/“同一秒”表述）；
  **无新增卡**（沿用既有下载页/导入卡片）。M8-19 产品轮已更新 KB-0035/KB-0012。
- 交付/仓库展示/发布收尾阶段 KB 判定：**未新增**（纯文档/发布整理，复用既有卡）。
- `python tools/dev/kb.py check` = 35 张通过（`local/kb-check.log`）。

## 7 交付（已完成）

- **GitHub main**：最终 docs/evidence 提交 `6d0679ac66eaf1199d2cf3ed8dd4f5915a3b0f93`（fast-forward `f0c4fb49 → 6d0679ac`）已 push `origin/main` 与 `fix/m811`；仓库展示（README/ARCHITECTURE/QUICKSTART/RELEASE/FAQ/docs README/docs/images/v3）已上线。终态提交（回填 delivery 记录/README/HANDOFF）紧随其后，仅 docs/evidence。
- **GitHub Release**：`v2.5.20`（release id `501263904`，tag 指向 `6d0679ac`）已创建：https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.20
  唯一资产 `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`，**6,960,575 B**，sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`（`delivery/github-release.json` 记录；脚本断言 assets == [IPA]）。
- **仓库 About**：description 已更新为 `JZ 音乐助手 · iOS 重构版（v3）…`；topics 见 `delivery/github-release.json` / 终核结果。
- **飞书群**：已发送最终包（title「JZ 音乐 2.5.20 (23) r36 最终包」）→ message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，`lark_fetch_verified=True`（`delivery/lark-send.json`、`lark-send.txt`、`lark-fetch-after-send.txt`）。
- **最终数字**：r36 IPA 6,960,575 B / sha256 `7daea03b…`，Release 仅 1 个资产；Android / Windows 不发布；r32/r35 未发群/未 Release。
- 终态 manifest（含 judge verdicts + delivery 记录 + 文件指纹）在 `evidence/v3-M8-20/manifest.json`（本提交重建）。

## 8 未验 / 风险

1. T60 搜索点击未做逐帧时延量测；证明为三态真机截图 + 录屏（387 帧）+ UI #64（13/15 通过）+ #67（2 条适配后 2/0，合计 15/15）+ 源码删除条件卸载（结构原因消除）。
2. 搜索聚焦时头部保留是老板新口径（与收藏页一致）；键盘弹起后结果区更小，列表延伸到键盘下方，不再为键盘隐藏头部/图标。
3. r36 未重拍 M8-19 全部列表缩放的 r32 截图（同一产品代码；仅收藏页 AX 与下载页搜索焦点后续改动，见 git diff）。
4. 歌手页 / 已导入歌单详情 / 最新单曲未拍真机；每页未逐帧量测；iOS 17 无 `onScrollGeometryChange` 保持展开（不崩溃）。
5. 导入 asCopy:true 大文件等待仍在（老板选 B）；asCopy:false 外部/内部都不回调（r33 diag 真机）；未改导入入口/选择器。
6. UI 未全量：DownloadsUITests 按受影响增量验证（#64 于产品 head 6f58b89c 13/15 通过 + 2 条失败；测试-only cab98faf 只改这 2 条 → #67 2/0，合计 15/15）；FavoritesUITests #63 4/0（1637fe5c；FavoritesScreen 之后未改）；Discover #62 2 方法 2/0（6f5a9552）；既有其他类复用历史。
7. 外部测试文件清理输出 / `Download_backup` 删除前规模未留档（不引用未证数字）；库 680 首完好。
8. r32/r35 未发群、未 Release；最终只发 r36（v2.5.20）。
9. 版本号说明：一次性 diag 分支 r33（`5f535d15`，仅改 `DocumentPickerLive` 的 asCopy:false，用于 T55 真机验证，不合并/未发布/未装回最终）当时也标 2.5.20 (23)；最终 r36 同为 2.5.20 (23) 但为不同二进制（6,960,575 B，sha256 `7daea03b…`；r33 diag 6,958,794 B）。Release/发群只发 r36，r33 diag 仅作验证历史。
