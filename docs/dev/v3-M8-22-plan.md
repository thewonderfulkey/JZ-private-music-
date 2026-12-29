# v3-M8-22 计划（2026-12-29：全源连通性测试 + 下载选档查全所有可查音源）

> 基线：`fix/m811` / main @ `7ca7aa55`（v2.5.21 (28) r34 已交付）。
> 老板原话（2026-12-29 14:26，承接上一会话）：先做连通性测试看我们能拿到的全部音源是否有《别离开》的无损版；核心是下载音乐时对应音乐文件音质选项要按所有音乐源来查找和下载；没有无损时下载返回无无损版本才是对的；要和音源对齐一致。
> 交付版本：**2.5.22 (29)**（最终包 **r38** / GitHub Release v2.5.22 / 新飞书群消息；不得再拿 r34 当新修复最终包）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| 下载无损却弹只有高品/标准（《别离开》） | KB-0037（下载选档跨平台补源、缓存档位、前 3 候选截断、在线补源首个成功）、KB-0024（补源 alternates / 前 3 / 重试）、KB-0033（补源排序与缓存来源）；旧线 v2.4.19 `downloadPlatformRank` | **同类变体 / 新根因** | 上一轮修的是「本平台档位不足要跨平台补源 + 并行全量择优」；本轮发现**漏源**：只把 `SearchRescue` 搜索命中的平台当补源目标，酷我官方搜索无原唱 → 无 kuwo 目标 → 可按元数据找歌的 `kuwo.yaohu` 腿从未被调用。另测出 3 个同链路的可及性根因（慢腿预算、https 嗅探预算、`songtitle` 身份字段），全部在唯一 `StreamEngine` / 适配器能力层修，不写单首特判。 |
| 全源连通性测试 | 无卡片命中（`kb.py search 妖狐/元数据`）；上一会话已把脚本/结果落在 `evidence/v3-M8-21/network/` | 新问题（一次性实测，结论入库） | 复用既有探针脚本与 4 平台搜索 id；本轮只补 https 单次嗅探与预算测量，不重跑全量。 |

- 开工查 KB：`python tools/dev/kb.py search 无损`（KB-0037/KB-0024）、`search 补源`（KB-0037/KB-0033/KB-0024）、`search 妖狐/元数据`（无命中）→ 已读 KB-0037、KB-0024。
- 上一会话实测（`evidence/v3-M8-21/network/connectivity-2026-12-29-1426*.json/.log`、`verify-kuwo-yaohu-flac.json`）：4 平台搜索可达（QQ `002hwtIV2QWZNl` 248s、网易 `1462631921` 248.768s、酷狗 `9037dd…` 248s；酷我官方搜索无原唱）；12 条取流腿中仅 **kuwo.yaohu 返回真 FLAC**（50,615,674 B / 1633 kbps / STREAMINFO 48kHz 24bit 2ch 11,940,887 samples = 248.768s / `vipmusic.level=lossless` / 歌词一致）；其余只有 320k/128k/98k M4A 或故障（gdstudio 521、qq.luoyue 500、kugou.xinghai 502/403）。
- 本轮补充实测（`evidence/v3-M8-22/network/verify-kuwo-yaohu-https.json`，单次顺序请求）：kuwo.yaohu API `api_elapsed_s=3.49`；候选 URL 从 `http://` 改 `https://` 后 Range 206 成功（3.27s），STREAMINFO 一致 → https 可用；**3.49s / 3.27s 分别超过播放单腿 3s、单次尝试 1.5s、嗅探 2s/1s 预算** → 下载链需要独立时间档案。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Stream.swift`（`StreamCapabilities.searchesByMetadata`；`StreamAdapting.candidates` 增 `attemptBudget` 参数）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift`（下载专用单腿/尝试/嗅探预算 + `StreamTimingProfile.playback/.download`；`downloadResolve` 15s→25s）；
  - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift`（下载 upgrade 分支补查按元数据找歌的平台；时间档案按 `requireSatisfying` 选择；纯机械签名传递）；
  - `ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/{QQAdapters,NeteaseAdapters,KuwoKugouAdapters,StreamAdapterSupport}.swift`（适配器接收引擎给的 `attemptBudget`；`YaohuKuwoAdapter` 声明 `searchesByMetadata: true`、身份标题取 `name`）；
  - 测试：`JZCoreKit/Tests/.../{StreamEngineTests,PlaybackFakes,DownloadEngineTests,TimeTests}.swift`、`JZMusicAdapters/Tests/JZNetworkTests/RetryAdaptersTests.swift`；
  - `tools/gates/g36_m8_10_contracts.py` + `_test.py`（T74 锚点 + 5 条红例 + 夹具）、`tools/dev/test_baseline.txt`（1846 / 40）；
  - `ios-v3/App/Version.xcconfig`（2.5.21 (28) → **2.5.22 (29)**，保持 LF）；
  - `docs/**`、`CHANGELOG.md`、README/QUICKSTART/RELEASE/FAQ、`evidence/v3-M8-22/**`。
- **不许动**：在线播放口径（D-03 / FR-SRC-002：播放预算与首个成功即返回不变）；`SearchRescue` 身份/排序/`recordHistory:false`；`IdentityEngine`/`QualityPicker` 规则；下载弹窗 v2/下载 Tab 展示口径（T70/T69）；下载状态机；旧线 `ios/`、`android/`、`desktop/`、用户库（680 本地文件 + 1 条播放缓存记录；口径见 `evidence/v3-M8-22/device/r38-flac-verify.txt`）。
- **影响面**：取流引擎与 12 条取流腿的候选接口签名（同一个 `StreamAdapting` 协议；全部适配器机械转发 `attemptBudget`）；下载选档链（`quality:` 重载）；在线播放行为与预算不变（单测锁定 `playback` 档）。UI 零改动。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 |
|---|---|---|---|---|
| T74 | 全源连通性测试 + 下载选档查全所有可查音源（《别离开》酷我妖狐有真 FLAC） | 完成（CI + 真机 r38 通过） | Stream.swift、Time.swift、StreamEngine.swift、4 个适配器文件、测试、G36、基线、Version.xcconfig | 代码提交 `a62f3cab`（branch `fix/m811` + main）；本地：core 1846/0（`build/verify-logic.log`）、adapters 40/0（`build/adapter-tests.log`）、G36 gate+exam、G06、G01 通过；`evidence/v3-M8-22/network/verify-kuwo-yaohu-https.json`；CI verify-fast / ipa / ui-targeted 见 §5 |
| T75 | M8-22 交付：2.5.22 (29) 出包/真机《别离开》无损 FLAC/证据/双裁判/Release v2.5.22/飞书群/终态 | 完成（CI/真机/证据/双裁判/Release/飞书群/终态） | evidence/**、docs/**、CHANGELOG/README 等 | 真机 r38（a71f071d，15:41:29 安装）：`quality=lossless`、`actualQualityRaw=lossless`、`backendName=kuwo.yaohu`、`containerRaw=flac`、`receivedBytes=50615674`；拉回文件 `fLaC` + STREAMINFO 48k/24bit/2ch/248.768s；清理后 680 条全 localFile（测试前 681=680 localFile+1 playbackCache，重装后该播放缓存记录被启动清理，详见 `evidence/v3-M8-22/device/r38-flac-verify.txt`）；GitHub Release v2.5.22（id 502140259，仅 r38 IPA）；双裁判 PASS（功能 round3 / 证据 round2；round1/2 FAIL 已修并归档）；飞书群消息 `om_x100b7c03b17e2cb4b309486c68ca7d6`、`lark_fetch_verified=true` |

## 3 验收判据（对应用户原话）

- **R4.1 全源连通性结论**：给出《别离开》HENRY刘宪华 在所有可查音源的连通性结果与结论（存在真无损：kuwo.yaohu FLAC 50,615,674 B / STREAMINFO 48kHz 24bit 248.768s；其余可达腿只有 320k/128k/98k 或故障）。
- **R4.2 下载选档查全所有可查音源**：下载选某一档时，不仅查 `SearchRescue` 命中的平台，还要对「搜索未命中、但有可按歌名+歌手元数据找歌的腿」的平台补查（同一录音身份、platformID 空种子，过唯一 `IdentityEngine` 身份闸）；《别离开》选无损不再弹「只有高品」，拿到 `kuwo.yaohu` 真 FLAC；只有所有可查音源都达不到所选档时才返回低档（走现有确认流程）。
- **R4.3 在线播放不变**：不补查元数据腿；沿用 `playback` 时间档案（单腿 3s / 尝试 1.5s / 嗅探 2s / 尝试 1s）；本平台取到即返回、补源首个成功即返回（D-03 / FR-SRC-002）。
- **R4.4 结构与闸**：能力声明 + 时间档案单一来源；G36 锚点 + 红例锁定补查/预算/身份字段；单测覆盖下载补查/在线不扫描/预算档案/妖狐身份/https；测试基线只增不减。
- **交付判据**：当前依赖指纹上所有必须项 PASS + 功能裁判 PASS + 证据对账裁判 PASS；真机 r38 文件与记录取证；Release 仅 r38 IPA；飞书群最终包复核。

## 4 测试计划

- 本地：`wsl bash tools/dev/verify.sh --core-only`（1846/0）、`bash tools/dev/run_adapter_tests.sh`（40/0）、`bash tools/dev/verify.sh --gates-only`（33+33=66/66）、`python tools/dev/kb.py check`。
- CI：verify-fast（gates/logic/adapters，head a71f071d → #78）、ipa（#38 / r38）、ui-targeted（推送触发 ALL 已改派取消；dispatch 精确子集 16 条 → run 52481100298）。
- 真机：iPhone 15 / iOS 27.2.1（USB，全能签）：签名安装 r38 → 搜《别离开》→ 播放页下载选「无损」→ 不再弹降档确认，完成下载 → `Downloads.json` 断言 `quality=lossless`/`actualQualityRaw=lossless`/`backendName=kuwo.yaohu`/`containerRaw=flac`/`receivedBytes=50615674` → 拉回文件核对 `fLaC`/STREAMINFO 48k 24bit 2ch 248.768s → 左滑删除测试条目、库回 680 localFile（无 qq_002hwtIV2QWZNl；库计数口径见 `device/r38-flac-verify.txt`）。播放/下载既有回归（弹窗/列表/播放）。

## 5 交付记录（收尾回填）

- 代码提交：`a62f3cab`（T74）→ `a71f071d`（G23 元数据种子工厂修正，最终产品提交），均已 push `fix/m811` + `main`；docs/evidence `ed50161c` → `4f516d26`；Release `v2.5.22`（id `502140259`，target `a71f071d`）已创建（`evidence/v3-M8-22/delivery/github-release.json`）。
- CI（head `a71f071d`）：verify-fast #78 run `52470907495` success（gates 66/66、logic 1846/0、adapters 40/0、A-1）；ipa #38 run `52470907540` success → r38（`audit-ipa-r38.json` 16/16）；ui-targeted run `52481100298` success（`DownloadsUITests` 15 + `PlayerUITests/testEveryPanelOpens`，16/0 `TEST SUCCEEDED`）。旧 head `a62f3cab` 的 verify-fast/ipa/ui（52468892230/293/323）被 G23 修复提交取代/取消；推送触发的 ALL ui run `52470907468` 已改派取消。
- 最终包：**r38 / 2.5.22 (29)**，`JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa` 6,993,174 B / sha256 `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e` / audit 16/16；真机 15:41:29 安装 r38，验证见 `evidence/v3-M8-22/device/`。
- 真机/证据：`evidence/v3-M8-22/`（真机 r38 《别离开》`kuwo.yaohu` 真 FLAC 50,615,674 B / fLaC / 48kHz 24bit 248.768s；清理 680 条）；
- 双裁判：功能 round3 PASS（round1 FM1–FM3、round2 FM4–FM5 已修并归档）、证据对账 round2 PASS（round1 E1–E5 已修并归档）；终态 manifest 已重建（含 verdict 与 delivery 记录）；
- 飞书群：最终包消息 `om_x100b7c03b17e2cb4b309486c68ca7d6`、`lark_fetch_verified=true`（`evidence/v3-M8-22/delivery/lark-send.json`、`lark-fetch-after-send.txt`）；Release `v2.5.22`（id 502140259）仅 r38 IPA。

## 6 KB 判定

- 开工查：KB-0037、KB-0024、KB-0033；`kb.py search 妖狐/元数据` 无命中。
- **本轮结论：已更新 KB-0037（追加 T74：下载选档只补搜索命中平台漏掉按元数据找歌的腿；妖狐腿慢预算/https 嗅探/songtitle 身份字段三个同链路根因；有效修法与 G36 锚点/红例/证据路径）。** 收尾跑 `python tools/dev/kb.py check` 记录张数与日志。
