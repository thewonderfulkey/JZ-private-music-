# KB-0061 · 分享卡片 T114 重设计：仿 App 内「最新单曲/我的歌单」卡语言 + 内置 OFL 字体子集（霞鹜文楷）+ 黑胶装饰

- **类型**：rule
- **领域**：分享 / 卡片设计 / 字体与资源 / 设计令牌
- **关键词**：分享卡片, T114, 卡片太丑, 最新单曲, 我的歌单, 黑胶唱片, 霞鹜文楷, LXGW WenKai, 字体, OFL, 字体子集, fontTools, UIAppFonts, Songti SC, Kaiti SC, 可下载字体, ShareCardView, ShareCardTests, 深色模糊底, 白字居中
- **状态**：active
- **首次发现**：2027-01-01（T114，老板三次反馈选型）
- **关联**：`ios-v3/Packages/JZMusicUI/Sources/JZUI/ShareCardView.swift`、`DesignTokens.swift`、`ios-v3/App/Resources/Fonts/LXGWWenKai-Medium.ttf|OFL.txt`、`ios-v3/App/Resources/Info.plist`（UIAppFonts）、`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj`、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverCards.swift`（DiscoverHomeNewReleaseCard）、`Library/MyPlaylists/PlaylistImportCard.swift`、`evidence/v3-M8-25/t114-samples/`（round2、round3）

## 现象（用户可观察）

- 老板 2026-12-31 23:0x：分享功能跑通后「卡片需要重新设计，太丑了」。
- 2027-01-01 22:05：「可以做成我们音乐软件中最新单曲和我的歌单那种的封面，可以模仿」。
- 22:54：选 D 方向（上封面 + 下深色模糊信息条）并要求：**封面太大、歌曲信息字太小且没有居中、字体平平无奇（要更有性格符合主题）、封面缩小后空白要用装饰填**；23:1x 选 **D2a 黑胶**（封面缩小居中 + 黑胶唱片从右侧滑出 + 信息放大居中 + 霞鹜文楷）。

## 取证（怎么确认为真）

- 三轮样张与老板原话：`evidence/v3-M8-25/t114-samples/`（第一版 A/B/C 纸色；`round2/` D/E/F 仿 App 卡；`round3/` D2a/D2b/D2c 与 `T114-D2样张对比.png`）。
- App 内参照样式（代码）：`DiscoverHomeNewReleaseCard`（最新单曲：左 100 封面 + 右面板模糊封面底 + Color.black 0.56 + 白字 + 「新单曲」胶囊 + play）；`PlaylistImportCard`（我的歌单：左 100 封面 + 右面板模糊封面底 + 黑 0.42 + 平台胶囊 + 白字 + chevron）。
- 字体可用性：W3C clreq「Recommended System Font Mappings」2026-09-03 记录 iOS/iPadOS 的中文字体（含 Songti SC / Kaiti SC）在 Apple 公开清单里是 **downloadable** 而非 system font；Apple 论坛亦确认 Widget 环境 CJK 无 `.serif` fallback。→ 不能靠 `Font.custom("Songti SC")`/`.serif` 保证一致的主题字体。
- 落地实现：`ShareCardView.swift`（360×480pt；3x → 1080×1440）；字体 PostScript 名 `LXGWWenKai-Medium`；子集 9977 字 4.85MB（原 25.8MB）；`g06/g12/pbxproj` 闸通过（见 commit/CI）。

## 根因（为什么）

- 原 T106 卡片：纸色 + 大封面（264pt 左上）+ 三行小字左对齐 + 系统 sans → 视觉层级失衡、留白像未用、字体无个性。
- 老板要的「最新单曲/我的歌单那种」是 App 卡片语言：**封面方图 + 模糊封面底 + 深色压暗 + 白字 + 小胶囊 + 右下图标**；分享卡片要把它竖版化：封面缩小居中（200pt），空白用黑胶唱片（右侧滑出）+ 暗角 + 细颗粒填，信息居中放大。
- 中文主题字体不能依赖系统：iOS 中文宋/楷多为可下载字体；要稳定渲染必须**内置 OFL 字库**并做子集控体积。

## 有效解法（现在怎么做）

1. **字体**：下载 LXGW WenKai Medium（`lxgw/LxgwWenKai` v1.530，SIL OFL 1.1），`python -m fontTools.subset --text-file=<GB2312+Big5 一级+ASCII/标点> --layout-features= --no-hinting` → 4.85MB。字符集生成：ASCII + Latin-1 + 2000–206F + 3000–303F + FF00–FFEF + GB2312 全部（6763）+ Big5 一级（A440–C67E，5401）→ 9977 字。PostScript 名 `LXGWWenKai-Medium`。
2. **入包三处 + 许可**：`ios-v3/App/Resources/Fonts/LXGWWenKai-Medium.ttf` + `OFL.txt`；`Info.plist` 加 `UIAppFonts = [LXGWWenKai-Medium.ttf]`；`project.pbxproj` 四处登记（PBXFileReference / PBXBuildFile / Resources 组下 `Fonts` 子组 / App target Resources build phase）。字体缺失时 SwiftUI 自动兜底（PingFang），不会崩。
3. **令牌**（DesignTokens.swift，G12 白名单）：`Typography.shareCardTitle/Artist/Album/Source/Mark/VinylLabel`（Font.custom("LXGWWenKai-Medium", size: 29.3/14/10/8/9.7/8.7)）、`shareCardBadge`（8.3 semibold 系统字）、`shareCardNoteSymbol`（44 light）；`Palette.shareCardBackdrop`（固定深墨 RGB 0.078/0.071/0.059）。
4. **布局**（ShareCardView，逻辑 360×480，全部 ÷3 自 1080 样张）：背景=封面 scaledToFill×1.25 + blur 26 + black 0.60 + 径向暗角（clear→0.34→0.62）；黑胶 `vinyl`（256.7pt @ (174.7,4)：径向 grad + 10 圈 0.055 白环 + 朱砂标签 71.3pt「JZ」-10° + 5pt 孔）；封面 200pt @ (70,39.3)（圆角 7.3、白 .16 描边、黑影）；信息块宽 300 居中区域 y 249.3..439.3（徽标胶囊 → 歌名 `.lineLimit(2).minimumScaleFactor(0.75)` → 歌手 → 专辑 → 朱砂胶囊 21.3×1.33）；底部居中「来自… · JZ 音乐」（accent 圆点 1.67pt）。
5. **保持**：`ShareCardImageRenderer` 与 `SharePolicies` 不变（360×480/scale 3/1080×1440）；`ShareCardContent` 与 `share.card.title/artist/album/source/mark/cover` 无障碍标识保留；无链接/二维码/签名；无封面走深墨底 + 占位封面。

## 防再犯（闸 / 结构约束）

- G12：卡片视图不得写 `.font(.system(size:))` / 颜色字面量；新字号/色只进 DesignTokens。
- G06：ShareCardView + 指标 ≤400 行；pbxproj 闸校验字体文件已登记（151/153+ 对象仍通过）。
- 字体体积：新增/替换内置字体必须子集化并在 KB/CHANGELOG 记字节（本字体 4.85MB，IPA +~4.9MB 压缩前）。
- 样式口径：T114 取代「纸色」旧版面；需求文档 §T106 发卡片已同步；样张保留在 evidence/v3-M8-25/t114-samples/round3。
- 真机回归：分享面板卡片预览 & 发出的卡片 PNG 必须是新样式（黑胶 + 白字居中 + 霞鹜文楷），缺封面不崩、不空白；无链接/二维码。

## 检索提示（下次遇到什么先看这张）

- 「分享卡片太丑 / 仿最新单曲 我的歌单 / 黑胶装饰 / 霞鹜文楷 / LXGW WenKai / 内置字体 / 字体子集 / fontTools subset / UIAppFonts / Songti SC 不预装 / Kaiti SC 下载型字体」→ 先看这张。
- 相关：KB-0058（分享一键自动/临时路径）、KB-0057（UI 慢 runner 时序）、KB-0008（一套引擎）。
