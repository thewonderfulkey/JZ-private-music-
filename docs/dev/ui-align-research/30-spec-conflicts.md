# 30 · 设计总纲 / 需求 / 原型 / 冲突口径（UI 对齐调研 · 子任务 3）

> 日期：2026-12-20。**只读调研**：本轮未构建、未联网、未跑模拟器/真机、未改任何源码或文档；本文件是唯一写入。
> 范围：只盘点「应该长什么样、应该怎么交互」的**书面依据**及其冲突；旧版、v3 的逐项 UI 清单分别见 `10-old-ui.md`、`20-v3-ui.md`，视觉对照见 `40-visual-evidence.md`。本文件不代替那三份，只做**对账锚点 + 口径裁决建议**。
> 证据记号：`[A]` 旧版实际 App（冻结 `ios/`，v2.4.234/412）· `[B]` 旧版设计总纲/旧 IA/POLISH/mockups · `[C]` 原型 v1（12-12 草案）· `[D]` 需求 v1.0 · `[E]` v3 现状（2.5.0(1)，M8-S1r2 时点）。
> 置信记号：**观察**＝直接读代码/文档/截图所得；**计算**＝由代码色值按 WCAG 公式复算；**推断**＝多证据推出但未实测，单独标注。所有文件:行号均为本仓库当前工作树。

---

## 0 一页结论（给 lead）

1. **书面依据不是一套，而是四套半，且互相打架**：旧设计总纲（11-16 起草、最后改到 11-23，**没跟上** 12-07 下线长按、12-10 开屏改静态、12-11 启动图改 storyboard、11-16 换耳机图标）≠ 旧版实际 App（v2.4.234/412）≠ 原型 v1（README 自称**待老板评审**、动效只示意）≠ 需求 v1.0（行为唯一源，但**几乎没写视觉/动效/触觉/图标**）。**整本设计总纲不能当验收基准**；旧版实际代码/真机是观感事实基准，需求是行为基准，原型只作布局参考（本文件 §2.16 列了 28 条 B↔A 偏差）。
2. **最该先改、且四方证据都指向同一答案的是「浅色主题」**：旧版实际、设计总纲、原型、需求 D-12/NFR-UI-005 全是**纸墨朱砂**（`#FAF8F3` / `#B03A2E`），只有 v3 浅色是**青绿**（`accent #338C7A`、`accentFill #297869`、白卡 `#FFFFFF`、近黑字 `#1F1F21`；`AppearancePolicies.swift:48-56`）。这不是小偏差：**收藏心形、播放键、Tab 选中、开关、进度条、重试按钮全变青绿**（`FavoriteButton.swift:21`、`ControlPane.swift:58`、`JZTabBar.swift:37`、`ProgressPane.swift:22`、`AppearanceThemeTests.swift:29-38` 把青绿锁死）。而 `FR-TRACE.md:247` 还写着「明/暗纸墨朱砂令牌」。→ 见 C-04。
3. **播放页是三方各画一套**：旧版实际是**深色沉浸**（`NowPlayingView.swift:303-319`：黑底 + 封面 46pt 模糊 + 黑色渐变；白字、白圆播放键 `:1105-1123`、封面圆角 22 `:439`、双击封面看歌词 `:446-456`；真机截图 `docs/images/screens/ios-player.jpg`）；原型 v1 与旧 mockup 是**浅色纸面**（`docs/ios/mockups/03-player.png`、`shots/04-player-cover.png`）；设计总纲 §5.3 又是第三种「封面取色 gradient + material」（`:165`）；v3 是浅色纸面 + 大留白（证据 `evidence/v3-M4/device/lyrics/m4-04-player-cover-plain.png`）。老板说的「播放页 UI 还是垃圾 / 没对齐原版」必须先定**视觉方向**（C-08）。
4. **开屏与图标：上一轮预期需要纠正**。旧版 v2.4.234 的开屏**不是**三拍动画，而是**静态耳机标**（2.4.215 起 `72d3e99a`「开屏真静态」）：启动图 `LaunchScreen.storyboard`（`LaunchPaper` 纸底 + 150pt `LaunchMarkSolid`）+ `SplashView` 静置 `stillTotal = 0.12+0.60 = 0.72s`（`SplashTimeline.swift:103,116-119`）再退场 `0.54s`（`SplashView.swift:40,82`）≈ **1.26s**；设计总纲的三拍动画写「1.52s」(`:15`)、「1.72s」(`:52`)、「1.46s」(`:193`)，mockup `splash-frames.png` 到 1.72s、`splash-icon-v1.html:48` 写 1.80s；原型**没做分镜**、只是 1.9s 自动跳（`index.html:2097`；README `:102,:123`）。**v3 两层都没有**：无 Splash 代码、无 LaunchScreen 故事板，`Info.plist:38-39` 是空 `UILaunchScreen` → 旧版 `Info.plist:27-36` 记录的「0.47 秒纯黑」坑有很大概率重演（**推断，未实测**）。另外旧版 App 图标是**黑耳机纸底**（`AppIcon.png`；`1a5f1e02`「换品牌图标（耳机版）」），不是设计总纲 §7.2 的朱砂印章「音」；v3 `AppIcon.appiconset` 只有 `Contents.json` 没有 PNG → 真机图标为空/默认（**推断**，未实测；C-06/C-07）。
5. **动效/触觉/点击反馈：旧版很足，v3 基本没有，且需求/验收门不管**。旧版：`Haptics` 11 种、51 处事件调用（另 `prepare` 3 处，共 54 处）；`63` 处 `.press`（0.95/0.78）+ `12` 处 `.pressSubtle` + `17` 处行亮带（`TapFlashBand`，`PressTiming` 0.16/0.10/0.18/0.17/0.52/0.36）；Tab 胶囊 `matchedGeometryEffect` + `symbolEffect(.bounce)` + 触觉 + 角标；收藏 `bouncy 0.26` + 触觉；播放页 `panelSwap` + `symbolEffect`；识曲三拍；开屏。v3：**0 处触觉**、**125 处 `.buttonStyle(.plain)`**、仅 `JZPrimaryButtonStyle`（压暗 0.82 / 0.14s，`ButtonStyles.swift:15-17,27-29`）与 6 处 `.bordered`；Tab 只有换字色（`JZTabBar.swift:24-45`，无胶囊/无角标/无选中 trait）；无收藏心跳；无播放页自定义转场（仅系统 `fullScreenCover`）；**唯一成体系的是识曲三拍**（`RecognizeMotionPolicies.swift:9-42` 常量与旧版一致，`RecognizeStage.swift:71-93,137-246`）。需求全文：**「触觉」0 次、「按压」0 次、「App 图标」0 次**；只有 NFR-UI-004（Reduce Motion）、FR-LYR-003、FR-APP-009 提到动效（C-11/C-12/C-13）。
6. **追溯与验收门是空的**：`FR-TRACE.md` 中 **FR-APP-001 / 002 / 003 / 005 / 006 / 007 / 009 全无行**（FR-APP-001 悬空确认）；**NFR-UI-001~006 一条行都没有**；FR-IPAD 只有缺口条（`:560`「未开始」）。V1 的 12 道门（`需求:1040-1051`：G-1 判据 / G-2 闸 / G-3 断言 / G-4 UI 用例 / G-5 真机 S-I-Q / G-6 出包 / G-7 裁判 / G-8 迁移 / G-9 回滚 / G-10 性能 / G-11 iPad / G-12 多人）**没有「视觉还原、图标、开屏、动效、按压反馈、触觉、VoiceOver/Dynamic Type/对比度/Reduce Motion」任何一道**。架构 §12（`:1522-1538`）没有「设计系统/UI」片，R13（`:1570`）把 UI 细节推给「实现阶段逐屏走查」；M8 只剩片 2 iPad，M9 是迁移+矩阵+验收。**「图标、开屏、动效、点击反馈目前没有任何一片负责」成立**，而且「走查」也没有判据/门/负责人。
7. **原型是「未评审草案」却被当成「已定」**：README `:8` 写「草案 v1 · 待老板评审」、`:93`「动效只做示意」、`:102`「没有做开屏分镜」；仓库里没有评审记录，原型目录自 M0 提交后无修改；但架构 `:4` 称「已评审的可点击原型」、`:12` 称「UI 视觉细节（原型已定）」、`:1570` 又把动效推回 `IOS-UI-DESIGN §6.1`。v3 的布局（5 Tab、浅色纸面播放页、单击切歌词、iPad 侧栏）都是照这份未评审原型铺的。→ 老板本轮评审原型，等于**追认或纠偏 v3 的布局**（C-16）。
8. **给 lead 的「旧版基准」建议**（详见 §5.7）：视觉身份（颜色/图标/字体系统/播放页沉浸感）以 **[A] 旧版实际 + [D] D-12/NFR-UI-005** 为准；信息架构与已拍板新决策（5 Tab、iPad 侧栏两栏、队列=可见列）以 **[D]** 为准；布局可参考 [C] 但**不追认未评审部分**；交互手感（按压/亮带/触觉/转场/识曲三拍）以 **[A] 的实际参数**为准，[B] 中已被 12-07/12-10/12-11 推翻的数值（0.55s 长按、三拍 1.72s、印章图标、iPad 底栏、旧 5 Tab）**不要照抄**。**播放页视觉方向、开屏形态、图标（耳机 vs 印章）、封面↔歌词手势** 4 件请老板先拍板（§8 Q1–Q4）。

> ⚠ 需老板先定的 4 件（按影响）：Q1 浅色主色/浅色整套令牌（朱砂 vs 青绿）→ Q2 播放页视觉方向（旧版深色沉浸 vs 原型浅色纸面）→ Q3 开屏（旧版静态 1.26s vs 设计三拍 1.46/1.52/1.72）→ Q4 App 图标（旧版耳机 vs 设计印章「音」）。其余 Q5–Q14 见 §8。

---

## 1 材料、版本与可信度（先校准「谁说的算」）

### 1.1 材料清单与用法

| 角色 | 材料 | 实际时点 / 状态 | 可信度与用法 | 必须注意 |
|---|---|---|---|---|
| **A 旧版实际 App** | `ios/`（冻结 v2.4.234/412） | 12-13 冻结（`ios/FROZEN.md:1-15`）；`project.pbxproj:1018,1027,1032`＝412 / 2.4.234 / 设备族 1,2 | **观感/交互的事实基准**：代码 + 真机截图 + 可核对参数 | `ios/` 只读；brief 写「v2.4.231 前后」，**实际冻结点是 v2.4.234/412**；旧文档多处停更 |
| **B 旧设计总纲** | `docs/ios/IOS-UI-DESIGN.md`（340 行） | 自称「设计稿（未落码）」(`:3`)；最后改动 11-23（`6e707409`）；**未同步** 12-07/12-10/12-11 的旧版变更 | 设计意图/参数来源；**与 [A] 冲突以 [A] 为准并标注**（brief 口径） | 内部自相矛盾（系统 TabView vs 自绘底栏；iPad 底栏；1.46/1.52/1.72；印章 vs 耳机）；列了 28 条 A↔B 偏差（§2.16） |
| **B 旧 IA** | `docs/ios/IOS-IA-SCREENS.md`（672 行） | 顶部自认 §1 已过期（`:3-9`，11-16 改 5 Tab） | 页面布局/五态/无障碍条目仍可参考；导航/播放页形态/列表交互已过期 | 仍写 6 目的地→5 Tab（发现/搜索/识曲/下载/资料库，`:31-56`）、播放页 `.sheet`（`:60,:317`）、封面单击（`:354`）、长按菜单/左滑（`:262-275,:515`）、iPad 不做侧栏（`:621`） |
| **B 迁移对照** | `docs/ios/IOS-FEATURE-PARITY.md` | Android v2.1.95 基线（`:3-5`） | 功能落点/意图；不宜当 iOS 现状 | §1 `:13` 写 5 Tab 含搜索/资料库，`:14` 又写自绘底栏，自相矛盾；§9 设置表过期（`需求:1286`） |
| **B 打磨** | `docs/ios/IOS-POLISH.md`（81 行） | 11-16，已落码、真机未验（`:3`） | 旧版无障碍/动态字体/iPad 单列 700 的直接证据（与旧代码一致） | iPad「不做侧栏、700 居中」(`:39-45`) 与 D-19 冲突（D-19 后出） |
| **B mockups** | `docs/ios/mockups/*`（5 张静态 + motion-rework + splash-frames + press-timing + splash-icon-v1 等） | 11 月各轮设计预演 | 设计参数/分镜来源 | `03-player.png` 是**浅色纸面**（≠ 旧版实际深色播放页）；`press-timing.png` 画的是**长按 0.55s**（12-07 已下线）；`splash-frames.png` 是耳机三拍 1.72s（≠ 旧版实际静态 1.26s） |
| **C 原型 v1** | `docs/design/2026-12-12-原型/{README.md,index.html,shots/}` | **草案 v1 · 待老板评审**（README `:8`）；21 iPhone + 4 iPad + 6 弹层（`:11`）；仅 4 页有状态层（`:24`）；自 12-12 无修订 | **只作布局参考**；冲突时以需求为准（README `:148`） | 动效只示意（`:93,:102`）；没做开屏分镜（`:102,:123`）；左滑/长按未画（`:101,:125`）；iPad 侧栏（`:99`）；封面单击（`:100`）；有未评审风险 |
| **D 需求 v1.0** | `docs/requirements/2026-12-12-iOS重写-需求文档.md`（1314 行） | **已批准 v1.0**（12-12；`:1303-1308`）；190 FR / 57 NFR / 25 项拍板 | **行为唯一源**；改行为先改它（`:1307`） | 视觉/动效/触觉/图标覆盖极薄：全文「触觉」0、「按压」0、「App 图标」0；开屏时长 D-10 推给原型，原型未定（`:972`）；手势未锁（原型 README `:100`） |
| **D 追溯** | `docs/requirements/FR-TRACE.md`（560+ 行） | 随 M1–M8-S1r2 回填到 12-20 | UI 相关 FR 的现状/证据入口 | **FR-APP-001/002/003/005/006/007/009 无行；NFR-UI-001~006 无行；FR-IPAD 仅缺口条** |
| **架构** | `docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` | 12-13；已评审 | 模块职责/闸/排期 | §12 无设计系统/UI 片；R13 把动效/手感推到「实现阶段逐屏走查」(`:1570`)；把原型称「已评审」(`:4,:12`) |
| **当前计划** | `docs/dev/v3-M8-plan.md`（65KB） | r2（12-20）：自动段完成、人工段待机主（`:3-6`）；**M8 片 2 iPad 下一轮**（`:13-14,:217-219`） | 当前状态/下一步 | 没有任何「UI 美化/图标/开屏/动效」片；`RootShellView` 仍 iPhone 壳（`:200`）；`work/m8-ipad-recon.md` 列了 4 个待拍板（`:21`） |
| **E v3 代码** | `ios-v3/`（2.5.0(1)，`App/Version.xcconfig:1-2`） | M8-S1r2（`cdc5bcfc` 起） | 当前 UI 事实；UI 在 `Packages/JZMusicUI/Sources/{JZUI,JZFeatures}`；令牌在 `AppearancePolicies.swift` + `DesignTokens.swift` | 不跑模拟器/真机，仅代码+已有证据截图 |
| **E 证据截图** | `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png`（浅色设置页，青绿开关/Tab）；`evidence/v3-M4/device/lyrics/m4-04-player-cover-plain.png`（浅色播放页）；旧版对比 `docs/images/screens/ios-player.jpg`、`ios-settings.jpg` | 真机 | 观感核对 | `docs/images/screens/ios-discover.jpg` 仍见「猜你喜欢」、`ios-settings.jpg` 只有部分组 → **旧截图早于 v2.4.234，不可当最终旧版基准**（仅 `ios-player.jpg` 与当前深色/双击代码吻合，可作播放页佐证） |
| **调研文档** | `docs/design/UI设计文档.md`（255 行） | 10-28 学习沉淀；Spotify 绿/紫、64dp 等（`:3-5,:41-70`） | D-12 明确「只作参考，不作验收依据」(`:974`) | v3 浅色青绿疑似受其影响（**推断**；无提交说明指向，`f9bfe50a` 直接落码） |

### 1.2 时间线（解释为什么 B 与 A 打架）

| 日期 | 提交/事件 | 对书面依据的影响 |
|---|---|---|
| 11-16 13:19 | `920af8e2` 设计总纲/IA/迁移对照 + 5 张视觉稿 | B 的初稿：5 Tab=发现/搜索/识曲/下载/资料库、系统 TabView、iPad 底栏、印章图标、播放页浅色稿 |
| 11-16 16:32 | `1a5f1e02` 换品牌图标（1024 耳机版）+ 显示名 JZ 音乐 + 启动屏纸底 | 旧版实际图标变成**耳机**；设计总纲 §7.2 的「朱砂印章」**从这天起过时** |
| 11-18 14:07 / 22:43 | `b5e84ee5` 开屏三拍动画；`11d1c776` 短按 0.12s 铺满、点歌动作延后 0.22s | 设计总纲 §6.1 的开屏与按压数字来自这一代；`press-timing.png` 同代 |
| 11-22 / 11-23 | `5a983383` 开屏 1.72→1.52s；`6e707409` 开屏柔化 | `IOS-UI-DESIGN.md` 最后一次改动（11-23）；之后旧版继续改而文档未同步 |
| 12-07 | `27f583d3` **全局下线长按**（按压只留短按 + 删掉所有长按菜单） | 设计总纲的「长按 0.55s 慢慢铺满」与 `.rowPress` 设计**作废**；旧版实际只剩短按亮带 |
| 12-10 | `72d3e99a` **开屏真静态**（删 `TimelineView` 逐帧动画，停 `stillHold` + 退场）；`6fbc0304` 12-11 换回 `LaunchScreen.storyboard`（0.47s 纯黑教训） | 旧版实际开屏 = 静态耳机标 + 固定浅色纸底；设计总纲的三拍分镜**不再是旧版实际** |
| 12-12 | 需求 v1.0 批准（25 项拍板）；原型 v1 做出（待评审） | D 生效；C 只是草案 |
| 12-13 | 架构设计；旧线冻结 | A 定格在 v2.4.234/412；M0 开始 |
| 12-15 | `f9bfe50a` M5 片 4：外观三档，**浅色落在青绿主色 + 白卡** | v3 浅色偏离 A/B/C/D；测试锁青绿；`FR-TRACE:247` 仍写「纸墨朱砂」 |
| 12-16–12-19 | M6 发现 / M7 识曲+心动+助眠（识曲三拍移植） | 识曲动效保留；其他页面沿用浅色/无动效骨架 |
| 12-19–12-20 | M8-S1 系统面 + r2；老板真机叫停 UI | 图标/开屏/动效/点击反馈无片负责暴露；本调研启动 |

### 1.3 读法（本文件怎么用）

- **先看 §5 冲突表**：每条给 A/B/C/D/E 五列 + 冲突判断 + 建议基准 + 是否要老板拍板。
- **要逐条核对「应然清单」**：看 §2（B 的全部要素）、§3（D 的 UI 约束与 v3 现状）、§7（候选总表，供 lead 与 10/20 清单对账）。
- **要核对上一轮结论**：看 §6。
- **要排老板问题**：看 §8。

---

## 2 旧版书面依据（B）逐条提取（含与 A 的偏差提示）

### 2.1 设计总纲 §0–§1：概念、五原则、黑名单

| 要素 | 书面规定 | 依据 |
|---|---|---|
| 一句话概念 | 「宣纸、墨、朱砂，装在一台 iOS 设备里」；骨架 100% 系统原生控件（TabView / NavigationStack / List / Sheet / ContextMenu / Materials），品牌只从三处渗出：纸底、墨色文字、朱砂一点；加两件「画」（封面、歌词） | `IOS-UI-DESIGN.md:11-14` |
| 裁判标准 | 任何「不像 iOS」的控件必须删；任何「删掉就不像 JZ」的才保留。Android 的墨印底栏、方块朱砂播放钮、纸签弹层、毛笔题字、山水位图、水墨开场**全部不进 iOS**，由系统控件+材质+动效替代；唯一例外是开屏（按图标做动画） | `:11-15` |
| 原则 1 内容优先 | 列表页无卡片边框/分区块色/渐变底，只有纸底+发丝线；装饰只允许在空态、启动页、关于页 | `:23` |
| 原则 2 系统控件优先 | 搜索 `.searchable`、设置 `Form`+原生 `Toggle/Picker`、长按菜单/`.swipeActions`、`.sheet`/`.confirmationDialog`；禁止重画开关/滑块/分段/返回 | `:24` |
| 原则 3 一点朱砂 | 一屏只允许一处实心朱砂（主播放钮/主按钮/选中态），其余只做描边/小字/圆点 | `:25` |
| 原则 4 歌词是主角 | 播放页是全 App 唯一允许「重」的地方：大幅封面、整屏歌词、封面取色背景光晕；其他页面安静 | `:26` |
| 原则 5 每页五态 | 每页必须给：首屏空、加载、有数据、无源失败、权限/网络异常 | `:27` |
| 黑名单 | 手绘/自绘控件、顶部品牌渐变条、彩色状态圆点、自绘 Toast、全套自定义字体、卡片套卡片/紫色渐变/eyebrow/`A · B · C` 中点堆砌 | `:29-36` |

> 冲突提示：原则 2「系统 TabView」与 §5.3/§6.1/§6.3 的「自绘 58pt `JZTabBar`」自相矛盾（`B` 内部）；原则 4 的「封面取色光晕」在旧版实际没有（`[A]` 是黑底 + 封面 46pt 模糊），v3 也没有。见 §2.16 #2/#11。

### 2.2 设计总纲 §2：品牌 → 系统映射（最重要的一张表）

| 品牌资产 | 设计总纲的 iOS 做法 | 依据 | 与 A/E 的关系 |
|---|---|---|---|
| 纸底 `#FAF8F3` | **一处** `Color.paper`（Asset Catalog，暗 `#0E0D0B`），只用于页面/弹层背景，替代 `systemGroupedBackground`；不做渐变 | `:44` | A 的 `Paper.colorset` 正是 `#FAF8F3/#0E0D0B`；**E 浅色底是 `#FAF7F2` 且卡片纯白** |
| 墨字 `#2E2A24` | 一律 `Color(.label)/.secondaryLabel/.tertiaryLabel`；不自造灰 | `:45-46` | A 用系统语义色；**E 自造 `primaryText #1F1F21`、`secondaryText #6B6B73`** |
| 朱砂 `#B03A2E` | **App 强调色** `AccentColor`，浅 `#B03A2E`（对纸 5.4:1）、暗 `#FF8A76`（8.2:1）；全局 tint 一处定义 | `:47` | A 的 `AccentColor.colorset`＝`#B03A2E/#FF8A76`（观察）；**E 浅色是 `#338C7A`**；E 暗色仍 `#FF8A76` |
| 霞鹜文楷 | **不进 UI 文本**；仅作图片资产用于启动页题字、关于页署名 | `:48` | A 实际**没有任何书法字体/题字资产**（Assets 只有 9 个 colorset/imageset）；`docs/ios/mockups/mockups.html:191` 仅 HTML 模拟 |
| 毛笔题字「发现音乐」 | 静态 PDF 矢量资产；`accessibilityLabel("发现音乐")` | `:49` | A 实际无题字资产；发现页是大标题「发现」+ 搜索胶囊（旧截图 `ios-discover.jpg`） |
| 朱砂印章 | App 图标主体 + 空态/关于页小图形（1 处） | `:50` | **A 的 App 图标是黑耳机**（`1a5f1e02`），不是印章；原型 Brand 用「音」印（`index.html:524,1629`） |
| 山水位图 | ❌ 不进；改封面取色柔和光晕 | `:51` | A 实际无山水位图；有黑底+模糊封面（不是「取色柔和光晕」） |
| 水墨开场动画 | ❌ 不搬 5.3s 山水；改「耳机标自己戴上」：落笔→戴耳罩→出声，**1.72s**、冷启动一次、点即跳过、减弱动效静态 0.65s；代码 `SplashView.swift`/`SplashTimeline.swift`，预览 `splash-icon-v1.html`，分镜 `splash-frames.png` | `:52` | **A v2.4.234 实际是静态**（`72d3e99a`）；设计总纲同文档另写 1.52s（`:15`）/1.46s（`:193`）；mockup 1.80s（`splash-icon-v1.html:48`）→ 共 4 个设计值 + 1 个实际值 1.26s |
| 自绘底栏 | 系统 `TabView`（5 格） | `:53` | A 实际自绘 `JZTabBar`（`:31,:97`）；同文档 §5.3/§6.1 也写自绘 → B 内部冲突 |

### 2.3 设计总纲 §3：颜色令牌与对比度

| 项 | 规定 | 依据 |
|---|---|---|
| 自定义只留三个 | `paper` `#FAF8F3/#0E0D0B`；`paperElevated` `#FFFDF8/#1B1916`；`vermilion/AccentColor` `#B03A2E/#FF8A76`（对比度 5.4:1 / 8.2:1） | `:61-66` |
| 落码要求 | 必须跑 Xcode Accessibility Inspector 对比度检查（两种外观 + Increase Contrast 各一次），数值达标才允许提交 | `:67` |
| 语义色 | 主文字 `.label`、次文字 `.secondaryLabel`、元数据 `.tertiaryLabel`+`.footnote`、分隔 `.separator`（0.5pt hairline）、分组底 `systemGroupedBackground` 或 `paper`（同页只用一种）、行底 `secondarySystemGroupedBackground` 或 `paperElevated`、危险 `.systemRed`、成功 `.systemGreen`（仅图标+文字同现）、警告 `.systemOrange`（必须配图标文字） | `:71-82` |
| 朱砂规则 | 朱砂**永不**表示错误；错误一律 `systemRed`+图标；两者的红必须靠形状区分（朱砂只在圆/胶囊/实心按钮里） | `:83` |
| 平台身份色 | 四家平台标签不能靠四种颜色；统一墨色胶囊+平台文字，强调时 12% 朱砂底；平台健康度用文字+符号，不用彩色圆点（有结果次文字 / 无结果 tertiary / 失败 orange+`exclamationmark.triangle.fill`） | `:87-99` |

> 与 A 对照：A 的 `AccentColor`/`Paper`/`PaperElevated`/`LaunchPaper` 色值与设计一致（观察 `Assets.xcassets/*/Contents.json`）；A 的「已收藏」心形用 `vermilion`（`Components.swift:174`、`MiniPlayerBar.swift:81`）；A 的平台胶囊是墨字+描边（`Components.swift:248` 附近）。E 的浅色 accent/paper 不一致（C-04）。

### 2.4 设计总纲 §4：字体与排版

- **只用系统字体**（SF Pro / 自动 PingFang SC）；角色→Dynamic Type 样式为唯一映射；**禁止 `Font.system(size:)` 硬编码字号**（`:105`）。
- 角色表（`:107-123`）：页面大标题 `.largeTitle` 34/41 bold；分区块标题 `.title3` 20/25 semibold；页内小标题 `.headline` 17/22 semibold；列表歌名 `.body` 17/22 regular（单行 tail 截断）；副行 `.subheadline` 15/20；元数据 `.footnote` 13/18 tertiary+等宽数字；按钮 `.body` 17/22 semibold；播放页歌名 `.title2` 22/28 bold（最多 2 行）；播放页歌手 `.title3` 20/25 regular；歌词当前行 `.title2` 22/28 bold（逐字）；歌词其他行 `.body` 17/22 tertiary，**不透明度 55%，不用 45%**；全屏歌词 `.title` 28/34 bold；识曲结果歌名 `.title` 28/34 bold；数字时间 `.footnote` 13/18 等宽；Tab 标签系统默认 10。
- 排版纪律（`:125-130`）：最小 11pt（仅装饰）；中文行高 +4%（歌词 `.lineSpacing(4)`）；可截断文本给 `lineLimit`+`truncationMode`；数字等宽；`.dynamicTypeSize(...accessibility3)` 上限测试时列表行变高/播放页封面缩小/Carousel 增高，不重叠不截断。
- 与 A 对照：A 的 `FontRole`（`Tokens.swift:136-148`）是语义字体：pageTitle `.largeTitle.bold`、sectionTitle `.title3.semibold`、songTitle `.body`、songSubtitle `.subheadline`、metadata `.footnote`、navInline `.headline`、playerTitle `.title.bold`、playerArtist `.title3.medium`、lyricCurrent `.title2.bold`、lyricOther `.body`、button `.body.semibold`；A 有 `check_ui_hygiene.py` 禁硬编码字号。**A 实际播放页歌名用 `.title.bold`（不是 design 的 `.title2`）**（`NowPlayingView` 用 `FontRole.playerTitle` 系列）；歌词非当前行 A 实际 **0.45**（`NowPlayingView.swift:1609`），与设计「55%、不用 45%」冲突。E 全部 `Font.system(size:)`（C-05/C-14）。

### 2.5 设计总纲 §5：形状、间距、材质

| 类别 | 规定 | 依据 |
|---|---|---|
| 圆角（连续圆角） | 列表封面缩略图 48pt → 8；卡片封面 12；歌单/资料库头图 16；播放页封面 **20（iPad 24）**；Sheet 系统默认；胶囊 `.capsule`；按钮系统默认 | `:138-146` |
| 间距（4pt 基数） | 页边距 16 / iPad 竖 20 / iPad 横 24；行内间隙 12；网格 8 横 / 16 纵；区块 28；行高 ≥44、歌曲行 60；底部安全 `.safeAreaInset` 让位 mini player（56）+Tab | `:150-157` |
| 材质 | Tab 栏：自绘 58pt 纸底 + 0.5pt `.08` 分割线；选中项朱砂 10% 胶囊（不透明、不用 blur）；Mini Player：`.regularMaterial` + 1pt separator 上边线、圆角 12、左右 8pt 内缩；播放页：封面取色 `LinearGradient` + `.ultraThinMaterial` 叠层（暗色 `.thickMaterial`）；Sheet：`.large` detent + `.presentationBackground(.regularMaterial)`；识曲麦克风舞台：无卡片直接画在 paper 上 | `:161-167` |
| 禁止 | 自定义 `UIVisualEffectView` 参数、叠多层自绘模糊 | `:169` |

> 与 A 对照：A 的圆角 `8/12/16/20/20`（`Tokens.swift:47-53`），播放页实际 22（`NowPlayingView.swift:439`）；行高 72 / 封面 52（`Tokens.swift:58-60`）；A **没有使用任何 Material API**（grep 仅 `blur`：`NowPlayingView.swift:311`、`DiscoverView.swift:889`、`MyPlaylistViews.swift:122`、`SplashView.swift:163`）；MiniPlayer 实际是 `paperElevated` 圆角 12 + 底部进度线（`MiniPlayerBar.swift:64-66`），不是 regularMaterial；Tab 栏与设计一致（58pt/纸底/.08/10% 胶囊）。E：圆角 12/16（`DesignTokens.swift:13-16`），播放页封面 `Radius.card=16`（`CoverPane.swift:36,41,81`，不是 20/22），无 Material。

### 2.6 设计总纲 §6.1：动效（16 场景 + Reduce Motion）

> 表共 16 行（`:179-194`）；架构 `:1272` 与原型 README `:93` 称「12 组」，与行数不符。下表「A 实际」列来自 `Tokens.swift:67-116` 与调用点。

| # | 场景 | 设计总纲规定 | A 实际（代码） | 依据 |
|---|---|---|---|---|
| 1 | Tab 切换 | 自绘 `JZTabBar`：选中胶囊 `matchedGeometryEffect` 在 5 槽滑动（**0.36s / damping 0.80**）；文字只淡入、图标换实心 + `symbolEffect(.bounce)`；Tab 内容 0.985→1 + 交叉淡变 0.26s（`Tokens.Motion.tabContent`）；不做左右滑入 | 胶囊 `matchedGeometryEffect` + bounce 有；`tabSwitch`＝**spring 0.33/0.88**；内容 `tabContent`＝spring 0.26/0.94；首次插入 `FirstVisitReveal` 0.22s（下载页 0.18）；**无 0.985→1** | `:179`；`JZTabBar.swift:36,89-113`；`Tokens.swift:92,94`；`RootTabView.swift:161-188,229,345` |
| 2 | 进播放页 | `matchedTransitionSource` + `.navigationTransition(.zoom)` 从 mini 封面放大（iOS 18+）；iOS 17 回退 `.sheet` 上滑 | 无 zoom/无 matchedTransitionSource；直接 `.fullScreenCover`（系统上滑） | `:180`；`RootTabView.swift:71-79` |
| 3 | 封面↔歌词 | `.spring(response: 0.42, dampingFraction: 0.86)` 交叉淡变 + 轻微缩放（`Tokens.Motion.panelSwap`） | 用 `panelSwap`＝**spring 0.34/0.90**；`coverToggle` 0.42/0.86 定义但**无调用** | `:181`；`Tokens.swift:69-71`；`NowPlayingView.swift:350,375,447,453,892,1177` |
| 4 | 歌词行推进 | `.spring(0.38, 0.92)` 位移 + 当前行字重/色过渡 | `lyricAdvance`＝**spring 0.28/1.0**；滚动 `.easeInOut(0.2)` 附近 | `:182`；`Tokens.swift:73` |
| 5 | 逐字染色 | `linear(0.14)` 单字推进 | 每字 140ms 混色 | `:183`；`NowPlayingView.swift:1633` |
| 6 | 收藏心跳 | `.bouncy(0.26)` scale 1→1.16→1；图标 `replace`+`bounce` | `favorite`＝bouncy 0.26；`symbolEffect(.bounce)`；加 `Haptics.favorite` | `:184`；`Tokens.swift:75`；`Components.swift:177,180`；`MiniPlayerBar.swift:74-75` |
| 7 | 按压反馈（全局） | 按下 scale 0.95/压暗 0.78；普通按钮最短可见 160ms；列表行**短按 0.12s 快铺满、长按 0.55s 慢铺满**（都到 100%），停 0.10s 再 0.40s 渐隐；点歌条动作**延后 0.22s**；关 `delaysContentTouches`；减动效改压暗/整块淡入 | `.press` 0.95/0.78、`.pressSubtle` 0.985/0.92；行 `TapFlashBand`：初宽 0.52 → 1（0.16s），alpha 0.18（0.10s），0.17s 淡出，清除 0.36s；点歌条动作**延后 0.30s**（`RowTap.afterHighlight`，`AppRouter.swift:126-133`，15 处）；`pageCoversRow=0.12`/`handoffToPage=0.42` 定义未用；**长按 0.55s 与 `.rowPress` 已在 12-07 下线**；`ScrollTouchPolicy` 关 `delaysContentTouches` | `:185`；`Components.swift:557-599,610-738,757-834`；`LayoutRules.swift:455-500`；`AppRouter.swift:119-134`；`ScrollTouchPolicy.swift:29`；`27f583d3` |
| 8 | 下载完成 | 行内进度区收起 + `.snappy` 图标切换，260ms | `stateChange` snappy 0.26 有（用于 Banner/批量栏/识曲徽标/助眠等，`DownloadsTabView.swift:623` 等）；**下单开始时给 `Haptics.success`（`DownloadFlow.swift:243`，不是设计写的 `.light`）**；**下载完成无触觉、无 error 触觉**；**未见下载行「进度区收起」专用动画**（推断） | `:186`；`Tokens.swift:77` |
| 9 | 列表增删 | 系统 List 默认动画 | A 列表用 LazyVStack 自绘（非常规 List）；无统一增删动画 | `:187` |
| 10 | 无源自动跳歌 | 顶部内联提示条滑入 200ms，2s 后淡出 | **未见对应的 200ms 顶部内联条实现**；A 的即时提示是 `ToastView`（收藏 `favoriteNotice`，`.easeOut 0.2`，`JZMusicHelperApp.swift:98-107`），播放心动降级提示是 `heartbeatNotice`（`AudioPlayer.swift:288,1792-1795`） | `:188` |
| 11 | 识曲·聆听 | 三圈声波从 136pt 底盘外扩（1.5s/圈、错峰 0.42s、1→1.55、0.32→0）；24 根径向电平条（RMS×5.5 低通，3→15pt）；12 秒倒计时环；30fps `TimelineView` | 常量一致（`RecognizeMotion.swift:23-54`）；`RecognizeStage.swift:124-205` | `:189` |
| 12 | 识曲·辨认 | 声波收；204pt 雷达弧 1.1s/圈（18% 弧长，`AngularGradient` 尾迹）+ `waveform` 变量色 | `scanCycle 1.1`、`scanSpan 0.18`、204pt、`symbolEffect(.variableColor.iterative.reversing)` | `:190`；`RecognizeMotion.swift:27,59-61`；`RecognizeStage.swift:243-244` |
| 13 | 识曲·结果 | 0.55s 成功脉冲（1→1.55、0.55→0）+ 图标 `replace` 变勾；结果卡 0.42s spring 从下 12pt 顶上来 | 脉冲 0.55/1.55 有；`resultIn` 0.42/0.86 有（`RecognizeView.swift:212`）；图标 replace 有 | `:191`；`RecognizeMotion.swift:66-67`；`Tokens.swift:102` |
| 14 | 识曲·失败 | 舞台横抖 3 下（±6pt / 0.36s）+ 图标斜杠；文案 6pt 上浮淡入，不整页渐变 | `shakeDuration 0.36`、`shakeAmplitude 6`、`keyframeAnimator` 多段、`contentTransition(.symbolEffect(.replace))` | `:192`；`RecognizeMotion.swift:69-70`；`RecognizeStage.swift:75-83,281-285` |
| 15 | 开屏（冷启动一次） | 耳机标从纸里浮出（0.24s：透明度 0→1、1.04→1、下移 4pt→0）→ 头梁扇形遮罩落笔 → 两耳罩浮入（spring 0.40/0.72、右晚 0.06s、透明度 0.19s）→ 两道朱砂声波（0.60/0.80 起）+ 1.045 轻顶；退场纸底淡出、首页 0.985→1；**1.46s**（图标 1.04–1.32、纸底 1.04–1.46） | **A 实际静态**：无入场动画；`still` 完整耳机停 0.72s → 退场 0.54s（耳机 40% 退场 / 洞 32% 起开）≈1.26s；固定浅色；无 Reduce Motion 分支 | `:193`；`SplashView.swift:40,54-110,127-141`；`SplashTimeline.swift:111-124`；`72d3e99a` |
| 16 | Reduce Motion | 关 zoom/封面缩放→纯 crossfade；歌词直接跳行；开屏无落笔/弹入/声波，完整图标停 0.35s 淡出 0.30s（0.65s）；Tab 胶囊不滑动只换底色；识曲不做声波/抖动/成功脉冲/bounce，只留倒计时环与 0.15s 淡变 | A 在 8 个文件 12 处用 `accessibilityReduceMotion`（Tab/播放页/识曲/榜单/歌单/定位/组件）；**开屏无 reduce 分支**；A 的 `SplashTimeline.reduceMotionTotal` 0.65 只被 SelfTest 断言，未接入 `SplashView` | `:194`；`JZTabBar.swift:22,91`；`RootTabView.swift:27,163`；`RecognizeStage.swift:23`；`SplashView.swift`（grep 无 reduceMotion） |

**结论**：设计总纲 §6.1 是「旧版实际实现的意图 + 若干未落码/已作废值」的混合体。**A 的 `Tokens` 是实际参数唯一源**；B 的 0.36/0.80、0.42/0.86、0.38/0.92、0.12/0.55/0.22、zoom 转场、1.46s 等均与 A 不符（§2.16 #7-#11）。

### 2.7 设计总纲 §6.2：触觉（克制：只在「改变了什么」时给）

| 事件 | 规定 | A 实际 | 依据 |
|---|---|---|---|
| 播放/暂停 | `.light` | `playbackToggle`→light（`Haptics.swift:22-24`；`NowPlayingView.swift:1108`） | `:200` |
| 上一首/下一首 | `.light` | `trackChange`→light（`:27-29`；`NowPlayingView.swift:1025,1035`） | `:201` |
| 进度条拖动经过整 10% | `selection`（最多每 10% 一次） | `scrubTick`→selection（`:32-34`）；实际调用点？`Haptics.scrubTick` 在旧 Views 中未见调用（grep 只 Haptics.swift）→**定义未用或调用在非 Views**（推断未用） | `:202` |
| 收藏/取消 | `.light`（不叠加通知型） | `favorite`→light；11 处调用 | `:203` |
| 下载开始 | `.light` | **`success`**（`DownloadFlow.swift:243`，在下单成功、`stage = .started` 后；不是 `.light`）；无完成的 success | `:204` |
| 下载完成/全部源失败 | `.success` / `.error` | **下载完成无触觉；下载失败无 error 触觉**（`Haptics.error` 只在 `RecognizeStage.swift:285`） | `:205` |
| 识曲出结果 | `.success` | `RecognizeStage.swift:279` | `:206` |
| 识曲没听出来/失败 | `.warning` / `.error` | `:282,:285` | `:207` |
| 切 Tab | `selection`（只在真换 Tab 时一下） | `tabChanged`→selection；14 处（含 TabBar、分段、睡眠、侧栏） | `:208` |
| 普通点击/点歌/行/卡片 | **不给触觉**（老板要「高亮」不要「震动」） | 行/卡片确实无触觉；走 TapFlash/`.press` | `:209` |
| 麦克风开始聆听 | `.medium` | `listeningStart`→medium（`:61-63`；`RecognizeStage.swift:275`） | `:210` |
| 拖拽排序（队列） | `.light` + 系统 drag | 旧版队列无拖拽（无 `onLongPress`/拖拽排序） | `:211` |
| 禁止 | 滚动、翻页、每次打勾、Toast 出现时给触觉 | 未见违反；`Haptics` 无滚动/翻页调用 | `:212` |

> A 实际共有 **11 种事件方法、51 处事件调用（另 `prepare` 3 处，共 54 处）**（`Haptics.swift:11-90`；分布：tabChanged 14 / favorite 11 / success 10 / trackChange 7 / prepare 3 / warning 3 / refresh 2 / error 1 / listeningStart 1 / lyricSeek 1 / playbackToggle 1）；A 额外有 `lyricSeek`（点歌词 seek）、`refresh`（下拉刷新）不在设计表；**A 的下载开始是 `success`（设计写 `.light`）、下载完成无触觉（设计写 `.success`/`.error`）**；`scrubTick` 有定义但未见调用。**E 触觉 0 处**（C-12）。

### 2.8 设计总纲 §6.3：识曲三拍 + 底栏/iPad 段

- 识曲拆三拍：**听**（三圈声波 1.5s/圈、错峰 0.42s + 24 根径向条 + 12s 倒计时环）→ **认**（204pt 雷达弧 1.1s/圈 + `waveform` 变量色）→ **果**（0.55s 成功脉冲 + 变勾 + 结果卡从下顶上来；失败抖 3 下 + 斜杠；文案只 6pt 上浮淡入）。数值口径在 `RecognizeMotion.swift`（CI 14 条断言）；预演 `motion-rework.html`（6 拍 + 底栏 3 态），生成脚本 `tools/ios/gen_motion_mockup.py`。依据 `:216-228`。
- 「自绘底栏是本次唯一偏离系统控件的地方；**iPad 也走同一条底部栏（与 iPhone 一致，不做侧栏）**；底栏字号上限 `xxLarge`，VoiceOver 读完整标签（『我的收藏』而不是『收藏』）」(`:230-232`)。
- 冲突：`:230-232` 的 iPad 底栏与 D-19/FR-IPAD/NFR-UI-006 的侧栏两栏冲突；底栏 58pt/胶囊/完整标签与 A 一致（`JZTabBar.swift:39,80-84,139`），与 E 不一致（E 无胶囊、无 `isSelected` trait、标签统一「收藏」）。

### 2.9 设计总纲 §7：图标与 App 图标

| 项 | 规定 | 依据 | 与 A/E 对照 |
|---|---|---|---|
| SF Symbols 唯一来源 | 禁止自绘图标；Tab 映射：发现 `house.fill`/`house`；搜索 `magnifyingglass`；识曲 `waveform`；下载 `arrow.down.circle.fill`/`arrow.down.circle`；资料库 `square.stack.fill`/`square.stack`；播放 `play.fill`/`pause.fill`；上下首 `backward.fill`/`forward.fill`；循环四态 `repeat`/`repeat.1`/`shuffle`/`sparkles`；收藏 `heart`/`heart.fill`；下载 `arrow.down.circle`；更多 `ellipsis`；音源 `antenna.radiowaves.left.and.right`；歌词 `quote.bubble`/`text.justify.leading`；识曲页 `mic.fill`/`stop.fill`；时长 `timer`；其他版本 `square.stack.3d.up`；最近识过 `clock.arrow.circlepath`；设置 `gearshape`；清理 `trash`；重试 `arrow.clockwise`；成功 `checkmark.circle.fill`；失败 `exclamationmark.triangle.fill`；无源/断网 `wifi.exclamationmark`/`bolt.horizontal.circle`；文件 `folder`/`doc.text`；AirPlay `airplayaudio`；睡眠 `moon.zzz` | `:240-267` | A 的 5 Tab 图标：`house/house.fill`、`heart/heart.fill`、`waveform`、`arrow.down.circle(.fill)`、`gearshape(.fill)`（`AppRouter.swift:32-51`）；**A 正确（与 D-11 的 5 目的地一致，只是设计表仍写旧的搜索/资料库）**。E：发现用 **`sparkles`**（`AppTab.swift:22`）≠ A/设计/原型（house），其它四个图标同 A 但**无 filled 态切换**（`AppTab.swift:20-28` 仅单图标） |
| App 图标主体 | 一枚朱砂印章（连续圆角方形，边距 96pt），印面是单字「音」负形（纸色镂空）；不做文字排版、不做圆角遮罩 | `:273` | **A 实际=黑耳机纸底**（`ios/JZMusicHelper/Assets.xcassets/AppIcon.appiconset/AppIcon.png`，1024 不透明；`1a5f1e02` 换成「安卓/桌面同款耳机图标」）；**E=空**（只有 Contents.json） |
| 三变体 | Light：纸 `#F7F3EA` + 朱砂印 `#B03A2E`；Dark：墨 `#14120F` + 朱砂提亮 `#FF8A76` 印；Tinted：单色黑印面 | `:274-276` | A 只有单张 Light（无 Dark/Tinted 槽位）；E 无 |
| 禁止 | 渐变球体、玻璃拟态、图标内小字、Apple 设备轮廓 | `:277` | A 耳机图是扁平黑标，符合「克制」 |
| 出口 | `AppIcon-1024.png`（无 alpha）+ `AppIcon.appiconset` 三变体 | `:278` | A `AppIcon.png` 无 alpha（commit 说明）；E 无 |

### 2.10 设计总纲 §8：无障碍（作为验收项）

| 项 | 要求 | 依据 |
|---|---|---|
| 触摸目标 | 所有可点 ≥44×44pt；行内小按钮 `.contentShape` + `.frame(minWidth:44,minHeight:44)` | `:286` |
| VoiceOver 标签 | 每个控件名词式 label；状态用 value；后果用 hint | `:287` |
| 组合 | 歌曲行 `.accessibilityElement(children: .combine)`，朗读「歌名，歌手，酷我，3:45」 | `:288` |
| 进度条 | `.accessibilityValue("1:23 / 3:45")` + `.accessibilityAdjustableAction` | `:289` |
| 歌词 | 整屏歌词一个可滚动元素；当前行 `.accessibilityValue("第 3 行，共 42 行")`；逐字对 VO 无意义不朗读 | `:290` |
| 颜色 | 平台/原唱/收藏/下载状态全部同时有文字或图标，不靠色 | `:291` |
| Dynamic Type | 最大档 AX5 不截断/不重叠；播放页 AX 档自动「信息优先」布局（封面缩到 40% 高度） | `:292` |
| 粗体文本 | 系统加粗后不溢出 | `:293` |
| 对比度 | 正文 4.5:1、大字号 3:1、控件边界 3:1（两外观各测） | `:294` |
| Reduce Motion | 见 §6.1 | `:295` |
| 触觉 | 仅装饰性；关闭触觉后功能不变 | `:296` |
| 语音控制 | 所有按钮有可见标签，不用纯图标无标签 | `:297` |

> 与 A 对照：A 有 `IOS-POLISH.md:8-22` 的 VoiceOver 清单并落码；`SongRow` `.accessibilityElement(children:.combine)` + 标签（`Components.swift:194-196`）；进度条 value+adjustable（`NowPlayingView.swift:954-962`）；`minimumTapTarget()` 44（`Tokens.swift:152-158`）；语义字体支持 Dynamic Type；`JZTabBar` `xxLarge` 上限 + `isSelected` trait（`JZTabBar.swift:39,84`）；A 相对 E 在无障碍上更完整。E 缺口见 §3.3。

### 2.11 设计总纲 §10：落码前的检查清单（设计验收）

`IOS-UI-DESIGN.md:334-340`：① 每页 5 态稿；② 每页 375/393/430/1024 四种宽度布局说明；③ 每页浅+深各过一遍；④ 每页 VoiceOver 朗读顺序；⑤ 每个朱砂实心元素能回答「为什么是它」；⑥ 无硬编码字号/颜色（除 §3.1 三令牌）；⑦ 无自绘控件（除歌词逐字渲染与封面光晕）。

> 这 7 条**从未进入需求验收门或 FR-TRACE**；v3 的 G12 只覆盖 ⑥ 的「位置」（且白名单放行整个 `DesignTokens.swift`，见 §4.2），其余 6 条无任何判据。见 §4。

### 2.12 旧 IA（`IOS-IA-SCREENS.md`）里仍有效的 UI/UX 约定

| 主题 | 内容 | 依据 | 状态 |
|---|---|---|---|
| Tab 变更 | 11-16 起 5 Tab＝**发现 / 我的收藏 / 识曲 / 下载 / 设置**；搜索入口在发现页；设置单独占一格 | `:3-9` | 与 A 的 `AppRouter.Tab` 一致；其 §1 正文仍是旧「发现/搜索/识曲/下载/资料库」（`:31-56`）→ 正文过期 |
| Mini Player | 高 56、圆角 12、左右 8 内缩；有当前曲时在 Tab 栏之上；点任意处开播放页；右侧播放/暂停；**长按→菜单（收藏/下载/音源）**；`regularMaterial` | `:59` | `regularMaterial`/长按菜单在 A 实际都没有（A 的 mini 是 4 按钮，见 §2.15） |
| 播放页形态 | `.sheet(.large)`，可下滑关闭 | `:60,:317` | 过期：A 是 `.fullScreenCover`（`RootTabView.swift:71`），需求 §4.1 `:314` 明确「全屏覆盖，不是 sheet」 |
| 播放页手势 | **封面单击=切歌词，不是双击**（「iOS 无双击惯例，双击让 VoiceOver 用户永远学不会」）；歌词单击行=seek、长按=复制全文；底部有「返回封面」明确按钮 | `:354-355` | A 实际是**双击**（`NowPlayingView.swift:446-456` 有「双击封面看歌词」提示）；C 单击；E 单击；D 未锁 → C-09 |
| 播放页控件 | 循环点按四态 + `.light` + 文字状态；下载 ↓ 开音质 sheet；音源行开详情；AirPlay 有路由时出现 | `:358-361` | A 实际用四快捷按钮（收藏/下载/歌词/音源）+ 模式/队列在传输行；无 AirPlay 行；C 更接近 A 的 4+ 按钮 |
| 歌词态 | 当前行 `.title2` bold 朱砂、逐字；非当前 `.body` 次色 55%；无歌词三态；**播放页歌词区不提供字号调节（与 Android 一致）** | `:363-378` | 字号不可调与 FR-LYR-011（三档）/A 实际（三档 `NowPlayingView.swift:1613-1619`）冲突 → C-14 |
| 列表交互 | 歌曲行「左滑=收藏；长按=下一首/下载」；搜索结果长按菜单；收藏页左滑取消 | `:214,:256,:262-275,:542` | A 实际无 `contextMenu`/`onLongPress`、无列表左滑（仅下载/导入 3 处 `swipeActions`；`27f583d3` 下线长按）；需求 §4.1 `:315` 明确不新增、附录 A.2 `:1186` 不补 → C-17 |
| iPad | 「iPhone 的 5 Tab 保留（iPad 顶部浮动 Tab 栏）；**不做 `NavigationSplitView`**，侧栏反而多一层」；发现 3 列；播放页左右 46/54；键盘 ⌘F/空格/←→/⌘L/⌘↓ | `:617-625` | 已被 D-19 覆盖（需求 `:981`）；旧版实际是底栏+700 单列（`IOS-POLISH.md:39-45`、`ReadableWidth.swift:10-26`）→ C-03 |
| 无 Toast | 不用自绘 Toast；收藏这类即时反馈用轻触觉+按钮状态；错误用内联状态行；打断用 alert | `:62` | A 实际仍有 `ToastView`（收藏提示 `JZMusicHelperApp.swift:98-107`）；E 用 `linkNotice` 顶部条、失败内联；需求未统一 → 见 §7 X 组 |

### 2.13 迁移对照、打磨文档、mockups

- **`IOS-FEATURE-PARITY.md`**：Android 6 格→iOS 5 格 TabView（发现/搜索/识曲/下载/资料库）(`:13`)，下一行又说「自绘 5 格底栏 JZTabBar，胶囊 0.36s、内容 0.26s」(`:14`)——与设计总纲同样的两代混写；MiniPlayer `.regularMaterial` 高 56 圆角 12 (`:15`)；播放页 sheet+zoom (`:16`)；无 Toast (`:18`)；发现页品牌行「印章 + 题字图片」(`:24`)；搜索独立 Tab (`:25`)。**只作 Android 功能落点参考，不作 iOS 现状或视觉验收**。
- **`IOS-POLISH.md`**：VoiceOver 清单（歌曲行/榜单/迷你条/识曲/歌词/播放页/状态行/进度条，`:10-19`）；Dynamic Type（行高改 `minHeight`、文本一律语义字体、`system(size:)` 只许图标、歌词字号三档映射 `DynamicTypeSize`，`:28-35`）；**iPad 单列 700 居中、不做侧栏、仍用顶部 Tab**（`:39-45`）；`check_ui_hygiene.py` 规则 R1/R2（`:21-22,:35`）；真机未验（`:67`）。
- **mockups**：`docs/ios/mockups/` **没有 README**（只有 `mockups.html`、`motion-rework.html`、`splash-icon-v1.html` 等源文件与 PNG；说明写在 `IOS-IA-SCREENS.md:14-27` 与各 HTML 标题/注记里）。`00–05` 是 393×852 静态稿（`IOS-IA-SCREENS.md:14-27`），封面为占位色块；`03-player.png` 为**浅色纸面**+朱砂圆播放键（与 A 实际深色不同）；`mockups.html:37-41` 用「音」印章 +「发现音乐」；`motion-rework.html:125,133`（胶囊 0.36/0.80、内容 0.26/0.94、按下 0.14/0.30、结果卡 0.42/0.86、声波 1.5/0.42）；`splash-frames.png` 六帧到 1.72s（落笔/戴上/耳罩落位/出声/退场/交棒），`splash-icon-v1.html:48` 写 1.80s；`press-timing.png` 画「短按 0.12s / 长按 0.55s / 动作 0.22s」（长按已下线）。→ **mockups 同样不是当前旧版实际，只能当设计意图**。

### 2.14 原型 v1（C）的书面约束与已知边界

| 项 | 内容 | 依据 |
|---|---|---|
| 状态 | **草案 v1 · 待老板评审**（12-12）；依据需求 v1.0、设计总纲、`Tokens.swift`、`mockups/` 视觉语言 | `README.md:3-9` |
| 覆盖 | 21 个 iPhone 画面 + 4 个 iPad 画面 + 6 个弹层；4 个页面带加载/空/失败/离线状态（发现、搜索结果、下载、我的歌单） | `README.md:11,24`；`index.html` 屏幕清单 539–1809 |
| 视觉 | 沿用**纸墨朱砂**（老板拍板：重写不换皮）；浅/深可切 | `README.md:12` |
| 令牌 | 纸 `#FAF8F3`/纸浮 `#FFFDF8`/朱砂 `#B03A2E`（暗 `#0E0D0B`/`#1B1916`/`#FF8A76`）；错误 `#C0392B`（永不用朱砂）；警告橙/成功绿；分隔 0.5px；字号 34/20/17/15/13/13；圆角 8/12/16/20/弹层 20；间距 4 基数 16/12/8–16/28；歌曲行 60/MiniPlayer 56/底栏 58（+安全区）/可点 ≥44 | `README.md:85-92`；`index.html:13-24` |
| 动效 | **只做示意**（底栏/弹层/骨架有过渡）；实现阶段按 `IOS-UI-DESIGN §6.1` 的「12 组」参数；**没做开屏分镜、逐字染色逐帧、识曲声波参数** | `README.md:93,102,123` |
| iPad | 侧栏 + 两栏 + 常驻播放器（P1/P2/P3/P4）；README 称这是 **D-19 新拍板，覆盖**旧 `IOS-UI-DESIGN` 的「iPad 也走底部栏」 | `README.md:61-68,99`；`index.html:1624-1625` |
| 封面↔歌词 | 原型用**单击封面**（评审方便）；现状真机双击；FR 没锁死，实现阶段二选一并写进需求（建议单击） | `README.md:100` |
| 列表左滑/长按/拖拽 | 现状本来没有（旧 IA 写了未落码），需求没要求新增，**原型不画**；唯一左滑在下载页与导入歌单删除 | `README.md:101` |
| 已知未覆盖 | 逐帧动效/开屏分镜/识曲声波/歌词逐字节奏；无障碍与深色逐页核对；列表左滑/长按/吸顶/定位动画；真实空态插图/错误文案逐条打磨；**全部 190 条 FR 的逐条覆盖（只覆盖 M 级主路径 + 关键状态）** | `README.md:123-127` |
| 评审问题 | 6 件：发现 10 模块顺序；播放页封面/歌词入口/音源/队列位置；下载 5 个管理动作一排是否多；设置 11 组；iPad 侧栏+两栏+常驻；关于页 4 句 | `README.md:110-117` |
| 冲突原则 | 原型与需求冲突 → 以需求 v1.0 为准；改行为先改需求 | `README.md:148` |
| 自定规则 | 开屏 1.9s 自动进发现（点任意处跳过）；`splash` 无动效；底栏 5 tab＝discover/favorites/recognize/downloads/settings；**底栏全文字常显、选中只换朱砂色（无胶囊、无角标）**；MiniPlayer 只有「封面/歌名/歌手/播放」+进度（无收藏/上下首）；iPad 侧栏 5 入口、助眠放发现页顶部月亮（侧栏底部注「侧栏只放入口；助眠在发现页顶部月亮图标」） | `index.html:539,547,156-163,1906-1914,2097,1629-1645` |

**评审状态核查**：`git log -- docs/design/2026-12-12-原型` 只有 `36902ffc`（M0，加入原型文件）一条；没有评审/修改提交；`SESSION-LESSONS.md:1397-1418` 只记录「原型做出来了」，未记录老板评审结论；架构 `:4` 却称「已评审的可点击原型」、`:12`「UI 视觉细节（原型已定）」。→ **「待评审」是唯一有据状态**（C-16）。

### 2.15 旧版实际 App（A）关键事实表（代码 + 截图）

> 截图注意：`docs/images/screens/ios-player.jpg` 与当前代码吻合（黑底沉浸、白圆播放键、提示「双击封面看歌词」、心形朱砂）；`ios-discover.jpg` 仍见「猜你喜欢」、`ios-settings.jpg` 只到部分设置组 → 这两张早于 v2.4.234，**不作最终基准**。

| 面 | 旧版实际 | 依据 |
|---|---|---|
| 5 Tab | 发现 / 收藏 / 识曲 / 下载 / 设置；`accessibilityTitle` 收藏读「我的收藏」 | `AppRouter.swift:17-61` |
| 底栏 | 自绘 `JZTabBar`：58pt 高；纸底+0.5pt `.08` 顶线；选中朱砂 10% 胶囊 `matchedGeometryEffect`；**选中才显示文字**；图标换实心 + `symbolEffect(.bounce)` + `Haptics.tabChanged`；下载角标；`xxLarge` 上限；`isSelected` trait | `JZTabBar.swift:16-144` |
| Tab 保活 | `visited: Set<Tab>` + ZStack 保留已访问页，只切 opacity/hitTesting/accessibilityHidden/zIndex → 滚动位置保留 | `RootTabView.swift:37,261-289` |
| Tab 动效 | 已访问切换 `withAnimation(Tokens.Motion.tabContent)`（0.26/0.94）；首次 `FirstVisitReveal` 0.22s（`asyncAfter 0.10` 后插入） | `RootTabView.swift:161-188,227-245,314,345` |
| 全局按压 | `RootTabView` 上 `.buttonStyle(.press)` 全局；`.press` 0.95/0.78，`.pressSubtle` 0.985/0.92；全仓 63 处 `.press` + 12 处 `.pressSubtle` | `RootTabView.swift:69`；`Components.swift:557-576` |
| 行亮带 | `TapFlashBand`（初宽 0.52 → 1，0.16s；alpha 0.18，0.10s；0.17s 淡出；`RowTapFlash` 0.36s 清除）；17 处 `tapFlashRow` 调用；点歌动作经 `RowTap.afterHighlight` **延后 0.30s**（15 处）；`RowPressButtonStyle` 定义未用（长按下线后的残留） | `Components.swift:757-834`；`LayoutRules.swift:455-500`；`AppRouter.swift:119-134` |
| 触觉 | 11 种 / 51 处事件（+3 prepare）；行/卡片无触觉；播放/切歌/收藏/歌词 seek/刷新/识曲/切 Tab 有；下载**开始**给 success、完成无 | `Haptics.swift:11-90`；调用点见 §2.7 |
| 颜色 | Accent `#B03A2E` / 暗 `#FF8A76`；Paper `#FAF8F3` / `#0E0D0B`；PaperElevated `#FFFDF8` / `#1B1916`；**LaunchPaper 固定 `#FAF8F3`、LaunchInk `#000000`** | `Assets.xcassets/{AccentColor,Paper,PaperElevated,LaunchPaper,LaunchInk}.colorset/Contents.json` |
| 启动/开屏 | LaunchScreen.storyboard（`LaunchPaper` + 150pt `LaunchMarkSolid` 居中）→ `SplashView` 静态同图；0.72s 后 0.54s 退场（≈1.26s）；开屏期间强制 `.light`（`preferredColorScheme`）；无 Reduce Motion 分支；`SplashTimeline.total=1.64` / `reduceMotionTotal=0.65` 只被 SelfTest 用 | `LaunchScreen.storyboard:12-45`；`Info.plist:27-36`；`SplashView.swift:40,54-110,127-141`；`SplashTimeline.swift:53-124`；`JZMusicHelperApp.swift:76-95,136-139` |
| App 图标 | `AppIcon.png` 1024，**黑耳机 + 纸底**（无 alpha）；仅单张、无 Dark/Tinted | `AppIcon.appiconset/Contents.json:4`；`AppIcon.png`（观察）；`1a5f1e02` |
| 字体 | 语义 `FontRole`（11 角色）；无自定义/书法字体；`check_ui_hygiene.py` 禁硬编码字号；`Dynamic Type` 支持 | `Tokens.swift:136-148`；`IOS-POLISH.md:26-35` |
| 播放页 | `fullScreenCover` 全屏；**深色沉浸**：`Color.black` + 封面 `blur(46)` opacity 0.85 + 黑渐变（top 0.30 / mid 0.10 / bottom 0.82）；白字；封面圆角 22、描边白 0.12、阴影黑 0.45/26/y12；封面边长 `min(w-56, (h-380)*0.72, 380)`；白圆 64pt 播放键（黑图标）；模式/上一首/播放/下一首/队列一行；快捷按钮 收藏/下载/歌词/音源；进度白条 4pt+12pt 圆点；时间「已播/剩余 -」 | `NowPlayingView.swift:303-319,436-458,889-906,936-990,1016-1123`；`LayoutRules.swift:61-66` |
| 播放页手势 | **双击封面→歌词**（提示「双击封面看歌词」）；双击背景/歌词/歌词头→回封面；另有「歌词/封面」快捷按钮与 ⋯ 菜单；单击歌词行=seek | `NowPlayingView.swift:208-210,446-456,889-895,1157,1165-1167,1380` |
| 歌词 | 当前行 `title2 bold`（22）白、逐字每字 140ms；非当前 `body` 白 **0.45**；行距 3；字号三档（system=`title2`、large=`title`、extraLarge=`largeTitle`）；偏移三键；「回到当前」 | `NowPlayingView.swift:1551-1638`；`Tokens.swift:145-146` |
| 收藏 | 心形朱砂 + `symbolEffect(.bounce)` + `withAnimation(favorite 0.26)` + `Haptics.favorite`（各处） | `Components.swift:170-183`；`MiniPlayerBar.swift:72-87`；`NowPlayingView.swift:869-871` |
| MiniPlayer | 高 ≥56；`paperElevated` 圆角 12；底部进度线；收藏 + **上一首** + 播放/暂停 + 下一首（4 键）；整条点开播放页+`.press` | `MiniPlayerBar.swift:45-115` |
| 列表/菜单 | 无 `contextMenu`、无 `onLongPress`、无列表左滑；仅下载/导入 `swipeActions` 3 处；行主点=整列起播 | grep `ios/JZMusicHelper`；`DownloadsTabView.swift:503,527,1792`；`27f583d3` |
| 发现页 | 大标题「发现」+ 搜索胶囊（四家一起找）+ ☰ 侧栏；模块按 D-09（无猜你喜欢，`需求:971`）；下拉刷新；Banner 自动轮播 | `DiscoverView.swift`；`需求:971`；旧截图仅作样式参考 |
| iPad | 底栏 + 内容 `.readableWidth()`（regular 时 `maxWidth 700` 居中，10 个文件 13 处）；无侧栏/无分屏布局/无键盘快捷键；Info.plist 仅竖屏 | `ReadableWidth.swift:10-26`；`IOS-POLISH.md:39-45`；`ios/JZMusicHelper/Info.plist:37-40` |
| 设置/关于 | 11 组 `Form`+原生控件；外观三档跟随系统；深色下朱砂 accent；`SettingsView` 355 行 | `需求:623,970`；旧截图仅参考 |

### 2.16 [B] 设计总纲 vs [A] 旧版实际：28 条偏差（不整本照抄的理由）

| # | [B] 书面 | [A] 实际（v2.4.234/412） | 证据 | 原因/时点 |
|---|---|---|---|---|
| 1 | 5 Tab＝发现/搜索/识曲/下载/资料库 | 发现/收藏/识曲/下载/设置 | `IOS-UI-DESIGN:53,242-246` vs `AppRouter.swift:17-18`；`IOS-IA:3-9` 自认过期 | 11-16 改版后 B 未同步（D-11 已裁） |
| 2 | 「骨架 100% 系统 TabView」 | 自绘 `JZTabBar`（58pt/胶囊） | `:11,:53` vs `JZTabBar.swift`；B 自身 `:163,:179` 也写自绘 | B 内部混写两代 |
| 3 | App 图标=朱砂印章「音」 | 黑耳机纸底 | `:273-278` vs `AppIcon.png`/`1a5f1e02` | 图标 11-16 16:32 换耳机，总纲 13:19 写印章 |
| 4 | 毛笔题字/朱砂印章为品牌资产 | 无任何题字/印章资产（只有 9 个 colorset/imageset） | `:49-50` vs `Assets.xcassets/`；`mockups.html:191` 只是 HTML | 设计稿未落码 |
| 5 | 开屏三拍 1.52/1.72/1.46s | 静态耳机标，0.72+0.54≈1.26s | `:15,:52,:193` vs `SplashView.swift:40,82`；`72d3e99a` | 12-10 改静态，B 未同步 |
| 6 | 开屏 Reduce Motion 0.65s | 无 reduce 分支（0.65 常量仅 SelfTest） | `:194` vs `SplashView.swift`（grep 无 reduceMotion） | 同上 |
| 7 | 长按 0.55s 慢铺满 + 动作延后 0.22s + 22% 高亮 | 长按下线；短按亮带初宽 0.52/0.16s/alpha 0.18/0.10s/淡出 0.17s/清除 0.36s；点歌动作**延后 0.30s**（不是 0.22s） | `:185,:209`；`press-timing.png` vs `PressTiming:455-500`、`AppRouter.swift:126-133`；`27f583d3` | 12-07 下线长按，B 未同步；参数另漂移 |
| 8 | Tab 胶囊 0.36/0.80 | `tabSwitch` 0.33/0.88 | `:179` vs `Tokens.swift:92` | 参数漂移 |
| 9 | 封面↔歌词 `0.42/0.86` | 用 `panelSwap` 0.34/0.90 | `:181` vs `Tokens.swift:71`；`NowPlayingView.swift:447` | 参数漂移 |
| 10 | 歌词行推进 `0.38/0.92` | `lyricAdvance` 0.28/1.0 | `:182` vs `Tokens.swift:73` | 参数漂移 |
| 11 | 进播放页 zoom（iOS18）/ sheet 回退 | 直接 `fullScreenCover`（无 zoom） | `:180` vs `RootTabView.swift:71` | 未落码；需求 `:314` 写全屏覆盖 |
| 12 | 播放页背景=封面取色 gradient+material | 黑底+封面 blur 46 + 黑渐变（无 material） | `:165` vs `NowPlayingView.swift:303-319` | 实际走「深色沉浸」；3 种方向见 C-08 |
| 13 | MiniPlayer `regularMaterial`+separator | `paperElevated` 圆角 12 + 底部进度线 | `:164` vs `MiniPlayerBar.swift:64-66` | 未用 material |
| 14 | 歌词非当前 55% | 白 0.45 | `:119` vs `NowPlayingView.swift:1609` | 对比度要求未落实到 A；E 0.6 见 C-14 |
| 15 | 播放页封面圆角 20（iPad 24） | 22 | `:143` vs `NowPlayingView.swift:439` | 参数漂移；E 16 |
| 16 | 列表封面 48、行高 60 | 封面 52、行高 72 | `:140,:156` vs `Tokens.swift:58-59` | 参数漂移；C 行 60；E 44 |
| 17 | iPad 也走底部栏 | 底栏 + 700 单列 | `:231` vs `ReadableWidth.swift`；`IOS-POLISH:41` | 与 D-19 冲突（C-03） |
| 18 | 旧 IA：iPad 不做 `NavigationSplitView` | 无侧栏 | `IOS-IA:621` vs `ReadableWidth.swift` | D-19 后出，旧 IA 过时 |
| 19 | 旧 IA：封面单击切歌词 | 双击 | `IOS-IA:354` vs `NowPlayingView.swift:446-456` | C-09 |
| 20 | 旧 IA：长按菜单/左滑 | 无 `contextMenu`/`onLongPress`，仅 3 处 `swipeActions` | `IOS-IA:214,262-275,515` vs grep；`27f583d3` | C-17 |
| 21 | 旧 IA：播放页 `.sheet` | `fullScreenCover` | `IOS-IA:60,317` vs `RootTabView.swift:71` | 需求 `:314` 已纠正 |
| 22 | 旧 IA：播放页歌词区不可调字号 | 三档字号 | `IOS-IA:378` vs `NowPlayingView.swift:1613-1619`；需求 FR-LYR-011 | B 未同步；D 已将三档写进需求 |
| 23 | 总纲状态「设计稿（未落码）」 | 大量（Tab/按压/触觉/识曲/开屏退场/启动图）已落码 | `:3` vs `Tokens.swift`/`JZTabBar.swift`/`Haptics.swift` | 状态行也过期 |
| 24 | 只用系统材质 | 无 Material API（只有 4 处 `blur`） | `:159-169` vs grep | 未落码 |
| 25 | 旧 IA/FEATURE-PARITY：Live Activity 已完成 | 已删除（`import ActivityKit` 0 处） | `IOS-IA:627-637` vs 需求 `:316`、D-17 `:979` | 过期 |
| 26 | 旧设计/旧截图：猜你喜欢/资料库/旧设置 5 组 | 猜你喜欢已下线；设置 11 组 | `需求:971`；`docs/images/screens/ios-discover.jpg`、`ios-settings.jpg` | 旧截图过期，不作基准 |
| 27 | 下载触觉：设计写「开始 `.light`、完成 `.success`、全失败 `.error`」 | **开始给 `success`**（`DownloadFlow.swift:243`，下单成功后）；**完成无触觉、失败无 error**（`Haptics.error` 只在识曲） | `IOS-UI-DESIGN:204-205` vs `DownloadFlow.swift:243`、`Haptics.swift`、`RecognizeStage.swift:285` | A 与 B 不一致；A 缺完成/失败触觉 → Q9 |
| 28 | 搜索形态：设计原则 2 写搜索用 `.searchable`、总纲 §2 写系统 TabView；IA 旧稿写独立搜索 Tab | A：发现页搜索胶囊 → push 搜索页；**自绘搜索栏**（TextField+清除+搜索+四档胶囊）+ 联想浮层；仅下载页本页搜索用 `.searchable`；v3 同（`SearchHeader.swift:15-45`，全仓 `.searchable` 0 处） | `IOS-UI-DESIGN:24,53`、`IOS-IA:42,225-285` vs `SearchTabView.swift`、`SearchHeader.swift`、`需求:293-294,454-455` | B 的 `.searchable`/搜索 Tab 未落码；D-11 把搜索放发现页；为焦点/联想框下展开（FR-SRCH-006/015、G07）自绘是合理例外 → Q14；不按 `.searchable` 重做 |

**读法结论**：B 只能当「设计意图与参数候选」；凡 B 与 A/D 冲突，按 brief 口径「以旧版实际代码为准并标注冲突」；iPad/5 Tab 等已被 D 明确覆盖的，以 D 为准。

---

## 3 需求 v1.0（D）的 UI/UX 约束与 v3（E）现状核对

### 3.1 先看「需求到底写了多少 UI」：关键词全文扫描

> 观察：对 `docs/requirements/2026-12-12-iOS重写-需求文档.md` 与 `FR-TRACE.md` 做全文匹配（含表格与注记）。

| 关键词 | 需求全文 | FR-TRACE | 解读 |
|---|---:|---:|---|
| 触觉 / 按压 / Haptics | **0 / 0 / 0** | **0 / 0 / 1**（仅 `:506` 说「v3 无 Haptics、不继承」） | 触觉与按压反馈**没有需求条款**，只有旧设计总纲 |
| App 图标 / 视觉 / 配色 / 排版 / 圆角 / 间距 / 转场 / Toast | **0 / 0 / 0 / 0 / 0 / 0 / 0 / 0** | 0（视觉 1、Haptics 1 均见 `:506`） | 视觉规格整体不在需求里；由旧设计总纲/原型承担，但两者一旧一未评审 |
| 图标 | 1（仅 FR-APP-002 判据「点 5 个图标」） | 1 | 没有「App 图标」条款 |
| 动效 / 动画 | 6 / 8 | **0 / 1**（`:257` 只提「逐字动画」开关） | 动效只有零散提及（FR-APP-001/009、FR-LYR-003、NFR-UI-004） |
| 开屏 / 启动图 | 9 / 3 | **0 / 0** | 开屏只有 FR-APP-001（M 级），且无追溯行 |
| 纸墨 / 朱砂 / 外观 | 5 / 5 / 8 | 1 / 2 / 6 | 主题身份有 D-12/NFR-UI-005，但无值级判据 |
| 字体 | 6 | 0 | 主要是 NFR-UI-002 / FR-LYR-011 / FR-SET-003 |
| 布局 | 8 | 0 | 多为「侧栏+两栏」「iPad 布局」 |
| 空态 / 骨架 | 5 / 4 | 5 / 3 | 有零散 FR（HOME-002/005、LYR-007 等），无「每页五态」总则 |
| 无障碍 / Reduce Motion / VoiceOver / Dynamic Type | 5 / 5 / 2 / 2 | 0 / 1 / 1 / 0 | 全部只在 NFR-UI，**没有一条进 FR-TRACE** |
| 手感 | 1（`:64`「观感/手感必须写明谁、什么设备、怎么判，不接受『看着没问题』」） | 0 | 原则在，但 UI 的「谁/设备/怎么判」没有落地 |

**结论**：需求把 UI 当成「NFR-UI 六条 + 零散 FR + 旧设计总纲引用」，**没有把视觉还原、图标、开屏、动效、按压、触觉、无障碍变成可验收条款**。这就是它们今天无片负责、无门可拦的直接原因。

### 3.2 UI 直接相关的 FR：逐条现状（v3 = M8-S1r2 时点）

状态：✅ 已实现（有判据/真机）· ◐ 部分 · ✗ 未实现 · ⚠ 被违反 · ？无证据。证据优先引 FR-TRACE 行号与代码行；仅读代码、未跑 UI 的写「代码观察」。

| FR | 需求（D 行号） | v3 现状 | 证据 / 说明 |
|---|---|---|---|
| **FR-APP-001** 开屏 | 冷启动播一次品牌动画、可点跳过、回前台不重播、减动效静态短淡出（`:413`） | ✗ **未实现** | 无 Splash 代码/无覆盖层（`JZMusicApp.swift:13-72` 直接进 `RootShellView`）；`Info.plist:38-39` 空 `UILaunchScreen`；**FR-TRACE 无行**（悬空） |
| **FR-APP-002** 5 Tab | 发现/收藏/识曲/下载/设置（`:414`） | ✅（另有视觉差异） | `AppTab.swift:3-28`；UI `JZMusicHelperUITests.swift:4-16` 五 Tab 可达；**FR-TRACE 无行**；图标发现=sparkles（≠ A/设计/原型 house）、无选中胶囊、无角标 |
| **FR-APP-003** Tab 保活 | 切走再回，滚动/输入/列表不丢（`:415`） | ⚠ **未实现（推断）** | `RootShellView.swift:152-231` 按 `selectedTab` `switch` 只渲染当前页，无 `visited`/ZStack 保活；`work/m8-ipad-recon.md:43` 同推断「iPhone 上跨 Tab 滚动位置保活没有」；**FR-TRACE 无行** |
| **FR-APP-004** 全局 MiniPlayer | 5 Tab 都有；开播放页不改 Tab 状态（`:416`） | ◐ | `RootShellView.swift:77-80` 每条 Tab 都挂；`fullScreenCover`（`:94-100`）保 Tab 路由；无独立判据（仅 `:535` 相邻面）；注：识曲页离开会停采集，符合 |
| **FR-APP-005** MiniPlayer 内容 | 封面/歌名/歌手/进度 + 收藏、**上一首**、播放暂停、下一首；解析中进度（`:417`） | ⚠ **部分违反** | `MiniPlayerBar.swift:25-51,104-138` 只有 收藏/播放暂停/下一首 + 顶部进度线；**无上一首**（A 有 `MiniPlayerBar.swift:51-57`）；**FR-TRACE 无行** |
| **FR-APP-006** 不被 MiniPlayer 遮挡 | 长列表滚到最后一项可点（`:418`） | ？推断满足 | `RootShellView.swift:73-81` 是 VStack：内容 → MiniPlayer → TabBar，不是叠加；无专门用例；FR-TRACE 无行 |
| **FR-APP-007** 下载角标 | 下载 Tab 显示进行中数；无任务无角标（`:419`） | ✗ **未实现** | `JZTabBar.swift:15-46` 无 badge 参数；`AppTab.swift` 无角标；A 有（`JZTabBar.swift:107-125`）；FR-TRACE 无行 |
| **FR-APP-008** 记忆恢复 | 重开恢复暂停态（`:420`） | ✅ | FR-TRACE `:524`（r2 真机段；`FR-APP-008`） |
| **FR-APP-009** Tab 首次建页/动效 | 首次建页不预热；首进淡入、第二次没有；动效符合令牌（`:421`） | ⚠/？**未实现** | 无 Tab 淡入、无保活（`RootShellView:152+`）；启动即起 library/download/heartbeat 任务（`JZMusicApp.swift:45-49`），是否算「预跑网络」待核；FR-TRACE 无行；且「第二次没有」与设计 §6.1 每次交叉淡变、A 实际已访问切换 `tabContent` 冲突（见 §3.5） |
| **FR-APP-010** 无占位入口 | 每个可见控件有实现或明确禁用态（`:422`） | ◐ **口径待确认** | 侧栏已收干净（`SidebarOverlay.swift:98-139` 仅助眠）；但设置「歌单」有可见行 `导入歌单 / 歌单导入功能上线后可用`（`SettingsSectionStorage.swift:87-88`；截图 `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png`）。FR-TRACE `:484` 的判据**只查了侧栏**，没遍历全界面；要求 `:422` 写的是「全界面遍历」 |
| **FR-APP-011** 版本/诊断 | 设置可见版本、诊断 200 条可复制（`:423`） | ✅ | FR-TRACE `:254,:536`；`AboutScreen` / `PlaybackDiagnosticsScreen` |
| **FR-APP-012** 深链 | 3 个 Intent/Widget/通知落点正确（`:424`） | ✅（真机未全验） | FR-TRACE `:523`；真机 D-W/D-I/D-N 未验（`:559`） |
| FR-HOME-001 | 10 模块顺序 D-09（`:430`） | ✅ | FR-TRACE `:337`；`DiscoverPolicies` |
| FR-HOME-002 | 每模块三态（骨架/失败行+重试），失败不清空（`:431`） | ✅ | FR-TRACE `:338`；`DiscoverSkeletons`/`DiscoverFailureRow` |
| FR-HOME-005 | 缓存首帧无骨架闪烁（`:434`） | ✅ | FR-TRACE `:341`；`testCachedFirstFrameHasContentNoSkeleton` |
| FR-HOME-006/007 | 官方名次 / 点行整列（`:435-436`） | ✅ | FR-TRACE `:342-343` |
| FR-HOME-010/011/013/014 | 广场/歌手/最近/显隐规则（`:439-443`） | ✅ | FR-TRACE `:346-350` |
| FR-SRCH-003 | 平台状态行 + 可点开看各平台耗时与错误（`:451`） | ◐ | `SearchScreen.swift:153` 仅 `SearchStatusLine(text:)`（纯文本）；无点开详情；FR-TRACE `:31` 标「有判据（真机外观未走查）」 |
| FR-SRCH-004/006/007/009/011/015 | 四档/联想框下/未提交不空态/点行整列/分页/焦点（`:452-463`） | ✅ | FR-TRACE `:32,34,35,37,39,43` |
| **FR-SRCH-012** | 无源置灰+「暂无音源」+ 可展开「已隐藏 N 首」（`:460`，S） | ✗ **未开始** | FR-TRACE `:40`（未开始）、`:316`（留 M9）；v3 Search 无相关代码 |
| **FR-SRCH-013** | 搜索页定位当前播放（`:461`，C） | ✗ **未开始** | FR-TRACE `:316`（留 M9）；收藏页有定位（`FavoritesScreen.swift:78-80,209-227`） |
| FR-PLAY-001/002/017 | 基础控制/四模式/播放页可达（`:486-487,502`） | ✅ | FR-TRACE `:71,72,131,438` |
| **FR-LYR-003** | 逐字/行级/Reduce Motion 不染色动画（`:510`） | ◐ | 逐字按位置染色（`LyricsPane.swift:154-166`）；无逐字补间动画；Reduce Motion 只影响滚动（`:179-185,205-211`）；FR-TRACE `:121` 有判据 |
| **FR-LYR-004** | 当前行强调/其余降透明度/点行 seek/回到当前/对比度 4.5（`:511`） | ◐ **视觉参数不合 B** | 功能已验真机（FR-TRACE `:122`）；当前行 accent 16–24 号（B 要 `.title2` 22）；其余行 opacity **0.6**（B 要 55% 且不用 45%；A 实际 0.45）；浅色 accent 文字对比不足（见 §3.3） |
| FR-LYR-005/007 | 偏移/三态（`:512,514`） | ✅ | FR-TRACE `:123,125` |
| **FR-LYR-011** | 字号三档（跟随系统/大/特大）+ 不覆盖系统动态字体（`:518`） | ◐ **与 NFR-UI-002 冲突** | 三档生效、与设置同步（FR-TRACE `:129,:248`）；但 `LyricType` 是固定 `16/20/24`（`DesignTokens.swift:35-40`），`跟随系统`=固定 16，**不随系统 Dynamic Type** |
| FR-REC-001/006/009 | 单按钮/结果卡同源/错误文案（`:524,529,532`） | ✅（触觉缺） | FR-TRACE `:381,386,389`；识曲三拍已移植（`RecognizeStage.swift`）；无 `listeningStart`/`success`/`warning`/`error` 触觉（A 有） |
| FR-FAV-001/002/004/007 | 收藏一致/收藏页/最近/展示一致（`:540-546`） | ✅（视觉冲突） | FR-TRACE `:160-166`；但浅色下心形=青绿（`FavoriteButton.swift:21`）≠ A/B/C/D 朱砂 |
| **FR-FAV-003** | 疑似重复复核三操作 UI（`:542`，S） | ✗ **未开始** | FR-TRACE `:162` 未开始、`:276` 登记 M9 |
| FR-DL-002/008/009/012/014 | 三档确认/下载页主体/行操作/进度只下载中/未解决清单（`:554-566`） | ✅ | FR-TRACE `:186,192,193,196,198` |
| FR-SET-001/003~011/012/014 | 11 组/缓存/数据/心动/播放/存储/关于/9 项下线/无备份（`:623-636`） | ✅ | FR-TRACE `:246-259,:536`；**歌单组占位行**见 FR-APP-010 |
| **FR-SET-002** | 外观三档立即生效、重启保留（`:624`） | ✅ 功能 / ⚠ **主题身份** | FR-TRACE `:247` 功能通过；但**浅色主题不是纸墨朱砂**（C-04），`FR-TRACE:247` 写「明/暗纸墨朱砂令牌」不实 |
| FR-SLEEP-001~008 | 侧栏入口/环境音/混音/定时/互斥等（`:610-617`） | ✅（触觉/视觉不继承） | FR-TRACE `:475-480`；`FR-TRACE:506` 明确「旧版 `SleepView` Haptics/视觉：v3 无 Haptics、不继承；色彩用 `Palette`」 |
| FR-HB-001/005 | 心动第 4 模式+理由 / 不感兴趣（`:597,601`） | ✅ | FR-TRACE `:427,431`；`HeartbeatStrip` |
| FR-MULTI-005/006/007 | 不做引导 / 关于页四项 / 错误文案（`:673-675`） | ✅ | FR-TRACE `:536`；`AboutScreen`；`v3-M8-error-copy-audit.md` |
| **FR-IPAD-001~009** | 侧栏+两栏、常驻播放器、横屏、分屏、键盘、功能不缩水、竖屏（`:681-689`） | ✗ **全部未开始** | FR-TRACE `:560`；M8 片 2 下一轮（`v3-M8-plan.md:13-14,217-219`）；`RootShellView` 仍 iPhone 壳（`:200`）；`Info.plist:44-50` 已放开 iPad 四向，但布局仍是手机底栏（推断横屏会拉伸） |

> 说明：上表只列 UI/UX 直接相关或会改变可见体验的 FR；纯逻辑 FR 见 FR-TRACE。**未列入但影响观感的**：FR-SRCH-001/002/005/008/010/014、FR-SRC-010/011、FR-PLAY-003~016、FR-LYR-001/002/006/008/009/010、FR-REC-002~005/007/008/010/011、FR-FAV-005/006/008、FR-DL-001/003~007/010/011/013/015、FR-LIB-001~008、FR-IMP-001~006、FR-DATA、FR-SYS、FR-HB-002~004/006~008 等——多数已有功能判据，但**它们呈现出来的空/加载/失败/弹层样式没有统一视觉验收**。

### 3.3 NFR-UI-001~006 逐条核对（D `:790-795`）

| NFR | 要求 | v3 现状 | 证据（含计算） |
|---|---|---|---|
| **NFR-UI-001** VoiceOver | 所有控件有名称/状态/提示；歌曲行合并朗读（歌名，歌手，平台，时长）；5 主页面 0 未标记 | ◐ **部分 / 无走查证据** | JZMusicUI 源码中 375 个 `accessibilityIdentifier`、83 个 `accessibilityLabel`，但 `accessibilityElement(children:.combine)` 仅 **1** 处；`SongRow` 行 Button 的 label 只有「标题 歌手」（`SongRow.swift:67,128-130`，无平台/时长；心形是兄弟按钮）；`JZTabBar` **无 `accessibilityLabel("我的收藏")`、无 `isSelected` trait**（`JZTabBar.swift:40,37`；A 有：`JZTabBar.swift:82-84`）；**播放页封面用 `onTapGesture` + `accessibilityElement(children:.ignore)` + label「封面」（`CoverPane.swift:43-46`），不是 Button、无 `.isButton` trait/`accessibilityAction`** → VO 下封面可能无法激活（**推断**；反向有「封面」按钮）；歌词「封面/字号/归零」等文本按钮靠可见文字被读出，但无 44pt 命中区（见下条）；无 VoiceOver 5 页走查记录 |
| **NFR-UI-002** Dynamic Type | 只用语义字体；AX 档不截断不重叠；播放页 AX 信息优先；**硬编码字号=0（静态闸）** | ⚠ **被违反** | `DesignTokens.swift:18-40` 17 个 `Font.system(size:)` 固定字号（Typography 14 + LyricType 3）；全仓 **`relativeTo`=0、`dynamicTypeSize`=0**；`LyricsPane` 三档固定 16/20/24 不随系统；无 AX5 截图/用例。旧版 A 用语义 `FontRole`（`Tokens.swift:136-148`）并禁硬编码。G12 只扫「位置」：`g12_design_tokens.py:6,40,43-44` 白名单整个 `DesignTokens.swift` |
| **NFR-UI-003** 44pt / 颜色不单独承载 / 对比度 4.5 | 逐控件测量；两外观+增强对比度 | ⚠ **被违反（多处）** | ① 命中区：`LyricsPane.swift:311` `hitSide=40`，偏移按钮 `:260` 40×40（<44）；② 颜色单独承载：Tab 选中仅换前景色（`JZTabBar.swift:37`），无胶囊/字重/`isSelected`（A 有胶囊+trait）；③ 对比度（**计算**，WCAG 公式）：浅色 `accent` 对 `background` **3.79:1**、对 `surface` **4.05:1**，均低于 4.5；accent 被用作正文级文字（Tab 选中 12pt、歌词「封面」`LyricsPane.swift:42`、「回到当前」`:192`）；而 `AppearanceThemeTests.swift:46-48` 只要求 accent ≥ **3.0**（`AppearancePolicies.swift:45`），未达设计 `:47/:65` 的 5.4:1 目标；无 Increase Contrast 测试。旧版朱砂对纸 **5.68:1**（计算；设计写 5.4:1） |
| **NFR-UI-004** Reduce Motion | 关缩放/位移类动画，改淡变或直接跳；开减弱动效走 5 个主流程 | ◐ **部分** | 4 个文件用了 `accessibilityReduceMotion`：`DiscoverBannerSection.swift:20,127,134`、`RecognizeStage.swift:42`、`SidebarOverlay.swift:15,29,33`、`LyricsPane.swift:11,179,205`；Tab/播放页/收藏等本来就没动画（无降级可谈）；开屏不存在；无「减弱动效 5 主流程」走查；无判据 |
| **NFR-UI-005** 只做一套纸墨朱砂（明/暗） | 不做多主题皮肤；无第二套色板 | ⚠ **浅色被违反；暗色符合** | `AppearancePolicies.swift:48-56`：浅色 accent `#338C7A`、accentFill `#297869`、surface `#FFFFFF`、primary `#1F1F21`、secondary `#6B6B73`、bg `#FAF7F2`；仅暗色是 `#FF8A76`/`#1B1916`/`#0E0D0B` 纸墨朱砂（`:59-67`）。`AppearanceThemeTests.swift:29-38` 把浅色青绿锁为「matches existing tokens」，`:40-49` 只验对比度下限 → 测的是「有对比」，不是「是朱砂」。截图 `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png` 可见绿开关/绿 Tab。`FR-TRACE:247` 写「明/暗纸墨朱砂令牌」与代码不符 |
| **NFR-UI-006** iPad | 侧栏+两栏、横屏、分屏/台前调度、键盘；不出现大号单列拉伸 | ✗ **未开始** | FR-TRACE `:560`；M8 片 2；`RootShellView` 无 `NavigationSplitView`/`horizontalSizeClass`/`isPad`（grep 0）；`v3-M8-plan.md:200`；`work/m8-ipad-recon.md:12-21` |

**关联 NFR**：NFR-REL-001（失败 ≤3s 可见反馈）在功能层由 `FailureCopy`/失败行覆盖；但各页失败样式不统一、无视觉走查。NFR-PERF-001（冷启动 ≤2s、首帧无骨架）**无证据**（G-10 性能门未跑）。NFR-ARCH-001（颜色/字体单源）形式上满足（Palette/AppearanceTheme、Typography），但**单源的值本身错了**（青绿/固定字号），且无门校验值。NFR-ARCH-005（视图不做业务判定）无 UI 影响，略。

### 3.4 需求没写、但 UI 对齐必须有人管的要素

| 缺口 | 现状书面依据 | 后果 |
|---|---|---|
| App 图标（1024 + 三变体） | 仅 `IOS-UI-DESIGN §7.2`（且与旧实际冲突）；需求 0 处 | v3 无图 → 空图标；没人负责 |
| LaunchScreen（启动图）与首帧颜色 | 需求只在附录 A.1 #2/#4 提「启动图颜色两个源」「开屏白/黑耳机」为历史复发（`:1138,:1140`），无 FR；旧 `Info.plist:27-36` 有 0.47s 教训 | v3 回到空 `UILaunchScreen`，可能重演纯黑/白闪 |
| 开屏动画/时长/分镜/Reduce Motion | 仅 FR-APP-001（M）与 D-10（**推给原型**）；原型未做 | 无时长、无分镜、无判据、无追溯行 |
| 按压反馈（全局 + 行亮带 + 时延） | 仅设计总纲 `:185,:209` 与旧 `Components/PressTiming`；需求 0 处 | v3 125 处 `.plain`，点击无视觉反馈；老板说「点击特效没有」 |
| 触觉 | 仅设计总纲 `:198-212` 与旧 `Haptics`；需求 0 处 | v3 0 处；`FR-TRACE:506` 已认「v3 无 Haptics、不继承」 |
| 全局动效令牌/转场（Tab、播放页、封面↔歌词、收藏、下载、提示、开屏） | 仅设计总纲 §6.1、旧 `Tokens.Motion`；需求只零散提 | v3 无 `Theme.Motion`；识曲之外几乎无动画 |
| 品牌资产（印章/毛笔题字/书法体） | 仅设计总纲 §2/§7；A 实际没有；原型用「音」印 | 没人定义「JZ 品牌」到底是耳机标还是印章 |
| 每页五态（空/加载/有数据/失败/权限） | 设计总纲原则 5 + §10；原型只有 4 页有状态层（README `:24`）；需求分散 | v3 只有发现/歌词/识曲/搜索等部分页有完整状态；设置/关于/下载空态等无统一验收 |
| VoiceOver 5 页走查 / AX5 截图 / 增强对比度 / Increase Contrast | NFR-UI-001~004 是 S 级；FR-TRACE 0 行 | 无人执行，G-1~G-12 不查 |
| 视觉回归/截图基线（明暗 × 5 主页面） | 无任何文档 | 「对齐完」无法客观判 PASS；只能靠老板肉眼 |

### 3.5 需求内部待澄清 / 自相矛盾（不涉及旧版，仅 D 自身）

| # | 冲突 | 依据 | 建议 |
|---|---|---|---|
| D-a | FR-APP-009 判据「首次进 Tab 有淡入、**第二次没有**」 vs 设计 §6.1「Tab 内容 0.985→1 + 交叉淡变 0.26s」 vs A 实际「首次 FirstVisitReveal 0.22 + 已访问切换 `tabContent` 交叉淡变」 | `需求:421`；`IOS-UI-DESIGN:179`；`RootTabView.swift:161-188` | 澄清为「首进淡入 + 之后每次轻交叉淡变」或「仅首进」；v3 两种都没有 |
| D-b | FR-APP-001 写「品牌**动画**」、现状写「有 SplashView」，但没说 A v2.4.234 已改**静态**；D-10 又说时长由原型定 | `需求:413,972,1121`；`SplashView.swift` | 先拍板「静态 vs 三拍动画」（Q3），再把时长写回需求（D-10 已授权原型，原型未做） |
| D-c | FR-APP-005 要求 MiniPlayer 有「上一首」，v3 没做、也没追溯 | `需求:417`；`MiniPlayerBar.swift:40-46` | 要么补上一首，要么改需求（不建议：旧版有，属对齐项） |
| D-d | FR-LYR-004 说「其余行降透明度（不用过低对比度）」，未给数值；B 55%、A 45%、C 55%、E 60% | `需求:511`；`IOS-UI-DESIGN:119`；`NowPlayingView.swift:1609`；`index.html:221` | 拍板一个值（建议 55%+保证 4.5:1）；在暗色/亮色分别核 |
| D-e | FR-LYR-011 三档字号 vs 旧 IA「播放页歌词区不提供字号调节」 | `需求:518`；`IOS-IA-SCREENS:378` | 以 D 为准；旧 IA 过期（A 已实现三档） |
| D-f | NFR-UI-002「只用语义字体、硬编码字号=0」 vs G12 白名单整个 `DesignTokens.swift`、`Typography` 全是 `Font.system(size:)` | `需求:791`；`DesignTokens.swift:18-40`；`g12_design_tokens.py:6,40` | 闸要升级：令牌内部必须用语义 `Font`/`relativeTo`，并加 AX5 用例；否则「闸绿 = 需求未达」 |
| D-g | FR-IPAD-007 要求「助眠网格、下载列表重排为多列」，原型 P1–P4 未画助眠/下载多列 | `需求:687`；`README.md:61-68` | M8-2 设计时补；列入 G-11 清单 |
| D-h | iPad「点行」语义：D-22/FR-PLAY-003 点行=整列起播 vs 原型 iPad「点歌曲行右侧显示详情」 | `需求:488,984`；`index.html:1625`；`work/m8-ipad-recon.md:21` | M8-2 拍板（recon 推荐「点行=直接播整列」守 FR-PLAY-003，右栏显示当前详情） |
| D-i | FR-APP-010「界面不得有占位/未实现入口」 vs 设置页「歌单导入功能上线后可用」 | `需求:422`；`SettingsSectionStorage.swift:88`；截图 `m5set-11-appearance-light.png` | 明确该行是否算「明确禁用态」；若不算，需求/UI 二选一改 |
| D-j | NFR-UI-003「对比度 4.5」 vs v3 测试只卡 accent 3.0；design 的 5.4:1 目标未进需求 | `需求:792`；`AppearancePolicies.swift:44-46`；`IOS-UI-DESIGN:47,65` | 拍板浅色后把「accent 作为文字 ≥4.5、作为控件 ≥3.0」写进测试 |

### 3.6 未追溯 FR 与 v3 缺失行为（汇总，便于 lead 排期）

- **完全无 FR-TRACE 行**：FR-APP-001（开屏）、FR-APP-002（5 Tab，有 UI 测试但未登记）、FR-APP-003（保活）、FR-APP-005（MiniPlayer 按钮）、FR-APP-006（不遮挡）、FR-APP-007（角标）、FR-APP-009（首进/动效）；**NFR-UI-001~006 全部**；FR-IPAD-001~009（仅缺口条）。
- **有行但未开始**：FR-SRCH-012 / FR-SRCH-013（`:40,:316`，留 M9）；FR-FAV-003（`:162,:276`，登记 M9）。
- **v3 明确缺失或不合规（前面已证）**：开屏/启动图、App 图标、浅色朱砂、动态字体、Tab 胶囊/角标/保活、MiniPlayer 上一首、触觉、按压反馈、行亮带、播放页转场/封面↔歌词动效、收藏心跳、歌词三档跟随系统、无源置灰/隐藏、搜索定位、重复复核、iPad 全套。
- **诚实记录**：FR-TRACE `:506` 已写「v3 无 Haptics、不继承」——说明项目知道没继承，但没有老板拍板「不继承」；本轮应把「是否恢复触觉/动效」交老板定（§8）。

---

## 4 追溯、验收门与排期缺口：为什么「没人负责、也没门拦」

### 4.1 FR-TRACE 里 UI 相关的行与悬空项

**已有 UI 相关行（示例，状态为最新行）**：

| FR | 行号 | 状态 | 备注 |
|---|---|---|---|
| FR-APP-010 | `:484` | 本机+CI 通过 | 只查侧栏 `sidebar.sleep.entry`，未遍历设置占位行 |
| FR-APP-012 | `:523` | 有判据；真机未验 | 深链/Intent 落点 |
| FR-APP-008 | `:524` | 已验（r2 待真机人工段） | 记忆恢复 |
| FR-APP-004/010/011 相邻面 | `:535` | 本机+CI | 播放条/五 Tab 不回归（107 条 UI） |
| FR-SRCH-003 | `:31` | 有判据（真机外观未走查） | 状态行 |
| FR-SRCH-004/006/007/015 | `:32,34,35,43` | 有判据 | 四档/联想/空态/焦点 |
| FR-PLAY-017 | `:131,:438` | 有判据 / 已验真机 | 播放页九面板可达 |
| FR-LYR-003/004/005/007/010/011 | `:121-129` | 有判据 / 已验真机 | 逐字/点行/偏移/三态/对齐/字号 |
| FR-DL-002/008/009/012/014 | `:186-198` | 已验（模拟器/真机） | 下载 UI/交互 |
| FR-SET-001/002/003/010/012/014 | `:246-259` | 真机通过 | 设置页 11 组 / 外观 / 缓存 / 9 项下线 |
| FR-FAV-001/002/004/007 | `:160-166` | 已验真机 | 收藏/最近/展示一致 |
| FR-SLEEP-001~008 | `:475-480` | 本机+CI+真机 | 助眠；`:506` 记触觉/视觉不继承 |
| FR-REC-001~011 | `:381-393` | 有判据 | 识曲 |
| FR-HB-001~008 | `:427-439` | 已验真机 | 心动 |

**悬空项（无行）**：

| 项 | 需求优先级 | 说明 |
|---|---|---|
| FR-APP-001 开屏 | M | 最严重：M 级、无行、v3 无实现 |
| FR-APP-002 5 Tab | M | 有 UI 测试 `JZMusicHelperUITests.swift:4-16`，但没登记；`TRACE-EXEMPT.txt:11` 还写「FR-APP-002 的 UI 判据在 M8」——M8-S1 未做，M8-2 只 iPad |
| FR-APP-003 Tab 保活 | M | 无行；v3 未实现 |
| FR-APP-005 MiniPlayer | M | 无行；v3 缺上一首 |
| FR-APP-006 不遮挡 | M | 无行；推断满足 |
| FR-APP-007 角标 | S | 无行；v3 未实现 |
| FR-APP-009 首进/动效 | M | 无行；v3 未实现 |
| NFR-UI-001~006 | S/S/S/S/M/M | **0 行**；无任何一条登记 |
| FR-IPAD-001~009 | M/S | 仅 `:560` 缺口条「未开始」；无逐条行 |
| FR-SRCH-012 / 013 | S / C | 有行（`:40,:316`）但未开始 |
| FR-FAV-003 | S | 有行（`:162,:276`）未开始 |

> 结论：**「追溯表绿」不等于「UI 做了」**——大量 UI 行为既没登记，也没测试；反过来，已登记的 UI 行也只验「有没有这个控件/点了有没有反应」，不验「长什么样/对不对味」。

### 4.2 V1 的 12 道验收门缺什么（`需求 §10.1 :1040-1051`）

| 现有门 | 内容 | 与 UI 的关系 | 缺什么 |
|---|---|---|---|
| G-1 判据门 | §5 所有 M 级 FR 判据 100% + S ≥90% | 只覆盖已登记 FR | FR-APP-001/003/005/009 等**无判据可跑**；NFR-UI 不是 §5 FR |
| G-2 静态闸门 | 单一真值源/唯一入口/阈值/视图不做判定/启动禁延时等 | 仅 G12（字号/颜色位置） | **不查值**（青绿/固定字号都能绿）；不查 Dynamic Type；不查对比度；不查动效/触觉/图标 |
| G-3 断言门 | 核心逻辑断言 | 无视觉 | — |
| G-4 UI 门 | 模拟器 UI 用例 0 failed/0 skipped | 功能可达性（点得到） | 不验观感、不验动效、不验按压/触觉；**无截图基线/视觉回归** |
| G-5 真机门 | S/I/Q 矩阵 0 SKIP | 功能矩阵 | 无「视觉/交互手感」真机项；无开屏/图标/动效录屏 |
| G-6 出包门 | 工作区/commit/二进制/版本/插件 | **不查 AppIcon 资源清单** | 空 AppIcon 也能出包（v3 现状）；无「启动图资源」检查 |
| G-7 裁判门 | 独立裁判核 manifest/截图 | 只看已有证据 | 没拍 `明/暗 5 主页面 + 开屏 + 图标 + 动效录屏` 的证据要求 |
| G-8/G-9 迁移/回滚 | 数据 | 无关 | — |
| G-10 性能门 | 冷启动/首播/滚动/内存 | 冷启动 ≤2s 与首帧 | 未跑；不验首帧颜色/闪屏 |
| G-11 iPad 门 | 横竖屏、侧栏两栏、常驻、分屏、键盘、助眠多列 | 唯一视觉相关门 | 未开始；且只管 iPad 不管 iPhone |
| G-12 多人门 | 两设备/升级/诊断/关于 | 关于页文案 | 不验视觉 |

**缺的 UI 门（建议新增，供老板拍板）**：
1. **设计令牌门**：明/暗两套 7 令牌值 = 纸墨朱砂（或老板拍板的新值）；accent 作为文字 ≥4.5、作为控件 ≥3.0；令牌单源；两外观 + Increase Contrast 实测。
2. **图标/开屏门**：`AppIcon.appiconset` 有 1024 无 alpha PNG（+老板要的 Dark/Tinted）；`LaunchScreen` 资源与首帧同图同底色；开屏冷启动一次/可跳过/Reduce Motion/不白屏；真机录屏逐帧无纯黑段（旧 0.47s 教训）。
3. **动效/反馈门**：Tab 胶囊、全局按压/行亮带、收藏心跳、播放页转场/封面↔歌词、开屏、识曲结果脉冲；Reduce Motion 降级；触觉清单（按老板拍板）。
4. **无障碍门**：VoiceOver 5 主页面走查 + 关键控件 label/selected trait；AX5 截图不截断/不重叠；44pt 扫描；对比度扫描。
5. **视觉走查门**：明/暗 × 发现/搜索/播放页(封面+歌词)/收藏/下载/设置 + iPad 关键页截图；与旧版/原型并排；「每页五态」抽查。
6. **出包资源门**：把 AppIcon/LaunchScreen/Assets 清单纳入 G-6，空图标直接红。

> 依据：需求 `:64`（观感/手感必须写清谁/设备/怎么判）与 `:983-984`（每页五态、四宽度、明暗、VO、朱砂解释、无硬编码、无自绘）本就要视觉验收，只是**没进 §10 的门**。

### 4.3 排期与责任：没有任何一片负责 UI 对齐

| 来源 | 说了什么 | 依据 |
|---|---|---|
| 架构 §12 落地顺序 | M0 骨架 / M1 数据 / M2 身份+搜索 / M3 取流+播放 / M4 歌词+播放页 / M5 收藏+下载+导入 / M6 发现 / M7 识曲+心动+助眠 / M8 iPad+系统面+多人 / **M9 迁移实跑+真机矩阵+V1 验收** | `iOS重写-架构设计.md:1527-1538` |
| 架构 模块表 | 模块 1「外壳与导航（含 iPad）」职责含**开屏**；模块 2「设计系统（JZUI）」职责含**纸墨朱砂令牌、语义字体、组件、动效、无障碍、按压反馈** | `:312-313,:376-403` |
| 架构 R13 | 「**UI 细节（动效/手感）不属架构** → 后续返工 → 原型已定布局；动效参数引用 `IOS-UI-DESIGN §6.1`；实现阶段逐屏走查」 | `:1570` |
| M8 计划 | M8 片 1 系统面+多人（本轮）；**片 2 iPad 下一轮**；明确「本轮不改 iPad 壳与布局」 | `v3-M8-plan.md:3-6,13-14,20,200` |
| M8 片 2 入口 | `PadShell` + 侧栏两栏 + 常驻播放器 + 横竖屏/分屏/键盘/助眠与下载多列；8–11 人日量级；4 个待拍板 | `v3-M8-plan.md:217-219`；`work/m8-ipad-recon.md:21` |
| M9 | 真机旧数据迁移、八类核对、回滚演练、S/I/Q 矩阵、性能门、裁判；**不含 UI 视觉/动效/图标/开屏** | 架构 `:1538`；需求 `:1047-1050` |
| 结论 | 模块职责里写了「开屏」「设计系统/动效/无障碍/按压反馈」，但 §12 没有任何一片承接；R13 把动效/手感推出架构、交给「实现阶段逐屏走查」，而每片计划都没有「逐屏走查」的判据/负责人/证据要求 → **M0–M8 只落了功能，UI 设计系统被整段跳过** | 由上述交叉核对得出（观察） |

**当前状态**：M8-S1 r2 自动段完成、人工段待机主（`v3-M8-plan.md:3-6,215`）；下一步是 **M8-2 iPad**。若本轮对齐要落码，需要老板决定：
- 是否在 M8-2 之前插入一个「UI 对齐片」（或把 UI 对齐并入 M8-2 / M9），并给它独立判据 + 证据 + 裁判；
- 还是按旧版现有模块分工逐项开小片（例如「设计系统片」「开屏+图标片」「动效/触觉片」「iPad 片」）。
- 无论哪种，都要先有老板对 §8 Q1–Q14 的拍板，否则落码只能各写一套。

### 4.4 「原型未评审却被当依据」证据链

1. `docs/design/2026-12-12-原型/README.md:8`：「草案 v1 · **待老板评审**（2026-12-12）」。
2. 同 README `:93`：「动效只做示意」；`:102`：没做开屏分镜/逐字/识曲声波；`:123-127`：已知未覆盖；`:146-148`：下一步「老板评审 → 改 → 进第 3 步」。
3. 仓库内无评审记录：`git log -- docs/design/2026-12-12-原型` 只有 `36902ffc`（M0 纳入）；`docs/decisions/` 只有 12-03 播客否决与 12-13 四项落地拍板，无原型评审；`SESSION-LESSONS.md:1397-1418` 只记「原型做出来了」。
4. 架构 `:4` 称「已评审的[可点击原型]」；`:12`「不含…UI 视觉细节（原型已定）」；`:175`「画面唯一来源是原型」；`:359-367` 原型画面→模块映射；`:1570` 又把动效推回旧设计总纲。
5. 实现：v3 M0 空壳五 Tab 按原型 5 Tab；M4 播放页按原型浅色纸面 + 单击封面；M7-S3 助眠/侧栏；M8 iPad 方案 `work/m8-ipad-recon.md` 按原型 P1–P4 的 PadShell/侧栏两栏；`README:99` 的 iPad 侧栏也被 D-19 采纳。
6. **风险**：若老板评审后说「播放页不该是浅色纸面 / 发现页布局不对 / iPad 不该侧栏」，v3 已按未评审原型铺开的这些页面要返工；若说「就按这个」，则等于追认。**建议老板本轮把原型当「待批布局稿」逐条勾**，而不是默认已定（§8 Q12）。

---

## 5 冲突与口径表（关键）：A 旧版实际 / B 旧设计总纲 / C 原型 v1 / D 需求 v1.0 / E v3 现状

> 读表：每一行是一个「会改变观感或操作」的议题；「建议基准」只是建议，**最终由老板拍板**（Q 编号对应 §8）。判据冲突时：D = 行为唯一源；A = 观感事实基准；B = 设计意图；C = 布局参考（未评审）。**若 D 已明确裁决（如 D-11/D-19），以 D 为准并在 B 处标注旧稿。**

### 5.1 六件大事：五方一句话速查

| 议题 | A 旧版实际 | B 旧设计总纲/旧文档 | C 原型 v1 | D 需求 v1.0 | E v3 现状 | 谁和谁冲突 |
|---|---|---|---|---|---|---|
| 浅色主色 | 朱砂 `#B03A2E` + 纸 `#FAF8F3` | 同 A（§3.1） | 同 A（README 令牌） | 纸墨朱砂（D-12 / NFR-UI-005） | **青绿 `#338C7A` + 白卡 `#FFFFFF`** | E ↔ A/B/C/D（C-04） |
| 播放页视觉 | **深色沉浸**（黑+blur46+白字+白圆播放键） | 封面取色 gradient+material（§5.3） | **浅色纸面** + 朱砂圆播放键 | 无条款（只说播放页唯一可「重」） | **浅色纸面** + 白圆绿图标 + 大留白 | A ↔ B ↔ C/E（C-08） |
| 开屏 | **静态耳机标** 0.72+0.54≈1.26s + LaunchScreen 同图；固定浅色 | 三拍动画：1.52s/1.72s/1.46s（三处）+ 0.65s reduce | 静态开屏，1.9s 自动；没做分镜 | FR-APP-001；D-10 **不锁时长，推给原型** | **无 Splash、无 LaunchScreen** | A ↔ B；C/D 未定；E 全缺（C-06） |
| App 图标 | **黑耳机 + 纸底**（1024 单张） | 朱砂印章「音」+ Light/Dark/Tinted（§7.2） | 品牌用「音」印（非图标） | **0 条款** | **空** | A ↔ B；D 空白；E 全缺（C-07） |
| 封面↔歌词 | **双击**（有提示） | IA：单击（明说不是双击）；设计未写 | 单击 | 未锁；README 建议单击 | 单击 + 明确「封面」键 | A ↔ B/C/E（C-09） |
| iPad | 底栏 + 700 单列；锁竖屏 | 设计：iPad 底栏不侧栏；IA：不做 NavigationSplitView；POLISH：700 单列 | 侧栏+两栏+常驻播放器 | **D-19：侧栏+两栏+常驻+横屏+分屏+键盘** | 手机底栏壳；未做 | A/B ↔ C/D；E 未做（C-03） |

### 5.2 核心冲突表（C-01 ~ C-11）

| 编号 | 议题 | A 旧版实际 | B 设计总纲/旧文档 | C 原型 v1 | D 需求 v1.0 | E v3 现状 | 冲突判断与建议基准 | 老板 |
|---|---|---|---|---|---|---|---|---|
| **C-01** | 5 个 Tab 是哪 5 个 | 发现/收藏/识曲/下载/设置（`AppRouter.swift:17-18`） | 设计 §2/§7.1、IA §1、PARITY §1：发现/搜索/识曲/下载/资料库；IA 顶注 `:3-9` 又改回新 5 格 | 发现/收藏/识曲/下载/设置（`index.html:1906`） | **D-11：保持代码 5 个**（`:973`）；FR-APP-002（`:414`） | 发现/收藏/识曲/下载/设置（`AppTab.swift:3-8`） | **四方一致，仅旧稿 B 过期**；建议维持 D-11；无需翻案（除非老板要「搜索 Tab / 资料库」） | 不必（除非翻案） |
| **C-02** | TabBar 外观与交互 | 自绘 58pt 纸底+顶线；选中 10% 朱砂胶囊（`matchedGeometryEffect`）+**仅选中显示文字**+实心图标+bounce+触觉；下载角标；VO「我的收藏」+`isSelected`（`JZTabBar.swift:16-144`） | 设计 §2 系统 TabView vs §5.3/§6.1 自绘 58pt 纸底+胶囊+文字淡入+bounce；§7.1 图标 house 等 | **全文字常显 + 选中只换朱砂色**（无胶囊/无角标/无触觉；`index.html:156-163,1909-1914`）；图标 house；`motion-rework.html:125` 文字提到角标但主原型未做 | FR-APP-002 五目的地；FR-APP-007 角标（S）；FR-APP-009 动效符合令牌；**无胶囊/无图标表** | `JZTabBar.swift:15-46`：纯 HStack，**全部文字常显**，选中只换前景色为 accent；无胶囊/无角标/无触觉/无 bounce/无 filled 切换/无 `isSelected`；发现图标 `sparkles`；无 badge；**底栏背景不 `ignoresSafeArea`（`:43-44`）→ 底部安全区露根背景，浅色下 surface 白 vs bg 米可能一条断层（20-v3 观察）** | **A/B（胶囊+选中文字+角标）↔ C/E（全文字+仅换色）**：v3 的底栏其实跟的是**未评审原型 C**，不是旧版 A。E 选中态只靠颜色（违反 NFR-UI-003），且缺 D 的 FR-APP-007 角标。建议按 A/B 重建（58pt/纸底/10% 胶囊/角标/触觉/bounce），图标发现回 `house`；选中态补胶囊+`isSelected`；若老板更喜欢全文字常显，需明确「不复刻旧版底栏」 | Q8（动效范围）+ Q12（原型是否追认）+ 是否保留 sparkles |
| **C-03** | iPad 布局 | 底栏+`readableWidth` 700 居中；无侧栏/分屏/键盘；锁竖屏（`ReadableWidth.swift:10-26`；`IOS-POLISH.md:39-45`；`ios Info.plist:37-40`） | 设计 §6.3「iPad 也走底部栏，不做侧栏」(`:230-232`)；IA §4.1「不做 NavigationSplitView」(`:621`)；POLISH `:41` | 侧栏+两栏+常驻播放器+1/3 窄态（P1–P4；README `:61-68,99`；`index.html:1624-1810`）；侧栏 5 入口，助眠在发现页顶部月亮（`:1635,1644`） | **D-19：侧栏+两栏+常驻+横屏+分屏+键盘**（`:981`）；FR-IPAD-001~009；NFR-UI-006；D-22 点行=可见列；FR-SLEEP-001 侧栏入口 | **未做**：`RootShellView` 手机底栏；无 `NavigationSplitView`/`isPad`/`horizontalSizeClass`/`.commands`（grep 0）；`Info.plist:44-50` 已放开 iPad 四向（推断横屏会拉伸）；M8 片 2 待开工 | **A/B 是旧默认，D-19 已拍板覆盖** → 建议以 D-19 为准；问题只剩排期（是否 V1 前做）、点行语义（D-22 vs 原型「点行右侧详情」）、助眠入口（FR-SLEEP-001 侧栏 vs 原型月亮）。E 未做是缺口，不是口径冲突 | **Q6** |
| **C-04** | 浅色主题身份 | 纸墨朱砂：`#FAF8F3/#FFFDF8/#B03A2E` + 语义墨字；暗 `#0E0D0B/#1B1916/#FF8A76`（`Assets/AccentColor,Paper,PaperElevated`） | 同 A（§3.1，`:61-67`）；朱砂对纸 5.4:1 | 同 A（README `:85-91`；CSS `:13-24`） | **D-12 纸墨朱砂**；NFR-UI-005 只做一套（明/暗）；NFR-UI-003 对比度 4.5 | **浅色不是朱砂**：accent `#338C7A`（3.79:1 on bg、4.05:1 on surface）、accentFill `#297869`、surface `#FFFFFF`、primary `#1F1F21`、secondary `#6B6B73`、bg `#FAF7F2`（`AppearancePolicies.swift:48-56`）；暗色符合纸墨朱砂（`:59-67`）；`AppearanceThemeTests.swift:29-38` 锁青绿；`FR-TRACE:247` 却写「纸墨朱砂」；浅色截图见 `m5set-11-appearance-light.png` | **最硬的冲突**：E ↔ A/B/C/D 四方。建议**恢复朱砂 + 纸/纸浮 + 墨字**（直接取 A 的 Asset 值；Light `#FAF8F3/#FFFDF8/#2E2A24/#746C60/#B03A2E`，Dark 不变），同步改 `AppearanceThemeTests` 的锁值、对比度门槛（accent 作文字 ≥4.5）与 FR-TRACE 描述；**并把清空/删除确认类按钮从主色胶囊改 `systemRed`**（`SettingsCapsuleButton`、`SettingsConfirmOverlay:341-349`，否则改回朱砂后会「用朱砂表错误」）；代价：改 1–2 个文件 + 测试 + 重拍设置/发现/播放页截图（低风险、高观感收益） | **Q1** |
| **C-05** | 字体策略 | 系统语义 `FontRole`（11 角色）+ Dynamic Type；无硬编码字号；无书法字体（`Tokens.swift:136-148`；`check_ui_hygiene.py`） | 全部系统字体、**禁止 `Font.system(size:)`**、角色→Dynamic Type（§4 `:105-130`）；霞鹜文楷只作图片资产（启动题字/关于署名，但 A 无资产） | 系统字体近似（README `:16`）；字号 34/20/17/15/13（`:89`） | NFR-UI-002 只用语义字体、AX 不截断、硬编码=0；FR-LYR-011 三档不覆盖系统动态字体 | **固定字号**：`DesignTokens.swift:18-40` 17 个 `Font.system(size:)`；`relativeTo`=0、`dynamicTypeSize`=0；`LyricType` 16/20/24；G12 白名单整文件（`g12_design_tokens.py:6,40`）→ 闸绿但 Dynamic Type 失效（**推断**：系统放大字号时 App 内文字不变大） | E ↔ A/B/D。建议把 `Typography` 改成「语义/相对字号」角色（或 `.system(size:..., relativeTo:)`）并保留 LyricType 三档作为覆盖；补 AX5 走查。书法体：**暂不新增**（A 无资产，B 未落码），除非老板明确要「题字/署名」→ Q7/Q14 | **Q7** |
| **C-06** | 开屏 + 启动图 | **静态耳机标**：LaunchScreen.storyboard（`LaunchPaper` + 150pt `LaunchMarkSolid`）→ Splash 静置 0.72s → 退场 0.54s ≈ **1.26s**；固定 `.light`；无 Reduce Motion 分支；无三拍（`SplashView.swift:40,54-110,127-141`；`Info.plist:27-36`；`LaunchScreen.storyboard:12-45`；`72d3e99a`） | 三拍落笔/戴上/出声：`1.52s`(`:15`)、`1.72s`(`:52`)、`1.46s`(`:193`) 三处打架；Reduce Motion 0.65s（`:194`）；分镜 `splash-frames.png` 到 1.72s；`splash-icon-v1.html:48` 写 1.80s；`press-timing.png` 同代 | 静态开屏 1.9s 自动（`index.html:2097`）、点任意处跳过（`:547`）；**没做分镜**（README `:102,:123`） | FR-APP-001（M）：冷启动一次、可点跳过、回前台不重播、减动效静态短淡出；**D-10 不锁时长，交原型定**（`:972,1121`） | **两层都没有**：无 Splash 代码/覆盖层（`JZMusicApp.swift:13-72`）；`Info.plist:38-39` 空 `UILaunchScreen`；无 LaunchScreen 故事板/`LaunchPaper`/`LaunchMark` 资产；旧版 0.47s 纯黑坑（`old Info.plist:27-36`）有重演风险（**推断未实测**）；启动即进发现页 | ①**旧版实际 ≠ 设计总纲**：按「对齐原版」应做静态 1.26s；按老板「开屏动画没有」的抱怨应做三拍动画；②**D-10 把时长推给原型，原型没定** → 现在必须老板拍板。建议：**恢复三拍动画（曲线取旧版 `SplashTimeline` 的落笔/戴耳罩/声波/轻顶；**时长需老板定一个值**：1.46 / 1.5 / 1.72 均可，旧动画代实测 1.64–1.76、设计稿写 1.46–1.72；定后写回 D-10）+ 固定浅色纸底 + LaunchScreen 与首帧同图 + Reduce Motion 0.65s + 冷启动一次 + 点即跳过**；若老板要「完全照旧版实际」则做静态 1.26s。代价：新写 Splash + LaunchScreen 资产 + 真机录屏验 0.47s 黑屏（中） | **Q3** |
| **C-07** | App 图标 | **黑耳机 + 纸底** 1024 无 alpha；单张、无 Dark/Tinted（`AppIcon.png`；`1a5f1e02`「换品牌图标（1024 不透明耳机版）」） | **朱砂印章「音」** + Light/Dark/Tinted（§7.2 `:271-278`）；与 A 矛盾（总纲 13:19 写印章，图标 16:32 换耳机） | 品牌用「音」印（`index.html:524,1629`），但未给 App 图标 | **0 条款**（全文无「App 图标」） | `AppIcon.appiconset/Contents.json` 只有 1 个无 filename 的 1024 槽（无 PNG）；pbxproj 仍设 `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`（`:514,533`）→ 真机为空/默认图标；无 LaunchMark 素材 | 老板说「icon 没有」= E；但「应该有哪个」A 与 B 打架：**旧版实物=耳机**（与开屏耳机、`gen_splash_mark.py` 同源），**设计总纲=印章「音」**（与原型品牌一致）。建议：**以旧版耳机为准**（对齐原版 + 开屏同源 + 老板肌肉记忆），补 1024 无 alpha + 可选 Dark/Tinted 三变体；若老板更爱印章则换印章并同步开屏/品牌。代价：找原图/重导出 + 改 Contents.json（低） | **Q4** |
| **C-08** | 播放页视觉方向 | **深色沉浸**：黑底 + 封面 `blur(46)` op0.85 + 黑渐变；白字；封面圆角 22、阴影；白圆 64pt 播放键（黑图标）；真机截图 `ios-player.jpg`（`:303-319,1105-1123`） | 封面取色 `LinearGradient` + `.ultraThinMaterial` 叠层（§5.3 `:165`）；`03-player.png` 是**浅色纸面**；原则 4 说播放页「唯一允许重、封面取色光晕」（`:26`） | **浅色纸面**：纸底、封面 20 圆角、朱砂圆播放键、chips/状态行/音源行；`shots/04-player-cover.png`、`05-player-lyrics.png` | 无视觉条款；只说播放页「唯一允许做重」（`:26` 属 B，不是 D）；需求 §4.1 说全屏覆盖（`:314`） | **浅色纸面**：`Palette.background` 纸底 + 白色 surface 卡；封面 320、圆角 16；白圆 56 播放键 + accent 图标；大片留白；无光晕/无模糊；截图 `evidence/v3-M4/device/lyrics/m4-04-player-cover-plain.png`（M4 时点，当前底部多两胶囊） | **三方三套**：A=深色沉浸（老板日常用的旧版）；C/E=浅色纸面（原型未评审却被 v3 采用）；B=封面光晕材质（未落码）。老板原话「播放页 UI 还是垃圾、没对齐原版 UI」→ 最可能想要 A 的沉浸感。建议：**以旧版深色沉浸为底**（黑底+封面模糊/取色光晕+白字+白圆播放键+22 圆角），吸收设计「封面取色光晕」+ 原型的清晰状态行；或者老板选「原型浅色纸面」。代价：播放页大改（`PlayerScreen/CoverPane/LyricsPane/ControlPane/ProgressPane` + 截图/UI 用例），中高 | **Q2** |
| **C-09** | 封面↔歌词手势 | **双击**封面→歌词；双击背景/歌词→回封面；提示「双击封面看歌词」；另有「歌词/封面」按钮；单击歌词行=seek（`NowPlayingView.swift:208-210,446-456,889-895,1157,1165-1167,1380`） | IA §3.6：**单击**=切歌词，「不是双击：iOS 无双击惯例，双击让 VoiceOver 用户永远学不会」，底部有「返回封面」明确按钮（`:354-355`）；设计总纲未写手势 | **单击**封面（评审方便）；README 明说真机是双击、FR 没锁、建议单击（`:100`） | **未锁**；FR-PLAY-017 只要求歌词可达；FR-LYR-004 只要求点行 seek/回到当前（`:502,511`） | **单击**（`CoverPane.swift:43`）+ 歌词页「封面」按钮（`LyricsPane.swift:37-46`） | A ↔ B/C/E；D 沉默。建议**单击**（B 的无障碍理由 + C/E 已实现 + 少一次误触），保留显眼「封面」返回键；若老板坚持「原版手感」则改双击 + 提示。代价：改 1 处手势 + 1 条 UI 测试 + 文案（低） | **Q5** |
| **C-10** | 播放页操作布局 | 封面→歌名/歌手→快捷行（收藏/下载/歌词/音源 4 键带文字）→进度（白条+时间）→传输行（模式/上一/播放/下一/队列，模式与队列下带文字）→状态行（仅错误）→音源行；`NowPlayingView.swift:889-906,936-990,1016-1123` | 设计无完整布局；IA §3.6：封面→歌名/歌手→进度→控件（循环/上下/播放/下载）→模式文字→状态行→音源行；⋯ 菜单含歌词/队列/锁屏歌词/识曲/重新解析（`:317-361`） | 封面→chips（高品 320k/酷我/点封面看歌词）→歌词/收藏→进度（1:23/-3:06）→循环/上一/播放/下一/下载→模式文字→状态行→音源行→播放列表（`shots/04`；`index.html` 879+） | FR-PLAY-017 九面板可达；FR-PLAY-001 控制；D-03 无损标注；无布局条款 | 顶栏（收起/模式文字/更多）→封面→歌名/歌手+心→Slider+时间→4 控件（模式图标/上一/播放/下一）→底部两胶囊（播放列表/下载）；无音源行（进 ⋯ 更多）、无快捷歌词/音源键（歌词=点封面）、无状态行（失败在进度条下）、无模式文字在按钮下、**无下滑关闭**（`PlayerScreen` 无 `DragGesture`） | 三方三种信息密度：A 最密（快捷 4 键+音源行+模式/队列文字）；C 次之；E 最简但「音源/歌词/播放列表/下载」分散。建议：**恢复 A 的快捷行（收藏/下载/歌词/音源）+ 传输行下模式文字 + 音源行**，保留 E 的可达测试标识与底部胶囊（可选）；与 Q2 一起定。代价：播放页重构，中 | **Q2**（可并入） |
| **C-11** | 按压/点击反馈 | 全局 `.press` 0.95/0.78（63 处）+ `.pressSubtle` 0.985/0.92（12 处）；行亮带 17 处：0.52→1 / 0.16s、alpha 0.18 / 0.10s、淡出 0.17s、清除 0.36s；点歌动作延后 0.30s；**无长按**（`Components.swift:557-599,757-834`；`LayoutRules.swift:455-500`；`AppRouter.swift:119-134`；`27f583d3`） | §6.1：按下 0.95/0.78、最短 160ms；行**短按 0.12s 快铺满 / 长按 0.55s 慢铺满**、停 0.10s 再 0.40s 渐隐、动作延后 22%；`press-timing.png`；§6.2 说行/卡片走 22% 亮色高亮 | 只做了 CSS 过渡（底栏/弹层/骨架/按钮 `:active`），**无按压/行亮带规格**（README `:93,:102`） | **0 条款**（无「按压」字样）；只有 NFR-UI-004 Reduce Motion | 仅 `JZPrimaryButtonStyle`（压暗 0.82 / 0.14s；6 处 `jzPrimaryButton`）+ 6 处 `.bordered`；**125 处 `.buttonStyle(.plain)` 无任何按下反馈**；无行亮带；无动作延迟；点击无触觉 | A/B 数字不一致（长按已下线、0.22 vs 0.30、22% vs 0.18）；C 缺；D 空白；**E 几乎为零**。建议：**按 A 实际恢复**「全局按压缩放/压暗 + 行亮带 + 点歌延迟 0.30s + Reduce Motion 改压暗」；**不恢复长按 0.55s**（12-07 已下线）；行高亮用 A 的 `Color.primary` 0.18（在暗色是亮带、亮色是暗带）或老板偏好的 22% 亮色。代价：改共享 ButtonStyle/行组件，波及全 App，回归面大（中高，需单独一片） | **Q8** |

### 5.3 次级冲突表（C-12 ~ C-23）

| 编号 | 议题 | A 旧版实际 | B 设计总纲/旧文档 | C 原型 v1 | D 需求 v1.0 | E v3 现状 | 冲突判断与建议基准 | 老板 |
|---|---|---|---|---|---|---|---|---|
| **C-12** | 触觉 | 11 种 / 51 处事件（+3 prepare）：播放、切歌、收藏、切 Tab、识曲开始/成功/警告/错误、点歌词、刷新、**下载开始（success）**（`Haptics.swift:11-90`；调用点 §2.7）；**行/卡片无触觉**；**下载完成无** | §6.2 12 事件表：下载开始 `.light`、下载完成/全失败 `.success`/`.error`、进度 10% `selection`、拖拽排序 `.light`；少「点歌词」「刷新」；禁滚动/翻页/打勾/Toast | 无（HTML 原型无触觉） | **0 条款** | **0 处**（grep 0）；`FR-TRACE:506` 认「v3 无 Haptics、不继承」 | A/B 大体一致但有 3 处差：①下载开始 A 用 `success`、B 写 `.light`；②下载完成/失败 A 无、B 有；③A 多 `lyricSeek`/`refresh`。E 全缺。建议**恢复 A 的 11 种**（含切 Tab、收藏、播放/切歌、点歌词 seek、下拉刷新、识曲 4 种、下载开始）；**行点击不给**；下载开始保持 A 的 `success` 还是改 B 的 `.light`、是否补「下载完成 success/失败 error」请老板定；不恢复拖拽/进度 10% 若不做对应交互。代价：加 `Haptics` 单例 + 约 20 处调用，低 | **Q9** |
| **C-13** | 动效令牌与覆盖 | `Tokens.Motion` 17 个（`:67-116`）；实际用：Tab 胶囊/内容、播放页 `panelSwap`、歌词、收藏 bouncy、识曲三拍/结果卡、MiniPlayer、定位、`symbolEffect` 多处；iOS 18 zoom 未做（`NowPlayingView` 用 `fullScreenCover`） | §6.1 16 行（参数多处与 A 漂移，见 §2.16）；架构称「12 组」；R13 说「实现阶段逐屏走查」；原型说按 §6.1 | CSS 示意（sheet 0.28s、drawer 0.26s、shimmer、mic pulse、wave、词色 0.12s、行 opacity 0.2s）；README 明说只示意 | NFR-UI-004 Reduce Motion；FR-APP-009 切 Tab 动效；FR-LYR-003 逐字/Reduce Motion；无动效令牌条款 | **无 `Theme.Motion`/动效令牌**；全仓仅 **6 处 `withAnimation`**（Banner/列表定位/收藏×2/歌词滚动×2）+ **3 处 `.animation` 修饰符**（按钮/侧栏/识曲倒计时）+ 4 处 `TimelineView(.animation)`（全在识曲）；无 `matchedGeometryEffect`/`symbolEffect`/`contentTransition`/`navigationTransition`；**仅识曲**有完整 `RecognizeMotionPolicies`（常量同 A）+ 涟漪/电平/雷达/脉冲/抖动/Reduce Motion；结果卡无入场 spring、图标无 replace、无触觉；封面↔歌词是 `if` 硬切（`PlayerScreen.swift:96-106`） | A 有完整体系、B 是意图；C 仅示意；D 不管；**E 只移植了识曲**。建议：以 **A 的 `Tokens` 实际值**为唯一参数源（不抄 B 漂移值：0.36/0.42/0.38、1.46/1.72、0.55 长按），建 v3 `Motion` 令牌；范围建议先做：①Tab 胶囊+内容淡变 ②进播放页（A 是 fullScreenCover；zoom 可选，iOS 17 最低）③封面↔歌词 spring ④收藏心跳 ⑤行亮带+按压缩放 ⑥识曲结果卡+图标 replace ⑦开屏（Q3）；Reduce Motion 全覆盖。代价：跨组件，中高 | **Q8** |
| **C-14** | 歌词排版/颜色/透明度/字号 | 当前 `title2 bold` 22 白（逐字每字 140ms，未唱 0.45 白→白）；非当前 `body` 17 白 **0.45**；行距 3；三档 system=`title2` / large=`title` / extraLarge=`largeTitle`；`NowPlayingView.swift:1551-1638`；`Tokens.swift:145-146` | 当前 `.title2` 22 bold（逐字）；非当前 `.body` 17 tertiary **55%（不用 45%）**；行距 4；全屏 `.title` 28；IA 说当前行朱砂；字号不可调（IA `:378`，与 FR-LYR-011 冲突） | 当前 22/30 bold **ink**（未唱 ink，已唱字 vermilion）；非当前 17/26 **opacity .55**；行距约 9px；字号固定（无三档） | FR-LYR-004 当前强调/其余降透明/对比度 4.5（无数值）；FR-LYR-011 三档且不覆盖系统动态字体；D 未给颜色 | 当前 accent（浅色=青绿/暗=朱红）bold **16/20/24**；非当前 `secondaryText` **opacity 0.6**；无行距；逐字仅当前行按位置染色（位置 tick **0.5s**，`PlaybackPolicies.swift:22` → 视觉约 0.5s 跳一次，非 30fps）；无全屏歌词；「跟随系统」=固定 16 | A/B/C/E 四种；D 数值缺失。建议：**以 B 的排版规格 + D 的三档 + A 的「当前行醒目」为准**：当前行 `.title2` 22 bold（字号档位可放大）、非当前 `.body` 17、透明度 **55%**（两外观分别核 4.5:1；暗色可按 A 用 0.45 校核对比）、行距 4、逐字 140ms；颜色建议暗色播放页白/朱砂按 Q2 定，浅色用朱砂 accent（Q1 后）；三档保留且「跟随系统」必须真跟 Dynamic Type。代价：改 LyricsPane + 两套对比度测试，低中 | **Q10** |
| **C-15** | 尺寸/圆角/行密度 | 歌曲行 72、封面 52、圆角 8；播放页封面 22、边长 ≤380（393 屏≈337）、阴影 26/y12、描边 0.12；MiniPlayer 56；Tab 58（`Tokens.swift:47-63`；`LayoutRules.swift:61-66`；`NowPlayingView.swift:439-444`） | 歌曲行 60、封面 48/圆角 8、卡片 12、头图 16、播放页封面 20（iPad 24）、MiniPlayer 56、Tab 58、页边 16（`IOS-UI-DESIGN:138-157`） | 歌曲行 60、封面 44?（iPad 行 56/44、榜单 54/40）、卡片/封面 20、播放封面 20、MiniPlayer 56、Tab 58（`README:90-92`；`index.html:1649-1663`） | 无尺寸条款（FR-APP-006 只说要留白） | 行封面 **44**、圆角 `Radius.row=12`；播放页封面 **320**、圆角 **16**；卡片 16；Tab 高度未固定（padding 8）；MiniPlayer 封面 40、按钮 44；Spacing 4/8/12/16/24（无 28/32） | A 最松、B/C 更紧凑、E 又一套。建议按 B 的规格（行 60/封面 48/卡片 12/播放页封面 20/圆角 8-12-16-20）并把 v3 的 12/16 对齐；播放页封面大小随 Q2（深色沉浸建议 ≥337 或屏宽 82%）；**避免四套并存**。代价：全局间距/圆角改动需回归全部列表页（中） | **Q14** |
| **C-16** | 原型地位 | — | 架构称「已评审」(`:4`)、「原型已定」(`:12,:1570`)；旧 IA 被 D-19 覆盖 | README 自称**待老板评审**、动效只示意、没做开屏分镜、只覆盖主路径（`:8,:93,:102,:123-127`）；无评审记录/无修订 commit | README `:148`：与需求冲突以需求为准 | M0 空壳五 Tab、M4 播放页浅色+单击、M7-S3 侧栏、M8 iPad recon 都按原型铺开 | **C 是未评审草案，却被 B/实现当已定**。建议：老板本轮把原型 v1 当「待批布局稿」逐条勾（或明确「仅参考、布局按旧版/需求重新定」）；未确认前，不把原型的浅色播放页/侧栏/单击当作「已批准」。代价：若推翻，已做页面返工（中高）；若追认，补评审记录即可 | **Q12** |
| **C-17** | 列表左滑/长按菜单/拖拽 | 无 `contextMenu`、无 `onLongPress`、无列表左滑（仅下载/导入 3 处 `swipeActions`；`DownloadsTabView.swift:503,527,1792`）；`27f583d3` 12-07 下线长按 | IA 写了长按菜单/左滑（`:214,:256,:262-275,:515,:542`）；PARITY 也写爱心收进长按/左滑（`:28`） | 不画（README `:101`），只保留下载/导入左滑 | §4.1 `:315` 明确「列表页没有左滑/长按/拖拽；唯一左滑在下载页与导入歌单」；附录 A.2 `:1186`「不新增」 | 无列表左滑/长按；下载行 `swipeActions` 1 处（`DownloadRow.swift:44`）；搜索/收藏/下载有 `contextMenu` 3 处（`SearchScreen.swift:135`、`FavoritesScreen.swift:148`、`DownloadsScreen.swift:210`） | **需求已裁「不新增」**；B 旧 IA 过期；v3 的 3 个 `contextMenu` 是 v3 新增（不是旧版对齐），登记不删。建议：不恢复长按菜单；左滑仅下载/导入；如老板要「原版手感」可另开需求（不建议）。代价：0 | **Q11**（确认） |
| **C-18** | 材质 | 无 Material API；MiniPlayer `paperElevated`；播放页黑底+blur46；Tab paper；`DiscoverView` 封面 `blur(16)`（`NowPlayingView.swift:311`；`DiscoverView.swift:889`） | §5.3 只用系统材质：Tab 纸底、MiniPlayer `.regularMaterial`、播放页 gradient+`.ultraThinMaterial`/`.thickMaterial`、Sheet `.regularMaterial` | 纸/纸浮纯色；无毛玻璃（CSS 仅线性渐变） | 无条款 | 纯色 `Palette.surface`/`background`；无 Material、无 `.blur(`、无 `.shadow(`（全仓 UI 0 处）；Sheet 系统默认（`presentationDetents` 3 处，无 `.presentationBackground`） | B 的材质规格在 A/C/E 都没落地。建议：**不强制上 material**；播放页若选深色沉浸（Q2）用「封面取色光晕/模糊」而不是多层自绘模糊；MiniPlayer/Tab 维持纸底（A 实际），避免「为材质而材质」。代价：0-低 | **Q2/Q14** |
| **C-19** | 五态 / 空态 / 加载 / 失败 / 占位 | 各页有加载/失败/空态，但不统一；`ToastView` 收藏提示 | 原则 5：每页 5 态；§10 检查清单要每页 5 态稿；黑名单：不用自绘 Toast | 仅 4 页有状态层；原型设计未覆盖全部 FR；关于/设置无失败态 | 分散在 FR-HOME-002/005、FR-LYR-007、FR-SRCH-007、FR-APP-010、FR-REC-009 等；无「每页五态」总则 | 发现/搜索/歌词/识曲/下载等部分有骨架/失败/空态；设置/关于/收藏空态等无统一视觉；**设置歌单组有占位行**（`SettingsSectionStorage.swift:88`）；错误样式散在 `FailureCopy` | 书面要求（B 原则 5、D `:64`）与覆盖（C 4 页、E 部分）有缺口。建议：**按「5 主页面（发现/搜索/播放页/收藏/下载/设置）每个都有空/加载/失败/离线的可见状态」做一张状态矩阵**，纳入 Q13 的验收门；占位行按 Q13/需求 §3.5 D-i 处理。代价：补状态 UI + 走查（中） | **Q13** |
| **C-20** | 无障碍（VO / Dynamic Type / 44pt / 对比度 / Reduce Motion） | 语义字体+Dynamic Type；44pt 常量；VO 清单落码；`isSelected`/完整标签；`check_ui_hygiene.py`；A 也非完美（歌词非当前 45% 对比、平台不进 SongRow 朗读） | §8 12 项 + §4 Dynamic Type；当前行 55%；平台入朗读 | 原型未做逐页无障碍/深色走查（README `:124`） | NFR-UI-001~004（S/S/S/S）；NFR-UI-003 4.5:1 | 见 §3.3：**002 违反、003 多处违反、001 部分、004 部分**；无 AX5/VO/增强对比度/Increase Contrast 证据 | E 相对 A 是**倒退**（语义字体→固定字号、44pt→40pt、胶囊+trait→纯色）。建议把 Q7（字体）与 Q13（无障碍门）绑定：改语义字体 + 补 trait/label/44pt + 对比度测试 + AX5/VO 走查；否则「对齐 UI」会把旧版已有的无障碍资产弄丢。代价：中（跨组件） | **Q7/Q13** |
| **C-21** | 主题规格来源（D-12） | 纸墨朱砂（旧版实际） | 设计总纲 = 纸墨朱砂；调研文档=`docs/design/UI设计文档.md`（Spotify 绿 `#1DB954` / M3 紫 `#D0BCFF` / 64dp 等；10-28 学习稿） | 纸墨朱砂 | **D-12：以纸墨朱砂（IOS-UI-DESIGN）为准，调研文档只参考不作验收**（`:974`）；NFR-UI-005 只一套 | **浅色青绿 `#338C7A`**（与 Spotify 绿/调研文档同一色相家族；**推断**受调研文档或 M5 片 4 自行选色影响，无提交说明）；暗色纸墨朱砂 | D-12 本身已裁「纸墨朱砂」；E 浅色违反。建议：按 Q1 改回；**同时把 D-12 与 NFR-UI-005 的「值」写进测试**（不只写「纸墨朱砂」四个字），并在 `FR-TRACE:247` 更正「明/暗纸墨朱砂」的表述；调研文档继续只作参考。代价：低 | **Q1** |
| **C-22** | Tab 保活与首进动效 | `visited`+ZStack 保活；首进 `FirstVisitReveal` 0.22；已访问切换 `tabContent` 0.26；无预热（`RootTabView.swift:37,161-188,261-289`） | §6.1 Tab 动效；FR-APP-009「首次淡入、第二次没有」 | 原型可点击但无保活语义 | FR-APP-003（M）保活；FR-APP-009（M）首次建页/淡入；NFR-PERF-001 首帧 | 按 `selectedTab` switch 重建、无 `visited`（`RootShellView.swift:152-231`）；滚动位置会丢（`work/m8-ipad-recon.md:43` 同推断）；无淡入 | D 的两条 M 级 FR 在 v3 **实际未实现且未追溯**；「第二次没有」判据与设计/A 冲突（D-a）。建议：恢复 A 的 ZStack 保活（同时顺带保留滚动位置）+ 首进淡入/已访问轻交叉淡变；在需求澄清 D-a。代价：改外壳，回归 107 条 UI（中） | **Q13**（并入 UI 片） |
| **C-23** | MiniPlayer 内容与外观 | 4 键（收藏/上一/播放/下一）+ 底部进度线 + `paperElevated` 圆角 12 + 高 56；整条点击+`.press`（`MiniPlayerBar.swift:45-115`） | §5.2/§5.3：高 56、`.regularMaterial`、1pt 上边线、圆角 12、左右 8；IA：点任意处开播放页、右侧播放/暂停、长按菜单（A 无长按） | 底部悬浮条 56 + 封面/歌名/歌手/**仅播放键**（无收藏/上下首；`index.html:166-167,1915-1919`）；`pad-playerbar` 76 高 | FR-APP-005：封面/歌名/歌手/进度 + 收藏/上一首/播放暂停/下一首 | 2 行：顶部 3pt 进度线 + 行（封面 40 / 标题 / 心 / 播放 / 下一）；**无上一首**；`Palette.surface` 无圆角卡片/无上边线；无触觉/按压；高不固定（padding） | E 缺「上一首」（D 明确、A 实际有；C 也缺，说明原型未覆盖 FR-APP-005）；外观与 B 的 material/圆角不一致。建议：补上一首（4 键）；视觉按 A 的圆角卡片+进度线（或 B 的 material，取决于 Q2/Q14）；保留 v3 的 44pt 点击区。代价：小 | **Q14**（可并入） |

### 5.4 关键冲突详述（一）：浅色主题 C-04（建议先改这个）

- **事实（观察）**：`AppearanceTheme.light` = `background(0.98,0.97,0.95)`、`surface(1,1,1)`、`primaryText(0.12,0.12,0.13)`、`secondaryText(0.42,0.42,0.45)`、`accent(0.20,0.55,0.48)`、`accentFill(0.16,0.47,0.41)`、`onAccent(1,1,1)`（`AppearancePolicies.swift:48-56`）。换算约 `#FAF7F2 / #FFFFFF / #1F1F21 / #6B6B73 / #338C7A / #297869`。
- **事实（观察）**：旧版 `AccentColor` 浅 `#B03A2E`、暗 `#FF8A76`；`Paper` `#FAF8F3/#0E0D0B`；`PaperElevated` `#FFFDF8/#1B1916`（`Assets.xcassets/*/Contents.json`）；设计总纲 §3.1 同值（`:61-66`）；原型令牌同值（README `:87`）；需求 D-12 纸墨朱砂（`:974`）、NFR-UI-005（`:794`）。
- **事实（观察）**：`AppearanceThemeTests.swift:29-38` 的 `testLightPaletteMatchesExistingTokens` 把青绿写死为「existing tokens」；`:40-49` 只验对比度下限；`:51-60` 暗色测试名还是 `testDarkPaletteMatchesPaperInkVermilionTokens`——**暗色测的是纸墨朱砂，浅色测的不是**。`FR-TRACE.md:247` 写「明/暗纸墨朱砂令牌」。
- **影响面（观察）**：浅色下 `FavoriteButton`（`:21`）、`ControlPane` 播放图标（`:58`）、`JZTabBar` 选中（`:37`）、`ProgressPane`（`:22`）、`Toggle`（多处 `.tint(Palette.accent)`）、`LyricsPane` 当前行/「封面」/「回到当前」等都变青绿；截图 `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png` 可见绿 Toggle/绿 Tab。
- **计算（WCAG）**：浅色 accent/bg = **3.79:1**、accent/surface = **4.05:1**（均 < 4.5）；旧版朱砂/纸 = **5.68:1**（设计写 5.4:1）；深色 accent/bg = 8.46:1（设计写 8.2:1）。
- **补充（观察+推断）**：`AccentColor.colorset` 只有 universal 一项青绿、**没有 dark 外观**（`Contents.json:7-13`）；`Palette` 走代码动态色，但未显式 `.tint(Palette.accent)` 的系统控件/链接可能直接吃 Asset 的青绿 → 暗色下也可能出现青绿（**推断**，未逐控件核）。改 Q1 时建议把 Asset 也改成 `#B03A2E/#FF8A76` 两外观，或确认所有控件都显式 tint。
- **建议**：以旧版 Asset 值恢复浅色（`#FAF8F3/#FFFDF8/#B03A2E` + 语义墨字；`#2E2A24/#746C60` 若保留自定义 role）；暗色不动；`AppearanceThemeTests` 改锁朱砂并加「accent 作文字 ≥4.5」；修正 `FR-TRACE:247` 与 M5 清单描述；**把清空/删除确认按钮改 `systemRed`**（否则朱砂主色会表「清空/删除」，违反 §3.2「朱砂永不表错误」）；重拍设置/发现/播放/收藏浅色截图。**这是低风险高收益、且四方一致的一改。**

### 5.5 关键冲突详述（二）：播放页方向 C-08 / C-10

- **老板视角**：「播放页 UI 还是垃圾、没对齐原版 UI」——他日常用的原版是**深色沉浸**（`docs/images/screens/ios-player.jpg`：黑底、封面模糊、白字、白圆暂停键、朱砂心、「双击封面看歌词」提示、FLAC/无损/已下载 chips、四快捷键+进度+传输行）。v3 的浅色纸面（`m4-04-player-cover-plain.png`：白底、白圆绿图标、歌名/歌手、大段空白、仅底部两胶囊）与原型 v1（`shots/04`：浅色纸面 + 朱砂圆播放键 + chips/状态行）都不是老板每天看的旧版。
- **B 的第三种**：设计总纲 §5.3 说「封面取色 → LinearGradient + `.ultraThinMaterial` 叠层（暗色 thickMaterial）」，原则 4 说「封面取色背景光晕」——从未落码；`03-player.png` 却是浅色纸面。
- **建议选项**（交老板）：
  - **Q2-A（推荐，对齐原版）**：深色沉浸底：黑/深色 + 封面高斯模糊（A：46pt/0.85）+ 暗渐变；白字；封面上圆角 22+阴影；白圆 64pt 播放键（黑图标）；四快捷键带文字（收藏/下载/歌词/音源）+ 进度 + 模式/上一/播放/下一/队列；保留 v3 的 44pt 点击区与测试标识；可吸收 B 的「封面取色光晕」替代纯黑。
  - **Q2-B**：按原型浅色纸面（但需补足信息密度与视觉层次，不能是大留白）。
  - **Q2-C**：混合——暗色沉浸仅作封面主态，歌词态用浅纸/高对比？不推荐（割裂）。
- **代价**：Q2-A 需改 `PlayerScreen/CoverPane/LyricsPane/ControlPane/ProgressPane` 及播放页 UI 测试/截图；歌词对比度、暗色外观下的一致性、MiniPlayer→播放页转场要一起验。中高。但这是老板最可能先看的一屏，**建议优先**。

### 5.6 关键冲突详述（三）：开屏 C-06、图标 C-07、手势 C-09、Tab/iPad C-02/C-03

- **开屏（C-06）**：旧版实际 v2.4.234 是「静态耳机标 + 固定浅色纸底 + 0.72s 停 + 0.54s 退场」；设计总纲的「三拍」在 11-18 上、12-10 撤（`72d3e99a`），但总纲三个时长互相打架且没标注废弃；`splash-frames.png`/`splash-icon-v1.html` 是 11 月动画代（1.72/1.80s）；原型没做。**老板说「开屏动画没有」可以有两种解读**：①旧版 v2.4.234 的静态开屏 v3 都没有（事实）；②老板记得/想要设计总纲的三拍动画（11 月的旧版曾有过）。**拍板要选一个，并同时定时长与暗色下是否固定浅色**。
- **图标（C-07）**：旧版实物耳机（`1a5f1e02` 11-16 16:32）比设计总纲印章（11-16 13:19）晚 3 小时，之后所有开屏/LaunchScreen 都跟耳机走；原型品牌用印章。**建议耳机**；若用印章，开屏/启动图/关于页要跟着改，否则品牌分裂。
- **手势（C-09）**：A 双击（有提示，符合旧版肌肉记忆）；B/C/E 单击（更 iOS、更无障碍）。**建议单击**；若选双击，要加「双击封面看歌词」提示与可发现性（否则新用户找不到歌词，v3 当前还有「封面」按钮兜底）。
- **Tab（C-02）**：v3 的 5 个目的地对，但底栏是「文字常显 + 只换颜色」；旧版是「只选中显示文字 + 胶囊 + 图标实心 + 触觉 + 角标 + 完整 VO 标签」。恢复旧版底栏是**性价比很高的视觉对齐**（一个文件 150 行内）。
- **iPad（C-03）**：D-19 已拍板侧栏两栏；A/B 的底栏单列是旧默认，**不构成翻案理由**；问题在排期与 M8-2 细节（1/2 分屏宽度、点行语义、助眠入口、播放页两栏）。`work/m8-ipad-recon.md:21` 的 4 个待拍板可直接并入 Q6。

### 5.7 建议的「旧版基准」口径（给 lead / 老板可直接引用）

> **一句话**：**视觉身份学旧版实际（A），信息架构学已拍板需求（D），布局参考原型（C）但不追认未评审部分，手感参数抄旧版代码（A）而不是旧设计总纲的旧稿（B）。**

| 类别 | 以谁为准 | 具体含义 | 不照抄什么 |
|---|---|---|---|
| 颜色/主题身份 | **A + D-12/NFR-UI-005** | 浅色朱砂 `#B03A2E` + 纸 `#FAF8F3/#FFFDF8`；暗色 `#FF8A76/#0E0D0B/#1B1916`；语义墨字；朱砂不表错误 | E 浅色青绿/白卡（改回）；B 的 5.4 数值（A 实测 5.68，按 4.5 底线验） |
| 播放页视觉 | **老板拍板（建议 A 深色沉浸）** | A 的黑底+封面模糊/光晕+白字+白圆播放键+22 圆角；C/B 仅参考 | C/E 的浅色纸面大留白（除非老板选 B）；B §5.3 未落码材质 |
| App 图标 | **A（耳机）** | 1024 无 alpha；与开屏/LaunchScreen 同源；可选 Dark/Tinted | B §7.2 印章（除非老板选印章）；E 空图标 |
| 开屏/LaunchScreen | **老板拍板（建议三拍动画约 1.5s + 固定浅色起屏）** | 冷启动一次、点即跳过、Reduce Motion 0.65s 静态、不白屏/不纯黑；LaunchScreen 与首屏同图同纸底 | A 的静态 1.26s（除非老板选静态）；B 的 1.46/1.52/1.72/1.80 四个数；C 的 1.9s |
| 5 Tab / 导航 | **D-11 + A** | 发现/收藏/识曲/下载/设置；自绘 58pt 胶囊底栏；图标 house/heart/waveform/down/gear；选中显示文字+胶囊+角标；`isSelected`+完整标签 | B 的搜索/资料库旧 5 Tab；E 的 sparkles/纯色选中/无角标 |
| iPad | **D-19** | 侧栏+两栏+常驻播放器+横屏+分屏+键盘；按 M8-2 recon 推进 | A/B 的底栏单列（旧默认）；C 的未评审细节（点行语义/助眠入口要按 D 校正） |
| 字体/排版 | **A 的语义角色 + B 的规格 + D 的三档** | 系统语义字体（Dynamic Type）；当前行 22 bold/非当前 17 55%（4.5:1 校核）；三档跟随系统；行距按 B；数字等宽 | E 的固定 17 档/固定 16 三档；B 里已漂移的数值（0.36/0.42/0.38 等）不用于动效；书法题字默认不做 |
| 按压/亮带/触觉 | **A 实际代码** | `.press` 0.95/0.78、`.pressSubtle` 0.985/0.92；行亮带 0.52→1/0.16s、alpha 0.18/0.10s、fade 0.17s、clear 0.36s；点歌延后 0.30s；11 种触觉（51 事件+3 prepare）、行不给；无长按 | B 的 0.55s 长按/0.22s/22%（旧稿）；B 的「下载开始 light / 完成 success」（A 是开始 success、完成无）；E 的 125 处 `.plain` |
| 动效 | **A 的 `Tokens`（唯一参数源）+ 按 Q8 选范围** | Tab 胶囊/内容、panelSwap、favorite bouncy、识曲三拍/结果卡、symbolEffect、Reduce Motion；范围见 Q8 | B 的漂移值；C 的示意；E 的「只有识曲」 |
| 列表交互 | **D §4.1 / 附录 A.2** | 无长按菜单/无列表左滑；下载/导入保留左滑；点行=整列起播；定位/本页搜索按 D | B/IA 的长按菜单/左滑旧稿；C 不画（正确）；E 的 3 个 contextMenu 保留登记 |
| 布局/尺寸 | **B 的规格 + 老板对 C 的评审** | 行 60 / 封面 48 / 圆角 8-12-16-20；播放页封面 20（或按 Q2）；页边 16；卡片 12；Tab 58 | A 的 72/52/22 与 E 的 44/16 混用；E 的全局 12/16 半径不统一 |
| 验收 | **新增 UI 门（Q13）** | 视觉/图标/开屏/动效/无障碍/出包资源；明暗×主页面截图；A/B 或 A/C 并排；FR-TRACE 补 NFR-UI 与 FR-APP 行 | 「G12 绿/UI 测试绿/裁判 PASS」就当 UI 对齐完成 |

### 5.8 裁决优先级（遇到冲突按此顺序）

1. **老板本轮拍板**（Q1–Q14）——高于一切文档；拍板后回写需求/设计/计划。
2. **D 需求 v1.0 已拍板口径**（D-11/D-19/D-22/NFR-UI-005 等）——行为与已拍板架构决策。
3. **A 旧版实际代码/真机**——观感/手感事实基准（D 未覆盖处）。
4. **B 设计总纲**——仅取未被 A/D 推翻的设计意图（且不照抄已漂移数值）。
5. **C 原型**——布局参考；未评审部分不具约束力。
6. **E v3 现状**——需要被对齐的对象，不是基准（除 v3 新增且已验的功能不能丢）。

> 注：D 的 P1「宁缺毋滥」、P2「一个事实一个源」、P3「失败可见」等原则同样适用于 UI：颜色/字体/动效/触觉各只能有一套令牌（Q1/Q7/Q8/Q9 拍板后落唯一源）；「对齐」不是把 A 的每行代码抄回来，而是把 A 的观感/手感参数与 D 的架构/交互约束收敛成一套可验证的规格。

---

## 6 书面证据核对上一轮结论（确认 / 纠正 / 补充）

> 逐条核对 brief 与上一轮（M8-S1 叫停后）的结论；**即使结论对，也给出文件:行号**；错的直接纠正。

| # | 上一轮/常见结论 | 核对结果 | 证据（文件:行号） | 说明 |
|---|---|---|---|---|
| 1 | v3 AppIcon 空 | ✅ **确认** | `ios-v3/App/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json:1-13`（仅 1 个无 `filename` 的 1024 槽）；目录内无 PNG（仅 Contents.json）；pbxproj 仍设 `ASSETCATALOG_COMPILER_APPICON_NAME=AppIcon`（`:514,533`） | 旧版有 `AppIcon.png`（72,687 B，1024，黑耳机）；v3 真机图标为空/占位（**推断**，未在真机看图标；构建可能告警或出警告） |
| 2 | v3 无 Splash | ✅ **确认（且是两层都缺）** | 产品源码无 `Splash`/`LaunchScreen`/`LaunchMark`（全仓 grep 仅 Info.plist 的 `UILaunchScreen`）；`JZMusicApp.swift:13-72` 直接进 `RootShellView`；`RootShellView.swift:70-137` 无开屏覆盖 | 旧版：`SplashView.swift` + `SplashTimeline.swift` + `LaunchScreen.storyboard` + `LaunchPaper/LaunchMarkSolid`；v3 这些全没有 |
| 3 | v3 `Info.plist` 的 `UILaunchScreen` 空 | ✅ **确认** | `ios-v3/App/Resources/Info.plist:38-39`：`UILaunchScreen` → `<dict/>`；无 `UILaunchStoryboardName`；无 `LaunchScreen.storyboard` 文件 | 旧版 `ios/JZMusicHelper/Info.plist:33-36` 用 `UILaunchStoryboardName=LaunchScreen`（iPhone/iPad）；`LaunchScreen.storyboard:12-45` 是 `LaunchPaper` + 150pt `LaunchMarkSolid` |
| 4 | UILaunchScreen 历史坑：旧版注释里 0.47s 纯黑 | ✅ **确认** | `ios/JZMusicHelper/Info.plist:27-36`：2026-12-10 记录「`UILaunchScreen` 那条路试了两版都没吃上图…**0.47 秒的纯黑**…换回 `LaunchScreen.storyboard`」；需求附录 A.1 #2/#4（`:1138,:1140`）把「启动图颜色两个源」「开屏先白耳机再黑耳机」列为复发 | **v3 回到空 `UILaunchScreen` + 无故事板 + 无固定纸底** → 推断会退回系统默认启动屏（明/暗各一色，无耳机/纸底），**0.47s 纯黑/白闪风险高**；未实测，不能写成已发生 |
| 5 | v3 浅色 accent 青绿 | ✅ **确认，且需纠正为「整套浅色不是纸墨朱砂」** | `AppearancePolicies.swift:48-56`（accent `#338C7A`、accentFill `#297869`、surface `#FFFFFF`、primary `#1F1F21`、secondary `#6B6B73`、bg `#FAF7F2`）；`AccentColor.colorset/Contents.json:7-11`（0.2/0.55/0.48，**只有 universal 一项，没有 dark 外观**）；`AppearanceThemeTests.swift:29-38` 锁青绿；截图 `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png` | 不只是 accent：旧版/设计/原型的 7 个浅色 role 里多个不同（纸 `#FAF8F3` vs `#FAF7F2`、纸浮 `#FFFDF8` vs 纯白、墨 `#2E2A24` vs `#1F1F21`、弱字 `#746C60` vs `#6B6B73`）。**暗色**仍符合纸墨朱砂（`:59-67`）。`FR-TRACE:247` 写「明/暗纸墨朱砂」**与代码不符** |
| 6 | v3 无动效令牌 | ✅ **确认，补充「不是零动画」** | 无 `Motion`/`Theme.Motion` 枚举；全仓仅 **6 处 `withAnimation`** + **3 处 `.animation` 修饰符** + 4 处 `TimelineView(.animation)`（全在识曲；见 §5.3 C-13）；`matchedGeometryEffect`/`symbolEffect`/`contentTransition`/`navigationTransition` 均 0；**但**识曲三拍已移植：`RecognizeMotionPolicies.swift:9-42`（136/160/204、3 圈 1.5/0.42、24 条、1.1/0.18、0.55/1.55、0.36/6）与 `RecognizeStage.swift:71-93,137-246`；Banner 自动轮播、侧栏、歌词滚动、收藏列表有局部动画 | 准确表述：**没有全局动效令牌/体系；除识曲外几乎没有页面级动效**；不是「零动画」 |
| 7 | v3 无 Haptics | ✅ **确认** | `UIImpactFeedback`/`UISelectionFeedback`/`UINotificationFeedback`/`sensoryFeedback`/`Haptics` 在 `ios-v3` 产品源码 0 命中；`FR-TRACE:506` 明确「v3 无 Haptics、不继承」；旧版 `Haptics.swift:11-90` 11 种 / 51 处事件（+3 prepare） | 触觉在需求 0 条款、V1 门 0 项；`FR-TRACE:506` 的「不继承」没有老板拍板记录 → Q9 |
| 8 | FR-APP-001 在 FR-TRACE 悬空 | ✅ **确认，且同批还有 6 条 FR-APP + 全部 NFR-UI** | `FR-TRACE.md` 全文：FR-APP-001/002/003/005/006/007/009 无行；有行的是 004/008/010/011/012（`:484,:523,:524,:535,:254`）；**NFR-UI-* 0 行**；FR-IPAD 仅 `:560` 缺口 | FR-APP-002 有 UI 测试 `JZMusicHelperUITests.swift:4-16`，但没登记；`TRACE-EXEMPT.txt:11` 称「FR-APP-002 的 UI 判据在 M8」，M8-S1 未做、M8-2 只 iPad → 该豁免理由不成立 |
| 9 | 图标、开屏、动效、点击反馈「没有任何一片负责」 | ✅ **确认** | 架构 §12 无设计系统/UI 片（`:1527-1538`）；模块 1/2 职责虽写「开屏」「动效/触觉/无障碍/按压反馈」（`:312-313,:376-403`）但无片承接；R13 把 UI 细节推给「实现阶段逐屏走查」（`:1570`）；M8 片 2 只 iPad（`v3-M8-plan.md:13-14`）；M9 只迁移+矩阵+验收（架构 `:1538`；需求 `:1040-1051`） | 「逐屏走查」也没有判据/负责人/证据要求 → 等于无人负责 |
| 10 | 旧版开屏「三拍动画 1.46/1.52/1.72」 | ⚠ **纠正** | 旧版 v2.4.234 实际是**静态**（`72d3e99a` 12-10「开屏真静态」）：`SplashView.swift:54-110` 只画 `SplashTimeline.still`，`:82` 停 `stillTotal=0.72`，`:40` 退场 `0.54` → **≈1.26s**；`LaunchScreen.storyboard` 同图；`SplashTimeline.swift:53-95` 的 1.64s 时间轴/`reduceMotionTotal 0.65` 只被 `SelfTest/main.swift:3761-3882` 断言，**未接入 SplashView** | 设计总纲三个值（`:15` 1.52 / `:52` 1.72 / `:193` 1.46）是 11 月动画代；mockup `splash-frames.png` 到 1.72s、`splash-icon-v1.html:48,86` 写 **1.80s**（对账提示：`10-old-ui.md §16` 把该 mockup 记成 1.46/1.52，以文件为准）；原型 1.9s 自动。**「旧版有开屏动画」这个前提不成立**；老板若要动画，是恢复旧版本（≤2.4.214）的设计，不是照 v2.4.234 对齐 |
| 11 | 旧版 App 图标 = 朱砂印章「音」 | ⚠ **纠正** | `AppIcon.png` 实际是**黑耳机 + 纸底**（观察）；`1a5f1e02`「换品牌图标（1024 不透明耳机版）」；设计总纲 §7.2 写印章（`:273-278`），但总纲初稿 11-16 13:19 早于换图标 16:32；旧版开屏/LaunchScreen 也全是耳机（`LaunchMark`、`SplashMarkPath`） | **旧版实物 = 耳机**；印章只在设计总纲与原型品牌里；原型 README 的「沿用纸墨朱砂」不等于图标是印章 |
| 12 | 旧版 5 Tab 是「发现/收藏/识曲/下载/设置」 | ✅ **确认** | `AppRouter.swift:17-61`；`RootTabView.swift:56-60`；`JZTabBar.swift:26`；需求 D-11 `:973`；原型 `index.html:1906`；v3 `AppTab.swift:3-8` | 设计总纲/IA/FEATURE-PARITY 的「发现/搜索/识曲/下载/资料库」是 11-16 前旧稿（`IOS-IA:3-9` 自认） |
| 13 | 旧版 iPad 有侧栏？ | ⚠ **纠正：旧版实际无侧栏** | `ReadableWidth.swift:10-26`（regular 时 `maxWidth 700` 居中）；`IOS-POLISH.md:39-45`（不做侧栏、700 单列）；`IOS-IA:621`（不做 NavigationSplitView）；`ios Info.plist:37-40` 仅竖屏 | 侧栏是 D-19 + 原型 P1 的新决策；v3 尚未做；设计 §6.3 `:230-232` 仍写 iPad 底栏（旧）→ C-03 |
| 14 | 旧版封面单击切歌词？ | ⚠ **纠正：旧版实际是双击** | `NowPlayingView.swift:446-456`（`.onTapGesture(count: 2)` + 提示「双击封面看歌词」+ VO hint「双击看全屏歌词」）；`:208-210,1157,1165-1167,1380` 双击回封面；`NowPlayingView.swift:889-895` 另有「歌词/封面」按钮 | IA `:354`（单击、明说不是双击）与原型 `README:100`（单击）都不是旧版实际；需求未锁 → C-09/Q5 |
| 15 | 旧版播放页是浅色纸面？ | ⚠ **纠正：旧版实际是深色沉浸** | `NowPlayingView.swift:303-319`（黑底 + 封面 `blur(46)` + 黑渐变）、`:1105-1123`（白圆播放键）、`:439-444`（圆角 22 + 阴影）、`ios-player.jpg` | 浅色纸面是 `docs/ios/mockups/03-player.png` 与原型 C；v3 跟着 C 走了 → C-08/Q2 |
| 16 | 旧版按压=设计总纲 0.12/0.55/0.22？ | ⚠ **纠正：旧版实际是 0.16/0.18/0.17/0.36 + 0.30 延迟，且无长按** | `Components.swift:757-834`、`LayoutRules.swift:455-500`、`AppRouter.swift:119-134`；`27f583d3` 12-07「全局下线长按」；`press-timing.png` 是下线前的设计稿 | 「0.55s 长按慢铺满」「动作 0.22s」「22% 亮色高亮」都**不应照抄**；A 实际行亮带 18% `Color.primary`、点歌延迟 0.30s、`RowPressButtonStyle` 未用 |
| 17 | 旧版歌词非当前行 55%（设计总纲 `:119`） | ⚠ **纠正：旧版实际是 45%** | `NowPlayingView.swift:1609`（`Color.white.opacity(0.45)`）；未唱字也 0.45（`:1630`）；B `IOS-UI-DESIGN:119` 写 55%「不用 45%（对比不足）」；C `index.html:221` 是 .55；E `LyricsPane.swift:313` 是 0.6 | 四套值；需拍板并用对比度复核（Q10） |
| 18 | 旧版 App 图标有 Light/Dark/Tinted 三变体？ | ⚠ **纠正：旧版只有单张 Light** | `AppIcon.appiconset/Contents.json:1-13`（单个 `filename: AppIcon.png`，无 appearances）；设计总纲 `:274-276` 要三变体（未落码） | 三变体是设计总纲的目标，不是旧版现状；v3 为空 → Q4 |
| 19 | 旧版 iPad 支持横屏？ | ⚠ **纠正**：旧版 `Info.plist:37-40` 只声明竖屏；需求 §7.1 C2 `:817` 也写「现状仅竖屏」；v3 `Info.plist:44-50` 反而放开 iPad 四向，但布局仍手机底栏（**推断**横屏会拉伸） | 旧 plist `:37-40`；v3 plist `:44-50`；v3 无 iPad 布局 | 横屏是 D-19/FR-IPAD-004 新要求；v3 当前状态是「能转但没布局」 |
| 20 | 旧版版本号「v2.4.231 前后」（brief） | ⚠ **纠正：冻结源码是 v2.4.234 / build 412** | `ios/JZMusicHelper.xcodeproj/project.pbxproj:1018,1027`；需求 §4 基线 `:284`；`FROZEN.md:1-15` | 用「v2.4.234/412」作 A 的准确标识；brief 的 2.4.231 只是「前后」 |
| 21 | 旧版截图可当基准 | ⚠ **纠正：部分过期** | `docs/images/screens/ios-discover.jpg` 仍见「猜你喜欢」（需求 D-09 `:971` 已下线）；`ios-settings.jpg` 只见部分设置组（需求 `:970` 11 组）；`ios-player.jpg` 与当前代码吻合（深色/双击/心形朱砂） | 旧截图只作样式参考；**代码优先**；README 的截图也不能当旧版实际 |
| 22 | 原型已评审/已定 | ⚠ **纠正：无评审记录** | README `:8` 待评审；`git log -- docs/design/2026-12-12-原型` 仅 `36902ffc`；`docs/decisions/` 无；架构 `:4,:12` 却称已评审/已定；`SESSION-LESSONS.md:1397-1418` 无评审结论 | C-16/Q12 |
| 23 | 原型 v1 按 IOS-UI-DESIGN §6.1 做 | ⚠ **补充**：设计总纲有 16 行动效，原型 README `:93` 与架构 `:1272` 都写「12 组」，数字本身对不上；原型实际只做 CSS 示意 | `IOS-UI-DESIGN:179-194`（16 行）；`README:93`；架构 `:1272` | 若按「12 组」找参数会漏；以 A 的 `Tokens` 17 个为准 |
| 24 | FR-APP-010 已通过（无占位入口） | ⚠ **纠正为「仅侧栏通过」** | FR-TRACE `:484` 仅 `SidebarOverlay`/`testSidebarAndMoonEntryOpenSleepWithoutPlaceholder`；`SettingsSectionStorage.swift:87-88`「导入歌单 / 歌单导入功能上线后可用」；截图 `m5set-11-appearance-light.png` | 需求 FR-APP-010 `:422` 要「全界面遍历」；这一行是否算「明确禁用态」要拍板（Q13/D-i） |
| 25 | 旧版无任何「触觉/动效」资产可抄 | ⚠ **纠正**：A 有完整 `Haptics`/`Tokens`/`TapFlash`/`RowTap`/识曲 3 拍/开屏退场/启动图，是**可复用的参数源**；但 A 无 Material、无 zoom、无书法/印章、开屏静态 | 见 §2.6/§2.7/§2.15 | 对齐时「抄参数不抄架构」；旧 `Tokens`/`Haptics` 是唯一参数源，B 只作意图 |
| 26 | v3 的识曲三拍也缺 | ⚠ **纠正**：识曲三拍**已移植**（常量同 A；有涟漪/电平条/倒计时/雷达/脉冲/抖动/Reduce Motion）；缺的是触觉、结果卡入场 spring、图标 replace、部分文案上浮 | `RecognizeMotionPolicies.swift:9-42`；`RecognizeStage.swift:71-93,137-246`；`RecognizeResultCard.swift`（无 transition） | 上一轮「动画也没加」不能一概而论；逐页看：识曲有，播放页/Tab/收藏/开屏/下载无 |

---

## 7 「旧版 → v3 对齐要素」候选总表（应然清单，供 lead 与 10/20 清单对账）

> 说明：① 本表是**从书面依据（B/C/D）提取的「应该有什么」**，不替代 `10-old-ui.md`（旧版全量）与 `20-v3-ui.md`（v3 全量）；② 编号沿用 brief §4 的域代码，**本文件内部编号**，lead 合并时可重编；③ 「A 实际」写旧版 v2.4.234/412 的真实值/有无，「E 现状」写 v3 现状；④ 「依据」优先给 B（设计总纲）/D（需求）/C（原型）行号；⑤ 「备注」指向 §5 冲突或 §8 问题。
> 图例：`✅` 有/基本有 · `◐` 部分 · `✗` 无 · `—` 不适用。

### 7.1 G 全局品牌 / 设计系统

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| G-01 | App 图标：1024 无 alpha；Light/Dark/Tinted 三变体（B 目标） | B §7.2 `:271-278` | 黑耳机纸底单张 ✅（无三变体） | ✗ 空 | C-07/Q4 |
| G-02 | LaunchScreen：与 Splash 首帧同图同纸底（固定浅色）；无 0.47s 纯黑 | A `Info.plist:27-36`、`LaunchScreen.storyboard`；B §2/§6.1 | ✅ storyboard | ✗ 空 `UILaunchScreen` | C-06/Q3 |
| G-03 | 开屏：冷启动一次、可跳过、回前台不重播、Reduce Motion、不白屏；形态/时长见 Q3 | B §0/§2/§6.1；D FR-APP-001/D-10 | ✅ 静态 1.26s | ✗ 无 | C-06/Q3 |
| G-04 | 浅色纸墨朱砂：纸 `#FAF8F3`、纸浮 `#FFFDF8`、朱砂 `#B03A2E`、墨字语义色 | B §3.1；D D-12/NFR-UI-005；C README `:87` | ✅ | ⚠ 青绿/白卡 | C-04/Q1 |
| G-05 | 暗色纸墨朱砂：`#0E0D0B/#1B1916/#FF8A76` | 同上 | ✅ | ✅ | 保持 |
| G-06 | 语义色角色：label/secondary/tertiary/separator/red/green/orange；朱砂永不表错；危险/删除用 systemRed | B §3.2 `:71-83` | ✅ 基本（错误/成功/警告用系统色；设置清空用 destructive 角色） | ◐ 仅 7 个 Palette role（无独立 red/green/orange）；失败文字用 secondaryText；**清空/确认清空用主色胶囊**（`SettingsCapsuleButton` / `SettingsConfirmOverlay:341-349` 的 `accentFill`），非 systemRed | Q1 改回朱砂后，主色清空按钮会变成朱砂红 → 与「朱砂不表错误」冲突；建议把删除/清空类改 systemRed（或加 destructive token） |
| G-07 | 系统语义字体 + Dynamic Type；禁止 `Font.system(size:)`；AX5 不截断/不重叠；播放页 AX 信息优先 | B §4 `:105-130`；D NFR-UI-002 | ✅ `FontRole` 语义 | ⚠ 17 固定字号；无 relativeTo/dynamicTypeSize | C-05/Q7 |
| G-08 | 字体角色表：大标题 34/区块 20/歌名 17/副行 15/元数据 13/播放歌名 22/歌手 20/歌词 22/歌词其他 17/全屏 28/识曲 28/时间 13 等宽 | B §4 `:107-123` | ◐ 语义近似（播放歌名 `.title` 28、歌手 `.title3` 20、当前歌词 `.title2` 22） | ◐ 20/13/16/20/24/11 等，另成一套 | C-05/C-14/C-15 |
| G-09 | 圆角：列表封面 8、卡片 12、头图 16、播放页封面 20（iPad 24）、胶囊、Sheet 系统 | B §5.1 `:138-146` | 8/12/16/20（播放页实际 22、Sheet 20） | 12/16（播放页 16） | C-15 |
| G-10 | 间距 4 基数：页边 16（iPad 20/24）、行内 12、网格 8/16、区块 28、行高 ≥44、歌曲行 60 | B §5.2 `:150-157` | 4/8/12/16/24/28/32；页边 16；行 72 | 4/8/12/16/24；无 28/32；行≈44+padding | C-15 |
| G-11 | 行/封面：歌曲行 60、封面 48、圆角 8 | B §4/§5.1；C `:92` | 72 / 52 / 8 | 44（`DiscoverListControls:8`）/ radius 12 | C-15 |
| G-12 | 材质：Tab 纸底、MiniPlayer（B `.regularMaterial` / A `paperElevated`）、播放页（B gradient+material / A blur）、Sheet 系统 | B §5.3 `:161-169` | 仅纸色+blur；无 Material | 纯色；无 Material/blur | C-18/Q2 |
| G-13 | 分隔线：0.5pt hairline / 10% 墨（Tab 顶线 `.08`） | B §3.2/§5.3；A `JZTabBar:127-132` | ✅ | ◐ 依赖系统 List/自绘 | 低 |
| G-14 | SF Symbols 唯一来源 + 映射表；Tab 发现 `house`、收藏 `heart`、识曲 `waveform`、下载 `arrow.down.circle`、设置 `gearshape`；选中实心 | B §7.1 `:238-269`；A `AppRouter:32-51` | ✅ | ◐ 发现=`sparkles`；无 filled 切换 | C-02 |
| G-15 | 每页五态：空/加载/有数据/失败/权限（网络） | B §1.5 `:27`、§10 `:334`；D 分散 | ◐ 不统一 | ◐ 发现/搜索/歌词/识曲/下载有；设置/关于/收藏空态等无统一 | C-19/Q13 |
| G-16 | 命中区 ≥44pt；颜色不单独承载语义；正文 4.5:1、控件 3:1；两外观+增强对比度 | B §8 `:284-297`；D NFR-UI-003 | ✅ 44 常量；VO 较全 | ⚠ 40pt 多处；Tab 选中仅颜色；accent 文字 3.79/4.05 | C-20/Q13 |
| G-17 | 明/暗两套 + 默认跟随系统；不做多主题 | B §3.1；D FR-SET-002/NFR-UI-005 | ✅ 跟随系统 | ✅ 跟随系统 | 改浅色后保持 |
| G-18 | 品牌资产：印章/毛笔题字/书法体（仅图片资产） | B §2 `:49-50`、§7.2 | ✗ 无（只有耳机标） | ✗ 无 | C-07/Q7/Q14 |
| G-19 | 「一点朱砂」每屏至多一处实心朱砂；朱砂不表错误 | B §1.3 `:25`、§3.2 `:83` | ◐ 基本 | ◐ 浅色为绿（Q1 后重评） | Q1 |
| G-20 | 错误/失败文案面向普通人、带下一步；无内部术语 | D FR-MULTI-007；B §1.5 | ◐ | ✅ 已审计（`v3-M8-error-copy-audit.md`） | 保持 |

### 7.2 FB 全局反馈与动效

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| FB-01 | 全局按压缩放 0.95 / 压暗 0.78；普通按钮最短可见 160ms；减少动效改压暗/淡入 | B §6.1 `:185` | ✅ 63 `.press` + 12 `.pressSubtle` | ✗ 仅主按钮 0.82/0.14；125 plain | C-11/Q8 |
| FB-02 | 列表行亮带：初宽 0.52→1（0.16s），alpha 0.18（0.10s），淡出 0.17s，清除 0.36s | B §6.1 `:185`（数值旧）；A `PressTiming` | ✅ 17 处 | ✗ | C-11/Q8 |
| FB-03 | 点歌动作延后（A 0.30s；B 写 0.22s），保证高亮先铺满 | B §6.1；A `RowTap` | ✅ 0.30s | ✗ | C-11 |
| FB-04 | 触觉表：播放/切歌/收藏/切 Tab/识曲开始·成功·警告·错误/点歌词/刷新/下载开始；行·卡片不给 | B §6.2 `:198-212`；A `Haptics` | ✅ 11 种 51 事件（+3 prepare）；下载开始 success、完成无；行不给 | ✗ 0 | C-12/Q9 |
| FB-05 | Tab：选中胶囊 `matchedGeometryEffect` 滑动 + 文字淡入 + 图标实心 + bounce + 触觉 | B §6.1 `:179`；A `JZTabBar` | ✅（0.33/0.88） | ✗ | C-02/C-13 |
| FB-06 | Tab 内容：首进淡入（0.22）+ 已访问交叉淡变（0.26/0.94） | B §6.1；A `RootTabView` | ✅ | ✗ | C-22 |
| FB-07 | 进播放页转场：A 全屏上滑；B zoom（iOS18）/sheet；C 全屏 | B §6.1 `:180`；A `fullScreenCover` | ◐ 仅系统上滑 | ◐ 仅系统上滑 | 可选升级 zoom；Q8 |
| FB-08 | 封面↔歌词：spring + 交叉淡变 + 轻缩放（A 0.34/0.90；B 0.42/0.86） | B §6.1 `:181`；A `panelSwap` | ✅ | ✗ `if` 硬切 | C-13/Q8 |
| FB-09 | 歌词行推进/自动滚动：spring 位移 + 当前行字重色过渡 | B §6.1 `:182`；A `lyricAdvance` 0.28 | ✅ | ◐ easeInOut 滚动；无字重过渡 | C-13 |
| FB-10 | 逐字染色 linear 0.14s | B §6.1 `:183`；A 140ms + 30fps TimelineView | ✅ | ◐ 位置染色无补间；tick 0.5s（`PlaybackPolicies:22`）→ 视觉跳变 | C-13 |
| FB-11 | 收藏心跳 `.bouncy(0.26)` + 图标 replace/bounce + 触觉 | B §6.1/§6.2；A | ✅ | ✗ | C-11/C-12 |
| FB-12 | 下载完成：行内收起 + `.snappy` 图标 + success 触觉；失败 error | B §6.1/§6.2；A `stateChange`/`DownloadFlow:243` | ◐ 无完成/失败触觉；只有下单开始 `success`；无行内收起动画（推断） | ✗ | C-12/C-13 |
| FB-13 | 识曲三拍：听（涟漪+24 条+倒计时）/认（雷达）/果（0.55 脉冲+图标变勾+结果卡 0.42 入场）；失败抖 3 下；触觉 | B §6.1/§6.3；A `RecognizeStage` | ✅ | ◐ 三拍有；结果卡入场/图标 replace/触觉无 | C-13/Q9 |
| FB-14 | 无源/提示反馈：A Toast；B 禁自绘 Toast→内联/alert/底部短暂条；D 失败可见 | B §1/§6.1；D NFR-REL-001 | A `ToastView`（收藏提示等） | E 内联失败 + 顶部 `linkNotice` | C-19 |
| FB-15 | Reduce Motion 全场景：关缩放/位移→淡变/直跳；开屏 0.65s 静态；Tab 胶囊不滑；识曲去循环；5 主流程走查 | B §6.1 `:194`；D NFR-UI-004 | ◐ 8 文件 12 处（开屏无） | ◐ 4 文件（Banner/侧栏/识曲/歌词） | C-20/Q13 |
| FB-16 | MiniPlayer 出现/消失/展开过渡 | A `miniPlayer` 0.34 | ✅ | ✗ | 低 |
| FB-17 | 定位当前播放：滚动 + 高亮（收藏/搜索） | D FR-SRCH-013/FAV-002；A `listLocate` | ✅ | ◐ 收藏有；搜索未做 | FR-SRCH-013 未开始 |
| FB-18 | 图标状态切换用 replace/bounce（播放/暂停、模式、收藏、音量） | A `symbolEffect` | ✅ | ✗ | C-13 |

### 7.3 NAV 导航 / 外壳

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| NAV-01 | 5 Tab＝发现/收藏/识曲/下载/设置；任意两 Tab ≤1 次点击 | D D-11/FR-APP-002 | ✅ | ✅ | C-01 |
| NAV-02 | 底栏 58pt 纸底 + 0.5pt `.08` 顶线 + 10% 朱砂选中胶囊 + 选中才显示文字 + 实心图标 | B §5.3/§6.1；A `JZTabBar` | ✅ | ✗ 文字常显/纯换色；缺胶囊；底栏不 `ignoresSafeArea`（底部安全区断层） | C-02 |
| NAV-03 | 底栏图标映射（house/heart/waveform/down/gear） | B §7.1；A `AppRouter` | ✅ | ◐ 发现 sparkles | C-02 |
| NAV-04 | 下载 Tab 进行中角标（>99 显示 99+） | D FR-APP-007；A `JZTabBar:107-125` | ✅ | ✗ | C-02 |
| NAV-05 | 底栏 VO：「我的收藏」、`isSelected`、`xxLarge` 上限 | B §6.3；A `JZTabBar:39,82-84` | ✅ | ✗ | C-20 |
| NAV-06 | Tab 保活（滚动/输入/列表状态不丢）；首进建页不预热 | D FR-003/FR-009；A `RootTabView` | ✅ | ✗ switch 重建 | C-22/Q13 |
| NAV-07 | MiniPlayer：封面/歌名/歌手/进度 + 收藏/上一首/播放/下一首；圆角 12；高 56 | D FR-APP-005；A/B（C 仅示意：只有播放键） | ✅ 4 键 + 底部进度线 | ◐ 缺上一首；无圆角卡 | C-23 |
| NAV-08 | 全屏播放页 `fullScreenCover`；⌄/下滑关闭；不改 Tab 状态 | D §4.1 `:314`；A `NowPlayingView:280-298` | ✅ 自定义下拉关闭（`PlayerDismissRules`） | ◐ 仅 ⌄；**无下滑关闭**（`PlayerScreen` 无 `DragGesture`） | 补下拉关闭（A 有、需求 §4.1 写「点 ⌄ 或下滑关闭」）；P-14 |
| NAV-09 | 发现页 ☰ 侧栏：仅助眠入口、无占位；可遮罩/左滑关 | D FR-SLEEP-001/FR-APP-010；A/C | ✅ | ✅ `SidebarOverlay` | 保持；iPad 入口见 Q6 |
| NAV-10 | 发现页顶部搜索胶囊 → 搜索页；搜索不做 Tab | D-11；A/C | ✅ | ✅ | 保持 |
| NAV-11 | iPad 壳：侧栏 5 目的地 + 两栏 + 常驻播放条 + 横竖屏/分屏/键盘 | D-19/FR-IPAD/NFR-UI-006；C P1–P4 | ✗（底栏 700） | ✗ | C-03/Q6 |

### 7.4 D 发现 / S 搜索（只列与观感/交互对齐相关）

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| D-01 | 发现 10 模块顺序（搜索→Banner→歌手→最近→我的歌单→最新→酷我→网易→B 站→广场） | D-09；C | ✅ | ✅（我的歌单未接） | 保持 |
| D-02 | Banner 轮播：自动/手势/页码/空失败隐藏；Reduce Motion 不自动 | FR-HOME-002；B §1.5 | ✅ | ✅（`BannerAutoAdvance`/`reduceMotion`） | 保持 |
| D-03 | 模块骨架/失败行+重试/旧内容+提示；不造假；首帧无骨架 | FR-HOME-002/003/005 | ◐ | ✅ | 保持 |
| D-04 | 下拉刷新不闪白/不清空；失败保留旧内容+提示 | FR-HOME-004 | ✅ | ✅（真机；手势未自动化） | 保持 |
| D-05 | 卡片与横滑尺寸（Banner/歌手/最近/新歌/广场/榜单） | B/A/C | 一套 | 一套（发现页） | 10/20 对账 |
| D-06 | 列表页统一骨架：头图/计数行/播放全部/随机/本页搜索/定位/心形/空匹配；点行=整列 | FR-PLAY-003/004；B；C | ✅ | ◐ `DiscoverListScaffold` 复用 | 20 对账 |
| S-01 | 搜索入口/自动聚焦/**自绘搜索栏（非 `.searchable`，为焦点/联想框下展开）**/历史胶囊 20 条/清空/点胶囊重搜 | FR-SRCH-006/008/015；C | ✅ 自绘栏 | ✅ `SearchHeader` | 保持；B 的 `.searchable` 不适用（§2.16 #28） |
| S-02 | 联想 300ms 防抖、框下展开、不顶滑落；键盘全程 | FR-SRCH-006/015 | ✅ | ✅ | 保持 |
| S-03 | 四档范围分段控件（综合/歌名/歌手/专辑） | FR-SRCH-004 | ✅ | ✅ | 保持 |
| S-04 | 平台状态行：文字+条数+暂无/超时；无彩色点；可点看耗时与错误 | B §3.3；FR-SRCH-003 | ✅（文字+条数；可点未确认） | ◐ 纯文本；无点开详情 | 部分 |
| S-05 | 结果行：封面/歌名/歌手/平台胶囊/时长/心形/无源置灰「暂无音源」/已隐藏 N 首 | B §2/§3.3；FR-SRCH-010/012 | ✅ | ◐ 心形有；无源置灰/隐藏无 | FR-SRCH-012 未开始 |
| S-06 | 未提交不出空态；输入中/无结果/失败/加载更多到底 | FR-SRCH-007/011 | ✅ | ✅ | 保持 |
| S-07 | 搜索页定位当前播放 + 不在列表提示 | FR-SRCH-013 | ✅ | ✗ | 未开始（C） |

### 7.5 P 播放页 / 歌词

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| P-01 | 播放页视觉方向（沉浸/纸面/光晕） | 见 C-08 | 深色沉浸 | 浅色纸面 + 大留白 | Q2 |
| P-02 | 封面尺寸/圆角/阴影/背景 | A `:439-444`；B §5.1/§5.3；C | 22 圆角/≤380/阴影/blur46 | 320/16/无阴影/无背景层 | C-08/C-15 |
| P-03 | 歌名/歌手/收藏（标题最多 2 行；歌手可点进搜索；心形朱砂+心跳） | B §4；FR-SRCH-014；A | 歌名 28/歌手 20/心形朱砂 | 歌名 20（1 行）/歌手 13/心形 accent | C-14/C-15/Q1 |
| P-04 | 进度条：拖动中只预览、松手才 seek；时间等宽；可访问可调 | FR-PLAY-001；B §8 | 自绘白条 + 12pt 圆点；VO adjustable + 上下滑调 | 系统 Slider（原生可调）+ 时间；拖动预览有（`dragProgress`）；时间未用等宽数字（`ProgressPane.swift:25-35`） | 功能对齐；视觉随 Q2；等宽数字可补 |
| P-05 | 传输控制：模式（图标+文字+触觉）、上一首、播放/暂停、下一首、队列；白圆 64pt 主键 | FR-PLAY-002/017；A | ✅ | ◐ 模式仅顶栏文字；队列在底部胶囊 | C-10/C-13 |
| P-06 | 快捷行：收藏/下载/歌词/音源（带文字）+ 音源行 + 状态行 + 播放列表 | A `:889-906`；B/IA | ✅ | ◐ 分散在标题旁/更多/底部胶囊；无音源行/状态行 | C-10 |
| P-07 | 封面↔歌词手势 + 返回键 + 提示 | C-09 | 双击 + 提示 + 快捷按钮 | 单击 + 「封面」键 | Q5 |
| P-08 | 歌词：当前行强调/逐字、非当前降透明、行距、三档字号 | B §4；FR-LYR-004/011；C-14 | 22/17/45%/行距 3/三档 | 16-24/accent/0.6/无行距/固定三档 | Q10/Q7 |
| P-09 | 歌词偏移（慢/归零/快）+ 偏移显示 + 来源/对齐比例 + 字号入口 | FR-LYR-005/010/011 | ✅ 偏移三键 | ✅ 偏移三键+来源+字号 | 保持（加 Q10 排版） |
| P-10 | 歌词三态（加载/暂无+原因/失败+重试） | FR-LYR-007 | ✅ | ✅ | 保持 |
| P-11 | 心动理由条 + 不感兴趣（仅心动） | FR-HB-001/005 | ✅ | ✅ | 保持 |
| P-12 | ⋯ 更多菜单（分享/下载/音源/重新解析/歌手/不感兴趣） | FR-PLAY-017；A `moreMenu` | ✅ | ✅ `MoreMenu` | 保持 |
| P-13 | 全屏歌词/沉浸模式 | B §4 `:120`（全屏歌词 `.title`）；C 有歌词页（页内替换，非独立全屏模式） | 仅封面↔歌词（无独立全屏） | 仅封面↔歌词 | B 的「全屏歌词」未落码；登记 |
| P-14 | 播放页下滑关闭（拖动跟手 + 预测速度阈值） | D §4.1 `:314`（点 ⌄ 或下滑关闭）；A `NowPlayingView:280-298`、`PlayerDismissRules` | ✅ 自定义 DragGesture | ✗ 仅 ⌄，`fullScreenCover` 不会自带下滑关闭 | 补；低风险 |

### 7.6 L 收藏 / W 下载 / R 识曲 / Z 助眠 / T 设置 / X 弹层

| 编号 | 对齐要素（应然） | 依据 | A 旧版实际 | E v3 现状 | 备注 |
|---|---|---|---|---|---|
| L-01 | 收藏页头图/首数/播放全部/随机/本页搜索/定位/空态引导；点行整列 | FR-FAV-002/004；C | ✅ | ✅ | 保持 |
| L-02 | 心形朱砂 + 心跳 + 触觉，四处一致（播放页/搜索/MiniPlayer/收藏页） | FR-FAV-001；B §6；A | ✅ | ◐ 一致；青绿+无动效/触觉 | Q1/Q8/Q9 |
| L-03 | 疑似重复复核：合并（留音质好）/不是同一首/撤销上一次 | FR-FAV-003 | ✅ | ✗ | 未开始（S/M9） |
| L-04 | 最近播放：上限 50、整页、清空、发现页横滑入口 | FR-FAV-004/FR-HOME-013 | ✅ | ✅ | 保持 |
| W-01 | 下载页：头图（首数/体积/路径）+ 播放全部/随机 + 三组 + 搜索 + 歌手筛选 + 5 管理动作 | FR-DL-008；C | ✅ | ✅ | 保持 |
| W-02 | 下载行：进度仅下载中/左滑取消·删除·重试/失败原因/文件丢失 | FR-DL-009/012/015 | ✅ | ✅ | 保持 |
| W-03 | 下载音质弹层（三档 + 只有低档先问）；四入口同一套 | FR-DL-001/002 | ✅ | ✅ | 保持 |
| W-04 | 保存位置/未解决清单/存储自检/导入/元数据编辑/批量写回 | FR-DL-011/014/LIB-003/004/007/DATA-004 | ✅ | ✅ | 保持 |
| R-01 | 识曲舞台三拍 + 单按钮/倒计时/时长菜单/取消 + 错误文案 + 最近识过 + 其它版本 | FR-REC-001/004/006/009；B §6.3 | ✅ | ◐ 舞台有；触觉/结果卡入场/图标 replace 缺 | C-13/Q9 |
| R-02 | 结果卡=将播放那条（歌名/歌手/专辑/封面/徽标/依据/播放键/其它版本） | FR-REC-006/007/008 | ✅ | ✅ | 保持 |
| R-03 | 识曲历史 50、可播、可清空；设置双入口 | FR-REC-010/FAV-006 | ✅ | ✅ | 保持 |
| Z-01 | 助眠：分类/网格/混音/单层音量/定时 15-90+自定义/30s 淡出/预设/下载/互斥/断网提示 | FR-SLEEP-001~008；D-20 | ✅（84 音/8 类） | ✅（M7-S3） | 保持 |
| Z-02 | 助眠视觉/触觉（旧版 `SleepView` 的触觉与视觉） | A `SleepView`（多处 Haptics/视觉） | ✅ | ✗ 触觉不继承；Palette | `FR-TRACE:506`；Q9/Q14 |
| T-01 | 设置 11 组（外观/播放/存储/歌单/心动/歌词/播放缓存/识曲/下载/数据/关于）；分组；原生控件（旧版 `Form`） | FR-SET-001；B §1.2/§2；C | ✅ `Form` + Section | ✅ 11 组；自绘卡片（`ScrollView` 分组）非 `Form`；Toggle/Slider 仍原生；确认用自绘遮罩 | 视觉上与「系统控件优先」有偏差；20-v3 已登记；是否改回 Form 由 Q14 |
| T-02 | 外观三档（跟随系统/浅/深）立即生效、重启保留 | FR-SET-002；Q1 | ✅ 朱砂 | ◐ 功能好；浅色青绿 | Q1 |
| T-03 | 歌词字号/缓存/播放缓存/数据清理/心动滑杆/下载开关/存储/关于/诊断 | FR-SET-003~011 | ✅ | ✅ | 保持 |
| T-04 | 9 项下线开关不出现；无备份/同步/多档案；无引导页 | FR-SET-012/014/MULTI-005 | ✅ | ✅ | 保持 |
| T-05 | 设置歌单组不出现占位/未实现入口 | FR-APP-010 | — | ⚠「歌单导入功能上线后可用」 | D-i/Q13 |
| X-01 | 队列弹层（当前/即将播放/不感兴趣/点播） | FR-PLAY-003/017/HB-005；C 弹层 | ✅ | ✅ `QueueSheet` | 保持 |
| X-02 | 音源详情弹层（后端/容器/实测码率/体积/解析方式/身份结论；无直链） | FR-SRC-010；C 弹层 | ✅ | ✅ `SourceSheet` | 保持 |
| X-03 | 更多/下载音质/保存位置/导出诊断/重复复核弹层 | C 6 弹层；FR-FAV-003/FR-MULTI-004 | ✅（重复复核有） | ◐ 缺重复复核 | L-03 |
| X-04 | 提示：内联状态行 / alert / 短暂底部提示；不用自绘 Toast | B §1/§6.1；D P3 | ◐ 仍有 Toast | ◐ 内联 + 顶部条 | C-19 |
| X-05 | 确认弹窗（删除/清空/二次确认；危险态） | FR-DL-009/SET-007/DATA-004 | ✅ | ✅ | 保持 |
| X-06 | 空/加载/失败/离线/骨架五态覆盖 | B §1.5；D 分散 | ◐ | ◐ | C-19/Q13 |

### 7.7 O 旧版独有 / v3 新增（登记，不丢）

| 编号 | 内容 | 依据 | 处理建议 |
|---|---|---|---|
| O-01 | 旧版有、v3 无（UI/UX）：App 图标/LaunchScreen/开屏/底栏胶囊+角标+触觉+`isSelected`/Tab 保活/MiniPlayer 上一首/全局按压+行亮带/点歌延迟/收藏心跳/下载开始触觉/播放页深色沉浸+下滑关闭/双击/非当前歌词 45%（对比 E 60%）/全屏歌词（B 目标） | 见 §5 | 逐项按 Q1–Q14 拍板；不是全部都要恢复（如 45% 不建议照抄） |
| O-02 | 旧版有/需求有、v3 无（功能型 UI）：无源置灰+已隐藏 N 首（FR-SRCH-012）/搜索定位（FR-SRCH-013）/疑似重复复核（FR-FAV-003） | FR-TRACE `:40,:162,:316` | 已登记未开始；是否与 UI 对齐同轮做由 lead/老板定 |
| O-03 | v3 新增（不能丢，只登记）：下载底部两胶囊/统一下载浮层四入口/深链提示条/关于页四项+导出诊断/错误文案审计/侧栏抽屉（M7-S3）/识曲新舞台/发现页 S2 模块/助眠新 UI | v3 代码；FR-TRACE | 对齐时保留；视觉改版也要保测试标识与流程 |
| O-04 | **不要照 B 旧稿补的「伪旧版」**：搜索/资料库 Tab、长按菜单、左滑收藏、iPad 底栏（针对新决策）、三拍 1.72s、印章 AppIcon、0.55s 长按、22% 亮带、`regularMaterial` MiniPlayer、zoom 转场 | §2.16 | 除非老板明确要「回到 11 月设计」；否则按 A 实际 + D |

---

## 8 待老板拍板的问题（按影响排序）

> 先说明：**已拍板的不重问**——D-11（5 Tab）、D-19（iPad 侧栏两栏）、D-12（纸墨朱砂）、D-09（10 模块）、D-20（助眠进 V1）、D-23（不做备份/同步）、不做引导（FR-MULTI-005）、iPhone 锁竖屏（§7.1 C2）。下面问的是「**怎么落地 / v3 现在不对的要不要改 / 未决的选哪个**」。
> 每个问题给：选项（推荐在前）→ 理由 → 代价/影响面 → 关联冲突。**Q1–Q4 是最高影响；Q1/Q4/Q5 成本最低，可先定。**

| # | 问题 | 选项（推荐在前） | 推荐理由 | 代价 / 影响面 | 关联 |
|---|---|---|---|---|---|
| **Q1** | **浅色主题**：v3 浅色现在是青绿 `#338C7A` + 白卡 + 黑字；旧版/设计/原型/需求都是朱砂 + 纸。改不改？ | **A. 改回旧版纸墨朱砂**（`#FAF8F3/#FFFDF8/#B03A2E` + 语义墨字；暗色不变；清空/删除按钮改 systemRed）<br>B. 保留青绿，只把「纸墨朱砂」从需求/文档里改掉<br>C. 折中（朱砂只做按钮，其余青绿）——不推荐 | 四方一致（A/B/C/D）；旧版实物+真机截图；青绿让收藏心/播放键/Tab/开关全变绿，且 accent 作文字 3.79–4.05:1 < 4.5；`FR-TRACE:247` 已写「纸墨朱砂」；恢复朱砂后必须同步清空/删除类按钮改红，否则朱砂表错 | **低**：改 `AppearancePolicies` + `AppearanceThemeTests` 锁值/对比度门槛 + `SettingsCapsuleButton`/`SettingsConfirmOverlay` 改 systemRed + 重拍设置/发现/播放/收藏截图；不碰底层 | C-04/C-21；`AppearancePolicies:48-56`；截图 `m5set-11-appearance-light.png` |
| **Q2** | **播放页视觉方向**：旧版实际=深色沉浸；原型/v3=浅色纸面；设计=封面光晕材质。以谁为准？ | **A. 旧版深色沉浸为底**（黑/深色 + 封面模糊或取色光晕 + 白字 + 白圆 64pt 播放键 + 22 圆角/阴影；恢复四快捷键+音源行+模式文字；保留 v3 测试标识）<br>B. 原型浅色纸面（但需补信息密度/层次，不能大留白）<br>C. 设计总纲「封面取色 gradient + material」<br>D. 混合（封面态深色沉浸、歌词态浅纸） | 老板原话「播放页 UI 还是垃圾、没对齐原版 UI」；旧版是他日常看的；设计原则「播放页是唯一允许重的地方」；C 从未落码 | **中高**：改 `PlayerScreen/CoverPane/LyricsPane/ControlPane/ProgressPane` + 播放页 UI 用例/截图；歌词对比度、暗色一致性、MiniPlayer→播放页转场一起验 | C-08/C-10；`NowPlayingView:303-319,1105-1123`；`m4-04-player-cover-plain.png`；`ios-player.jpg` |
| **Q3** | **开屏形态/时长/启动图**：旧版 v2.4.234 实际是静态耳机标 1.26s；设计总纲三拍有 1.46/1.52/1.72 三个数；原型未定；v3 两层皆无。 | **A. 恢复三拍动画（曲线取旧版 `SplashTimeline`；时长请在 1.46 / 1.5 / 1.72 中定一个）+ 固定浅色纸底 + LaunchScreen 与首帧同图 + Reduce Motion 0.65s + 冷启动一次 + 点即跳过**<br>B. 完全照旧版实际：静态耳机标 1.26s + LaunchScreen 同图 + 固定浅色<br>C. 保持无开屏（只补 LaunchScreen 纸底+图标，避免 0.47s 黑屏） | A 同时回应「开屏动画没有」与旧版资产；B 最省且「对齐原版」；C 只治白屏/黑屏不治「没动画」 | **中**：新增 Splash 代码 + `LaunchMark/LaunchPaper/LaunchMarkSolid` 资产 + 故事板；真机录屏逐帧验（旧 0.47s 教训）；旧 `SelfTest` 的 SplashTimeline 断言需同步；时长写回 D-10 | C-06；`SplashView/SplashTimeline`；`Info.plist:27-36`；`LaunchScreen.storyboard` |
| **Q4** | **App 图标**：旧版实物=黑耳机纸底；设计总纲=朱砂印章「音」；v3=空。用哪个？要不要 iOS 18 三变体？ | **A. 旧版耳机标**（1024 无 alpha + 至少 Light；Dark/Tinted 可选）<br>B. 设计总纲朱砂印章「音」（同步开屏/LaunchScreen/关于品牌）<br>C. 折中：耳机为 App 图标，印章只作品牌图形（空态/关于） | 旧版实物+开屏/LaunchScreen 同源；老板肌肉记忆；原型「音」印只是品牌，不是图标；B 的印章与旧版开屏三拍/静态耳机全冲突 | **低**：放 `AppIcon.png` + 改 Contents.json；若做三变体再加两张；B 需重画并同步开屏 | C-07；`AppIcon.appiconset`；`1a5f1e02`；`IOS-UI-DESIGN:271-278` |
| **Q5** | **封面↔歌词手势**：旧版双击；原型/v3 单击；需求未锁。 | **A. 单击**（+ 保留歌词页「封面」键；可选提示）<br>B. 双击（+「双击封面看歌词」提示 + 保留「封面」键兜底） | 旧 IA 的无障碍理由（双击对 VO 用户不友好）；C/E 已实现；少一次误触；需求 README 也建议单击 | **低**：1 处手势 + 1 条 UI 测试 +（若 B）提示文案 | C-09；`CoverPane:43`；`NowPlayingView:446-456`；`IOS-IA:354` |
| **Q6** | **iPad**：D-19 已拍板侧栏两栏+常驻+横屏+分屏+键盘，v3 未做（M8-2 下一轮）；旧版实际是底栏+700 单列；原型的 iPad 助眠放在发现页月亮（≠ FR-SLEEP-001 侧栏）。怎么排？ | **A. 按 D-19 在 M8-2 做**；UI 对齐先做手机；点行按 D-22（整列起播+右栏详情）；助眠保留侧栏入口+发现月亮均可<br>B. 先做手机 UI 对齐，iPad 推迟到 V1.1（需改 D-19/V1 门）<br>C. 放弃 D-19，iPad 照旧版底栏 700 单列（推翻 12-12 需求问答 Q10 的拍板，不推荐） | D-19 是老板拍板；`work/m8-ipad-recon.md:21` 已列 4 个待拍板；v3 已放开 iPad 横屏却无布局，越晚越像 bug | **中高**：M8-2 8–11 人日 + iPad 模拟器/真机 + G-11 + 键盘用例 | C-03；`需求:677-689,981`；`v3-M8-plan:13-14,217-219`；`m8-ipad-recon:21,43` |
| **Q7** | **字体/动态字体**：v3 17 个固定字号，不支持 Dynamic Type；旧版语义字体；需求 NFR-UI-002 要求语义 + AX5。改不改？书法体/题字要不要？ | **A. 改成语义/相对字号角色**（保留 `Typography` API，内部 `.system(size:relativeTo:)` 或语义 `Font`；歌词三档「跟随系统」真跟系统；补 AX5 走查）<br>B. 保留固定字号，改用需求/验收豁免（需书面改 NFR-UI-002）<br>书法体：**不做**（A 无资产）/要做另开 | A 恢复旧版已有能力；NFR-UI-002 是 S 级但 G-1 不查；不做 AX5 的话老人/大字用户会退步 | **中**：改 `DesignTokens/Typography/LyricType` + 可能 20 处布局（行高/换行）；AX5 截图走查；G12 规则升级（令牌内也要相对字号） | C-05/C-14/C-20；`DesignTokens:18-40`；`Tokens:136-148`；`IOS-UI-DESIGN:105-130` |
| **Q8** | **动效/点击反馈范围**：旧版有一整套（Tab 胶囊、按压/行亮带、收藏心跳、封面↔歌词、识曲结果卡、开屏、zoom 未做）；v3 只有识曲三拍。V1 前做哪些？ | **A. 先做 7 项高感知**：①Tab 胶囊+内容淡变 ②全局按压缩放+行亮带（+点歌延迟 0.30s）③收藏心跳 ④封面↔歌词 spring ⑤识曲结果卡入场+图标 replace ⑥开屏（Q3）⑦Tab 触觉/角标（Q9）<br>B. 只做 ①–③ + 开屏<br>C. 全部恢复含 zoom/转场<br>**长按 0.55s 不恢复**（12-07 已下线）；高亮用 A 的 18% `Color.primary` 还是 22% 亮色请一并说 | 老板抱怨「点击特效没有、动画也没加」；A 的参数现成；7 项覆盖最高感知；C 的 zoom 需 iOS 18 且 A 未做，性价比低 | **中高**：改共享 ButtonStyle/行组件/Tab/播放页/收藏/识曲/开屏；波及全 App，建议独立片 + 回归 107 条 UI + 录屏 | C-11/C-13；§2.6；`Tokens:67-116`；`PressTiming`；`JZTabBar` |
| **Q9** | **触觉**：旧版 11 种 / 51 处事件（+3 prepare）；v3 0 处（`FR-TRACE:506` 已认「不继承」）；设计总纲 12 行；需求 0 条款。恢复多少？ | **A. 恢复旧版 11 种**（播放/切歌/收藏/切 Tab/识曲开始·成功·警告·错误/点歌词 seek/下拉刷新/下载**开始**）；行/卡片仍不给<br>B. 只恢复关键 5 种（播放/切歌/收藏/Tab/识曲结果）<br>C. 全部不给（需接受与旧版手感不同）<br>另需定：①下载开始保持 A 的 `success` 还是改 B 的 `.light`；②要不要补 B 的「下载完成 success / 失败 error」触觉（A 无） | 触觉是旧版「手感」的一部分；成本低；行不给符合老板「要亮不要震」；A 的参数现成；下载触觉 A/B 口径不同需明确 | **低**：新 `Haptics` + 约 20 处调用 + 真机手感走查（模拟器无触觉） | C-12；`Haptics.swift`；`FR-TRACE:506`；`IOS-UI-DESIGN:198-212`；`DownloadFlow:243` |
| **Q10** | **歌词排版**：非当前行透明度 A 45% / B 55% / C 55% / E 60%；当前行 A 22 白 / C 22 ink+朱砂逐字 / E 16–24 accent；三档字号。怎么定？ | **A. B 的规格**：当前 22 bold、非当前 17、**55%**（两外观核 4.5:1）、行距 4、逐字 140ms；三档跟随系统；当前行颜色随 Q2/Q1（深色白/浅色朱砂）<br>B. 照旧版 45%（暗色可，浅色要重核对比）<br>C. 保留 E 的 60% 与 16–24 | B 的 55% 有对比度理由；统一后 C-14 四套值收敛；三档真跟系统（Q7） | **低中**：改 `LyricsPane` 字体/透明度/行距 + 对比度测试；影响歌词截图 | C-14；`IOS-UI-DESIGN:119`；`NowPlayingView:1609`；`index:221`；`LyricsPane:139-145,313` |
| **Q11** | **列表长按菜单/左滑**：旧版实际没有（仅下载/导入左滑）；旧 IA 写了；需求已裁「不新增」；v3 有 3 个 `contextMenu`（搜索/收藏/下载）与下载左滑。 | **A. 按需求：不新增长按菜单/列表左滑；保留下载/导入左滑；v3 已有 3 个 contextMenu 保留并登记**<br>B. 恢复旧 IA 的长按/左滑（需改需求 + 补按压缩放） | 需求 D §4.1/附录 A.2 已裁；旧版实际没有；重新加是「新增功能」，违反 §1.5 不新增能力 | **0–低**：A 无需改动；B 需改需求+多处行组件+回归 | C-17；`需求:315,1186`；`README:101` |
| **Q12** | **原型 v1 是否作为布局基准**：README 待评审、动效只示意、只覆主路径；架构却称已评审、v3 已按它铺开。 | **A. 逐条评审后「追认+局部改」**：重点勾 01 发现、04/05 播放页（是否 Q2-A）、06/07、09 下载、18 设置、P1–P4 iPad<br>B. 追认现状原型为布局基准（仅作书面追认）<br>C. 原型只作参考：布局以旧版/需求重定（返工大） | 原型是 12-12 草案，但已影响 v3 5 个页面；把它当待批稿可以最低成本纠偏；避免「未批先建」继续 | **低（若只追认）/中高（若推翻播放页/iPad 布局）** | C-16；`README:8,93,102,123-127`；架构 `:4,:12,:1570` |
| **Q13** | **验收门与排片**：V1 12 门无视觉/图标/开屏/动效/无障碍门；架构 §12 无 UI 片；R13 把走查推给「实现阶段」。是否加门/插片？ | **A. 新增 6 道 UI 门**（§4.2：设计令牌/图标·开屏/动效·反馈/无障碍/视觉走查/出包资源）+ **单开一个 UI 对齐片**（先手机：Q1–Q5/Q7–Q10/Q14；iPad 留 M8-2）；补 FR-TRACE 的 FR-APP/NFR-UI 行；把 FR-APP-003/005/007 一并修<br>B. 只加门、UI 改动并入 M8-2/M9<br>C. 都不加，只按老板肉眼验收（不推荐：`需求:64` 自己就不接受「看着没问题」） | 没有门，改完无法判 PASS；G12 绿/UI 用例绿当前都≠视觉达标；`FR-APP-001` 等 M 级无判据；`需求:64` 要求观感/手感有「谁/设备/怎么判」 | **中**：写门/走查清单/截图基线/证据包/裁判；占 1 个片期（UI 片）+ 回归；占位行/保活在片里一并处理 | §4；`需求:64,1040-1051`；`FR-TRACE:484,506,560`；架构 `:1527-1538,:1570` |
| **Q14** | **「旧版基准」总口径与旧材料取舍**：是否同意 §5.7 的「A 视觉身份 + D 已拍板 + C 参考 + A 手感参数；不照抄 B 旧稿」？旧尺寸（行 60 vs 72、封面 48 vs 52、播放封面 20 vs 22）、旧截图（猜你喜欢/旧设置）、`regularMaterial` 等怎么处理？ | **A. 同意 §5.7**：颜色/图标/字体/播放页/开屏/手感以 A 实际 + D 为准；尺寸取 B 规格（行 60/封面 48/圆角 8-12-16-20）并让 v3 12/16 收敛；不强制 material；旧截图（`ios-discover.jpg`/`ios-settings.jpg`）弃用，旧播放页截图保留作 Q2 佐证<br>B. 尺寸照旧版（72/52/22）<br>C. 尺寸照 v3 现状（44/16/320）不调 | 旧版尺寸是「旧版观感」的一部分，但 B/C 更紧凑、v3 已 44；必须选一套，避免四套并存；旧截图已有过期内容（猜你喜欢/旧设置），不能当基准 | **低中**：尺寸/圆角统一要回归列表页；旧材料标注弃用是文档动作 | C-15/C-18/C-23；§2.16；§5.7 |

**建议的最小拍板闭环（如果老板只想先定 5 个）**：**Q1（主题）+ Q2（播放页）+ Q3（开屏）+ Q4（图标）+ Q8（动效/点击反馈范围）**。这 5 个定了，UI 对齐的主观感就定了；其余（Q5/Q7/Q9/Q10/Q14）可在落码前逐项补签，Q6/Q11/Q12/Q13 是排期与口径问题。

**建议拍板后立刻回写的文档**（避免再漂移）：① 需求：D-10 填最终开屏时长/形态；FR-APP-005 补/删上一首（推荐补）；FR-APP-009 判据澄清；新增 App 图标/开屏/按压/触觉/动效条款（或 NFR-UI 扩充），`FR-TRACE` 补 FR-APP-001/002/003/005/006/007/009 与 NFR-UI-001~006 行；② `IOS-UI-DESIGN.md`：标注已作废的旧稿（印章图标、三拍 1.72/1.52/1.46、长按 0.55、iPad 底栏、旧 5 Tab、系统 TabView），或直接标记「历史设计稿，以 v2.4.234 实际为准」；③ 原型 README：记录评审结论；④ `v3-M8-plan` / 新 UI 片计划：写「允许改/不许动/影响面」与判据；⑤ `FR-TRACE:247` 更正「纸墨朱砂」表述；⑥ 架构 `:4/:12/:1570` 更正「原型已评审/已定」的说法。

---

## 9 未覆盖 / 不确定（诚实边界）

**本轮没做**：未构建、未安装、未跑模拟器/真机、未联网；未做逐页视觉走查（v3 各页当前观感以代码+已有证据截图判断）；未逐条对账 `10-old-ui.md`（旧版全量）与 `20-v3-ui.md`（v3 全量）——它们由并行子任务产出，合并与编号统一由 lead 做；未逐条读 `IOS-PRODUCT-FIXES.md`（145KB，只按关键词核对触觉/按压/开屏/图标历史）、`IOS-DISCOVER/DOWNLOADS/SETTINGS/SYSTEM/PLAYBACK/LYRICS/RECOGNIZE` 等模块文档（页面细节归 10-old 清单；本文件只取与设计/口径相关部分）；未细看 `docs/ios/mockups/{square-artists*,new-songs-v1,*}` 与 `docs/design/2026-11-27-guess-style-mock.png`。

**推断项（未实测，勿写成已发生）**：
1. v3 空 `UILaunchScreen` → 启动屏退回系统默认、可能重现 0.47s 纯黑/白闪（**推断**；旧版 0.47s 是旧版实测记录）。
2. v3 空 `AppIcon.appiconset` → 真机显示空白/默认图标（**推断**；未在真机看图标）。
3. v3 固定字号 → Dynamic Type 不放大（**推断**；由 `Font.system(size:)` 语义推出，未开 AX5 实测）。
4. v3 浅色 accent 作文字对比不足（**计算** 3.79/4.05；未用 Accessibility Inspector 实测）。
5. v3 iPad 横屏布局拉伸（**推断**；plist 放开四向但只有手机底栏壳，未真机看）。
6. v3 浅色青绿来源受调研文档/自行选色影响（**推断**；`f9bfe50a` 无说明）。
7. 旧版开屏 ≈1.26s 为代码读数（0.72+0.54；未用录屏逐帧量）；旧版新机、旧机启动差异未计。
8. 旧版按压/亮带/触觉为代码读数（未测手感；旧真机未重跑）。
9. 原型未评审为「无评审记录」推出（可能线下口头评审未留档 → 若有，请老板补一句结论）。
10. `FR-TRACE`/计划文档行号随回填可能移动；本文件基于 2026-12-20 工作树（M8-S1r2 自动段完成、人工段待机主）。

**旧材料本身的限制**：
- `docs/images/screens/ios-discover.jpg`（有猜你喜欢）、`ios-settings.jpg`（旧设置）**早于 v2.4.234**；`ios-player.jpg` 与当前代码吻合；旧版 v2.4.234 真机完整截图未在本次重新采集（由 40-visual 任务补）。
- `IOS-PRODUCT-FIXES.md` 的很多轮次描述（如 `.press` 0.94/0.72、`rowPress` 10% 高亮、长按亮区）是历史版本；**当前代码为准**（`.press` 0.95/0.78、TapFlash 0.18、无长按）。
- 设计总纲/旧 IA/FEATURE-PARITY 的「旧文档」中仍有有效条目（无障碍、五态、部分布局），不可一概丢弃，也不能整本照抄。

**与 brief 口径的差异（已按证据纠正，供 lead 留意）**：
- brief 写旧版「v2.4.231 前后」→ 实际冻结源码 **v2.4.234 / build 412**。
- 若按设计总纲/旧 mockup 预期「旧版有开屏动画、图标是印章」→ 实际 **v2.4.234 开屏静态、图标耳机**；三拍与印章是 11 月设计稿（brief 只要求核对，未预设这点）。
- 「FR-APP-001 悬空」是对的，但**不是只有它**：同批 7 条 FR-APP + 全部 NFR-UI 无行。

---

## 10 引用过的关键文件

**共同口径 / 任务**
- `docs/dev/ui-align-research/00-brief.md`（§1–§6）
- `docs/dev/ui-align-research/30-spec-conflicts.md`（本文件）

**旧设计总纲 / 旧 IA / 打磨 / 迁移 / mockups**
- `docs/ios/IOS-UI-DESIGN.md`（`:3,:11-15,:21-36,:42-53,:61-99,:105-130,:138-169,:177-194,:198-212,:214-232,:240-278,:284-297,:303-328,:334-340`）
- `docs/ios/IOS-IA-SCREENS.md`（`:3-9,:31-62,:214,:262-275,:317-382,:515,:542,:617-625`）
- `docs/ios/IOS-FEATURE-PARITY.md`（`:3-5,:13-18,:24-28`）
- `docs/ios/IOS-POLISH.md`（`:3,:8-22,:26-35,:39-45,:60-68`）
- `docs/ios/IOS-TRACE-REDLINES.md`（浏览，未直接引用）
- `docs/ios/mockups/{00-05*.png,mockups.html,motion-rework.html,motion-rework.png,splash-frames.png,splash-icon-v1.html,press-timing.png}`
- `docs/design/UI设计文档.md`（`:3-5,:11,:22-29,:41-70`；D-12 的「调研文档」）

**原型 v1**
- `docs/design/2026-12-12-原型/README.md`（`:3-12,:16-27,:61-68,:85-93,:99-104,:110-117,:123-127,:146-148`）
- `docs/design/2026-12-12-原型/index.html`（`:13-24,:219-229,:539-547,:1624-1696,:1906,:2097`）
- `docs/design/2026-12-12-原型/shots/{01-discover,04-player-cover,05-player-lyrics,17-ipad-discover}.png`

**需求 / 追溯**
- `docs/requirements/2026-12-12-iOS重写-需求文档.md`（`:64,:145,:284-316,:409-424,:430-443,:445-463,:486-518,:524-546,:554-566,:597-617,:623-636,:673-689,:720-795,:817-825,:897-914,:942-950,:965-986,:1003-1028,:1040-1051,:1121-1127,:1138-1140,:1186,:1214-1234,:1303-1308`）
- `docs/requirements/FR-TRACE.md`（`:31-44,:121-131,:160-168,:186-198,:246-259,:276,:316,:337-350,:475-480,:484,:506,:523-524,:535,:560`）
- `docs/requirements/TRACE-EXEMPT.txt`（`:7-11`）

**架构 / 计划 / 勘察**
- `docs/design/2026-12-13-架构设计/iOS重写-架构设计.md`（`:4,:12,:175,:312-313,:355-367,:376-403,:1265-1292,:1522-1540,:1570,:1673-1682,:1704-1706`）
- `docs/dev/v3-M8-plan.md`（`:3-6,:13-14,:20,:200,:215-219`）
- `docs/dev/v3-M5-plan.md`（`:30-33,:139-140` S4-2 纸墨朱砂声明）
- `docs/dev/v3-M5-S4-device-checklist.md`（`:30-31` B1/B2 只验可读）
- `docs/decisions/2026-12-13-重写落地四项拍板.md`（`:12-17`）
- `work/m8-ipad-recon.md`（`:3,:12-21,:43`）

**旧版代码（只读）**
- `ios/FROZEN.md`；`ios/JZMusicHelper.xcodeproj/project.pbxproj:1018,1027,1032`
- `ios/JZMusicHelper/JZMusicHelperApp.swift:76-95,136-139`
- `ios/JZMusicHelper/Info.plist:27-36,37-40`
- `ios/JZMusicHelper/LaunchScreen.storyboard:12-45`
- `ios/JZMusicHelper/Assets.xcassets/{AppIcon.appiconset/AppIcon.png,AccentColor,Paper,PaperElevated,LaunchPaper,LaunchInk}`
- `ios/JZMusicHelper/Services/AppRouter.swift:17-61,119-134`
- `ios/JZMusicHelper/Services/SplashTimeline.swift:53-124,150-168,243-245`
- `ios/JZMusicHelper/Services/LayoutRules.swift:37-70,455-500`
- `ios/JZMusicHelper/Services/ScrollTouchPolicy.swift:29`
- `ios/JZMusicHelper/Views/SplashView.swift:28-110,127-141`
- `ios/JZMusicHelper/Views/Tokens.swift:16-117,136-158`
- `ios/JZMusicHelper/Views/Haptics.swift:11-90`
- `ios/JZMusicHelper/Views/JZTabBar.swift:16-144`
- `ios/JZMusicHelper/Views/RootTabView.swift:37,56-81,161-188,227-245,261-289`
- `ios/JZMusicHelper/Views/MiniPlayerBar.swift:45-115`
- `ios/JZMusicHelper/Views/Components.swift:99-202,557-599,610-738,757-834`
- `ios/JZMusicHelper/Views/NowPlayingView.swift:208-210,280-298,303-319,436-458,889-906,936-990,1016-1123,1157-1185,1306-1385,1551-1638`
- `ios/JZMusicHelper/Services/DownloadFlow.swift:235-249`（下载开始 `Haptics.success`）
- `ios/JZMusicHelper/Views/RecognizeStage.swift:23-83,124-285`；`ios/JZMusicHelper/Services/RecognizeMotion.swift:18-156`
- `ios/JZMusicHelper/Views/ReadableWidth.swift:8-26`
- `ios/JZMusicHelper/Views/{DownloadsTabView.swift:503,527,1792；DiscoverView.swift；SettingsView.swift；SleepView.swift}`（按行引用）
- `ios/SelfTest/main.swift:3761-3882`（SplashTimeline 断言）

**v3 代码 / 闸 / 证据**
- `ios-v3/App/Version.xcconfig:1-2`；`ios-v3/App/Resources/Info.plist:38-50`
- `ios-v3/App/Resources/Assets.xcassets/AppIcon.appiconset/Contents.json`；`AccentColor.colorset/Contents.json`
- `ios-v3/App/JZMusicApp.swift:13-72`；`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj:514,533`
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/AppearancePolicies.swift:43-96`
- `ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/AppearanceThemeTests.swift:29-71,83-87`
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/RecognizeMotionPolicies.swift:9-42`
- `ios-v3/Packages/JZMusicUI/Sources/JZUI/{DesignTokens.swift:5-70,ButtonStyles.swift:3-30,JZTabBar.swift:15-46,ListStyle.swift:1-10}`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/{AppTab.swift:3-37,RootShellView.swift:70-137,152-231,RootViewModel.swift:22-41,SidebarOverlay.swift:15-140}`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/{CoverPane.swift:32-47,PlayerScreen.swift:26-151,ControlPane.swift:13-82,ProgressPane.swift:15-85,LyricsPane.swift:105-212,214-314,MiniPlayerBar.swift:25-138}`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Library/{SongRow.swift:49-97,128-130,FavoriteButton.swift:17-29}`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Recognize/{RecognizeStage.swift:71-93,137-246,275-280,RecognizeResultCard.swift}`
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Settings/SettingsSectionStorage.swift:87-88`；`SettingsSectionDownloadsData.swift:148,168`；`SettingsSupportViews.swift:296-360`（主色清空/确认清空）
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/PlaybackPolicies.swift:22`（位置 tick 0.5s）
- `ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Search/{SearchScreen.swift:135,153,SearchModel.swift:44,197}`
- `ios-v3/UITests/JZMusicHelperUITests.swift:4-16`；`ios-v3/UITests/PlayerUITests.swift:24-107`
- `tools/gates/g12_design_tokens.py:2-10,36-51,54-74`；`tools/gates/g12_design_tokens_test.py:2`
- `evidence/v3-M5/device/settings/b1/m5set-11-appearance-light.png`（浅色青绿 + 歌单占位行）
- `evidence/v3-M4/device/lyrics/m4-04-player-cover-plain.png`（浅色纸面播放页）
- `docs/images/screens/ios-player.jpg`（旧版深色沉浸/双击提示）；`ios-discover.jpg`、`ios-settings.jpg`（过期旧截图）

**git 记录（只读）**
- `920af8e2` 设计稿；`1a5f1e02` 换耳机图标；`b5e84ee5` 开屏三拍；`11d1c776` 短按 0.12s/0.22s；`5a983383` 1.72→1.52s；`6e707409` 开屏柔化；`27f583d3` 下线长按；`72d3e99a` 开屏真静态；`6fbc0304` 启动图 return storyboard；`f9bfe50a` M5-S4 浅色青绿；`36902ffc` M0（原型的唯一提交）
