# v3-M8-14 独立裁判（第 1 轮）报告

- 判决：**FAIL**
- 时间：2026-12-27T05:59:01+08:00
- 裁判：independent-subagent（只读）

## 范围与方法

- 仓库 `D:\Projects\Private_music`，分支 `fix/m811`；HEAD `93c1c923`（docs/evidence 首轮提交，已推 `origin/fix/m811`）；最终产品提交 `52782929`（r22，2.5.11 (14)）。
- 全程只读：读取需求、计划、HANDOFF、代码、测试、G36/G37、KB、CI/真机/本地证据；运行 `git show/diff/log/rev-parse`、只读 Python 校验（manifest 指纹、IPA/主二进制 sha256、日志数字、fixture 字节）；运行 `python tools/dev/kb.py check`。未修改/创建/删除任何文件，未重建 manifest，未联网、未启动 App/模拟器/真机。
- 独立复核的关键事实：`git diff 1e533cbd..52782929 -- ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 仅 `Time.swift` 与 `DocumentPickerLive.swift`；`git diff 52782929..HEAD -- 同一路径集合` 为空；`origin/fix/m811 == HEAD`。

## 逐项检查

### T34 显示更多 10 秒恢复窗口 — 通过

- 代码检查：`Time.swift` `artistMoreRequest=10s`、`artistMoreAttempt=3s`；`RetryPolicies.swift` `artistMoreRetries=2`、`backoff=300ms`，`isRetryable` 明确排除 403/429/cancelled；`ArtistDetailModel.swift` 从点击起算 `failureVisibilityWindow`，失败后窗口剩余时间内保持 `isLoadingMore=true`、不设置 `moreFailure`，窗口走完仍失败才暴露；成功立即收尾且不等待窗口。
- 时序：3 次尝试 ×3s + 2×300ms = 9.6s < 10s；429 时适配器只尝试 1 次，模型仍等满 10s 才显示失败（事实核对：不是重试）。
- 测试：`ArtistDetailModelTests`（含 429 stub、窗口内仍加载、成功不等待）、`RetryPoliciesTests`（403/429/cancelled 不重试、10s 窗口）、`RetryAdaptersTests`（酷我歌手歌曲 3 次尝试、429 不重试）。本地/CI Core **1797/0**；G36 R15/T34 锚点与红例存在。
- 真机 r19 证据独立复核：`final-t34-offline-01`（02:51:30）与 `04-8.6s`（02:51:38）仅转圈；`05-10.1s`（02:51:40）出现失败文案；`20/21` 手动重试恢复。成功路径 20→40 首。r19→r22 该路径代码未变，复用成立。

### T35 多歌手选择弹层全宽贴底 + 0.97 — 通过

- `PlayerArtistSheet.swift` 已去掉左右 16/底部 24 悬浮留白，`.frame(maxWidth: .infinity)`、`UnevenRoundedRectangle` 仅顶部 24 圆角、背景 `.ignoresSafeArea(edges: .bottom)`；`DesignTokens.swift` `floatingDarkSurface = Color.black.opacity(0.97)`。该令牌全仓库仅此一处使用，改动面未外溢。
- 保留 `player.artist.chooser.title` / `player.artist.choice.N`、点击遮罩关闭；G36 R15/T35 锚点与红例存在。
- 截图独立查看：`final-t35-04-chooser-later.png` 为全宽贴底、仅顶部圆角、底部无留白，背后控件未被透出；`05` 为关闭后播放页。

### T36 导入本地音乐直达系统选择器 — 通过

- `DownloadsScreen.swift` 菜单和空态均走 `beginImport → pickAndBeginImport()`，仅在 `.picked` 或 `.failed` 后打开 `ImportSheet(model: library)`；`ImportSheet.swift` 已删除 `autoPick` / `jzOnTransitionCompleted` / 自动弹选择器中间态；`LocalLibraryModel.swift` 共用 `prepareImport`/`finishImport` 与唯一 `service.importFiles`，取消路径不报错、不改状态。
- `DocumentPickerLive.swift`：选中后等 `dismiss(animated:completion:)` 完成才 `finish(.picked)`，`dismissingPick` 防取消抢先；最终修法确为 `waitForTransientOverlaysToDismiss()` 等 `windowLevel > .normal` 的可见临时窗口退场（`TimeBudget.pickerOverlayDismissTimeout=1.5s` / `pickerOverlayDismissPoll=30ms`），再按原 key-window 顶层 VC 路径 present。r20 的 host/presentingViewController 重试方案已不在代码中；G36 R15/T36 最终锚点与红例存在。
- CI：UI #41（r21）24/0、UI #42（r22）24 tests / 0 failures / TEST SUCCEEDED，日志独立核对通过（11/5/8 分组）；UI #39/#40 的 24/2 失败日志与原因保留为历史。
- r22 真机截图独立查看：`02-menu` 为菜单，`03-picker-from-menu`（1.1s）仍停在下载页且没有 ImportSheet 或选择器中间层，`04-picker-later`（2.0s）系统选择器已弹出，`05` 取消回下载页，`07` 选中后 ImportSheet 失败结果页，`08/09` 追加选择与取消，`10` 关闭。历史 r19/r20 证据保留。
- 未验项已登记：真实可用音频成功导入未真机走、菜单等待约 1.5s→实测约 2.0s 的代价、下载库空态异常，均写入 README §6 / HANDOFF §6 / manifest residuals。

### T37 酷我多歌手分隔符统一 `/` — 通过（附文档数字问题）

- `ArtistText.swift` `escapeCode` 消费连续任意层反斜杠 + 代理对；`decodeUnicodeEscapes` 不再残留 `\`。
- 单测：`ArtistTextTests.testDecodeUnicodeEscapesConsumesNestedBackslashLayers`（2/4 层、代理对、`artistLine`）、`SearchParsingTests.testKuwoSearchRealFixtureCleansNestedEscapedAmpersandToSlashLine`（真实夹具断言 `林俊杰/周杰伦`）；G36 R15/T37 锚点与红例存在。
- 真机 r19 截图独立查看：酷我多歌手行显示单 `/`（刘嘉佳/梅小琴、雨宗林/杨蔓等），无 `\/`、`∨`、`//`。
- 但真实夹具 `kuwo_search.json` 实际是 **4 个反斜杠**（`林俊杰\\\\u0026周杰伦`）；plan、evidence README、KB-0029 的夹具字面量写成 8 个（见 MUST_FIX）。

### T38 KB 每轮固定判定门 — 通过

- 已核对：`AGENTS.md` §0-C 的“每轮固定判定门 / KB 本轮二选一 / 判定标准随反馈迭代”；`docs/knowledge/README.md` §0f（回顾、七问、六问、二选一话术、迭代规则）；`KB-0007` 的“每轮固定判定门与规则迭代”及规则迭代记录；`HANDOFF-TEMPLATE.md` §5b；`G37` 锚点与红例。
- `python tools/dev/kb.py check` 实际运行结果：`✅ 知识库本体校验通过：29 张路径卡，index/卡片/规则钩子一致`。
- 二选一结论已写明：plan §4「KB 本轮：已更新 KB-0007、KB-0024、KB-0026、KB-0028、KB-0029」、HANDOFF §5b 同话术、需求文档同款结论。
- KB-0026 已记录最终“等待临时窗口退场”的修法、`TimeBudget` 常量以及 r20 的无效尝试与回退教训；KB-0024 有 10s 窗口/429 只延迟不重试说明；KB-0028 有 T35 全宽贴底与 0.97；KB-0029 有 T37 多重转义根因。

## 证据一致性核对

- **manifest**：`manifest.json` 共 226 个 `files`，逐项 sha256 与磁盘全部一致，无缺失、无空 hash、无大小不符；`deleted_files=[]`。criteria 24 项中 23 项 OK；唯一未过的是 `independent-judge`（pending），`pending_fields` 也仅包含 `independent-judge`——属于本轮裁判收尾预期状态。
- **CI**（JSON 与日志独立核对）：
  - verify-fast #46 / run `52004055423` / head `52782929`：success，gates **66/66**、logic **1797/0**、adapters **37/0**。
  - IPA #22 / run `52004058656` / head `52782929`：success；日志 `VERSION: 2.5.11`、`BUILD SUCCEEDED`。
  - UI targeted #42 / run `52008312892` / head `52782929`：success，24 tests / 0 failures / `TEST SUCCEEDED`（Downloads 11、SearchFocus 5、SystemSurface 8）。UI #41 24/0、#39/#40 24/2 历史日志均存在。
- **IPA**：`JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa` 实际 6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74` 与 audit/文档一致；包内主二进制 22,691,352 B、sha256 `62aef03766ce4d81eaa6e8ed572d28a9b0a53f0114ba6cd85b96f7cf4a703b62` 与 audit/manifest 一致；version 2.5.11 (14)；audit 16/16。
- **真机**：`install-final.log` 实际 `04:37:32 Installation succeed`，安装路径为 r22 包；`install-r19.log` 02:37:50。T34 截图时间与 README/manifest 一致。r22 截图 mtime 04:37:45–04:38:26。
- **本地**：Core 1797/0、适配器 37/0、33 闸 + 33 考 66/66（146.5s）、G36 考试通过、KB 29 张通过；`tools/dev/test_baseline.txt` min_tests=1797、min_adapter_tests=37。
- **CHANGELOG / 版本**：顶部 v2.5.11 / 14 行与 Version.xcconfig 一致；r22 为最终包，r18–r21 均明确标为历史/候选。

## KB 判定门结论

**KB 本轮：已更新 KB-0007、KB-0024、KB-0026、KB-0028、KB-0029**。判定门规则、规则迭代记录、二选一汇报话术、index 登记和 `kb.py check` 均成立。没有发现 KB 漏卡或沉默跳过；KB-0026 最终修法与 r20 无效尝试记录完整。

## 发现的问题与建议

### MUST_FIX（阻断交付）

1. `docs/dev/v3-M8-14-plan.md` 第 64 行写 r22「04:37:29 安装成功」，但 `device/install-final.log` 实际为 **04:37:32**（HANDOFF、README、CHANGELOG、manifest 均为 04:37:32）。
2. **T39 的最终 RUN 引用过期**：plan T39 行、HANDOFF §2 T39、`scripts/build_manifest.py` 的 T39 文案（以及由其生成的 manifest `task_rows.T39`）写「归档 UI #42 与 **IPA #21** 日志」，而最终包是 **IPA #22**；需统一为 #22 后重建 manifest。
3. **真实夹具反斜杠数写错**：`kuwo_search.json` 的 ARTIST 实际为 **4 个反斜杠**（`林俊杰\\\\u0026周杰伦`），但 plan 第 14 行、`evidence/v3-M8-14/README.md` 第 14/26 行、`KB-0029` 第 59 行写成 8 个；需改为 4 个，使 KB 卡片「4 层 → parseDictionary 折一层为 2 层 → 旧解码残留 1 层」自洽。`CHANGELOG.md` 已写对 4 个，可作为基准。

### 非阻塞建议

- plan T39 状态仍标「完成」，HANDOFF §0/§2 标「进行中」；HANDOFF §1 把 T39 的「独立裁判、docs 提交」列在“已完成”中。按本轮约定这属于收尾预期状态，不列为阻断，建议最终 docs 提交时统一。
- plan 第 57 行历史状态仍称 r19 为「最终包」，建议改为「当时候选包」，避免与最终 r22 混淆（同文件末尾已明确 r22 最终）。
- G36 R15/T36 已钉住等待函数和 `windowLevel > .normal`，但未钉 `TimeBudget.pickerOverlayDismissTimeout=1.5s` / `pickerOverlayDismissPoll=30ms` 的常量值（G01 仅防内联）；可考虑补常量锚点，防止改值回退。
- 最终对外回复需保留本轮「KB 本轮：已更新 KB-0007/0024/0026/0028/0029」二选一话术；仓库内 plan/HANDOFF 已写明。
- `judge/` 未落盘、manifest 的 `independent-judge` 仍 pending，是本轮裁判收尾的预期状态，不作为产品阻断。

## 结论

**T34–T38 的产品行为、代码、测试、CI、真机与核心证据均通过**；manifest 指纹、CI 数字、IPA 指纹、真机安装与 KB 判定门经独立核对一致。
但存在三处**证据/文档事实错误**（r22 安装时间、T39 最终 RUN 写成 IPA #21、真实夹具反斜杠数 8 vs 4），属于本轮判据中的“过期 RUN / 对不上的数字 / KB 证据准确性”问题，按标准不能判 PASS。**本轮判决：FAIL**；修复上述三项并重建 manifest 后即可进行第 2 轮复核，产品代码本身无需改动。
