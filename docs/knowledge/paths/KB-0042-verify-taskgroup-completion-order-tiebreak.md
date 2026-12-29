# KB-0042 · 并行验真按完成顺序返回 → 下载同档候选谁先返回选谁（CI logic 偶发 l2 != l1）

- **类型**：bug（并发时序 / 测试不稳定 = 真实非确定性）
- **领域**：取流 / 下载选档 / 并发
- **关键词**：偶发失败, flaky, CI logic 红, StreamEngineTests, testDownloadQualityKeepsThreeCandidateCapWhenFirstBatchMeetsRequestedTier, l2 != l1, 同档候选, 候选顺序, withTaskGroup, 完成顺序, QualityPicker.best, max(by:), 下载来源抖动, verify 保序
- **状态**：active
- **首次发现**：2026-12-29（round6 本地偶发）→ 2026-12-29 CI verify-fast #80 复现 → 2026-12-30 定位并修
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Stream/StreamEngine.swift`（`verify`）；`PlaybackFakes.swift`（FakeTransport `setDelay(_:for:)`）；`StreamEngineTests.testDownloadQualityTieKeepsCandidateOrderWhenLaterCandidateFinishesFirst`；KB-0037（下载选档跨平台补源）

## 现象（用户可观察）

- CI verify-fast 的 logic job 偶发红：`testDownloadQualityKeepsThreeCandidateCapWhenFirstBatchMeetsRequestedTier` 断言 `result.audio?.url == flacURLs[0]`，实际得到 `l2.flac`（本地 round6 同测偶发、CI #80 复现、2026-12-30 本地全量再次复现）。
- 用户侧对应风险：下载同一首歌在同一档位有多个等价候选时，最终选到哪个来源不固定（谁先验真完选谁），同一次操作重试可能换源。

## 取证（怎么确认为真）

- CI verify-fast #80 logic 日志（artifact `v3-logic-log`）：`StreamEngineTests.swift:580: XCTAssertEqual failed: ("Optional("https://x.example/l2.flac")") is not equal to ("Optional("https://x.example/l1.flac")")`，`Executed 1861 tests, with 1 failure`。
- 代码事实：`StreamEngine.verify` 原实现 `withTaskGroup(of: ResolvedAudio?.self)` 收集结果时直接按 `for await` 完成顺序 `append`；`QualityPicker.best` 用 `max { score($0) < score($1) }`，同分时保留**迭代顺序中先出现**的那条 → 完成最快的候选胜出，与候选顺序无关。
- 对照：同文件 `resolveRescue` 早已用 `withTaskGroup(of: (Int, ResolvedAudio?).self)` + `sorted { $0.0 < $1.0 }` 保序；`verify` 漏了这一步。
- 回归测试（确定性复现）：FakeTransport 对 `flacURLs[0]` 加 40ms 延迟、其余 0ms，`testDownloadQualityTieKeepsCandidateOrderWhenLaterCandidateFinishesFirst` 在修复前应红（l2 先完成）、修复后绿（l1）；本地 `StreamEngineTests` 连续 2 轮 36/36 绿，全量 1880/0。

## 根因（为什么）

- 并行结果数组的顺序 = 任务完成顺序（非确定）；而同分择优按“先出现”取最大，于是把“谁先返回”变成了选择规则。测试偶发只是症状，产品行为（下载来源）同样不确定。
- 这是把并发完成时序混进业务选择口径；项目原则：同一口径只能来自稳定输入顺序，不能来自调度时序。

## 有效解法（现在怎么做）

- `StreamEngine.verify` 收集 `(index, audio)` 后按索引排序再返回，恢复候选生成顺序；`QualityPicker.best` 同分取先出现候选 → 稳定选第 1 条。
- `PlaybackFakes.FakeTransport` 增加按 URL 延迟 `setDelay(_:for:)`；新增回归测试 `testDownloadQualityTieKeepsCandidateOrderWhenLaterCandidateFinishesFirst`（后续候选先完成仍选第 1 条）。
- 提交：`1ccf496f`（修复+测试）、`f1d3eaa8`（G06 主体行数回到 400 内）。

## 防再犯（闸 / 结构约束）

- 回归测试在 `StreamEngineTests`（每次 CI logic 都跑）；`verify.sh --core-only` 的基线只增不减（1880）。
- 口径：任何 `withTaskGroup` 汇总结果必须带索引并按输入顺序排序后再参与业务选择（`resolveRescue` 与 `verify` 同款）；禁止用“完成顺序 append”当稳定顺序。

## 检索提示（下次遇到什么先看这张）

- “CI logic 偶发失败”“本地全过 CI 红”“l2 != l1”“下载同一档换源”“同分候选”“withTaskGroup 顺序不固定” → 先看这张；先检查并发结果收集是否保序，再怀疑测试本身。
- 相关：KB-0024（候选/重试）、KB-0037（下载选档与补源）、KB-0033（候选偏好与缓存在源）。
