# HANDOFF · M8-23 承接轮：T80 多源 5 歌单 + 换一批（2026-12-30，产品 head `f8b0ce0f` / r52；仓库 HEAD：本轮文档提交见 `git log`，T80 证据 `10c07024` / HANDOFF 更新随后提交）

## 0 一句话状态

本轮目标：按 `docs/requirements/2026-12-29-助眠钢琴.md` 完成 T80 剩余需求「3–5 个公开钢琴歌单源」+「换一批（池内轮换、不重拉歌单）」。**已完成并验证**：5 个精选公开源、多源串行刷新/指纹/TTL/失败回退、换一批（批 60）；本地 Core 1942/0 + gates 66/66；CI verify-fast #95 / fast-ipa #52（r52）绿；r52 真机验证 5 源 200 首快照、两次换一批 1/200→61/200→121/200 与大雨叠加、缓存每次只新增当前+下一首。**老板 17:29 拍板：① 需求文档外两项建议（自定义组合含钢琴、锁屏下一首）暂不做，T80 按需求收口（台账已 done）；② T78 硬件三项先保留，等有条件再验（仍 doing）。** T78 本轮未动（仍缺锁屏/来电打断/耳机蓝牙路由；无硬件条件，不伪造）。ui-targeted #89（SleepUITests）结果见 §5。未改版本号/CHANGELOG/Release、未发群、未做最终双裁判（本轮非最终候选）。设备已恢复：两层关闭、App force-kill；`Downloads.json` payload 681 条未变。

## 1 本轮目标与非目标

- 要做：T80 剩余需求（多源 3–5 个公开歌单 + 换一批）；按流程先只读探测新源、落码、单测/闸、CI、真机、证据、KB。
- 明确不做：T78 代码/硬件项本轮不动；T80 下载/内嵌/写标签/离线整曲缓存（需求 §3.3/§7 明确不做；旧台账 note 误列，已校正）；自定义组合含钢琴、锁屏下一首（不在需求文档，未做，待老板拍板）；不改旧线 `ios/`/用户文件/共享播放链；不 bump 版本/CHANGELOG/Release/飞书群；不做最终双裁判。

## 2 任务台账（逐项，不得省略）

- **[进行中] T78 歌词错源/错位** — 本轮未动。既有落码与 r40 真机证据未变（歌词质量闸/时长闸、AVAudioFile seek、后台/静音/MP3/24bit/定时已验证）；**仍未验：锁屏、来电/系统音频打断、耳机/蓝牙路由（无硬件/机主条件，不伪造）**。老板 17:29 选择「先保留，等有条件再验」；T78 保持 doing。
- **[完成] T80 助眠钢琴** — 本轮完成并验证（见下）；老板 17:29 拍板按需求收口（台账已标 done），需求文档外两项（自定义组合含钢琴、锁屏下一首）暂不做：
  - 5 个公开源（均匿名只读 200、`curated=true`）：网易 `12543759330` / `9390820200`、QQ `7796524496` / `6995718306`、酷狗 `8873779`；探测 `evidence/v3-M8-23/t80-piano/multi-source/`。
  - 多源刷新：`SleepPianoCatalog.sources` 5 源 + `fingerprint`；`SleepPianoSnapshot.sourceID` 存指纹（TTL 内源配置变也重拉，旧单源快照升级即重拉）；`SleepPianoCatalogStore` 顺序串行逐源（每源 1 次 `fetchPublicDraft`，不并发/不重试）；每源过滤 → `SleepPianoRules.merge` 第 N 首轮询交错 + TrackID/`IdentityEngine` 录音身份去重 + 截断 200；部分源失败保留成功源；全失败/过滤后为空保留旧快照 + 冷却 1h；403/429 立即停后续源并冷却；busy/取消中止不冷却。
  - 换一批：`SleepPianoPolicies.batchSize=60`；`SleepPianoQueue.nextBatch` 批跳/批末回开头/池不足两批退化下一首/单曲空池无操作；`SleepEngine.pianoNextBatch` 复用 `movePiano`（不重拉歌单，只对新当前/下一首取流）；`SleepPorts`/`SleepModel`/`SleepCopy`/`SleepPianoTile`/`SleepPianoSheet` 增「换一批」。
  - 判据：定向 26/0；Core **1942/0**（基线 1933→1942，+9）；gates 66/66；CI verify-fast #95 success（gates 66/66+logic 1942/0+adapters 52/0）、fast-ipa #52 success（r52 7,440,425 B sha256 `b22c2f70…`）；真机 r52：进助眠页 16:48:26 快照 200 首（netease 111 / qq 63 / kugou 26），前 5 首按源交错；换一批 `toki 1/200 → Waves That Sound Like You 61/200 → Before You Left 121/200`，第二次与「大雨」两层共存；两次 `SleepPiano.json` mtime 不变、Media 缓存每次只新增当前+下一首 2 首；Downloads payload 哈希前后一致；导入歌单 sha 与旧证据一致。
  - 证据：`evidence/v3-M8-23/t80-piano/multi-source/`（README/探测原始响应/device 摘要与 9 张截图/CI 归档/local-core.log）；代码 `f8b0ce0f`；文档/证据 `10c07024`（已 push `fix/m811`）；KB-0044。
  - 老板拍板：自定义组合含钢琴、锁屏下一首（不在需求文档）**暂不做**；T80 按需求收口。
- **[完成，前轮] T76/T77/T79/T83–T88** — 见 `docs/dev/v3-M8-23-plan.md` §17–§21 与上一轮 HANDOFF；本轮未改这些功能。
- **[未做，前轮残留] T76 真实 34 首整批验收** — 仍未在真机整批跑（只在 r51 受控 2 条记录）；保留在老板侧/后续轮，不在本轮范围。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T80 两项切片外建议 — 老板已拍板暂不做**：① 自定义组合包含钢琴；② 锁屏下一首。不要再默认实现；如老板以后要，另立需求/设计（组合含钢琴会动 SleepPreset/持久化与 applyPreset；锁屏下一首属新链路）。T80 台账已 done。
2. **T78 硬件残留（老板选择先保留，等有条件再验）**：锁屏、来电/系统音频打断、耳机/蓝牙路由切换；需老板安排机主解锁/第二路系统音频/蓝牙耳机，或明确书面接受 residual（不能静默 RESIDUAL）。本轮未动，台账仍 doing。
3. **UI-targeted #89（SleepUITests）**：dispatch 于 16:39；编译步已完成（16:52–17:02），UI 测试步交接时仍在运行/较慢（run 52713620110；scope SleepUITests 3 条）。结果待查并补进 plan §22/证据；它只验既有 SleepUITests + 编译，不覆盖钢琴（demo 钢琴目录为空）；真机已验增按钮与弹层无溢出。
4. **收尾边界**：本轮未跑最终双裁判、未升版本/CHANGELOG/Release、未发飞书群；`.tmp_t80/` 含原始 Downloads.json/ImportedPlaylists（勿入库/勿乱发）；`ios-v3/README.md` 旧修改与大量历史未跟踪项保持不动；**严禁 `git add -A`**。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`，仓库 HEAD `10c07024`（docs/证据/KB，已 push）；产品代码 HEAD `f8b0ce0f`（已 push，CI 被验 head）。版本仍 `2.5.22 (29)`（未 bump）。
- 最终候选 **r52**：`.tmp_art/52/JZ-Music-v2.5.22-f8b0ce0-r52-ios-unsigned.ipa` **7,440,425 B** / sha256 `b22c2f70b8ef086dddfbcd9110e224e63775068e9e85bc18bcd3b1478c292f7f`；签名包 `.tmp_t80/signed_r52/JZ 音乐_2.5.22_20261230164745.ipa` 7,646,186 B，16:48:05 安装成功。
- 未提交（保持不动）：`ios-v3/README.md` 旧修改；大量历史未跟踪项（`.tmp-*`、旧 evidence、archive/* 等）；`.tmp_t80/` 本轮临时（含原始用户数据，勿入库）。
- 设备：iPhone 15 / iOS 27.2.1 USB 在线；已装 r52；App force-kill（PID 61877/61875）；助眠两层已重置关闭；`SleepPiano.json` 为 5 源 200 首新快照（T80 自身缓存，非用户数据，保留）；`Downloads.json` 681 条 payload 未变（仅信封 savedAt 重写）；`ImportedPlaylists.json` sha `e434392d…` 未变；全能签无线传输地址 `http://192.168.2.241:8080` 保留。

## 5 已验证据 / 判据

- 本地：定向 `swift test --filter SleepPiano` **26/0**；`verify.sh --core-only` **1942/0**（基线 1933→1942）；`verify.sh --gates-only` **66/66**；`python tools/dev/kb.py check` **48 张通过**；日志 `evidence/v3-M8-23/t80-piano/multi-source/local-core.log`（`build/verify-logic.log` 副本）。
- CI：verify-fast **#95 success**（run `52713467391`，gates 66/66 + logic 1942/0 + adapters 52/0）；fast-ipa **#52 success**（run `52713471404`，r52 7,440,425 B）；归档 `evidence/v3-M8-23/t80-piano/multi-source/ci/`。ui-targeted **#89**（run `52713620110`，scope `SleepUITests`）结果待查/补写。
- 真机：见 §2 T80；证据 `evidence/v3-M8-23/t80-piano/multi-source/device/`（`device-summary-2026-12-30.json`、`sleep-piano-after-multisource.json`、`r52-*.png`、缓存 diff 文本、`install-r52-sign.log`）。点 A1 探测：5 源均匿名 200（本会话 4 次 GET：3 新目标各 1 + 酷狗 info 第 2 次；顺序/不重试/无登录）。
- 未验/边界：精选仅按歌单主题（元数据负关键词/时长/身份去重），不做音频分析；平台歌单未来可能改/删/限流（TTL+旧快照+冷却兜底）；自定义组合含钢琴、锁屏下一首未做；T78 三项硬件未验；UI #89 待查。

## 5b 本轮 KB（知识库本体，必填；规则见 AGENTS.md §0-C 与 docs/knowledge/README.md §0f）

- 开工前查重：`kb.py search 助眠` → KB-0044（复用并更新）；多源歌单/换一批无旧卡；旧线 `ios/` 无钢琴。
- 判定门结论：**KB 本轮：已更新 KB-0044**（新增「2026-12-30 多源 5 歌单 + 换一批」：源配置指纹是新鲜度一部分、多源串行/部分失败/403·429 立即停、轮询合并 + IdentityEngine 去重、换一批批跳不重拉歌单；并补关联/关键词）；`kb.py check` 48 张通过。索引 `keywords`/`links` 已补多源/换一批/nextBatch/源配置指纹/证据目录。
- 未新增卡：范围/口径属 T80 既有卡扩展，不另造第二张；无新的独立根因（多源合并/指纹失效为本轮新规则，已并入 KB-0044）。

## 6 允许改 / 未动文件 / 风险

- 允许改（本轮）：`ios-v3/Packages/JZCoreKit/Sources/JZCore/{Policies/SleepPianoPolicies.swift,Policies/SleepCopy.swift,SleepPianoRules.swift}`、`JZCoreKit/Sources/JZDomain/Sleep/{SleepPianoModels.swift,SleepPianoCatalogStore.swift,SleepEngine+Piano.swift,SleepPorts.swift}`、`JZMusicUI/Sources/JZFeatures/Sleep/{SleepModel.swift,SleepPianoSheet.swift,SleepPianoTile.swift}`、对应测试、`tools/dev/test_baseline.txt`、`docs/design/2026-12-29-助眠钢琴设计.md`、`docs/dev/v3-M8-23-plan.md`、`docs/knowledge/{index.json,paths/KB-0044-*.md}`、`evidence/v3-M8-23/t80-piano/multi-source/**`、`docs/dev/HANDOFF.md`。
- 未动：旧线 `ios/`、`android/`、`desktop/`；搜索/身份/取流/播放/混音/白噪音/下载/用户库；`ios-v3/README.md` 旧修改；版本号/CHANGELOG；未 `git add -A`。
- 风险与未知（每条给建议）：
  1. 5 个歌单内容/可达性会变：建议保留 TTL+旧快照+冷却与 403/429 立即停；如某源长期失效，后续只替换配置并补 A1 探测，不改引擎。
  2. 精选只做元数据过滤（精选源信任歌单主题，不做音频分析，可能混入不够困的曲）：建议老板听感反馈后调整源名单或加曲目黑名单，不偷偷做音频分析。
  3. 「换一批」语义为「在当前队列顺序内跳到下一批开头（批 60），池不足两批退化下一首」；若老板期望的是「重新洗牌」或「网络换新歌单」，需要另立口径（当前不联网重拉）。
  4. T80 两项切片外建议（组合含钢琴/锁屏下一首）未做：建议先问老板是否要做，做则走需求门/设计，不默认加。
  5. T78 硬件三项：建议老板安排机主解锁/第二路系统音频/蓝牙耳机实测，或书面接受 residual。
  6. 未跑最终双裁判/版本/Release：本轮不是最终候选；建议最终交付前按流程补 UI 回归、双裁判、版本/CHANGELOG/Release。
  7. 设备 `SleepPiano.json` 已是 5 源 200 首快照（正常缓存）；如要回到旧 167 首单源，需手动清缓存，不建议（当前即期望状态）。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 查 ui-targeted #89（run `52713620110`，scope `SleepUITests`，3 条）最终结论并补进 plan §22/证据；读 `docs/dev/v3-M8-23-plan.md` §22 与本 HANDOFF §2/§3。
2. T80 已按老板拍板收口（done；两项需求外建议暂不做）；T78 保持 doing 等老板提供硬件条件或书面 residual。未确认前不要扩做 T80 两项，也不要伪造 T78 证据。
3. T78 收口后/UI #89 结果出来后按流程补文档与证据；若要做新最终候选再走版本/CHANGELOG/双裁判/Release。

## 9 老板 2026-12-30 17:29 拍板记录

- T80 两项需求文档外建议（自定义组合含钢琴、锁屏下一首）：**暂不做，T80 按需求收口**（handoff_tasks T80→done）。
- T78 三项硬件验证：**先保留，等有条件再验**（T78 保持 doing；需机主解锁/第二路系统音频/蓝牙设备）。

## 8 旧会话 goal 状态

- 本会话未 create_goal（`get_goal` 未创建）；无 active goal。旧会话未并行改本工作区。
