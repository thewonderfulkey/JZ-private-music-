# M6 片 2（Banner / 网易 / B 站 / 我的歌单 + 10 模块收口）独立裁判请求（终稿）

> 状态：**终稿（2026-12-16，真机 + 证据包已完成；裁判已出：`judge-s2.md` PASS，MUST_FIX 无）**。请求独立裁判只读证据、盲审并给出 `VERDICT / REASONS / MUST_FIX`。
> 请求方（主 Agent）未参与裁判；裁判不要读产品源码、不要改任何文件、不要相信 `declarations` 自述，只核对 manifest 的 facts、CI、日志/截图/字节证据互证。

## 1 被验对象

- **被验代码**：`71e212c8`（分支 `v3/m5-library`；`manifest.git.commit = 71e212c8`，`git.commit_time = 2026-12-15T22:19:10+08:00`）。其后只应有证据/文档/工具/场景提交；**真机阶段未改产品代码**。
- **证据包**：`evidence/v3-M6/manifest.json`（命令：`py -3.14 tools/dev/evidence_v3.py --round v3-M6 --code-sha 71e212c8 --ci-run-json evidence/v3-M6/ci/run.json --ci-jobs-json evidence/v3-M6/ci/jobs.json --device-slices discover`；`generated_at=2026-12-16T04:31:51+00:00`，mtime `2026-12-16T12:31:53+08:00`）。
- **判据口径**：`docs/dev/v3-M6-plan.md` §0.2（E1–E8）、§1.1（S2-1…S2-12）、§5.1、§6（历史停止线）；真机清单 `docs/dev/v3-M6-S2-device-checklist.md` **v1.1**（§8 真机执行结果与发现）；判决标准 `tools/dev/judge-v3.md`「判决标准（M6 片 2 …）」段；需求 `docs/requirements/2026-12-12-iOS重写-需求文档.md`（FR-HOME-001~014）；追溯 `docs/requirements/FR-TRACE.md` M6 片 2 段。
- **可核对材料（只读）**：`manifest.json`、`ci/run.json`、`ci/jobs.json`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`g23-identity-drill.log`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`simulator/evidence-v3-shots/**`、`device/discover/**`（S1 旧轮 + S2 新轮 + `manual/D15*.mov`）、`s1-archive/**`、`S2-EVIDENCE-INDEX.md`、`docs/dev/v3-M6-S2-device-checklist.md`、`docs/dev/v3-M6-plan.md`、`docs/requirements/FR-TRACE.md`。

## 2 判据链（请逐条核对 manifest 字段与证据字节）

1. **本机判据**：`criteria[id=local-verify.txt].ok=true`，含「✅ 判据全过」；`gates.txt`：**19 道闸 + 19 场考试**全绿（含 G23 B 站展示身份 + G23 考试；G22 回归仍绿）、`pbxproj 检查通过：95 个对象，3 个 target`；`swift-test.txt`：`executed=790`、`failures=0`、`min_tests=790`（基线 673→790，S2 增量 117）；`A-1` 演练通过；`g23-identity-drill.log` ok：HEAD=`71e212c8`，M1–M5 预期红 +「G23 变异演练通过」。
2. **CI（run #60）**：`ci.ok=true`；`ci.run_number=60`，`ci.head_sha=71e212c89efbb7ecda311d3c5ce53c982f5428b2` 与 `manifest.git.commit=71e212c8` 一致；四 job（gates/logic/simulator/ipa）`conclusion=success`；`simulator/build/v3-uitest.log`：**74 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（DiscoverUITests 37 条 = S1 16 更新 + S2 21 新增）；`ipa` 出 `JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`（2.5.0(1)；7 位短 sha；包内 head_sha=71e212c8 一致）；关键 16 张 S2 截图在 `simulator/evidence-v3-shots/discover/`。
3. **真机：S1 不退化**：`criteria[id=device/discover].ok=true`，39 项 checks 全 true，16 轮 verdict 全 PASS（`probe/d1/d2/d3/d3b/d4/d4b/d5_offline/d5_online/d6/d7/d8/d9/d10/d11/cleanup`）；S1 旧文件仍在、未覆盖；S1 轮次早于 S2 commit，**仅作 S1 不退化证据，不作 S2 时间链**（S1 元数据归档 `s1-archive/`）。
4. **真机：S2 发现页**：`criteria[id=device/discover-s2].ok=true`、`issues=[]`、**77 checks 全 true**（71 必选 + 已做可选 D15c 3 + D15d 3；D16b 未做不计）；15 轮 runs 全 PASS（条数见 §3）；S2 截图 514 张；`optional_rounds={"ran":["d15c","d15d","probe2"],"skipped":["d16b"]}`。
   - **s2_pre / s2_post**：pre 缓存全空（Discover/Images/URLCache 不存在），fav/legacy 基线；post 缓存全空、recent=0、search=0、fav/legacy==pre、appearance=system；`s2_cleanup/clean-cache.json.ok=true`（removed=201）。
   - **s2-source**：7 GET 一次只读全成功（5 源 meta/raw，status 200、无 429/403）；`request_count=7`；D13b 另补 1 次 `neteaseDetail` 只读（`s2-source/neteaseDetail/`）；`source_meta` 5 源在 manifest。
   - **d12（25/25）**：7 section 今日（banner 4/artists 30/new 100/kuwo 100/netease 100/bili 20/square 30）；`square-netease-p1` 30；`bili-periods-hot`+`bili-chart-<id>` 与 `section-bilibiliChart` 对齐；`url_cache=false`；源对照 `neteaseHot` 100/100、`neteasePlaylists` 30/30、`banner` 4/4 全 `ok`/`order_equal`；fav/recent/search 未动。
   - **d13a（23/23）**：网易热歌整页 100 首；`section-neteaseHot` sha 不变；源对照 100/100；recent 1、search 0、fav 不变。
   - **d13b（21/21）**：网易歌单详情 10/107 首（接口只回 10 条）；`netease-playlist-18512323217` 今日；recent 3、search 0。
   - **d13c（22/22）**：广场来源切换；网易 30/30 卡、无排序 chips/无「没有更多了」、点卡进详情；`square-netease-p1`/`section-playlistSquare` sha 不变；recent 3、search 0。
   - **d14a（30/30）**：B 站热歌 20/20、二创 30/30 源对照 `order_equal`+`fields_equal`；3 个 chart 缓存（454/457/458）；收藏临时 +1（含 B 站行）；recent 4、search 0。
   - **d14b（16/16）**：`bili-identity.json` ok：rows_checked=3、cover_scored_rows=3、title/singer/cover 全过、flip_count=0、queue 来自榜单+当前项、mini 标题；`scanned_titles=["要抱抱","雨爱","Ghost Train"]`、`historical_sample_present=true`；封面 0.856/0.806/0.847；收藏复原为 1；search 0；recent 11；section 未重写。
   - **d16（10/10）**：`banner-identity.json` ok（4/4 count/title/imageURL/playlistID）；`banner-rotation.json` ok（4 张、changed=true、changed_pixel_ratio=0.3494、mean_abs_diff=19.98）；点卡进 20 首网易歌单（`netease-playlist-2859291447` 今日）；7 section 未重写；fav/search 不变。
   - **d17（24/24）**：`d17-order-*` 全 ok（歌手大全→最近播放→最新单曲→酷我→网易→B 站→歌单广场）；`d17-recent-module` ok；我的歌单/猜你喜欢/编辑精选 0 命中；无 myPlaylists；7 section sha==d12；recent 35、search 0。
   - **d18（25/25）**：appearance=system、fav 不变、search=1、recent=35、legacy 不变；深色下发现顶/网易热歌/B 站可读；五 Tab/收藏/识曲/下载/设置/搜索键盘/`合并`（region OCR）全过；7 section 仍==d12；`d18-search-status` 首次整屏 OCR 漏认 `合并`，加 region 后重跑 PASS（截图可见「合并 80 条 · 去重 11 条」）。
   - **d15a / d15b（必选，机主录屏）**：见 §3。
   - **可选轮（D15c/D15d 已做；D16b 未做）**：见 §3/§5。
5. **判据映射（S2-1…S2-12）**：`S2-EVIDENCE-INDEX.md` §4、`docs/dev/v3-M6-plan.md` §1.1/§5.1、`FR-TRACE.md` M6 片 2 段。
6. **时间链**：S2 `git.commit_time=2026-12-15T22:19:10+08`；S2 日志（local-verify 23:41、gates 23:41、swift-test 23:41、UI 23:37、g23 23:44）与 S2 真机轮次（`captured_at` 2026-12-16 00:43:49 至 12:30，post 12:30）均晚于 commit；CI job 2026-12-15 22:19–23:35+08；S1 轮次（12-15 15:57–16:49）早于 S2 commit，仅作 S1 不退化；`manifest.generated_at=2026-12-16T04:31:51Z`、mtime 12:31:53+08。
7. **必须点名的诚实缺口/更正**（不据此单独判红，但判决必须点名）：
   - ① **D16b（Reduce Motion）未做**：`optional_rounds.skipped=["d16b"]`，真机未验；由 `BannerRulesTests.shouldAutoAdvance` + `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖；D15c/D15d 已做（9/9、7/7）。
   - ② **子行关闭按钮可见为 ×，`关闭这一行` 是 a11y 文案、不是可见文字**（`DiscoverCopy.neteasePlaylistDismiss` + `accessibilityLabel`）：v1.0 清单误写成可见文案，D15c 首次 OCR 0 命中。已改判据：`discover_manual_verify.py --vanish/--keep-after`（失败行出现→之后 ≥2 帧消失、且 `歌单广场`/`网络不可用` 仍在）；`evidence_v3` 的 `d15a_subrow_failure_row`/`d15c_subrow_close` 改判 `manual.vanish:*` + `manual.keep_after:*`；D15b forbid 改 `网易歌单暂时取不到`，stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖。**请勿把 `关闭这一行` 当 OCR 可见文案**；关闭不持久化由 D13b/快照与 UI 覆盖。
   - ③ **D15b 实际在 D18 后、cleanup 前做**（机主集中录屏）：before/snapshot 同为 recent=35/search=1，轮内不搜索/不播放；7 section sha、detail/bili 缓存集、数据前后全等；D15a 仍在 cleanup 后（缓存空/最近 0/搜索 0）。
   - ④ **`evidence_v3` 真值 bug 已在生成证据前修掉**：`d15c_no_fake_cache` 的 `not section(...)` 在真实快照 `present:false` 下误红；改 `.get("present")`，自测夹具改真实形状；修正后 77 checks 全 true。
   - ⑤ **Banner 缓存 title 为泛化「歌单」**：画面标题在图内；`banner-identity.json` 以 count/title/imageURL/playlistID + 截图证明；D12 判据只查 Banner 下方内容区（不把图内「编辑精选」当旧模块）。
   - ⑥ 其余诚实缺口：我的歌单 IMP 未排片（只验不出现；FR-HOME-012 S 级缺口）；B 站行歌词未接；下载验真时长 0；解析期无时长闸；新期当天不自动出现；B 站 seed 缓存进程内；定位不跨源；首帧时长 0/多人 `artistKeyword`；网易新歌补位不继承；网易详情失败重试/广场网易失败重试未单列 UI；真机队列精确行数由 UI/单测钉；Banner 4s 精确周期由单测/UI 钉；`FR-SRCH-012/013` 留 M9；`D13b` 补 1 次只读 `neteaseDetail`；详见清单 §6、计划 §5.1、FR-TRACE。

## 3 手动轮事实（D15a / D15b / D15c / D15d）

| 轮 | 视频 / 帧 | manifest | 关键 OCR/帧事实 | 快照 |
|---|---|---|---|---|
| `d15b` | `manual/D15B.mov` 52.9s / 36 帧 | 10/10 PASS | expect：`刚才没刷新成功` 16 帧、`Bilibili全站音乐榜` 1、`网易热歌榜` 1、`歌单广场` 5、`歌手大全` 13、`酷我热歌榜` 2；forbid：`网络不可用`/`我的歌单`/`网易歌单暂时取不到` 均 0；帧 t0480 可见各块旧内容 + stale 提示、子行只有「重试」无 ×（UI `testStaleContentKeepsBlocksWithNotice` 断言 close 不存在） | `before.json` 与 `snapshot.json`：7 section sha、detail/bili 缓存集、数据（recent 35/search 1）全等 |
| `d15d` | `manual/D15D.mov` 69.7s / 40 帧 | 7/7 PASS | expect：`Bilibili全站音乐榜` 20 帧、`网络不可用` 15、`重试` 15；forbid：`我的歌单`/`来自榜单`/`播放全部` 0；帧 t0375 可见标题+失败行+重试、`共 0 首`，无行 | 删 `bili-*` 后 section 仍在；snapshot 无 `bili-chart-*`/`bili-periods-*`；数据 35/1 未变 |
| `d15c` | `manual/D15C.mov` 77.2s / 52 帧 | 9/9 PASS | expect：`酷我热歌榜` 6、`网易歌单暂时取不到` 17、`重试` 18；vanish `网易歌单暂时取不到`：t0555 最后命中、之后 14 帧未再出现；keep-after `歌单广场` 6 帧；forbid：`Bilibili`/`我的歌单`/`猜你喜欢` 0；帧 t0315 为失败行（× 可见）、t0585 行消失且酷我卡片仍在 | D15d 已先删 `bili-*`；D15c 再删 `section-bilibiliChart` + `square-netease-p1`（`remove-cache.json` 实删 2 个）；snapshot `section-bilibiliChart` 不存在、无 `bili-*`/`square-netease-p1`、`section-playlistSquare` 仍在；数据 35/1 未变 |
| `d15a` | `manual/D15A.mov` 67.8s / 46 帧 | 17/17 PASS | expect：`发现` 37、`搜索歌曲` 36、`网络不可用` 37、`重试` 37、`网易歌单暂时取不到` 30；forbid：`Bilibili`/`我的歌单`/`猜你喜欢`/`编辑精选`/`酷我热歌榜`/`最新单曲`/`歌手大全`/`歌单广场`/`网易热歌` 全 0；vanish `网易歌单暂时取不到`：t0570 最后命中、之后 7 帧未再出现；keep-after `网络不可用` 7 帧；帧 t0135 为 5 个内容失败行 + 子行失败行（× 可见），t0585 子行消失、其余失败行仍在 | 缓存仍全空；数据==pre（recent 0/search 0/fav `["你比从前快乐"]`/appearance system/legacy 同）；`s2_post` 同 |

- 录制、抽帧与 OCR 都在证据目录：`d15a/before.json`、`d15a/snapshot.json`、`d15a/manual-report.json`（含 `vanish`/`keep_after`/`ocr` 全文）、`d15a/frames/t*.png`（46 帧）；d15b 36 帧；d15c 52 帧；d15d 40 帧。
- 手动轮视频由机主经飞书群发出，主 Agent 用 `tools/notify/lark_fetch_media.py` 下载；`manual-report.json` 的 `video_bytes` 与文件实长一致（D15B 14304994、D15D 10899274、D15C 20127068、D15A 10101812）。

## 4 需要裁判回答的

- 按 `tools/dev/judge-v3.md` M6 片 2 输出格式：`VERDICT`、`REASONS`（每条引用 manifest 具体字段/值 / 文件名 / 哈希）、`MUST_FIX`。
- 特别核对：manifest 时间顺序与 `head_sha`；`device/discover` 39 checks 仍 true；`device/discover-s2` 77 checks 全 true 与 runs 条数；源对照 `order_equal`/`fields_equal`；`bili-identity.json`（flip_count=0、行↔播放页/队列/MiniPlayer/封面、search 不增）；D16 Banner 轮播/身份；D15a/D15b/D15c/D15d 手动轮 OCR + vanish/keep_after + 快照；`g23` 红证与 G23 闸/考试；D16b 未做是否如实登记。
- **不要**把 `关闭这一行` 当可见文案；关闭生效看 `manual.vanish:*` + `manual.keep_after:*` + 帧 PNG。
