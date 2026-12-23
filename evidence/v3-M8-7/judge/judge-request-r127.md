# v3-M8-7 独立裁判请求（第三轮 · 最终包 r127 / 013bac30）

## 0 身份与独立性

你是本轮（M8-7 收尾）的**独立裁判**，不参与实现。只读审查证据、代码与 CI，找 MUST_FIX；
不要修改任何源码/测试/数据，不要操作手机。可运行本机只读命令/测试（如 WSL `bash tools/dev/verify.sh --logic-only`、
`python tools/gates/run_all.py`）。请把最终结论写入 `evidence/v3-M8-7/judge/judge-m8-7-r127.md`，
并在回复里给出同一结论的摘要。

## 1 上一轮状态（第二轮，`27a17d5`）

- 第二轮结论：**条件 PASS**（`evidence/v3-M8-7/judge/judge-m8-7.md`）：M1/M2 已闭合，无新 MUST_FIX；
  只差 C1（主工作流四绿）/C2（最终 IPA）/C5（交付说明）。
- 之后发生：主工作流 run #126（head `b4d15ab`，产品代码等价 `a830952`）在 arm64 模拟器跑完 150 条 UI，
  **2 条失败**（148 通过）：`DownloadsUITests.testSearchAndArtistFilterAreBothRequired`、
  `JZMusicHelperUITests.testAllFiveTabsAreReachable`（详见 `evidence/v3-M8-7/ci/r126-attempt1-simulator-annotation.json`）。
- 修复提交 **`013bac30`**（head）：`DownloadHeader.swift` +4 行、`DownloadsScreen.swift` 22 行、
  `ios-v3/UITests/DownloadsUITests.swift` +12 行；提交说明：下载搜索回车收键盘/恢复页头；空下载页保留 List 头
  （`screen.downloads`）；UI 用例同步。
- 当前主工作流 **run #127**（id 51337111541，head `013bac30`）：attempt 1 gates/logic/ipa 成功、
  simulator **被 GitHub 取消**（排队 15 分钟未获 arm64 runner，非测试失败）→ rerun-failed-jobs（attempt 2，
  只重跑 simulator）。截至请求写作时 simulator 进行中。

## 2 增量待审（只审 27a17d5..013bac30 与最终结果）

1. **修复是否对症、是否 workaround / 第二真值源**：对照 #126 两条失败的现象与 `git diff 27a17d5..013bac30 -- ios-v3`；
   下载页头折叠/搜索回车/空态 `screen.downloads` 的口径是否与旧版（重构前）和需求单一致；
   `DownloadsUITests` 的改动是同步新口径还是削弱断言（有没有把断言删到不守门）。
2. **回归面**：下载页头（96 卡/摘要/路径/歌手胶囊/搜索抽屉/工具栏导入/更多/编辑）、空下载页、
   导入入口、搜索聚焦折叠页头、五个 Tab 导航；gates/logic 是否仍全绿（`verify.sh --logic-only` 与 gates 29+29）。
3. **CI 四绿**：
   - run #127 attempt 2：gates / logic / simulator / ipa 全部 success；
   - simulator：150 条 UI、0 失败、0 跳过（日志 `evidence/v3-M8-7/simulator-r127/v3-uitest.log`；
     已归档 run/jobs JSON `evidence/v3-M8-7/ci/run127-*.json`）；
   - 注意 attempt 1 的 simulator 是「被取消」不是「失败」，不要把容量问题写成测试失败。
4. **最终包身份**（`evidence/v3-M8-7/ipa-r127/`）：
   - 文件名 `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（sha7 = head `013bac30`），大小、sha256；
   - 包内版本 2.5.4 build 6；`audit_ipa_v3` 16/16 通过（CI + 本地各一份）；
   - 主二进制与 r125（`534cb3b4…`，21,989,752 B）**不同**（新 `2d6cc12d…`，22,004,816 B）；
   - fast #10（run 51337111778，head 同 `013bac30`）与主 #127 主二进制一致（同源代码的旁证）；
   - 三道出包闸：`ios/` 工作区干净、`013bac30` 真改了 `ios-v3` 源码、包内二进制与上一版不同。
5. **交付诚实性**：`evidence/v3-M8-7/README.md`/`verdict.md`/`final-note.md`、`docs/dev/v3-M8-7-plan.md`、
   `docs/requirements/FR-TRACE.md` 的状态是否与证据一致；#1 的路径变更（App 内 688 全选）与未验项是否写明；
   发群包名/哈希是否与 `ipa-r127/` 一致。

## 3 输出要求

在 `evidence/v3-M8-7/judge/judge-m8-7-r127.md` 写：
- §0 结论：**PASS / 条件 PASS（列闭合项）/ FAIL** + 一句理由；
- §1 MUST_FIX（若无写「无」）+ 非阻塞建议；
- §2 增量核对表（013bac30 两个失败点 → 修复 → 断言是否守门）；
- §3 证据/数字核对（CI run、UI 150/0、IPA sha/大小/主二进制、audit、三道闸）；
- §4 交付条件闭合记录（C1/C2/C5）；
- 只认证据；未闭合项不得写 PASS。

## 4 独立性声明

裁判不得修改源码/测试；只写结论文件本身。可读任意仓库文件、运行只读验证命令、检查 CI 日志/artifact（只读）。
