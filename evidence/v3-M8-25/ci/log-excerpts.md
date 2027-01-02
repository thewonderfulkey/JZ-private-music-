# CI 日志摘要（r71 / 2.5.27 (34)）

来源：本机 `.tmp-m826/ci/`（未入库的 CI 原始日志）。以下为**逐字摘录**（同一行去重），供证据对账复核 19/21 与 2019/0 这类只出现在日志里的计数。

## verify-fast #121（run 53171831836，head 7d007fbb，success）
日志：`.tmp-m826/ci/logs-verify-7d007fb/2_logic（swift test + 测试数基线）.txt`

```text
2027-01-01T17:17:06.6860930Z Complete job name: logic（swift test + 测试数基线）
2027-01-01T17:21:42.7385470Z 	 Executed 2019 tests, with 0 failures (0 unexpected) in 75.610 (75.998) seconds
2027-01-01T17:21:42.7390120Z 	 Executed 2019 tests, with 0 failures (0 unexpected) in 75.610 (76.002) seconds
2027-01-01T17:21:43.0156880Z 执行 2019 条测试（基线 1964
```

注：本次 CI 运行时 `tools/dev/test_baseline.txt` 的 min_tests 仍是 1964（2019 基线在之后的文档提交里写入）；实际执行 2019/0。

## ui-targeted #108（run 53171590617，head 1df36063，failure 19/21）
日志：`.tmp-m826/ci/logs-ui-1df3606/ui-targeted（受影响子集）/6_UI 测试（受影响子集；环境失败自动重试一次）.txt`

```text
2027-01-01T17:44:47.0780590Z /Users/runner/work/JZ-private-music-/JZ-private-music-/ios-v3/UITests/PlayerUITests.swift:566: error: -[JZMusicHelperUITests.PlayerUITests testShareSongDownloadedUsesExistingDirectly] : XCTAssertTrue failed - 分享面板没打开
2027-01-01T17:44:49.6082370Z Test Case '-[JZMusicHelperUITests.PlayerUITests testShareSongDownloadedUsesExistingDirectly]' failed (149.426 seconds).
2027-01-01T17:49:32.2331450Z 	 Executed 12 tests, with 2 failures (0 unexpected) in 1276.148 (1276.156) seconds
2027-01-01T17:55:58.2988620Z 	 Executed 21 tests, with 2 failures (0 unexpected) in 1662.271 (1662.287) seconds
2027-01-01T17:55:58.4251800Z 	 Executed 21 tests, with 2 failures (0 unexpected) in 1662.271 (1662.289) seconds
2027-01-01T17:57:18.3558870Z /Users/runner/work/JZ-private-music-/JZ-private-music-/ios-v3/UITests/PlayerUITests.swift:566: error: -[JZMusicHelperUITests.PlayerUITests testShareCardPreviewGeneratesAndSends] : XCTAssertTrue failed - 分享面板没打开
2027-01-01T17:57:18.3563440Z Test Case '-[JZMusicHelperUITests.PlayerUITests testShareCardPreviewGeneratesAndSends]' failed (84.117 seconds).
2027-01-01T17:57:18.3567460Z /Users/runner/work/JZ-private-music-/JZ-private-music-/ios-v3/UITests/PlayerUITests.swift:566: error: -[JZMusicHelperUITests.PlayerUITests testShareSongDownloadedUsesExistingDirectly] : XCTAssertTrue failed - 分享面板没打开
2027-01-01T17:57:18.3570380Z Test Case '-[JZMusicHelperUITests.PlayerUITests testShareSongDownloadedUsesExistingDirectly]' failed (149.426 seconds).
2027-01-01T17:57:18.3572860Z 	 Executed 12 tests, with 2 failures (0 unexpected) in 1276.148 (1276.156) seconds
2027-01-01T17:57:18.3582860Z 	 Executed 21 tests, with 2 failures (0 unexpected) in 1662.271 (1662.287) seconds
2027-01-01T17:57:18.3585750Z 	 Executed 21 tests, with 2 failures (0 unexpected) in 1662.271 (1662.289) seconds
```

## ui-targeted #109 定向重跑（run 53177096257，head fd456d6b，success 2/0）
日志：`.tmp-m826/ci/logs-ui-rerun/ui-targeted（受影响子集）/6_UI 测试（受影响子集；环境失败自动重试一次）.txt`

```text
2027-01-01T18:22:45.0683580Z 	 Executed 2 tests, with 0 failures (0 unexpected) in 347.063 (347.065) seconds
2027-01-01T18:22:45.5027280Z 	 Executed 2 tests, with 0 failures (0 unexpected) in 347.063 (347.068) seconds
2027-01-01T18:22:45.7523550Z 	 Executed 2 tests, with 0 failures (0 unexpected) in 347.063 (347.071) seconds
2027-01-01T18:22:48.2653360Z ** TEST SUCCEEDED **
```
