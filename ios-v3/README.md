# ios-v3（重写线）

> 产品首页：[../README.md](../README.md) · 架构导览：[../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) · 当前版本 **2.5.24 (31)**
>
> 当前 iOS 主端，17 个功能模块、17 个唯一引擎、1,964 条 Core/Domain 断言、33 道静态闸（每道带红/绿考试）。

旧线 `ios/` 已冻结（见 `ios/FROZEN.md`）；这里是新线，行为唯一源是
`docs/requirements/2026-12-12-iOS重写-需求文档.md`，结构唯一源是
`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md`。

## 结构

```
ios-v3/
├─ JZMusicHelper.xcodeproj   # 薄工程：App / Widget / UITests 三个 target
├─ App/                      # @main、AppDelegate、AppContainer（唯一组装点）、Version.xcconfig
├─ Packages/JZCoreKit/       # JZCore / JZDomain，Linux 可测（swift test）
├─ Packages/JZMusicUI/       # JZUI / JZFeatures（画面与视图模型）
├─ Packages/JZMusicAdapters/ # JZNetwork / JZPlatform / JZAudio（实现层）
├─ Widget/                   # 主屏小部件 target
└─ UITests/                  # XCUITest
```

新增业务文件放进 SwiftPM 包，不需要修改 `project.pbxproj`。

## 判据（与 CI 使用同一套）

```bash
bash tools/dev/verify.sh            # 闸 + 闸的考试 + Core/Domain 断言（WSL 或 macOS）
python3 tools/gates/run_all.py      # 只跑静态闸
python3 tools/ios/check_pbxproj_v3.py
```

## 硬性约束（摘自架构文档，违反即判红）

1. 依赖只能向下：`App → {Features, UI, Adapters} → Domain → Core`；
   `JZFeatures` 与 `JZUI` 不许 import Network、Platform、Audio、AVFoundation 或 UIKit（G02 + G19）。
   Xcode 打包构建不会检查 import 方向，依赖方向由 G19 检查（见架构 ADR-16）。
2. 时间只走 `Deadline` 与 `TimeBudget`，不写 `timeout:` 数字（G01）。
3. 不许用 `try?` 或空 `catch` 吞错（G03）。
4. 业务代码改动必须能追溯到需求（G13，豁免清单 `docs/requirements/TRACE-EXEMPT.txt`）。
5. 注释只保留闸需要识别的标记（`// gate-gXX-ok` 等）。
