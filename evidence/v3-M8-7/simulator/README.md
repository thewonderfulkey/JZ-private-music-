# CI run #125 simulator（macos-15-intel）——240min 超时，未完成

> head `27a17d5`；simulator job 2026-12-23 06:29:39 开始（本地），UI 测试 06:55:58 开始，10:29:55 被超时取消（job 10:31:55 结束，4h02m；timeout-minutes 240）。gates/logic/ipa 均成功；ipa 产物见 `../ipa/`。
> 本目录来自该 run 的 `v3-simulator-evidence` artifact：`build/v3-uitest.log`（1.18MB）、`build/v3-sim-build.log`、A-1 演练日志、截图。

## 实际结果（不是 150/0/0）

`v3-uitest.log` 末尾：`Executed 44 tests, with 3 failures (0 unexpected) in 10966.843 seconds`。

3 个失败（均在 DiscoverUITests，均为慢 runner 的计时问题）：
1. `testArtistDetailLoadsMoreAndPlays`（146.774s）：`discover.artist.progress` 在 50 行队列尾部没在 25s/22 次滑动内找到（"50 行没加载完？"）。
2. `testListLocateShowsToastWhenCurrentNotInList`（100.741s）：`toast.waitForExistence(5)` 已通过，随后读 `toast.label` 时 Toast 已按 1.8s 自动消失（`Failed to get matching snapshot: ... "toast"`）。
3. `testMyPlaylistsDetailPlaySearchLocateHeartAndDelete`（97.953s）：同上，读 Toast 文案时已消失。

随后 `DownloadsUITests.testRetryFailedRowLeavesFailedGroup` 开始，日志停在 `t = 281.90s Checking existence of "downloads.row" Button`（在 `revealRow` 的等待里）；之后 3 小时无新日志，直到 240min job 超时取消。**该测试在 r116 的 arm64 模拟器上通过，耗时 92.868s**（`evidence/v3-M8-6/ci/r116/v3-uitest.log`）。

## 对照

- r116（arm64）：simulator job 2026-12-22 11:59–14:22Z，UI 测试 12:11–14:20Z（129 min），149 tests 全过；其中 retry 用例 92.868s 通过。
- #125（macos-15-intel）：UI 测试 3.5h 只完成 44 条，且 1.8s Toast 的 `label` 查询、歌手页 50 行加载都超时；retry 用例卡在 AX 查询。**这是 Intel runner 的速度/计时问题，不是 11 条功能回归的结论**（r7 真机 11 条已逐条通过）。
- 处理：`.github/workflows/ios-v3.yml` 把 simulator 改回 `macos-15`（arm64），logic/ipa 保留 `macos-15-intel`；等待新 run（#126）四绿。最终包以新 run 产物为准（产品代码与 #125 相同：只改 CI runner，无 ios-v3 源码改动）。

## 未验/诚实标注

- #125 的 simulator **未通过**（超时取消）；不是「应该会过」。
- 上述 3 个失败在 arm64 上是否消失，要等 #126 实际结果；本文件不预先宣称通过。
- r116 的 simulator 产物说明 retry 用例在 arm64 上能过；但我们的 UI 改动（下载页头/行壳）是否会让它在 arm64 上仍卡住，必须由 #126 证明。
