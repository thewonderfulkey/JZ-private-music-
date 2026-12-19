# run #80 attempt 1 失败证据（保留，不隐藏）

- 被验 commit：`863abb7a`（`863abb7a91ca77eb4a2a40c16132c3ffbd7b1e68`）；run **#80**（id `50469953589`，attempt 1）。
- 结果：gates ✅ / logic ✅ / ipa ✅ / **simulator ❌**；UI `Executed 115 tests, with 1 failure`（4817.4s）。
- 唯一失败：既有 `DiscoverUITests.testBannerCardOpensNeteasePlaylist`（`DiscoverUITests.swift:917`）——
  读到「Demo 网易精选 001，第 1 张，共 3 张」后点按，实际开到「Demo 网易歌单 002」：
  3 卡 Banner 4s 自动轮播在「读 label → 点按」之间切页（测试竞态；产品 Banner 代码本轮零改动）。
- 同轮 **8 条 `SystemSurfaceUITests` 全过**、`SettingsUITests` 扩 About 全过、其余 106 条既有 UI 全过（共 114/115 通过）。
- 处置：`ab0d0f40` 仅改 `DiscoverUITests.testBannerCardOpensNeteasePlaylist` 为单张模式（`JZ_DISCOVER_BANNER_SINGLE=1`）消除 4s 窗口依赖；
  三卡轮播/页码/单张不轮播仍由同文件 `testBannerAutoAdvancesAndSingleStays` 覆盖；产品代码零改动。run **#81**（`ab0d0f40`）为最终被验 run。
- 本目录文件：`run.json`/`jobs.json`（run #80 原始）、`v3-uitest.log`（run #80 的 UI 原始日志，1.29 MB；含失败行与 115/1 结果）。
- 本目录在 `ci/run80-failure/` 子目录：`evidence_m8.py` 只读 `ci/{run,jobs}.json`（最终 run #81），不会把它当最终 CI。
