# evidence/v3-M8-22（2026-12-29，最终交付 r38 = 2.5.22 (29)）

> 老板 2026-12-29 14:26 要求：先做全源连通性测试看《别离开》有没有无损；下载选音质要按**所有音乐源**查找与下载；没有无损才返回无无损（要和音源对齐一致）。
> 计划 `docs/dev/v3-M8-22-plan.md`、需求 `docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md` §8。

## 1 最终包与提交链

- 最终包 **r38 = 2.5.22 (29)**：产品提交 **`a71f071d`**（基线 `7ca7aa55` = v2.5.21 r34）。
- IPA：`ipa/JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa` **6,993,174 B**，sha256 `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e`；`ipa/audit-ipa-r38.json` **16/16 ok**，版本 2.5.22 / 29。
- 提交链：`a62f3cab`（T74：searchesByMetadata 补查 + 下载时间档案 + 妖狐 name 身份修正 + G36/测试/基线 + 版本 2.5.22 (29)）→ `a71f071d`（G23：元数据空 id 种子改由 `Stream.swift` 唯一工厂 `TrackSeed.metadataSeed(on:)`；G36 锚点/红例同步）。两次提交均已 push `fix/m811` 与 main。

## 2 根因与修法

1. **全源连通性结论**：4 平台搜索可达（QQ `002hwtIV2QWZNl` 248s、网易 `1462631921` 248.768s、酷狗 `9037dd…` 248s；酷我官方搜索无原唱）；12 条取流腿里**只有 `kuwo.yaohu` 返回真 FLAC**（50,615,674 B / 1633 kbps / STREAMINFO 48kHz 24bit 2ch 248.768s / `vipmusic.level=lossless` / 歌词一致）；其余可达腿只有 320k/128k/98k 或故障。→ 有真无损，App 返回只有高品是 bug（漏源）。证据：`../v3-M8-21/network/connectivity-2026-12-29-1426*.json/.log`、`../v3-M8-21/network/verify-kuwo-yaohu-flac.json`（详见 `network/README.md`）。
2. **漏源根因**：下载选档只把 `SearchRescue` 搜索命中的平台当补源目标；酷我官方搜索无原唱 → 没有 kuwo 目标 → 能按歌名+歌手找歌的 kuwo.yaohu 从未被调用。修法：`StreamCapabilities.searchesByMetadata`（默认 false）+ 妖狐 true；`StreamEngine` 仅下载 upgrade 分支 `targets + metadataSearchTargets(for:already:)` 送 `resolveRescue`（对未覆盖且存在该能力腿的平台，用同一录音身份、platformID 空种子补查；在线播放不扫描）。
3. **同链路三个可及性问题**：① 妖狐 API 3.49s > 播放单腿 3s/尝试 1.5s×2；② https FLAC Range 3.27s > 嗅探 2s/1s（`network/verify-kuwo-yaohu-https.json` 实测 https 可取真 FLAC）；③ 妖狐 `songtitle` 是长展示串，过唯一 `IdentityEngine` 判 `.different`（`containmentMinLength=4`）→ 身份标题改取歌名 `name`（`songtitle` 仅缺 `name` 时兜底）。修法：`StreamTimingProfile.playback/.download`（下载单腿 5s / 尝试 4s / 嗅探 5s / 嗅探尝试 4s；`downloadResolve` 15s→25s）；`StreamAdapting.candidates` 增 `attemptBudget` 由引擎传入、12 条腿经 `StreamAdapterSupport` 统一转发；播放档案/口径不变（D-03）。

## 3 本地闸 / 测试 / CI

- 本地（head `a71f071d`）：`local/gates-a71f071d.log` = 33 闸 + 33 场考试 **66/66**（573.0s）；`local/core-tests-a71f071d.log` = Core/Domain **1846/0**（基线 1846）；adapters **40/0**（基线 40）；`kb.py check` 38 张；G36 T74 锚点 + 红例（`metadataSeed`/`searchesByMetadata`/`download` 档案/`attemptBudget`/妖狐 `name` 等）、G23、G06、G01 通过。
- CI（head `a71f071d`）：
  - **verify-fast #78**（run `52470907495`）**success**：gates 66/66、logic `Executed 1846 tests, with 0 failures`、adapters 40/0、A-1 演练通过（`ci/verify-fast-r38-*`、`ci/logs-52470907495/`）。
  - **ipa #38**（run `52470907540`）**success** → r38 IPA/audit（`ci/ipa-r38-*`、`ci/logs-52470907540/`）。
  - **ui-targeted run `52481100298`**（dispatch 精确子集 `DownloadsUITests PlayerUITests/testEveryPanelOpens`）**success**：`DownloadsUITests` **15 tests / 0 failures** + `PlayerUITests/testEveryPanelOpens` **passed**，合计 **16 tests / 0 failures / TEST SUCCEEDED**（`ci/ui-targeted-r38-*`、`ci/logs-52481100298/`）。推送触发的 ALL run `52470907468` 已改派取消；旧 head `a62f3cab` 的 verify/ipa/ui runs 被 G23 修复提交取代。
- 历史：`a62f3cab` 本地 66/66、1846/0、40/0 同通过；但本地 G23 在 commit 前拦下 `StreamEngine` 直构 `TrackSeed` → 修复为工厂后推 `a71f071d`（最终）。

## 4 真机（iPhone 15 / iOS 27.2.1 / USB / 全能签；详见 `device/README.md` 与 `device/r38-flac-verify.txt`）

- **r38 = 2.5.22 (29) `a71f071d`**，2026-12-29 15:41:29 `Installation succeed`（`device/install-r38-sign.log`）：
  - 播放页《别离开》→ 下载 → 选「无损」→ `r38-04`「正在解析音源…」→ `r38-05/06` 已下载（**没有**「只有高品，还要下载吗？」确认框）。
  - `device-downloads-r38-lossless-completed.json`：`status=completed`、`quality=lossless`、`actualQualityRaw=lossless`、`backendName=kuwo.yaohu`、`containerRaw=flac`、`receivedBytes=50615674`（`expectedBytes=totalBytes=50615674`）、`confirmedLower=false`。
  - `device/r38-flac-verify.txt`（拉回文件 50,615,674 B 核对后不留库；头 `664c6143`=`fLaC`、STREAMINFO 48kHz/24bit/2ch/248.768s、sha256 `d4d94a37522c1d0bc02621d696c5d86f4f0fab44c0905d518e87c12e1a82723f`）：50,615,674 B、头 `664c6143`（`fLaC`）、STREAMINFO 48kHz/24bit/2ch/11,940,887 samples=248.768s、sha256 `d4d94a37522c1d0bc02621d696c5d86f4f0fab44c0905d518e87c12e1a82723f`。
  - `device/r38-10-diag-viewer.png`（设置 → 播放诊断）：`15:48:12 stream.resolved target=qq_002hwtIV2QWZNl stage=rescue backend=kuwo.yaohu sourceDuration=248 kbps=1633 container=flac bytes=50615674`；`15:48:01 stream.cache-below-quality want=lossless`。
  - `r38-07-downloads-completed.png`（下载 Tab 已完成，681 首）→ `r38-08-swipe-actions.png`（左滑 编辑/删除）→ `r38-09-after-delete.png`（删除后 680 首）；`device-downloads-r38-after-clean.json`：680 条全 localFile、无 `qq_002hwtIV2QWZNl`；设备文件已删（AFC OBJECT_NOT_FOUND）。库计数口径（重装后 1 条 playbackCache 记录因容器路径变化被 App 启动清理；680 localFile 前后不变）见 `device/r38-flac-verify.txt`。

## 5 KB 判定

- **KB 本轮：已更新 KB-0037（追加 T74：漏源 + 慢腿/嗅探预算 + 妖狐 `songtitle` 身份字段 + 修法/G36/单测/证据路径 + r38 真机验证）**；`kb.py check` 38 张通过（`local/kb-check.log`）。

## 6 双裁判与交付

- **双裁判均 PASS**（按 `tools/dev/judge-v3.md`）：
  - **功能裁判 round3 PASS**（`judge/verdict-functional.json`，0 must_fix）：round1 FAIL（FM1–FM3：ARCHITECTURE/图旧测试规模、KB/需求旧 15s 预算、连通性 summary 统计口径）→ round2 FAIL（FM4–FM5：README 适配器 39、需求 §5 旧 15s 假设）均已修并归档为 `verdict-functional-round1.json` / `-round2.json`。
  - **证据对账裁判 round2 PASS**（`judge/verdict-evidence.json`，0 must_fix）：round1 FAIL（E1–E5 文档一致性：plan r35/681、docs/ios-v3/RELEASE 旧版本与断言数、HANDOFF HEAD、evidence README v38/缺 device README）已修并归档为 `verdict-evidence-round1.json` / `-round2.json`。终态 manifest（files=140，含 verdict/delivery/architecture 图）在最终回填提交重建。
- GitHub Release：**`v2.5.22`**（id `502140259`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.22）仅 r38 IPA（`delivery/github-release.json`，资产 `JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa` 6,993,174 B / sha256 `4c2d7e5b…`），About 已更新。
- 飞书群最终包：消息 **`om_x100b7c03b17e2cb4b309486c68ca7d6`**、`lark_fetch_verified=true`（`delivery/lark-send.json`、`lark-send.txt`、`lark-fetch-after-send.txt`、`lark-body.txt`）——只发一次最终包。
- Android / Windows 不发布；r34 / v2.5.21 不作为本轮最终包。
- CI 归档命名：`ci/verify-fast-r38-*` / `ci/ipa-r38-*` 为 fetch_ci 的 tag 命名，内容分别是 verify-fast #78（run 52470907495，head a71f071d）与 ipa #38（run 52470907540）。

## 7 未验 / 残余

- 无损失败（所有源都达不到所选档）真机路径未重测，由单测覆盖（返回低档/现确认流程不变）。
- 在线播放/弹窗/下载 Tab 未重拍真机（本轮 UI 代码零改动；r30/r32 证据 + 单测锁定播放预算不变）；`ui-targeted` 只跑精确子集 16 条（未跑全量；push 的 ALL run 已取消）。
- 重装 r38 后原 1 条 playbackCache 记录（《慌啥子嘛》）因容器 UUID 变化被 App 启动清理，缓存文件仍在，localFile 680 前后不变（非本轮产品改动）。
- Android / Windows 不发布；旧线 `ios/` 冻结未动。
