# 架构：让正确的写法只有一条路

> **当前主端**：`ios-v3/`（iOS 17+ · Swift 6 工具链 · SwiftUI）。
> 行为唯一来源：[iOS 重写 · 需求文档](requirements/2026-12-12-iOS重写-需求文档.md)；
> 结构唯一来源：[iOS 重写 · 架构设计](design/2026-12-13-架构设计/iOS重写-架构设计.md)（169 KB，含逐模块方案与 ADR）。
> 本页是 5 分钟导览；细节以设计文档为准。

<p align="center">
  <img src="images/v3/architecture.png" alt="JZ 音乐助手 v3 架构全景" width="100%">
</p>

## 约束

旧版的问题集中在同一个事实有两个真值源，错误的口径写起来比对的口径更顺手。  
v3 的结构约束是让错误的口径写不出来（编译不过或被类型拒绝），让正确的口径只有一条路径可走。

## 依赖方向（铁律）

```
                        ┌──────────────────────────┐
                        │  App（薄壳 / 组合根）     │  唯一同时看到“实现”的地方
                        └────┬──────────┬──────────┘
             ┌───────────────┘          └───────────────┐
             ▼                                          ▼
   ┌────────────────────┐                    ┌────────────────────────┐
   │ JZFeatures / JZUI  │                    │ JZNetwork / JZPlatform │
   │ 画面、视图模型、设计系统 │                    │ / JZAudio（实现）       │
   └─────────┬──────────┘                    └───────────┬────────────┘
             │  只依赖协议，不依赖实现                       │  实现 Domain 端口
             ▼                                            ▼
   ┌─────────────────────────────────────────────────────────────┐
   │ JZDomain（引擎编排 + 端口协议 + 用例 + 迁移 + 诊断缓冲）      │
   └───────────────────────────┬─────────────────────────────────┘
                               ▼
   ┌─────────────────────────────────────────────────────────────┐
   │ JZCore（纯原语 / 规则 / 阈值 / reducer / AppFailure）         │
   │ 不 import UIKit / AVFoundation / WebKit / CryptoKit / Compression │
   └─────────────────────────────────────────────────────────────┘
```

`App → {Features, UI, Network, Platform, Audio} → Domain → Core`，箭头只能向下。

- `JZFeatures` / `JZUI` 只依赖 `JZCore` / `JZDomain` 的协议与用例，不 import 网络、播放器、文件实现和系统框架（G19 + G02 守门）。
- 实现只在 `AppContainer` 注入，`JZNetwork` / `JZPlatform` / `JZAudio` 之间互不 import。
- 新增一个业务文件放进 SwiftPM 包，**不改 `project.pbxproj`**。
- 实测 Xcode 打包构建本身**不会**拦住反向 import，因此依赖方向由 G19 静态闸 + A-1 依赖方向演练守门（见架构设计 ADR-16）。

## 包与 target

| 包 | Target | 职责 | 依赖 |
|---|---|---|---|
| `JZCoreKit` | `JZCore` | 纯原语、规则、阈值表、reducer、失败分类 | 无 |
| | `JZDomain` | 引擎、端口协议、用例、迁移、设置、诊断 | JZCore |
| | `MigrationDryRun` | 旧数据迁移只读演练 | JZCore + JZDomain |
| `JZMusicUI` | `JZUI` | 纸墨朱砂设计令牌、语义字体、组件、动效、无障碍 | JZCore |
| | `JZFeatures` | 17 个模块的画面与视图模型 | JZCore + JZDomain + JZUI |
| `JZMusicAdapters` | `JZNetwork` | 唯一 HTTPClient（只收 Deadline）+ 搜索/取流/歌词/歌单/识曲适配器 | JZCore + JZDomain |
| | `JZPlatform` | 原子文件存储、文件 App、后台下载、系统面、迁移接线、诊断 | JZCore + JZDomain |
| | `JZAudio` | AVPlayer 单实例、音频会话仲裁、播放缓存、助眠混音 | JZCore + JZDomain |
| App / Widget / UITests | 3 个 Xcode target | 薄壳、小部件、XCUITest | 只在 App 组装实现 |

`JZCoreKit` 不依赖任何 Apple UI/媒体框架，可在 Linux（WSL）/ macOS 直接 `swift test`。

## 六个“写不出来”

| # | 结构约束 | 不变量 |
|---|---|---|
| 1 | 队列只有一个入口 | `PlayQueue` 的 init 在本文件私有，只能经 `QueueFactory.make(visible:tapped:) / all / shuffled / appended` 构造；Feature 只调 `QueueStarter`。`tapped` 不在可见列 → 返回 `nil` 并提示，不退回单曲（G16）。 |
| 2 | 时间只认绝对预算 | 所有异步入口收 `Deadline`；网络 API **没有 `timeout:` 参数**；每条腿的预算来自唯一 `TimeBudget` 表。多腿共享同一个截止时刻，晚到的结果直接丢弃（G01）。 |
| 3 | 展示身份 ≠ 音频事实 | `DisplayedTrack`（界面展示快照，只读）与 `ResolvedAudio`（音频事实，只进播放器）分离；解析结果不能回写歌名 / 封面 / 歌手（G09 / G23）。 |
| 4 | 三个纯 reducer | 播放 / 下载 / 迁移都是 `(state, event) → (state, effects)`；事件串行、`generation` 过滤过期回调；非法迁移由 Core 断言覆盖。 |
| 5 | 数据只增不毁 | 版本化 JSON 信封 + `tmp → fsync → rename` 原子写 + `.bak`；迁移只读旧文件、只写新文件；失败不丢旧数据，装回旧版仍可读。 |
| 6 | 核心不碰设备 | `JZCore` / `JZDomain` 不 import UIKit / AVFoundation / WebKit；诊断端口只写不读；逻辑断言在无设备环境跑。 |

### 关键接口（摘自 `ios-v3/` 源码）

```swift
// 时间：绝对预算，不是每个调用点各写一个 timeout 数字
public struct Deadline: Comparable, Sendable {
    public static func after(_ budget: Duration) -> Deadline
    public var remaining: Duration
    public func capped(by other: Deadline) -> Deadline
    public func check() throws(AppFailure)
}

// 网络只收 Deadline
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}

// 队列只能由工厂造
public struct PlayQueue: Equatable, Sendable {
    public let items: [DisplayedTrack]
    fileprivate init(items: [DisplayedTrack], origin: QueueOrigin)
}
public enum QueueFactory {
    public static func make(visible: [DisplayedTrack], tapped: TrackID,
                            origin: QueueOrigin) -> PlayQueue?
}
```

## 17 个唯一引擎

| 引擎 | 负责 |
|---|---|
| `DiscoverFeedEngine` | 10 个发现模块并发、每日缓存、三态 |
| `SearchEngine` | 四平台并发搜索、四档范围、跨源合并与身份去重 |
| `StreamEngine` | 本地/缓存优先、多腿共享 Deadline、验真与伪源拒绝 |
| `PlaybackEngine` | 队列/四模式/推进/预取/失败策略；唯一能调 `AudioPort` |
| `LyricsEngine` | 六源 + 本地旁车、身份闸、质量与时长校验、逐字/行级、偏移、对齐、缓存 |
| `CoverResolver` | 封面兜底链（不回写展示身份） |
| `RecognizeEngine` | 双通道 + 官方顺序 + 身份/时长闸 + 其他版本 |
| `DownloadEngine` | reducer 驱动三档下载、校验、后台、恢复 |
| `LosslessUpgradeEngine` | 下载库无损升级批次：逐首解析、身份与真无损校验、验真后交换记录 |
| `LibraryStore` | 收藏 / 最近 / 搜索历史 / 识曲历史（唯一可写收藏） |
| `ImportEngine` | 本地导入、元数据补全、去重、写回（音频体不动） |
| `PlaylistImportEngine` | 四家分享链接 → 本地快照（零请求离线可用） |
| `HeartbeatEngine` | 五路信号推荐、熟悉度、理由、预取接续 |
| `SleepEngine` | 84 环境音与钢琴层、分层混音、定时淡出、缓存、音频会话互斥 |
| `GenrePrefetchEngine` | 后台标签预取队列：逐首串行、当前曲插队、解析空闲让路、403/429 停批 |
| `SettingsStore` | 11 组设置唯一可写实例 |
| `MigrationEngine` | 旧格式只读迁移：幂等、可中断、可回滚 |

调用关系、签名与 17 个模块的逐模块方案见 [架构设计 §3–§5](design/2026-12-13-架构设计/iOS重写-架构设计.md)。

## 一次点歌的旅程

<p align="center">
  <img src="images/v3/playback-flow.png" alt="一次点歌发生了什么" width="100%">
</p>

1. 点击列表行 → 只传 `DisplayedTrack`。
2. `QueueFactory.make(visible:tapped:)` → 可见列整列成队，找不到 `tapped` 返回 `nil`。
3. `PlaybackEngine` 纯 reducer 接收事件、产出 effects；`generation` 过滤过期回调。
4. `StreamEngine` 按本地/缓存 → 平台 → 跨源兜底并行取流，共享一个 8s `Deadline`；占位/加密/假 200/身份不符全部拒收。
5. `AudioPort` 只执行 `load / play / seek / pause`；失败是 `AppFailure` 值，文案只在 `FailureCopy`。

## 数据架构

```text
Documents/JZ 音乐/
├─ Music/  Lyrics/  Cover/      ← 下载与旁车（文件 App 可见）
├─ Data/                        ← 收藏 / 最近 / 搜索历史 / 识曲历史 / 歌单快照 / 下载记录 / 设置 / 迁移标记…
│  └─ Backup/                   ← 写前 .bak
├─ Cache/                       ← 播放缓存等（可清空；封面/歌词实际落 Library/Caches）
└─ Diagnostics/                 ← 用户主动导出的诊断
```

- 一个域一个文件、一个 actor 单写者；版本化信封 `{ schema, savedAt, payload }`。
- 原子写 + `.bak` + 损坏恢复；缓存与记录分离，缓存可清、记录必须保护。
- 迁移：识别 → 只读演练 → 复制记录 → 认领文件 → 校验计数 → 写标记；只读旧文件、只写新文件。
- 不落直链 / 签名 / 临时 URL；无账号；诊断只写。

细节与缓存淘汰策略见 [架构设计 §6](design/2026-12-13-架构设计/iOS重写-架构设计.md)。

## UI 架构

- **两套外壳，一批画面**：iPhone 5 Tab + 迷你播放条 + 全屏播放页；iPad 壳（M8 片 2）仍在路线中。
- **一屏 = 容器 + 面板**：播放页由 9 个面板组成，各自只读 `PlayerModel`。
- **一套列表骨架**：播放全部 / 随机 / 本页搜索 / 定位 / 行操作在 `SongList` 模板里复用 9+ 页。
- **四态组件**：加载 / 空 / 失败 / 有内容，失败文案统一来自 `FailureCopy`。
- **设计令牌单源**：视图只能引用角色，不写魔法值（G12 / G32）。
- **固定 header 容器**：搜索框不放进 `List` 段头，条件视图变化不重配输入框（G07 + UI 用例）。

## 质量闸

- **纯逻辑**：`swift test --package-path ios-v3/Packages/JZCoreKit`（当前 1,964 条，0 失败；执行数有基线，少于基线判红）。
- **静态闸**：`python3 tools/gates/run_all.py`（33 道闸 + 33 场红/绿考试）；每道闸带考试，违规样本必须红、合规样本必须绿。
- **适配器**：53 条协议/验真用例 + 假绿自检。
- **UI**：67 条 XCUITest（13 个类），支持 `ui-targeted` 按改动映射子集。
- **出包**：版本单一源（`ios-v3/App/Version.xcconfig`）、Widget 嵌入、URL scheme、无 entitlements、包内核验（`tools/dev/audit_ipa_v3.py`）。
- **证据与裁判**：每片证据包在 `evidence/v3-M*/`；交付前由证据对账裁判 + 功能裁判双 PASS。

## 历史端

旧线 `ios/` 已冻结只读（`ios/FROZEN.md`）；Android 与 Windows 旧端保留在 `android/`、`desktop/`，不再更新或发布。旧文档保留用于回溯，索引见 [docs/README.md](README.md)。
