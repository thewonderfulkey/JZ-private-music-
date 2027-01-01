# HANDOFF · v3-M8-25（2027-01-02 00:1x，HEAD d1186b79）

## 0 一句话状态
本轮承接：完成 T105–T110、T114、T115、T116–T118。**代码已全部落码并推送 fix/m811（head d1186b79）；候选包 r70 = 2.5.26 (33) 已出（审核 17/17）；verify-fast 53160881922 success（2012/0）；ui-targeted 53160886655 跑中（scope 4 条）；等老板 r70 手动录屏验证（T114/T116/T117/T118），然后证据/双裁判/Release。** 手机离线（老板 2027-01-01 18:28 起）：Agent 出包+测试单，老板手动装包、一条连续录屏发交付群，Agent 拉取逐帧核对。

## 1 本轮目标与非目标
- 要做什么：T105 播放页更多菜单收口；T106/T108 分享卡片与一键自动歌曲分享；T107/T109/T110 识曲灵动岛/单轮/手动重试/后台开关/结果动作；**T114 分享卡片重设计（老板三轮：太丑 → 仿「最新单曲/我的歌单」→ 选 D2a 黑胶：封面缩小居中、黑胶唱片右侧滑出、信息放大居中、霞鹜文楷内置字体、朱砂短线、底部居中）**；T115 识别自动弹灵动岛；T116 小卡改灵动岛文案；T117 结果/灵动岛「播放」暂停恢复；T118 仅 Wi-Fi 下载+蜂窝分享已缓存不拦；UI targeted 五红修复；出新包；证据包/双裁判/push/Release。
- 明确不做：听歌识曲「小卡」（老板：不做了，用灵动岛代替）；T102/T104（老板取消）；自动续轮；跨 App 悬浮窗/内录；分享链接/二维码/签名；新字体仅用于分享卡片（不替换全局字体）。

## 2 任务台账（现行，未完成 10 项）
- T105 [doing] 更多菜单只留分享 — r47 手动录屏已验（`device/r47-manual-more-menu-t328.png`）；UI 五红已修（见 §3）；待最终 UI 全绿 + Release。
- T106 [doing] 分享形态 — 歌曲一键自动（T108）沿用 r47 验证；卡片按 T114 重做；待 r70 真机截图 + Release。
- T107 [doing] 识曲离开不停+灵动岛+快捷入口 — r63/r65/r67/r47 已验证；T116 文案已落码；待 r70 验证 + Release。
- T108 [doing] 分享歌曲一键自动 — r47 验证（关 Wi-Fi-only 后成功 36.4MB/2.7MB）；T118 已修分享拦截顺序；待 r70 验证仅 Wi-Fi 下载开+5G 分享正在播的歌。
- T109 [doing] 识曲不自动续轮 + 手动重试 — r63/r65/r67 验证；待 Release。
- T110 [doing] 华为细节 — r47 手动录屏大部分通过；T117 修「灵动岛播放暂停」；待 r70 验证 + Release。
- T114 [doing] 分享卡片重设计 — 已选 D2a 黑胶并落码（`ShareCardView` 重写、霞鹜文楷 Medium OFL 子集 4,849,808 B 内置、DesignTokens 新令牌、Info.plist UIAppFonts、pbxproj Resources 登记）；样张 `evidence/v3-M8-25/t114-samples/round3/`；待 r70 真机录屏（卡片预览/发送/缺封面占位）。
- T116 [doing] 小卡取消→灵动岛文案 — 已落码（开关「开启后台识别」+ 说明）；待 r70 真机看文案。
- T117 [doing] 结果/灵动岛「播放」暂停恢复 — 已落码（`QueueStarting.playAndStart`，T32 列表点行不变，+3 单测）；待 r70 真机验证。
- T118 [doing] 仅 Wi-Fi+蜂窝分享已缓存不拦 — 已落码（`StreamServing.resolveLocalOrCached`，先本地/缓存再拦，+5 单测）；待 r70 真机验证。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. 看 ui-targeted 53160886655（head d1186b79，scope `PlayerUITests/testLyricsLineSeekAndBackToCurrent`、`testShareCardPreviewGeneratesAndSends`、`testShareSongFreshAutoResolvesAndSends`、`SystemSurfaceUITests/testMoreMenuShareOpensShareSheet`）结果；若红拉日志修。历史：53143515270（0bc679d2，6 条 scope）只剩歌词 1 条红（4s 自动回位窗口 < 慢 runner 查询）→ 已加 `JZ_LYRIC_AUTO_RETURN_SECONDS=30`（AppContainer.makeTuning，仅 DEBUG+demo，正式默认 4s 不变）+ setUp 注入；本 head 应绿。
2. 等老板按 `evidence/v3-M8-25/manual-test-r48.md` 用 **r70**（2.5.26 (33)）录一条连续视频发交付群；拉取（`python tools/notify/lark_fetch.py --limit 12 --out .tmp-m826/lark/r48`，chat_id oc_7415e1f3f566578d75b858996e5b39e8）逐帧核对：T114 卡片新样式（黑胶+居中+霞鹜文楷）/缺封面占位；T116 开关新文案；T117 灵动岛/结果页「播放」暂停恢复；T118 仅 Wi-Fi 下载开+5G 分享正在播的直接成功、未缓存仍拦；更多菜单/已下载分享回归。
3. 未通过则修码/重出包（fast-ipa）；通过则：证据包（`evidence/v3-M8-25/README.md` 更新、manifest（照 M8-24 scripts/build_manifest.py））→ 双裁判（证据对账 + 功能，`tools/dev/judge-v3.md`）→ 文档（CHANGELOG 占位更新、plan 状态、HANDOFF）→ commit+push main+fix/m811 → GitHub Release v2.5.26（仅 r70 IPA）→ T105–T110/T114/T116–T118 标 done。

## 4 当前分支 / worktree / 版本
- 分支 fix/m811，HEAD d1186b79（已 push）。未提交：`evidence/v3-M8-25/README.md`（更新）、`evidence/v3-M8-25/manual-test-r48.md`（新）、`docs/dev/HANDOFF.md`（本文件）——docs-only 提交（`[skip ci]`）。
- 版本 2.5.26 (33)（Version.xcconfig）；候选包 **r70**：`evidence/v3-M8-25/ipa/final-d1186b79/JZ-Music-v2.5.26-d1186b7-r70-ios-unsigned.ipa`（10,748,246 B，sha256 `6476a71ba98f665e41476a79ae8cb43dd8d8c3a184a5d501a497888743a5576e`，audit 17/17；包内含 `LXGWWenKai-Medium.ttf` 4,849,808 B + Info.plist UIAppFonts）。上一版 r47（2.5.25 (32)）在手机上，已被 r70 取代。
- 手机：离线（老板手里，可手动测试/录屏）；电脑默认输出音量在 T115 验证后已还原 0/静音（手动识曲测试前老板需把电脑音量开 100% 不静音）。

## 5 已验证据 / 判据
- 本地（T114 落码后）：gates 66/66（`.tmp-m826/gates-t114.log`，599.9s）；`kb.py check` 61 张；`check_pbxproj_v3.py` 通过；G06/G12 通过。
- CI（d1186b79）：verify-fast 53160881922 success（attempt2；attempt1 logic 偶发 `GenrePrefetchEngineTests.testLibraryPrefetchIsSerialAndPersists` 1 失败，与改动无关；重跑 2012/0）；fast-ipa 53160891681 success → r70；gates/adapters success；ui-targeted 53160886655 跑中。
- 前次 UI targeted 52993537166（6847db86，29 tests/5 failures）→ 五红修复（tick 2000、等待 30s、歌词 demo 时长缝、隐藏 Tab AX→底栏选中态、分享/歌词重试）；53143515270（0bc679d2，6 tests）只剩歌词 1 条（已修）；53143505622（0bc679d2）logic 因测试参数顺序（`network` 须在 `local` 前）红 → 已修（StreamEngineTests）。
- 真机：r47 手动录屏（`device/r47-manual-*.png`）；r63/r65/r67 证据；T114/T116/T117/T118 待 r70 录屏。
- KB：KB-0057（追加慢 runner 五红复盘）、KB-0058（追加 T118）、KB-0059（追加 T116）、KB-0060（T117 新增）、KB-0061（T114 新增）；61 张。

## 5b 本轮 KB（知识库本体）
- 开工前查重：`kb.py search playAndStart/分享 缓存/UI 测试 tick` 无命中 → 新建；读了 KB-0057/0058/0059。
- 已更新：KB-0060 新增、KB-0058/0059/0057 追加（提交 0bc679d2）；KB-0061 新增（提交 eed1dc28）；`kb.py check` 61 张通过。
- `KB 本轮：已更新 KB-0057/0058/0059/0060/0061`。

## 6 允许改 / 未动文件 / 风险
- 允许改：识曲文案/播放入口/分享拦截顺序/分享卡片（ShareCardView/DesignTokens/字体资源/Info.plist/pbxproj）/版本/CHANGELOG/需求/计划/KB/证据/UI 测试时序。
- 未动：下载主流程/记录/目录、旧线 ios/、App Group、CarPlay、搜索、全局字体（只新增分享卡片专用令牌与字体资源）。
- 必须处理的风险（都已入台账编号）：T114/T116/T117/T118 待 r70 真机验证（T114/116/117/118 doing）；ui-targeted 待绿；最终证据/双裁判/Release 未做。T102/T104 已取消。
- 注意：字体子集行：`LXGWWenKai-Medium.ttf`（4.85MB）已进仓库 + IPA（IPA 7.74MB → 10.75MB）；极少数非 GB2312/Big5 常用字由系统字体兜底。

## 7 新会话第一件事（≤3 条）
1. 读本文 §3；查 ui-targeted 53160886655 结果（`python .tmp-m825/ci.py info 53160886655`；红则 `logs` 拉日志修）。
2. 等老板 r70 录屏并逐帧核对（T114/T116/T117/T118）；通过后更新 `evidence/v3-M8-25/README.md` + manifest + 双裁判 + CHANGELOG/plan/README + Release。
3. 若老板反馈卡片/字体还要改：只改 `ShareCardView`/`DesignTokens`（G12 令牌）与样张，重出包复测。

## 8 旧会话 goal 状态
- 本会话 goal `goal-643503f3-9a24-4a4b-a159-80793c3faf0c`（目标同 §1）active；若交接则按规矩 pause 旧 goal，新会话在 Private_music 工作区承接同一目标。
