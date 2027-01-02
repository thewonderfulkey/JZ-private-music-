# KB-0063 · 歌手身份两类问题：跨语言别名同录音要同一首；共享企划/不同版本要不同录音

- **类型**：rule
- **领域**：身份判定 / 搜索去重 / 收藏 / 补源 / 取流与下载校验
- **关键词**：同名不同歌手, 同名不同版本, 歌手别名, 日语英文, 括号别名, 共享企划, IdentityEngine, singerMatches, sameRecording, classifyVersion, 现场专辑, LilaS, Avid, 跨平台补源, SearchRescue, 缓存身份, 收藏去重, T124
- **状态**：active
- **首次发现**：2027-01-02（T124，老板真机反馈）
- **更正**：2027-01-02 13:25（老板明确这是两类问题；上一版把两行 LilaS 的歌手别名当不同录音，已推翻）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/Identity.swift`、`IdentityBaseTitle.swift`、`JZDomain/Search/SearchEngine.swift`、`JZDomain/Library/LibraryModels.swift`、`LibraryStore.swift`、`JZFeatures/Library/FavoriteModel.swift`、`JZDomain/Stream/SearchRescue.swift`、`StreamEngine.swift`、KB-0008、KB-0051、KB-0028、KB-0064、T124

## 现象（用户可观察）

- 老板 2027-01-02 11:0x：搜索结果两首看起来几乎一样的歌并不是同一首（歌手不同、文件不同），但概率性出现播放、收藏后播放、下载都得到同一份音频；怀疑歌曲文件校验。
- 13:08 老板确认问题对象是收藏里两行 LilaS（QQ / 网易）。
- 13:25 老板补充：QQ 那行播的是动漫原声（音色偏细）；另一个版本是「LilaS」from SawanoHiroyuki Billboard Live 2023（声音更饱满，非动漫原生）；网易云搜索 Honoka 的是动漫原声、网易云是准的；并强调这是例子而不是单点：**歌手类似但不是一首歌（只是相同封面/同名）** 与 **同一歌手换名（日语/英文）但确实是同一首歌** 是两类非常相似但完全相反的问题。

## 取证

- 老板原话：2027-01-02 13:25 本会话消息；13:08 选项确认（两行 LilaS，QQ / 网易）。
- 真实平台只读元数据（2027-01-02，本会话 2 次/平台以内；保存 `.tmp-m826/t124-real/qq-search.json`、`netease-search.json`、`*-live.json`）：
  - QQ 搜索 `LilaS SawanoHiroyuki`：`0002Jztl3eJKu0` = LilaS / SawanoHiroyuki[nZk] / たかはしほのか / 专辑《LilaS》/ 245s；另有 LilaS (Instrumental) 246s、LilaS 澤野弘之/SennaRin《PIANOUTA》256s。
  - 网易云搜索：`1924858507` = LilaS / SawanoHiroyuki[nZk] / Honoka Takahashi / 专辑《LilaS》/ 246.294s；`2009677590` = 同艺人《V》245.397s；`2009677604` = instrumental 246.294s。**QQ/网易两行原版是同一录音的两种歌手写法**；Live 2023 则是另一版本。
  - 公开来源：Sony 官方说明原曲由 SawanoHiroyuki[nZk]:Honoka Takahashi 演唱（https://www.sonymusic.co.jp/artist/sawanohiroyukinzk/info/539185）；官方 Billboard Live 2023 信息含 LilaS (COVER / Vo. mizuki)（https://www.sawanohiroyuki.com/information/page/82）；Shazam 收录 Live 版标注 Hiroyuki Sawano & SennaRin（https://www.shazam.com/song/1840837726/lilas）。Live 版的歌手/录音与 studio 原版不同，标题可能只写 LilaS，需要靠专辑/版本事实区分。
- 代码证据（修前）：`singerMatches` 曾只凭共享 token（如 SawanoHiroyuki[nZk]）就判同歌手；没有跨语言别名/括号别名；`classifyVersion` 只看标题，Live 专辑里的 LilaS 仍判 studio；`SearchDedupePolicy.key` 用原始歌手串分组；收藏只按 TrackID 去重；`SearchRescue`/播放缓存只做单向 verdict（live 源 → studio 候选会放行）；`bridgedByTitleAndAlbum` 同标题+同专辑可跨歌手桥接。
- 修后测试（WSL 全量）：2038 tests / 0 failures（含 IdentityEngineTests：别名同录音、Live 专辑不同录音、括号别名、专辑版本；SearchEngineTests：别名合并、Live 专辑分开；SearchRescueTests：别名补源接受、Live 双向拒绝；StreamEngineTests：别名缓存复用、Live 双向拒绝；LibraryFavoritesTests：别名收藏去重、Live 保留、旧数据读盘折叠）。见 `docs/dev/v3-M8-26-plan.md` 与证据包。

## 根因

- **把两个维度混在一起**：歌手是谁（跨语言别名/括号别名/企划名）与录音是哪一版（studio/现场/专辑）必须分别判断；旧代码既用过宽的「共享 token」，后来又用过严的「集合不相等就不同」，都没有把「别名归一」和「版本分开」拆开。
- **版本只看歌名**：歌名只写 LilaS、专辑明写 `SawanoHiroyuki Billboard Live 2023` 的真实现场版被判成 studio，studio 源和 live 候选因此能过 `versionAllows`；加上单向 verdict，live 源还会接受 studio 候选。
- **搜索/收藏各用一套键**：搜索用原始标题/原始歌手串 hash，收藏只按 TrackID；同歌手别名同录音不会被判同一首。
- **专辑桥接**：同标题+同专辑不同演唱者曾可判同一录音，直接制造「同封面/同专辑但不同人」串音。

## 有效解法（现在怎么做）

1. **歌手身份**（`IdentityEngine.singerMatches`）：
   - 每个歌手条目生成别名键：繁→简、去标点、拉丁转写（`StringTransform.toLatin` + 去声调）、最多 3 个姓名词的换序（たかはしほのか ↔ Honoka Takahashi）；圆括号里的别名若不含 feat/live/伴奏/翻唱等角色词也参与（瑞葵(mizuki)）；方括号是艺名本体不拆（SawanoHiroyuki[nZk] 只保留 SawanoHiroyuki）。
   - 比较的是「歌手条目集合覆盖」：一方所有歌手条目都能在另一方找到别名匹配 → 同歌手；共享一个企划 token 但双方各有不同演唱者 → 不同。保留单 token 罗马音包含（jaychou ↔ jay，最短 3 字符）与合法子集（合唱署名 vs 单人）。
2. **版本类**（`classifyVersion(title:album:)`）：歌名有明确版本词优先；否则看专辑（现场专辑 → live，伴奏专辑 → instrumental）。`RecordingRef` 与 `DisplayedTrack.versionClass` 一起改用歌名+专辑。
3. **同录音判定**：
   - `sameRecording` = 双向 verdict 都 same（对称）。用于缓存复用、跨平台补源、下载选档、本地去重；live↔studio 两个方向都拒绝。
   - 搜索/收藏去重用 `sameRecordingExactTitle`：歌名核心（去括号/标点、繁简）必须完全相等、版本类相同、歌手按别名匹配、时长在容差内；不做包含/相似歌名合并。
   - 移除 `bridgedByTitleAndAlbum`；两边都有歌手且不匹配 → different。
4. **受影响的各面统一走同一引擎**：
   - 搜索 `SearchMerge`：先按歌名核心分桶，再用 `SearchDedupePolicy.sameRecording`（委托 `IdentityEngine.sameRecordingExactTitle`）分组；别名重复进 alternates，Live 版保留两条。
   - 收藏：`LibraryRules.upsertFavorite`/`dedupedFavorites`/`removingFavorite` 按同一身份去重（先轻量标题串预筛，最终身份仍由引擎判）；`FavoriteModel.isFavorite(track)` 用索引桶查别名收藏态；`LibraryStore.toggleFavorite` 按身份取消。不同版本保留。
   - 补源 `SearchRescue`、缓存 `StreamEngine`：双向 verdict / `sameRecording`；`CoverMatch` 的版本兼容也改用歌名+专辑。
5. **测试与证据**：上面的正反测试组；T124 真机随 r73/最终包复验。

## 防再犯（闸 / 结构约束）

- 身份原语只此一套（G09 拦第二套函数/第二版本类）；搜索去重、收藏、补源、缓存、下载都不得自写标题/歌手相似判断。
- 一类问题（见 KB-0064）：必须同时有 **歌手别名同录音** 正例与 **相似歌手/同名不同版本/同封面不同版本** 反例；G38 身份两类问题契约锚点 + 红例守住搜索/收藏/补源/缓存使用 `sameRecording`/别名归一/专辑版本，不允许回归为原始歌手串 key 或单向 verdict。
- 版本类不得只看标题；任何新来源/新适配器构造 RecordingRef 时自动继承 album 版本类。
- 搜索/收藏去重必须严格歌名核心；补源/缓存可用完整 verdict 但必须对称。

## 无效/错误尝试

- **2027-01-02 早先的 T124 修法**：把 たかはしほのか 与 Honoka Takahashi 判成不同录音（当时误以为两行 LilaS 是两首不同版本）——错把歌手别名当版本差异，已被 13:25 老板纠正并推翻；同一歌手别名同录音必须判同一首。
- **只修 Avid/瑞葵示例**：不是 LilaS 的实际模式，且换歌手/平台即复发（KB-0064）。
- **把版本类只按标题判**：LilaS 现场专辑被当 studio；live 源单向 verdict 接受 studio 候选。
- **搜索用原始歌手串 hash、收藏只按 TrackID**：同歌手别名同录音漏合并。
- **同标题+同专辑桥梁**：同封面/同专辑不同演唱者被并成一条。

## 范围边界与后续（2027-01-02 17:5x 老板确认）

- 歌手「换名」规则能覆盖的是**写法不同**：假名↔罗马音（Foundation `.toLatin`）、括号别名（瑞葵(mizuki)）、姓名换序、role 词过滤、繁简/大小写/标点/空格归一。
- **覆盖不了完全不同的名字**：日文汉字名↔英文罗马音（米津玄師 ↔ Kenshi Yonezu——iOS 没有离线汉字读音表，`.toLatin` 对汉字给的是拼音不是日语读音）、中文译名 vs 原曲名、歌名与歌手名都换。这类保持两行、不互相替换（宁多一条，不串音）。
- 老板 2027-01-02 17:5x 选 **C**：本轮保守（保持两行、不串音），下轮做 T127——音频指纹 / 别名库「哪个简单用哪个」（老板补充：也试试别名库能否跑通；MusicBrainz API 探测 1 次 → HTTP 503 busy，按外部红线未重试、未换方法）。
- 提醒：音频指纹只能在有音频的路径（下载/缓存/补源/缓存复用）裁决；搜索列表没有音频，只能保留两行、不猜。

## T129 补充（2027-01-02 21:0x，只读调查）

- 老板 19:35 反馈：在 JZ 音乐 App 搜 `LilaS` 找不到 mizuki（瑞葵）版；「之前是网易的那一行……现在修了之后我们看不到两行了，被合并了」；「显示的是たかはしほのか但歌曲并不是她唱的，有点像 mizuki」。
- 只读取证（`evidence/v3-M8-26/t129/README.md` + 四平台搜索 JSON）：QQ/网易/酷狗/酷我各 1 次搜索 `LilaS`（limit 50）均无 mizuki/瑞葵 版；官方目录（Sony V / bLACKbLUE：`LilaS by SawanoHiroyuki[nZk]:Honoka Takahashi`）与官网 Billboard Live 2023（`LilaS (COVER / Vo. mizuki)`）→ **mizuki 版是 2023 现场翻唱，不在四家平台的搜索目录里**；JZ 的在线搜索/取流只接这四家 → 搜不到 mizuki 现场版不是 T124 合并 bug。
- T124 合并 QQ（たかはしほのか）/网易（Honoka Takahashi）录音室原版与平台元数据一致（同一录音）→ 保持合并；不能只凭「听着像谁」把同一录音拆回两行。
- 以后同类反馈的判据：**先查平台目录有没有这首歌/这个版本**（只读元数据留档、遵守请求预算），再查 App 的合并/取流/缓存；平台目录没有的版本不能靠身份规则「找回来」；要新增来源（如 B 站视频）属于新数据源，走需求门。

## T127 补充（2027-01-02 22:0x，日文汉字名 ↔ 罗马音）

- 根因：`IdentityEngine.addNameKeys` 的拉丁键只来自 ICU `.toLatin`——假名→罗马音正确，**日文汉字落成中文拼音**（米津玄師→mi jin xuan shi），与英文罗马音无交集。
- 修法：新增唯一读音入口 `JZCore/JapaneseReading.swift`（iOS/macOS 用系统词典 `CFStringTokenizer` 的 `kCFStringTokenizerAttributeLatinTranscription`，离线/零打包/无 key；Linux 无 CoreFoundation 词典 → 返回空回退 `.toLatin`）；`addNameKeys` 追加读音键（复用换序/括号别名/繁简归一）；别名规则拆到 `IdentityAliases.swift`（G06 规模上限）。
- 罗马音非标准读法：系统词典读音与官方罗马音可能只差一个字母（如 げんし=genshi vs 官方 Kenshi）→ `groupMatches` 追加**紧约束** `matchesRomajiVariant`：只对拉丁多词名，同词数、至少一词完全相等、其余词长度≥4 且编辑距离≤1；单 token 名不参与（避免只靠相似度放宽歌手身份）。T124 共享企划/不同演唱者反例不受影响。
- 边界：歌名不启用读音键（同音异字歌名不合并）；中文译名不猜、保留两行；macOS 实测读音由 `IdentityJapaneseReadingTests` 打印到 CI 日志（`T127 JapaneseReading.latinWords(米津玄師) = ...`）。
- 闸：G38 增 T127 锚点（Identity 必须调 `JapaneseReading.latinWords`；JapaneseReading 必须用 `CFStringTokenizerCreate` + `kCFStringTokenizerAttributeLatinTranscription` + Apple 限定 + `#else` 回退；禁硬编码示例名；禁其它 Sources 绕过 IdentityEngine）+ 红例考试。

## T127 实测修正（2027-01-02 23:1x，macOS CI 实测）

- CI verify-fast #132（head `b0c31eb1`）logic 日志实测：`T127 JapaneseReading.latinWords(米津玄師) = ["yonetsu", "gen", "shi"]`；`IdentityJapaneseReadingTests` 4 条红（`米津玄師 ↔ Kenshi Yonezu` / `Yonezu Kenshi` 与 `sameRecordingExactTitle`）。**原假设「系统词典读音≈官方罗马音」被推翻**：系统词典对专有名词会按字/常用读法切（玄+師 → gen + shi），读音与官方罗马音有 >1 字母差异（yonetsu↔yonezu、genshi↔kenshi），旧的「同词数 + 至少一词全等 + 其余编辑距离≤1」匹配不上。
- 修法（仍在唯一 `IdentityEngine`，不硬编码/不另起判定）：
  - `JapaneseReading.readingCore(_:)`：系统词典读音词数组**整名连写**（米津玄師 → `yonetsugenshi`）；`JapaneseReading.latinWords` 仍用于 addNameKeys。
  - `singerGroups` 改为携带 `SingerIdentity{keys, readingCores, latinNames}`；`IdentityAliases` 新增 `matchesReadingAcrossScripts` / `readingNameMatches` / `latinNameForms` / `editDistance`。
  - 规则只用于**跨文字**（一侧日文脚本名的系统读音 ↔ 另一侧纯拉丁写法，拉丁↔拉丁仍走 `matchesRomajiVariant`）：两侧长度都 ≥6、较短 ≥0.8×较长、首尾字母相同、编辑距离 ≤ max(1, 较短长度/4)（约 25%），拉丁侧最多 3 词换序连写。
- 实测正例：`yonetsugenshi ↔ Kenshi Yonezu / Yonezu Kenshi`（编辑距离 3，阈值 3）、`utadahikaru ↔ Hikaru Utada`（0）、`shiinaringo ↔ Sheena Ringo`（2）、`fujiikaze ↔ Fujii Kaze`（0）；假名 `takahashihonoka ↔ Honoka Takahashi` 继续通过（`.toLatin`）。
- 反例（新增单测）：另一歌手 `yonetsugenshi ↔ Takeshi Yonezu` 不允许；只对一半名字（长度比 < 0.8：`Yonezu Gen` / `Kenshi Yone`）不允许；`Yonezu Yonezawa`（编辑距离超限）不允许；首尾字母不同（`shiinaringo ↔ Sheena Rings`）不允许；非拉丁写法一侧、<6 字母不近似；T124 既有反例全部保持。
- 限制（如实写进需求/证据，宁可不合并也不串音）：官方罗马音与词典读音差 >25% 的名字（当て字/特殊读法，如 `菅田将暉 → Suda Masaki`）仍不会合并；歌名仍不启用读音键；中文译名不猜。
- 需求更新：`docs/requirements/2027-01-02-同录音换名识别T127.md` R7 + 待验证假设改为实测；测试 +1（`testReadingNameApproximationMatchesMeasuredDictionaryReadingsTightly`，Linux 也跑），`IdentityJapaneseReadingTests` 6 条；G38 锚点不放宽（Identity 仍必须调 `JapaneseReading.latinWords`；禁硬编码示例名）。

## 检索提示

两行同名歌听起来一样 / 同名不同版本 / 同封面不同歌手 / たかはしほのか vs Honoka Takahashi / 瑞葵(mizuki) / LilaS 现场 2023 / 歌手别名 / 搜索重复 / 收藏重复 / 补源换歌 / 缓存复用错歌 → 先看这张。
