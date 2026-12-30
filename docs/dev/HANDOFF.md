# HANDOFF · M8-23 承接轮：T76 无损升级 + T77/T79 收尾（2026-12-30，产品 head `35501c6` / r51；仓库 HEAD `b63975fd`）

## 0 一句话状态

本轮目标：收尾上一轮（docs/CI/证据）、补齐 T77/T79 旧能力清单与手动写回入口取证、实现并真机受控验证 T76 下载库无损升级。**T77、T79 完成；T76 完成（手动入口，真机受控 2 条记录验证成功替换+保留，未对真实 34 首整批跑）；T78、T80 仍未完成**。产品代码 CI：verify-fast #94 绿、fast-ipa #51 绿（r51 已装真机）；文档/KB/证据已提交推送 `fix/m811`（`b63975fd`）。旧 `ios/`、用户真实 34 首 MP3、搜索/取流/播放/写回引擎未动；设备库已恢复到 681 条、0 测试记录。

## 1 本轮目标与非目标

- 要做：① 上一轮 T83–T88 收尾（CI #92/#49 归档、r49 sha、t83-t86 README/manifest、提交推送）；② T77/T79 旧线 14 项能力逐项清单 + 手动「写回所选」入口真机复验；③ T76 无损升级（需求/设计/落码/单测/CI/真机受控验证/证据/KB）。
- 明确不做：T78 本 session 未动；T80 本 session 未动；不跑真实 34 首整批（避免替用户删旧/下载大文件）；不改旧线、不改既有下载降档口径、不做后台自动升级、不发 Release/飞书群、不升版本/CHANGELOG、不做双裁判（本轮无最终候选）。

## 2 任务台账（逐项，不得省略）

- **[完成] T76 下载库无损升级（手动入口）** — 需求 `docs/requirements/2026-12-30-下载库无损升级.md`、设计 `docs/design/2026-12-30-下载库无损升级设计.md`；落码 `JZDomain/Download/{LosslessUpgrade.swift,LosslessUpgradeEngine.swift,DownloadEngine+LosslessUpgrade.swift}`（`DownloadEngine.swift` 仅放开 6 个成员访问）、UI `DownloadModel/DownloadMoreMenu/DownloadsScreen/LosslessUpgradeSheet` + `FeatureFactory`、App `AppContainer.swift` 拆分 `AppContainer+Download.swift`（pbxproj 登记）；Core **1933/0**（+13 `LosslessUpgradeTests`）；CI verify-fast **#94 success**（gates 66/66+logic 1933/0+adapters 52/0）、fast-ipa **#51 success**（r51 7,429,995 B sha256 `59b03834…`）；真机 r51 受控 2 条记录：晴天→`周杰伦 - 晴天.flac`（fLaC/24bit/kuwo.yaohu/55,397,039 B，自动回填写入 TITLE/ARTIST/ALBUM/LYRICS/封面 44,048 B + 新旁车）、无源→原 MP3 保留；UI 结果「已升级 1 首 · 保留 1 首」「保留原文件：T76无源测试」；测后恢复 681 条/0 测试记录。证据 `evidence/v3-M8-23/t76-lossless-upgrade/`；**KB-0048**。**残留**：真实 34 首整批未在真机跑（需老板在设备点一次或下一轮备份后跑）；停止/仅 Wi-Fi/目标冲突/验真失败清理仅单测覆盖；手动触发不做后台自动。提交 `c938bf17` → `35501c6`（含取消等待修正/可选类型修正）。
- **[完成] T77 下载完成自动内嵌/回填** — 旧线 14 项能力逐项清单见 `evidence/v3-M8-23/t77-t79/README.md`（取词/取图/写四字段/旁车/自包含跳过/部分补缺/MP3·FLAC·M4A 写回+回读/只写旁车/批量写回/手动入口全迁移；两处有意收窄：旧在线自动匹配不迁入自动写回、手动写回不联网取图，由自动链路负责；旧 companionState 由只补缺+启动幂等回填替换）；手动「写回所选 1 首」入口 r49 真机复验 `downloads-more-writeback-entry-r49.png`（未执行写回）；function 沿用 M5-S3 真机 E/F/G + r38/r40 既有自动回填/写回证据。台账已标 done。
- **[完成] T79 缺失封面** — 与 T77 同链路；r38 启动回填《别离开》封面、r40 新下载 Timber APIC 306,340 B + 旁车；r49 只读统计 681 条缺失封面 0（`evidence/v3-M8-23/t77-t79/library-summary-2026-12-30.json`）。台账已标 done。
- **[进行中] T78 歌词错源/错位修复** — 既有落码与 r40 真机证据未变（歌词质量闸/时长闸、AVAudioFile+AVAudioPlayerNode seek、后台/静音/MP3/24bit/定时已验证）；**仍未验：锁屏、来电/系统音频打断、耳机/蓝牙路由（无硬件/机主条件，不伪造）**。本轮未动代码。
- **[进行中] T80 助眠模式钢琴曲** — 最小切片已验（r45/`5f3dee52`；T86 列表循环已改口）；本轮未动。切片外未做：3–5 个公开歌单源、换一批、自定义组合含钢琴、锁屏下一首。**口径注意**：`docs/requirements/2026-12-29-助眠钢琴.md` §3.3/§7 明确写「不下载/不内嵌/不写标签/不做离线整曲库」，而 handoff_tasks T80 旧 note 里把「下载内嵌写标签/离线整首缓存」列为未做——两者冲突，下一轮先按需求文档口径与老板确认/校正台账，不擅自扩做下载写标签。台账仍 doing。
- **[完成，上一轮回溯] T83–T88** — T83 标签居中、T84 四平台自动标签、T85 模式单一真值+记忆、T86 钢琴列表循环、T87 暂无音源自动重试、T88 技术标签补位；证据 `evidence/v3-M8-23/t83-t86/`（README+manifest+22 文件+CI #92/#49 归档）；收尾提交 `56eb8142`。

## 3 未完成 / 阻塞 / 半成品（新会话先做）

1. **T80 剩余（代码/需求/真机）**：先读 `docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`、`docs/dev/v3-M8-23-plan.md` §17/§19；范围建议：3–5 个精选公开歌单源（先只读探测，遇 401/403/429 立即停并记录，不登录/不绕过）、换一批（池内轮换不重复请求）、自定义组合包含钢琴（保存/恢复组合保留钢琴层）、锁屏下一首（`NowPlayingCenter`/远程命令已有链路，注意与白噪音 owner 仲裁）。**下载/内嵌/写标签/离线整曲缓存按需求明确不做，先确认旧台账 note 是否要校正**。做完需单测+闸+CI+真机+证据。
2. **T78 设备条件残留**：锁屏（需机主解锁）、来电/系统音频打断（需第二路真实系统音频）、耳机/蓝牙路由切换（需硬件）；无硬件条件不伪造。如老板要收口，需安排机主配合/蓝牙设备，或明确接受 residual（CEO 拍板才算；按规则不能静默 RESIDUAL）。
3. **T76 真实 34 首整批验收**：设备当前仍是 34 首 MP3（库已恢复）；老板可在下载页 ⋯「无损升级 34 首」一次；若由下一轮跑，先备份 `Downloads.json`/`.bak` 及要动的文件，优先选择非 SUNO 的主流曲试跑并逐首核对身份/结果，绝不误删；停止/仅 Wi-Fi/目标冲突/验真失败清理只有单测证据，可另造受控记录补真机。
4. **清理/收尾提醒**：本轮未跑 UI-targeted（PlayerUITests/DownloadsUITests）与独立裁判；未升版本/CHANGELOG/Release/飞书群；设备上全能签无线传输已重新开启（当前 `http://192.168.2.241:8080`）——保留；`ios-v3/README.md` 旧修改与大量历史未跟踪项保持不动，不要整目录 add。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`，仓库 HEAD `b63975fd`（docs/证据/KB 收尾，已 push）；产品代码 HEAD `35501c6`（`c938bf17` T76 + 修正）；上一轮 docs 提交 `56eb8142`。
- 版本仍 `2.5.22 (29)`（未 bump）；最终候选 **r51**：`.tmp_art/51/JZ-Music-v2.5.22-35501c6-r51-ios-unsigned.ipa` 7,429,995 B / sha256 `59b03834f01544186b0990611a08b73d75437b6efa59608effe54669753e8a62`；签名包 `.tmp_t76/signed_r51/JZ 音乐_2.5.22_20261230160055.ipa`（16:01:22 安装 r51 成功）。上一轮 r49 已被 r51 覆盖安装。
- 未提交（保持不动）：`ios-v3/README.md` 旧修改；大量历史未跟踪项（`.tmp-*`、旧 evidence、archive/*、tools 旧脚本等）；**严禁 `git add -A`**。本轮新产生的 `.tmp_t76/` 含原始 `Downloads.json`（版权歌词）、`sample.mp3`、`upgraded.flac`，**勿入库/勿乱发**（证据已脱敏到 evidence）。
- 设备：iPhone 15 / iOS 27.2.1 USB 在线；已装 r51；设备库已恢复 **681 completed（FLAC 647 + MP3 34；origin localFile 680 + network 1）**、测试记录 0、Music 681 / Cover 681 / Lyrics 663、用户原有 `周杰伦 - 晴天 2.flac` 等未动；App 当前启动在发现页（r51 已 force-kill 后重开）；全能签无线传输已开启；`Downloads.json`/`.bak` 已恢复原备份（测试前字节）。

## 5 已验证据 / 判据

- T76：Core **1933/0**（WSL Swift 6.0.3；日志 `.tmp_t76/core2.log`）；CI verify-fast **#94 success**（gates 66/66 + logic 1933/0 + adapters 52/0；run 52705508353）、fast-ipa **#51 success**（run 52705511990；r51）；真机 r51 受控 2 条：成功替换 + 保留 + 清理恢复（`evidence/v3-M8-23/t76-lossless-upgrade/README.md`、`device/device-summary-2026-12-30.json`、4 张截图）。
- T77/T79：`evidence/v3-M8-23/t77-t79/README.md`（14 项旧能力清单）+ 3 张 r49 截图 + 库统计 JSON；沿用 M5-S3 E/F/G、r38 启动回填、r40 Timber 写回证据。
- 上一轮 T83–T88：`evidence/v3-M8-23/t83-t86/README.md` + `manifest.json`（23 文件）+ `ci/verify-fast-92-*`/`fast-ipa-49-*`；r49 sha256 `ed18e053…`。
- 本地静态闸：本轮未再跑全量本地 gates（G06 单独重跑通过；以 CI #94 gates 66/66 为准）；本地未跑 adapters（CI #94 52/0）；`python tools/dev/kb.py check` → **48 张通过**。
- 独立裁判：未做（本轮无最终冻结/Release）；UI 回归（PlayerUITests/DownloadsUITests）未跑。

## 5b 本轮 KB（知识库本体，必填；规则见 AGENTS.md §0-C 与 docs/knowledge/README.md §0f）

- 开工前查重：`kb.py search 无损` → KB-0037/KB-0024/KB-0041；`写回` → KB-0018/KB-0039；`封面` → KB-0031/KB-0008；`助眠` → KB-0044。
- 判定门结论：**KB 本轮：已更新 KB-0048**（新增：T76 无损升级口径 + 验真后交换顺序 + 目标冲突/取消等待 + **BackgroundDownloadTransfer 用户取消不发事件**坑）；`kb.py check` 48 张通过。T83–T88 上一轮已更新 KB-0043/0044/0045/0046/0047 与 KB-0032。
- 旧卡复用：T77/T79 核对未新增卡（KB-0018 覆盖旧能力迁移）；T78 未动（KB-0039/0041 仍 active）；T80 未动（KB-0044 仍 active）。

## 6 允许改 / 未动文件 / 风险

- 允许改（本轮）：`docs/requirements/2026-12-30-下载库无损升级.md`、`docs/design/2026-12-30-下载库无损升级设计.md`、`docs/dev/v3-M8-23-plan.md`、`docs/knowledge/index.json`、`docs/knowledge/paths/KB-0048-*.md`、`docs/dev/HANDOFF.md`、`evidence/v3-M8-23/{t77-t79,t76-lossless-upgrade,ci/*94,*51}`、`tools/dev/test_baseline.txt`、`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/{LosslessUpgrade.swift,LosslessUpgradeEngine.swift,DownloadEngine+LosslessUpgrade.swift,DownloadEngine.swift}`、`ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/LosslessUpgradeTests.swift`、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/{FeatureFactory.swift,Download/DownloadModel.swift,Download/DownloadMoreMenu.swift,Download/DownloadsScreen.swift,Download/LosslessUpgradeSheet.swift}`、`ios-v3/App/{AppContainer.swift,AppContainer+Download.swift}`、`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj`。
- 未动：旧线 `ios/`、`android/`、`desktop/`；搜索/身份/取流/播放/歌词/封面/写回/自动回填引擎主体（DownloadEngine 仅放开内部访问 + 新增扩展，状态机语义未改）；用户真实 34 首 MP3/收藏/歌单/下载库（测后恢复）；`ios-v3/README.md` 旧修改；历史未跟踪项；版本号/CHANGELOG。
- 风险与未知（每条给建议）：
  1. **T76 真实 34 首未整批真机跑**：包含 SUNO/翻唱，身份闸基于现有 IdentityEngine（标题/歌手/时长等）；可能存在“同名同歌手但不同录音”被误判同录音的风险。建议：老板先在设备跑一次整批并看结果；或下一轮先挑 1–2 首非 SUNO 主流曲受控试跑，逐首核对器乐/录音，保住原 MP3 备份，出问题立即恢复。
  2. **T76 停止/仅 Wi-Fi/目标冲突/验真失败清理仅单测**：真机未强制触发。建议：用受控合成记录分别触发（备份后），或接受单测证据并在报告里如实标注。
  3. **T76 手动触发、无后台自动**：老板若希望“自动在 Wi-Fi 下后台跑”，需要另立口径（持久化结果避免重复尝试、电量/流量预算、失败上限）。建议先问老板，别默认加后台自动。
  4. **T78 无硬件条件三项**：不要用模拟/假证据充数；建议老板安排机主解锁+第二路系统音频/蓝牙耳机实测，或书面接受 residual。
  5. **T80 需求与旧台账 note 冲突**：需求明确不做下载/内嵌/写标签/离线整库，旧 note 却列未做。建议下一轮先与老板确认后，把台账 note 校正为“按需求不做”，再做 3–5 源/换一批/组合含钢琴/锁屏下一首。
  6. **未跑 UI 回归/裁判/版本未 bump**：本轮无最终 Release 候选；建议最终交付前按流程派 `ios-v3-ui-targeted.yml`（Downloads/Player 受影响类）+ 双裁判 + 版本/CHANGELOG/Release。
  7. **设备上全能签无线传输被重新开启**（之前是关闭状态）：为装 r51 打开；现为 `192.168.2.241:8080`。建议保留或按老板意愿关闭。
  8. **T77/T79 两处“有意收窄”**：自动写回不做在线匹配（21 条缺专辑保留为空）、手动写回不联网取图；若老板要求补齐缺专辑，需另定口径/预算。建议先问。

## 7 新会话第一件事（≤3 条，可直接执行）

1. 读 `docs/dev/v3-M8-23-plan.md` §20/§21 + 本 HANDOFF §2/§3；`git status` 确认只提交点名文件；确认旧会话无 active goal。
2. 先做 T80（按需求文档确认范围后）或 T78 硬件配合项：T80 先只读探测 3–5 个公开钢琴歌单（每家 1 次、顺序、不登录、403/429 即停）并更新需求/台账；T78 需老板提供锁屏/打断/蓝牙条件。
3. 若老板要在设备上收口 T76：在下载页 ⋯「无损升级 34 首」前先备份 `Downloads.json`/`.bak` 和要试跑的文件，逐首核对；完成后更新台账/证据/KB。上下文 >80% 再按 §13 交接。

## 8 旧会话 goal 状态

- 本会话未 create_goal（`get_goal` 返回 null）；无 active goal。上一会话也无 active goal。旧会话未并行改本工作区。
