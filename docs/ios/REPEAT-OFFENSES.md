# 重复错误清单（判不过就写进这里）

> 规则（照「从零到能自己运行的验证循环」四步图的第 4 步）：
>
> 1. **判不过** → 把这条写进本清单（不改判据，不绕闸）；
> 2. **每条再铸成一道闸**：能静态判的写成 lint，能复现的写成回归测试；
> 3. **人只签判据**：人决定"什么算通过"，不参与"修 → 再判"的来回；
> 4. 清单越长，闸越多；同一个现象第二次出现，说明上一道闸没铸对。

| # | 现象（判不过时看到什么） | 根因 | 铸成的闸 | 状态 |
|---|---|---|---|---|
| 1 | 同一个网络超时值出现在 2 个以上文件：8 秒被写 7 遍（6 文件）、20 秒 3 遍、15 秒 3 遍、4 秒 2 遍、3 秒 2 遍 | 没有唯一入口，"同一件事"被抄成多份；调一处忘一处，行为会悄悄漂 | `tools/ios/check_engine_hygiene.py` **R4**（超时数值跨文件重复即红） | ✅ 已铸（2026-12-10） |
| 2 | 浅色主题打开 App 先黑再白（启动图黑、界面白） | 两个颜色源：启动图用会变色的 `Paper`，系统按"手机深色"画；界面被 `preferredColorScheme` 强制浅色 | `check_engine_hygiene.py` **R5**（启动图色名必须 == `Tokens.Palette.splashPaper`，且该 colorset 不许有 appearance 变体） | ✅ 已铸（2026-12-11） |
| 3 | 搜索框的联想面板从屏幕最上面往下滑、盖住搜索框 | 进场用了 `.move(edge: .top)`：先把面板往上挪它自己的高度，于是从屏幕顶开始落 | `check_engine_hygiene.py` **R6**（`SearchTabView` 不许出现 `.move(edge: .top)`） | ✅ 已铸（2026-12-11） |
| 4 | 开屏先出现"白耳机"、再变黑耳机 | 启动图上的 logo 图带了深/浅两套：系统按手机深浅取图，和 App 里选的主题各走各的 | `check_engine_hygiene.py` **R7**（启动图引用的图必须是资产目录里的单变体图） | ✅ 已铸（2026-12-11） |
| 5 | 点 Bilibili「查看全部」进列表时，列表往下滑一下才出现 | 首屏数据填充 `load()` 被 `withAnimation` 包住，等于给"首次出现"加了入场动画 | `check_engine_hygiene.py` **R8**（`BiliChartView.load()` 禁 `withAnimation`；切换动画留给 `apply`/`select`） | ✅ 已铸（2026-12-11） |
| 6 | 二创榜《雨爱》点一下之后封面变了（歌名/歌手也会换） | 榜单行先用榜单那份信息，等解析落地又把展示换成匹配到的歌（`resolved[...]` 覆盖画面） | `check_engine_hygiene.py` **R9**（`BiliChartView` 禁 `resolved[item.id]?.picURL` / `?.name`；展示只认榜单那份） | ✅ 已铸（2026-12-11） |

## 已铸闸的验收口径

| 闸 | 判什么 | 红了怎么办 | 谁能放行 |
|---|---|---|---|
| R1 `playSingle` | 点列表一行必须整列当队列 | 改走 `QueueScope`；确实只能单曲 → 标 `// queue-fallback-ok` 写原因 | 评审看原因 |
| R1b `play(queue: [一首])` | 同上，另一种写法 | 先播它、其余 append → 标 `// queue-first-then-append-ok` | 评审看原因 |
| R2 `searchRanked` | 从候选里挑歌必须走 `TrackSeedResolver` | 改调 `TrackSeedResolver`；只展示 → 进白名单并标 `// search-pool-ok` | 评审看原因 |
| R3 归一化函数 | 不许新增"歌名归一化/相似度" | 用 `NameMatch`；另有语义 → 进 `NORMALIZER_OK_FILES` 并写清是哪个问题 | 评审看原因 |
| R4 超时数值 | 同一个值不许跨 2+ 文件写死 | 引用 `NetTimeouts`（`Services/APIClient.swift` 顶部）；确实要单独值 → 标 `// timeout-dup-ok` | 评审看原因 |
| R5 启动图/开屏颜色 | 启动图（系统画）和开屏（App 画）必须是同一个固定颜色 | 把 colorset 的 dark 变体删掉；开屏改 `splashPaper`；启动图色名与 `splashPaper` 对齐 | 无逃逸口（2026-12-11 老板定：启动图只能固定一种颜色） |
| R6 联想面板进场 | 不许 `.move(edge: .top)`，参照系是搜索框不是屏幕顶 | 改 `.scale(scale:anchor: .top)` 或纯 `.opacity`；确实要整屏滑落 → 标 `// entry-from-screen-top-ok` 写原因 | 评审看原因 |
| R7 启动图上的图 | 必须是资产目录里的单变体图（不许有深/浅两套） | 给启动图单独做一套颜色的 imageset（如 `LaunchMarkSolid`），不要复用带 appearance 变体的图 | 无逃逸口（启动图只能有一套颜色） |
| R8 首屏数据 | `BiliChartView.load()` 不许 `withAnimation` | 首屏直接赋值；切换动画放 `apply` / `select`；确实要入场动画 → 标 `// first-load-animated-ok` 写原因 | 评审看原因 |
| R9 榜单行展示 | 封面/歌名/歌手只认榜单那一份 | 行里直接用 `item.title` / `item.cover` / `subtitle(item)`；解析结果（`resolved`）只用于播放与定位 | 无逃逸口（老板要求"加载出来始终如一"） |

## 已知失败（环境限制，不算判不过；CI 上要真绿）

| 现象 | 为什么 | 谁放行 |
|---|---|---|
| 本机自测 4 条 `✗`：zlib 解压底座 / 裸 deflate / 真实 KRC / 合成 KRC | WSL 里 `.build/swiftcheck/mod` 的 zlib 桩 `init` 失败（`run_mini_assertions.sh` 早就记过） | `tools/dev/verify.sh` 里 `KNOWN_FAIL` 白名单；CI 上必须 0 条 |
| Swift 编译**不可复现**：同一份源码编两次 sha256 不同（`204cffc0` vs `298dc11e`） | 编译器/链接器有非确定性；本机 `-j 16` 并行更明显 | **二进制 sha256 不能当判据**。验收改用：编译通过 + 断言全过 + `nm` 符号表逐行一致（删注释那轮 20125 行 diff=0） |
| WSL 每 15 分钟左右被外部强制关一次（`system.journal corrupted or uncleanly shut down`） | 宿主机内存/电源管理 | 长任务拆开跑；`run-selftest.sh` 加 `-j 16` 后全量编译 51 秒，能在窗口内跑完 |
| GitHub Actions 的 macOS runner 偶发卡在「检出代码」40+ 分钟（timeout 都不生效） | runner 池故障 | 等它自己超时或重推；这期间改用本地判据（编译+断言+符号表），截图证据挂起 |

## 闸自身的缺陷（发现即记，别让它假装在守）

| # | 缺陷 | 影响 | 处理 |
|---|---|---|---|
| G1 | `.build/swiftcheck/run-selftest.sh` 的退出码恒为 1：它 `grep "FAIL"`，但日志里用的是 `✗`，grep 永远匹配不到 → 最后一条命令失败 → exit 1 | 这道"闸"红绿都不代表测试结果，谁拿它当判据都会被骗 | `tools/dev/verify.sh` 不再用它的退出码，自己解析日志：编译必须 `BUILD_EXIT=0`，`✗` 只放行白名单 |
| G2 | 两个验证进程同时跑会互相踩：`run-selftest.sh` 每次 `rm -rf selftest-flat` 重建，另一个进程报 `input file ... was modified during the build` | 并行跑验证会得到假失败 | 一次只跑一个验证；`verify.sh` 开头不加锁（暂以流程约束） |
| G3 | 日志合并导致失败计数翻倍：`run-selftest.sh` 的 `tail -4` 和程序全文各出现一遍 `✗`，4 条被数成 8 条 | 数字失真，看起来"变差了" | `verify.sh` 用 `sort -u` 去重；`evidence.py` 用 set 去重 |

## 待铸（还没变成闸的）

- **两套判据**：本机 `tools/dev/verify.sh` 和 CI `.github/workflows/ios-ipa.yml` 的
  logic-tests 各有一份"lint → 测试"命令。CI 跑在 macOS、用真 Compression；本机 WSL 用
  `.build/swiftcheck/mod` 桩。现在两边靠注释约束"同一份文件清单"，没有机制保证不漂。
  下一步：让 CI 直接调 `verify.sh`（加环境分支），或反过来本机调 CI 的步骤。
- 识曲页"只播这一首"曾经绕过队列口径（已在 R1 覆盖，但**没有回归测试**证明它不会复发）。
- 视图层重复拼「播放全部 / 随机 / 本页搜索 / 计数」9 个页面（`docs/ios/ONE-ENGINE.md` §五），属界面重复，暂无法静态判。
