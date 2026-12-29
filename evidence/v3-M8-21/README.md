# evidence/v3-M8-21（2026-12-29，最终交付候选 r34 = 2.5.21 (28)）

> 老板 2026-12-29 10:17 群录屏 `12-29_100003_2197953687.mov.mov` 三项反馈 + 11:2x 追加：
> ① 下载弹窗第二版（对齐多歌手选择弹层：0.45 半遮盖 + 全宽贴底不透明面板 + 三档「选择音质」分组列表）；
> ② 下载无损核对与取档（《别离开》HENRY刘宪华 Netease 有真 FLAC 86,414,121 B；下载选档跨平台补源取所选档，一类问题）；
> ③ 下载 Tab 未真正开始下载（queued/resolving/awaitingConfirmation）不展示、不计角标。

## 1 最终包与提交链

- 最终包 **r34 = 2.5.21 (28)**：产品提交 **`4ce077c8`**。
- IPA：`ipa/JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa` **6,983,910 B**，sha256 `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3`；main binary 23,145,488 B `1153eddc05ad6be5c5d408973677924415f8d823f569913ddd8ddaecac3289ff`；`ipa/audit-ipa-r34.json` **16/16 ok**，版本 2.5.21 / 28。
- 产品提交链（都在 `fix/m811`/main，已 push）：
  - `cb23c00b`（2.5.21 (24)）：T70 v1 弹窗（整屏不透明，后被老板否）+ T68 下载选档跨平台补源（`QualityPicker.satisfies/best`、`downloadResolve=15s`、`downloadRescueSearch=8s`）+ T69 下载 Tab 展示口径 + 单测/闸；r28。
  - `891a33f2`（2.5.21 (25)）：T70 v2 弹窗（0.45 半遮盖 + 贴底不透明面板 + 三档分组列表）+ KB/证据；r29（未装真机，被 r30 取代）。
  - `78521f5e`（2.5.21 (26)）：下载链不复用低于所选档的播放缓存/本地文件（r28 真机根因）+ 下载补源搜索 8s；r30（装真机验证 A/C，B 仍失败并定位第 3 根因）。
  - `e1241f1b`（2.5.21 (27)）：`resolveParallel` 新增 `requireSatisfying`——下载选档前 3 条候选未达所选档时继续验剩余候选（r30 真机根因：网易 4 条腿第 4 条 gdstudio 真 FLAC 被完成顺序截断）；3 条单测 + G36 锚点/红例 + 基线 1838→1841；r31 的 ipa #31 因 Version.xcconfig CRLF 出包闸失败（未产包）。
  - `c2712b01`（2.5.21 (27)）：`Version.xcconfig` 改回 LF + `ios-v3-ipa.yml`/`ios-v3-fast-ipa.yml` 版本解析 `tr -d '\r'`；r32（真机验证无损 FLAC 成功；被 F1 修复取代为候选历史）。
  - `36b1613e`（2.5.21 (28)）：**功能裁判 F1 修复**——`StreamEngine.resolve` 第 5 步按 `upgradeForRequestedQuality` 分流：在线播放补源恢复旧口径（按 `SearchRescue` 顺序逐个 `resolveParallel`，首个成功即返回，不等其余补源腿）；下载选档仍并行全量补源 + `QualityPicker.best`；新增 `testPlaybackRescueReturnsFirstSuccessWithoutWaitingForOtherAlternates` + G36 锚点/红例，基线 1841→1842；r33 的 gates 失败（G06：StreamEngine actor 419>400 行；ipa run 52455468594 未作为最终包）。
  - `4ce077c8`（2.5.21 (28)，**最终**）：G06 重构——`resolveRescue` 拆到同文件 `extension StreamEngine`（actor 主体 ≤400 行）；F1 单测改确定性断言（不靠计时）；无行为变化；r34 最终包。
- 候选历史：r28 `cb23c00b`（24）、r29 `891a33f2`（25，未装真机）、r30 `78521f5e`（26，真机装）、r31 `e1241f1b`（27，ipa #31 CRLF 出包闸失败）、r32 `c2712b01`（27，真机无损 FLAC 成功，被 F1 取代）、r33 `36b1613e`（28，gates G06 失败未产包）、**r34 `4ce077c8`（28，最终）**。r28–r33 均未发群/未 Release。

## 2 三个根因与修法

1. **下载弹窗**（T70，口径变更）：旧 U60/U68 浮卡与 v1 整屏不透明背板都被老板否；最终对齐 `PlayerArtistSheet` = 0.45 遮罩（点空白关闭）+ 全宽贴底不透明面板（仅上圆角、铺满底部安全区）+ 三档「选择音质」分组列表（128K/320K/FLAC 徽标 + 档位名 + 说明 + 下载箭头）。旧口径在 KB-0026 标 SUPERSEDED。
2. **无损取档**（T68，三个依次暴露的根因，均在唯一 `StreamEngine` 修，不写单首特判）：
   - 本平台档位不足不跨平台补源 → 下载 `resolve(quality:)` 传 `upgradeForRequestedQuality: true`，不足时走唯一 `SearchRescue` + `resolveRescue` 并行 + `QualityPicker.best`；预算 `downloadResolve=15s`、`downloadRescueSearch=8s`；选无损时 320k 严格低于真无损（`QualityPicker.score`）。
   - 播放缓存 128k 被直接复用（r28 真机，`backendName=playbackCache actualQualityRaw=standard`）→ 本地/播放缓存也必须过 `QualityPicker.satisfies(..., want:)`，不足不复用（记 `stream.local-below-quality` / `stream.cache-below-quality`）；在线播放仍复用（D-03 不变）。
   - 网易 4 条腿按完成顺序取前 3 条候选，gdstudio 真 FLAC 是第 4 条永不被验真（r30 真机：`stage=rescue backend=netease.player kbps=320`；本机同参探针 gdstudio 0.71s/player 0.06s/oiapi 0.07s/meting 1.43s）→ `resolveParallel` 新增 `requireSatisfying`：前 3 条最佳结果不满足 `QualityPicker.satisfies` 时继续验剩余候选（同一总 deadline）并 `QualityPicker.best(verified + fallback)`；前 3 条已达所选档仍只验前 3（FR-SRC-007 口径保留）；播放链不传该开关。
3. **下载 Tab 展示**（T69，唯一口径）：`DownloadGroup.group(for:)` 仅 `downloading/verifying` → `.active`；`queued/resolving/awaitingConfirmation/cancelled` → nil；`completed/failed` 保留；`DownloadListQuery.listed/hasListed/activeCount` 唯一纯查询，角标/空态复用；`DownloadStatus.isActive` 状态机语义不变（失败可重试）。
4. **F1（功能裁判 round1 FAIL 修复）**：`resolveRescue` 并行等全部补源候选不能用于在线播放（会拖慢起播，违反 R2.4/D-03）。`resolve` 第 5 步按 `upgradeForRequestedQuality` 分流：下载选档走并行全量 + 择优；在线播放按 `SearchRescue` 顺序逐个解析、首个成功即 `return resolved(stage:"rescue")`。`resolveRescue` 只给下载链（`requireSatisfying: true`）。单测 + G36 锚点/红例见 §3。

## 3 本地闸 / 测试 / CI

- 本地（历史时点）：`local/gates-cb23c00b.log` = 33 闸 + 33 场考试 **66/66**（568.2s）；`local/core-tests-final-1838.log` = Core/Domain 1838/0（78521f5e 时点）；`local/g36-gate.log` / `g36-exam.log` 通过；`local/kb-check.log` = 38 张通过。最终 head 本地定向：StreamEngine/DownloadEngine/StreamRules/DownloadQueries 90 tests 0 failures；G06 / G36 gate+exam 通过。
- 最终 head `4ce077c8`：
  - **verify-fast #75**（run `52457218435`）**success**：gates 66/66、logic `Executed 1842 tests, with 0 failures`、adapters 39/0、A-1 演练通过（`ci/verify-fast-r33-run.json`/`-jobs.json`/`logs-52457218435/`）。
  - **ipa #34**（run `52457218287`）**success** → r34 IPA/audit（`ci/ipa-r33-run.json`/`-jobs.json`/`logs-52457218287/`）。
  - **ui-targeted run `52449424568`（#77）**（head `c2712b01`；UI 代码与 `4ce077c8` 相同——diff 仅 `StreamEngine`/测试/闸/Version）：`DownloadsUITests` **15 tests / 0 failures** + `PlayerUITests/testEveryPanelOpens` **passed**（合计 16 条，`** TEST SUCCEEDED **`）（`ci/ui-targeted-r32-run.json`/`-jobs.json`/`logs-52449424568/`）。push 触发的 ALL run `52447296521` / `52455468631` / `52457218461` 已取消（改派精确子集）。
- 历史链（run 号）：r30 `78521f5e` verify-fast run `52442758984` success、ipa run `52442758964` success；r31 `e1241f1b` verify-fast #72（run `52446053621`）success、ipa #31（run `52446053581`）**failure**（出包闸 `包内构建号 27 != 27`，Version.xcconfig CRLF；已在 `c2712b01` 修）；r32 `c2712b01` verify-fast #73（run `52447296548`）success、ipa #32（run `52447296471`）success；r33 `36b1613e` verify-fast gates fail（G06，run `52455468606`）、ipa run `52455468594` 未作为最终包；r34 最终。

## 4 真机（iPhone 15 / iOS 27.2.1，全能签；详见 `device/README.md`）

- **r30 = 2.5.21 (26) `78521f5e`**（11:50:26 安装，`device/install-r30-sign.log`）：
  - 验证 A 弹窗 v2：`r30-03-panel-v2.png`（0.45 半遮盖可见播放页 + 全宽贴底不透明面板 + 三档 128K/320K/FLAC 徽标+名称+说明+箭头）；`r30-04/06/07` 点遮罩空白/关闭按钮/下拉把手均可关闭；`r30-05` 重开。
  - 验证 C 下载 Tab：`r30-13-downloads-no-awaiting.png`（awaitingConfirmation 不显示、无进行中分组、无角标；681 首）；`r30-19-downloading-panel.png` + `r30-20-downloads-active.png`（点继续下载后出现进行中 + 角标 1）；`r30-21/22` 左滑删除测试条目，清理后 681 条（`device-downloads-r30-after-clean.json`）。
  - 验证 B 失败并发现根因：`r30-08/09/10`、`r30-t68-lossless.mp4`、`device-downloads-r30-after-lossless-tap.json`（actual high/netease.player）、`r30-12-diag-viewer.png`（stage=rescue backend=netease.player kbps=320）→ 候选截断根因。
- **r32 = 2.5.21 (27) `c2712b01`**（12:25:13 安装，`device/install-r32-sign.log`）：
  - 验证 B 通过：《别离开》播放页选无损无降档确认（`r32-02` 解析音源 → `r32-03/04/05` 已下载）；`device-downloads-r32-lossless-completed.json`：`quality=lossless`、`actualQualityRaw=lossless`、`backendName=netease.gdstudio`、`containerRaw=flac`、`receivedBytes=86414121`、`status=completed`；`r32-06-diag-viewer.png`：`stream.resolved stage=rescue backend=netease.gdstudio source=netease_1462631921 sourceDuration=249 kbps=2779 container=flac bytes=86414121`；`r32-flac-verify.txt`：拉回文件头 `66 4c 61 43` = `fLaC`、86,414,121 B、sha256 `ac05a3ac3419ab84fe2c052997da2ce8b18e67759e016f2cf84d42f97b5fede0`；清理回 681 条（`device-downloads-r32-after-clean.json`）。
- **r34 = 2.5.21 (28) `4ce077c8`**（13:39:41 安装，`device/install-r34-sign.log`）：
  - 13:40–13:46 真机重验无损**未达预期**（弹「只有高品」；`device-downloads-r34-upstream521-high.json`：actual high/netease.player；诊断 `r34-04-diag-viewer.png`：`stage=rescue backend=netease.player kbps=320 container=mp3`）。
  - 判定为**上游 gdstudio API 故障**（`device/r34-upstream-outage.txt`）：13:46 本机同参只读探针 gdstudio exact 返回 `HTTP Error 521: <none>`（0.95s），同时 netease.player / oiapi 200 正常；12:19 同一探针 gdstudio 为 200 / 0.71s 返回 FLAC（`network/README.md` §3）。
  - 代码对比：`c2712b01`(r32) → `4ce077c8`(r34) 的 diff 只改「在线播放补源分流（F1：首个成功即返回）」与「`resolveRescue` 移到同文件 extension（G06）」；下载选档路径（`upgradeForRequestedQuality=true` → `resolveRescue(requireSatisfying: true)` → `resolveParallel` 前 3 条不达所选档继续验剩余）与 r32 逐行等价。r32 真机已取到 FLAC。
  - 设备清理：取消 awaiting 记录（`r34-17-after-decline.png`），`device-downloads-r34-after-clean.json` 681 条、无 `qq_002hwtIV2QWZNl`。
  - **残余**：gdstudio 恢复后可在 r34 真机重试无损（当前不把 r34 的 521 失败写成通过，也不把 r32 的 FLAC 证据冒名成 r34 的）。
- 网络取证：`network/README.md` + 探针脚本（网易 1462631921 真 FLAC；r30 同参精确探针 `probe_exact_r30.py`；r34 时 gdstudio 521 记录）。

## 5 KB 判定

- 本轮更新：新增 **KB-0037**（下载选档跨平台补源/缓存档位/前 3 候选截断/F1 在线补源首个成功）、**KB-0038**（下载 Tab 只展示真正开始下载）；更新 **KB-0026**（弹窗 v2 口径，旧整屏不透明段落 SUPERSEDED）、**KB-0024**（下载选档前 3 条成功但未达所选档的兜底验证）、**KB-0017**（Version.xcconfig CRLF 同型第 2 次 → 工作流剥离 `\r`）。`kb.py check` 38 张通过。
- 最终汇报二选一结论：`KB 本轮：已更新 KB-0037/KB-0038（新增）、KB-0026/KB-0024/KB-0017（更新）`。

## 6 双裁判与交付

- **功能裁判 PASS**（round4，`judge/verdict-functional.json`，0 must_fix）：历史 `verdict-functional-round1.json`（F1 FAIL：在线补源并行等全部候选）、`-round2.json`（F2/F3：文档残留 r32/27、README 1,823+缺 521 说明）、`-round3.json`（F4/F5：ARCHITECTURE 1,823、KB-0037 计时断言描述）均已修并保留；round4 确认 F1/F4/F5 闭合、R1–R3 无回归。
- **证据对账裁判 PASS**（round2，`judge/verdict-evidence.json`，0 must_fix）：历史 `verdict-evidence-round1.json`（E1–E6：manifest HANDOFF 指纹 stale、R7/CHANGELOG/plan/需求仍 r32/27、kb-check.log 36≠38 张）均已修并保留；round2 独立重算 279 项指纹全部匹配。
- **交付**：docs/evidence 首提交 `b682366a` 已 push main；GitHub Release **`v2.5.21`**（id `501947023`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.21）仅 1 个资产 `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`（6,983,910 B / sha256 `6fc55871…`）；About 更新；飞书群消息 `om_x100b7c00a516c4a4dc255a9fb3d4483`（`lark_fetch_verified=true`）；记录 `delivery/github-release.json`、`lark-send.json`、`lark-fetch-after-send.txt`。Android/Windows 不发布；r28–r33 未发群/未 Release。

## 7 未验 / 残余

- r34 真机重验无损被上游 gdstudio HTTP 521 阻断（非代码回归）；最终包 r34 相对已取到 FLAC 的 r32 只改在线补源分流（F1）与 G06 文件组织，下载路径逐行等价（见 §4 与 `device/r34-upstream-outage.txt`）。
- r34 未重拍弹窗/Tab（UI 代码同 r30，r30 的 A/C 证据有效）；ui-targeted #77 在 head `c2712b01` 上跑（UI 代码与 `4ce077c8` 相同）。
- 未做下载选档耗时统计（《别离开》r32 创建到完成约 16s；12:25:34 cache-below → 12:25:38 resolved）。
- 无损失败（所有源都无无损）路径真机未重测，由单测覆盖；高品降档确认路径 r30 真机已测（只有高品→继续下载→320k 完成→删除）。
- UI 未跑全量（按改动增量）；r31 ipa 失败为 Version.xcconfig CRLF，已在 `c2712b01` 修；r33 gates 失败为 G06，已在 `4ce077c8` 修。
- Android / Windows 不发布；旧线 `ios/` 冻结未动；用户 681 条库保持（测试条目已删）。
