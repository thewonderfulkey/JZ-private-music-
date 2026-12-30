# HANDOFF · M8-23 收官交付（2026-12-31 02:3x，最终包 r42 = 2.5.23 (30)，产品提交 `4aa997f3`）

## 0 一句话状态

T92–T95 代码/测试/KB/展示文档已提交 `4aa997f3` 并 push `fix/m811` 与 `main`；**最终包 r42 = 2.5.23 (30)** 已出、已装真机（01:38:46）、audit 16/16；CI **verify-fast #100 success**（attempt 1 gates 66/66 + adapters 53/0 + logic 时序抖动失败；attempt 2 logic 时序抖动失败；attempt 3 logic success；attempt1/2 日志已归档）与 **ipa #42 success** 已归档；T94 三态（纯音乐/普通有词/普通无词）、T95 首次联网解析（清缓存后，后端 qq.cyapi 经补源）、代表行播放、F2 歌手大全翻页与周杰伦显示更多（20→40）已在 r42 真机补证并归档；**GitHub Release v2.5.23 已创建**（release id 504330878，仅 r42 IPA）；双裁判 round1/round2 均 FAIL 后逐项修正（E1 安装时间、E2 判决文件、E3 #100 日志、F1 行数据封面闸、F2 时间与截图归属；T95 真实数据如实记为 0 组代表变化）；round3 功能裁判 PASS、证据 FAIL（缺 directory 截图、CHANGELOG 旧声明）→ 修正重建后 **证据 round4 PASS**；终态判决 `verdict-evidence.json`/`verdict-functional.json` 已写入。收尾提交（文档+证据，`[skip ci]`）已准备推送。剩余未完成：T78 等硬件项（用户 17:29 选先保留）。

## 1 本轮目标与非目标

- 目标：T92 出最终包 2.5.23 (30) + 更新 GitHub 仓库 main/Release + 展示文档 humanize；T93 列表随机为一次性队列不改播放模式；T94 纯音乐歌词空态并补普通歌词回归；T95 搜索去重保留最完整代表 + 同类检查记录；补齐 round1/round2 裁判 MUST_FIX。
- 非目标：T78 硬件项（锁屏/来电/蓝牙路由，不伪造）；T76 真实 34 首整批；T90 全库单次补完；T91 原偶发现场复现；不发飞书群。

## 2 任务台账（逐项）

- [完成] **T93** 列表随机不改播放模式 — 单测 + r40 真机（r42 沿用）；证据 `final/device/t93-*`、`Settings-after-favorites-shuffle-r40.json`。
- [完成，已验证] **T94** 纯音乐歌词空态 — 单测 7 条；r42 三态真机：纯音乐《溺火（纯音乐）》→「该歌曲为纯音乐，没有歌词」无重试（`t94r42-02-lyrics.png`；修复前 r40 `t94-04-lyrics-pure.png`）；普通有词《晴天》→「晴天 63 行 · QQ」（`t94r42-03-normal-lyrics.png`）；普通无词《甲乙丙丁（巡演现场）》→「暂无歌词（词源没有收录）」+「重试」（`t94r42-04-normal-nolyrics.png`）。
- [完成，已验证] **T95** 搜索去重保留最完整代表 — 单测；r42 清该曲 playbackCache 后首次联网解析成功起播（0:04、M4A 98kbps；音源详情后端 qq.cyapi、来源平台酷狗、同一录音 → 经 alternates/SearchRescue；`r42-t95-jia-yi-bing-ding-results.png`、`r42-t95-first-network-play.png`、`r42-t95-source-net.png`）；「晴天」合并代表行：周杰伦 QQ（`r42-t95-qq-rep-play.png`，0:07/321kbps/QQ）与蓝心羽酷狗（`r42-t95-kugou-rep-play.png`、`r42-t95-kugou-rep-source.png`）点行起播；行数据 `t95-row-data.md`（录制夹具 80 行→68 组）与 `t95-live-row-data.md`（2026-12-31 实时一次录制 80 行→71 组，`t95-live/`）按产品同一封面闸复算，旧/新代表 **0 组不同**（如实；夹具中两条 QQ 缺封面行的酷狗副本封面为被拒收的 singerimg 歌手头像）；F2 歌手大全翻页新增行均有头像（`r42-f2-directory-*.png`）、周杰伦显示更多 20→40 新增行均有封面/专辑/时长（`r42-f2-*.png`）；资源限制记录见 `t95-search-quality/`。
- [待 round3/提交] **T92** 最终包 + GitHub Release + 文档 — r42 IPA 7,444,408 B / sha256 `76a46bf0c4cb…` / audit 16/16；CI verify-fast #100 success（attempt 3）/ ipa #42 success；本地 gates 66/66（622.8s）、Core 1,962/0；Release v2.5.23 id 504330878；双裁判 round1/round2 FAIL 已修正，round3 待复核；文档与证据在工作区待收尾提交（`[skip ci]`）。
- [doing，等硬件] **T78** 歌词错源/错位修复 — 既有落码与 r40 证据；未验锁屏/来电打断/耳机蓝牙路由（缺硬件）；老板 17:29 选择保留。

## 3 未完成 / 下一步

- 本轮交付已收口：终态 verdict 已保存（`verdict-evidence.json` = round4 PASS，`verdict-functional.json` = round3 PASS）；manifest 已重建并冻结；本轮文档+证据随 `[skip ci]` 提交推送 `main` 与 `fix/m811`；Release v2.5.23 已建（id 504330878）。
- 唯一未完成：**T78** 等硬件项（用户 17:29 选先保留）；无其他功能待办。
- 设备状态：SearchHistory 已还原（备份 `.tmp_t92/device/SearchHistory-restore-r42.json`）；Favorites 5；Settings.playMode=listLoop；已删的 playbackCache（kugou_6254758f…）在首次联网解析后已重新生成。

## 4 当前分支 / worktree / 版本

- 分支 `fix/m811`；HEAD `4aa997f3`；已 push `origin/fix/m811` 与 `origin/main`（main=`4aa997f3`）。
- 未提交：展示文档（README、CHANGELOG、docs/README、ARCHITECTURE、QUICKSTART、RELEASE、FAQ、ios-v3/README）、docs/dev/HANDOFF.md、docs/dev/v3-M8-23-plan.md、`evidence/v3-M8-23/final/`（新增/修改）、`.tmp_t92/probe_search_4.py`（临时）。**勿 `git add -A`**，只按路径 add。
- 版本：`ios-v3/App/Version.xcconfig` = 2.5.23 / 30。最终包 r42（4aa997f3）；audit 16/16；GitHub Release v2.5.23（id 504330878）。

## 5 已验证据 / 判据

- 本地（`4aa997f3`）：gates 66/66（622.8s，`final/local/gates.log`）；Core/Domain 1,962/0（`final/local/core-tests.log`）；KB 51 张（`kb.py check` 通过）。
- CI：verify-fast #100（run 52802792957，attempt 3）success（attempt1 gates/adapters success + logic Heartbeat 时序抖动；attempt2 logic SleepPiano 时序抖动；attempt3 logic 1,962/0 success）；ipa #42（run 52802792995）success；归档在 `final/ci/`（verify-fast-100-*、ipa-42-*、logs-52802792957 与 -attempt1/-attempt2、logs-52802792995）。
- 真机 r42（01:38:46 安装）：T94 三态、T95 首次联网解析/代表行/音源详情、F2 歌手大全翻页与显示更多（见 §2）；证据在 `final/device/`。
- 独立裁判：round1 双 FAIL、round2 双 FAIL、round3 功能 PASS + 证据 FAIL（均已归档）；证据 round4 PASS；终态判决 `judge/verdict-evidence.json`（round4）、`judge/verdict-functional.json`（round3）。

## 5b 本轮 KB

- 开工查：`kb.py search 随机/纯音乐/去重/播放模式` → KB-0046、KB-0045 等。
- **KB 本轮：已更新 KB-0046（T93）、新增 KB-0050（T94）、新增 KB-0051（T95）**；收尾补证轮无行为/口径变化，未新增（复用 KB-0046/0050/0051）；`kb.py check` 51 张通过。

## 6 允许改 / 未动文件 / 风险

- 允许改：展示文档、docs/dev/v3-M8-23-plan.md 与 HANDOFF、docs/requirements/2026-12-31-列表随机与纯音乐歌词及搜索去重.md、docs/knowledge（KB-0046/0050/0051）、ios-v3/App/Version.xcconfig、T93–T95 相关 Swift/测试/基线、`evidence/v3-M8-23/final/`、GitHub main/Release。未动：T76–T91 已交付代码（除上述入口）、旧线 ios/、android/、desktop/；设备用户数据（SearchHistory 已还原、Favorites 5、Downloads 681、GenreStore 只读）。
- 风险与未知（每条建议）：
  1. CI logic 两处既有测试时序抖动（Heartbeat/SleepPiano）：本轮以 rerun success 归档，未改测试；建议后续单独加固这两条测试的时序（超出本轮范围）。
  2. T95 规则在真实数据上 0 组代表变化（夹具与实时录制均如此）：规则只有单测覆盖；建议后续若发现真实可改善样本再补验证，本轮如实记录不伪造。
  3. T95 最初「首次加载失败→重试成功」未复现（r42 清缓存后首次联网解析直接成功）；建议保留记录，无需再动。
  4. T95 资源限制（现场录音 98kbps/无封面/歌词）与歌手页跨源信息补全未落码：已记录为潜在优化；建议后续评估是否值得做。
  5. T78 硬件项未验；建议保持等硬件。

## 7 新会话第一件事（≤3 条）

1. 无收尾遗留；若后续接手：T78 等硬件条件（锁屏/来电打断/耳机蓝牙路由）再验；或处理新反馈。
2. 若有新改动：按 `private-music-dev-loop` 走内环/外环；manifest 改动后用 `python evidence/v3-M8-23/final/scripts/build_manifest.py` 重建并重新冻结。
3. 本轮 KB 复用 KB-0046/0050/0051；`python tools/dev/kb.py check` 51 张通过。

## 8 旧会话 goal 状态

- 上一会话 `session-0ace491b-9400-43d8-ad34-bc72b3ff0592` 已停；本会话无 goal；单一活跃承接。
