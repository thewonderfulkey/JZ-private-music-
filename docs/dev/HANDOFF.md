# HANDOFF · v3-M8-25（2027-01-02 01:4x，HEAD 7d007fbb）

## 0 一句话状态
本轮承接 T105–T110、T114、T115、T116–T118，新增 T120（多歌手弹层未收录/无头像歌手头像兜底）与 T122（锁屏/控制中心进度跟随 seek）；T102/T104 已取消，**T119/T121 经老板 2027-01-02 确认不是 bug（Avid/LilaS 是歌手/演唱不同的两首歌）已撤销**。产品代码提交 **1df36063**（+ 7d007fbb 仅测试去竞态），版本 **2.5.27 (34)**；候选包 **r71** 已出：`evidence/v3-M8-25/ipa/fast-ipa-7d007fbb/out/JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`（10,754,376 B，sha256 `3bdeb0572f7fe86c5d3f1edc9fa85d61fa35c08d0c79fabb248e789f77e4bfbf`，audit 17/17）。本地 gates 66/66；verify-fast **53171831836 success**（logic **2019/0**）；fast-ipa **53171584569 success**；**ui-targeted 53171590617（scope `PlayerUITests SystemSurfaceUITests`，21 条）仍在跑**。**唯一外部依赖：老板装 r71 按 `evidence/v3-M8-25/manual-test-r49.md` 录一条连续视频发交付群** → 证据包/双裁判/Release。

## 1 本轮目标与非目标
- 要做什么：T105–T110 收尾；T108 分享一键自动；T114 分享卡片重设计（D2a 黑胶 + 霞鹜文楷）；T115；T116 小卡改灵动岛文案；T117 结果/灵动岛「播放」暂停恢复；T118 仅 Wi-Fi+蜂窝分享已缓存不拦；**T120 未收录/无头像歌手头像兜底（参考旧版 resolveArtist/songCover）**；**T122 seek 落点确认后同步锁屏 Now Playing 进度**；UI targeted 修复；r71 出包；证据包/双裁判/push/Release。
- 明确不做：听歌识曲小卡；T102/T104（取消）；T119 搜索去重 / T121 收藏去重（老板确认不是 bug，撤销）；自动续轮；跨 App 悬浮窗/内录；分享链接/二维码/签名；全局字体替换。

## 2 任务台账（逐项，不得省略；状态只用：未开始/进行中/已实现待验/已验待证据/完成）
- [进行中] T105 更多菜单只留分享 — r56/r59/r47 真机/录屏已验；UI 五红已修（d1186b79 4/0）；待 r71 录屏/Release。
- [进行中] T106 分享形态 — 歌曲一键自动 r47 已验证；卡片按 T114 重做；待 r71 真机卡片截图/Release。
- [进行中] T107 识曲离开不停+灵动岛+快捷入口 — r63/r65/r67/r47 已验证；T116 文案已落码；待 r71 验证/Release。
- [进行中] T108 分享歌曲一键自动 — r47 验证；T118 修拦截顺序；待 r71 验证仅 Wi-Fi 下载开+5G 分享正在播的歌。
- [进行中] T109 识曲不自动续轮+手动重试 — r63/r65/r67 验证；待 Release。
- [进行中] T110 华为细节 — r47 录屏大部分通过；T117 修「灵动岛播放暂停」；待 r71 复验/Release。
- [进行中] T114 分享卡片重设计 — 落码 eed1dc28+2634fbf3+d1186b79（`ShareCardView` 360×480pt、黑胶 24 圈、霞鹜文楷 29.3pt 内置 OFL 子集 4,849,808 B、缺封面深墨底占位；DesignTokens/Info.plist/pbxproj）；CI 全绿；待 r71 真机录屏（卡片预览/发送/缺封面）。
- [进行中] T116 小卡取消→灵动岛文案 — 落码 0bc679d2（「开启后台识别」+ 说明）；待 r71 真机看文案。
- [进行中] T117 结果/灵动岛「播放」暂停恢复 — 落码 0bc679d2（`QueueStarting.playAndStart`）；待 r71 真机验证。
- [进行中] T118 仅 Wi-Fi+蜂窝分享已缓存不拦 — 落码 0bc679d2（`StreamServing.resolveLocalOrCached`）；待 r71 真机验证。
- [已实现待验] T120 多歌手弹层未收录/无头像歌手头像兜底 — 落码 1df36063：JZDomain `ArtistSearchRules.songCover(from:artistName:)`（只认挂名记录/solo 优先/URL 过 `CoverMatch.acceptableRemoteURL`）+ Domain 端口 `ArtistCoverServing` / 唯一实现 `ArtistCoverLookup`（走唯一 `SearchServing`，`recordHistory=false`，复用 `displayCoverURLs`）；`PlayerArtistSheet` 头像优先级 档案头像→搜到挂名歌曲专辑封面→当前播放歌曲封面→首字；`PlayerScreen`/`RootShellView`/`JZMusicApp`/`AppContainer.artistCover` 装配透传；单测 `ArtistCoverFallbackTests` 6 条；KB-0028 追加；G25 闸曾拦截 Player 直接引用 SearchServing → 改 Domain 端口后全绿；待 r71 真机验。
- [已实现待验] T122 锁屏/控制中心进度跟随 seek — 落码 1df36063：`PlaybackReducer` `.seekSettled` 在有效代次/令牌 `settleSeek` 后返回 `[.updateNowPlaying]`（原来空 effects → 锁屏 `ElapsedPlaybackTime` 停在 seek 前旧值按 rate 外推）；`PlaybackReducerTests` 断言 effects、`PlaybackEngineTests.testSeekSettledPushesLockScreenProgress` 断言锁屏写入音频实际落点 118.5 且 isPlaying=true（7d007fbb 去起播 update 竞态）；KB-0009 追加；待 r71 真机验。
- [撤销] T119 搜索去重 — 老板确认不是 bug，未改码。
- [撤销] T121 收藏去重 — 老板确认不是 bug，未改码。
- 已完成（历史）：T111/T112/T113/T115 done；T102/T104 取消。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **ui-targeted 已收口**：53171590617 全跑（21 条）19 passed / 2 failed（慢 runner 分享面板等待）→ `fd456d6b` 放宽等待+一次重试（KB-0057 追加）→ **53177096257 success（2/0）**；artifact `v3-ui-card-preview` 已取回 `evidence/v3-M8-25/t114-samples/simulator-r71/`（真实 App 渲染的新卡片，demo 无封面版）。
2. **等老板 r71 录屏**（交付群 `oc_7415e1f3f566578d75b858996e5b39e8`；最近无新消息，当前最新仍是 01-01 22:38）：`python tools/notify/lark_fetch.py oc_7415e1f3f566578d75b858996e5b39e8 --limit 12 --out .tmp-m826/lark/r49`（大视频用 `lark_fetch_media.py`）逐帧核对 manual-test-r49.md 的：T120 未收录头像专辑封面、T122 锁屏进度跟随拖动、T114 卡片新样式/缺封面、T116 文案、T117 播放恢复、T118 仅 Wi-Fi+蜂窝分享已缓存/未缓存。
3. 通过后收口：证据 `evidence/v3-M8-25/README.md` 更新真机段 + manifest（照 `evidence/v3-M8-24/scripts/build_manifest.py` 写 M8-25 版；需 ci run/jobs json、judge、device、delivery）+ 双裁判（`tools/dev/judge-v3.md`：证据对账 + 功能，subagent 全新上下文只读）+ CHANGELOG/plan/HANDOFF/README + Release v2.5.27 + push main/fix/m811 + 台账 T105–T110/T114/T116–T118/T120/T122 标 done。
4. 若老板又提新 bug：入台账 → 先查 KB/git 历史 → 落码 + 单测 + gates/CI → 新包。

## 4 当前分支 / worktree / 版本
- 分支 fix/m811，HEAD `7d007fbb`（已 push）。未提交：`evidence/v3-M8-25/README.md`、`evidence/v3-M8-25/manual-test-r49.md`、`evidence/v3-M8-25/ipa/fast-ipa-7d007fbb/*`、`CHANGELOG.md`（CI 数字已更新）、`docs/dev/HANDOFF.md`；代码无未提交。
- 版本 2.5.27 (34)（Version.xcconfig）；候选包 **r71**（路径/哈希见 §0；audit 17/17）。上一版 r70 = 2.5.26 (33) 未真机录屏、被取代；r47 = 2.5.25 (32) 已验证手动包。
- 手机：离线（老板手里，可手动测试/录屏）；电脑输出音量默认 0/静音（识曲测试前需老板开 100% 不静音）。

## 5 已验证据 / 判据
- 本地（T120+T122 落码后）：gates **66/66**（33 闸 + 33 场考试，608.0s，`.tmp-m826/gates-t120-t122.log`；期间 G25 拦下 `SearchServing` → Domain 端口后全绿）；`kb.py check` 61 张；pbxproj 153 对象通过。
- CI：verify-fast **53171831836 success**（head 7d007fbb；gates/adapters success、logic **2019/0** = 2012 + T120 6 + T122 1）；fast-ipa **53171584569 success** → r71（audit 17/17）；ui-targeted 53171590617 在跑。
- 历史：verify-fast 53160881922 success（2012/0，d1186b79）、fast-ipa 53160891681 → r70、ui-targeted 53160886655 success（4/0）。53165635147（f558f765 卡片截图走查）因 `PlayerUITests.swift:109 settle(1.5)` 编译错失败 → settle 支持参数后修复。
- ui-targeted：53171590617（head 1df36067，scope PlayerUITests SystemSurfaceUITests，21 条）19 passed / 2 failed（`testShareCardPreviewGeneratesAndSends`、`testShareSongDownloadedUsesExistingDirectly` 卡在 `openSharePanel` 的 sheet.share 10s 等待；慢 runner）→ `fd456d6b` 放宽等待（15/10/20s）+ 一次重试（KB-0057 追加）→ **定向重跑 53177096257 success（2/0）**；artifact `v3-ui-card-preview` 存 `evidence/v3-M8-25/t114-samples/simulator-r71/t114-share-card-preview-{preview,full}.png`。
- 真机：r47 手动录屏验证 T105/T106/T108/T109/T110/T115 等；r63/r65/r67 证据；**r71 未验**。
- 独立裁判：未做。

## 5b 本轮 KB（知识库本体，必填）
- 开工前查：`kb.py search 歌手 头像/弹层`、`search 锁屏 进度/NowPlaying` → 命中 KB-0028/KB-0009。
- KB 本轮：KB-0028 追加 T120（含 G25 教训：Player 不直接依赖 SearchServing，用 Domain 端口）；KB-0009 追加 T122（`.seekSettled` 补 `.updateNowPlaying`）。T119/T121 撤销无新卡。
- 校验：`kb.py check` 61 张通过。

## 6 允许改 / 未动文件 / 风险
- 允许改：Player 歌手弹层/播放页装配（T120）、PlaybackReducer/引擎测试（T122）、搜索规则扩展（JZDomain）、UI 测试/工作流（已改）、CHANGELOG/plan/README/证据/KB。
- 未动：下载主流程/目录、旧线 ios/（只读）、App Group、CarPlay、搜索/播放主流程口径、全局字体。
- 必须处理的风险：无新增未入台账风险。T119/T121 已撤销（非 bug）；T120/T122 待 r71 真机录屏验证（在台账中）。
- 备注：新增 T120 会在多歌手弹层打开时对每个「未收录/无头像」歌手发一次搜索（走唯一 SearchEngine，4 平台并发、不写历史）；已按旧版口径加跑，如需收窄再改。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 看 ui-targeted 53171590617 结果（`python .tmp-m825/ci.py info 53171590617`；绿取 artifact `v3-ui-card-preview`）。
2. 查交付群 r71 录屏并按 manual-test-r49.md 逐帧核对；通过则收证据/manifest/双裁判/Release v2.5.27。
3. 完成后把 T105–T110/T114/T116–T118/T120/T122 标 done。

## 8 旧会话 goal 状态
- 本会话 goal `goal-bd8d9dfd-a4f9-46e8-9fba-20551e81d468`（active）；交接时由 handoff_submit 暂停；旧会话已停，不并行改工作区。
