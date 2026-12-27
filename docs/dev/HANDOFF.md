# HANDOFF · M8-15 / 2.5.12 (15)（2026-12-28，最终产品 HEAD `d36fd8bd`）

## 0 一句话状态
本轮目标：M8-15 第四轮反馈（T40 显示更多限流 / T41 弹层完全不透明 / T42 搜索封面 / T43 导入零延迟+备份音乐 / T44 双裁判）＋ 2026-12-27 晚追加的 T46「下一首偶发加载失败」与 T47「《星晴》信息但播到伴奏」。
完成度：**T40–T47 全部完成并验证；T44、T45 已收口**。最终包 **r27**（`d36fd8bd`，2.5.12 (15)）已装真机；本地 verify 全绿（33 闸+33 考 66/66、Core 1817/0、适配器 39/0、KB 33 张）；CI verify-fast **#51** 绿、IPA **#27** 绿、UI **#48** 绿（13/0 TEST SUCCEEDED）；双裁判 round2 **双 PASS**（`judge/verdict-evidence.json`、`judge/verdict-functional.json`）；manifest **criteria 21/21、pending_fields 空、文件指纹全量核对 0 缺失/0 不符**。docs/evidence 收尾提交（本文件）随后 commit + push；**产品树自 `d36fd8bd` 未再改**。
**未完成项：无。**

## 1 本轮目标与非目标
- 要做：T40–T44 + T46/T47 的根因修复、真机/CI/单测证据、双裁判与交付收尾。
- 明确不做：旧线 `ios/`；403/429/cancelled 永不重试/换源红线；不改 `.command(.next)` 的 `.userTap` 口径（FR-PLAY-006）；不动用户下载库/备份；不为取证改产品代码。
- 口径变更：T46/T47 是老板追加后允许修改播放/取流/缓存/网络状态链的结构修复；T34 的 10s 窗口、T36 的 1.5s 等待已在第三轮需求与 `v3-M8-14-plan.md` 标 **SUPERSEDED**（T40/T43）。

## 2 任务台账（T1–T39 历史已交付；T40–T47 本轮）
| ID | 任务 | 状态 | 关键证据 / 备注 |
|---|---|---|---|
| T40 | 显示更多限流根因与结构修复 | 完成 | `RequestPacingGate` 2s 节流排队 + 默认 1 次瞬态重试 + 失败立即暴露 + 每页缓存 + 诊断；G36；CI #51。真机：r24 林俊杰 20→91、陈奕迅 20→40（`diagnostics-r24.json` page=2..5 无 fail）；r26c 林俊杰 20→280/1225（14 页）；r27-t40f 林俊杰 p2..p13 12 页→249/1225（`r27-t40f-step-log.json` `clearedCache=[]`，该轮未导出诊断）；`r27-gate-00-bottom.png`（23:21:04）显示 304/1225，**仅页面状态截图，不归因于 23:21:22 开始的 `r27-gate-step-log.json` 轮次**；r27-t40diag 清掉 16 个 `artist-1062-p2..p17` 旧缓存后 p2..p11 10 页→211/1225（0.18–0.31s/页），`diagnostics-r27-t40diag.json` 含 `discover.artistSongs.ok artist=1062 page=1..11` 共 11 条、无 fail；r27 2s 节流排队：陈奕迅 p1 0.369s → 1.445s 后周杰伦 p1 0.840s，诊断 ok 15:48:44→15:48:46（2s 间隔）无 fail（`r27-gatepair3-step-log.json`、`diagnostics-r27-gatepair.json`）。 |
| T41 | 多歌手选择弹层完全不透明 | 完成 | `floatingDarkSurface = Color.black`；r24 《千里之外》周杰伦/费玉清 chooser 纯黑、遮罩关闭（`device/r24-t41-*`）；G36 R15/T41。 |
| T42 | 搜索缺封面（酷我字段 + 同结果跨源回填） | 完成 | `KuwoSearchParser` 解析 `web_albumpic_short` + `SearchCoverBackfill` 复用 `CoverMatch`；r24 搜「镇魂街」首屏/滚动封面齐（`device/r24-t42-*`）；KB-0031。 |
| T43 | 导入零延迟 + 备份全部音乐导入 | 完成 | 应用内 `DownloadMoreMenu`、删 1.5s 等待、present 前清 Inbox、present 只调一次 + 5s 确认看门狗；r24 菜单→选择器 0.6s、单选 1 首、全选 690（679/8/3）；r26 呈现确认；r26c 受控同名 Inbox 残留 20 个 → `removed=20` → `picker.callback 690` → `import.done imported=0 dup=688 fail=2`，容器 Music 680 / Downloads 680 / Download_backup 690 / Inbox 0（`device/r26c-t43-*`、`import-log-r26c.txt`、`container-state-r26c.txt`）；UI #46 Downloads 11/0；UI #48 Player+SystemSurface 13/0。 |
| T44 | 裁判 Agent 盲区复盘与结构改进 | 完成 | 双裁判模板（`tools/dev/judge-v3.md` 证据对账 + 功能裁判 + `FUNCTIONAL_VERDICT` + M8-15 标准）、AGENTS §0-D、KB-0007/0024/0026/0030/0031、G37 锚点+红例；round1 证据 PASS / 功能 FAIL（3 项产品类 MUST_FIX）→ 修复后 **round2 双 PASS**（`judge/verdict-evidence.json`、`judge/verdict-functional.json`；round1 历史保留）。 |
| T45 | M8-15 收尾（CI/IPA/真机/裁判/KB/docs） | 完成 | 本地 verify 33 闸+33 考 66/66、Core 1817/0、适配器 39/0、KB 33 张；CI verify-fast #51（`52123440182`）success、IPA #27（`52123447270`）success、UI #48（`52132216470`）success（13/0，scope PlayerUITests SystemSurfaceUITests）；manifest **21/21、pending_fields 空**；双裁判 round2 PASS；docs/evidence 收尾提交随后 push。 |
| T46 | 下一首偶发加载失败，不能要人工重试/刷新 | 完成 | `PlaybackReducer.loadFailed`（同曲换源 ≤3 源，403/429/offline/cancelled 不换源）+ `StreamRejecting` 黑名单下发 `StreamEngine` 过滤 + `.prefetchFailed` 只重试瞬态 + `.load` generation 守卫 + `NWPathMonitor` 离线恢复自动 `.command(.play)`；Core 1817/0（7 条新单测）；r27 真机飞行模式点未缓存《红模仿》→「网络不可用，等网恢复后重试」+重试按钮、不自动跳歌 → 关飞行模式不点按钮自动 `playback.retry-on-network` 起播同一首（`device/r27-t46-28/29/32/33`、`diagnostics-r27-t46.json`）；KB-0032。 |
| T47 | 《星晴》信息对但播到伴奏 | 完成 | 根因：补源取搜索第一个过闸候选（4:15.36 伴奏）+ 缓存 sidecar 写目标身份自证；修法：`SearchRescue` 按时长差/证据排序 + `ResolvedAudio.sourceRecording/sourceTrack` + sidecar 真实来源 schema v2；r27 放回旧错版缓存 → `stream.cache-reject reason=identity` → `stream.resolved stage=rescue backend=qq.luoyue sourceDuration=259` → 播放页 -4:19、SourceSheet qq.luoyue/321kbps/9.9MB → 新缓存 10,378,741 B/4:19.40/320k、sidecar schemaVersion=2 + sourceTrackKey=qq_001Zi7Ly4ZtVQk + backend=qq.luoyue → 二次点播 `stream.cache` 命中（`device/r27-t47-*`、`diagnostics-r27-t47.json`、`device/t47/*`）；KB-0033。 |

## 3 未完成 / 阻塞 / 半成品
- **无未完成任务、无阻塞、无半成品代码。**
- 仅余收尾动作：把本轮 docs/evidence（含本文件、判决、manifest、证据）显式 `git add`（禁 `git add -A`）→ commit → `git push origin fix/m811`。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；**产品 HEAD = `d36fd8bd`**（`d36fd8bd657eb765afebeab57ee0eefe1ca2003a`，T46/T47），已 push origin/fix/m811；产品树自该提交起未再改；收尾 docs/evidence 提交（本文件）随后执行。
- 版本 `2.5.12 (15)`；基线 `tools/dev/test_baseline.txt`：`min_tests=1817`、`min_adapter_tests=39`。
- 最终包 **r27**：`evidence/v3-M8-15/ipa/JZ-Music-v2.5.12-d36fd8b-r27-ios-unsigned.ipa`（6,910,588 B，sha256 `3f15a48aa09e47ed07d174024dccd361973bc7114596d24003fb9bf73b69e657`，main binary 22,860,280 B / `c1494e32…`，本地 audit 16/16，CI IPA #27 / run `52123447270`）。
- CI（head `d36fd8bd`）：verify-fast **#51** success（gates 66/66、logic 1817/0、adapters 39/0）；IPA **#27** success；UI **#47** failure（Downloads 11/0；Player 5 + SystemSurface 8 为模拟器 AX 超时环境失败）→ UI **#48** success（scope PlayerUITests SystemSurfaceUITests，13/0 TEST SUCCEEDED）；`evidence/v3-M8-15/ci/ui-targeted-m815-48-*` 已归档；UI #44/#46 历史保留。
- 手机：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；**装 r27**（`device/install-r27.log`，2026-12-27 22:49:52 `Installation succeed`）；容器 Music 680 / Downloads 680 completed / Download_backup 690 / Inbox 0（本轮未动用户库；T40 补采只浏览并导出诊断，设备 `Documents/诊断/diagnostics-2026-12-27T16-10-10Z.json` → `device/diagnostics-r27-t40diag.json`；App 当前停在「关于」页附近）。
- 旧会话 goal：无；上一棒 `session-b231df64-d5d3-4498-bee5-f4e15d23c28e` 已停；本会话 `session-41ec8848-d6ee-434c-a6ad-c6ee9cf6a500`。同一任务无双活跃会话。

## 5 已验证据 / 判据
- 本地：`local/local-verify.log` = 33 闸 + 33 场考试 66/66、「判据全过」；`local/core-tests.log` = 1817/0；`local/adapter-tests.log` = 39/0；`local/kb-check.log` = 33 张；`tools/dev/kb.py check` 通过。
- CI：verify-fast #51（`ci/verify-fast-m815-51-*`）、IPA #27（`ci/ipa-m815-27-*`）、UI #48（`ci/ui-targeted-m815-48-*`）均 success；UI #47 Downloads 11/0 + AX 环境失败、#44 历史 27/0 证据保留。
- 真机：r27 T47（`device/r27-t47-01..09` 注：04 已更正命名 `r27-t47-04-after-close.png`，音源详情为 `r27-t47-05-source-sheet.png`；`diagnostics-r27-t47.json`、`device/t47/*`）；r27 T46（`device/r27-t46-28/29/32/33`、`diagnostics-r27-t46.json`）；r27 T40（`device/r27-t40f-*`、`r27-gate-00-bottom.png` 仅页面状态、`r27-t40diag-*`、`diagnostics-r27-t40diag.json`、gatepair 证据）；r26c T43；r24/r26 历史证据（fix-scope 复用正当性在 manifest `fix-scope-r24-r26-r27`）。
- 独立裁判：**round2 双 PASS（0 MUST_FIX）**，`judge/verdict-evidence.json`、`judge/verdict-functional.json`；round1 历史 `verdict-evidence-round1.json`（PASS）、`verdict-functional-round1.json`（FAIL，3 MUST_FIX 已闭合）；请求文档 `judge/judge-request-evidence.md`、`judge-request-functional.md`。
- manifest：`evidence/v3-M8-15/manifest.json`（`generated_at` 为最终重建时刻；criteria 21/21、pending_fields 空、files 全量指纹 0 缺失/0 不符、deleted_files 空）。

## 5b 本轮 KB
- 开工前已查（`kb.py search`；历史查重见 `v3-M8-15-plan.md` §0）；复用 KB-0008/0018/0024/0026/0027/0028/0029/0030/0031。
- **KB 本轮：已更新 KB-0032（T46 播放装载失败/离线恢复）、KB-0033（T47 补源时长排序+缓存来源身份 schema v2）**；此前同轮还更新 KB-0007/0024/0026/0030/0031。共 33 张，`python tools/dev/kb.py check` 通过；index 33 条。
- 承接会话未新增 KB 卡（仅收尾/证据校正/裁判），判定：复用 KB-0032/0033 已覆盖，无新根因/口径/验证方法；`HANDOFF §5b` 与 plan 已记录。

## 6 允许改 / 未动文件 / 风险
- 允许改（本会话收尾仅 docs/evidence/tools 证据脚本）：`docs/dev/HANDOFF.md`、`docs/dev/v3-M8-15-plan.md`、`docs/dev/v3-M8-14-plan.md`、`docs/requirements/2026-12-27-第四轮反馈.md`、`CHANGELOG.md`、`docs/knowledge/**`（KB-0026/0032/0033/index）、`evidence/v3-M8-15/**`（含新增 device/r27-t40diag-*、diagnostics-r27-t40diag.json、ci/ui-targeted-m815-48-*、judge/verdict-*.json、scripts/build_manifest.py、manifest.json）。产品代码/测试/版本号未再改。
- 未动：旧线 `ios/`；用户下载库与 `Download_backup` 690；403/429/cancelled 不重试/不换源红线；`.command(.next)` 的 `.userTap` 口径；不改第二套身份/取流/重试引擎。
- 风险与未知（每条给建议）：
  1. **T40 连点节奏**：真机自动点击约 2.6–3.4s/页（每页需再滚 1.7–1.8 屏），未重放原录屏 8 页/10 秒；2s 节流排队已由同闸两次真实 artistMusic 请求真机计时证明（周杰伦 p1 0.840s 对照 0.369s，诊断 2s 间隔）。建议：不要再声称 8 页/10 秒；如需更快点击，先做确定性驱动再看是否需调小 2s 值（当前保守值，酷我阈值未公开）。
  2. **T40 304 口径**：`r27-gate-00-bottom.png`（23:21:04）304/1225 早于 23:21:22 的 `r27-gate-step-log` 轮次，仅作页面状态截图，不归因于该轮；`r27-t40f` 的 `clearedCache=[]` 不能证明缓存为空。建议保留此限制，不要再把 304 当作该轮加载结果。
  3. **T46 装载失败**：AVPlayer 装载/播放失败无真机人工触发手段（7 条单测覆盖）；真机验的是离线失败→网恢复自动续播；`resolve` 阶段 `.noSource` 仍停失败页；App 被杀则内存失败态丢失；`loadFailed` 分支 403/429/cancelled 独立单测未另写（`prefetchFailed` 有对应单测，行为未见违背红线）。建议：后续小批补 3 条 reducer 单测，不改产品行为；再现「偶发加载失败」先导出诊断区分阶段。
  4. **T47 残余**：元数据（歌名/歌手/时长）全对的伴奏无法识别（需内容指纹，本卡未做）；SourceSheet 身份结论文案仍「同一录音·歌名完全一致」；旧无来源 sidecar 全部失效（离线旧缓存需在线重解析）。建议保留；如再现错版，用 `stream.resolved … source=` 核对实际来源。
  5. **T43 证据复用**：受控同名 Inbox 证据（r26c）来自 r26 包而非最终 r27，但 r26→r27 未改 T43 文件；r24 全选 690 中 2 个 `.json` 不支持、1 首此前已导入报 tempExpired、8 首目录内重复；库 680 首为验证导入产物。建议后续不要清用户库，除非老板明确授权。
  6. **提交范围**：工作区有大量历史未跟踪文件与 .tmp 目录，**禁 `git add -A`**；本会话收尾只显式添加 docs/evidence 等列出路径（`.tmp-m815/` 不入库）。
  7. **环境**：CI UI #47 的 Player/SystemSurface 失败是模拟器 AX 超时（kAXErrorCannotComplete / Timed out while evaluating UI query），#48 同 head 重跑 13/0 通过；建议下轮遇到同类先区分环境与断言，不为环境改产品/测试断言。

## 7 新会话第一件事
- **M8-15 已交付，无未完成项。** 新会话先读本文件与 `evidence/v3-M8-15/README.md`；核对 `git status` / `git log -1 --oneline` / manifest（应 21/21、pending_fields 空）；若老板有新反馈，按 `private-music-dev-loop` 新开一轮（先历史查重/KB 查重）再动代码。

## 8 旧会话 goal 状态
- goal：无（本会话未创建 goal；自动交接由系统触发，无需 pause）；上一棒会话 `session-b231df64-d5d3-4498-bee5-f4e15d23c28e` 已停，不自动续跑。
