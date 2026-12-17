# M7 片 2（心动模式）证据索引（**草稿 · 真机前**；真机后回填）

> 状态：**真机前草稿（2026-12-17）**——S2 的代码/闸/单测/UI/真机清单/场景/取证工具/entry/selftest 已就绪；**真机轮次、`manifest.json`、`judge-s2.md` 在下一段（机主接手机）完成并回填**。本文件只建 S2 索引草稿，**不动 S1 证据**（`S1-EVIDENCE-INDEX.md`、`judge-s1*.md`、`manifest.json` 属 S1，S2 不覆盖）。
> 被验代码：**`0ce2b1c2`**（分支 `v3/m5-library`；`9ee0b97e` S2 代码 + `0ce2b1c2` 仅 CI 截图导出；CI run `#71` 四 job 全绿）。被验 commit 后 `git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 为空（真机前证据提交 `d140e83d` 只在 docs/tools/evidence）。**真机前证据提交：`d140e83d`（2026-12-18 02:20）**；真机段追加提交（device/heartbeat、最终 manifest、judge-s2）在其后，送判期间冻结。
> 判据：`docs/dev/v3-M7-plan.md` §0.2 T1–T11、§1.1 S2-1~S2-14、§8；真机清单 `docs/dev/v3-M7-S2-device-checklist.md`（v1.0 真机前定稿；真机后 §8 回填）；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 2 心动…）」段；裁判请求 `judge-s2-request.md`（预设备）；追溯 `docs/requirements/FR-TRACE.md` M7 片 2 段（由 lead 回填）。
> 真机证据目录：`evidence/v3-M7/device/heartbeat/{pre,h7_cold,prep,h4,h1,h2,h3,h5,h6,h8,cleanup,post,manual}/`；g25 日志 `evidence/v3-M7/g25-heartbeat-drill.log`；成品 `manifest.json` 由真机段生成（`--code-sha <被验 commit> --device-slices heartbeat`）。

## 0 一页状态（真机前 → 真机后回填）

| 项 | 真机前（2026-12-17） | 真机后（待回填） |
|---|---|---|
| 本机 `verify.sh` | **全绿**：21 闸 + 21 考试；`swift test` **1093 / 0 failures**（基线 `tools/dev/test_baseline.txt` 933→1093，0 skip）；pbxproj **114 对象 / 3 target**（`evidence/v3-M7/{local-verify,gates,swift-test}.txt`，被验 commit `0ce2b1c2` 后重生成） | 冻结 |
| G25 闸 + 考试 + 变异演练 | 真实仓库 **0 命中**（307 Swift 文件）；考试 **56 红 + 29 绿 + 3 环境**全过；演练 **M1–M4 预期红**（`evidence/v3-M7/g25-heartbeat-drill.log`，HEAD=被验 commit 后重跑） | 冻结 |
| CI | **run #71 四 job 全绿**（id `50103250900`，head `0ce2b1c2`，run https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50103250900）：gates ✅ / logic ✅（1093/0，基线 1093，0 skip）/ simulator ✅（**UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED**，4686s；`HeartbeatUITests` 8 条全过、`SettingsUITests` 11 条含新增滑杆+计数用例；16 张 `heartbeat/` 模拟器关键截图）/ ipa ✅（`JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa`，4,511,112 B；sha256 `1A18D838…C9E286`；包内 13 条、含 `JZMusicHelper`/Widget/Info.plist，testzip 无坏项） | `ci/run.json`、`ci/jobs.json`、`simulator/build/v3-uitest.log`、`simulator/evidence-v3-shots/heartbeat/`、`ipa/`、`manifest-pre-device-0ce2b1c2.json` |
| CI 过程（诚实留档） | **#69**（`fa0d47c8`）：gates 绿 / logic **红**（macOS 暴露 `HeartbeatPlayRecorder` stop 与在途更新竞态）→ 修 `9ee0b97e`（started 守卫 + 确定性回归，1093/0）→ **#70** gates/logic 绿（为补心动模拟器截图导出改 workflow，被并发组取消）→ **#71**（`0ce2b1c2`）四 job 全绿。 | `ci/jobs.json`、`evidence/v3-M7/logs/`（#69 失败日志） |
| 真机前就绪（本段） | checklist v1.0；23 个 `M7_HB_*.json`（385 唯一 check id）；`device_heartbeat_evidence.py`（`--selftest` 29 PASS）；`evidence_v3.py` `device/heartbeat`（56 checks）+ g25 位 + `--device-slices heartbeat`；`m7_s2_evidence_selftest.py`（62 PASS）；`judge-v3.md` M7-S2 段；`judge-s2-request.md`（预设备）；本文件 | 冻结 |
| 真机 D-HB（23 轮 + 2 录屏） | — | 待回填：`pre → h7_cold → prep → h4/b → h4/a → h1(+relaunch) → h2 → h3(+restart/restore/restart2) → h5 → h6 → h8 → cleanup → post`；`device/heartbeat` ok、56 checks 全 true、`issues=[]`；预算实际轮次；429/403 记录 |
| 独立裁判 | — | 待回填：`judge-s2.md` 结论（PASS/FAIL + 非阻断建议） |

## 1 本段交付物（真机前就绪；2026-12-17）

| 交付物 | 路径 | 内容/数 |
|---|---|---|
| 真机清单 v1.0 | `docs/dev/v3-M7-S2-device-checklist.md` | §0 准备（pre 基线/勿扰/机主 4 类手动/数据准备/清数据冷启动/预算/固定动作/首跑校准）、§1 轮次总表、§2 各轮、§3 手动机主脚本、§4 标识/文案/诊断/Demo/TBD、§5 checks 56 项、§6 诚实限制 20 条、§7 真机前状态、§8 空回填模板 |
| mtc 场景 | `tools/dev/scenarios/mtc/M7_HB_*.json` | 23 个：`H7A/H7`、`PREP1..6`、`H4B/H4A`、`H1/H1_RELAUNCH`、`H2`、`H3/H3_RESTART/H3_RESTORE/H3_RESTART2`、`H5_SETUP/H5_DIAG`、`H6_SETUP/H6_DIAG`、`H8`、`CLEANUP`；**385 个唯一 check id**；坐标未知处 `note: TBD ...`（初值来自 S1/r8/M6 真机实测） |
| 取证工具 | `tools/dev/device_heartbeat_evidence.py` | `--snapshot-json`（settings/heartbeat/collections/imports/playback/legacy/audio/caches）、`--audio-scan-json`、`--diag-ocr-json --shots`（拼接去重 + heartbeat 事件计数）、`--gap-json --video`（RMS/gap）、`--cleanup`（只读提示）、`--selftest`（**29 PASS**） |
| evidence entry | `tools/dev/evidence_v3.py` | 新增 `device_heartbeat_entry`（**56 checks**）+ `--device-slices heartbeat` + `g25-heartbeat-drill.log` criteria 位（缺失红占位「待生成」）+ help；S1/M6 entry 未动；`criteria[2]` 仍 `swift-test.txt` |
| entry 自测 | `tools/dev/m7_s2_evidence_selftest.py` | **62 PASS**：合成夹具全绿（56 checks、23 runs、141 截图、录屏真 sha）、坏例必红（~39 例）、`main()` 合成 manifest（8 criteria、g25 位、时间链绿/红、S1 切片不混）、真实仓库 M6/S1 entry 回归 |
| 裁判模板 | `tools/dev/judge-v3.md` | 追加「判决标准（M7 片 2 心动…）」段（判据表/判断口径/反作弊点/FAIL 边界/待回填项） |
| 裁判预设备 | `evidence/v3-M7/judge-s2-request.md` | 预设备（被验 commit/CI/真机/占位待回填；不覆盖 `judge-s1*`） |
| 本索引 | `evidence/v3-M7/S2-EVIDENCE-INDEX.md` | 草稿 |

> 未生成：`manifest.json`（真机段）、`evidence/v3-M7/device/heartbeat/**`（真机段）、`judge-s2.md`（裁判）；**未改** S1 证据、`judge-s1*`、`manifest.json`、产品代码、其它工具、`mtc_runner.py`。

## 2 真机轮次与证据对照（真机后逐项回填实际值）

| 轮次（目录） | 场景 | 机主 | 证据文件 | checks | 真机实际（待回填） |
|---|---|---|---|---|---|
| `pre` | — | 清数据确认 | `pre/snapshot.json` | `pre_baseline`、`pre_no_audio_files` | 收藏=、下载=、搜索=、最近=、事件=、模式=、滑杆=、旧版 sha= |
| `h7_cold`（+`prep/`） | `M7_HB_H7A`→`M7_HB_H7` | 清数据确认 | `h7_cold/prep/manifest.json`、`before.json`、`manifest.json`、`diag-ocr.json`、`snapshot.json` | `h7_cold_precondition`、`h7_hot_cache_ready`、`h7_hot_first`、`h7_takeover`、`h7_no_fallback`、`h7_tracks_unique_diverse` | E0=、热榜 p?、接管 p?、coldstart on/off、picks_total、5 首标题/歌手 |
| `prep/p1..p6` | `M7_HB_PREP1..6` | 可选协助 | `prep/pN/manifest.json`、`prep/snapshot.json` | `prep_runs`、`prep_data_ready`、`prep_search_dated`、`prep_old_pool` | 收藏=、下载=、搜索=、eligible old=、歌手=、是否换备选 |
| `h4/b` | `M7_HB_H4B` | — | `h4/b/manifest.json`、`diag-ocr.json`、`snapshot.json` | `h4b_slider_right`、`h4b_old_love_three`、`h4b_six_unique_diverse`、`h4b_no_fallback` | oldShare=、picks_total=（6–8）、played_channels（前 6）、oldLove（前 6）=3、第 1 首=、6 首 ID/歌手、理由 OCR；`upcoming_planned` |
| `h4/a` | `M7_HB_H4A` | — | `h4/a/manifest.json`、`diag-ocr.json`、`snapshot.json` | `h4a_slider_left`、`h4a_no_old_love`、`h4a_six_unique_diverse`、`h4a_modes` | oldShare=、picks_total=（6–8）、前 6 oldLove=0、recall=、`upcoming_planned` |
| `h1` + `h1/relaunch` | `M7_HB_H1` → kill → `M7_HB_H1_RELAUNCH` | — | `h1/manifest.json`、`diag-ocr.json`、`snapshot.json`、`h1/relaunch/manifest.json`、`snapshot.json` | `h1_mode_and_reason`、`h1_six_unique_diverse`、`h1_mode_persisted` | 6 首标题/歌手/理由；重启恢复；`h1r-*` |
| `h2` | `M7_HB_H2` | — | `h2/manifest.json`、`snapshot.json`、诊断截图（留档） | `h2_queue_view`、`h2_previous`、`h2_append_only`、`h2_data_sane` | fav0=、up1=、prev=、index=、队列长度/前缀 |
| `h3` + `restart` + `restore` + `restart2` | `M7_HB_H3` → kill → `H3_RESTART` → `H3_RESTORE` → `H3_RESTART2` | — | 各 `manifest.json`、`h3/{snapshot,restart/snapshot,restore/snapshot,restart2/snapshot}.json` | `h3_strip_dislike`、`h3_more_menu_dislike`、`h3_upcoming_dislike`、`h3_disliked_songs_match`、`h3_artists_penalized`、`h3_state_deltas`、`h3_settings_count`、`h3_restart_keeps`、`h3_restore_clears`、`h3_restart_after_restore` | t0/t1/t2、u0/u1、disliked、计数 3→3→0→0 |
| `h5`（`setup`/`diag`/`manual`） | `M7_HB_H5_SETUP` → 机主锁屏录屏 → `M7_HB_H5_DIAG` | **锁屏+录屏** | `h5/setup/{manifest,snapshot}.json`、`h5/diag/manifest.json`、`diag-ocr.json`、`snapshot.json`、`manual-report.json`、`gap-report.json`、`manual/H5.mov`（+`audio-envelope.txt` 可选） | `h5_gap_normal`、`h5_manual_titles`、`h5_events_and_append`、`h5_diag`、`h5_data_sane` | 录屏时长/大小/sha；gaps/max_gap/segments；歌名命中 ?/6；events/recent/index 增量；picks；fallback=0 |
| `h6`（`setup`/`diag`/`manual`） | `M7_HB_H6_SETUP` → 机主飞行+录屏（下一首×2 + 等末首自然播完 ≈4–5 分钟）→ `M7_HB_H6_DIAG` | **飞行+录屏** | `h6/setup/manifest.json`、`h6/before.json`、`h6/diag/manifest.json`、`diag-ocr.json`、`snapshot.json`、`manual-report.json`、`gap-report.json`、`manual/H6.mov` | `h6_prefetch_ready`、`h6_manual_fallback_notice`、`h6_offline_prefetch_played`、`h6_tail_no_wrap`、`h6_diag_fallback`、`h6_gap_audible`、`h6_data_sane` | media=、up1/up2=、fallback 计数、index/position/item_count、events 增量（+2/+3）、录屏 expect/forbid 帧数（`--step 2.0 --max-frames 240`） |
| `h8` | `M7_HB_H8` | — | `h8/manifest.json`、`snapshot.json` | `h8_regression`、`h8_data_sane` | 22 判据；暂停 position |
| `cleanup` + `post` | `M7_HB_CLEANUP` → kill → clean-cache → 快照 | 清数据确认 | `cleanup/manifest.json`、`clean-cache.json`、`post/snapshot.json` | `cleanup_actions`、`cleanup_post_restored`、`manual_videos_present`、`manual_video_integrity`、`heartbeat_shots_present` | 收藏=、下载=、搜索/最近/识曲=、滑杆=、缓存=、events=、旧版=；录屏 sha 一致；截图数 |

> 合计 23 个 runs、56 项 checks（含 1 个 entry 外的 `g25-heartbeat-drill.log` criteria）；与 §0 清单 §5 一一对应。

## 3 真机后回填清单（主 Agent）

1. `manifest.json`：`--code-sha <被验 commit> --device-slices heartbeat --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json`；确认 criteria 8 条（含 `g25-heartbeat-drill.log` ok、`device/heartbeat` ok）、`device/heartbeat.checks` 56 项全 true、`issues=[]`、`first_captured_at ≥ commit_time`。
2. 本索引 §0/§2 全部「待回填」替换为实测；`checklist §7/§8` 回填；`judge-s2-request.md` 占位替换；送独立裁判 → `judge-s2.md` 落盘。
3. 计划状态行/`FR-TRACE.md` M7 片 2 段/架构 §4.14/§5.11/§6.2/`work/` 交接（lead 负责）；证据提交在代码之后；送判期间证据冻结。
4. 环境波折/重试归档（attempt 目录）、h5 曲内静音与歌名 OCR 漏认处理、诊断 OCR 漏读处理、预算实际轮次与 429/403 记录 → 写入 checklist §8 与本索引附录。
