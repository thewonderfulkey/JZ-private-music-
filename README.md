# JZ 音乐助手 · iOS v3

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/v3/banner-dark.png">
    <img src="docs/images/v3/banner-light.png" alt="JZ 音乐助手 iOS v3 —— 四家曲库 · 一套引擎 · 一条真值链" width="100%">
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
  <img alt="v2.5.22 (29)" src="https://img.shields.io/badge/version-2.5.22%20(29)-2E7D32?style=flat-square&labelColor=FAF8F3">
  <img alt="1,846 tests" src="https://img.shields.io/badge/tests-1%2C846-B03A2E?style=flat-square&labelColor=FAF8F3">
  <img alt="33 gates" src="https://img.shields.io/badge/gates-33-1C1916?style=flat-square&labelColor=FAF8F3">
</p>

<p align="center">
  <a href="https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.22"><b>↓ 下载最新 iOS IPA</b></a> ·
  <a href="#架构一张图">架构</a> ·
  <a href="#17-个功能模块">功能</a> ·
  <a href="#质量不是口号">质量</a> ·
  <a href="#构建与测试">构建</a> ·
  <a href="CHANGELOG.md">更新记录</a>
</p>

> [!IMPORTANT]
> **主端是 iOS（`ios-v3/`）。** 这一版是按「需求 → 架构 → 切片实现 → 判据 → 真机证据」重新做出来的，不是给旧版换皮。  
> Android / Windows 旧端保留为历史存档，**本轮不更新、不发布**；最新 Release **只有 iOS 未签名 IPA**。

---

## 最新发布

**v2.5.22（build 29）· iOS 重构版 · 2026-12-29**

| 项 | 值 |
|---|---|
| 安装包 | [`JZ-Music-v2.5.22-a71f071-r38-ios-unsigned.ipa`](https://github.com/thewonderfulkey/JZ-private-music-/releases/tag/v2.5.22) |
| 大小 | 6,993,174 B |
| SHA-256 | `4c2d7e5bcd0332ab308ed3a64cba9de9d7e9723047df935993d4b6a9829d284e` |
| 产品提交 | `a71f071d` |
| 构建 | ipa #38（CI run 52470907540）· 包内核验 16/16 |
| 平台 | iPhone / iOS 17+（iPad 自适应仍是路线项，见 [路线与状态](#路线与状态)） |
| 分发 | 未签名 IPA，需要自签（见 [QUICKSTART](docs/QUICKSTART.md)） |

> **Release 资产只有这个 IPA。** 安装、续签、权限与首次使用说明都在 [docs/QUICKSTART.md](docs/QUICKSTART.md)。
>
> 本版按老板 2026-12-29 14:26 要求修「下载选无损却只有高品」的漏源问题（T74）：先做全源连通性测试，实测《别离开》HENRY刘宪华 在**酷我妖狐腿 `kuwo.yaohu`** 有真 FLAC（50,615,674 B / 1633 kbps / STREAMINFO 48kHz·24bit·2ch·248.768s）；根因是下载选档只补 `SearchRescue` 搜索命中的平台（酷我官方搜索无原唱 → 没有酷我目标），外加慢腿/嗅探预算与妖狐身份字段三个同链路问题。修法：`StreamCapabilities.searchesByMetadata` + 下载 upgrade 分支按同一录音身份补查元数据腿（`TrackSeed.metadataSeed(on:)` 唯一工厂）、下载专用时间档案（单腿 5s / 尝试 4s / 嗅探 5s / 尝试 4s；总 25s）、妖狐身份标题取歌名 `name`；在线播放口径与预算不变（D-03）。
>
> 真机 r38（2.5.22 (29) `a71f071d`）：《别离开》选无损不再弹「只有高品」，`Downloads.json` `quality=lossless` / `actualQualityRaw=lossless` / `backendName=kuwo.yaohu` / `containerRaw=flac` / `receivedBytes=50,615,674`；拉回文件 `fLaC`、STREAMINFO 48k/24bit/2ch/248.768s。证据见 `evidence/v3-M8-22/`。

---

## 实机界面

<p align="center">
  <img src="docs/images/v3/gallery-1.png" alt="JZ 音乐助手真机界面：发现、搜索、播放、歌词" width="100%">
  <img src="docs/images/v3/gallery-2.png" alt="JZ 音乐助手真机界面：下载、收藏、助眠、识曲" width="100%">
  <br>
  <sub>全部是 v3 真机证据包里的真实截图（非设计稿、非模拟器拼图）；最新 2.5.22 证据见 <a href="evidence/v3-M8-22/README.md">evidence/v3-M8-22</a>（上一轮见 <a href="evidence/v3-M8-21/README.md">evidence/v3-M8-21</a>）。</sub>
</p>

---

## 30 秒看懂

- **是什么**：一个纯原生 iOS 音乐客户端。QQ 音乐、网易云音乐、酷我、酷狗四家一起搜，按同一套「身份—取流—验真」规则，只把真正能播、真是这一首的音频交给播放器。
- **为什么难**：四家没有统一 API；元数据各写各的；直链会过期、会回占位音频、会标 320k 实际 128k；客户端必须自己走完「搜索 → 身份 → 取流 → 验真 → 缓存 → 播放」。
- **这次重写的答案**：不是再修一个 bug，而是把旧版反复复发的病，从**结构上**变成写不出来的代码 —— 一个能力只有一个入口，一个事实只有一个源。
- **现在能做什么**：四家搜索、后台连播与锁屏控制、逐字/行级歌词、三档音质下载、本地导入/元数据写回、歌单导入、收藏/最近、识曲、心动模式、84 种环境音助眠、Widget 与 App Intents；旧数据只读迁移已实现（M9 真机迁移实跑待做）。

| 612 | 129,500 | 17 | 15 | 1,846 | 33 |
|---:|---:|---:|---:|---:|---:|
| Swift 文件（470 个产品文件） | 行 Swift（含测试；产品码 74,922 行） | 功能模块 | 唯一引擎 | Core 断言 | 静态闸（每道都有红/绿考试） |

> **没有账号、没有广告、没有自建服务器。** 收藏、历史、设置、缓存与下载都在本机；旧版数据只读迁移，装回旧版仍然能打开。

---

## 为什么重写

旧版不是不努力：6 周 **806 个提交**，其中 **279 个是 fix（34.6%）**。但同一个错会换个模块再长出来：一个「本页搜索丢键盘」修了 **6 个版本**，B 站《雨爱》的封面/歌名 **3 次朝相反方向修**，「点一行只播一首」**3 次复发**，甚至一次「全过」实际只跑了 **323 / 1,943 条断言（16.6%）**。

需求文档把病根写成了三条：

| 根因 | 旧版的样子 |
|---|---|
| **A · 同一事实有两个真值源** | 展示身份 vs 解析结果互相回写；队列口径在 16 个页面手抄；超时值 38 处 / 12 种取值；诊断读数参与产品判断 |
| **B · 需求与口径从未成文** | 只活在补丁、注释和记忆里；6 个已上线模块没有需求/设计文档；15+ 处文档与代码冲突 |
| **C · 修法默认“先让它变绿”** | 等秒数、定时器、无条件删除、把“没网”和“没这首源”混在一起，一律自动跳歌 |

重写的目标不是“代码更好看”，而是三条可检验的判据：

1. **新增一个列表页 / 换一个音源，只需要改一处** —— 有静态闸拦住“第二套写法”。
2. **同一现象第二次出现，先补闸再修** —— 不许在第二套实现上叠补丁。
3. **每条需求都能追到一条判据** —— 判据跑完（不是“人看着像好”）才算完成。

> 旧版的病不是“某个 bug 没修好”，而是“同一个事实有两个源、错的口径写起来比对的还顺手”。
> 所以新架构只做一件事：**让错误的口径写不出来（编译不过），让正确的口径只有一条路可走。**

---

## 架构一张图

<p align="center">
  <img src="docs/images/v3/architecture.png" alt="JZ 音乐助手 v3 架构全景：分层、唯一引擎与六个结构性约束" width="100%">
  <br>
  <sub>矢量源文件：<a href="docs/images/v3/architecture.svg">architecture.svg</a> · 完整设计：<a href="docs/design/2026-12-13-架构设计/iOS重写-架构设计.md">iOS 重写 · 架构设计</a></sub>
</p>

**怎么看这张图：**

- **箭头只能向下**：`App → {Features, UI, Network, Platform, Audio} → Domain → Core`。`JZFeatures` / `JZUI` 只依赖协议，代码里不该出现 Network / Platform / Audio 或 AVFoundation —— 这条由 **G19 + G02** 守门（实测 Xcode 打包构建本身不拦 import，所以不能只靠编译器）。
- **App 是唯一的组合根**：所有实现只在 `AppContainer` 组装一次；不许再出现第二个可写单例（G05）。
- **Domain 有 15 个唯一引擎**，每个能力只有一个入口；**Core 不碰设备**，1,846 条逻辑断言可以在 Linux / macOS 直接跑。
- **右侧六个“写不出来”** 和 **底部三层防线**，是这次重写和旧版最本质的差别。

### 包与 target

| 包 | Targets | 负责 | 依赖 |
|---|---|---|---|
| **JZCoreKit** | `JZCore` · `JZDomain` · `MigrationDryRun` | 纯原语/规则/reducer；引擎编排、端口协议、用例、迁移 | Core → 无；Domain → Core |
| **JZMusicUI** | `JZUI` · `JZFeatures` | 纸墨朱砂设计系统；17 个模块的画面与视图模型 | JZUI/Features → Core/Domain |
| **JZMusicAdapters** | `JZNetwork` · `JZPlatform` · `JZAudio` | 实现 Domain 端口：HTTP、文件/系统面、AVPlayer/音频会话/混音 | → Core/Domain |
| **App / Widget / UITests** | 3 个 Xcode target | 薄壳、主屏小部件、XCUITest | 只在 App 组装实现 |

新增业务文件放进 SwiftPM 包，**不需要改 `project.pbxproj`**。旧版最近 400 个提交里 65.5% 改过工程文件，这个维护黑洞被包结构直接拆掉了。

### 八条架构决定

| # | 决定 | 它挡掉的病 |
|---|---|---|
| D1 | 分层 + 可执行边界（3 个 SwiftPM 包、7 个库 target，G19 守门） | 视图层做业务判定、每页手抄队列、改一处坏一片 |
| D2 | 身份：一份原语 + 五个声明用途的策略（同录音/元数据/搜索去重/识曲/歌词配歌） | B 站播成 DJ 版、封面/歌名修 3 次、歌词串版本 |
| D3 | 时间是绝对预算 `Deadline`，网络 API 没有 `timeout:` 参数 | 三条取流腿各 8s，串成 22s“无源” |
| D4 | 队列只能由 `QueueFactory` 造；Feature 只能调 `QueueStarter` | “点一行只播一首”3 次复发 |
| D5 | 播放 / 下载 / 迁移写成纯 reducer：`state + event → state + effects` | AudioPlayer 2,426 行的竞态与拍脑袋特判 |
| D6 | 版本化 JSON + 原子写 + `.bak`；迁移只读旧文件、只写新文件 | 数据损坏、迁移丢数据、回滚不可读 |
| D7 | 核心逻辑不碰设备：`JZCoreKit` 无 UIKit/AVFoundation/WebKit，Linux/macOS 可测 | “全过”只跑了 16.6%；逻辑测试靠手写清单 |
| D8 | 三层防线：编译器/类型能挡的不写闸；静态闸全部带红/绿考试 | 11 条假绿、闸永远绿 |

### 让错误写不出来的两个例子

```swift
// 1) 网络只认截止时刻，没有 timeout 参数 —— 写不出“8s 串 8s 串 6s”
public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}

// 2) 队列只能由工厂造 —— 页面传不进“只有一首歌”的队列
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
  <sub>红色框 = 唯一入口；虚线 = 带 generation 的异步回调；所有预算来自同一张 TimeBudget 表。</sub>
</p>

1. **点列表一行** → UI 传的是只读的 `DisplayedTrack`，不是“解析后的音频”。
2. **`QueueFactory.make(visible:tapped:)`** → 队列永远是“当前可见的那一列”；`tapped` 不在可见列里就返回 `nil` 并提示，**绝不退回单曲**。
3. **`PlaybackEngine` 纯 reducer** → 事件串行；`generation` 过滤上一首的迟到回调；四模式、预取、失败策略都只写在这一处。
4. **`StreamEngine` + 验真** → 本地/缓存优先，多腿并行但**共享同一个 `Deadline`**（8s 绝对预算）；占位、加密包、假 200、身份不符全部拒收。
5. **`AudioPort`（AVPlayer 单实例）** → 只执行 `load / play / seek / pause`，不决定播什么；失败是 `AppFailure` 值，用户看到唯一文案表里的原因。

**两条和用户有关的规则：** 用户亲手点的歌失败 → 停住并说明原因，不自动跳歌；只有自动续播允许跳，连续 3 首无源就停。

---

## 17 个功能模块

| # | 模块 | 用户看到什么 | 主要落点 |
|---|---|---|---|
| 1 | 外壳与导航 | 开屏、5 Tab 保活、迷你播放条、全屏播放页、侧栏、路由/深链 | `JZFeatures/Shell` |
| 2 | 设计系统 | 纸墨朱砂令牌、语义字体、组件、动效、无障碍、按压反馈 | `JZUI` |
| 3 | 发现 | 10 个模块（Banner/歌手/最近/我的歌单/最新/酷我/网易/B 站/广场…）、三态、每日缓存、下拉刷新 | `JZFeatures/Discover` |
| 4 | 搜索 | 四家并发、四档范围、联想、历史、分页、键盘焦点不丢 | `SearchEngine` + `JZFeatures/Search` |
| 5 | 歌曲列表模板 | 一套骨架：播放全部/随机/本页搜索/定位/行操作；9+ 列表页复用 | `JZUI` + `JZFeatures/Shared` |
| 6 | 取流与音源 | 本地优先、并行、字节/文件头/码率验真、伪源闸、黑名单、离线短路、三档音质 | `StreamEngine` + `JZNetwork` |
| 7 | 播放 | 队列、四模式、推进、预取、后台/锁屏、断点恢复、缓存、失败策略 | `PlaybackEngine` + `JZAudio` + `JZFeatures/Player` |
| 8 | 歌词 | 六源 + 本地旁车、身份闸、逐字/行级、偏移、对齐、缓存、空态 | `LyricsEngine` |
| 9 | 识曲 | 单按钮、暂停音乐、双通道、官方顺序 + 身份/时长闸、其他版本 | `RecognizeEngine` |
| 10 | 收藏 / 最近 / 历史 | 收藏一致、最近 50、搜索历史 20、识曲历史 50、重复复核 | `LibraryStore` |
| 11 | 下载与文件 | 三档音质、校验、后台、三组列表、行操作、本地播放、保存位置、存储自检 | `DownloadEngine` |
| 12 | 本地导入与写回 | 文件导入、元数据补全、编辑、写回（音频体不动）、去重 | `ImportEngine` / `LocalLibrary` |
| 13 | 歌单导入 | 四家分享链接 → 本地快照（导入后零请求可用）、替换、上限 | `PlaylistImportEngine` |
| 14 | 心动模式 | 五路信号、熟悉度、理由、去重惩罚、预取接续、末尾不回 | `HeartbeatEngine` |
| 15 | 助眠 | 84 种环境音、分层混音、定时淡出、下载缓存、与音乐互斥 | `SleepEngine` + `SleepMixer` |
| 16 | 设置 | 11 组、外观三档、缓存配置、数据清理、单实例、诊断入口 | `SettingsStore` |
| 17 | 系统面与数据 | 锁屏/后台/耳机键、Widget、App Intents、车载自动续播、通知、分享、迁移、诊断导出、存储自检 | `JZPlatform` + `MigrationEngine` |

---

## 15 个唯一引擎

| 唯一入口 | 它负责的唯一问题 |
|---|---|
| `DiscoverFeedEngine` | 10 个发现模块并发加载、每日缓存、三态（加载/空/失败），不造假数据 |
| `SearchEngine` | 四平台并发搜索、四档范围、联想/历史、跨源合并与身份去重 |
| `StreamEngine` | 本地/缓存优先、多腿共享一个 Deadline、字节级验真与伪源拒绝 |
| `PlaybackEngine` | 队列/四模式/推进/预取/失败策略/后台快照；唯一能调 `AudioPort` |
| `LyricsEngine` | 六源 + 本地旁车、身份闸、逐字/行级解析、偏移、对齐与缓存 |
| `CoverResolver` | 封面兜底链；只读展示身份，绝不回写歌名/封面 |
| `RecognizeEngine` | 双通道 + 官方顺序 + 身份/时长闸 + 其他版本 |
| `DownloadEngine` | reducer 驱动的三档下载、校验、后台、恢复 |
| `LibraryStore` | 收藏/最近/搜索历史/识曲历史，唯一可写收藏 |
| `ImportEngine` | 本地文件导入、元数据补全、去重、写回（音频体不动） |
| `PlaylistImportEngine` | 四家分享链接 → 本地快照，导入后离线可用 |
| `HeartbeatEngine` | 五路信号推荐、熟悉度、理由、预取接续 |
| `SleepEngine` | 84 个环境音、分层混音、定时淡出、缓存与音频会话互斥 |
| `SettingsStore` | 11 组设置的唯一可写实例 |
| `MigrationEngine` | 旧格式只读迁移：幂等、可中断、可回滚 |

> 谁调谁、端口边界与签名见 [架构设计 §5](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md)。

---

## 数据与隐私

**本机优先，无账号，无自建服务器。** 记录和缓存彻底分开：记录不可再生，必须备份保护；缓存随时可清。

```text
Documents/JZ 音乐/
├─ Music/  Lyrics/  Cover/      ← 下载文件与旁车（文件 App 可见）
├─ Data/                        ← 版本化 JSON 记录：收藏 / 最近 / 历史 / 歌单快照 / 下载记录 / 设置 / 迁移标记…
│  └─ Backup/                   ← 写前 .bak
├─ Cache/                       ← 播放缓存 / 封面 / 歌词（可清空；部分实际落 Library/Caches）
└─ Diagnostics/                 ← 用户主动导出的诊断
```

- 每个文件都是**版本化信封** `{ schema, savedAt, payload }`；读到更高版本会明确报错，不猜。
- 写入走 **`tmp → fsync → rename`** 原子写；主文件损坏时读 `.bak` 并提示，不丢整库。
- **迁移只读旧文件、只写新文件**；每类数据有状态标记，中途杀进程可从断点继续；失败不丢原数据；装回旧版仍可打开收藏/下载/设置。
- 不落直链、签名 URL、临时 token；没有账号；诊断只写，不参与产品判断。
- iCloud 备份默认关；缓存与下载的取舍见架构设计 §6.5。

---

## 质量不是口号

**判据不可自欺**是这次重写的第八条架构决定。每条“通过”都要说明：谁跑的、跑了多少、失败会不会红。

| 层 | 规模 | 跑在哪 | 证明什么 |
|---|---:|---|---|
| Core / Domain 断言 | **1,846** | `swift test`（本地 Linux/WSL 与 macOS CI） | 身份、队列、取流规则、歌词、识曲、心动、助眠、迁移、设置… |
| 适配器测试 | **39**（14 个适配器 + 假绿自检） | ubuntu CI | 四家协议解析、验真规则、失败路径；测试数低于基线必红 |
| UI 用例 | **66**（13 个测试类） | iOS 模拟器 CI + 真机走查 | 搜索焦点、列表收缩、下载/收藏/导入、播放页、设置、系统面 |
| 静态闸 + 红/绿考试 | **33 + 33 = 66** | ubuntu CI / 本地 Python | 唯一引擎、依赖方向、禁止吞错、尺寸上限、设计令牌、需求追溯、知识库… |
| 出包闸 | **16/16** 审计 | fast-ipa / ipa CI | 版本单一源、Widget 嵌入、URL scheme、无 entitlements、二进制是新代码 |
| 真机矩阵 | iPhone 15 | 真机证据包 | 安装、启动、搜索、播放、后台/锁屏、下载、导入、识曲、助眠 |

**几条关键机制：**

- **执行数基线**：`swift test` 的执行数不得低于 baseline；`XCTSkip` 视为红；已知失败白名单只减不增。
- **闸的考试**：每道闸都带红/绿样本；违规样本不红、合规模本不绿，闸本身判失败。
- **变异演练**：故意让下一首失效/让依赖方向错误，验证测试和闸确实能红（不是永远绿）。
- **双裁判**：证据对账裁判（只看 manifest/哈希/时间链/CI）+ 功能裁判（读 diff/代码/真机证据，按用户原话找反例），两者都 PASS 才交付。
- **一次候选只出一个最终包**：中间包不发群；发群前核对版本、哈希、二进制身份。
- **交付闸**：工作区干净 → commit 真改了 iOS → 包内版本 = 版本唯一源 → 插件/资源嵌入 → 二进制与历史包不同。

**CI 五条线：**

| 流水线 | 触发 | 作用 |
|---|---|---|
| `verify-fast` | PR / main / v3 | 静态闸 + 闸考试 + `swift test` + 适配器测试（分钟级，不打包） |
| `ui-targeted` | PR / main / v3 | 改动文件 → 受影响 UI 测试类，只跑子集 |
| `ui-full` | 夜间 / 手动 | 全量 UI 用例 |
| `fast-ipa` | 手动 | device Release 未签名 IPA，只留 artifact |
| `ipa` | main / tag / dispatch | 每日/合并包 + 包审计 16/16 |

> 最新一轮验证记录与截图索引：[evidence/v3-M8-22](evidence/v3-M8-22/README.md)（上一轮见 [evidence/v3-M8-21](evidence/v3-M8-21/README.md)、历史 [evidence/v3-M8-20](evidence/v3-M8-20/README.md)）。  
> 质量口径与判据来源：[需求文档 §10](docs/requirements/2026-12-12-iOS重写-需求文档.md)。

---

## 真实故障复盘

| 旧病（可核对） | 旧版为什么修不住 | v3 的结构解法 |
|---|---|---|
| 连续 7 首各等约 22s 才报“无源” | 三条取流腿各 8s，串行叠加 | `Deadline` 绝对时刻；所有腿共享同一个截止；网络 API 没有 `timeout:` 参数（G01） |
| “点一行只播一首”3 次复发 | 16 个页面各写一遍队列口径 | `PlayQueue` init 私有；只能 `QueueFactory.make(visible:tapped:)`；Feature 只调 `QueueStarter`（G16） |
| 《雨爱》封面/歌名被解析结果改掉，3 次朝相反方向修 | 榜单行和解析结果都能当“这首歌是谁” | `DisplayedTrack`（只读展示快照）与 `ResolvedAudio`（音频事实）分离；播放器不接受 `DisplayedTrack`，UI 不接受 `ResolvedAudio`（G09/G23） |
| 本页搜索敲第二个字符就丢键盘，6 个版本 | 输入框放在 `List` 段头，条件视图一变就重配 | 搜索框放在固定 header 容器；模板组件 + UI 用例断言键盘/焦点不丢（G07） |
| “全过”实际只跑了 16.6% 断言 | 自研 SelfTest 提前退出，外层只 grep ✗ | XCTest + 测试数基线 + 闸的考试 + 双裁判；执行数不足 = 红 |
| v2.4.39 版本号对了、代码没进包 | 只靠“编译成功 + 包名对” | 版本单一源、提交必须真改 iOS、包审计 16/16、二进制身份闸（必须与历史包不同） |

这些不是传闻，是需求文档里的证据链；对应的长期记忆卡片在 [docs/knowledge/](docs/knowledge/README.md)。

---

## 工程结构

```text
Private_music/
├─ ios-v3/                       ← 当前主端（iOS 重构线）
│  ├─ App/                       ← @main、AppDelegate、AppContainer（唯一组合根）、Version.xcconfig
│  ├─ Packages/
│  │  ├─ JZCoreKit/              ← JZCore / JZDomain（纯逻辑，Linux/macOS 可测）
│  │  ├─ JZMusicUI/              ← JZUI / JZFeatures（画面、视图模型、设计系统）
│  │  └─ JZMusicAdapters/        ← JZNetwork / JZPlatform / JZAudio（实现端口）
│  ├─ Widget/                    ← 主屏小部件
│  ├─ UITests/                   ← XCUITest（66 条）
│  └─ JZMusicHelper.xcodeproj    ← 薄工程：App / Widget / UITests 3 个 target
├─ docs/
│  ├─ design/                    ← 架构设计（含逐模块方案与 ADR）
│  ├─ requirements/              ← 需求文档 / FR 追溯 / 验收口径
│  ├─ dev/                       ← 每片计划、任务台账、HANDOFF
│  ├─ knowledge/                 ← 跨模型知识库（路径卡）
│  └─ images/v3/                 ← README 视觉资产（架构图 SVG + 真机拼图）
├─ tools/
│  ├─ gates/                     ← 33 道静态闸 + 考试
│  ├─ dev/                       ← verify.sh / UI runner / 迁移试跑 / 证据脚本
│  ├─ ios/                       ← pbxproj / 出包检查
│  └─ notify/                    ← 飞书交付
├─ evidence/                     ← 每片证据包（CI 日志 / 真机截图 / manifest / 裁判）
├─ CHANGELOG.md                  ← 逐版本记录（含真机未验项）
├─ ios/                          ← 旧线 v2.4，已冻结只读（FROZEN.md）
├─ android/ · desktop/           ← 旧端历史存档，本轮不发布
└─ releases/                     ← 历史包存档（最新版走 GitHub Release）
```

---

## 构建与测试

**要求**：macOS + Xcode 16+（CI 用 macOS 15 runner）；目标系统 iOS 17+；Swift 6 工具链。纯静态闸与适配器测试在 Linux / Windows Python 3 也能跑。

```bash
# 1) 构建未签名 IPA（与 CI 同一条构建命令）
xcodebuild build \
  -project ios-v3/JZMusicHelper.xcodeproj \
  -target JZMusicHelper -configuration Release -sdk iphoneos \
  SYMROOT="$PWD/build/products" OBJROOT="$PWD/build/obj" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 2) Core / Domain 逻辑测试（Linux / macOS）
swift test --package-path ios-v3/Packages/JZCoreKit

# 3) 静态闸 + 闸的考试 + pbxproj 检查
python3 tools/gates/run_all.py
python3 tools/ios/check_pbxproj_v3.py

# 4) 一条命令（闸 + 考试 + Core 断言 + 适配器；WSL / macOS）
bash tools/dev/verify.sh

# 5) 指定 UI 测试类（macOS + 模拟器）
bash tools/dev/run_ui_tests.sh "DiscoverUITests DownloadsUITests FavoritesUITests"
```

更多：[ios-v3/README.md](ios-v3/README.md) · 架构全文 [docs/design/2026-12-13-架构设计/iOS重写-架构设计.md](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md) · 发布流程 [docs/RELEASE.md](docs/RELEASE.md)。

---

## 路线与状态

- **当前版本**：2.5.22（build 29），产品提交 `a71f071d`；最新证据见 [evidence/v3-M8-22](evidence/v3-M8-22/README.md)。
- **已完成**：M0–M7 的功能与架构切片（骨架/数据、身份+搜索、取流+播放、歌词+播放页、收藏+下载+导入、发现、识曲+心动+助眠）已落地并按片验收。
- **进行中**：M8（系统面收尾 + 连续真机小修）；近期主要在打磨列表头部滚动收缩（发现榜单/详情/收藏）、本地导入即时反馈、下载页排版、真机回归。
- **尚未开始**：M8 片 2 **iPad 自适应**（`PadShell` / 侧栏两栏 / 键盘快捷键）；M9 **真机矩阵 + 旧数据迁移实跑 + V1 最终验收**。这些不会在 README 里写成“已支持”。

---

## 边界与已知限制

> [!WARNING]
> 本项目仅用于个人学习与技术研究；音乐、歌词、封面的版权归各音乐平台与权利人所有。本项目**不存储、不传播**任何音频文件，只做检索、试听与本地缓存/下载；请支持正版。

- **自签分发**：Apple 不替第三方签名。普通 Apple ID 签 7 天、付费开发者账号 1 年；到期重签，**同一 bundle id + 同一证书**覆盖安装不丢本地数据。
- **音源不由客户端决定**：付费、独家、下架、地区限制、第三方限流都可能没有源；连续 3 首无源会停，不会拿占位音频充数。
- **识曲是麦克风听空气**：不是系统内录；戴耳机/环境吵/音量小会失败。
- **iOS 17**：列表头部滚动收缩依赖 iOS 18+ 的 `onScrollGeometryChange`；iOS 17 上保持展开（不崩溃），其余功能可用。
- **大文件批量导入**：系统文件选择器 `asCopy:true` 会先复制整批文件再回调；App 已提供等待态、取消提示和两阶段连续进度，但复制耗时由系统决定（2026-12-28 真机实测，`asCopy:false` 对 App 外文件也不回调，因此保留现状）。
- **iPad 适配与多设备迁移**：尚未落地，见路线。
- **无自建服务器**：收藏、历史、设置、缓存都在本机；卸载/换设备会丢（iCloud 备份默认关）。不提供账号体系、云同步或社交功能。
- **Android / Windows**：本轮不更新、不发布，`android/` 与 `desktop/` 仅作历史存档。

---

## 关于

- GitHub：[@thewonderfulkey](https://github.com/thewonderfulkey)
- 设计文档：[iOS 重写 · 架构设计](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md)
- 需求文档：[iOS 重写 · 需求文档](docs/requirements/2026-12-12-iOS重写-需求文档.md)
- 文档地图：[docs/README.md](docs/README.md) · 架构导览：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 长期记忆：[docs/knowledge/](docs/knowledge/README.md) · 更新记录：[CHANGELOG.md](CHANGELOG.md)
- 旧线冻结：[ios/FROZEN.md](ios/FROZEN.md)

这是一个个人开源项目。如果它对你有帮助，欢迎 Star；有具体问题可以开 Issue，附上复现步骤、版本号与诊断导出。

---

## In English

**JZ Music** is a personal, native iOS music client (iOS 17+, Swift 6, SwiftUI) that searches QQ Music, NetEase Cloud Music, Kuwo and Kugou in one place. Every result must pass an identity gate, stream verification and a shared deadline budget before it reaches the player.

The v3 codebase is a ground-up rewrite built around one rule: **the correct way should be the only way the code can express**. Three SwiftPM packages, seven library targets and 17 feature modules keep dependencies pointing downward; a single engine owns each capability; playback, downloads and migration are pure reducers; storage is local-first versioned JSON with atomic writes and read-only legacy migration.

The latest release is an **unsigned IPA** for iOS 17+ (self-signing required). Android and Windows clients are legacy and are not part of this release. Architecture, requirements and evidence live in [`docs/`](docs/) and [`evidence/`](evidence/); Chinese documentation is canonical.
