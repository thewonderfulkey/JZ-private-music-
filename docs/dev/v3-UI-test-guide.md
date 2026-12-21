# 正式包说明 · v3-UI 阶段 2 收尾（v2.5.2 / build 4）

> 版本：**v2.5.2 (build 4)** · 正式包（**无「UI 调参」入口**；`JZ_UI_TUNING` 已从构建中移除）。
> 变更：相对阶段 1 测试包（v2.5.1 build 3），这一包 = 阶段 2 的全部改动 + 阶段 1 遗留的全量 UI 回归收口 + 正式包隔离（调参开关移除/版本号）。
> 本包只动 UI/交互观感 + 为对齐观感新增的纯前端交互（点行自动开页、定位/Toast、Tab 保活、收藏滚动记忆、首页分页、双击歌词空白回封面等）；**底层搜索/取流/播放/下载/收藏逻辑不变；旧版 `ios/` 未动**。
> 证据：[`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`](../../evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md)（最终 run #102 四绿/工件/截图/首轮有条件 PASS 与第二轮复审 PASS/发群记录）；判据/计划：[`v3-UI-phase2-plan.md`](v3-UI-phase2-plan.md)；拍板清单：[`v3-UI-ALIGN-INVENTORY.md`](v3-UI-ALIGN-INVENTORY.md)。

---

## 1 这一包有什么

### 1.1 阶段 1（build 3 已有，延续）

- **浅色纸墨朱砂**（纸 `#FAF8F3`、浮纸 `#FFFDF8`、朱砂 `#B03A2E`、墨 `#2E2A24`；暗色深墨 + 珊瑚朱）、纸底黑耳机图标、LaunchScreen 纯纸底、三拍开屏约 1.58s（点一下跳过；Reduce Motion 静态 0.65s；开屏期间首页不可点）。
- 自定义底栏（58pt 纸底 + 胶囊选中 + 仅选中出字 + 下载角标 + 触觉）、迷你播放条（浮卡 56 / 4 键含上一首 / 2pt 进度）。
- 按压 0.95/0.78/最短 0.16s；行亮带（主文字色 18%，松手铺开再淡出）与点歌 0.30s 延迟；收藏心跳；弹层/面板过渡。
- 播放页封面态（深色沉浸、模糊背景 46/0.85、22 圆角封面、歌名 28 / 歌手 20、4 快捷、4pt 进度带、白 64 播放键、下滑收起、失败与解析中状态）；歌词态（居中、当前行 22/28/34 粗体逐字、其他行 17 + 55%、偏移 ±200/夹 ±2000、4s 自动回位）。
- 列表行补封面（52，圆角 8）+ 平台胶囊；下载行 48 封面；行高 72；各页大标题 34。
- 点击反馈/按压/触觉与 Reduce Motion 覆盖核心组件。

### 1.2 阶段 2 新增（本轮）

- **点行/播放全部自动开页**：点歌曲行或「播放全部」起播成功后**自动打开播放页**；「随机」只起播、留在列表看迷你条；识曲主结果/其它版本/历史点播也自动开（无例外）。系统 Intent / 深链不自动开。
- **P7**：双击歌词空白/加载空态/黑底回封面（封面双击进歌词、顶栏/快捷/meta 行回封面原有保留）。
- **发现页**：酷我热歌 / 网易热歌 / B 站榜首页改为 **3 行/页 + 圆点**（21/20 首 → 7 页；B 站末页 2 行）；点行队列仍是完整 21/20 首（不是当前页 3 首）；搜索胶囊右侧「四家一起找」；失败行橙三角；列表定位高亮/滑行/Toast。
- **搜索页**：胶囊搜索框、4 个范围胶囊、联想浮层（最多 8 条、高 ≤330）、搜索中 5 行骨架、结果态定位、到底文案「已经到底了 · 共 N 首」。**范围条是固定 HStack**（不滚动）：曾尝试外层横向滚动视图，因 `search.scope` 容器 id 被继承/盖住子胶囊 `search.scope.<raw>` 而回退，`search.scope` 容器 id 已移除（子胶囊标识才可查）；标准字号下 4 胶囊 + 定位同排可放下（`intent-search.png`）；**AX5 大字号横向溢出未验**。
- **收藏页**：大标题「我的收藏」+ 96 渐变头图「我喜欢的音乐」+ 首数；点行自动开播放页；定位当前曲（高亮 1.6s / 7 行预备跳 / 0.38s 滑行 / VoiceOver 播报）；**滚动位置记忆**（切走再切回仍在原处）。
- **下载页**：96 头图「我的下载」+ 曲数·时长·体积 + 歌手胶囊条；**6pt 文件状态点**（可用/进行中=朱砂，失败/待确认=橙，排队/取消/旁车不可读=次色，文件丢失=红）；整行可点（底部状态条与编辑态勾选圈不再是死区；「重新下载」优先）；0.30s 窗口内跨行连点只执行最后一次；**下载面板**：开始下载后 1.8s 自动收起（失败/待确认/选档保持打开）；过渡/圆角/纸底 + Reduce Motion；**把手可下拉关闭**（`sheet.download.handle`，视觉 36×4、热区 20pt、阈值 32pt 收 `DownloadPanelMetrics`；label「下拉关闭下载面板」+ hint；VoiceOver `accessibilityAction` 可关闭）；关闭方式 = **下拉把手 / 「关闭」/「取消」/ 遮罩 / 完成态 1.8s 自动收起**（`7dfb7caf`，替换旧「拖动条仅作形态提示」；run #102 已验证通过）；编辑页 72 封面预览 + 对齐图例 + 「记录/文件」两行对照；批量写回结果卡片；存储自检「清理」危险色。
- **识曲页**：四拍触觉、结果卡 spring 0.42/0.86 入场、舞台图标 replace、结果卡 64 封面 + 32pt 朱砂播放圆键；「最近识过」用统一行（52 封面/亮带/0.30s）；「其他版本」行 44 封面/行高 72；空态「第一次用？」提示；无匹配/无权限/失败文字按钮 44pt；右上「听 N 秒」44pt。
- **助眠页**：预设卡 148×78（激活朱砂底、保存卡虚线）、8 分类胶囊、瓦片高 74 + 满高左 52 色块 + 自绘 11pt 迷你滑杆、底栏混音条 46 朱砂圆播放 + 40 重置圆、音量 sheet 220、顶部错误胶囊、分类切换 0.26；触觉 11 处、按压统一。
- **设置 / 关于 / 诊断**：说明文字放回分组卡片、大标题/分组标题 header trait、等宽数字、关于页卡片化、播放诊断页内 34 大标题 + 等宽数字、清空/确认危险红与系统 `.alert`、清空/恢复/保存位置/导出等 44pt 命中。
- **弹层**：队列/更多/音源 sheet = `medium/large` + 拖动条 + 纸底（更多保留 v3 自绘半屏菜单，保留全部入口与标识）；遮罩统一 0.45；下载面板仍是底部浮层（过渡/圆角/纸底，不改系统 sheet；**把手可下拉关闭**，见上）。
- **Tab 保活（U21）**：已访问的 Tab 保留滚动位置/输入/导航栈；首次进入淡入 0.22s、已访问切换交叉淡变 0.26s（Reduce Motion 直切）；切回已访问 Tab 时补做页面重入同步（发现重读/下载文件对账/识曲历史/设置计数）。**C4/R5 重入修复（`7dfb7caf`）**：保活后已 push 的详情页（发现栈里的「最近播放」）切 Tab 返回不重读的回归已修——`Shell/TabReentrySignal.swift` 的 `\.tabReentryTick` 环境信号 + `RootShellView` 已访问 Tab 重入自增并下发 + `RecentPlaysScreen.onChange(of: tabReentryTick)` 重读 `store.recentPlays()`；新用例 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry`（最近页→设置清空最近播放→切回发现：仍在最近页、旧行消失、空态、0 首→返回首页 section 消失）。**已落码 + 新用例；run #102 已验证通过（51.1s passed）**。
- **无障碍 / Reduce Motion**：关键控件 44pt 命中区、VoiceOver 标签/hint/value、Tab 选中 trait + 完整「我的收藏」标签、封面 VoiceOver「看歌词」动作、分区标题 header trait；本轮新增动效全部有 Reduce Motion 降级（搜索联想/识曲倒计时环/助眠分类/下载面板/更多/音源/首访淡入等）。
- **正式包**：无 UI 调参入口/面板/保存/导出；`TuningStore` 运行时不读写 `ui-tuning.json`；版本 **2.5.2 (4)**。

### 1.3 这一包不包含 / 未做 / 未验 / 覆盖缺口 / 已知限制（如实登记）

- **功能型（不纳入本轮）**：我的歌单/导入歌单（N01）、疑似重复（N02）、无源置灰/已隐藏（N03）、iPad（N08/M8-S2）、旧设计稿已作废项（N04–N07）。
- **仍没做的视觉/交互细节**：
  - **U42 进度条 0.34 缓冲段未做（R4）**：`ProgressPane` 只有轨/已播/12pt 圆点；Player 层无缓冲真值，按「不造第二源」不画；若要做须先让 `PlayerModel`/`PlaybackEngine` 暴露既有缓冲真值。
  - U26 榜单 96 品牌标、U28 其余空/骨架视觉、U57 工具栏/多选条/未对齐明细视觉、U59「恢复自动/来源/待确认/原文件名/绿蓝图例」（缺 Model/令牌，不造第二套）、U68 编辑/自检/导入/批量写回 detent 统一、U19 其余 Toast 来源（旧版「收藏 2.4s」是重复收藏/合并提示，v3 不做重复合并；旧版「发现 flash 1.4s」是 B 站解析失败回调，v3 播放失败由播放页失败态承担）。
  - 其余：U23 侧栏圆角 20/阴影/纸浮、U13 全仓约 78 处 `.plain` 未全换、U14 `ScrollTouchPolicy`、U15 刷新触觉、U16 歌单 pageSwap、U34 下载列表定位、U37 流式胶囊、U33 徽章（数据缺）、U58 其余、U44 换歌旧图淡入/无图渐变、U69 空/骨架/重试逐项统一、U70 其余删除入口未统一。**完整清单以 FR-TRACE「诚实缺口」+ S2 索引 §3 为准。**
- **测试覆盖缺口（R8/R9，未补）**：mini 上一首/下一首点击与解析中 spinner；收藏导出 JSON；歌词 4s 自动回位/逐字/偏移夹取直接断言；播放页下滑收起；badge UI（FR-APP-007 无专门用例）；开屏自然退场/Reduce Motion/回前台；`Favorites` 重启后滚动恢复；About 实际版本显示值（`SettingsUITests` 只守格式，值由 CI ipa 守）；卡内自绘滑杆 AX adjust/VoiceOver（`SleepUITests` 107/831-833 不再 `adjust`）；调参入口（正式包无入口，仅依赖入口不存在，无显式 `player.tuning` 断言）。
- **截图覆盖缺口（R10）**：最终 run #102（与首轮 run #98 同为 67 png）的模拟器截图**未覆盖**设置主页、编辑页、批量写回、存储自检、播放诊断、音源详情、下载面板；**不要用「67 张」暗示全屏覆盖**；这些屏的 run 截图待后续补。
- **已知限制 / 非阻断残留（第二轮复审 §8.6；下一包补，不影响本轮 PASS 与交付）**：
  - **U21 同型边缘**：`\.tabReentryTick` 目前只接「最近播放」；推入的**播放诊断页**（`PlaybackDiagnosticsScreen` `.task` 只跑一次；`syncTabOnReentry(.settings)` 只刷 `settingsModel`，不刷 `diagnosticsModel`）与**搜索历史**（`SearchScreen` 只在 `.task(id:)` 读历史；设置清空搜索历史后返回保活搜索页，历史胶囊可能旧）在切 Tab 返回后**仍可能不重读**；两者只读/边缘页、不改数据；下一包统一接 `.onChange(of: tabReentryTick)`。
  - **R14 剩余**：`check_ipa_identity` 仍人工（本包已人工核：与 releases/r98/r94 不同）；`ipa` job 仍 `needs: logic`；后续包把 identity 纳入 ipa/出包脚本。
  - **证据/计数**：`simulator-r98/r102/logs` 已 `-f` 补入库（各 67 png + 7 log = 74/74）；`SplashUITests` 实际 **3 条**；`device_system_evidence.py:223` 标题仍 2.5.0 (1)（功能钉值已同步 `2.5.2`/`4`，M8 重跑前可校正）。
- **真机未验**：触觉/亮带手感、开屏 0–2s 逐帧录屏、AX5 大字/VoiceOver 真机走查、新旧并排截图/录屏、M8-S1 人工段（Widget/快捷指令/车载/通知/导出诊断/深链/关于页）。
- **真机走查重点（R12）**：① 音量 sheet 220 在小屏/AX5 下是否压到开关层（默认 402×874 正常；异常先按 `SleepMetrics.swift` 改回 300 一处）；② 搜索范围条固定 HStack 在 AX5 下横向溢出；③ 真实封面进入播放页的模糊/阴影/换歌淡入（演示队列封面 nil，`player-cover.png` 为占位）；④ 隐藏 Tab 的 VoiceOver（XCUITest 只验不可点）；⑤ 最近播放页切 Tab 重入已修（`7dfb7caf`；run #102 51.1s passed；真机复核：最近页→切 Tab 播新歌/清空→切回）；⑥ 下载面板把手下拉关闭手感；⑦ M8-S1 人工段未重跑；⑧ `device_system_evidence.py` 功能钉值已同步 `2.5.2`/`4`（见 §3）。

---

## 2 安装

- **本包（最终包）**：`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（CI run **#102** https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50697816641 ；commit `881bdb21`；**5,932,234 bytes**；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；artifact 5,876,273 B）。上一版测试包 v2.5.1 build 3 与首轮候选 run #98（`9b820ede`，5,924,455 B）均作废，请装本包。
- 用全能签签名并安装（与之前一致：把 IPA 发给全能签 / 上传到全能签网页 → 导入资源 → 签名 → 安装）。装过旧包的直接覆盖安装（同一签名；数据保留）。
- 已核（对最终 IPA 包内文件，**CI 内** `tools/dev/audit_ipa_v3.py` 16/16 + `evidence/v3-UI-S2/ipa-audit-r102.json` 全 ✅）：版本 `2.5.2 (4)`（== `Version.xcconfig`）；Widget 已嵌入且版本/构建号一致（2.5.2(4)）；bundle id `com.jz.musichelper` / `com.jz.musichelper.widgets`；URL scheme `jzmusic`；后台音频；方向；无 App Group/entitlements/CarPlay；**主二进制 `1a60bbb59f9bca2d` 19,413,656 B**（= 与 r99/r101 相同〔r100–r102 只改测试〕；与 r98 `01c6e93a…` 19,372,496 B、r94 `e5134b02…` 19,150,976 B 不同）；**无调参入口**（`TuningUITests` 正式分支：无 `player.tuning` / 面板 / 保存 / 导出）。注：`ui-tuning.json` 字面量仍在二进制里（`UITuningFilePersistence` 保留编译；R7 口径允许——正式态 `loadIfNeeded/saveNow/scheduleSave` 全被 `#if JZ_UI_TUNING` 编译排除，无 I/O 副作用；不以「字符串不存在」验收）。
- **交付 / 发送记录**：独立裁判**第二轮复审 PASS**（`evidence/v3-UI-S2/judge-stage2.md` §8，2026-12-21；最终被验 `881bdb21` / run #102 / r102 IPA；C1–C5 全部闭合；最终包可交付、可发 IPA 群）。本包于 **2026-12-21 10:10:36** 发 IPA 发布群：`file message om_x100b7dbce4d6bca4c14d2948805ff3f`；`name=JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`；md5 `192C1C36C979D89FB20D0F79C51CABD3`（5,932,234 B；sha256 `e5c0bbff…`）；群 `oc_7415e1f3f566578d75b858996e5b39e8`（音乐软件开发 = IPA 发布群）；`lark_fetch` 复核群消息 `[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f`；**已交付**。

---

## 3 本轮已验 / 未验（老板不需要实机验证）

- **最终 CI（run #102）**：**四 job 全绿**——最终被验 commit `881bdb21`（`v3/m5-library`；run id 50697816641；2026-12-21）：gates ✅（28 闸 + 28 考 + pbxproj + 旧线冻结 + 篡改自检；日志含「✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）」、无 bad revision）/ logic ✅（JZCoreKit 1536 条 / 0 失败，基线 1536）/ ipa ✅（**CI 内 audit 16/16**，`build/ipa-audit.json` 入 artifact）/ simulator ✅ **136 条 UI / 0 failed / 0 skipped**（5389.0s；新用例 `testRecentPageRefreshesAfterTabReentry` 51.1s passed、`testDownloadPanelDragHandleDismisses` 20.4s passed；TuningUITests 正式分支 passed；无 skip）。simulator 工件 `v3-simulator-evidence` 15,414,651 B（sha256 `4cb7e6c26e08b3efd2a388884a0be1ecbd98727fa67626d5ae291a38efeb5fce`；74 条目 = 67 png + 7 log）已解压 `evidence/v3-UI-S2/simulator-r102/`；全量日志 `evidence/v3-UI-S2/ci/run102-simulator-uitest.log`；`simulator-r98/r102/logs` 已 `-f` 补入库（各 67 png + 7 log = 74/74）；无 tuning 截图（正式包无调参入口）。**截图覆盖有限（R10）**：见 §1.3。逐项证据/日志/截图/工件见 S2 证据索引 §1.1「run102」。**首轮 run98（`9b820ede`，134/0/0）证据保留**：`simulator-r98/` + `ci/run98-simulator-uitest.log` + run98 IPA。`SplashUITests` 实际 3 条（开屏三用例全过）。
- **红项收口链（验证轨迹）**：run98（`9b820ede`）134/0/0（首轮裁判有条件 PASS）→ run99（`7dfb7caf`）136/2（B 站 viewAll 测试辅助竞态）→ `6aeb414c`（`scrollFromTopToHittable`）→ run100 logic 1536/1（heartbeat 恢复用例 consume 竞态）→ `8c115cce`（等首轮 lookahead 排满 + 补位排好再恢复；WSL 20/20 + 1536/0）→ run101（`8c115cce`）136/1（`scrollToHomeElement` 整屏甩动瞬态，netease 子行）→ `881bdb21`（`scrollToHomeElement` 全改小步扫描 + 回顶兜底）→ **run102 136/0/0**。均为测试辅助/同步问题；**产品代码自 run99（`7dfb7caf`）起未变**（r102 主二进制与 r99/r101 相同、与 r98/r94 不同）。
- **CI 加固（`7dfb7caf`；裁判 C1/C2/R14；run #102 已验证通过）**：旧线冻结假绿修复——新增 `tools/dev/check_ios_frozen.sh`（`frozen-baseline.txt` 首行非注释取 BASE、`git rev-parse` 校验 commit、`git diff` 不再 `|| true`）与 `tools/dev/check_ios_frozen_selftest.sh`（轻量临时提交篡改 `ios/` 必红；干净树必绿；须列出被篡改文件），`verify.sh` 与 gates job 接入；UI 步骤加 `Test Case '.*' skipped` 红闸 + 通用 `Executed [0-9]+ tests?, with 0 failures`；`ipa` job 加 `audit_ipa_v3.py`（CI 内 16/16，`build/ipa-audit.json` 入 artifact）；`min_tests=1536`（run #102 logic 1536/0）；simulator timeout 140→160。**run #102 已验证通过（gates/logic/ipa/simulator 证据）。R14 部分闭合**：audit/0-skip 已入 CI；`check_ipa_identity` 仍人工、`ipa` job 仍 `needs: logic`（非阻断，后续包）。
- **条件收口（`7dfb7caf`；run #102 已验证通过）**：C4/U21 最近播放重入修复 + 新用例 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry`（51.1s passed）；R11 下载面板把手可下拉关闭 + 新用例 `DownloadsUITests.testDownloadPanelDragHandleDismisses`（20.4s passed）；均已随最终包交付。**U21 同型边缘**（仅接「最近播放」；播放诊断页/搜索历史切 Tab 返回后仍可能不重读）为已知限制、下一包补（见 §1.3）。
- **本机**：`python tools/gates/run_all.py` 28 闸 + 28 考全绿；旧线冻结闸 + 自检已接入 `verify.sh`；`test_baseline.txt` `min_tests=1536`；`device_system_evidence.py` 功能钉值已同步；改动 Swift 文件语法树解析 0 ERROR。
- **独立裁判（最终）**：首轮对 run #98 为**有条件 PASS**（`evidence/v3-UI-S2/judge-stage2.md` §0–§6，2026-12-21，保留作审计轨迹）；**第二轮复审 PASS（§8，2026-12-21；最终被验 `881bdb21` / run #102 / r102 IPA；C1–C5 全部闭合；未发现越界/第二套真值/虚报/阻断漏项；最终包可交付、可发 IPA 群）**；C3 文档更正完成；C5 提交树已核（`HEAD=origin=4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 为空；§8/发送记录随本轮 `[skip ci]` 收尾提交入库）。**已交付**（发送记录见 §2）。**非阻断残留**：U21 同型边缘（§1.3）、R14 `check_ipa_identity` 仍人工、`SplashUITests` 3 条、`simulator-r98/r102/logs` 已 `-f` 补入库。
- **未验**（如实保留，不写成已验）：见 §1.3 的「真机未验」「测试覆盖缺口」「截图覆盖缺口」「真机走查重点（R12）」。M8-S1 人工段并入本包后整批重跑，本轮无 USB 真机故未做；M5 场景 `2.5.2`、M8 场景 `2.5.2 (4)`；`device_system_evidence.py` 的功能钉值已同步 `2.5.2`/`4`（`7dfb7caf`；L223 的 `2.5.0 (1)` 是 `UNVERIFIED_TITLES` 清单标题，保留）。

---

## 4 相关文档

- 阶段 1：`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`、`judge-stage1.md`
- 阶段 2：`docs/dev/v3-UI-phase2-plan.md`、`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`、`judge-stage2.md`（首轮 §0–§6；第二轮复审 §8 PASS）
- 拍板清单：`docs/dev/v3-UI-ALIGN-INVENTORY.md`；需求追溯：`docs/requirements/FR-TRACE.md`「UI 对齐片」；需求文档：`docs/requirements/2026-12-12-iOS重写-需求文档.md`
