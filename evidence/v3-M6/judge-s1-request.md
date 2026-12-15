# M6 片 1（发现页内核 + 酷我/本地纵切 + 图片管线）独立裁判请求

- 被验代码：`6f5251e4`（分支 `v3/m5-library`；含 `URLSessionHTTPClient` 禁 URLCache 与 `DiscoverUITests` 离线断言修复；其后只有测试场景/工具/文档/证据提交）
- 证据包：`evidence/v3-M6/manifest.json`（由 `tools/dev/evidence_v3.py --round v3-M6 --code-sha 6f5251e4 --ci-run-json evidence/v3-M6/ci/run.json --ci-jobs-json evidence/v3-M6/ci/jobs.json` 生成）
- 判据口径：`docs/dev/v3-M6-plan.md` §1（S1-1…S1-17）与 §0.1；真机清单 `docs/dev/v3-M6-S1-device-checklist.md`；判决标准 `tools/dev/judge-v3.md` 的「判决标准（M6 片 1 …）」段；需求唯一源 `docs/requirements/2026-12-12-iOS重写-需求文档.md`（FR-HOME-001~014）
- 可核对材料（均只读）：`manifest.json`、`ci/run.json`、`ci/jobs.json`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`device/discover/**`、`S1-EVIDENCE-INDEX.md`（仅导航）、`notes/*.txt`
- 规则：不改任何文件；不读产品源码；不信 `declarations`；只看 manifest 中的 facts、CI、日志/截图哈希互证；证据缺失或时间顺序不对判 FAIL。

## 需要核对的判据链

1. **本机判据**：`criteria[id=local-verify.txt].ok=true` 且含 `判据全过`；`gates.txt` ok：**18 道闸 + 18 场考试**全绿（含 **G22 发现第二源**），pbxproj 通过；`swift-test.txt`：`executed=673`、`failures=0`。
2. **CI**：`ci.ok=true`，run #56（`49485243455`），四个 job（gates/logic/simulator/ipa）全 success，`head_sha=6f5251e48cd427a2ece8346714f24b2ecfaa2846`；`build/a1-drill-result.log` ok；`build/v3-uitest.log` ok：**53 tests / 0 failures**、`TEST SUCCEEDED`，含 `DiscoverUITests` 16 条（含 `testOfflineShowsFailureRowsAndNoFakeRows`、`testSquareSwitchSortAndLoadToEnd`、`testArtistDirectorySwitchesCategoriesAndLetter`、`testArtistDetailLoadsMoreAndPlays`、`testPlaylistDetailShowsLoadedCountAndActions`）。
3. **真机**：`criteria[id=device/discover].ok=true`，且 `.checks` 全 true（pre/d1/d2 无 `discover/images/url_cache`；d2 四 section 今日 30/100/100/30 + 图片 32；d3 与 d2 sha/savedAt 逐一相等；d3b 离线 sha 等于 d2；d4 四块 savedAt 均变、条数不变；d4b sha 等于 d4-after；d5 改写 day=2026-12-14 → 离线保留 day/内容 → 在线回今日、savedAt/sha 全变；d6/d7 `order_equal=true` 各 100/100；d8 有 `playlist-*`+`square-new-p1` 且全今日；d9 有 `artists-*`+`artist-*`、≥5 分类缓存、`artists-all-Z-p1.json`；d10 recent=0、search≥1、收藏未动；d11 appearance=system；cleanup/post 缓存清空、收藏/旧版未动）。16 轮 `manifest.json` verdict 全 PASS 且条数达标：probe 8 / d1 14 / d2 16 / d3 5 / d3b 6 / d4 5 / d4b 5 / d5_offline 5 / d5_online 5 / d6 12 / d7 11 / d8 31 / d9 29 / d10 18 / d11 18 / cleanup 9。截图 436 张。
4. **手动离线轮**（D1 / D3B / D4B / D5 离线）：机主开飞行模式+录屏（mp4 在 `device/discover/manual/`），Agent 用 `discover_manual_verify.py` 抽帧 OCR 核对并把 expect/forbid 结果写成与自动轮同结构的 `manifest.json`（manual.* 判据）：
   - D1：expect 发现/搜索歌曲/网络不可用/重试 均命中，9 个 forbid 0 命中；
   - D3B：expect 歌手大全/酷我热歌榜/歌单广场 命中，forbid 网络不可用/刚才没刷新成功 0 命中；
   - D4B：expect 刚才没刷新成功/歌手大全/酷我热歌榜 命中，forbid 网络不可用 0 命中；
   - D5 离线：expect 刚才没刷新成功/歌手大全/酷我热歌榜 命中，forbid 网络不可用 0 命中。
5. **判据映射（S1-1…S1-17）**：见 `docs/dev/v3-M6-plan.md` §1 与 `docs/requirements/FR-TRACE.md` 的 M6 段（交付时已回填 PASS/缺口）。
6. **必须点名的诚实缺口/更正**（不据此单独判红，但判决里要点名）：
   - ① S2 未做：Banner/网易热歌/网易歌单/B 站榜/我的歌单（FR-HOME-009/010 网易/012 导入后/001 完整 10 模块）；② FR-SRCH-012/013；③ 搜索歌手；④ 播放页/MiniPlayer 封面占位；⑤ 浅色 accent 青绿 vs 旧朱砂；⑥ FR-HOME-004 模拟器下拉手势未单写 U 用例（引擎单测 + 真机 D4/D4B 覆盖）；⑦ 旧版能力不继承；⑧ 真机队列精确行数由模拟器/单测钉住，真机验当前项+来源；⑨ 跨天用改缓存 day 注入；⑩ **歌单广场「没有更多了」真机不可达**（酷我最新 9095 张≈304 页）→ 真机 D8 验「滚动 10 次后出现新行」+ 截图，到底文案由模拟器夹具 `testSquareSwitchSortAndLoadToEnd`（total=75）与分页单测覆盖；⑪ **「已载入 100 首 / 共 N 首」真机未出现**（现场歌单 18/23/49 首，显示「共 N 首」）→ 由模拟器 `testPlaylistDetailShowsLoadedCountAndActions`（total=120）与单测覆盖；⑫ 无匹配态「清除搜索」按钮不专门真机取证；⑬ 歌手页每页实际 20 首（请求 rn=50；需求只要求分页加载；进度 20→40）；⑭ A–Z 字母胶囊 OCR 不可读 → D9 横滑到底坐标点选 `Z`，以高亮截图 + `artists-all-Z-p1.json` 30 个名字核对（`d9/z-prefix-check.json` ok=true）；⑮ **自动补搜污染搜索历史（M2/M3 遗留，非 M6 判据）**：`SearchRescue` 复用带 `history` 的 `SearchEngine`，播放取流兜底时 `SearchEngine.search` 把「歌名 歌手」写进搜索历史（本轮 16:30:45 实测写入「如愿 王菲」；见 `notes/auto-rescue-search-history.txt`）。D10 前已清该历史，D10 后仅 'love' 1 条；建议后续片修（结构解：自动搜不得写用户历史）并补单测；⑯ **播放后 `Cache.db` 仍会出现**：内容仅为 `NowPlayingCenter` 用 `URLSession.shared` 下载的 3 条专辑封面（`img*.kuwo.cn/star/albumcover`，见 `notes/cache-db-after-playback.txt`），**不含发现接口响应**；发现页网络层（`URLSessionHTTPClient`）已禁 URLCache，D2 快照 `url_cache.exists=false` 证明；播放子系统封面不在本片范围。
   - 计划判据更正：§4-11（S1-9 到底文案真机不可达）、§4-12（S1-10「更新时间」需求未要求/契约无字段）。
7. **收尾**：`post/snapshot.json`：`discover/images/url_cache` 全 false、最近 0、搜索 0、外观 system、收藏 `["你比从前快乐"]`、旧版 `downloads.json`（688 条 / sha / 文件数）与 pre 相等；`cleanup/clean-cache.json` ok=true（删除 284 项）。

## 需要裁判回答的

- 按 `tools/dev/judge-v3.md` 的 M6 段输出格式，给出 `VERDICT`、`REASONS`（每条引用 manifest 的具体字段/值 / 文件名/哈希）、`MUST_FIX`。
- 特别核对：manifest 时间顺序（`git.commit_time` 15:07:47+08:00 ≤ 各日志 mtime 与真机 captured_at）、CI `head_sha` 与 `manifest.git.commit` 一致、device/discover 的 `.checks` 全 true 与 runs 条数、d6/d7 `source_compare` 的 `order_equal` 与计数、d1/d3/d4b/d5 的“无缓存写入/不重写/未重取”是否有快照字节证据（sha/savedAt/day）、手动轮 OCR 证据（manual-report.json 的 expect/forbid）。
