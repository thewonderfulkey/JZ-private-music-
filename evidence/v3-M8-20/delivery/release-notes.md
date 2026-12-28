<p align="center">
  <img src="https://raw.githubusercontent.com/thewonderfulkey/JZ-private-music-/main/docs/images/v3/banner-light.png" alt="JZ 音乐助手 · iOS v3 重构版" width="100%">
</p>

## JZ 音乐助手 · iOS v3 重构版

**v2.5.20（build 23）** · 2026-12-28 · 产品提交 `6f58b89c`

> 四家曲库，一个搜索框；一套引擎，一条真值链。

这是一次按「需求 → 架构 → 切片实现 → 判据 → 真机证据」完成的 iOS 重写。不是给旧版换皮，而是把反复复发的病从结构上变成写不出来的代码：**每个能力只有一个入口，每个事实只有一个源。**

<p align="center">
  <img src="https://raw.githubusercontent.com/thewonderfulkey/JZ-private-music-/main/docs/images/v3/architecture.png" alt="JZ 音乐助手 v3 架构全景" width="100%">
</p>

### 本版安装包

| 项 | 值 |
|---|---|
| 文件 | `JZ-Music-v2.5.20-6f58b89-r36-ios-unsigned.ipa`（本 Release 唯一资产） |
| 大小 | 6,960,575 B |
| SHA-256 | `7daea03b8fb540a72599ecbf23e9018e3884fe3298ee13295fb47c110cf245df` |
| 平台 | iPhone · iOS 17+（未签名，需自签） |
| 构建 | fast-ipa #36 · verify-fast #68 · 包内核验 16/16 |
| 验证 | 1,823 条 Core/Domain 断言 · 39 条适配器测试 · 33 道闸 + 33 场考试 · UI targeted #64 + #67（DownloadsUITests 15/15，2 条测试-only 适配后重跑通过）· UI targeted #63（FavoritesUITests 4/0）· 真机 r36 安装与搜索对齐验证 |

**安装**：下载 IPA，使用 Sideloadly / AltStore / 其他自签工具用你自己的 Apple ID 签名后安装。普通 Apple ID 7 天有效，付费开发者账号 1 年；到期重签。详见 [QUICKSTART](https://github.com/thewonderfulkey/JZ-private-music-/blob/main/docs/QUICKSTART.md)。

### 2.5.20 这版改了什么

- **下载页搜索对齐收藏页（T60）**：点搜索框弹键盘时不再卸载/隐藏大标题、头图卡片（含图标）与播放全部/随机/定位按钮行；无论头部在展开、收缩中间态还是紧凑摘要条，点搜索都保持头部、直接输入搜索。删除旧的 `if !focus.wrappedValue` 条件渲染（它会让图标消失并让布局高度突变造成卡顿）；与收藏页同一套体验。G36 R15/T60 锚点 + 2 条红例 + `DownloadsUITests` 新用例锁定。
- **列表头部滚动收缩共享化（T54）**：把下载 Tab 的 240pt + ease-out 头部收缩机制提炼为一套共享状态 / 观察器 / 文字块，移植到酷我热歌、网易热歌、B 站榜、最新单曲、酷我/网易歌单详情、歌手页、已导入歌单详情与收藏页；每帧只重算头部，tabs / 期数 / 操作 / 搜索框保持固定。
- **收藏页紧凑态页面标识（R5 修复）**：滚到紧凑摘要条后 `screen.favorites` 仍唯一存在（展开/紧凑两态切换标识，与下载页/榜单同款），空库/无匹配态不回归。
- **导入卡顿真机取证（T55）**：确认卡在系统 `asCopy:true` 整批复制；另开 diag 分支验证 `asCopy:false` 对外部文件 46 秒仍无回调 → 按老板口径停下，选保持现状 B，不改导入入口 / 选择器。
- **回归**：verify-fast #68（gates 66/66、Core 1,823/0、适配器 39/0）；ui-targeted #64（13/15 通过）+ #67（2 条测试-only 适配后 2/0，合计 DownloadsUITests 15/15；#64 的 2 failures 为键盘遮挡下等结果行与模拟器 AX 超时，cab98faf 只改这 2 条用例，产品未改）、#63 FavoritesUITests 4/0、#62 Discover 指定 2 方法 2/0；真机 r36 展开/中间/紧凑三态点搜索、输入过滤、回顶恢复与收藏页对照证据见 `evidence/v3-M8-20/`。

### 架构亮点

- **3 个 SwiftPM 包 / 7 个库 target / 17 个功能模块 / 15 个唯一引擎**；依赖只能向下，视图层看不到网络与播放器实现。
- **六个「写不出来」**：队列只能由 `QueueFactory` 造；网络只收 `Deadline`（没有 `timeout:` 参数）；`DisplayedTrack` 与 `ResolvedAudio` 分离；播放 / 下载 / 迁移三个纯 reducer；版本化 JSON + 原子写 + 旧文件只读迁移；核心逻辑不碰设备、可在 Linux / macOS 直接跑。
- **质量不是口号**：33 道静态闸每道都带红/绿考试；测试执行数有基线；变异演练证明测试能红；交付前双裁判。

完整架构、模块地图、真实故障复盘与质量口径见 [README](https://github.com/thewonderfulkey/JZ-private-music-/#readme)。

### 已知限制

- iPad 自适应仍是 M8 片 2 路线项，当前主要按 iPhone 竖屏使用。
- iOS 17 上列表头部收缩保持展开（依赖 iOS 18+ `onScrollGeometryChange`），不崩溃。
- 大量文件导入等待系统选择器复制；已在 App 内提供等待态、取消提示与连续进度，但复制耗时由系统决定。
- 第三方音源可用性不由客户端决定；缺失/限流时宁可提示无源，也不播放占位音频或错版本。
- Android / Windows 旧端保留为历史存档，**不在本次 Release 中，也不随本轮更新**。

---

*个人学习与技术研究项目；不存储、不传播音频文件，音乐 / 歌词 / 封面版权归各平台与权利人所有；请支持正版。*
