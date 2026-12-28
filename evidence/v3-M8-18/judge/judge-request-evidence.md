# 证据对账裁判请求（v3-M8-18 / T52 + T53，最终包 r30）

> 说明：本轮 `manifest.json` 在判决落盘前生成，`judge_evidence` / `judge_functional` 此时可能为 null；按既定收尾流程，判决写入后会重生成 manifest（把判决文件与哈希纳入）。请以 manifest 的 `files` / `criteria` 与工作区实际文件为准。

你是**证据对账裁判**（只读、不改产品代码/证据，只写你的判决文件）。

## 本轮
- 轮次：v3-M8-18（分支 `fix/m811`，基线 `03805480`；**唯一产品提交 = `d597d183`**；docs/evidence 收尾提交在其后）；最终包 **r30 = 2.5.18 (21)**；以 `manifest.json` 为准
- 需求：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`（R1–R7）
- 计划：`docs/dev/v3-M8-18-plan.md`（T52a–g / T53a–b）
- 证据包：`evidence/v3-M8-18/README.md` + `evidence/v3-M8-18/manifest.json`

## 你要核对（逐项给结论）
1. **manifest 指纹**：`manifest.json` 的 `files[].sha256/bytes` 与实际文件逐条一致；无缺失/不符（未签名 IPA `*.ipa` 与 `manifest.json` 本身除外）；`criteria` 全部 `ok=true`、无 `pending`；`residuals` 如实登记未验项与 CI 历史。
2. **CI**：`evidence/v3-M8-18/ci/*-run.json` 的 `conclusion` / `head_sha` 与 manifest criteria 一致：verify-fast **#61**（run `52274448876`）、ui-targeted **#58**（run `52271822954`）、fast-ipa **#30**（run `52274458670`）均 `completed/success` 且 head `d597d183`，jobs 全 success；ui-targeted 日志（`ci/logs-52271822954/0_ui-targeted（受影响子集）.txt`）含 `Executed 14 tests, with 0 failures` 与 `** TEST SUCCEEDED **`；确认历史失败（verify-fast #60 run 52271895583：logic cancelled、gates/adapters success；fast-ipa #29 run 52271834055：cancelled）在 `ci/verify-fast-60-*`、`ci/fast-ipa-29-*` 与 README/manifest residuals 中如实记录、未写成绿。
3. **IPA**：`ci/audit-r30.json`（与 `ipa/audit-r30.json` 一致）16/16 ok、版本 2.5.18/21、IPA bytes/sha256/main binary 与 manifest 一致（r30 IPA 6,935,008 B / sha256 `9758cda4…` / main 22,970,128 B `644996a2…`；未签名 IPA 在 `ipa/` 本地留存且被 .gitignore 忽略属既定约定，看本地存在与哈希）；签名包 `device/JZ 音乐_2.5.18_20261228183250.ipa`（7,129,665 B）与 `device/install-r30-sign.log` 一致。
4. **真机证据**：`device/install-r30-sign.log` 含 `18:33:17 Installation succeed` 与 `launched com.jz.musichelper`；滚动对照 `device/scroll-before-after.json` 与 `scroll-r28-before/analysis.json`（407 帧/54.27fps、active 窗口 60–137 共 78 帧、25 帧有更新 → 17.39Hz、宽度变化 14 次）与 `scroll-r30-after/analysis.json`（400 帧/53.33fps、active 79–152 共 74 帧、56 帧有更新 → 40.36Hz、宽度变化 42 次）一致，关键帧存在（`scroll-r28-before/selected/frame-0070/0095/0116.png`、`scroll-r30-after/selected/frame-0095/0110/0120/0130/0140.png`、`r30-scroll-00-before.png`/`r30-scroll-99-after.png`），脚本/RTP/HEVC/meta 存在；导入 `device/import-wait/`（00–09 截图、`selected/frame-0060/0080.png`）、`device/import-run/`（`10-result.png`、`11-back-downloads.png`、`selected/frame-0080/0086/0091/0120/0123.png`）、`device/import-log-verification.txt`（25 行：10:39:50 presented → 10:40:40 cancelled/outcome cancelled → 10:40:53 presented → 10:43:52 callback 6 → acquire.done files=6 fail=0 → import.done imported=0 dup=6 fail=0）；`baseline-container.json` 与 `after-container.json` 的 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / records 680 一致、import.log 9774→9799 行；`local/gates.log` 含 `全绿：33 道闸 + 33 场考试，共 66 项`；`local/core-tests.log` 含 `Executed 1823 tests, with 0 failures`。
5. **文档一致性**：CHANGELOG 顶部 v2.5.18/21 的版本/字节/sha256/main/run 号/失败历史、README R1–R7、plan T52/T53 台账、需求原话与 R1–R7、KB-0035（新增）/KB-0034/KB-0012/KB-0026 追加与证据一致；`python tools/dev/kb.py check` 35 张通过；KB 本轮二选一结论存在；确认未把未验项（690 首 asCopy、5s 看门狗失败路径真机、取消后立刻重开偶发不弹、iOS 17、HID 限速、未跑全量 UI、新歌首次入库）写成已验。
6. 任何数字/哈希/声称与事实不符、或缺失证据支撑的声称 → 记入 `must_fix`。

## 输出
把结论写到 `evidence/v3-M8-18/judge/verdict-evidence.json`（UTF-8 JSON）：
```json
{"role":"evidence-reconciliation","round":"v3-M8-18","verdict":"PASS|FAIL","must_fix":["..."],"checked":["..."],"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。
