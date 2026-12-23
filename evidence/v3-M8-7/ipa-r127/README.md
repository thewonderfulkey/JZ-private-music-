# r127 最终包（head `013bac30`）· v2.5.4 build 6

> 主工作流 **run #127**（id `51337111541`，attempt 2，head `013bac308e54f6ca930f0818094357e3f225c6ae`）**四 job 全绿**。
> 这是 2026-12-23 M8-7 的最终交付包（r125 已过期：不含 `013bac30` 的两条 CI 修复）。

## 包与身份

| 项 | 值 |
|---|---|
| 文件 | `JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa` |
| 大小 | **6,651,335 B** |
| IPA sha256 | `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2` |
| 主二进制 | `Payload/JZMusicHelper.app/JZMusicHelper`，**22,004,816 B**，sha256 `2d6cc12d5683038ba7023600fbc00d42499e34617977764e79c17f4f90fa771e` |
| 版本 | 2.5.4 / build 6（`Version.xcconfig` 单一源） |
| audit | `audit_ipa_v3` **16/16 通过**：CI `ipa-audit-ci.json` + 本机 `ipa-audit-local.json` |

## 与 r125 / fast #10 对比

- r125（`27a17d5`，已过期）：6,649,752 B，主二进制 `534cb3b489a25c49…`（21,989,752 B）→ **大小与主二进制都不同**（本包是新的）。
- fast #10（run `51337111778`，同 head `013bac30`）：6,651,309 B，主二进制 **与主 #127 逐字节一致**（`2d6cc12d…`，22,004,816 B）→ 同源代码的旁证；fast 包只用于真机走查（artifact 不发群）。

## 三道出包闸

1. **工作区干净**：`git status --short -- ios/` 为空（旧线 `ios/` 0 改动）。
2. **提交真改了 ios 源码**：`git show --stat 013bac30 -- ios-v3` 非空（`DownloadHeader.swift` +4、`DownloadsScreen.swift` 22 行、`DownloadsUITests.swift` +12 行）。
3. **包内二进制与上一版不同**：`tools/ios/check_ipa_identity.py --new …r127… --against 'evidence/v3-M8-7/ipa/out/*.ipa'` → ✅ 不同。

## run #127 四 job（attempt 2；attempt 1 的 simulator 是 runner 容量被取消，非测试失败）

| job | 结论 | 时长 |
|---|---|---|
| gates（静态闸 + 考试 + pbxproj + 旧线冻结） | success | 2m45s |
| logic（swift test 1688/0 + 适配器 + 基线） | success | 13m03s |
| simulator（150 UI / 0 失败 / 0 跳过） | success | 123m45s |
| ipa（版本/嵌入/audit 闸） | success | 13m22s |

- run: `evidence/v3-M8-7/ci/run127-run.json`；jobs: `evidence/v3-M8-7/ci/run127-jobs.json`。
- 模拟器日志：`evidence/v3-M8-7/simulator-r127/v3-uitest.log`（含原先失败的两条 `testSearchAndArtistFilterAreBothRequired`、`testAllFiveTabsAreReachable` 通过）。
- 修复内容（`013bac30`）：下载搜索回车收键盘/恢复页头；空下载页保留 List 头（`screen.downloads`）；UI 用例同步。
