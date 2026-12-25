# KB-0014 · 浅色纸底 `#F4EFE5` 单一令牌：改颜色必须同步启动故事板与 LaunchPaper

- **类型**：rule
- **领域**：设计令牌 / 外观 / 启动屏
- **关键词**：纸色, 浅色, 背景色, F4EFE5, FAF8F3, 启动图, 启动屏, LaunchScreen, LaunchPaper, 闪一下, 纸底, AppearanceTheme, AccentColor, 令牌, 颜色, 深色
- **状态**：active
- **首次发现**：2026-12-25（M8-10 / v2.5.7）
- **来源**：`CHANGELOG.md` v2.5.7；`docs/dev/v3-M8-10-plan.md` T9；`tools/gates/g36_m8_10_contracts.py` R8；`tools/gates/g30_ui_assets.py`；`evidence/v3-M8-10/device/v10/paper-color-sample.txt`
- **关联**：commit `32ca5b53`；G36 R8、G30、G32；外观测试钉值 `AppearanceThemeTests`

## 现象（用户可观察）

- 浅色背景旧值偏亮（`#FAF8F3` → 老板觉得浅色太亮），要换成米纸色 `#F4EFE5`；
- 如果只改 App 内背景令牌，启动瞬间仍会闪一下旧纸色（启动故事板 / LaunchPaper colorset 还是旧色）。

## 取证（怎么确认为真）

- `evidence/v3-M8-10/device/v10/paper-color-sample.txt`：最终包真机像素精确 `#F4EFE5`（自动/真机证据）；
- G30 检查 LaunchScreen.storyboard 纯纸底 LaunchPaper、LaunchScreen 颜色、Info 配置；G36 R8 检查 `AppearanceColor(red: 0.957, green: 0.937, blue: 0.898)`（= `#F4EFE5`）、外观测试值、storyboard 与 LaunchPaper colorset 同步；G32 检查 AccentColor/朱砂/根 tint 单源。

## 根因（为什么）

- 颜色有多个落点：`AppearanceTheme`/`Palette`、`LaunchScreen.storyboard`、`Assets.xcassets/LaunchPaper.colorset`、AccentColor；只改一处 → 启动闪旧色或 tint 不一致；
- 深色主题有自己的色值，不能把浅色改动带入深色（M8-10 只调浅色，暗色不动）。

## 有效解法（现在怎么做）

- 浅色纸底唯一真值 = `AppearanceTheme.light` 的 `#F4EFE5`（`AppearanceColor(red: 0.957, green: 0.937, blue: 0.898)`）；`Palette.background` 动态取色；
- 同步更新 `LaunchScreen.storyboard` 的颜色、`LaunchPaper.colorset/Contents.json`；
- 外观测试钉住新纸色（`0.957, 0.937, 0.898`）；对比度断言随令牌一起改；
- 深色不动；AccentColor/tint 走 G32 单源，不另写第二套颜色。

## 防再犯（闸 / 结构约束）

- G36 R8：need 外观令牌/测试钉值/故事板/LaunchPaper 四处一致；
- G30：启动图/图标/Info/pbxproj 资源门；
- G32：主色单源（AccentColor/AccentFill/Palette/根 tint 一致，无旧青绿）；
- G12：设计令牌（禁止硬编码颜色/字号）。

## 检索提示（下次遇到什么先看这张）

- “背景太亮/纸色不对/启动闪一下旧颜色/启动图和 App 底色不一致/深色被带坏/改主题色”。
- 改任何全局颜色/字体前：列出全部落点（App 令牌 + 启动故事板 + colorset + AccentColor + 测试钉值 + 深色分支），一起改并跑 G30/G32/G36。
