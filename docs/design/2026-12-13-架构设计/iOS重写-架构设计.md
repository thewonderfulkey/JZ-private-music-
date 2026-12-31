# iOS 重写 · 第 3 步：架构设计（v1 草案）

> **这一步是什么**：五步里的**第 3 步（架构设计）**。把已批准的[需求文档 v1.0](../../requirements/2026-12-12-iOS重写-需求文档.md)与
> **未评审、仅作参考**的[可点击原型](../2026-12-12-原型/index.html)（P13-A，2026-12-20：原型 v1 从未评审、只作参考、不追认），落成**模块划分 + 每个模块的技术方案 + 为什么这么选 + 接口契约 + 落地顺序 + 质量门**。
> 本步**只出设计，不写代码**；代码在第 4 步。
>
> **2026-12-20 更正（P13-A）**：本文件中「已评审的原型 / 原型已定 / 画面唯一来源是原型」等表述不再成立；UI 画面/交互口径改以 2026-12-20 老板拍板 **P1–P14 / U 表**（[`v3-UI-ALIGN-INVENTORY.md`](../../dev/v3-UI-ALIGN-INVENTORY.md)）与旧版实际界面为准，按独立「UI 对齐片」推进（见 §8.9）。**架构分层/包边界/引擎契约不变**；UI 对齐片只动 UI 层、不动底层（详见 §8.9）。

| 项 | 值 |
|---|---|
| 状态 | **v1 草案 · 待老板评审**（2026-12-13）；Q1–Q4 已于 2026-12-13 拍板；UI 画面口径按 2026-12-20 P1–P14 增补（§8.9） |
| 输入 | 需求 v1.0（190 FR / 57 NFR / 25 项拍板）；原型 v1（21 iPhone + 4 iPad + 6 弹层；**未评审、仅参考**）；`docs/ios/ONE-ENGINE.md`；现状只读取证 |
| 范围 | 模块边界、技术选型、接口契约、数据与并发、构建与质量门、落地顺序、风险 |
| 不含 | 代码实现、工期估算、人力排期、UI 视觉细节（原型未评审、仅参考；UI 口径见 §8.9） |
| 产出 | 本文件 + 2 张架构图（`diagrams/layers.png`、`diagrams/playback-flow.png`） |
| 变更规则 | 行为变更先进需求文档；**结构变更先进本文件**；两者都改完才允许落码 |
| 唯一行为来源 | 需求文档 v1.0。本文件与需求冲突时，以需求为准 |

**怎么读**（三种人三种读法）：

| 你是 | 读哪几节 | 为什么 |
|---|---|---|
| 老板（只看方向与代价） | §0 一页看懂、§12 风险与待拍板 | 10 分钟判断"这个架构值不值得批" |
| 实现 Agent（按切片干活） | §4 逐模块方案、§5 引擎契约、§11 落地顺序、附录 D 目录预算 | 每片只发对应章节，避免"文档太长没人读完"（U9） |
| 裁判 / 测试 | §10 质量架构、附录 A/B、需求 §10 | 判据在哪、怎么证明不可自欺 |

**证据口径**：`【需】`＝需求文档条款；`【码】`＝本次只读代码/文档核实；`【推】`＝推断（不当结论用）；`【未验】`＝没有证据。
本次未运行 App、未连真机、未联网。

---

## 目录

- [§0 一页看懂](#0-一页看懂)
- [§1 输入、目标与验收](#1-输入目标与验收)
- [§2 分层与包结构](#2-分层与包结构)
- [§3 模块总览](#3-模块总览)
- [§4 逐模块技术方案](#4-逐模块技术方案)
- [§5 核心引擎契约](#5-核心引擎契约)
- [§6 数据架构](#6-数据架构)
- [§7 并发、状态与错误](#7-并发状态与错误)
- [§8 UI 架构](#8-ui-架构)
- [§9 外部适配器与健康度](#9-外部适配器与健康度)
- [§10 工程与构建](#10-工程与构建)
- [§11 质量架构（判据不可自欺）](#11-质量架构判据不可自欺)
- [§12 落地顺序（切片）](#12-落地顺序切片)
- [§13 风险与待拍板](#13-风险与待拍板)
- [附录 A：57 条 NFR → 机制 → 强制手段](#附录-a57-条-nfr--机制--强制手段)
- [附录 B：24 条复发 → 架构机制](#附录-b24-条复发--架构机制)
- [附录 C：技术选型 ADR](#附录-c技术选型-adr)

---

## §0 一页看懂

### 0.1 一句话

> **旧版的病不是"某个 bug 没修好"，而是"同一个事实有两个源、错的口径写起来比对的还顺手"。**
> 所以新架构的目标只有一个：**让错误的口径写不出来（编译不过），让正确的口径只有一条路可走。**
> 这次交付的不是"一个新 App"，是**一套"错误写不进去"的代码形状**。

### 0.2 八条架构决定（本文件的骨架）

| # | 决定 | 是什么 | 它挡掉哪个历史病 | 被否的方案（为什么否） |
|---|---|---|---|---|
| **D1** | **分层 + 可执行边界** | 本地 Swift 包 3 个（`JZCoreKit` / `JZMusicUI` / `JZMusicAdapters`）、7 个 target、单向依赖；**Features 看不到 Network / Platform / Audio**：包边界表达依赖，真正守门的是 **G19 依赖方向闸**（Xcode 打包构建实测不拦 import，SwiftPM CLI 才拦；ADR-16）；系统框架（AVFoundation 等）由 G02 闸守（ADR-15） | 视图层做业务判定、每页手抄队列、改一处坏一片【需 NFR-ARCH-002/005】 | ①单 target + 目录约定（靠人和闸，旧版已证明会失守）②每个功能一个包（17 个 target，过度拆分） |
| **D2** | **身份：一份原语 + 五个声明了用途的策略** | `normTitle / identityKey / singerTokens / versionClass / titleSimilarity` 只在 `JZCore` 定义一次；"同录音判定 / 元数据打分 / 搜索去重 / 识曲分组 / 歌词配歌"各自命名、必须写清"回答哪个问题" | B 站播成 DJ 版、雨爱封面/歌名 3 修、歌词串版本【需 NFR-ARCH-004、D-01/02】 | 全部硬合并成一个函数（会悄悄改变身份行为，ONE-ENGINE §二 已论证【码】） |
| **D3** | **时间是一个绝对预算，不是一个参数** | 所有异步入口收 `Deadline`（绝对时刻）；网络 API **没有 `timeout:` 这个参数**；每个操作预算只从 `TimeBudget` 唯一表取 | 22 秒"无源"、38 处内联超时/12 种取值【需 FR-SRC-002、NFR-ARCH-007】 | 继续用 `NetTimeouts` 常量 + 闸（旧版证明：新数字照样能写进去） |
| **D4** | **队列只能由唯一工厂造出来** | `PlayQueue` 私有初始化；唯一构造 `QueueFactory.make(visible:tapped:)`；Feature 只有 `QueueStarter.play(from:tapped:origin:)` 一个入口 | "点一行只播一首"3 次复发、16 个页面手抄队列口径【需 FR-PLAY-003、FR-REC-011】 | 静态闸盯 `playSingle(` 字符串（旧版证明：换个合规写法照样能造出单曲队列） |
| **D5** | **三个状态机写成纯 reducer** | 播放 / 下载 / 迁移：`reduce(state, event) -> (state, [effect])`；事件串行、`generation` 过滤过期回调；平台层只执行 effect | `AudioPlayer` 2,426 行竞态、播完迟到 1.2s 特判、下载 8 份崩溃【需 NFR-ARCH-006、NFR-REL-006】 | 继续 OO + 锁 + 特判（旧版 24 条复发中 10 条来自这里） |
| **D6** | **数据：版本化 JSON + 原子写 + 旧格式只读** | 每个域一个 `JSONFileStore`（schema 版本信封、tmp+rename、`.bak` 备份、损坏可恢复）；**迁移只读旧文件、只写新文件**；不用数据库 | 数据损坏/迁移/回滚；同时让核心逻辑能在 Linux 跑【需 FR-DATA-001~003、G-8/G-9】 | SwiftData（迁移/测试/回滚都难）、SQLite（工作量大、收益低）、CoreData（同上） |
| **D7** | **核心逻辑不碰设备也能跑断言** | `JZCoreKit` 不 import UIKit/AVFoundation/CryptoKit/Compression；本机 WSL（Swift 6.0.3【码】）与 macOS CI 双跑 `swift test`；UI 用模拟器 UI 门；真机矩阵单独 | "全过"实际只跑 16.6%、逻辑测试靠手写文件清单【需 NFR-TEST-001/002】 | 沿用 swiftc 白名单 + 自研 SelfTest（维护成本高、易漏文件） |
| **D8** | **质量三层防线，闸只兜残余** | ①编译器能挡的（依赖方向/访问控制）绝不写闸 ②类型能挡的（Deadline、PlayQueue、DisplayedTrack）绝不写闸 ③剩余文本风险才写闸，**每道闸必须有红/绿样本考试** | 11 条假绿、闸永远绿【需 NFR-TEST-003、G-2】 | 只加规则不加考试（旧版 `probe_network.py` 永远 continue-on-error） |

### 0.3 分层图

![分层与依赖方向](diagrams/layers.png)

> 图里一条铁律：**箭头只能朝下、不能朝上、不能横跳**。`JZFeatures` 想调网络？它根本 `import` 不到——这是编译器管的，不是人管的。

### 0.4 数字

| 维度 | 数量 | 说明 |
|---|---|---|
| 本地 Swift 包 | **3** | `JZCoreKit`（可在 Linux 测）、`JZMusicUI`（iOS 画面：UI/Features）、`JZMusicAdapters`（iOS 实现：Network/Platform/Audio） |
| target | **7 + 3** | Core / Domain / Network / Platform / Audio / UI / Features；+ App / Widget / UITests |
| 功能模块 | **17** | §3.1 总表 |
| 唯一引擎入口 | **15** | §5，每个能力只有一个入口 |
| 纯 reducer 状态机 | **3** | 播放 / 下载 / 迁移（其余模块用普通 `@Observable` 模型 + async 用例） |
| 静态闸 | **19** | §11.4（全部带考试） |
| NFR | **57** | 附录 A 逐条给"机制 + 强制手段"，不允许有空项 |
| 文件/类型上限 | 600 / 400 行 | NFR-ARCH-011【需】 |

### 0.5 最典型的 6 条复发，怎么被"结构"挡掉

| 历史现象 | 旧版为什么修不住 | 新架构里它为什么写不出来 |
|---|---|---|
| 连续 7 首各等 ≈22s 说"无源"并自动跳歌【需 FR-SRC-002】 | 三条取流腿各自 8s，串行叠加 | `Deadline` 是**绝对时刻**：三条腿拿到的是同一个截止时间，晚到的结果直接丢弃；网络 API 没有 timeout 参数，没法再写一个 8s |
| 「点一行只播一首」3 次复发【需 FR-PLAY-003】 | 16 个页面各写一遍队列口径 | `PlayQueue` 的 init 是 private，只有 `QueueFactory.make(visible:tapped:)` 能造；Feature 只能调 `QueueStarter`，**想传一首歌都传不进去** |
| 《雨爱》封面/歌名被解析结果改掉【需 FR-HOME-009】 | 榜单行与解析结果都能当"这首歌是谁" | 两种类型：`DisplayedTrack`（界面上显示的那条快照，**只读**）与 `ResolvedAudio`（音频事实，只进播放器）。播放器不接受 `DisplayedTrack`，UI 不接受 `ResolvedAudio` |
| 本页搜索敲第二个字符就丢键盘（6 个版本）【需 FR-SRCH-015】 | 输入控件放在 `List` 段头，条件视图一变就重配 | 搜索框放在**固定 header 容器**（不在 List 段头、不随条件插入/删除）；模板组件 + UI 用例断言"键盘像素占比" |
| 断言报"全过"实际只跑 16.6%【需 NFR-TEST-002】 | 自研 SelfTest 用 `exit()` 提前退出，外层只 grep `✗` | XCTest + 测试清单闸：**执行数少于清单 = 红**；`XCTSkip` = 红；已知失败白名单只减不增 |
| 同一超时值 12 种写法/38 处【需 NFR-ARCH-007】 | 静态闸只能扫已知几种写法 | 类型里根本没有 `timeout` 参数；`TimeBudget` 表是取预算的唯一函数；闸只兜"有人硬编码数字"这一种残余 |

### 0.6 术语（本文件新增的，需求术语表之外的）

| 术语 | 定义 |
|---|---|
| **端口（Port）** | Domain 层声明的协议，描述"我需要什么能力"（网络/播放器/文件/音频会话/mic）；实现放在 Network/Platform/Audio |
| **引擎（Engine）** | 一个能力的唯一编排入口（搜索/取流/歌词/…）；内部可以并行、重试、降级，对外只有一个方法 |
| **reducer** | 纯函数 `(状态, 事件) -> (新状态, 副作用清单)`；不碰 I/O、不碰时间、可穷举测试 |
| **effect** | reducer 产出的副作用描述（取流/装载/seek/落盘/更新锁屏）；由平台层执行，带 `generation` 防过期 |
| **generation** | 每次换曲/换解析自增的整数；所有异步回调带自己出发时的 generation，回来不匹配就丢弃（取代"1.2s 迟到过滤"这类拍脑袋特判） |
| **DisplayedTrack / ResolvedAudio** | 展示身份（界面显示的那条记录快照）/ 取流身份（真实音频事实）；两者分离，禁止互相回写 |
| **gate exam（闸的考试）** | 每道静态闸配红/绿样本：违规样本必须红、合规样本必须绿；闸坏了考试就红 |

---

## §1 输入、目标与验收

### 1.1 输入清单

| 输入 | 位置 | 用到的部分 |
|---|---|---|
| 需求文档 v1.0 | `docs/requirements/2026-12-12-iOS重写-需求文档.md` | §3 原则、§5 全部 FR、§6 全部 NFR、§7 约束、§8 MoSCoW、§9 口径、§10 验收门 |
| 原型 v1 | `docs/design/2026-12-12-原型/`（`index.html` + `README.md` + 20 张截图） | 21 iPhone + 4 iPad + 6 弹层的画面与状态（**未评审、仅布局参考**；P13-A 不追认，不作验收依据） |
| 一套引擎总纲 | `docs/ios/ONE-ENGINE.md` | 唯一入口清单、"看着像重复其实不同问题"的五套名字逻辑 |
| 现状取证（本次只读复核） | `ios/`、`.github/workflows/ios-ipa.yml`、`tools/`、WSL 环境 | 规模、工程维护方式、CI 现状、本地可跑什么 |
| 约束 | 需求 §7.1（C1–C15） | iOS 17 / Win 开发机 / 未签名 IPA / 零第三方依赖 / 后台音频与下载 |

### 1.2 架构要保证的 7 件事（对齐产品原则 P1–P7）

| 产品原则【需 §3.2】 | 架构上拿什么保证 |
|---|---|
| P1 宁缺毋滥 | 身份闸是**必经函数**（不是可选检查）：不过闸 = 没有播放键、没有封面、没有歌词；类型上"未过闸的数据"无法进入播放器 |
| P2 一个事实一个源 | 每个事实有**唯一归属类型/唯一函数**；别处只能读、不能定义（附录 A 全表） |
| P3 失败可见 | 失败是**值**（`AppFailure`），不是日志：所有异步入口返回/抛出它；视图只渲染统一失败组件，文案来自唯一文案表 |
| P4 本机优先 | 数据层是本机文件；取流第一优先级是本地文件/缓存；无网络时**短路**不开网络（不浪费 8 秒） |
| P5 用户意图优先 | 起播带 `UserIntentKind`（.userTapped / .autoAdvance）；跳歌/换源策略由 reducer 按它分支，用户点的歌永不自动跳走 |
| P6 外部可变内部稳定 | 平台/后端 = 适配器 + 注册表 + 能力声明；新增一家 = 新增一个适配器文件 + 注册一行（有演练判据） |
| P7 可验证 | 核心逻辑跑在无设备环境（WSL/macOS）；每道闸有考试；断言数与 section 有硬下限；真机矩阵单独 |

### 1.3 架构验收（A-1 ~ A-10，架构阶段自己能验的）

> 这些是"第 4 步开工前/每片完成时"的架构判据。全部可执行，不靠"看起来对"。

| # | 判据 | 怎么验 | 对应 NFR |
|---|---|---|---|
| A-1 | 依赖方向：**由 G19 闸守**（Xcode 打包构建实测不拦 import），系统框架由 G02 闸守 | 演练脚本 `tools/dev/a1_dependency_drill.sh` 四步，每步都要求对应闸变红：**A 跨包**（`JZFeatures` import `JZNetwork` → G19 红）；**B 同包**（`JZAudio` import `JZNetwork` → G19 红）；**C 同包**（`JZUI` import `JZNetwork` → G19 红）；**D 系统框架**（`JZFeatures` import `AVFoundation` → G02 红）。依据 ADR-16：Xcode 打包构建对三种 import 全部编译通过（run #8，带对照实验），所以不能用"编译失败"当判据 | ARCH-002/005 |
| A-2 | 三个"错误写法写不出来" | 分别演练：①单曲队列（无公开 API）②内联超时（无 timeout 参数）③视图拼流地址（看不到 URLResolver 的构造）→ 都写不出或编译错 | ARCH-001/002/007 |
| A-3 | 核心逻辑无设备可跑 | 本机 WSL `swift test --package-path Packages/JZCoreKit` 全绿；断言数与 section 数达下限 | TEST-001/002 |
| A-4 | NFR 无空项 | 附录 A：57 条每条有"机制 + 强制手段" | 全部 |
| A-5 | 状态机非法迁移可测 | 播放/下载/迁移 reducer 各有非法迁移用例（不崩、回安全态、给原因） | ARCH-006 |
| A-6 | 迁移幂等可中断 | 迁移演练脚本：跑两次结果一致；中途杀进程重跑从断点继续 | DATA-002 |
| A-7 | 加一个假平台只加一个文件 + 注册一行 | 演练：假平台的搜索 + 取流跑通，业务层零改动 | ARCH-003 |
| A-8 | 一条命令跑全部本地判据 | `bash tools/dev/verify.sh` = 闸 + 考试 + 核心断言（WSL）；CI 四 job 绿 | TEST-001 |
| A-9 | 回滚安全 | 迁移后旧版仍能打开收藏/下载/设置（旧文件未被改写） | G-9 / DATA-003 |
| A-10 | 规模可控 | 单文件 ≤600 行、单类型 ≤400 行；新增文件不碰工程文件 | ARCH-009/011 |

### 1.4 明确不做（防过度设计）

| 不做 | 为什么 |
|---|---|
| 通用 DI 容器 / 事件总线 / 插件框架 | 构造注入（`AppContainer`）已经够；事件总线会把"谁改了状态"重新变成谜 |
| 数据库（SwiftData / CoreData / SQLite） | 数据量小（估算见 §6.2）、迁移保真更重要、Linux 可测更重要（ADR-03） |
| 跨平台抽象层 | 只有 iOS；Linux 只用于**跑测试**，不做第二个产品 |
| 代码生成器（除版本号 xcconfig） | 生成器自己会坏；SwiftPM 已经让"新增文件不改工程文件" |
| 第三方运行时依赖 | 需求 C15【需】；网络/持久化/图片全自研（旧版已验证可行） |
| 17 个功能各自一个 target | 过度拆分：编译时间、依赖声明维护成本 > 收益；真正的边界（视图→网络）已由包依赖挡住（ADR-02） |
| 热更新 / 远程配置 / 后台刷新 / 推送 | 需求没有；多人场景的更新由老板手动发包（D-23） |
| "完美分层"（Domain 零 Foundation） | 不追求教条；Domain 允许 Foundation 的值类型，不碰 UI/AV/网络 |
| 保留旧版所有内部接口 | 只保留**契约与口径**（ONE-ENGINE 的能力清单），代码全部重写 |

### 1.5 与需求、原型的关系

1. **行为唯一来源是需求文档**：本文件不新增任何用户可见行为；出现"架构想要但需求没有"的东西，先改需求。
2. **原型只作参考（P13-A，2026-12-20），不是画面唯一来源**：原型 v1 从未评审、不追认；画面以需求 + 2026-12-20 拍板 P1–P14 / U 表（`v3-UI-ALIGN-INVENTORY.md`）与旧版实际界面为准（§8.9）；原型里未覆盖的交互按需求与现状，不临时发明。
3. **口径唯一来源是需求 §9**（D-01 ~ D-24）：本文件所有阈值/优先级都引用它，不另立一套。
4. **变更规则**：结构变更 → 先改本文件（ADR 追加一条）→ 再落码；行为变更 → 先改需求 → 再落码。

---

## §2 分层与包结构

### 2.1 依赖方向（铁律）

```
                        ┌──────────────────────────┐
                        │  App（薄壳 / 组合根）     │  唯一同时看到"实现"的地方
                        └────┬──────────┬──────────┘
             ┌───────────────┘          └───────────────┐
             ▼                                          ▼
   ┌────────────────────┐                    ┌────────────────────────┐
   │ JZFeatures         │                    │ JZNetwork / JZPlatform │
   │ （画面 + 视图模型） │                    │ / JZAudio（实现）       │
   │ JZUI（令牌 + 组件）│                    │  实现 Domain 的端口     │
   └─────────┬──────────┘                    └───────────┬────────────┘
             │  只依赖"协议"，不依赖实现                    │
             ▼                                            ▼
   ┌─────────────────────────────────────────────────────────────┐
   │ JZDomain（引擎编排 + 端口协议 + 用例 + 迁移 + 诊断缓冲）      │
   └───────────────────────────┬─────────────────────────────────┘
                               ▼
   ┌─────────────────────────────────────────────────────────────┐
   │ JZCore（纯原语 / 规则 / 阈值 / 状态机 reducer / 失败分类）    │
   │ 不 import UIKit / AVFoundation / WebKit / CryptoKit / Compression │
   └─────────────────────────────────────────────────────────────┘
```

**四条规则**：

1. 依赖只能向下：`App → {Features, UI, Network, Platform, Audio} → Domain → Core`。
2. **Features 与 UI 永远看不到 Network / Platform / Audio**（编译期阻止）。它们只调 Domain 的协议与用例。
3. 实现只由 `App` 的 `AppContainer` 注入；`Platform/Audio/Network` 之间**互不 import**（各管一摊，靠 Domain 的协议拼接）。
4. 测试替身（Fake）放在各包的 `Tests/` 或 `JZDomain` 的 `#if DEBUG` 内，不进产品包。

### 2.2 包与 target 清单

| 包 | target | 平台 | 职责 | 允许依赖 | 测试在哪跑 | 规模预算 |
|---|---|---|---|---|---|---|
| `JZCoreKit` | `JZCore` | Swift 6 全平台（含 Linux） | 身份原语、版本类、时长/音质规则、排序去重策略、队列构造、失败分类、`TimeBudget`/`Deadline`、3 个 reducer、格式化 | 仅 Foundation 值类型 | **WSL + macOS** `swift test` | ≤ 6,000 行 |
| `JZCoreKit` | `JZDomain` | Swift 6 全平台（含 Linux） | 15 个引擎的编排、端口协议、设置模型、迁移计划、诊断缓冲、源健康 | `JZCore` | **WSL + macOS** `swift test` | ≤ 8,000 行 |
| `JZMusicAdapters` | `JZNetwork` | iOS / macOS | `HTTPClient`（Deadline 感知）+ 7 类适配器（搜索/取流/歌词/榜单/封面/歌单导入/识曲通道） | `JZCore`, `JZDomain`(协议) | macOS 编译；契约夹具在 Domain 测 | ≤ 6,000 行 |
| `JZMusicAdapters` | `JZPlatform` | iOS | 文件存储、图片管线、后台下载会话、系统面（锁屏/远程命令/通知/深链/车载路由）、WebKit 识曲桥 | `JZCore`, `JZDomain`, `JZUI`(图片协议) | 模拟器冒烟 | ≤ 5,000 行 |
| `JZMusicAdapters` | `JZAudio` | iOS | `AVPlayer` 端口实现、音频会话仲裁、Now Playing、麦克风采集、助眠混音 | `JZCore`, `JZDomain` | 模拟器冒烟 + 真机 | ≤ 4,000 行 |
| `JZMusicUI` | `JZUI` | iOS | 设计令牌、共享组件、动效、无障碍修饰、列表模板外观 | `JZCore`（纯值） | 模拟器快照/UI 用例 | ≤ 4,000 行 |
| `JZMusicUI` | `JZFeatures` | iOS | 17 个模块的画面 + 视图模型 + 路由（按文件夹分模块） | `JZCore`, `JZDomain`, `JZUI` | 视图模型单测 + 模拟器 UI | ≤ 14,000 行 |
| — | **App** | iOS | `@main`、`AppDelegate`、`AppContainer`（唯一组装点）、资源、Info.plist、`Version.xcconfig` | 全部实现 | 出包 + 真机 | ≤ 1,500 行 |
| — | **JZWidgets** | iOS | 主屏 Widget（按日轮换 3 首静态池） | `JZCore`（仅数据/格式化） | 出包 + 真机 | ≤ 300 行 |
| — | **UITests** | iOS | 关键 UI 用例（焦点/键盘、点行整列、Tab 保活、弹层） | App | 模拟器 | ≤ 1,200 行 |

> **为什么是三个包而不是七个**：SwiftPM 的 `swift test` 会构建包内所有 target；把 iOS-only 的 target 与可在 Linux 跑的 target 放同一个包，WSL 就跑不起来 —— 所以 `JZCoreKit` 单独一个包（为了 D7）。
> 视图层（`JZMusicUI`）与实现层（`JZMusicAdapters`）拆成两个包，让"Features 看不到 Network/Platform/Audio"成为包依赖关系，**由 G19 闸判**（Xcode 打包构建实测不拦 import，SwiftPM CLI 才拦；见 ADR-16）。
> 不按"每个功能一个包"拆（17 个 target）：依赖声明维护成本 > 收益；真边界（视图→实现）已经在包一级挡住（ADR-02）。

### 2.3 目录树（新工程）

```
ios-v3/
├─ JZMusicHelper.xcodeproj          # 薄：App / Widget / UITests 三个 target；文件清单几乎不动
├─ App/
│  ├─ JZMusicApp.swift              # @main + scene
│  ├─ AppDelegate.swift             # 后台下载会话回传、通知回调
│  ├─ AppContainer.swift            # 组合根：唯一同时 import 所有实现的地方
│  ├─ Version.xcconfig              # 版本号单一源（脚本生成，CI 校验）
│  └─ Resources/                    # Assets、Info.plist、PrivacyInfo
├─ Packages/
│  ├─ JZCoreKit/                    # 可在 Linux 测
│  │  ├─ Package.swift
│  │  ├─ Sources/JZCore/…
│  │  ├─ Sources/JZDomain/…
│  │  └─ Tests/JZCoreTests/…, Tests/JZDomainTests/…
│  ├─ JZMusicUI/                    # iOS：画面层（UI / Features）
│  │  ├─ Package.swift
│  │  ├─ Sources/JZUI/…
│  │  └─ Sources/JZFeatures/…       # 子目录 = 模块（Shell/Discover/Search/Player/…）
│  └─ JZMusicAdapters/              # iOS：实现层（Network / Platform / Audio）
│     ├─ Package.swift
│     ├─ Sources/JZNetwork/…
│     ├─ Sources/JZPlatform/…
│     └─ Sources/JZAudio/…
├─ Widget/                          # JZWidgets target
├─ UITests/                         # XCUITest
└─ docs/ → 指向仓库 docs（不复制）
```

**工程文件策略**：所有业务代码在 SwiftPM 包里，**新增 `.swift` 文件不需要改 `project.pbxproj`**（这是旧版最大的隐形税：1172 行手写工程文件、每 1.5 个提交改一次【码】）。App target 只保留入口/资源/三个 target 声明，极少改动；`check_pbxproj.py` 继续保留作兜底。

### 2.4 组合根：`AppContainer`

```swift
// App/AppContainer.swift —— 整个 App 唯一"知道实现"的地方
@MainActor
final class AppContainer {
    let core: CoreServices          // 身份/规则/阈值（值类型 + 纯函数）
    let settings: SettingsStore     // 唯一实例（禁止 static shared，见 G05）
    let files: FileStores           // 各域 JSON store（actor）
    let diagnostics: Diagnostics    // 只写端口 + 缓冲
    let network: NetworkStack       // HTTPClient + 适配器注册表
    let audio: AudioStack           // 播放器端口 + 音频会话仲裁 + 采集 + 助音混音
    let images: ImagePipeline
    let system: SystemSurfaces      // Now Playing / 远程命令 / 通知 / 深链 / 车载
    let engines: Engines            // Search / Stream / Lyrics / Cover / Download / Recognize / Heartbeat / Sleep / Migration
    let features: FeatureFactory    // 按模块造视图模型，只注入它需要的
}
```

规则：
1. **只构造一次**，在 App 启动时建好并往下传（SwiftUI `environment`）；不提供全局可变单例（旧版 `static let shared` 是两份 `SettingsStore` 事故的温床【需 NFR-ARCH-013】）。
2. 每个 Feature 的视图模型只拿它需要的 2–5 个依赖（由 `FeatureFactory` 提供），不拿整个容器。
3. 测试可以构造**第二个**完全独立的容器（不同 Fake 实现），不需要"重置单例"这种反模式。

### 2.5 被否方案（记录理由，避免三个月后又吵一遍）

| 方案 | 为什么否 |
|---|---|
| 单 App target + 目录约定 + 闸 | 旧版就是这样：闸只能扫已知写法，视图层照样能调网络/拼 URL；"改一处坏一片"正是没有编译期边界 |
| 每个功能一个 SPM target（17 个） | target 依赖声明变成新的手工维护面；收益（功能间隔离）低于成本；真边界已在包一级挡住 |
| 第三方架构框架（TCA 等） | 违反 C15【需】；且引入一整套自己的概念，Agent 学习成本高、出错时排查更深 |
| MVVM + 全局单例服务 | 旧版正是这套；问题不在 MVVM，在"任何地方都能拿到可写单例" |
| 在旧工程上原地分层重构 | 需求已判定"重写"；旧工程 139 个 Swift / 5.19 万物理行（3.68 万非空行）+ 1,172 行手写工程文件，原地改等于重建 |

---

## §3 模块总览

### 3.1 模块总表（17 个）

> 复杂度：S＝简单（纯展示/纯规则）、M＝中等（有并发/有状态）、L＝复杂（并发 + 多源 + 跨设备行为）。
> 规模预算是"实现完预计行数"的量级，不是硬闸（硬闸是单文件 ≤600 行）。

| # | 模块 | 一句话职责 | 落在哪个 target | 对应需求 | 复杂度 | 预算 |
|---|---|---|---|---|---|---|
| 1 | 外壳与导航（含 iPad） | 开屏、5 Tab 保活、MiniPlayer、全屏播放页、iPad 侧栏两栏、路由/深链 | `JZFeatures/Shell` | FR-APP-001~012、FR-IPAD-001~009 | L | 2,600 |
| 2 | 设计系统 | 纸墨朱砂令牌、语义字体、组件、动效、无障碍、按压反馈 | `JZUI` | NFR-UI-001~006 | M | 3,000 |
| 3 | 发现页 | 10 个模块、三态、每日缓存、下拉刷新、不造假 | `JZFeatures/Discover` | FR-HOME-001~014 | L | 2,000 |
| 4 | 搜索 | 四平台并发、四档范围、联想、历史、分页、焦点 | `JZFeatures/Search` + `JZDomain/SearchEngine` | FR-SRCH-001~015 | L | 2,600 |
| 5 | 歌曲列表模板 | 一套骨架：播放全部/随机/本页搜索/定位/行操作，9+ 列表页复用 | `JZUI` + `JZFeatures/Shared` | FR-PLAY-003/004、FR-HOME-006/007 | M | 1,200 |
| 6 | 取流与音源 | 本地优先、并行、验真、伪源闸、坏源黑名单、离线短路、三档音质 | `JZCore/StreamRules` + `JZDomain/StreamEngine` + `JZNetwork` | FR-SRC-001~012 | L | 3,600 |
| 7 | 播放 | 队列、四模式、推进、预取、后台/锁屏、断点、缓存、失败策略 | `JZCore/PlaybackReducer` + `JZDomain/PlaybackEngine` + `JZAudio` + `JZFeatures/Player` | FR-PLAY-001~017 | L | 5,500 |
| 8 | 歌词 | 单入口、身份闸、逐字/行级、偏移、对齐、缓存、空态 | `JZDomain/LyricsEngine` + `JZFeatures/Player/LyricsPane` | FR-LYR-001~011 | L | 2,200 |
| 9 | 识曲 | 单按钮、暂停音乐、双通道、官方顺序 + 身份/时长闸、其它版本 | `JZDomain/RecognizeEngine` + `JZPlatform/WebKit` + `JZFeatures/Recognize` | FR-REC-001~011 | L | 2,200 |
| 10 | 收藏 / 最近 / 历史 | 收藏一致、最近 50、搜索历史 20、识曲历史 50、重复复核、展示一致 | `JZDomain/LibraryStore` + `JZFeatures/Library` | FR-FAV-001~008 | M | 1,800 |
| 11 | 下载与文件 | 三档、校验、后台、三组列表、行操作、本地播放、保存位置、存储自检 | `JZCore/DownloadReducer` + `JZDomain/DownloadEngine` + `JZPlatform` + `JZFeatures/Downloads` | FR-DL-001~015 | L | 4,200 |
| 12 | 本地导入与写回 | 文件导入、补全有状态、元数据编辑、写回（音频体不动）、去重 | `JZDomain/LocalLibrary` + `JZPlatform/TagWriter` + `JZFeatures/Downloads` 子页 | FR-LIB-001~008 | M | 2,000 |
| 13 | 歌单导入 | 四家分享链接 → 本地快照（零请求）、替换、上限 | `JZDomain/PlaylistImportEngine` + `JZNetwork` + `JZFeatures/Library` | FR-IMP-001~006 | M | 1,400 |
| 14 | 心动模式 | 五路信号、熟悉度、理由、去重惩罚、预取接续、末尾不回 | `JZDomain/HeartbeatEngine` + `JZFeatures/Player` | FR-HB-001~008 | L | 1,800 |
| 15 | 助眠 | 84 环境音、分层混音、定时淡出、下载缓存、与音乐互斥 | `JZDomain/SleepEngine` + `JZAudio/SleepMixer` + `JZFeatures/Sleep` | FR-SLEEP-001~008 | M | 1,800 |
| 16 | 设置 | 11 组、外观三档、缓存配置、数据清理、固定行为、单实例、诊断入口 | `JZDomain/SettingsStore` + `JZFeatures/Settings` | FR-SET-001~014 | M | 1,600 |
| 17 | 系统面与数据 | 锁屏/后台/耳机键、Widget、Intents、车载、通知、分享、迁移、诊断导出、存储自检 | `JZPlatform` + `JZDomain/Migration` + `JZFeatures/Settings` 子页 | FR-SYS-001~008、FR-DATA-001~007、FR-MULTI-001~007 | L | 3,600 |

### 3.2 模块 → 引擎 → 端口（谁调谁）

```
Shell ──────────────► FeatureFactory（造各模块视图模型）
Discover ───────────► DiscoverFeedEngine（10 个 feed 并发 + 每日缓存）──► Chart/Discover 适配器
Search ─────────────► SearchEngine ──► SearchAdapter×4 ──► HTTPClient
SongList 模板 ──────► QueueStarter ──► PlaybackEngine.start(PlayQueue)
Stream（被 Playback 调）─► StreamEngine ──► StreamAdapter×12 ──► HTTPClient + StreamVerifier
Playback ───────────► PlaybackEngine（reducer）──► AudioPort（AVPlayer）+ StreamEngine + LyricsEngine(歌词不阻塞起播)
Lyrics ─────────────► LyricsEngine ──► LyricsAdapter×6 ──► IdentityGate
Recognize ──────────► RecognizeEngine ──► CapturePort + RecognizeAdapter×2 ──► IdentityGate
Library ────────────► LibraryStore（收藏/最近/历史）+ FavoriteState（唯一可写收藏）
Downloads ──────────► DownloadEngine（reducer）──► BackgroundDownloadPort + FileStore + IntegrityVerifier
LocalLibrary ───────► TagStore + FileImporter + MetadataMatcher（策略，非身份）
PlaylistImport ─────► PlaylistImportEngine ──► ImportAdapter×4
Heartbeat ──────────► HeartbeatEngine（纯推荐）+ PlaybackEngine（追加）
Sleep ──────────────► SleepEngine + SleepMixer ──► AudioSessionArbiter（与音乐互斥）
Settings ───────────► SettingsStore（唯一可写实例）──► FileStore
System/Data ────────► NowPlayingPort / IntentInbox / MigrationEngine / Diagnostics（只写）
```

**关键约束**：
- 只有 `PlaybackEngine` 能调 `AudioPort`；只有 `StreamEngine` 能调 `StreamAdapter`；只有 `LibraryStore` 能写收藏。**"唯一入口"由可见性 + 依赖注入实现，不靠自觉。**
- `Diagnostics` 是**只写**端口：产品逻辑拿不到读 API（旧版"诊断读数决定行为"的复发点【需 NFR-ARCH-005】）。

### 3.3 原型画面 → 模块映射（确保原型没有"无主画面"）

> 2026-12-20 注：原型 v1 从未评审、只作布局参考（P13-A）；下表仅记录当时的画面—模块映射，**不作为验收清单**；实际屏幕以需求 + U 表为准（v3 已新增关于页/播放诊断/深链提示等）。

| 原型画面 | 模块 | 备注 |
|---|---|---|
| 01 开屏 / 02 发现 / 03–05 搜索 | 1 外壳 / 3 发现 / 4 搜索 | 搜索页含"未提交不空态"状态机 |
| 06–07 播放页（封面 / 歌词） | 7 播放 / 8 歌词 | 播放页 = 容器 + 面板（§8.2） |
| 08 收藏 / 09 下载 / 10 列表页 | 10 收藏 / 11 下载 / 5 列表模板 | 列表页 9 处复用同一模板 |
| 11 编辑歌曲信息 | 12 本地导入 | "文件是真相"逐字段状态 |
| 12–14 识曲 | 9 识曲 | 三态：开始/聆听/结果 |
| 15 助眠 / 16 我的歌单 / 17 导入歌单 | 15 助眠 / 13 歌单导入 | 快照零请求 |
| 18 设置 / 19 关于 / 20 播放诊断 / 21 保存位置 | 16 设置 / 17 系统面与数据 | 关于页四项在 17 |
| P1–P4 iPad | 1 外壳（iPad 布局策略） | 同一批 Feature，另一套外壳 |
| 弹层 6 个 | 7 / 11 / 10 | 播放列表、音源详情、下载音质、更多、重复复核、导出诊断 |

---

## §4 逐模块技术方案

> 每个模块给五件事：**职责 / 技术方案 / 为什么这么选（含被否方案）/ 依赖 / 判据挂钩**。
> 所有阈值与优先级一律引用需求 §9，本文件不另立口径。

### 4.1 外壳与导航（含 iPad 外壳）

- **职责**：开屏、5 Tab 保活、MiniPlayer、全屏播放页、iPad 侧栏两栏 + 常驻播放器、路由与深链、Tab 角标。
- **技术方案**
  1. `RootShell` 协议两实现：`PhoneShell`（自绘 5 格 TabBar + 每 Tab 一个 `NavigationStack`）／`PadShell`（`NavigationSplitView`：侧栏 5 目的地 + 内容两栏 + 常驻播放条）。
  2. **Tab 保活**：`TabHost` 为每个已访问 Tab 保留视图（ZStack + 可见性），**首次访问才创建**；不预热、不预跑网络（FR-APP-009）。
  3. **启动**：`LaunchCoordinator` 四阶段 = ①用缓存渲染首帧（无骨架闪烁）②恢复播放快照 ③迁移检查 ④后台刷新；**禁止 sleep/asyncAfter 排序**（NFR-REL-005，闸 G04）。
  4. 开屏：`SplashTimeline` 常量（三拍约 1.5s，含起拍合计 1.58s）+ Reduce Motion 0.65s 静态；固定浅色纸底、冷启动一次、点即跳过（2026-12-20 P3-A 拍板；需求 D-10）。
  5. 路由：每个 Tab 一个 `Route` enum；`AppRouter` 单一；深链/Intents 统一进 `IntentInbox` 再转路由（FR-APP-012）。
  6. iPad：`LayoutMetrics`（宽度断点 + 尺寸类）决定单列/两栏/侧栏图标态；键盘快捷键用 `.commands`（FR-IPAD-006）。
- **为什么**：旧版 `RootTabView` 355 行里混了启动时序、Tab 预热、MiniPlayer 让位；启动靠 `asyncAfter(0.10)` 与 `sleep`【码 ONE-ENGINE §七】。新架构外壳只做容器，时序用真信号（数据就绪/开屏结束）。
- **被否**：`TabView` 原生保活（状态不可控、无法自绘底栏）；每 Tab 各自持有播放器（旧版曾两套播放器出声）。
- **依赖**：`JZFeatures/Shell` → Domain 的 `PlaybackStateProviding`、`AppRouting`；`JZUI`。
- **判据**：FR-APP-001~012、FR-IPAD-001~009；UI 用例：Tab 保活、MiniPlayer 不遮挡最后一行、返回位置、iPad 1/3 分屏不重叠。

### 4.2 设计系统（JZUI）

- **职责**：纸墨朱砂令牌、语义字体、共享组件、动效、触觉、无障碍、按压反馈。
- **技术方案**
  1. `Theme` 只有三组自定义色（纸/纸浮/朱砂）+ 语义色（错误/警告/成功/分隔线）；**错误永不用朱砂**。
  2. 字体只暴露**角色**（`Theme.Text.title / section / songTitle / meta / caption`），角色内部用语义字体（支持 Dynamic Type）；视图里写不出字号数字。
  3. 间距 4pt 基数、圆角分级、行高/封面/MiniPlayer/底栏尺寸都在 `Theme.Metrics`；可点区 ≥44 由组件保证。
  4. 组件：`SongRow`（含封面/心形/无源置灰/朗读合并）、`SectionHeader`、`PlayAllBar`（播放全部/随机）、`LoadableSection`（加载/失败/空/离线四态）、`FailureRow`、`Chip`、`SheetScaffold`、`PressFeedback` 修饰符（全局点击反馈唯一实现）。
  5. 动效：命名曲线 + 时长常量；`@Environment(\.accessibilityReduceMotion)` 自动降级。
- **为什么**：旧版有 `Tokens.swift` 但仍有"硬编码字号"闸（说明绕过存在）【码 §4.4】；新架构把"值"收进类型，视图只能引用角色，**写错没有 API**。
- **被否**：每个页面自建样式（旧版 39 个 View 各自写）；引入设计系统第三方库（违反 C15）。
- **依赖**：`JZCore`（纯值）、SwiftUI。
- **判据**：NFR-UI-001~006；闸 G12（禁止硬编码字号/颜色/行高）；AX5 与深色截图走查。

### 4.3 发现页

- **职责**：10 个模块（D-09 顺序）、三态、每日缓存、下拉刷新、不造假、模块显隐规则。
- **技术方案**
  1. `DiscoverFeedEngine`：每个 section 一个 `DiscoverSection`（id/title/loader/viewModel），`TaskGroup` 并发加载（最大并发 4），单块失败不影响其它块。
  2. **每块独立状态**：`.loading/.loaded/.failed(AppFailure)/.hidden`；显隐策略集中在 `DiscoverSectionPolicy`（内容型→失败行+重试；个性化型→无数据隐藏，D-14/D-15）。
  3. **每日缓存**：key = section + 本地日；首帧同步读缓存（无骨架闪烁），后台 revalidate；跨天/回前台重取（FR-HOME-005）。
  4. **不造假**：无数据就是失败/隐藏；旧版"冷启动 40 首种子"特判**不继承**【码 ONE-ENGINE §六】，断网首启给失败行 + 重试（FR-HOME-002/003）。
  5. 榜单模块与榜单页：官方名次原样，不重排、不做"原唱筛选"（FR-HOME-006）。
- **为什么**：旧版 `DiscoverView` 1,125 行、各模块显隐不一致、B 站行首屏套动画修复过；拆成 section 协议 + 策略表后，新增模块只加一个 section。
- **被否**：一个巨型 feed 一次请求（失败即全空）；首页假数据兜底（违反 P3）。
- **依赖**：`DiscoverFeature` → `DiscoverFeedEngine`（Domain）→ 榜单/歌单/歌手 adapters（Network）。
- **判据**：FR-HOME-001~014；断网遍历 10 块无一处"看起来正常的假列表"。

### 4.4 搜索

- **职责**：四平台并发、合并去重、四档范围、联想、历史、分页、无源显隐、焦点不丢。
- **技术方案**
  1. `SearchEngine.search(SearchRequest, deadline)`：4 个 `SearchAdapter` 并发 → 每平台独立状态 → 合并去重（`SearchDedupePolicy`：不剥括号，版本保留两条）→ 排序 → 返回 `SearchOutcome`（结果 + 平台状态 + 合并/去重数）。
  2. **范围过滤**是纯函数（`SearchScopeFilter`）：歌名/专辑包含、歌手严格相等（只做繁→简）、任一位命中即过（FR-SRCH-005）。
  3. **搜索页状态机**：`idle → typing → submitted(query) → results/failed(empty)`；输入词与提交词分离；未提交不出空态；清空输入同时清提交词（FR-SRCH-007）。
  4. **焦点结构**：搜索框在**固定 header 容器**，不在 `List` 段头、不随结果/计数行条件插入；`@FocusState` 单一来源（FR-SRCH-015）。
  5. 联想：300ms 防抖（Feature 层）+ 2.5s 预算（`TimeBudget`）；面板从搜索框下沿展开（固定锚点）。
  6. 无源：默认可见但置灰 + "暂无音源"，点击只提示；可展开"隐藏 N 首"（FR-SRCH-012）。
- **为什么**：旧版 `SearchTabView` 562 行、焦点 6 个版本修不住（根因是输入控件在段头）；新架构把"固定容器 + 状态机"变成模板，模板本身被 UI 用例锁住。
- **被否**：把搜索框放进每个列表页的段头（旧版 6 个页面都踩）；用一个全局搜索状态（多入口会串）。
- **依赖**：`SearchFeature` → `SearchEngine` → `SearchAdapter×4`；`LibraryStore`（历史）。
- **判据**：FR-SRCH-001~015；真机逐字符键盘判据（键帽像素占比 >0.25）不可用文本值替代【需 §5.0】。

### 4.5 歌曲列表模板（一套骨架）

- **职责**：榜单页/歌单页/歌手页/新歌页/收藏页/最近页/下载页/我的歌单/搜索结果共用一套列表骨架。
- **技术方案**
  1. `SongListScreen`（JZUI 外观）+ `SongListModel`（Features/Shared）：头部动作（播放全部/随机/本页搜索/定位当前）、行操作（点行/心形）、计数行、分页、本地搜索、定位与"不在列表"提示。
  2. 点行唯一入口：`QueueStarter.play(from: model.visibleRows, tapped: id, origin: .userListTap)` —— **取的是"当前可见那一列"**（筛选后，D-22）。
  3. 行数据只用 `DisplayedTrack`（展示身份快照）；心形状态来自 `FavoriteState` 投影（单一源）。
- **为什么**：ONE-ENGINE §五 明确记录 9 个页面各自手抄"播放全部 + 随机 + 本页搜索 + 计数"【码】；模板化后新增列表页 = 写一个 data source 配置。
- **被否**：每个列表页自己拼 toolbar（旧版）；把模板做成通用泛型大组件（类型爆炸、难读）。
- **依赖**：`JZUI`（外观）、`JZDomain`（QueueStarter/FavoriteState）。
- **判据**：FR-PLAY-003/004、FR-HOME-006/007；任何列表点第 N 行 = 第 N 首 + 整列队列；筛选态队列 = 筛选后。

### 4.6 取流与音源

- **职责**：从"这首歌"到"一条能播的音频"，含本地优先、并行、择优、补源、验真、黑名单、离线短路、失败分类。
- **技术方案**
  1. `StreamEngine.resolve(target, policy, deadline)` 固定顺序（FR-SRC-001）：**离线短路 → 本地文件/播放缓存 → 本平台多后端并行 → 质量择优 → 跨平台补源 → 验真 → 可用**。
  2. **Deadline 绝对预算**：所有腿共享同一个截止时刻；每腿只拿 `min(自身预算, 剩余)`；8 秒总预算（FR-SRC-002），到期未回的结果丢弃。
  3. `StreamVerifier`（纯规则 + 头嗅探）：容器魔数、体积 ÷ 时长反推码率、合理区间、占位文件（约 181,521 B）、`.mgg`/`O4M` 加密包、HTML 200 一律拒收（FR-SRC-004/005/006）。
  4. 音质：320k 优先；仅当只有无损源时允许无损并在 UI 标注（D-03）；下载三档另走下载链。
  5. `SourceBlacklist`：按当前曲记 URL + 指纹，切歌清空；同曲最多换 3 条，全失败才按"用户意图/自动续播"分流（FR-SRC-007、FR-PLAY-006）。
  6. **跨平台补源**必须过身份闸（同录音 + 时长差 ≤12s，D-01），不过闸不用。
- **为什么**：旧版 `URLResolver` 967 行 + `SourceAdapters` 766 行，22 秒事故是"三条腿串行叠加"；新架构用绝对 Deadline + 纯规则，**叠加在类型上不可能**。
- **被否**：每个调用方各自 `timeout:`（旧版 38 处）；"先试 A 再试 B 再试 C"的串行链（抖动放大）。
- **依赖**：`JZCore/StreamRules`（验真规则/黑名单/质量择优）、`StreamAdapter×12`（Network）。
- **判据**：FR-SRC-001~012；弱网 trace 点歌→出声 ≤8s；飞行模式 ≤1s 出"等网"且不跳歌。

### 4.7 播放

- **职责**：队列、四模式、推进、预取、后台/锁屏、断点、播放缓存、失败策略。
- **技术方案**
  1. **纯 reducer**（`JZCore/PlaybackReducer`）：`PlaybackState`（queue/index/mode/phase/position/duration/resolved/prefetch/blacklist/generation/intent）+ `PlaybackEvent` → `(state, [Effect])`。副作用由 `AudioPort` / `StreamEngine` 执行，全部带 `generation`，过期即丢。
  2. `PlaybackEngine`（Domain actor）：事件串行入口（用户命令、时间回调、item 结束/失败、打断、路由变化、恢复）；对 Feature 只暴露命令 API，不暴露可变状态。
  3. **队列语义**：`QueueFactory.make(visible:tapped:)`（§5.5）；四模式见 FR-PLAY-002；推进规则见 FR-PLAY-005；心动是第 4 模式但走独立引擎。
  4. 失败策略由 `intent` 分支：用户点的歌失败 → 停在该首说明（换源/等网）；自动续播失败 → 允许跳，连续 3 首无源停住（FR-PLAY-006）。
  5. 预取：`PrefetchPlanner` 纯函数（剩余 20–30s、仅列表/随机、换队列取消、失败重试 ≤2）；执行走 `StreamEngine`。
  6. 快照：`PlaybackSnapshotStore`（起播/换歌/每 10s/暂停/播完/退后台/断设备写入；恢复条件 FR-PLAY-012）。
  7. 播放缓存：整首落盘、只缓存验真字节、复用前复核身份、按首数上限淘汰（FR-PLAY-011）。
     旧版有**三套音频缓存**（PlaybackCache / 心动 `Caches/Heartbeat` / 助眠 SleepSounds）各自淘汰【码】；新版合并为一个 `MediaCache`（命名空间 + 统一 LRU + 统一上限，§6.5）。
- **为什么**：旧版 `AudioPlayer` 2,426 行、63 次提交触达、迟到事件 1.2s 特判；reducer 后"什么事件在什么状态做什么"可穷举测试（WSL 上跑 1 万条事件序列），平台层只剩 AVPlayer 薄适配。
- **被否**：继续在 `AudioPlayer` 上加锁与特判（旧版已证明越加越乱）；`AVQueuePlayer`（真 gapless 明确不做，W 级）。
- **依赖**：`JZCore`（reducer/rules）、`JZAudio`（AudioPort/NowPlaying/会话）、`StreamEngine`。
- **判据**：FR-PLAY-001~017；后台连播、锁屏命令、打断恢复走真机矩阵（Q 类）。

### 4.8 歌词

- **职责**：取词、身份闸、逐字/行级、偏移、对齐、缓存、空态。
- **技术方案**
  1. `LyricsEngine.fetch(song, audioDuration, deadline)`：候选（6 源）→ **每一条候选过身份闸** → 优先级（逐字 > 行级；官方词 > 名字搜源；行数阈值 3/6，D-02）→ 对齐（按实测时长换算，比例写入来源说明）→ 缓存（4 小时 TTL，key 带身份）。
  2. 解析在 `JZCore`：LRC/LRC-逐字、KRC（纯 Swift 解密）、QRC；deflate 走 `DecompressPort`（Linux 测试用假实现，macOS 用系统实现；`known_fail` 只减不增）。
  3. Feature `LyricsPane`：当前行强调、点行 seek、滚开出现"回到当前"、偏移三键、字号三档、Reduce Motion 跳行。
  4. 不串歌：缓存条目带歌名/歌手/时长，复用时复核；错词不入本歌缓存（FR-LYR-009）。
- **为什么**：旧版歌词 41 次关键词触达、《发如雪》5 连轮；根因是"候选没身份闸 + 缓存没身份"；新架构把身份闸做成取词流水线的必经步骤。
- **被否**：先贴词再校验（会闪错词）；按名字搜源直接贴（串版本）。
- **依赖**：`JZDomain/LyricsEngine`、`LyricsAdapter×6`、`IdentityEngine`。
- **判据**：FR-LYR-001~011；两首同名不同版本互不污染。

### 4.9 识曲

- **职责**：单按钮采集、暂停音乐、双通道识别、结果选择闸、其它版本、历史、错误文案。
- **技术方案**
  1. `RecognizeEngine` 状态机：`idle → listening(倒计时) → resolving → done/failed`；离开页面/切 Tab/开播放页即取消（FR-REC-002）。
  2. 采集：`AudioCapturePort`（AVAudioEngine，音频只在内存、不落盘、不上传）；采集前经 `AudioSessionArbiter` 暂停音乐。
  3. 双通道并行：酷狗 PCM 指纹 + 网易（WKWebView 跑 `afp_wasm_b64.js`，隐藏 1×1）；6 秒先问酷狗，早命中提前收工（FR-REC-003）。
  4. 结果选择：**官方顺序 + 身份/时长闸（≤5s）+ 歌手硬闸**；无一条过闸 → 退"其他版本"的原唱 → 再没有 → 不给播放键（FR-REC-004/005）。
  5. 队列：主结果 + 其他版本（展示顺序），当前项 = 主结果（FR-REC-011）。
  6. `afp.wasm` 按 D-16 保留但**隔离在端口后面**：删/换通道不影响业务；缺资产时降级单通道并在诊断里可见。
- **为什么**：旧版主结果错 2 次（剪辑版/翻唱）、wasm 无授权；新架构"官方顺序 + 闸"不做打分，端口隔离控制风险。
- **被否**：恢复 8 因子打分（D-04 明确不恢复）；内录（W 级）。
- **依赖**：`RecognizeEngine`、`AudioCapturePort`、`NeteaseFingerprintPort`（WebKit）、`IdentityEngine`。
- **判据**：FR-REC-001~011；构造"同名不同歌手/剪辑版"样本不自动播；无网/无权限文案正确。

### 4.10 收藏 / 最近 / 历史

- **职责**：收藏、最近 50、搜索历史 20、识曲历史 50、疑似重复复核、展示一致性。
- **技术方案**
  1. `LibraryStore`（Domain actor）：**唯一可写收藏**；对外只发 `FavoriteState` 投影（可观察），任何心形/列表读同一源（FR-FAV-001）。
  2. 存储：收藏 / 最近 / 搜索历史 / 识曲历史各一个 JSON（原子写 + 备份）；上限与去重规则在 `JZCore/LibraryRules`。
     **旧版把"收藏"拆成 6 个文件**（主表 + 日期 / 指纹 / 别名 / 复核 / 回填状态【码】）——新版合并成**一个收藏域**，其余只做派生索引，同一事实不再多份落盘。
  3. **展示一致性**：所有界面用同一 `DisplayedTrack` 构造（行 → 快照），保存收藏时存快照；任何界面不再二次解析改写（FR-FAV-007）。
  4. 重复复核：`DuplicateSuggestion`（高相似+同时长）→ 合并（留音质好的）/不是同一首/撤销上一次合并。
- **为什么**：旧版两份收藏状态源、雨爱展示三次不一致；根因是"每次显示重新取一次数据"；新架构存快照 + 单一 store。
- **被否**：收藏只存 id、显示时实时解析（会随源变化，旧版事故）。
- **依赖**：`LibraryStore`、`JZCore` 规则、`FileStore`。
- **判据**：FR-FAV-001~008；四处截图逐字段一致；收藏 10 首杀进程重开仍在。

### 4.11 下载与文件

- **职责**：三档下载、校验、后台、管理、本地播放、保存位置、文件一致性、存储自检。
- **技术方案**
  1. **`DownloadReducer` + `DownloadEngine`**：状态 `queued/resolving/downloading(progress)/verifying/completed/failed/cancelled`；事件来自用户、网络进度、完成回调、校验结果；非法迁移回安全态并给原因。
  2. 唯一入口 `DownloadFlow`：播放页/结果行/收藏页/下载页都走它（FR-DL-001）；三档选择与"只有低档"确认（FR-DL-002）。
  3. 后台会话：`BackgroundDownloadPort`（URLSession background + AppDelegate 回传）；完成后本地通知（可拒）。
  4. 校验：实收体积 ≥ 声明 95%、容器头复核；失败删残file、**不自动重试**（左滑手动重试）（FR-DL-004）。
  5. 文件：`歌手 - 歌名 [平台].扩展名` + `Music/Lyrics/Cover` 三子目录；容器按文件头判定；保存位置变更只影响之后（FR-DL-007/011）。
  6. 记录-文件一致：`FilePresenceCheck` 标"文件丢失"并可重下；下载中不出进度条以外状态（FR-DL-012/015）。
- **为什么**：旧版 `DownloadManager` 3,662 行 + 146 次触达 + 8 崩溃；根因是后台回调和前台状态混在一个对象里；reducer + 端口把"事件从哪来"和"状态怎么变"分开。
- **被否**：断点续传（平台限制，W）；前台下载（C9 要求后台会话）。
- **依赖**：`DownloadEngine`、`BackgroundDownloadPort`、`FileStore`、`JZCore/DownloadRules`。
- **判据**：FR-DL-001~015；断网中断标失败、恢复后手滑重试成功；已完成行不显示进度条。

### 4.12 本地导入与元数据写回

- **职责**：导入本地文件、读标签、补全、编辑、写回、对齐检查、去重。
- **技术方案**
  1. 导入：系统文件选择器多选 + App 目录浏览；有进度、可取消、不残留。
  2. **补全队列有状态**：`MetadataCompletionQueue`（pending/processing/done/failed，预算 + 失败上限 + 落盘恢复）；**不是常驻任务**（FR-LIB-002）。
  3. 编辑：`ManualOverrides` 锁定手填字段，自动匹配不覆盖（FR-LIB-003）。
  4. 写回：`TagWriterPort`（只替换标签帧，**音频体一字节不改**；失败保留原文件；写完回读校验；自报成功但读回不一致记失败）；不支持容器只写旁车并明确告知（FR-LIB-005/006）。
  5. 本地与在线同一首去重（`NameMatch` 原语，不新造口径）。
- **为什么**：旧版"每次启动只补 3 首、跑 20 个版本"的常驻任务事故；新架构把一次性任务做成显式队列 + 完成标记。
- **被否**：每次启动全量扫库重跑（旧版事故）；写回只改记录不改文件（违反 D-18"文件是真相"）。
- **依赖**：`LocalLibrary`、`TagWriterPort`、`MetadataMatchPolicy`（策略，非身份）、`FileStore`。
- **判据**：FR-LIB-001~008；第三方工具打开写入后的文件标签正确、可播、时长不变。

### 4.13 歌单导入

- **职责**：四家公开歌单链接 → 本地快照；替换；上限；管理。
- **技术方案**
  1. `PlaylistImportEngine`：链接识别（四家正则 + 分享文案抠链接）→ 拉取（适配器）→ 生成**快照**（歌名/歌手/专辑/时长/封面/平台 id）→ 按"平台+歌单 id"替换旧快照。
  2. **零请求详情**：打开我的歌单/播放只用快照；无源曲按统一失败文案（FR-IMP-002/006）。
  3. 上限 1000 首、大歌单进度、失败明确原因（私密/失效/不识别），不假装成功（FR-IMP-004）。
- **为什么**：旧版快照逻辑混在 UI/服务里；新架构纯 Domain + 适配器，测试可喂夹具。
- **被否**：实时刷新远程歌单（W）；把导入歌单当收藏（语义不同）。
- **依赖**：`PlaylistImportEngine`、`ImportAdapter×4`、`JZCore/ImportRules`。
- **判据**：FR-IMP-001~006；断网打开已导入歌单列表完整。

### 4.14 心动模式

- **职责**：第 4 种播放模式：五路信号、熟悉度、理由、去重惩罚、预取接续。
- **技术方案**
  1. `HeartbeatEngine`（纯推荐 + 信号存储）：下载/收藏/导入歌单/搜索/播放五路信号按时间衰减；熟悉度滑杆（默认 1:3，D-05）；"不感兴趣"对歌手 ×0.15 直到一键恢复。
  2. 理由：取最强证据（下载/收藏/导入/搜索/常听歌手/同风格），文案与证据一致（FR-HB-003）。
  3. 去重与惩罚：本会话已播/不感兴趣/已在队列不选；同歌手连播与最近听过降权。
  4. 接续：提前算下一首并预取；失败降级（等 ≤10s → 现场算 → 列表顺序 + 提示），**不静默停**（FR-HB-006）。
  5. 队列只追加、末尾不回开头（FR-HB-007）；落码走 `PlaybackEvent.heartbeatAdvance` + `PlaybackEngine` 的 `HeartbeatNextProviding`（T1/T11）。
  6. 状态：`Data/HeartbeatState.json`（播放事件 ≤600 + 不感兴趣）；第五路导入信号只读 `Data/ImportedPlaylists.json`（IMP 未落地→空）；播放事件由 `HeartbeatPlayRecorder` 订阅播放状态近似记录（T7）；不建 `Caches/Heartbeat`（整首缓存复用 `MediaCache`，D-06 不升档）。
- **为什么**：旧版设计稿与实现两套参数（D-05）；新架构参数进唯一表 + 断言钉住；推荐是纯函数，可采样验证。
- **被否**：后台升档（D-06 不做）；协同过滤（W）。
- **依赖**：`HeartbeatEngine`、`LibraryStore`（信号）、`PlaybackEngine`（追加）、`StreamEngine`（预取）。
- **判据**：FR-HB-001~008；连听 6 首不重复、不连 3 首同歌手；锁屏连听间隔 ≤2s。

### 4.15 助眠（M7-S3 实现口径，2026-12-18）

- **职责**：84 种环境音、分层混音、定时淡出、下载缓存、与音乐互斥、断网提示。
- **技术方案（实测落点）**
  1. **纯逻辑在 JZCore**：`Policies/SleepPolicies`（全部数字/上限/路径名）、`SleepCopy`/`FailureCopy`（文案）、`SleepRules`（`FadePlanner` 30s 线性、`SleepMixRule` 0.7/clamp/1√n/包络、`SleepTimerRules` 1–720/clamp/绝对时间剩余、`SleepAssetRules` 文件名/占用/LRU/校验）。
  2. **引擎/状态在 JZDomain**：`SleepEngine: SleepServing` actor（事件驱动状态机；层/音量/定时/淡出/暂停/保留/让位/资产投影/诊断；不 sleep、不 Timer、不碰 AV/文件/网络）；`SleepPresetStore`（`JSONFileStore` → `Documents/Data/SleepPresets.json`，只存自定义，`.bak` 恢复）；`SleepAssetStore`（下载 > 缓存 > 在线；离线短路；200MB cache LRU；downloads 不淘汰；整类下载；in-flight 合并）；`SleepCatalog*.swift`（84 音/8 类/6 内置，只读静态目录，只放相对 path）。
  3. **平台薄适配**：`SleepMixerLive`（JZAudio；`AVAudioEngine` 多层 + 双 `AVAudioFile` 交替循环 + 单层音量 + 暂停恢复 + 中断/路由事件；不配 session、不写 Now Playing）；`SleepAssetFileLive`（旧目录名 `SleepSounds`；downloads 排除备份；原子写）；`SleepSchedulerLive`（JZPlatform；`ContinuousClock` 一次性定时/节拍）；`SleepSourceAdapter`（JZNetwork；唯一 `baseURL`）。
  4. **互斥/锁屏**：`AudioSessionArbiter`（JZDomain）唯一 owner（music/sleep/recognize），兼 `AudioSessionPort`/`RecognitionCaptureSessionPort`/`AudioOwnerArbitrating`/`AudioOwnerRouting`；切换顺序 = 置新 owner → 清旧锁屏 → 旧 owner yielder 恰好一次 → 新 owner(playback) 才激活会话；切换途中不 deactivate；旧 owner 迟到 release 无效；sleep 写「助眠模式/层名/整夜循环或定时中」，sleep owner 时远程只收 play/pause/toggle，忽略 next/prev/seek；music owner 恢复歌名（旧 2.4.110 回归）。
  5. **入口/页面**：发现页 ☰ 抽屉（只有「助眠模式」一个入口，无占位）+ 右上月亮入口；助眠页 push 在发现栈内、保留五 Tab、隐藏歌曲迷你条；8 分类/2 列网格/组合/定时/下载菜单/底部混音条/音量 sheet。
  6. **定时**：15/30/60/90 或自定义 1–720 分钟；到点先 30s 线性淡出再停（`FadePlanner` 按绝对 elapsed 算，不累加步数；后台超时 `reconcile`）；暂停中淡出走完并 retained；淡出中用户开始/恢复/套组合/重置取消淡出；暂停/无层到点清定时不置 retained；重置保留定时。
  7. **源/身份**：U13 许可与 84 条可达性**本轮未核**（不联网/不真机）；换源只改 `SleepSourceAdapter`；不可达/离线明确提示（`FailureCopy`，notice 持久到关闭/重试成功）。
- **为什么**：旧版助眠无文档、84 音源、无声源许可核验（U13）、混音/定时/互斥/锁屏各自为政；新架构端口 + 适配器隔离风险、owner 仲裁显式、纯逻辑可测。
- **被否**：自带离线音频包（W，版权与包体）；与音乐混音（需求禁止）。
- **依赖**：`SleepEngine`、`SleepMixerPort`、`SleepAssetStoring`、`SleepScheduling`、`SleepPresetStoring`、`SleepSourceAdapting`、`AudioSessionArbiter`。
- **判据**：FR-SLEEP-001~008；定时到点先淡出 30s；两者不会同时出声；详见 `docs/dev/v3-M7-plan.md` §1.2/§9。

### 4.16 设置

- **职责**：11 组设置、外观三档、缓存配置、数据清理、固定行为、诊断入口、单实例。
- **技术方案**
  1. `SettingsStore`（Domain，唯一可写实例）：类型化 key + 默认值 + schema 版本 + 原子写 + 变更流（`AsyncStream<SettingsChange>`）。
  2. 11 组分组外观在 Feature；固定行为（音质偏好/换源/跳过上限等 9 项已下线）**写死为常量**，不建开关（FR-SET-012）。
  3. 外观：跟随系统/浅色/深色（FR-SET-002）；`Theme` 通过环境注入。
  4. 诊断入口：版本号（单一源）+ 播放诊断（只读视图）+ 导出诊断（FR-MULTI-004）。
  5. 不提供备份/同步/多档案入口（D-23）。
- **为什么**：旧版两份 `SettingsStore` 导致"开关看起来没生效"；新架构唯一实例 + 类型化 key + 变更流。
- **被否**：`@AppStorage` 满地用（读不到唯一源、迁移难）；把行为做成隐藏开关（旧版 9 项下线的历史）。
- **依赖**：`SettingsStore`、`FileStore`、`JZCore/SettingsSchema`。
- **判据**：FR-SET-001~014；改任一开关立即生效、重启保留；设置页无 9 项下线开关。

### 4.17 系统面与数据（锁屏 / Widget / Intents / 车载 / 迁移 / 诊断 / 存储自检）

- **职责**：锁屏与控制中心、后台音频、耳机键、Widget、3 个 App Intent、车载自动续播、通知、分享、旧数据迁移、诊断导出、存储自检。
- **技术方案**
  1. 系统面端口：`NowPlayingPort`（封面/歌名/进度）、`RemoteCommandPort`、`BackgroundAudioPort`、`NotificationPort`、`IntentInbox`、`SharePort`；规则纯函数：`CarAudioRules`（车机/蓝牙音频才算"车里"，USB/外放/耳机不触发，FR-SYS-005）。
  2. Widget：静态池按**本地日**轮换 3 首（4 组 × 6 首在 `JZCore/WidgetPolicies`；不依赖主 App 数据，C7 无 App Group）；点击 `jzmusic://discover` 落**发现页根部**（**M8 口径修订**：原写「点击深链到播放页」，但无 App Group/静态池不在主 App 数据里、冷启动无当前曲，落播放页只能空播或造假队列；见 `docs/dev/v3-M8-plan.md` K2）。
  3. Intents：3 个动作写进 `IntentInbox` → 回前台执行（FR-SYS-004）；深链（Widget/外部 URL）与 Intent 共用 `AppLinkPolicy` + `AppIntentRouter`；未知目标落发现页并提示、不白屏。
  4. 迁移：`MigrationEngine`（§6.4）：只读演练 → 复制到新格式 → 校验计数 → 写完成标记；幂等、断点、失败不动旧数据。
  5. 诊断：环形缓冲 200 条 + 源健康 + 版本/设备/设置摘要 → 导出 **单文件 JSON**（`诊断/diagnostics-<UTC>.json`；含下载未解决、收藏/最近播放紧凑摘要；<5MB 确定性裁剪）到"文件"App；**只写不读**（产品逻辑拿不到；唯一读点是诊断页与导出器）。
  6. 存储自检：`StorageAudit`（各目录占用/孤儿/废纸篓/导入暂存/tmp）+ 安全清理（二次确认）。
  7. **M8-S1 实现口径（2026-12-20 r2）**：`CarAudioRules`（JZCore 纯规则，复用 `AudioRoute.isCarLike`/`PlaybackMemoryRules`：重开恢复为暂停态、任意进度都记住、自然播完从 0 秒开始；无有效记忆才放热门；`CarAudioCoordinator` 恢复后补 `.command(.play)`）→ `CarAudioCoordinator`（JZDomain）→ `CarAudioRouteMonitorLive`（只放 `AudioSessionObserver.swift`，G27 R2；只 `.newDeviceAvailable`）；App 启动时 `AppContainer.startCarAudio()` 经 `AudioSessionArbiter.activateForRouteObservation()` 在 `AudioSessionLive` 建混音观察会话（不占 owner/不播声音/不自动播/不打断其他 App；真正起播重新配独占；`deactivate` 后仍保留混音观察），保证「重开暂停 → 连蓝牙/车机」能收到事件；App 完全未运行/未打开时仍需先打开一次。下载完成通知改为设置页开关（`SettingKey.downloadNotifications` 默认关）：`DownloadNotificationCenter` 为设置+系统权限唯一真源，`DownloadNotifierLive` 只经 `deliveringEnabled()` 发通知、不再有 `prepare`/自动请求；`AppDelegate` 前台横幅 + 点击 → `.openDownloads`；关于页四项/留存/导出 CTA 文案在 `AboutCopy`/`FailureCopy`；新闸 G28（系统面单一源/无 App Group/scheme 唯一/Car 记忆复用）与 G29（诊断读只点/导出约束）；错误文案审计 20 条（FR-MULTI-007）。真机项见 `docs/dev/v3-M8-S1-device-checklist.md`。
- **为什么**：旧版迁移"每次启动无条件删除/补全"跑 20 个版本、诊断读数进入判断；新架构显式迁移状态机 + 只写日志。
- **被否**：CarPlay 界面（W，需审批）；App Group 共享 Widget 数据（C7）。
- **2026-12-31 产品变更（T107 / FR-SYS-007）**：Live Activity 仅用于**听歌识曲后台小卡**（只在切到别的 App 时显示，灵动岛/锁屏同一进度；App 内不显示）；不用于歌词/播放卡；无 App Group/entitlements，只传小状态。旧的「不做 Live Activity（D-17）」仅对播放歌词场景继续有效。
- **依赖**：`JZPlatform`、`JZDomain/MigrationEngine`、`DiagnosticsBuffer`、`SettingsFeature`。
- **判据**：FR-SYS-001~008、FR-DATA-001~007、FR-MULTI-001~007；G-8/G-9/G-12。

---

## §5 核心引擎契约

> 下面是**接口级设计**（Swift 签名草案），不是最终代码；第 4 步按这个形状落码，签名变更需回改本节。
> 设计原则：**一个能力一个入口；入口的参数里没有"可以乱填的口径"**。

### 5.1 时间：`Deadline`（D3 的落地，替代所有 timeout 参数）

```swift
// JZCore/Time.swift —— 全项目唯一的时间预算入口
struct Deadline: Comparable {
    let instant: ContinuousClock.Instant
    static func after(_ budget: Duration) -> Deadline
    var remaining: Duration { ... }                       // 可能为负 = 已超时
    func capped(by other: Deadline) -> Deadline            // 取更早的那个（嵌套预算只能更紧）
    func check() throws(AppFailure)                        // 超时抛 .timeout
}

enum TimeBudget {                                          // 唯一预算表；没有第二个地方写秒数
    static let searchAllPlatforms  = Duration.seconds(8)    // FR-SRCH-001
    static let firstAudio          = Duration.seconds(8)    // FR-SRC-002
    static let streamPerBackend    = Duration.seconds(3)    // 被 firstAudio 封顶，不是独立叠加
    static let crossPlatformRescue = Duration.seconds(4)    // 剩余预算内
    static let lyrics              = Duration.seconds(8)    // FR-LYR-001
    static let suggestion          = Duration.milliseconds(2500) // FR-SRCH-006
    static let image               = Duration.seconds(10)
    static let streamSniff         = Duration.seconds(2)    // 验真头嗅探
    static let recognizeChannel    = Duration.seconds(6)    // FR-REC-003 早问
}

protocol HTTPTransport {                                    // JZNetwork 实现；注意：没有 timeout 参数
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}
```

**这条契约挡住了什么**：
- 写不出 `URLSession.dataTask(timeout: 12)`（网络入口只收 `Deadline`）。
- 写不出"8 秒串 8 秒再串 6 秒"（三条腿共享同一个截止时刻；晚到的结果用过期的 `Deadline` 判定后丢弃）。
- 写不出"每处一个新数字"（预算只从 `TimeBudget` 取；闸 G01 兜"硬编码数字"这一种残余）。

### 5.2 身份：一份原语 + 五个"声明了用途"的策略（D2 的落地）

```swift
// JZCore/Identity.swift —— 底座原语只有这一份（对应 ONE-ENGINE §二）
struct RecordingRef {
    let title: String; let artists: [String]
    let album: String?; let duration: TimeInterval?
    let versionClass: VersionClass           // studio/live/cover/instrumental/clip/remix/unknown
}
enum VersionClass: String, Codable { ... }
struct DurationTolerance { static let sameRecording = 4.0; static let albumEvidence = 1.0
                           static let crossPlatformRescue = 12.0; static let recognizePrimary = 5.0 }  // D-01

enum IdentityEngine {
    static func normTitle(_ s: String) -> String
    static func identityKey(_ r: RecordingRef) -> String
    static func singerTokens(_ artists: [String]) -> Set<String>
    static func classifyVersion(_ title: String) -> VersionClass
    static func titleSimilarity(_ a: String, _ b: String) -> Double
    static func verdict(_ a: RecordingRef, _ b: RecordingRef,
                        tolerance: Double) -> IdentityVerdict     // 唯一"同一条录音"判定
}

// 五个派生策略：各自命名、各自声明"回答哪个问题"；共用上面的原语，不许自己再写归一化
enum SearchDedupePolicy      { static func key(_ c: SearchCandidate) -> String }   // 结果里要不要并成一条（不剥括号）
enum MetadataMatchPolicy     { static func score(_ c: MetadataCandidate, against: SongMeta) -> Double } // 有多像（0-1）
enum RecognizeGroupingPolicy { static func recordingKey(_ s: DisplayedTrack) -> String }                // 同一首歌的不同版本
enum LyricsCandidateScore    { static func score(_ c: LyricsCandidate) -> Int }                        // 这个歌词候选配不配
enum DiscoverMergePolicy     { static func key(_ s: DisplayedTrack) -> String }                         // 跨源同理
```

**铁律**：`normTitle / identityKey / singerTokens / versionClass / titleSimilarity` 只允许在 `JZCore` 定义（闸 G09 白名单只减不增）。
新增"名字处理"必须先回答"它回答哪个问题"并登记到 `docs/decisions/`（ADR）。

### 5.3 搜索

```swift
struct SearchRequest { let text: String; let scope: SearchScope; let page: Int; let limit: Int }
enum SearchScope: String, Codable { case all, title, artist, album }
struct PlatformStatus { let platform: MusicPlatform; let resultCount: Int?
                        let failure: AppFailure?; let elapsed: Duration }
struct SearchOutcome {
    let songs: [DisplayedTrack]                  // 合并去重后
    let platformStatus: [PlatformStatus]         // 状态行（失败/超时/条数）
    let mergedCount: Int; let dedupedCount: Int  // 平台状态行里要显示的数字
}
protocol SearchAdapting {
    var platform: MusicPlatform { get }
    var capabilities: PlatformCapabilities { get }               // 能力声明（§9.1）
    func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult
}
protocol SearchServing {
    func search(_ request: SearchRequest) async -> SearchOutcome   // 内部并发 4 平台、8s 总预算
    func suggest(_ prefix: String) async -> [Suggestion]
}
```

规则：范围过滤是 `SearchScopeFilter` 纯函数（FR-SRCH-005）；合并/排序在 Domain；**视图不参与判定**。

### 5.4 取流与验真

```swift
struct PlaybackTarget { let display: DisplayedTrack; let seed: TrackSeed }   // 展示身份 + 取流种子
struct ResolvedAudio {                                                       // 只进播放器，不给 UI 显示字段
    let url: URL
    let backend: BackendID
    let facts: AudioFacts                    // 容器/实测码率/字节/实测时长/测量方式
    let identity: IdentityVerdict            // 这条音频"是不是这首歌"（闸）
    let origin: AudioOrigin                  // localFile/playbackCache/network/…
}
protocol StreamAdapting {
    var backend: BackendID { get }
    var capabilities: StreamCapabilities { get }     // 支持平台/码率档/容器
    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline) async -> [StreamCandidate]
}
protocol StreamServing {
    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> Result<ResolvedAudio, AppFailure>
}
```

顺序与规则（写死在 `StreamPolicy`，不散落）：离线短路 → 本地/缓存 → 本平台多后端并行 → 质量择优 → 补源（身份闸 + ≤12s）→ 验真 → 可用（FR-SRC-001）。
坏源黑名单、同曲换源上限 3、伪源/占位/加密/假 200 拒收，全部是 `JZCore/StreamRules` 纯函数。

### 5.5 队列与起播（唯一入口，D4 的落地）

```swift
struct PlayQueue {
    let items: [DisplayedTrack]          // 永远是"当前可见的那一列"
    let origin: QueueOrigin              // chart/playlist/search/recent/favorites/downloads/…
    private init(items: [DisplayedTrack], origin: QueueOrigin)
}
enum QueueFactory {
    /// 点中的歌不在可见列里 → 返回 nil（页面提示"不在这个列表里"），绝不退回单曲
    static func make(visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) -> PlayQueue?
}
protocol QueueStarting {                 // Feature 层唯一能碰到的起播入口
    func play(from visible: [DisplayedTrack], tapped: TrackID,
              origin: QueueOrigin) async -> Bool
    func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async
    func shuffleAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async
}
```

**想"只播一首"在类型上没有出口**：`PlayQueue` 构造被锁；`QueueFactory` 要求 `tapped` 在 `visible` 里；`QueueStarting` 只收整列。

### 5.6 播放状态机（D5 的落地）

```swift
enum PlaybackPhase: Equatable { case idle, resolving, loading, playing, paused, failed(AppFailure) }
enum PlaybackMode: String, Codable, CaseIterable { case repeatOne, repeatAll, shuffle, heartbeat }

struct PlaybackState: Equatable {
    var queue: PlayQueue; var index: Int; var mode: PlaybackMode; var phase: PlaybackPhase
    var position: TimeInterval; var duration: TimeInterval
    var resolved: ResolvedAudio?; var generation: UInt64
    var startIntent: UserIntentKind; var blacklist: SourceBlacklist
    var consecutiveNoSource: Int; var prefetch: PrefetchState
}
enum PlaybackEvent {
    case command(PlaybackCommand)                       // play/pause/next/prev/seek/setMode
    case tappedRow(Int)
    case resolveSucceeded(UInt64, ResolvedAudio)
    case resolveFailed(UInt64, AppFailure)
    case itemReady(UInt64); case itemEnded(UInt64)
    case tick(UInt64, position: TimeInterval, duration: TimeInterval)
    case interruption(Bool); case audioRouteChanged(AudioRoute)
    case enterBackground; case enterForeground
    case restore(PlaybackSnapshot)
}
enum PlaybackEffect {
    case resolve(index: Int, deadline: Deadline); case cancelResolve
    case load(url: URL, position: TimeInterval, generation: UInt64)
    case play; case pause; case seek(TimeInterval)
    case prefetch(index: Int, deadline: Deadline); case cancelPrefetch
    case persistSnapshot; case updateNowPlaying; case stopAudio
    case report(AppFailure)
}
// JZCore：纯函数，不碰 I/O / 不读时钟（now 由调用方给）
func reduce(_ state: inout PlaybackState, _ event: PlaybackEvent, now: Date) -> [PlaybackEffect]
```

**规则怎么进代码**：
- 四模式、推进（单曲重播/列表取模/随机不重复/心动追加且末尾不回）、无源连跳 3 停、用户意图 vs 自动续播、预取窗口 20–30s：全部是 reducer 的分支，**有穷举测试**。
- 过期回调：所有异步结果带 `generation`，不匹配直接丢（替代旧版"1.2s 迟到过滤"的特判）。
- `AudioPort` 只执行 effect；它**不决定**播什么、跳不跳。

### 5.7 歌词

```swift
struct LyricsCandidate { let lines: [LyricsLine]; let wordLevel: Bool; let source: LyricsSourceID
                         let claimedIdentity: RecordingRef?; let alignment: AlignmentInfo? }
protocol LyricsAdapting {
    var source: LyricsSourceID { get }; var role: SourceRole { get }      // primary/official/fallback
    func candidates(for song: DisplayedTrack, before deadline: Deadline) async -> [LyricsCandidate]
}
protocol LyricsServing {
    func lyrics(for song: DisplayedTrack, audioDuration: TimeInterval) async -> LyricsOutcome
}
```

流水线（唯一顺序，写在 `LyricsPolicy`）：候选 → **每条过身份闸** → 逐字优先于行级 → 官方词优先于名字搜源 → 行数阈值（官方 ≥3 / 名字搜 ≥6，D-02）→ 按实测时长对齐（比例写进来源）→ 缓存（4h TTL、key 带身份）。

### 5.8 封面

```swift
protocol CoverServing { func cover(for track: DisplayedTrack) async -> ImageAsset? }
```
规则：先本平台、再其它平台、最后 iTunes 兜底；每条图过"这张图是不是这首"（`CoverPolicy` + `NameMatch` 原语）；酷狗旧图床死链特判保留但**继续登记在数据特判表**（ONE-ENGINE §六），新域名先进表再改码。

### 5.9 识曲

```swift
protocol AudioCapturing {
    func start(maxDuration: Duration) async throws(AppFailure) -> CapturedAudio   // 只在内存
    func cancel()
}
protocol FingerprintAdapting {
    var channel: RecognizeChannel { get }
    func identify(_ audio: CapturedAudio, before deadline: Deadline) async -> [RecognizeCandidate]
}
protocol RecognizeServing {
    func recognize(duration: ListenDuration, before deadline: Deadline) async -> RecognizeOutcome
}
struct RecognizeOutcome { let primary: DisplayedTrack?; let alternatives: [DisplayedTrack]
                          let evidence: [RecognizeEvidence]; let failure: AppFailure? }
```
规则：双通道并行 + 6s 早问；结果 = 官方顺序 + 身份/时长闸（≤5s，D-04）+ 歌手硬闸；无过闸 → 其他版本 → 无播放键；队列 = 主结果 + 其他版本（FR-REC-011）。

### 5.10 下载

```swift
struct DownloadRequest { let track: DisplayedTrack; let quality: QualityTier }
enum DownloadState: Equatable { case queued, resolving, downloading(DownloadProgress)
                                case verifying, completed, failed(AppFailure), cancelled }
enum DownloadEvent { case user(DownloadCommand); case resolveSucceeded(UInt64, ResolvedAudio)
                     case progress(UInt64, Int64, Int64); case transferCompleted(UInt64)
                     case verifyPassed(UInt64); case verifyFailed(UInt64, AppFailure)
                     case backgroundCompleted(DownloadID); case appRelaunched }
enum DownloadEffect { case resolve(DownloadID, Deadline); case startTransfer(DownloadID, URL)
                      case verify(DownloadID); case persistRecords; case notify(DownloadID, Bool) }
func reduce(_ state: inout DownloadState, _ event: DownloadEvent, now: Date) -> [DownloadEffect]

protocol DownloadTransporting {                    // JZPlatform：URLSession background
    func enqueue(_ request: DownloadRequest, resumeData: Data?) async throws(AppFailure) -> DownloadHandle
    var events: AsyncStream<DownloadEvent> { get }
}
protocol DownloadServing {                         // Feature 唯一入口
    func enqueue(_ request: DownloadRequest) async -> Result<DownloadID, AppFailure>
    func cancel(_ id: DownloadID); func delete(_ id: DownloadID); func retry(_ id: DownloadID)
    var items: AsyncStream<[DownloadItem]> { get }
}
```

> **S2 落地补一态（2026-12-14）**：`DownloadState` 增加 `awaitingConfirmation`。原因是 FR-DL-002
> 要求「只拿到低档必须先问」，这一问必须发生在**提交字节之前**；用七态里的任一态都表达不了
> 「解析完成、等用户点头」这个可观察暂停点。其余七态与迁移语义不变。

### 5.11 心动

```swift
// 落码口径（M7-S2，2026-12-17；唯一契约见 JZCore/Heartbeat.swift + JZDomain/Heartbeat/HeartbeatPorts.swift）
struct HeartbeatPick {                 // 架构名 HeartbeatRecommendation = typealias HeartbeatPick
    let track: DisplayedTrack
    let reason: RecommendationReason   // download/favorite/playlist/search/artist/seed/explore/hot
    let detail: String                 // 歌手/歌单名/关键词/seed 歌名/榜位
    let score: Double
    let channel: HeartbeatChannel      // recall/oldLove/playlist/hot/library（测试/诊断用）
    let chartRank: Int?                // 热榜官方原序名次（T9）
}
protocol HeartbeatServing {            // Feature 只读/命令
    func snapshot() async -> HeartbeatSnapshot          // currentPick/upcoming/notice/isPlanning/dislikedCount
    func updates() async -> AsyncStream<HeartbeatSnapshot>
    func dislikeCurrent() async                         // 记不感兴趣 + 走下一首（provider）
    func dislikeUpcoming(_ id: TrackID) async           // 只移出 upcoming + 记不感兴趣
    func playNowUpcoming(_ id: TrackID) async           // 移出 upcoming + heartbeatAdvance
}
protocol HeartbeatAdmin {              // 设置页
    func dislikedCount() async -> Int
    func restoreNotInterested() async
}
protocol HeartbeatNextProviding {      // PlaybackEngine 问「下一首是什么」
    func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack?
}
```
规则：五路信号 + 时间衰减；熟悉度默认 1:3（= oldShare 1/3，D-05/T5）；去重/惩罚/同歌手降权（全通道统一，T4）；预取失败降级"等 ≤10s → 现场算 → 列表顺序 + 提示"，不静默停（T2）。
队列：保留原队列 + 推荐只 `PlaybackEvent.heartbeatAdvance(DisplayedTrack)` 追加并跳新尾，`upcoming` 独立于队列；`PlaybackEngine` 曲终/下一首/锁屏下一首先问 `HeartbeatNextProviding`；末尾不回开头（T1/T11）。
存储：`Data/HeartbeatState.json`（播放事件 ≤600 + 不感兴趣歌曲/歌手；唯一写者 `HeartbeatSignalStore`）；播放事件由 `HeartbeatPlayRecorder` 订阅播放状态近似记录（T7）；不建 `Caches/Heartbeat`（整首缓存复用 `MediaCache`）。

### 5.12 助眠 + 音频会话仲裁（M7-S3 实测签名，2026-12-18）

```swift
// JZCore / JZDomain（纯规则/状态机；AudioSessionArbiter 在 JZDomain/Audio，JZAudio 的 AudioSessionLive 是唯一配置点）
enum AudioOwner: String, Sendable, Equatable, CaseIterable { case music, sleep, recognize }

protocol AudioOwnerArbitrating: Sendable {                   // 全项目唯一"谁能出声"的裁判
    func acquire(_ owner: AudioOwner) async
    func release(_ owner: AudioOwner) async
    func currentOwner() async -> AudioOwner?
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async
}
protocol AudioOwnerRouting: Sendable {                       // 锁屏/远程命令按 owner 路由
    func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort
}
protocol SleepServing: Sendable {                            // Feature 只读快照 + 发命令
    func snapshot() async -> SleepSnapshot
    func updates() async -> AsyncStream<SleepSnapshot>
    func start() async
    func toggleLayer(_ id: SleepSoundID) async
    func setLevel(_ id: SleepSoundID, _ volume: Float) async
    func applyPreset(_ id: SleepPresetID) async
    func savePreset(name: String) async -> SleepPresetID?
    func deletePreset(_ id: SleepPresetID) async
    func resetMix() async
    func play() async
    func pause() async
    func setTimer(minutes: Int?) async
    func download(_ id: SleepSoundID) async
    func downloadCategory(_ category: SleepCategoryID) async
    func removeDownload(_ id: SleepSoundID) async
    func removeAllDownloads() async
    func clearCache() async
    func dismissNotice() async
    func reconcile() async
}
```
`AudioSessionArbiter` 兼 `AudioSessionPort` + `RecognitionCaptureSessionPort` + `AudioOwnerArbitrating` + `AudioOwnerRouting`；`PlaybackEngine` 的 `session` 注入 arbiter、`nowPlaying` 注入 `nowPlayingPort(for: .music)`；`SleepEngine` 注入 arbiter + `nowPlayingPort(for: .sleep)`；`RecognizeAudioCaptureLive` 只依赖 `RecognitionCaptureSessionPort`（App 传 arbiter）。规则：任意时刻只有一个 owner；开始助眠 → 暂停音乐；开始播歌 → 停助眠（保留层/音量/取消定时，不自动恢复）；识曲采集 → 暂停音乐/让助眠让位并切 `.playAndRecord`，结束切回 `.playback`（FR-REC-002、FR-SLEEP-006、FR-PLAY-014）。owner 切换不出现「先 deactivate 再 activate」；旧 owner 迟到 release 无效；Now Playing 写入/清除只认当前 owner，远程命令只到当前 owner（sleep 忽略 next/prev/seek）。

### 5.13 设置

```swift
enum SettingKey: String, CaseIterable, Codable { case appearance, carAutoPlay, lyricCacheLimit, … }
protocol SettingsServing: AnyObject {                       // Domain 唯一可写实例；App 注入
    func value<V: SettingValue>(_ key: SettingKey) -> V
    func set<V: SettingValue>(_ key: SettingKey, _ value: V)
    var changes: AsyncStream<SettingsChange> { get }
}
```
铁律：**只有一个可写实例**；Feature 只读 + 调 `set`；`static let shared` 仅白名单（闸 G05）。

### 5.14 诊断（只写不读）

```swift
protocol DiagnosticsWriting { func log(_ event: DiagnosticEvent) }     // 产品逻辑只能写
protocol DiagnosticsExporting { func export() async throws(AppFailure) -> URL } // 只有导出页面能拿
struct SourceHealth { let backend: BackendID; let success: Int; let failure: Int
                      let lastLatency: Duration; let state: HealthState }
```
铁律：产品逻辑**拿不到读 API**（旧版"诊断读数决定行为"的复发点）；源健康只用于诊断页与探针，不进任何 `if` 分支（闸 G03/G10）。

### 5.15 迁移

```swift
enum DataCategory: String, CaseIterable { case favorites, recentPlays, searchHistory,
    recognizeHistory, importedPlaylists, downloadRecords, settings, companions, playbackCache }
struct MigrationStep { let id: String; let category: DataCategory; let mode: StepMode } // dryRun/copy/adopt/verify
protocol Migrating {
    func plan() -> MigrationPlan                                  // 读到的旧版本 + 每类步骤
    func run(_ plan: MigrationPlan, progress: (MigrationProgress) -> Void) async -> MigrationReport
}
```

---

## §6 数据架构

### 6.1 六条原则

1. **一个域一个文件 + 一个 actor**：单写者，跨线程无共享可变字典（旧版 8 份同栈崩溃的根因【需 NFR-REL-006】）。
2. **版本化信封**：每个文件 `{ "schema": 1, "savedAt": …, "payload": … }`；读到更高版本 = 明确报错，不猜。
3. **原子写 + 备份 + 可恢复**：`tmp → fsync → rename`；旧版本留 `.bak`；主文件损坏 → 读 `.bak` → 重建 → 可见提示（FR-DATA-006）。
4. **旧格式只读**：迁移只**读**旧文件、只**写**新文件；旧文件永不改写 → 装回旧版数据仍在（FR-DATA-003、G-9）。
5. **记录与缓存分离**：缓存（播放缓存/封面/歌词/助眠音）可随时清空；记录（收藏/歌单/下载记录/设置）不可再生，必须备份保护。
6. **不落敏感物**：不存直链/签名/临时 URL（只在内存）；不存账号（无账号）；诊断导出由用户主动发起。

### 6.2 数据清单（8 类 + 快照 + 缓存 + 诊断）

| 数据 | 归属 | 文件（新格式） | 写频 | 规模估算 | 丢了会怎样 |
|---|---|---|---|---|---|
| 收藏 | `LibraryStore` | `Data/Favorites.json` | 用户操作即时（去抖 0.3s） | 2,000 首 × ~250B ≈ 0.5MB | **不可丢**（要重新收藏） |
| 最近播放 | `LibraryStore` | `Data/RecentPlays.json` | 换歌（去抖 2s） | 50 × ~300B | 可丢（降级） |
| 搜索历史 | `LibraryStore` | `Data/SearchHistory.json` | 提交搜索 | 20 × ~80B（关键词 + recordedAt；M7-S2 起，兼容旧 `[String]` 回填） | 可丢 |
| 识曲历史 | `LibraryStore` | `Data/RecognizeHistory.json` | 识别成功 | 50 × ~300B | 可丢 |
| 导入歌单快照 | `PlaylistImportEngine` | `Data/ImportedPlaylists.json` | 导入/删除 | ≤20 × 1,000 × ~200B ≈ 4MB | **不可丢**（要重新导入） |
| 下载记录 | `DownloadEngine` | `Data/Downloads.json` | 下载状态变化 | ≤2,000 × ~400B ≈ 0.8MB | **不可丢**（文件还在但列表丢） |
| 设置 | `SettingsStore` | `Data/Settings.json` | 改设置 | < 10KB | **不可丢**（要重新配） |
| 本地补全队列 | `MetadataCompletionQueue` | `Data/MetadataQueue.json` | 导入后 | 至多几百条 | 可丢（重扫） |
| 播放快照 | `PlaybackEngine` | `Data/PlaybackSnapshot.json` | 10s / 事件 | < 3KB | 可丢 |
| 心动状态（播放事件 + 不感兴趣） | `HeartbeatSignalStore` / `HeartbeatEngine` | `Data/HeartbeatState.json` | 换曲/不感兴趣/恢复 | ≤600 事件 × ~300B + 少量 id ≈ 0.2MB | 可丢（降级冷启动/无 dislike；T7） |
| 迁移标记 | `MigrationEngine` | `Data/Migration.json` | 一次 | < 5KB | **必须**（否则重跑） |
| 播放缓存 | `PlaybackCache` | `Cache/Audio/…` | 听完/预取 | 由设置上限控制 | 可丢 |
| 封面/歌词缓存 | `ImagePipeline` / `LyricsEngine` | `Cache/Cover|Lyrics` | 取用 | 由设置上限控制 | 可丢 |
| 诊断 | `Diagnostics` | `Diagnostics/*.jsonl` | 事件 | 环形 200 条 / ≤5MB | 可丢 |

> **旧路径不写进本文件**：旧版文件名/目录由 `LegacyLayout`（M1 实现）一次性枚举（含上述 8 类 + 旁车 + 缓存），
> 迁移报告里逐类列出。**避免文档里出现第二份旧路径清单**（这正是"两个真值源"的老毛病）。

### 6.3 文件布局（新版本）

```
Documents/JZ 音乐/                      ← UIFileSharingEnabled，文件 App 可见（C8）
├─ Music/  Lyrics/  Cover/              ← 下载与旁车（沿用旧目录名，迁移只增不改）
├─ Cache/
│  ├─ Audio/                            ← 播放缓存（整首，可清空）
│  └─ Cover/  Lyrics/                   ← 图片/歌词缓存（实际落 `Library/Caches/*`）
├─ Data/                                ← 新版本记录（旧版不读这些文件；如 `Data/Downloads.json`）
├─ Data/SleepPresets.json               ← 助眠自定义组合（M7-S3；只存自定义，内置不落盘）
├─ Data/Backup/                         ← .bak（写前备份）
└─ Diagnostics/                         ← 导出诊断（用户主动）
```

**助眠资产目录（M7-S3 D2：沿用旧目录，不在 Documents，升级后旧下载仍可用）**：

- 下载：`Library/Application Support/SleepSounds/<id>.<ext>`（排除 iCloud 备份；用户主动下载，不自动淘汰）；
- 播放缓存：`Library/Caches/SleepSounds/<id>.<ext>`（200MB LRU；`SleepPolicies.cacheMaxBytes`）；
- 目录名只在 `SleepPolicies.downloadFolderName/cacheFolderName`，`LegacyLayout.sleepLibraryDir/sleepCacheDir` 登记；`SleepAssetFileLive` 是唯一 FileManager 使用点。
- 不写 `Documents/Download/Music`、不写 `Data/Downloads.json`，不污染音乐下载页/记录。

### 6.4 迁移管线（FR-DATA-001~003、MULTI-003、G-8/G-9）

```
启动
 └─ MigrationEngine.plan()
      ├─ 0 识别：读到旧版文件/标记 → legacyVersion（任意 v2.4.x）
      ├─ 1 只读演练（dryRun）：逐类读旧数据 → 计数/抽样 → 写进报告（不改任何文件）
      ├─ 2 复制记录：旧 → 新格式（写 Data/*.json）——只读旧、只写新
      ├─ 3 认领文件：下载文件/旁车/缓存目录原地沿用；校验存在性；记录指向既有路径
      ├─ 4 校验：逐类计数与 dryRun 一致（不一致 = 该步失败，不写完成标记）
      └─ 5 写标记：Data/Migration.json（每类状态 + 旧版指纹：文件 mtime/size）
```

**四条硬性质**：
1. **幂等**：每步都"读旧 → 覆盖写新"，跑两次结果相同；重跑不产生重复条目。
2. **可中断恢复**：标记按类记进度；杀进程后从下一个未完成类继续（不是从头扫）。
3. **失败不丢原数据**：任何一步失败 → 旧文件不动；该类进入"只读降级模式"（直接读旧数据，写入被拒绝并提示），其余类正常。
4. **回滚安全**：旧文件从未被改写 → 装回旧版可正常打开收藏/下载/设置（G-9）。

**已知取舍（写进风险）**：迁移后再用旧版写数据，新版不会自动合并（会提示"检测到旧版数据变更，可重新导入该类"）。
V1 不为此加双向合并；真需要时 V1.1 再评估（需求只要求回滚可读，不要求双向同步）。

### 6.5 缓存与淘汰

| 缓存 | 上限来源 | 淘汰 | 清理入口 |
|---|---|---|---|
| 播放缓存 | 设置可配首数（FR-SET-004） | LRU（最早听的先挤掉） | 设置 → 清空（二次确认） |
| 歌词缓存 | 50–1000 首，默认 200（FR-LYR-006） | LRU + 4h TTL | 设置 → 清空 |
| 封面/图片 | 内存 64MB + 磁盘 200MB（`ImagePolicy` 常量） | LRU | 存储自检 |
| 助眠缓存 | 固定 200MB（`SleepPolicies.cacheMaxBytes`；只约束 cache） | LRU（按 mtime 最旧先删） | 助眠页 → 清理播放缓存 |
| 助眠下载 | 用户主动下载，不自动淘汰 | 手动（单条/全部删除，不二次确认） | 助眠页 → 删除全部已下载 / 音量 sheet 单条 |
| 诊断 | 环形 200 条 / 5MB | 自动 | 导出/清空 |

**只有一套缓存管理器**（旧版有三套音频缓存、四层封面来源、各自淘汰）：
`MediaCache` 按命名空间分（`audio` / `cover` / `lyrics` / `sleep`），统一 LRU、统一上限表、统一清理入口；「哪些能丢」由命名空间声明，调用方无法自定义淘汰策略。

**M7-S3 实测取舍（ADR 口径，2026-12-18）**：播放缓存 `MediaCacheLive` 的键是 `TrackID` + 身份侧车 + 「首数」上限，装不了 84 条环境音；助眠资产因此是 **`MediaCache` 的 `sleep` 命名空间独立资产存储** `SleepAssetStore`（`Library/Caches/SleepSounds` + `Library/Application Support/SleepSounds`，字节上限/LRU/整类下载/离线短路），**复用** `StreamVerifier`、`SleepPolicies.playableExtensions`（同源 `StreamPolicies.playableContainers`）、`ByteText`、`HTTPTransport`，不复制播放缓存逻辑，也不把助眠混进音乐下载/`Downloads.json`。清理入口只在助眠页（D9：本片不改设置页 11 组）；若后续要设置页统一清理另立 M8/收口项，不夹带重构 `MediaCacheLive`。

### 6.6 为什么不用数据库（ADR-03 摘要）

| 方案 | 否决理由 |
|---|---|
| SwiftData | 迁移/回滚/测试三难：旧版 JSON 要先导入；schema 迁移在真机上不可控；Linux 跑不了单元测试；与"旧文件只读"策略冲突 |
| Core Data | 同上；且它自己是一套模型/上下文/合并策略，正好是"两个真值源"的温床 |
| SQLite（裸 C API） | 能跑、性能好，但要自己写迁移/线程/备份；数据量（总量 < 10MB）用不上；收益 < 成本 |
| **版本化 JSON 文件（选）** | 旧格式直接可读（迁移保真）、WSL 可测、原子写 + 备份可控、回滚安全、零依赖 |

**重新评估条件**：单类记录 > 50,000 条，或需要"跨表查询/全文检索/增量更新"，或写盘耗时在真机上出现可见卡顿（>16ms）——任一条成立再评估 SQLite（迁移器已经存在，换存储只换 `FileStore` 实现）。

### 6.7 体量估算

- 记录类总量：≈ 6–8 MB（收藏 + 歌单快照 + 下载记录 + 设置）。
- 缓存类：由设置上限控制（默认播放缓存与歌词缓存各几百 MB 量级以内）。
- 单次写盘：快照 < 3KB / 10s；收藏变更 < 1MB / 次（去抖后）。
- 结论：文件方案完全够用；真正要防的是**缓存不设上限**（旧版"空间翻倍"事故），已在 §6.5 给出上限与清理。

---

## §7 并发、状态与错误

### 7.1 并发模型（一条规则：谁拥有可变状态，谁就是 actor/主线程）

| 层 | 隔离方式 | 规则 |
|---|---|---|
| SwiftUI 视图 / 视图模型 | `@MainActor` | 只做状态投影与用户意图转发；不 `await` 长任务（交给模型里的 Task） |
| 引擎（Search/Stream/Lyrics/Download/Heartbeat/Sleep/Recognize） | `actor` | 每个引擎一个 actor；对外 `async` 方法；内部可 `TaskGroup` 并发 |
| 纯规则 / reducer | `nonisolated` 静态函数 | 不碰 I/O、不读时钟（时间从参数进）；可在任意线程跑 |
| 文件存储 | `actor`（每域一个） | 单写者；读也走 actor，避免"读到半个文件" |
| UI 端口（AVPlayer/Now Playing/音频会话） | `@MainActor` 薄适配 | 只转发系统回调为事件，不持有业务状态 |

**禁止**：
- `Task.detached`（脱离取消树）；裸 `DispatchQueue.async`（除系统 API 要求，且必须包在端口内）。
- 跨 actor 传引用类型（只传 `Sendable` 值类型）；共享可变字典必须由 actor 拥有。
- 在视图里 `Task { }` 直接调网络/解析（必须经视图模型的方法）。

**取消传播**：每个视图模型持有一个 `Task`；`onDisappear`/参数变化即 `cancel()`；引擎内部 `TaskGroup` 自动继承取消；播放引擎**不属于任何视图**（独立生命周期，由 App 持有）。

### 7.2 Swift 6 语言模式策略

| target | 语言模式（M0 定） | 理由 |
|---|---|---|
| `JZCore` / `JZDomain` | **Swift 6** | 纯值类型 + actor，容易一次到位；并发安全由编译器保证 |
| `JZNetwork` / `JZPlatform` / `JZAudio` | Swift 6（若系统 SDK 注解阻塞则降 Swift 5 + 显式 `@MainActor`，**登记 ADR**） | AVFoundation/WebKit 的 Sendable 注解在 iOS 17 SDK 上不完整 |
| `JZUI` / `JZFeatures` | Swift 6（同上） | SwiftUI 全是 MainActor，收益大 |
| App | 跟随目标 | — |

不允许"静默降级"：任何 target 从 6 降 5，必须在附录 C 的 ADR 里写清"哪个 API + 何时重试"。

### 7.3 三个显式状态机

| 状态机 | 状态 | 关键非法迁移的处理 |
|---|---|---|
| 播放 | idle / resolving / loading / playing / paused / failed | 过期 generation 的事件 → 丢弃并记诊断；在 `failed` 收到 `play` → 重新 resolve（不是"假装播放"）；`resolving` 收到 `itemReady` → 忽略（说明是上一首的迟到回调） |
| 下载 | queued / resolving / downloading / verifying / completed / failed / cancelled | 已 `completed` 再收到进度 → 忽略；`verifying` 失败 → `failed` + 删残file；应用重启 → 从 `Data/Downloads.json` 重建（下载中变 `queued` 重新入队） |
| 迁移 | pending / dryRun / copying / adopting / verifying / done / degraded | 某类 `degraded` 时该类只读；已 `done` 的类不重跑；版本更高 → 报错并要求更新 App |

**测试要求**：每个状态机有"全事件 × 全状态"表测试（非法组合断言不崩 + 回安全态 + 有原因），不是只测 happy path。

### 7.4 错误分类：`AppFailure`（失败是值，不是日志）

```swift
enum AppFailure: Error, Equatable {
    case offline, timeout, cancelled
    case noSource, identityRejected, decodeFailed, placeholderRejected, encryptedRejected, fakeHTTP200
    case permissionDenied(PermissionKind), diskFull, fileMissing, verifyFailed
    case platformUnavailable(MusicPlatform), httpStatus(Int)      // httpStatus 只进诊断，不展示
    case unknown(String)
}
```

**文案唯一表**（`FailureCopy`，闸 G15 强制用户可见错误文案只能来自这里）：

| 失败 | 用户看到 | 下一步 | 自动重试 | 允许自动跳歌 |
|---|---|---|---|---|
| `offline` | 现在没有网络 | 等网恢复 / 重试 | 否 | **否**（用户点的歌停住）；自动续播允许 |
| `timeout` | 这一步超时了 | 重试 | 否 | 否 |
| `noSource` | 这首歌暂时没有可用的音源 | 换一首 / 稍后 | 否 | 自动续播：跳，连续 3 首停 |
| `decodeFailed` / `placeholderRejected` / `encryptedRejected` / `fakeHTTP200` | 这条音源不可用，已换下一个 | —（自动换源） | 换源 ≤3 | 自动续播允许 |
| `identityRejected` | 找到的不是这个版本 | 去"其他版本"看看 | 否 | 否 |
| `permissionDenied(.microphone)` | 没有麦克风权限，无法听歌识曲 | 去设置开启 | 否 | — |
| `permissionDenied(.files)` | 没有文件访问权限 | 去设置开启 | 否 | — |
| `diskFull` | 存储空间不足 | 清理空间 | 否 | — |
| `fileMissing` | 文件被移动或删除了 | 重新下载 | 否 | — |
| `verifyFailed` | 下载的文件不完整，已删除 | 重试 | 否 | — |
| `platformUnavailable` | 这家平台暂时不可用，其他平台照常 | — | 否 | — |
| `cancelled` | （静默） | — | 否 | — |
| `unknown` | 出了点问题 | 重试 / 导出诊断 | 否 | 否 |

### 7.5 禁止清单与"结构性替代"

| 禁止 | 为什么（历史） | 替代（结构上怎么写） |
|---|---|---|
| `Task.sleep` / `asyncAfter` 用来"等数据" | 启动靠等秒数、Tab 预热、100 次启动补 3 首【码】 | 真信号：`AsyncStream` 事件 / `Task` 完成 / 数据就绪回调；一次性任务用 `LaunchTask` + 完成标记；闸 G04 |
| `try?` / 空 `catch` 吞错 | 失败静默、"假成功" | 一律映射为 `AppFailure` 并向上返回；闸 G03 禁 `try?`（除明确白名单） |
| 用诊断读数做判断 | 下载列表 80 行/8 行【码】 | 诊断**只写**；读数只在诊断页/探针里 |
| 视图里拼 URL / 判定身份 / 决定超时 | 门禁失守的根源 | 编译期：Features 看不到 Network/Platform；闸 G02/G08 |
| 手写 `timeout:` 数字 | 38 处/12 种值 | `Deadline` + `TimeBudget`；闸 G01 |
| 在 `List` 段头放 `TextField` / 条件高度 | 键盘丢焦点 6 版 | 固定 header 容器；模板组件；闸 G07 + UI 用例 |
| 每个列表页自己写播放全部/随机/搜索 | 9 页手抄 | `SongListScreen` 模板 |
| 每个模块自己写"加载/空/失败" | 各页不一致 | `LoadableSection` + `AppFailure` 统一组件 |
| 新增 `static let shared` 可写单例 | 两份 `SettingsStore` | `AppContainer` 注入；闸 G05 |
| 新增第二个"歌名归一化"，或 `contains` 判同曲 | B 站播成 DJ 版 | 只用 `JZCore/IdentityEngine`；闸 G09 |
| 直接读写 `UserDefaults`（设置/缓存/坏链名单/启动记录…） | 旧版 16 个文件绕过 `SettingsStore` 各写一份【码】 | 偏好只走 `SettingsStore`，其余本地状态只走 `LocalState`（命名空间键 + 注册表）；闸 G02 覆盖 `UserDefaults` |

### 7.6 落盘节奏（防抖 + 防丢）

| 数据 | 时机 | 防抖 |
|---|---|---|
| 播放快照 | 起播/换歌/每 10s/暂停/播完/退后台/断设备 | 1s |
| 收藏/历史 | 用户操作 | 0.3s |
| 下载记录 | 状态迁移 | 0.5s |
| 设置 | 变更 | 0.3s（临界值立即：外观） |
| 迁移标记 | 每类完成 | 立即 |

---

## §8 UI 架构

### 8.1 外壳与导航：两套外壳，一批画面

| 项 | iPhone | iPad |
|---|---|---|
| 导航 | 自绘 5 格底栏 + 每 Tab 一个 `NavigationStack` | `NavigationSplitView`：侧栏 5 目的地 + 内容两栏（列表/详情并排） |
| 播放页 | `fullScreenCover`（全屏，保手势） | 两栏里的右栏或覆盖层；常驻播放条 |
| 常驻播放器 | `MiniPlayer` 56pt，`safeAreaInset(.bottom)` | 常驻播放条（可展开），与两栏并存不遮挡 |
| 保活 | 已访问 Tab 保活（首次创建） | 各栏目状态保留；分屏变化不重建 |
| 断点 | 竖屏锁定 | 横竖屏都支持；1/3、1/2、全屏三档断点 |
| 键盘 | — | 空格播放/暂停、←/→ 上下首、Cmd+F 搜索、Esc 关浮层 |

**共享方式**：Feature 画面不感知外壳；外壳只决定"放在哪、怎么转场"。路由用统一 `Route` 枚举（每 Tab 一个），深链/Intents 由 `AppRouter` 转换。
**屏幕清单**：原型仅作参考（P13-A，2026-12-20：从未评审、不追认）；实际画面以需求 + U 表（`v3-UI-ALIGN-INVENTORY.md`）+ 旧版实际为准，实现阶段逐屏验收（U 表）；v3 新增关于页/播放诊断/深链提示/3 处长按菜单等保留（K01–K12），**不要求与原型一一对应**。

### 8.2 一屏 = 容器 + 面板（以播放页为例）

| 层 | 组件 | 职责 | 数据来源 |
|---|---|---|---|
| 容器 | `PlayerScreen` | 布局/转场/手势/关闭 | `PlayerModel`（Read-only 状态投影） |
| 面板 | `CoverPane` | 封面 + 收藏 + 更多 | `DisplayedTrack` + `FavoriteState` |
| 面板 | `ProgressPane` | 进度条、时间、拖动预览 | `PlaybackState.position/duration` |
| 面板 | `ControlPane` | 上一首/播放/下一首/四模式 | 命令 API |
| 面板 | `LyricsPane` | 歌词/逐字/偏移/回到当前 | `LyricsOutcome` |
| 面板 | `QueueSheet` | 播放列表/即将播放/不感兴趣/定位 | `PlayQueue` + 当前项 |
| 面板 | `SourceSheet` | 音源详情（不暴露直链） | `ResolvedAudio.facts` |
| 面板 | `DownloadSheet` | 三档选择/降档确认 | `DownloadServing` |
| 面板 | `MoreMenu` | 分享/歌手页/重新解析/下载 | 命令 |

**目的**：旧版 `NowPlayingView` 1,958 行；拆成 9 个面板后每个 ≤300 行，且面板只读模型、只发命令。**播放页的"状态"与"命令"分离**：面板不能改播放器状态，只能调命令。

### 8.3 列表模板：一套骨架，九处复用

```swift
struct SongListConfig {
    let title: String?; let header: SongListHeaderModel?      // 头图/首数/来源
    let actions: SongListActions                              // .playAll / .shuffle / .search / .locate
    let emptyState: EmptyStateModel?
    let origin: QueueOrigin
}
@MainActor @Observable final class SongListModel {
    private(set) var phase: ListPhase                          // .loading/.loaded/.empty/.failed
    private(set) var rows: [DisplayedTrack]
    private(set) var totalCount: Int
    var searchText: String                                     // 本页搜索（不是全局搜索）
    func loadFirstPage() async; func loadMore() async
    func play(row: TrackID) async; func playAll() async; func shuffle() async
    func locateCurrent() async                                 // 不在列表 → 提示
    func toggleFavorite(_ id: TrackID)
}
```
复用点（旧版各自手抄的地方）：榜单页 3 个、歌单详情 2 个、歌手页、新歌页、收藏页、最近页、我的歌单、下载页、搜索结果——**所有"点行 = 整列队列、播放全部、随机、本页搜索、计数行、定位"都只在这里实现一次**。
下载页有额外管理动作（左滑/多选/筛选），用 `SongListConfig` 的可选扩展实现，不另写一套列表。

### 8.4 四态组件（所有异步区块共用）

```swift
enum SectionPhase { case loading, loaded, empty(EmptyReason), failed(AppFailure) }
struct LoadableSection<Content: View>: View { ... }   // 骨架 / 内容 / 空态 / 失败行 + 重试
```
规则：
- 失败行必须显示"原因 + 下一步"（`FailureCopy`），**旧内容不清空**（FR-HOME-002）。
- 离线是一个独立状态（不是 failed 的一种）：显示"现在没有网络"+ 已有缓存内容（FR-HOME-005、FR-SRC-008）。
- 每个列表/区块都必须有 `loading/empty/failed` 三态，不允许"转圈到底"或"静默空列表"（NFR-REL-001）。

### 8.5 设计系统约束（视图只能引用角色，写不出魔法值）

| 类别 | 唯一来源 | 视图里禁止 |
|---|---|---|
| 颜色 | `Theme.color.paper/ink/cinnabar/…` | `Color(red:…)`、十六进制字符串、`.red`（语义色必须走语义角色） |
| 字体 | `Theme.Text.title/section/songTitle/meta/caption` | `.font(.system(size: 17))`（闸 G12） |
| 间距/圆角/尺寸 | `Theme.Metrics.*` | 直接写 12/16/60/48 等布局常量 |
| 动效 | 动效令牌（2026-12-20 起：`VisualPolicies`/`MotionPolicies` 的旧版实际参数，P8-A；旧稿 `IOS-UI-DESIGN §6.1` 已作废不再引用） | 自己写 `withAnimation(.easeInOut(duration: 0.23))` |
| 按压反馈 | `.jzPress`/`.jzPressSubtle` + `JZRowButton`（唯一实现；旧稿 `PressFeedback` 名称不再使用） | 每行自写高亮/缩放 |
| 无障碍 | `SongRow` 等组件内置 label/hint/合并朗读 | 视图里手工补 VoiceOver（容易漏） |
| 图标 | SF Symbols 映射表 | 自绘图标 |

### 8.6 路由、深链、Intents

```
IntentInbox（AsyncStream） ──┐
Widget 深链 ────────────────┼──► AppRouter.resolve(Route) ──► 对应 Tab + push/覆盖
通知点击 ───────────────────┘
```
- 三个 App Intent：播放我的收藏 / 听歌识曲 / 搜索（带关键词）→ 写 inbox → **回前台执行**（FR-SYS-004）。
- 深链目标必须存在；不存在的目标给明确提示，不白屏（FR-SYS-003 / FR-APP-012）。

### 8.7 iPad 自适应

- `LayoutMetrics`：compact（iPhone / iPad 1/3 分屏）→ 底栏或图标态侧栏 + 单列；regular（iPad 1/2、全屏）→ 侧栏 + 两栏。
- 侧栏收窄时变图标态（不遮挡内容）；两栏在 1/3 分屏退化为"列表 → 详情"push（不重叠、不截断）。
- 横屏与竖屏都不锁；键盘快捷键走 `.commands`（FR-IPAD-006）。
- **功能不缩水**：iPad 逐模块走查（FR-IPAD-007），助眠/下载列表在 regular 下多列。

### 8.8 视图层禁令（与闸对应）

| 禁令 | 为什么 | 谁来管 |
|---|---|---|
| 不 `import AVFoundation / WebKit / Network` | 视图不做业务/不碰网络 | 包依赖（编译器） |
| 不 `URL(string:)` / 不拼查询串 / 不拼流地址 | 旧版视图层"费手段" | 闸 G02/G08 |
| 不 `UserDefaults` / `FileManager` 直读 | 设置/文件只有一个真值源 | 闸 G02 |
| 不 `Timer` / `Task.sleep` 做业务时序 | 旧版启动/焦点问题 | 闸 G04 |
| 不判身份、不算时长、不决定"能不能播" | 判定在引擎 | 架构 + 评审 + 闸 G09 |
| 用户可见错误文案不手写 | 文案统一 | 闸 G15 |

### 8.9 UI 对齐片（2026-12-20 拍板 P1–P14）

> 更正：原型 v1 从未评审，只作参考、不追认（P13-A）。以下为 2026-12-20 老板拍板后的 UI 层结构与边界；**不改本文件的分层、包边界、引擎契约与数据布局**。

| 项 | 决策 | 状态（2026-12-20） |
|---|---|---|
| 定位 | **独立「UI 对齐片」**（P14-A）：保留 v3 现有功能与 5 Tab，只把观感/动效/手感/交互对齐旧版；**手机先**，iPad 留 M8-S2；M8-S1 人工段并入新包整批重跑 | 阶段 1 已落码；阶段 2 待做 |
| 两阶段 + 调参包先行 | **阶段 1**：基础令牌/图标/启动屏/开屏/TabBar/MiniPlayer/按压-亮带-触觉/播放页封面+歌词/行补封面/大标题/UI 调参；**测试包先行**（App 内调参，`JZ_UI_TUNING` 编译开关，`Documents/ui-tuning.json`，`VisualTuningValues` 生产默认=旧版参数；正式包移除入口/读写盘）。老板调参定稿后落回唯一令牌默认值，再开**阶段 2**（其余屏/P6 自动开页（点行+播放全部；随机不自动开；识曲也自动开）/Tab 保活/定位/Toast/弹层/无障碍全量） | 阶段 1 测试包 v2.5.1 build 2；CI #85 gates/logic/ipa 绿；模拟器 118 条 UI 回归进行中；真机未验 |
| 允许改（仅 UI 层） | `JZUI`（令牌/组件/按压/触觉/动效/调参字体/行亮带/`JZTabBar`/`SplashView`）；`JZFeatures` 展示层（Player/Shell 壳/MiniPlayer/SongRow/FavoriteButton/Favorites/Recent/DownloadRow/页面大标题）；`App` 资源/壳（图标/LaunchScreen/AccentColor/JZMusicApp/AppContainer 调参注入）；`JZCore` 仅 `AppearancePolicies` + 新增 `VisualPolicies`/`SplashTimeline`（纯值/纯函数） | 阶段 1 已按此落码（`v3-UI-plan.md` §0） |
| 不许动 | 搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由等底层；旧 `ios/`（冻结只读）；既有数据格式/设置键/无障碍标识符（除批准变更：双击封面、播放页布局、行补封面）；既有错误文案（U71 保持 v3）；iPad 布局（M8-S2） | 阶段 1 未动底层（diff 审查） |
| 令牌/组件层边界 | **值唯一源**：`AppearancePolicies`（明暗 7 令牌：纸/浮纸/朱砂/墨/弱字 + 暗色）、`DesignTokens`/`VisualPolicies`（字号/尺寸/圆角/按压/动效/调参默认）、`SplashTimeline`；**组件层**：`ButtonStyles`（`.jzPress`/`.jzPressSubtle`）、`RowButton`、`JZTabBar`、`Haptics`、`TuningFont`；视图只读令牌/调参，不写魔法值；G12 继续守 | 阶段 1 已落码 |
| 不改架构的部分 | 包边界/依赖方向/模块与引擎契约/数据布局/闸框架不变；新增 UI 政策文件在 JZCore（纯值，不引入 IO/网络）；`JZFeatures` 不新增底层依赖；仅登记小改：`PlayerModel` 歌词偏移夹 ±2000ms（`MotionPolicies.lyricOffsetLimitMs`）、`DownloadModel.activeCount`（纯计算投影）、`AppContainer` 启动 `await downloads.start()`（幂等） | 阶段 1 已登记（`evidence/v3-UI-S1` §3） |
| 依据 / 计划 / 证据 | [`v3-UI-ALIGN-INVENTORY.md`](../../dev/v3-UI-ALIGN-INVENTORY.md)（P1–P14 / U01–U71 / K / N / 6 门）；[`v3-UI-plan.md`](../../dev/v3-UI-plan.md)（C1–C12、落点/偏差、调参数据流）；[`v3-UI-phase2-plan.md`](../../dev/v3-UI-phase2-plan.md)；[`S1-EVIDENCE-INDEX.md`](../../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md) | 阶段 2 计划已草案；6 门待阶段 2 完成 |

- **与设计系统（§4.2/§8.5）的关系**：令牌/角色原则不变；值按 P1–A 纸墨朱砂与 `VisualPolicies` 落地；动效参数改引 `VisualPolicies`/`MotionPolicies`（旧版实际口径），不再引用作废旧稿 `IOS-UI-DESIGN §6.1`。
- **与原型（§3.3/§8.1）的关系**：原型 v1 只作布局参考、不追认；屏幕以需求 + U 表为准（v3 新增关于页/播放诊断/3 处长按菜单/深链提示等保留，K01–K12）。
- **6 道 UI 验收门（P14）**：设计令牌 / 图标·开屏 / 动效·反馈 / 无障碍 / 视觉走查 / 出包资源；判据与状态见 `docs/requirements/FR-TRACE.md`「UI 对齐片」。原 P14/阶段 2 建议的 **G30 资源门 / G31 调参隔离门 / G32 主色单源门** 已先行落码（commit `3682208e`，2026-12-20 16:47；本机 `run_all.py` 28 闸 + 28 考试全绿）；G33 动效/触觉门仍为按需建议（未落码）。

---

## §9 外部适配器与健康度

### 9.1 能力矩阵（平台 × 能力）

| 平台 | 搜索 | 取流 | 歌词 | 封面 | 榜单/发现 | 识曲 | 歌单导入 | 备注 |
|---|---|---|---|---|---|---|---|---|
| QQ | ✅ | ✅（多后端） | ✅（官方，间歇限流） | ✅ | — | — | ✅ | 搜索多端点兜底 |
| 网易 | ✅ | ✅（多后端） | ✅（含逐字） | ✅ | ✅ | ✅（wasm，无授权 D-16） | ✅ | 官方接口曾回空 |
| 酷我 | ✅ | ✅ | ✅（官方） | ⚠（旧图床判死） | ✅（榜单/歌手/广场） | — | ✅ | 榜单只放原曲（D-13） |
| 酷狗 | ✅ | ✅（官方需付费） | ✅（KRC 逆向签名） | ⚠（旧图床 200 假图） | — | ✅（指纹） | ✅ | 逆向协议需登记 |
| B 站 | —（榜单种子） | — | — | — | ✅（热歌/二创/往期） | — | — | 只做"榜单行 → TrackSeed"（D 级） |
| 助眠源 | — | — | — | — | — | — | — | 在线第三方（U13 许可风险） |

**能力声明是数据，不是 switch**：`PlatformCapabilities` 由注册表给出；业务层查表，不写 `switch platform` 长链（旧版 `MusicPlatform` 散落 30+ 处 switch【推】）。
> 注意：B 站不新增 `MusicPlatform` case（需求明确不做），榜单行走 `TrackSeed` 唯一通道（FR-HOME-009）。

### 9.2 适配器接口与注册表

| 能力 | 协议 | 现有实现数 | 注册位置（唯一） |
|---|---|---|---|
| 搜索 | `SearchAdapting` | 4 平台 | `AdapterRegistry.search` |
| 取流 | `StreamAdapting` | 12 条腿（QQ 2 / 网易 4 / 酷我 4 / 酷狗 2） | `AdapterRegistry.stream` |
| 歌词 | `LyricsAdapting` | 6 源 | `AdapterRegistry.lyrics` |
| 封面 | `CoverAdapting` | 平台图床 + iTunes | `AdapterRegistry.cover` |
| 榜单/发现 | `ChartAdapting` | 酷我/网易/B 站 | `AdapterRegistry.charts` |
| 识曲 | `FingerprintAdapting` | 2 通道 | `AdapterRegistry.recognize` |
| 歌单导入 | `PlaylistImportAdapting` | 4 家 | `AdapterRegistry.imports` |
| 助眠源 | `SleepSourceAdapting` | 1（可换） | `AdapterRegistry.sleep` |

**新增一家 = ①一个适配器文件 ②注册表加一行 ③能力矩阵加一行 ④夹具/断言。业务层零改动**（A-7 演练判据）。
**删除一家 = 删注册表一行 + 文件**；引擎自动降级（NFR-REL-008）。

### 9.3 取流腿角色与降级（需求 §7.4 的落地）

| 角色 | 含义 | 取流时行为 |
|---|---|---|
| primary | 首选，稳定 + 音质达标 | 并行首发 |
| backup | 首选失败时用 | 并行参与，但排序靠后 |
| fallback | 兜底（可能只有低质/需身份校验） | 其余都失败才用；UI 标注实际档位 |
| fake | "假活"（只给试听） | **不进正常播放链**；只允许"明确标注试听"的入口（需求 §7.4 硬性要求） |
| retired | 已失效 | 不注册；诊断里保留历史记录 |

- 每条腿在 `AdapterRegistry` 里带 `role`、`tiers`、`requiresIdentityCheck`；`SourcePicker` 按能力择优，不按写死顺序。
- 酷狗官方 0/18、oiapi 假活这类现状，实现阶段按需求 §7.4 重新定角色（**架构不替产品决定去留**）。
- 逆向协议（KRC 签名、酷狗指纹）与无授权资产（afp.wasm）必须在 `docs/decisions/` 登记依据与复查方式（NFR-PRIV-004 / §7.4）。

### 9.4 后端健康与熔断（继承现有机制，但只进"选路"，不进"产品判断"）

- `BackendHealth`（Domain）：按适配器记 success/fail/latency；熔断规则沿用现状（403→900s、429→300s、503→120s、风控文案→900s，[码] `PlaybackRules.swift:398-487`），持久化到 `Data/BackendHealth.json`。
- 用途**仅限**：`SourcePicker` 排序时降权/跳过冷却中的腿。
- **与"诊断"的区别**：健康度是控制面状态（决定"这次选哪条腿"），诊断是观测记录（只写不读）。两者不混。
- 探针（`probe_network.py` 类）继续在 CI/开发机跑，**不计入主门禁但必须有报告与告警**（NFR-TEST-010）。

### 9.5 http / ATS 白名单（D-07 的落地）

```swift
enum HTTPEndpointRegistry {                     // 唯一允许明文 http 的地方；每项带理由
    static let entries: [PlainHTTPEntry]        // host + reason + 登记日期 + 复查方式
}
```
- 闸 G08：除注册表外，源码里出现 `http://` 字面量 → 红。
- 新增 http 源必须：登记 + 写理由 + 更新需求 D-07 表（不允许"顺手加一个"）。

---

## §10 工程与构建

### 10.1 新工程结构（对比旧版）

| 项 | 旧版（现状） | 新版（本设计） |
|---|---|---|
| 工程文件 | 手写 `project.pbxproj` 1,172 行，每 1.5 提交改一次【码】 | 薄 `.xcodeproj`（3 个 target）+ SwiftPM 包；**新增代码文件不碰工程文件** |
| 代码组织 | 单 target：`Services` 92 文件 / `Views` 39 文件，靠命名约定【码】 | 3 包 7 target；依赖方向由 G19 闸强制（Xcode 打包构建不拦 import，ADR-16） |
| 测试 | 自研 SelfTest 8,303 行、**1,982 条 check / 182 section**；CI 用 `swiftc` 白名单编译 65 个文件【码】 | XCTest：Core/Domain 用 `swift test`（WSL + macOS）；UI 用 XCUITest |
| 依赖 | 零第三方【码】 | 零第三方运行时依赖（C15）；CI 只用官方 action |
| 版本号 | `project.pbxproj` 里 4 处【码】 | `Version.xcconfig` 单一源，脚本生成，CI 校验 |
| Widget | 独立 target，静态池源码编进去【码】 | 独立 target，只依赖 `JZCore`（无 App Group，C7） |

### 10.2 版本号单一源

```
tools/dev/version.sh bump patch   →  写入 ios-v3/App/Version.xcconfig
                                    MARKETING_VERSION = 2.5.0
                                    CURRENT_PROJECT_VERSION = 1
Info.plist 引用 $(MARKETING_VERSION) / $(CURRENT_PROJECT_VERSION)
CI 出包闸：包名版本 == 包内 Info.plist 版本 == xcconfig 版本；构建号单调递增
```

### 10.3 CI 流水线（四个 job）

| job | runner | 内容 | 退出判据 | 超时 |
|---|---|---|---|---|
| `gates` | `ubuntu-latest`（python 即可） | 静态闸 + 闸的考试 + 文档追溯 + pbxproj 检查 | 全绿；考试红/绿样本符合预期 | 10 min |
| `logic` | `macos-15` | `swift test --package-path Packages/JZCoreKit`（Core+Domain）；打印断言/section 数 | 0 失败；测试数 ≥ 下限；无 skip | 35 min |
| `simulator` | `macos-15` | `xcodebuild test`（App + XCUITest）；截关键屏 | `** TEST SUCCEEDED **`；0 failed / 0 skipped；退出码 0 | 40 min |
| `ipa` | `macos-15` | 未签名 build → `Payload` 打包 → 三闸（工作区干净 / commit 真改 ios / 二进制与历史不同）+ 插件嵌入 + 版本闸 | 三闸全绿；产物上传 artifact | 60 min |

> 旧版把 python 闸放在 macOS runner 上跑（`ios-ipa.yml` logic-tests 段【码】）。新版把它拆到 ubuntu，**省时间也省额度**；macOS 只干"必须 macOS 才能干"的事。
>
> **旧版的反向教训**：CI 里的逻辑自测**只靠进程退出码**，正向闸（必须打印结果行 / section ≥182 / 断言 ≥1,964）只存在于本机 `verify.sh`【码】；
> 所以"提前 `exit(0)`"在 CI 上仍可能是绿的。新版把正向闸放进 `logic` job，**CI 与本地同一脚本、同一判据**（NFR-TEST-002）。

### 10.4 本机（Windows）能做什么、不能做什么

| 能（本机 Windows/WSL） | 不能（必须 CI 或真机） |
|---|---|
| 静态闸 + 闸的考试（python） | `xcodebuild` 编译/打包 |
| 依赖方向闸（G19：解析 Package.swift + import，纯 python） | 模拟器 UI 测试 |
| `swift test` 跑 Core/Domain（WSL Swift 6.0.3【码】） | 真机矩阵（走现有 pymobiledevice3 工具链） |
| 迁移演练（读夹具 JSON，纯 Swift） | iPad 行为、锁屏、麦克风 |
| 断言/edit/审查/证据整理 | — |

**一条命令**（NFR-TEST-001）：`bash tools/dev/verify.sh` = ①闸 ②闸的考试 ③`swift test`（WSL）④证据待签清单；CI 的 `gates`/`logic` 与它同一套脚本。

### 10.5 仓库策略（需要老板拍板，见 §13）

- 新代码放 `ios-v3/`；旧 `ios/` **冻结只读**（参照 + 回滚对照），不再改。
- `releases/` 的 IPA 不进 git（需求 NFR-DELIV-005）；`.tmp_*` 不提交。
- `.git` 现状 3.66GB / 141 个 IPA 入库【码】——历史清理是不可逆操作，**单独决策**，不夹在架构落地里做。
- 新目录的 `.gitignore` 从第一天就管住 `build/`、`DerivedData/`、`.tmp_*`、`releases/*.ipa`。

### 10.6 证据包（每片必交）

```
evidence/v3-M<n>/
├─ manifest.json          # 版本/构建号/commit/断言数/闸结果/测试清单
├─ gates.txt              # 静态闸输出（含考试）
├─ swift-test.txt         # 断言与 section 计数
├─ simulator/             # UI 用例结果 + 关键截图
├─ device/                # 真机矩阵（MTC）截图 + 时间戳
└─ judge.md               # 独立裁判结论（PASS/FAIL + 依据）
```

---

## §11 质量架构（判据不可自欺）

### 11.1 三层防线：能交给编译器的，绝不写闸

```
第 1 层  编译器         依赖方向 / 访问控制 / 类型（Deadline、PlayQueue、AppFailure、Sendable）
          ↓ 挡不住？
第 2 层  类型与接口     私有 init / 单入口 / 值类型快照 / 不可变投影
          ↓ 挡不住？
第 3 层  静态闸 + 考试  文本级残余风险（硬编码数字、try?、TextField 位置、文案字面量…）
```

判断顺序（写新代码前先问）：
1. 这个错误能不能用**依赖方向**挡住？（例：视图调网络 → 让 Features 看不到 Network）
2. 能不能用**类型**挡住？（例：单曲队列 → `PlayQueue` 私有构造）
3. 都不能，才写闸；**写闸必须同时写红/绿样本**，否则闸自己就是下一个假绿。

### 11.2 测试金字塔

| 层 | 在哪跑 | 覆盖 | 数量目标 | 门 |
|---|---|---|---|---|
| 纯函数/状态机 | WSL + macOS `swift test` | 身份、排序去重、验真规则、队列、播放 reducer、下载 reducer、迁移计划、心动、歌词解析与对齐、格式 | **不低于旧版 1,982 条 check / 182 section**（M0 定基线，之后只增不减） | `logic` |
| 适配器契约 | macOS（夹具） | 各平台响应解析（录制的字节夹具）、错误映射 | 每适配器 ≥ 1 组 | `logic` |
| 视图模型 | macOS 模拟器 | 搜索状态机、列表筛选/定位、下载管理动作、设置即时生效 | 每模块核心 3–5 条 | `simulator` |
| UI 用例 | 模拟器 | 焦点/键盘（逐字符）、点行整列、Tab 保活、播放页弹层、iPad 分屏 | ≥ 20 条 | `simulator` |
| 真机矩阵 | USB 真机 | S（搜索）/ I（身份）/ Q（队列与播放）+ iPad + 多人 | 全跑、0 SKIP | `device` |
| 迁移演练 | 真机 + WSL | 八类数据、幂等、断点、回滚 | G-8 / G-9 | `migration` |

### 11.3 "判据不可自欺"的机制（对应 NFR-TEST-002/007）

1. **测试清单闸**：CI 先生成 `expected-tests.txt`（`swift test --list-tests` 的基线），再跑；实际执行的测试集合少一条就红。
2. **断言/section 下限**：`logic` job 解析 `swift test` 输出，断言数 < 下限或 suite 数 < 下限 → 红。
3. **禁 skip**：`XCTSkip` 出现 → 红（确需跳过必须登记白名单，白名单只减不增）。
4. **已知失败白名单**：`tools/ios/known_fail.txt` 只减不增；新增条目必须在同一次提交写清"为什么这台机器做不到"。
5. **测试失败即红**：不再"warning 了事"；旧版 UI 测试软闸的坑（`uitest_gate` 考试就是为了这个）。
6. **裁判独立**：证据包由独立 Agent 只核 manifest/截图/日志，不接受"自报通过"（NFR-TEST-006）。

### 11.4 静态闸清单（19 道，全部带考试）

> 每道闸都有 `<gate>_test.py`：红样本必须红、绿样本必须绿。闸清单与规则说明放在 `tools/gates/README.md`，**与代码规则同源**。
> **闸号重新编号**：旧版有两套撞号的 R 编号（`check_engine_hygiene.py` 的 R1–R22 与 `check_ui_hygiene.py` 的 R1–R5，同名不同义【码】）；
> 新版统一为 G01–G19，旧编号只作为历史对照出现在附录 B。

| # | 闸 | 抓什么 | 为什么编译器管不了 | 对应需求 |
|---|---|---|---|---|
| G01 | 内联数字 | 网络/超时/上限/阈值字面量出现在 `Policies`/`TimeBudget` 之外 | 数字是合法语法 | NFR-ARCH-007 |
| G02 | 视图层禁用 API | `URLSession`/`URL(string:`/`FileManager`/`UserDefaults`/`Timer` 出现在 `JZFeatures`/`JZUI` | 同 target 内无法按目录限制 | NFR-ARCH-005 |
| G03 | 静默失败 | `try?`、空 `catch`、`catch { }` 在 `JZCore`/`JZDomain`/`JZNetwork` | 语法合法 | NFR-REL-001 |
| G04 | 启动禁延时 | 启动路径出现 `Task.sleep`/`asyncAfter`/`DispatchQueue.asyncAfter` | 语法合法 | NFR-REL-005 |
| G05 | 单例白名单 | 新增 `static let shared` / 可写全局 | 语法合法 | NFR-ARCH-013 |
| G06 | 规模上限 | 单文件 >600 行 / 单类型 >400 行 | 编译器不管 | NFR-ARCH-011 |
| G07 | 焦点结构 | `TextField` 出现在 `Section(header:)`/条件视图里；段头出现条件高度 | 语义级，编译器不管 | FR-SRCH-015 |
| G08 | 直连地址 | `http://` 字面量、CDN 域名、URL 拼接 | 语法合法 | FR-SRC-012 / D-07 |
| G09 | 第二套身份 | 新增 `normTitle`/`identityKey`/`normalizedKey`/`similarity` 函数；`contains`/`==` 判同曲 | 语义级 | NFR-ARCH-001/002 |
| G10 | 诊断进判断 | `Diagnostics` 读 API 出现在非诊断模块 | 语义级 | NFR-ARCH-005 |
| G11 | 版本单一源 | 版本号/构建号出现在 `Version.xcconfig` 之外 | 语法合法 | NFR-DELIV-001 |
| G12 | 设计令牌 | 硬编码字号/颜色/行高/圆角 | 语法合法 | NFR-UI-002/005 |
| G13 | 文档追溯 | 改业务目录但没改 `docs/requirements` 或登记豁免 | 语义级 | NFR-ARCH-010 |
| G14 | 理由登记 | 非显然 policy（时序/并发/特判）没有 `ADR-xxxx` 引用 | 语义级 | NFR-ARCH-012 / U10 |
| G15 | 错误文案 | 用户可见错误字符串不在 `FailureCopy` | 语义级 | NFR-MULTI-007 |
| G16 | 队列入口 | 出现 `playSingle`/手工构造队列（绊线） | 编译期已挡，留绊线 | FR-PLAY-003 |
| G17 | 权限使用点 | 麦克风/文件/相册调用出现在白名单之外 | 语义级 | NFR-PRIV-002 |
| G18 | 测试清单 | 测试数少于基线、出现 skip、known_fail 增长 | 需要跨文件统计 | NFR-TEST-002 |
| G19 | **依赖方向** | `Sources` 里 import 了本仓库模块（任一 target/product 名）却没在 `Package.swift` 声明依赖；`.product(name:package:)` 的包没在包级 dependencies 声明 | **Xcode 打包构建实测不拦 import（含跨包）**，SwiftPM 依赖图在打包链路上不生效（见 ADR-16 与 `evidence/v3-M0` 的 A-1 日志） | NFR-ARCH-002/005 |

### 11.5 变异测试（证明判据"能红"）

至少三条核心用例做变异实验（NFR-TEST-009）：
1. **焦点/键盘**：把搜索框移回 `List` 段头 → UI 用例必须红（不是"文本值对"就算过，要断言键盘存在）。
2. **队列=整列**：把 `QueueStarter` 改成只传一首 → reducer/队列测试必须红。
3. **失败不跳歌**：把用户意图判断改成"一律自动跳" → reducer 测试必须红。

### 11.6 FR 追溯（NFR-ARCH-010 / §10.2）

- 每个 FR 在实现时必须登记：`FR-ID → 判据实现位置（测试名/闸号/真机用例号）→ 证据路径 → 状态`。
- 追溯表放 `docs/requirements/FR-TRACE.md`（由脚本从测试名/闸号生成 + 人工补真机用例），CI 检查"有 FR 无判据"与"判据未登记"。
- 状态四级：未开始 / 有判据 / 通过（自动） / 已验（真机）。**涉及真机的 FR 不写"已验"就是未完成。**

---

## §12 落地顺序（切片）

> 原则：**每片都是一个可运行、可验收的竖直切片**，不是一个"只能编译"的横切层。
> 每片结束必须交：判据结果 + 证据包 + 裁判 PASS；红一条就回去改，改完重跑整片。

| 片 | 内容 | 退出判据（本片） | 对应需求 | 预估 |
|---|---|---|---|---|
| **M0 骨架** | `ios-v3/` 目录、3 包 7 target、薄 app target、`AppContainer`、空壳 5 Tab、`Version.xcconfig`、CI 四 job、闸框架 + 前 5 道闸（G01/G02/G03/G13/G19）+ 考试 | CI 四 job 全绿；空壳 IPA 出包；本机 `verify.sh` 跑通；A-1 演练失败即红（依赖方向由 G19、系统框架由 G02） | 基建 | 1 片 |
| **M1 数据地基** | `FileStore`、`SettingsStore`、`Diagnostics`、`MigrationEngine`（只读演练 + 复制）、`LegacyLayout`、存储自检骨架 | 迁移 dry-run 报告八类计数；杀进程重跑从断点继续；`Data/*.json` 原子写测试；设置单实例 | FR-DATA-001~003、FR-SET-001/002/013/014 | 1 片 |
| **M2 身份 + 搜索** | `IdentityEngine`、5 策略、4 家搜索适配器、合并/排序、搜索页 + 联想 + 历史 + 焦点 | 搜索 FR 判据；焦点 UI 用例（能红）；四平台并发 8s；断一平台不影响其它 | FR-SRCH-001~015、FR-FAV-005 | 2 片 |
| **M3 取流 + 播放** | `Deadline`/`TimeBudget`、`StreamVerifier`、三腿并行、坏源/伪源闸、`PlayQueue`、`PlaybackReducer`、`AudioPort`、MiniPlayer、系统面（锁屏/后台） | 点歌→出声 ≤8s（trace）；飞行模式不跳歌；离线短路 ≤1s；队列唯一入口；reducer 全事件表测试；锁屏/后台真机冒烟 | FR-SRC-001~012、FR-PLAY-001~017、FR-SYS-001/002 | 3 片 |
| **M4 歌词 + 播放页全貌** | `LyricsEngine` 六源 + 身份闸 + 逐字/对齐、`LyricsPane`、播放页 9 面板、队列/音源/下载弹层 | 不串歌硬判据；逐字歌/普通歌；对齐比例可见；播放页无死按钮 | FR-LYR-001~011、FR-PLAY-017 | 2 片 |
| **M5 收藏 + 下载 + 导入** | `LibraryStore`、收藏页/最近/历史、`DownloadReducer` + 后台会话、下载页、本地导入/写回、存储自检 | 收藏四处一致；下载三档/校验/本地播/文件一致性；写回后第三方工具可读；导入不残留 | FR-FAV-001~008、FR-DL-001~015、FR-LIB-001~008 | 3 片 |
| **M6 发现页** | `DiscoverFeedEngine`、10 模块、每日缓存、三态、下拉刷新 | 断网无假数据；缓存首帧；榜单名次；点行整列 | FR-HOME-001~014 | 2 片 |
| **M7 识曲 + 心动 + 助眠** | `RecognizeEngine` + 采集 + WebKit 桥、`HeartbeatEngine`、`SleepEngine` + 混音 + 互斥 | 识曲主结果闸；其它版本队列；心动参数/接续；助眠定时淡出/互斥 | FR-REC-001~011、FR-HB-001~008、FR-SLEEP-001~008 | 2 片 |
| **M8 iPad + 系统面收尾 + 多人** | `PadShell`、分屏/键盘、Widget、Intents、车载、通知、导出诊断、关于页四项 | G-11 iPad 门、G-12 多人门；两设备互不影响；导出文件 <5MB 可打开 | FR-IPAD-001~009、FR-SYS-003~008、FR-MULTI-001~007 | 2 片 |
| **M9 迁移实跑 + 真机矩阵 + V1 验收** | 真机旧数据迁移、八类核对、回滚演练、S/I/Q 三类矩阵全跑、性能门、裁判 | G-1~G-12 全绿；裁判 PASS；无 SKIP | 全部 | 2 片 |

**并行策略**（多 Agent）：模块之间按 A-1 的依赖边界切；**共享文件写入范围先划清**（一人一块），设备类真机操作串行排队。
M2 之后 M3–M7 里互不依赖的部分（歌词/发现 与 播放核心）可并行，但**播放 reducer 与取流必须先合**，否则其它模块没有可验的播放链。

**每片的固定仪式**（不许省）：
1. 开工前列"允许改 / 不许动 / 影响面"三张单子；
2. 判据先写（红）→ 再实现（绿）；
3. 跑本片判据 + **相邻面回归**（共享模板/共享组件波及的页面）；
4. 证据包 + 裁判；
5. 更新 FR 追溯表。

---

## §13 风险与待拍板

### 13.1 架构级风险（每条给建议与代价）

| # | 风险 | 后果 | 建议处置 | 代价 |
|---|---|---|---|---|
| R1 | **重写期间两套代码/两套文档并存** | Agent 拿旧文档/旧代码当参考，把旧病带回来 | 旧 `ios/` 冻结只读；旧 `docs/ios/*` 标"历史参考，不覆盖新需求"；新架构文档是结构唯一源；需求是行为唯一源 | 需要一次文档标注 + 纪律 |
| R2 | **包边界太"硬"，M0 集成时卡住** | 编译错误在 M0 一次爆发，拖慢开局 | M0 就把空壳打通（含 Widget/UITest target）、CI 四 job 跑通；边界先立再灌业务 | M0 多花时间，但之后每次改动不再碰工程文件 |
| R3 | **Swift 6 严格并发收不干净** | 编译噪音、功能拖延 | 分 target 推进：Core/Domain 先 Swift 6；系统框架重的 target 允许暂降 Swift 5 但必须登记 ADR | 需在 M0 定，不能中途悄悄降 |
| R4 | **纯逻辑测试受 CryptoKit/Compression 限制** | KRC 解密/压缩相关断言在 Linux 跑不了 | 纯 Swift 实现放 Core；平台能力走端口；`known_fail` 只减不增；真样本测试留 macOS | 少量测试只能 macOS 跑 |
| R5 | **数据迁移失败/丢数据**（老板会直接感知） | 信任崩塌 | 只读演练先做；旧文件永不改写；每类计数校验；真机迁移前手动备份 | 一次演练 + 备份成本 |
| R6 | **回滚后再升级不合并** | 旧版写的收藏在再升级时看不到 | 文档写清"迁移后不要再用旧版"；检测到旧文件变更时提示"可重新导入该类"；双向合并留 V1.1 | 用户操作约束 |
| R7 | **iPad 无真机** | G-11 无法验收 | 尽早借/买一台；在借到之前 iPad 只能标"设计完成、未验" | 一台设备 + 半天走查 |
| R8 | **外部源继续衰减** | 播放/歌词/识曲阶段性不可用 | 适配器 + 角色 + 健康度 + 降级文案；探针独立报告；架构不依赖任何单源 | 持续维护 |
| R9 | **V1 范围过大**（M 级已很多） | 迟迟不能替换旧版 | 按 M0–M9 切片，每片可验；S 级允许 V1.1；每 2 周一个内部包 | 需要节奏纪律 |
| R10 | **Agent 执行偏差**（不读完文档/各自理解） | 实现与设计漂移 | 每片只发对应章节；A-* 判据 + 闸 + 裁判；架构变更必须走 ADR | 文档维护成本 |
| R11 | **仓库卫生（3.66GB `.git`、141 IPA）** | clone/CI 慢，长期负担 | 新目录 + `.gitignore` 从第一天管住；历史清理单独决策（不可逆） | 一次决策 |
| R12 | **识曲 wasm 无授权资产**（D-16） | 合规风险；随时失效 | 隔离在端口后；默认开（已拍板）；做"只剩酷狗"降级演练；`docs/decisions` 登记 | 已知情 |
| R13 | **UI 细节（动效/手感）不属架构** | 后续返工 | 2026-12-20 起由独立「UI 对齐片」负责（§8.9）：观感/动效/手感/交互按 P1–P14 与旧版实际；原型仅参考（P13-A）；动效参数引 `VisualPolicies`/`MotionPolicies`；阶段 1 已落码、阶段 2 逐屏走查 | 走查时间 |

### 13.2 要老板拍板（4 件，均带推荐）

| # | 问题 | 选项 | 推荐 | 不选推荐的后果 |
|---|---|---|---|---|
| **Q1** | 新代码放哪 | **A** 同仓库新建 `ios-v3/`，旧 `ios/` 冻结只读 ／ **B** 原地替换 `ios/` ／ **C** 新仓库 | **A** | B：失去对照与回滚源码，日后无法比对；C：CI/工具/文档/真机脚本都要搬一遍，成本高 |
| **Q2** | 重写期间旧版还继续修 bug / 发版吗 | **A** 冻结旧线，重写优先 ／ **B** 旧线继续发版（双线） | **A** | B：同一 bug 要修两遍，且旧线改动会让迁移对照失效 |
| **Q3** | 仓库卫生现在做还是以后 | **A** 只立新目录 + `.gitignore`，历史清理以后再说 ／ **B** 现在清理 IPA/历史（不可逆，需先备份） ／ **C** 不动 | **A** | B：不可逆、耗时、且与架构无关，容易夹带风险 |
| **Q4** | 落地节奏 | **A** 按 M0–M9 逐片验收（每片有判据与证据） ／ **B** 先整体骨架再集中补功能 | **A** | B：很久没有可运行版本，问题晚暴露 |

> 这四件事只影响"怎么落地"，不影响模块划分与技术选型；回复「Q1 A，Q2 A…」或「按推荐」即可开工 M0。
>
> **2026-12-13 01:00 拍板**：老板回「按照 session-c197386c 会话中推荐的来做」= Q1–Q4 全选推荐（A）。落地记录见 `docs/decisions/2026-12-13-重写落地四项拍板.md`。

---

## 与需求文档的关系（本文件没有新增用户可见行为）

| 检查 | 结果 |
|---|---|
| 新增用户可见行为 | **0 条**（模块全部来自需求 §5） |
| 修改需求口径 | **0 处**（阈值/优先级全部引用需求 §9） |
| 新增结构决定 | 8 条（§0.2 D1–D8）+ 14 条 ADR（附录 C）——都属于"怎么实现"，不需要改需求 |
| 架构要求但需求没有 | 无（若后续发现，先改需求再落码） |

---

## 附录 A：57 条 NFR → 机制 → 强制手段

> 判据：**不允许有空项**。强制手段分四级：`编译器`（写不出来）> `类型`（写不对）> `测试`（跑了才错）> `闸/流程`（文本级兜底）。
> 附录 A 与需求 §6 的编号一一对应；机制列里的类型/组件在 §5/§7 有签名或定义。

### A.1 架构与可维护性（NFR-ARCH-001~013）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-ARCH-001 | 单一真值源（身份/队列/超时/音质/颜色/版本/上限/展示身份） | 每个事实一个归属类型（§5 各引擎）；`Policies`/`TimeBudget`/`Theme`/`Version.xcconfig` 各一处 | 类型 + 闸 G01/G09/G11/G12 |
| NFR-ARCH-002 | 唯一入口（搜索/取流/歌词/封面/队列/榜单→Song/音质事实） | 15 个引擎入口（§5）；适配器与实现不在 Features 依赖里 | 编译器（包依赖）+ 闸 G09/G16 |
| NFR-ARCH-003 | 音源可插拔 | 适配器 + 注册表 + 能力声明（§9.2） | 测试（假平台演练 A-7） |
| NFR-ARCH-004 | 展示身份与取流身份分离 | `DisplayedTrack`（只读快照）vs `ResolvedAudio`（只进播放器） | 类型（互不兼容）+ 测试（B 站样例端到端） |
| NFR-ARCH-005 | 视图不做业务判定 | Features 看不到 Network/Platform/Audio；视图只读模型、只发命令 | 编译器 + 闸 G02/G10 |
| NFR-ARCH-006 | 状态机显式 | 播放/下载/迁移三个 reducer（§7.3） | 类型（穷举 enum）+ 测试（全事件表） |
| NFR-ARCH-007 | 阈值集中 | `TimeBudget` + `Policies`（每种闸一个命名常量，不共用一个数） | 类型（API 不收数字）+ 闸 G01 |
| NFR-ARCH-008 | 可测性 | Core/Domain 无设备依赖（D7） | 测试（WSL + macOS `swift test`） |
| NFR-ARCH-009 | 工程可维护 | 薄 xcodeproj + SPM；新增文件不改工程文件；版本脚本化 | 流程 + CI 校验 |
| NFR-ARCH-010 | 文档即唯一来源 | FR 追溯表 + 改业务目录必须带需求变更或豁免 | 闸 G13 + 裁判 |
| NFR-ARCH-011 | 规模上限 | 600 行/文件、400 行/类型 | 闸 G06 |
| NFR-ARCH-012 | "为什么"有出口 | ADR 登记 + `// ADR-xxxx` 引用（注释策略保留"只留闸标记"，ADR 引用是唯一允许的注释形态之一） | 闸 G14 |
| NFR-ARCH-013 | 全局状态收敛 | `AppContainer` 注入；可写单例白名单 | 编译器（依赖注入）+ 闸 G05 |

### A.2 可靠性（NFR-REL-001~009）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-REL-001 | 失败可见（≤3s 原因+下一步） | `AppFailure` + `FailureCopy` + `LoadableSection` | 类型 + 闸 G15 + 测试（故障注入） |
| NFR-REL-002 | 弱网常态（并行/离线短路/首播 ≤8s） | `Deadline` + 离线短路 + 三腿并行（§5.4/5.1） | 类型 + 真机 trace 判据 |
| NFR-REL-003 | 用户意图优先 | `UserIntentKind` 参与 reducer 分支 | 类型 + reducer 测试 |
| NFR-REL-004 | 宁缺毋滥 | 身份闸在取流/封面/歌词/识曲的必经路径上 | 类型（未过闸无播放键）+ 测试 |
| NFR-REL-005 | 启动不用秒数 | `LaunchCoordinator` 真信号；一次性任务 `LaunchTask` + 标记 | 闸 G04 + 测试 |
| NFR-REL-006 | 零崩溃（共享缓存加锁/actor） | 所有共享可变状态归 actor；值类型跨边界 | 编译器（Sendable/actor）+ 测试 |
| NFR-REL-007 | 数据不丢（原子写/备份/恢复/迁移可中断） | `JSONFileStore` + `.bak` + 迁移标记（§6） | 类型/测试（杀进程注入） |
| NFR-REL-008 | 外部源降级 | 适配器注册表 + 角色 + 熔断（§9） | 测试（逐个禁用源） |
| NFR-REL-009 | 打断与恢复 | 事件统一进 reducer（中断/路由/前后台） | 测试（事件表）+ 真机矩阵 |

### A.3 性能（NFR-PERF-001~007）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-PERF-001 | 冷启动 ≤2s / 缓存首帧有内容 | 启动四阶段（缓存优先渲染）（§4.1） | 测试（打点）+ 真机录屏 |
| NFR-PERF-002 | 1000 行列表流畅 | `LazyVStack` + 稳定 ID + 行模型预计算（§8.3） | 测试（滚动录屏）+ 真机 |
| NFR-PERF-003 | 联想 ≤300ms / 搜索 ≤8s | 防抖 + `TimeBudget`（§5.1/5.3） | 类型 + 计时打点 |
| NFR-PERF-004 | 点歌到出声：本地 ≤300ms / 常见 ≤3s / 最差 ≤8s | 本地优先 + 三腿并行 + Deadline（§5.4） | 类型 + 真机 trace |
| NFR-PERF-005 | 无内存泄漏 | 订阅/任务随视图生命周期取消；图片/歌词缓存有上限 | 测试（Instruments 采样，真机） |
| NFR-PERF-006 | 存储不膨胀（上限/清理/幽灵占用） | 缓存上限表（§6.5）+ 存储自检 | 测试 + 真机 7 天对比 |
| NFR-PERF-007 | 同资源请求去重、并发有上限 | `HTTPClient` 单飞去重 + 图片管线并发 3–6（§4.2/6.5） | 测试（抓包）+ 闸（并发上限常量） |

### A.4 测试与质量门（NFR-TEST-001~010）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-TEST-001 | 一条命令跑全部本地判据 | `verify.sh`（闸+考试+swift test+证据待签）；CI 同脚本 | 流程（CI 红） |
| NFR-TEST-002 | 判据不可自欺 | 测试清单闸 + 数量下限 + 禁 skip + 白名单只减（§11.3） | 闸 G18 |
| NFR-TEST-003 | 闸必须有考试 | 每闸红/绿样本，`<gate>_test`（§11.4/11.5） | 闸 + 考试 |
| NFR-TEST-004 | 真机矩阵 0 SKIP | 设备矩阵纳入 V1 门；SKIP=未过 | 流程（裁判） |
| NFR-TEST-005 | 出包三闸 | CI `ipa` job 内三闸 + 插件嵌入 + 版本闸 | 流程（CI 红） |
| NFR-TEST-006 | 独立裁判 | 证据包 → 独立 Agent 只核 manifest/截图 | 流程 |
| NFR-TEST-007 | 假绿归零 | 11 条假绿逐条给措施（需求 §4.5） | 闸 G18 + 裁判 |
| NFR-TEST-008 | 24 条复发各有判据 | 附录 B 逐条映射到机制/测试 | 测试 + 闸 |
| NFR-TEST-009 | 关键 UI 用例能红 | 三条变异实验（§11.5） | 流程（变异实验记录） |
| NFR-TEST-010 | 源健康探针（不计主门禁） | 独立报告 + 告警（§9.4） | 流程 |

### A.5 隐私与合规（NFR-PRIV-001~006）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-PRIV-001 | 数据全本机、无账号、无上传 | 无网络上报路径；无统计 SDK（C15） | 编译器（依赖清单）+ 闸（禁止 URL 直连） |
| NFR-PRIV-002 | 麦克风只内存、不落盘、不上传 | `AudioCapturing` 只在内存；权限文案 | 类型（采集只返回内存对象）+ 闸 G17 |
| NFR-PRIV-003 | 版权声明 | 关于页固定文案 | 测试（文案存在） |
| NFR-PRIV-004 | 无授权资产显式决策 | `afp.wasm` 隔离在端口后；`docs/decisions` 登记（D-16） | 流程 + 闸（资产引用白名单） |
| NFR-PRIV-005 | 不收集设备标识/不接统计广告 | 依赖清单为空；无上报 | 编译器 + 评审 |
| NFR-PRIV-006 | 多人/多设备不自动上传/合并 | 无同步路径；诊断导出仅用户主动 | 类型（无同步 API）+ 流程 |

### A.6 无障碍与外观（NFR-UI-001~006）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-UI-001 | VoiceOver 全标记 | 组件内置 label/hint/合并朗读（§8.5） | 测试（走查）+ 闸（组件外写 label 告警） |
| NFR-UI-002 | Dynamic Type / AX 不截断 | 只暴露语义字体角色 | 闸 G12 + AX5 截图 |
| NFR-UI-003 | 44pt / 对比度 / 不单靠颜色 | `Theme.Metrics` + 语义色约束 | 闸 G12 + 走查 |
| NFR-UI-004 | Reduce Motion | 动效统一走 `Theme.Motion`，自动降级 | 测试（开减弱动效走查） |
| NFR-UI-005 | 只有纸墨朱砂一套（明/暗） | `Theme` 只有三个自定义色 + 语义色 | 闸 G12 + 测试（无第二套色板） |
| NFR-UI-006 | iPad 侧栏两栏/横屏/分屏/键盘 | `PadShell` + `LayoutMetrics`（§8.7） | 测试（G-11 真机） |

### A.7 交付与发布（NFR-DELIV-001~006）

| ID | 需求要点 | 架构机制 | 强制手段 |
|---|---|---|---|
| NFR-DELIV-001 | 未签名 IPA / 同 bundle id / 版本单一源 / 构建号单调 | `Version.xcconfig` + CI 版本闸（§10.2） | 闸 G11 + CI |
| NFR-DELIV-002 | 出包三闸 + 插件嵌入 + 只发最终包 | CI `ipa` job（§10.3） | 流程（CI 红） |
| NFR-DELIV-003 | 每版真机矩阵跑完才发 | 里程碑门（§12） | 流程（裁判） |
| NFR-DELIV-004 | 构建可复现（CI macOS；本地 WSL 判据） | CI 四 job + `verify.sh`（§10.3/10.4） | 流程 |
| NFR-DELIV-005 | 仓库卫生（IPA 不进 git / clone 可控） | 新目录 `.gitignore` + 策略（§10.5） | 流程（待 Q3） |
| NFR-DELIV-006 | 多人分发口径 | 关于页四项 + 诊断导出（§4.17） | 测试（G-12） |

---

## 附录 B：24 条复发 → 架构机制

> 对应需求附录 A.1 的 24 条"同一个错出现两次以上"。每条给"新架构里为什么更难复发 + 谁在守"。

| # | 历史现象 | 新架构机制 | 谁在守 |
|---|---|---|---|
| 1 | 同一超时值多处重复 | `Deadline`/`TimeBudget`，网络 API 无 timeout 参数 | 编译器 + 闸 G01 |
| 2 | 浅色主题先黑再白（启动图颜色双源） | 颜色只有 `Theme` 一套；启动图资源单一变体 | 闸 G12 + UI 用例 |
| 3 | 联想面板从屏幕顶滑下 | 面板固定锚点（搜索框下沿）+ 模板 | 闸 G07 + UI 用例 |
| 4 | 开屏双变体（白/黑耳机） | 资源单一来源 + 出包闸（资源清单） | 流程 + 闸 |
| 5 | B 站"查看全部"首屏套动画 | 列表模板统一进场，不逐页自定义 | 模板 + UI 用例 |
| 6 | 《雨爱》封面/歌名被改 | `DisplayedTrack`（只读快照）与 `ResolvedAudio` 分离 | 类型 + 测试（端到端） |
| 7 | "全过"实际只跑 16.6% | 测试清单闸 + 数量下限 + 禁 skip | 闸 G18 |
| 8 | 超时闸绿但 APIClient 自抄 6 份 | 网络入口没有 timeout 参数 | 编译器 + 闸 G01 |
| 9 | 下载列表 80 行/8 行（诊断读数决定行为） | 诊断只写不读；健康度只进选路 | 类型 + 闸 G10 |
| 10 | 识曲主结果选到最短剪辑 | 官方顺序 + 身份/时长闸（reducer 前置） | 测试 + 真机 |
| 11 | 收藏指纹回填"看运气" | 补全队列显式状态 + 完成标记 + 预算 | 测试 + 闸 G04 |
| 12 | 点一行只播一首 | `PlayQueue` 私有构造 + 唯一入口 | 编译器 + 闸 G16 |
| 13 | 两条起播路径各抄 20 行 | 起播只有一个 `QueueStarter` + reducer 一个入口 | 编译器/类型 |
| 14 | 视图层"费手段"改全局状态 | Features 看不到可写全局；单例白名单 | 编译器 + 闸 G02/G05 |
| 15 | 启动靠等秒数 + Tab 预热 | 启动四阶段真信号；禁 sleep | 闸 G04 |
| 16 | 封面并发写坏字典 → 8 份同栈崩溃 | 图片管线 actor 化 + 单飞去重 + 上限 | 编译器 + 测试 |
| 17 | B 站行对、播放页身份不对 | 两种类型分离 + 展示只认快照 | 类型 + 测试 |
| 18 | 连续 7 首各等 22s | 绝对 Deadline + 并行 + 离线短路 | 类型 + 真机 trace |
| 19 | 伪无损（5300kbps/94MB/自称 11843s） | `StreamVerifier` 纯规则 + 合理区间 | 测试 + 闸（规则只有一份） |
| 20 | 未提交先出"没有找到"并收键盘 | 搜索状态机（输入词/提交词分离） | 类型 + UI 用例 |
| 21 | 敲第一个字符丢键盘 | 固定 header 容器（不在 List 段头） | 闸 G07 + UI 用例（键盘像素） |
| 22 | 段头计数行条件插入丢焦点 | 模板固定段头；条件内容不进段头 | 闸 G07 + UI 用例 |
| 23 | R4 绿但调用处写 timeout: 12 | 没有 timeout 参数 + `TimeBudget` | 编译器 + 闸 G01 |
| 24 | 每次启动无条件删 DurationTruth | 一次性任务 = 显式 `LaunchTask` + 标记 + 预算 | 闸 G04 + 测试 |

---

## 附录 C：技术选型 ADR（每条：决定 / 被否 / 理由 / 重新评估条件）

| ADR | 决定 | 被否方案 | 理由 | 重新评估条件 |
|---|---|---|---|---|
| ADR-01 | **SwiftUI + `@Observable`**（iOS 17） | UIKit + 手写状态；UIKit 混合 | C1 已用 17-only API；SwiftUI 的声明式更适合"状态投影"；旧版 39 个 View 已全 SwiftUI | 出现 SwiftUI 无法解决的性能/焦点问题（如 1000 行 + 复杂 cell）→ 该屏降 UIKit |
| ADR-02 | **3 包 7 target**（CoreKit / MusicUI / MusicAdapters） | 单 target；2 包（UI 与三实现同包）；17 个功能包 | 包边界把"视图层↔实现层"表达成依赖关系，让 G19 闸能判、让 SwiftPM CLI 能挡（Xcode 打包构建不执行 SwiftPM 依赖图，见 ADR-16）；SwiftPM 让新增文件不改工程文件；`swift test` 能在 WSL 跑 | 编译时间明显恶化，或包依赖声明成为负担 → 合并/拆分 |
| ADR-03 | **版本化 JSON 文件** | SwiftData / Core Data / SQLite | 旧格式可直接读（迁移保真）、Linux 可测、原子写/备份可控、回滚安全、零依赖 | 单类 >5 万条、需要跨表查询、真机写盘卡顿（见 §6.6） |
| ADR-04 | **actor + `@MainActor` + Swift 6（分 target）** | 纯 `DispatchQueue` + 锁；全 Swift 5 | 共享可变状态由编译器守；旧版 8 份同栈崩溃源于共享字典 | 系统框架 Sendable 注解阻塞 → 该 target 暂降 Swift 5 + 登记 |
| ADR-05 | **三个纯 reducer**（播放/下载/迁移） | 继续 OO + 锁 + 特判；全部功能都 reducer | 只给"并发密集 + 状态多"的三处上 reducer；其余用 `@Observable` 模型，避免过度设计 | 发现其它模块也出现时序类复发 → 补 reducer |
| ADR-06 | **绝对 `Deadline` 贯穿异步** | 继续用 `NetTimeouts` 常量 + 闸 | 常量挡不住"新数字"，绝对时刻让叠加在类型上不可能 | 需要"非网络"的预算类型时复用同一类型，不新增机制 |
| ADR-07 | **XCTest + `swift test`（Core/Domain）**，退役自研 SelfTest 执行器 | 继续 swiftc 白名单 + 自研断言器 | 标准工具、清单闸、Linux 可跑、CI 与本地同一入口 | 设备端仍需冒烟 → 保留一个"设备自检"页面（不是主判据） |
| ADR-08 | **薄 xcodeproj + SwiftPM，不引入 XcodeGen/Tuist** | 手写全量 pbxproj（现状）；XcodeGen 生成 | 业务文件全部在包里，工程文件极少改；少一个构建期工具就少一类 CI 故障（旧版 1,172 行手写文件每 1.5 提交改一次） | 若 target/资源变化频繁到工程文件仍需常改 → 再评估生成器 |
| ADR-09 | **手写 `AppContainer` 注入** | 第三方 DI；全局单例 | 依赖关系显式、可测试（能造第二个容器）、零依赖 | 依赖数量失控（>50）→ 拆子容器，不引框架 |
| ADR-10 | **协议 + 注册表**（适配器） | 插件动态加载；把平台写成 switch 长链 | 编译期可查、无反射、满足"新增一家只加一个文件 + 注册一行"（A-7） | 需要运行时加载（不可能：iOS 自签无动态库） |
| ADR-11 | **自研 `HTTPClient`（URLSession）** | Alamofire 等网络库 | 零第三方依赖（C15）；需要的是"Deadline 感知 + 单飞去重"，薄封装即可 | 需要复杂拦截/重试策略且自研成本过高 → 再论证 |
| ADR-12 | **自研图片管线**（内存+磁盘+单飞+身份闸） | Kingfisher/SDWebImage | 需要"死链判死 + 身份闸 + 并发上限"，第三方不覆盖；零依赖 | 同 ADR-11 |
| ADR-13 | **共享 Feature + 两套外壳**（iPhone / iPad） | iPad 单独一套界面；iPad 用同一外壳拉伸 | 需求"功能不缩水"（FR-IPAD-007）；一套画面两套骨架，避免两份实现 | iPad 交互出现结构性差异（如多窗口编辑）→ 单独外壳内再分 |
| ADR-14 | **迁移"旧只读、新写新文件"** | 原地升级旧文件格式；一次性清空 | 回滚安全（G-9）、失败不丢数据、幂等可重跑 | 需要"双向同步/合并"时（V1 明确不做） |
| ADR-15 | **依赖边界分两段守**：跨包 product 由 SwiftPM 依赖图强制（编译器报 `No such module`）；系统框架（AVFoundation / UIKit / WebKit / URLSession 等）靠 G02 闸 + 考试 | 以为"编译器能挡住一切越界"（A-1 原写法）；靠人审查 | Swift 6.0 没有"按 target 限制 import 系统框架"的能力，任何 target 都能 import AVFoundation；原 A-1 的写法会让人误以为这一层已被编译器覆盖（实际是 G02 在守） | 语言/工具链提供按 target 的 import 限制能力（如 frontend flag）→ 该段改由编译器守，G02 只留考试作回归 |
| ADR-16 | **依赖方向的守门人是 G19 闸**（包边界负责表达；拆 3 包保留） | 只靠"编译器强制"（D1 原写法）；只靠审查 | 2026-12-13 A-1 演练（CI run #8，带对照实验）：Xcode 打包构建对 `JZFeatures import JZNetwork`（跨包未声明）、`Widget import JZUI`（跨包 product 未声明）、`JZAudio import JZNetwork`（同包兄弟）**全部编译通过**；同样写法本机 SwiftPM `swift build` 报 `no such module`。即 SwiftPM 依赖图在打包链路上不生效，**编译期挡不住任何 import 边界**。所以：拆 3 包保留（依赖关系清晰、SwiftPM CLI 可挡、G19 可判），但 CI 的实际守门是 G19（+ G02 管系统框架） | Swift 工具链出现"按 target 的 import 限制"能力，或 Xcode 开始执行 SwiftPM 依赖图 → 可把 G19 降级为回归闸；若 G19 被绕过（新写法），按考试补样本 |

---

## 附录 D：从现状继承的 20 条契约 → 新架构落点

> 来源：`engine-contracts` 只读取证（读 8 篇 iOS 文档 + 定点读代码）。这 20 条是"用户已经在依赖的行为"，重写必须保留语义；实现全部重写。

| # | 契约（现状代码事实） | 新架构落点 |
|---|---|---|
| 1 | 歌身份 = `platform + platformID` | `JZCore/TrackID` |
| 2 | 同录音判定 = 版本类子集 + 歌手 + 标题证据 + 时长 ≤4s（专辑证据 ≤1s） | `IdentityEngine.verdict` + `DurationTolerance` |
| 3 | 搜索四家并行、单平台 8s、失败不外抛 | `SearchEngine` + `PlatformStatus` |
| 4 | 排序 = 标题 .5/歌手 .3/专辑 .2 + 位次先验；去重键不剥括号 | `SearchRanker`（`JZCore` 策略） |
| 5 | 点行 = 整列队列；不在列表返回 false 由页面提示 | `QueueFactory` + `QueueStarter`（§5.5） |
| 6 | 取流多腿并行、过闸先赢；失败统一短文案 | `StreamEngine` + `AppFailure` |
| 7 | 取流结果数据契约（url/backend/quality/format/kbps/bytes/directId/matched*） | `ResolvedAudio` + `AudioFacts` |
| 8 | 验真 = Range 头嗅探（唯一魔数表）+ bytes÷duration 反推 | `StreamVerifier`（`JZCore` 规则 + Network 嗅探） |
| 9 | 下载"目标档 → 降档必须明说"；95% 体积 + 容器重嗅 + 1.5s 时长闸 | `DownloadReducer` + `DownloadRules` |
| 10 | 文件名 `<歌手> - <歌名> [平台/后端].<真实容器>`；三子目录；旧目录自动搬家 | `DownloadFilePolicy`（`JZCore`）+ `FileStore` |
| 11 | 歌词链序 + 身份闸（±4s/歌手≥90/版本类一致/总分>55）+ 文件头时长校验 | `LyricsEngine` + `IdentityGate` |
| 12 | 歌词空态必须写原因（身份拒/无候选/纯音乐/超时） | `LyricsOutcome` + `FailureCopy` |
| 13 | 逐字数据结构 = 绝对毫秒 + `hasWordTiming` 决定渲染 | `LyricsLine`/`LyricWord`（`JZCore`） |
| 14 | 封面链 + 坏地址拉黑 + 全失败 nil（宁占位不贴错图） | `CoverEngine` + `CoverPolicy` |
| 15 | 外部条目 → Song 唯一通道 `TrackSeedResolver`（拒绝原因 + 必须报错） | `TrackSeedResolver`（`JZDomain`） |
| 16 | 心动队列：会话队列、append、`index+1`、末尾 nil、失败退回列表 | `HeartbeatEngine` + `PlayQueue`（append 语义） |
| 17 | 当前曲记忆字段与恢复（r2：只要起播过就记住；重开暂停不自动播；自然播完归 0；仅无有效记忆放热门） | `PlaybackSnapshot` + `PlaybackMemoryRules`（`JZCore`）+ 存储 |
| 18 | 播放常量集中：四模式顺序 + 连跳 3 + 时长闸 25s | `PlaybackPolicies`（`JZCore`） |
| 19 | 适配器二选一 + 注册表唯一入口（搜索/取流各一个注册表） | `AdapterRegistry`（§9.2） |
| 20 | 后端冷却规则（错误码→秒数）+ "诊断只记录不决定行为" | `BackendHealth`（Domain）+ 诊断只写（§9.4） |

---

## 附录 E：现状 → 新架构对接清单（删什么 / 改什么 / 留什么）

### E.1 明确不继承（旧结构债务，逐项对应需求 §4.5）

| 旧结构 | 问题 | 新做法 |
|---|---|---|
| 第二份 `SettingsStore` + 5 处直读 `UserDefaults` 键（`play_mode`/`quality`/`lyrics_cache_limit`/下载目录 bookmark/冷却表） | 同一设置两个真值源，开关看起来不生效 | 唯一 `SettingsStore` + 类型化 `SettingKey`；所有消费者只读它（闸 G05/G02） |
| 手写 `project.pbxproj` + `add_pbxproj_file.py` 等登记脚本 | 每 1.5 提交改工程文件、1,175 行假 diff | 薄 xcodeproj + SPM 目录（§10.1） |
| 自研 `SelfTest`（8,303 行 / 1,982 条 check / 182 section） | 提前 `exit` 导致"全过"只跑 16.6%；文件清单手写 | XCTest + 测试清单闸（§11.2/11.3）；意图按附录 B/D 迁移 |
| `DiscoverCatalog` 40 首冷启动种子 | 假数据填充首屏（违反 P3） | 不继承；缓存为空 → 失败行 + 重试（§4.3） |
| `startPick/bestForStart/startWindow`（零调用点）、两套播放器遗留、Live Activity 残留 | 死代码/过期能力 | 全部不留；旧版已删的也不复活（W 级） |
| `1.2s` 迟到事件过滤、`sleep` 竞速实现超时、`asyncAfter` 收尾 | 用时间当同步 | `generation` + 事件流 + reducer（§5.6/§7.5） |
| 429 处 `try?` | 静默失败 | 全部映射 `AppFailure`（闸 G03） |
| 启动时无条件跑迁移/补全 | 跑了 20 个版本 | 显式 `LaunchTask` + 完成标记 + 预算（§4.12/4.17） |
| 收藏拆成 6 个 JSON（`favorites` / `favorite_dates` / `favorite_fingerprints` / `favorite_aliases` / `favorite_review_dismissed` / `favorite_backfill_state`） | 同一事实 6 份落盘、写入互相独立【码】 | 一个 `LibraryStore` 收藏域 + 派生索引（§4.10） |
| 16 个文件直接读写 `UserDefaults`（封面坏链、歌单缓存、下载指纹、启动 breadcrumb…） | 偏好/本地状态第二真值源【码】 | `SettingsStore`（偏好）+ `LocalState`（命名空间键注册）（§7.5） |
| 三套音频缓存各自淘汰（PlaybackCache / 心动 / 助眠） | 上限与清理口径三份【码】 | 一套 `MediaCache` 命名空间（§6.5） |
| 上帝文件：`DownloadManager` 3,662 行（4 类型）、`AudioPlayer` 2,426（3 类型）、`URLResolver` 1,336（5 引擎）、`PlaybackRules` 859（11 类型）、`NowPlayingView` 1,958、`DownloadsTabView` 2,260、`DiscoverView` 1,125 | "文件 = 模块"不成立，改一处牵一片【码】 | 按 §4 拆成模块与面板；单文件 ≤600 行（闸 G06） |
| CI 的正向闸只在本地 `verify.sh`（结果行 / section≥182 / 断言≥1964），CI 只靠退出码 | 提前 `exit(0)` 仍可能绿【码】 | 正向闸进 CI `logic` job（§10.3/§11.3） |

### E.1.1 上帝文件拆分去向（实现第 1 天就按这个建目录）

| 旧文件（物理行） | 拆到 |
|---|---|
| `DownloadManager.swift` 3,662（含 AppDelegate / PerfProbe / CrashReporter） | `DownloadEngine`（reducer）+ `BackgroundDownloadPort` + `DownloadFilePolicy` + `Diagnostics` + `StorageAudit` |
| `AudioPlayer.swift` 2,426（含 PlaybackTrace） | `PlaybackReducer` + `PlaybackEngine` + `AudioPort` + `NowPlayingPort` + `Diagnostics` |
| `URLResolver.swift` 1,336（URLResolver / SourcePicker / SameSongCrossResolver / DownloadResolver / 死代码 startWindow） | `StreamEngine`（取流）+ `StreamVerifier`（验真）+ `SourceBlacklist` + 下载链并入 `DownloadEngine` |
| `PlaybackRules.swift` 859（11 个类型） | `PlaybackPolicies` / `BackendHealth` / `SnapshotPolicy` / `FailurePolicy`（全部进 `JZCore` 或 `JZDomain`） |
| `NowPlayingView.swift` 1,958 | `PlayerScreen` 容器 + 9 个面板（§8.2） |
| `DownloadsTabView.swift` 2,260 | `DownloadsFeature` + `SongListScreen` 模板复用 + `StorageAuditSheet` |
| `DiscoverView.swift` 1,125 | `DiscoverFeature` + `DiscoverSection` 协议（10 个 section） |
| `NameMatch.swift` 1,361 | `IdentityEngine`（原语唯一一份）+ 5 个派生策略（§5.2） |

### E.2 严格保留（语义不变，实现重写）

- 附录 D 的 20 条契约；需求 §9 的 24 条口径裁决（D-01~D-24）；需求 §8 的 MoSCoW 范围。
- 旧版 22 道闸的**判据意图**（附录 B 24 条复发映射）；闸的实现全部重写、规则重新设计（需求 §4.4 要求）。
- 现有真机矩阵工具链（`pymobiledevice3` + MTC 场景）：框架保留，用例重写。
- 外部依赖分级与"主/备/兜底"口径（需求 §7.4）；`docs/decisions/` 里的否决档案（播客等）继续有效。
- 旧 UITests 的 `accessibilityIdentifier`（`tab-discover` 等）与 14 条用例清单：标识符保持一致，重写后可直接复跑。

### E.3 数据对接（旧路径以代码为唯一来源）

> 原则不变：旧路径/文件名最终由 `LegacyLayout`（M1 实现）一次性枚举，**代码是唯一来源**。
> 下表只是 M1 的输入锚点（本次只读取证的已知事实），M1 必须用它跟自己读到的结果对账；两处不一致以代码为准并更新本表。

| 类别 | 旧位置（已知锚点） |
|---|---|
| 收藏 / 最近 / 搜索历史 / 识曲历史 | `Documents/favorites.json`、`recent_songs.json`、`search_history.json`、`recognize_history.json`；另有 5 个收藏附属文件 + `search_dates.json`【码】 |
| 导入歌单 | `Documents/my_playlists.json` |
| 下载记录 | `Documents/downloads.json`；下载文件 `Documents/Download/{Music,Lyrics,Cover}`（可自定义或外部文件夹书签） |
| 设置 | `UserDefaults` 14 个 key（`appearance` / `lyrics_font` / `rec_seconds` / `wifi_only` / `bg_download` / …） |
| 播放快照 | `UserDefaults` key `last_playback_snapshot_v1` |
| 播放缓存 | `Library/Application Support/PlaybackCache/` + `index.json`（`.part` 残片） |
| 心动缓存 | `Caches/Heartbeat/` + `heartbeat_events.json` |
| 助眠音频 | `Caches/SleepSounds` + `Application Support/SleepSounds` |
| 封面缓存 | `Caches/cover-images`（+ `UserDefaults` 里的坏链/URL 缓存） |
| 封面 / 歌词旁车 | 下载目录下的 `Cover/`、`Lyrics/` |
| 旧版已有的一次性搬家 | `Documents/Music` → `Download/{Music,Lyrics,Cover}`（旧版自己在启动时做，新版迁移要兼容两种布局） |

- 迁移报告必须逐类列出"读到多少 → 复制多少 → 校验多少"，差异 = 失败。
- 旧版本地数据**无 schema 版本、解码失败静默空**（`try?`）【码】——所以迁移前先做一次"能读出多少"的只读演练，读不出/解不开的旧文件要单列，不能当成"本来就没有"。

### E.4 文档处置

| 文档 | 处置 |
|---|---|
| `docs/requirements/2026-12-12-iOS重写-需求文档.md` | **行为唯一来源**，继续维护 |
| 本文件 | **结构唯一来源**，结构变更先改这里 |
| `docs/ios/ONE-ENGINE.md` | 保留原则；具体清单由本文件 §3.2/§5 接管，旧文件标"历史参考" |
| `docs/ios/*`（PLAYBACK/NETWORK/LYRICS/…） | 标"历史参考，实现以需求 + 本文件为准"；不再作为验收依据（需求 §4.6 已列过期项） |
| `docs/design/2026-12-12-原型/` | **仅作参考**（P13-A，2026-12-20：原型 v1 从未评审、不追认）；不作画面唯一来源/验收依据；行为以需求为准，UI 口径以 P1–P14 / U 表为准（§8.9） |
| `docs/decisions/` | 继续累积（新增结构决定 → ADR 追加到附录 C + 落地 `docs/decisions/ADR-xxxx.md`） |

---

## 本文件的状态与下一步

| 项 | 状态 |
|---|---|
| 版本 | **v1 草案（2026-12-13）**；Q1–Q4 已于 2026-12-13 拍板；UI 口径 2026-12-20 按 P1–P14 增补（§8.9） |
| 依据 | 需求 v1.0（190 FR / 57 NFR / 25 拍板）；原型 v1（**未评审、仅参考**，P13-A）；`ONE-ENGINE.md`；现状只读取证（代码/CI/引擎契约） |
| 已自检 | 17 模块 ↔ 需求模块全覆盖；57 NFR 全表无空项；24 条复发全映射；8 条架构决定有被否方案；A-1~A-10 可执行判据 |
| 未验（诚实清单） | 未在 Xcode/macOS 上验证 SPM + 薄工程可编译（M0 首日验证）；未验证 Swift 6 在 AVFoundation/WebKit 的编译噪音（M0 定策略）；未跑真机（架构阶段不需要） |
| 下一步（第 4 步） | 老板点头 + Q1–Q4 后，从 **M0 骨架**开始；每片按 §12 的仪式交付 |
| 变更规则 | 结构变更 → 先改本文件（附录 C 追加 ADR）；行为变更 → 先改需求文档；两者都改完才落码 |
| 不变量 | 本文件不新增用户可见行为；与需求冲突以需求为准；原型/旧设计稿仅作参考（P13-A），冲突以需求与 U 表为准 |

> **一句话**：这次架构的核心不是"分了几个模块"，而是**把过去靠人记、靠闸扫、靠补丁维持的 8 个事实，
> 变成了编译器能检查、类型能表达、测试能证明的东西**。做到这一点，重写才算真正换了地基。





