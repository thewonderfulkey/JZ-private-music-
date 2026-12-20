# 播客模式（iOS）Implementation Plan

> ## ⛔ 已作废（2026-12-03 01:47）
>
> **不要执行这份计划。** 需求本身被否决了：iPhone 用户本来就有 Apple Podcasts，增量是 0。
> 见 [`docs/decisions/2026-12-03-否决-播客模块.md`](../../decisions/2026-12-03-否决-播客模块.md)。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 JZ 音乐助手 iOS 的侧边栏「助眠模式」下面加「播客模式」：独立播放器、Apple iTunes + RSS 公开数据、收藏节目、只记播客进度，全程不需要登录。

**Architecture:** 先把「谁在响」抽成 `AudioCoordinator`（音乐/助眠/播客三方仲裁，Phase 1，行为零变化），再叠播客模块：`PodcastClient`（搜索/榜单/feed + 缓存）→ `PodcastFeedParser`（RSS 容错）→ `PodcastStore`（收藏+进度两个 `@Observable`）→ 四个页面 → `PodcastPlayer`（自己持 `AVPlayer`，向 Coordinator 申请会话）。

**Tech Stack:** SwiftUI + Observation（`@Observable`）、`AVPlayer`/`AVAudioSession`、Foundation `XMLParser`、`URLSession`、Codable + Documents JSON。无第三方依赖。

**Spec:** `docs/superpowers/specs/2026-12-03-podcast-mode-design.md`

## Global Constraints

- 颜色只用 `Tokens.Palette.paper` / `paperElevated` / `vermilion`；**朱砂一屏只允许一处实心**
- 字号一律语义字体或 `FontRole.*`；不写 `Font.system(size:)`
- 间距/圆角只从 `Tokens.Spacing.*` / `Tokens.Radius.*` 取
- 所有可点元素 ≥ 44pt（`Tokens.Spacing.minTapTarget`）
- 播客数据全在本地：`podcast_favorites.json`、`podcast_progress.json`，`Data.write(options: .atomic)`
- **不更动** `PlayerEngine`、`PlaybackCache`、`DownloadManager`、`LibraryStore`、`Song` 的内部逻辑
- 播客音频**不进** `PlaybackCache`
- 搜索一次 `limit=200`；**不做网络分页**（`offset` 实测无效）
- 「加载更多」是**本地切片**，每次 +20
- 榜单端点必须缓存 15 分钟 + 失败降级旧数据
- 移动网下 feed 只解析最近 30 条
- 每个新建 `.swift` 必须同时改 `ios/JZMusicHelper.xcodeproj/project.pbxproj`（4 处：PBXFileReference / PBXBuildFile / PBXGroup / PBXSourcesBuildPhase）
- 参与自测的文件必须加进 `.github/workflows/ios-ipa.yml` 的 `swiftc` 文件列表
- 所有面向用户的文案走中文；来源标注文案见 spec §14.1
- 任何对外请求都不带 Apple 凭证；不发 `amp-api.podcasts.apple.com`

## Review Focus

按"最容易咬到真人用户"排序，每条都已钉到对应 task 的测试里：

1. **音乐/助眠/播客快速连点切换** → 是否出现两路同时发声（Task 1 的互斥测试 + Task 2 的真机 checklist）
2. **锁屏按播放时当前持有者不是音乐** → 是否放出音乐（Task 1 的 owner 判定 + Task 10 的 `resolveCommandOwner` 测试）
3. **移动网打进 439 集的长节目详情** → 是否一口气拉 7.7 MB（Task 6 的 30 条截断测试）
4. **播放中拔耳机** → 是否外放（Task 10 的 `.oldDeviceUnavailable` 测试）
5. **长节目翻到第 200 集之后** → RSS 的三种 `duration` 格式是否被算成 0（Task 4 的三格式测试）

---

## 每一步的预期结果（开工前先看这张表）

**规则**：每个 task 写完立刻跑，**看到"预期"那一列才算过**；不符就回到该 task 的"实现"步重改，**不许带着红灯进下一个 task**。

| Task | 跑什么 | 看到什么算过 | 不符怎么回退 |
|---|---|---|---|
| 1 AudioCoordinator | `swiftc … && ./build/jz-selftest` | `[12] AudioCoordinator` 下 **9 行全 ✓**；末尾 `通过 N / 失败 0`、`全部通过` | 回 Step 3 改状态转换；**不许改断言**（断言就是需求） |
| 2 接线 | `./build/jz-selftest` | 新增断言全 ✓，**且原有 743 条一条不红** | 红一条就回 Step 3；连续 2 次修不好 → 停手，先确认是不是 `onWillStart` 的单槽语义被破坏 |
| 3 模型 | `./build/jz-selftest` | `[13] 播客模型` **6 行全 ✓**（含 97% 判定、时长为 0 不算听完、跨节目 key 不撞、Codable 往返） | 回 Step 3 |
| 4 RSS 解析 | `./build/jz-selftest` | `[14] RSS 解析` **13 行全 ✓**：三种 duration 各解对、两种日期都非 nil、缺 guid 有兜底、limit=2 真截断 | 回 Step 3；**解析器是纯函数，不许靠网络或真机替代断言** |
| 5 Store | `./build/jz-selftest` | 收藏重开仍在/删掉重开不在；进度 520 条写完后 `items.count == 500`；`unfinished(3)` 是 `updatedAt` 倒序 | 回 Step 3 |
| 6 Client | `./build/jz-selftest` | `[15] 播客客户端` 5 行全 ✓（TTL 内外、降级取旧值、有新鲜值不回退） | 回 Step 3 |
| 6 冒烟 | 临时 main 打印条数 | `searchShows("科技","cn")` 条数在 **60~120** 之间（实测 82） | 条数为 0 → 先查 User-Agent / 网络，**不许加参数硬凑** |
| 7 侧边栏 | `python3 tools/ios/check_pbxproj.py && python3 tools/ios/check_ui_hygiene.py` | 两个脚本 **退出码 0** | 退出码非 0 → 按脚本报的行号修 pbxproj/UI 违规 |
| 7 真机 | 手动 | 侧边栏**两行**（助眠 + 播客）；点播客 push 出页面；底部五格栏在；能返回 | 缺一行 → 检查 `SidebarOverlay.init` 参数有没有传进去 |
| 8 首页 | 真机 | ① 断网有缓存 → 榜单显示旧数据 + 小字「榜单暂时没更新」② 无缓存 → 「榜单暂时拉不到，下拉重试」③ 收藏为空时那一块**完全没有像素** | — |
| 9 详情 | 真机 + 断言 | 439 集节目：Wi-Fi 下能一路点到最早一集；**条目数 = lookup ∪ RSS 并集**，比单看 RSS 只多不少；无音频的集**在列表里看得见**且标「无音频」 | 少了条目 → 合并逻辑按 guid 匹配失败，回 Step 3 查 key |
| 10 播放器 | `./build/jz-selftest` + 真机 | 断言：中断恢复/拔耳机暂停 4 行全 ✓；真机：锁屏控制的是播客、拔耳机立即停、来电后按系统恢复、开音乐则播客停 | 锁屏放出音乐 → `resolveCommandOwner` 没接对 |
| 10 悬浮条 | 真机（**关键**） | 播一集 → 杀 App → 重开 → 进播客页 → **底部悬浮条还在，显示同一集** → 点播放从上次位置继续 | 不在了 → `restoreLastSession()` 没在模块首次出现时调，或快照没落盘 |
| 11 搜索 | 真机 | 搜「科技」→「全部」段节目 + 单集两段都有；切「单集」只出单集且**点了直接播**；点 20 次「加载更多」到底按钮变灰 | — |
| 12 闭环 | 真机全流程 + 全部脚本 | 走完 Step 4 那条链路；`./build/jz-selftest` 全绿；两个静态检查 0 | — |

**硬规则（写进执行纪律）**：

1. **断言红了只改实现，不许改断言**。断言是从需求抄过来的，改它等于改需求 —— 那就该停下来问老板，不是偷偷放宽。
2. **同一个断言连续 2 次改不好，停手记录**，回到设计层判断"是不是这个需求本身写错了"，不要在一个点上死磕。
3. **编译不过不许用注释绕**。先把编译修好再谈逻辑。
4. **UI 类 task 没有单测**，验收就是那张真机表 —— 拍屏或录屏留档，别口头说"看了没问题"。
5. 每个 task 结束时工作区必须**干净可提交**：`git status` 无未跟踪的临时文件。

---

## File Structure


**Phase 1（新建 1 个 / 修改 3 个）**

| 文件 | 责任 |
|---|---|
| `Services/AudioCoordinator.swift` | 唯一会话 owner；`request`/`release`；音乐优先 |
| `Services/SleepAudioEngine.swift` | 改：申请/释放走 Coordinator |
| `Models/PlayerEngine.swift` | 改：起播/停止时通知 Coordinator（只加调用，不改内部） |
| `Services/NowPlayingCenter.swift` | 改：`resolveCommandOwner()` |

**Phase 2（新建 9 个 / 修改 6 个）**

| 文件 | 责任 |
|---|---|
| `Models/Podcast.swift` | 4 个 Codable 模型 + 时长/日期归一工具 |
| `Models/PodcastStore.swift` | 收藏 + 进度，两个独立 `@Observable` |
| `Services/PodcastClient.swift` | 搜索/榜单/feed；缓存落盘；降级；节流 |
| `Services/PodcastFeedParser.swift` | `XMLParser` delegate，流式 + 容错 + 30 条截断 |
| `Services/PodcastPlayer.swift` | 独立 `AVPlayer`；倍速/跳转/队列/进度写盘 |
| `Views/PodcastHomeView.swift` | 四模块首页 |
| `Views/PodcastSearchView.swift` | 三段筛选 + 本地分批 |
| `Views/PodcastShowDetailView.swift` | 详情 + 单集列表 |
| `Views/PodcastPlayerView.swift` | sheet 播放页 |
| `Views/PodcastMiniBar.swift` | 播客迷你条 |
| `Views/PodcastComponents.swift` | 卡片/行/空态/骨架 |
| `Views/DiscoverSidebar.swift` | 加一行入口（改 init 签名） |
| `Views/RootTabView.swift` | 传 `onPodcast` |
| `Views/DiscoverView.swift` | 加 `navigationDestination` |
| `Models/SettingsStore.swift` | 加 `podcastCountry` |

---

# Phase 1：AudioCoordinator

## Task 1: 会话仲裁状态机

**Files:**
- Create: `ios/JZMusicHelper/Services/AudioCoordinator.swift`
- Test: `ios/SelfTest/main.swift`（新增 `audioCoordinatorAssertions()` 并追加调用）

**Interfaces:**
- Produces:
  ```swift
  @MainActor @Observable
  final class AudioCoordinator {
      static let shared: AudioCoordinator
      enum Owner: String { case none, music, sleep, podcast }
      private(set) var owner: Owner
      /// 申请占用；会先让当前持有者停（除 music 外，任何请求都让 music 停下）
      func request(_ want: Owner) async
      /// 释放；只有当前持有者能释放自己
      func release(_ from: Owner)
      /// 远程命令该由谁处理
      func commandOwner() -> Owner
  }
  ```
- 规则：`music` 是常驻优先级最高；`sleep` 与 `podcast` **同权**（老板 2026-12-03 口径）；重复 `request` 同一 owner 幂等。

- [ ] **Step 1: 写失败测试** —— 在 `ios/SelfTest/main.swift` 追加：

```swift
// MARK: - 12 播客：会话仲裁（AudioCoordinator）
func audioCoordinatorAssertions() {
    print("\n[12] AudioCoordinator")
    let c = AudioCoordinator.makeForTesting()
    check("初始为 none", c.owner == .none)
    c.requestSync(.podcast)
    check("播客拿到会话", c.owner == .podcast)
    c.requestSync(.sleep)
    check("助眠抢走（与播客同权）", c.owner == .sleep)
    c.requestSync(.music)
    check("音乐最高优先", c.owner == .music)
    c.requestSync(.podcast)
    check("播客抢不走音乐", c.owner == .music)
    c.release(.podcast)
    check("非持有者释放无效", c.owner == .music)
    c.release(.music)
    check("持有者释放后为 none", c.owner == .none)
    c.requestSync(.podcast); c.requestSync(.podcast)
    check("重复申请幂等", c.owner == .podcast)
    check("commandOwner 跟随 owner", c.commandOwner() == .podcast)
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `swiftc -Onone -swift-version 5 -o build/jz-selftest ios/JZMusicHelper/Services/AudioCoordinator.swift ios/SelfTest/main.swift 2>&1 | head -20`
Expected: `cannot find 'AudioCoordinator' in scope`

- [ ] **Step 3: 实现 `AudioCoordinator`**

`request` 为 `async`（真实实现要等对方停完），测试用 `requestSync` 同步版绕过等待；两者共享同一私有状态转换函数 `transition(to:)`。`release(_:)` 只在 `owner == from` 时置 `.none`。

- [ ] **Step 4: 跑测试确认通过**

Run: 同 Step 2，再 `./build/jz-selftest`
Expected: `[12] AudioCoordinator` 全 ✓，末尾 `全部通过`

- [ ] **Step 5: 把新文件加进 pbxproj + CI**

- `project.pbxproj` 加 4 处引用（照 `SleepAudioEngine.swift` 的写法复制改 ID）
- `.github/workflows/ios-ipa.yml` 的 `swiftc` 列表加 `ios/JZMusicHelper/Services/AudioCoordinator.swift`

- [ ] **Step 6: 静态检查 + 提交**

```bash
python3 tools/ios/check_pbxproj.py && python3 tools/ios/check_ui_hygiene.py
git add ios/JZMusicHelper/Services/AudioCoordinator.swift ios/SelfTest/main.swift \
        ios/JZMusicHelper.xcodeproj/project.pbxproj .github/workflows/ios-ipa.yml
git commit -m "feat(audio): add AudioCoordinator session arbitration with tests"
```

## Task 2: 把音乐与助眠接进 Coordinator（行为零变化）

**Files:**
- Modify: `ios/JZMusicHelper/Services/SleepAudioEngine.swift`（申请/释放处）
- Modify: `ios/JZMusicHelper/Models/PlayerEngine.swift`（起播/暂停/停止处）
- Modify: `ios/JZMusicHelper/Services/NowPlayingCenter.swift`

**Interfaces:**
- Consumes: Task 1 的 `request/release/commandOwner`
- Produces: `NowPlayingCenter` 内部 `resolveCommandOwner() -> AudioCoordinator.Owner`，后续 Task 10 直接调

- [ ] **Step 1: 写失败测试** —— 追加到 `audioCoordinatorAssertions()`：

```swift
    check("音频命令优先给播客", { () -> Bool in
        c.requestSync(.podcast); return c.commandOwner() == .podcast
    }())
    check("播客释放后回落到 none", { () -> Bool in
        c.release(.podcast); return c.commandOwner() == .none
    }())
```

- [ ] **Step 2: 跑测试确认失败**（`resolveCommandOwner` 还没接到 `commandOwner`）

- [ ] **Step 3: 接线** —— `SleepAudioEngine` 的 `onWillStart` / `releaseSessionForMusic` 改为调 `AudioCoordinator.request(.sleep)` / `.release(.sleep)`；`PlayerEngine` 起播前 `request(.music)`、停止后 `release(.music)`；`NowPlayingCenter` 里 6 个远程命令改成先问 `resolveCommandOwner()`。
  **注意**：`onWillStart` 是单槽闭包，接线后**保留它**（兼容），只是不再由它决定让位。

- [ ] **Step 4: 跑全部现有断言**

Run: `./build/jz-selftest`
Expected: **原有 743 条全绿**（一条都不许红）+ 新增 [12] 全 ✓

- [ ] **Step 5: 真机 checklist（必须人验）**

| 场景 | 期望 |
|---|---|
| 音乐播放中 → 进助眠开播 | 音乐停，助眠响，只有一路声音 |
| 助眠播放中 → 回音乐按播放 | 助眠停，音乐响 |
| 助眠响着直接杀回音乐连点三次 | 不出现双响 |
| 音乐播放中按锁屏暂停 | 暂停的是音乐 |
| 助眠播放中按锁屏播放 | **不放音乐** |

- [ ] **Step 6: 提交**

```bash
git add -A && git commit -m "refactor(audio): route music/sleep session through AudioCoordinator (no behavior change)"
```

---

# Phase 2：播客模块

## Task 3: 数据模型

**Files:**
- Create: `ios/JZMusicHelper/Models/Podcast.swift`
- Test: `ios/SelfTest/main.swift`（新增 `podcastModelAssertions()`）

**Interfaces:**
- Produces:
  ```swift
  struct PodcastShow: Identifiable, Codable, Hashable, Sendable {
      let id, name, artist, feedURL, artworkURL, country, storeURL: String
      let genre, descriptionText: String?
      let episodeCount: Int?
  }
  struct PodcastEpisode: Identifiable, Codable, Hashable, Sendable {
      let id, showID, title, audioURL: String
      let publishedAt: Date?
      let durationSeconds: Int?
      let descriptionText, imageURL: String?
      let explicit: Bool
  }
  struct PodcastFavorite: Identifiable, Codable, Sendable { var id: String { show.id }; let show: PodcastShow; let favoritedAt: Date }
  struct PodcastProgress: Identifiable, Codable, Sendable {
      var id: String { episodeID }
      let episodeID, showID: String
      let positionSeconds, durationSeconds: Double
      let updatedAt: Date
      let episodeTitle: String     // 快照：冷启动不重拉 feed
      let artworkURL: String?
      var isFinished: Bool { durationSeconds > 0 && positionSeconds / durationSeconds > 0.97 }
  }
  /// 进度主键：showID + ":" + guid
  func podcastProgressKey(showID: String, guid: String) -> String
  ```

- [ ] **Step 1: 写失败测试**

```swift
func podcastModelAssertions() {
    print("\n[13] 播客模型")
    let p = PodcastProgress(episodeID: "s1:abc", showID: "s1", positionSeconds: 100,
                            durationSeconds: 1000, updatedAt: Date(), episodeTitle: "第一集",
                            artworkURL: nil)
    check("未听完", !p.isFinished)
    let done = PodcastProgress(episodeID: "s1:def", showID: "s1", positionSeconds: 975,
                               durationSeconds: 1000, updatedAt: Date(), episodeTitle: "x", artworkURL: nil)
    check("97% 记听完", done.isFinished)
    let zero = PodcastProgress(episodeID: "a", showID: "a", positionSeconds: 0,
                               durationSeconds: 0, updatedAt: Date(), episodeTitle: "x", artworkURL: nil)
    check("时长为 0 不算听完", !zero.isFinished)
    check("进度主键带节目前缀", podcastProgressKey(showID: "s1", guid: "1") == "s1:1")
    check("跨节目同 guid 不撞", podcastProgressKey(showID: "s1", guid: "1") != podcastProgressKey(showID: "s2", guid: "1"))
    // 编解码往返
    let show = PodcastShow(id: "1", name: "n", artist: "a", feedURL: "f", artworkURL: "c",
                           country: "cn", storeURL: "u", genre: nil, descriptionText: nil, episodeCount: nil)
    let data = try! JSONEncoder().encode(show)
    check("Codable 往返", (try! JSONDecoder().decode(PodcastShow.self, from: data)).feedURL == "f")
}
```

- [ ] **Step 2: 跑测试确认失败**（`PodcastProgress` 未定义）
- [ ] **Step 3: 实现 4 个 struct + `podcastProgressKey`**
- [ ] **Step 4: 跑测试确认通过**
- [ ] **Step 5: pbxproj + CI + 提交**（命令同 Task 1 Step 6，文件换成 `Models/Podcast.swift`）

## Task 4: RSS 解析（本项目最容易出错的一块）

**Files:**
- Create: `ios/JZMusicHelper/Services/PodcastFeedParser.swift`
- Test: `ios/SelfTest/main.swift`（新增 `podcastParserAssertions()`）

**Interfaces:**
- Produces:
  ```swift
  enum PodcastDuration { static func seconds(from raw: String) -> Int? }   // "3600" / "1:00:00" / "01:00:00"
  enum PodcastDate { static func parse(_ raw: String) -> Date? }           // "+0800" / "GMT" / "-0000"
  final class PodcastFeedParser: NSObject, XMLParserDelegate {
      /// 最多收 limit 集（0 = 不限）
      static func parse(data: Data, showID: String, limit: Int) -> [PodcastEpisode]
  }
  ```

- [ ] **Step 1: 写失败测试**（用内联 XML 字符串，不联网）

```swift
func podcastParserAssertions() {
    print("\n[14] RSS 解析")
    check("纯秒", PodcastDuration.seconds(from: "3600") == 3600)
    check("分:秒", PodcastDuration.seconds(from: "64:25") == 3865)
    check("时:分:秒", PodcastDuration.seconds(from: "1:04:25") == 3865)
    check("带空格", PodcastDuration.seconds(from: " 1:04:25 ") == 3865)
    check("脏值返回 nil", PodcastDuration.seconds(from: "abc") == nil)

    let xml = """
    <rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel>
      <item><title>E1</title><guid>g1</guid><pubDate>Wed, 02 Dec 2026 17:30:00 +0800</pubDate>
        <itunes:duration>1:04:25</itunes:duration>
        <enclosure url="https://x/1.mp3" type="audio/mpeg" length="1"/></item>
      <item><title>E2</title><pubDate>Tue, 01 Dec 2026 10:00:00 GMT</pubDate>
        <itunes:duration>3625</itunes:duration>
        <enclosure url="https://x/2.mp3" type="audio/mpeg" length="1"/></item>
      <item><title>E3</title><guid>g3</guid></item>
    </channel></rss>
    """
    let eps = PodcastFeedParser.parse(data: Data(xml.utf8), showID: "s1", limit: 0)
    check("三集全收", eps.count == 3)
    check("h:mm:ss 正确", eps[0].durationSeconds == 3865)
    check("纯秒正确", eps[1].durationSeconds == 3625)
    check("+0800 日期可解", eps[0].publishedAt != nil)
    check("GMT 日期可解", eps[1].publishedAt != nil)
    check("缺 guid 用音频 URL 兜底", eps[2].id.hasPrefix("s1:") && eps[2].id.count > 10)
    check("缺 enclosure 的条目照样产出（audioURL 空）", eps[2].audioURL.isEmpty)

    let capped = PodcastFeedParser.parse(data: Data(xml.utf8), showID: "s1", limit: 2)
    check("limit=2 截断", capped.count == 2)
}
```

- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现** —— `XMLParser` delegate，后台队列调用；`limit > 0` 且已收够时 `abortParsing()`；`id = podcastProgressKey(showID:guidOrHash)`；`audioURL` 取 `enclosure@url`，空则留 `""` 由上层过滤
- [ ] **Step 4: 跑测试确认通过**
- [ ] **Step 5: pbxproj + CI + 提交**

## Task 5: PodcastStore（收藏 + 进度）

**Files:**
- Create: `ios/JZMusicHelper/Models/PodcastStore.swift`
- Test: `ios/SelfTest/main.swift`（新增 `podcastStoreAssertions()`，用临时目录）

**Interfaces:**
- Produces:
  ```swift
  @Observable final class PodcastFavoriteStore {
      static let shared: PodcastFavoriteStore
      private(set) var items: [PodcastFavorite]        // 最近收藏在前
      func isFavorite(_ showID: String) -> Bool
      func toggle(_ show: PodcastShow)                 // 加/删
      init(directory: URL)                             // 测试注入
  }
  @Observable final class PodcastProgressStore {
      static let shared: PodcastProgressStore
      private(set) var items: [PodcastProgress]        // 最多 500 条
      func progress(for episodeID: String) -> PodcastProgress?
      func upsert(_ p: PodcastProgress)
      func unfinished(limit: Int) -> [PodcastProgress] // 按 updatedAt 倒序
      func flush()                                     // 强制落盘
      init(directory: URL)
  }
  ```

- [ ] **Step 1: 写失败测试**：空目录初始化 → 加两个收藏 → 重开 store 仍在 → toggle 删掉 → 重开不在；进度 upsert 300 条后 upsert 到 520 条，`items.count == 500` 且最旧的被淘汰；`unfinished(limit:3)` 返回 3 条且 `updatedAt` 倒序
- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现**（照 `MyPlaylistStore` 的骨架：`save()`/`load()`、`Data.write(options: .atomic)`）
- [ ] **Step 4: 跑测试确认通过**
- [ ] **Step 5: pbxproj + CI + 提交**

## Task 6: PodcastClient（缓存 / 降级 / 节流 / 移动网截断）

**Files:**
- Create: `ios/JZMusicHelper/Services/PodcastClient.swift`
- Test: `ios/SelfTest/main.swift`（新增 `podcastClientAssertions()`，只测纯逻辑部分：缓存判定、降级选择、limit 计算）

**Interfaces:**
- Produces:
  ```swift
  struct PodcastCacheEntry<T: Codable>: Codable { let value: T; let savedAt: Date }
  enum PodcastCachePolicy {
      static func isValid(savedAt: Date, ttl: TimeInterval, now: Date) -> Bool
      /// 降级：过期但有旧值 → 用旧的
      static func choose<T>(fresh: T?, cached: PodcastCacheEntry<T>?, now: Date, ttl: TimeInterval) -> (T?, Bool) // (值, 是否降级)
  }
  final class PodcastClient {
      static let shared: PodcastClient
      func searchShows(term: String, country: String, limit: Int = 200) async throws -> [PodcastShow]
      func searchEpisodes(term: String, country: String, limit: Int = 200) async throws -> [PodcastEpisode]
      func charts(country: String) async throws -> [PodcastShow]
      func fetchFeed(show: PodcastShow, force: Bool, episodeLimit: Int) async throws -> [PodcastEpisode]
      var isExpensiveNetwork: Bool { get }   // 由调用方注入，测试可覆盖
  }
  ```

- [ ] **Step 1: 写失败测试**

```swift
func podcastClientAssertions() {
    print("\n[15] 播客客户端")
    let now = Date()
    check("TTL 内有效", PodcastCachePolicy.isValid(savedAt: now.addingTimeInterval(-60), ttl: 900, now: now))
    check("TTL 外失效", !PodcastCachePolicy.isValid(savedAt: now.addingTimeInterval(-1000), ttl: 900, now: now))
    let cached = PodcastCacheEntry(value: [1, 2], savedAt: now.addingTimeInterval(-99999))
    let (v, degraded) = PodcastCachePolicy.choose(fresh: nil, cached: cached, now: now, ttl: 900)
    check("请求失败用旧缓存", v == [1, 2] && degraded)
    let (v2, d2) = PodcastCachePolicy.choose(fresh: [9], cached: cached, now: now, ttl: 900)
    check("有新鲜值优先", v2 == [9] && !d2)
}
```

- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现**
  - 缓存落 `Caches/podcast/`（`JSONEncoder` + 日期）
  - `charts` 15 分钟 TTL、搜索 15 分钟、feed 30 分钟
  - `fetchFeed` 里 `episodeLimit = isExpensiveNetwork ? 30 : 0`，`force == true` 时绕过缓存
  - 节流：`Actors` 或串行队列控制，同时最多 2 个 iTunes 请求、60 秒内最多 15 次
  - 全部请求 `User-Agent` 带应用标识
- [ ] **Step 4: 跑测试确认通过**
- [ ] **Step 5: 联网冒烟（人工）**：`PodcastClient.searchShows(term:"科技", country:"cn")` 打印条数，应在 80 左右
- [ ] **Step 6: pbxproj + CI + 提交**

## Task 7: 侧边栏入口 + 路由 + 空页面

**Files:**
- Modify: `ios/JZMusicHelper/Views/DiscoverSidebar.swift`（`SidebarOverlay.init` 加 `onPodcast`）
- Modify: `ios/JZMusicHelper/Views/RootTabView.swift`（传闭包）
- Modify: `ios/JZMusicHelper/Views/DiscoverView.swift`（`navigationDestination`）
- Modify: `ios/JZMusicHelper/Services/AppRouter.swift`（`pendingPodcast`）
- Create: `ios/JZMusicHelper/Views/PodcastHomeView.swift`（先只有标题 + 页脚）

**Interfaces:**
- Produces: `router.pendingPodcast: Bool`、`PodcastHomeView()`

- [ ] **Step 1: 改 `SidebarOverlay`** —— init 加 `let onPodcast: () -> Void`；在「助眠模式」那一行下面加「播客模式」，图标 `antenna.radiowaves.left.and.right`，副标题「Apple Podcasts 公开目录」，同款 `row(...)`
- [ ] **Step 2: 改 `RootTabView`** —— `SidebarOverlay(isOpen:onSleep:onPodcast:)` 传 `{ router.pendingPodcast = true }`
- [ ] **Step 3: 改 `DiscoverView`** —— 照 `showSleep` 的写法加 `@State showPodcast` + `.navigationDestination(isPresented: $showPodcast) { PodcastHomeView() }` + `onChange(of: router.pendingPodcast)` 消费
- [ ] **Step 4: 编译 + 静态检查**

Run: `python3 tools/ios/check_pbxproj.py && python3 tools/ios/check_ui_hygiene.py`
Expected: 退出码 0

- [ ] **Step 5: 真机验收**：侧边栏出现两行；点「播客模式」push 出空白页，底部五格栏还在，左上角能返回
- [ ] **Step 6: 提交**

## Task 8: 首页四模块

**Files:**
- Create: `Views/PodcastComponents.swift`（`PodcastShowCard`、`PodcastRow`、`PodcastEmptyState`、`PodcastSkeleton`）
- Modify: `Views/PodcastHomeView.swift`
- Modify: `Models/SettingsStore.swift`（`podcastCountry`，默认 `"cn"`）

**Interfaces:**
- Consumes: Task 6 的 `charts`、Task 5 的两个 store
- Produces: `PodcastShowCard(show:)`、`PodcastSkeleton(rows:)`

- [ ] **Step 1: 写组件** —— 卡片用 `paperElevated` + `Radius.card`，封面 `Radius.artworkSmall`
- [ ] **Step 2: 首页拼五块** —— ① 导航栏标题 + 地区菜单 + 搜索按钮 ② 我的收藏（`if !favorites.items.isEmpty`）③ 热门节目（`charts`，2 列网格，加载中显示 `PodcastSkeleton`）④ 分类网格（本地常量 8 个，点击 → push 搜索页并自动搜，spec §24.4）⑤ 页脚文案
  **不放「继续收听」横滑区**（spec §24.3：由悬浮条承担）
- [ ] **Step 3: 榜单失败降级** —— `PodcastCachePolicy.choose` 返回 `degraded` 时在榜单标题旁加 `.footnote` 小字「榜单暂时没更新」
- [ ] **Step 4: 编译 + 静态检查**
- [ ] **Step 5: 真机验收**：断网进页面 → 有缓存显示旧榜单 + 小字；无缓存显示「榜单暂时拉不到，下拉重试」；下拉刷新重建请求
- [ ] **Step 6: 提交**

## Task 9: 节目详情 + 单集列表（**两源合并，一条都不许少**）

**Files:**
- Create: `ios/JZMusicHelper/Views/PodcastShowDetailView.swift`
- Modify: `ios/JZMusicHelper/Models/Podcast.swift`（加合并器 + `isPlayable`）
- Test: `ios/SelfTest/main.swift`（新增 `podcastMergeAssertions()`）

**Interfaces:**
- Produces:
  ```swift
  extension PodcastEpisode { var isPlayable: Bool { !audioURL.isEmpty } }
  enum PodcastEpisodeMerger {
      /// 按 guid 合并两源：
      /// 两边都有 → 用 iTunes 的元数据（归一化）与 its audioURL
      /// 只有 iTunes → 保留
      /// 只有 RSS  → 保留；无 enclosure 时 audioURL 为空、isPlayable=false
      /// 返回：按 publishedAt 倒序，条数 = 两源并集
      static func merge(itunes: [PodcastEpisode], rss: [PodcastEpisode]) -> [PodcastEpisode]
  }
  ```

- [ ] **Step 1: 写失败测试**

```swift
func podcastMergeAssertions() {
    print("\n[17] 单集两源合并")
    func ep(_ id: String, _ audio: String, _ dur: Int?, _ day: Int) -> PodcastEpisode {
        PodcastEpisode(id: id, showID: "s", title: id, audioURL: audio,
                       publishedAt: Date(timeIntervalSince1970: Double(day) * 86400),
                       durationSeconds: dur, descriptionText: nil, imageURL: nil, explicit: false)
    }
    let itunes = [ep("s:g1", "https://a/1.mp3", 100, 3), ep("s:g2", "https://a/2.mp3", 200, 2)]
    let rss    = [ep("s:g1", "https://a/1.mp3", 999, 3),     // 重叠：时长应取 iTunes 的 100
                  ep("s:g3", "https://a/3.mp3", 300, 1),
                  ep("s:g4", "", nil, 0)]                    // RSS 独有且无音频
    let merged = PodcastEpisodeMerger.merge(itunes: itunes, rss: rss)
    check("并集不减（4 条）", merged.count == 4)
    check("重叠取 iTunes 时长", merged.first { $0.id == "s:g1" }?.durationSeconds == 100)
    check("RSS 独有的保留", merged.contains { $0.id == "s:g3" })
    check("无音频的保留且不可播", merged.first { $0.id == "s:g4" }?.isPlayable == false)
    check("倒序", merged.map(\.id) == ["s:g1", "s:g2", "s:g3", "s:g4"])
}
```

- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现 `PodcastEpisodeMerger.merge`**（以 `id` 为 key 建字典，iTunes 先写入、RSS 只补不覆盖；排序用 `publishedAt` 降序，nil 排最后）
- [ ] **Step 4: 跑测试确认通过**
- [ ] **Step 5: 详情头** —— 封面 + 名称 + 作者·分类 + 集数 + 主按钮 + 收藏按钮（实心朱砂 = 已收藏，**全屏唯一一处**）
  主按钮文案：上次听的就是本节目 → 「继续第 N 集」；否则 → 「播放最新」
  **不放「继续播放」按钮**（老板口径：继续播放入口是悬浮条，不是按钮，见 spec §24.3）
- [ ] **Step 6: 单集列表** —— 倒序；每行标题/时长/日期；有进度加 2pt 细进度条（`vermilion`）；
  **无音频的行**：整行 `.secondary` + 右侧小字「无音频」，点击 toast「这一集原始 feed 没给音频地址，可以在 Apple Podcasts 里听」
  顶部加一个「跳到最早 / 跳到未听」快捷跳转（定位索引，不做筛选）
- [ ] **Step 7: 加载策略** —— `lookup(entity:podcastEpisode, limit:200)` **与** `fetchFeed(limit: isExpensiveNetwork ? 30 : 0)` **都发**，`merge` 后显示；
  底部「加载更多」每次 +20 本地切片；移动网被截断时提示 + 「加载全部」（`force: true`）
- [ ] **Step 8: 真机验收** —— 439 集节目：Wi-Fi 下能点到最早；条目数与"lookup ∪ RSS"一致（**比只看 RSS 只多不少**）；无音频的集**看得见**且标出来
- [ ] **Step 9: pbxproj + CI + 提交**

## Task 10: 播放器 + 播放页 + 锁屏 + 中断

**Files:**
- Create: `Services/PodcastPlayer.swift`、`Views/PodcastPlayerView.swift`、`Views/PodcastMiniBar.swift`
- Modify: `Services/NowPlayingCenter.swift`（`resolveCommandOwner` 广播客）
- Modify: `Views/MiniPlayerBar.swift`（播客持有会话时让位）

**Interfaces:**
- Consumes: `AudioCoordinator.request(.podcast)`、`PodcastProgressStore`
- Produces:
  ```swift
  /// 跨 App 重启的"上次播放"快照（spec §24.3）
  struct PodcastLastSession: Codable {
      let episode: PodcastEpisode
      let show: PodcastShow
      let positionSeconds: Double
      let savedAt: Date
  }

  @Observable final class PodcastPlayer {
      static let shared: PodcastPlayer
      private(set) var current: PodcastEpisode?
      private(set) var show: PodcastShow?
      private(set) var isPlaying: Bool
      private(set) var position: Double
      private(set) var duration: Double
      private(set) var lastSession: PodcastLastSession?   // 有它就显示悬浮条
      var rate: Double
      var isSheetPresented: Bool
      func play(episode:show:queue:)
      func togglePlayPause()
      func skip(_ seconds: Double)      // -15 / +30
      func next(); func previous()
      func seek(to: Double)
      /// 播客模块首次出现时调：读 lastSession，不自动开播
      func restoreLastSession()
      /// 把 current 落成 lastSession（切集/暂停/退出/每 10s）
      func persistLastSession()
  }
  enum PodcastInterruption {
      static func shouldResume(after option: AVAudioSession.InterruptionType, shouldResume: Bool) -> Bool
      static func shouldPause(for routeChange: AVAudioSession.RouteChangeReason) -> Bool
  }
  ```

- [ ] **Step 1: 写失败测试**

```swift
func podcastPlayerAssertions() {
    print("\n[16] 播客播放器规则")
    check("中断结束且应恢复→恢复", PodcastInterruption.shouldResume(after: .ended, shouldResume: true))
    check("中断结束但不该恢复→不恢复", !PodcastInterruption.shouldResume(after: .ended, shouldResume: false))
    check("拔耳机→暂停", PodcastInterruption.shouldPause(for: .oldDeviceUnavailable))
    check("插入耳机→不暂停", !PodcastInterruption.shouldPause(for: .newDeviceAvailable))
}
```

- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现 `PodcastPlayer`** —— `AVPlayer`；`play` 前 `await AudioCoordinator.request(.podcast)`；`rate` 直接设 `player.rate`；KVO 时间观察者每 0.5s 更新 `position`；进度写盘每 10s + 暂停/切集/退出
- [ ] **Step 4: 播放页** —— sheet 挂在播客模块根容器、`.sheet(item:)` 绑 `current`：大封面 / 标题 / 进度条 / `⏮15 ⏯ ⏭30` / 倍速菜单 / 上集下集 / 简介 / 「在 Apple Podcasts 中查看」
- [ ] **Step 5: 悬浮条（跨重启常驻）** —— `PodcastMiniBar`：高 56，左侧小封面 + 单集标题 + 一行进度，右侧播/停。
  显示条件：**`lastSession != nil`**（不是 `isPlaying`）—— 只要播过就一直在。
  `PodcastHomeView.onAppear` 调一次 `restoreLastSession()`；`MiniPlayerBar` 在播客持有会话时高度归零。
  `persistLastSession()` 在：切集、暂停、退出播客页、每 10 秒，各调一次。
  **删掉首页的「继续收听」横滑区**（spec §24.3：悬浮条已承担这个职责，两个入口重复）
- [ ] **Step 6: 锁屏** —— `NowPlayingCenter` 新增播客分支，`resolveCommandOwner() == .podcast` 时才写播客卡片；音乐 `update()` 在 `owner == .podcast` 时早退
- [ ] **Step 7: 编译 + 真机 checklist**

| 场景 | 期望 |
|---|---|
| 播客播放中按锁屏播放/暂停 | 控制的是播客 |
| 播客播放中拔耳机 | 立即暂停，不继续外放 |
| 播客播放中来电 | 暂停；挂断后按系统 allow 恢复 |
| 播客播放中开音乐 | 播客停（老板口径） |
| 播客播放中进助眠 | 播客停、助眠响 |
| 播客播完一集 | 自动下一集；最后一集停 |

- [ ] **Step 8: 提交**

## Task 11: 搜索页（三段筛选 + 本地分批）

**Files:**
- Create: `Views/PodcastSearchView.swift`
- Modify: `Views/PodcastHomeView.swift`（搜索入口 + 分类点击）

**Interfaces:**
- Consumes: `PodcastClient.searchShows/searchEpisodes`、`PodcastPlayer.play`
- Produces: `PodcastSearchView(initialCountry: String)`

- [ ] **Step 1: 三段筛选** —— `Picker`（`segmented`）值：`.all / .shows / .episodes`，默认 `.all`
- [ ] **Step 2: 搜索** —— 输入 debounce 300ms；`.shows` → `searchShows`；`.episodes` → `searchEpisodes`；`.all` → 两个都发，分两段渲染（节目段在前）
- [ ] **Step 3: 本地分批** —— 每段独立 `LocalPager`（20/次），「加载更多」纯本地；到底 → 按钮变灰「没有更多了」
- [ ] **Step 4: 点击行为** —— 节目 → push 详情；单集 → **直接 `PodcastPlayer.play`**（播放页显示节目名 + 「进节目详情」，点击用 `collectionId` 补 `lookup` 拿 `feedURL`）
- [ ] **Step 5: 地区** —— 默认取 `initialCountry`（首页的地区），本页切换只影响本页；按钮用 `.footnote` + `.secondary`
- [ ] **Step 6: 编译 + 真机验收** —— 搜「科技」：全部段显示节目+单集；切「单集」只有单集且点了直接播；点 20 次「加载更多」到底按钮变灰
- [ ] **Step 7: 提交**

## Task 12: 收藏/进度闭环 + 来源标注

**Files:**
- Modify: `Views/PodcastHomeView.swift`（收藏区点击、继续收听点击）
- Modify: `Views/PodcastShowDetailView.swift`（收藏按钮接 store）

**Interfaces:**
- Consumes: 全部

- [ ] **Step 1: 收藏区的卡片** → push 详情；长按 → `confirmationDialog` 取消收藏
- [ ] **Step 2: 悬浮条点击** → 用 `lastSession` 恢复播放（同一集、同一位置）；`PodcastProgress.episodeTitle/artworkURL` 快照保证冷启动不用重拉 feed
- [ ] **Step 3: 三处来源标注** —— 首页页脚、详情页、播放页；文案照 spec §14.1 原样
- [ ] **Step 4: 真机全流程走一遍**

```
侧边栏 → 播客 → 榜单点一个 → 详情 → 收藏 → 播第 3 集 → 拖到 2 分钟 → 退出
→ 回首页 → 我的收藏有它 → 继续收听显示「第 3 集 2:00」 → 点开 → 从 2:00 继续
→ 锁屏按暂停 → 声音停
```

- [ ] **Step 5: 跑全部断言 + 静态检查**

Run: `./build/jz-selftest && python3 tools/ios/check_pbxproj.py && python3 tools/ios/check_ui_hygiene.py`
Expected: 全绿 + 退出码 0

- [ ] **Step 6: 提交**

```bash
git add -A && git commit -m "feat(podcast): close favorite/progress loop and add source attribution"
```

---

## Self-Review

**1. Spec coverage**

| spec 章节 | 落在哪个 task |
|---|---|
| §5.1 播放器独立 | Task 1/10 |
| §5.2 新建模型 | Task 3 |
| §5.3 lookup 优先 + RSS 兜底 | Task 9（先 lookup 200，翻过再 RSS） |
| §6 六模块 | Task 8 |
| §7.1~7.4 四页 | Task 8/9/10/11 |
| §8 数据模型 | Task 3 |
| §9 网络/缓存/节流 | Task 6 |
| §9.5 RSS 防御 | Task 4 |
| §10 播放器 + 三件事 | Task 10 |
| §11 进度 | Task 5 + 9 + 10 |
| §12 收藏 | Task 5 + 12 |
| §13 UI 主题 | Task 8（组件）+ 全局约束 |
| §14 合规/直链 | Task 9（不持久化 CDN）+ 12（标注） |
| §15 空态 | Task 8/9/11 |
| §20.1 AudioCoordinator | Task 1/2 |
| §20.3 遗漏场景 | Task 10（中断/耳机/车机）+ 6（移动网）+ 9（跳到最早） |
| §21 老板拍板 | Task 10（后台响）+ 11（三段筛选）+ 6（30 集）+ 8/11（地区） |
| §22 单集补 feedURL | Task 11 Step 4 |

**缺口**：§20.3 里「跳到最早/跳到未听」只在文件清单提过，**Task 9 没写**。补进 Task 9 Step 2：单集列表顶部加一个「最早 / 未听」快捷跳转（定位到对应索引，不做筛选）。

**2. Step scan**：所有 step 都是"写测试/跑失败/实现/跑通过/提交流程"或"编译/真机/提交"；无"TBD"、无"处理边界情况"这类空话。

**3. Type consistency**：`podcastProgressKey`（Task 3）在 Task 4 被调用；`PodcastProgressStore.upsert` 在 Task 9/10 被调用；`AudioCoordinator.Owner`（Task 1）在 Task 10 的 `resolveCommandOwner` 复用 —— 名字一致。

**4. Review Focus**：5 条都已钉到 task（列在文档开头）。

**5. Proportion**：计划约 480 行，spec 约 35 KB；无整段实现代码，只有签名 + 测试断言。

---

## Execution Handoff

计划已保存到 `docs/superpowers/plans/2026-12-03-podcast-mode.md`。
