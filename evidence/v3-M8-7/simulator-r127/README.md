# run #127 simulator 证据（head `013bac30`，attempt 2）

> 主工作流 **run #127**（id `51337111541`，attempt 2，head `013bac308e54f6ca930f0818094357e3f225c6ae`）的 simulator job（id `158623632463`）。
> job：2026-12-23 13:30:55Z → 15:34:40Z（123m45s，含模拟器启动/编译/A-1 演练/UI 测试/截图导出/上传）。
> UI 测试：`Test Suite 'All tests'` 13:43:55Z → 15:32:27Z，**Executed 150 tests, with 0 failures (0 unexpected) in 6511.626s**；0 failed / 0 skipped。

## 分套件（全部 passed）

| 套件 | 条数 |
|---|---:|
| DiscoverUITests | 44 |
| DownloadsUITests | 17 |
| FavoritesScrollMemoryUITests | 1 |
| FavoritesUITests | 10 |
| HeartbeatUITests | 8 |
| ImportMetadataUITests | 5 |
| JZMusicHelperUITests | 1 |
| PlayerUITests | 6 |
| RecognizeUITests | 12 |
| SearchFocusUITests | 7 |
| SettingsUITests | 13 |
| SleepUITests | 14 |
| SplashUITests | 3 |
| SystemSurfaceUITests | 8 |
| TuningUITests | 1 |
| **合计** | **150** |

## 原先失败的两条（run #126 148/150）已在 #127 通过

- `DownloadsUITests.testSearchAndArtistFilterAreBothRequired` → **passed**（22.524s）
- `JZMusicHelperUITests.testAllFiveTabsAreReachable` → **passed**（18.683s）

修复提交 `013bac30`：`DownloadSearchRow` 回车提交收键盘/恢复页头；空下载页保留 List 头（`screen.downloads`）；`DownloadsUITests` 断言同步。

## 归档

- `build/v3-uitest.log`（完整 xcodebuild 输出，25975 行）
- `build/v3-sim-build.log`、`build/a1-*.log`（A-1 依赖方向演练四步）
- `01-launch.png`（启动截图；其余 66 张关键截图在 Actions artifact `v3-simulator-evidence`，id `17678835618`，30 天）
- CI run/jobs：`../ci/run127-run.json`、`../ci/run127-jobs.json`
- 包：`../ipa-r127/README.md`

## 归档归属（避免把不同 attempt 混读）

- `../ci/run127-attempt1-jobs.json`：run #127 **attempt 1** 的 jobs —— gates/logic/ipa success、**simulator cancelled（runner 容量，非测试失败）**；attempt 1 整体因此标 failure。
- `../ci/run127-jobs.json`：run #127 **attempt 2**（最终四绿）的 jobs（simulator success）。
- `../ci/r126-attempt1-simulator-annotation.json`：**run #126** attempt 1 的 GitHub 注解（internal error + arm64 容量提示），不是 #127 的。

