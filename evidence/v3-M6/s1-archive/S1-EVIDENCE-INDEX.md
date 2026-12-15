# M6 片 1 证据索引（v3-M6）

> 仅导航；判决看 `manifest.json` 与 `tools/dev/judge-v3.md` 的 M6 段。

- 被验代码：`6f5251e4`（含 `URLSessionHTTPClient` 禁 URLCache、`DiscoverUITests` 离线断言修复）；代码提交时间 2026-12-15T15:07:47+08:00
- CI：run #56（`49485243455`），四 job 全 success，head_sha=`6f5251e4…`
- 证据清单：`evidence/v3-M6/manifest.json`（`--code-sha 6f5251e4`）
- 裁判请求：`judge-s1-request.md`；裁判判决：`judge-s1.md`
- 真机清单：`docs/dev/v3-M6-S1-device-checklist.md`；计划：`docs/dev/v3-M6-plan.md`；追溯：`docs/requirements/FR-TRACE.md`（M6 段）

## criteria（manifest 中全部 ok=true）

| criteria | 关键值 |
|---|---|
| local-verify.txt | 判据全过；18 闸 + 18 考试 + 673 tests / 0 failures |
| gates.txt | 18 道闸 + 18 场考试全绿；pbxproj 91 对象 / 3 target |
| swift-test.txt | executed=673 / failures=0 |
| build/a1-drill-result.log | A-1 演练通过 |
| build/v3-uitest.log | 53 tests / 0 failures / TEST SUCCEEDED |
| device/discover | checks 全 true；16 轮 PASS；436 张截图 |
| ci | run #56 四 job success，head_sha=6f5251e4… |

## 真机轮次（device/discover）

| 轮 | 形式 | manifest | 关键证据 |
|---|---|---|---|
| pre | 快照 | — | `pre/snapshot.json`：无 discover/images/url_cache；收藏 1、最近 0、搜索 0、外观 system、旧版 688 首 |
| probe | 自动 | 8/8 PASS | `probe/*.png`（校准；点热歌榜第 8 首《如愿》播放） |
| d1 | 手动录屏 | 14/14 PASS | `manual/D1.mp4`、`d1/manual-report.json`（expect4 命中 / forbid9 零命中）、`d1/snapshot.json`（无缓存写入） |
| d2 | 自动 | 16/16 PASS | `d2/snapshot.json`：四 section 今日 30/100/100/30；images=32；**url_cache.exists=false** |
| d3 | 自动（含录屏） | 5/5 PASS | `d3/snapshot.json` 与 d2 sha/savedAt 逐项相等；`d3/frames/t000s.jpg` 首帧有内容（`d3/first-frame.json`） |
| d3b | 手动录屏 | 6/6 PASS | `manual/D3B.mp4`、`d3b/manual-report.json`、`d3b/snapshot.json`（sha 等于 d2） |
| d4 | 自动 | 5/5 PASS | `d4/before.json`、`d4/after.json`（四块 savedAt 均变、条数不变） |
| d4b | 手动录屏 | 5/5 PASS | `manual/D4B.mp4`、`d4b/manual-report.json`、`d4b/snapshot.json`（sha 等于 d4-after） |
| d5 | 改写+手动+自动 | rewrite ok；offline 5/5；online 5/5 | `d5/rewrite.json`、`d5_offline/snapshot.json`（day=2026-12-14、sha=new_sha256）、`manual/D5-offline.mp4`、`d5_online/snapshot.json`（day=2026-12-15、savedAt/sha 全变） |
| d6 | 自动 | 12/12 PASS | `d6/source-compare-kuwoHot.json`（order_equal / compared=100 / mismatch=0）、`d6/cache-section-kuwoHot.json` |
| d7 | 自动 | 11/11 PASS | `d7/source-compare-latest.json`（order_equal / compared=100 / mismatch=0）、`d7/cache-section-newReleases.json` |
| d8 | 自动 | 31/31 PASS | `d8/snapshot.json`（`square-new-p1.json` + `playlist-*.json`）；截图含热门/最新/滚动后/详情/定位/播放器/队列/无匹配 |
| d9 | 自动 | 29/29 PASS | `d9/snapshot.json`（5 分类 + `artists-all-Z-p1.json` + `artist-*`）；`d9/z-prefix-check.json`（30/30 拼音 Z / Zyboy）；截图含 Z 高亮 |
| d10 | 自动 | 18/18 PASS | `d10/snapshot.json`（recent=0、search=1('love')、收藏未动）；搜索「love」→ 合并80条/去重9条 |
| d11 | 自动 | 18/18 PASS | `d11/snapshot.json`（appearance=system、收藏保留） |
| cleanup | 自动 | 9/9 PASS | `cleanup/clean-cache.json`（ok、删 284 项）、`post/snapshot.json`（缓存全空、最近/搜索 0、收藏/旧版未动、外观 system） |
| source | 只读 2 次 | meta ok | `source/kuwoHot-raw.json` + meta、`source/latest-raw.json` + meta |

## 手动轮的 manifest

机主录屏在飞行模式下完成（USB 断开），Agent 用 `tools/dev/discover_manual_verify.py` 抽帧 OCR 并把 expect/forbid 结果写成与自动轮同结构的 `<轮>/manifest.json`（`manual.video` + `manual.expect:*` + `manual.forbid:*`）；视频在 `device/discover/manual/`，报告 `<轮>/manual-report.json`。

## 诚实备注（详见 `notes/` 与 judge 请求）

- `notes/cache-db-after-playback.txt`：D2 快照时无 `Cache.db`；播放后出现的 `Cache.db` 只有 3 条专辑封面（NowPlayingCenter 的 `URLSession.shared`），不含发现接口响应。
- `notes/auto-rescue-search-history.txt`：`SearchRescue` 复用带历史的 `SearchEngine`，播放取流兜底会把「歌名 歌手」写进搜索历史（本轮 16:30:45「如愿 王菲」）；M2/M3 遗留，D10 前已清，登记后续修。
- 「没有更多了」真机不可达（9095 张≈304 页）→ 模拟器 `testSquareSwitchSortAndLoadToEnd`（total=75）；「已载入 100 首 / 共 N 首」真机现场歌单 ≤100 首显示「共 N 首」→ 模拟器 `testPlaylistDetailShowsLoadedCountAndActions`（total=120）。
- 歌手页每页实际 20 首（请求 `rn=50`）；A–Z 胶囊 OCR 不可读 → 坐标点选 Z + 缓存名单核对。
- 旧包 `f5837e5d` 的首轮真机轮次已移到 `work/m6-archive/`（不作最终证据）。
