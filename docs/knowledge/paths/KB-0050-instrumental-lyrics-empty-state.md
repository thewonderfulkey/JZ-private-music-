# KB-0050 · 纯音乐歌词页显示「没找到 + 重试」：缺“本来就没有歌词”的空态（T94）

- **类型**：口径变更 / 体验修复
- **领域**：歌词 / 纯音乐判定 / 播放页
- **关键词**：纯音乐, 伴奏, instrumental, 歌词空态, 暂无歌词, 重试, 双击封面, LyricsEmptyReason, GenreStore, 纯音乐标签
- **状态**：active
- **首次发现**：2026-12-30（用户真机反馈）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/LyricsPolicy.swift`、`Sources/JZCore/Lyrics.swift`、`Sources/JZCore/FailureCopy.swift`、`Sources/JZCore/GenreVocabulary.swift`、`Sources/JZDomain/Lyrics/LyricsEngine.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Player/LyricsPane.swift`；任务 T94

## 现象（用户可观察）

- 播放纯音乐时双击封面进入歌词页，页面显示「暂无歌词（词源没有收录）」并给出「重试」按钮；用户以为加载失败，反复重试也不会出词。用户要求直接显示「该歌曲为纯音乐」。

## 取证（怎么确认为真）

- 用户 2026-12-30 反馈：纯音乐本来没有歌词，接口找不到就显示没找到让重试。
- 代码事实：`LyricsEmptyReason` 只有 `noCandidate/tooFewLines/rejectedByIdentity/rejectedByQuality/rejectedByDuration`；`LyricsEngine.classify` 在全部词源返回空时固定 `.empty(.noCandidate)`；`LyricsPane` 对所有 `.empty` 都渲染重试按钮。纯音乐信号已存在于别处：`IdentityEngine` 版本词（纯音乐/伴奏/instrumental/inst. 等）与 `GenreVocabulary` 的「纯音乐」词（QQ language=9、酷狗 `trans_param.language=纯音乐` 经 `GenrePlatformTags` 归一化后写入 `GenreStore`）。

## 根因（为什么）

- 歌词空态只有“词源为什么没给词”，没有“这首歌本来就没有词”这一语义；纯音乐声明没有进入歌词决策。
- 重试按钮对所有空态统一露出，把“正常无词”误报成“可重试的失败”。

## 有效解法（现在怎么做）

- 唯一判定 `LyricsPolicy.isInstrumental(title:album:genreTags:)`：只认显式声明，不按“找不到词”猜。标题/专辑明确版本词（纯音乐、伴奏、消音、八音盒、钢琴版/钢琴曲、吉他版、古筝版、演奏版、轻音乐、instrumental、karaoke、off vocal、ktv、inst. 等；不收裸「钢琴/吉他」，避免误伤《吉他手》）或曲风标签「纯音乐」（`GenreVocabulary.declaresInstrumental`，接受 instrumental 等别名）。
- 新增 `LyricsEmptyReason.instrumental`，`FailureCopy.lyricsEmpty` 返回「该歌曲为纯音乐，没有歌词」。
- `LyricsEngine.finalOutcome`：未拿到可信词时（含源不可用），若曲目标题/专辑声明纯音乐则改判 `.empty(.instrumental)`；有可信词仍以词为准。
- `LyricsPane`：meta 行显示「纯音乐」；结合 `GenreModel.tags`（后台补到的 QQ/酷狗 language=纯音乐 可异步到达）实时判定，显示纯音乐文案并隐藏 `player.lyrics.retry`；普通歌无词保持原原因与重试。`PlayerScreen` 把 `genre` 传入 `LyricsPane`。

## 追加：平台把「纯音乐，请欣赏」+ 制作名单当歌词返回（2026-12-31 真机发现）

- 真机 r40 验证：QQ 对《溺火（纯音乐）》返回 6 行歌词（编曲/钢琴/混音/封面设计/纯音乐，请欣赏），行数够 3 行、过了质量闸，于是显示成“歌词”，纯音乐空态没有触发。
- 补丁（同口径）：`LyricsPolicy.isInstrumentalNotice(_ document:)` 只对短文档（≤ `LyricsPolicies.instrumentalNoticeMaxLines` = 12 行）识别声明：整行是「纯音乐 / 纯音乐版 / instrumental / 无歌词 / 没有填词」，或包含完整声明短语（「纯音乐，请欣赏」「此歌曲为没有填词的纯音乐」「此歌曲为纯音乐」等）；不按单个词包含判断，短歌词里出现「像纯音乐一样安静」不误判（单测覆盖）。`LyricsEngine` 在缓存命中与 `finalOutcome` 里都把这种文档改判 `.empty(.instrumental)`。
- 单测：`LyricsPolicyTests.testInstrumentalNoticeDocumentIsNotTreatedAsLyrics`、`LyricsEngineTests.testInstrumentalNoticeLyricsBecomesInstrumentalEmpty`。

## 追加：纯音乐空态去掉留言框图标，只保留文案（T97，2026-12-31）

- 用户 2026-12-31：「当出现纯音乐的时候，双击封面后显示的那一行文字上面的那个留言框框图标去掉，只保留文字『该歌曲为纯音乐，没有歌词』即可」。
- 口径：纯音乐空态是正常状态，不是“取词失败”，因此不显示重试、也不显示失败类占位图标（`quote.bubble`），只留一行文案；普通无词/失败仍保留图标、原因与重试。
- 落码：`LyricsPane.placeholder` 加 `showsIcon`（默认 `true`，普通无词/失败不变）；纯音乐分支统一走 `instrumentalPlaceholder()`（`showsRetry: false, showsIcon: false`）。
- 闸：G36 锚点（`instrumentalPlaceholder`、`showsRetry: false, showsIcon: false`、图标在 `if showsIcon {` 内）+ 红例（纯音乐空态又显示图标 / 图标不受 showsIcon 控制）。

## 防再犯（闸 / 结构约束）

- 单测：`LyricsPolicyTests.testInstrumentalDeclarationFromTitleAlbumAndGenre`（正反例）、`testInstrumentalEmptyCopy`；`LyricsEngineTests.testInstrumentalTrackWithNoCandidatesReportsInstrumental`、`testInstrumentalTrackOverridesUnavailableSources`、`testNormalTrackWithNoCandidatesKeepsNoCandidate`。
- 口径：纯音乐只按显式声明判定；不得用“词源没给词”反推纯音乐，也不得对普通无词歌曲隐藏真实原因。
- 闸 G36（T97）：纯音乐空态只保留文字（无图标、无重试）。

## 检索提示（下次遇到什么先看这张）

- 「纯音乐歌词/伴奏没歌词/双击封面暂无歌词让重试/Instrumental/LyricsEmptyReason」→ 先看这张。
- 相关：KB-0039（坏词质量闸）、KB-0046（播放模式）。
