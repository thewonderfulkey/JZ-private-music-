# T82 曲风标签体系扩容与准确性 · 证据（2026-12-30）

## 0 老板拍板（2026-12-30 10:00，经管家）

1. 标签类别 = 曲风/流派为主 + 多类补充（语言/地区、年代、情绪/场景、乐器）。
2. 每首≥5 的口径 = 可验证的才补；可靠来源仍不足 5 个就显示实际数量或“未分类”，**不猜、不硬凑**。
3. 四平台 = 只参考网易/QQ/酷我/酷狗的词表层级/命名，自建受控词表；**不逐首抓取**平台公开标签。
4. 外部来源 = 本地标签 + iTunes（免 key）+ 预留 Last.fm（key 到后接）；不接 MusicBrainz/Discogs。

## 1 实现（待 CI/真机验证后回填最终哈希）

- `JZCore/GenreVocabulary.swift`：五类受控词表 **162 个词**（曲风 111 / 语言地区 12 / 年代 8 / 情绪场景 20 / 乐器 11；曲风 20 个大类 family，参考四平台常见分层）+ 繁体折叠 + 本地化别名 + ID3 数字码 + 配额/选择规则/年代推导唯一实现。
- `JZCore/Policies/GenrePolicies.swift`：总数 8（曲风≤3、语言/地区≤1、年代≤1、情绪/场景≤2、乐器≤1）、目标线 5、外部 TTL 30 天、iTunes 店面 TW、Last.fm 候选上限；`Time.swift` 增加 `TimeBudget.genreLookup = 6s`（G01 阈值集中）。
- 本地标签：`LocalFileFacts.year`（只读）+ FLAC `DATE/YEAR`、ID3 `TDRC/TYER`、MP4 `©day` 读取；年份 → 年代受控词（1950–2029），缺失不填。
- `JZDomain/Genre/GenreStore.swift`：外部补全只补缺/加标签（不删已有、不覆盖用户锁定），TTL + 会话去重，失败不覆盖；`GenreRecord` 新字段可选（旧 JSON 可解码）；`GenreLookupProviding` 端口。
- `JZNetwork/Genre/GenreLookupAdapters.swift`：`ITunesGenreLookup`（IdentityEngine 同录音判定；未知流派/无年份不采用；失败/429 只记诊断不重试）+ `LastFMGenreLookup`（无 key 零请求；有 key 时 `track.getTopTags` 归一化）。
- UI：`GenreSheet` 按五类分组多选、配额来自唯一策略；`CoverPane` 曲风胶囊改 FlowLayout（最多 8 个按需换行）；`GenreModel` 传录音种子并在可靠标签不足 5 个时按需补全；来源展示“本地标签 + iTunes 补全”。
- 装配：`AppContainer+Genre` 注入网络与两个外部来源（Last.fm key 从 Info.plist `LastFMAPIKey` 读，缺省为空 → 零请求）。

## 2 外部探针（本会话 2 次只读 GET，无 token/Cookie，顺序执行）

| # | 目标 | 结果 |
|---|---|---|
| 1 | `itunes.apple.com/search?term=周杰伦+晴天&entity=song&limit=5&country=CN` | `resultCount=0` |
| 2 | 同 URL `country=TW` | `resultCount=5`：`晴天 / 周杰倫 / 葉惠美 / 華語流行樂 / 2003/7/31` 等 5 条 |

结论：iTunes 兜底用 TW 店面；返回的繁体/本地化流派 `華語流行樂` 已在受控词表映射为 `华语流行`，`2003` 推导为 `2000年代`。未请求网易/QQ/酷我/酷狗任何逐曲标签。

## 3 本地判据（2026-12-30）

- Core（`verify.sh --core-only`，WSL Swift 6.0.3）：**1892 tests / 0 failures**（基线 1880，+12）；日志 `.tmp_t82-core-test.log`、`build/verify-logic.log`。
- 适配器（`verify.sh --adapters-only`）：**47 tests / 0 failures**（基线 40，+7）；`build/adapter-tests.log`。
- 静态闸（`verify.sh --gates-only`）：**66/66 PASS**（G01 内联 1000 → `GenrePolicies.millisecondsPerSecond`；G06 AppContainer 401 行 → 合并回 400 后通过；`.tmp_t82-gates2.log`）。
- CI（head `695e743a`）：verify-fast **#86 success**（gates 66/66 + logic 1892/0 + adapters 47/0）；fast-ipa **#43 success**；ui-targeted **#86 success**（2/0）。详见 §5。
- 新增/更新单测：`GenreVocabularyTests`（五类/每类上限/繁体与 iTunes 本地化/年代/选择规则/分组）、`GenreStoreTests`（本地年代、外部合并与 TTL、目标线停止、锁定不查、会话去重、旧 JSON 兼容）、`GenreTagReadTests`（FLAC/ID3/MP4 年份）、`GenreLookupAdaptersTests`（iTunes 身份闸/解析/URL/429；Last.fm 无 key 零请求/解析/候选上限）。

## 4 UI 测试失败（#85）与修复

- ui-targeted #85（head `2af3926c`，run `52655090794`）**failure**：`PlayerUITests.testGenreChipAndSourceDetails` 在 `PlayerUITests.swift:66`「曲风编辑没关掉」；运行日志 `evidence/v3-M8-23/ci/ui-targeted-85-log.txt`、`ui-targeted-85-artifact/v3-uitest.log`。活动日志 `t=114.20s` 点击 `sheet.genre.save` 后弹层仍存在（不是保存按钮位置问题：#84 同点位失败，r42 移出滚动区后 #85 仍失败）。
- 修法：`GenreSheet` 保存改为**同步 dismiss → 异步写入**（与 CHANGELOG 6019 的保存页口径一致，不在 await 后依赖 dismiss）；UI 测试改为等待播放页曲风胶囊刷新（不再假设异步写入同帧完成）。
- 复验：ui-targeted **#86**（head `695e743a`，run `52663805475`）**success**：`PlayerUITests/testGenreChipAndSourceDetails` passed（134.096s）+ `testEveryPanelOpens` passed = **2 tests / 0 failures / TEST SUCCEEDED**（`evidence/v3-M8-23/ci/ui-targeted-86-*`）。

## 5 CI 与真机（head 695e743a / r43）

- verify-fast **#86 success**（gates 66/66 + logic 1892/0 + adapters 47/0）；fast-ipa **#43 success**（IPA 7,193,620 B / sha256 `A34BDCCF…` / audit 16/16）；ui-targeted **#86 success**（2/0 TEST SUCCEEDED）。证据 `evidence/v3-M8-23/ci/{verify-fast-86,fast-ipa-43,ui-targeted-86}-*`、`evidence/v3-M8-23/ipa/JZ-Music-v2.5.22-695e743-r43-ios-unsigned.ipa`、`audit-fast-ipa-43.json`。
- 真机（iPhone 15 / iOS 27.2.1 / r43 于 10:52:50 签名安装，`evidence/v3-M8-23/device/install-r43-sign.log`）：
  1. 播放页《青花瓷》自动补全出现 **华语流行 + 2000年代**（来源 iTunes 补全）；`GenreStore.json` 记录 `kuwo_324244`: `tags:[华语流行,2000年代], source:"itunes", externalSource:"itunes", releaseYear:2007, locked:false`（`device/genre-store-after-open.json`、`device/01-player-itunes-genre.png`）。
  2. 编辑弹层显示五类分组与配额提示、当前来源、已选数量、固定保存按钮（`device/02-edit-sheet-five-categories.png`、`device/03-edit-sheet-language-era-mood-instrument.png`）。
  3. 跨类选择：选语言/地区与乐器；选「二胡」后其它乐器全部置灰（类上限 1 生效，`device/04-instrument-cap-disabled.png`）；保存后弹层**同步关闭**，播放页显示 4 个胶囊（华语流行、2000年代、葡萄牙语、二胡），`GenreStore.json` `locked:true, source:"user"`（`device/05-player-after-save-4-tags.png`、`device/genre-store-after-save.json`）。（葡萄牙语/二胡是测试时坐标点击落到的测试值，已在末尾恢复自动清掉。）
  4. force-kill → 重新启动 → 打开播放页仍显示 4 胶囊；弹层显示「手动锁定」+「恢复自动」（`device/06-persisted-after-relaunch.png`、`device/07-locked-sheet-reset-button.png`）。
  5. 点「恢复自动」→ 弹层关闭，`GenreStore.json` 回到 `{"payload":{}}`（`device/genre-store-after-reset.json`）；App 已 force-kill，库 681 条未动，未改用户文件。
- 未验：本地文件 GENRE 真机可用样本（Core 容器读取单测覆盖）；Last.fm 真实请求（key 未到，零请求单测覆盖）；全库批量补全（设计明确不做——只在播放页按需查）；其它歌曲的 iTunes 命中率抽查未做。
