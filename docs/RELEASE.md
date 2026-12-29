# 构建 · 验证 · 发布（iOS v3）

> 当前主端：`ios-v3/`。旧 Android / Windows 的构建文档保留在历史提交与 `docs/` 旧文档里，不作为本轮发布依据。

## 1. 环境

| 件 | 说明 |
|---|---|
| 构建机 | macOS + Xcode 16+（CI 使用 `macos-15` / `macos-15-intel` runner） |
| 目标系统 | iOS 17+；当前仅 iPhone 竖屏 |
| 语言 | Swift 6 工具链；`JZCoreKit` 使用 Swift 6 语言模式，UI/Adapters 按 ADR 保留 Swift 5 模式 |
| 逻辑测试 | `swift test` 可在 Linux（WSL）/ macOS 运行；静态闸为 Python 3 |
| 依赖 | 0 第三方运行时依赖（仅系统框架 + 本地 SwiftPM 包） |

## 2. 版本号单一源

只改 `ios-v3/App/Version.xcconfig`：

```text
MARKETING_VERSION = 2.5.21
CURRENT_PROJECT_VERSION = 28
```

App、Widget、包名、审计脚本都读这一处；不要在多处手写版本号。（旧的 `android/app/build.gradle.kts` 已不参与 iOS 发布。）

## 3. 本地验证

```bash
# Core / Domain 断言（Linux / macOS）
swift test --package-path ios-v3/Packages/JZCoreKit

# 静态闸 + 闸的考试 + pbxproj + 旧线冻结
bash tools/dev/verify.sh --gates-only

# 适配器测试 + 假绿自检
bash tools/dev/verify.sh --adapters-only

# 一条命令（WSL / macOS）
bash tools/dev/verify.sh

# 指定 UI 测试类（macOS + 模拟器）
bash tools/dev/run_ui_tests.sh "DiscoverUITests DownloadsUITests FavoritesUITests"

# 精确到测试方法（ui-targeted workflow_dispatch 的 scope 同样支持 Class/testName）
bash tools/dev/run_ui_tests.sh "DiscoverUITests/testChartHeaderCollapsesWithScroll" 1
```

当前基线（2026-12-29，v2.5.21）：33 道闸 + 33 场考试 = 66 项；Core/Domain 1,842 条；适配器 39 条；UI 66 条（13 个类）。`tools/dev/test_baseline.txt` 是断言数基线，低于基线直接判红。

## 4. CI 五条线

| Workflow | 触发 | 内容 |
|---|---|---|
| `.github/workflows/ios-v3-verify-fast.yml` | PR / main / v3 | gates（静态闸 + 考试 + pbxproj + 旧线冻结 + A-1 演练）+ logic（`swift test` + 基线）+ adapters |
| `.github/workflows/ios-v3-ui-targeted.yml` | PR / main / v3 / dispatch | 改动 → 受影响 UI 测试类（保守映射到 ALL）；模拟器子集 |
| `.github/workflows/ios-v3-ui-full.yml` | 夜间 / 手动 / tag | 全量 UI 分片 |
| `.github/workflows/ios-v3-fast-ipa.yml` | 手动 | device Release 未签名 IPA；只留 artifact，不发群 |
| `.github/workflows/ios-v3-ipa.yml` | main / tag / 手动 | device Release + 版本/嵌入/URL scheme/无 App Group 闸 + 包审计 `audit_ipa_v3.py` |

所有 workflow 只把包留在 Actions artifact；**中间包不发飞书群**。

## 5. 出包与审计

```bash
xcodebuild build \
  -project ios-v3/JZMusicHelper.xcodeproj \
  -target JZMusicHelper -configuration Release -sdk iphoneos \
  SYMROOT="$PWD/build/products" OBJROOT="$PWD/build/obj" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 审计（包内版本、Widget、权限/entitlements、二进制身份等）
python3 tools/dev/audit_ipa_v3.py --ipa <ipa> --out build/ipa-audit.json
```

出包前必须满足：

1. 工作区干净，commit 真的改了 `ios-v3/` 产品代码（不是只改 docs/版本号）。
2. 包内 App / Widget 版本 = `Version.xcconfig`；Widget 已嵌入；URL scheme = `jzmusic`；无 entitlements / App Group。
3. 包审计 16/16；主二进制与历史包不同（防止“版本号变了、代码没进包”）。
4. 逻辑断言、适配器、相关 UI 与真机风险项的证据齐全。

## 6. 发布（当前口径）

- **Release 只发 iOS IPA**：一个版本只上传一个未签名 IPA 资产，例如：
  `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa`。
- 发布前核对：版本、构建号、SHA-256、fast-ipa / ipa run 号、审计 JSON。
- 飞书交付使用 `python tools/notify/lark.py --title … --file <ipa> --note`（一次只发最终包；发后用 `lark_fetch.py` 复核文件名、大小）。
- 一个候选只出一次最终包。Android / Windows 本轮不发布。

## 7. 当前版本（v2.5.21 / 28）

| 项 | 值 |
|---|---|
| 产品提交 | `4ce077c8` |
| 构建 | ipa #34（run 52457218287） |
| IPA | `JZ-Music-v2.5.21-4ce077c-r34-ios-unsigned.ipa` |
| 大小 | 6,983,910 B |
| SHA-256 | `6fc55871e69ae0d8180e698221efbf37d0c799c640c02691d9092ab3a254f6c3` |
| 审计 | 16/16 |
| 证据 | `evidence/v3-M8-21/`（上一轮 `evidence/v3-M8-20/`） |
| 说明 | T70 下载弹窗 v2（0.45 半遮盖 + 全宽贴底不透明面板 + 三档分组列表）；T68 下载选档跨平台补源取所选档（不复用低档缓存 + 前 3 候选未达所选档继续验剩余 → 网易 gdstudio 真 FLAC）；T69 下载 Tab 只展示 downloading/verifying/completed/failed |
