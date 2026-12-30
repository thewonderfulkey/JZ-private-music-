# KB-0043 · 曲风标签口径（T82）：五类受控词表、每首≤8/目标线 5 不猜、只参考四平台不抓取、iTunes 用 TW 店面

- **类型**：rule（口径变更 + 已拍板）
- **领域**：播放页 / 曲风标签 / GenreStore / 外部补全
- **关键词**：曲风标签, 风格标签, genre, 标签太少, 每首最少 5 个, 曲风不准, 民谣手动选择, 四大平台, 网易 QQ 酷我 酷狗, 词表, 受控词表, 标签类别, 语言地区, 年代, 情绪场景, 乐器, GenreVocabulary, GenreStore, GenrePolicies, iTunes, Last.fm, TW, 华语流行乐
- **状态**：active
- **首次发现**：2026-12-30（老板 09:46 反馈；10:00 拍板四口径）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/GenreVocabulary.swift`、`Policies/GenrePolicies.swift`、`Sources/JZDomain/Genre/GenreStore.swift`、`Sources/JZDomain/Genre/GenreLookup.swift`、`Sources/JZNetwork/Genre/GenreLookupAdapters.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Player/GenreSheet.swift`；需求 `docs/requirements/2026-12-29-播放页曲风标签.md` §9；设计 §6；证据 `evidence/v3-M8-23/t82-genre/README.md`；测试 `GenreVocabularyTests` / `GenreStoreTests` / `GenreTagReadTests` / `GenreLookupAdaptersTests`

## 现象（用户可观察）

- 老板截图《晴天》显示「流行+民谣」被理解成自动分配错了；实际「民谣」是设备测试时手动多选的，T81 自动来源只有本地 GENRE（无 GENRE 就“未分类”）。
- 老板反馈：曲风标签定义太少（16 个单层词）、分配不准、每首最少 5 个标签，要求参考网易/QQ/酷我/酷狗的打标体系。

## 取证（怎么确认为真）

- 老板 2026-12-30 09:46 反馈 + 10:00 经管家拍板四口径（见需求 §9.1）。
- 2026-12-30 本会话 2 次只读 GET（顺序、无 token/Cookie）：
  - `itunes.apple.com/search?term=周杰伦+晴天&entity=song&limit=5&country=CN` → `resultCount=0`；
  - 同 URL `country=TW` → `resultCount=5`，含 `晴天 / 周杰倫 / 葉惠美 / 華語流行樂 / 2003/7/31`。
- T81 代码事实：`GenreVocabulary` 仅 16 个单层词、`maxTagsPerTrack=3`、无 iTunes/Last.fm 实现；`GenreStore` 外部入口只有 `storeExternal` 且只在空时写入。
- 本地判据：`verify.sh --core-only` 1892/0（基线 1880）、`--adapters-only` 47/0（基线 40）。

## 根因（为什么）

- 词表是 T81 首版验证切片（只做一条闭环），不是完整口径；单层 16 词无法表达语种、年代、场景、乐器，且上限 3 与“每首 5 个”冲突。
- T81 外部补全未落码，自动只读本地 GENRE；多数下载 MP3 无 TCON，所以大量“未分类”，显得“分配不准”。
- 「每首最少 5 个」如果靠猜/规则补足，会把错误标签当事实；必须改成“可验证的才补，不足就少显示”。

## 无效/错误尝试（避免重走）

- 不要逐首抓取四平台公开标签：四平台没有统一的公开标签接口，681 首逐首请求会触限流/违反只读与请求预算红线（老板拍板也只“参考词表层级”）。
- 不要用歌名/歌手/封面猜语言、情绪、乐器或凑满 5 个（违背“不猜”与 §0-D 症状掩盖）。
- 不要用 CN 店面调 iTunes：2 次探针实测 CN 对《晴天》返回 0，TW 返回 5 条；店面是 `GenrePolicies.iTunesStorefront = "TW"`。
- 不要另写第二套标签映射：所有别名/繁体折叠/ID3 数字码/本地化流派名只在 `GenreVocabulary` 一处。

## 有效解法（现在怎么做）

- **五类标签**：曲风/流派（大类 family + 叶子词，参考四平台常见分层，自建受控词表）、语言/地区、年代、情绪/场景、乐器；共 162 词（111/12/8/20/11）。
- **配额**：总数 8；曲风 3、语言/地区 1、年代 1、情绪/场景 2、乐器 1（`GenrePolicies.maxCount(for:)`，UI 文案由 `GenreVocabulary.quotaDescription` 生成，不另写）。
- **每首≥5**：目标线（`targetMinimumTags=5`）只用于触发按需外部补全；可靠来源不足 5 个时展示实际数量/未分类，不猜不硬凑。
- **来源优先级**：用户手改/锁定 > 本地文件标签（GENRE + DATE/YEAR 年份→年代，离线）> 外部补全（Last.fm 有 key 时优先；iTunes 免 key 兜底）。外部只补缺/加标签，不删已有、不覆盖锁定。
- **外部预算**：只在播放页加载且未锁定、标签数 < 5、过 TTL（30 天）时按需查；同一会话失败不重试；403/429 立即停不重试；iTunes 结果必须过 `IdentityEngine.verdict` 同录音判定；未知流派丢弃。Last.fm 无 key 时零请求（`LastFMGenreLookup.isEnabled` 只读 key，不构造网络请求）。
- **数据落盘**：`Data/GenreStore.json` 唯一真值；`GenreRecord` 新增字段全部可选（旧 JSON 可解码）；`GenreStore` 注入 `[GenreLookupProviding]` + 时钟（测试可控 TTL）。

## 防再犯（闸 / 结构约束）

- `GenreVocabulary` 唯一词表/映射/配额/年代推导；`GenrePolicies` 唯一阈值（G01 检查数字字面量）；`GenreStore` 唯一真值与合并逻辑（外部不覆盖/不删）。
- 单测：`GenreVocabularyTests`（五类/每类上限/繁体与 iTunes 本地化/年代/选择规则/分组）、`GenreStoreTests`（外部合并+TTL+会话去重+锁定阻断+目标线停止）、`GenreTagReadTests`（FLAC/ID3/MP4 年份）、`GenreLookupAdaptersTests`（iTunes 身份闸/未知丢弃/429 不重试；Last.fm 无 key 零请求/解析）。
- 基线 `tools/dev/test_baseline.txt` Core 1892 / adapters 47（只增不减）。
- 测试闸/口径守卫待补：若以后新增外部来源或类别，必须先改 `GenreVocabulary`/`GenrePolicies` 与对应单测。

## 检索提示（下次遇到什么先看这张）

- “曲风标签太少/不准/每首 5 个/参考四大平台/要不要抓平台标签/标签应该有哪些类别/标签上限几个/iTunes 查不到华语歌” → 先看这张。
- 相关：`docs/requirements/2026-12-29-播放页曲风标签.md` §9、`docs/design/2026-12-29-播放页曲风标签设计.md` §6。

## 2026-12-30 口径变更（T84，KC-0045）

- 老板 12:41 新口径：“标签……要求自动去打，不用手动去改……可以参考四大平台是如何打标签的，每一首歌你照搬下来标签都行”。
- 因此“只参考四平台词表层级、不逐首读平台标签”被取代：现按需读取 QQ 歌曲详情（genre/language/time_public）、酷狗搜索（trans_param.language）、网易云搜索专辑（publishTime/tags），与 iTunes/Last.fm/本地一起由 `GenreStore` 合并补缺；仍**不批量刷全库**、不猜、TTL 30 天、403/429 立即停、不绕过登录接口。
- 映射/实现/防再犯见 `KB-0045`；本卡五类词表、配额、不猜、iTunes TW 店面等其余口径继续有效。
