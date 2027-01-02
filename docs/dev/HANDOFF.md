# HANDOFF · v3-M8-25（2027-01-02 10:2x，HEAD bd42bf53 + 未提交文档修改）

## 0 一句话状态
M8-25 交付**收尾进行中**：产品代码 `1df36063`（T120 未收录歌手头像兜底 + T122 锁屏/控制中心进度 + 版本 2.5.27 (34)）；r71 = 2.5.27 (34) 已出包（fast-ipa #71 / run 53171584569；10,754,376 B，sha256 `3bdeb0572f7fe86c5d3f1edc9fa85d61fa35c08d0c79fabb248e789f77e4bfbf`，audit 17/17）并已于 09:16 发到飞书交付群；老板 09:48–09:49 发来 **r71 手动录屏 + 锁屏截屏 + 一句话**，已逐帧核对通过（T120、T122、T114、T116、T117、T118（已缓存分享成功，未缓存拦截未复测）、T105、T108；T107/T109/T110 其它动作沿用旧证据）。**双裁判 round1：功能裁判 PASS（无 must_fix）；证据裁判 FAIL（5 条 must_fix：manifest 已过期、ui-targeted #108 head 误写、文档先行声明 Release 而 Release 未建、HEAD 硬编码、README 残留引用）——其中 4 类已在未提交改动里修掉，剩 Release 创建 + 文档冻结后重建 manifest + round2 复核。** 另有老板 2027-01-02 新反馈 **T123：打开 App 后切到下载 tab 明显延迟（681 首），猜测一次加载全部，建议改回旧版一次 8 首、滑到底加载**——只入了台账、读了 DownloadsScreen.swift，根因未查、未改码。

## 1 本轮目标与非目标
- 要做什么：T105–T110、T114、T115、T116–T118 收口；T120（多歌手弹层未收录歌手头像显示该歌手专辑封面）；T122（锁屏/控制中心 Now Playing 进度随拖动同步）；r71 真机验证 → 双裁判 PASS → Release v2.5.27 + main → 台账全部 done；**新增 T123 下载 tab 延迟查根因（若为一次全量加载则改回旧版 8 条分页）**。
- 明确不做：听歌识曲小卡；T102/T104（取消）；T119 搜索去重 / T121 收藏去重（老板确认不是 bug 撤销）；自动续轮；跨 App 悬浮窗/内录；分享链接/二维码/签名；全局字体替换；分享面板副标题文案本轮不改（记下轮）。

## 2 任务台账（逐项，不得省略）
未完成 13 项（全部 `doing`；其余 117 项 done 见 handoff_tasks 台账）：
- [doing] **T105** 播放页更多菜单只留分享/心动多不感兴趣 — r71 录屏 0:38（普通仅分享）、6:19.5（心动分享+不感兴趣）复核通过；UI targeted 108/109；**待最终 Release 收口**。
- [doing] **T106** 分享形态（卡片+歌曲）— r71 录屏 0:45 带封面卡片（LilaS）/1:22 缺封面占位（甲乙丙丁）复核通过；模拟器真实渲染样张 `t114-samples/simulator-r71/`；**待 Release 收口**。
- [doing] **T107** 识曲离开不停+灵动岛+快捷入口 — r63/r65/r67/r47 已验；r71 录屏复核识曲聆听→辨认→结果、灵动岛结果动作、结果保持不自动续轮；聆听中切后台/开关沿用旧证据；**待 Release 收口**。
- [doing] **T108** 分享歌曲一键自动 — r47 已验；r71 录屏复核关 Wi-Fi+仅 Wi-Fi 下载开+蜂窝下分享四首已缓存/正在播放歌成功（4:26 晴天 10.8MB、4:49.5 Timber 8.4MB、4:58 The Saltwater Room 10MB、5:08.5 シグナル 11.6MB）；已下载《当你》《同桌的你》直发成功（7:06、7:18）；**未缓存被拦 r71 未复测**（r47 截图 `device/r47-manual-share-wifionly-rejected-t284.png` + 单测 `ShareDownloadTests.testUncachedShareStillBlockedByWifiOnlyOnCellular`）；**待 Release 收口**。
- [doing] **T109** 识曲不自动续轮+手动重试 — r63/r65/r67 已验；r71 录屏 2:46–3:08 结果保持（不自动续轮）复核；**待 Release 收口**。
- [doing] **T110** 华为识曲细节 — r47 已验；T116/T117 已落码；r71 录屏复核灵动岛结果动作（播放/已收藏/继续识别）、点播放回 App 恢复；**待 Release 收口**。
- [doing] **T114** 分享卡片重新设计（D2a 黑胶+霞鹜文楷）— 落码 eed1dc28+2634fbf3+d1186b79（ShareCardView 360×480pt / DesignTokens / LXGWWenKai-Medium.ttf OFL 4,849,808 B + Info.plist UIAppFonts + pbxproj）；样张 t114-samples/round3 + simulator-r71；r71 录屏 0:45/1:22 已核对；遗留副标题文案「纸色卡片」记 plan §6 下轮；**待 Release 收口**。
- [doing] **T116** 识曲小卡改灵动岛文案 — 落码 0bc679d2；r71 录屏 1:32 帧核对「开启后台识别」+ 说明文案一致；**待 Release 收口**。
- [doing] **T117** 结果/灵动岛「播放」暂停恢复 — 落码 0bc679d2（QueueStarting.playAndStart 等）；r71 录屏 2:08《晴天》暂停 0:09 → 3:20 灵动岛 → 3:34 播放 → 3:36 回 App 0:11→0:15 前进；**待 Release 收口**。
- [doing] **T118** 仅 Wi-Fi+蜂窝分享已缓存不拦 — 落码 0bc679d2；r71 录屏关 Wi-Fi+仅 Wi-Fi 下载开+蜂窝四首分享成功（同上）；未缓存分支（单测+r47 截图覆盖）；**待 Release 收口**。
- [doing] **T120** 未收录/无头像歌手头像兜底 — 落码 1df36063（`ArtistCoverFallback.swift`：JZDomain 端口 `ArtistCoverServing` + `ArtistCoverLookup` 走唯一 SearchServing、recordHistory=false；`ArtistSearchRules.songCover(from:artistName:)`；`PlayerArtistSheet` 头像优先级 档案头像→挂名歌曲专辑封面→当前播放歌曲封面→首字；`PlayerScreen`/`RootShellView`/`JZMusicApp`/`AppContainer` 装配；G25 闸教训）；单测 `ArtistCoverFallbackTests` 6 条；r71 录屏 0:22 帧 `Honoka Takahashi 未收录` 行为 LilaS 专辑封面（不再灰 H）；**待 Release 收口**。
- [doing] **T122** 锁屏/控制中心进度随拖动同步 — 落码 1df36063（`PlaybackReducer` `.seekSettled` settleSeek 后返回 `[.updateNowPlaying]`）；单测 `PlaybackReducerTests` + `PlaybackEngineTests.testSeekSettledPushesLockScreenProgress`（落点 118.5）；r71 录屏 7:46.5 0:33 → 7:47 拖到 3:29 → 7:49.5 3:59，锁屏截屏 4:02 / -0:28；**待 Release 收口**。
- [doing] **T123** 下载 tab 打开延迟（681 首）— 老板 2027-01-02 新提：「打开 app 后切到下载 tab 会有明显的延迟，猜测因为下载 tab 歌曲太多，是否可以查明原因，如果是的话是否可以用旧版本的方法，一次加载 8 首，划到底部的时候再加载一次」。已读 `DownloadsScreen.swift`（`.task { await model.start(); await model.refreshFilePresence(); await library?.start(); await favorites?.start() }`；`List` 渲染 `model.sections` 全量；`locate` 用 `DownloadListQuery.sortedAll(model.items)`）；**还没读 DownloadModel / DownloadEngine / 旧版 ios 分页实现，未定位根因、未改码**。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

### 3.1 M8-25 最终交付收口（**先做**，约 30–60 分钟）
注意：**工作区有未提交改动**（见 §4），先看 `git status` / `git diff`。
1. **提交未提交的 judge 修复**（验证无误后 commit，消息 `docs(v3-M8-25): … [skip ci]`）：`evidence/v3-M8-25/README.md`（judge 残留修正）、`evidence/v3-M8-25/delivery/group-send-r71.md`（IPA 路径改名）、`evidence/v3-M8-25/scripts/build_manifest.py`（HEAD 动态读取 git、IPA 目录 `fast-ipa-1df36063`、head 1df36063、去重 evidence、docs-consistency ok=bool(release)）、`evidence/v3-M8-25/device/r71-manual-verification.md`（Wi-Fi 恢复时间改 6:19.5 已有 Wi-Fi）、`docs/dev/v3-M8-25-plan.md`（状态/行状态/验收/T120/T122 bullet/§6 遗留文案）、`tools/dev/test_baseline.txt`（min_tests 1964→2019 + 注释）。IPA 目录已在磁盘从 `fast-ipa-7d007fbb` 改名 `fast-ipa-1df36063`（gitignored，引用已同步）。另 `evidence/v3-M8-25/README.md` 第 10 行字体「子集 9977 字」还没改成「字符清单 9977 字（cmap 实测 9905 码位）」（fix_docs_final 那条 MISS）——补上。
2. **保存双裁判 round1 判决**到 `evidence/v3-M8-25/judge/`：
   - `verdict-evidence-round1.json`：`{"role":"evidence","verdict":"FAIL","must_fix":[…5条…],"notes":"…"}`（原文见本会话记录：manifest 过期、head 写错、Release 声明与事实不符、HEAD 硬编码、README 残留；也已修 4 类）。
   - `verdict-functional-round1.json`：`{"role":"functional","verdict":"PASS","must_fix":[],"notes":"…"}`（功能裁判 PASS；notes 指出 ShareCopy.cardHint「纸色卡片」文案遗留、字体 9977 vs 9905、plan/HANDOFF 文档项——均不阻断，已/应记 plan §6）。
3. **创建 GitHub Release v2.5.27**（证据裁判 must_fix #3 要求，且 README/RELEASE 已切到 2.5.27）：
   - 工具：`.tmp-m826/create_release.py`（已写好，路径已更新为 `evidence/v3-M8-25/ipa/fast-ipa-1df36063/out/JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`；token 走 `git credential fill`；tag `v2.5.27`、target = 产品提交 `1df36063` 全 sha、name「JZ 音乐助手 v2.5.27（build 34）· iOS v3 重构版」、body = `evidence/v3-M8-25/delivery/release-notes.md`；只挂 r71 一个 IPA 资产；输出 `evidence/v3-M8-25/delivery/github-release.json`）。若该 .tmp 丢失可按同样字段用 GitHub API 重建。
   - 之后：README §8「发布」写 Release 链接/资产名；CHANGELOG v2.5.27「交付」行写 Release 与 main；README/RELEASE/QUICKSTART 已是 2.5.27（commit bd42bf53 已含）。
4. **push main + fix/m811**：`git push origin fix/m811` 且 `git push origin fix/m811:main`（origin/main 是 fix/m811 的祖先，可直接快进；origin/main 仍停在 `26041060`）。
5. **重建 manifest**：文档/证据冻结后运行 `python evidence/v3-M8-25/scripts/build_manifest.py`（会读当前 git HEAD 写 head_at_build；注意 files 列表包含 README/CHANGELOG/release-notes/github-release.json 等——**先 commit 所有文档，再 build manifest，然后只 commit manifest 这一个文件**，之后不要再改被列文件；`judge/*.json` 需要在 build 前存在，manifest 才能读到 judge_evidence/judge_functional/judge_history）。验证 15 条 criteria 全 True、files 数与哈希与磁盘一致。
6. **双裁判 round2**：用 `subagent` 开两个**全新上下文只读**裁判（prompt 用 `tools/dev/judge-v3.md`；round1 证据裁判的 5 条 must_fix 要逐条复核是否关闭；功能裁判可复跑或沿用 PASS 但需复核文档/证据改动没有破坏其结论）。判决存入 `evidence/v3-M8-25/judge/verdict-evidence.json` 与 `verdict-functional.json`（可同时留 `-round2.json`；judge_history glob `verdict-*-round*.json`）。两个都 PASS 后重建 manifest（把 verdict 纳入）→ commit/push。
7. **台账收口**：T105–T110、T114、T116–T118、T120、T122 标 `done`，note 写「r71 真机录屏核对通过 + Release v2.5.27 + 双裁判 PASS + 证据路径」；`handoff_tasks update`。之后把 HANDOFF/plan 状态写成已交付。

### 3.2 T123 下载 tab 打开延迟（老板 2027-01-02 新提，做完 3.1 后做或并行调查）
- 目标：查明打开 App 后切到下载 tab 为什么有明显延迟；若确为一次加载/渲染全部 681 首 → 改回旧版「一次 8 首、滑到底加载更多」的方案（老板建议）。
- 已知线索：`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`（527 行，已读）：`.task { await model.start(); await model.refreshFilePresence(); await library?.start(); await favorites?.start() }`；List 里 `ForEach(model.sections)` 全量行（每行 `DownloadRow` 含封面 TrackArtwork、收藏心形 `favorites?.isFavorite`、`.contextMenu`）；`locate` 用 `DownloadListQuery.sortedAll(model.items)`。头部还有 `DownloadHeader`、`DownloadSearchRow` 等。
- 下一步必须读：`DownloadModel.swift`（`start()`、`sections`、`items`、`query` 计算、`refreshFilePresence`）、`DownloadEngine.swift` 与其读盘/记录加载（启动是否全量读 681 条 JSON/文件存在性/大小）、`DownloadRow.swift`（每行封面/心形/状态）、`RootShellView.swift` 里 tab 保活（已访问 tab 是否一直保留——第一帧渲染成本）、旧线冻结 `ios/` 里下载列表分页实现（搜「一次 8 首」「loadMore」「downloadsPageSize」之类，老板说旧版一次 8 首）；`git log --all -S` 查历史同型；KB 搜「下载 列表 延迟/分页」。
- 先复现/取证（真机或模拟器 681 首数据；看是否 `refreshFilePresence` 同步 IO、`model.start()` 全量加载、List 全量 diff/渲染、封面求图并发等），确认根因后**先给老板说结论与方案**（老板已建议分页；如根因不是行数而是 IO/封面，要按 0-G 敢否定说明并给替代），再落码 + 单测/UI 用例 + 门禁 + 真机/新包验证。注意分页改动会影响下载页既有 UI 用例（DownloadsUITests 14 条）和回归面。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`，HEAD `bd42bf53`（已 push）。**未提交改动**（working tree）：`evidence/v3-M8-25/README.md`、`evidence/v3-M8-25/delivery/group-send-r71.md`、`evidence/v3-M8-25/scripts/build_manifest.py`、`evidence/v3-M8-25/device/r71-manual-verification.md`、`docs/dev/v3-M8-25-plan.md`、`docs/dev/HANDOFF.md`、`tools/dev/test_baseline.txt`（`git status` 可见）。未跟踪：`.tmp-m826/`（脚本/录屏/抽帧/CI 日志/zip，不入库）。
- 版本 **2.5.27 (34)**；r71 包：`evidence/v3-M8-25/ipa/fast-ipa-1df36063/out/JZ-Music-v2.5.27-1df3606-r71-ios-unsigned.ipa`（10,754,376 B，sha256 `3bdeb057…77e4bfbf`，audit `ipa/fast-ipa-1df36063/build/ipa-audit.json` 17/17）；上一版 r70=2.5.26 (33) 未真机录屏被取代；r47=2.5.25 (32) 上一已验手动包。
- origin/main 仍 `26041060`（fix/m811 的祖先，可直接快进推送）；未创建 Release v2.5.27。
- 手机离线在老板手里；r71 真机已由老板录屏验证（2027-01-02 09:48–09:49 发群）。
- 录屏原件（只在 .tmp，未入 git）：`.tmp-m826/lark/r49f/01-02_094936_723115195.mov.mov`（99,834,044 B，sha256 `bbdc2c8d5297151667af8ddfa978d1870a5b49570b6f72e1fbfbe829ed843057`，470s/30fps/540×1168）；锁屏截屏 `.tmp-m826/lark/r49f/01-02_094835_img_v3_0.png`（167,135 B，实为 JPEG，sha256 `efa00653004662967106e25cdd2ceb70b69397434cf37a01ee8c9e644484bae`）；已抽 24 帧入库 `evidence/v3-M8-25/device/r71-manual/`。
- 飞书群发送记录：r71 IPA 文件消息 `om_x100b7cb0b173b8a0b13add6cdc5e71e`（群内显示名 `JZ-Music-v2.5.27-34-r71-ios-unsigned.ipa`，md5 FCE8C465…），说明卡片 `om_x100b7cb0b10844a0b4a6512cb3ff542`；老板录屏 `om_x100b7cb135c314a0b109aa9e1e23481`、截屏 `om_x100b7cb139f67ca0b0ba05a408fa0fa`、话 `om_x100b7cb134ed24a0b1b81f38818f972`。

## 5 已验证据 / 判据
- 本地（T120+T122 落码后）：gates **66/66**（33 闸 + 33 场考试，608.0s；`.tmp-m826/gates-t120-t122.log` → 已拷 `evidence/v3-M8-25/local/gates-t120-t122.log`；G25 曾拦 Player 直接引用 SearchServing → 改 Domain 端口后全绿）；`kb.py check` 61 张；pbxproj 153 对象；tests baseline 已提到 2019（未提交）。
- CI（product `1df36063`）：**verify-fast #121** run 53171831836 success（head `7d007fbb`，gates/adapters success，logic **2019/0** = 2012 + ArtistCoverFallbackTests 6 + T122 1）；**fast-ipa #71** run 53171584569 success（head 1df36063）→ r71 audit 17/17；**ui-targeted #108** run 53171590617 failure（head 1df36063，scope PlayerUITests SystemSurfaceUITests，21 条 19 passed / 2 failed 慢 runner 分享面板 10s 等待）→ `fd456d6b` 放宽等待+一次重试 → **#109** run 53177096257 success（2/0）；artifact `v3-ui-card-preview` 已取回 `t114-samples/simulator-r71/`。CI 证据 `evidence/v3-M8-25/ci/*-{run,jobs}.json`（verify-fast-121 / fast-ipa-71 / ui-targeted-108 / ui-targeted-109）。
- 真机 r71：老板 09:48–09:49 录屏 + 锁屏截屏逐帧核对通过，详见 `evidence/v3-M8-25/device/r71-manual-verification.md`（关键帧 `device/r71-manual/01..23`、`statusbars.jpg`）。结论：T120 ✅（0:22 未收录行头像=专辑封面）；T122 ✅（7:46.5 0:33→7:47 3:29→7:49.5 3:59，锁屏 4:02/-0:28）；T114 ✅（0:45 带封面、1:22 缺封面）；T116 ✅（1:32 文案）；T117 ✅（暂停 0:09 → 灵动岛播放 → 0:11→0:15）；T118 ✅ 已缓存/正在播放四首分享成功（4:26/4:49.5/4:58/5:08.5）；T105/T108 回归 ✅；未复测如实登记（T118 未缓存被拦、卡片发送、T107 聆听中切后台、T109/T110 其它识曲动作）。
- 双裁判 round1（2027-01-02 10:0x）：功能裁判 **PASS**（must_fix 无；notes 文档/文案建议）；证据裁判 **FAIL**（5 条 must_fix；已修 4 类，剩 Release + manifest 重建 + round2 复核）。判决文本尚未落盘（见 §3.1-2）。
- 独立复核 round2：未做。

## 5b 本轮 KB（知识库本体，必填）
- 开工查过：`kb.py search 歌手 头像/弹层` → KB-0028/KB-0009/KB-0057；`search 锁屏 进度/NowPlaying` → KB-0009。
- KB 本轮：已更新 **KB-0028** 追加 T120（多歌手弹层未收录/无头像歌手头像兜底 + G25 闸教训：Player 不直接依赖 SearchServing，用 Domain 端口）；已更新 **KB-0009** 追加 T122（`.seekSettled` 补 `.updateNowPlaying` 同步锁屏进度）；已更新 **KB-0057** 追加慢 runner 分享面板等待复盘（openMoreMenu 15s/openSharePanel 10s+20s+一次重试）；T119/T121 撤销无新卡。`kb.py check` 61 张通过（index 更新到 2027-01-02）。
- T123 若落码：预计新建/更新下载列表分页相关卡（先查有多少张下载相关卡再决定追加/新建）。

## 6 允许改 / 未动文件 / 风险
- 允许改：收尾期 docs/evidence/KB/工具（manifest、release 记录、HANDOFF/plan/CHANGELOG/README）；T123 需改下载页加载/分页（DownloadsScreen/DownloadModel/DownloadEngine 视根因而定）+ 对应测试。
- 未动（本轮收尾不要碰）：`ios-v3/` 产品代码（r71 已验指纹，除非 T123 新改动走新包）；旧线 `ios/`（只读）；下载主流程/目录/记录口径（T123 改动只做加载/分页层，不改下载记录与文件语义）。
- 必须处理的风险（都已入台账）：**T123 下载 tab 打开延迟**（老板新反馈，待查根因/修复）。
- 备注：功能裁判指出的 `ShareCopy.cardHint`「以封面为主视觉，生成一张纸色卡片」与 D2a 深色黑胶卡不符——记入 `docs/dev/v3-M8-25-plan.md` §6「遗留文案（下轮顺手改）」，本轮**未改码**（避免打乱 r71 已验证指纹）；字体「子集 9977 字」实际 cmap 9905 码位，已记 plan §6，README 第 10 行待补口径。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读 `docs/dev/HANDOFF.md` §3、`git status`/`git diff`、`docs/dev/v3-M8-25-plan.md`；先按 §3.1 完成 M8-25 收尾：提交 judge 修复 → 创建 Release v2.5.27（`.tmp-m826/create_release.py`，资产 r71 IPA、写 `delivery/github-release.json`）→ push main/fix/m811 → 保存 judge round1 json → 文档冻结后重建 manifest（`evidence/v3-M8-25/scripts/build_manifest.py`）→ commit manifest → 两位全新只读裁判 round2 → PASS 后台账 T105–T110/T114/T116–T118/T120/T122 标 done。
2. 做 T123：读 DownloadModel.swift / DownloadEngine / DownloadRow / RootShellView tab 保活 / 旧线 ios 下载列表分页（一次 8 首）→ 复现与量测（681 首进下载 tab 的耗时构成）→ 结论+方案报老板（若根因非行数则按 0-G 说明）→ 落码 + 测试 + 出包验证。
3. 每做一项更新台账/KB/证据；上下文 >65% 会再次自动交接。

## 8 旧会话 goal 状态
- 本会话 goal `goal-bd8d9dfd-a4f9-46e8-9fba-20551e81d468`（2027-01-02 09:15 由老板消息 resume 过，active）；由 handoff_submit 暂停；旧会话已停，不再并行改同一工作区。
