# HANDOFF · v3-M8-21 已交付 · 2.5.21 (28) r34（2026-12-29 14:1x +08，产品提交 `4ce077c8`）

## 0 一句话状态
本轮（老板 12-29 群录屏三项 + 11:2x 追加）**已交付**：最终包 **r34 = 2.5.21 (28) `4ce077c8`**（6,983,910 B，sha256 `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3`，audit 16/16，ipa #34 run `52457218287`；verify-fast #75 run `52457218435` success：gates 66/66、logic 1842/0、adapters 39/0；ui-targeted #77 run `52449424568` success：DownloadsUITests 15/0 + PlayerUITests/testEveryPanelOpens，16 条 `TEST SUCCEEDED`，head `c2712b01` UI 代码同 `4ce077c8`）。**双裁判 PASS**（功能 round4 `evidence/v3-M8-21/judge/verdict-functional.json`；证据 round2 `verdict-evidence.json`；历史 FAIL verdict 全部保留）。**已 push main**（docs/evidence 首提交 `b682366a` + 终态 docs-only 提交在其上）；**GitHub Release `v2.5.21`**（id `501947023`）仅 r34 IPA；**飞书群已发**消息 `om_x100b7c00a516c4a4dc255a9fb3d4483`（`lark_fetch_verified=true`）。

## 1 本轮目标与非目标
- 目标：老板 12-29 10:17 群录屏三项 + 11:2x 追加：① 下载弹窗第二版（0.45 半遮盖 + 全宽贴底不透明面板 + 三档「选择音质」分组列表）；② 《别离开》无损取档（网易 gdstudio 真 FLAC，一类问题）；③ 下载 Tab 未真正开始下载不展示/不计角标；④ 功能裁判 F1（在线补源不得等全部候选）。
- 不做：在线播放口径（D-03；F1 修复即恢复旧口径）、`DownloadStatus.isActive`、SearchRescue 身份/排序、旧线 `ios/`/Android/desktop、用户 681 条库。

## 2 任务台账（全部完成）
- [完成] T67 弹窗 v1（被老板否，被 T70 取代）。
- [完成] T68 无损取档 — 三个根因链：跨平台补源（`78521f5e`）、不复用低档缓存（`78521f5e`）、`requireSatisfying` 前 3 候选不达所选档继续验剩余（`e1241f1b`）；r32 真机 FLAC 通过（`device/device-downloads-r32-lossless-completed.json`、`r32-flac-verify.txt`：fLaC 86,414,121 B sha256 `ac05a3ac…`、`r32-06-diag-viewer.png`）；r34 真机重验被上游 gdstudio HTTP 521 阻断（`device/r34-upstream-outage.txt`，如实 residual，未冒名）。
- [完成] T69 下载 Tab — `DownloadGroup.group(for:)` 仅 downloading/verifying→active；唯一 `DownloadListQuery`；r30 真机 `r30-13/19/20/21/22`。
- [完成] T70 弹窗 v2 — `891a33f2`；r30 真机 `r30-03..07`；KB-0026 v2 更正（旧段 SUPERSEDED）。
- [完成] T71 真机验证 + 证据归档 — r30（A/C）、r32（B）、r34（521 记录 + 清理）归档 `evidence/v3-M8-21/device/`；CI 归档 `evidence/v3-M8-21/ci/`。
- [完成] T72 证据包 + 文档 + KB + 双裁判 — `evidence/v3-M8-21/` README/manifest（283 files / 7 criteria）/judge（功能 PASS round4、证据 PASS round2；历史 FAIL 归档）；README/QUICKSTART/RELEASE/FAQ/ARCHITECTURE/CHANGELOG/plan/需求 切 2.5.21 (28) r34/4ce077c8；KB-0037/0038 新增 + KB-0026/KB-0024/KB-0017 更新（38 张；`local/kb-check.log` 已重跑 38 张）。
- [完成] T73 最终交付 — Release `v2.5.21`（id `501947023`，仅 r34 IPA）；飞书群 `om_x100b7c00a516c4a4dc255a9fb3d4483`；main push；终态 HANDOFF/manifest。

## 3 分支 / 提交 / CI / 设备
- `fix/m811` = `origin/main` = 最终 docs 提交（首提交 `b682366a`，在其上追加终态 docs-only 提交）。产品提交 `4ce077c8` 已包含在其历史中；产品树零差异（工作区只剩历史未跟踪杂物）。
- 候选链：r28 `cb23c00b`(24) → r29 `891a33f2`(25) → r30 `78521f5e`(26) → r31 `e1241f1b`(27, ipa #31 CRLF fail) → r32 `c2712b01`(27, 真机 FLAC 通过、被 F1 取代) → r33 `36b1613e`(28, gates G06 fail) → **r34 `4ce077c8`(28, 最终)**。
- CI：verify-fast #75（52457218435，4ce077c8）success；ipa #34（52457218287）success；ui-targeted #77（52449424568，head c2712b01）success；r31/r33 失败历史如实。
- 设备：iPhone 15 / iOS 27.2.1 / USB `00008120-0014286E36C2601E`；当前装 r34（13:39:41）；库 681 条（无《别离开》记录/文件）；全能签 http://192.168.2.241:8080。

## 4 证据路径
- `evidence/v3-M8-21/README.md`、`manifest.json`、`judge/*`（最终与历史 verdict）、`device/README.md` + 截图/JSON/录屏、`ci/`、`local/`、`network/`、`ipa/`（r28/r30/r32/r34 + audit）、`delivery/`（`github-release.json`、`lark-send.json`、`lark-fetch-after-send.txt`、`release-notes.md`、`lark-body.txt`）。

## 5 已验 / 未验 / 残余
- 已验：三项真机（r30 A/C、r32 B）；r34 重验无损被上游 gdstudio 521 阻断（非代码回归；下载路径与 r32 逐行等价）；verify-fast #75；ipa #34；ui-targeted #77（UI 代码同 r34）；双裁判双 PASS。
- 未验/残余：r34 真机无损成功未复现（上游 521；可待恢复后重试，不阻塞交付）；UI 未跑全量（按改动增量，UI #77 在 head c2712b01 上跑，UI 代码同 4ce077c8）；无损失败路径由单测覆盖；Android/Windows 不发布。

## 6 KB 判定
- 本轮：已更新 **KB-0037**（新增 + F1 追加 + r34 521 追加）、**KB-0038**（新增）、**KB-0026**（弹窗 v2 更正、旧段 SUPERSEDED）、**KB-0024**（requireSatisfying 追加）、**KB-0017**（CRLF→工作流剥离 `\r`）；`kb.py check` 38 张通过。

## 7 旧会话 goal 状态
- 未创建 goal（none）；无活跃 goal。
