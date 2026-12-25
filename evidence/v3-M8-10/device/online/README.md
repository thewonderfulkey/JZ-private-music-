# v3-M8-10 真机在线验证（2026-12-25 13:15 接入）· **旧候选 2.5.7 (9) 历史证据**

> **HISTORICAL / 已作废候选**：本目录是旧候选 `d5c01080` / 2.5.7 (9) / r6 的 T1–T14 真机证据。该候选因 UI #20 失败作废，**不能当最终 2.5.7 (10) 真机证据**；最终包真机证据见 `evidence/v3-M8-10/device/v10/`（若最终未能安装，最终 README 会如实写未验）。
> 手机在 11:45 时离线（[../offline.txt](../offline.txt)）；老板 13:15 左右重新接入后，本轮用旧候选包 #6 做了**定向真机验证**。`../offline.txt` 只保留为当时的状态记录。
> 设备：iPhone15,4（iPhone 16 标准版），iOS 27.2.1，USB UDID `00008120-0014286E36C2601E`；全能签服务 `http://192.168.2.127:8080`。
> 手机和电脑走同一 Wi-Fi；未使用、未自动连接手机个人热点。

## 1 安装与数据安全

- 装前版本 **2.5.6 (8)**；装前内容数据：Music **680** / Cover **680** / Lyrics **662** / 下载记录 **680** / `Download_backup` **690**（**27,376,735,176 B**）。见 [before-install-state.json](before-install-state.json)、[app-version-before.json](app-version-before.json)。
- 安装：`python tools/dev/qn_sign.py pipeline evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-d5c0108-r6-ios-unsigned.ipa --out .tmp_signed_m810`。全能签签名成功，`Installation succeed.`，随后 `launched com.jz.musichelper`。见 [install-r6.log](install-r6.log)。
- 装后版本 **2.5.7 (9)**；见 [app-version-after.json](app-version-after.json)。签名身份仍为 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`，证书未更换。
- 装后与走查后最终内容数据：Music **680** / Cover **680** / Lyrics **662** / 下载记录 **680** / `Download_backup` **690**（**27,376,735,176 B**），与装前逐项一致。见 [after-install-state.json](after-install-state.json)、[final-state.json](final-state.json)、[app-version-final.json](app-version-final.json)。
- 走查没有删除/改写下载、收藏、歌单、导入歌单或 backup。播放态与最近搜索顺序可能因真机操作发生变化（走查中播放器从 Perfect 自然播到下一首，最后已暂停在「执子之手」）；内容数据计数未变。

## 2 逐项真机证据（T1–T15）

| 项 | 真机验证内容 | 证据 |
|---|---|---|
| T1 点击亮带 | 在歌单广场点「热门」分段按钮（`buttonStyle(.jzPress)`）；普通点击录屏抽帧，片头/按下帧可见白色亮带；未使用 `--hold` | [t1-tap-sort.mp4](recordings/t1-tap-sort.mp4)、[frame-001](recordings/t1-sort-frames/frame-001.png)、[frame-015（亮带）](recordings/t1-sort-frames/frame-015.png)、[联系表](recordings/t1-sort-contact-sheet.png) |
| T2 歌单广场热门/最新 | 新等宽分段控件可见；点「最新」后选中红块滑到右侧，总数/列表切到最新；酷我来源正常 | [24-playlist-square.png](screens/24-playlist-square.png)、[25-playlist-square-latest.png](screens/25-playlist-square-latest.png) |
| T3 网易歌单全量分页 | 切到网易来源显示 **675 张 · 网易歌单**；连续上滑到页尾，真实设备显示 **已显示全部 675 张 · 网易歌单**（分页走通；早先接口探针 total=676，服务端数字有 1 张波动，不影响“翻到全部”的结论） | [26-netease-playlists.png](screens/26-netease-playlists.png)、[29-netease-scroll80.png](screens/29-netease-scroll80.png) |
| T4 播放页歌手弹层 | 在播放页点歌手名「Ed Sheeran」→ 底部歌手歌曲弹层打开，标题 Ed Sheeran / 939 首，真实歌曲行（Shape of You、Galway Girl、Perfect 等） | [07-player-artist.png](screens/07-player-artist.png) |
| T5 点键盘外收键盘 | 搜索页键盘打开时点「最近搜索」中的「镇魂街」：键盘收起，同时保留该次点击的原有动作（结果页搜索执行） | [19-search-autofocus.png](screens/19-search-autofocus.png) → [21-search-keyboard-dismissed.png](screens/21-search-keyboard-dismissed.png) |
| T6 歌手大全模糊搜索 | 歌手大全输入 `jay` → 「找到 1 位歌手」、结果「JAY 周杰伦」，键盘正常弹出 | [04-artists.png](screens/04-artists.png)、[05-artists-jay.png](screens/05-artists-jay.png) |
| T7 队列整行亮带 + 音波 | 队列当前行显示暂停符号/「已暂停」；点播放后显示「正在播放」与动态音波；相隔约 0.4s 的两张截图中音波区域像素变化（crop diff bbox `(10,73,46,113)`） | [09-queue-a.png](screens/09-queue-a.png)、[10-queue-playing-a.png](screens/10-queue-playing-a.png)、[10-queue-playing-b.png](screens/10-queue-playing-b.png)、[wave-a](screens/10-queue-wave-a.png)、[wave-b](screens/10-queue-wave-b.png) |
| T8 歌词白底常显 | 播放页歌词（Perfect · 33 行 · QQ）当前行有白色/半透明圆角高亮背景，上下行渐淡；来源/行数/偏移正常 | [08-lyrics.png](screens/08-lyrics.png) |
| T9 浅色纸底 | 发现页多处空白背景采样均为精确 `(244,239,229)` = **#F4EFE5**；平均空白条同样 #F4EFE5 | [00-launch.png](screens/00-launch.png)、[paper-color-sample.txt](paper-color-sample.txt) |
| T10 导入歌单迁发现侧栏 | 发现页侧栏显示「导入歌单（已导入 1 个）」「助眠模式」；点导入歌单进入同一导入页（已有 1 个导入歌单，未改动） | [01-sidebar.png](screens/01-sidebar.png)、[02-import-playlist.png](screens/02-import-playlist.png) |
| T11 发现标题重做 | 真机发现页显示衬线「发现」+ 红色短线 + `DISCOVER` eyebrow | [00-launch.png](screens/00-launch.png)、[32-final-discover.png](screens/32-final-discover.png) |
| T12 下载歌手筛选 | 下载页「全部歌手 680 首」紧凑入口；点开筛选弹层，顶部搜索框自动聚焦、全部歌手置顶、歌手/曲数列表；输入 `jay` 有过滤结果 | [15-downloads.png](screens/15-downloads.png)、[16-artist-picker.png](screens/16-artist-picker.png)、[17-artist-picker-jay.png](screens/17-artist-picker-jay.png) |
| T13 搜索重进清词 | 输入 `demo` 后返回发现页再点搜索入口：输入框为空、恢复占位文案（未带旧词） | [19-search-autofocus.png](screens/19-search-autofocus.png)、[20-search-reentry-empty.png](screens/20-search-reentry-empty.png) |
| T14 搜索自动键盘 | 从发现页搜索入口进入即弹出键盘；重进后仍自动弹出 | [19-search-autofocus.png](screens/19-search-autofocus.png)、[20-search-reentry-empty.png](screens/20-search-reentry-empty.png) |
| T15 文档/skill | 本轮文档/模板/skill 更新；真机不适用 | `docs/dev/HANDOFF.md`、`docs/dev/v3-M8-10-plan.md`、`docs/dev/HANDOFF-TEMPLATE.md`、skill §13.1 |

## 3 真机未穷举的深度项（仍由模拟器/单测/闸覆盖）

- **T1 全模块**：实机只抽样了歌单广场分段按钮（共享 `.jzPress`）；其余模块的亮带由 G36 静态契约 + UI #20 的 56 条断言覆盖，未在真机逐个按住所有按钮。
- **T4 多歌手/未收录**：真机验证了单歌手的底部歌曲弹层（Ed Sheeran）；多歌手 chooser、未收录回退搜索仅由 SystemSurfaceUITests 2 条覆盖，未在真机走多歌手场景。
- **T6 模糊规则**：真机验证了别名 `jay`；繁简/全角/拼音首字母/子序列/服务端兜底由 Core `ArtistSearchTests` 与 UI 用例覆盖，未在真机穷举。
- **T7 整行亮带**：真机确认当前行、暂停符号、正在播放与动态音波；整行亮带按下态未在真机单独按住取证，由 G36 + UI 覆盖。
- **T8 动态深度**：真机确认当前行高亮常显；4 秒回位、手动滚动竞态、Reduce Motion 下静态高亮/滚动由 PlayerUITests/Core 覆盖，未逐帧真机量测。
- **T12 选择/清除**：真机验证紧凑入口、弹层、搜索过滤与全部歌手置顶；选中某个歌手后的列表/清除由 DownloadsUITests 覆盖，未在真机点选并改变筛选状态。
- 这些深度项不是“真机失败”，也不能当成“真机已验”；后续机主若要求全模块手感，可再做一轮全页面按键/逐帧走查。

## 4 方法说明

- 本轮曾尝试用 `pymobiledevice3` HID 的 `--hold` 抓“按住中”截图；`--hold` 在本机版本上会让连接挂起（不是 App 崩溃/卡顿），失败尝试未作为证据，已从本目录清理。T1 改用**普通点击录屏 + 抽帧**，视频与代表帧见上。
- 所有点击/滑动均由 `tools/dev/phone_tool.py` / `tools/dev/phone_driver.py`（HID 真操作）执行；截图由 CoreDevice ScreenCapture 获取；没有用模拟器截图冒充真机。
- 走查采样命令与状态快照保留在本目录 JSON/TXT；最终包仍是 `ios-v3-ipa #6` 的未签名壳包经全能签签名安装。
