# v3-M8-10 最终包 2.5.7 (10) 真机验证（2026-12-25）

> 最终包：`JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`（6,808,516 B，sha256 `dd5e82459100c67b...`）；经全能签签名安装，`Installation succeed.`，共 2.5.7 (10)。本目录是**最终包**证据。
> 旧候选 2.5.7 (9) / r6 / d5c01080 的 T1–T14 证据在 [../online/README.md](../online/README.md)，已标 **HISTORICAL**，不能当最终包证据。
> 设备：iPhone15,4（iPhone 16 标准版），iOS 27.2.1，USB UDID `00008120-0014286E36C2601E`；全能签 `http://192.168.2.246:8080`（自动发现，同 Wi-Fi，不用手机热点）。
> 手机和电脑走同一 Wi-Fi；状态栏部分截图里的“完成/绿色勾/封面”是系统/全能签 live activity，不是 App UI。

## 1 安装与数据安全

- 装前版本 **2.5.7 (9)**；装前内容数据：Music **680** / Cover **680** / Lyrics **662** / 下载记录 **680** / `Download_backup` **690**（**27,376,735,176 B**，690 个文件）。见 [before-install-state.json](before-install-state.json)、[app-version-before.json](app-version-before.json)。
- 安装：`python tools/dev/qn_sign.py pipeline evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa --out .tmp_signed_m810_v10`。签名成功，`Installation succeed.`，随后 `launched com.jz.musichelper`。见 [install-r7.log](install-r7.log)。
- 装后版本 **2.5.7 (10)**；见 [app-version-after.json](app-version-after.json)、[app-version-final.json](app-version-final.json)。签名身份仍为 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`，证书未更换。
- 装后与走查后最终内容数据：Music **680** / Cover **680** / Lyrics **662** / 下载记录 **680** / `Download_backup` **690**（**27,376,735,176 B**），与装前逐项一致。见 [after-install-state.json](after-install-state.json)、[final-state.json](final-state.json)。
- 走查没有删除/改写下载、收藏、歌单、导入歌单或 backup。播放态与最近搜索顺序因操作变化（播放器播放过「执子之手」，最终已暂停）；内容数据计数未变。

## 2 逐项真机证据

| 项 | 最终包 2.5.7 (10) 真机验证内容 | 证据 |
|---|---|---|
| T1 点击亮带 | 歌单广场点「最新」分段（普通点击录屏，不用 HID hold）；frame-055 可见排序控件亮带（内容区为切 lane 过渡）；排序正常切到最新，后续切网易/滑页正常 | [t1-tap-sort-v10.mp4](recordings/t1-tap-sort-v10.mp4)、[联系表](recordings/t1-sort-contact-sheet.png)、[frame-001](recordings/t1-sort-v10-frames/frame-001.png)、[frame-055（亮带）](recordings/t1-sort-v10-frames/frame-055.png) |
| T2 歌单广场热门/最新 | 等宽分段「热门/最新」新控件可见；点最新后选中红块到右侧，列表/页头正常 | [24-playlist-square.png](screens/24-playlist-square.png)、[25-playlist-square-latest.png](screens/25-playlist-square-latest.png) |
| T3 网易歌单分页 | 切网易显示 **675 张 · 网易歌单**；连续上滑到页尾显示 **已显示全部 675 张 · 网易歌单** | [26-netease-playlists.png](screens/26-netease-playlists.png)、[29-netease-scroll80.png](screens/29-netease-scroll80.png) |
| T4 播放页歌手弹层 | **最终包未重走**：当前播放曲来自识曲队列，「会飞的牛」没有 artistKeyword，歌手按钮禁用；单歌手弹层由旧 2.5.7 (9) 历史证据 + 最终 UI 56 的 SystemSurfaceUITests 覆盖；多歌手/未收录回退仅模拟器 | [../online/README.md](../online/README.md)（历史）；最终 UI 见[根 README](../../README.md) |
| T5 点键盘外收 | 搜索页键盘打开时点最近搜索「Marshmello」：键盘收起，同时执行搜索并显示结果；下载 tab 在键盘上方，点它收起键盘并切到下载页 | [19](screens/19-search-autofocus.png) → [21-search-keyboard-dismissed](screens/21-search-keyboard-dismissed.png)、[15-downloads](screens/15-downloads.png) |
| T6 歌手大全模糊搜索 | 歌手大全输入 `jay` → 「找到 1 位歌手」、结果 **JAY 周杰伦**，键盘正常 | [04-artists.png](screens/04-artists.png)、[05-artists-jay.png](screens/05-artists-jay.png) |
| T7 队列整行亮带/音波 | 队列当前行暂停符号+「已暂停」；播放后「正在播放」+动态音波；两帧 crop diff bbox `(20,0,56,13)` | [09-queue.png](screens/09-queue.png)、[10-queue-playing-a](screens/10-queue-playing-a.png)、[10-queue-playing-b](screens/10-queue-playing-b.png)、[wave-a](screens/10-queue-wave-a.png)、[wave-b](screens/10-queue-wave-b.png) |
| T8 歌词当前行白底 | 歌词页 58 行 · QQ；当前行「Oh my babe 对你说声感谢」有白色圆角高亮背景 | [08-lyrics.png](screens/08-lyrics.png) |
| T9 浅色纸底 | 发现页 7 处空白像素均精确 `(244,239,229)` = **#F4EFE5** | [paper-color-sample.txt](paper-color-sample.txt)、[00-launch.png](screens/00-launch.png) |
| T10 导入歌单迁发现侧栏 | 侧栏显示「导入歌单（已导入 1 个）」「助眠模式」；点导入进入导入页（已导入 1 个歌单，未改动） | [01-sidebar.png](screens/01-sidebar.png)、[02-import-playlist.png](screens/02-import-playlist.png) |
| T11 发现标题 | 真机发现页衬线「发现」+ 红色短线 + `DISCOVER` eyebrow | [00-launch.png](screens/00-launch.png) |
| T12 下载歌手筛选 | 下载页「全部歌手 680 首」紧凑入口；弹层搜索框自动聚焦、全部歌手置顶、输入 `jay` 有过滤结果（与旧包一致，为拼音/子序列结果，并非只命中 JAY） | [15-downloads.png](screens/15-downloads.png)、[16-artist-picker.png](screens/16-artist-picker.png)、[17-artist-picker-jay.png](screens/17-artist-picker-jay.png) |
| T13 搜索重进清词 | 输入 `demo` 后返回发现页再进：输入框为空、恢复占位（旧词未带） | [18-search-typed-demo.png](screens/18-search-typed-demo.png)、[20-search-reentry-empty.png](screens/20-search-reentry-empty.png) |
| T14 搜索自动键盘 | 从发现页搜索入口进入即弹键盘；重进仍自动弹 | [19-search-autofocus.png](screens/19-search-autofocus.png)、[20-search-reentry-empty.png](screens/20-search-reentry-empty.png) |
| T15 文档/skill | 不适用真机 | `docs/dev/` |

## 3 最终包未验 / 深度项

- **T4 最终包未重走**（当前曲没有 artistKeyword；不是产品失败）：单歌手弹层沿用旧 2.5.7 (9) 历史真机证据；多歌手/未收录回退由最终 UI 56 的 SystemSurfaceUITests 验证（见根 README）。
- T1 全模块逐按钮按住未做；本包只重走歌单广场排序分段。
- T7 整行按下亮带未在真机单独按住；已看暂停符/正在播放与动态音波。
- T8 的 4 秒回位、Reduce Motion 逐帧未在最终包真机量测。
- T12 选中歌手/清除筛选未在最终包真机改变筛选状态；搜索过滤已验证。
- 上述深度项由最终 UI 56 / 单测 / 闸覆盖，**不冒充最终包真机穷举**。旧 2.5.7 (9) 的完整 T1–T14 走查是历史证据，不能替代最终包。

## 4 方法说明

- 所有点击/滑动均由 `tools/dev/phone_tool.py` / `phone_driver.py`（HID 真操作）执行；截图由 CoreDevice ScreenCapture 获取；没有用模拟器截图冒充真机。
- T1 录屏由 `phone_driver.py` 的 `rec_start`/`tap`/`rec_stop` 在同一个连接中完成（普通 tap，hold 默认 0.06s；未用 HID `--hold`，旧经验会挂连接）。
- 版本/签名由 `app_version_snapshot.py`（`pymobiledevice3 apps query com.jz.musichelper` 过滤字段）；数据由 `device_state_snapshot.py` 只读 HouseArrest 遍历。
- 旧 `device/online/` 仍保留为 2.5.7 (9) / r6 历史证据，已加 HISTORICAL 标头。
