# HANDOFF · v3-M8-11 / 2.5.8 (11) r13（2026-12-26 凌晨，交付收尾中：manifest 首轮复核 FAIL 4 项 → 已修待复核）

## 0 一句话状态
本轮目标：修复 2.5.7 (10) 最新包 8 项反馈 + 两条追加口径（22:05 自动跟随歌词无白底；22:15 List 行亮带要像收藏一样 52%→100% 铺宽）+ 老板 23:31 立的「知识库本体」及跨会话导入 + 两轮 UI 失败修复（T10 r11 单歌手弹层竞态 → `5c796aec`；T11 r12 `testEditModeMultiDeleteNeedsConfirm` 慢 runner 测试时序 → 测试-only `2963792b`）+ 交付收尾（T12：manifest + 裁判复核 manifest）。
完成度：**T1–T11 全部完成并验证；独立裁判实质审查 PASS（2026-12-26T03:43:00+08:00，0 MUST_FIX；首轮 FAIL 5 项证据/文档 → 修复；复核 FAIL 2 项（KB-0022 漏改、终态文档）→ 修复 → PASS）；最终包 r13 已发群（03:37，早于 PASS；包已独立核实正确，无需撤回）**。
**T12 进行中**：C1 `ff5e88f1`（docs/evidence）→ C2 `9f370cfb`（manifest + HANDOFF）已推送；**manifest 首轮独立复核 FAIL（2026-12-26T03:51:00+08:00，4 项 MUST_FIX：manifest 3 处事实/引用错误 MF-M1/M2/M3 + HANDOFF 提前写终态 MF-M4）→ 已修生成器并重生成、HANDOFF 改为进行中，待复核**。**在 manifest 复核 PASS 前，不写「T12 完成/无未完成项」**；最终状态以 `judge/verdict.json` 最新 notes 为准。

## 1 本轮目标与非目标
- 要做什么：T1–T8 反馈 + 2 条追加 + T9 知识库本体（仓库真源 + 跨会话导入 + G37）+ T10 r11 UI 失败结构修复（KB-0022）+ T11 r12 UI 失败测试稳定性修复（测试-only）+ T12 manifest/裁判复核收尾。
- 明确不做：不改旧线 `ios/`（只读对照）；不动搜索/取流/身份/播放队列/下载状态机内核、下载存储与用户数据、证书/签名、DSH 配置；`2963792b` 之后产品树不再改（只允许 tools 基线 `41ebe6cd` 与 docs/evidence）。

## 2 任务台账（逐项，不得省略）
- [完成] T1 点击扩散反馈仅歌曲行、所有歌曲列表统一 — `JZTapFlashBand` 按真实时间自驱动（`TapFlashTimeline` + `.task(id: trigger)`）；`JZRowShell(.diffuse)` 仅 `SongRow`；按钮/卡片/非歌曲行恢复缩放压暗；G36 禁 `withAnimation`/`flashProgress`/`flashAlpha`。验证：G36 闸+考试；Core 1723/0；最终 UI Favorites/Downloads/Discover；r12 真机收藏（ScrollView）与下载（List）30fps 逐帧中心先暗、边缘后暗（`evidence/v3-M8-11/device/final-r12/analysis/r12_fav_row_band.txt`、`r12_dl_row_band.txt`）；r11 真机 B 站榜 List 同款、发现页榜单行无亮带、picker 行普通按压。KB-0001/0006。
- [完成] T2 下载歌手筛选性能与样式重做 — 预建索引（`DownloadQueries`）；`DownloadArtistPickerSheet` `.large` + 视觉重做 + 段头收口 + 普通按压；短拉丁 <4 不子序列。验证：Core + G36（R11）+ 最终 UI Downloads（11 条）+ r11 真机 picker/jay/zhoujielun/周杰伦 77 首。KB-0004/0005。
- [完成] T3 下载/最近播放等歌曲列表补定位 — `DownloadsScreen` toolbar 定位（筛选挡住当前曲先清筛选）+ `RecentPlaysScreen` 定位（同一 `JZListLocator`/`.jzLocatedFlash`）。验证：G36 + 最终 UI `testLocateButtonIsAvailableAndFindsCurrentDownload` + r11 真机 53/65/66。
- [完成] T4 歌手大全搜索错误结果与粉丝数修复 — `ArtistSearchRules` 预归一化 + 短拉丁不子序列；`DiscoverArtistSearchRank` 只留最佳分一组、无匹配返回空；搜索卡副标题=别名/曲数/歌手。验证：Core + G36 + 最终 UI `testArtistDirectoryFuzzySearchByAlias` + r11 真机 59/63。KB-0004。
- [完成] T5 播放页歌手弹层改旧版完整歌手页样式（含 T10） — 单歌手 `PlayerArtistResolver.resolve` 静默解析 → 直接弹 `PlayerArtistDetailSheet`（复用 `ArtistDetailScreen`）；多歌手旧式暗色选择卡；未收录回退搜索；`isResolvingArtist` 防重入；`player.artist.sheet` 挂普通容器。验证：G36 R4 收紧 + 2 红例；最终 UI SystemSurface 3 条全绿；r12/r13 真机单/多歌手（选华晨宇→歌曲列表服务端暂时无响应，既有失败态）。KB-0022。
- [完成] T6 歌词手动滑动固定居中白底（含自动无白底追加） — 删 `LyricLineRow` 行内白底；`LyricsHighlightPolicy.showsCenterPlate(manual:)` 单源；仅手动时中央固定白底。验证：Core + G36 R7 + 最终 UI Player 5 条 + r11 真机 45–48 + `analysis/lyrics_plate.txt`。KB-0002。
- [完成] T7 键盘显示时键盘外任意触摸即收起 — 被动 `JZTouchOutsideDismissRecognizer`（`touchesBegan` resign、不吞触摸、输入框/键盘排除）。验证：G36 R5 + 最终 UI SearchFocus 5 条 + r11 真机 54–57；已知边界 KB-0003。
- [完成] T8 发现页标题与侧栏按钮重新排版 — `DiscoverScreen` 侧栏按钮独占一行 + 标题块（发现 / DISCOVER）。验证：G36 + 最终 UI Discover 13 条 + r13/r12 真机启动截图 + r11 40。
- [完成] T9 知识库本体 + 跨会话导入 — `docs/knowledge/`（README、index 22 条、template、KB-0001..KB-0022）、`tools/dev/kb.py` + `kb_lib.py`（唯一校验）、G37 闸 + 考试（33 闸 + 33 考）、`AGENTS.md` §0-C、`HANDOFF-TEMPLATE` §5b、skill 顶部 0-C；提交 `bd97e02c`。验证：`kb.py check` 22 张；本地全闸 33+33 66/66；CI verify-fast #31/#33/#34 gates 33+33。
- [完成] T10 UI run 51798604949 唯一失败项修复（`5c796aec`） — 单歌手静默解析直接弹详情；解析收口 `PlayerArtistResolver.resolve`；标识挪 ZStack；G36 R4 收紧 + 红例；新增 UI `testMultiArtistChooserPicksFoundArtistAndOpensDetail`。验证：UI run `51810139959` SystemSurface 3 条通过；r12/r13 真机通过；KB-0022。
- [完成] T11 UI run 51810139959 唯一失败项修复（测试-only `2963792b`） — `testEditModeMultiDeleteNeedsConfirm` 逐行 reveal+tap + 核对已选 2 首 + `revealRow` 目标可点时不回顶；仅 `ios-v3/UITests/DownloadsUITests.swift`；app 二进制 = r12（`39acc759…`）；最终 UI run `51822434810` 45/0；KB-0015 追加。
- [进行中] T12 交付收尾（manifest 提交/推送 + 独立裁判只读复核 manifest + 终态核对） — C2 `9f370cfb` 已提交并推送；manifest 首轮复核 FAIL 4 项：MF-M1 `ci.ui_history[0].run_number` 31→30（r11 实际为 30，生成器改为读 run JSON）、MF-M2 criteria 引用不存在的 `ui-targeted-2963792b-artifact-v3-ui-targeted-log/v3-uitest.log`（改为权威日志 `ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`）、MF-M3 `ci-verify-fast-docs-g37` 基线表述 1723→当时基线 1717（执行 1723 条）、MF-M4 HANDOFF 提前写终态（本文件改为进行中）。M1–M3 已修生成器并按 `ff5e88f1...` 重生成（待随本文件提交，`docs_evidence_commit` 待更新为本次 docs 修复提交）；**待复核 PASS** 后：更新 README §9 / plan 末行 / 本 HANDOFF 为终态（写明 PASS 时间与真实顺序）→ 再重生成 manifest → 提交 manifest + judge 两文件 → push → T12 标完成。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
**唯一未完成：T12 manifest 复核。**
1. 当前工作区已修：生成器 `.tmp_v2511/gen_manifest_m811_v2.py`（MF-M1/M2/M3）与 `docs/dev/HANDOFF.md`（MF-M4，进行中）；`evidence/v3-M8-11/judge/{verdict.json,judge-m8-11.md}` 已由独立裁判更新为 manifest 复核首轮 FAIL（2026-12-26T03:51 +08:00，4 项 MUST_FIX；judge-m8-11.md 末尾 §7 manifest 复核）。
2. 下一步：提交本次 docs 修复（HANDOFF）→ 用 `python .tmp_v2511/gen_manifest_m811_v2.py <本次 docs 修复 commit>` 重生成 manifest（把 docs_evidence_commit 指向它；manifest 内 judge 字段此时仍会记录 FAIL，属如实）→ 提交 manifest + judge 两文件 → push → 请独立裁判（子 Agent `judge-m811-manifest` 若仍可达，否则另起只读子 Agent）复核 manifest。
3. 复核 PASS 后：更新 README §9 / `docs/dev/v3-M8-11-plan.md` 末行 / 本 HANDOFF 终态（写 PASS 时间与真实顺序：r13 发群 03:37 → 裁判实质 PASS 03:43 → C1 docs/evidence → C2 manifest → 首轮 manifest 复核 FAIL（3 项 manifest 错误 + HANDOFF 终态）→ 修复 → manifest 复核 PASS → 最终 docs/manifest 提交）→ 用最终 docs 修复 commit 重生成 manifest → 提交 manifest + judge 两文件 → push → 请裁判确认最终 manifest 仅允许字段变化 → T12 done、台账/卡片/note 更新、goal complete。
4. 产品树冻结 `2963792b`（`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 必须保持为空）；遗留风险见 §6 与 `evidence/v3-M8-11/README.md` §6。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；产品基线 `32ca5b53`；提交链：`85f76164`（r8 历史）→ `e0083f58` → `dd0d5046` → `717d7b1e`（r11 历史）→ `5c796aec`（应用代码最终）→ `2963792b`（测试-only T11，r13 产品树最终）→ `bd97e02c`（知识库/G37，docs/tools）→ `41ebe6cd`（tools-only 基线 bump 1717→1723）→ `ff5e88f1`（C1：docs/evidence 收尾）→ `9f370cfb`（C2：manifest + HANDOFF，已推送）→ 本次 docs 修复提交（C3，HANDOFF 复核中状态）→ 待 manifest 重生成提交（C4）。
- 产品树：`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空（C3 只改 HANDOFF）；工作树历史未跟踪项不属于本轮，勿 `git add -A`。
- 版本 `2.5.8 (11)`（`ios-v3/App/Version.xcconfig` LF）；最终包 `evidence/v3-M8-11/ipa/out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`（6,819,235 B，sha256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`，audit 16/16；主二进制 `39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`，22,746,536 B = r12；r12 包 `JZ-Music-v2.5.8-5c796ae-r12-ios-unsigned.ipa` 保留为历史）。
- 手机：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；已装 2.5.8 (11) r13（bundle path `E970411A…`）；数据三次一致（2712 files / 54,518,880,827 B；Music 680 / Cover 680 / Lyrics 662 / backup 690 / records 680）；全能签 base `http://192.168.2.246:8080`。

## 5 已验证据 / 判据
- 本地：`evidence/v3-M8-11/local/local-gates-final.log` = 33 闸 + 33 考 66/66（334.9s）；`local/kb-check.log` = 22 张卡；`local/g36-check.log`；`local/core-tests.log` = 1723/0（Core 此后未改）。
- CI verify-fast：#33 / `51823086164`（`2963792b`）success（当时基线 1717、执行 1723 条）；#34 / `51836906660`（`41ebe6cd`，**基线 1723**）success；#31 / `51810880156`（`bd97e02c`）success（当时基线 1717、执行 1723 条）；#30 / `51810133627`（`5c796aec`）success；#32 / `51822426677`（`2963792b`）logic Heartbeat 抖动失败（历史，Core 未改）。
- CI UI targeted：#32 / `51822434810`（`2963792b`，6 类 45 条）= **45 tests / 0 failures / `TEST SUCCEEDED`**（权威日志 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`；成功 run 无 artifact）；历史 `51798604949`（r11，run_number 30，44/1）、`51810139959`（r12，run_number 31，44/45）。
- CI IPA：#13 / `51822430889`（`2963792b`）success，artifact `17863506544`；#12 / `51810136811`（`5c796aec`）success，artifact `17857623360`（r12 历史）。
- 真机：`device/final-r13/README.md`（r13）；`device/final-r12/README.md`（同二进制：T5 单/多歌手、T1 逐帧、T8）；`device/final/README.md`（r11 历史）；`device/prefix-85f7616/README.md`（r8 历史）；`repro/`（2.5.7 (10) 复现）。
- 独立裁判：`judge/judge-m8-11.md`、`judge/verdict.json`：实质审查最终 **PASS（2026-12-26T03:43:00+08:00，0 MUST_FIX）**；首轮 FAIL 5 项、复核 FAIL 2 项均为证据/文档，已闭合。**manifest 复核首轮 FAIL（2026-12-26T03:51:00+08:00，4 项 MUST_FIX：MF-M1/M2/M3 manifest 事实/引用、MF-M4 HANDOFF 终态）→ 修复中，复核结论以 verdict.json 最新 notes 为准**。
- 发群：r13 已发 IPA 交付群（文件 `om_x100b7dd82ea1dca0b244f424b9ef1cc`、说明卡 `om_x100b7dd82ebff4a4b023e1b417e5e14`；回读 6,819,235 B sha256 `fb7cce37…`；见 README §9）。

## 5b 本轮 KB（知识库本体）
- 开工前已查：`python tools/dev/kb.py search 亮带 List`、`kb.py search 弹层` 等。
- 本轮新增/更新：KB-0001（List 亮带只闪 + 时间线自驱动）、KB-0002（歌词白底口径）、KB-0003（键盘外收键盘 + 已知边界）、KB-0004（歌手搜索口径）、KB-0005（下载筛选索引）、KB-0006（真机逐帧取证法）、KB-0007（知识库迭代流程）、KB-0022（透明解析弹层转场竞态 + 单歌手静默解析）、KB-0015 追加（T11 慢 runner 编辑多选用例时序）；跨会话导入 KB-0008～KB-0021。`index.json` 22 条、`paths/` 22 张卡、README+模板齐；`kb.py`/`kb_lib.py` 唯一校验；G37 闸/考试（33 闸）；`AGENTS.md` §0-C；`HANDOFF-TEMPLATE` §5b；skill 0-C。
- 校验：`kb.py check` 22 张通过；G37 在 CI verify-fast #31/#33/#34 gates 33+33 通过；DSH 笔记 N-c60acb2d（KB-0022）等。
- 收尾轮（T12，manifest/裁判复核）：**KB 无新增（原因：纯交付文档/索引收尾，无新根因/口径变更/新验证方法；manifest 字段错误由独立裁判复核兜底，不新增路径卡）**。
- 旧卡被推翻：无。

## 6 允许改 / 未动文件 / 风险
- 允许改（本轮实际）：应用代码提交 `5c796aec`：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/{PlayerArtistSheet,PlayerScreen}.swift`、`ios-v3/UITests/SystemSurfaceUITests.swift`、`tools/gates/g36_m8_10_contracts.py` + `_test.py`；测试-only `2963792b`：`ios-v3/UITests/DownloadsUITests.swift`；基线 bump `41ebe6cd`：`tools/dev/test_baseline.txt`；知识库/工具 `bd97e02c`：`docs/knowledge/**`、`tools/dev/kb*.py`、`tools/gates/g37*`、`run_all.py`、`gates/README.md`、`AGENTS.md`、`HANDOFF-TEMPLATE.md`、`v3-M8-11-plan.md`；收尾 `ff5e88f1`：`CHANGELOG.md`、`docs/requirements/FR-TRACE.md`、`docs/dev/HANDOFF.md`、`docs/dev/v3-M8-11-plan.md`、`docs/knowledge/index.json` + `KB-0015` + `KB-0022`、`evidence/v3-M8-11/**`；C2 `9f370cfb`：`evidence/v3-M8-11/manifest.json`、`docs/dev/HANDOFF.md`；C3/后续收尾：`docs/dev/HANDOFF.md`、`docs/dev/v3-M8-11-plan.md`、`evidence/v3-M8-11/README.md`、`evidence/v3-M8-11/manifest.json`、`evidence/v3-M8-11/judge/`。**产品树冻结在 `2963792b`，不再改 `ios-v3/`/`ios/`。**
- 未动：旧线 `ios/`、搜索/取流/身份/播放队列/下载状态机内核、用户数据、证书/签名、DSH 配置。
- 风险与未知：见 §3 与 README §6；特别注意：① r8/r11/r12/r13 同版本号 2.5.8 (11) 但二进制不同（r13=r12），最终以 r13 为准；② 两轮 UI 失败与 verify-fast #32 Heartbeat 抖动必须保留为历史；③ 华晨宇页服务端暂时无响应（既有失败态）；④ 若以后加单歌手加载态不要加第二个弹层（KB-0022 / G36 R4）；⑤ 不要 `git add -A`；⑥ `evidence/v3-M8-11/ipa/` 与 `ci/*.zip` 不入库；⑦ manifest 生成器在 `.tmp_v2511/gen_manifest_m811_v2.py`，需传 docs_evidence_commit 参数；⑧ **HANDOFF/README/plan/test_baseline 等被 manifest 的 docs 哈希覆盖 → 每次改它们都必须重生成 manifest 并提交**；⑨ `evidence/v3-M8-11/README.md` / `judge/judge-request.md` 等含 LF 约定，新增编辑请保持 LF（CHANGELOG/FR-TRACE/plan/HANDOFF 在 HEAD 为 LF；`docs/knowledge/index.json` 与 `ios-v3/UITests/*.swift` 在 HEAD 为 CRLF，勿整文件改行尾）。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读 `evidence/v3-M8-11/judge/verdict.json` 最新 notes 与本文 §3：T12 未完成（manifest 首轮复核 FAIL 4 项，已修待复核）。先按 §3 顺序：提交 C3（HANDOFF 进行中）→ 重生成 manifest（docs_evidence_commit=C3）→ 提交 manifest + judge → push → 请独立裁判复核 manifest。
2. 复核 PASS 后写终态 docs（README §9 / plan 末行 / HANDOFF）→ 再次重生成 manifest → 提交 manifest + judge → push；确认 `git status --porcelain` 无 tracked 改动、`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空。
3. 收尾：`handoff_tasks` T12 标 done（note 写验证+证据）、`handoff_library` card/note 更新、本会话 goal 置 complete。不要改冻结的 `2963792b` 产品树，不要把 r8/r11/r12 当最终交付。

## 8 旧会话 goal 状态
- 上一会话 goal 已 paused（交接前暂停）；本承接会话 goal `goal-8f42e07a-e504-4399-8e03-40ee390d9e62`：**active（T12 收尾中）**；T12 完成后再置 complete。同一任务只一个活跃会话。
