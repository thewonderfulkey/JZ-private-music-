# ios-v3（重写线）

> 产品首页：[../README.md](../README.md) · 架构导览：[../docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) · 当前版本 **2.5.20 (23)**
>
> 当前 iOS 主端；17 个功能模块、15 个唯一引擎、1,823 条 Core/Domain 断言、33 道静态闸（每道带红/绿考试）。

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

新增业务文件放 SwiftPM 包里，**不需要改 `project.pbxproj`**。

## 判据（和 CI 同一套）

```bash
bash tools/dev/verify.sh            # 闸 + 闸的考试 + Core/Domain 断言（WSL 或 macOS）
python3 tools/gates/run_all.py      # 只跑静态闸
python3 tools/ios/check_pbxproj_v3.py
```

## 铁律（摘自架构文档，违反算红）

1. 依赖只能向下：`App → {Features, UI, Adapters} → Domain → Core`；
   `JZFeatures` / `JZUI` 不许 import Network / Platform / Audio / AVFoundation / UIKit（G02 + G19）。
   注意：**Xcode 打包构建不拦 import**（实测），依赖方向由 G19 闸守（见架构 ADR-16）。
2. 时间只走 `Deadline` + `TimeBudget`，不许写 `timeout:` 数字（G01）。
3. 不许 `try?`、空 `catch` 吞错（G03）。
4. 业务代码改动必须能追溯到需求（G13，豁免清单 `docs/requirements/TRACE-EXEMPT.txt`）。
5. 注释只留闸要认的标记（`// gate-gXX-ok` 等）。
