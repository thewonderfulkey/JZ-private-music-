# v3-M8-7 独立裁判结论（第三轮 · 最终包 r127）

> 审查对象：分支 `v3/m5-library`，HEAD `013bac308e54f6ca930f0818094357e3f225c6ae`；增量 `27a17d5..013bac30`；请求文件 `evidence/v3-M8-7/judge/judge-request-r127.md`。
> 审查方式：只读仓库/证据/CI JSON/模拟器日志 + 核对 sha256 + 本机只读复跑（`tools/gates/run_all.py`、WSL `tools/dev/verify.sh --logic-only`）+ 少量只读 GitHub API 元数据查询。未操作手机，未改源码/测试/数据，只写本文件。
> 复核时点：2026-12-23 23:58 – 2026-12-24 00:14；**MUST_FIX-1 闭合复核：2026-12-24 00:20 – 00:26（Asia/Shanghai）**。

---

## §0 结论

**PASS（最终）。** 原 MUST_FIX-1 已闭合，无新增/未闭合项。

- 增量 `013bac30` 对症：两处修复分别对应 run #126 的两条失败；不是 workaround、没有第二真值源、没有削弱断言（只加断言）；本地 29 道闸 + 29 场考试全绿、WSL `swift test` 1688/0 + 适配器 14/0；CI run #127（attempt 2，head `013bac30`）gates / logic / simulator / ipa 全绿；simulator 150 条 UI、0 失败、0 跳过（原失败 2 条已通过）；最终包 r127 身份 / audit 16/16 / 三道出包闸全部核实。
- **MUST_FIX-1 闭合复核（工作区未提交版，2026-12-24 00:20–00:26）**：`verdict.md:5/:42/:48` 已全部改为 r127（文件名 / 6,651,335 B / sha256 `738e182e…` / `ipa-r127/` 路径；r125 标为过期历史），发群命令改指 `ipa-r127/`；`FR-TRACE.md:793` 改为「29 道闸 + 29 场考试（gates 58 项）+ logic 1688/0」；`final-note.md` 未验段补「`013bac30` 两处修复仅由 CI simulator 150 条验证（run #127），未再上真机复测」并写明 `27a17d5` 仅注释/文档；新增 `ci/run127-attempt1-jobs.json`（attempt 1：gates/logic/ipa success、**simulator cancelled**、head `013bac30`）并在 `simulator-r127/README.md` 写明归属；`device/README.md` 补 r125 过期注。复核期间 `git status --short -- ios ios-v3` 仍为空、HEAD 仍 `013bac30`（未动代码/CI/包）。
- 交付条件 C1 / C2 / C5 均闭合 → 可发最终包 `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（发群命令见 `verdict.md:48`，已指向 r127）。仅余 2 处发群前顺手改的旧文字（见 §1 S6），不影响最终包身份与交付结论。

---

## §1 MUST_FIX

### 本轮 MUST_FIX：无（原 MUST_FIX-1 已闭合，纯文档修复）

| 原 MUST_FIX-1 位置 | 复核（工作区当前内容） | 结果 |
|---|---|---|
| `verdict.md:5`（文件头） | 现为「最终包：主工作流 run #127（id `51337111541`，attempt 2，head `013bac30`）`JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`，6,651,335 B，sha256 `738e182e…`，audit 16/16，v2.5.4 build 6。r125（`27a17d5`）已过期…仅作历史证据」 | **闭合** |
| `verdict.md:42`（§4 / C5） | 现为 `evidence/v3-M8-7/ipa-r127/…r127…ipa`（6,651,335 B，`738e182e…`，audit 16/16，run #127 head `013bac30` attempt 2）；r125 明确「仅留档，不再交付」，安装/smoke 标注为 r125 真机记录 | **闭合** |
| `verdict.md:48`（§5 发群命令） | 现为 `--file evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`；前置条件改为「CI run #127 四绿 + 裁判第三轮 PASS」 | **闭合** |

### 原非阻塞建议的落实（复核）

- **S1 ✅**：`docs/requirements/FR-TRACE.md:793` 现为「29 道闸 + 29 场考试（gates 58 项）+ logic 1688/0」（与本地实测一致）。
- **S2/S5 ✅**：`final-note.md` 未验段新增「`013bac30` 的两处修复（下载搜索回车收键盘/恢复页头、空下载页保留 List 头）只由 CI simulator 150 条用例验证（run #127），未再上真机复测（真机证据仍是 r5/r7）」，并写明「行为差异仅 `013bac30` 两处修复；`27a17d5` 仅注释/文档，无行为变更；选择器/文案/离页焦点在 r7」。
- **S3 ✅**：新增 `evidence/v3-M8-7/ci/run127-attempt1-jobs.json`。我解析核对：4 个 job，均 head `013bac30`、`run_attempt=1`；gates / logic / ipa = `success`；**simulator = `cancelled`**（13:06:52Z→13:21:53Z，约 15m01s 未获 arm64 runner，与「容量取消、非测试失败」一致）；`simulator-r127/README.md` 增「归档归属」把 attempt 1 / attempt 2 / run #126 注解三者的归属写明。
- **S4 ✅**：`evidence/v3-M8-7/device/README.md:7` 已在 r125 行后补注「r125 已过期…最终包是 run #127 的 `…r127…`（见 `../ipa-r127/README.md`）…`013bac30` 的两处修复只经 CI 模拟器验证，未上真机复测」。

### 仍可顺手改（非阻塞，不影响 PASS）

- **S6**：`verdict.md:4` 的「代码提交」链止于 `98b248af/58573c16`（r125 证据入库），未列入 `b4d15ab`（只改 CI）与 `013bac30`（最终包修复）；`verdict.md:13` 仍写第三轮裁判「（待写）」。本文件写入后发群前顺手把链补成 `… → 27a17d5 → 98b248af → 58573c16 → b4d15ab → 013bac30`、把「（待写）」改成「PASS」即可。两处都不影响最终包 / 发群命令 / README 的 r127 口径。

---

## §2 增量核对表（`27a17d5..013bac30` → 两个失败点）

增量范围（只读核对）：`git diff 27a17d5..013bac30 -- ios-v3` 仅 3 个文件、`+27/-11`：`DownloadHeader.swift` +4、`DownloadsScreen.swift` 22 行、`UITests/DownloadsUITests.swift` +12（测试文件 **0 删除行**）。无 `tools/gates/**`、无 `ios/**`、无数据文件改动。

| # | run #126 失败点 | 根因（据代码/测试推演，标注为推断） | 修复（`013bac30`） | 断言是否守门 / 是否削弱 |
|---|---|---|---|---|
| 1 | `DownloadsUITests.testSearchAndArtistFilterAreBothRequired` | 搜索框聚焦时 `@FocusState searchFocused` 折叠 List 首行页头（r117 需求 §1.1 的口径）；测试输入 `yest` 后**不收起键盘**直接去点 `downloads.artistChip.all` / `downloads.artistFilter`，页头不在元素树 → 循环 6 次找不到筛选 → 断言失败 | `DownloadHeader.swift` 搜索框加 `.submitLabel(.search)` + `.onSubmit { focus.wrappedValue = false }`：回车提交即收键盘，页头（歌手胶囊/全部歌手）随之恢复；测试补 `field.typeText("\n")`，并在提交后断言「键盘收起」+「歌手胶囊恢复」再继续做「搜索 + 歌手筛选 = 并且」 | **没有削弱**：原有「搜 yest 命中 Yesterday / 其余 6 首不在」「筛选后 `downloads.search.empty`」「Yesterday 不再在」全部保留；另**新增 3 条**断言（聚焦时页头折叠、提交后键盘消失、提交后胶囊恢复）。方向与旧版 `.searchable` 的「按搜索键收键盘」一致；折叠口径与需求单 §1.1 一致 |
| 2 | `JZMusicHelperUITests.testAllFiveTabsAreReachable` | 空下载库时 `DownloadsScreen.body` 走 `Group { if items.isEmpty { emptyState } else { listContent } }`，而 `screen.downloads` 挂在 `DownloadHeader` 的头图标题上 → 空库下载页没有 `screen.downloads`，五 Tab 遍历断言失败（`JZMusicHelperUITests` 不设 demo 数据） | `DownloadsScreen.body` 直接渲染 `listContent`；`emptyState` 移进 List 作为一行（`items.isEmpty` 分支）；`emptyState` 改为 `frame(maxWidth:.infinity)` + 上下 `Spacing.xxxl`；保留原 `sections.isEmpty → noMatchState` 分支 | **没有削弱**：`testEmptyDownloadsShowsImportCallToAction` 原有「`downloads.empty` 文案 / CTA 存在 / 点开导入弹层 `/`import.pickFile` / 关闭回空态」全部保留；**新增**「空下载页也有 `screen.downloads`」。空库仍保留 List 头与 `screen.downloads`，与 r116（`c17c8602`：`DownloadHeader` 在 empty/list 分叉之外，空库也显示）一致 |

**口径对照（诚实标注差异）**：

- 冻结旧版 `ios/JZMusicHelper/Views/DownloadsTabView.swift:171-177` 也是 `Group { if items.isEmpty { empty } else { list } }`，**旧版空态并不显示头图**。所以 `013bac30` 的「空库保留 List 头」**对齐的是 v3 r116 行为**（`c17c8602` 的 `DownloadsScreen` 把 `DownloadHeader` 放在分叉之外），不是 v2.4 旧版。请求文件 §2.1 问「是否与旧版和需求单一致」，我的结论是：**与需求单 FR-DL-008（下载页主体含头图/摘要/路径/歌手胶囊）一致，与 v3 r116 一致，与 v2.4 旧版的空态布局不同**（是 v3 的回归修复，不是新增特例）；UI 判据（`screen.downloads` 在五个 Tab 恒存在）也是按 v3 契约。此差异不影响判定，但文档若写成「与旧版一致」会不实——目前代码注释与测试注释都写的是「r116 行为」，措辞正确。
- **不是 workaround / 没有第二真值源**：页头显隐仍只有 `searchFocused` 一心源（`.onSubmit` 直接改同一 `FocusState` 绑定；`onDisappear` 置 false 的 a830952 逻辑未动）；空态没有为测试另挂标识，而是恢复了真实页头；没有特判、定时器或 `TODO`。两处修复都符合「从结构上让错误写不出来」的偏好。
- **回归面**（CI #127 150 条里相关套件全部通过，见 §3）：`DownloadsUITests` 17 条（页头 96 卡/摘要/路径/歌手胶囊/搜索抽屉/工具栏导入/更多/编辑、空态、导入入口、搜索聚焦折叠、五 Tab 导航相关）全部 passed；`JZMusicHelperUITests` 1/1；`ImportMetadataUITests` 5/5；`SettingsUITests` 13/13；`SystemSurfaceUITests` 8/8；`SearchFocusUITests` 7/7。
- **测试断言没有被删**：`DownloadsUITests.swift` 的 diff 只有 12 行新增（0 删除）；其他测试文件本轮未改。
- 残留观测（非阻塞）：空下载页现在是「头图 + 空态行」的新布局，只经模拟器 CI 验证，未真机复测（真机证据仍是 r5/r7）——见 S2。

---

## §3 证据 / 数字核对

| 项 | 声称/文档值 | 我的核对 | 结果 |
|---|---|---|---|
| HEAD / 分支 | `013bac30` / `v3/m5-library` | `git log -1`；`git status --short -- ios-v3` 为空 | ✅ |
| 增量提交 | 3 文件 `+27/-11` | `git diff 27a17d5..013bac30 -- ios-v3 --stat` | ✅（与提交说明一致） |
| CI run #127 | id `51337111541`，attempt 2，head `013bac30`，四绿 | `ci/run127-run.json`：attempt=2、conclusion=success、head_sha=013bac308e54f6ca930f0818094357e3f225c6ae；`ci/run127-jobs.json` 四 job 全 `success`，head 均 `013bac30` | ✅ |
| 四 job 时长 | gates 2m45s / logic 13m03s / ipa 13m22s / simulator 123m45s | 按 jobs JSON 起止时间换算：2m45s / 13m03s / 13m22s / 123m45s | ✅ |
| attempt 1 性质 | simulator 被 arm64 runner 容量**取消**，非测试失败 | 新增 `ci/run127-attempt1-jobs.json`（head `013bac30`、run_attempt=1）：gates / logic / ipa `success`，**simulator `cancelled`**（13:06:52Z→13:21:53Z，约 15m01s）；attempt 1 整体因此标 failure（只读 GitHub API）。attempt 2 仅 simulator 在 13:30:55 重跑。**无用例失败证据** | ✅（已归档） |
| simulator 总量 | 150 UI / 0 失败 / 0 跳过 | `simulator-r127/build/v3-uitest.log`：`Test Case … passed` = 150，`failed (` = 0，`skipped` 仅 1 行且是 `appintentsmetadataprocessor` 警告；`Executed 150 tests, with 0 failures (0 unexpected) in 6511.626s`；`** TEST SUCCEEDED **`；时间窗 2026-12-23 13:43:55 → 15:32:27（与 attempt 2 simulator 13:30:55–15:34:40 吻合） | ✅ |
| 原失败 2 条已通过 | — | 日志：`DownloadsUITests testSearchAndArtistFilterAreBothRequired passed (22.524s)`；`JZMusicHelperUITests testAllFiveTabsAreReachable passed (18.683s)` | ✅ |
| 分套件 | README 表 15 套件合计 150 | 日志 `Executed` 行与表一致（44/17/10/8/5/6/12/7/13/14/3/8/1 等，合计 150） | ✅ |
| run #126 148/150 | 请求与提交说明所述 | 本地 `evidence/v3-M8-7/` **没有** r126 的 simulator 日志（只有 `ipa-r126/` 与一条 GitHub 内部错误注解），我未独立复核 148/150；不影响本轮（#127 全绿且 2 条已通过） | ⚠ 未独立复核（不影响结论） |
| 最终 IPA | `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa` | 文件存在；`Get-FileHash` = `738E182E26B3693868FE8A7FDBFF393944EE8040E3D6C364F04B8C2CD61EB0F2`；大小 **6,651,335 B** | ✅ |
| 主二进制 | `2d6cc12d…` / 22,004,816 B | zip 内 `Payload/JZMusicHelper.app/JZMusicHelper`：22,004,816 B，sha256 `2d6cc12d5683038ba7023600fbc00d42499e34617977764e79c17f4f90fa771e` | ✅ |
| 版本 | 2.5.4 build 6 | `ipa-audit-ci.json` / `ipa-audit-local.json`：App/Widget 均为 2.5.4（6），xcconfig 2.5.4（6） | ✅ |
| audit | 16/16（CI + 本地） | `ipa-audit-ci.json` 16 项全 `ok=true`、`ok:true`、`issues:[]`；`ipa-audit-local.json` 同；两份的 ipa sha 都与入库文件一致 | ✅ |
| 与 r125 不同 | r125 6,649,752 B / 主二进制 `534cb3b4…` / 21,989,752 B | 实测 r125：6,649,752 B、主二进制 21,989,752 B、sha256 `534cb3b489a25c49eff8c6f794b645180c9c856ec59d06107dd3eb1e191f643a`；`check_ipa_identity.py --new …r127… --against …r125…` → 「✅ 包内二进制与所有历史包不同」；附带：r126 主二进制与 r125 相同（符合 b4d15ab 只改 CI） | ✅ |
| fast #10 同主二进制 | 6,651,309 B，主二进制一致 | `.tmp_video_1222/fast10/out/…r10….ipa`：主二进制 **逐字节相同**（同一 sha256 `2d6cc12d…`，22,004,816 B）；IPA 本身 sha `e340e92d…`、6,651,309 B（与归档 `ipa-audit-fast-r10.json` 一致）；两包唯一 zip 条目差异是 `Metadata.appintents/extract.actionsdata`（CRC 不同） | ✅ |
| 三道出包闸 1 | `git status --short -- ios/` 为空 | 实测输出为空 | ✅ |
| 三道出包闸 2 | `013bac30` 真改 `ios-v3` 源码 | `git show --stat 013bac30 -- ios-v3`：3 文件 `+27/-11`（2 个产品文件 + 1 个 UI 测试） | ✅ |
| 三道出包闸 3 | 包内二进制与上一版不同 | 见上（`check_ipa_identity.py` ✅） | ✅ |
| 本地闸 | 29 道闸 + 29 场考试 | 本轮两次只读复跑：`✅ 全绿：29 道闸 + 29 场考试，共 58 项`（118.0s / 128.4s） | ✅ |
| 本地 logic | 1688/0 + 适配器 14/0 | WSL `bash tools/dev/verify.sh --logic-only` → `Executed 1688 tests, with 0 failures`（基线 1688，`执行 1688 条测试…0 失败`）、`执行 14 条适配器测试（基线 14），0 失败`、适配器 runner 自检通过、`✅ 判据全过` | ✅ |
| 交付诚实性：#1 路径变更 | 写明 | `final-note.md`「#1 口径调整（请知悉）」+ `verdict.md:41`；`README.md` §2 #1；数字对得上 `device/post-import/counts.json`（`import.done imported=481 dup=207 fail=0 overflow=0`） | ✅ |
| 交付诚实性：未验项 | 写明 | `final-note.md` 未验/风险段 + `verdict.md:43`（离页弃焦点、M8-6 全量回归、Files 887 限制、r5/r7 分工）+ 新增「`013bac30` 两处修复只经 CI simulator 150 条验证、未再上真机复测」 | ✅ |
| 文档一致性 | README / verdict / final-note / plan / FR-TRACE | `README.md`、`final-note.md`、`docs/dev/v3-M8-7-plan.md`、`FR-TRACE:793`（已改 29 道闸 + 29 考试）、`verdict.md:5/:42/:48`（已改 r127）与证据一致；残留 `verdict.md:4` 提交链 / `:13`「（待写）」为 S6 顺手项 | ✅（S6 非阻塞） |

> 附带核对：`27a17d5^..27a17d5` 的 8 个 `ios-v3` 文件改动逐行看均为注释（`asCopy:true` 口径统一），非注释 0 行 → 「真机包（a830952）与最终包（013bac30）行为差异仅 `013bac30` 下载页两处修复」在行为意义上成立。

---

## §4 交付条件闭合记录

| 条件 | 要求 | 核对结果 | 状态 |
|---|---|---|---|
| **C1** 主工作流四绿 | run #127（attempt 2，head `013bac30`）gates/logic/simulator/ipa 全绿；simulator 150/0/0；attempt 1 是容量取消不是测试失败 | §3 已核实：四 job success；150 passed / 0 failed / 0 skipped；两条原失败用例 passed；日志时间与 attempt 2 吻合 | **闭合** |
| **C2** 最终 IPA | `ipa-r127/` 包名/大小/sha/主二进制/版本/audit 16/16；与 r125 不同；fast #10 同主二进制；三道出包闸 | §3 已核实（含 `Get-FileHash`、zip 内主二进制独立复算、`check_ipa_identity.py`、audit 两份 16/16、`ios/` 干净、`013bac30` 真改源码） | **闭合** |
| **C5** 交付说明 | `final-note.md` 写清 #1 路径变更 + 未验项；包名/哈希与 `ipa-r127/` 一致；`verdict.md` 不再指向旧包 | `final-note.md` 的包名/大小/sha 与 `ipa-r127/` 逐字一致；#1 口径调整与未验/风险均在（含 `013bac30` 仅模拟器验证的明写）；`verdict.md:5/:42/:48` 已全部指向 r127，r125 标为过期历史 | **闭合** |

> 第二轮已闭合的 C3/C4（源码修正/证据）本轮无回归，不重开。
> **结论**：C1 / C2 / C5 全部闭合，原 MUST_FIX-1（及 S1–S5）已核实闭合 → 本轮 **PASS**。可发最终包 `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（6,651,335 B，sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2`）；无需重跑测试、无需重出包。发群前可顺手处理 §1 的 S6（`verdict.md:4` 提交链 / `:13`「待写」两处旧文字）。

---

## §5 审查边界

- **本轮核对了**：增量 diff 与断言、CI #127 run/jobs JSON + `ci/run127-attempt1-jobs.json`、simulator 日志（150/0/0 与两条原失败用例）、IPA 大小/sha/主二进制/版本、三份 audit JSON、r125/r126/fast #10 对比、三道出包闸、本地 gates 29+29、本地 logic 1688/0 + 14/0、`README.md`/`verdict.md`/`final-note.md`/`v3-M8-7-plan.md`/`FR-TRACE.md`/`simulator-r127/README.md`/`device/README.md`（工作区未提交版）；以及 2026-12-24 00:20–00:26 对 MUST_FIX-1 与 S1–S5 修正的闭合复核（复核期间 `ios` / `ios-v3` 仍 0 改动、HEAD 仍 `013bac30`）。
- **未核对（非本轮必需）**：run #126 的 simulator 原始日志（本地缺，148/150 仅据请求）；`evidence/v3-M8-7/device/` 逐张截图（第二轮已核，本轮只抽读 `counts.json` 与 README）；r116 之前各轮的设备证据重跑。
- **独立性**：未修改任何源码/测试/数据；未操作手机；未 commit/push；只写了本文件。
