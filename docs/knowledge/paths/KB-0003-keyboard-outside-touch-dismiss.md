# KB-0003 · 键盘外任意触摸（点按/滑动）就收键盘：被动触摸识别 + 输入框祖先排除

- **类型**：solution
- **领域**：JZUI / 全局键盘 / 搜索
- **关键词**：键盘, 收起键盘, 收键盘, 键盘外, 滑动不收, 点外面, TapGesture, 不吞触摸, touchesBegan, resignFirstResponder, UIGestureRecognizer, JZKeyboardDismissTapInstaller, JZTouchOutsideDismissRecognizer, 输入框, 光标
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`85f76164`；`ios-v3/Packages/JZMusicUI/Sources/JZUI/KeyboardDismiss.swift`；`JZFeatures/Shell/RootShellView.swift`（安装）；闸 G36 R5；UI `SearchFocusUITests`（tapOutside / dragOutside）；证据 `evidence/v3-M8-11/device/final/54-57-final-search-*.png`、`prefix-85f7616/15-search-after-submit.png`、`repro/23-keyboard-search.png`、`repro/24-keyboard-after-scroll.png`

## 现象（用户可观察）

- 老板要求：整个 App 里键盘显示时，手只要出现在键盘以外（点按、滑动都算）就自动收起键盘，否则挡住信息；点输入框改光标不收起。
- 旧实现只挂 `UITapGestureRecognizer`：点按能收，**在列表上滑动不收**（复现：`repro/24-keyboard-after-scroll.png`）。

## 取证（怎么确认为真）

- 真机：搜索页键盘外点“歌名”胶囊 → 键盘收起且胶囊选中（`55-final-search-scope.png`）；点输入框 → 键盘保持/弹出（`56-search-refocus.png`）；在结果区上滑 → 键盘收起（`57-final-search-after-swipe.png`）；点“搜索”按钮 → 键盘收起并提交（prefix `15-search-after-submit.png`）。
- 旧版真机：键盘外上滑不收（`repro/23` → `repro/24` 键盘仍在）。
- UI：`SearchFocusUITests.testTapOutsideKeyboardDismissesKeyboard` / `testDragOutsideKeyboardDismissesKeyboard`。

## 根因（为什么）

- Tap 手势只在“点击成功”时触发；拖动/滑动不会触发 tap，所以滑列表不收键盘。
- 需要的是“窗口级、被动观察触摸起点”的机制，且不能抢按钮/滚动/导航手势，也不能在输入框内触发（否则连续输入/改光标会被打断）。

## 有效解法（现在怎么做）

- `JZUI/KeyboardDismiss.swift`：
  - 安装器 `JZKeyboardDismissTapInstaller` 在窗口只挂一个 `JZTouchOutsideDismissRecognizer`（`UIGestureRecognizer` 子类）；
  - `touchesBegan` 里直接 `UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)`；**不改 state**（保持 possible），`cancelsTouchesInView = false`、`delaysTouchesBegan/Ended = false`，不设 delegate 抢占 → 按钮/滚动手势继续收到完整触摸；
  - 输入框判定：沿 `touch.view` 的 superview 链，命中 `UITextField / UITextView / UISearchBar / any UITextInput` 就直接 return；
  - 键盘在独立窗口，不经过本窗口手势 → 按键盘不会触发收起；
  - `RootShellView` 根视图安装 `.jzKeyboardDismissOnTapOutside()`。
- 搜索/弹层里的“清空”按钮如果希望“清空后继续输入”，在清空动作里下一主循环重新聚焦输入框（如歌手筛选弹层 `DispatchQueue.main.async { searchFocused = true }`），否则点清空会被全局手势收键盘。

## 已知边界（不是 bug，不要用补丁掩盖）

- 如果某个页面在“失焦/收键盘”时会同步重排（例如下载页搜索聚焦时折叠页头，失焦后页头回来把列表行整体下推），键盘外第一次点按只收键盘；被点的那一行在 touch-up 前已经移走，因此这次点按不会触发它（与 iOS 搜索页常见交互一致，需要再点一次）。
- 不重排的页面（搜索页 scope 胶囊/搜索按钮/列表行位置不动）同一次触摸会照常执行动作。
- 若要让“点行同时收键盘并且行生效”，应该从结构上让该屏收键盘不引起被点行位移（改布局/放下拉页头），**不要用延时、吞触摸、特判手势伪装**。

## 防再犯（闸 / 结构约束）

- G36 R5：`need(KEYBOARD, (cancelsTouchesInView = false, UIGestureRecognizer, override func touchesBegan, UITextField, UITextView, resignFirstResponder, isInsideTextInput))`；`need(ROOT_SHELL, ("jzKeyboardDismissOnTapOutside()",))`；考试“手势吞掉点击”（`cancelsTouchesInView = true` 必红）。
- UI `SearchFocusUITests` 4 条（每字符输入不掉键盘、重进清词自动聚焦、点外收、滑动收、提交）。
- 不要退回 `UITapGestureRecognizer`（只能点不能滑）。

## 检索提示（下次遇到什么先看这张）

- “键盘不收 / 滑动屏幕键盘还在 / 点外面没反应 / 点输入框键盘收了 / 点按钮没生效 / 键盘挡住列表”
- 新增带输入框的页面时：确认根壳手势覆盖；输入框是标准 UITextField/UITextView/SwiftUI TextField（会被 superview 链识别）；需要“清空后继续输入”就清空后重新聚焦。
