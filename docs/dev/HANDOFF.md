# HANDOFF · 2.5.9 (12) · M8-12（2026-12-26，最终交付候选 r15 / 82913a46，待裁判 PASS + 发群收尾）

## 0 一句话状态
本轮目标：修复老板 2026-12-26 对 2.5.8 (11) r13 的 12 项真机反馈（T13–T24）。完成度：**T13–T24 全部完成并验证**；本地 Core 1740/0、适配器 31/0、33 闸 + 33 考 66/66、KB 26 张；CI verify-fast #38（head `fdddbb8f`）绿、UI targeted #35（head `3840db66`，6 类 47 条）47/0 `TEST SUCCEEDED`、IPA #15（head `82913a46`）成功 → **最终包 r15**（2.5.9 (12)，6,797,131 B，sha256 `02906724…`，audit 16/16）；r14（`3d5cdc0d`）已真机定向复验 T13–T24，T21 暴露当日旧缓存 v1 → 缓存键 v2（`82913a46`）→ r15 真机首次 20/20 复验通过；独立裁判第一/二/三/四轮 FAIL 均为文档/证据自洽问题（manifest 指纹、files 重复与自述、HANDOFF 头部/§7 旧轮次、judge_history 缺轮次、residuals 耗时口径）→ 已逐条修复（builder 改为动态读取 judge/verdict-round*.json 生成 judge_history；HANDOFF §7 重写；residuals 改为准确口径）并重生成 manifest，第五轮复核中；复核 PASS 后写 `judge/verdict.json`、重生成 manifest（judge 字段自动含全部轮次）、提交 docs、发最终包 r15 到 IPA 群、更新台账 done 并补完 goal。手机 USB 在线（iPhone15,4 / iOS 27.2.1，装最终包 r15）。本会话 goal `goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f` active。

## 1 本轮目标与非目标
- 12 条反馈见 `docs/requirements/2026-12-26-最新包12项反馈.md` / `docs/dev/v3-M8-12-plan.md`（T13–T24）。
- 明确不做：旧线 `ios/`；下载状态机/存储格式/用户数据；身份/播放队列既有口径；删掉的下载页入口不得恢复；403/429/cancelled 永不重试；设置页保存位置保留。

## 2 任务台账（逐项，全部完成）
- [完成] T13 点行立即进播放页 — `PlayerModel.play/playAll` 先 `openPlayer()` 再 await starter；G36 R13 锚点+红例；UI `DownloadsUITests.testTappingCompletedRowAutoOpensPlayer`（#35 通过）；真机 r14 点下载行 **600ms 截图播放页已打开**，录屏单次亮带脉冲（`evidence/v3-M8-12/device/r14/03-t13-600ms.png`、`t13-contact.png`、`t13-analysis.txt`）。
- [完成] T14 播放列表当前曲居中 — `QueueSheet` `ScrollViewReader` + 转场结束后 `scrollTo(currentIndex, anchor: .center)`；G36 R13；真机 r14 第 25 首《如愿》队列居中（`07-t14-queue.png`）。
- [完成] T15 删下载页歌手筛选按钮 — 删 `DownloadArtistPickerSheet.swift`，`DownloadHeader/DownloadsScreen/DownloadModel` 去入口；G36 R11 禁止恢复；UI `testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent`（#35 通过）；真机 r14 无歌手筛选按钮、搜「周杰伦」命中（`01-downloads.png`、`26-t15-search-jay.png`）。
- [完成] T16 去掉播放页加载小字 — `ProgressPane` 只留 failed 行、删 `PlayerCopy.loadingSource`；G36 R13 forbid；真机 r14 切《花海》650ms 仅播放键菊花、无加载小字（`17-t16-player-opening.png`）。
- [完成] T17 搜索转场后聚焦 — 新增 `JZUI/TransitionCompletion.swift`（UIKit transitionCoordinator）+ `SearchScreen` 等转场回调 + `navigationFocusFallbackSeconds=0.45` 兜底；G36 R13；UI SearchFocus #35 通过；真机 r14 搜索页已开+键盘自动聚焦（`11-t17-t20-search.png`）。
- [完成] T18 花海补源兜底/重试 — 唯一共享 `RetryPolicies/RetryRunner`（瞬态最多 1 次 + 200ms 退避；403/429/cancelled 永不重试）；`SearchRescue` 合并 songs+alternates + deadline；`StreamEngine` sniff 重试、前 3 全败后验剩余候选、补源候选总 deadline；Discover/Search/Stream 三类适配器接入；测试 `RetryPoliciesTests`/`SearchRescueTests`/`StreamEngineTests`(+5)/`RetryAdaptersTests`(11)；Core 1740/0、适配器 31/0、CI #38 绿；真机 r14 搜《花海》起播 0:05（`16/18-*.png`，走搜索入口，已登记 residual）。
- [完成] T19 加载更多自动重试 — `DiscoverAdapterRunner.fetch` 走 RetryRunner（总 20s/单次 10s）；适配器 503 重试一次成功/429 不重试测试；真机 r14 周杰伦歌手页「显示更多」加载后续歌、无「服务器暂时没响应」（`19/20/22-t19-*.png`）。
- [完成] T20 搜索四分类重设计 — `SearchHeader` 统一圆角容器 4 段等宽 + 朱砂胶囊 + onAccent + 44pt + 保留 `search.scope.<raw>`；G36 R13；真机 r14 `11-t17-t20-search.png`；UI SearchFocus/SystemSurface #35 通过。
- [完成] T21 BANNER 网易歌单全量 — `NeteasePlaylistRemote`（v6→v3 + trackIds 200/批 song/detail）导入/发现共用；`DiscoverLimits.neteasePlaylistDetailSongs = ImportPolicies.maxSongs`（1000，酷我仍 100）；Demo 120/120；UI `testBannerPlaylistDetailLoadsAllSongs`（#35 通过）；r14 首次仍 10/20 暴露旧日缓存 v1 复用 → 缓存键升 `netease-playlist-v2-<id>`（`82913a46`）+ G36 R13 锚点/红例 + KB-0023 追加 → **r15 真机首次即 20 首完整、无已载入行、底部第 20 首存在**（`device/r15/r15-01-t21-playlist.png`、`r15-02-t21-bottom.png`）。
- [完成] T22 下载页删左侧导入/菜单存储自检与补全进度 — `DownloadsScreen`；G36 R11；UI `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`（#35 通过）；真机 r14 菜单仅「导入本地音乐」（`23-t22-more-menu.png`）。
- [完成] T23 体积最大适用单位 — `ByteText.text`（1MB=1.0 MB、1500MB=1.5 GB、25823MB=25 GB、0=0 B）；调用点与测试同步；G36 R13；真机 r14 下载页「25 GB」（`01-downloads.png`）。
- [完成] T24 下载页去保存位置（设置页保留） — 删 `DownloadHeader.locationRow`/`DownloadsScreen` 保存位置 sheet；`DownloadSaveLocationSheet`/`DownloadBreadcrumb` 由 Settings/DownloadPanel 使用；G36 R11 + G33 更新；真机 r14 下载页无、设置页有（`01-downloads.png`、`29-settings-storage.png`）。
- [完成] T1–T12 历史轮次（v3-M8-11）已交付 r13。

## 3 剩余收尾（新会话先做）
1. 独立裁判复核（下一轮 = 第五轮；工作区已修第四轮 3 项 MUST_FIX：judge_history 改为动态读取 `judge/verdict-round*.json`（已含 1–4 轮）、HANDOFF §7 终态重写、residuals 耗时口径修正）。PASS 后把判决写入 `evidence/v3-M8-12/judge/verdict.json` + `judge-m8-12.md`，重生成 manifest（`judge` 字段 + `judge_history` 自动含全部轮次），commit + push。
2. 提交最后 docs/evidence/manifest（只 add 明确文件），push `fix/m811`；如需最终 CI 身份可再做 docs-only（产品树 `ios-v3/App|Packages|Widget` 自 `82913a46` 起零差异）。
3. 发最终包 r15 到飞书 IPA 群：`python tools/notify/lark.py --title "v2.5.9 (12) 已出包" --file evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa --name "JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa"`；把 `handoff_tasks` T13–T24 全部标 done（带验证+证据 note）；`handoff_library` 更新卡片；`update_goal` 标 complete。
4. 不得把中间包 r14 当最终包；不得忘记 r15 已装真机并复验 T21。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；HEAD 以 `git log -1` 为准（本 HANDOFF 只写稳定基线，不写会随收尾提交变化的自身 HEAD）。提交史：`3d5cdc0d` 首个产品提交（T13–T24 实现 + 重试 + 网易全量）→ `82913a46` 缓存键 v2 + KB 流程（**最终 app 代码，冻结**）→ `35d0eb33` docs-only 补 KB-0026 → `3840db66` UITests-only 修两条测试脚本 → `fdddbb8f` docs/evidence 基线（`docs_evidence_commit`）→ 之后的收尾提交全部为 docs/evidence/judge 文件（不改 `ios-v3/App|Packages|Widget`；`ios-v3/UITests` 仅 `3840db66` 改过）。最终提交后 tracked 工作区应为干净（`git status --short -- ios-v3` 为空）；本轮无关的既有未跟踪文件不要 add。
- 版本：`2.5.9 / 12`；最终包 r15：`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`（6,797,131 B，sha256 `02906724b16babe115ffd6a58b5d4e2c9ec629cf58b3ec317efc85bdf4af1a37`；主二进制 `a196f5cc85b46583d0a18df0510d65c682680bdf420ac3636e0a81326a8a2e95`，22,565,496 B；本地 audit 16/16；CI IPA #15 run `51912965485`）；r14 中间候选：`JZ-Music-v2.5.9-3d5cdc0-r14-ios-unsigned.ipa`（6,796,879 B，sha256 `19238faa…`，主二进制 `3dc523fb…`，audit 16/16；不冒充最终）。
- 手机：USB 在线 iPhone15,4 / iOS 27.2.1（UDID `00008120-0014286E36C2601E`），装 **r15**；全能签 `http://192.168.2.246:8080`（安装前需在手机「全能签→设置→无线传输」重新打开开关）。

## 5 已验证据 / 判据
- 本地：`verify.sh --logic-only` → Core **1740/0**（基线 1740，含缓存键 v2 后重跑 1740/0）、适配器 **31/0**（基线 31）+ 假绿自检；`verify.sh --gates-only` → **33 闸 + 33 考 66/66**（final 日志 139.5s；首次全量 355.1s）+ pbxproj + 旧线冻结；`kb.py check` 26 张通过。日志在 `evidence/v3-M8-12/local/`。
- CI：verify-fast #38（run `51930477016`，head `fdddbb8f`，docs/evidence；产品/测试树与 `3840db66` 相同）success（gates 66、logic 1740/0、adapters 31/0）；#37（run `51913512349`，head `35d0eb33`）success；#36（head `82913a46`）failure 仅 G37（KB-0026 卡片文件漏提交，docs-only 补交后 #37/#38 全绿）；UI targeted #35（run `51921501732`，head `3840db66`，6 类 47 条）**47 tests / 0 failures / TEST SUCCEEDED**；#34（run `51912959324`，head `82913a46`）45/2（两处测试脚本问题：工具栏 Menu 直接 tap 触发 kAXErrorCannotComplete；Settings 旧断言要求含 MB → 由 test-only `3840db66` 修复，app 二进制不变）；#33 被并发组取消（历史）；IPA #15（run `51912965485`，head `82913a46`）success；IPA #14（head `3d5cdc0d`）success（r14 中间候选）；verify-fast #35（head `3d5cdc0d`）success。
- 真机：r14（`3d5cdc0d`）装真机定向复验 T13–T24（`evidence/v3-M8-12/device/r14/README.md` + 截图/录屏/分析）；T21 旧缓存问题闭环后 r15（`82913a46`）装真机首次 20/20（`device/r15/README.md` + 截图）。两个 install.log 均 `Installation succeed`。录屏（phone_driver RTP→mp4）一律 2.00s 不可计秒，计时用墙钟截图（600ms）。
- 独立裁判：第一轮 `judge/verdict-round1.json`（FAIL：manifest README 指纹过期）→ 已修；第二轮 `judge/verdict-round2.json`（FAIL：HANDOFF 未终态、manifest files 重复）→ manifest 去重已闭合、HANDOFF 已重写；第三轮 `judge/verdict-round3.json`（FAIL：HANDOFF §4/§5 仍写旧 HEAD 与未提交表述）→ 已改为不写自身 HEAD 的稳定基线表述；第四轮 `judge/verdict-round4.json`（FAIL：judge_history 缺第三轮、HANDOFF §7 旧轮次、residuals 耗时口径）→ 已修（builder 动态生成 history、§7 重写、residuals 口径）；第五轮复核中。`judge/verdict.json` 在第五轮 PASS 后写入，届时重生成 manifest（judge 字段）并提交。
- 证据基线：`evidence/v3-M8-12/README.md`、`manifest.json`、`ci/`、`local/`、`ipa/`、`device/`、`repro/`、`judge/`、`scripts/`。

## 5b 本轮 KB（知识库本体）
- 开工前已查：`kb.py search 网易歌单/重试/搜索框/花海/兜底` 及 CHANGELOG/SESSION-LESSONS/git log（详见各卡「取证」）。
- 本轮新增/更新（均已入库，`kb.py check` 26 张通过）：**KB-0023**（网易歌单详情 trackIds 补歌/共享 NeteasePlaylistRemote + 追加「升级后旧日缓存 v1 复用 → 缓存键 v2」）、**KB-0024**（SearchRescue alternates + 候选兜底验剩余 + 唯一 RetryRunner，403/429 不重试）、**KB-0025**（点行立即开页 + 搜索转场后聚焦 + 队列居中）、**KB-0026**（M8-12 口径变更集：T16/T20/T22/T23/T24）、**KB-0005** 追加口径（下载页删歌手筛选入口）、**KB-0007** 追加「触发条件/免更新清单/判断权/流程位置」。
- 流程同步：`AGENTS.md` §0-C、`docs/knowledge/README.md` §0b–§0e、`KB-0007`、skill `private-music-dev-loop` §0-C、`docs/dev/HANDOFF-TEMPLATE.md` §5b（老板 2026-12-26 授权：执行 Agent 自行判断触发与否，可否定但须说明理由，不沉默跳过；满足免更新清单在 plan/HANDOFF 写「KB 无新增（原因）」或「复用 KB-XXXX」）。本轮免更新判定：纯 CI/证据/版本/文档提交不写新卡。

## 6 允许改 / 未动文件 / 风险
- 剩余只允许改：`docs/dev/HANDOFF.md`、`evidence/v3-M8-12/**`（manifest/judge/README）、`docs/dev/v3-M8-12-plan.md`、`CHANGELOG.md`；不再改产品代码/测试（产品树冻结于 `82913a46`；UITests-only 提交 `3840db66`）。
- 未动：旧线 `ios/`；下载状态机/存储格式/用户数据；证书签名/DSH 配置；`StorageAuditSheet.swift` 保留（无调用点）；`NeteaseDiscoverParser.parsePlaylistDetail` 旧解析保留（不再用于发现页详情，测试仍引用）。
- 风险与未知（每条给建议）：
  1. T18 真机走的是搜索入口（同一 SearchRescue/StreamEngine 链），未单独重走「歌手大全→周杰伦→花海」；建议后续真机走查顺带复核，不影响本轮判据（单测+搜索入口真机覆盖）。
  2. 大歌单（数百/1000 首）仍受发现页详情 20s 总 deadline 与 2MB 缓存文件上限；建议后续单独评估放宽策略（本轮不做）。
  3. 旧 v1 详情缓存文件留在设备磁盘但不再读取；无需清理。
  4. 录屏仅视觉序列，不可计秒；T13 计时有 600ms 墙钟截图 + UI 用例。
  5. `local-gates-final.log` 为 final 重跑（139.5s），首次全量 66/66 为 355.1s（manifest criteria 已注明口径）。
  6. UI targeted 耗时 ~62 分钟/47 条（Intel 慢 runner，KB-0015）；建议后续保持按影响面选类。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读本 HANDOFF、`evidence/v3-M8-12/manifest.json`、`judge/verdict-round*.json`（已有 1–4 轮，均为文档/证据自洽 FAIL 且已逐条修复）。确认 `git status --short -- ios-v3` 为空（tracked 产品/测试树干净）；仓库里大量与本轮无关的既有未跟踪文件不要 add。
2. 送独立裁判做下一轮复核（第五轮；builder 已改为动态读取 `judge/verdict-round*.json` 生成 `judge_history`，HANDOFF/manifest 口径已对齐）。PASS 后把判决写入 `evidence/v3-M8-12/judge/verdict.json` + `judge-m8-12.md`，重生成 manifest（`judge` 字段 + `judge_history` 自动含全部轮次），commit + push。
3. 发最终包 r15 到飞书 IPA 群：`python tools/notify/lark.py --title "v2.5.9 (12) 已出包" --file evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa --name "JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa"`；`handoff_tasks` T13–T24 全标 done（带验证+证据 note）；`handoff_library` 更新卡片；`update_goal` complete。

## 8 旧会话 goal 状态
- 旧会话 `session-648dda8c-336b-414f-8d88-438f8cc94283` 的 goal 已暂停；旧会话已停不再续跑。
- 本会话（`session-fedbe2df-3b49-48de-af00-2b18e9b98506`）goal：`goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f`，状态 active；交接时按 §13 先 pause 再开新会话。
