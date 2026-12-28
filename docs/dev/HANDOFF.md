# HANDOFF · v3-M8-20 / 2.5.20 (23) r36 最终交付（2026-12-29 00:5x，产品 HEAD cab98faf）

## 0 一句话状态
本轮目标：① 把最新 iOS 包发飞书群；② 最新重构版推 GitHub main 并重写仓库展示（README + 架构图文 + 文档）；③ GitHub Release 只发 iOS IPA；全程聚焦 iOS，不发布 Android/Windows。**老板 23:34 追加 T60**：下载 Tab 搜索要像收藏页一样顺滑、点搜索不隐藏头图/图标，直接搜。
完成度：**产品修复全部完成**——T60 修复 `6f58b89c`（删 `if !focus.wrappedValue`）+ 测试-only `cab98faf`（UI 用例适配键盘遮挡/AX 超时）；最终包 **r36 = 2.5.20 (23)** 已产出并审计 16/16、已签名装真机并验证三态搜索；本地 gates 66/66；**verify-fast #68 success、fast-ipa #36 success、ui-targeted #63 4/0（收藏页）**；**ui-targeted #64 在 6f58b89c 上 13/15 通过 + 2 failures → 测试-only `cab98faf` 只改这 2 条 → ui-targeted #67（run 52342436304，head cab98faf，2 方法）2/0 success（合计 DownloadsUITests 15/15）**；证据包/文档已切 r36 并写好双裁判请求、**manifest 已生成并按证据裁判修正重建（132+ files / 13 criteria；judge_evidence 待 PASS 后填入）**；功能裁判 round2 **PASS**；证据裁判首轮 round2 FAIL（请求/文档/路径残留）已修、重审中；**docs/evidence 提交、main、Release v2.5.20、发群、最终复核未完成**。

## 1 本轮目标与非目标
- 要做什么：发最终包到飞书群；GitHub main 更新到最新 iOS v3 重构线；重写 README 与仓库入口文档（含架构图/真机拼图）；GitHub Release 只上传最终 r36 IPA；更新仓库 About；T60 搜索交互对齐收藏页。
- 明确不做：不更新/不发布 Android/Windows；不改导入产品口径（老板 21:30 选 B）；不改播放/搜索/网络/音频/导入引擎；不删旧分支/旧文档（旧端文档只加历史存档头注）；不改用户 680 首库。

## 2 任务台账（逐项，不得省略）
- [完成] M8-19 T54a–T54f：头部滚动收缩共享化 + 发现榜单/详情/收藏/下载移植 + G36 锚点/红例 + DiscoverUITests；提交 `e9faaa70`。
- [完成] M8-19 T54/T55 真机与导入验证：r32 真机截图/装回；r33 diag（`5f535d15`，asCopy:false 外部 46s 无 callback）失败；老板选 B；外部文件/Download_backup 删除授权；证据 `evidence/v3-M8-19/`。
- [完成] M8-19 功能裁判 R5 修复：`1637fe5c`（收藏页紧凑态 screen.favorites 两态 AX）；G36 锚点+红例（R15/T54 共 15 条）；`FavoritesUITests` 第 4 条；UI #63（run 52322098722）4/0；本地 gates `evidence/v3-M8-19/local/gates-1637fe5c.log` 66/66。
- [完成] M8-19 round1 双裁判 FAIL must_fix 修正：evidence README §7；删除无证 690 文件/25.50 GiB/残留 0/“同秒”（需求 §6、CHANGELOG v2.5.19、KB-0012）；KB 口径；plan T54 状态/红例 15；round1 判决归档 `evidence/v3-M8-19/judge/verdict-*-round1.json`；旧 manifest 历史快照 `manifest-round1.json` + 指针 manifest。
- [完成] **T60 需求/根因/口径**：`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4；旧 M8-7 #6 搜索聚焦折叠口径 SUPERSEDED）+ `docs/dev/v3-M8-20-plan.md`；根因=`DownloadHeaderContainer` 的 `if !focus.wrappedValue` 条件卸载头图卡/操作行（图标消失 + ~150pt 布局高度突变卡一下）。
- [完成] **T60 代码/闸/UI/版本**：`DownloadsScreen.swift` 删除焦点条件（`DownloadHeader`/`DownloadActionBar` 始终渲染，焦点只给 `.focused`/`.onSubmit`/清焦点）；`DownloadHeader.swift` 注释；G36 R15/T60 锚点 + 2 条红例 + `TEST_NAMES` 新用例；`DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`；Version 2.5.19(22)→2.5.20(23)；产品提交 `6f58b89c` 已 push。
- [完成] **T60 本地/CI/真机**：本地 gates 66/66（`evidence/v3-M8-20/local/gates-6f58b89c.log`，600.4s）；G36 exam PASS；verify-fast #68（run 52329191330，head 6f58b89c）success（gates 66/66、logic 1823/0、adapters 39/0）；fast-ipa #36（run 52329205376）success → r36 IPA 6,960,575 B / sha256 7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df / main 23,070,256 B a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2 / audit 16/16 / 2.5.20 (23)；真机 r36 已装（`evidence/v3-M8-20/device/install-r36-sign.log` 23:54:28 Installation succeed + launched）；三态搜索截图/录屏/收藏页对照/输入过滤/回顶恢复齐（`device/r36-*.png`、`r36-t60-downloads-search.mp4` + `contact.jpg`）。
- [完成] UI #64 失败定位 + 测试-only 修复 `cab98faf`：UI #64（run 52329198664，head 6f58b89c）15 tests/2 failures（旧搜索过滤用例在头部保留+键盘下等结果行被挤出可视区；新用例初始加载中 `search.tap()` 触发模拟器 AX `kAXScrollToVisible` 超时 kAXErrorCannotComplete）→ 测试改为坐标点搜索 + 输入后点键盘外收键盘再断言过滤行/头部保留（产品代码未改）。G36 改后仍 PASS（`local/g36-after-testfix.log`）。
- [完成] **UI #64/#65/#66/#67 闭环**：UI #64（run 52329198664，head 6f58b89c，DownloadsUITests）15 tests / 2 failures（旧搜索过滤用例在头部保留+键盘下等结果行被挤出可视区；新用例初始加载中 `search.tap()` 触发模拟器 AX `kAXScrollToVisible` 超时）→ 测试-only `cab98faf` 只改这两条（坐标点搜索 + 输入后点键盘外收键盘再断言；产品未改）→ UI #65（52339393696）runner 排队 15 分钟 cancelled；UI #66（52342298929）全类重跑在我方确认 runner 后取消（改增量）；**UI #67（run 52342436304，head cab98faf，scope 2 方法）= success：Executed 2 tests, with 0 failures / TEST SUCCEEDED，含 testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent + testSearchKeepsHeaderBannerAndActionBarLikeFavorites**（`ci/ui-targeted-67-*.json`、`logs-52342436304/`）。#64 的 13 条通过 + #67 的 2 条 = DownloadsUITests 15/15 在当前产品（6f58b89c）通过。
- [完成] **M8-20 证据/文档**：`evidence/v3-M8-20/`（README、scripts `fetch_ci.py`(curl 版)/`fetch_fast_ipa.py`/`publish_github_release.py`(已修硬编码 sha，版本读 Version.xcconfig)/`send_lark_record.py`/`build_manifest.py`、ci/local/device/ipa/judge/delivery）；README/QUICKSTART/RELEASE/FAQ/docs README/ARCHITECTURE/images README/ios-v3 README 全切 r36/2.5.20；CHANGELOG 顶部 v2.5.20 条目；v3-M8-20-plan、v3-M8-19-plan §6 更新；KB-0034/0035/0012 更新（kb.py check 35 张通过）；README 本地链接检查 0 坏链（`.tmp_assets/check_readme_links.py`）。
- [完成] **manifest（裁判前）**：已运行 `python evidence/v3-M8-20/scripts/build_manifest.py` → `evidence/v3-M8-20/manifest.json`（files=117，criteria=13；judge 字段暂 null；files 覆盖 ci/local/device/ipa/scripts/README/judge 请求/delivery notes）。
- [进行中] **双裁判 round2**：功能裁判 **PASS**（`verdict-functional-round2.json`，0 must_fix）；证据裁判首轮 FAIL 5 项（请求/文档残留 + R7 清理口径）已修并归档 `verdict-evidence-round2-fail1.json`，第二次 FAIL 2 项（manifest R3 的 #63 路径应为 EV19 而非 EV）已修并重建 manifest（132+ files）；现重审中（judge-evidence-3）。流程要求：用 `subagent` 并行起两个独立 Agent（不参与实现），分别读 `evidence/v3-M8-20/judge/judge-request-evidence.md` / `judge-request-functional.md` 并严格照做；只写 `evidence/v3-M8-20/judge/verdict-evidence-round2.json` / `verdict-functional-round2.json`；必须双 PASS（0 MUST_FIX）；若有 must_fix → 修文档/证据（不改产品除非硬缺陷）后重请；复制裁决到 `evidence/v3-M8-19/judge/verdict-*-round2.json`。
- [待执行] **交付**：① 确认 `evidence/v3-M8-20/delivery/` 无 `lark-send.json`/`github-release.json`；② git add 仅本轮相关 docs/evidence（不要加 `.tmp*`、`--help/`、无关 untracked）→ commit（docs/evidence，`[skip ci]`）→ 核对 `git merge-base --is-ancestor f0c4fb49 HEAD`（remote main 仍 f0c4fb49；若为真 `git push origin HEAD:main` fast-forward；否则停下处理）→ `git ls-remote origin main` 核对；③ Release：`python evidence/v3-M8-20/scripts/publish_github_release.py --tag v2.5.20 --target <main HEAD> --ipa evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa --notes evidence/v3-M8-20/delivery/release-notes.md`（脚本断言 tag 与 Version.xcconfig 2.5.20 一致、只上传 1 个 IPA、更新 About、写 delivery/github-release.json）；④ 发群：`python evidence/v3-M8-20/scripts/send_lark_record.py --title "JZ 音乐 2.5.20 (23) r36 最终包" --body-file evidence/v3-M8-20/delivery/lark-note.txt --file evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`（写 lark-send.json/lark-fetch-after-send.txt；末尾应 `verified: True`）；⑤ 回填 README §7/evidence README §7/HANDOFF/plan §6 终态 → 重建 manifest（含 verdicts+delivery）→ final docs commit + push fix/m811 + push main（fast-forward）→ 终核（git ls-remote、GitHub API release assets 仅 1 IPA、README raw、About、lark_fetch --limit 6、check_readme_links.py）。
- [待执行] **收尾**：`handoff_tasks` 把 T51/T52/T53/T54/T56/T57/T58/T59/T61/T62/T63 全部标 done（含验证+证据 note；T57/T59 注明 r35 被 r36 取代、实际用 r36/verify #68/真机 r36 完成）；T49? 不相关不动；`handoff_library action=card` 更新卡片 + 关键 note；HANDOFF 终态；最终汇报（结论/依据/风险+建议；KB 判定：已更新 KB-0034/KB-0035/KB-0012，无新增卡；交付阶段未新增）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **等两位裁判 verdict**（`evidence/v3-M8-20/judge/verdict-evidence-round2.json` / `verdict-functional-round2.json`）；必须 PASS + must_fix=[]；若有 must_fix 修文档/证据后重请；PASS 后复制到 `evidence/v3-M8-19/judge/` 并重建 manifest（填入 verdicts）。
2. **交付**：docs/evidence 提交（只 add 本轮相关）→ main fast-forward（已核对 `f0c4fb49` 是 HEAD 祖先；用 `git push origin HEAD:main`）→ `publish_github_release.py --tag v2.5.20 --target <main HEAD> --ipa ...r36.ipa --notes ...release-notes.md` → `send_lark_record.py ...`（r36）→ 回填 delivery/终态文档 → 重建 manifest → final commit/push → 终核。
3. **收尾**：handoff_tasks 全部标 done（T51/T52/T53/T54/T56/T57/T58/T59/T61/T62/T63）；handoff_library card；HANDOFF 终态；最终汇报。
4. 手机在线（USB，iPhone 15 / iOS 27.2.1），r36 已装；全能签 LAN `http://192.168.2.241:8080`。设备已留在干净的下载页（`r36-13-final-clean.png`）。

## 4 当前分支 / worktree / 版本
- 分支 & HEAD：`fix/m811` @ **`cab98faf`**（已 push；`6f58b89c` 产品提交 + 测试-only `cab98faf`）；未提交：README/CHANGELOG/docs/docs/knowledge/docs/images/v3/evidence(v3-M8-19,v3-M8-20)/ios-v3/README 等（大量未提交 + 大量旧 untracked 杂物不要动）。
- 版本/构建：**2.5.20 (23)**；最终包 **r36** `evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`，6,960,575 B，sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`，main binary 23,070,256 B `a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2`；`ipa/audit-fast-ipa-36.json` 16/16；fast-ipa #36（run 52329205376）success；产品提交 `6f58b89c`。
- 被取代：r35（2.5.19 (22)，1637fe5c，未发群/未 Release/未装真机）；r32（e9faaa70，R5 作废）；r33 diag（5f535d15，2.5.20/23 一次性 asCopy:false 验证、不合并/不发布；与最终 r36 版本号相同但二进制不同，已在 evidence README/manifest residuals 说明）。
- 手机状态：r36 已装（2.5.20 (23)），库 680 首 / 45 小时 31 分 / 25 GB 完好；search 词已通过重启清空。

## 5 已验证据 / 判据
- 本地：`evidence/v3-M8-20/local/gates-6f58b89c.log` = 33 闸 + 33 场考试 66/66（600.4s）；`local/g36-gate.log` PASS；`local/g36-exam.log` 全部通过；`local/g36-after-testfix.log` PASS（test-only 后）；`local/kb-check.log` 35 张。
- CI：verify-fast #68（52329191330，head 6f58b89c）= success：gates 66/66、logic 1823/0、adapters 39/0、A-1 通过；fast-ipa #36（52329205376）= success → r36；ui-targeted #63（52322098722，head 1637fe5c，FavoritesUITests）= 4/0；ui-targeted #64（52329198664，head 6f58b89c，Downloads）= 15 tests/13 通过 + 2 failures（测试/键盘遮挡+AX 超时）→ 测试-only cab98faf → #65 cancelled（runner 排队）/ #66 取消（改增量）→ **#67（52342436304，head cab98faf，scope 2 方法）= success 2/0（合计 Downloads 15/15）**；ui-targeted #62（52314798763，head 6f5a9552）= 2/0；verify-fast #64（e9faaa70）= success。
- 真机：`evidence/v3-M8-20/device/`（r36 安装日志、r36-00..13 截图、录屏 mp4 + 联系方式表）。M8-19 列表缩放真机截图在 `evidence/v3-M8-19/device/`（r32）。
- 双裁判：M8-19 round1 FAIL（历史保留：`evidence/v3-M8-19/judge/verdict-*-round1.json`）；最终候选 r36 round2 **进行中**（请求：`evidence/v3-M8-20/judge/judge-request-evidence.md` / `judge-request-functional.md`；verdict 待写入）。

## 5b 本轮 KB
- 开工查：KB-0034/0035/0012/0026/0031/0008。
- **KB 本轮：已更新既有卡 KB-0034（T60：搜索聚焦保留头部、旧 M8-7 #6 折叠口径 SUPERSEDED、根因=条件卸载整块头部导致布局跳变/图标消失、G36 R15/T60 锚点+2 红例+UI 用例）、KB-0035（T60 注记，旧“搜索聚焦折叠”标历史）、KB-0012（删未入库备份规模与“同秒”表述）；未新增卡**。M8-19 产品轮更新 KB-0035/KB-0012。
- 交付/仓库展示/发布收尾阶段：KB 未新增（纯文档/发布整理，复用既有卡）。`kb.py check` 35 张通过。

## 6 允许改 / 未动文件 / 风险
- 允许改：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/{DownloadsScreen,DownloadHeader}.swift`、`ios-v3/UITests/DownloadsUITests.swift`、`ios-v3/App/Version.xcconfig`、`tools/gates/g36_m8_10_contracts.py`+`_test.py`、`docs/**`、`README.md`、`CHANGELOG.md`、`evidence/v3-M8-19/**`、`evidence/v3-M8-20/**`、GitHub main、Release v2.5.20、仓库 About。
- 未动：收藏页、共享 `HeaderScrollCollapseState/Observer`、`DownloadHeaderScrollPolicy`、`ImportSheet`/`LocalLibraryModel`/`DocumentPickerLive`、播放/搜索/网络/音频引擎、旧线 `ios/`、`android/`、`desktop/`、用户 680 首库。
- 风险与未知（每条给建议）：
  1. **双裁判 round2 进行中/可能 FAIL**：若 must_fix，修文档/证据后重请（不改产品除非硬缺陷）；产品/CI/真机证据已闭环（#64 13/15 通过 + 测试-only cab98faf → #67 2/0 = DownloadsUITests 15/15；verify #68 / fast-ipa #36 / 真机 r36）。
  2. **双裁判 round2 未跑**：未双 PASS 前不要提交/Release/发群；按请求跑，FAIL 则修 docs/证据后重请。
  3. **docs/evidence 未提交、main 未推**（remote main `f0c4fb49`）；先查 `git merge-base --is-ancestor f0c4fb49 HEAD` 再 fast-forward；不要强推。
  4. **r36 真机未逐帧量测搜索点击时延**（三态截图+录屏+UI 断言证明头部保留/不消失）；保留为 residual。
  5. **版本号与 r33 diag 重叠（2.5.20/23）**：已在 evidence README §8 与 manifest residuals 说明（diag 不合并/不发布/不同二进制）；Release 只发 r36。
  6. **release-notes 图片链接指向 main raw**：必须先推 main 再建 Release；`publish_github_release.py` 已修硬编码 sha（读 Version.xcconfig/实际 IPA）。
  7. **文档数字**：UI 66 条（13 类）· Core 1,823 · 闸 66/66 · KB 35 · v2.5.20 (23) · r36 6,960,575 B / 7daea03b… · 6f58b89c（测试-only cab98faf）；发群/Release 只允许 r36，禁止 r32/r35。
  8. **旧 untracked 杂物**：`.tmp*`、`--help/`、旧 archive/apk、旧 evidence 目录不要 git add。
  9. **check_readme_links.py**：`.tmp_assets/check_readme_links.py README.md docs/*.md` 当前 0 坏链；Release tag v2.5.20 链接在创建前 404，裁判请求已说明；建完 Release 再复核。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 等两位裁判 verdict（`evidence/v3-M8-20/judge/verdict-evidence-round2.json` / `verdict-functional-round2.json`）；必须 PASS + must_fix=[]；有 must_fix 修文档/证据后重请；PASS 后复制到 `evidence/v3-M8-19/judge/` 并重建 manifest。
2. `python evidence/v3-M8-20/scripts/build_manifest.py` → 起两个 subagent 按 `evidence/v3-M8-20/judge/judge-request-*.md` 跑 round2 双裁判（写 `verdict-*-round2.json`）→ 复制到 `evidence/v3-M8-19/judge/`。
3. 双 PASS 后按 §2 最后三条执行 commit/push main → Release v2.5.20 → 发群 → 回填/重建 manifest/终态提交 → 终核 → 台账 done + 卡片。

## 8 旧会话 goal 状态
- goal：无（本会话未创建 goal；自动交接由系统触发，旧会话已停）。
