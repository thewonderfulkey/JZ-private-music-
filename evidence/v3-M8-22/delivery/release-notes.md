# JZ 音乐 2.5.22（build 29）· r38 最终包

**v2.5.22（build 29）** · 2026-12-29 · 产品提交 `a71f071d`

| 项 | 值 |
|---|---|
| 版本 | 2.5.22 / 29 |
| 文件 | `JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa`（本 Release 唯一资产） |
| 大小 | 6,993,174 B |
| SHA-256 | `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e` |
| 构建 | ipa #38（CI run 52470907540）· 包内核验 16/16 |
| 平台 | iPhone / iOS 17+（未签名 IPA，需自签） |

## 本版改了什么（老板 2026-12-29 14:26：全源连通性 + 下载选档查全所有可查音源）

1. **全源连通性测试（结论）**：4 平台搜索可达（酷我官方搜索无原唱）；12 条取流腿里**只有酷我妖狐腿 `kuwo.yaohu` 返回真 FLAC**——《别离开》HENRY刘宪华 50,615,674 B / 1633 kbps / STREAMINFO 48kHz·24bit·2ch·248.768s / `vipmusic.level=lossless`。存在真无损，App 只返回高品是**漏源 bug**。
2. **漏源修复**：下载选档只把 `SearchRescue` 搜索命中的平台当补源目标（酷我搜索无原唱 → 没有酷我目标 → 妖狐从未被调用）。现在下载 upgrade 分支会按同一录音身份、`platformID` 空种子补查「可按歌名+歌手元数据找歌」的平台（`StreamCapabilities.searchesByMetadata`；种子由 `TrackSeed.metadataSeed(on:)` 唯一工厂构造）；在线播放不扫描（D-03 不变）。
3. **同链路三个可及性根因**：① 妖狐 API 3.49s 超过播放单腿 3s/单次尝试 1.5s；② https FLAC Range 3.27s 超过嗅探 2s/1s；③ 妖狐 `songtitle` 是长展示串，过唯一 `IdentityEngine` 判 `.different` → 身份标题改取歌名 `name`。修法：下载专用时间档案 `StreamTimingProfile.playback/.download`（单腿 5s / 尝试 4s / 嗅探 5s / 嗅探尝试 4s；`downloadResolve` 15s→25s）；适配器候选接口接收引擎传的 `attemptBudget`；在线播放预算/口径不变。

## 验证

- **CI**（head `a71f071d`）：verify-fast #78（run `52470907495`）success——gates 66/66、Core/Domain `Executed 1846 tests, with 0 failures`、适配器 40/0、A-1 演练通过；ipa #38（run `52470907540`）success；ui-targeted run `52481100298`（dispatch 精确子集 `DownloadsUITests` 15 + `PlayerUITests/testEveryPanelOpens`）= 16 tests / 0 failures / TEST SUCCEEDED。
- **真机**（iPhone 15 / iOS 27.2.1，全能签）：r38（2.5.22 (29) `a71f071d`，15:41:29 安装）播放页《别离开》→ 下载 → 选「无损」→ 不再弹「只有高品」，下载完成；`Downloads.json`：`quality=lossless`、`actualQualityRaw=lossless`、`backendName=kuwo.yaohu`、`containerRaw=flac`、`receivedBytes=50615674`；拉回文件 50,615,674 B、`fLaC`、STREAMINFO 48kHz/24bit/2ch/248.768s、sha256 `d4d94a37522c1d0bc02621d696c5d86f4f0fab44c0905d518e87c12e1a82723f`；诊断 `stream.resolved stage=rescue backend=kuwo.yaohu container=flac`。
- 证据与裁判记录：`evidence/v3-M8-22/`（manifest / README / device / judge / delivery）。
- 在线播放、下载弹窗、下载 Tab 口径不变（UI 代码本轮未改；既有 r30/r32 真机证据 + 单测/G36 锁定）。

## 安装

见仓库 [docs/QUICKSTART.md](https://github.com/thewonderfulkey/JZ-private-music-/blob/main/docs/QUICKSTART.md)。Release 只包含这一个未签名 IPA；Android / Windows 不发布。
