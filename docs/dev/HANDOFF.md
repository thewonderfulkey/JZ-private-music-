# HANDOFF · M8-22 交付（2026-12-29，产品提交 a71f071d；docs/evidence 提交链 ed50161c → 4f516d26 → 后续回填提交，HEAD 以 `git log -1 --oneline` 为准）

## 0 一句话状态
- **本轮目标（老板 2026-12-29 14:26）**：全源连通性测试 + 下载选档按所有音乐源查找/下载（《别离开》）。
- **已完成**：T74 全源连通性结论（仅 `kuwo.yaohu` 有真 FLAC）+ 下载选档查全所有可查音源（`searchesByMetadata` 补查 + 下载专用时间档案 + 妖狐 `name` 身份修正）；产品提交 `a62f3cab` → `a71f071d`（G23 工厂修正）；版本 **2.5.22 (29)**；最终包 **r38**（IPA 6,993,174 B / sha256 `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e` / audit 16/16）；CI：verify-fast #78 run 52470907495 success（gates 66/66、logic 1846/0、adapters 40/0）、ipa #38 run 52470907540 success、ui-targeted run 52481100298 success（16/0 TEST SUCCEEDED）；真机 r38 已装（15:41:29）并验证《别离开》无损拿到 `kuwo.yaohu` FLAC 50,615,674 B（fLaC/48k/24bit/248.768s），测试条目已删（680 localFile）；GitHub Release **`v2.5.22`**（id 502140259，仅 r38 IPA）。
- **收尾中（T75）**：证据对账裁判 round2 PASS（round1 E1–E5 已修）；功能裁判 round1 FAIL（FM1–FM3）已修 → round2 FAIL（FM4/FM5 残留）已修 → round3 复核中；飞书群最终包待双裁判 PASS 后发；最终回填提交与台账 done 收尾中。

## 1 本轮目标与非目标
- 要做什么：先做全源连通性测试看《别离开》是否有无损；下载音质选项要按所有音乐源查找/下载；没有无损才返回无无损（音源对齐一致）。
- 明确不做：不改在线播放口径（D-03 / FR-SRC-002 起播等待与首个成功即返回）、不改 `SearchRescue` 身份/排序、不改 `IdentityEngine`/`QualityPicker`、不改下载弹窗 v2/下载 Tab（T69/T70）、不碰旧线 `ios/`、`android/`、`desktop/`、不针对某首歌写特判、不把音频原文件入库。

## 2 任务台账（逐项，不得省略）
- [完成] T1–T73：历史已交付（见 `docs/dev/HANDOFF.md` 历史版与台账；上一交付 v2.5.21 (28) r34）。
- [完成] **T74 全源连通性测试 + 下载选档查全所有可查音源** — 改动：`JZCore/Stream.swift`（`searchesByMetadata`、`TrackSeed.metadataSeed(on:)`、`StreamAdapting.candidates(attemptBudget:)`）、`JZCore/Time.swift`（`StreamTimingProfile.playback/.download`、下载预算 5s/4s/5s/4s、`downloadResolve` 25s）、`JZDomain/Stream/StreamEngine.swift`（下载 upgrade 分支 `targets + metadataSearchTargets`、时间档案、预算传递）、`JZMusicAdapters/.../{QQ,Netease,KuwoKugou,StreamAdapterSupport}.swift`（适配器转发 `attemptBudget`、妖狐能力 + `name` 身份字段）、测试（`StreamEngineTests` +3、`TimeTests` +1、`RetryAdaptersTests` +1）、`g36_m8_10_contracts(.py/_test.py)`（T74 锚点 + 红例）、`test_baseline.txt`（1846/40）、`Version.xcconfig` 2.5.22 (29)。验证：本地 66/66、1846/0、40/0、kb 38；CI 全绿；真机 r38 `Downloads.json` quality=lossless/actualQualityRaw=lossless/backendName=kuwo.yaohu/containerRaw=flac/receivedBytes=50615674；拉回 fLaC + STREAMINFO 48k/24bit/2ch/248.768s；诊断 `stream.resolved stage=rescue backend=kuwo.yaohu container=flac`。证据：`evidence/v3-M8-22/`（device/network/ci/local）、`evidence/v3-M8-21/network/`。
- [进行中] **T75 M8-22 交付** — 已完成：Version/提交 push main、CI verify-fast/ipa/ui-targeted、真机 r38 安装+验证+清理、证据归档、文档/KB、manifest、GitHub Release v2.5.22；剩：双裁判 verdict 归档、飞书群发最终包 + lark_fetch 复核、最终回填提交（CHANGELOG/plan/HANDOFF/README 交付 ID）、台账 T74/T75 done。

## 3 未完成 / 阻塞
- T75 收尾（无阻塞）：① 证据对账 round2 PASS（`judge/verdict-evidence.json`）；功能裁判 round1 FAIL（FM1–FM3）→ round2 FAIL（FM4/FM5）均已修 → round3 复核（`judge/verdict-functional.json`）；② PASS 后发飞书群最终包（`tools/notify/lark.py`，一次只发最终包；`send_lark_record.py` + `lark_fetch` 复核）→ `delivery/lark-send.json`；③ 回填交付 ID/verdict 到 CHANGELOG/README/plan/需求/HANDOFF/evidence README，重建 manifest，docs-only 提交 push main `[skip ci]`；④ 台账 T74/T75 done（handoff_tasks，note 写验证+证据）。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811` = origin/main；产品提交 `a71f071d`（`a62f3cab` T74 → `a71f071d` G23）；docs/evidence 提交链 `ed50161c` → `4f516d26` → 后续回填提交（HEAD 以 `git log -1 --oneline` 为准）。
- 版本：`Version.xcconfig` 2.5.22 / 29（LF）；最终包 r38：`evidence/v3-M8-22/ipa/JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa` 6,993,174 B / sha256 `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e` / audit 16/16。
- 设备：iPhone 15 / iOS 27.2.1 / USB `00008120-0014286E36C2601E`；已装 r38（15:41:29 安装，全能签 192.168.2.241:8080，无线传输已开）；库 680 localFile（测试条目已删；重装 r38 后原 1 条 playbackCache 记录因容器 UUID 变化被 App 启动清理，缓存文件仍在；详见 `device/r38-flac-verify.txt`）。

## 5 已验证据 / 判据
- 本地（head `a71f071d`）：`local/gates-a71f071d.log` 66/66（573.0s）；`local/core-tests-a71f071d.log` 1846/0；adapters 40/0；`kb.py check` 38 张。
- CI（head `a71f071d`）：verify-fast #78 run `52470907495` success（gates 66/66、logic 1846/0、adapters 40/0、A-1）；ipa #38 run `52470907540` success；ui-targeted run `52481100298` success（`DownloadsUITests` 15 + `PlayerUITests/testEveryPanelOpens` = 16/0 TEST SUCCEEDED；推送 ALL run `52470907468` 已改派取消）。
- 真机 r38：`install-r38-sign.log`（15:41:29 Installation succeed）；`device-downloads-r38-lossless-completed.json`；`r38-flac-verify.txt`（50,615,674 B / fLaC / STREAMINFO 48k 24bit 2ch 248.768s / sha256 `d4d94a37…`）；`r38-04/05/06`（正在解析→已下载，无「只有高品」）；`r38-10-diag-viewer.png`（stage=rescue backend=kuwo.yaohu kbps=1633 container=flac bytes=50615674）；清理 `device-downloads-r38-after-clean.json`（680 localFile、无 qq_002hwtIV2QWZNl）+ `r38-08/09`。
- 交付：GitHub Release `v2.5.22` id `502140259`（仅 r38 IPA）已创建（`delivery/github-release.json`）；证据对账 round2 PASS，功能裁判 round3 复核中；飞书群记录待 PASS 后发（进行中）。

## 5b 本轮 KB
- **KB 本轮：已更新 KB-0037（追加 T74：漏源根因 + 慢腿/嗅探预算 + `songtitle` 身份字段 + 修法 + G36 锚点/红例 + 单测 + r38 真机验证）**；`kb.py check` 38 张通过；开工查：`kb.py search 无损/补源/妖狐/元数据`（妖狐/元数据无命中，读 KB-0037/KB-0024）。

## 6 允许改 / 未动文件 / 风险
- 允许改：`Stream.swift`、`Time.swift`、`StreamEngine.swift`、取流适配器 4 文件、相关测试、G36 闸+考试、`test_baseline.txt`、`Version.xcconfig`、`docs/**`、`evidence/**`、`CHANGELOG.md`、README/QUICKSTART/RELEASE/FAQ。
- 未动：在线播放口径/预算/补源首个成功即返回（D-03）、`SearchRescue` 身份排序、`IdentityEngine`/`QualityPicker`、下载弹窗 v2/下载 Tab（T69/T70）、下载状态机、旧线 `ios/`、`android/`、`desktop/`、用户库（680 localFile 不变）。
- 风险/未知（每条给建议）：
  1. 「所有源都没有所选档」真机路径未重测（单测覆盖；建议保留现有降档确认流程不变，后续如报障再用真机补）。
  2. `ui-targeted` 只跑精确子集 16 条（未跑全量；UI 代码本轮未改；建议全量夜间跑继续兜底）。
  3. 重装后 playbackCache 记录被启动清理属容器路径变化（缓存文件仍在；建议不作为产品问题，已在证据注明）。
  4. 上游音源可用性会变（妖狐 API 3.49s / 其它腿 521/500/502 是 2026-12-29 实测；建议后续同类问题先跑 `network/` 探针再判断漏源）。

## 7 新会话第一件事（≤3 条）
1. 读 `evidence/v3-M8-22/README.md`、`docs/dev/v3-M8-22-plan.md`、`judge/`、`delivery/` 与台账 T74/T75；确认旧会话 goal 为无/已停。
2. 若双裁判未完成：按 `tools/dev/judge-v3.md` 起功能裁判 + 证据对账裁判；FAIL 先修（文档/证据/代码），不得跳过。
3. PASS 后：发飞书群最终包 + lark_fetch 复核（只发一次）；回填交付 ID/verdict；重建 `evidence/v3-M8-22/manifest.json`；docs-only 提交 push main `[skip ci]`；台账 T74/T75 标 done。

## 8 旧会话 goal 状态
- goal：无（本会话未创建 goal；上一会话 goal 为无/paused）；状态：none；旧会话已停，不自动续跑。
