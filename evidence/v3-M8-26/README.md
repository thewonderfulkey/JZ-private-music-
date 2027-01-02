# evidence/v3-M8-26 交付（2.5.28 (35)，2027-01-02）

## 1 本轮任务

- **T123 下载 Tab 打开延迟**（老板 2027-01-02 反馈）：681 首下载库切到下载 Tab 明显延迟。根因=v3 重写丢失旧版首屏窗口/分页，`DownloadsScreen` 把 681 行一次交给 `List` 首帧；旧版 v2.4.53 真机 perf 80 行已需 0.5–0.8s（KB-0018 旧能力未迁移）。修法=JZCore 唯一 `DownloadListPaging`（首屏 8 → 每拍 +4 补到 80 → 滑到底/继续加载 +24）+ `DownloadQueries.displayOrdered` + 窗口渲染 + `DownloadLoadMoreRow` + 懒挂载 `contextMenu`/`swipeActions` + 去行级 `.id` + 定位扩窗。老板选定口径为旧版原样。
- **T124 同名歌曲身份两类问题**（老板 11:0x 报、13:08 确认两行 LilaS、13:25 更正为两类问题）：
  1. 同一歌手换语言/括号写法（たかはしほのか ↔ Honoka Takahashi、瑞葵(mizuki) ↔ mizuki）且同一录音 → 必须同一首（搜索合并、收藏去重/心形同步、可跨源补源与缓存复用、下载正确）。
  2. 歌手类似但不同歌手，或同名/同封面但版本不同（studio vs Billboard Live 2023）→ 必须两首，不得搜索/收藏合并、跨源补源、缓存复用、下载选档或封面回填换用另一版本。
- **规则入库 T125**（老板 13:46 追加）：修复前先判断小范围实例问题还是一类问题；一类问题从共享引擎/底层修，禁止按歌名/歌手特判和症状掩盖。新增 KB-0064，同步 AGENTS §0-H 与 `private-music-dev-loop`；T124 即按此规则重做，不再只修 LilaS 实例。
- **T126 切 Tab 更卡**（老板 14:5x r73 录屏；15:0x「先不用给我出过程包了，所有的问题台账全部做完之后给我出一个最终包即可」）：r73 录屏逐帧「发现→下载」过渡冻结 0.27s。根因=T124 把 `FavoriteModel.isFavorite(track)` 改成逐行构造 `RecordingRef`（`classifyVersion` 扫标题+专辑）+ `identityKey` + `sameRecordingExactTitle`（改前 O(1)），T123 首屏补行 18 拍让下载页 body 连算 18 次且 `listContent` 每 body 读 5–6 次 `sortedVisibleItems`（每次重排 683 首 + 分组）。修法=`JZCore/FavoriteIdentityIndex`（歌名核心先分桶、桶命中才做完整身份、TrackID+元数据指纹记忆）+ `FavoriteModel` 只走索引 + `DownloadsScreen` 每 body 只算一次 ordered/paged/sections/hasMore + `scheduleFill` 只做常量前置闸；新增 `FavoriteIdentityIndexTests` 7 + G38/G36 锚点/红例 + KB-0065。WSL 微基准：逐行心形补行 8→80 共 792 次 46.79ms → 0.43ms；6 次 `displayOrdered(683)` 6.91ms → 1 次 1.25ms。

## 2 关键改动（产品提交，分支 fix/m811）

- T123：`23a44e54`（WIP）→ `5068d14a`（baseline LF）→ `55c186c8`（UI 测试编译修）→ `458f088c`/`6acbd56b`（UI 用例滚动/断言去竞态）。
- T124 第一轮（已作废/被更正）：`716ae517` → `d6c3d91e` → `2b9fe560` → `66c52c39` → `15786916`（版本 2.5.28 (35) + r72）。
- T124 重做：`0c2c60e2`（`Identity.swift` 歌手别名组/转写/换序/括号别名/role 词过滤/条目覆盖、`classifyVersion(title:album:)`、对称 `sameRecording`、严格 `sameRecordingExactTitle`、移除 `bridgedByTitleAndAlbum`；`IdentityBaseTitle.swift` 拆文件；`DisplayedTrack`/`IdentityPolicies`/`SearchEngine`/`LibraryModels`/`LibraryStore`/`FavoriteModel`+9 心形调用点/`SearchRescue`/`StreamEngine`/`CoverRules`/`LocalDedupe`；测试 +9；G38 闸/考试；KB-0063 更正、KB-0064 新增）。
- **T126（最终产品提交 `f3d2e756`）**：新增 `JZCore/FavoriteIdentityIndex.swift`；`FavoriteModel.swift` 心形走索引；`DownloadsScreen.swift` listContent 单次计算 + `scheduleFill` 常量前置闸；新增 `FavoriteIdentityIndexTests.swift` 7；G36/G38 锚点 + 红例；`test_baseline.txt` 2045。
- 版本/文档：版本 **2.5.28 (35)**（未发布过，最终包在同一版本重建）；最终包 **r74**（`f3d2e756`）。r72（15786916）与 r73（0c2c60e2）作废。

## 3 本地 / CI

- 本地：WSL `swift test --package-path ios-v3/Packages/JZCoreKit` → **2045 tests / 0 failures**（46.6s，`local/swift-test-t126.log`；含 T123 6 + T124 9 + T126 7 新测试）；gates **34 道 + 34 场考试 = 68 项全绿**（629.1s，`local/gates-t126.log`；含 G38 考试/真实仓库、G36 R16 T123/T126）；`kb.py check` → **65 张**（`local/kb-check-t126.log`，KB-0065）。
- CI（head `f3d2e756`，产品提交）：
  - verify-fast **#127**（run `53267417699`）success：gates / logic / adapters 全 success，logic **2045/0**（日志 `.tmp-m826/ci-verify-127/`；CI JSON 见 `ci/verify-fast-127-{run,jobs}.json`）。
  - fast-ipa **#74**（run `53267422731`）success → **r74**：`ipa/fast-ipa-f3d2e756/out/JZ-Music-v2.5.28-f3d2e75-r74-ios-unsigned.ipa`，**10,798,985 B**，sha256 `feb4952482b614c2b2726bcdd1c4a0b1e3b9023beb9e5c7981e952c6719933a5`；`ipa-audit.json` **17/17**；主二进制 25,587,832 B sha256 `b394a768…`（≠ r73 的 25,579,856 B / `27e67ce9…`）。CI JSON 见 `ci/fast-ipa-74-{run,jobs}.json`。
  - ui-targeted **#115**（run `53267427441`，head f3d2e756，scope `DownloadsUITests FavoritesUITests`）：**success**——第 1 次 20 条跑完 19 过 1 败（`testEditModeMultiDeleteNeedsConfirm` 在 `downloads.edit` 上 `kAXErrorCannotComplete`，属环境失败 `env_failed`，按 `run_ui_tests.sh` 规则自动重试）；**第 2 次 20 tests / 0 failures / TEST SUCCEEDED**（DownloadsUITests 16/16，含 `testLargeLibraryPagingFirstFrameAndLoadMore` 445.7s；FavoritesUITests 4/4；2353s）。日志 `ci/logs-ui-115/{ui-targeted-job,plan-job}.txt`；CI JSON 见 `ci/ui-targeted-115-{run,jobs}.json`。注：`T123_TAB_SWITCH_SECONDS` 打印在 xcodebuild 原始日志里，未进 step 日志（本轮未归档）。
- 作废：r72（15786916）为 T124 第一轮错误方向；r73（0c2c60e2）为 T126 前候选（切 Tab 更卡）；均不出交付。

### 3b 身份两类问题真实只读元数据

- 见 `identity/README.md` 与 4 个原始 JSON（QQ/网易各 2 次只读搜索，顺序、无并发、无登录态/取流/下载）。
- 结论：QQ/网易原版 LilaS 是同一录音的歌手别名（たかはしほのか = Honoka Takahashi）；Billboard Live 2023 是另一版本；不能用原始歌手串/歌名/封面单独判断。

## 4 真机

- **r73 候选包（2.5.28 (35) 0c2c60e2）真机录屏核对**（老板 2027-01-02 14:51:57 交付群 `om_x100b7cbda619c8a0b06041feb90e594`，65.43s / 540×1168 / sha256 `c570ae80…62c2`；核对记录 `device/r73-manual-verification.md`，关键帧 `device/r73-manual/`）：
  - T124：收藏 21 首只剩一条 `LilaS QQ 04:05 ♥`（QQ たかはしほのか / 网易 Honoka Takahashi 同录音合并）；搜 `lilas` 第一行一条原版 04:05，Live/Instrumental/English/Karaoke/Piano Version 等其它版本与其它歌手各自保留；播放 QQ 原版 `SawanoHiroyuki[nZk]/たかはしほのか` FLAC 1751kbps。真人录屏验证了别名合并与版本保留（Live 版播放/下载未点开）。
  - T126：同一录屏暴露「发现→下载」过渡冻结 0.27s（3.50→3.77s，连续 8 帧帧差 ≈0.01）→ 已修复（f3d2e756）。
  - 下载 Tab 683 首（`01-download-tab-683-songs.jpg`）：已完成组 `LilaS QQ 04:05`、`LilaS 网易 04:06`（两条不同的本地文件，不合并）。
- **最终包 r74 按老板 15:0x 指示只出一个最终包，未再由老板真机复测**；旧 r71（M8-25）真机证据保留在 `evidence/v3-M8-25/device/`，不作为本轮改动证据。

## 5 未验 / 如实记录

- T126 修复的最终真机流畅度未录屏复测（老板要求只出最终包）；证据为 r73 录屏帧差（问题） + WSL 微基准（修复前后）+ G36/G38 锚点/红例 + UI targeted #115（新 head）。
- T123/T126 性能：UI 用例打印 `T123_TAB_SWITCH_SECONDS` 作参考，不能替代真机。
- T124 Live 2023 版本在不同平台标题/歌手写法可能不同；当前按保守规则（宁可不合并/不补源不串音）处理；r73 录屏未点开 Live 版播放/下载。
- 搜索/收藏自动去重按身份折叠同一录音别名；不同版本保留。已有收藏在首次加载时按同一规则折叠（保留最新一条）。
- 没有对真实平台做取流/下载请求（遵守低频红线）；r74 构建来自 CI 产品提交。
- 旧 r72（15786916）/ r73（0c2c60e2）均作废，不出交付。

## 6 KB

- **KB-0062**（T123 下载 Tab 首屏分页；追加 T126 补行放大说明）
- **KB-0063**（2027-01-02 更正：歌手身份两类问题；上一版把别名判成不同录音的无效尝试已记入；正反例测试 + G38）
- **KB-0064**（新增：修复前先定范围——小范围实例问题 vs 一类问题；老板 13:46 指示；AGENTS §0-H + skill 同步）
- **KB-0065**（新增：列表心形热路径不得逐行做完整身份判定；T126 r73 切 Tab 更卡 → FavoriteIdentityIndex + body 单次排序 + G36/G38 锚点）
- `kb.py check` **65 张**通过。

## 7 当前状态

- 产品提交 `f3d2e756`；最终包 **r74** 已出（fast-ipa #74 success）；verify-fast #127 success（logic 2045/0）；ui-targeted #115 success（20/0，含重试）；r73 真机录屏核对见 §4；r74 待老板接收（只此一个最终包）。
- T123/T124/T126 台账状态见收尾更新；T125 规则入库 done。

## 8 交付

- 见 `delivery/release-notes.md`、`delivery/github-release.json`（Release v2.5.28，仅 r74 IPA）、`delivery/group-send-r74.md`（最终包发群记录）。
