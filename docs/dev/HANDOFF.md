# HANDOFF · v3-M8-20 / 2.5.20 (23) r36 交付完成（2026-12-29 02:0x，产品提交 6f58b89c + 测试-only cab98faf）

## 0 一句话状态
本轮目标（全部完成）：① 把最新 iOS 包发飞书群；② 最新重构版推 GitHub main 并重写仓库展示（README + 架构图文 + 文档）；③ GitHub Release 只发 iOS IPA；④ 老板 23:34 追加 T60：下载 Tab 搜索对齐收藏页（点搜索不隐藏头图/图标、不卡、直接搜）。
终态：最终包 **r36 = 2.5.20 (23)**（产品提交 `6f58b89c` + 测试-only `cab98faf`；IPA 6,960,575 B / sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`）；verify-fast #68 / fast-ipa #36 / UI #67（2 方法）+ #64（13/15）/ UI #63（4/0）/ 本地 gates 66/66 / 真机 r36 全通过；**双裁判 round2 双 PASS（0 MUST_FIX）**；**GitHub main = 6d0679ac（fast-forward）**、**Release `v2.5.20` 仅 1 个 r36 IPA**、**飞书群已发 r36 并复核（message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，verified=True）**；终态 manifest 138 files / 13 criteria；台账全部 done。

## 1 本轮目标与非目标
- 要做什么：发最终包到飞书群；GitHub main 更新到最新 iOS v3 重构线；重写 README 与仓库入口文档（含架构图/真机拼图）；GitHub Release 只上传最终 r36 IPA；更新仓库 About；T60 搜索交互对齐收藏页。
- 明确不做：不更新/不发布 Android/Windows；不改导入产品口径（老板 21:30 选 B）；不改播放/搜索/网络/音频/导入引擎；不删旧分支/旧文档（旧端文档只加历史存档头注）；不改用户 680 首库。

## 2 任务台账（逐项，全部完成）
- [完成] M8-19 T54a–T54f：头部滚动收缩共享化 + 发现榜单/详情/收藏/下载移植 + G36 锚点/红例 + DiscoverUITests；提交 `e9faaa70`。
- [完成] M8-19 T54/T55 真机与导入验证：r32 真机截图/装回；r33 diag（`5f535d15`，asCopy:false 外部 46s 无 callback）失败；老板选 B；外部测试文件已执行删除（清理输出未留档）；`Download_backup` 按授权删除；证据 `evidence/v3-M8-19/`。
- [完成] M8-19 功能裁判 R5 修复：`1637fe5c`（收藏页紧凑态 screen.favorites 两态 AX）；G36 锚点+红例（R15/T54 共 15 条）；`FavoritesUITests` 第 4 条；UI #63（run 52322098722）4/0；本地 gates `evidence/v3-M8-19/local/gates-1637fe5c.log` 66/66。
- [完成] M8-19 round1 双裁判 FAIL must_fix 修正：evidence README §7；无证 690 文件/25.50 GiB/残留 0/“同秒”改为证据支持口径；KB 口径；plan T54 状态/红例 15；round1 判决归档 `evidence/v3-M8-19/judge/verdict-*-round1.json`；旧 manifest 历史快照 `manifest-round1.json` + 指针 manifest。
- [完成] **T60 需求/根因/口径**：`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4；旧 M8-7 #6 搜索聚焦折叠口径 SUPERSEDED）+ `docs/dev/v3-M8-20-plan.md`；根因=`DownloadHeaderContainer` 的 `if !focus.wrappedValue` 条件卸载头图卡/操作行（图标消失 + ~150pt 布局高度突变卡一下）。
- [完成] **T60 代码/闸/UI/版本**：`DownloadsScreen.swift` 删除焦点条件（`DownloadHeader`/`DownloadActionBar` 始终渲染，焦点只给 `.focused`/`.onSubmit`/清焦点）；`DownloadHeader.swift` 注释；G36 R15/T60 锚点 + 2 条红例 + `TEST_NAMES` 新用例；`DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`；Version 2.5.19(22)→2.5.20(23)；产品提交 `6f58b89c`。
- [完成] **T60 本地/CI/真机**：本地 gates 66/66（`evidence/v3-M8-20/local/gates-6f58b89c.log`，600.4s）；G36 gate/exam PASS（`local/g36-*.log`）；verify-fast #68（run 52329191330，head 6f58b89c）success（gates 66/66、logic 1823/0、adapters 39/0、A-1 通过）；fast-ipa #36（run 52329205376）success → r36 IPA；audit 16/16（2.5.20/23）；真机 r36 已装（`device/install-r36-sign.log` 23:54:28 Installation succeed + launched）；三态搜索截图/录屏/收藏页对照/输入过滤/回顶恢复齐（`device/r36-*.png`、`r36-t60-downloads-search.mp4` + `contact.jpg`）；库 680 首/45h31m/25GB 完好。
- [完成] **UI 测试闭环**：UI #64（run 52329198664，head 6f58b89c，DownloadsUITests）15 tests / 13 通过 + 2 failures（旧搜索过滤用例键盘遮挡、新用例 AX scroll-to-visible 超时）→ 测试-only `cab98faf` 只改这 2 条（坐标点搜索 + 收键盘后断言；产品未改）→ UI #65 cancelled（runner 排队 15 分钟）、#66 取消（改增量）→ **UI #67（run 52342436304，head cab98faf，scope 2 方法）success：2 tests / 0 failures / TEST SUCCEEDED**（合计 DownloadsUITests 15/15）；G36 改后仍 PASS（`local/g36-after-testfix.log`）。
- [完成] **双裁判 round2（最终候选 r36）**：请求 `evidence/v3-M8-20/judge/judge-request-*.md`；功能裁判 `verdict-functional-round2.json` = **PASS**（R1–R4 + M8-19 R1–R7 全 PASS，0 must_fix）；证据裁判 `verdict-evidence-round2.json` = **PASS**（0 must_fix；首轮 FAIL 5 项 `verdict-evidence-round2-fail1.json`、次轮 FAIL 2 项 `verdict-evidence-round2-fail2.json` 已修并保留历史）；副本 `evidence/v3-M8-19/judge/verdict-*-round2.json`。
- [完成] **证据/文档**：`evidence/v3-M8-20/`（manifest 138 files / 13 criteria；README/scripts/ci/local/device/ipa/judge/delivery）；README/QUICKSTART/RELEASE/FAQ/docs README/ARCHITECTURE/images README/ios-v3 README 全切 r36/2.5.20；CHANGELOG 顶部 v2.5.20 条目；v3-M8-20/M8-19 plan、HANDOFF；KB-0034/0035/0012 更新（无新增卡；kb check 35 张）；README 本地链接检查 0 坏链。
- [完成] **交付**：docs/evidence 提交 `6d0679ac` 已 push `origin/main`（fast-forward `f0c4fb49 → 6d0679ac`）与 `fix/m811`；Release **`v2.5.20`**（id `501263904`，https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.20 ）唯一资产 `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa` 6,960,575 B / sha256 `7daea03b…`；About description 已更新；飞书群发送 r36（message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，`lark_fetch_verified=True`）；r32/r35 未发群/未 Release；Android/Windows 不发布；终态成功记录见 `evidence/v3-M8-20/delivery/`。

## 3 未完成 / 阻塞 / 半成品
- 无。全部台账项完成并验证。
- 终态收尾：本 HANDOFF/README/HANDOFF 回填属终态 docs-only 提交（在 `6d0679ac` 之上）；Release tag `v2.5.20` 指向 `6d0679ac`（文档提交之后不远；产品树= `6f58b89c`）。

## 4 当前分支 / worktree / 版本
- 分支：`fix/m811` / `main`（本地与 origin main 已对齐到 `6d0679ac` + 终态 docs-only 提交）；产品提交 `6f58b89c`（r36 由它构建）；测试-only `cab98faf`。
- 版本/构建：**2.5.20 (23)**；最终包 **r36** `evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`，6,960,575 B，sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`，main binary 23,070,256 B `a27e33a7…`；`ipa/audit-fast-ipa-36.json` 16/16；fast-ipa #36（run 52329205376）success；Release `v2.5.20` 只含此 IPA。
- 被取代：r35（2.5.19 (22)，1637fe5c，未发群/未 Release/未装真机）；r32（e9faaa70，R5 作废）；r33 diag（5f535d15，2.5.20/23 一次性 asCopy:false 验证、不合并/不发布；与最终 r36 版本号相同但二进制不同（6,958,794 B），已在 evidence README/manifest residuals 说明）。
- 手机状态：iPhone 15 / iOS 27.2.1（USB `00008120-0014286E36C2601E`），**已装 r36 = 2.5.20 (23)**；库 680 首 / 45 小时 31 分 / 25 GB 完好；search 词已清空（`r36-13-final-clean.png`）。

## 5 已验证据 / 判据
- 本地：`evidence/v3-M8-20/local/gates-6f58b89c.log` = 33 闸 + 33 场考试 66/66（600.4s）；`local/g36-gate.log` / `local/g36-exam.log` / `local/g36-after-testfix.log` PASS；`local/kb-check.log` 35 张。
- CI：verify-fast #68（52329191330，head 6f58b89c）= success：gates 66/66、logic 1823/0、adapters 39/0、A-1 通过；fast-ipa #36（52329205376）= success → r36；ui-targeted #64（52329198664，head 6f58b89c，DownloadsUITests）= 15 tests / 13 通过 + 2 failures（测试适配/键盘遮挡+AX 超时）；ui-targeted #67（52342436304，head cab98faf 测试-only，scope 2 方法）= success 2/0（合计 DownloadsUITests 15/15）；ui-targeted #63（52322098722，head 1637fe5c，FavoritesUITests）= 4/0；ui-targeted #62（52314798763，head 6f5a9552）= 2/0；verify-fast #64（e9faaa70）= success；#65 cancelled（runner 排队）、#66 cancelled（改增量）。
- 真机：`evidence/v3-M8-20/device/`（r36 安装日志、r36-00..13 截图、录屏 mp4 + contact.jpg）。M8-19 列表缩放真机截图在 `evidence/v3-M8-19/device/`（r32）。
- 双裁判：round1 FAIL（历史保留）；最终候选 round2 **双 PASS**：功能 PASS（0 MUST_FIX）/ 证据 PASS（0 MUST_FIX）；历史 fail1/fail2 保留。
- Release/发群：`evidence/v3-M8-20/delivery/github-release.json`（release id 501263904；assets 仅 1 IPA，6,960,575 B / sha256 `7daea03b…`）；`lark-send.json`（message_id `om_x100b7c1e0b11f8a0df5a63e214c37f6`，verified=True）；`lark-fetch-after-send.txt`。

## 5b 本轮 KB
- 开工查：KB-0034/0035/0012/0026/0031/0008。
- **KB 本轮：已更新既有卡 KB-0034（T60：搜索聚焦保留头部、旧 M8-7 #6 折叠口径 SUPERSEDED、根因=条件卸载整块头部导致布局跳变/图标消失、G36 R15/T60 锚点+2 红例+UI 用例）、KB-0035（T60 注记，旧“搜索聚焦折叠”标历史）、KB-0012（删未入库备份规模与“同秒”表述；外部测试文件清理口径统一为“已执行删除、输出未留档”）；无新增卡**。M8-19 产品轮更新 KB-0035/KB-0012。
- 交付/仓库展示/发布收尾阶段：KB 未新增（纯文档/发布整理，复用既有卡）。`kb.py check` 35 张通过。

## 6 允许改 / 未动文件 / 风险
- 允许改（已提交）：`DownloadsScreen.swift`、`DownloadHeader.swift`、`DownloadsUITests.swift`、`Version.xcconfig`、`tools/gates/g36_m8_10_contracts.py`+`_test.py`、`docs/**`、`README.md`、`CHANGELOG.md`、`ios-v3/README.md`、`evidence/v3-M8-19/**`、`evidence/v3-M8-20/**`、GitHub main、Release v2.5.20、仓库 About。
- 未动：收藏页、共享 `HeaderScrollCollapseState/Observer`、`DownloadHeaderScrollPolicy`、`ImportSheet`/`LocalLibraryModel`/`DocumentPickerLive`、播放/搜索/网络/音频引擎、旧线 `ios/`、`android/`、`desktop/`、用户 680 首库。
- 风险与未知（均已如实登记在 evidence README §8 / manifest residuals）：
  1. T60 搜索点击未逐帧时延量测；三态真机截图 + 录屏（387 帧）+ 功能裁判逐帧核对（头部区域像素差 0.00，不卸载不跳变）+ UI #64/#67 覆盖；建议后续若需量化再补帧间隔采集。
  2. 搜索聚焦保留头部是老板新口径（与收藏页一致）：键盘弹起后结果区更小，列表延伸到键盘下方；建议用户收键盘/上滑看结果（与收藏页一致）。
  3. r36 未重拍 M8-19 全部列表缩放截图（同一产品代码；仅收藏页 AX 与下载页搜索焦点后续改动）；歌手页/已导入歌单/最新单曲未拍真机；每页未逐帧量测；iOS 17 无 onScrollGeometryChange 保持展开。
  4. 导入 asCopy:true 大文件等待仍在（老板选 B）；asCopy:false 外部/内部都不回调（r33 diag 真机）；未改导入入口/选择器。
  5. UI 未全量：Downloads 增量验证（#64 13/15 + #67 2/2 = 15/15）、Favorites #63 4/0、Discover #62 2 方法 2/0；既有其他类复用历史。
  6. 外部测试文件清理输出 / `Download_backup` 删除前规模未留档（不引用未证数字）；库 680 首完好。
  7. 版本号与一次性 r33 diag 重叠（2.5.20/23）；Release/发群只发 r36（不同二进制，6,960,575 B），r33 diag 不合并/不发布。
  8. 旧 untracked 杂物（`.tmp*`、`--help/`、旧 archive/apk、旧 evidence 目录）未入库；不相关不动。

## 7 新会话第一件事（如后续继续）
1. 若继续做 M8 片 2（iPad 自适应）/ M9（真机矩阵/旧数据迁移/V1 验收）：先读 AGENTS.md / private-music-dev-loop，再列新需求评估门与计划。
2. 如需复核本轮：`evidence/v3-M8-20/README.md`、`manifest.json`（138 files / 13 criteria）、`judge/verdict-*-round2.json`、`delivery/*.json`；Release v2.5.20 与飞书群已交付。
3. 手机已装 r36、库完好；全能签 LAN `http://192.168.2.241:8080`（如再出包可 `qn_sign.py pipeline`）。

## 8 旧会话 goal 状态
- goal：无（本会话未创建 goal；旧会话已停，不自动续跑）。
