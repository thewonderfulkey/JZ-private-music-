# v3-M8-14 独立裁判（第 2 轮复核）报告

- **判决：PASS**
- 时间：2026-12-27T06:03:15+08:00
- 裁判：independent-subagent（只读）
- 状态：分支 `fix/m811`，HEAD `2a3b5c33`，`origin/fix/m811` 与 HEAD 一致；未修改受跟踪文件，未提交或推送，未联网，未启动 App、模拟器或真机。最终产品提交 `52782929`（r22，2.5.11 (14)）。

## 1. 复核范围

- 阅读需求 `docs/requirements/2026-12-27-第三轮反馈与KB判定门.md`、计划 `docs/dev/v3-M8-14-plan.md`、`docs/dev/HANDOFF.md`、证据 `evidence/v3-M8-14/README.md`、真机 `evidence/v3-M8-14/device/README.md`、`KB-0029`、`scripts/build_manifest.py`、`manifest.json`、第 1 轮判决 `verdict-round1.json` 与报告 `judge-m8-14-round1.md`。
- 执行 `git show 2a3b5c33`、`git diff 52782929..HEAD -- <产品路径>`、`git diff 1e533cbd..52782929 -- <产品路径>`、`git rev-parse`；用 Python 只读核对 manifest 指纹、真实夹具字节、残留引用、CI/本地日志、IPA 指纹；运行 `python tools/dev/kb.py check`。

## 2. 三项 MUST_FIX 逐项结论

| # | 第 1 轮要求 | 第 2 轮独立复核 | 结论 |
|---|---|---|---|
| 1 | r22 安装时间改为 04:37:32 | plan 第 64 行已写 04:37:32；install-final.log 实测 `2026-12-27 04:37:32 … Installation succeed`，安装路径为 r22 包；HANDOFF、README、CHANGELOG 与 manifest 一致。`04:37:29` 仅保留在第 1 轮判决、修复说明等历史文字中，不是当前事实。 | ✅ 已修 |
| 2 | T39 最终 RUN 统一为 IPA #22 | plan T39、HANDOFF T39、build_manifest.py T39 与 manifest `task_rows.T39` 均为 IPA #22，并注明 IPA #21 作历史；r21 的 IPA #21 仅作为历史候选出现，符合要求。 | ✅ 已修 |
| 3 | 真实夹具反斜杠 4 个 | 直接读取 `kuwo_search.json` 原始字节：`u0026` 前为 **4 个反斜杠**。plan 第 14 行、README 第 14/26 行、KB-0029 第 59 行、device README 与 CHANGELOG 均已写 4 个。全仓库扫描 `8 个反斜杠 + u0026` 为 0 命中；“8 个反斜杠”仅出现在第 1 轮判决的历史描述中。 | ✅ 已修 |

## 3. T34–T38 产品与证据一致性复核

- 需求与计划结论仍一致：T34 10s 恢复窗口及 403/429/cancelled 不重试、T35 全宽贴底 + 0.97、T36 菜单/空态直达系统选择器、T37 酷我多歌手 `/`、T38 KB 每轮判定门，均无口径变化。
- 产品树未被收尾提交破坏：`git diff 52782929..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 为空；`git diff 1e533cbd..52782929` 仅 `Time.swift` 与 `DocumentPickerLive.swift`，因此 T34/T35/T37 复用 r19 真机证据成立。
- 关键代码锚点已复核：`Time.swift` 的 10s/3s/1500ms/30ms 常量、`RetryPolicies` 的 403/429/cancelled 排除、`ArtistText.escapeCode`、`PlayerArtistSheet` 全宽/顶部圆角/`ignoresSafeArea`、`DocumentPickerLive.waitForTransientOverlaysToDismiss()`/`windowLevel > .normal`、`ArtistDetailModel` 的 10s 窗口与 `moreFailure`、`ImportSheet` 已无 `autoPick`。
- 最终 CI/本地证据复核：verify-fast **#46** run `52004055423`（head `52782929`）success，gates **66/66**、logic **1797/0**、adapters **37/0**；IPA **#22** run `52004058656` success，日志 `VERSION: 2.5.11`、`BUILD SUCCEEDED`；UI **#42** run `52008312892` success，**24 tests / 0 failures / TEST SUCCEEDED**；本地 Core 1797/0、适配器 37/0、33 闸+33 考 66/66。
- 最终 IPA 实际 6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，与 manifest/audit/文档一致；r22 安装日志 04:37:32。

## 4. manifest / 证据 / KB 复核

- manifest.json：`files` **228** 项（228 个唯一路径），逐项 sha256 与磁盘全部一致，无缺失、无大小不符、**无空 hash**，`deleted_files=[]`，未自引用。
- `criteria` 共 24 项：**23 项 OK**；唯一未过的是 `independent-judge`（pending）。`pending_fields` 仅含 `independent-judge`。
- `judge_history` 含 **round1 FAIL**，manifest 的 `judge` 字段目前回退为第 1 轮 FAIL（属 `verdict.json` 尚未落盘的预期状态）；`verdict-round1.json` 与 round1 报告均已纳入 manifest 指纹。
- `judge/verdict.json`、`verdict-round2.json` 当前不存在；HANDOFF/plan 的 T39 均为「进行中」，剩余「第 2 轮复核 + 最终 docs 提交」，与任务给定的收尾预期一致，未作为 MUST_FIX。
- KB：`python tools/dev/kb.py check` 独立运行结果 `✅ 知识库本体校验通过：29 张路径卡，index/卡片/规则钩子一致`；KB-0029 夹具描述已改为 4 个反斜杠。
- plan 第 57 行历史行已由「r19 最终包」改为「r19 当时候选包」。
- 观察（非阻塞）：manifest 的 `head` 及 `product-tree-frozen` 说明仍记录生成时的 `93c1c923`（该 manifest 在修复提交前生成）；最终收尾重建 manifest 时会刷新为新的 HEAD。

## 5. 剩余非阻塞建议

1. G36 R15/T36 仍只钉住等待函数与 `windowLevel > .normal`，尚未钉住 `TimeBudget.pickerOverlayDismissTimeout=1500ms` / `pickerOverlayDismissPoll=30ms` 的常量值；可补锚点防止改值回退（G01 已防内联，不影响本轮结论）。
2. 最终 docs 提交需写入 `verdict-round2.json` 与 `verdict.json`，把 T39 更新为终态，重建 manifest（criteria 全 OK、`pending_fields` 为空、刷新 HEAD），并 push。
3. 最终对外回复请保留本轮二选一话术：「KB 本轮：已更新 KB-0007、KB-0024、KB-0026、KB-0028、KB-0029」。
4. 第 1 轮判决、修复说明中的 `04:37:29`、`8 个反斜杠`、r21 `IPA #21` 均属历史记录，应保留，不应作为残留错误处理。

## 6. 结论

第 1 轮三项 MUST_FIX 已逐项真实修复且经字节/日志/指纹独立复核；T34–T38 产品行为、代码锚点、测试、CI、真机与 KB 结论仍成立，未发现新的交付阻断问题。**第 2 轮判决：PASS**（余下收尾步骤按既定收尾流程执行即可）。
