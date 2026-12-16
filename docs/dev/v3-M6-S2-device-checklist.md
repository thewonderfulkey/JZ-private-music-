# M6 片 2 真机走查清单（Banner / 网易 / B 站 / 我的歌单 + 10 模块收口）

> 状态：**v1.1 真机执行完成 + 独立裁判 PASS（2026-12-16）**——v1.0（2026-12-15）定稿的清单已按真机实测跑完：**D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS**；可选 D16b（Reduce Motion）未做、登记缺口；证据 `manifest.json`（`device/discover-s2` **77 checks 全 true**）已生成，独立裁判 `judge-s2.md` **PASS（MUST_FIX 无）**。真机执行顺序、新增发现与判据更正见 **§8**。
> 目标：按 `docs/dev/v3-M6-plan.md` §0.2 E1–E8、§1.1 S2-1~S2-12，用一台真机把必须真机的条目逐条取证。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = S2 最终代码 `71e212c8` 的 CI 未签名包（`evidence/v3-M6/ipa/JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`，CI run #60），全能签签名后安装（**版本仍 2.5.0 (1)**；保留 S1 收尾后的数据）。
> 设备操作串行：全部 `--lease lead-mtc`；同一时间只跑一个 mtc_runner；每轮先 `device_kill_app.py`。
> **离线轮（D15a/D15b/[D15c/D15d]）**：本机 iPhone 一开飞行模式就断 USB（usbmux `[]`），由机主手动操作+录屏；Agent 负责 USB 在线时的清/改缓存、拍快照、抽帧 OCR 核对（`discover_manual_verify.py`）。开飞行后**等 10 秒**再开 App；录屏前不要在线打开 App；走查期间开勿扰/关通知横幅。
> **证据目录**：同一 `evidence/v3-M6/` 续写（S1 的 `pre/d1..d11/post/source` **不动**）；S2 轮次 `device/discover/{s2_pre,s2-source,d12,d13a,d13b,d13c,d14a,d14b,d15a,d15b,[d15c],[d15d],d16,[d16b],d17,d18,s2_cleanup,s2_post}`；manifest `criteria` 保留 `device/discover`（S1）+ 新增 `device/discover-s2`（+ 可选 `g23-identity-drill.log`）；S1 关键文件归档 `evidence/v3-M6/s1-archive/`（真机前做）。
> **时间链**：S1 轮次早于 S2 commit，只作跨片回归/S1 不退化证据，**不作 S2 时间链**；S2 时间链 = S2 日志/CI/S2 轮次 `captured_at`/mtime ≥ S2 `git.commit_time`。
> **真机 vs 模拟器分工**：真机按本清单（OCR/截图/快照/源对照）；Demo 环境变量场景（`JZ_DISCOVER_FAIL=all`/`JZ_DISCOVER_STALE=1`/`JZ_DISCOVER_BILI_UNRESOLVED=1`/`JZ_DISCOVER_BANNER_SINGLE=1`/`JZ_DISCOVER_FAIL_ONCE=...`）由 `DiscoverUITests`（37 条：S1 16 条更新 + S2 21 条新增）与 `swift test`（790 条，基线 790）覆盖，作为真机的互补证据（见 §6）。

## 0 准备（真机阶段；USB 在线）

```powershell
# 0) 取 S2 最终包（CI 四 job 全绿）→ 签名 → 安装（保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha 71e212c8 --round v3-M6 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M6/ipa/<ipa 文件名>" --out build/signed

# 1) S2 基线快照（S1 CLEANUP 后应无 Discover/Images/URL 缓存；记录收藏/最近/搜索/旧版）
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/s2_pre/snapshot.json
# 若 s2_pre 里缓存非空：先清测试缓存再拍一次
py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json evidence/v3-M6/device/discover/s2_pre/clean-cache.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/s2_pre/snapshot.json

# 2) 源快照（只读一次；7 GET 顺序、不重试；输出 s2-source/）
py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/s2-source `
  --sources neteaseHot,neteasePlaylists,banner,biliHot,biliCreation
# 可选（D13b 打开某网易歌单后；+1 GET）：
# py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/s2-source `
#   --sources neteaseDetail --netease-playlist-id <id>

# 3) 场景执行模板
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/<轮> `
  --case M6_DISC_<轮> --lease lead-mtc --steps tools/dev/scenarios/mtc/<场景>.json
# 每轮后拍快照（按各轮表）
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/<轮>/snapshot.json
```

> 基线：`favorites = ["你比从前快乐"]`、最近 0、搜索历史 0、外观 system、旧版 `downloads.json` / `Download/Music`（688 首或既有基线）不变；`Library/Caches/{Discover,Images}` 空、URLSession `Cache.db*` 不存在。走查只碰 `Library/Caches/Discover`、`Library/Caches/Images`、最近播放、搜索历史、收藏（D14 临时 +1 后复原）、外观/Reduce Motion；**不动旧版数据**。
> 数据预算：`s2-source` 共 7 GET（网易 3 + B 站 4；B 站 all_period→music_list 必须 2 步）+ 可选 1；**同一窗口只跑一次、不重试、不并发**；遇 429/403/验证码立即停并如实记录，由主 Agent 决定下一窗口重跑（不静默降级）。
> 勿扰：D13/D14 播放、D15 录屏、D16 轮播、D17/D18 期间关通知横幅（S1 曾因 10086 短信横幅 OCR 误判）。

## 1 轮次总表（必选 + 可选）

| 顺序 | 轮次目录 | 形式 | 目的 / FR | 前置 | 场景 | 机器判据（OCR/步骤） | 快照 / 对照 / 截图 | 诚实限制 |
|---|---|---|---|---|---|---|---|---|
| 0 | `s2_pre` | 快照 | 基线；确认无 S2 缓存 | 在线 | — | — | `s2_pre/snapshot.json`：discover/images/url_cache 不存在；fav/legacy 记录 | — |
| 0.5 | `s2-source` | 只读 7 请求 | 源真值（FR-HOME-006/009/010） | 在线 | — | — | `s2-source/{neteaseHot,neteasePlaylists,banner,biliHot,biliCreation}-{raw,meta}.json` + `snapshot-summary.json` | 失败如实记录；不重试 |
| 1（**实际在 cleanup 后**，见 §8） | `d15a` | 机主手动录屏 | S2-1/3/4/7：无缓存失败行/隐藏、无假数据；Banner/B 站/我的歌单不出现；网易热歌失败行；**网易子行失败行（紧跟 `playlistSquare` 失败行）**+重试+×关闭 | cleanup 后缓存空（与 `s2_pre` 一致） | 手动（§2） | `manual_verify`：expect `发现`、`搜索歌曲`、`网络不可用`、`重试`、`网易歌单暂时取不到`；`--vanish 网易歌单暂时取不到 --keep-after 网络不可用`（点 × 后该行消失、其他失败行仍在）；forbid `Bilibili`、`我的歌单`、`猜你喜欢`、`编辑精选`、`酷我热歌榜`、`最新单曲`、`歌手大全`、`歌单广场`、`网易热歌`；截图人工核对 Banner 无假图/B 站无块 | `d15a/manual-report.json`、`d15a/manifest.json`（17 条）、`d15a/snapshot.json`（缓存仍空、数据/旧版与 pre 一致）、帧 PNG | 子行失败文案含「网易歌单暂时取不到」→ 不 forbid `网易歌单`；关闭按钮可见为 **×**（a11y「关闭这一行」不是可见文字，见 §8 发现 1）；Banner 标题动态；`s2_pre` 已清 0 |
| 2 | `d12` | 自动 | S2-1/2/3/4/8：在线首载 7 可见模块（Banner/歌手/最新/酷我/网易热歌/B 站/广场+网易子行），顺序/来源/真实数据/缓存 | 缓存空；在线 | `M6_DISC_D12.json` | `发现`/`搜索歌曲`/`歌手大全`/`酷我歌手`；forbid `我的歌单`/`猜你喜欢`/`编辑精选`/`最近播放`/`网络不可用`/`刚才没刷新成功`；scroll→`最新单曲`+`酷我每日新歌`；→`酷我热歌榜`+`酷我官方榜`；→`网易热歌榜`+`网易官方榜`；→`Bilibili全站音乐榜`+`查看全部`；→`歌单广场`+`酷我歌单`；顶部截图人工核对 Banner 在 歌手大全 之上、真图/标题 | `d12/snapshot.json`：7 section 今日；banner≥1/artists30/new100/kuwo100/netease100/bili≥20/square30；`square-netease-p1` 30；`bili-periods-hot`+`bili-chart-<id>`+`section-bilibiliChart` 对齐；images>0；**url_cache=false**；fav/legacy/recent0/search0 未动；`source-compare-{neteaseHot,neteasePlaylists,banner}.json`；截图顶/中/底/各模块/子行 | 现场条数按接口/快照记录（不硬编码 20/30/100）；子行无 section 标题 → 以快照+截图为准；Banner 若仅 1 张，D16 见限制 |
| 3 | `d13a` | 自动 | S2-2：网易热歌整页 100 首/官方 rank/本页搜索/整列队列/定位/播放全部/随机 | 缓存已热 | `M6_DISC_D13A.json` | 网易热歌 `查看全部` → `共 100 首`/`网易官方榜`/`播放全部`/`随机`/`定位`；`tap_row` 第 5 行 → 播放页 `expect_var`；`播放列表`→`来自榜单`+`expect_var`；本页搜索 `zzzx`→`没有匹配`+`筛选后`；forbid `网络不可用`；截图（页/播放页/队列/搜索） | `d13a/snapshot.json`：`section-neteaseHot` sha==d12（零重取）；recent≥1；search==pre；fav==pre；截图 | rank 数字 OCR 不稳 → 源对照+缓存+截图；队列精确 100 行由 UI/单测钉；`共 100 首` 按现场（若接口 <100 记录并调整） |
| 4 | `d13b` | 自动 | S2-3：网易歌单详情（头图/名称/创建者/首数/已载入/播放量/播放全部/随机/定位/本页搜索/心形）| 缓存已热 | `M6_DISC_D13B.json` | 首页 `歌单广场` 下方网易子行点第 1 张卡（`tap_row` region；TBD 校准）→ `播放全部`/`随机`/`定位`/`首`/`网易歌单`；`播放全部`→`来自歌单`；`定位`；本页搜索 `zzzx`→`没有匹配`；forbid `网络不可用`；截图 | `d13b/snapshot.json`：`netease-playlist-<id>` 今日、1–100 首；recent≥1；search==pre；fav==pre；截图头图/动作/队列/定位/搜索 | TBD 校准：子行卡片带 y 区间；`已载入 N 首 / 共 M 首` 仅 `total>已载入` 时出现、`X 次播放` 仅 `playCount>0` 时出现（现场可能不显示，截图为准）；心形可选（坐标/UI 覆盖） |
| 5 | `d13c` | 自动 | S2-3：广场来源切换（酷我↔网易、网易 30 卡、无排序 chips、meta/底文案、点卡进详情、酷我可热/最新）| 缓存已热 | `M6_DISC_D13C.json` | 广场 `酷我`/`网易`/`热门`/`最新`；切 `网易` → `网易歌单`+`张`、无 `曲风`、无 `没有更多了`；滚到底 → `已显示` + `网易歌单`（底）；回顶点卡→详情 `网易歌单`/`播放全部`；返回切 `酷我`→`热门`/`最新`；截图酷我/网易/底/详情 | `d13c/snapshot.json`：`square-netease-p1` sha==d12；`section-playlistSquare` sha==d12；recent≥1；search/fav 未变；截图 | 「无排序 chips」以截图为准（`热门/最新` 可能出现在歌单名，不用 OCR forbid）；网易无分页/无「没有更多了」；`已显示 30 张 · 网易歌单` 在底部（`discover.square.netease.end`） |
| 6 | `d14a` | 自动 | S2-4/5：B 站整页（热歌/二创、往期按期/切期、官方 rank、热度、播放全部/随机/本页搜索/定位/心形）| 缓存已热 | `M6_DISC_D14A.json` | 进 B 站整页 `热歌榜`/`二创榜`/`往期`/`播放全部`/`随机`/`定位`；forbid `网络不可用`；切 `二创榜`（`共 `）→`往期` sheet（`往期期数`）→选第 2 行（跳过 `年` 分组头）→切回热歌；`播放全部`→`来自榜单`；本页搜索 `zzzx`→`没有匹配`；`定位`；末尾坐标点心形（`d14a-heart-on`）→ 截图 | `d14a/snapshot.json`：`bili-periods-hot/creation`、`bili-chart-<hot>/<creation>/<older>` ≥3 个 chart 缓存、`section-bilibiliChart` sha==d12；recent≥1；search==pre；**fav == pre+1（含 B 站行标题）**；`source-compare-biliHot/biliCreation.json`；截图热歌/二创/sheet/切期/队列/搜索/定位/心形 | 往期期号/条数 OCR 不稳 → 缓存+截图；心形坐标需 PROBE 校准（`x≈0.93, y≈0.36` TBD；`discover.bili.row.favorite`）；`共 N 首` 按现场（全站 20/二创 30）；切期选二创旧期（列表 ID 与热歌奇偶错开，`bili-chart-*` 不撞） |
| 7 | `d14b` | 自动（长） | **S2-6（FR-HOME-009）**：行/播放页/队列/MiniPlayer 歌名/歌手/封面逐字段；解析不回写；整列队列；不写搜索历史；封面不「先对后错」 | 缓存已热；D14a 已建二创缓存与收藏 +1 | `M6_DISC_D14B.json` | 进 B 站整页 → 先坐标取消心形（恢复收藏）→ `二创榜` → `scan_rows`（tag `BILI`，`max_rows` 5，`cover_series` [2.5,4,7]，`cover_threshold` 0.75，skip 表头/芯片）；每行 打开=标题=歌手=封面全过；`tap_row` 1 行→`expect_var` 播放页（`player.title/artist` OCR）；`播放列表`→`来自榜单`+`expect_var`；关队列/播放器；`expect_var` MiniPlayer region；forbid `网络不可用`；截图 | `d14b/snapshot.json`：search==pre（E7：解析/播放不写历史）；recent≥1；**fav==pre**（心形已复原）；section sha==d12；`d14b/bili-identity.json`（rows_checked≥3、cover_scored_rows≥2、title/singer/cover、flip_count=0、queue 来自榜单+当前项、mini 标题）；`d14b/cache-bili-chart.json`；截图/行封面/播放页各时刻 | 雨爱当前期是否在场按现场记录（`historical_sample_present`）；行封面须有（`cover_scored_rows≥2`，不足则加扫行/换热歌榜）；`player.cover` 已接 `RemoteImage`（封面比对有效）；队列精确行数由 UI/单测；解析失败行/提示真机难触发 → UI `testBilibiliUnresolvedSeedKeepsRowAndMessage` + 单测；「解析结果」真机不可见 → 「行=播放页=封面时间序列 + G23/单测」链式证明 |
| 8（**实际在 D18 后、cleanup 前**，见 §8） | `d15b` | 机主手动录屏 | S2-1/3/4：有缓存刷新失败 → 旧 Banner/网易热歌/B 站/子行保留 + `刚才没刷新成功`；不写缓存；子行 stale 无 ×关闭 | 缓存已热（D12–D14）；在线拍 `before.json` | 手动（§2） | `manual_verify`：expect `刚才没刷新成功`、`Bilibili全站音乐榜`、`网易热歌榜`、`歌单广场`、`歌手大全`、`酷我热歌榜`；forbid `网络不可用`、`我的歌单`、`网易歌单暂时取不到`（stale 不是无缓存失败行；stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖） | `d15b/before.json`、`d15b/snapshot.json`：7 section sha 前后相等；detail/bili 缓存文件集+sha 不变；fav/recent/search/legacy 不变；`manual-report.json`、帧 PNG | 提示行每块一条，OCR 命中≥1+截图逐块核对；离线 10 秒规则；该轮实际在 D18 后做，before/snapshot 数据同为 recent=35/search=1（轮内不搜索/不播放）；stale 子行只 `discover.neteasePlaylist.notice`+重试，无 × |
| 9 | `d16` | 自动 | S2-1：Banner 真图/标题/4s 轮播（>1 张）/点卡→网易歌单详情；缓存稳定 | 在线；缓存已热（D12–D14 后） | `M6_DISC_D16.json` | 冷启/回顶 → 截图 A → `sleep 5200` → 截图 B → 坐标点 Banner 卡（`(0.5, 0.22)` TBD 校准；`discover.banner.card`）→ 详情 `播放全部`/`随机`/`首`/`网易歌单`；返回；forbid `网络不可用`/`刚才没刷新成功`；截图 | `d16/snapshot.json`：7 section sha==d12；`netease-playlist-*` 存在（点卡详情缓存）；fav/search 未变；`d16/banner-rotation.json`（区域差分：banner_count≥2→changed=true；==1→单张不轮播）；`d16/banner-identity.json`（cache vs 源：count/title/imageURL/playlistID）；截图 A/B/详情 | 轮播只证「自动切换发生」，4s 精确周期由 `BannerRulesTests` + UI `testBannerAutoAdvancesAndSingleStays`；现场仅 1 张 → 不可观测（诚实登记）；Banner 区域/点卡坐标 PROBE 校准 |
| 10 | `d16b`（可选） | 机主开关 + 自动 | S2-1：Reduce Motion 不自动位移 | 在线；缓存已热；D16 后 | `M6_DISC_D16B.json` | 机主：设置→辅助功能→动态效果→减弱动态效果 开；Agent 冷启→回顶→截图 A→sleep 5200→截图 B；关 Reduce Motion 恢复 | `d16b/banner-rotation.json`（`reduce_motion=true`、`changed=false`、`banner_count≥2`）；`d16b/snapshot.json`（section sha==d12；fav/search 不变）；截图 A/B | 不做则登记：由 `BannerRulesTests.shouldAutoAdvance` + 代码 `accessibilityReduceMotion` + UI 覆盖（真机未验） |
| 11 | `d17` | 自动 | S2-7/8：D-09 顺序（搜索→Banner→歌手→最近→[我的歌单隐]→最新→酷我→网易→B 站→广场）；我的歌单不出现；同日零请求 | 缓存已热；recent≥1（D13/D14 已播） | `M6_DISC_D17.json` | 顶截图（搜索/Banner/歌手/最近）；按序 `scroll_to`：`d17-order-artists`→`d17-order-recent`→`d17-order-new`→`d17-order-kuwoHot`→`d17-order-neteaseHot`→`d17-order-bilibili`→`d17-order-square`（每步 expect 标题/来源+截图）；`d17-recent-module`；forbid `我的歌单`/`猜你喜欢`/`编辑精选`（top/mid/bottom）；底截图 | `d17/snapshot.json`：7 section sha==d12（同日零请求）；recent>0；无 `section-myPlaylists`/`myPlaylists`；fav==pre；search==pre；截图顶/各模块/底 | `scroll_to` 单调向下 ⇒ 顺序判据；Banner/最近位置以顶段截图+OCR/人工核对；「我的歌单」无 loader 不出现（非隐藏策略，无 `discover.section.myPlaylists`）；FR-HOME-012 导入后 = S 级缺口 |
| 12 | `d18` | 自动 | S2-9：深色下新模块可读；五 Tab；收藏/最近/播放页/设置回归；搜索入口+键盘；外观复原 | 在线/缓存已热 | `M6_DISC_D18.json` | 设置→外观→`深色`→发现：截图顶/中（Banner/网易热歌/B 站可读）；`收藏`（`我喜欢的音乐`+`你比从前快乐`）、`识曲`、`下载`、`设置`；外观→`跟随系统`；发现→搜索入口→键盘在→`type love`→`搜索`→`合并`（状态行小字低对比，判据加 region `[0.0,0.25,1.0,0.30]` 放大 OCR）；回发现 | `d18/snapshot.json`：appearance==system；fav==pre；search≥1；recent≥1；legacy==pre；截图深色顶/中/五 Tab/收藏/搜索键盘/恢复浅色 | 深色只走发现+新详情+相邻面冒烟；AX/VoiceOver 全量留 M9；搜索 `love` 结果条数不作硬判；`合并` 在离线会变失败行 → 本轮回在线；UI `testDarkAppearanceDiscoverS2Readable` 互补 |
| 13 | `d15c`（可选，**已做**） | 机主短录屏 | S2-3/4：单源无缓存失败隐藏（B 站模块不出现，其他模块正常）；网易子行失败行+`重试`+×关闭 | 缓存已热（D18 后）；定向清缓存 | 手动（§3） | `manual_verify`：expect `酷我热歌榜`、`网易歌单暂时取不到`、`重试`；`--vanish 网易歌单暂时取不到 --keep-after 歌单广场`（点 × 后失败行消失、酷我歌单广场仍在）；forbid `Bilibili`、`我的歌单`、`猜你喜欢` | `d15c/before.json`、`d15c/snapshot.json`：`section-bilibiliChart` **不存在**（B 站隐藏）、`bili-periods-*`/`bili-chart-*`/`square-netease-p1` 仍不存在（失败不写缓存）；`section-playlistSquare` 仍在；fav==pre、recent/search 与最近快照（D18=recent 35/search 1）一致、legacy==pre；`d15c/remove-cache.json`；`manual-report.json`、帧 PNG | 单源失败 = 断网+定向清该源缓存（其他源缓存保留），不是真屏蔽上游；关闭按钮可见为 **×**（a11y「关闭这一行」），用 vanish/keep-after 验关闭生效（见 §8 发现 1） |
| 14 | `d15d`（可选） | 机主短录屏 | S2-5：B 站整页无缓存失败+重试 | 在线；清 `bili-*` 保留 `section-bilibiliChart` | 手动（§3） | `manual_verify`：expect `Bilibili全站音乐榜`、`网络不可用`、`重试`；forbid `我的歌单`、`来自榜单`、`播放全部` | `d15d/before.json`、`d15d/snapshot.json`：`bili-*` 仍不存在；section 仍在；fav==pre、recent/search 与最近快照（D16/D17/D18）一致、legacy==pre；`manual-report.json`、帧 PNG | 失败文案按 `FailureCopy`（离线 → `网络不可用，等网恢复后重试`）；不做则登记，UI `testBilibiliPageFailureRetries` + 单测覆盖 |
| 15 | `s2_cleanup` | 自动 | 复原：清最近/搜索历史；清缓存；外观/Reduce Motion 复原 | D18 后（若 D16b 开了 Reduce Motion 先关）；在线 | `M6_DISC_S2_CLEANUP.json` + `--clean-cache` | 最近页→`清空`→`清空最近播放`→`还没有播放记录`；设置→搜索历史→`确认清空`→`0条`/`0首`；发现；回桌面 | `s2_cleanup/manifest.json`；`s2_cleanup/clean-cache.json`（删 Discover/Images/Cache.db*）；`s2_post/snapshot.json`：discover/images/url_cache 空、recent 0、search 0、fav==s2_pre、legacy==s2_pre、appearance system | 若 `s2_pre` 与 S1 post 不一致，记录实际基线 |
| — | `probe2`（可选） | 自动 | 校准新模块坐标/滚动停靠/Banner 卡/心形/往期 sheet/来源 chip/子行卡片带 | D12 后（缓存热） | `M6_DISC_S2_PROBE.json` | 无判据/只截图；点位记 `probe2/NOTES.md` | 截图 | 不记判据；点位写进 D13–D18 场景校准 |

> `evidence_v3.py` 的 `device/discover-s2` 必选轮最小条数：d12 8 / d13a 8 / d13b 8 / d13c 8 / d14a 10 / d14b 8 / d15a 8 / d15b 8 / d16 8 / d17 10 / d18 10 / s2_cleanup 4；可选轮 d15c 8 / d15d 6 / d16b 2 / probe2 0；S2 截图 ≥ 50 张。**场景 `--case`：`M6_DISC_D12`、`M6_DISC_D13A`…；`tap_row` 的 `var`/`scan_rows` 的 `tag` 与清单一致（D14b tag=`BILI`，固定结果 id：`d14b-tap-row`、`d14b-player-title`、`d14b-queue-origin`、`d14b-queue-title`、`d14b-mini-title`；D17 固定：`d17-order-artists/recent/new/kuwoHot/neteaseHot/bilibili/square`、`d17-recent-module`、`d17-no-myplaylists/guess/editor`）。**

## 2 手动轮（D15a / D15b；必选，机主录屏）

> 关键词必须与下表一致（`evidence_v3` 逐条检查 `manual.expect:*`/`manual.forbid:*`/`manual.vanish:*`/`manual.keep_after:*` 结果 id）；改关键词要同步 `evidence_v3.py`。
> **子行关闭按钮更正（2026-12-16 真机发现）**：失败行最右是 **× 图标**，`关闭这一行` 只是无障碍文案（a11y label），屏幕上没有这四个字 → **不能 OCR expect/forbid**。关闭生效改用 `--vanish 网易歌单暂时取不到 --keep-after <仍在的元素>` 验证（先出现、之后至少 2 帧消失、且不是滚走）；stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖。

### D15a 离线无缓存（全失败：Banner/B 站/我的歌单隐藏、内容模块失败行、**网易子行失败行**）
1. **Agent（USB 在线）**：确认缓存为空、最近/搜索为 0（本轮实际在 cleanup 后做，与 `s2_pre` 一致）；`device_kill_app.py`；**不要在线打开 App**；拍 `d15a/before.json`；通知机主。
2. **机主**：开飞行模式 → **等 10 秒** → 开始录屏 → 冷启 App → 等 8 秒 → 慢滑到底（看各块失败行）→ 点网易子行失败行最右的 **×**（不是重试）→ 该行消失 → **原地停 3 秒** → 慢滑回顶 → 停止录屏 → 关飞行 → 录屏发群（存 `evidence/v3-M6/device/discover/manual/D15A.mov`）。
3. **Agent**：
   ```powershell
   py -3.14 tools/dev/discover_manual_verify.py `
     --video evidence/v3-M6/device/discover/manual/D15A.mov `
     --outdir evidence/v3-M6/device/discover/d15a `
     --report-json evidence/v3-M6/device/discover/d15a/manual-report.json `
     --manifest-json evidence/v3-M6/device/discover/d15a/manifest.json `
     --case M6_DISC_S2_D15A `
     --expect 发现 --expect 搜索歌曲 --expect 网络不可用 --expect 重试 `
     --expect 网易歌单暂时取不到 `
     --forbid Bilibili --forbid 我的歌单 --forbid 猜你喜欢 --forbid 编辑精选 `
     --forbid 酷我热歌榜 --forbid 最新单曲 --forbid 歌手大全 --forbid 歌单广场 --forbid 网易热歌 `
     --vanish 网易歌单暂时取不到 --keep-after 网络不可用
   py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d15a/snapshot.json
   ```
   - 期望（真实断网无缓存）：Banner 隐藏（无假图/无占位）、B 站模块隐藏（无 `Bilibili` 文本/无块）、我的歌单不出现；歌手/最新/酷我/网易热歌/歌单广场失败行（无标题、`网络不可用，等网恢复后重试` + `重试`）；**网易子行失败行紧跟 `playlistSquare` 失败行后**：`网易歌单暂时取不到：网络不可用，等网恢复后重试` + `重试` + **×**（`discover.failure.neteasePlaylists` / `.neteasePlaylist.retry` / `.neteasePlaylist.close`，无 `discover.section.*` 包裹）。截图/录屏人工核对每块；点 × 后整块消失、其他失败行仍在（`vanish` + `keep_after`）。
   - `evidence_v3` 检查：`d15a_no_cache_written`、`d15a_data_unchanged`、`d15a_subrow_failure_row`（`manual.expect:网易歌单暂时取不到` + `manual.expect:重试` + `manual.vanish:网易歌单暂时取不到` + `manual.keep_after:网络不可用` + `manual.forbid:Bilibili` + `manual.forbid:网易热歌`）。
   - 注意：`网易热歌` 不出现（失败行无标题）；`网易歌单` 会出现在子行失败文案中 → 不 forbid；`s2_pre` 已清 0。

### D15b 离线刷新失败（有缓存：旧块保留 + `刚才没刷新成功`；子行 stale 无 ×）
1. **Agent（USB 在线）**：确认缓存已热（D12–D14 后）；`device_kill_app.py`；拉起 App 停发现页顶；拍 `d15b/before.json`；通知机主。
2. **机主**：开飞行 → App 停发现页顶 → 下拉刷新 → 等 8 秒 → 慢滑看 Banner/网易热歌/B 站/子行/酷我 → 停止录屏 → 关飞行 → 录屏发群 `manual/D15B.mov`。
3. **Agent**：`discover_manual_verify.py`（`--outdir d15b --case M6_DISC_S2_D15B`）：
   ```powershell
   py -3.14 tools/dev/discover_manual_verify.py `
     --video evidence/v3-M6/device/discover/manual/D15B.mov `
     --outdir evidence/v3-M6/device/discover/d15b `
     --report-json evidence/v3-M6/device/discover/d15b/manual-report.json `
     --manifest-json evidence/v3-M6/device/discover/d15b/manifest.json `
     --case M6_DISC_S2_D15B `
     --expect 刚才没刷新成功 --expect Bilibili全站音乐榜 --expect 网易热歌榜 `
     --expect 歌单广场 --expect 歌手大全 --expect 酷我热歌榜 `
     --forbid 网络不可用 --forbid 我的歌单 --forbid 网易歌单暂时取不到
   py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d15b/snapshot.json
   ```
   - 期望：8 section 旧内容 + 子行旧内容（8 卡）+ `discover.notice.<id>`/`discover.neteasePlaylist.notice` = `刚才没刷新成功，先显示上次的内容`；无 `网络不可用`、无 failure/skeleton、子行无 ×（帧人工核对 + UI 用例）；B 站/网易热歌/酷我/广场/歌手/Banner 旧块均在。
   - `evidence_v3` 检查：`d15b_sections_not_rewritten`、`d15b_detail_caches_intact`、`d15b_data_unchanged`、`d15b_stale_notice`（expect `刚才没刷新成功`/`Bilibili全站音乐榜`；forbid `网络不可用`/`网易歌单暂时取不到`）。
4. 注意：该轮实际在 D18 后做（before/snapshot 数据同为 recent=35/search=1），轮内不搜索/不播放；提示行每块一条，录屏逐块人工核对。

## 3 可选轮（机主配合则做；不做登记缺口）

### D15c 单源无缓存失败：B 站模块隐藏 + 网易子行失败/×关闭（可选；已做）
1. **Agent（在线、缓存热）**：
   ```powershell
   # 删 section-bilibiliChart.json + bili-periods-*/bili-chart-* + square-netease-p1；保留 section-playlistSquare.json / section-kuwoHot.json 等
   # 注：按实际顺序 D15d 已先删 bili-*；此步幂等，实际本次只删 section-bilibiliChart + square-netease-p1（见 d15c/remove-cache.json）
   py -3.14 tools/dev/device_discover_evidence.py --remove-cache-prefix section-bilibiliChart --remove-cache-prefix bili- --remove-cache-prefix square-netease `
     --report-json evidence/v3-M6/device/discover/d15c/remove-cache.json
   py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d15c/before.json
   ```
2. **机主**：开飞行 → 等 10s → 录屏 → 冷启 App → 等 8s → 慢滑：酷我/歌手/最新等来自缓存正常；`Bilibili全站音乐榜` 不出现；滑到 `歌单广场`：酷我卡片在，网易子行失败行（`网易歌单暂时取不到：网络不可用，等网恢复后重试` + `重试` + 最右 **×**）→ 点 **×** → 子行消失 → 原地停 3 秒 → 回顶 → 停录屏 → 关飞行 → 发群 `manual/D15C.mov`。
3. **Agent**：
   ```powershell
   py -3.14 tools/dev/discover_manual_verify.py --video evidence/v3-M6/device/discover/manual/D15C.mov `
     --outdir evidence/v3-M6/device/discover/d15c --report-json evidence/v3-M6/device/discover/d15c/manual-report.json `
     --manifest-json evidence/v3-M6/device/discover/d15c/manifest.json --case M6_DISC_S2_D15C `
     --expect 酷我热歌榜 --expect 网易歌单暂时取不到 --expect 重试 `
     --forbid Bilibili --forbid 我的歌单 --forbid 猜你喜欢 `
     --vanish 网易歌单暂时取不到 --keep-after 歌单广场
   py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d15c/snapshot.json
   ```
   检查（`evidence_v3`）：`d15c_no_fake_cache`（`section-bilibiliChart` 仍不存在、`section-playlistSquare` 仍在、无 `bili-*`/`square-netease-p1`）、`d15c_subrow_close`（expect `酷我热歌榜`/`网易歌单暂时取不到`/`重试` + vanish `网易歌单暂时取不到` + keep-after `歌单广场`；forbid `Bilibili`/`我的歌单`/`猜你喜欢`）、`d15c_data_unchanged`。

### D15d B 站整页失败+重试（可选；已做）
1. **Agent（在线、缓存热）**：`--remove-cache-prefix bili-`（仅删 `bili-periods-*`/`bili-chart-*`，保留 `section-bilibiliChart.json`）→ 拍 `d15d/before.json`。
2. **机主**：开飞行 → 录屏 → 冷启 App → 发现页 B 站模块可见（来自 section 缓存）→ 点 `查看全部` → 整页失败（标题/meta `Bilibili全站音乐榜`、`网络不可用，等网恢复后重试` + `重试`，无行、无 `播放全部`/`来自榜单`）→ 点 `重试`（仍失败）→ 返回 → 停录屏 → 关飞行 → 发群 `manual/D15D.mov`。
3. **Agent**：`discover_manual_verify.py --video evidence/v3-M6/device/discover/manual/D15D.mov --outdir evidence/v3-M6/device/discover/d15d --report-json .../manual-report.json --manifest-json .../manifest.json --case M6_DISC_S2_D15D --expect Bilibili全站音乐榜 --expect 网络不可用 --expect 重试 --forbid 我的歌单 --forbid 来自榜单 --forbid 播放全部`；拍 `d15d/snapshot.json`。
   检查（`evidence_v3`）：`d15d_no_fake_cache`（`bili-*` 仍不存在、section 仍在）、`d15d_page_failure`（expect `重试`/`Bilibili全站音乐榜`；forbid `我的歌单`/`来自榜单`/`播放全部`）、`d15d_data_unchanged`。

### D16b Reduce Motion（可选；**本轮未做，登记缺口**）
1. 机主：设置 → 辅助功能 → 动态效果 → **减弱动态效果 开**。
2. Agent：跑 `M6_DISC_D16B.json`；拍 `d16b/snapshot.json`；生成：
   ```powershell
   py -3.14 tools/dev/device_discover_evidence.py --banner-rotation-json evidence/v3-M6/device/discover/d16b/banner-rotation.json `
     --shot-a evidence/v3-M6/device/discover/d16b/m6-d16b-01-banner-a.png `
     --shot-b evidence/v3-M6/device/discover/d16b/m6-d16b-02-banner-b.png `
     --banner-count <d12 banner 数> --reduce-motion
   ```
3. 机主恢复 Reduce Motion 关；`evidence_v3` 检查 `d16b_banner_rotation`（`ok=true`、`changed=false`、`reduce_motion=true`、`banner_count>=2`）。
   - **本轮实际未做**（老板选 B 方案：只做 D15d/D15c/D15a；`manifest.device/discover-s2.optional_rounds.skipped=["d16b"]`）→ 真机未验；由 `BannerRulesTests.shouldAutoAdvance` + 代码 `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖，登记诚实缺口。

## 4 自动轮命令与对照文件（每轮落地）

```powershell
# D12（在线首载；缓存空）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d12 --case M6_DISC_D12 --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D12.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d12/snapshot.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/section-neteaseHot.json > evidence/v3-M6/device/discover/d12/cache-section-neteaseHot.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/square-netease-p1.json > evidence/v3-M6/device/discover/d12/cache-square-netease-p1.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/section-banner.json > evidence/v3-M6/device/discover/d12/cache-section-banner.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d12/source-compare-neteaseHot.json --kind neteaseHot --source-raw evidence/v3-M6/device/discover/s2-source/neteaseHot-raw.json --cache-file evidence/v3-M6/device/discover/d12/cache-section-neteaseHot.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d12/source-compare-neteasePlaylists.json --kind neteasePlaylists --source-raw evidence/v3-M6/device/discover/s2-source/neteasePlaylists-raw.json --cache-file evidence/v3-M6/device/discover/d12/cache-square-netease-p1.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d12/source-compare-banner.json --kind banner --source-raw evidence/v3-M6/device/discover/s2-source/banner-raw.json --cache-file evidence/v3-M6/device/discover/d12/cache-section-banner.json

# D13A / D13B / D13C（各自 mtc + snapshot；场景 M6_DISC_D13A/B/C.json）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d13a --case M6_DISC_D13A --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D13A.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d13a/snapshot.json
# … d13b、d13c 同理

# D14A（B 站整页：建 hot/creation/older-period 缓存 + 收藏 +1）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d14a --case M6_DISC_D14A --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D14A.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d14a/snapshot.json
# creation list_id 从 d14a/snapshot.json 的 s2_cache.bili_periods.creation.latest_list_id 读
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/section-bilibiliChart.json > evidence/v3-M6/device/discover/d14a/cache-section-bilibiliChart.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/bili-chart-<creationListID>.json > evidence/v3-M6/device/discover/d14a/cache-bili-chart-creation.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d14a/source-compare-biliHot.json --kind biliHot --source-raw evidence/v3-M6/device/discover/s2-source/biliHot-raw.json --cache-file evidence/v3-M6/device/discover/d14a/cache-section-bilibiliChart.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d14a/source-compare-biliCreation.json --kind biliCreation --source-raw evidence/v3-M6/device/discover/s2-source/biliCreation-raw.json --cache-file evidence/v3-M6/device/discover/d14a/cache-bili-chart-creation.json

# D14B（展示身份；先取消收藏；scan_rows + 队列/MiniPlayer）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d14b --case M6_DISC_D14B --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D14B.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d14b/snapshot.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/bili-chart-<creationListID>.json > evidence/v3-M6/device/discover/d14b/cache-bili-chart.json
py -3.14 tools/dev/device_discover_evidence.py --bili-identity-json evidence/v3-M6/device/discover/d14b/bili-identity.json --chart-cache evidence/v3-M6/device/discover/d14b/cache-bili-chart.json --scan-manifest evidence/v3-M6/device/discover/d14b/manifest.json --tag BILI

# D16（Banner：轮播 + 点卡→网易歌单详情）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d16 --case M6_DISC_D16 --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D16.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d16/snapshot.json
py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/section-banner.json > evidence/v3-M6/device/discover/d16/cache-section-banner.json
py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d16/banner-identity.json --kind banner --source-raw evidence/v3-M6/device/discover/s2-source/banner-raw.json --cache-file evidence/v3-M6/device/discover/d16/cache-section-banner.json
py -3.14 tools/dev/device_discover_evidence.py --banner-rotation-json evidence/v3-M6/device/discover/d16/banner-rotation.json --shot-a evidence/v3-M6/device/discover/d16/m6-d16-01-banner-a.png --shot-b evidence/v3-M6/device/discover/d16/m6-d16-02-banner-b.png --banner-count <d12 banner 数>

# D17 / D18（各 mtc + snapshot）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/d17 --case M6_DISC_D17 --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_D17.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/d17/snapshot.json
# … d18 同理

# CLEANUP + 清缓存 + post 快照
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/s2_cleanup --case M6_DISC_S2_CLEANUP --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_S2_CLEANUP.json
py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json evidence/v3-M6/device/discover/s2_cleanup/clean-cache.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/s2_post/snapshot.json
```

> 注意：`device_app_files.py` 拉缓存文件时若文件名/路径不同（`bili-chart-<id>` 用实际 `listID`），以 `d14a/snapshot.json` 的 `s2_cache.bili_charts` / `s2_files` 为准；`source-compare-*` 退出码 0=ok，非 0 时 `evidence_v3` 的 checks 会红；`--banner-rotation-json` 的 `--banner-count` 必须等于 D12 的 banner 缓存条数（`d12/snapshot.json` → `sections.banner.count`）。

## 5 标识符 / 文案（C 线最终表，`work/m6-s2-ui-plan.md` §9；真机按 OCR/坐标操作，标识符供 UI 用例/对照）

| 区域 | 标识符（最终） | 可见文案（真机 OCR 用） |
|---|---|---|
| 发现主屏 | `screen.discover`、`search.entry`、`discover.section.<id>`、`discover.failure/retry/notice.<id>`；`discover.viewAll.neteaseHot`、`discover.viewAll.bilibiliChart` | `发现`、`搜索歌曲`、`歌手大全`、`酷我歌手`、`最新单曲`、`酷我每日新歌`、`酷我热歌榜`、`酷我官方榜`、`网易热歌榜`、`网易官方榜`、`Bilibili全站音乐榜`、`歌单广场`、`酷我歌单`、`查看全部`；禁：`猜你喜欢`、`编辑精选`、`我的歌单`（无 `discover.section.myPlaylists`）；`最近播放` 空时隐藏 |
| Banner | `discover.section.banner`、`discover.banner.card`、`discover.banner.page`、`discover.notice.banner` | 卡 a11y「<标题>，第 N 张，共 M 张」；页码「第 N 张，共 M 张」；标题动态（泛化/空不显示）；失败/空隐藏；`JZ_DISCOVER_BANNER_SINGLE=1` → 单张无 page |
| 网易热歌模块/整页 | `discover.neteaseHot.row`、`discover.failure/retry.neteaseHot`；整页 `screen.neteaseChart`、`discover.neteaseChart.row/.row.favorite` + 共享 `discover.list.*` | `网易热歌榜`、`网易官方榜 · 每日更新`、`共 100 首 · 网易官方榜 · 每日更新`、`播放全部`、`随机`、`定位`、`搜索本页歌曲`、`没有匹配「…」的歌`、`筛选后`；失败行 `网络不可用，等网恢复后重试` + `重试` |
| 网易歌单子行 | `discover.neteasePlaylist.card/.retry/.close/.notice`、`discover.failure.neteasePlaylists`、`discover.skeleton.neteasePlaylists`（**无** `discover.section.*`；紧跟 `playlistSquare` section 后） | 卡：名称 + `N 首`/`网易歌单`；失败：`网易歌单暂时取不到：网络不可用，等网恢复后重试` + `重试` + **× 图标**（a11y `关闭这一行`，**不是可见文字**）；stale：`刚才没刷新成功，先显示上次的内容` + `重试`（无 ×） |
| 歌单广场 | `discover.square.source.kuwo/.netease`、`discover.square.sort.hot/.new`、`discover.square.card`、`discover.square.end`、`discover.square.netease.card`、`discover.square.netease.end` | `酷我`、`网易`、`热门`、`最新`、`曲风`（禁）、`N 张 · 酷我歌单`/`N 张 · 网易歌单`、`已显示 N 张 · 网易歌单`（网易底；无「没有更多了」） |
| 网易歌单详情 | `screen.neteasePlaylist`、`discover.neteasePlaylist.row/.row.favorite/.playCount/.loaded` + 共享 `discover.list.*` | `网易歌单`、`播放全部`、`随机`、`定位`；meta `N 首 · 网易歌单 · 创建者`（creator 空则省略）；`X 次播放`（playCount>0）；`已载入 N 首 / 共 M 首`（total>已载入）；`来自歌单` |
| B 站模块/整页 | `discover.bilibili.row`、`discover.section.bilibiliChart`、`discover.viewAll.bilibiliChart`；整页 `screen.biliChart`、`discover.bili.kind.hot/.creation`、`discover.bili.period.pill`、`discover.bili.periods`、`discover.bili.periods.sheet/.row/.close/.year.<year>`、`discover.bili.row/.row.favorite`、`discover.bili.notice`、`discover.bili.failure/.retry`、`discover.bili.search/.count/.playAll/.shuffle/.locate/.noMatch/.clearSearch` | `Bilibili全站音乐榜`、`热歌榜`、`二创榜`、`往期`、`往期期数`、`关闭`、`第N期 · M月D日更新`、`第N期 · 每周X更新`（模块副标题）、`共 N 首 · Bilibili全站音乐榜`；行 a11y `第 N 名 title artist heat热`（可见 rank/heat：`215.6万热`/`1234热`）；`播放全部`、`随机`、`定位`、`搜索本页歌曲`、`没有匹配「…」的歌`、`来自榜单`；整页失败 `网络不可用，等网恢复后重试` + `重试`；`没搜到这首歌的原曲，稍后再试`（`player.failure`，仅解析失败） |
| 播放页/队列/Mini | `player.title`、`player.artist`、`player.cover`（外层可点）、`player.failure`、`player.close`、`player.showQueue`、`sheet.queue`、`sheet.queue.close`、`sheet.queue.row.<index>`、`player.mini`、`player.mini.cover`、`player.mini.*` | `播放列表`、`来自榜单`、`来自歌单`、`来自最近播放`、`关闭`；封面真图（D14b `scan_rows` 用 `player.cover` 做模板比对） |
| 设置/清理 | 同 S1（设置页分段控件 `settings.appearance`、`Follow System` 同既有 SettingsUITests） | `深色`、`跟随系统`、`确认清空`、`0条`、`0首`、`清空最近播放`、`还没有播放记录` |

**TBD 清单（真机已按实际坐标/区域跑通：D13b 子行卡片带、D14a/D14b 心形、D16 Banner 卡 `(0.5,0.22)`、D13c 来源 chips、本页搜索框、MiniPlayer、Banner 区域 `0.0,0.10,1.0,0.40` 均无需再改；D18 状态行另加 `[0.0,0.25,1.0,0.30]` region，见 §8；本节保留为校准记录）**：
1. D13b 子行卡片带 y 区间（`tap_row` region；子行紧跟 `playlistSquare` section，8 卡横滑；当前占位 `[0.0, 0.30, 1.0, 0.80]` + 先 `swipe` 一次）。
2. D14a/D14b B 站行心形坐标（当前占位 `(0.93, 0.36)`；首行在 hot tab；`discover.bili.row.favorite`）。
3. D16 Banner 卡点击坐标（当前占位 `(0.5, 0.22)`；Banner 在搜索入口下方、`歌手大全` 上方；`discover.banner.card`）。
4. D14a 往期 sheet 行区域（`[0.0, 0.30, 1.0, 0.92]`，已按 `年` 分组头跳过；选第 2 期 = 二创旧期）。
5. D13c 广场来源 chip 区域（`[0.0, 0.10, 0.70, 0.36]`）与列表 `tap_row` region。
6. 网易热歌整页 / 网易详情 / B 站整页的 `tap_row` region 与 skip 列表（当前按 S1 榜单/详情相近布局：`[0.0, 0.30, 1.0, 0.92]`/`[0.0, 0.26, 1.0, 0.86]`）。
7. 本页搜索框位置（`搜索本页歌曲` region `[0.0, 0.28, 1.0, 0.45]`，网易/B 站整页 header 高度若不同则校准）。
8. D14b `scan_rows` region 与 `d14b-tap-row` region（当前 `[0.0, 0.28, 1.0, 0.95]`/`[0.0, 0.30, 1.0, 0.86]`）。
9. MiniPlayer 区域（`d14b-mini-title` `[0.0, 0.80, 1.0, 0.95]`）。
10. Banner 区域 `--region`（默认 `0.0,0.10,1.0,0.40`；按 Banner 实际高度校准）与 D16 两张截图间隔（`sleep 5200`）。

## 6 诚实限制（预填；真机后回填）

1. **D15c/D15d（单源失败）**：**已做（真机 PASS）**——D15c 9/9、D15d 7/7；方式是「断网 + 定向清该源缓存」，不是真屏蔽上游；覆盖 B 站无缓存整块隐藏、B 站整页失败+重试、网易子行失败行+×关闭且酷我广场仍在、失败不写缓存。
2. **D16b（Reduce Motion）**：**本轮未做（老板选 B 方案）**；由 `BannerRulesTests.shouldAutoAdvance` + 代码 `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖，真机未验；`manifest` 的 `optional_rounds.skipped=["d16b"]` 已登记。
3. **解析失败行/提示**：真机难稳定触发 → UI `testBilibiliUnresolvedSeedKeepsRowAndMessage`（`JZ_DISCOVER_BILI_UNRESOLVED=1`：`player.failure`=「没搜到这首歌的原曲，稍后再试」、队列仍 20、行仍在）+ `BilibiliSeedResolverTests`/`PlaybackEngineTests`；若现场触发则记录。
4. **B 站队列精确行数**：真机 OCR 不数；整列（含未解析行）由 `DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`/`testBilibiliPageKindSwitchPlayAllAndHeart`/`testBilibiliPageSearchKeepsOfficialRank`（`sheet.queue.row.*` 20/30/1）+ `PlaybackEngineTests` + `BiliChartParsingTests` 钉；真机验 `来自榜单`/当前项/截图。
5. **「雨爱」样例**：当前期是否在场按现场记录（`bili-identity.json.historical_sample_present`）；不在场则按当前期扫到的多行验证，不硬编码。
6. **Banner 自动轮播**：真机只验「自动切换发生/Reduce Motion 不发生」；4s 精确周期由 `BannerRulesTests` + UI `testBannerAutoAdvancesAndSingleStays`（14s 内页码变化）；单张由 UI `JZ_DISCOVER_BANNER_SINGLE=1` 覆盖；现场仅 1 张 → 不可观测（诚实登记）。
7. **网易歌单无分页 / 无 total**：接口只 30 条；真机只验 30 卡/无排序 chips/无曲风/底 `已显示 30 张 · 网易歌单`；不造分页。
8. **网易热歌 / B 站 rank**：数字 OCR 不稳 → 缓存/源对照 + 截图；UI `testNeteaseHotModuleQueuesWholeColumn`/`testNeteaseHotPageRankSearchAndHeart`/`testBilibiliModuleDisplayIdentityAndQueue`/`testBilibiliPageSearchKeepsOfficialRank` 钉官方 rank/label。
9. **我的歌单**：IMP 未排片 → 只验不出现（无 `discover.section.myPlaylists`、无「我的歌单」文本/无占位/无标题）；`FR-HOME-012`「导入后出现」S 级缺口；不造假只读 store。
10. **B 站行歌词**：不做（`PlayerModel` 不接 seed；行 `platform = .local` → 四平台适配器跳过；仅 Lrclib 名字源可能；`CoverPane`/`MiniPlayerBar` 封面已接 `RemoteImage`，`player.cover`/`player.mini.cover` 保留）→ FR-TRACE/计划登记。
11. **S1 旧轮次**：`pre/d1..d11/post/source` 早于 S2 commit，仅作 S1 不退化/跨片回归证据，不作 S2 时间链。
12. **OCR 易错**：`0`→`０`、`Bilibili` 大小写、`第N期`、`共 N 首`；**`关闭这一行` 不是可见文字**（× 的 a11y 文案，OCR 永远抓不到；关闭生效用 `--vanish/--keep-after` 验，见 §8 发现 1）；以缓存/源对照/截图兜底；D14A 心形/坐标若失败 → 由 `d14a/snapshot` 收藏 +1 判 + UI 心形用例覆盖并如实登记。
13. **深色/AX**：只走发现+新详情+相邻面冒烟；AX5/VoiceOver 全量留 M9；UI `testDarkAppearanceDiscoverS2Readable` 互补。
14. **源快照失败**：7 GET 一次只读；429/403/验证码即停、不重试；失败如实入 meta/issues，由主 Agent 决定下一窗口重跑（不静默降级）。
15. **Banner 标题动态**：D12/D15b/D16 的 OCR 对 Banner 不作硬关键字；以 `banner-identity.json`（cache vs 源）+ 截图为准；D15b 的 Banner 标题运行时从缓存取。
16. **网易详情失败重试 / 广场网易失败重试未单列 UI 用例**（C 线 §9.1-10）→ 共享 `DiscoverListFailureView`/仓库单测 + 真机 D13/D17 + 本条登记；非 M6 判据缺口。
17. **B 站整页加载/失败时 meta 与标题同为「Bilibili全站音乐榜」**（可接受；真机若观感重复再改）。
18. **S2 未做项**：`FR-SRCH-012/013`、IMP 本体、B 站视频/`MusicPlatform.bilibili`、iPad/M7。

## 7 真机前状态（历史，2026-12-15；已由 §8 真机执行完成替代）

- [x] `docs/dev/v3-M6-S2-device-checklist.md` **v1.0 定稿**（C 表已对；只余 §5 TBD 坐标/区域待 PROBE/D12 校准）→ 现为 v1.1（真机完成）。
- [x] 场景 JSON：`M6_DISC_D12/D13A/D13B/D13C/D14A/D14B/D16/D16B/D17/D18/S2_CLEANUP/S2_PROBE` 全部 `json.load` 通过、无重复 id、记录条数 ≥ 各轮 minimum；固定结果 id 与 `evidence_v3` 对齐（D17/D14b）。
- [x] `evidence_v3.py`：`device/discover-s2`（真机实测 **77 checks 全 true**：71 必选 + 已做可选 D15c/D15d 各 3；D16b 未做不计；自测含全可选时 80 checks 全过）；`device/discover`（S1）未改（39 checks/16 runs 仍 true）；`g23-identity-drill.log` ok。
- [x] `device_discover_evidence.py`：snapshot 7 section + S2 字段、`--order-compare-json` 8 种 kind、`--bili-identity-json`、`--banner-rotation-json`、`--remove-cache-prefix`；fixture 自测通过。
- [x] `discover_source_snapshot.py`：`--sources`（7 GET 预算、B 站 all_period→music_list）；源快照 7/7 一次成功、无 429/403。
- [x] `tools/dev/judge-v3.md` M6 片 2 段（19+19、G23/演练、`executed ≥ 790`、UI ≥ 74、S1 不退化、`device/discover-s2`、时间链口径、诚实缺口；真机数据已回填）。
- [x] `test_baseline.txt` = **790**；UI 实测 **74**（37 既有 + 37 Discover）。
- [x] 真机阶段：D12–D18 + D15a/D15b + D15c/D15d + cleanup/post 已完成（见 §8）；`evidence_v3.py --round v3-M6 --code-sha 71e212c8 --device-slices discover` 生成 `manifest.json` 全 ok；S2 索引/裁判请求/裁判见 `S2-EVIDENCE-INDEX.md`、`judge-s2-request.md`、`judge-s2.md`。
- [x] G23 演练日志已在 `71e212c8` 重跑（`g23-identity-drill.log` ok）。

## 8 真机执行结果与新增发现（2026-12-16）

### 8.1 实际执行顺序

`s2_pre → s2-source → d12 → d13a → d13b → d13c → d14a → d14b → d16 → d17 → d18 → d15b → d15d → d15c → s2_cleanup → d15a → s2_post`

- **D15b 顺序调整**：原计划在 D14 后；为让机主一次集中录屏（先录 3 段），挪到 D18 后、cleanup 前。D15b 的 `before.json` 在 D18 后重拍，`before/snapshot` 数据同为 recent=35/search=1；轮内不搜索/不播放；7 section sha 前后相等、detail/bili 缓存不变 → 证明「有缓存离线刷新失败不重写缓存」的口径不变。
- **D15a 仍在 cleanup 后**：它要求缓存空、最近 0、搜索 0（与 `s2_pre` 一致）；cleanup 清历史 + 清缓存后拍 `d15a/before.json`，再录屏。`s2_post` 在 D15a 之后拍，确认缓存仍空、数据仍与 pre 一致。
- 可选轮：**D15d、D15c 已做**；**D16b 未做**（老板选 B 方案；`manifest` `optional_rounds.skipped=["d16b"]`，登记缺口，见 §6-2）。
- 源快照：7 GET 一次成功；D13b 打开歌单详情时另补 1 次只读 `neteaseDetail`（+1 GET，记录在 `s2-source/neteaseDetail/`；项目预算内）。

### 8.2 轮次结果总表（全部 PASS）

| 轮 | 形式 | 结果 | 关键事实 |
|---|---|---|---|
| `d12` | 自动 | **25/25** | 7 section 今日；banner 4 / artists 30 / new 100 / kuwo 100 / netease 100 / bili 20 / square 30；`square-netease-p1` 30；源对照 neteaseHot 100/100、neteasePlaylists 30/30、banner 4/4 一致；`url_cache=false`；fav/recent/search 未动 |
| `d13a` | 自动 | **23/23** | 网易热歌整页 100 首；`section-neteaseHot` sha==d12；源对照 100/100；recent 1、search 0、fav 不变 |
| `d13b` | 自动 | **21/21** | 网易歌单详情 10/107 首（源就 10 条）；`netease-playlist-18512323217` 今日；recent 3、search 0、fav 不变 |
| `d13c` | 自动 | **22/22** | 广场网易 30/30 卡、无排序 chips/无「没有更多了」；`square-netease-p1` 与 `section-playlistSquare` sha 不变；recent 3、search 0 |
| `d14a` | 自动 | **30/30** | B 站热歌 20/20、二创 30/30 源对照一致；3 个 chart 缓存（454/457/458）；收藏临时 +1（含 B 站行）；recent 4、search 0 |
| `d14b` | 自动 | **16/16** | 3 行（要抱抱/雨爱/Ghost Train）title/singer/cover 0.856/0.806/0.847、无先对后错；`flip_count=0`；队列来自榜单、MiniPlayer 标题；收藏复原为 1；search 0；recent 11 |
| `d16` | 自动 | **10/10** | Banner 4 张与源 count/title/imageURL/playlistID 全一致；5.2s 内区域像素差 0.3494（自动轮播）；点卡进 20 首网易歌单（`netease-playlist-2859291447`）；7 section 未重写；fav/search 不变 |
| `d17` | 自动 | **24/24** | 顺序 歌手大全→最近播放→最新单曲→酷我→网易→B 站→歌单广场 单调向下；7 section sha==d12（同日零请求）；无我的歌单/猜你喜欢/编辑精选；recent 35、search 0 |
| `d18` | 自动 | **25/25** | 深色下发现顶/网易热歌/B 站可读；五 Tab/收藏（`我喜欢的音乐`+`你比从前快乐`）/搜索键盘/`合并`状态行均过；外观复原 system；search 1、recent 35、fav/legacy 不变；7 section 仍==d12 |
| `d15b` | 机主录屏 | **10/10** | 7 section sha 与 detail/bili 缓存集前后相等；数据前后相等（recent 35/search 1）；OCR：`刚才没刷新成功` 16 帧、B 站/网易热歌/广场/歌手/酷我均在、无 `网络不可用`/`网易歌单暂时取不到`；stale 子行无 ×（帧人工核对） |
| `d15d` | 机主录屏 + 自动 | **7/7** | 删 `bili-*` 保留 `section-bilibiliChart`；B 站模块可见、点 `查看全部` → 整页标题 +「网络不可用，等网恢复后重试」+`重试`，无歌曲行/无「播放全部」「来自榜单」；`bili-*` 仍为空；数据 35/1 未变。注：视频 69.7s，抽帧 40 帧覆盖 0–58.5s，末帧仍为失败页；该轮无 vanish 判据，expect/forbid 全过 |
| `d15c` | 机主录屏 + 自动 | **9/9** | D15d 已先删 `bili-*`；D15c 再删 `section-bilibiliChart` + `square-netease-p1`（最终无 `bili-*`/`square-netease-p1`/section；`remove-cache.json` 实删 2 个），保留其他；B 站整块不出现；网易子行失败行出现（`网易歌单暂时取不到` 17 帧 + `重试`），点 × 后 t0555 最后命中、之后 14 帧未再出现，`歌单广场` 6 帧仍在；`section-playlistSquare` 仍在、B 站无缓存写入；数据 35/1 未变 |
| `s2_cleanup` | 自动 | **16/16** | 最近清空（`还没有播放记录`）、搜索历史清 0（`0条`/`0首`）；clean-cache ok、removed=201；外观 system |
| `d15a` | 机主录屏 | **17/17** | 无缓存断网：5 个内容块失败行 + 网易子行失败行（`网易歌单暂时取不到` 30 帧 + `重试` + ×）；Banner/B 站/我的歌单/所有真实内容标题 0 命中；点 × 后 t0570 最后命中、之后 7 帧未再出现，`网络不可用` 7 帧仍在；缓存仍空；数据==pre（0/0/1） |
| `s2_post` | 快照 | PASS | discover/images/url_cache 全不存在；recent 0、search 0；fav `["你比从前快乐"]`、legacy 与 `s2_pre` 全等；appearance system |
| `probe2` | 自动 | 0/0（仅截图） | 5 张校准截图 + `not-probe` manifest（无判据） |

### 8.3 新增发现与判据更正（均非产品 bug；不改产品代码）

1. **子行关闭按钮是 × 图标，不是可见文字「关闭这一行」**（发现于 D15c 首次 OCR）：
   - 事实：`DiscoverNeteasePlaylistSubRow.swift` 渲染 `Image(systemName: "xmark")`，`.accessibilityLabel(DiscoverCopy.neteasePlaylistDismiss = "关闭这一行")`；屏幕可见只有 ×（D15a/D15c 帧可证）。
   - 影响：v1.0 清单 §5 把 `关闭这一行` 写进「可见文案」，`discover_manual_verify.py` 用 OCR 找这四个字 → 永远 0 命中；D15a/D15c 判据会误红，D15b 的 `forbid 关闭这一行` 永远真（无效判据）。
   - 结构修：`discover_manual_verify.py` 增加 `--vanish`（文本先出现、之后 ≥2 帧不再出现）与 `--keep-after`（消失后仍存在的元素，用来排除「滚走」）；D15a 用 `--vanish 网易歌单暂时取不到 --keep-after 网络不可用`，D15c 用 `--vanish 网易歌单暂时取不到 --keep-after 歌单广场`；`evidence_v3` 的 `d15a_subrow_failure_row`/`d15c_subrow_close` 改判 `manual.vanish:*` + `manual.keep_after:*`；D15b 的 forbid 改为 `网易歌单暂时取不到`（stale 不是 failure），stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice`（断言 `discover.neteasePlaylist.close` 不存在）覆盖。
   - 结果：D15c（52 帧全录像）t0555 最后命中、之后 14 帧消失；D15a（46 帧）t0570 最后命中、之后 7 帧消失；关闭不持久化由 D13b/快照与 UI 用例覆盖。未改产品代码。
2. **D18 搜索状态行 OCR 漏认 `合并`**：状态行「QQ 20 · 网易 20 · 酷我 20 · 酷狗 20 · 合并 80 条 · 去重 11 条」字小、低对比；整屏 OCR 读数成立但漏字段。给 `d18-search-status` 加 region `[0.0,0.25,1.0,0.30]` 放大后重跑 **25/25 PASS**；截图 `m6-d18-11-search-result.png` 可人工核对。判据语义未放宽。
3. **`evidence_v3` 的 `d15c_no_fake_cache` 真值 bug**：原 `not section(d15c,"bilibiliChart")` 在真实快照（key 存在、`present:false`）下被 dict 真值误判；改为 `not section(...).get("present")`，并让自测夹具用真实形状（`present:false`）。修正后 manifest 77 checks 全 true。
4. **Banner 缓存标题为泛化「歌单」**：4 条缓存 title 均「歌单」，画面大标题在图内（如「一周韩语上新」）；`banner-identity.json` 以 count/title/imageURL/playlistID 与源逐项相等验证，D12 判据只查 Banner 下方内容区（不再把图内「编辑精选」当旧模块）。非缺陷。
5. **D14b 封面比对学生成阈值**：播放页封面占屏宽 85–90%，原模板只到 0.80 导致分数偏低；补 0.85/0.90/0.95 尺度后同组实测 0.856/0.806/0.847（阈值 0.75）；非产品问题（上一段已完成，此处留痕）。
6. **D16b Reduce Motion 未做**：真机未验，见 §6-2；其余可选 D15c/D15d 已做。

### 8.4 交付口径

- 真机：D12–D18 + D15a/D15b + D15c/D15d + cleanup/post **全 PASS**；`evidence/v3-M6/manifest.json` 的 `device/discover-s2` **77 checks 全 true / issues=[]**；S1 `device/discover` **39 checks / 16 runs 仍 true**；`g23-identity-drill.log` ok；CI run #60 四 job 全绿。
- 证据包：`evidence/v3-M6/manifest.json`（950 张截图 = S1 387 + S2 轮次 514 + probe2 5 + s2_cleanup 25 + simulator 19；S2 轮次目录含 `d12/d13a/b/c/d14a/b/d15a/b/c/d15d/d16/d17/d18/s2_cleanup/s2_post`）；S2 索引 `S2-EVIDENCE-INDEX.md`；裁判请求 `judge-s2-request.md`；裁判判决 `judge-s2.md` **PASS，MUST_FIX 无**（裁判独立重算源对照/帧/哈希，核对 77 checks、15 轮、S1 39 checks、时间链、手动轮 OCR/vanish/keep_after、D16b 缺口与 `d15c_no_fake_cache` 修正）。
- 裁判指出的 4 处纯文档/命名不一致已修：IPA 文件名统一为实际 `JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`、FR-TRACE「59 项考试」→「19 闸 + 19 场考试」、D15c 说明「D15d 先删 `bili-*`；D15c 实删 `section-bilibiliChart`+`square-netease-p1`」、计划 §5.1 小标题；另 950 分解口径写明。证据/判据未变。
- 证据回归闸：`tools/dev/m6_s2_evidence_selftest.py`（合成 80 checks 全过 + 真实 S1 39/16 ok + 真实 S2 77 checks ok；含 `d15c_no_fake_cache` 真实 `present:false` 形状回归）。
- 诚实缺口：D16b 未做；B 站行歌词/下载验真时长 0/解析期无时长闸/新期当天不自动出现/seed 进程内/定位不跨源/首帧时长 0/网易新歌不补位/IMP 后我的歌单/FR-SRCH-012/013 等见 §6 与 FR-TRACE M6 片 2 段；本段未改产品代码，只改证据工具/场景/文档。
