# 构建 · 验证 · 发布（iOS v3）

> 当前主端：`ios-v3/`。旧 Android 与 Windows 的构建文档保留在历史提交和 `docs/` 中，不作为当前发布依据。

## 1. 环境

| 项 | 说明 |
|---|---|
| 构建机 | macOS + Xcode 16+（CI 使用 `macos-15` / `macos-15-intel` runner） |
| 目标系统 | iOS 17+；当前按 iPhone 竖屏设计 |
| 语言 | Swift 6 工具链；`JZCoreKit` 使用 Swift 6 语言模式，UI 与 Adapters 按架构决定保留 Swift 5 模式 |
| 逻辑测试 | `swift test` 可在 Linux（WSL）或 macOS 运行；静态闸为 Python 3 |
| 依赖 | 0 个第三方运行时依赖（仅系统框架和本地 SwiftPM 包） |

## 2. 版本号单一源

只改 `ios-v3/App/Version.xcconfig`：

```text
MARKETING_VERSION = 2.5.23
CURRENT_PROJECT_VERSION = 30
```

App、Widget、包名和审计脚本都读这一处。不要在其他地方重复写版本号。

## 3. 本地验证

```bash
# Core / Domain 断言（Linux / macOS）
swift test --package-path ios-v3/Packages/JZCoreKit

# 静态闸、闸的考试、pbxproj 与旧线冻结
bash tools/dev/verify.sh --gates-only

# 适配器测试与假绿自检
bash tools/dev/verify.sh --adapters-only

# 一条命令（WSL / macOS）
bash tools/dev/verify.sh

# 指定 UI 测试类（macOS 与模拟器）
bash tools/dev/run_ui_tests.sh "DiscoverUITests DownloadsUITests FavoritesUITests"

# 精确到测试方法（ui-targeted workflow_dispatch 的 scope 同样支持 Class/testName）
bash tools/dev/run_ui_tests.sh "DiscoverUITests/testChartHeaderCollapsesWithScroll" 1
```

当前基线（2026-12-30，v2.5.23）：33 道闸 + 33 场考试 = 66 项；Core/Domain 1,962 条；适配器 53 条；UI 67 条（13 个类）。`tools/dev/test_baseline.txt` 是断言数基线，低于基线判红。

## 4. CI 五条线

| Workflow | 触发 | 内容 |
|---|---|---|
| `.github/workflows/ios-v3-verify-fast.yml` | PR / main / v3 | gates（静态闸、考试、pbxproj、旧线冻结、A-1 演练）+ logic（`swift test` 与基线）+ adapters |
| `.github/workflows/ios-v3-ui-targeted.yml` | PR / main / v3 / dispatch | 按改动映射到受影响的 UI 测试类（保守映射到全部）；模拟器子集 |
| `.github/workflows/ios-v3-ui-full.yml` | 夜间 / 手动 / tag | 全量 UI 分片 |
| `.github/workflows/ios-v3-fast-ipa.yml` | 手动 | device Release 未签名 IPA；只留 artifact，不发布 |
| `.github/workflows/ios-v3-ipa.yml` | main / tag / 手动 | device Release + 版本、嵌入、URL scheme、无 App Group 闸 + 包审计 `audit_ipa_v3.py` |

所有 workflow 只把包留在 Actions artifact；中间包不对外发布。

## 5. 出包与审计

```bash
xcodebuild build \
  -project ios-v3/JZMusicHelper.xcodeproj \
  -target JZMusicHelper -configuration Release -sdk iphoneos \
  SYMROOT="$PWD/build/products" OBJROOT="$PWD/build/obj" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 审计（包内版本、Widget、权限与 entitlements、二进制身份等）
python3 tools/dev/audit_ipa_v3.py --ipa <ipa> --out build/ipa-audit.json
```

出包前需要满足：

1. 工作区干净，提交确实改了 `ios-v3/` 产品代码，不是只改 docs 或版本号。
2. 包内 App 与 Widget 版本等于 `Version.xcconfig`；Widget 已嵌入；URL scheme 为 `jzmusic`；无 entitlements 与 App Group。
3. 包审计 16/16；主二进制与历史包不同，避免出现版本号变了但代码没进包。
4. 逻辑断言、适配器、相关 UI 与真机风险项的证据齐全。

## 6. 发布

- **Release 只发 iOS IPA**：一个版本只上传一个未签名 IPA 资产。
- 发布前核对版本、构建号、SHA-256、ipa run 号与审计 JSON。
- 对外交付使用 `python tools/notify/lark.py --title … --file <ipa> --note`，一次只发最终包；发送后用 `lark_fetch.py` 复核文件名与大小。
- 一个候选只出一个最终包。Android 与 Windows 不发布。

## 7. 当前版本（v2.5.23 / 30）

| 项 | 值 |
|---|---|
| 产品提交 | `4aa997f3` |
| 构建 | ipa #42（CI run 52802792995） |
| IPA | `JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa` |
| 大小 | 7444408 B |
| SHA-256 | `76a46bf0c4cb8031d951852a9e8ee5f9492c392ad889143e08c9102ba5d71157` |
| 审计 | 16/16 |
| 证据 | `evidence/v3-M8-23/` |
| 说明 | 合并 M8-23：下载库无损升级、下载完成自动写入歌词封面与标签、歌词质量与时长校验、本地 FLAC 精确 seek、助眠钢琴曲、曲风标签与后台预取、播放模式记忆、解析失败自动重试 |
