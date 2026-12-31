# v3-M8-24 计划（2026-12-31：收藏页底部抖动 / 纯音乐歌词空态去图标）

> 状态：**M8-24 已交付**（T96/T97 完成；r44 = 2.5.24 (31)，产品 `7201877f`）；T78 已按老板 2026-12-31 指示收口清出台账（核心已验；锁屏/来电/耳机蓝牙路由未验事实保留在 M8-23）。
> 来源：用户 2026-12-31 10:10 反馈（发布群录屏 `12-31_100257_4033224402.mov.mov`，19.1s）。

## 0 历史查重（0-B / 0-C）

- 开工查 KB：`python tools/dev/kb.py search 抖动` → KB-0042/0024/0047（均非滚动）；`search 收缩` → KB-0034（T50/T51 头部口径）、KB-0035（滚动跟手头部收缩顺滑：行程 + ease-out + 只重算头部）；`search 纯音乐` → KB-0050。
- 查 CHANGELOG / 旧线 / git：
  - 收藏页滚动记忆 U52（2026-12-20，`scrollPosition(id:)`，第三套位置记忆）；旧线曾有「收藏页额外一份 `.scrollPosition` 记停留位置 | 第三套 | 与定位抢位置」，v3 在 U52 仍以 scrollPosition 实现（本次不改它：回弹位移来自 ScrollView 橡皮筋，不是 scrollPosition）。
  - 头部收缩 T54 于 2.5.20（2026-12-28 晚）移植到收藏页；用户 12-28 还评价「我的收藏是很完美的」（当时 r28 尚无收藏页头部收缩）→ 归类：**同类变体**（KB-0035 的滚动收缩口径在短列表上遇到回弹反馈）；不是旧问题复发。
  - 纯音乐空态 T94（KB-0050）：`placeholder` 统一带 `quote.bubble` 图标；T97 是同一空态的呈现口径收紧（只留文字）。
- 结论：T96 = 同类变体（新根因：回弹位移进入头部收缩 + 短内容/极小可滚行程仍回弹）；T97 = KB-0050 追加口径。

## 1 任务台账（T 编号同 handoff_tasks）

| ID | 任务 | 状态 | 备注 |
|---|---|---|---|
| T96 | 我的收藏划到底部时一直在抖动（与其他 tab 不一致） | 完成 | 根因：5 首收藏与视口几乎同高（内容约 347pt、视口约 386pt；r44 实测约 6pt 可滚，首划一次到底、头部轻收 3.3pt），修复前仍可橡皮筋回弹；`HeaderScrollCollapseObserver` 把回弹位移当滚动进度 → 头部收缩改变列表视口高度/回弹状态 → 位移↔头部高度反馈（录屏逐帧：搜索框 339↔345px、第一行 382↔395px，标题 84/85px 稳定）。修法：`DownloadHeaderScrollPolicy.clampedOffset`（偏移夹回 `[0, 可滚动行程]`，装得下恒 0）+ 观察器改用之；收藏页 `ScrollView` 加 `.scrollBounceBehavior(.basedOnSize)`。检查：Core 2 条 + G36 锚点/红例；r44 真机稳定段 345 帧位移 0、底部再上划 0、下划正常回顶；下载页长列表回归正常。 |
| T97 | 纯音乐歌词空态去掉留言框图标，只保留「该歌曲为纯音乐，没有歌词」 | 完成 | `LyricsPane.placeholder` 加 `showsIcon`（默认 true，普通无词/失败不变）；纯音乐分支统一走 `instrumentalPlaceholder()`（`showsRetry: false, showsIcon: false`）。检查：G36 锚点/红例；r44 真机纯音乐无图标无重试，普通无词保留图标+重试。 |

## 2 验收（用户可观察）

- 收藏 5 首时上划：不允许持续往复的回弹/头部抖动；本例首划可一次滚到底（约 6pt、头部轻收 3.3pt），之后内容/头部位置稳定、不再移动；收藏多到需要滚动时正常滚动、头部按真实行程收缩/展开，不随回弹抖。
- 纯音乐歌词页：只显示文字「该歌曲为纯音乐，没有歌词」，无留言框图标、无重试按钮；普通无词/失败仍有图标、原因与重试。

## 3 根因与落码（详见需求 `docs/requirements/2026-12-31-收藏页底部抖动与纯音乐空态图标.md`）

- 见需求文档「问题/最小解与复用」；证据 `.tmp_t96/measure_jitter2.py` 逐帧量测 + 发布群录屏。

## 4 验证

- 本地（`7201877f`）：gates 66/66（33 闸 + 33 考试，586.3s，`evidence/v3-M8-24/local/gates.log`）；Core/Domain 1,964/0（`local/core-tests.log`，基线 1,964）；KB 52 张（交付时；2026-12-31 规则收尾后 KB 54，`kb.py check` 通过）。
- CI（head `7201877f`）：verify-fast #101（run 52888089936）success（gates 66/66、logic 1,964/0、adapters 53/0）；ipa #44（run 52888089923）success → r44；ui-targeted ALL #96 已取消，定向 #97（run 52889881395，scope=FavoritesUITests PlayerUITests DiscoverUITests）**success**（25 tests / 0 failures）。
- 最终包 r44：`JZ-Music-v2.5.24-7201877-r44-ios-unsigned.ipa` 7,446,775 B，sha256 `ff82c2e4bd33b2e78dac3bf1473c91870edc3db3146a6ebdc38c896d80bc3a89`，audit 16/16；11:09:21 安装真机（`evidence/v3-M8-24/device/install-r44.log`）。
- GitHub Release **v2.5.24** 已创建（id `504902624`，仅 r44 IPA，target `7201877f`；记录 `evidence/v3-M8-24/delivery/github-release.json`）。
- 真机 r44：T96 首划滚到底一次（约 6pt、头部轻收 3.3pt），稳定段 345 帧搜索框/第二行位移 0；底部再上划 0、下划正常回顶；下载页长列表头部收起/回顶回归正常（`evidence/v3-M8-24/device/`）。T97 纯音乐《溺火（纯音乐）》歌词页仅文字、无图标无重试；普通无词《甲乙丙丁（巡演现场）》保留图标+原因+重试。
- 证据包：`evidence/v3-M8-24/`（manifest、CI、真机、IPA/audit、双裁判、Release 记录）；双裁判 PASS（证据对账 `judge/verdict-evidence.json`、功能 `judge/verdict-functional.json`，must_fix 均为空）。

## 5 KB 本轮

- 新增 KB-0052（短列表回弹 + 头部收缩反馈抖动）、追加 KB-0050（纯音乐空态去图标，T97）；交付时 `kb.py check` 52 张通过。2026-12-31 规则收尾新增 KB-0053（汇报门）/ KB-0054（敢否定门），当前 54 张。
