# JZ 模拟器验证矩阵（土豆姐五件套）

> 用法见 skill `jz-simulator-verify`；总入口和增量循环见 `private-music-dev-loop`。**这张表是判据本身**：每个条目在当前依赖指纹上有 PASS 才算通过；内环只跑改动影响的 + 未验收的，已验收且依赖未变的复用，不整表重跑。
> 最近一轮：**2026-12-24 M8-8 歌词/seek/行统一/歌单广场首切（v2.5.5 build 7）**——新增 I25–I29、G34（含 G33 R4/R5/R9 同步）；历史轮次：2026-12-23 M8-7 11 条反馈（v2.5.4 build 6，42 UI）、2026-12-21 M8-6 对齐修复（v2.5.3 build 5，G33）、2026-12-20 UI 对齐片 2.5.2(4)（run #102）。完整清单见 `docs/ios/FULL-TEST-CHECKLIST.md`。

## 一、边界表（invariants：绝对不能坏）

每条一句能对照的话。A = 机器断言（XCUITest/断言），B = 截图判据（逐张看）。

| # | 边界（不能坏的事实） | 判据 |
|---|---|---|
| I01 | 启动后 5 秒内出现 TabBar，默认停在「发现」 | A：`tab-discover` 存在且 isSelected |
| I02 | 五个 Tab 都能进、能回；切 Tab 不崩、不白屏 | A：五 Tab 各进一次 + 回发现；B：截图 |
| I03 | 点列表一行 = 这一列当队列，首项是点中的歌 | A：播放页标题 = 点中的歌名 |
| I04 | 播放页封面/歌名/歌手与列表那一行同源，不串歌 | B：截图对照；A：歌名 label 一致 |
| I05 | 播放/暂停按钮状态跟真实播放状态一致（label 在「播放/暂停」间切换） | A：点一次变「暂停」，再点变「播放」 |
| I06 | 下一首切到队列下一首，不跳歌、不回第一首 | A：标题变化；B：封面变化 |
| I07 | 收藏后收藏页出现该歌；取消收藏后消失 | A：收藏 Tab 列表含该歌 → 取消 → 不含 |
| I08 | 下载页点已完成行 = 整列播放；行不在列表时提示、不跳播放页 | A：点行后播放页出现；无提示（正常路径） |
| I09 | 设置切深色/浅色立即生效，且能切回跟随系统 | A：三态按钮存在可点；B：深浅两张截图颜色不同 |
| I10 | 快速切 Tab 3 轮不崩、不卡死 | A：仍在运行；B：截图 |
| I11 | 后台再回前台，页面还在、播放状态还在 | A：回前台后 TabBar/播放页仍在 |
| I12 | 空搜索显示「没有找到」，不白屏 | A：`没有找到「zzzzzzzz」` 存在 |
| I13 | 搜索结果的封面/歌名/歌手/时长来自同一首（不串字段） | B：结果列表截图 |
| I14 | 歌词取不到时显示「这首歌还没取到歌词」+ 失败原因，不是无限转圈 | A：`这首歌还没取到歌词` 或 `N 行 · 来源` 出现，且不卡在 `正在取歌词…` |
| I15 | 识曲页打开不崩；没麦克风/没权限时给出提示 | A：页面关键元素存在；B：截图 |
| I16 | 收藏指纹迁移不阻塞首屏：启动后可立即操作 | A：启动 5 秒内可点 Tab |
| I17 | 下载列表铺行稳定（不因主线程卡过掉回 8 行） | B：下载页截图行数 ≥ 首屏可容纳 |
| I18 | 浅色主题启动不先黑再白；启动图与开屏同色 | B：启动/首屏截图（R5 闸已静态守） |
| I19 | 搜索联想面板从搜索框下方展开，不从屏幕顶掉下来 | B：联想截图（R6 闸已静态守） |
| I20 | 榜单行封面/歌名只认榜单那份，不被解析结果覆盖 | B：点歌返回后榜单截图（R9 闸已静态守） |
| I21 | B 站点一行后，播放页歌名/歌手/封面与该行同源（不串歌、不换封面） | A：`test11BiliRowIdentity`（行 label 拆出歌名/歌手，播放页逐字对）+ B 截图对照 |
| I22 | 搜索没提交前不出「没有找到」，键盘不被内容替换收走 | A：`test12SearchDoesNotPrefillResult`（只输 `x` → 不得出现「没有找到」；提交后输入态提示必须退场） |
| I23 | 本页搜索框输入第 1 个字符后，键盘必须保持、第 2 个字符能接上 | A：`test13LocalSearchKeepsFocus`；B：录屏 |
| I24 | 进入歌单的加载窗口内点「随机/播放全部」必须有反馈（起播或「准备中」），不许静默吞掉 | A：`test14PlaylistShuffleWhileLoading`；B：录屏 |
| I25 | 拖进度：进度条/时间/当前歌词行预览同一个目标；松手后等音频确认实际落点，旧 tick/乱序结果不得改确认位置；锁屏/连续 seek 最新胜；手动滑歌词中拖进度必须退出浏览回当前 | A：`PlaybackReducerTests`/`PlaybackEngineTests`（音频落点≠请求目标、旧 tick 不结算、连续 seek）；`PlayerUITests.testProgressSeekResetsManualLyricBrowsing`；B：录屏/截图 |
| I26 | 歌词滚动 spring 跟手；当前行放大、邻行按距中线渐隐；换行行高不抖；Reduce Motion 无动画；调参/两步选行/回到当前保留 | A：G34 R2；`PlayerUITests.testLyricsLineSeekAndBackToCurrent`；B：录屏（对照网易） |
| I27 | 下载完成行 = 收藏页同款 SongRow（52/80/20/整屏亮带/平台胶囊/时长/心形）；无「下载完成」第三行/音质·体积行；进行中/失败/文件丢失保留 footer；音质·体积/状态在长按菜单+朗读；编辑/左滑/长按/标识保留 | A：G34 R3 + G33 R4/R5/R9；`DownloadsUITests` + 行高 80；B：截图/录屏 |
| I28 | 识曲「其他版本」= SongRow（80 高、整屏亮带、徽标/时长/标识保留）；首页三榜/播放队列保持紧凑视觉，反馈仍是整行亮带/全局按压 | A：G34 R3 + G33 R2；`RecognizeUITests` 80；B：截图 |
| I29 | 歌单广场首次切网易/首次切最新：请求态立即变、旧内容/meta 保留；目标落定（ready/empty/failed）后一次方向滑动；快速连点最新胜；刷新/重试不转场；Reduce Motion 只淡入 | A：G34 R4；`DiscoverUITests.testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads` / `testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads`；B：录屏 |

## 二、功能地图（Feature Map：入口 → 功能）

| 入口 | 能走到 | 主要交互 |
|---|---|---|
| 发现 | 搜索入口、推荐/榜单卡片、最近播放、B 站榜、查看全部、歌曲行 | 点行播放、收藏、下载、进榜单/歌手/歌单、侧边栏、迷你播放条 |
| 搜索 | 输入、联想、历史、结果列表 | 提交、点行播放、收藏、下载、清空、返回 |
| 播放页 | 封面、歌名/歌手、进度条、播放控制、模式、队列、歌词、收藏、下载 | 播放/暂停、上一首/下一首、拖动进度、切模式、开队列、看词、收藏 |
| 收藏 | 列表、播放全部/随机、本页搜索、选择模式 | 点行播放、取消收藏、批量删除、左滑 |
| 识曲 | 开始/停止、历史、主结果卡片、其他版本 | 开始识别（模拟器无麦克风）、点其他版本播放 |
| 下载 | 下载中/失败/已完成分组、歌手筛选、存储审计 | 点行播放、左滑删除、批量编辑、筛选 |
| 设置 | 外观、车载、播放诊断、iCloud、导出收藏、导入歌单、心动模式、歌词/播放缓存、识曲时长、下载、保存位置、清空数据 | 切主题、开关、进二级页、清缓存 |
| 其它 | 歌单广场、歌手页、榜单页、歌单详情、我的歌单、睡眠模式、元数据编辑、歌曲详情、下载选择 sheet | 进入/返回/切换来源/播放 |

## 三、评测集（Evals：每条一个能跑的检查）

A = XCUITest 断言；B = 截图判据（看 `evidence/<版本>/shots` 或 CI `uitest.xcresult` 附件）。
状态列在每轮跑完后填 `PASS / FAIL / SKIP`。

| # | 路径 | 检查 | 类型 | 状态 |
|---|---|---|---|---|
| E01 | 冷启动 | TabBar 出现、默认发现、截图 | A+B | PASS（A，run 468） |
| E02 | 五 Tab | 顺序进五个 Tab，每个关键元素存在 + 截图 | A+B | PASS（A，run 468） |
| E03 | 每 Tab 滚动 | 各上滑 2 次，不崩、布局不错位 | A+B | PASS（A，run 468） |
| E04 | 空结果 | 搜「晴天」→ 切「歌手」范围（0 条）→ 「没有找到」+ 截图 | A+B | PASS（A，run 468；改走「歌手」范围） |
| E05 | 搜索联想 | 输入「晴」→ 联想面板出现在搜索框下 | B | 未断言（只有截图） |
| E06 | 搜索结果 | 结果 ≥1 行；行 label 含歌名/歌手/时长 | A+B | PASS（A，run 468） |
| E07 | 点行播放 | 播放页出现；标题 = 点中的歌 | A+B | PASS（A，run 468） |
| E08 | 暂停/继续 | label 在「播放/暂停」间切换 | A | PASS（A，run 468） |
| E09 | 下一首 | 队列当前项前进，播放页标题跟着换 | A+B | PASS（A，run 468） |
| E10 | 进度拖动 | 拖动后时间文本变化 | A | 未覆盖 |
| E11 | 队列面板 | 打开显示列表、当前项有选中态 | A+B | PASS（A，run 468） |
| E12 | 歌词 | 有词显示 `N 行 · 来源`；无词显示「这首歌还没取到歌词」+ 原因，不卡转圈 | A+B | PASS（A，run 468） |
| E13 | 收藏往返 | 收藏 → 收藏页「N 首」+1 且有这首 → 取消 → 数量回到原值、空态回来 | A | PASS（A，run 468） |
| E14 | 收藏播放全部 | 队列长度 >1（迷你播放条/播放页可验证） | A | 未覆盖 |
| E15 | 下载页 | 分组标题/空态存在；点已完成行播放整列 | A+B | 未覆盖 |
| E16 | 下载筛选 | 「全部」/歌手 chips 可点、内容变化 | B | 未覆盖 |
| E17 | 设置外观 | 深/浅/跟随三态切换 + 两张截图颜色不同 | A+B | PASS（A；B 截图人工判） |
| E18 | 设置开关 | 车载自动播放 toggle 可切换 | A | PASS（A，run 468） |
| E19 | 快速切 Tab | 3 轮连点不崩 | A+B | PASS（A，run 468） |
| E20 | 后台恢复 | Home → 回前台，页面保持 | A+B | PASS（A，run 468） |
| E21 | 识曲页 | 打开不崩、无权限提示 | A+B | 未覆盖 |
| E22 | 侧边栏 | 打开/关闭，菜单项存在 | A+B | PASS（A，run 468） |
| E23 | 睡眠模式 | 侧边栏进睡眠页，页面出现 | A+B | 未覆盖 |
| E24 | 歌手页 | 从发现/搜索进歌手页，列表出现 | A+B | 未覆盖 |
| E25 | 歌单广场 | 切来源 chips，内容变化 | B | 未覆盖 |
| E26 | 迷你播放条 | 播放后出现，点开播放页 | A | PASS（A，run 468） |
| E27 | 元数据编辑 | 从行「更多」进入编辑页 | A+B | 未覆盖 |
| E28 | 下载选择 sheet | 点下载 → sheet 出现 | A+B | 未覆盖 |
| E29 | B 站整行身份 | 发现页滚到 B 站 → 查看全部 → 点第 1 名 → 播放页歌名/歌手 = 行 | A+B | PASS（A，run 477 test11；B 截图 22/23） |
| E30 | 搜索未提交 | 输 `x` 不出现「没有找到」；提交后提示退场 | A+B | PASS（A，run 477 test12；B 截图 24/25） |
| E31 | 本页搜索焦点 | 我的收藏 → 本页搜索 → 输 `x` 再输 `y` → 值必须是 `xy`，键盘保持 | A+B | 本轮新增 |
| E32 | 歌单加载窗口随机 | 歌单广场 → 进一个未缓存的歌单 → 立刻点随机 → 必须起播或显示「准备中」 | A+B | 本轮新增 |

> 说明：状态只认机器断言（A）真跑过；B 类截图只能人工判，标「未断言/人工」。上表 **未覆盖** 的条目（E05/E10/E14/E15/E16/E21/E23–E25/E27/E28）本轮没有机器检查，**不许写成 PASS**。

## 四、闸门（Gate：所有必须项在当前依赖指纹上有 PASS 才算完成；见 `private-music-dev-loop`）

| 闸 | 命令/证据 | 通过条件 |
|---|---|---|
| G1 本机静态闸 | `python3 tools/ios/check_engine_hygiene.py` + `_test.py` | exit 0 |
| G2 本机逻辑自测 | `bash tools/dev/verify.sh` | 182 section / 1964 断言 / 仅 8 条 WSL 桩 / exit 0 |
| G3 CI 逻辑测试 | run 的 `logic-tests` job | success |
| G4 CI 类型编译 + 出包 | run 的 `build unsigned ipa` job | success |
| G5 CI 模拟器走查 | run 的 `模拟器截图（证据）` job + `tools/ios/uitest_gate.py` | job success 且 **14/14** 用例真跑、0 失败、0 跳过（failed / skipped / 没跑到 / UITEST_EXIT≠0 都判红） |
| G6 截图判据 | `evidence/<版本>/shots/` | 重点路径每张与边界表对照无异常 |
| G7 裁判 | `manifest.json` + 裁判 Agent | VERDICT=PASS |

## 五、新闸（同一个错第二次出现就补）

| 日期 | 现象 | 根因 | 补的闸 |
|---|---|---|---|
| 2026-12-11 | 旧 UI 用例按 `app.tabBars` 找自定义 TabBar，模拟器上空跑 | 没给 TabBar 控件稳定标识，也没验证用例真能点到 | 新 UI 套件 + `tab-*` 标识；G5 要求 XCTest 真跑出用例结果 |
| 2026-12-11 | `evidence.py` 白名单 4 条 vs `verify.sh` 8 条 | 同一事实两个真值源 | `tools/ios/known_fail.txt` 单一来源 |
| 2026-12-12 | B 站点一行，播放页封面/歌名变了 | 行与播放页两个展示来源 | R17 + `test11BiliRowIdentity` |
| 2026-12-12 | 7 首各等 ≈22s（22026–22410ms）后自动跳过 | 串行取流 + 失败一律跳歌 | 取流并行管线 + R18 + mini 断言 |
| 2026-12-12 | 《蓄势》时跳时能播（5300kbps MP3 混入） | unverified 当通过 + 高码率当无损 | `PlaybackSourceSanity` + R18 + mini 断言 |
| 2026-12-12 | 搜索没输完先出「没有找到」、键盘消失 | 空结果条件用 `songs.isEmpty`；面板 `.immediately` | R16 + `test12SearchDoesNotPrefillResult` |
| 2026-12-12 | 本页搜索输入第 1 个字符键盘消失/丢焦点 | `ListSearchField` 清除按钮条件插入，HStack 层级变化重建 TextField | R19 + `test13LocalSearchKeepsFocus` |
| 2026-12-12 | 进歌单加载窗口点「随机」无反应 | 数据未到时按钮 `disabled`，自定义胶囊看不出禁用，点击被静默吞掉 | 队列化意图 + 可见「准备中」+ `test14PlaylistShuffleWhileLoading` |
| （待补） |  |  |  |
| 2026-12-11 | 模拟器封面高频加载时 App 崩溃（8 份 .ips 同一 4 帧路径） | 后台封面线程与主线程并发写 Swift Dictionary；`rowFacts`/`items` 也在后台被读 | R15（裸访问/无锁都红）+ 缓存访问器 + `localFileURL`/`localCoverURL` 改 `@MainActor` + 三个考试样本 |
| 2026-12-11 | UI 测试跑了 10 条、失败了也**不会让 job 红**（只打 warning） | 软闸 + 用例 7/10 只断言「App 还在前台」，两件事叠起来，「走查通过」可以什么都没验 | G5 变硬：`tools/ios/uitest_gate.py`（failed / skipped / 没跑到 / 退出码非 0 都红）+ `uitest_gate_test.py` 8 样本考试 + 10 条用例逐条补用户可见断言 |
| 2026-12-11 | `main` 上的 `evidence/ci-simulator/latest` 停在 run 444，445–452 的证据再也没进过仓库 | 加了崩溃日志收集后，`cp evidence-shots/*` 碰到 `crashlogs/` 目录报错，`set -e` 让「把证据提交回仓库」每次红 | `cp -R evidence-shots/.`；上传 artifact 改 `always()`（失败也有截图） |
| 2026-12-11 | 模拟器 job 贴着 25 分钟上限（编译 3.5 + 装 App/截图 4 + UI 测试 12），多一条用例就被超时杀掉、连用例结果都拿不到 | 超时按「最省」设的 | `timeout-minutes: 40` |
| 2026-12-11 | 任何分支 push 都会取消别的分支/main 正在跑的 run（同一 concurrency group） | group 没带 ref | `group: ios-ipa-${{ github.ref }}`（同分支新 push 仍取消旧的） |

## 六、M8-6 对齐修复（2026-12-21，v2.5.3 build 5；方案 `docs/dev/v3-M8-6-plan.md`）

> 这一节是 M8-6 的判据：**模拟器 149 条 UI（旧 136 + 新 13）**、逻辑 1659 条 + 适配器 14 条、闸 29+29、真机 34 项（`docs/dev/v3-M8-6-device-checklist.md`）。
> 状态填法：`待 CI` / `PASS` / `FAIL` / `待真机` / `未验`；本表在 CI 与真机跑完后回填，未跑不写 PASS。

### 六.一 边界表（M8-6 不能坏的事实）

| # | 边界（不能坏的事实） | 判据 |
|---|---|---|
| I25 | 标准歌曲行总高 80、行距 80；首页模块行 60/46 槽；识曲历史 80、版本行 72 | A：`FavoritesUITests`（行高/行距 80）、`DiscoverUITests`（模块行/最新卡）、`RecognizeUITests`（历史/版本行） |
| I26 | 点行亮带铺满整行（含心形下方）；点心形只收藏、不播行/不开播放页 | A：`FavoritesUITests`（`player.close` 不存在）、`test14`/队列/识曲行；B：真机录屏 L-04 |
| I27 | 心形：列表/迷你 16、播放页 20；命中 44×44 | A/B：`VisualPoliciesTests`；真机 L-03 |
| I28 | 平台胶囊只用短名（QQ/网易/酷我/酷狗/B站/本地）；B 站整页有心形+热度、无「B站」胶囊 | A：`DiscoverUITests`（`staticTexts["B站"]` 不存在/`showsPlatformChip:false`）；G33 R1/R2 |
| I29 | 首页「我的歌单」顺序 = 最近播放后/最新单曲前；空/失败隐藏不占位；导入/删除/清空后模块刷新 | A：`DiscoverUITests` +4（demo 注入）、`DiscoverMyPlaylistsTests` 4；B：真机 P-01/P-02 |
| I30 | 搜索历史紧凑流式（FlowLayout，8 间距）；单拉丁不出联想；结果后继续编辑保留结果、再提交收键盘；状态行四家条数/失败、无「合并/去重」 | A：`SearchFocusUITests` 7、`SearchSuggestionPolicyTests` 5、`SearchStatusTextTests` 4；B：真机 S-01–S-04 |
| I31 | 下载页空态有「导入本地音乐」主按钮→打开导入弹层；非空态头部有导入入口 | A：`DownloadsUITests.testEmptyDownloadsShowsImportCallToAction`、`testImportEntryOpensImportSheetFromNonEmptyDownloads` |
| I32 | 导入走 UIKit asCopy picker（无 `.fileImporter`）；先全抢 staging 再解析；同名换名不覆盖；回滚不删源；读标失败保留+补全；ape/ogg 明确拒绝 | A：`ImportEngineTests` 20、`ImportPolicyTests` 5；真机 I-01–I-07；G33 R4 |
| I33 | 四平台歌单导入：一次失败不落盘/不覆盖旧快照；busy/cancel/删除/清空；>1000 截断提示；旧歌单只读迁移一次；唯一写 `Data/ImportedPlaylists.json` | A：`PlaylistImportEngineTests` 17、`Migration` 3、`Parser` 10、`Rules` 16；真机 P-01–P-10；G33 R6 |
| I34 | 封面：固定槽不跳；列表/播放页/Mini/锁屏同源；网易 detail 补图；跨源严格身份；B 站不兜底；每首≤2 腿/并发 2；本地旁车显示；不回写记录 | A：`CoverPoliciesTests` 9、`CoverResolverTests` 12、`CoverMatchTests` 7（共 28）；`NowPlayingArtworkPolicyTests` 3（r104 锁屏身份闸）；真机 C-01–C-05；G33 R5 |
| I35 | 助眠只有侧栏入口；进页预热当前分类+6 套内置；预热带并发≤2、不占 owner；冷层并行；preparing 文案「正在加载」；取消/重入不重复层/不泄漏 owner | A：`SleepEngineTests` 7 新、`SleepAssetStoreTests` 5 新、`SleepUITests` 14；G26 R10；真机 D-S01–D-S08 |
| I36 | 旧数据边界：旧 688 下载、252 收藏、50 最近不改不删；旧 `my_playlists.json` 保留只读；旧歌单 733 首迁后 733 首、`importedAt` 为 Unix 秒 | A：`PlaylistImportMigrationTests`；真机 P-01 + 迁移前备份比对 |
| I37 | 旧版架构不回潮：无 `MyPlaylistStore`/`CoverImageCache`/`CoverResolver.shared`/`PlaylistImport.shared`；歌单 UI 不摸文件/网络/引擎 | 闸 G33 R6/R8；真实仓库 0 命中 |
| I38 | 播放页背景整屏（状态栏/Home Indicator 不露黑底）；下载页默认保存位置完整可见（`JZ 音乐 › Download/Music` 不被截断） | A：G33 R9；B：新包真机截图（`device/shots/` 待补） |

### 六.二 评测集（M8-6；每条一个能跑的检查）

| # | 路径 | 检查 | 类型 | 状态 |
|---|---|---|---|---|
| M-E01 | 收藏行 | 行高 80、行距 80；点心形不播行/不开页 | A | 待 CI |
| M-E02 | 搜索结果行 | 行高 80；心形不播行 | A | 待 CI |
| M-E03 | 识曲历史/版本 | 历史 80、版本 72；整行反馈 | A | 待 CI |
| M-E04 | 首页模块行/最新单曲 | 固定 46 槽/60 行/play；叠放头像/模糊底；点行队列正确 | A+B | 待 CI |
| M-E05 | B 站整页 | 去「B站」胶囊；心形+热度在；行身份不变 | A+B | 待 CI |
| M-E06 | 搜索历史/提交/状态行 | 7 条 `SearchFocusUITests`（含收键盘、单拉丁、结果后编辑、clear 聚焦） | A | 待 CI |
| M-E07 | 导入 picker | `ImportMetadataUITests`（无 `.fileImporter`、选择器/读标/写回）；真机 I-01–I-07 | A+真机 | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机：2 首一次打开成功/标签/FLAC/记录/旧文件边界已验（见 `device/README.md`）；认领/批量/错误未验 |
| M-E08 | 下载页导入/空态/行 | 空态 CTA、非空头部入口、行右列两行、状态只留「下载完成」 | A+真机 | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机空态/非空/行已验；保存位置截断已修（r106 真机 `04-downloads.png` 复验路径完整） |
| M-E09 | 我的歌单模块 | D-09 顺序；查看全部；清空空态；导入刷新；详情播放/搜索重排/定位/心形/删除 | A+B | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机模块/详情/点行/队列已验；删除/清空/本页搜索待验 |
| M-E10 | 设置歌单入口 | 计数/空态导入/截断成功/乱文失败不落盘/清空确认/副标题回平台列表 | A+真机 | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机入口/计数/导入结果已验；空态/清空/失败未验 |
| M-E11 | 封面 | 封面测试 28/28；真机 C-01–C-05（含《你比从前快乐》补图、两难下采样、B 站不换图、旁车离线） | A+真机 | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机 A/B：最近/两难/播放/Mini 补图已验；离线/锁屏/旁车未验 |
| M-E12 | 助眠入口/加载/预热 | 14 条 SleepUITests；G26 R10；真机 D-S01–D-S08（首声/预热/重入/计时） | A+真机 | CI r116 149/0/0 ✅（覆盖对应 UI 用例）；真机入口/UI 2.4s 进入正在播放/加载态/缓存 35MB 已验（**首声未录音**）；`SleepEngineTests` 首层就绪即淡入断言（r104 修 M2）；P50/P95/预热/离线/组合真机未验 |
| M-E13 | 旧数据迁移 | 旧 688/252/50 不变；旧歌单 733 迁移、旧文件保留、二次启动不重导 | 真机 | 已验：5 个旧 JSON 前后哈希不变；旧歌单 733 迁入；旧下载/收藏/最近按拍板留 M9 |
| M-E14 | 全量回归 | CI simulator 149 条 0 fail 0 skip；ipa 构建；gates 29+29 + pbxproj + 旧线冻结 | CI | **r116 run `51026584918` 最终 run_attempt 6**（gates/logic attempt 4、ipa attempt 5、simulator attempt 6；多次排队取消后 rerun）：gates/logic/ipa/simulator ✅（ipa 6,594,293 B / `cbcc9ae6…` / audit 16/16；可执行文件同 r106；simulator `Executed 149 tests, with 0 failures`、0 skipped、`TEST SUCCEEDED`）；r115 失败 2 条 Discover 懒加载测试 → r116 只改助手后通过；r114 的 Bilibili 与 r113 的 Sleep 依次在 r115/r114 通过；r105–r115 失败/取消/编译错误保留在 `ci/`；r104/r103 退役 |
| M-E15 | 播放页整屏 / 下载路径 / 下载行亮带 | 播放页背景铺满状态栏与 Home Indicator（无黑边）；下载页路径完整 `JZ 音乐 › Download/Music`；点下载状态条整行亮带 | A：G33 R9 + 代码/单测；B：**r106 真机**（老板 20:44 重新接机） | **真机通过**：N1 `shots_r106/02-player.png` 顶部 `(76,62,88)`/底部 `(16,14,28)` 非纯黑；N2 `04-downloads.png` 路径完整；M4 录屏 f18 亮带 `x≈35..835,y≈1340..1546` 含状态条 `y≈1500..1539`；r105 顶栏/快捷行出屏回归已修（`02` 四键全在） |
| M-E16 | 裁判 M1–M6 + r105 回归 + r106 | QQ taoge/短链；助眠首层先响；锁屏封面（URL 归一/本地旁车）；1000 边界；适配器 CI；播放页布局 | A：`PlaylistImportRulesTests`/`PlaylistImportEngineTests`/`SleepEngineTests`/`NowPlayingArtworkPolicyTests`（4）/`PlaylistImportAdaptersTests`（14）/G33 R9；B：**r106 真机** | 本机 1659 + 14 + 自检；r106 CI logic 14/0+自检已证；真机 taoge 102/gcid 418/雨夜预设/亮带/切歌删除已验；r106–r115 的 149 失败均为测试侧 → r116 149/0/0 通过 |

### 六.三 M8-6 闸门

| 闸 | 命令/证据 | 通过条件 |
|---|---|---|
| M-G1 本机静态闸 | `python tools/gates/run_all.py` | 29 闸 + 29 考 + pbxproj + 旧线冻结全绿 |
| M-G2 本机逻辑 | `bash tools/dev/verify.sh` | 逻辑 1659 / 0 failures（基线 1659）+ 14 条适配器测试 / 0 + runner 自检 |
| M-G3 CI 四 job | run 的 gates/logic/ipa/simulator | 全 success；simulator 149/0/0；跑完回填 |
| M-G4 真机 34 项 | `docs/dev/v3-M8-6-device-checklist.md` 证据 | **部分通过**：核心闭环已验（导入/歌单/封面A/B/搜索/入口/旧数据边界），未验项如实登记在 `evidence/v3-M8-6/device/README.md` §3，不冒充全过 |
| M-G5 独立裁判 | 证据包 + `judge` | **r103 FAIL → r104 FAIL → r105 条件 PASS → r106–r112 独立裁判各轮 FAIL（149 测试侧 / 逻辑偶发）→ r113–r115 轮次失败（无独立裁判报告）→ r116 四绿 + 149/0/0；新独立裁判最终 PASS**；真机/清理复用 r106；r113 真机复验 + r114/r115 最终包安装确认（r116 只改 UITests 未再装） |
| M-G6 发群 | `tools/notify/lark.py --file <最终 IPA>` | 仅最终包；先裁判 PASS；发群后 `lark_fetch` 复核（workflow 无 `notify` 输入，按既往 run102 实发口径） |

### 六.四 诚实缺口（M8-6，2026-12-21 真机回访后）

1. 本机无 Xcode/模拟器：SwiftUI/App/UITests 类型检查与 149 条 UI 只靠 CI；最终交付以 **r116 run `51026584918` 最终 run_attempt 6** 的 149/0/0 为准（gates/logic attempt 4、ipa attempt 5、simulator attempt 6；多次排队取消后 rerun）（r106–r115 为 UI 测试/慢 runner 辅助；r113 修 revealRow 回顶 + Bilibili 底部停稳读 exists、r114 修 Sleep 准备窗口、r115 修 openBilibiliPage、r116 修 scrollToHomeElement 懒加载预取区；r105/r104/r103 不能算全量证据）。
2. 真机 34 项**部分**通过，不写全过：核心闭环（一次「打开」导入 2 首 / 旧歌单迁移 / QQ·酷我·酷狗真机导入 / 封面 A/B / 搜索联想·历史·收键盘 / 发现无月亮 / 旧数据前后哈希不变）已取证；**r113 真机复验（2026-12-22 11:44–11:55）**：安装/版本 2.5.3 (5)/旧数据保留（旧 5 JSON 哈希同、Music 887 未动）、点行亮带覆盖整行后进播放、心形只切收藏、歌手页行高（封面 52pt、行距≈80pt）、最新单曲/B 站整页、搜索联想→提交→收键盘、网易新链接导入《热歌榜》200 首后删除恢复；**r114/r115 最终包**已安装并确认启动/数据保留，r114 补验心形命中区与详情内搜索空态；r116 只改 UITests、主程序同、手机断开未再装；未验见 `evidence/v3-M8-6/device/README.md` §9–§11、`device/r113/README.md`、`device/r114/README.md`、`device/r115/README.md`（短链、App 认领闭环、重名/150 批/错误类型、助眠离线·组合·P50/P95、L4 0.30s 精确时延/60fps、心形命中区逐边未穷举、锁屏/离线封面、清空全部歌单/重复导入、详情内搜索匹配行/定位/随机/删除、心动第五路、AX5/VoiceOver/Reduce Motion、明暗主题全屏）。
3. **老板 18:11 明确豁免新包真机补验**（「不方便，先用模拟器/代码/单测证据，真机这轮不补」）：**20:44 老板重新接手机后已撤回豁免**：r106 完成 N1/N2/M1/M2/M4/M6 真机复验与清理（见 `evidence/v3-M8-6/device/README.md` §8）；剩余短链/网易新链/App 认领/清空全部/锁屏/离线等仍按未验登记。
4. 导入只做公开歌单、不登录、不碰 cookie；外部单批 200 上限、App 内认领 5000（**M8-7 已全部取消批量上限，一次处理全部**）；ape/ogg 拒绝；读标失败保留+补全；`DownloadEntry` 保存位置仍是旧 `.fileImporter`（无关导入，未动）。
5. 封面 `localCoverLocator` 已按下载记录旁车接线；`DownloadEntry`/旧下载记录若 fileName 为空则无旁车可查（回退 resolver 搜索）；清缓存未把 `Covers/resolutions.json` 纳入（低；缓存可重算）。
6. 歌单适配器测试已正式入库 `ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/`（14 条；因整包含 iOS-only 目标，经 `tools/dev/run_adapter_tests.sh` 最小 JZNetwork 包执行）。**r104 CI 实跑暴露 macOS 失败+ bash 3.2 假绿（`$EXIT）` unbound + trap；生成包缺 `.macOS(.v14)`）→ r105 修 runner/平台/失败日志/verify 汇总校验+自检；本机 14/0+自检过；**r105 CI logic 已证 14/0 + 自检**。真机 QQ/酷我/酷狗已实测，网易新链/taoge/短链/gcid 真机（老板豁免）。
7. 旧歌单迁移只迁 733 首旧歌单；旧下载/收藏/最近保留在旧文件（M9）；新 App 的 `Data/` 其余为空属预期。真机测试留下的 3 个公开歌单、2 首测试导入与 `M86测试` 夹具**未清理**（老板豁免，清单见 `evidence/v3-M8-6/device/post/cleanup.md`）。


