# M6 片 2（Banner / 网易 / B 站 / 我的歌单 + 10 模块收口）独立裁判请求（真机前草稿）

> **状态：真机前草稿（2026-12-15）**。本轮按老板指令停在真机前：代码/本机判据/CI/清单/场景/脚本就绪；
> 真机 D12–D18、`manifest.json`（`device/discover-s2`）、本请求的 `<真机后填>` 数值由下一段（机主接手机后）回填。
> 本文件与 `S2-EVIDENCE-INDEX.md` 一起作为下一段生成 manifest 与发起裁判的底稿。

- **被验代码**：`71e212c8`（分支 `v3/m5-library`；= S2 主体 `c384d56f` + pbxproj 引号修复 `003cd408` + CI #58 修复 `cd4b2e7f` + CI #59 用例/artifact 修复 `71e212c8`；其后只应有证据/文档/工具/场景提交）
- **证据包**（下一段生成）：`evidence/v3-M6/manifest.json`，命令：
  `python tools/dev/evidence_v3.py --round v3-M6 --code-sha 71e212c8 --ci-run-json evidence/v3-M6/ci/run.json --ci-jobs-json evidence/v3-M6/ci/jobs.json --device-slices discover`
- **判据口径**：`docs/dev/v3-M6-plan.md` §0.2（E1–E8）、§1.1（S2-1…S2-12）、§6（真机前停止线）；真机清单 `docs/dev/v3-M6-S2-device-checklist.md`（v1.0）；判决标准 `tools/dev/judge-v3.md`「判决标准（M6 片 2 …）」段；需求唯一源 `docs/requirements/2026-12-12-iOS重写-需求文档.md`（FR-HOME-001~014）；追溯 `docs/requirements/FR-TRACE.md` M6 片 2。
- **可核对材料（均只读）**：`manifest.json`、`ci/run.json`、`ci/jobs.json`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`g23-identity-drill.log`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`device/discover/**`（S1 旧轮次 + S2 新轮次）、`s1-archive/**`、`S2-EVIDENCE-INDEX.md`（导航）、`docs/dev/v3-M6-S2-device-checklist.md`。
- **规则**：不改任何文件；不读产品源码；不信 `declarations`；只看 manifest 的 facts、CI、日志/截图/字节证据互证；证据缺失或时间顺序不对判 FAIL。

## 需要核对的判据链（<真机后填> 为待回填项）

1. **本机判据**：`criteria[id=local-verify.txt].ok=true` 且含「判据全过」；`gates.txt` ok：**19 道闸 + 19 场考试**全绿（含 **G23 B站展示身份**；S2 新增 1 闸 + 1 考试；G22 回归仍绿）、pbxproj 通过（**95 个对象 / 3 个 target**）；`swift-test.txt`：`executed=790`、`failures=0`、`min_tests=790`（基线 673→790，S2 增量 117）。
2. **G23 展示身份闸 + 变异演练**：`gates.txt` 含 G23 PASS 与 G23 考试 PASS；`g23-identity-drill.log` ok：HEAD=`c384d56f`，M1 `case bilibili`→R1a 红、M2 `.local`→`.kuwo`→R2a+单测红（12 failures）、M3 去 seed→R3e+单测红（2 failures）、M4 seed 重建 `DisplayedTrack`→R2e+单测红（5 failures）、M5 Feature `resolvedRows`→R4 红；结论「G23 变异演练通过（M1,M2,M3,M4,M5 预期红）」。
3. **CI**（run **#60**，四 job 全 success；证据取回后回填 run.json）：`ci.ok=true`，run #60（`49561339968`），四个 job（gates/logic/simulator/ipa）全 success，`head_sha = 71e212c8…`；`build/a1-drill-result.log` ok；`build/v3-uitest.log` ok：**74 tests / 0 failures / 0 skipped**、`TEST SUCCEEDED`，含 `DiscoverUITests` 37 条（S1 16 条更新 + S2 新增 21 条，名单见 `judge-v3.md`）与既有 37 条；关键 16 张 S2 截图在 `simulator/evidence-v3-shots/discover/`（xcresult/录屏不随 artifact）；`ipa` 出包 `JZ-Music-v2.5.0-71e212c8-r60-ios-unsigned.ipa`（版本仍 2.5.0(1)）。
4. **真机：S1 不退化**：`criteria[id=device/discover].ok=true`：S1 16 轮 verdict 全 PASS、39 项 checks 仍 true（S1 旧文件仍在、未被覆盖；`s1-archive/` 存 S1 元数据）。
5. **真机：S2 发现页**：`criteria[id=device/discover-s2].ok=true` 且 `.checks` 全 true（`issues=[]`；71 必选 + 可选共 80 checks；`<真机后填：checks 数 / false 列表>`）：
   - **s2_pre**：无 `discover/images/url_cache`；fav/legacy 基线记录；**s2-source**：7 GET（网易 3 + B 站 4）成功、无 429/403、`request_count` 记录；
   - **d12**：7 section 今日 + 计数（banner≥1 / artists 30 / new 100 / kuwo 100 / netease 100 / bili ≥20 / square 30）+ `square-netease-p1` 30 卡 + `bili-periods-hot`/`bili-chart-<id>` 与 `section-bilibiliChart` 对齐 + images>0 + `url_cache` 不存在 + 源对照（neteaseHot 100 / neteasePlaylists 30 / banner 可用项）`order_equal`/`ok`；<真机后填>;
   - **d13a**：网易热歌整页（`section-neteaseHot` sha 不变、源对照、recent+、search 不变、fav 不变）；<真机后填>;
   - **d13b**：网易歌单详情（`netease-playlist-*` 今日、1–100 首、meta/loaded/播放量）；<真机后填>;
   - **d13c**：广场来源切换（网易 30 卡、无排序 chips/无「没有更多了」、`square-netease-p1`/`section-playlistSquare` sha 不变）；<真机后填>;
   - **d14a**：B 站整页（`bili-periods-creation` + `bili-chart-<creation>` ≥20、hot/creation 源对照 `order_equal`+`fields_equal`、往期切期、心形 round-trip）；<真机后填>;
   - **d14b**：展示身份（`bili-identity.json`：rows_checked≥3、cover_scored_rows≥2、title/singer/cover 匹配、flip_count=0、queue 来自榜单+当前项、mini 标题、**search_history 不增长**；section 未重写）；<真机后填>;
   - **d15a**（机主录屏 + 手动轮）：离线无缓存（缓存仍空、数据未动；Banner/B 站隐藏、网易热歌+子行失败行在 `playlistSquare` 失败行后）；<真机后填>;
   - **d15b**：离线刷新失败（7 section sha 前后相等、detail/bili 缓存不变、数据未动；旧块+`刚才没刷新成功`、子行 stale 无 close）；<真机后填>;
   - **d16**：Banner（自动轮播 ok、banner 缓存 vs 源对照 ok、点卡进网易歌单详情、`netease-playlist-*` 今日、section 未重写）+ 可选 **d16b** Reduce Motion；<真机后填>;
   - **d17**：10 模块顺序（`d17-order-*` 全 ok、`d17-recent-module` ok、我的歌单/猜你喜欢/编辑精选 0 命中、无 myPlaylists 缓存、7 section sha==D12、search 不变）；<真机后填>;
   - **d18**：appearance=system、fav 不变、search≥1、recent≥1、legacy 不变；**s2_cleanup/post**：discover/images/url_cache 空、recent 0、search 0、fav/legacy==pre、appearance system；<真机后填>;
   - 可选 **d15c**（单源无缓存失败隐藏 + 网易子行失败/关闭）/ **d15d**（B 站整页失败+重试）：若做则 manifest PASS + checks；未做登记诚实缺口。
6. **判据映射（S2-1…S2-12）**：见 `docs/dev/v3-M6-plan.md` §1.1 与 `docs/requirements/FR-TRACE.md` M6 片 2 段（本段真机后回填 PASS/缺口）。
7. **必须点名的诚实缺口/更正**（不据此单独判红，但判决里要点名）：
   - ① **我的歌单**：IMP 未排片 → 只验不出现（无 `discover.section.myPlaylists`、无「我的歌单」文本）；`FR-HOME-012`「导入后出现」S 级缺口；
   - ② **B 站行歌词**：不接 `PlayerModel`（G23 R2e 保持绿；仅 Lrclib 名字源可能命中，四平台官方/逐字词跳过、首载时长 0 不对齐）→ 登记缺口；封面已接 `RemoteImage`（`player.cover`/`player.mini.cover`）；
   - ③ **下载验真时长 0**：`DownloadVerifier` 用 `item.track.duration`（B 站行=0）→ 占位/码率时长闸失效（大小/HTML/加密/容器仍验）；
   - ④ **解析期无时长闸**：版本闸+歌手+题名+专辑+引擎顺序已挡 DJ/翻唱/Live/伴奏；同歌手无词不同录音仍可能错配（D-01 ±25s 未在解析期落地）；
   - ⑤ **新期当天不自动出现**：本地日缓存 + 无定时器（FR-HOME-005）；跨日/回前台/下拉刷新才换（D14 验下拉刷新换期，`<真机后填>`）；
   - ⑥ **B 站 seed 缓存进程内**（不落盘）；冷启动首点需解析（≤4s 子预算；已下载/已缓存离线早退）；
   - ⑦ **定位不跨源**：B 站行 `bilibili_<musicID>`，从搜索播同曲（`kuwo_…`）后在 B 站榜定位不到（D-22 提示不在列表）；
   - ⑧ **首帧时长 0 / 多人 `artistKeyword` 原串**；
   - ⑨ **网易新歌补位最新单曲**：不继承（D2）；**网易歌单无分页/无 total**（接口约束）；
   - ⑩ **网易详情失败重试 / 广场网易失败重试** 未单列 UI 用例（共享 `DiscoverListFailureView` + 仓库单测 + 真机 D13/D17 + 清单登记）；
   - ⑪ **Banner 4s 精确周期**由 `BannerRulesTests` + UI `testBannerAutoAdvancesAndSingleStays` 钉；真机只验自动切换发生 / Reduce Motion 不发生 / 单张不可观测；
   - ⑫ **B 站队列精确行数**真机不数（UI `sheet.queue.row.*` 20/30 + 单测钉）；**「雨爱」当前期是否在场**按现场记录；
   - ⑬ **源快照 7 GET 一次只读、不重试**；遇 429/403 立即停并如实记录；
   - ⑭ **时间链**：S1 旧轮次早于 S2 commit，只作跨片回归/S1 不退化证据，不作 S2 时间链；S2 时间链 = S2 日志/CI/S2 轮次 `captured_at`/mtime ≥ S2 `git.commit_time`；
   - ⑮ **D15c/D15d/D16b 可选轮**未做时由模拟器/单测覆盖并登记；其他按 `S2-EVIDENCE-INDEX.md` 登记。
8. **收尾**：`s2_post/snapshot.json`：`discover/images/url_cache` 全 false、最近 0、搜索 0、外观 system、收藏 `["你比从前快乐"]`、旧版 `downloads.json` 与 pre 相等；`s2_cleanup/clean-cache.json` ok=true；`<真机后填>`。

## 需要裁判回答的

- 按 `tools/dev/judge-v3.md` 的 M6 片 2 输出格式，给出 `VERDICT`、`REASONS`（每条引用 manifest 的具体字段/值 / 文件名/哈希）、`MUST_FIX`。
- 特别核对：manifest 时间顺序（S2 `git.commit_time` ≤ S2 日志 mtime 与 S2 真机轮次 `captured_at`；S1 轮次独立）、CI `head_sha` 与 `manifest.git.commit` 一致（`--code-sha 71e212c8`）、`device/discover` 39 checks 仍 true + `device/discover-s2` `.checks` 全 true 与 runs 条数、`d12` 源对照 `order_equal`/`fields_equal`、`d14b` `bili-identity.json`（flip_count=0、行↔播放页/队列/MiniPlayer/封面一致、search_history 不增）、D15a/D15b 手动轮 OCR 证据、`g23-identity-drill.log` 红证与 G23 闸/考试。
