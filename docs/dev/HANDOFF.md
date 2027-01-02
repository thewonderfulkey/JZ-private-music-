# HANDOFF · v3-M8-26（2027-01-02 14:5x，HEAD 0c2c60e2，分支 fix/m811）

## 0 一句话状态
本轮目标：T123 下载 Tab 首屏分页；T124 同名歌曲身份两类问题（老板 13:25 更正）；T125 修复前先定范围规则入库。完成度：T125 完成；T123 已落码待最终 UI/真机/证据/Release；T124 已按两类问题重做主提交并完成本地验证，待最终 UI/真机/证据/Release。**r73 已构建成功**（2.5.28 (35)，产品提交 `0c2c60e2`）；verify-fast #126 success（logic 2038/0）；旧 r72（15786916，T124 第一轮错误方向）作废；ui-targeted #114（53258943671，scope DownloadsUITests FavoritesUITests）交接时仍在进行中；老板真机未验；Release v2.5.28 未建。

## 1 本轮目标与非目标
- 要做什么：完成 T123 下载 Tab 681 首分页（首屏 8→每拍 +4 补到 80→滑到底/继续加载 +24）；完成 T124「同一歌手跨语言/括号别名 + 同一录音 = 同一首」与「歌手类似/同名同封面但不同歌手或不同版本 = 两首」两类身份问题，覆盖搜索/收藏/补源/缓存/下载/封面；把老板 13:46 的「修复前先判断小实例还是一类问题」规则写进知识库/AGENTS/skill。
- 明确不做：不硬编码 LilaS/Avid 特判；不改识曲单向 verdict 候选口径；不改播放 reducer 语义；不改下载主流程/状态机/文件记录格式；不改搜索排序/完整度择优口径；不动旧线 `ios/`；`ShareCopy.cardHint` 遗留文案下轮；T102/T104 已取消；T119/T121 特定两行是不同版本/录音（保留两行，同歌手别名同录音的合并由 T124 覆盖）。

## 2 任务台账（逐项，不得省略）
- [进行中] **T123 下载 Tab 打开延迟（681 首）** — 改动：JZCore `DownloadPaging.swift`/`DownloadQueries.displayOrdered`、`DownloadsScreen` 窗口渲染/`DownloadLoadMoreRow`/懒挂载/去行级 `.id`/定位扩窗、`DownloadHeaderContainer.swift`、DEBUG demo `JZ_DEMO_DOWNLOAD_COUNT=681`、`DownloadPagingTests` 6、`DownloadsUITests.testLargeLibraryPagingFirstFrameAndLoadMore`、G36 R16；验证：WSL 2038/0、gates 34+34、verify-fast #126 logic 2038/0；证据：`evidence/v3-M8-26/`、`docs/dev/v3-M8-26-plan.md`、KB-0062；阻塞：ui-targeted #114 待结果（旧 run 53242419202 为 15/1 footer 竞态，旧单用例 53250477329 卡启动已取消，不能算证据）；r73 真机未验。
- [进行中] **T124 同名歌曲身份两类问题** — 改动（`0c2c60e2`）：`Identity.swift`（singerMatches 别名组/转写/换序/括号别名/role 词过滤/条目覆盖、`classifyVersion(title:album:)`、对称 `sameRecording`、严格 `sameRecordingExactTitle`、移除 `bridgedByTitleAndAlbum`）、`IdentityBaseTitle.swift`（拆文件）、`DisplayedTrack.swift`、`IdentityPolicies.swift`、`SearchEngine.swift`、`LibraryModels.swift`、`LibraryStore.swift`、`FavoriteModel.swift` + 9 处心形调用点、`SearchRescue.swift`、`StreamEngine.swift`、`CoverRules.swift`、`LocalDedupe.swift`；测试 +9；G38 闸/考试；KB-0063 更正、KB-0064 新增；需求文档与计划更新；验证：WSL 2038/0、gates 34+34、verify-fast #126 logic 2038/0；证据：`evidence/v3-M8-26/identity/`、`local/`、`ci/`；阻塞：ui-targeted #114、r73 真机未验、双裁判/Release 未做。
- [完成] **T125 修复前先定范围：小范围实例问题 vs 一类问题（规则入库）** — 改动：`docs/knowledge/paths/KB-0064-fix-scope-instance-vs-class.md`、`docs/knowledge/index.json`、`AGENTS.md` §0-H、`~/.dsh/skills/private-music-dev-loop/SKILL.md`；验证：`kb.py check` 64 张通过、G37 通过；证据：KB-0064、index 64 张；老板 13:46 原话已落卡；T124 已按此规则重做。
- 其余 T1–T122 均为历史完成项，未变（完整累计台账见 handoff_library/handoff_tasks）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **查 ui-targeted #114**（head 0c2c60e2，run 53258943671，scope DownloadsUITests FavoritesUITests；交接时 in_progress）。绿 → 取日志/JSON 存 `evidence/v3-M8-26/ci/ui-targeted-114-{run,jobs}.json` 与 `ci/logs-ui-114/`；确认 16 条 DownloadsUITests（含 681 首新用例）+ 4 条 FavoritesUITests 全部 PASS。红 → `python .tmp-m825/ci.py logs 53258943671 --out .tmp-m826/ci-ui-114` 看失败；测试-only 可改则改后重派受影响 scope；若是产品 bug 回快内环（按 KB-0064 先归类）。旧 run 53242419202 的 15/1 仅历史；旧 53250477329 已取消。
2. **发 r73 到飞书交付群**（老板手机离线，需老板装 r73 验证）：`python tools/notify/lark.py --title "JZ 音乐 2.5.28 (35) r73 待测试包（iOS 未签名 IPA）" --body <含 T123/T124 测试要点、产品提交 0c2c60e2、sha256 69521a00817136a6087553156576b17bffcc00ae165998364415abf7db555a1c、参考 manual-test-r73.md> --file evidence/v3-M8-26/ipa/fast-ipa-0c2c60e2/out/JZ-Music-v2.5.28-0c2c60e-r73-ios-unsigned.ipa --name "JZ-Music-v2.5.28-35-r73-ios-unsigned.ipa" --note`；用 `python tools/notify/lark_fetch.py oc_7415e1f3f566578d75b858996e5b39e8 --limit 4` 复核；记录 `evidence/v3-M8-26/delivery/group-send-r73.md`。未发群前不要声称已发。
3. **等老板 r73 真机录屏/截图**：T123 681 首切下载 Tab 首屏无明显延迟、滑到底/继续加载 +24、搜索/全选/左滑/长按；T124 收藏两行 LilaS 是按同一录音别名合并还是不同版本保留、QQ/NetEase/Live 各自播放/下载不互串、搜索 LilaS 的合并/保留、收藏心形同步。收到后逐帧核对，写 `evidence/v3-M8-26/device/r73-manual-verification.md` + `device/r73-manual/`，回填 README/manifest/CHANGELOG/RELEASE。
4. **证据收尾**：`evidence/v3-M8-26/scripts/build_manifest.py` 已写好但尚未运行（constants: PRODUCT 0c2c60e2, r73, verify #126, UI #114; 目前 manifest 尚未生成）。先补齐 UI 日志/真机证据/Release 文档，再 `python evidence/v3-M8-26/scripts/build_manifest.py`；CHANGELOG/README/RELEASE/QUICKSTART/FAQ/ARCHITECTURE/ios-v3 README 的 2.5.28/r73 文案已改但**未提交**，其中 UI 结果/真机/Release 段仍是占位/待回填；`evidence/v3-M8-26/README.md`、`delivery/release-notes.md`、`manual-test-r73.md` 待按最终结果更新（release-notes 里 ui-targeted #114 仍写“结果回填中”）。
5. **双裁判**：UI/真机/证据齐后起两个全新只读 subagent（证据对账 + 功能；prompt 参考 `evidence/v3-M8-25/judge` 与 `tools/dev/judge-v3.md`；round FAIL 就修再跑），保存 `evidence/v3-M8-26/judge/verdict-{evidence,functional}.json`；功能裁判必须核对两类身份规则（别名同录音合并、不同歌手/版本分开）与 T123 用户路径。
6. **Release v2.5.28**：r73 fast-ipa 已 success（#73 / run 53258937691，audit 17/17），产品未变不重出包；参考 `.tmp-m826/create_release.py` 改 tag/name/IPA 路径/notes（只挂 r73 IPA；上传用 `rel["upload_url"]`；记录 `delivery/github-release.json`）；docs/evidence commit + push main（产品提交 `0c2c60e2`）；飞书交付群发最终 r73 同一包并复核；台账 T123/T124 标 done。
7. 每做一项更新台账/KB/证据；上下文 >65% 再次交接。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；HEAD `0c2c60e2`（已 push；main 仍是上一版交付，待最终 push）。
- 本轮提交链：23a44e54(T123 WIP) → 5068d14a → 716ae517(T124 第一轮) → d6c3d91e → 55c186c8 → b1154f2a/fffdda6e/189ff7aa/ae97826a/2b9fe560/66c52c39/458f088c/6acbd56b → `15786916`（版本 2.5.28 (35) + T124 第一轮别名测试，r72 作废）→ `0c2c60e2`（T124 两类重做 + G38 + KB-0064 + 需求/计划 + 测试）。
- 版本 **2.5.28 (35)**；r73 已构建：`evidence/v3-M8-26/ipa/fast-ipa-0c2c60e2/out/JZ-Music-v2.5.28-0c2c60e-r73-ios-unsigned.ipa`，10,790,229 B，sha256 `69521a00817136a6087553156576b17bffcc00ae165998364415abf7db555a1c`，audit 17/17；fast-ipa #73 success。旧 r72（15786916）作废，绝不交付。Release v2.5.28 未建。
- **未提交 tracked 改动（不要丢）**：`README.md`、`CHANGELOG.md`、`docs/README.md`、`docs/ARCHITECTURE.md`、`docs/QUICKSTART.md`、`docs/RELEASE.md`、`docs/FAQ.md`、`ios-v3/README.md`、`docs/dev/HANDOFF.md`。
- **新未跟踪 evidence**：`evidence/v3-M8-26/`（README、manual-test-r73.md、scripts/build_manifest.py、local/*、ci/verify-fast-126-*、ci/fast-ipa-73-*、ipa/fast-ipa-0c2c60e2/*、identity/*、delivery/release-notes.md）。
- 手机：离线在老板手里；r73 未装；真机项全部未验。`.tmp-m825/ci.py`、`.tmp-m826/` 为 CI/证据脚本（未跟踪）。

## 5 已验证据 / 判据
- 本地：WSL **2038 tests / 0 failures**（`evidence/v3-M8-26/local/swift-test-0c2c60e2.log`，46.026s）；gates **34 道闸 + 34 场考试 = 68 项全绿**（`local/gates-0c2c60e2.log`，608.8s；含新增 G38 考试/真实仓库）；`kb.py check` **64 张**（`local/kb-check.log`）；适配器 CI job success。
- CI（head `0c2c60e2`）：verify-fast **#126**（run 53258932297）success，gates/adapters/logic 全 success，logic **2038/0**（`.tmp-m826/ci-verify-126/`）；fast-ipa **#73**（run 53258937691）success → r73（audit 17/17）；ui-targeted **#114**（run 53258943671，scope DownloadsUITests FavoritesUITests）交接时 in_progress——**未验**。
- 真机：r71（M8-25）已验，保留在 `evidence/v3-M8-25/device/`；**r73 真机未验**。
- 独立裁判：本轮**未做**（Manifest 尚未生成/真机未验前不跑）。
- 身份真实只读元数据：`evidence/v3-M8-26/identity/`（QQ/网易各 2 次只读搜索，原始 JSON + README + 公开来源；含 QQ 0002Jztl3eJKu0 原版 245s / 网易 1924858507 原版 246.294s / Live album 搜索）。
- 旧 r72 的 verify-fast 53252509624 / fast-ipa 53252515817 success 为作废代码，不作为证据。

## 5b 本轮 KB
- 开工查过：T123 查 KB `下载 延迟`/`分页`（KB-0018/0026/0049）；T124 查 KB-0063 与 KB-0051/0028/0009；T125 是老板新规则。
- **KB 本轮：已更新 KB-0062、KB-0063、KB-0064**（T123 首屏分页 KB-0062；KB-0063 更正为身份两类问题并把上一版错误方向记入无效尝试；KB-0064 新增修复前先定范围规则；`AGENTS.md` §0-H 与 `private-music-dev-loop` skill 同步）。
- 校验：`python tools/dev/kb.py check` 通过（G37）；index 64 张；需求文档与 `docs/dev/v3-M8-26-plan.md` 已更新。
- 老板推翻/旧卡更正：KB-0063 原地更正并追加 changes，未删历史；KB-0064 新增。

## 6 允许改 / 未动文件 / 风险
- 允许改：T123 下载页渲染/分页层 + G36 R16 + 对应测试/文档/证据/KB；T124 身份原语（Identity/IdentityBaseTitle/IdentityPolicies）及其消费面（SearchEngine/SearchRescue/StreamEngine/CoverRules/LocalDedupe/LibraryModels/LibraryStore/FavoriteModel + UI 心形调用点）、需求/计划/KB/证据、G38/README/run_all。
- 未动：播放 reducer 语义；下载主流程/状态机/记录与文件语义；下载组序；搜索排序/完整度择优；识曲单向候选口径；下载文件格式；旧线 `ios/`；`ShareCopy.cardHint`（下轮）。
- 必须处理的风险（都已入台账）：**T123** UI #114 待绿 + r73 真机下载 Tab 体验；**T124** r73 真机两行 LilaS 各自/合并验证、搜索/收藏结果确认。风险建议：新会话先查 UI #114，再发 r73 发群并等老板录屏；真机不通过时按 KB-0064 先判断实例/一类再修，不写成 residual 放过。旧 r72 绝不交付。

## 7 新会话第一件事（≤3 条，可直接执行）
1. `python .tmp-m825/ci.py info 53258943671` 查 ui-targeted #114；绿则取日志/JSON 入 evidence，再发 r73 到交付群（manual-test-r73.md 给老板）；红则取日志修测试/产品后重派。
2. 收到老板真机录屏后逐帧核对 T123/T124，写 `evidence/v3-M8-26/device/r73-manual-verification.md` + 帧；重建 `evidence/v3-M8-26/manifest.json`；做双裁判 → Release v2.5.28 → push main → 飞书群最终包 → 台账 T123/T124 done。
3. 上下文再 >65% 自动交接；交接前更新台账/KB/证据。

## 8 旧会话 goal 状态
- goal：`goal-f0ff18e8-17a1-4122-bfbf-8a5e58943fbf`（active）；由 handoff_submit 提交时暂停；旧会话只收尾、不自动续跑。上一会话 goal 已 paused，无并行活跃会话。新会话开工前确认旧 goal phase=paused / activation=disarmed。
