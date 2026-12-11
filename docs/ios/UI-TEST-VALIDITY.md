# 模拟器走查「有效性」证据（2026-12-12 二轮）

> 老板问题：「测试确实有效吗？有没有真的模拟用户？」
> 结论：**有效，而且现在有硬闸兜底**。这份文件只放证据，不放结论性形容词。

## 一、旧套件的三个漏洞（实测，不是推测）

| # | 漏洞 | 证据 |
|---|---|---|
| 1 | **软闸**：UI 测试失败只打 `::warning::`，job 照样绿 | run 445 / 446 / 448 的 `模拟器截图（证据）` job 都是 success，实际用例 5 过 / 2 skip / 3 败、2 过 / 2 skip / 6 败、9 过 1 败 |
| 2 | **弱断言**：10 条里 7 条的主判据是 `app.state == .runningForeground`（= App 没崩） | 旧 `JZMusicHelperUITests.swift`：暂停/下一首/队列/歌词/收藏/主题都是「if 元素存在就点」，不检查结果 |
| 3 | **跳过即放行**：搜索拿不到结果时 `throw XCTSkip`，搜索坏了会变成「跳过」而不是红 | 旧 test03/test04/test05/test10 的 `guard ... else { throw XCTSkip }` |

## 二、本轮改法

1. **10 条用例逐条补「用户看得见的结果」断言**（映射见第四节）；拿不到结果一律 `XCTFail`，不再 skip。
2. **新增硬闸** `tools/ios/uitest_gate.py`：10 条必须都真跑、全 passed、0 跳过、`** TEST SUCCEEDED **`、退出码 0，否则 job 红。
3. **闸自己也有考试** `uitest_gate_test.py`：8 个样本（全过=绿；一条失败、一条跳过、少一条、多一条、TEST FAILED、退出码非 0、空日志=红），CI 的 `logic tests` job 里跑。
4. CI：软 warning 改硬闸；`timeout-minutes` 25→40；artifact 失败也上传；证据提交 `cp -R`（原来碰到 `crashlogs/` 目录必红，main 证据停在 run 444）；`concurrency` 按 ref 拆分；iOS 包版本号改从 iOS 工程读（不再读 Android）。

## 三、有效性证据

### 1. 变异对照（最硬的一条）

只改一个用户可见行为，其余同一份代码：

- **run 469**（分支 `ci/ui-gate-mutation`，head `a500b3e`：`player.nextTrack()` 改成空操作）：test04 红，报
  `XCTAssertNotEqual failed: ("1 晴天，周杰伦") is equal to ("1 晴天，周杰伦") - 点了「下一首」，队列当前项没变`
- **run 468**（同一份测试，`player.nextTrack()` 正常）：test04 PASS。
- `git diff 0ec6215 a500b3e -- ios` 只有 `NowPlayingView.swift` 去掉 `player.nextTrack()`，测试代码相同。

→ 这条断言不是摆设：它抓的正是「按钮点了没反应」这类用户可见 bug；旧 test04 对同一处只有 `if next.exists { tap; shot }`，永远不会红。

**边界：这条对照只证明 test04；run 469 还多了一条 test05「找不到搜索框」（偶发，与变异无关），不是干净的单变量运行。**
其余 9 条的「能红」靠下面的历史红记录和 458/461/463/466 的连续红。

### 2. 硬闸真的会红（同一轮里连续验证）

| run | 结果 | 闸 |
|---|---|---|
| 458 | 4 条用例失败（5 条 XCTAssert 报错） | `UI 测试闸` step failure，job 红（旧版这里是 success） |
| 461 | 3 条用例红（test03/test05/test06） | 闸 failure |
| 463 | 8/10（test03/test05 红） | 闸 failure |
| 466 | 9/10（只有 test05 红） | 闸 failure |
| 468 | **10/10 绿、0 跳过** | 闸 PASS（`✅ UI 测试闸通过：10/10 真跑，0 失败，0 跳过`） |
| 472（main） | **10/10 绿、0 跳过** | 闸 PASS；同 run 的 build-ipa、logic-tests、证据提交全部 success |

### 3. 历史红→绿（这套用例真抓过真 bug）

| run | 结果 | 抓到了什么 |
|---|---|---|
| 444 | 6 过 4 败 | 自定义 TabBar / 元素找不到 |
| 445 | 5 过 / 2 skip / 3 败 | 首次崩溃 |
| 446 | 2 过 / 2 skip / 6 败 | 8 份 `.ips` 同一条栈 → `DownloadManager` 字典并发崩溃（真 bug，已修 + R15 闸） |
| 448 | 9 过 1 败 | 看歌词按钮 scroll-to-visible |
| 449 | 10/10 | — |
| 452 | UI 用例 10/10 | 但 job 在「把证据提交回仓库」step 红（`cp` 碰到 `crashlogs/` 目录），整 run 结论 failure |

### 4. 确实是「模拟用户」，不是接口自测

每条用例都：`app.launch()` 真启动 → 点 Tab（坐标点，模拟手指）→ 输入框真敲字 → 回车提交 →
点列表行 → 播放页点播放/暂停/下一首 → 上滑、Home 键、回前台 → 点侧边栏遮罩关闭。
每步截图：run 468 的 `simulator-shots` artifact 共 **40 个文件** = 34 张 UI 截图 + 启动/首页 2 张手动截图 + 1 段 `03-record.mp4` + 3 个系统日志（`.ips`，TypeToSiriWidgetExtension，不是 App 崩溃）；run 472 是 **41 个** = 34 UI + 2 手动 + 1 mp4 + 4 个 `.ips`（其中 `…175216.000.ips` 是同一时间戳副本）。

## 四、10 条用例 ↔ 边界/评测映射

| 用例 | 断言的用户可见结果 | 对应边界 |
|---|---|---|
| test01LaunchAndAllTabs | 启动出现 TabBar、默认「发现」选中；五个 Tab 点了选中态都切过去 | I01 / I02 / I16 |
| test02ScrollEveryTab | 五个 Tab 各上滑两次后 TabBar 还在、选中态不丢 | I02 / I17 |
| test03EmptySearch | 搜「晴天」→ 切「歌手」范围（0 条）→ 出现「没有找到…」 | I12 |
| test04SearchPlayPauseNext | 结果行有时长；点行进播放页且歌名=点中的歌；暂停/继续按钮文案真的翻转；下一首后队列当前项前进且播放页跟着换；歌词页有词或无词有原因、不卡转圈；收起后 TabBar 回来 | I03 / I04 / I05 / I06 / I11 / I14 |
| test05FavoriteRoundTrip | 收藏后「N 首」+1 且收藏页有这首；取消后数量回到原值、空态回来 | I07 |
| test06SettingsAppearance | 深/浅/跟随三态点了就选中；车载开关值真的切换 | I09 / I18(E) |
| test07RapidTabSwitches | 3 轮快速切 Tab 不崩、停在发现、发现页内容回来 | I10 |
| test08BackgroundResume | Home→回前台后 TabBar 还在、仍在发现 | I11 |
| test09Sidebar | 侧边栏打开能看到菜单；点遮罩后不可点（关掉） | E22 |
| test10MiniPlayer | 收起播放页出现迷你条且歌名正确；点回播放页不串歌 | E26 |

## 五、新断言第一次跑红时的判因（6 条，全是测试侧问题，已修）

| 用例 | 红的信息 | 判因 | 修法 |
|---|---|---|---|
| test03（首轮） | 空搜索没出现「没有找到」 | ① `staticTexts.containing(...)` 找的是「包含某后代的元素」，staticText 没有后代；② 截图显示 `zzzzzzzz` 真能搜到 lofi 歌《ZzZzZzZz》，根本不是空结果 | 改 `.matching(...)` |
| test03（二轮） | 换随机词仍无「没有找到」 | 截图显示网易对无匹配关键词会回一批无关热歌（《演员》×9），搜索页根本到不了 0 条 | 改走「歌手」范围：没有歌手叫「晴天」→ 确定性 0 条 |
| test05（首轮） | 收藏页点行没打开播放页 | 切走的搜索页里同名的行还在层级里，`exists` 为真但不可点 | 行必须 `isHittable` |
| test05（二轮） | 取消收藏后收藏页还留着《晴天》 | 截图显示收藏页已经空了，匹配到的是**底部迷你播放条的标题「晴天」** | 行必须符合「歌名，歌手，m:ss」的 label 格式 |
| test06 | 车载开关点了没变化（当前值 1） | Form 里开关的可访问元素覆盖整行，点中心落在标题文字上，不切换 | 点开关本体（右侧 0.92） |
| test09 | 侧边栏没有关掉 | 面板是 `offset` 移出屏幕，视图还在层级里，`exists` 恒为真 | 改判 `isHittable` |

→ 这 6 条恰好证明新断言会真红，而且红得能定位到具体原因；没有一条是 App 功能坏。
另外：歌词截图现在等 2 秒再截，排除转场残留。图底部那行极淡的字是**下一行歌词**（「为你翘课的那一天」）被 `LyricsPane` 的底部渐隐 `lyricsFade` 压淡（`NowPlayingView.swift:1384` 用 mask、`:1420` 定义渐变），属于滚动淡出效果，不是 UI 坏。

## 六、仍未覆盖（诚实清单）

- 评测集里没有机器断言的：E05 联想位置、E10 进度拖动、E14 收藏播放全部（队列长度）、E15 下载页、E16 下载筛选、E21 识曲、E23 睡眠、E24 歌手页、E25 歌单广场、E27 元数据编辑、E28 下载 sheet。
- 变异对照只覆盖 test04；其余 9 条没有逐条变异，只有历史红 + 连续红记录。
- 真机交互（左滑、高亮扩散、滚动惯性、键盘、吸顶、广场切换）仍未验；模拟器盖不到。
- 视觉判据只做「截图存在 + 抽查」；逐张像素对比不在本机能力内（无 Xcode），由人签。

## 七、怎么复跑

```bash
# 闸的考试（8 个样本，几秒）
python3 tools/ios/uitest_gate_test.py

# 拿一份 xcodebuild 日志跑闸（0 = 过）
python3 tools/ios/uitest_gate.py build/uitest.log 0

# CI 里看结果：run 的「模拟器截图（证据）」job →「UI 测试闸」step 会打印 10 行 PASS/FAIL
```
