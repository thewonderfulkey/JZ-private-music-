# v3-M8-11 独立裁判报告（首轮 → 复核轮 → 最终复核）

> **最终复核结论（2026-12-26 03:43 +08:00，HEAD `41ebe6cd`）：PASS** —— 第 2 轮 2 项 MUST_FIX（`docs/knowledge/paths/KB-0022-swiftui-sheet-dismiss-present-race.md:12` 旧“重试”文案；plan/HANDOFF/judge-request 终态与交付时序）已独立复核闭合；首轮 MF-2/MF-3/MF-4/MF-5 保持闭合；产品、CI、最终包、audit、二进制身份与真机验证链独立核实通过。**PASS 后收尾条件**（回填 `{{JUDGE_*}}` 占位符、提交 docs/evidence、生成并复核 manifest）见 §6；截至本结论这些尚未完成、`manifest.json` 尚不存在，最终 manifest 以我随后复核为准。

> 历史：首轮 03:29 FAIL（5 项，§1）→ 复核轮 03:42 FAIL（2 项，§5）→ 最终复核 03:43 PASS（§6）。
> 审查者：independent-subagent（未参与实现），只读。快照：分支 `fix/m811`，HEAD `41ebe6cdd0131ea4702de08ec373b1380d5d91a7`（tools-only 基线 bump），工作树含未提交 docs/evidence；产品树相对 `2963792b` 零差异。
> 方法：独立读 git show/diff、源码、保存的 CI run/jobs/日志、IPA 字节/哈希、audit、KB 卡、README/CHANGELOG/FR-TRACE/plan/HANDOFF；独立运行只读检查（见 §4、§5、§6）。未操作手机、未联网抓取新 CI、未改任何源码/测试/证据。

## 0 结论（首轮，历史；最终结论见顶部与 §6）

**FAIL** —— 产品/自动验证/最终包/真机验证链本身已独立核实成立（最终 UI `51822434810` 45/0/`TEST SUCCEEDED`；verify-fast #33 gates 33+33/logic 1723/0/adapters 14/0；IPA #13 r13 audit 16/16、主二进制 `39acc759…`=r12；r13 真机安装与 T5 更多→查看歌手复验成立），但证据/文档存在 5 项 MUST_FIX（r11 失败历史多写“重试”、UI 计数写错、KB-0022 引用的 r11 真机截图不在证据包、基线 1723/CI #33 口径不实、旧候选 r11 仍被标为“最终”），按 judge-request §6 不得给 PASS。闭合这些证据/文档项后，产品结论不变，可复核转 PASS。

**独立核实的关键事实（产品层通过）**

- 最终 head `2963792b` 只改 `ios-v3/UITests/DownloadsUITests.swift`（15+/4−）；`git diff 5c796aec..2963792b -- ios-v3 ios/` 仅该文件；`5c796aec` 为应用代码最终。
- verify-fast #33（run `51823086164`，head `2963792b`）：gates 33 闸+33 考（G37 PASS）、logic Executed 1723/0、adapters 14/0；#31（head `bd97e02c`）同样 33+33/1723/0/14/0。
- 最终 UI #32（run `51822434810`，head `2963792b`，6 类）：`Executed 45 tests, with 0 failures`、`** TEST SUCCEEDED **`、min_tests=45；`testEditModeMultiDeleteNeedsConfirm` 与 SystemSurface 3 条歌手用例均 passed。
- 最终包 r13：`6,819,235` B，SHA-256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`；CI/local audit 均 16/16；主二进制 `39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`（22,746,536 B）= r12，≠ r11 `a3dc5efa…`、r8 `9fa4d97e…`、M8-10 r7 `d68c3b52…`。
- r13 真机：`Installation succeed`、版本 `2.5.8 (11)`、签名身份一致、装前/装后/测试后数据三次一致（2712 files / 54,518,880,827 B）；`r13-04-more-artist-detail.png` 实为 G.E.M.邓紫棋 961 首·75 张专辑完整歌手页。
- 知识库本体 22 张卡、`kb.py check` 通过、G37 在 CI #31/#33 真跑；AGENTS §0-C / HANDOFF-TEMPLATE §5b / skill 0-C 均在。

## 1 MUST_FIX

### MF-1（证据篡改/自相矛盾）r11 UI 失败写了不存在的“重试同样失败”

- **证据位置**：`evidence/v3-M8-11/README.md:33`、`evidence/v3-M8-11/judge/judge-request.md:13`、`docs/knowledge/paths/KB-0022-swiftui-sheet-dismiss-present-race.md:12`（同卡 :17 却写“重试只在环境失败时触发，这次是断言失败”）。
- **事实**：r11 日志 `evidence/v3-M8-11/ci/ui-targeted-final-logs/0_ui-targeted（受影响子集）.txt` 只有一次启动/一次失败：`testOpenArtistOpensArtistSongSheet` started 15:36:00 → failed 15:37:16（76.148s），`▸ 第 1 次结果：test_failed（xcodebuild exit=65）`；没有第二次运行。`tools/dev/run_ui_tests.sh` 明确只在 `env_failed` 时自动重试，断言失败不重试（脚本 L11、L120–147）。KB-0022 同卡 :17 也自述“这次是断言失败”。因此“重试同样失败（两次各 76.148s）”没有日志支持。
- **为什么必须**：judge-request §5.1 要求两轮 UI 失败“如实保留”；§5.4 文档一致性；KB 是长期真源，错误细节会误导后续对复现/重试策略的判断（且 KB 卡内部自相矛盾）。
- **最小闭合方式**：三处改为唯一事实——`run 51798604949：44 tests / 1 failure，断言失败于 SystemSurfaceUITests.swift:170（76.148s），按 run_ui_tests.sh 口径断言失败不会重试、日志仅一次运行`；保留 44/1 结论；改完重跑 `python tools/dev/kb.py check`。

### MF-2（计数错误）r12 “Downloads 其余 11 条通过”、最终 “DownloadsUITests 12 条”

- **证据位置**：`evidence/v3-M8-11/README.md:36`、`evidence/v3-M8-11/README.md:55`、`docs/dev/v3-M8-11-plan.md:66`、`docs/dev/HANDOFF.md:18`、`evidence/v3-M8-11/judge/judge-request.md:51`。
- **事实**：`DownloadsUITests.swift` 共 11 个 `func test`（本轮 `python tools/dev/ui_plan.py --count DownloadsUITests` = 11）；r12 日志 `Executed 11 tests, with 1 failure`（因此其余是 10 条通过，不是 11；总和 13+11+3+5+5+8=45，44 passed = 13+10+3+5+5+8）；最终 UI 日志 `Executed 11 tests, with 0 failures`，不是 12 条。
- **为什么必须**：judge-request §5.3 要求数字与证据一致；README 是证据包主文件，这类“11/12/10”混写直接削弱可审计性。
- **最小闭合方式**：README:36 / plan:66 / HANDOFF:18 / judge-request:51 的“Downloads 其余 11 条”改为“Downloads 其余 10 条”；README:55 的“DownloadsUITests 12 条”改为“DownloadsUITests 11 条”；最终 HANDOFF/摘要同口径。

### MF-3（证据文件缺失）KB-0022 / index / plan 引用的 r11 真机截图不在证据包

- **证据位置**：`docs/knowledge/paths/KB-0022-swiftui-sheet-dismiss-present-race.md:8,13,19`、`docs/knowledge/index.json:877`、`docs/dev/v3-M8-11-plan.md:64` 引用 `evidence/v3-M8-11/device/final/t5-more-artist2.png`。
- **事实**：该文件在证据包中不存在（`Test-Path` = False）；只存在于工作区 `.tmp_v2511/t5-more-artist2.png`（576,764 B，我实看图：陈壹千 88 首·53 张专辑完整歌手页，时间 23:47）。它是 T10 诊断“r11 真机同路径正常、仅模拟器演示数据失败”所引用的 r11 真机同路径证据。KB 卡与 index 链接当前是死链。
- **为什么必须**：KB 是仓库唯一真源、judge-request §5.6 要求知识库可查可核；证据包内死链会让 T10 根因失去真机侧支撑，也违反“证据路径必须存在”。
- **最小闭合方式**：把 `.tmp_v2511/t5-more-artist2.png` 复制为 `evidence/v3-M8-11/device/final/t5-more-artist2.png`（不要改图）；plan:64 改引证据路径；KB/index 链接保持指向该证据文件；核对 `python tools/dev/kb.py check` 与所有 `evidence:` 链接存在。

### MF-4（门禁口径不实）CI #33 并不是按 1723 基线跑的；1723 bump 只在未提交工作区

- **证据位置**：`evidence/v3-M8-11/judge/judge-request.md:109`（“测试基线 1717→1723 的 bump 在文档提交里；CI #33 已按 1723 通过”）、`evidence/v3-M8-11/judge/judge-request.md:116`（“基线 1723 与逻辑一致”）、`evidence/v3-M8-11/README.md:88`（“基线 `tools/dev/test_baseline.txt` = 1723”）。
- **事实**：`git show HEAD:tools/dev/test_baseline.txt`（HEAD=`2963792b`）第 79 行是 `min_tests=1717`；1723 只在工作区文件第 82 行（未提交、未进任何 commit）。保存的 CI 日志：verify-fast #33 `执行 1723 条测试（基线 1717），0 失败`；#31、#30 同样是“基线 1717”。bump 若在最终 docs 提交里，则该 commit 没有任何 CI 运行记录。
- **为什么必须**：judge-request §5.3 明确要“基线 1723 与逻辑一致”；把未经 CI 的基线变更说成“#33 已按 1723 通过”，属于对门禁事实的虚假陈述；最终 manifest/README 若沿用会在交付证据里留下不实门禁结论。
- **最小闭合方式**（二选一）：
  1) 推荐：把 `tools/dev/test_baseline.txt` 的 1723 放进最终 docs/evidence 提交后，对最终 head 再跑一次 verify-fast，记录新 run（gates 33+33、logic 1723/0 且日志基线 1723、adapters 14/0），再填 README/manifest；或
  2) 若不再跑 CI：把 judge-request:109、README:88、manifest/摘要统一改成“CI #33 执行 1723 条，当时基线 1717；基线 1723 在最终 docs 提交中更新，未单独 CI 验证”，并提交该 bump（或回退 bump）。不得再写“CI #33 已按 1723 通过”。

### MF-5（历史分界错误）旧候选 r11 仍被标成“最终”，r11 证据目录无历史说明

- **证据位置**：`evidence/v3-M8-11/device/prefix-85f7616/README.md:4`（“**最终交付包是 `717d7b1e` / r11（见 `../final/`）**”）；`evidence/v3-M8-11/device/final/` 无 README 识别其为 r11 历史；`docs/dev/v3-M8-11-plan.md:61`（“最终产品 `717d7b1e`”）；`docs/requirements/FR-TRACE.md:849`（“final `5c796aec`”）。
- **事实**：r11（`717d7b1e`）UI 44/1 失败后被 `5c796aec`（T10）取代，r12（`5c796aec`）UI 44/45 后再由 `2963792b` 重出 r13；最终 head 是 `2963792b`，应用代码最终是 `5c796aec`。r8 README 的“最终交付包是 r11”与主 README、r13 README、judge-request §0 都矛盾；“device/final/”这一目录名自身也容易被当成最终包证据。
- **为什么必须**：judge-request §5.4 明确要求“r8/r11/r12/r13 历史分界写清”；§6 禁止“旧包被冒充为最终”；M8-10 的先例也把旧候选来源文件未清/未标历史列为 MUST_FIX。
- **最小闭合方式**：① `device/prefix-85f7616/README.md:4` 改为“r11 曾是当时候选，后被 T10（`5c796aec`）+ r12/r13 取代；最终为 `2963792b`/r13”；② 新增 `evidence/v3-M8-11/device/final/README.md`（或同目录 HISTORICAL 说明），明确：这是 r11（`717d7b1e`）历史真机证据、未交付、UI run `51798604949` 44/1；最终包证据看 `../final-r13/` 与 `../final-r12/`（同二进制）；③ plan:61 的“最终产品 `717d7b1e`”补“（后因 UI 44/1 作废/被取代）”；④ FR-TRACE:849 改为“应用代码最终 `5c796aec` / 最终 head `2963792b`”。

### 非 MUST_FIX 建议

1. **G36 R4 红例名实不完全对应**：红例“R4 单歌手又走透明解析弹层”实际是删掉 `PlayerScreen` 的 `PlayerArtistResolver.resolve`，并未约束“单歌手仍然走 `PlayerArtistPrompt`/透明 sheet”。建议加一条 `need`/`forbid` 钉住单歌手分支（例如 `fallback.count > 1` 守卫与 `artistPrompt` 的先后、或禁止单歌手路径出现 `.presentationBackground(.clear)`），否则未来“保留多歌手 resolver、给单歌手再套透明弹层”能绕过。
2. **单歌手解析 Task 的取消**：`PlayerScreen.openArtist` 里 `Task { ... }` 未绑定视图生命周期，玩家在解析途中下滑关闭播放页时不会自动取消；虽 `fullScreenCover` 销毁后状态通常无害，建议用 `.task(id:)`/显式 cancel 或在 UI 测试补“解析中关闭不回弹详情 sheet”。
3. **华晨宇失败定性**：README 写“酷我接口/网络对特定歌手的暂时失败”是合理推断，但未抓包/未记录歌手 id，建议标“inferred（推断）”；这符合本项目 evidence 的 observed/derived/inferred 口径。
4. **`ci/` 根目录旧日志**：`ci/ipa-build.log`、`ci/ipa-gate.log`、`ci/ipa-audit-ci.log` 时间戳为 14:19–14:27（r11 IPA #11），不是 r13；建议改名/加 `historical-r11` 前缀或在 manifest 注释，避免与 `ipa-2963792b--*.txt` 混读。
5. **judge-request:66 重复日志引用**：`（日志 ...；plan 6 类 min_tests 45）。**（日志 ...）。` 重复了一遍同一路径，历史文件可清理。
6. **T1 未验列表数**：README:96 / judge-request:81 写“T1 其余 10 个歌曲列表”，但 §3 列出的歌曲列表共 10 个（收藏/下载/最近播放/最新单曲/酷我榜/网易热歌/B站榜/歌手歌曲/歌单详情/搜索），其中收藏/下载/B站榜已有真机；建议改成可对账的枚举（“其余 N 个：…”）以免数不清。
7. **README T 表括号层叠**：T1/T2/T5/T11 行有“通过（通过（…））”式嵌套，建议顺手清理。

### verdict 后收尾（非本轮 MUST_FIX，但最终交付/最终 manifest 复核必须闭合）

- **C-1 占位符**：`evidence/v3-M8-11/README.md:3,108`（`{{JUDGE_LINE}}`）、`CHANGELOG.md:9`（`{{JUDGE_STATE}}`）、`docs/requirements/FR-TRACE.md:870`（`{{JUDGE_STATE}}`）必须回填为本次最终 verdict/结论，交付前全仓 `{{...}}` 清零（HANDOFF 里的占位符说明文字可一并清理）。
- **C-2 HANDOFF/plan 终态**：`docs/dev/HANDOFF.md` 仍写“UI targeted #32 仍 in_progress（01:48）”“独立裁判：未做”“T1–T11 doing→待 final UI”，必须更新为 T1–T11 done/已验 + 本轮 KB + 证据路径 + 最终包 r13；`docs/dev/v3-M8-11-plan.md` §2 台账缺 T11 行、T1–T10 状态仍“已实现待验”，需补 T11 行并改为最终状态（含 UI 45/0、verify-fast #33、IPA #13、真机结论）。
- **C-3 最终提交 + manifest**：提交 docs/evidence（含本报告/verdict、KB、新证据图；`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 必须为空），按 judge-request §5.7 生成 `evidence/v3-M8-11/manifest.json`（`product_commit=2963792b` 或按约定字段、`docs_evidence_commit`、r13 CI runs、两轮 UI 失败历史、IPA sha/主二进制、KB 22、device、unverified、judge 字段），然后请我复核最终 manifest。
- **C-4 行尾清理**：工作区 `CHANGELOG.md`、`docs/requirements/FR-TRACE.md`、`docs/dev/v3-M8-11-plan.md` 相对 HEAD 是全文件 CRLF 化（`git diff --numstat`：8933/8922、873/846、67/65；忽略行尾后仅 +11、+27、+2）；提交前请恢复 LF，避免最终证据提交出现整文件行尾噪音。
- **C-5 最终 manifest 不得引用不存在的文件**：本次已核实最终 UI 成功 run 的 artifacts 为 `total_count=0`（成功 run 不传 artifact），权威日志是 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`；manifest 若列 UI 证据须只列真实存在的 job log / run json，不要列不存在的 artifact 目录。

## 2 T1–T11 逐项核对

| 项 | 结论 | 独立核实依据（源码/日志/证据） | 风险 / 未验 |
|---|---|---|---|
| T1 扩散只给歌曲行；List 同款 52%→100%；按钮/卡片缩放压暗 | **通过** | `SongRow.swift:138 feedback: .diffuse` 唯一；`RowButton.swift` 只增 `flashToken`、`TapFeedback.swift` 时间线自驱动；G36 `TAP/ROW/BUTTON/SONG_ROW` need+forbid 本地通过；最终 UI Favorites 3 / Downloads 11 / Discover 13 全过；r12 逐帧 `r12_fav_row_band.txt`（中心 011–020 先暗，边缘 021+）、`r12_dl_row_band.txt`（中心 011–020，边缘 020+）实读；r11 B 站榜 `bili_chart_row_band.txt` 同型；QueueSheet 也补了 `.diffuse` | 除收藏/下载/B站榜外未逐一真机录屏（共用 SongRow+G36+最终 UI）；r12 整 run 有 1 条 T11 失败，不属 T1 用例 |
| T2 下载歌手筛选索引/样式/短拉丁 | **通过** | `DownloadQueries.artistFilterIndex` + `DownloadArtistPickerSheet` 索引调用（G36 R11 need）；Core `testArtistFilterIndexMatchesLegacyFilterAndSortsByCount`；最终 UI `DownloadsUITests.testArtistFilterOpensSearchablePickerAndAppliesArtist` passed；r11 真机 49–52（picker、jay 空态、zhoujielun、周杰伦 77 首） | 最终 r13 未重走（r11 代码路径与最终相同）；短拉丁 `jay` 在下载筛选为空是明确口径（README §6） |
| T3 下载/最近播放定位 | **通过** | `DownloadsScreen`/`RecentPlaysScreen` 同一 `JZListLocator` + `.jzLocatedFlash`；G36；最终 UI `testLocateButtonIsAvailableAndFindsCurrentDownload` passed；r11 真机 53/65/66 | 最终 r13 未重走（r11 证据，路径未变） |
| T4 歌手大全搜索（最佳分/无假 0 粉丝/短拉丁） | **通过** | `ArtistSearchRules` 预归一化、`allowsSubsequence` 限制短拉丁；`DiscoverArtistSearchRank` 最佳分/空结果；`ArtistDirectoryCard` 搜索态不显示粉丝；Core 6 新测试中相关 3 条；最终 UI `DiscoverUITests` 13 条 passed；r11 真机 59/63 | 短拉丁 `<4` 不子序列是口径取舍；最终 r13 未重走 |
| T5 播放页歌手完整页 + T10 转场修复 | **通过（结构修复成立）** | 单歌手 `PlayerScreen.openArtist` 静默 `await PlayerArtistResolver.resolve` → `artistDetail`（无中间透明 sheet；`guard fallback.count > 1`）；多歌手仍 `PlayerArtistPrompt` chooser；`PlayerArtistResolver` 仅 `PlayerArtistSheet.swift:9` 一处，两处调用；`player.artist.sheet` 挪到 ZStack；G36 R4 need + 2 红例，`g36_m8_10_contracts_test.py` 全过；最终 UI SystemSurface 3 条歌手用例 + `testOpenArtistOpensArtistSongSheet` passed；r13 `r13-04-more-artist-detail.png` 实读（961 首·75 张专辑），r12 单/多歌手真机 | 华晨宇歌曲列表服务端无响应（r12，重试 2 次；推断为服务端/接口，未抓包；既有失败态）；T5“未收录→搜索”仅 UI 覆盖；KB-0022 内容/引用见 MF-1/MF-3 |
| T6 歌词自动无白底 + 仅手动中央固定白底 | **通过** | `LyricsHighlightPolicy.showsCenterPlate(manual:)` 单源；`LyricLineRow` 无行内白底（仅 GeometryReader 透明 Preference / 时间文字）；`LyricsList` 仅 manual 画中央 plate；Core `testOnlyManualLyricBrowsingShowsFixedCenterPlate`；G36 R7 forbid；最终 UI Player 5 passed；r11 真机 45–48 + `final_lyrics_manual.mp4` 逐帧 `lyrics_plate.txt` 实读（plate band 稳定 103.6 后段） | 最终 r13 未重走（r11 证据 + UI）；Reduce Motion/4s 边界未逐帧 |
| T7 键盘外任意触摸收键盘 | **通过** | `JZTouchOutsideDismissRecognizer`（`touchesBegan` resign、`cancelsTouchesInView=false`、输入框/UITextInput 排除）+ 根壳安装；G36 R5 need；最终 UI SearchFocus 5 条 passed；r11 真机 54–57 | 下载页搜索态重排时首点只收键盘（KB-0003 已知边界，未用补丁掩盖）；最终 r13 未重走 |
| T8 发现标题重排 | **通过** | `DiscoverScreen` 侧栏按钮独立行 + 发现/DISCOVER 标题块；G36 need；最终 UI Discover 13 passed；r13/r12/r11 启动截图 | 无 |
| T9 知识库本体 + 跨会话导入 | **结构通过；内容有 MF-1/MF-3** | `docs/knowledge` 22 卡/22 index 条目；14 条带 `source`（KB-0008–0021）；`kb.py check` 通过；G37 本地通过且 CI #31/#33 gates 33+33 含 G37 PASS；AGENTS §0-C、HANDOFF-TEMPLATE §5b、skill 0-C 均在；KB-0022 五章节齐全 | KB-0022 的“重试两次 76.148s”与日志不符（MF-1）；r11 真机证据图缺失（MF-3）；KB 首批覆盖有限、index/KB-0015 尚在工作区未提交 |
| T10 r11 UI 失败修复 | **通过** | 单歌手静默解析直弹详情（旧版 `openCurrentArtist` 口径）、单入口 resolver、无 sleep/第二个弹层/第二解析实现（grep `sleep/asyncAfter` 无命中，`presentationBackground(.clear)` 只留在多歌手 chooser）；G36 R4 新规则+2 红例通过；新增多歌手已收录 UI 用例；最终 UI 3 条歌手用例 passed；r12/r13 真机单歌手入口 + r13 更多→查看歌手 | r11 历史描述有虚构“重试”（MF-1）；G36 红例名实不完全对应（建议）；解析中关闭播放页无专门用例（建议） |
| T11 r12 UI 失败测试-only 修复 | **通过** | `git diff 5c796aec..2963792b -- ios-v3 ios/` 仅 `DownloadsUITests.swift`（15+/4−）；逐行 reveal+tap、新增“已选 2 首”断言、`revealRow` 先判 `isHittableSafely`；未删断言、未改产品；app 主二进制 r13=r12（ZIP 实哈希）；最终 UI `testEditModeMultiDeleteNeedsConfirm` passed（196.461s），整 run 45/0；r13 真机已装 | 证据计数写错（MF-2）；`revealRow` 快路径对其他用例语义变化有说明但仍建议再确认 |

**补充：T1–T8 的实现提交归位**（`git show --stat` 核对）：8 项反馈落在 `85f76164`/`e0083f58`/`dd0d5046`/`717d7b1e`；Q「歌词自动无白底」在 `dd0d5046`；Q「List 亮带逐帧」在 `717d7b1e`；T10 在 `5c796aec`；T11 在 `2963792b`；T9 在 `bd97e02c`。旧线 `ios/` 自 `32ca5b53` 起无改动（CI 旧线冻结闸 + 本地 `run_all` 均绿）。

## 3 数字与证据核对

### 3.1 Git / 产品树 / 版本

- 分支 `fix/m811`，HEAD `2963792bd64f04b9cc40e20a9ffe0997166c261f`。
- 产品基线 `32ca5b53`（M8-10 最终，祖先成立）；本轮文档起点 `76e4ccfc`；应用代码最终 `5c796aec`；T11 `2963792b`；知识库/工具 `bd97e02c`。
- `git diff 5c796aec..2963792b -- ios-v3 ios/` = 仅 `M ios-v3/UITests/DownloadsUITests.swift`；工作树相对 HEAD 的产品树（`git diff --name-status 2963792b -- ios-v3 ios/`）为空。旧线 `ios/` 无改动。
- 未改搜索/取流/身份/播放队列内核：`32ca5b53..2963792b` 的 `ios-v3` 无 `SearchService`/`Identity`/`PlaybackEngine`/`StreamVerifier`/`AudioPlayer`/`DownloadEngine` 文件；`RootShellView.swift`/`QueueSheet.swift` 只是 UI 调用点（传递 `sheetColorScheme`/`currentTrack`、队列行 `.diffuse`）。
- `ios-v3/App/Version.xcconfig`（HEAD，LF）：`MARKETING_VERSION = 2.5.8`、`CURRENT_PROJECT_VERSION = 11`。

### 3.2 CI（verify-fast）

| Run | head | 结论 | 独立读到的结果 |
|---|---|---|---|
| #30 / `51810133627` | `5c796aec` | success | gates 32+32（当时 G37 未提交）、logic 1723/0（基线 1717）、adapters 14/0 |
| #31 / `51810880156` | `bd97e02c` | success | gates 33+33（G37 PASS）、logic 1723/0（基线 1717）、adapters 14/0 |
| #32 / `51822426677` | `2963792b` | failure（历史） | logic `HeartbeatEngineTests.testObservedFailedPhaseSetsNoticeAndReplans` `HeartbeatEngineTests.swift:1168`“重规划有界结束（不无限转圈）”failed 3.135s；gates/adapters 通过；该测试自 `32ca5b53` 未改（`git diff --name-status` 空），#30/#31 通过 |
| #33 / `51823086164` | `2963792b` | success | gates 33+33（G37 PASS，66 项全绿写 54.8s/61.3s 两次自检）、logic Executed 1723/0（**基线 1717**）、adapters 14/0 + 假绿自检 |

- G37 在 CI 真跑：`verify-fast-2963792b-rerun--3_静态闸_+_闸的考试.txt` 与 #31 对应日志均出现 `G37 知识库本体契约 ✅ PASS` / `G37 考试 ✅ PASS`。
- 本地独立复跑：`python tools/gates/run_all.py` → “✅ 全绿：33 道闸 + 33 场考试，共 66 项；用时 156.4s”。

### 3.3 CI（UI targeted，两轮失败历史必须保留）

| Run | head | 类/计划 | 结果（日志原文） |
|---|---|---|---|
| `51798604949`（r11，历史） | `717d7b1e` | 6 类 / min_tests 44 | `Executed 44 tests, with 1 failure`；`** TEST FAILED **`；`SystemSurfaceUITests.swift:170` `testOpenArtistOpensArtistSongSheet`（“点查看歌手后没有弹出底部歌手弹层（player.artist.sheet）”）failed 76.148s；**仅一次运行**（无重试）；类分布 13+11+3+5+5+7=44，SystemSurface 其余 6 条通过 |
| `51810139959`（r12，历史） | `5c796aec` | 6 类 / min_tests 45 | `Executed 45 tests, with 1 failure`；`** TEST FAILED **`；`DownloadsUITests.swift:200` `testEditModeMultiDeleteNeedsConfirm`（“晴天没删掉”）failed 300.250s；SystemSurface 8/8 passed（含 3 条歌手用例：OpenArtist 67.810s、PicksFound 62.552s、Missing 41.270s）；Downloads `Executed 11 tests, with 1 failure`（10 passed） |
| `51822434810`（r13，最终） | `2963792b` | 6 类 / min_tests 45 | `Executed 45 tests, with 0 failures`（13+11+3+5+5+8）、`** TEST SUCCEEDED **`；run conclusion success；`testEditModeMultiDeleteNeedsConfirm` passed 196.461s；3 条歌手用例 passed；工件 `ui-targeted-2963792b-artifacts.json` total_count 0（成功 run 不传日志 artifact，权威日志为 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`） |

- r11/r12 失败 run 的 run.json/jobs/日志均仍保存在 `evidence/v3-M8-11/ci/`（如 `ui-targeted-final-*`、`ui-targeted-5c796aec-*`），未抹掉。
- r12 的失败点 `DownloadsUITests.swift:200` 与当前 T11 修复前的断言位置一致；最终 head 的 45/0 在同一 6 类下。

### 3.4 最终 IPA / audit / 二进制身份

- 最终 IPA：`ipa/out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`，**6,819,235 B**，SHA-256 **`fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`**（`Get-FileHash` 实算一致）。
- 来源：`ios-v3-ipa` #13 / run `51822430889` / artifact `17863506544`；run JSON head `2963792b`，run conclusion success；artifact `ipa-2963792b-artifacts.json` id `17863506544`；CI 打包步骤 `** BUILD SUCCEEDED **`；artifact zip digest `ef80d279…`（6,756,252 B）。
- audit：`ipa-audit-r13-ci.json`（CI 路径 `.../out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`）与 `ipa-audit-r13-local.json`（路径 `.tmp_art/m811d/out/...`）均 `ok=true`、16/16、`bytes=6819235`、`sha256=fb7cce37…`；我另独立跑 `python tools/dev/audit_ipa_v3.py --ipa <evidence r13 IPA>` → 16 项全过。版本 App/Widget 均 `2.5.8 (11)`，无 entitlements/App Group/CarPlay/LiveActivity。
- 主二进制（ZIP 逐条 SHA-256 实算）：
  - r13 = **`39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`**，22,746,536 B
  - r12（`JZ-Music-v2.5.8-5c796ae-r12-ios-unsigned.ipa`，sha `3420eb86…`，6,819,269 B）= **同 `39acc759…`**，22,746,536 B
  - r11（sha `ec2073bf…`，6,820,367 B）= `a3dc5efa966bf6b0df59484084a3da6ae1402c4db698e3cee639f7d439486852`，22,755,264 B
  - r8（`.tmp_art/m811/out/JZ-Music-v2.5.8-85f7616-r8-ios-unsigned.ipa`，6,822,453 B）= `9fa4d97e0e4ad6c95906789b8bb6f5a33ba8d18d637c7856a395474f0272c3f5`，22,787,744 B
  - M8-10 r7（`evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`）= `d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32`，22,718,896 B
- r13 与 r12 IPA 入口差异仅 `Assets.car`、`Metadata.appintents/extract.actionsdata`、`Metadata.appintents/version.json`；App 主二进制与 Widget（`fe398c2b…`，2,919,248 B）逐字节相同——与“r13 是测试-only 重出包”一致。

### 3.5 真机（最终包 r13 与同二进制 r12）

- r13：`device/final-r13/install.log` 末尾 `Installation succeed`；`app-version-before.json` 为 r12（bundle path `C4893B48…`），`after` 为 r13（`E970411A…`），均 `2.5.8 (11)`，签名 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`。
- 数据：`before-install-state.json` / `after-install-state.json` / `after-tests-state.json` 三次逐字段一致：2712 files / 54,518,880,827 B；Music 680（27,076,953,955 B）、Cover 680（63,722,900）、Lyrics 662（1,468,796）、Download_backup 690（27,376,735,176）；records 680、backup_entries 690。
- r13 截图实读 `r13-04-more-artist-detail.png`：G.E.M.邓紫棋 961 首 · 75 张专辑 + 播放全部/随机/定位/搜索/歌曲列表/关闭——T10 路径在最终包真机成立。
- r12（同主二进制）`device/final-r12/README.md`：T5 单歌手两入口（孙燕姿 747 首）、多歌手 chooser（华晨宇 457 / 杨宗纬 663）、杨宗纬完整页、华晨宇页头正常但歌曲列表“服务器暂时没响应”（重试 2 次未恢复；同刻孙/杨正常）、T1 收藏/下载逐帧、T8；`r12_fav_row_band.txt`/`r12_dl_row_band.txt` 实读显示中心先暗、边缘后暗（52%→100%）。
- r11/r8：`device/final/`（r11）29 张截图+录屏+分析、`device/prefix-85f7616/`（r8）历史；`device/final/` 缺历史 README（MF-5）。
- 未验范围：最终包真机为定向复验（非穷举）：T2/T3/T4/T6/T7 真机证据在 r11（代码路径未变）+ 最终 head UI；T1 其余列表未逐一录屏；T5 未收录→搜索仅 UI；华晨宇服务端失败未抓包。README §6 / r12/r13 README 已如实写明，没有把 r11/r8 证据冒充最终包真机。

### 3.6 知识库 / G37

- `docs/knowledge/index.json` 22 条（KB-0001..KB-0022），`paths/` 22 张；`status` 全 active；类型 rule 8 / bug 5 / method 4 / process 3 / solution 2；14 条带 `source`（KB-0008–0021 跨会话导入）。
- `python tools/dev/kb.py check` → “✅ 知识库本体校验通过：22 张路径卡”；`python tools/gates/g37_knowledge_base.py --root .` → 22 张 0 违反；G37 考试通过并已在 `run_all.py` 注册（33+33）；CI #31/#33 实证 G37 PASS。
- 本轮新增 KB-0022（T10 根因/解法/防再犯）已入库；T11 慢 runner 案例追加到 KB-0015；KB-0015/index 改动目前未提交。
- AGENTS §0-C（引用 `docs/knowledge/`、kb.py check、G37）、HANDOFF-TEMPLATE §5b、外部 skill `private-music-dev-loop` 顶部 0-C 均已核对存在。
- KB 内容缺陷：KB-0022:12 重试说法与日志矛盾（MF-1）；KB-0022/索引引用的 `device/final/t5-more-artist2.png` 不存在（MF-3）。

### 3.7 文档一致性 / 占位符 / 未提交状态

- `{{...}}` 残留：`evidence/v3-M8-11/README.md:3,108`（`{{JUDGE_LINE}}`）、`CHANGELOG.md:9`（`{{JUDGE_STATE}}`）、`docs/requirements/FR-TRACE.md:870`（`{{JUDGE_STATE}}`）。这些依赖裁判结论，属 verdict 后回填（C-1）；交付前必须清零。
- `docs/dev/HANDOFF.md` 仍是 01:48 的中间交接：写“UI #32 仍 in_progress”“独立裁判：未做”“T1–T11 doing→待 final UI”，与 README/judge-request 的最终结果矛盾（C-2）。
- `docs/dev/v3-M8-11-plan.md` §2 台账 T1–T10 均“已实现待验”、无 T11 行；状态行已到 03:20 最终结论（C-2）。
- `docs/dev/v3-M8-11-plan.md:61` 写“最终产品 717d7b1e”、`docs/requirements/FR-TRACE.md:849` 写“final 5c796aec”、`device/prefix-85f7616/README.md:4` 写“最终交付包是 r11”——均与最终 head `2963792b`/r13 冲突（MF-5）。
- 计数/历史错误见 MF-1/MF-2；基线口径见 MF-4。
- 工作树未提交：CHANGELOG、FR-TRACE、HANDOFF、plan、KB index、KB-0015、test_baseline；`evidence/v3-M8-11/` 整体 untracked。上述文档已写入但未进任何 commit；最终 docs/evidence 提交、`docs_evidence_commit`、`manifest.json` 目前都不存在（C-3）。
- 行尾：`CHANGELOG.md`、`FR-TRACE.md`、`v3-M8-11-plan.md` 工作区相对 HEAD 全文件 CRLF 化（`--numstat` 与 `--ignore-cr-at-eol` 对照见 C-4）；提交前应恢复 LF。

### 3.8 未做的检查 / 限制

- 未联网复核 GitHub API/新 CI 状态；只审保存的 run/jobs/日志/artifacts JSON。
- 未操作手机；真机结论基于保存的安装日志、版本/数据快照、截图与 README。
- 未在 macOS/Xcode 上重跑 iOS 测试；UI/Core 结果来自保存的 CI 日志与本地 `core-tests.log`。
- final manifest 未生成，按 judge-request §5.7 等待 lead 在修正与提交后生成并请我复核；本轮不对 manifest 字段/哈希作结论。

## 4 只读复核记录（实际执行）

- `git rev-parse HEAD`、`git log --oneline -15 --decorate`、`git show --stat`（85f76164/e0083f58/dd0d5046/717d7b1e/5c796aec/bd97e02c/2963792b）、`git diff 5c796aec..2963792b -- ios-v3 ios/`、`git diff 5c796aec..2963792b -- ios-v3/UITests/DownloadsUITests.swift`、`git diff 32ca5b53..2963792b -- ios-v3`、`git status --porcelain -- ios-v3 ios/`、`git diff --name-status 2963792b -- ios-v3 ios/`、基线 HEAD/工作区对照、`git show HEAD:ios-v3/App/Version.xcconfig`。
- 读源码：`PlayerScreen.swift`/`PlayerArtistSheet.swift`（openArtist、resolver、两个 sheet、ZStack 标识）、`DownloadsUITests.swift`（T11 全 diff/断言）、`SystemSurfaceUITests.swift`（3 条歌手用例）、`TapFeedback/RowButton/SongRow`、`DownloadQueries`、`ArtistSearchPolicies/DiscoverRules`、`LyricsHighlightPolicy/LyricLineRow/LyricsList`、`KeyboardDismiss`、`DiscoverScreen`、`ArtistDirectoryCard`、`G36` 规则与考试、`G37`/`kb_lib.py`。
- 读日志：r11/r12/r13 UI job 日志与 artifact 日志、#30/#31/#32/#33 verify-fast 三 job 日志与 run/jobs JSON、IPA #12/#13 run/jobs/artifact/审计日志、`local/*.log`、`device/*` README/install/version/state 快照、`analysis/*.txt`。
- 独立运行只读命令：
  - `python tools/gates/run_all.py` → 33 闸 + 33 考 66/66，156.4s；
  - `python tools/dev/kb.py check` → 22 张通过；
  - `python tools/gates/g36_m8_10_contracts.py --root .` → 通过；`python tools/gates/g36_m8_10_contracts_test.py` → 全部通过；
  - `python tools/gates/g37_knowledge_base.py --root .` → 22 张 0 违反；
  - `python tools/dev/audit_ipa_v3.py --ipa evidence/v3-M8-11/ipa/out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa` → 16/16；
  - `Get-FileHash`（r13/r12/r11 IPA）与 Python `zipfile` 逐条 SHA-256（r13/r12/r11/r8/M8-10 主二进制、r13 vs r12 差异条目）；
  - KB `index.json` 的 `evidence:` 链接与卡片证据路径扫描（发现 MF-3）；
  - `python tools/dev/ui_plan.py --count DownloadsUITests` → 11；`--count` 6 类 → 45；
  - 读图：`r13-04-more-artist-detail.png`（G.E.M. 961 首·75 张专辑）与 `.tmp_v2511/t5-more-artist2.png`（陈壹千 88 首·53 张专辑）。
- 未发现（产品面）：T10 临时方案/sleep/第二个解析实现；T11 改 app 代码或放宽产品断言；旧线 `ios/` 改动；搜索/取流/身份/播放队列内核改动；最终 UI 失败记录被抹除；最终包 audit/身份不符。

**结论重申（首轮）：FAIL（仅证据/文档 MUST_FIX-1..MF-5；产品、自动门禁、最终包、真机验证链独立核实通过）。闭合 MF-1..MF-5 并按 C-1..C-5 完成最终提交/manifest 后，请再请我复核；届时可转 PASS。**

## 5 复核轮（2026-12-26 03:42 +08:00，HEAD `41ebe6cd`）

### 5.1 复核结论

**FAIL** —— 首轮 5 项中 **MF-2 / MF-3 / MF-4 / MF-5 已闭合**（逐项独立核对见 5.2）；**MF-1 仍未闭合**：KB-0022 卡片的“现象”行仍是“重试同样失败（两次各 76.148s）”，而 `judge-request.md:146` 却写 KB-0022 已改；另外新增 **MF-6**（终态/交付时序文档不一致，见 5.3）。产品、CI、最终包、audit、二进制身份与真机结论维持通过，不需要重跑产品门禁。

### 5.2 首轮 MUST_FIX 闭合矩阵

| 首轮项 | 本轮状态 | 独立核对（本轮实际看到） |
|---|---|---|
| MF-1（r11 “重试”说法） | **未闭合** | README:33、judge-request:13、`device/final/README.md` 已改为“一次断言失败 76.148s、未重试”；但 `docs/knowledge/paths/KB-0022-swiftui-sheet-dismiss-present-race.md:12` 仍是“**重试同样失败（两次各 76.148s）**”，且同卡 :17 仍写“这次是断言失败”（自相矛盾）。judge-request:146 的修复记录称“KB-0022 已改”，与实际不符。`kb.py check` 通过只校验结构，不校验这句事实。 |
| MF-2（Downloads 计数） | **已闭合** | README:36 现为“Downloads 其余 **10** 条”；README:55 现为“DownloadsUITests **11** 条”；plan:67、judge-request:52 均“其余 10”；HANDOFF 终态稿无旧计数。独立复核 `ui_plan.py --count DownloadsUITests` = 11；r12 日志 Downloads `Executed 11 tests, with 1 failure`（10 passed）；r13 日志 `Executed 11 tests, with 0 failures`。 |
| MF-3（KB 证据文件） | **已闭合** | `evidence/v3-M8-11/device/final/t5-more-artist2.png` 存在，576,764 B，sha256 `461eaa4b3dfe127275bd1e0cdeacacc7eceb3ecfc8c4b2223e2d7c32193071b5`，与 `.tmp_v2511/t5-more-artist2.png` 逐字节相同；plan:65 已引证据路径（无 `.tmp_v2511` 引用）；KB-0022/index 的 `evidence:` 链接均解析成功；`kb.py check` 22 张通过。 |
| MF-4（基线 1723 口径） | **已闭合** | HEAD `41ebe6cdd0131ea4702de08ec373b1380d5d91a7` 只改 `tools/dev/test_baseline.txt`（4+/1−，min_tests 1717→1723），`git diff --name-status 2963792b..HEAD -- ios-v3 ios/` 为空；verify-fast #34 / run `51836906660`（head `41ebe6cd`）conclusion success，jobs 三绿；gates 33 闸+33 考（G37 PASS，55.7s/54.4s 自检均绿）、logic `Executed 1723 tests, with 0 failures` 且“执行 1723 条测试（**基线 1723**）”、adapters 14/0 + 假绿自检。README:65/89、judge-request §2.4/§4、CHANGELOG:9、FR-TRACE:870、plan:68 均已按“#30/#31/#33 当时基线 1717、#34 起 1723”更新；未再发现“#33 已按 1723”的残留表述（旧表述只在本报告/旧 verdict 里）。 |
| MF-5（历史分界） | **已闭合** | 新增 `evidence/v3-M8-11/device/final/README.md`：明确 r11（`717d7b1e`）历史、未交付、UI 44/1、最终是 `2963792b`/r13，并列出 40–72 证据与 `t5-more-artist2.png`；`device/prefix-85f7616/README.md` 头部改为历史中间构建、最终 r13；plan:62 标“r11 候选（历史）”；FR-TRACE:849 改为“final head `2963792b`，应用代码 `5c796aec`”。除本报告引用的旧文外，证据/文档已无“最终 = r11 / final = 5c796aec”的残留（我扫了 evidence/docs/CHANGELOG）。 |

### 5.3 本轮新 MUST_FIX

#### MF-6（终态与交付时序文档不一致）plan / judge-request / HANDOFF 与实际状态冲突

- **证据位置**：
  - `docs/dev/v3-M8-11-plan.md:30-40`：§2 任务台账 T1–T11 **状态列全部仍是“已实现待验”**；
  - `docs/dev/v3-M8-11-plan.md:68`：最后状态行仍写“**待独立裁判、manifest、最终证据提交与发群**”；
  - `evidence/v3-M8-11/judge/judge-request.md:152`：仍把“**发群 r13**”列为“待复核 PASS 后”的待办；
  - `docs/dev/HANDOFF.md:1,5,10,64`：写“**已交付**”“T1–T11 全部完成并验证，**已交付**”“独立裁判：首轮 FAIL → **已逐项修复并复核**”“本轮已交付，无待办”；
  - 与上述相反：`evidence/v3-M8-11/README.md` §9 明确记录 **2026-12-26 03:37 已发群**（文件 `om_x100b7dd82ea1dca0b244f424b9ef1cc` + 卡片 `om_x100b7dd82ebff4a4b023e1b417e5e14`）；而本轮复核结论仍是 **FAIL**（MF-1 未闭合），HANDOFF 的“已复核”在写就时并不成立。
- **独立核实**：`tools/notify/inbox/12-26_033742_JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa` 存在，6,819,235 B，sha256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083` = 本地最终包；inbox 中 2.5.8 包只有 r13（无 r8/r11/r12）。README §9 的发群记录属实（消息 id 无法离线抓取验证，只能确认本地回读文件哈希与记录）。
- **为什么必须**：judge-request §5.4 要求 plan/HANDOFF/README 一致；项目交付口径是“判据 + 裁判 PASS 才算交付”。当前证据自己写着“已交付/已复核/待发群”三种矛盾状态，且 HANDOFF 提前宣布了一个尚未发生的复核结果；这是交付记录的诚实性问题。另：r13 已在 03:37 发群、早于裁判 PASS——包本身已核实是正确最终包（sha 与本地一致），无需撤回，但必须如实记录时序，且不能再用“已复核 PASS”占位。
- **最小闭合方式**：
  1. `KB-0022:12` 修正后（见 MF-1），把 plan §2 的 T1–T11 状态从“已实现待验”改为“已完成/已验”，并把 plan:68 的最后状态行更新为真实终态（含 #34、r13 已 03:37 发群、裁判复核结果/时间；若写“已 PASS”，必须等本轮或下一轮 verdict 确实是 PASS）。
  2. judge-request:152 删掉“→ 发群 r13”或改为“r13 已于 03:37 发群（见 README §9）；待 PASS 后填占位符、提交、manifest、复核 manifest”。
  3. HANDOFF 在本轮 verdict 真正为 PASS 之后，再写“独立裁判 PASS（时间）/已交付”，并把真实顺序写清：r13 发群 03:37 → 裁判第二轮 PASS（时间）→ docs/evidence 提交 → manifest；不要保留“已逐项修复并复核”这种在复核前写就的既成事实。
- **注**：这不是产品问题，不需要重跑 #34/UI/IPA/真机；只为让最终证据包自洽。

### 5.4 复核轮其他独立核对

- **HEAD/提交**：`41ebe6cd` 只改 `tools/dev/test_baseline.txt`（4+/1−）；`git diff --name-status 2963792b..HEAD -- ios-v3 ios/` 为空、`HEAD..工作树` 为空；应用代码最终仍 `5c796aec`，最终包来源 head 仍 `2963792b`，`ios/` 未动；产品验证链无需重跑。
- **verify-fast #34**：`ci/verify-fast-41ebe6cd-*` 全套在；run JSON `id=51836906660`、`run_number=34`、`head=41ebe6cd…`、`conclusion=success`；gates 33+33（G37 PASS）、logic 1723/0（基线 1723）、adapters 14/0；run 内 `逻辑 Executed 1723` 两次——与 README/judge-request 一致。
- **LF 恢复**：CHANGELOG/FR-TRACE/plan/HANDOFF 的 HEAD 与工作树均为 LF（0 个 CRLF）；`git diff --numstat` 为内容级（CHANGELOG 11/0、FR-TRACE 27/0、plan 6/3、HANDOFF 61/71），不再有首轮 8k 级整文件行尾噪音。
- **KB**：`kb.py check` 22 张通过；G37 本地通过；KB-0015 追加 T11 案例在；index `updated` 2026-12-26；KB-0022 的 `evidence:` 链接现已全部可解析（但正文见 MF-1）。
- **HANDOFF**：无 in_progress/doing，T1–T11 全部 [完成]；§5 已登记 #34 与已发群；问题只在“提前写复核 PASS/已交付”（MF-6）。
- **plan**：已补 T11 行、r11 行已标历史；问题在状态列与最后状态行（MF-6）。
- **占位符**：README:3,109（`{{JUDGE_LINE}}`）、CHANGELOG:9（`{{JUDGE_STATE}}`）、FR-TRACE:870（`{{JUDGE_STATE}}`）仍在——按约定待 PASS 后填，本轮不列为 MUST_FIX；最终提交前必须清零。
- **manifest**：仍不存在（`evidence/v3-M8-11/manifest.json` 未生成），按 judge-request §5.7 待 PASS 后生成并复核；本轮不对其字段/哈希作结论。
- **发群**：03:37 已发（README §9）；inbox 回读 r13 哈希与本地一致；消息 id 未联网核验。流程上早于裁判 PASS（本轮仍 FAIL）；包本身正确，无需撤回，但交付时序应如实记录，后续轮次应在 PASS 后再发群。

### 5.5 本轮复核后的收尾条件（PASS 后）

- **C-1**：修正 KB-0022:12 与 MF-6 的四处文档矛盾后，重跑 `python tools/dev/kb.py check` 并确认 22 张通过。
- **C-2**：本轮复核转 PASS 后，回填 `{{JUDGE_LINE}}`/`{{JUDGE_STATE}}`（README/CHANGELOG/FR-TRACE），把 HANDOFF 写成真实终态（含第二轮 PASS 时间、真实发群顺序、最终 head 链），plan 状态列/最后状态行同步。
- **C-3**：提交 docs/evidence（`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 仍须为空），按约定生成 `evidence/v3-M8-11/manifest.json`（含 #30/#31/#32/#33/#34、UI 两轮失败历史、r13 IPA/sha/audit/主二进制、KB 22、device、unverified、judge），再请我复核 manifest。
- **C-4**：manifest 只引用真实存在文件；成功 UI run 无 artifact（权威日志 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`），`ci/` 根目录 14:xx 的旧 `ipa-*.log` 属 r11 历史，建议标注/不当作 r13 证据。

### 5.6 复核轮只读命令/核对记录

- `git rev-parse HEAD`、`git show --stat 41ebe6cd`、`git diff --name-status 2963792b..HEAD -- ios-v3 ios/`、`git diff --name-status HEAD -- ios-v3 ios/`、`git status --porcelain`。
- 读 `verify-fast-41ebe6cd` run/jobs JSON 与 gates/logic/adapters 日志、`git show 41ebe6cd:tools/dev/test_baseline.txt`。
- 逐处读 README/judge-request/KB-0022/device/final/README.md/device/prefix-85f7616/README.md/FR-TRACE/plan/HANDOFF/CHANGELOG；对比 `.tmp_v2511/t5-more-artist2.png` 与证据副本 SHA-256；`python tools/dev/kb.py check`、`python tools/gates/g37_knowledge_base.py --root .`；`ui_plan.py --count DownloadsUITests`（此前已核 11）；读 inbox 文件哈希。
- 未联网抓消息 id/新 CI；未操作手机；未修改任何证据（除本报告与 verdict）。
- **限制**：manifest 未生成、docs/evidence 未提交、裁判第二轮尚未 PASS；群消息 id 仅能依据 README/inbox 本地记录，无法离线核验群端消息；本轮不对最终 manifest 作结论。

**复核轮结论重申（历史）：FAIL（首轮 MF-1 仍未闭合：KB-0022:12 旧“重试两次”表述；新增 MF-6：plan/HANDOFF/judge-request 的终态/发群/复核表述与实际顺序不一致）。MF-2/MF-3/MF-4/MF-5 已闭合，verify-fast #34 已按基线 1723 通过（gates 33+33 含 G37、logic 1723/0、adapters 14/0）。**

## 6 最终复核轮（2026-12-26 03:43 +08:00，HEAD `41ebe6cd`）

### 6.1 结论

**PASS** —— 第 2 轮 2 项 MUST_FIX 均已独立核实闭合；首轮 MF-2/MF-3/MF-4/MF-5 保持闭合；产品、CI、最终包、audit、二进制身份与真机验证链的独立核实结论不变（见 §2/§3）。本轮无 MUST_FIX；PASS 后的回填、docs/evidence 提交、manifest 生成与最终 manifest 复核见 §6.4（按 judge-request §5.7，manifest 生成后再由我只读复核）。

### 6.2 第 2 轮 MUST_FIX 闭合核对

| 项 | 状态 | 独立核对（本轮实际看到） |
|---|---|---|
| MF-1（KB-0022 旧“重试”文案） | **已闭合** | `docs/knowledge/paths/KB-0022-swiftui-sheet-dismiss-present-race.md:12` 现已为“一次断言失败（76.148s；断言失败不触发环境重试）”，同卡 :17 亦为“这次是断言失败”，与 r11 日志（一次 started/failed、`第 1 次结果：test_failed`）和 `run_ui_tests.sh` 口径一致；`python tools/dev/kb.py check` = 22 张通过、`python tools/gates/g37_knowledge_base.py --root .` = 22 张 0 违反；旧“重试同样失败/两次各 76.148s”残留只存在于 judge-request 的修复记录引用（§8/§9）与本裁判报告，不再是项目知识库/证据正文。 |
| MF-6（终态/交付时序文档） | **已闭合** | ① `docs/dev/v3-M8-11-plan.md:30-40` T1–T11 状态列全为“已实现已验证”；② plan 最后状态行已改为真实顺序：“r13 已发群（2026-12-26 03:37，文件/说明卡 id；inbox sha256 fb7cce37…）→ 裁判首轮 FAIL（5 项）→ 修复 → 复核 FAIL（2 项）→ 已修复待最终复核 → docs/evidence 提交与 manifest 在裁判 PASS 后完成”，不再写“待发群”；③ `docs/dev/HANDOFF.md:1` 标题为“最终复核中”，§0/§3/§5/§7 无“已交付/已复核”提前声称，明确“r13 包已发群并已独立核实；独立裁判最终复核中；PASS 后才写 PASS 时间/顺序”；④ `judge-request.md` §8 的待办已删“发群 r13”并增加 03:37 提前发群说明（包 sha 与本地一致、无需撤回、后续严格 PASS 后发群），§9 记录本轮修复；⑤ 我扫描 docs/evidence 当前正文，无“待独立裁判/待发群/已交付/已复核”的过时状态（裁判报告自身的历史引用除外）。 |

### 6.3 维持不变的核实结论（汇总）

- **HEAD/tree**：`41ebe6cd` 只改 `tools/dev/test_baseline.txt`；`git diff --name-status 2963792b..HEAD -- ios-v3 ios/` 为空、`HEAD..工作树` 为空；应用代码最终仍 `5c796aec`，最终包来源 head 仍 `2963792b`；旧线 `ios/` 未动。
- **CI**：#33（`51823086164`，`2963792b`）与 #34（`51836906660`，`41ebe6cd`，基线 1723）均 success：gates 33+33（G37）、logic 1723/0、adapters 14/0；#31 同；#30 32+32/1723/0/14/0（G37 当时未提交）；#32（`2963792b`）logic Heartbeat 抖动失败历史保留（测试未改，#33/#34 通过）；UI #32（`51822434810`，`2963792b`，6 类 45 条）45/0/`TEST SUCCEEDED`；r11 `51798604949` 44/1、r12 `51810139959` 44/45 历史均在。
- **包/身份**：r13 IPA `6,819,235` B、sha256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`，IPA #13 / `51822430889` / artifact `17863506544`，audit 16/16（CI+本地），主二进制 `39acc759…`（22,746,536 B）= r12，≠ r11/r8/M8-10；版本 `2.5.8 (11)`。
- **真机**：r13 `Installation succeed`、版本/签名/数据三次一致（2712 files / 54,518,880,827 B），`r13-04` 截图实读 G.E.M. 961 首·75 张专辑；r12 同二进制 T5 单/多歌手 + T1 逐帧 + T8；r11/r8 历史分界已写清；未验范围如实。
- **KB**：22 卡/index 22（14 带 source）、KB-0022 + KB-0015 追加、AGENTS §0-C、HANDOFF-TEMPLATE §5b、skill 0-C；`kb.py check` 22 张通过、G37 本地通过且 CI #31/#33/#34 真跑。
- **首轮闭合项**：MF-2 计数（其余 10 / DownloadsUITests 11）、MF-3 `t5-more-artist2.png` 入证据（sha 461eaa4b… 与 .tmp 原图一致）、MF-4 基线（41ebe6cd + #34 基线 1723）、MF-5 历史分界（device/final/README.md 等）均保持。
- **待完成（非本轮 MUST_FIX，PASS 后收尾）**：占位符仍为 `evidence/v3-M8-11/README.md:3,109`、`CHANGELOG.md:9`、`docs/requirements/FR-TRACE.md:870`；`evidence/v3-M8-11/manifest.json` 尚不存在；docs/evidence 未提交（工作树有 CHANGELOG/HANDOFF/plan/KB index/KB-0015/KB-0022/FR-TRACE 修改与 evidence 未跟踪文件）。

### 6.4 PASS 后收尾条件（交付前必须完成；我将复核最终 manifest）

- **C-1**：回填 `README:3,109` 的 `{{JUDGE_LINE}}`、`CHANGELOG:9` 与 `FR-TRACE:870` 的 `{{JUDGE_STATE}}` 为 PASS/0 MUST_FIX（可注明最终 manifest 复核待完成）；交付前全仓 `{{...}}` 清零（HANDOFF 里的历史说明文字可保留/清理，但不能再有未回填的判定占位符）。
- **C-2**：在 HANDOFF/README/plan 写入真实 PASS 时间与顺序：r13 发群 03:37 → 裁判最终复核 PASS（时间）→ docs/evidence 提交 → manifest → 裁判复核 manifest；保留“r13 提前发群、包已核实无需撤回、后续严格 PASS 后发群”的说明。
- **C-3**：提交 docs/evidence（含本报告/verdict、KB-0015/index/KB-0022、device/final/README.md 与新增 `t5-more-artist2.png`、#34 日志、README 等），并确认 `git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空；记录 `docs_evidence_commit`。
- **C-4**：用 `docs_evidence_commit` 生成 `evidence/v3-M8-11/manifest.json`：应含 `product_commit=2963792b`、tools-only `41ebe6cd`、`bd97e02c`（docs/tools）、`docs_evidence_commit`、version `2.5.8 (11)`、r13、CI #30/#31/#32/#33/#34、UI #32（45/0）与 r11/r12 失败历史、IPA #13/sha/audit/主二进制身份、KB 22 卡/G37、device r13/r12/r11/r8 与未验清单、judge（PASS / must_fix []）；`files` 中的哈希/路径须全部本地可解析、不含不存在的日志 artifact（成功 UI run 无 artifact；权威日志 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`）；遵循 M8-10 的 manifest 约定（不把 judge/manifest 混入 files，judge 放顶层字段）。
- **C-5**：生成并提交 manifest 后请我复核；届时我只读更新 `verdict.json` 的 notes 与本报告，不改 verdict/must_fix。
- **流程注记**：r13 于 03:37 提前发群（早于裁判 PASS），包经独立核实为正确最终包（inbox sha `fb7cce37…` = 本地），无需撤回；本轮/后续轮次按“裁判 PASS → docs/evidence 提交 → manifest → manifest 复核 → 发群”的记录顺序执行（本轮已是最后一轮产品候选，无需重发）。

### 6.5 限制

- 未联网抓取群消息 id 或新 CI；群 id 依据 README §9 与 inbox 文件哈希（6,819,235 B、`fb7cce37…`）核对。
- `manifest.json` 尚未生成、docs/evidence 尚未提交；最终 manifest 的字段/哈希/引用需在 C-4 后复核。
- 未操作手机、未重跑 iOS 测试（沿用保存的 CI 日志/审计与本地只读检查；产品树自 #33 后未变）。

**最终结论：PASS（0 MUST_FIX）。最终候选 `2963792b` + tools-only `41ebe6cd` / r13 的产品、CI、最终包、audit、二进制身份、真机与 KB 均独立核实通过；MF-1（KB-0022）与 MF-6（终态/时序文档）已闭合。仅余 C-1..C-5 的 PASS 后回填、提交与 manifest 复核（不改变本轮判定）。**

## 7 manifest 复核（2026-12-26 03:51 +08:00，HEAD `9f370cfb`）

### 7.1 结论

**FAIL** —— 最终 manifest 的结构、产品/CI/包/真机事实链与 448 个哈希均独立核实通过，但 manifest 自身有 3 处事实/引用错误（另有 1 项终态口径与本次 FAIL 冲突）。产品与验证链结论维持 §6（`PASS`，产品侧无新问题）；本轮只读，不重跑 iOS/UI。

### 7.2 独立核对结果（本轮实际执行）

| 项 | 结果 | 独立证据 |
|---|---|---|
| judge 字段 | ✅ `verdict="PASS"`、`must_fix=[]` | manifest `judge` |
| 最终 UI | ✅ 45/0/`TEST SUCCEEDED`；`plan.min_tests=45`、6 类 | `ci.ui_targeted` + 权威日志 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`（实读：`Executed 45 tests, with 0 failures`、`** TEST SUCCEEDED **`） |
| 两轮 UI 失败历史 | ✅ r11 `51798604949` = 44/1；r12 `51810139959` = 44/45；均为 failure | `ci.ui_history`、r11/r12 保存日志 |
| docs/files 哈希 | ✅ docs 12 + files 436 全部存在，sha256/bytes 一致；实际 436=436；无 judge/manifest 混入 | Python 逐字节重算 |
| 产品树 | ✅ `git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空（HEAD `9f370cfb`） | git |
| 关键提交 | ✅ `2963792b`、`5c796aec`、`41ebe6cd`、`ff5e88f1` 对象存在 | git rev-parse/log |
| post_product_commits | ✅ 如实/可接受：`[ff5e88f1, 41ebe6cd]`，不含 `9f370cfb`（生成时 HEAD=`ff5e88f1` 自引用限制） | manifest/git log |
| IPA/audit | ✅ 6,819,235 B、sha `fb7cce37…`；主二进制 `39acc759…`（22,746,536 B）=r12、≠r11/r8/M8-10 r7；audit CI/本地各 16/16 全 ok | 实测 zip/sha、两个 audit JSON |
| verify-fast | ✅ #30/#31/#32/#33/#34 的 id/run_number/head_sha/conclusion/jobs 与保存 run/jobs JSON 一致；#32 失败历史；#34 基线 1723、#33 基线 1717 | run/jobs JSON + 日志 |
| 真机 | ✅ r13/r12 README 路径与结论、安装日志 `Installation succeed`、状态 JSON 与 manifest `before/after/final`/`r12_same_binary.state` 一致（2712 files / 54,518,880,827 B）；未验项如实 | device 文件、状态 JSON |
| 文档 / KB | ✅ README/CHANGELOG/FR-TRACE/plan/HANDOFF 无 `{{…}}` 占位符；`python tools/dev/kb.py check` = 22 张通过 | 扫描 + 只读命令 |
| **manifest criteria 事实/引用** | ❌ 3 项 | MF-M1..MF-M3 |
| **终态口径** | ❌ HANDOFF 声称 T12/manifest 复核完成 | MF-M4 |

### 7.3 MUST_FIX

**MF-M1（manifest CI 元数据错误）**
- 证据：`manifest.json:319` `ci.ui_history[0].run_number = 31`；保存的 `ci/ui-targeted-final-run.json`（run id `51798604949`、head `717d7b1e`）`run_number = 30`（r12 的 `51810139959` 才是 31）。生成器 `.tmp_v2511/gen_manifest_m811_v2.py` 对两项硬编码 `run_number: 31`。
- 为何必须：最终 manifest 是交付证据，历史 CI 编号不能与保存的 run JSON 冲突。
- 最小闭合：生成器 r11 项改 30（最好直接读 run JSON 的 `run_number`）→ 重生成；核对 `ci.ui_history[0].run_number == 30`。

**MF-M2（manifest 证据死链）**
- 证据：`manifest.json:491`（`criteria ci-ui-final evidence[2]`）与 `:664`（`criteria task-t11 evidence[1]`）引用 `evidence/v3-M8-11/ci/ui-targeted-2963792b-artifact-v3-ui-targeted-log/v3-uitest.log`，该路径不存在；最终 UI run 成功无 artifact（`ui-targeted-2963792b-artifacts.json` 41 B），`files` 436 项也无此路径。同 manifest 的 `ci.ui_targeted.log`（:313）已指向真实日志 `evidence/v3-M8-11/ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`。
- 为何必须：上一轮 `C-4` 明确要求 manifest 只引用真实存在文件；死链会让复核者无法按 manifest 定位权威日志。
- 最小闭合：两处 evidence 改为 `evidence/v3-M8-11/ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`（可加 `ui-targeted-2963792b-logs.zip`）→ 重生成；确认所有 criteria evidence 路径可解析。

**MF-M3（manifest 基线口径不实）**
- 证据：`manifest.json:465` `criteria ci-verify-fast-docs-g37.detail` 写「logic 1723/0（基线 1723）」，但 #31（run `51810880156`、head `bd97e02c`）保存日志 `ci/verify-fast-bd97e02c--5_Core_Domain_断言_执行数不得低于基线_.txt` 为「执行 1723 条测试（基线 1717），0 失败」；基线 1723 自 `41ebe6cd` 的 #34 起。README/plan/HANDOFF 均写 #31 当时基线 1717，manifest 自相矛盾。
- 为何必须：manifest 的 criteria 是交付判据说明，不能虚报基线；上轮 MF-4 已就基线口径 FAIL 过。
- 最小闭合：detail 改为「logic 1723/0（当时基线 1717；执行 1723 条）」→ 重生成。

**MF-M4（终态口径与本次 FAIL 冲突）**
- 证据：`docs/dev/HANDOFF.md:5` 写「T1–T12 全部完成并验证…无未完成项」、`:25` 把「独立裁判只读复核 manifest」列为 T12 完成内容；而本次 manifest 复核 FAIL（3 项待修）。README §9 / plan 末行也只到「裁判复核 manifest」、无最终结论。
- 为何必须：上轮 MF-6 已确立「不得提前写已复核/已交付」；当前文档把尚未通过的 manifest 复核写成完成。
- 最小闭合：先修 MF-M1..M3 并重生成 manifest → 再请复核；只有复核 PASS 后，才在 HANDOFF/README/plan 写最终 PASS 与真实顺序。若改 HANDOFF 等 docs，其哈希变化，需再次重生成 manifest。

### 7.4 非 MUST_FIX / 说明

- `post_product_commits` 不含 `9f370cfb` 属自引用限制，如实、可接受；重生成在 HEAD `9f370cfb` 上会自动把它纳入，并同样不含新 manifest 所在提交。建议在 manifest 或说明中保留这一限制的解释（非阻塞）。
- 除 criteria 外，本轮未发现其他死链；`manifest.files` 436 项与实际文件完全一致，`judge/` 与 `manifest.json` 被正确排除。
- 生成器重生成的预期变化：`generated_at`、`judge.notes`（读 `verdict.json`）、`post_product_commits`（纳入 `9f370cfb`），加上本轮修正的 `criteria` / `ci.ui_history` 字段；并非仅 `generated_at` 与 `judge.notes`。若 lead 按要求改了 HANDOFF/README/plan，docs/files 哈希也会变化。
- 本轮判决只针对 manifest 复核；产品验证链结论仍为 §6 的 `PASS`。manifest 修正后需要复核（可由 lead 重新派裁判）。

### 7.5 限制

- 未联网（不抓新 CI/群消息）、未操作手机、未重跑 iOS/UI 测试；使用保存的 run/jobs/日志、IPA 实测哈希、audit JSON、设备状态快照与 README。
- 仍只认最终 `2963792b`/r13 为主证据；r11/r12 仅为历史。
- 未修改源码、测试、其他证据、manifest 或 HANDOFF；本轮只写了 `judge/verdict.json` 与本报告。

**manifest 复核结论：FAIL（3 项 manifest 数据/引用错误 + 1 项终态口径）。产品侧维持 §6 PASS。**

## 8 manifest 复核第二轮（2026-12-26 03:53 +08:00，HEAD `481e1160`）

### 8.1 结论

**PASS（0 MUST_FIX）** —— 首轮 4 项 MUST_FIX 全部独立核实闭合；新 manifest 的字段/哈希/引用与工作树、保存 run JSON、日志一致；产品树仍冻结在 `2963792b`。仅余约定的 PASS 后非 MUST_FIX 收尾（终态 docs 回填 → 指向新 docs 提交重生成 → 提交 manifest + judge 两文件），已在 verdict notes 明确允许。

### 8.2 首轮 MUST_FIX 闭合核对

| 项 | 状态 | 本轮独立核对（实际看到） |
|---|---|---|
| MF-M1 | ✅ 已闭合 | 新 manifest `ci.ui_history = [(51798604949,30,1),(51810139959,31,1)]`；来源 run JSON：`ui-targeted-final-run.json` id 51798604949/run_number 30/attempt 1/head 717d7b1e/failure，`ui-targeted-5c796aec-run.json` 51810139959/31/1/5c796aec/failure；生成器已从 run JSON 读取（非硬编码）。 |
| MF-M2 | ✅ 已闭合 | criteria `ci-ui-final` evidence[2] 与 `task-t11` evidence[1] 现均为 `evidence/v3-M8-11/ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`（存在，含 Executed 45 tests, with 0 failures / ** TEST SUCCEEDED **）；全部 criteria evidence（含 glob）均存在，无死链。 |
| MF-M3 | ✅ 已闭合 | criteria `ci-verify-fast-docs-g37.detail` 现为「logic 1723/0（当时基线 1717；执行 1723 条）」；#31 保存日志 `verify-fast-bd97e02c--5_Core_Domain...txt` 实为「执行 1723 条测试（基线 1717）」；`verify_fast_docs_g37.note` 不再写基线 1723。 |
| MF-M4 | ✅ 已闭合 | HANDOFF 改为「交付收尾中 / T12 进行中」，明确「在 manifest 复核 PASS 前不写 T12 完成/无未完成项」；T12 标 `[进行中]`；README §9 / plan 末行仍未写 manifest 最终 PASS。 |

### 8.3 新 manifest / git 核对

- HEAD `481e1160`（C4）；`git show --stat 481e1160` 仅 manifest + judge 两文件；工作树无 tracked 改动；C3 `5a26d3f9` 仅 HANDOFF。
- `docs 12` + `files 436`：全部存在、sha256/bytes 与工作树逐字节一致（Python 重算）；实际文件 436=436；无 judge/manifest 混入 files；`HANDOFF.md` 哈希 `a5600600…` 与 `5a26d3f9:docs/dev/HANDOFF.md` 一致。
- `docs_evidence_commit=5a26d3f9`（C3，docs-only）；`post_product_commits=[5a26d3f9, 9f370cfb, ff5e88f1, 41ebe6cd]`，与 `git log 2963792b..HEAD` 相比仅不含当前 HEAD `481e1160`（自引用限制，如实、可接受）。
- `git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空（产品树仍冻结 `2963792b`）。
- 维持上轮独立核实（未重跑）：UI 45/0/`TEST SUCCEEDED`、r11 44/1 + r12 44/45 失败历史；IPA 6,819,235 B / sha `fb7cce37…` / 主二进制 `39acc759…`（22,746,536 B）=r12 / audit 16/16；verify-fast #30–#34 元数据与保存 run/jobs/日志一致（#32 失败保留、#34 基线 1723、#31/#33 基线 1717）；真机 r13/r12 状态 2712 files / 54,518,880,827 B；`kb.py check` 22 张；无未填占位符。

### 8.4 允许的 PASS 后非 MUST_FIX 收尾（已在 verdict notes 明示）

1. 把 README §9、`docs/dev/v3-M8-11-plan.md` 末行、HANDOFF 写为最终终态（PASS 时间与真实顺序：r13 发群 03:37 → 实质裁判 PASS 03:43 → C1 docs/evidence `ff5e88f1` → C2 manifest `9f370cfb` → 首轮 manifest 复核 FAIL → 修复 C3 `5a26d3f9`/C4 `481e1160` → manifest 复核 PASS）。
2. 用指向新 docs 修复提交的参数重生成 manifest，提交 `manifest.json` + `judge/` 两文件（含本轮 PASS verdict/notes）。
3. 预期与 HEAD `481e1160` 版本的差异仅限：`generated_at`、被改 docs（plan/HANDOFF）与 files（README，属 files 列表）的哈希、`judge` 字段（含新 notes）、`post_product_commits`、`docs_evidence_commit`；不得改 `2963792b` 产品树。最终提交后裁判可只读核对 diff；若出现其他字段变化需再复核。

### 8.5 说明 / 限制

- 当前 HEAD `481e1160` 的 manifest 的 `judge` 字段仍是首轮 FAIL（verdict.json 在本轮更新前被 C4 如实提交为 FAIL）；这是约定的 PASS 后重生成步骤，非剩余 MUST_FIX。
- 未修改 manifest、docs、源码、其他证据；本轮只写了 `judge/verdict.json` 与本报告。
- 未联网、未操作手机、未重跑 iOS/UI；沿用保存的 run/jobs/日志、本地哈希与只读校验。

**manifest 复核第二轮结论：PASS（0 MUST_FIX）。首轮 MF-M1/M2/M3/M4 全部闭合；产品侧维持 §6 PASS。**

## 9 最终 manifest 只读 diff 确认（2026-12-26 03:56 +08:00，HEAD `fe6fc479`）

### 9.1 结论

**FAIL（1 项 MUST_FIX）** —— C6 最终 manifest 的字段/哈希/diff 与产品树全部独立核实通过；但 C5 终态文档 `docs/dev/HANDOFF.md:8` 把最终 manifest 的 `docs_evidence_commit` 误写为 `5a26d3f9`（应为 `f7eb4958`，C5），属事实错误，按本轮要求记 MUST_FIX。

### 9.2 实际核对（通过项）

- C4→C6 manifest 深度 diff：16 个叶子差异，全部在允许字段：`generated_at`、`docs[4]`（plan）、`docs[6]`（HANDOFF）、`files[0]`（README）的 bytes/sha256、`docs_evidence_commit`、`judge.verdict/must_fix/notes`、`post_product_commits`（4→6 条）；无越界字段。
- `docs 12` + `files 436`：全部存在、sha256/bytes 与工作树一致；实际 436=436；无 judge/manifest 混入。
- `criteria` evidence（含 glob）无死链；`judge.verdict=PASS`、`must_fix=[]`；`ui_targeted` 45/0/`test_succeeded=true`、`plan` 45/6 类；`ui_history=[(51798604949,30),(51810139959,31)]`；`docs_evidence_commit=f7eb4958…`（C5，对象存在）；工作树 manifest==HEAD manifest。
- `git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空；`git status --porcelain` 无 tracked 改动（HEAD `fe6fc479`）。
- HANDOFF/README §7/§9/plan 末行已如实写「实质 PASS 03:43 → manifest 复核 PASS 03:53」与 T1–T12 全完成；无未填占位符。

### 9.3 MUST_FIX

**MF-M5（终态 HANDOFF 事实错误）**
- 证据：`docs/dev/HANDOFF.md:8` 写「C6（最终 manifest，docs_evidence_commit=5a26d3f9 的终态 docs C5）」。最终 manifest 实际 `docs_evidence_commit=f7eb495895b728bbdf3654a3c6a101d41ae2bb36`（C5 `f7eb4958`）；`5a26d3f9` 是 C3（HANDOFF 进行中）。同文件 `:26` 与 `:32` 写「C6，docs_evidence_commit=C5」，三者相互矛盾。
- 为何必须：终态 HANDOFF 对最终 manifest 的引用必须真实；错误 hash 会误导复核者到 C3 而不是 C5。HANDOFF 在 manifest 的 docs 哈希内，修正后必须重生成 manifest。
- 最小闭合：把 `HANDOFF.md:8` 的 `5a26d3f9` 改为 `f7eb4958`（或删去括号内 hash，只写 C5）→ 提交 docs 修复 → 用新 docs 提交参数重生成 manifest → 提交 manifest + judge（含本轮 FAIL 判决）。修后其余结论不变，只需只读确认该修复。

### 9.4 说明 / 限制

- 本轮唯一问题为上述文档事实错误；C6 manifest 自身字段、哈希、diff 与产品树均无别的 MUST_FIX。
- 因本轮 judge 两文件更新且 HANDOFF 将改，manifest 的 docs 哈希与 judge 字段需再随新提交重生成（属修复的一部分）。
- 未联网、未操作手机、未重跑 iOS/UI、未修改 manifest/docs/源码；本轮只写 `judge/verdict.json` 与本报告。

**最终 manifest 只读确认结论：FAIL（1 项 MUST_FIX：MF-M5 终态 HANDOFF 的 docs_evidence_commit 写错）。除此之外的 manifest diff/哈希/字段/产品树/终态顺序全部核实通过。**

## 10 最终确认（2026-12-26 03:57 +08:00，HEAD `cdc9e28d`）

### 10.1 结论

**PASS（0 MUST_FIX）** —— MF-M5 已独立核实闭合；C7 修复后 HANDOFF 的 `docs_evidence_commit` 与短哈希引用同 manifest 一致，未发现新的引用/事实错误；C8 manifest 的 docs/files 哈希与工作树一致、产品树零差异、tracked 干净。

### 10.2 实际核对

- **MF-M5 闭合**：`docs/dev/HANDOFF.md:8` 现为「C5 `f7eb4958`（终态 docs + judge 第二轮记录）→ C6 `fe6fc479`（manifest，docs_evidence_commit=f7eb4958）→ 最终只读确认发现 HANDOFF 一处引用错误（MF-M5）→ 本 docs 修复（C7，manifest 的 docs_evidence_commit 指向它）并重生成 manifest 提交」；不再有 C6 指向 `5a26d3f9` 的错误。
- **全文引用**：HANDOFF 的 `docs_evidence_commit`/短哈希引用（`:8/:26/:32/:43/:54/:59`）与提交链一致：C3 `5a26d3f9`、C4 `481e1160`、C5 `f7eb4958`、C6 `fe6fc479`、C7 `7389f6d9`；并注明最终判定与 `docs_evidence_commit` 以 `verdict.json` 最新记录与 `manifest.json` 字段为准。
- **manifest**：`docs_evidence_commit=7389f6d93a6e0a8f859d66c95147a5426f2b3d24`（C7，commit 对象存在，docs-only）；docs 12 + files 436 全部存在、sha256/bytes 与工作树一致；实际 436=436；无 judge/manifest 混入；HANDOFF 哈希匹配；criteria evidence（含 glob）无死链；`ui_targeted` 45/0/`test_succeeded=true`、plan 45/6 类；`ui_history=[(51798604949,30),(51810139959,31)]`；工作树 manifest==HEAD manifest。
- **git**：`git diff --name-only 2963792b..HEAD -- ios-v3/ ios/` 为空；`git status --porcelain` 无 tracked 改动；C7 仅 HANDOFF，C8 为 manifest + judge 两文件（无产品改动）。
- **当前 manifest 的 judge 字段**仍为 `FAIL / [MF-M5]`，是 C8 对上轮判决的如实记录；将按允许的最终重生成写入本轮 PASS verdict/notes。

### 10.3 允许一次最终 manifest 重生成（非 MUST_FIX）

- lead 按**同一 docs（C7，`docs_evidence_commit=7389f6d9`）**重生成 manifest，写入本轮 PASS verdict/notes，并提交 `manifest.json` + `judge/` 两文件。
- 预期与 HEAD `cdc9e28d` 版本的差异仅限：`generated_at`、`judge`（verdict FAIL→PASS、must_fix `[MF-M5]`→`[]`、notes）、`post_product_commits`（生成时 HEAD=`cdc9e28d`，新增 C8 `cdc9e28d`；不含包含新 manifest 的下一提交，属自引用限制）；docs/files 哈希与 `docs_evidence_commit` 不变。
- 该重生成**不需要再送一轮复核**；完成后裁判可只读核对 diff。

### 10.4 限制

- 未联网、未操作手机、未重跑 iOS/UI；未修改 manifest、HANDOFF、源码或其他证据；本轮只写 `judge/verdict.json` 与本报告。

**最终确认结论：PASS（0 MUST_FIX）。MF-M5 闭合；最终 manifest 复核（含 C7 修复）通过。**


