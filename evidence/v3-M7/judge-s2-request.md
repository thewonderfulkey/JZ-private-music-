# M7 片 2（心动模式）独立裁判请求（**预设备**；真机后定稿）

> 状态：**真机前定稿（2026-12-18 02:20；被验 commit / CI #71 / 本机判据 / G25 / 模拟器证据已回填；真机轮次、`device/heartbeat`、`manifest.json` 8 条、`judge-s2.md` 待下一段真机执行后回填）**——`<真机事实>`、`<环境波折/归档>`、`<裁判结论>` 占位在真机段由主 Agent 替换。裁判只读证据、盲审并给出 `VERDICT / REASONS / MUST_FIX`；**不要读产品源码、不要改任何文件、不要相信 `declarations` 自述**，只核对 manifest 的 facts、CI、日志/截图/字节证据互证。
> 证据位置：`D:\Projects\Private_music\evidence\v3-M7\`（真机原始证据 `device/heartbeat/**` 为本机未提交目录；`manifest.json` 记录每个引用文件的 sha256，可按 manifest 核对；成品 `manifest.json` 由真机段生成，**本预设备不生成/不冻结 manifest**）。
> 判据：`docs/dev/v3-M7-plan.md` §0.2（T1–T11 全 A）、§1.1 S2-1~S2-14、§8（契约/标识/诊断/Demo 开关/缺口/停止线）；真机清单 `docs/dev/v3-M7-S2-device-checklist.md`（v1.0 真机前定稿；真机后 §8 回填）；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 2 心动…）」段；需求 FR-HB-001~008、FR-PLAY-005/007、FR-SET-008、D-06。

## 1 被验对象（真机后回填）

- **被验代码**：**`0ce2b1c2`**（分支 `v3/m5-library`；`manifest.git.commit = 0ce2b1c2`，`git.commit_time = 2026-12-18 00:37:12 +0800`）。构成：`9ee0b97e`（S2 全部产品代码+测试+文档）+ `0ce2b1c2`（仅 `.github/workflows/ios-v3.yml` 导出心动模拟器关键截图，产品代码零改动）。其后只应有工具/证据/文档提交，**无产品代码**：`git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 应为空（裁判可核对）。
- **证据包**：`evidence/v3-M7/manifest.json`（命令：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 0ce2b1c2 --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices heartbeat`；criteria：`local-verify.txt` / `gates.txt` / `swift-test.txt` / `build/a1-drill-result.log` / `build/v3-uitest.log` / `g24-recognize-drill.log` / `g25-heartbeat-drill.log` / `device/heartbeat`（**8 条**；`criteria[2]` 仍是 `swift-test.txt`）。**真机前预设备** `manifest-pre-device-0ce2b1c2.json` 为 7 条（无 `device/heartbeat`，`--device-slices none`），仅供施工核对，不用于判决）。
- **真机轮次**（`device/heartbeat/`；执行顺序）：`pre` → `h7_cold`（`h7_cold/prep` + `h7_cold`）→ `prep`（`p1..p6`）→ `h4/b` → `h4/a` → `h1` + `h1/relaunch` → `h2` → `h3` + `h3/{restart,restore,restart2}` → `h5`（`setup` + `diag` + `manual/H5.mov`）→ `h6`（`setup` + `diag` + `manual/H6.mov`）→ `h8` → `cleanup` → `post`；手动录屏 `manual/{H5,H6}.mov`。
- **可核对材料（只读）**：`manifest.json`、`ci/run.json`、`ci/jobs.json`、`ipa/<IPA 名>`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`g25-heartbeat-drill.log`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`simulator/evidence-v3-shots/heartbeat/**`、`device/heartbeat/**`、`S2-EVIDENCE-INDEX.md`、`docs/dev/v3-M7-plan.md`、`docs/dev/v3-M7-S2-device-checklist.md`、`docs/requirements/FR-TRACE.md`；S1/M6 旧证据（`device/recognize/**`、`device/discover/**` 等）不用于本 manifest（`--device-slices heartbeat` 只收本片）。

## 2 判据链（请逐条核对 manifest 字段与证据字节）

> `device/heartbeat` 的 56 项 checks 与清单 §5 一一对应；**`checks` 全 true 且 `issues=[]` 才可判过**；`declarations` 不算数。

1. **本机判据 / 闸 / G25**：`local-verify.txt` ok 且含「判据全过」；`gates.txt` ok：**21 道闸 + 21 场考试**全绿（含 **G25 心动第二源** + G25 考试；G01/G02/G03/G06/G09/G10/G15/G16/G19/G21/G24 等回归）、`pbxproj 检查通过`；`swift-test.txt`：`executed ≥ 1093`、`failures=0`、0 skip（心动套件真实执行：`HeartbeatProfileTests` 12 / `HeartbeatRankTests` 21 / `HeartbeatMixTests` 3 / `HeartbeatCopyTests` 5 / `HeartbeatPoliciesTests` 4 / `HeartbeatEngineTests` 38 / `HeartbeatPlaybackTests` 8 / `HeartbeatSignalStoreTests` 6 / `HeartbeatSignalCollectorTests` 4 / `HeartbeatPlayRecorderTests` 11 / `PlaybackEngineTests` 40 / `PlaybackReducerTests` 41 / `PlaybackQueueTests` 9 / `PrefetchRulesTests` 2 / `LibraryStoreTests` 15）；`g25-heartbeat-drill.log` ok：HEAD=`0ce2b1c2`，M1–M4 预期红 +「G25 变异演练通过」（M1 `HeartbeatRankTests` 红 / M2 R2 / M3 R4 / M4 R8）；**日志缺失时 `main()` 留红占位 → FAIL**。
2. **CI**：`ci.ok=true`；`ci.head_sha == manifest.git.commit`（`0ce2b1c2`）；四 job（gates/logic/simulator/ipa）`conclusion=success`；`simulator/build/v3-uitest.log`：0 failures / 0 skipped / `TEST SUCCEEDED`，条数 ≥ 实测；`HeartbeatUITests` 8 条 + `SettingsUITests` 心动组断言点名通过；`ipa` 出 `<IPA 名>` 且本机预检（可回填）；`ci.jobs[].conclusion` 全 success。**CI 历史**：run #69（`fa0d47c8`）logic macOS 暴露 `HeartbeatPlayRecorder` stop/在途更新竞态（红）→ 修 `9ee0b97e`（1093/0）→ #70 gates/logic 绿但为补心动模拟器截图导出改为 `0ce2b1c2` → #71 为最终运行（#70 被并发组取消）。
3. **时间链**：`git.commit_time` < 全部轮次/快照/诊断 OCR/手动报告/gap/清理报告 `captured_at` 与录屏 mtime；`device/heartbeat.first_captured_at ≥ git.commit_time`、`log_mtime == first_captured_at`；`--code-sha` 对齐 `head_sha`；证据提交在代码之后；送判期间证据冻结。
4. **真机 `pre`/`post`**：`pre_baseline`（S1 收尾干净：1 收藏 `你比从前快乐`/0 下载/0 搜索/0 最近/0 事件/列表循环/滑杆 1/3/12 秒/system/旧版 sha 64hex 且记录>0）；`pre_no_audio_files`；`cleanup_actions`（25 判据）+ `cleanup_post_restored`（post==pre；滑杆 ∈{0.30,0.35}；disliked 0；`HeartbeatState` events ≥ pre+10 且可解析；旧版 sha/记录数/file_counts == pre；音频无新增；发现/图片/URL 缓存空、media 0；`clean-cache.ok`）。
5. **冷启动（FR-HB-008 / S2-3）**：`h7_cold_precondition`（before：无收藏/下载/导入/搜索、事件 ≤2、disliked 0、recent ≥1；after 仍无收藏/下载/搜索）、`h7_hot_cache_ready`（`section-kuwoHot.json` 在发现页缓存；h7a 判据 ok）、`h7_hot_first`（upcoming 段与第 1/2 首理由含 `热歌榜第`）、`h7_takeover`（第 5 首非热榜；`coldstart.on ≥2`、`off ≥1`、`hot ≥2`、`picks ≥5`）、`h7_no_fallback`、`h7_tracks_unique_diverse`；核对 `h7` 里 `picks`/`reasons_ocr`/`diag`，注意 `E0 ∈{0,1,2}`（热榜只硬判 p1/p2、接管硬判 p5）。
6. **数据准备（FR-HB-002）**：`prep_runs`（6 轮 PASS）、`prep_data_ready`、`prep_search_dated`、`prep_old_pool`；核对 `prep` 段（收藏 5/下载 3/搜索 6 带日期/eligible old ≥5 不同歌手）；**导入缺口**：`imports=0`（IMP 未落地，登记）。
7. **滑杆两端（FR-HB-002 / S2-2）**：`h4b_slider_right`（0.6；`约 2 首里 1 首旧`）+ `h4b_old_love_three`（**前 6 首（已播）**：`oldLove == 3`、第 1 首非 oldLove、全部 pick reason 可识别、pos2/4/5 OCR 理由以下载/收藏/导入开头、无降级文案；`picks_total` 6–8，多出 0–2 首为 lookahead 未播预取；**第 7 位是 old 位**，不参与前 6 比例）+ `h4b_six_unique_diverse` + `h4b_no_fallback`；`h4a_slider_left`（0.0；`全是新歌`）+ `h4a_no_old_love`（前 6 首已播：`oldLove == 0`、无 fallback、全部 reason 可识别；`picks_total` 6–8）+ `h4a_six_unique_diverse` + `h4a_modes`。**按 `channel` 判比例、不按理由猜**；核对 `picks`（已翻成时间顺序；`played_channels` = 前 6）/`pick_counts`/`played_count`/`upcoming_planned`/快照前 6 TrackID。
8. **连听 6 首 / 理由 / 重启保留（FR-HB-001/003/004）**：`h1_mode_and_reason`（picks ≥6；`played_channels` 前 6 = 已播；多出 0–2 为未播预取）+ `h1_six_unique_diverse` + `h1_mode_persisted`；核对 `h1` 段（picks/channel/reason、6 首标题+歌手+理由 OCR、recent 前 6 TrackID、no 3 consecutive same artist）与 `h1/relaunch`（`h1r-mode-kept`/`h1r-strip-visible`/`h1r-player-open`、relaunch `playMode=listLoop`）。
9. **队列（FR-HB-007）**：`h2_queue_view` + `h2_previous` + `h2_append_only` + `h2_data_sane`；核对 `h2` 段（fav0/upcoming/prev/queue_titles/index/origin）、`h2/snapshot.json`：`playback.titles` 前缀 == `favorites.titles`（新→旧）、第 6 项 = up1、index=4、origin=favorites；**「末尾不回」由 h6 覆盖**。
10. **不感兴趣（FR-HB-005 / FR-SET-008）**：`h3_strip_dislike` + `h3_more_menu_dislike` + `h3_upcoming_dislike` + `h3_disliked_songs_match` + `h3_artists_penalized` + `h3_state_deltas` + `h3_settings_count` + `h3_restart_keeps` + `h3_restore_clears` + `h3_restart_after_restore`；核对 `h3` 段（t0/t1/t2/u0/u1、disliked_songs/artists、restart/restore 集合）、`h3/{restart,restore,restart2}`；**按 ID 判**（disliked 3 个 = {t0,t1,第 3 个}；含 t0/t1 ID、不含 t2；events+2/recent+2；✕ 不打断当前 `t2`）。
11. **锁屏连听 6 首 + gap（FR-HB-006 正常路径）**：`h5_gap_normal`（`gaps_count ≥5`、`max_gap_seconds ≤ 2.0`、`audible_segments ≥6`、有声 ≥120s、时长 ≥180s）+ `h5_manual_titles`（歌名 OCR ≥4/6、expect 键 ≥5、时长 ≥180s；**h5 不要求 `manual-report.ok=true`**——个别歌名漏认时 report.ok=false / manual-manifest verdict=FAIL 属预期，manual-manifest 不纳入 runs；h6 要求 `ok=true`）+ `h5_events_and_append`（事件 +≥6（completed ≥5）、最近 +≥6、index +≥6、队列前缀不变且 +≥6、mode=heartbeat、origin 不变、收藏/下载/旧版不变）+ `h5_diag`（`picks ≥6`、`fallback_total == 0`、reason 全识别、`coldstart.off ≥1`）+ `h5_data_sane`；核对 `h5` 段（gap 明细/手动命中/events/recent/queue/diag）、`manual/H5.mov`、`manual_video_integrity`（gap 的 `video_sha256` == 录屏真实 sha）。
12. **断网降级（FR-HB-006 降级路径）**：`h6_prefetch_ready`（清缓存后 `media.file_count ≥3`、upcoming 2 行不同、origin=favorites、mode=heartbeat、index=0）→ 机主飞行后点「下一首」**2 次**（切到 up1/up2）→ **等末首 up2 自然播完**（约 3–4 分钟；播完后约 ≤10s 内出 `fallbackAtEnd`：现场算 ≤8s，若规划在途最坏 ≤18s；**不靠 UI 连点下一首**——队尾且无 upcoming/非规划中时 `player.next` disabled）→ `h6_manual_fallback_notice`（录屏 ok；expect `暂时没有新歌了`/`已停在最后一首`/`心动模式`；forbid `暂无新歌`/`暂时选不出下一首`/`先按列表继续`）+ `h6_offline_prefetch_played`（recent 新增含 up1/up2；events +≥2 含 up1（up2 自然播完时通常 +3 且含 completed）；recent +≥2）+ `h6_tail_no_wrap`（`index == item_count-1`、`position ≥ duration-0.6`、前缀不变、末曲=up2≠首曲）+ `h6_diag_fallback`（`picks_total ≥2`、`fallback:end ≥1`、`list/replay/none == 0`、reason 全识别）+ `h6_gap_audible`（有声段 ≥3、有声 ≥10s）+ `h6_data_sane`；核对 `h6` 段、`h6/{before.json,snapshot.json,diag-ocr.json,manual-report.json,gap-report.json}`、`manual/H6.mov`。
13. **回归（h8）+ cleanup**：`h8_regression`（22 判据：发现/收藏 5 首/播放页四模式/下载已完成/识曲空态/搜索历史 chip/设置 0 首+恢复按钮+`全是新歌`）+ `h8_data_sane`；`cleanup_actions` + `cleanup_post_restored`；`manual_videos_present`、`manual_video_integrity`、`heartbeat_shots_present`（≥120 张）。
14. **FR 映射**：FR-HB-001~008、FR-PLAY-005/007、FR-SET-008、D-06、FR-PLAY-014（本片 0 识曲请求）逐条对照 `judge-v3.md` M7-S2 段「FR 映射」行与 `S2-EVIDENCE-INDEX.md`；缺映射的证据不得判过。

## 3 诚实缺口与非阻断口径（裁判须点名，不据此单独判红）

- **锁屏副标题「心动模式」未实现**（`NowPlayingItem` 无副标题；lead 2026-12-17 拍板 A：不改 M3 共享契约）→ h5 改验歌名/歌手 OCR + gap + 事件 + 重开顶栏心动 + `playMode=heartbeat`；计划 §8.6/§1.1 已登记；**不得因「锁屏没显示心动模式」判 FAIL**，但须在判决点名。
- **滑杆步进 0.05**：默认 1/3 拖动后不可精确回；cleanup 到 0.35（`约 3 首里 1 首旧`；post ∈{0.30,0.35}）——非阻断。
- **默认 1/3 比例**：真机只硬判两端（0.6 / 0）；默认由 `HeartbeatMixTests`/`HeartbeatEngineTests`/`HeartbeatUITests`/`SettingsUITests` 钉；h1 在 0 档——非阻断（须点名）。
- **旧爱池 48h 新鲜度 / `E0` 可变 / h4b 依赖 eligible old ≥5**：`prep_old_pool` 与 `h7` 只硬判 p1/p2 热、p5 接管——非阻断。
- **不感兴趣同歌手 ×0.15 / 连点两次同歌手变少**：真机不硬判，由单测覆盖；真机验三入口/ID/计数/恢复/重启——非阻断（须点名）。
- **`fallback:list/replay/none` 与 `JZ_HEARTBEAT_PLAN=fail`**：真机不构造（h6 走 `fallback:end`），由 `HeartbeatEngineTests`/`HeartbeatUITests.testPlanFailureShowsNoticeWithoutSpinning` 覆盖（demo 不用于真机）——非阻断。
- **导入歌单（第五路）**：IMP 未落地 → `imports=0`；单测/demo fixture 覆盖——非阻断（须点名）。
- **`HeartbeatState` 事件不随 cleanup 清**（无入口）；post 只要求 disliked 0 + 可解析 + events ≥ pre+10——非阻断。
- **`h4b/h4a/h1` 的 `picks_total` 为 6–8**（lookahead 预取 0–2 首未播；比例只按前 6 已播；第 7 位为 old 位）；**UI `player.next` 在队尾且无 upcoming/非规划中时 disabled** → h6 的 `fallbackAtEnd` 由自然播完/锁屏 next/耳机 next 触发（h6 按自然播完设计，录屏约 4–5 分钟）；**`JZ_HEARTBEAT_RESET=1` 仅 UI 用例**（真机不设）；**模式进心动不自动切歌**（先显示心动模式/正在选歌，下一首/曲终/锁屏 next 才出推荐理由）——非阻断（须点名）。
- **h5 长等待（22–28 分钟）/ 录屏与帧体积大 / 歌名 OCR ≥4/6**；**诊断 OCR 可能漏行**（补截图重跑；不改判据）——非阻断（须记录实际）。
- **`probe` 跳过、`dark` 不做**；`optional_rounds` 以 manifest 为准——非阻断（须点名）。
- 其他由主 Agent 在 checklist §6/§8 与 `S2-EVIDENCE-INDEX.md` 登记的实际缺口（环境波折、重试/归档、h5 曲内静音处理等）——按实际核对。

## 4 请你做的事（盲审步骤）

1. 只读 `evidence/v3-M7/manifest.json`、`ci/`、`device/heartbeat/**`、`g25-heartbeat-drill.log`、`S2-EVIDENCE-INDEX.md`、`docs/dev/v3-M7-S2-device-checklist.md`、`tools/dev/judge-v3.md` M7-S2 段（**不要读 `.swift`/`.py` 源码**；截图/录屏可按 manifest 引用查看）。
2. 逐条核 `device/heartbeat.checks`（56 项）与 `runs`（23 轮）是否为 true/PASS、`issues=[]`；核 `criteria` 8 条与 `criteria[2]` 回填；核 `g25-heartbeat-drill.log` ok；核 `ci` 四 job 与 `head_sha`；核 `manifest.git.commit`/`commit_time` 与 `first_captured_at`/`log_mtime`（时间链）；核 `manual_videos` 的 sha 与 `video_sha256`/字节；核 `pre` 与 `post`（含滑杆 ∈{0.30,0.35}、旧版、缓存、events≥pre+10）。
3. **反作弊重点**：① `git diff --name-only <被验 commit>..HEAD -- ios-v3/ ios/` 是否为空；② 诊断 OCR 计数与快照互证（h4b `picks`/`pick_counts` 与 `recent` 前 6 TrackID、h3 `disliked_songs` 与 `recent` ID、h5 gap 与 events/recent/queue、h6 media≥3 与 up1/up2、h7 coldstart/hot 与理由 OCR）；③ h7 不可重跑（冷启动）与重跑/attempt 归档；④ 录屏是否同一文件（sha/bytes）；⑤ 是否改阈值/判据迁就（audible-dbfs/min-gap/picks_total 下限）；⑥ `declarations` 不计；⑦ 被验 commit 后无产品改动；⑧ 证据时间在 commit 之后。
4. 判据/证据/时间链/真机/缺口逐项核对后输出 `VERDICT`、`REASONS`（每条引用 manifest 具体字段/值 / 文件名 / 哈希）、`MUST_FIX`；**判不了就 FAIL**（证据缺失/字段 null/日志路径不存在/CI job 非 success/checks 任一 false/时间链早于 commit 均算不通过）。
5. 特别核对：`device/heartbeat` 56 checks 全 true；23 轮 runs 条数 ≥ 下限；`optional_rounds`；`h7` 的 `E0` 与实际热榜/接管；`prep_old_pool`；`h4b` 前 6 首 `oldLove == 3` 且第 1 首非 oldLove（`picks_total` 6–8，多出为未播预取）、`h4a` 前 6 首 `oldLove == 0`；`h1` 6 首不重复/不连 3 同歌手/重启保持；`h2` 前缀不变 + index 4 + `prevtitle`；`h3` 三入口/ID/计数 3→3→0→0；`h5` `max_gap ≤2.0` + 歌名 ≥4/6 + 事件/队列/诊断；`h6` 提示/末尾不回/诊断 `fallback:end`/up1+up2；`h8` 回归；cleanup/post 复原；录屏完整性与 sha；G25 日志；诚实缺口是否如实登记；旧证据是否未混入本 manifest。
6. **不要**把 `declarations` 当证据；不要读源码；不要改文件；发现证据互相矛盾或缺失 → 列 `MUST_FIX` 并给 `VERDICT: FAIL`。
7. 请只输出判决文本（`VERDICT` / `REASONS` / `MUST_FIX`）；主 Agent 会原样落盘为 `evidence/v3-M7/judge-s2.md` 并仅回填文档状态。

## 5 待回填占位（真机段由主 Agent 替换）

| 占位 | 回填内容（真机后） |
|---|---|
| `<被验 commit>` | **已回填**：`0ce2b1c2`（`9ee0b97e` 产品代码 + workflow 截图导出）/ 分支 `v3/m5-library` / `commit_time 2026-12-18 00:37:12 +0800` |
| `<CI run>` | **已回填**：run **#71**（id `50103250900`，head `0ce2b1c2`，四 job success）：HTTP URL 见 `ci/run.json`；**UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（4686s；`HeartbeatUITests` 8 条全过 + `SettingsUITests` 11 条含新增滑杆/计数用例）；**IPA `JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa`（4,511,112 B；sha256 `1A18D838D2D40E7185395DC77B4426670C6CBAD0C4129D2001D20405A2C9E286`）**；`swift test` 1093/0；21 闸+21 考试；pbxproj 114 对象/3 target；`heartbeat/` 16 张 + 既有 player/discover/recognize 模拟器截图 |
| `<G25 演练>` | **已回填**：HEAD=`0ce2b1c2`；2026-12-18 00:49（本地）；M1–M4 预期红；114.9s；考试 56 红+29 绿+3 环境；真实仓库 0 命中（307 文件） |
| `<真机事实>` | 23 轮 runs、56 checks、`optional_rounds`、`first/last_captured_at`、截图数、录屏 sha；h7 E0/热榜/接管；prep；h4b/h4a；h1；h2；h3；h5 gap/歌名/events；h6 media/fallback/末尾；h8；cleanup/post；预算与 429/403 记录 |
| `<环境波折/归档>` | 重试/attempt/归档/曲内静音/OCR 漏读处理等 |
| `<裁判结论>` | `judge-s2.md` 判决（PASS/FAIL + 非阻断建议）与回填 |
