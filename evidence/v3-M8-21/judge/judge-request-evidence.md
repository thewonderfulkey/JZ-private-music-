# 证据对账裁判请求（最终候选 v2.5.21 / build 28 / r34）

> 你是独立的证据对账裁判：盲审 manifest/哈希/时间链/CI/知识库/文档一致性。**只读**，不改任何文件；不要相信 README 自报，自行重算哈希/读日志/查文件。最终输出 JSON（见末尾）。

## 1. 候选

- 版本 **2.5.21 (28)**；最终 IPA：`evidence/v3-M8-21/ipa/JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`（r34）。
- 产品提交 `4ce077c8`（`36b1613e` F1 修复 + `4ce077c8` G06 拆 extension）；基线 `10c66fcb`（v2.5.20 r36）。
- manifest：`evidence/v3-M8-21/manifest.json`（`scripts/build_manifest.py` 生成；双裁判 verdict 与 delivery 记录在裁判 PASS/交付后回填重建）。

## 2. 要核

1. **IPA 与审计**：自行用 zipfile 重算 IPA 字节数/sha256（**6,983,910 B / `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3`**）；`ipa/audit-ipa-r34.json` 16 项全 ok、版本 2.5.21/28、`ok=true`；主二进制（`Payload/JZMusicHelper.app/JZMusicHelper`）**23,145,488 B / `1153eddc05ad6be5c5d408973677924415f8d823f569913ddd8ddaecac3289ff`**；`Version.xcconfig` LF、`MARKETING_VERSION = 2.5.21` / `CURRENT_PROJECT_VERSION = 28`。
2. **CI 链（以 `evidence/v3-M8-21/ci/` 归档为准）**：
   - **verify-fast #75**（run `52457218435`，head `4ce077c8`）success：gates/logic/adapters 全 success；日志含 `Executed 1842 tests, with 0 failures`、`全绿：33 道闸 + 33 场考试，共 66 项`、`执行 39 条适配器测试`、A-1 演练通过（`ci/verify-fast-r33-run.json`/`-jobs.json`/`logs-52457218435/`）。
   - **ipa #34**（run `52457218287`）success（`ci/ipa-r33-run.json`/`-jobs.json`/`logs-52457218287/`）。
   - **ui-targeted run `52449424568`（#77）**（head `c2712b01`，UI 代码与 `4ce077c8` 相同；push 触发的 ALL run 已取消）：`DownloadsUITests` 15 tests / 0 failures + `PlayerUITests/testEveryPanelOpens` passed，`** TEST SUCCEEDED **`（`ci/ui-targeted-r32-run.json`/`-jobs.json`/`logs-52449424568/`）。
   - 历史：r31 `e1241f1b` ipa #31（run `52446053581`）failure（出包闸 `27 != 27`，Version.xcconfig CRLF，已修）；r32 `c2712b01` verify #73（run `52447296548`，1841/0）/ ipa #32（run `52447296471`）success（真机无损 FLAC 成功，被 F1 取代）；r33 `36b1613e` verify gates fail（G06 StreamEngine 419>400 行，run `52455468606`），ipa run `52455468594` **未作为最终包**。不得把 r31/r33 写成绿/产包，不得把 r32 当成最终包。
3. **本地**：`local/gates-cb23c00b.log` 66/66（568.2s）；`local/core-tests-final-1838.log` 1838/0（78521f5e 时点）；`local/g36-gate.log`/`g36-exam.log`、`local/kb-check.log`（38 张）存在；KB 38 张与 `kb.py check` 当前通过；`tools/dev/test_baseline.txt` min_tests=1842。
4. **真机（r30 / r32 / r34 三条链）**：
   - r30 `78521f5e`：`device/install-r30-sign.log` 含 `Installation succeed`（11:50:26）+ launched；`r30-03-panel-v2.png` 等；`r30-13`（681 首、无进行中/角标）、`r30-19/20`、`r30-12-diag-viewer.png`（stage=rescue backend=netease.player 320k）；`device-downloads-r30-after-lossless-tap.json`；`device-downloads-r30-after-clean.json` 681 条无 `qq_002hwtIV2QWZNl`。
   - r32 `c2712b01`：`device/install-r32-sign.log` 含 `Installation succeed`（12:25:13）；`r32-02/03/04/05`、`r32-06-diag-viewer.png`（stage=rescue backend=netease.gdstudio kbps=2779 container=flac bytes=86414121）、`device-downloads-r32-lossless-completed.json`（quality/actualQualityRaw=lossless、backendName=netease.gdstudio、containerRaw=flac、receivedBytes=86414121、status=completed）、`r32-flac-verify.txt`（`664c6143`=fLaC、86,414,121 B、sha256 `ac05a3ac…`）；`device-downloads-r32-after-clean.json` 681 条无该曲记录；`r32-t68-lossless.mp4`。
   - r34 `4ce077c8`：`device/install-r34-sign.log` 含 `Installation succeed`（13:39:41）；`r34-04-diag-viewer.png`（stream.resolved stage=rescue backend=netease.player kbps=320 container=mp3）与 `device-downloads-r34-upstream521-high.json`（actual high）——**r34 真机重验无损失败，判定为上游 gdstudio HTTP 521**（`device/r34-upstream-outage.txt`；13:46 只读探针 521；12:19 时 gdstudio 200/FLAC）；`device-downloads-r34-after-clean.json` 681 条无记录、`r34-17-after-decline.png`。核对代码 diff `c2712b01..4ce077c8`（是否只改在线补源分流 F1 + G06 文件组织；下载路径逐行等价）。`r34-t68-lossless*.mp4` 是失败尝试录屏，不要当成功证据。
5. **manifest**：`files` 逐项重算 hash/大小（至少全部）；`criteria` 的 ok/evidence 与 README 一致；`judge_*` 此刻可能仍是 null（裁判进行中，收尾回填）；`delivery` 在双裁判 PASS 后才会生成（此刻 pending 不单独判 FAIL，但须在 notes 说明）。
6. **文档一致性**：README/QUICKSTART/RELEASE/FAQ/CHANGELOG/plan/HANDOFF/需求 切到 2.5.21 (28) r34/4ce077c8/6,983,910 B/sha/verify #75/ipa #34/UI #77；`KB-0037`（含 F1 追加）、`KB-0038`、`KB-0026`（弹窗 v2、旧段 SUPERSEDED）、`KB-0024`（requireSatisfying）、`KB-0017`（CRLF→`\r`）与证据一致；KB 判定二选一；不得有「r34 真机无损通过」的表述；r34 的 521 是否如实写成 residual。
7. **未验/残余**：manifest.residuals 与 README §7 是否如实（r34 上游 521、UI #77 在 c2712b01、r31/r33 失败历史等）。

## 3. 输出格式（只输出 JSON）

```json
{
  "role": "evidence-reconciliation",
  "round": "v3-M8-21-final",
  "verdict": "PASS" 或 "FAIL",
  "must_fix": [{"id": "E1", "issue": "...", "evidence": "..."}],
  "checked": ["IPA...", "CI...", "device...", "manifest...", "docs...", "KB..."],
  "notes": "一句话总结"
}
```
FAIL 时 must_fix 至少 1 条；PASS 时 must_fix 必须为空数组。
