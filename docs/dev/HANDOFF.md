# HANDOFF · M8-23 T83–T88 真机反馈修复（2026-12-30，产品 HEAD `2cadc002`，候选 r49）

## 0 一句话状态
本轮目标：修 T83 标签居中、T84 标签自动丰富（四平台）、T85 播放模式默认列表循环+记忆、T86 助眠钢琴列表循环、T87 播放暂无音源显示重试、T88 标签更多+技术标签补位。**T83–T88 全部完成并已真机验证**；产品代码已提交并 push（`2cadc002`），r49（fast-ipa #49）已签包装机（iPhone 15，2.5.22/29）；**docs/KB/evidence/工具脚本尚未提交**，最终收尾（commit/push、证据 README/CI 归档、可选 UI 回归/双裁判、版本/CHANGELOG 未改）留给新会话。

## 1 本轮目标与非目标
- 要做什么：老板 12:41–12:43 真机反馈的 6 项：① 曲风标签靠左→居中；② 标签单一→自动参考四平台（QQ/酷狗/网易/iTunes/本地）丰富、按五类配色；③ 播放默认随机→默认列表循环并记住上次模式；④ 助眠钢琴末首播完停→列表循环；⑤ 测试中《海阔天空》显示“暂无音源/重试”→自动恢复不先弹重试；⑥ 老板追加标签更多、找不到内容可放旧技术标签（如多少 k）。
- 明确不做：不批量抓全库、不绕过酷我需登录接口、不猜情绪/乐器、不写回音频文件；不改搜索/下载/歌词/封面引擎；不改变旧线 `ios/`；不升版本号/不发 Release/不发飞书群。

## 2 任务台账（逐项，不得省略）
- [完成] **T83 标签居中** — 改动：`JZUI/FlowLayout.swift` 加 `RowAlignment`（默认 leading），`JZFeatures/Player/CoverPane.swift` 标签行 `alignment: .center`；验证：真机 r48 截图实测标签行中心 vs 画面中心：BESTie 589.0 vs 589.5（Δ=-0.5px），海阔天空 588.0 vs 589.5（Δ=-1.5px），`tools/dev/measure_tag_row_center.py` `pass:true`；证据：`evidence/v3-M8-23/t83-t86/device/r48-player-5tags-kbps.jpg`、`r48-player-fresh-resolve-5tags.jpg`、`measure-bestie.json`、`measure-hkt.json`、旧对照 `before-r45-player-left-tags.jpg`。
- [完成] **T84 标签自动丰富** — 改动：`JZCore/GenrePlatformTags.swift`（QQ genre/language、酷狗 language、年代毫秒、核心覆盖）、`JZDomain/Genre/GenreStore.swift`（多来源合并、`externalSources`、新增 `GenreSource.qq/.kugou/.netease`）、`JZNetwork/Genre/PlatformGenreLookups.swift`（QQ 搜索+详情、酷狗搜索、网易搜索；复用 SearchEndpoints/四平台解析器/IdentityEngine；429 不重试）、`App/AppContainer+Genre.swift`（LastFM→iTunes→QQ→酷狗→网易）、`GenreModel` 来源展示、`CoverPane` 五类配色 + `Palette.genre*`；验证：真机 r47/r48 BESTie 自动 `舞曲/韩语/2010年代`（QQ），海阔天空 `粤语流行/1990年代/流行/粤语`（iTunes+QQ）；证据 `GenreStore-after-r48.json`、r47/r48 截图；Core 1920/0、adapters 52/0、CI verify-fast #92 / fast-ipa #49。
- [完成] **T85 播放模式默认列表循环+记忆** — 改动：`PlaybackReducer.restore` 不再用 `snapshot.mode` 覆盖 `SettingsStore.playMode`（模式单一真值，快照 mode 仅留档）；单测 `testRestoreKeepsSettingsModeAndIgnoresLegacySnapshotMode`、`testRestartKeepsSettingsModeOverLegacySnapshotMode`；真机 r48：listLoop→tap 变 shuffle→杀进程重启仍 shuffle→3 taps 回 listLoop→重启仍 listLoop；r49 安装后仍 listLoop；证据 `evidence/v3-M8-23/t83-t86/device/t85-play-mode.json`。
- [完成] **T86 助眠钢琴列表循环** — 改动：`SleepPianoRules.swift` `next/advance` 回绕；`SleepEngine` 仅在空队列/失败停；需求/设计/注释同步；单测更新；真机 r47：临时推 2 首 SleepPiano 快照，toki 1/2→下一首 opus 2/2→下一首 toki 1/2 仍播放（未停钢琴层），测后恢复原 167 首；证据 `t86-piano-1of2.jpg`、`t86-piano-2of2.jpg`、`t86-piano-loop-1of2.jpg`、`SleepPiano.backup.json`。
- [完成] **T87 播放暂无音源显示重试** — 根因：T84 曲风外部补全在切歌瞬间并发 iTunes+QQ 搜索/详情，与取流抢网络/8s 首播预算导致 `stream.nosource`；T46 只覆盖已 resolved 后装载失败，解析阶段未覆盖。修：`GenreModel.load(for:allowExternal:)` + `PlayerScreen.genreTaskID` 在 resolving/loading/failed 只读本地/缓存，playing/paused 才外部补全；`PlaybackEngine` 解析阶段 noSource/timeout/decodeFailed/5xx 做 1 次 800ms 退避同曲自动重试（403/429/离线/取消/身份拒绝不重试；`PlaybackPolicies.isResolveRetryable/maxResolveRetries/resolveRetryDelay`）；拆 `PlaybackEngine+ResolveRetry.swift` 过 G06；真机 r47 复现失败 → r48 清掉该曲 GenreStore+Media cache 后 fresh resolve 1s 成功（qq.luoyue，无重试页），标签播放后补齐；证据 `diagnostics-r47-failure-then-retry.txt`、`diagnostics-r48-fresh-resolve.txt`；Core 1920/0（+4）。
- [完成] **T88 标签更多+技术标签补位** — 改动：`PlayerTechnicalFacts.swift`（容器/码率/平台/品质/已下载，与 SourceSheet 共用品质文案）、`CoverPane.displayedTagChips` 内容标签不足 5 时补技术标签、中性白；真机 r48 BESTie 5 标签 `舞曲/韩语/2010年代/MP3/320 kbps`，海阔天空 5 标签（含 `MP3` 或 `B站`），r49 仍 5 标签；证据 `r48-player-5tags-kbps.jpg`、`r48-player-fresh-resolve-5tags.jpg`、`r49-player-5tags.jpg`。
- [未开始] **T76 无损升级** — 仍只有老板口径（无真无损保留不删，有身份确认才替换）；需触发方式/Wi-Fi/持久化/替换删旧原子性口径。
- [进行中] **T77 下载完成自动内嵌/回填** — 既有落码与 r40 真机证据；未验旧缺项逐项清单、手动“写回所选”入口（本轮未动）。
- [进行中] **T78 歌词质量闸+seek** — 既有落码与 r40 真机证据；未验锁屏/来电打断/耳机蓝牙路由（无硬件条件，不伪造）。
- [进行中] **T79 缺失封面** — 与 T77 同链路；未验旧缺项逐项清单。
- [进行中] **T80 助眠钢琴** — 最小切片已验（r45）；未做切片外（3–5 源/换一批/组合含钢琴/下载内嵌写标签/离线整首缓存/锁屏下一首）；本轮 T86 已完成列表循环口径变更。
- [完成] **T81** 播放页风格类别标签（历史完成，r43/#86）；[完成] **T82** 曲风标签五类词表/配额（历史完成，r43/#86）。本轮 T84 已推翻 KB-0043“不逐首读平台标签”条款，按需读取已落地。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **最终收尾提交（最高优先）**：产品代码已 push 到 `fix/m811`（HEAD `2cadc002`），但 docs/KB/evidence/工具脚本仍**未提交**（见 §4 未提交文件）。先 `git status` 核对；只 add 点名文件，提交并 push。**不要整目录 add**（工作区有大量历史未跟踪项与 `ios-v3/README.md` 旧修改）。
2. **本地全量 gates 最终结果未收集**：上一次后台任务 `pwsh-a0e189182b044dc5`（`wsl bash -lc "cd /mnt/d/Projects/Private_music && bash tools/dev/verify.sh --gates-only"`，输出 `.tmp_t83/local-gates-final.log`）可能在跑/已完成；新会话先看结果或重跑 `bash tools/dev/verify.sh --gates-only`（约 8–9 分钟）。已知：最终拆分后单独 G06 通过；CI verify-fast #92 gates 66/66 绿；Core 1920/0、adapters 52/0 本地绿。
3. **KB 最终校验**：最后追加了 KB-0043/0044/0045/0032 的说明小节（KB-0047 已登记）；需再跑 `python tools/dev/kb.py check` 确认 47 张通过。
4. **证据包收尾**：`evidence/v3-M8-23/t83-t86/device/` 已有截图/JSON/日志，但尚未写 `evidence/v3-M8-23/t83-t86/README.md`/manifest/CI run 归档（CI #92/#49 的 run 信息在会话记录：`52696051309` / `52696055092`）；未跑 `ios-v3-ui-targeted.yml`（建议 scope `PlayerUITests`）与双裁判（本轮无最终冻结、未发 Release，若老板要求交付则补）。
5. **版本/CHANGELOG 未改**：仍 `2.5.22 (29)`；本轮无版本号 bump、无 CHANGELOG 条目、无飞书群/Release 发布。
6. **T76–T80** 按 §2 既有未完成项继续；不要删除或改 id。
7. **临时文件**：`.tmp_t83/`、`.tmp_art/47-49/` 为本轮测试/签名产物；证据已复制到 `evidence/v3-M8-23/t83-t86/device/`，未复制到 evidence 的临时文件勿误提交。

## 4 当前分支 / worktree / 版本
- 分支：`fix/m811`；产品代码 HEAD **`2cadc002`**（已 push：`9062eae4` → `2cadc002`；之前 `5f3c73ca` 为 docs+测试首轮）。**未提交**（docs/KB/evidence/工具）：
  - `docs/requirements/2026-12-30-标签与播放模式反馈.md`（追加 T87/T88 节）
  - `docs/dev/v3-M8-23-plan.md`（T83–T88 行/§18，部分计数仍写 1915/1920 需核对）
  - `docs/knowledge/index.json`（KB-0043/0044/0045/0046/0047 更新/新增）、`docs/knowledge/paths/KB-0043-*.md`、`KB-0044-*.md`、`KB-0045-*.md`、`KB-0046-*.md`、`KB-0047-*.md`、`KB-0032-*.md`
  - `tools/dev/measure_tag_row_center.py`（新验收工具）
  - `evidence/v3-M8-23/t83-t86/**`（新证据）
  - 工作区原有 `ios-v3/README.md` 修改及大量旧未跟踪项保持不动，禁止整目录 add。
- 版本/构建：`2.5.22 (29)` 未升版；最终候选 **r49** = `.tmp_art/49/JZ-Music-v2.5.22-2cadc00-r49-ios-unsigned.ipa`（7,362,763 B；sha256 未算/待补）；签名包 `.tmp_t83/signed_r49/JZ 音乐_2.5.22_2026123014...ipa`（安装日志 `evidence/v3-M8-23/t83-t86/device/install-r49-sign.log`）；r48 = `.tmp_art/48/JZ-Music-v2.5.22-9062eae-r48-ios-unsigned.ipa`（7,361,452 B，用于 T87/T88 深度验证）；r47 = `.tmp_art/47/JZ-Music-v2.5.22-5f3c73c-r47-ios-unsigned.ipa`（7,357,567 B，T86 验证）。
- 手机：iPhone 15 `00008120-0014286E36C2601E` USB 在线（iOS 27.2.1）；**已装 r49**（14:48 安装/launched）；`Settings.json` 最终 `playMode=listLoop`；`SleepPiano.json` 已恢复原 167 首（临时 2 首测试后恢复）；`GenreStore.json` 有自动标签记录（含 `bilibili_MA406539207595563698` 重新补全 `粤语流行/1990年代/流行/粤语`，`source=itunes`、`externalSources=[itunes,qq]`）；App 当前可能停在播放页/暂停，未 force-kill 收尾；用户库/下载文件未动（仅清过该曲 GenreStore 与 Media cache 测试数据，已由播放重新生成）。全能签无线传输已开启（`http://192.168.2.241:8080`）。

## 5 已验证据 / 判据
- 本地：`verify.sh --core-only` **1920/0**（基线 1910→1920；日志 `build/verify-logic.log`）；`verify.sh --adapters-only` **52/0**（基线 47→52；`build/adapter-tests.log`）；`python tools/gates/g06_size_limit.py` 通过（拆分后）；本地全量 gates 最终日志未收集（见 §3.2）。
- CI（产品 head `2cadc002`）：**verify-fast #92 success**（run `52696051309`，gates 66/66 + logic 1920/0 + adapters 52/0）；**fast-ipa #49 success**（run `52696055092`，r49 IPA）。历史：verify-fast #91（`9062eae4`）gates 失败 G06（PlaybackEngine 459 行，已拆 `PlaybackEngine+ResolveRetry.swift` 修复）；fast-ipa #48（`9062eae4`）success 用于真机 T87/T88 验证。
- 真机：见 `evidence/v3-M8-23/t83-t86/device/`：r48 标签行测量（两个样本 Δ=-0.5/-1.5px）、r47/r48/r49 标签截图（3→4→5 个标签、彩色/技术标签）、r48 模式记忆 JSON、r47 2-of-2 钢琴循环截图、r47 失败诊断 vs r48 fresh resolve 诊断、r49 安装后截图。T87 真机 r48 清 GenreStore+Media cache 后 fresh resolve `qq.luoyue` 1s 成功，无重试页；自动重试路径由单测覆盖（真机未强制触发）。
- 独立裁判：**未做**（本轮无最终冻结/Release）。

## 5b 本轮 KB（知识库本体，必填；规则见 AGENTS.md §0-C 与 docs/knowledge/README.md §0f）
- 开工前已查：`python tools/dev/kb.py search 标签` → 命中 KB-0043/0044/0029/0026/0011/0039；`kb.py search 播放模式` → 无命中；`kb.py search 加载失败` → KB-0032；另查 KB-0044（助眠钢琴）。
- 判定门结论：**KB 本轮：已更新 KB-0043/0044/0045/0046/0047**（KB-0045/0046/0047 新增；KB-0043/0044/0032 追加口径/证据/防再犯；KB-0045 追加 T88、KB-0044 追加 T86、KB-0032 追加 T87）。
- 更新明细：
  - **KB-0045** 曲风标签靠左+标签单一（T83/T84；FlowLayout 行对齐、五类配色、平台来源/QQ 码表/按需 TTL、不批量不猜、单测/证据；追加 T88 技术标签补位）。
  - **KB-0046** 播放模式双真值旧快照覆盖设置（T85；单一真值 SettingsStore、单测/真机）。
  - **KB-0047** 切歌瞬间暂无音源重试页（T87；标签补全抢网络+解析阶段无自动重试；修法=延后补全+800ms 一次自动重试；单测/诊断证据）。
  - **KB-0043** 标注 T84 推翻“不逐首读平台标签”（仍不批量）；**KB-0044** 追加 T86 列表循环；**KB-0032** 追加 T87 解析阶段补充。
- 校验：`python tools/dev/kb.py check` 曾输出 **47 张通过**（在最后追加 KB 说明前；新会话请再跑一次确认）；`index.json` 已登记。
- 旧卡被推翻：KB-0043 的“不逐首读平台标签”旧口径 → 由 KB-0045 按老板 2026-12-30 新口径取代（不删历史，仍保留“不批量/不猜”）。

## 6 允许改 / 未动文件 / 风险
- 允许改（本轮）：`JZUI/FlowLayout.swift`、`JZUI/DesignTokens.swift`、`JZFeatures/Player/{CoverPane,PlayerStyle,GenreModel,PlayerScreen,SourceSheet,PlayerTechnicalFacts}.swift`、`JZCore/GenrePlatformTags.swift`、`JZCore/Policies/{GenrePolicies,PlaybackPolicies,SleepPianoPolicies}.swift`、`JZCore/{SleepPianoRules,Playback,PlaybackReducer}.swift`、`JZDomain/Genre/{GenreStore,GenreLookup}.swift`、`JZDomain/Playback/{PlaybackEngine,PlaybackEngine+ResolveRetry}.swift`、`JZDomain/Sleep/*`（注释/循环逻辑）、`JZNetwork/Genre/PlatformGenreLookups.swift`、`App/AppContainer+Genre.swift`、测试、`tools/dev/test_baseline.txt`、`tools/dev/measure_tag_row_center.py`、docs/KB/evidence。未动：旧线 `ios/`、搜索/下载/歌词/封面引擎主体、用户库/下载文件、版本号、CHANGELOG、`ios-v3/README.md` 旧修改、其它未跟踪文件；未 `git add -A`。
- 风险与未知（每条给建议）：
  1. **docs/KB/evidence 未提交**：当前只有产品代码在远端；若新会话忘了提交，证据/需求/计划/KB 会丢在本地。建议先按 §3.1 提交推送（只 add 点名文件）。
  2. **本地 gates 最终结果未收集**：CI #92 gates 绿但本地最终拆分日志未读。建议读 `.tmp_t83/local-gates-final.log` 或重跑 gates；若红按输出修。
  3. **UI 回归未跑**：本轮改了播放页 UI/标签/FlowLayout 与 `player.genre` 无障碍标签（新增技术标签）。建议 dispatch `ios-v3-ui-targeted.yml` scope `PlayerUITests`，确认 `testGenreChipAndSourceDetails` 仍过。
  4. **T87 自动重试只有单测、真机未强制触发**：真机只验证了“延后补全后 fresh resolve 成功”，自动重试分支由 3 条引擎单测 + 策略单测覆盖。建议保留诊断 `playback.resolve.retry` 观察，真机若遇 noSource 再取证。
  5. **酷我未提供逐曲标签**：公开搜索无标签字段、`musicInfo` 需登录（返回 illegal），按红线未绕过；若老板追问四平台全覆盖，需再确认是否接受“酷我不做”。
  6. **标签仍是平台字段子集**：QQ/网易/iTunes 给曲风/语种/年代最多 4 个内容标签，情绪/乐器只有 Last.fm（无 key 零请求）；当前用技术标签补到 5 个，不猜。若要求情绪/乐器必须出现，需要 Last.fm key 或新数据源（需老板口径）。
  7. **r49 sha256/证据 README/CI 归档未补**：建议新会话计算 r49 sha256、写 `evidence/v3-M8-23/t83-t86/README.md` 与 manifest、归档 CI runs；版本/CHANGELOG 是否要 bump/发群未定（老板未要求 Release，建议保持现状除非老板点名）。
  8. **测试产生/改动的设备数据**：清了 `bilibili_MA406539207595563698` 的 GenreStore/Media cache 并重新生成；SleepPiano 临时 2 首后恢复 167；Settings 最终 listLoop；用户 Downloads/收藏未动。建议新会话如需清理仅清本轮生成的缓存/证据，不动用户下载。
  9. **r49 是产品代码 `2cadc002` 的包；之后若再改产品需重新出包/真机；当前 docs 提交不影响二进制**。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读本 HANDOFF §2/§3 + `docs/dev/v3-M8-23-plan.md` §18；`git status` 核对待提交 docs/KB/evidence/tool；确认旧会话 goal 已暂停。
2. 先做最终收尾：`python tools/dev/verify.sh --gates-only`（或读取 `.tmp_t83/local-gates-final.log`）→ `python tools/dev/kb.py check` → 只 add 点名文件提交 push（产品 HEAD 已是 `2cadc002`）→ 写 `evidence/v3-M8-23/t83-t86/README.md` + r49 sha256/CI 归档。
3. 按老板是否要最终交付决定：dispatch `ios-v3-ui-targeted.yml`（scope `PlayerUITests`）+ 双裁判；否则把 r49 已装真机与验证结论作为本轮交付，不再改产品。上下文 >80% 再按 §13 交接。

## 8 旧会话 goal 状态
- goal：本会话未调用 `create_goal`（无 active goal）；自动交接提交时按系统机制处理旧会话。旧会话已停止，不自动续跑。
