# v3-M8-6 交付口径（2026-12-21/22；r103 → r104 → r105 → r106 → r107 → r108 → r109 → r110 → r111 → r112 → r113 → r114 → r115 → r116）

> **状态：已交付（新独立裁判最终 PASS；最终包已发 IPA 群）**——r106 149 3 失败 → r107 149 2 失败 → r108 logic 偶发 → r109 149 1 条 Downloads 辅助红 + ipa 取消 → r110 logic 偶发 + 编译错误 → r111 149 失败 2 条测试辅助 → r112 149 失败 2 条测试辅助（`revealRow` 去回顶回归、Bilibili 底部第三次竞态）→ r113 只改 UITests（revealRow 恢复回顶 + Bilibili 底部 `scrollToBilibiliBottom`、退役 `scrollFromTopToHittable`），gates/logic/ipa 绿但 **149 失败 1 条**（`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`：慢 runner 下 1.2s 准备窗口不足）→ r114 只改 SleepUITests 延迟（1200→6000），gates/logic/ipa 绿但 **149 失败 1 条**（`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`：`openBilibiliPage` 停稳后仍读底部 `viewAll` 的 `isHittable`/`stableFrame`，第 2357 行 frame 抛快照异常）→ r115 只改 `openBilibiliPage`（全程只读 `exists` + 停稳后 tap），gates/logic/ipa 绿但 **149 失败 2 条**（`DiscoverUITests.testNeteaseSubRowFailureRetries`、`DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`：`scrollToHomeElement` 返回后懒加载 section 被回收；r114 的 Bilibili 用例与 r113 的 Sleep 用例在该轮通过）→ r116 只改 UITests（`scrollToHomeElement` 扫到后统一再滚 2 小步 + 停 1.2s（`settleHomeTarget`）、新增 `homeElement` 回顶重扫；5 处同模式调用点改用；该 run 多次 rerun：attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；最终 run_attempt 6 四绿：gates/logic 于 attempt 4 成功、ipa 于 attempt 5 成功、simulator 于 attempt 6 成功）→ **r116 run `51026584918` 最终 run_attempt 6 四绿**：gates/logic/ipa/simulator 全 success，`Executed 149 tests, with 0 failures`、0 skipped、`TEST SUCCEEDED`；r116 IPA **6,594,293 B** / `cbcc9ae6…` / audit 16/16；可执行文件 `D78A8ADD…` 同 r106；归档见 `ci/r116/`。**新独立裁判已最终 PASS；最终包已发 IPA 群（见发送记录）。**
> 产品 commit：r116（只改 UITests；应用代码与 r106 `7526070c` 相同；r115=`50493f64`、r114=`5f783a05`、r113=`8e182e94`、r112=`4c80fa96`、r111=`6dce7c96`、r110=`2250941c`、r109=`01c4931f`、r108=`9a0584de`、r107=`8e8070b4`、r105=`97b2c690`、r104=`d7e1fb37`、r103=`78c41ae9`）；基线 `812304d2`；`v2.5.3 (5)`。
> 老板 18:11 豁免已因 20:44 重新接手机而撤回：r106 真机复验 + 清理已执行；剩余未验见下。

## 结论（闭合后回填）

- 已交付：r116 run 四绿 + 149/0/0 + 新独立裁判最终 PASS；最终包已发 IPA 群并 `lark_fetch` 复核（见发送记录）。

> **提交对应**：CI run `51026584918` 对应 head `56e24528`（r116；该 run 多次 rerun，attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；最终 run_attempt 6 四绿：gates/logic 于 attempt 4 成功、ipa 于 attempt 5 成功、simulator 于 attempt 6 成功（UI 20:11:24–22:20:55）；attempts 1–6 见 `ci/r116/attempts/`）；`a041e356` 在 r107 之前、产品树相同；最终 evidence/docs commit 不改产品树；产品树与 `56e24528`/`50493f64`/`5f783a05`/`8e182e94`/r106 `7526070c` 相同。

## 允许改 / 未动

**允许改**：`ios-v3/**`（UI/Features、JZCore/JZDomain/JZNetwork/JZPlatform/JZAudio、App 接线、UITests）、`tools/**`（闸/验证脚本/适配器测试 runner/phone_tool）、`docs/**`、`evidence/**`。
**未动**：旧版 `ios/`（冻结只读；CI 旧线冻结+自检通过）；旧版数据文件（`downloads.json` 688、`favorites.json` 252、`recent_songs.json` 50、`my_playlists.json` 733、`search_history.json` 20，清理前后 sha256 全同）；旧 688 个音频文件（r106 清理后 688；r113 起 `Download/Music` **887** = 旧 688 + 用户新增 199，均未动）；不引入第二套搜索/取流/队列/身份/封面/歌单引擎；不登录、不碰 cookie。

## 已验（有证据）

1. **真机核心闭环（r103）**：一次「打开」导入 2 首（`import.log`：`picker.callback 2 → acquire.ok ×2 → import.done imported=2 dup=0 fail=0`）；旧网易歌单 733 迁移；QQ 102 / 酷我 329 / 酷狗 83 真机导入；发现页无月亮/侧栏入口；搜索联想/历史/收键盘/四家状态行；封面 A/B（r102 占位 vs 本包全有图）；旧数据 5 JSON 哈希不变；心形不播行；点行整列/队列来源。
2. **r105 真机（暴露回归）**：N1 整屏成立（顶部 y=100 `(53,81,115)` vs r103 `(0,0,0)`；底部 `(20,27,35)` vs `(0,0,0)`）；N2 路径成立（`保存位置 › JZ 音乐 › Download/Music`）；但顶栏 chevron/更多 + 快捷行收藏/音源**出屏**（r103 A/B 正常）。
3. **r106–r116 自动验**：本机 `verify.sh` 29 闸+29 考（G33 R1–R9；41 红+1 绿+1 skip；锚点 46；562 文件）；1659/0；14 适配器/0；runner 自检；`✅ 判据全过`。CI r116 `51026584918`（多次 rerun；**最终 run_attempt 6**；gates/logic attempt 4、ipa attempt 5、simulator attempt 6）：`gates` ✅（29 闸+29 考 + pbxproj + 旧线冻结+自检）；`logic` ✅（1659/0 + 14 适配器/0 + 自检）；`ipa` ✅（`JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`，6,594,293 B，sha256 `cbcc9ae68faff8f36c18e46504d7ac55a1a3140ff74b0c8fee9e5b9e6cc2879b`，audit 16/16；可执行 `D78A8ADD…` 同 r106）；`simulator` ✅（`Executed 149 tests, with 0 failures (0 unexpected)`；0 skipped；`TEST SUCCEEDED`；`v3-uitest.log` 归档）；历史 r106–r115 失败/取消/编译错误与 r116 多次排队取消保留在 `ci/`。
4. **r106 修复点（真机已验）**：
   - **r105 回归**：`PlayerScreen.root` 改为 `GeometryReader { page }` + 根层 `.background(PlayerBackdrop(...).ignoresSafeArea())`（整屏且不撑宽）；G33 R9 扩为禁进 page/禁根层 ZStack 兄弟（考卷 41 红+1 绿+1 skip）；真机 `02-player.png` 顶栏/快捷行 4 键/底栏全在，chevron 可关。
   - **N1 整屏**：`02-player` 顶部 y=100 `(76,62,88)`、底 y=2480 `(16,14,28)` 非纯黑。
   - **N2 路径**：`04-downloads.png` 路径完整 + 导入/编辑同排。
   - **M4 亮带**：录屏 `rowflash.mp4` 定格 f18：亮带整行 `x≈35..835`、`y≈1340..1546`，含状态条 `y≈1500..1539`（差分 27–37）；点状态条进播放页。
   - **M1 QQ taoge**：`taoge.html?id=8887675900` → 《2001-2010》102 首（替换同 id 置顶）。
   - **M2 助眠**：雨夜预设 ~0.35s → 「正在播放（3）」（三层快速就绪；慢层首响由单测覆盖；**首声未录音**）。
   - **M6 gcid/删除/替换**：gcid `3z9vj1svz2yz0c4` → 《2026伤感情歌大全》418 首；逐条删除 4 个测试歌单、保留网易 733；QQ 同 id 重导替换置顶；点状态条延迟动作。
   - **r105 CI 2 条测试 bug**：`SleepUITests` 缓存格式 21.0→21 MB；`DiscoverUITests.launch()` 每次重置 `launchEnvironment`（防 `JZ_DEMO_PLAYLIST_IMPORT` 泄漏）；r106 CI 验证中。
5. **清理（22:00–22:03）**：测试歌单 5→1（仅旧网易 733）；测试下载 2→0；`Documents/JZ-test.ipa`、`M86测试`、根夹具、`诊断`、`.Trash`、`Cache`、新 Data 测试态（Favorites/RecentPlays/SearchHistory/Downloads/PlaybackSnapshot/…）删除；旧 5 JSON 哈希 = pre；`Download/Music` 688；`ImportedPlaylists` 1（733）；重启无 mini player、发现页干净（`50-clean-home.png`）。详见 `device/post/cleanup.md`、`post-cleanup-snapshot.json`。

6. **r113 真机复验（2026-12-22 11:44–11:55；老板重新接手机）**：r113 IPA 经全能签安装成功（版本 2.5.3 (5)）；旧 5 JSON 哈希前后全同、`Download/Music` 887 首/35,035,237,569 B 不变；点歌单行亮带覆盖整行（含心形列）后进播放页（录屏帧）；心形只切收藏不播行不跳页（已还原）；歌手页行高像素量测（封面 52pt、行距≈80pt）；最新单曲整页与 B 站整页（无平台胶囊、保留热度）；搜索 `qing` 联想→点联想提交→键盘收起（状态行显式「酷我 ⚠ 失败」）；网易新链接 `music.163.com/playlist?id=3778678` 导入《热歌榜》200 首成功，随后删除测试歌单恢复 1 个/733；清理本次新增状态文件；证据 `device/r113/README.md`、`device/README.md` §9。
7. **r114 最终包真机安装确认与补验**：r114 IPA 经全能签安装成功（版本 2.5.3 (5)）、启动正常、旧数据保留（旧 5 JSON 哈希同、Music 887 未动）；补验心形命中区（字形中心下 15pt/20pt 仍命中、30pt 越界；代码 44×44）与详情内搜索（`qing` → 共 0 首 + 空态；HID 首几笔丢失/匹配行留未验）；补验后清理新增状态文件，旧 5 JSON 同、Music 887 未动、Data 仅 `LaunchState.json` 变化；可执行文件与 r113/r106 相同（`D78A8ADD…`），r113/r106 真机证据继续适用；见 `device/README.md` §10、`device/r114/README.md`。
8. **r115 最终包真机安装确认**：r115 IPA 经全能签安装成功（版本 2.5.3 (5)）、启动正常、旧数据保留（旧 5 JSON 哈希同、Music 887 未动）；r115 只改 UITests，主程序 sha256 与 r114/r113/r106 相同（`D78A8ADD…`），r114 安装确认（§10）与 r113/r106 真机证据继续适用；见 `device/README.md` §11、`device/r115/README.md`。
9. **r116 最终包未再装真机**：r116 只改 UITests（首页懒加载滚动辅助），手机在 r116 出包前已断开；主程序 sha256 与 r115/r114/r113/r106 相同（`D78A8ADD…`），r115 安装确认（§11）与 r113/r106 真机证据继续适用。

## 未验（如实写，不冒充已验）

- 短链（无真实 token；白名单/302 由单测+夹具）；App 目录认领闭环；清空全部歌单、重复导入（保留 733 未按，单测覆盖）；重名/150 批/错误类型/取消。
- 助眠离线/组合慢层录屏/P50-P95/**首声录音**（仅 UI ~0.35s 进入正在播放；慢层首响单测断言首层 mixer 音量）。
- 锁屏/离线封面（M3 策略单测 4 条；真机锁屏未验）；L4 亮带 0.30s 精确时延/60fps 逐帧；心形命中区逐边未穷举；详情内搜索匹配行/定位/随机/删除；心动第五路；AX5/VoiceOver/Reduce Motion；明暗主题全屏。
- 验证宿主限制：适配器测试经最小 JZNetwork 包运行；`NowPlayingCenter` 只做策略单测，未做 MediaPlayer 集成测试。

## 风险与未知

- **CI simulator 149 条**：r116 run 51026584918 四绿；`Executed 149 tests, with 0 failures`、0 skipped、`TEST SUCCEEDED`；r115 失败的 subrow retry / playlist detail 两条在 r116 通过，r114 的 Bilibili PageKindSwitch 用例在 r115 通过，r113 的 Sleep 准备窗口用例在 r114 通过，r112/r113 的 retry / Bilibili 底部两条在 r113 已通过；历史 r105–r115 失败/取消/编译错误保留在 `ci/`。
- **r107–r116 只改 UITests/工具/文档**，应用代码与 r106 相同（r113–r116 IPA 可执行文件 `D78A8ADD…` 一致）；r106/r113 真机/清理证据可复用。
- **r106 真机只覆盖单机/单网络**；短链/网易新链/清空全部未真机；平台接口若当天变化未覆盖。
- **G33 R9 局限**：能拦当前两种错误写法（`page` 内、根层紧邻 ZStack 兄弟）；`ZStack { Color.black; PlayerBackdrop }` 等非紧邻写法静态抓不到（裁判非阻断建议，后续可扩）。
- **M4 亮带**：整行覆盖由录屏 f18 定格 + 差分确认；未做 60fps 全套逐帧统计。
- **清理**：`Documents/Cache` 与 `诊断`/`.Trash` 已整目录删除（旧版音乐数据不在其中；旧 `.Trash` 仅含 diagnostics 日志）；旧 5 JSON/688 音频未动。
- **发群口径**：最终包只在 r116 149/0/0 + 独立裁判最终 PASS 后，用 `tools/notify/lark.py --file evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa --name JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa` 发送并 `lark_fetch` 复核。

## 发送记录

- 2026-12-22 22:51:47（Asia/Shanghai）→ IPA 发布群 `oc_7415e1f3f566578d75b858996e5b39e8`；`file message: om_x100b7d9ca6e34ca0c25b2d677673475`；`name=JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`；6,594,293 B；sha256 `cbcc9ae68faff8f36c18e46504d7ac55a1a3140ff74b0c8fee9e5b9e6cc2879b`；md5 `444BFB62CA5753BDAE2B557FBF305C47`；`python tools/notify/lark.py --title "JZ音乐助手 v2.5.3 (build 5) 正式包（M8-6 对齐修复收尾）" --file evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa --name JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa` → `OK`；`lark_fetch` 复核：2026-12-22 22:52:08 复核：群内 file 消息 id=om_x100b7d9ca6e34ca0c25b2d677673475、name=JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa、6,594,293 B，与发送一致。
