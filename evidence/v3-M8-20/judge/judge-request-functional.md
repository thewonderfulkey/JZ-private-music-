# 功能裁判请求（最终候选 v2.5.20 / build 23 / r36）

> 你是**功能裁判**（站在老板角度找反例；只读，不改产品/证据，只写你的判决文件）。
> 规范见 `tools/dev/judge-v3.md` §功能裁判。判据只来自**需求文档与老板原话/发布群录屏**，不采用产出方自写的实现判据。
> 前一轮（M8-19 r32/r35 候选）你的前同事判 FAIL（R5 收藏页 AX 丢标识、R7 证据缺口），修正后最终候选为 2.5.20 (23) / r36（round2）。

## 本轮用户原话与录屏（M8-20 / T60）

- 老板 2026-12-28 23:34 原话：「我的收藏是很完美的！在图标进行缩放的时候无论我什么时候点击搜索都很顺畅，但是下载tab我在点击搜索的时候会给我卡一下，且不会显示图标，我想要让下载tab在进行搜索操作的时候和在我的收藏tab进行搜索时变得一样，很顺畅，点击搜索后不用隐藏图标，直接搜即可」
- 群录屏：`tools/notify/inbox/12-28_233349_1125733595.mov.mov`（2026-12-28 23:33:49，30.77s，540×1168@30fps）：收藏页 t=6/12/18 点搜索时大标题+心形卡+按钮行保留；下载页 t=25s 点搜索后大标题/头图卡（含图标）/操作行全部消失只剩搜索框，t=27s 键盘收起才恢复。
- 需求：`docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4）；计划 `docs/dev/v3-M8-20-plan.md`。M8-19 需求：`docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`（R1–R7）。

## 你要核对的点（可读 diff、源码、测试、CI、真机截图/录屏）

先复述用户路径，再逐环找反例：

1. **T60 下载页搜索对齐收藏页（核心）**
   - 对照 `DownloadsScreen.swift` 的 `DownloadHeaderContainer` 与 `FavoritesScreen.swift` 的 `FavoritesHeaderContainer`：下载页是否已删除 `if !focus.wrappedValue`（旧 M8-7 #6 折叠口径）？头图卡/操作行现在是否无条件渲染？`@FocusState` 是否只用于 `.focused` / `.onSubmit` / 定位与离开清焦点，不再控制头部显隐？有没有加定时器/动画/阈值去“掩盖”卡顿（症状掩盖=FAIL）？
   - 真机 r36 证据：`evidence/v3-M8-20/device/`：`r36-01-downloads-expanded.png` vs `r36-02-search-focused-expanded.png`（键盘弹出，大标题/头图卡含向下箭头/播放全部/随机/定位仍在）；`r36-03-search-typed-a.png`（输入时头部仍在）；`r36-04b-after-outside-tap.png`（按 `a` 过滤后头部仍在）；`r36-05-mid-scroll.png`（收缩中间态）→ `r36-06-search-focused-mid.png`（中间态点搜索头部保持）；`r36-07-compact.png`（紧凑）→ `r36-08-search-focused-compact.png`（紧凑态点搜索紧凑头/图标/按钮仍在）；`r36-09-restored-top.png`（回顶恢复）；`r36-10/11-favorites-*.png`（收藏页对照）；`r36-t60-downloads-search.mp4` + `contact.jpg`（逐帧显示搜索聚焦前后头部不消失）；`install-r36-sign.log`（23:54:28 Installation succeed）。
   - 用户路径“在图标进行缩放的时候无论我什么时候点击搜索”是否真的覆盖：展开态、收缩中间态、紧凑态都点了搜索并保留头部（截图如上）；有没有在键盘弹出后头部跳到别的状态/消失？
   - 卡顿是否只靠“看起来不卡”声称？核对源码结构（焦点变化不再卸载整块头部/上方布局高度不再突变）、UI 用例（`DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`：点搜索→键盘→头图/按钮仍在→`screen.downloads` 唯一→输入 `beat` 仍筛出 Yesterday→头部仍在）与 CI：UI #64（run 52329198664，head 6f58b89c）15 tests / 13 通过、2 failures（旧搜索过滤用例在头部保留+键盘下等结果行被挤出可视区；新用例初始加载中 AX scroll-to-visible 超时）→ 测试-only cab98faf 只改这 2 条（坐标点搜索 + 收键盘后断言，产品未改）→ UI #67（run 52342436304，head cab98faf，scope 2 方法）2 tests / 0 failures / TEST SUCCEEDED（#65 runner 取消、#66 改增量取消）。合计 DownloadsUITests 15/15 在当前产品上通过。若认为“搜索点击逐帧时延未量测”是缺口，请判断是 residual 还是 must_fix 并说明影响（不是 UI 滚动逐帧）。
   - **回归**：头部滚动收缩（展开/中间/紧凑/回顶）、搜索过滤、无匹配态、定位、多选/删除、导入入口/ImportSheet、提交回车收键盘、点键盘外收键盘、离开下载页清焦点是否都保留？`DownloadsScreen` 搜索过滤/`pruneSelectionToVisible` 未改；`DownloadSearchRow` 仍 `.focused(focus)` + `.onSubmit`；全局 `jzKeyboardDismissOnTapOutside` 仍在。
2. **M8-19 已交付内容在 r36 中是否仍成立（承接）**
   - T54 头部滚动收缩共享化：共享 `HeaderScrollCollapseState/Observer/HeaderCollapseTextBlock` + 240pt ease-out + 每帧只重算头部；下载/发现 8 页/收藏页全覆盖；真机 r32 证据 `evidence/v3-M8-19/device/r32-*.png`（r36 只改收藏页 AX + 下载页搜索焦点，r32 真机截图对头部收缩仍有效——核对 `git diff e9faaa70..6f58b89c -- ios-v3` 只有 `FavoritesScreen.swift` AX 两态 + `DownloadsScreen.swift`/`DownloadHeader.swift` 搜索聚焦 + `Version.xcconfig` 吗？测试/工具变更列出）。
   - R5 修复：收藏页收起后 `screen.favorites` 唯一（`1637fe5c`，两态 AX）；G36 锚点/红例 15 条 R15/T54；UI #63（4 tests/0 failures，含 `testFavoritesHeaderKeepsPageIdentifierWhenCollapsed`）；真机 r36 `r36-11-favorites-search-focused.png` 可见收藏页大标题/心形卡/按钮行保留。
   - T55 导入：产品未改 `DocumentPickerLive(asCopy:true)` / 导入入口 / `ImportSheet`；r33 diag 仅一次性分支 `5f535d15` 未合并；老板选 B 记录在需求 §6；r36 真机库 680 首/25GB 完好（截图 `我的下载 680 首 45小时31分 25GB`）。
3. **判据来源 / 症状掩盖**：判据是否只来自老板原话/录屏/需求 R1–R4？有没有把已知问题（iOS 17、歌手页/已导入歌单/最新单曲未拍真机、asCopy:true 等待、逐帧时延未量测、UI 未全量）写成已验？有没有改动不允许改的（收藏页/共享状态/导入/播放/搜索/网络引擎/旧线 `ios/`）？
4. **文档/仓库展示（辅助）**：README/QUICKSTART/RELEASE/CHANGELOG 的版本 2.5.20 (23)、r36 IPA 名/大小/sha、产品提交 6f58b89c、verify #68、UI #67/#64/#63、fast-ipa #36、audit 16/16 是否与证据一致；git diff 是否与声明一致；有没有夸大“丝滑/完美”而无证据。

如认为存在必须修的问题写 `must_fix`；仅记录性说明写 `notes`。

## 输出

只写 `evidence/v3-M8-20/judge/verdict-functional-round2.json`（UTF-8 JSON）：

```json
{"role":"functional","round":"v3-M8-19+M8-20-final","verdict":"PASS|FAIL","must_fix":["..."],"criteria":{"R1":"PASS|FAIL|未验","R2":"...","R3":"...","R4":"..."},"m8_19_carried":{"R1":"PASS","R2":"PASS","R3":"PASS","R4":"PASS","R5":"PASS","R6":"PASS","R7":"PASS"},"notes":["..."]}
```

并在最终回答里原样给出该 JSON。不要修改其它文件。
