# 证据对账裁判请求（v3-M8-16 / T48）

> **第 2 轮说明**：第 1 轮判决（FAIL，6 条 must_fix）已归档 `verdict-evidence-round1.json`。本轮请先读第 1 轮 must_fix，再逐条核对整改是否落地（#49 归档已刷新为 cancelled；第二次导入日志缺失已在 README/KB/manifest 限定为“第一次完整日志 + 第二次由 container-state 尾部/截图佐证”；plan §3/T48 列已按最终口径与 CI #53/#50/#22 更新；manifest product_commit/note 已澄清；local-gates 日志 `local/gates.log`、CI job 日志 `ci/logs-*/`、`device/root-cause-probe.txt`、`device/recording-1228/` 已补归档）。`manifest.judge_evidence` 在本轮判决落盘前仍指向第 1 轮 FAIL（收尾时随最终 manifest 重算）；请以实际文件为准。

你是**证据对账裁判**（只读、不改产品代码/证据，只写你的判决文件）。

## 本轮
- 轮次：v3-M8-16（分支 `fix/m811`，基线 `7c3e2b31`；T48 实现提交 `48b6f78e`；最终包 HEAD `cf0fecc4`（相对 48b6f78e 只改 1 处注释 + 新增 1 条空库断言，主二进制逐字节相同）；以 `manifest.json` 为准）
- 版本：2.5.13 (16)
- 需求：`docs/requirements/2026-12-28-手动导入App内文件夹.md`
- 计划：`docs/dev/v3-M8-16-plan.md`
- 证据包：`evidence/v3-M8-16/README.md` + `evidence/v3-M8-16/manifest.json`

## 你要核对（逐项给结论）
1. **manifest 指纹**：`manifest.json` 的 `files[].sha256/bytes` 与实际文件逐条一致；无缺失/不符；`criteria` 全部 `ok=true`、无 `pending`（除非在 residuals 明确登记）。
2. **CI**：`evidence/v3-M8-16/ci/*-run.json` 的 `conclusion` 与 manifest criteria 声称一致（verify-fast #52 / ui-targeted #49 / fast-ipa #21，以及最终 HEAD 的 #53/#50/#22 若有）；head_sha 与声称一致。
3. **IPA**：`ipa/audit-r21.json` 的 16/16、版本 2.5.13/16、IPA bytes/sha256 与 manifest 一致（`JZ-Music-v2.5.13-48b6f78-r21-ios-unsigned.ipa`；该 ipa 文件被 .gitignore 忽略属既定约定，只看本地存在与哈希）。
4. **真机证据**：`device/install-r21.log` 含 `Installation succeed`；`device/r21/container-state.json` 的 Music/Backup/Cache/Inbox 计数与 README 声称一致；`device/r21/import-log-after.txt` 含 `import.done imported=0 dup=688 fail=0` 且 App 内导入时段无 `picker.presented`；`device/import-log-2026-12-28.txt`（修复前）三次 presented 全 cancelled 无 callback。
5. **文档一致性**：CHANGELOG 版本/IPA 哈希/时间、需求验收 A1–A6、计划台账、KB-0026/KB-0012、`kb.py check` 结论与证据一致；有无把未验证写成已验证（residual 必须如实写）。
6. 任何数字/哈希/声称与事实不符、或缺失证据支撑的声称 → 记入 `must_fix`。

## 输出
把结论写到 `evidence/v3-M8-16/judge/verdict-evidence.json`（UTF-8 JSON）：
```json
{"role":"evidence-reconciliation","round":"v3-M8-16","verdict":"PASS|FAIL","must_fix":["..."],"checked":["..."],"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。
