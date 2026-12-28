# 证据对账裁判请求（最终候选 v2.5.20 / build 23 / r36）

> 你是**证据对账裁判**（只读、不改产品代码/证据；只写你的判决文件）。
> 规范见 `tools/dev/judge-v3.md`（证据对账部分）。**不许凭声明下结论**，只信 `manifest.json`、实际文件、CI 日志/run JSON、IPA 字节与哈希。
> 前一轮（M8-19 r32/r35 候选）判决为 FAIL，已保留为 `evidence/v3-M8-19/judge/verdict-*-round1.json`；本轮是**修正后的最终候选**（round2）。

## 候选与提交链

- 最终版本：**2.5.20 (23)**；最终 IPA：`evidence/v3-M8-20/ipa/JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`（r36）。
- 产品提交链（都在 `fix/m811` 上，最终产品提交 `6f58b89c` 已 push；当前分支 HEAD `cab98faf` 为测试-only，仅改 DownloadsUITests 的 2 条用例）：
  - `e9faaa70`：M8-19 T54 头部滚动收缩共享化移植（发现榜单/详情/收藏页）+ T55 导入验证（asCopy:false 失败，保持现状 B，未改产品）。
  - `1637fe5c`：功能裁判 R5 修复——收藏页紧凑态保留唯一 `screen.favorites`。
  - `6f58b89c`：M8-20 T60——下载页搜索聚焦不再隐藏头图/图标/操作行（删除 `if !focus.wrappedValue` 条件），对齐收藏页；G36 R15/T60 锚点 + 2 条红例 + `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`；版本 2.5.19(22)→2.5.20(23)。
  - 测试-only 提交：`734a7128`、`6f5a9552`（UI 用例等待/阈值/方法级 runner）、`cab98faf`（T60 后 UI 用例改坐标点搜索 + 收键盘后断言过滤行；产品代码未改，r36 IPA 仍由 6f58b89c 构建）。
- 需求：`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（M8-20 R1–R4）、`docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`（M8-19 R1–R7）。
- 证据包：`evidence/v3-M8-20/`（本轮最终 manifest `manifest.json`、README）；`evidence/v3-M8-19/`（M8-19 历史证据、round1 判决与 round1 must_fix 修正）。

## 你要逐项核对（任何无证据支撑的声称 → `must_fix`，`verdict=FAIL`）

1. **manifest 指纹**：`evidence/v3-M8-20/manifest.json` 的 `files[]` 每条 `sha256/bytes` 与实际文件一致（`ipa/*.ipa` 与 manifest 本身按约定不在 files 内）；`criteria` 全部 `ok=true`；`judge_evidence` / `judge_functional` 在你写判决前可以是 null（收尾时重建 manifest 会填入）；`residuals` 如实登记未验项与 CI 历史。
2. **CI（全部核对 run JSON + 日志原文）**：
   - verify-fast **#68**（run `52329191330`，head `6f58b89c`）**success**：gates/logic/adapters 三 job 全 success；日志含 `Executed 1823 tests, with 0 failures`、`全绿：33 道闸 + 33 场考试，共 66 项`、`执行 39 条适配器测试`、`A-1 演练通过`。
   - ui-targeted **#64**（run `52329198664`，head `6f58b89c`，scope `DownloadsUITests`）**failure**：15 tests / 2 failures（旧搜索过滤用例在头部保留+键盘弹出后等结果行被挤出可视区；新用例初始加载中 `search.tap()` 触发模拟器 AX `kAXScrollToVisible` 超时）→ 测试-only `cab98faf` 适配（坐标点搜索+收键盘后断言，产品未改）；日志 `evidence/v3-M8-20/ci/logs-52329198664/`。
   - ui-targeted **#65**（run `52339393696`，head `cab98faf`）= **cancelled**（macOS runner 排队 15 分钟未获取，非代码/测试失败；`ci/ui-targeted-65-*`、`logs-52339393696/`）。
   - ui-targeted **#66**（run `52342298929`，head `cab98faf`，全类重跑）= **cancelled**（启动后我方取消，改为只重跑受影响 2 方法增量；`ci/ui-targeted-66-*`、`logs-52342298929/`）。
   - ui-targeted **#67**（run `52342436304`，head `cab98faf` test-only，scope = `DownloadsUITests/testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent` + `DownloadsUITests/testSearchKeepsHeaderBannerAndActionBarLikeFavorites`）**success**：`Executed 2 tests, with 0 failures` + `** TEST SUCCEEDED **`，含上述两个方法名；日志 `evidence/v3-M8-20/ci/logs-52342436304/`。与 #64 的 13 条通过合计 = DownloadsUITests 15/15 在当前产品（6f58b89c）上通过（2 条失败用例正是测试-only cab98faf 修改的 2 条）。
   - ui-targeted **#63**（run `52322098722`，head `1637fe5c`，scope `FavoritesUITests`）**success**：`Executed 4 tests, with 0 failures` + `TEST SUCCEEDED`，含 `testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`；`evidence/v3-M8-19/ci/ui-targeted-63-*` 与 `ci/logs-52322098722/`。
   - fast-ipa **#36**（run `52329205376`，head `6f58b89c`）**success**；`evidence/v3-M8-20/ci/fast-ipa-36-*`、`logs-52329205376/`。
   - 历史/替代（核对未写成绿）：verify-fast #67（head `1637fe5c`）在交接时 logic 排队，后被新提交的 #68 取代；#66/#65 logic 因 macOS runner 未获取 cancelled（gates/adapters success，非代码）；#64（head e9faaa70）success（1823/0、66/66、39/0）；fast-ipa #35 = r35 候选、#32 = r32 候选（均未发布，被 r36 取代）；ui-targeted #62（2 方法 2/0，head 6f5a9552）、#61（15/2）、#60（32/1）为测试修复历史；fast-ipa #31/ui #59 编译失败已由 e9faaa70 修。
3. **IPA**：`evidence/v3-M8-20/ipa/audit-fast-ipa-36.json` **16/16** ok、版本 `2.5.20 / 23`；IPA 实际 **6,960,575 B** / sha256 `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df`；主二进制 **23,070,256 B** / `a27e33a782304158408fb982087ae44ae67e69f507611db180481bc753ae88e2`。自行用 zipfile 重新读取核对。
4. **真机（r36）**：`evidence/v3-M8-20/device/install-r36-sign.log` 含 `Installation succeed`（2026-12-28 23:54:28）+ `launched com.jz.musichelper`（qn_sign pipeline 签名安装）；截图可解码且内容与声明一致：
   - `r36-01-downloads-expanded.png`（展开：标题/头图卡/按钮行/搜索框）
   - `r36-02-search-focused-expanded.png`（键盘弹出且大标题/头图卡含向下箭头图标/播放全部/随机/定位仍在）
   - `r36-03-search-typed-a.png`（输入关键词后头部仍在）、`r36-04b-after-outside-tap.png`（列表按 "a" 过滤，头部仍在）
   - `r36-05-mid-scroll.png`（收缩中间态）、`r36-06-search-focused-mid.png`（中间态点搜索：头部保持、键盘出现）
   - `r36-07-compact.png`（紧凑摘要条）、`r36-08-search-focused-compact.png`（紧凑态点搜索：紧凑头/图标/按钮仍在）
   - `r36-09-restored-top.png`（回顶展开恢复）、`r36-10-favorites-expanded.png`、`r36-11-favorites-search-focused.png`（收藏页对照：搜索时头部保留）
   - `r36-t60-downloads-search.mp4`（约 387 帧）与 `r36-t60-downloads-search-contact.jpg` 联系表：搜索聚焦前后头部不消失（不是用旧截图充数；截图时间 23:54–23:59，均在安装后）。
   - `r36-13-final-clean.png`（重启后清空搜索词的干净下载页）。
   - r35（2.5.19 (22)）从未安装真机；r32（e9faaa70）曾安装并拍过 M8-19 的列表头部收缩截图（`evidence/v3-M8-19/device/`），r36 与 r32 的差异仅：收藏页紧凑 AX（1637fe5c）+ 下载页搜索焦点不再隐藏头部（6f58b89c）。
5. **M8-19 round1 must_fix 是否全部关闭**：
   - README 旧稿（`evidence/v3-M8-19/README.md`）已更新到最终事实并新增 §7（R5 修复/round1/候选切换）；核对无「待回填/等待老板 A/B」等旧句。
   - 无证数字/声称（690 文件/25.50 GiB/残留 0/“同秒”）已删除或改为证据支持表述：核对需求 `docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md` §6、`CHANGELOG.md` v2.5.19 条目、`docs/knowledge/paths/KB-0012-*.md`、`evidence/v3-M8-19/README.md`。
   - KB 口径统一：产品实现轮（T54/T55）已更新既有卡 KB-0035/KB-0012（无新增卡）；M8-20 产品轮又更新既有卡 KB-0034/KB-0035/KB-0012（T60，无新增卡）；交付/发布收尾阶段未新增（纯文档释放整理，复用既有卡）；`python tools/dev/kb.py check` = 35 张通过。
   - `docs/dev/v3-M8-19-plan.md` T54 状态/红例数（15 条 R15/T54）对齐；T54c/T54d 完成（真机+CI）。
6. **文档一致性**：`README.md`、`docs/QUICKSTART.md`、`docs/RELEASE.md`、`docs/FAQ.md`、`docs/README.md`、`docs/ARCHITECTURE.md`、`docs/images/v3/README.md`、`ios-v3/README.md`、`CHANGELOG.md` 顶部 v2.5.20 条目、`docs/dev/v3-M8-19-plan.md` §6、`docs/dev/v3-M8-20-plan.md`、`docs/dev/HANDOFF.md`、`evidence/v3-M8-19/README.md`、`evidence/v3-M8-20/README.md` 与证据一致：版本 2.5.20 (23)、IPA 名/大小/SHA、产品提交 6f58b89c、verify #68、UI #64/#63、fast-ipa #36、audit 16/16、UI 66 条（13 类）、Core 1,823、闸 66/66、KB 35 张、KB 判定；未把 iPad/M9 写成已支持；Android/Windows 不发布。**GitHub Release v2.5.20 与飞书发群在裁判 PASS 之后执行**（READM/notes 的链接属计划交付；裁判时 delivery 记录未生成，不因此单独判 FAIL，但要在 checked/notes 说明；最终 manifest 收尾会加 delivery 记录）。
7. **仓库展示**：README 的「最新发布」「实机界面」「架构」「质量」数字与链接一致；`docs/images/v3/*` 存在且可解码；本地链接存在（如发现断链 → must_fix）。
8. **KB / 知识库**：KB-0034 追加 T60 口径（搜索聚焦保留头部、G36 锚点/红例/UI）；KB-0035 追加 T60 注记；KB-0012 删无证数字与“同秒”；`evidence/v3-M8-20/local/kb-check.log` 35 张通过。
9. **未验项/风险**：`manifest.residuals` 与 README/plan 是否如实登记（搜索点击未做逐帧时延量测、仅 UI 断言 + 真机截图/录屏；歌手页/已导入歌单/最新单曲未拍真机；每页未逐帧量测；iOS 17 保持展开；asCopy:true 大文件等待仍在；Favorites 未在 6f58b89c 重跑 UI 但 FavoritesScreen 自 1637fe5c 未改；Discover 未在 6f58b89c 重跑但相关产品代码未改；verify #67 被 #68 取代）。不得把未验写成已验。

## 输出

只写 `evidence/v3-M8-20/judge/verdict-evidence-round2.json`（UTF-8 JSON）：

```json
{"role":"evidence-reconciliation","round":"v3-M8-19+M8-20-final","verdict":"PASS|FAIL","must_fix":["..."],"checked":["..."],"notes":["..."]}
```

并在最终回答里原样给出该 JSON。不要修改其它文件。
