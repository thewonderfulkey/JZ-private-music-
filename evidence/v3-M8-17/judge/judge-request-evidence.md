# 证据对账裁判请求（v3-M8-17 / T49 + T50/T51，最终包 r28）

> 说明：本轮 `manifest.json` 在判决落盘前生成，`judge_evidence` / `judge_functional` 此时尚未包含本轮判决；按既定收尾流程，判决写入后会重生成 manifest（把判决文件与哈希纳入）。请以 manifest 的 `files` / `criteria` 与工作区实际文件为准。
>
> **第 2 轮复核（round1 FAIL，7 项 MUST_FIX 已修）**：round1 判决保留在 `judge/verdict-evidence-round1.json`。本轮已逐项修正并请复核：
> 1. KB-0015：把 UI #54 改为「14 tests / 1 failure / TEST FAILED，`downloads.search` 的 kAXErrorCannotComplete，未到断言」，删除「#54 绿/同 head 绿 run/ui-targeted-54-*」表述，写明最终绿 run 是 `286c2520` 的 UI #57（#53/#54 无同 head 绿 run）；
> 2. KB-0034：T50/T51「验证」改为 r27/r28 截图 + UI #57 + Core 3 条 + gates-r28（无 r26 包、无录屏）；
> 3. KB-0034 旧 T49 段（四等宽条/36-8 阈值/`headerCollapsed`/`compact: Bool`/禁 topBarTrailing/四枚同排 UI 断言）已逐处标注为 r24/r25 历史口径并被 T50/T51 取代，最终锚点见追加小节；KB-0026 的 T49 滚动小节同样标 SUPERSEDED 并指向终点；
> 4. plan T49e/f/g、T50c/d/e/f 已回填最终态（r28/`286c2520`、UI #57 绿、verify #59、fast-ipa #28、双裁判 PASS），§3 验收改为最终 R4/R7 口径（胶囊行、多选右上、只缩大标题+头图、搜索框保持原大小）；
> 5. 取消日志引用已修正：`r28-cancel-log-tail.txt` 只有 08:16:07Z cancelled 两行；08:15:54Z presented 在 `r28-import-log-tail.txt` 尾与 `r28-after-container.json` 的 `import.log.tail`（README/manifest R3/CHANGELOG 均改）；
> 6. 需求 §1 第 4 条已改为「r24 四等宽随后被第 7 条否决、终版见 R4」，第 5 条「r26」改为「随后 T50 逐帧连续收缩，逐帧版首见 r27、最终 r28」；
> 7. R6 baseline 表述已改：目录计数与 baseline 一致；`Downloads.json.records` 680 见 `r28-after-container.json`，baseline 对 Downloads.json 仅记 `"parsed"`（README/manifest R6/CHANGELOG 均改）；README §3 注也删去不可核对的 import.log 时间戳，改为操作记录说明。
> 另：`judge/verdict-evidence-round1.json`、`judge/verdict-functional-round1.json` 为历史保留；功能裁判 round1 = PASS（R1–R7 全 PASS、0 MUST_FIX）。
>
> **第 3 轮复核（round2 FAIL，2 项 MUST_FIX 已修）**：round2 判决保留在 `judge/verdict-evidence-round2.json`；round3 复核结论见 `judge/verdict-evidence.json`（**PASS**，must_fix=[]）。已修：① plan/HANDOFF/README 不再硬编码 manifest 文件数（以 manifest.json 实际 files 为准）；② 裁判状态按实际回填（round1 FAIL 7 项 → round2 FAIL 2 项 → round3 PASS），不预写 PASS。另按 round2 notes 修正了本请求正文第 4 条的取消日志引用。

你是**证据对账裁判**（只读、不改产品代码/证据，只写你的判决文件）。

## 本轮
- 轮次：v3-M8-17（分支 `fix/m811`，基线 `d08d614a`；产品提交链 `1787e66a` → `262b01bc` → `47f1c9a3` → `847bce71` → `4f4deee7`（仅 `Version.xcconfig` 改回 LF）→ `286c2520`（修 UI #56 重复 AX 标识））；**最终产品提交 = `286c2520`，最终包 r28 = 2.5.17 (20)**；以 `manifest.json` 为准
- 需求：`docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`（R1–R7）
- 计划：`docs/dev/v3-M8-17-plan.md`（T49a–g / T50a–f）
- 证据包：`evidence/v3-M8-17/README.md` + `evidence/v3-M8-17/manifest.json`

## 你要核对（逐项给结论）
1. **manifest 指纹**：`manifest.json` 的 `files[].sha256/bytes` 与实际文件逐条一致；无缺失/不符（IPA 二进制与 manifest.json 本身除外）；`criteria` 全部 `ok=true`、无 `pending`；`residuals` 如实登记未验项与候选历史。
2. **CI**：`evidence/v3-M8-17/ci/*-run.json` 的 `conclusion` / `head_sha` 与 manifest criteria 一致：verify-fast **#59**（run `52252727570`）、ui-targeted **#57**（run `52252732077`）、fast-ipa **#28**（run `52252736412`）均 `completed/success` 且 head `286c2520`，jobs 全 success；ui-targeted #57 日志（`ci/ui-targeted-57-v3-uitest.log`）含 `Executed 14 tests, with 0 failures` 与 `** TEST SUCCEEDED **`；确认历史 run（verify #58、fast-ipa #27、ui #56 因 AX 重复标识实红、fast-ipa #26 失败=CRLF、ui #53/#54 AX 环境失败、#55 被取消）在 README/manifest residuals 中如实记录，没有把失败写成绿。
3. **IPA**：`ipa/audit-r28.json` 16/16 ok、版本 2.5.17/20、IPA bytes/sha256/main binary 与 manifest 一致（r28 IPA 6,928,123 B / sha256 `a93147aa…` / main 22,952,264 B `7c03d0d3…`；r27/r25/r24/r23 候选值亦核对）；该 IPA 文件被 `.gitignore` 忽略属既定约定，看本地存在与哈希。
4. **真机证据**：`device/install-r28.log` 含 16:10:45 `Installation succeed`；`device/r28-01..14` 截图与 README §2/§3 描述一致（展开布局/中间态/紧凑态/回顶/收缩态编辑/菜单/导入页/选择器/导入结果/取消/回下载页）；`device/r28-import-log-tail.txt` 含 08:14:14Z presented → 08:15:22Z callback/outcome picked → 08:15:23Z `import.done imported=0 dup=1 fail=0`，其尾部还含 08:15:54Z `picker.inbox-cleanup`/`picker.presented`；`device/r28-cancel-log-tail.txt` 只有 08:16:07Z `picker.cancelled` / `picker.outcome cancelled` 两行（无 import.*；08:15:54Z presented 见 `r28-import-log-tail.txt` 尾与 `r28-after-container.json` 的 import.log.tail）；`baseline-container.json` 与 `r28-after-container.json` 的 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 一致，`Downloads.json.records` 680 见 `r28-after-container.json`（baseline 对 Downloads.json 仅记 `"parsed"`）、import.log 8293→8364 行；`local/gates-r28.log` 含 `全绿：33 道闸 + 33 场考试，共 66 项` 与 `gates exit=0`；`local/core-tests-r27.log` 含 `Executed 1820 tests, with 0 failures`。
5. **文档一致性**：CHANGELOG 顶部 v2.5.17/20 的版本/字节/sha256/main/run 号/失败历史、README R1–R7、plan T49/T50 台账、需求反馈原话与 R1–R7、KB-0034（T50/T51 追加 + r28 AX 唯一标识）/KB-0015（#53/#54+AX 分类）/KB-0026/KB-0012 与证据一致；`python tools/dev/kb.py check` 34 张通过；KB 本轮二选一结论存在。
6. 任何数字/哈希/声称与事实不符、或缺失证据支撑的声称 → 记入 `must_fix`。

## 输出
把结论写到 `evidence/v3-M8-17/judge/verdict-evidence.json`（UTF-8 JSON）：
```json
{"role":"evidence-reconciliation","round":"v3-M8-17","verdict":"PASS|FAIL","must_fix":["..."],"checked":["..."],"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。
