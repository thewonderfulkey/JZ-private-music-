# 功能裁判请求（v3-M8-18 / T52 + T53，最终包 r30）

你是**功能裁判**（站在老板的角度找反例；只读，不改产品/证据，只写你的判决文件）。

## 老板原话与目标（2026-12-28 17:19，对群里 17:17 的 91s 录屏 `om_x100b7c16ddab14a0c4266149d324d54`、r28 = 2.5.17 (20) 的反馈）
1. 「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」
2. 「其次，针对导入本地音乐的功能，确实可以导入了，但是及时当文件量一多，及时反馈就差了一些，会让用户以为又失败了，卡住了，是否可以先及时反馈，优化一下用户体验」

已确认口径（ask_user_question，2026-12-28 17:35，两问均选 A）：
- 滚动：拉长收缩行程 + 缓动 + 每帧只重算头部（不改跟手收缩方向）；
- 导入：保留系统选择器单入口，补即时反馈 + 修恢复（不加 App 内导入快捷入口；不改选择器参数/看门狗）。

## 你要核对（逐条判据找反例）
读：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`（R1–R7）、`evidence/v3-M8-18/README.md`、`docs/dev/v3-M8-18-plan.md`、产品提交 `d597d183`（`git show d597d183`；重点 `DownloadHeaderScrollPolicy.swift`、`DownloadsScreen.swift`、`ImportSheet.swift`、`LocalLibraryModel.swift`、`LocalImportCopy.swift`、`LocalImportModels.swift`、Core 测试、`tools/gates/g36*`、`tools/dev/test_baseline.txt`）、KB-0035 / KB-0034 / KB-0012 / KB-0026。

看真机证据（本地）：`evidence/v3-M8-18/device/`：
- 滚动：`scroll-r28-before/`（r28 基线）与 `scroll-r30-after/`（r30 后）的 `analysis.json`/`summary.json`/`measurements.json`/`selected/` 关键帧/`.rtp`/`.hevc`/meta；`scroll-before-after.json`；`scroll_capture.py` + `analyze_scroll.py`（量法：screen stream ~54fps + HID 拖拽 60 步/1.6s；头图宽度 HSV 连通域；整屏帧差分）。
- 导入：`import-wait/`（`00-before.png`、`01-menu.png`、`02-import-sheet.png`、`03-after-picker.png`、`04-cancelled-notice.png`、`05-picker-again.png`、`06/07/08` 目录、`09-selected-6.png`、`selected/frame-0060/0080.png`）；`import-run/`（`10-result.png`、`11-back-downloads.png`、`selected/frame-0080/0086/0091/0120/0123.png`）；`import-log-verification.txt`；`baseline-container.json` vs `after-container.json`；`install-r30-sign.log`。
- CI：`ci/logs-52271822954/0_ui-targeted（受影响子集）.txt`（ui-targeted #58，14/0/TEST SUCCEEDED）；`ci/logs-52274448876/`（verify-fast #61 gates/logic/adapters success）；`ci/logs-52274458670/`（fast-ipa #30）；历史失败 `ci/verify-fast-60-*`（logic cancelled）、`ci/fast-ipa-29-*`（cancelled）。

逐条判断 R1–R7 是否被证据支撑、有没有反例：
1. **R1/R2 滚动**：是否与老板「不丝滑、方向对、是不是没补帧」对上——r28 基线到底是“缺帧”还是“每帧重算导致掉帧”？240pt 行程 + ease-out 的实现是否与需求一致？真机同法对照（17.4Hz→40.4Hz、头图宽度 14→42 次变化、档位数）是否足以证明改进、有没有反例（如某帧长得像没变、回顶不恢复、中间态文字叠影是否可接受/是否新问题）？`@Observable DownloadHeaderScrollState` + `DownloadHeaderContainer` 是否真的只让头部子视图重算（`DownloadsScreen` body 不读 collapse）？有没有残留 `@State headerCollapse`/阈值/withAnimation/定时器？
2. **R3 回归**：CI ui-targeted #58 的 14 条与真机 `r30-scroll-00-before.png`、`r30-scroll-99-after.png`、`11-back-downloads.png` 是否证明布局/胶囊行/搜索框/AX 唯一性/编辑/左滑/搜索/点行起播不回归？
3. **R4/R5 导入等待/取消**：r30 真机截图与 import.log（10:39:50 presented → 10:40:40 cancelled/outcome cancelled → 10:40:53 presented → 10:43:52 callback 6）是否证明：点选择文件立刻等待态并禁按钮、选择器退场后回调未到仍等待、取消后明确「已取消选择，未导入任何文件」、再点能再弹？5s 看门狗失败路径未真机验是否被诚实登记（residual）而非写成 PASS？是否只是“延迟报错/只改文案”的症状掩盖？
4. **R6 连续进度**：`frame-0086`（取回 0/6）→`frame-0091`（取回 2/6）→`frame-0120`（导入 3/6，进度条是否约 75% 而不是 50%）→`frame-0123`（跳过重复 6 首）是否成立？`ImportProgress.totalFraction` 公式/首帧 `.acquiring` 是否正确？结果/失败/取消分组是否沿用既有？
5. **R7 不回归/数据**：baseline vs after 容器计数、`Downloads.json` records、import.log 行数；`DocumentPickerLive`/`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`DownloadModel`/`DownloadRow`/`SongRow`/收藏页/旧线 `ios/` 是否真的未动（读 diff）；是否新增了 App 内导入入口或第二套引擎/第二套进度真源？
6. 判据是否只来自老板原话/用户可观察结果，而不是产出方自写实现判据？有没有把已知产品缺陷（系统 asCopy 690 首等待、5s 看门狗失败路径、取消后重开偶发不弹、iOS 17、HID 限速、未跑全量 UI、新歌入库未验）写成已修或漏登记？这些作为 residual 仍判 PASS 是否成立（若你认为必须真机补验，写 `must_fix` 并说明理由）？

如认为存在必须修的问题写 `must_fix`；仅记录性说明写 `notes`。

## 输出
写到 `evidence/v3-M8-18/judge/verdict-functional.json`（UTF-8 JSON）：
```json
{"role":"functional","round":"v3-M8-18","verdict":"PASS|FAIL","must_fix":["..."],"criteria":{"R1":"PASS|FAIL|未验","R2":"...","R3":"...","R4":"...","R5":"...","R6":"...","R7":"..."},"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。
