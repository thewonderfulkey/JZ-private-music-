# 功能裁判请求（round2 · 最终候选 v2.5.21 / build 28 / r34）

> 你是独立的功能裁判：只读审查代码、测试、真机证据、CI 与文档，**按用户原话逐环找反例**。不改任何文件。
> 上一轮（round1）你判 **FAIL**：must_fix **F1**（`resolveRescue` 让在线播放也并行等全部补源候选，违反 R2.4/D-03）。修复在 `36b1613e`（F1 分流 + 单测 + G36 锚点/红例），`4ce077c8` 为 G06 把 `resolveRescue` 移到同文件 extension（actor ≤400 行）+ F1 单测改确定性断言；**当前最终候选 r34 = 2.5.21 (28) `4ce077c8`**。round1 verdict 归档在 `judge/verdict-functional-round1.json`（不要删）。请复审 F1 是否闭合，并复核 R1–R3 无回归。

## 0. 老板原话（判据唯一来源）

2026-12-29 10:17（群录屏 `12-29_100003_2197953687.mov.mov`，9s）：
1. 「在播放页点击下载弹出来的 UI 小弹窗太丑了，还是要求和底部严丝合缝连接起来不要透明，要求就是下载弹窗弹出来之后不要让我还能看见后面的东西」
2. 「录屏中正在播放的歌曲你核对一下是否真的没有无损，我们所有的音乐源中 1 个都取不到这首歌的无损版本吗？如果但凡能举出一个反例，找到了一个无损就算我们的音乐软件的 bug，需要修，这是一类问题」
3. 「当歌曲还没有下载的时候下载 tab 下载进行中就出现了这首歌，我的要求是还没有真正下载的时候不要在下载 tab 展现，只有开始下载过程中或者下载完成了才可以展现」

11:2x 追加：弹窗「像多歌手选择一样的，半遮盖，然后底部严丝合缝的，面板本身是不透明的」；三档按钮「重新设计重新排版」。
需求：`docs/requirements/2026-12-29-下载弹窗与无损及下载列表反馈.md`（R1–R3）；计划：`docs/dev/v3-M8-21-plan.md`。

## 1. 候选与变更

- 最终包 **r34 = 2.5.21 (28)**，产品提交 **`4ce077c8`**；IPA `evidence/v3-M8-21/ipa/JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`（6,983,910 B，sha256 `6fc55871…`，audit 16/16）。
- 提交链：`cb23c00b` → `891a33f2` → `78521f5e` → `e1241f1b` → `c2712b01`（r32）→ `36b1613e`（F1）→ `4ce077c8`（G06 拆 extension）。
- F1 修复细节：`StreamEngine.resolve` 第 5 步按 `upgradeForRequestedQuality` 分流——在线播放按 `SearchRescue` 顺序逐个 `resolveParallel`，首个成功即 `return resolved(stage:"rescue")`（不等其余补源腿）；下载选档才调用 `resolveRescue`（并行全量补源 + `QualityPicker.best`，内部 `requireSatisfying: true`）。
- 新增单测：`StreamEngineTests.testPlaybackRescueReturnsFirstSuccessWithoutWaitingForOtherAlternates`（慢补源 delay 2s，断言返回 netease 且慢补源 URL 未被请求）；基线 1841→1842；G36 新增锚点（`if upgradeForRequestedQuality {` / `for alternate in targets {` / `requireSatisfying: false)`）+ 红例（改成 `if true {` 必红）。

## 2. 逐条要核

1. **F1 是否闭合**：`git show 4ce077c8:ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift` 第 142–190 行与 extension；在线与下载是否真的分流；`resolveRescue` 是否只给下载链；在线多补源慢腿是否不等待（单测 + G36 红例 + 测试是否确定性、不靠计时 flaky）。
2. **R1 弹窗 v2**：`evidence/v3-M8-21/device/r30-03-panel-v2.png`（半遮盖/贴底不透明/三档分组）、`r30-04/05/06/07` 关闭路径；`DownloadEntry.swift`/`DownloadPanel.swift`；G36 T67 锚点/红例；r34 相对 r30 UI 代码未变。
3. **R2 无损取档**：r32 真机 FLAC 证据（`r32-02/03/04/05`、`r32-06-diag-viewer.png`、`device-downloads-r32-lossless-completed.json`、`r32-flac-verify.txt`）；`StreamEngine` 三根因链（跨平台补源、缓存档位、`requireSatisfying` 前 3 候选不足继续验剩余）；G36 T68 锚点/红例；单测。**透明记录**：r34（最终包）13:40–13:46 真机重验无损时上游 gdstudio 返回 HTTP 521（`device/r34-upstream-outage.txt`、`device-downloads-r34-upstream521-high.json`）；r34 相对 r32 的 diff 只改在线补源分流（F1）与 G06 文件组织，下载路径逐行等价。请判断这是 residual 还是 must_fix 并说明依据。
4. **R3 下载 Tab**：`r30-13/19/20/21/22`；`DownloadGroup.group(for:)`/`DownloadListQuery`/`DownloadModel`/`DownloadsScreen`；`DownloadStatus.isActive` 不变。
5. **回归 / 结构**：4 入口共享 `DownloadPanel`；在线播放口径（D-03）未被 F1 修回退；无第二套判断/常量/单首特判/临时方案；G06 拆 extension 是否只为满足 400 行、无行为变化。
6. **文档/声明一致性**：README/QUICKSTART/RELEASE/FAQ/CHANGELOG/plan/evidence README 是否切到 r34/2.5.21 (28)/4ce077c8/6,983,910 B/sha/verify #75/ipa #34/UI #77；r34 上游 521 是否如实写明（不得把 r34 写成真机无损通过，也不得把 r32 证据冒名 r34）；UI #77 在 head c2712b01 上跑（UI 代码同 4ce077c8）是否如实标注。

## 3. 输出格式（只输出 JSON）

```json
{
  "role": "functional",
  "round": "v3-M8-21-final-round2",
  "verdict": "PASS" 或 "FAIL",
  "must_fix": [{"id": "F2", "issue": "...", "evidence": "..."}],
  "checked": ["F1 closure...", "R1...", "R2...", "R3...", "regression..."],
  "notes": "一句话总结"
}
```
FAIL 时 must_fix 至少 1 条；PASS 时 must_fix 必须为空数组。
