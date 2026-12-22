# r113 真机复验（2026-12-22 11:44–11:55；老板重新接手机）

> 设备：iPhone 15（`iPhone15,4`，iOS 27.2.1，UDID `00008120-0014286E36C2601E`）；电脑与手机同一 Wi-Fi；全能签 `http://192.168.2.127:8080`（`tools/dev/qn_sign.py check` 自动发现，非热点网段）；USB 控制/截图。
> 候选包：`evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-8e182e9-r113-ios-unsigned.ipa`（6,594,321 B；sha256 `EE31E165CDFE6E89833F218A23B6A72A73E33ADC5DB92798CB4D6CA927C6063A`；主程序 `JZMusicHelper` sha256 `D78A8ADD…` 同 r106）。
> 安装：`python tools/dev/qn_sign.py pipeline <unsigned.ipa> --out .tmp_signed_m86_r113` → `Signed/JZ 音乐_2.5.3_20261222114432.ipa`（6,778,627 B）；11:44:43 `Installation succeed.` + `launched com.jz.musichelper`；装后 App 版本 **2.5.3 (5)**（`apps query`）。

## 1 数据保留（pre → post-cleanup）

- 旧 5 JSON 哈希前后完全相同：`downloads.json` 688 首 / `favorites.json` 252 / `recent_songs.json` 50 / `my_playlists.json` 1 个 733 首 / `search_history.json` 20；`favorite_fingerprints.json` / `resolved_songs.json` 也相同。
- `Download/Music`：**887 个文件 / 35,035,237,569 B 前后完全相同**（旧 688 + 用户真实新增 199）；`ImportStaging` 无；`Download/Cover` 688、`Download/Lyrics` 864、`Cache` 0、`诊断` 1 不变。
- 预装 Data 6 个文件：`Downloads.json`(199)、`ImportedPlaylists.json`(1/733)、`LaunchState.json`、`MetadataQueue.json`(199)、`Settings.json`、`SleepPresets.json`。
- 本次测试新增的 6 个状态文件（`Favorites.json` 空、`HeartbeatState.json`、`LyricsCache.json`、`PlaybackSnapshot.json`、`RecentPlays.json`、`SearchHistory.json`）及其 `.bak` 已在清理时删除；清理后 Data 只剩预装文件（加 `.bak` 备份）。
- 允许的差异：`LaunchState.json`（启动即写）、`ImportedPlaylists.json`（`savedAt` 时间戳变化；`payload` 仍 1 个歌单 733 首，**songs 逐首相同**；因测试导入并删除歌单触发重写）。
- 清理后重启 App：发现首屏干净、无 mini player、我的歌单 1 个（`34-after-cleanup-home.png`）。App 停留在发现首屏，r113 包保持安装。

## 2 真机复验项（r113 包）

| 项 | 结果 | 证据 |
|---|---|---|
| 安装/版本/启动/数据保留 | **通过**：全能签签名安装成功、版本 2.5.3 (5)、发现首屏正常、旧数据与 887 首未动 | `install.log`、`01-launch.png`、`pre-snapshot.json`、`post-install-snapshot.json`、`post-cleanup-snapshot.json` |
| L4 点行整行反馈 | **通过**：录屏 10-rowtap2.mp4（448 帧）；第 02 行点击后灰白亮带覆盖整行（含右侧心形列），随后进入播放页（Sacred Play Secret Place） | `10-rowtap2.mp4`、`frames/rowtap-r113-f0205..0240.png`、`11-after-rowtap2.png` |
| 心形不播行不跳页 | **通过**：点第 03 行心形→变红填充，页面不跳、播放器不换（mini player 仍暂停在 Sacred Play）；再点一次还原 | `13-after-heart.png`、`14-heart-undone.png` |
| L2 歌手页行高 | **通过（像素测量）**：周杰伦页，封面 156px（52pt）；相邻封面起点间距 235–245px，均值≈240px（80pt @3x）；平台短名「酷我」、标题/副行截断正常 | `17-artist.png`、像素测量脚本输出（见下） |
| L7 最新单曲整页 | **通过**：共 100 首；封面/标题/副行/短平台名/时长/心形；行高与截断正常 | `19-latest-fullpage.png` |
| L7 B 站整页 | **通过**：无平台胶囊、保留热度（152.8万热等）；热歌榜/二创榜、期数、往期入口；标题可用宽 | `22-bili-fullpage.png` |
| S2 搜索联想提交 | **通过**：输入 `qing` → 4 条以上联想（含副行）；点第一条 → 结果出现、键盘收起；状态行 `QQ 1 · 网易 20 · 酷我 ⚠ 失败 · 酷狗 5`（失败显式显示） | `24-search-suggest.png`、`25-search-result.png` |
| P2 网易新链接导入 | **通过**：剪贴板粘贴 `https://music.163.com/playlist?id=3778678` → `已导入《热歌榜》200 首`；容器 JSON 2 个歌单（热歌榜 200 + 我喜欢的音乐 733） | `28-paste-prompt.png`、`29-url-pasted.png`、`30-importing.png`、`ImportedPlaylists-after-netease.json` |
| 歌单删除（单个） | **通过**：垃圾桶 →「删除「热歌榜」?」确认 → 容器回到 1 个歌单 733 首；导入页显示已导入 1 个 | `32-delete-confirm.png`、`33-after-delete.png`（容器 JSON 复核） |
| 清理 | **通过**：测试新增状态文件删除、歌单恢复 1 个/733、旧 5 JSON 哈希不变、887 首不变 | `post-cleanup-snapshot.json`、`34-after-cleanup-home.png` |

> 说明：酷我在 `qing` 搜索时显示 `⚠ 失败`（App 显式状态行），未重试（避免对源站重复施压；失败显示本身已验证）。本次只对源站做了这一次正常 App 搜索/一次网易歌单导入，无并发批量。

## 3 本轮未验（如实保留）

短链（无真实 token）、App 目录认领闭环、重名/150 批/错误类型/取消、助眠离线/组合慢层/P50-P95/首声录音、锁屏/离线封面、L4 亮带 0.30s 精确时延与 60fps 逐帧、心形命中区 44pt 实测、清空全部歌单/重复导入（保留 733 未按）、详情内搜索/定位/随机/删除、心动第五路、AX5/VoiceOver/Reduce Motion、明暗主题全屏、>1000 截断、私密/失效/断网歌单。
