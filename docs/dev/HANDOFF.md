# HANDOFF · v3-M8-21 / 2.5.21 (28) r34（2026-12-29 13:5x +08，最终包 `4ce077c8`）

## 0 一句话状态
三项需求（弹窗 v2 / 无损取档 / 下载 Tab 展示）代码、测试、闸、CI、真机证据已完成：**最终包 r34 = 2.5.21 (28) `4ce077c8`**（6,983,910 B，sha256 `6fc55871…`，audit 16/16，ipa #34 run `52457218287`，verify-fast #75 run `52457218435` success：gates 66/66、logic 1842/0、adapters 39/0；ui-targeted #77 run `52449424568` success：DownloadsUITests 15/0 + PlayerUITests/testEveryPanelOpens，16 条 TEST SUCCEEDED，head `c2712b01` UI 代码同 `4ce077c8`）。功能裁判 round1 FAIL（F1 在线补源等全部候选）已在 `36b1613e` 修、`4ce077c8` 做 G06 拆 extension（actor ≤400 行）；**双裁判 PASS**（功能 round4 `judge/verdict-functional.json`，历史 F1/F2/F3/F4/F5 均修并归档；证据 round2 `judge/verdict-evidence.json`，历史 E1–E6 均修并归档）。**未发群、未 Release。** 最终包 r34 真机重验无损被上游 gdstudio HTTP 521 阻断（非代码回归；r32 `c2712b01` 真机已取到 FLAC）；文档/证据如实写为 residual，未冒名。

## 1 本轮目标与非目标
- 目标：老板 12-29 群录屏三项 + 11:2x 追加（弹窗 v2 半遮盖+贴底不透明+三档分组列表；《别离开》无损取档；下载 Tab 未开始不展示）；功能裁判 F1 修复。
- 不做：在线播放口径（D-03；F1 修复即恢复旧口径）、`DownloadStatus.isActive`、SearchRescue 身份/排序、旧线 `ios/`/Android/desktop、用户 681 条库。

## 2 任务台账（逐项）
- [完成] T67 弹窗 v1（被老板否，被 T70 取代）。
- [完成] T68 无损取档 — 三个根因链：跨平台补源（`78521f5e`+`QualityPicker`）、不复用低档缓存（`78521f5e`）、`requireSatisfying` 前 3 候选不达所选档继续验剩余（`e1241f1b`）；r32 真机 FLAC 通过（`device/device-downloads-r32-lossless-completed.json`、`r32-flac-verify.txt`：fLaC 86,414,121 B sha256 `ac05a3ac…`、`r32-06-diag-viewer.png`：stage=rescue backend=netease.gdstudio kbps=2779）；r34 真机重验被 gdstudio 521 阻断（`device/r34-upstream-outage.txt`）。
- [完成] T69 下载 Tab — `DownloadGroup.group(for:)` 仅 downloading/verifying→active；唯一 `DownloadListQuery`；r30 真机 `r30-13/19/20/21/22`。
- [完成] T70 弹窗 v2 — `891a33f2`；r30 真机 `r30-03..07`；KB-0026 已补正（旧段 SUPERSEDED）。
- [进行中] T71 真机验证 + 证据归档 — r30（A/C）、r32（B）、r34（521 失败记录 + 清理）全部归档 `evidence/v3-M8-21/device/`（`device/README.md`）；CI `ci/` 归档齐（verify-fast r31/r32/r33、ipa r32/r33、ui-targeted r32=#77、logs-52457218435、logs-52457218287、logs-52449424568）。
- [完成] T72 证据包 + 文档 + KB + 双裁判（双裁判 PASS） — README/QUICKSTART/RELEASE/FAQ/ios-v3 README/CHANGELOG 切 2.5.21 (28) r34/4ce077c8/6,983,910 B/sha/verify #75/ipa #34/UI #77；`evidence/v3-M8-21/README.md`/`manifest.json`（273 files / 7 criteria，reviewers pending）/`judge/judge-request-*.md`/`judge/verdict-functional-round1.json`；KB-0037/0038 新增 + KB-0026/KB-0024/KB-0017 更新（38 张）；**双裁判 round2 运行中**。
- [未开始] T73 最终交付 — 双裁判 PASS 后：把两个 verdict 存 `judge/verdict-functional.json`、`judge/verdict-evidence.json` → 重建 manifest（`python evidence/v3-M8-21/scripts/build_manifest.py`，会自动纳入 judges；若 FAIL 先修/归档 round1 verdict）→ `docs/evidence` 提交 push main → `python evidence/v3-M8-21/scripts/publish_github_release.py --tag v2.5.21 --target <main commit> --ipa evidence/v3-M8-21/ipa/JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa --notes evidence/v3-M8-21/delivery/release-notes.md` → `python evidence/v3-M8-21/scripts/send_lark_record.py --title "JZ 音乐 2.5.21 (28) r34 最终包" --body-file evidence/v3-M8-21/delivery/lark-body.txt --file <ipa> --out evidence/v3-M8-21/delivery` → 复核 → 重建 manifest（delivery）→ 更新 evidence README §6、CHANGELOG 交付行、HANDOFF 终态 → docs-only 提交 push → ledger T71/T72/T73 done → handoff_library card/note。

## 3 分支 / CI / 设备
- `fix/m811` = `origin/main` = `4ce077c8`（已 push）。未提交：本轮 docs/evidence（+历史杂物）。产品树已提交零差异（除 docs/evidence）。
- 提交链：`cb23c00b`(24) → `891a33f2`(25) → `78521f5e`(26) → `e1241f1b`(27, r31 ipa #31 CRLF fail) → `c2712b01`(27, r32 真机 FLAC 通过、被 F1 取代) → `36b1613e`(28, F1；r33 gates G06 fail) → `4ce077c8`(28, 最终 r34)。
- 最终 head `4ce077c8`：verify-fast #75（run `52457218435`）success（gates 66/66、logic 1842/0、adapters 39/0）；ipa #34（run `52457218287`）success；ui-targeted #77（run `52449424568`，head `c2712b01`，UI 代码同 `4ce077c8`）success（15+1 tests 0 failures，TEST SUCCEEDED）。push 触发的 ALL UI runs 已取消。
- 设备：iPhone 15 / iOS 27.2.1 / USB `00008120-0014286E36C2601E`；当前装 r34（13:39:41）；库 681 条（无《别离开》记录/文件）；全能签 http://192.168.2.241:8080。

## 4 证据路径
- `evidence/v3-M8-21/README.md`（§6 的 `@@JUDGES@@`/`@@DELIVERY@@` 待回填；§4 已写 r34 521 记录）、`device/README.md`、`device/r34-upstream-outage.txt`、`device/r34-*`、`r32-*`、`r30-*`。
- `evidence/v3-M8-21/ci/`：verify-fast-r33-*.json + logs-52457218435、ipa-r33-*.json + logs-52457218287、ui-targeted-r32-*.json + logs-52449424568、verify-fast-r31/r32 历史。
- `evidence/v3-M8-21/local/`：gates-cb23c00b 66/66（568.2s）、core-tests-final-1838、g36-gate/exam、kb-check。
- `evidence/v3-M8-21/ipa/`：r28/r30/r32/r34 IPA + audit；最终 r34 IPA `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa` + `audit-ipa-r34.json`。

## 5 已验 / 未验
- 已验：r30 弹窗 v2 + 下载 Tab；r32 无损 FLAC；最终 r34 仅重验无损被 gdstudio 521 阻断（代码 diff 证明下载路径与 r32 等价）；verify-fast #75、ipa #34、ui-targeted #77；G06/G36 gate+exam；kb check 38 张；本地 gates（cb23c00b 时点 66/66）。
- 未验：双裁判 round2（运行中）；Release v2.5.21 / 飞书群；r34 真机无损成功（上游 521 恢复后可重试，作为 residual）。

## 6 允许改 / 未动 / 风险
- 已提交产品：`StreamEngine.swift`、`StreamEngineTests.swift`、`g36_m8_10_contracts.py/_test.py`、`Version.xcconfig`、`test_baseline.txt`、`ios-v3-ipa.yml`/`ios-v3-fast-ipa.yml`；docs/evidence 见上。
- 未动：在线播放口径（F1 后恢复旧口径）、SearchRescue 身份/排序、适配器、PlaybackReducer、旧线、android/desktop、用户库。
- 风险与建议：① 双裁判若 FAIL，must_fix 必须关闭并保留 round1 verdict，再复判；② 交付只发 r34 IPA，一个候选只发一次（send_lark_record 有重复发送保护）；③ r34 真机无损 521 是上游故障，不要为它改代码/加特判；如 gdstudio 恢复可在 r34 真机重试并补证据（不阻塞已由 r32 验证的同一代码路径，但需裁判认可）；④ Version.xcconfig 保持 LF。

## 7 新会话第一件事（≤3 条）
1. 收集双裁判结果（`judge-functional-r2`、`judge-evidence` 子代理通知），存 `evidence/v3-M8-21/judge/verdict-functional.json`、`verdict-evidence.json`；FAIL 则修 + 归档 round1 + 复判。
2. 重建 manifest（`python evidence/v3-M8-21/scripts/build_manifest.py`）→ docs/evidence 提交 push main → Release v2.5.21（仅 r34 IPA，命令见 §2 T73）→ 飞书群 + 复核。
3. 回填 evidence README §6、CHANGELOG 交付行、manifest（delivery）、HANDOFF 终态；docs-only 提交 push；ledger T71/T72/T73 done；handoff_library card/note。

## 8 旧会话 goal 状态
- 未创建 goal（none）；旧会话已停，不自动续跑。
