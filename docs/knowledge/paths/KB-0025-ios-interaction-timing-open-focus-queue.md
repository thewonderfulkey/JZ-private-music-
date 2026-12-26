# KB-0025 · iOS 交互时序三则：点行立即开播放页（别等起播副作用）、搜索页等转场结束再聚焦、队列打开后当前曲居中

- **类型**：solution
- **领域**：播放页 / 搜索 / 下载页 / SwiftUI / UIKit 转场
- **关键词**：点击反馈显示两次, 两次才弹播放页, 进播放页慢, 延迟开页, 亮带结束还没开, PlayerModel.play, openPlayer, starter.play, 发现页点搜索框卡, 搜索框卡顿, 卡一下, 自动聚焦抢键盘, Task.yield, transitionCoordinator, jzOnTransitionCompleted, TransitionCompletion, 0.45s 兜底, navigationFocusFallbackSeconds, 播放列表从头显示, 当前歌曲居中, ScrollViewReader, scrollTo, anchor center, QueueSheet
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：修复见 `docs/dev/v3-M8-12-plan.md` T13/T14/T17；`JZFeatures/Player/PlayerModel.swift`、`Player/QueueSheet.swift`、`Search/SearchScreen.swift`；`JZUI/TransitionCompletion.swift`（新）、`JZCore/Policies/VisualPolicies.swift`（`navigationFocusFallbackSeconds`）；测试 `DownloadsUITests.testTappingCompletedRowAutoOpensPlayer`、`SearchFocusUITests.testReentryClearsPreviousQueryAndAutoFocusesKeyboard`、`SearchFocusUITests.testKeyboardSurvivesEveryCharacter`；闸 G36 R13；KB-0001（亮带真实时间驱动）、KB-0006（真机逐帧取证）

## 现象（用户可观察）

- **T13**：下载 Tab 点已完成行，点击亮带出现一次（0.30s）后播放页迟迟不弹（真机约 1.0–1.2s）；用户以为没点到又点一次 → 看到“反馈特效显示两次，两次后才弹播放页”。
- **T17**：发现页点搜索框进入搜索页时略微一卡：push 转场与自动聚焦弹键盘同帧抢主线程。
- **T14**：播放页点播放列表，列表总是从第 1 首开始显示；当前正在播放的（长队列中间）歌不在屏幕里，要自己滚。

## 取证（怎么确认为真）

- T13：真机录屏 `.tmp-m812/dl-tap.mp4` + 抽帧 `.tmp-m812/frames-dl`：点行、亮带单次结束后约 1s 才出现播放页；源码 `PlayerModel.play` 当时 `let started = await starter.play(...); if started { openPlayer() }`（openPlayer 等起播/落盘副作用）。
- T17：真机录屏 `.tmp-m812/search-tap.mp4` + 抽帧：push 转场与键盘弹出同帧；源码 `SearchScreen` `.task` 里 `await Task.yield(); focused = true`（与 push 动画抢帧）。
- T14：长队列打开 `QueueSheet` 没有滚动定位（`ScrollViewReader` 缺失）；`model.currentIndex` 已存在但未用于滚动。
- 证据路径：`evidence/v3-M8-12/`（真机录屏/帧/分析）、`.tmp-m812/search-tap.mp4`、`.tmp-m812/dl-tap.mp4`。

## 根因（为什么）

- T13：点行后的“反馈亮带”只有 0.30s；`openPlayer()` 被放在 `await starter.play` 成功之后，起播链路（网络校验/落盘/Now Playing 等）耗时超过亮带 → 用户看到亮带结束却毫无页面变化，自然再点一次。问题不在亮带本身重复，而在**页面打开晚于用户耐心**。
- T17：SwiftUI 页面 push 动画与 `@FocusState` 弹键盘都在主线程同一帧开始；`Task.yield()` 并不能等转场结束，键盘布局/转场动画互相拖慢（Intel 模拟器/真机都可见）。
- T14：`ScrollViewReader` 的 `scrollTo` 若在弹层展示动画/布局完成前调用会落空或只滚到可见区；打开队列时从未定位。

## 有效解法（现在怎么做）

- **T13**：`PlayerModel.play(from:tapped:origin:)` 先校验 `visible.contains(where: { $0.id == tapped })`（保持 `QueueStarter` 唯一队列入口，不退回 playSingle），**立即 `openPlayer()`** 再 `await starter.play(...)`；`playAll` 同样先 `openPlayer()` 再 `await starter.playAll(...)`。播放页自身显示加载/失败态（T16 同步：进度条下不显示“正在加载”小字，只留播放键转圈）。
- **T17**：新增 `JZUI/TransitionCompletion.swift` 的 `JZTransitionCompletionView`（`UIViewControllerRepresentable`，`viewDidAppear` 时读 UIKit `transitionCoordinator.animate(alongsideTransition:completion:)`，转场结束回调一次）+ `.jzOnTransitionCompleted {}`；`SearchScreen` 收到自动聚焦意图后等该回调再 `focused = true`，并用 `MotionPolicies.navigationFocusFallbackSeconds = 0.45s` 兜底（无转场/环境不回调时仍能自动聚焦）；带关键词的程序化搜索不抢焦点。
- **T14**：`QueueSheet` 外层 `ScrollViewReader { proxy in ... }`，等 `.jzOnTransitionCompleted { scrollToCurrent(proxy:) }` 后 `proxy.scrollTo(model.currentIndex, anchor: .center)`（`Task.yield()` 一帧后），队列行 `.id(index)`；转场未结束前不滚，避免与弹层动画抢布局。

## 防再犯（闸 / 结构约束）

- G36 R13：`PlayerModel.swift` 必须 `openPlayer()` 紧跟 `_ = await starter.play(` / `await starter.playAll(`（顺序反了必红）；`QueueSheet.swift` 必须含 `ScrollViewReader` + `jzOnTransitionCompleted` + `scrollTo(... anchor: .center)`；`TransitionCompletion.swift` 必须含 `JZTransitionCompletionView`/`transitionCoordinator`/`jzOnTransitionCompleted`；`SearchScreen.swift` 必须含 `jzOnTransitionCompleted` + `navigationFocusFallbackSeconds` 且禁止 `await Task.yield()` 后立刻 `focused = true`；考试红例覆盖「先等起播再开页」「队列 anchor 改 top」「搜索转场同帧聚焦」。
- UI 用例：`DownloadsUITests.testTappingCompletedRowAutoOpensPlayer`（点行自动开播放页）、`SearchFocusUITests.testReentryClearsPreviousQueryAndAutoFocusesKeyboard`（返回再进自动弹键盘）、`testKeyboardSurvivesEveryCharacter`、`testTapOutsideKeyboardDismissesKeyboard`。
- 结构约束：转场结束信号只用 `jzOnTransitionCompleted` 单源；队列/搜索两处共用同一个转场回调，不再各自 sleep/yield 猜时间。

## 无效/错误尝试（避免重走）

- T13 在亮带后再加长亮带：页面仍要等起播，只是把“看着没反应”的时间伪装起来；应急的 `sleep` 只会让慢网更慢。
- T17 在 `.task` 里 `await Task.sleep(0.45s)` 硬等：慢机/快机不一致，且没转场的场景白白延迟；必须用真实转场完成信号 + 兜底上限。
- T14 在 `onAppear` 里立刻 `scrollTo` 后不再重试：弹层动画/懒加载布局未完成时可能落空；要等转场完成。

## 检索提示（下次遇到什么先看这张）

- 「点一下没反应 / 亮带结束才开页 / 反馈显示两次 / 点击后延迟进页面」「点搜索框卡一下 / 转场时键盘抢帧 / 自动聚焦和 push 动画打架」「播放列表从头开始 / 当前歌曲不在屏幕里 / 打开队列没定位」→ 先看这张。
- 通用原则：**反馈要立刻给（先开页再异步副作用）；动画结束用系统信号不用猜时间；滚动定位等布局/转场完成再做**。
