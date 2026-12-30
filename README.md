# JZ 音乐助手 · iOS v3

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/v3/banner-dark.png">
    <img src="docs/images/v3/banner-light.png" alt="JZ 音乐助手 iOS v3：四家曲库、一套引擎、一条真值链" width="100%">
  </picture>
</p>

<p align="center">
  <b>四家曲库，一个搜索框；一套引擎，一条真值链。</b><br>
  <sub>QQ 音乐 · 网易云音乐 · 酷我 · 酷狗 → 搜索 · 取流验真 · 播放 · 歌词 · 下载 · 本地库 · 识曲 · 助眠</sub>
</p>

<p align="center">
  <img alt="iOS 17+" src="https://img.shields.io/badge/iOS-17%2B-1C1916?style=flat-square&labelColor=FAF8F3">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6.0-B03A2E?style=flat-square&labelColor=FAF8F3">
  <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-1C1916?style=flat-square&labelColor=FAF8F3">
  <img alt="SwiftPM" src="https://img.shields.io/badge/PM-SwiftPM-1C1916?style=flat-square&labelColor=FAF8F3">
  <img alt="v2.5.23 (30)" src="https://img.shields.io/badge/version-2.5.23%20(30)-2E7D32?style=flat-square&labelColor=FAF8F3">
  <img alt="1,962 tests" src="https://img.shields.io/badge/tests-1%2C962-B03A2E?style=flat-square&labelColor=FAF8F3">
  <img alt="33 gates" src="https://img.shields.io/badge/gates-33-1C1916?style=flat-square&labelColor=FAF8F3">
</p>

<p align="center">
  <a href="https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.23"><b>↓ 下载最新 iOS IPA</b></a> ·
  <a href="#架构">架构</a> ·
  <a href="#功能模块">功能</a> ·
  <a href="#质量">质量</a> ·
  <a href="#构建与测试">构建</a> ·
  <a href="CHANGELOG.md">更新记录</a>
</p>

> [!IMPORTANT]
> **主端是 iOS（`ios-v3/`）。** 当前版本用 Swift 6、SwiftUI 和三个 SwiftPM 包重写，需求、架构、判据与真机证据都保存在仓库内。
> Android / Windows 旧端保留为历史存档，不再更新或发布；最新 Release 只有 iOS 未签名 IPA。

---

## 最新发布

**v2.5.23（build 30）· iOS 重构版 · 2026-12-30**

| 项 | 值 |
|---|---|
| 安装包 | [`JZ-Music-v2.5.23-4aa997f-r42-ios-unsigned.ipa`](https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.23) |
| 大小 | 7444408 B |
| SHA-256 | `76a46bf0c4cb8031d951852a9e8ee5f9492c392ad889143e08c9102ba5d71157` |
| 产品提交 | `4aa997f3` |
| 构建 | ipa #42（CI run 52802792995）· 包内核验 16/16 |
| 平台 | iPhone / iOS 17+（iPad 自适应仍在路线中） |
| 分发 | 未签名 IPA，需要自签（见 [QUICKSTART](docs/QUICKSTART.md)） |

> Release 中只有这一个 IPA 资产。安装、续签、权限与首次使用说明见 [docs/QUICKSTART.md](docs/QUICKSTART.md)。
>
> 本版合并了 M8-23 的改动：下载库无损升级、下载完成自动写入歌词/封面/歌手/专辑、缺失封面与歌词回填、本地 FLAC 精确 seek、助眠钢琴曲、曲风标签与后台预取、播放模式记忆、解析失败自动重试。逐条说明见 [CHANGELOG.md](CHANGELOG.md)。

---

## 实机界面

<p align="center">
  <img src="docs/images/v3/gallery-1.png" alt="JZ 音乐助手真机界面：发现、搜索、播放、歌词" width="100%">
  <img src="docs/images/v3/gallery-2.png" alt="JZ 音乐助手真机界面：下载、收藏、助眠、识曲" width="100%">
  <br>
  <sub>均为 v3 真机证据包中的截图。最新证据见 <a href="evidence/v3-M8-23/README.md">evidence/v3-M8-23</a>。</sub>
</p>

---

## 概览

- **是什么**：一个原生 iOS 音乐客户端。QQ 音乐、网易云音乐、酷我、酷狗四家一起搜索，按同一套身份、取流与验真规则，只把确实能播放且确实是这一首的音频交给播放器。
- **为什么需要它**：四家平台没有统一 API，元数据写法各不相同，直链会过期、会返回占位音频，也会虚标码率。客户端必须自己完成搜索、身份判断、取流、验真、缓存和播放。
- **结构**：每个能力只有一个入口，每个事实只有一个来源。错误的写法在结构上难以出现，发现同类问题第二次出现时先补检查再修复。
- **现在能做什么**：四家搜索、后台连播与锁屏控制、逐字与行级歌词、三档音质下载、下载库无损升级、本地导入与元数据写回、歌单导入、收藏与最近播放、识曲、心动模式、84 种环境音与钢琴曲助眠、曲风标签、Widget 与 App Intents。旧数据只读迁移已实现，M9 真机迁移实跑尚未进行。

| Swift 文件 | Swift 行数 | 功能模块 | 唯一引擎 | Core/Domain 断言 | 静态闸 |
|---|---:|---:|---:|---:|---:|---:|
| 647（产品 493） | 135,632（产品 77,285） | 17 | 17 | 1,962 | 33 道（+33 场考试） |

> 没有账号、没有广告、没有自建服务器。收藏、历史、设置、缓存与下载都保存在本机；旧版数据只读迁移，装回旧版仍然能打开。

---

## 为什么重写

旧版 v2.4 在 6 周内有 806 个提交，其中 279 个是修复（34.6%）。同一个问题经常换个模块再次出现：本页搜索丢失键盘修了 6 个版本，《雨爱》的封面与歌名改了 3 次，「点一行只播一首」复发 3 次，一次自称全过的测试实际只执行了 323 / 1,943 条断言（16.6%）。

需求文档把原因归为三类：

| 根因 | 旧版的表现 |
|---|---|
| **A · 同一事实有两个真值源** | 展示身份与解析结果互相回写；队列口径在 16 个页面重复实现；超时值 38 处、12 种取值；诊断读数参与产品判断 |
| **B · 需求与口径没有成文** | 只存在于补丁、注释和记忆中；6 个已上线模块没有需求或设计文档；15 处以上文档与代码冲突 |
| **C · 修复以先让测试变绿为目标** | 等待秒数、定时器、无条件删除，把「没网」和「没这首源」混为一谈，一律自动跳歌 |

重写遵循三条可检验的判据：

1. 新增一个列表页或换一个音源，只需要改一处，静态检查会拦住第二套写法。
2. 同一现象第二次出现，先补检查再修复。
3. 每条需求都能追到可执行的判据和证据。

新架构的核心约束是让错误的口径写不出来（编译不过），让正确的口径只有一条路径。

---

## 架构

<p align="center">
  <img src="docs/images/v3/architecture.png" alt="JZ 音乐助手 v3 架构全景：分层、唯一引擎与六个结构性约束" width="100%">
  <br>
  <sub>矢量源文件：<a href="docs/images/v3/architecture.svg">architecture.svg</a> · 完整设计：<a href="docs/design/2026-12-13-架构设计/iOS重写-架构设计.md">iOS 重写 · 架构设计</a></sub>
</p>

- **依赖只能向下**：`App → {Features, UI, Network, Platform, Audio} → Domain → Core`。`JZFeatures` 与 `JZUI` 只依赖协议，不 import Network、Platform、Audio 或 AVFoundation。这条由 G19 与 G02 检查，因为 Xcode 打包构建本身不拦 import。
- **App 是唯一的组合根**：所有实现只在 `AppContainer` 组装一次，G05 检查是否出现第二个可写单例。
- **Domain 有 17 个唯一引擎**，每个能力只有一个入口。Core 不碰设备，1,962 条逻辑断言可以在 Linux 或 macOS 直接运行。
- **右侧六个结构约束与底部三层防线**是 v3 与旧版的主要区别。

### 包与 target

| 包 | Targets | 负责 | 依赖 |
|---|---|---|---|
| **JZCoreKit** | `JZCore` · `JZDomain` · `MigrationDryRun` | 纯原语、规则与 reducer；引擎编排、端口协议、用例、迁移 | Core 无依赖；Domain 依赖 Core |
| **JZMusicUI** | `JZUI` · `JZFeatures` | 纸墨朱砂设计系统；17 个模块的画面与视图模型 | JZUI / Features 依赖 Core、Domain |
| **JZMusicAdapters** | `JZNetwork` · `JZPlatform` · `JZAudio` | 实现 Domain 端口：HTTP、文件与系统面、AVPlayer / AVAudioEngine / 音频会话 / 混音 | 依赖 Core、Domain |
| **App / Widget / UITests** | 3 个 Xcode target | 薄壳、主屏小部件、XCUITest | 只在 App 组装实现 |

新增业务文件放进 SwiftPM 包，不需要修改 `project.pbxproj`。

### 八条架构决定

| # | 决定 | 它挡掉的问题 |
|---|---|---|
| D1 | 分层与可执行边界（3 个 SwiftPM 包、7 个库 target，G19 守门） | 视图层做业务判定、每页重复实现队列、改一处坏一片 |
| D2 | 身份：一份原语加五个声明用途的策略（同录音、元数据、搜索去重、识曲、歌词配歌） | B 站播成 DJ 版、封面与歌名反复修改、歌词串版本 |
| D3 | 时间是绝对预算 `Deadline`，网络 API 没有 `timeout:` 参数 | 三条取流腿各 8s，串成 22s 的「无源」 |
| D4 | 队列只能由 `QueueFactory` 构造，Feature 只能调 `QueueStarter` | 「点一行只播一首」复发 |
| D5 | 播放、下载、迁移写成纯 reducer：`state + event → state + effects` | 播放器的竞态与特判 |
| D6 | 版本化 JSON、原子写与 `.bak`；迁移只读旧文件、只写新文件 | 数据损坏、迁移丢数据、回滚不可读 |
| D7 | 核心逻辑不碰设备：`JZCoreKit` 不依赖 UIKit、AVFoundation、WebKit，可在 Linux / macOS 测试 | 测试覆盖率虚高、逻辑测试依赖手写清单 |
| D8 | 三层防线：编译器与类型能挡的不写检查；静态闸全部带红/绿考试 | 检查永远为绿、假通过 |

### 两个结构示例

```swift
// 1) 网络只认截止时刻，没有 timeout 参数
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}

// 2) 队列只能由工厂构造
public struct PlayQueue: Equatable, Sendable {
    public let items: [DisplayedTrack]
    fileprivate init(items: [DisplayedTrack], origin: QueueOrigin) { ... }
}

public enum QueueFactory {
    public static func make(visible: [DisplayedTrack], tapped: TrackID,
                            origin: QueueOrigin) -> PlayQueue? {
        guard !visible.isEmpty, visible.contains(where: { $0.id == tapped }) else { return nil }
        return PlayQueue(items: visible, origin: origin)
    }
}
```

---

## 一次点歌的旅程

<p align="center">
  <img src="docs/images/v3/playback-flow.png" alt="一次点歌发生了什么：DisplayedTrack → QueueFactory → PlaybackEngine → StreamEngine 验真 → AudioPort" width="100%">
  <br>
  <sub>红色框为唯一入口；虚线为带 generation 的异步回调；所有预算来自同一张 TimeBudget 表。</sub>
</p>

1. **点列表一行**：UI 传的是只读的 `DisplayedTrack`，不是解析后的音频。
2. **`QueueFactory.make(visible:tapped:)`**：队列始终是当前可见的那一列；`tapped` 不在可见列时返回 `nil` 并提示，不退回单曲。
3. **`PlaybackEngine` 纯 reducer**：事件串行处理，`generation` 过滤上一首的迟到回调；四模式、预取和失败策略都写在这一处。
4. **`StreamEngine` 与验真**：本地与缓存优先，多腿并行但共享同一个 `Deadline`（播放 8s 绝对预算）；占位、加密包、假 200 和身份不符全部拒收。
5. **`AudioPort`**：本地 FLAC 走 AVAudioEngine 采样帧后端，在线流与 MP3/M4A 走 AVPlayer；只执行 `load / play / seek / pause`，不决定播什么。失败以 `AppFailure` 值返回，文案来自唯一文案表。

**两条用户可见规则：** 用户亲手点的歌失败时停住并说明原因，不自动跳歌；只有自动续播允许跳歌，连续 3 首无源后停止。

---

## 功能模块

| # | 模块 | 用户看到什么 | 主要落点 |
|---|---|---|---|
| 1 | 外壳与导航 | 开屏、5 Tab 保活、迷你播放条、全屏播放页、侧栏、路由与深链 | `JZFeatures/Shell` |
| 2 | 设计系统 | 纸墨朱砂令牌、语义字体、组件、动效、无障碍、按压反馈 | `JZUI` |
| 3 | 发现 | 10 个模块（Banner、歌手、最近、我的歌单、最新、酷我、网易、B 站、广场等）、三态、每日缓存、下拉刷新 | `JZFeatures/Discover` |
| 4 | 搜索 | 四家并发、四档范围、联想、历史、分页、键盘焦点不丢 | `SearchEngine` + `JZFeatures/Search` |
| 5 | 歌曲列表模板 | 一套骨架：播放全部、随机、本页搜索、定位、行操作；9 个以上列表页复用 | `JZUI` + `JZFeatures/Shared` |
| 6 | 取流与音源 | 本地优先、并行、字节与文件头验真、伪源闸、黑名单、离线短路、三档音质 | `StreamEngine` + `JZNetwork` |
| 7 | 播放 | 队列、四模式、推进、预取、后台与锁屏、断点恢复、缓存、失败策略、曲风标签、播放模式记忆；列表「随机」为一次性队列，不改播放模式 | `PlaybackEngine` + `JZAudio` + `JZFeatures/Player` |
| 8 | 歌词 | 六源与本地旁车、身份闸、质量与时长校验、逐字与行级、偏移、对齐、缓存、纯音乐空态 | `LyricsEngine` |
| 9 | 识曲 | 单按钮、暂停音乐、双通道、官方顺序与身份时长闸、其他版本 | `RecognizeEngine` |
| 10 | 收藏、最近与历史 | 收藏一致、最近 50、搜索历史 20、识曲历史 50、重复复核 | `LibraryStore` |
| 11 | 下载与文件 | 三档音质、校验、后台、三组列表、行操作、本地播放、保存位置、存储自检、无损升级、自动写入歌词封面标签 | `DownloadEngine` + `LosslessUpgradeEngine` |
| 12 | 本地导入与写回 | 文件导入、元数据补全、编辑、写回（音频体不动）、去重、坏词拦截 | `ImportEngine` / `LocalLibrary` |
| 13 | 歌单导入 | 四家分享链接转成本地快照，导入后零请求可用、替换、上限 | `PlaylistImportEngine` |
| 14 | 心动模式 | 五路信号、熟悉度、理由、去重惩罚、预取接续、末尾不回 | `HeartbeatEngine` |
| 15 | 助眠 | 84 种环境音、5 个公开钢琴歌单、换一批、列表循环、分层混音、定时淡出、下载缓存、与音乐互斥 | `SleepEngine` + `SleepMixer` |
| 16 | 设置 | 11 组、外观三档、缓存配置、数据清理、单实例、诊断入口 | `SettingsStore` |
| 17 | 系统面与数据 | 锁屏与后台、耳机键、Widget、App Intents、车载自动续播、通知、分享、迁移、诊断导出、存储自检 | `JZPlatform` + `MigrationEngine` |

---

## 引擎

| 唯一入口 | 负责的问题 |
|---|---|
| `DiscoverFeedEngine` | 10 个发现模块并发加载、每日缓存、三态，不造假数据 |
| `SearchEngine` | 四平台并发搜索、四档范围、联想与历史、跨源合并与身份去重 |
| `StreamEngine` | 本地与缓存优先、多腿共享一个 Deadline、字节级验真与伪源拒绝 |
| `PlaybackEngine` | 队列、四模式、推进、预取、失败策略、后台快照；唯一能调 `AudioPort` |
| `LyricsEngine` | 六源与本地旁车、身份闸、质量与时长校验、逐字与行级解析、偏移、对齐与缓存 |
| `CoverResolver` | 封面兜底链；只读展示身份，不回写歌名或封面 |
| `RecognizeEngine` | 双通道、官方顺序、身份与时长闸、其他版本 |
| `DownloadEngine` | reducer 驱动的三档下载、校验、后台、恢复 |
| `LosslessUpgradeEngine` | 下载库无损升级批次：逐首解析、身份与真无损校验、验真后交换记录，失败保留原文件 |
| `LibraryStore` | 收藏、最近、搜索历史、识曲历史，唯一可写收藏 |
| `ImportEngine` | 本地文件导入、元数据补全、去重、写回（音频体不动） |
| `PlaylistImportEngine` | 四家分享链接转本地快照，导入后离线可用 |
| `HeartbeatEngine` | 五路信号推荐、熟悉度、理由、预取接续 |
| `SleepEngine` | 84 个环境音与钢琴层、分层混音、定时淡出、缓存与音频会话互斥 |
| `GenrePrefetchEngine` | 后台曲风标签预取队列：逐首串行、当前曲插队、播放解析空闲让路、403/429 停批 |
| `SettingsStore` | 11 组设置的唯一可写实例 |
| `MigrationEngine` | 旧格式只读迁移：幂等、可中断、可回滚 |

> 调用关系、端口边界与签名见 [架构设计 §5](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md)。

---

## 数据与隐私

**本机优先，无账号，无自建服务器。** 记录和缓存分开保存：记录不可再生，需要备份；缓存可以清空。

```text
Documents/JZ 音乐/
├─ Music/  Lyrics/  Cover/      ← 下载文件与旁车（文件 App 可见）
├─ Data/                        ← 版本化 JSON 记录：收藏、最近、历史、歌单快照、下载记录、设置、迁移标记
│  └─ Backup/                   ← 写前 .bak
├─ Cache/                       ← 播放缓存与封面歌词缓存（可清空）
└─ Diagnostics/                 ← 用户主动导出的诊断
```

- 每个文件都是版本化信封 `{ schema, savedAt, payload }`，读到更高版本会明确报错。
- 写入走 `tmp → fsync → rename` 原子写；主文件损坏时读 `.bak` 并提示，不丢整库。
- 迁移只读旧文件、只写新文件；每类数据有状态标记，中途杀进程可从断点继续；失败不丢原数据；装回旧版仍可打开收藏、下载、设置。
- 不保存直链、签名 URL 或临时 token；没有账号；诊断只写，不参与产品判断。
- iCloud 备份默认关闭；缓存与下载的取舍见架构设计 §6.5。

---

## 质量

每条「通过」都要说明由谁运行、执行了多少、失败是否会让流程判红。

| 层 | 规模 | 跑在哪 | 证明什么 |
|---|---:|---|---|
| Core / Domain 断言 | **1,962** | `swift test`（Linux / WSL 与 macOS CI） | 身份、队列、取流规则、歌词、识曲、心动、助眠、迁移、设置等 |
| 适配器测试 | **53**（协议、验真、假绿自检） | ubuntu CI | 四家协议解析、验真规则、失败路径；低于基线必红 |
| UI 用例 | **67**（13 个测试类） | iOS 模拟器 CI 与真机走查 | 搜索焦点、列表收缩、下载、收藏、导入、播放页、设置、系统面 |
| 静态闸与红/绿考试 | **33 + 33 = 66** | ubuntu CI / 本地 Python | 唯一引擎、依赖方向、禁止吞错、尺寸上限、设计令牌、需求追溯、知识库等 |
| 出包闸 | **16/16 审计** | ipa CI | 版本单一源、Widget 嵌入、URL scheme、无 entitlements、二进制是新代码 |
| 真机矩阵 | iPhone 15 | 真机证据包 | 安装、启动、搜索、播放、后台与锁屏、下载、导入、识曲、助眠 |

**关键机制：**

- **执行数基线**：`swift test` 的执行数不得低于 baseline；`XCTSkip` 视为红；已知失败白名单只减不增。
- **闸的考试**：每道闸都有红/绿样本；违规样本不红或合规模本不绿时，检查本身判失败。
- **变异演练**：故意让下一首失效或让依赖方向错误，验证测试和检查确实能抓到。
- **双裁判**：证据对账裁判检查 manifest、哈希、时间链和 CI；功能裁判阅读 diff、代码、测试和真机证据，按用户原话逐环找反例。两者都通过才交付。
- **一个候选只出一个最终包**：中间包不发布；发布前核对版本、哈希与二进制身份。
- **交付闸**：工作区干净、提交确实改了 iOS、包内版本等于版本唯一源、插件与资源已嵌入、二进制与历史包不同。

**CI 五条线：**

| 流水线 | 触发 | 作用 |
|---|---|---|
| `verify-fast` | PR / main / v3 | 静态闸、闸考试、`swift test`、适配器测试（分钟级，不打包） |
| `ui-targeted` | PR / main / v3 | 按改动文件映射到受影响的 UI 测试类，只跑子集 |
| `ui-full` | 夜间 / 手动 | 全量 UI 用例 |
| `fast-ipa` | 手动 | device Release 未签名 IPA，只留 artifact |
| `ipa` | main / tag / dispatch | 发布构建与包审计 16/16 |

> 最新验证记录与截图索引：[evidence/v3-M8-23](evidence/v3-M8-23/README.md)。
> 质量口径与判据来源：[需求文档 §10](docs/requirements/2026-12-12-iOS重写-需求文档.md)。

---

## 历史故障与结构解法

| 旧问题 | 旧版为什么反复出现 | v3 的结构解法 |
|---|---|---|
| 连续 7 首各等约 22s 才报「无源」 | 三条取流腿各 8s，串行叠加 | `Deadline` 绝对时刻；所有腿共享同一个截止；网络 API 没有 `timeout:` 参数（G01） |
| 「点一行只播一首」3 次复发 | 16 个页面各写一遍队列口径 | `PlayQueue` init 私有；只能经 `QueueFactory.make(visible:tapped:)` 构造；Feature 只调 `QueueStarter`（G16） |
| 《雨爱》封面与歌名被解析结果改掉 | 榜单行和解析结果都能决定这首歌是谁 | `DisplayedTrack`（只读展示快照）与 `ResolvedAudio`（音频事实）分离；播放器不接受 `DisplayedTrack`，UI 不接受 `ResolvedAudio`（G09 / G23） |
| 本页搜索输入第二个字符就丢键盘，修了 6 个版本 | 输入框放在 `List` 段头，条件视图一变就重配 | 搜索框放在固定 header 容器；模板组件与 UI 用例断言键盘和焦点不丢（G07） |
| 自称全过，实际只跑了 16.6% 断言 | 自研 SelfTest 提前退出，外层只检查退出码 | XCTest、测试数基线、闸的考试与双裁判；执行数不足判红 |
| v2.4.39 版本号对了，代码没有进包 | 只检查编译成功与包名 | 版本单一源、提交必须真改 iOS、包审计 16/16、二进制身份闸 |

这些案例对应的长期记忆卡片在 [docs/knowledge/](docs/knowledge/README.md)。

---

## 工程结构

```text
Private_music/
├─ ios-v3/                       ← 当前主端（iOS 重构线）
│  ├─ App/                       ← @main、AppDelegate、AppContainer（唯一组合根）、Version.xcconfig
│  ├─ Packages/
│  │  ├─ JZCoreKit/              ← JZCore / JZDomain（纯逻辑，Linux / macOS 可测）
│  │  ├─ JZMusicUI/              ← JZUI / JZFeatures（画面、视图模型、设计系统）
│  │  └─ JZMusicAdapters/        ← JZNetwork / JZPlatform / JZAudio（实现端口）
│  ├─ Widget/                    ← 主屏小部件
│  ├─ UITests/                   ← XCUITest（67 条）
│  └─ JZMusicHelper.xcodeproj    ← 薄工程：App / Widget / UITests 3 个 target
├─ docs/
│  ├─ design/                    ← 架构设计（含逐模块方案与 ADR）
│  ├─ requirements/              ← 需求文档、FR 追溯与验收口径
│  ├─ dev/                       ← 每片计划、任务台账、HANDOFF
│  ├─ knowledge/                 ← 跨模型知识库（路径卡）
│  └─ images/v3/                 ← README 视觉资产（架构图 SVG 与真机拼图）
├─ tools/
│  ├─ gates/                     ← 33 道静态闸与考试
│  ├─ dev/                       ← verify.sh、UI runner、迁移试跑、证据脚本
│  ├─ ios/                       ← pbxproj 与出包检查
│  └─ notify/                    ← 交付通知
├─ evidence/                     ← 每片证据包（CI 日志、真机截图、manifest、裁判）
├─ CHANGELOG.md                  ← 逐版本记录（含真机未验项）
├─ ios/                          ← 旧线 v2.4，已冻结只读（FROZEN.md）
├─ android/ · desktop/           ← 旧端历史存档，不发布
└─ releases/                     ← 历史包存档（最新版走 GitHub Release）
```

---

## 构建与测试

**要求**：macOS、Xcode 16 或以上（CI 使用 macOS 15 runner）；目标系统 iOS 17+；Swift 6 工具链。静态闸与适配器测试可以在 Linux / Windows 用 Python 3 运行。

```bash
# 1) 构建未签名 IPA（与 CI 相同的构建命令）
xcodebuild build \
  -project ios-v3/JZMusicHelper.xcodeproj \
  -target JZMusicHelper -configuration Release -sdk iphoneos \
  SYMROOT="$PWD/build/products" OBJROOT="$PWD/build/obj" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 2) Core / Domain 逻辑测试（Linux / macOS）
swift test --package-path ios-v3/Packages/JZCoreKit

# 3) 静态闸、闸的考试与 pbxproj 检查
python3 tools/gates/run_all.py
python3 tools/ios/check_pbxproj_v3.py

# 4) 一条命令（闸、考试、Core 断言与适配器；WSL / macOS）
bash tools/dev/verify.sh

# 5) 指定 UI 测试类（macOS 与模拟器）
bash tools/dev/run_ui_tests.sh "DiscoverUITests DownloadsUITests FavoritesUITests"
```

更多：[ios-v3/README.md](ios-v3/README.md) · 架构全文 [docs/design/2026-12-13-架构设计/iOS重写-架构设计.md](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md) · 发布流程 [docs/RELEASE.md](docs/RELEASE.md)。

---

## 路线与状态

- **当前版本**：2.5.23（build 30）。最新证据见 [evidence/v3-M8-23](evidence/v3-M8-23/README.md)。
- **已完成**：M0–M7 的功能与架构切片（骨架与数据、身份与搜索、取流与播放、歌词与播放页、收藏下载与导入、发现、识曲心动与助眠）已实现并按片验收。M8 已完成系统面收尾与多轮真机修复，当前 M8-23 带来下载库无损升级、自动标签写回、歌词质量与时长校验、本地 FLAC 精确 seek、助眠钢琴曲、曲风标签体系与后台预取、播放模式记忆、解析失败自动重试。
- **尚未开始**：M8 片 2 的 iPad 自适应（`PadShell`、侧栏两栏、键盘快捷键）；M9 的真机矩阵、旧数据迁移实跑与 V1 最终验收。这些不在 README 中写成已支持。

---

## 边界与已知限制

> [!WARNING]
> 本项目仅用于个人学习与技术研究；音乐、歌词、封面的版权归各音乐平台与权利人所有。本项目不存储、不传播任何音频文件，只做检索、试听与本地缓存与下载；请支持正版。

- **自签分发**：Apple 不替第三方签名。普通 Apple ID 签名有效 7 天，付费开发者账号 1 年；到期重签，同一 bundle id 与同一证书覆盖安装不丢本地数据。
- **音源由平台决定**：付费、独家、下架、地区限制与第三方限流都可能导致没有源；连续 3 首无源会停止，不会用占位音频充数。
- **现场与演唱会录音**：部分歌曲在现有四家音源里只有现场录音（码率较低、可能没有官方封面与歌词）。搜索去重会保留各平台重复行里信息最完整的一条；现有音源没有更好版本时按资源限制处理。
- **曲风标签**：来源包括本地文件标签、iTunes、QQ 音乐、网易云音乐与酷狗等公开字段，查不到时显示「未分类」。后台预取遇到 429 会停止本批，未补全的曲目在之后的启动中继续；标签只读，不能手动编辑。
- **歌词**：歌词源与音频版本不匹配，或内容质量异常时，宁可不显示也不显示错词。标题、专辑带明确纯音乐版本词，或曲风标签为「纯音乐」的歌曲，歌词页显示「该歌曲为纯音乐，没有歌词」。
- **识曲**：通过麦克风采集环境声音，不使用系统内录；戴耳机、环境嘈杂或音量过小时会失败。
- **iOS 17**：列表头部滚动收缩依赖 iOS 18 及以上的 `onScrollGeometryChange`；iOS 17 上头部保持展开，不崩溃，其余功能可用。
- **大文件批量导入**：系统文件选择器使用 `asCopy:true` 时会先把整批文件复制进临时目录再回调。App 提供等待态、取消提示与两阶段连续进度，复制耗时由系统决定。
- **iPad 适配与多设备迁移**：尚未实现，见路线。
- **无自建服务器**：收藏、历史、设置与缓存都在本机，卸载或换设备会丢失（iCloud 备份默认关闭）。不提供账号、云同步或社交功能。
- **Android / Windows**：不再更新或发布，`android/` 与 `desktop/` 仅作历史存档。

---

## 关于

- GitHub：[@thewonderfulkey](https://github.com/thewonderfulkey)
- 设计文档：[iOS 重写 · 架构设计](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md)
- 需求文档：[iOS 重写 · 需求文档](docs/requirements/2026-12-12-iOS重写-需求文档.md)
- 文档地图：[docs/README.md](docs/README.md) · 架构导览：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 知识库：[docs/knowledge/](docs/knowledge/README.md) · 更新记录：[CHANGELOG.md](CHANGELOG.md)
- 旧线冻结：[ios/FROZEN.md](ios/FROZEN.md)

这是一个个人开源项目。有具体问题可以开 Issue，并附上复现步骤、版本号和诊断导出。

---

## In English

**JZ Music** is a personal, native iOS music client (iOS 17+, Swift 6, SwiftUI) that searches QQ Music, NetEase Cloud Music, Kuwo and Kugou in one place. Every result passes an identity check, stream verification and a shared deadline budget before it reaches the player.

The v3 codebase is a rewrite built around one rule: the correct path should be the only path the code can express. Three SwiftPM packages, seven library targets and 17 feature modules keep dependencies pointing downward. A single engine owns each capability. Playback, downloads and migration are pure reducers, and storage is local-first versioned JSON with atomic writes and a read-only legacy migration.

The current release is **v2.5.23 (build 30)**, distributed as an unsigned IPA for iOS 17+ (self-signing required). Android and Windows clients are legacy and are not part of this release. Architecture, requirements and evidence live in [`docs/`](docs/) and [`evidence/`](evidence/); Chinese documentation is canonical.
