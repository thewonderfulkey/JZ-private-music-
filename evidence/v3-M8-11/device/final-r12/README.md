# v3-M8-11 真机证据（2.5.8 (11) r12 / `5c796aec`，2026-12-26 00:14–00:24；应用代码与最终 r13 相同）

> 说明（2026-12-26 01:45 追加）：`5c796aec` 之后只有测试-only 提交 `2963792b`（`ios-v3/UITests/DownloadsUITests.swift`），从它重出的 r13 主二进制与 r12 **逐字节相同**（`39acc759…`）；最终包为 r13，r13 真机复验见 `../final-r13/`，本目录（r12）的真机证据因二进制相同同样适用。
> 产品提交 `5c796aec`（= `717d7b1e` + T10 播放页歌手弹层单歌手转场修复）。
> 包：`evidence/v3-M8-11/ipa/out/JZ-Music-v2.5.8-5c796ae-r12-ios-unsigned.ipa`
> （6,819,269 B，SHA-256 `3420eb86e69fca9d627c4331c3dcc7433333903ce4d16c042c6718eee3923820`；主二进制 `39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`，22,746,536 B）。
> 来源：`ios-v3-ipa` #12 / run `51810136811` / artifact `17857623360`（head `5c796aec`）。
> 上一棒历史：r11（`717d7b1e`）因 UI targeted `51798604949` 的 `testOpenArtistOpensArtistSongSheet` 失败被取代（见 KB-0022 / T10）；r8（`85f76164`）是更早中间构建。两者均未交付，证据在 `../final/` 与 `../prefix-85f7616/`（历史）。

## 0 设备 / 安装 / 数据

- 设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线。
- 安装：全能签 pipeline（`--base http://192.168.2.246:8080`，`qn_sign.py check` 自动发现），`Installation succeed`，`install.log`；签名身份 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`。
- 版本：装前 `2.5.8 (11)`（r11，`app-version-before.json`，bundle path `ADFD4CD3…`），装后 `2.5.8 (11)`（r12，`app-version-after.json`，bundle path `C4893B48…`）；版本单一源 `ios-v3/App/Version.xcconfig` = `2.5.8 (11)`，`r12` 是 IPA workflow 第 12 次运行编号（不是 build number）。
- 数据（只读快照，装前 / 装后 / 测试后三次一致）：`total_files` 2712、`total_bytes` 54,518,880,827；Music 680、Cover 680、Lyrics 662、Download_backup 690；`download_records` 680、`backup_entries` 690。见 `before-install-state.json` / `after-install-state.json` / `after-tests-state.json`。
- 测试只改变当前播放曲、最近播放/搜索等动态状态，未删除/改写下载、收藏、导入、backup。

## 1 本轮最终包复验（T10 改动面 + 相邻面 + 证据）

| 项 | 步骤 | 证据 | 结果 |
|---|---|---|---|
| T5 单歌手（播放页歌手按钮） | 发现页迷你条 → 播放页「我不难过」→ 点歌手「孙燕姿」 | `r12-01-player.png`、`r12-02-artist-detail.png` | 直接弹完整歌手页（孙燕姿 747 首 · 56 张专辑 / 播放全部 / 随机 / 定位 / 搜索 / 歌曲行 + 心形 / 关闭）；无中间透明弹层、无需等待两次弹层 |
| T5 单歌手（更多 → 查看歌手） | 关闭详情 → 同一播放页 → 右上「…」→ 查看歌手（`r12-05-more-menu.png`） | `r12-04-player-after-close.png`、`r12-06-more-artist-detail.png` | 直接弹完整歌手页（同孙燕姿页）；验证 T10 修复的 UI 失败路径真机可用 |
| T5 多歌手选择卡 + 已收录 | 下载页搜索「国王与乞丐」→ 点行播放入播放页（华晨宇/杨宗纬）→ 点歌手 | `r12-09/10-dl-search*.png`、`r12-11-after-tap.png`、`r12-12-artist-chooser.png` | 旧式暗色底部选择卡：华晨宇 457 首 / 杨宗纬 663 首，两行都已解析 |
| T5 多歌手选华晨宇 | 选择卡点第一行「华晨宇」 | `r12-13-chooser-detail.png`、`r12-14/15-chooser-detail-retry*.png` | 完整歌手页弹出（华晨宇 457 首 · 14 张专辑）；歌曲列表当时显示「服务器暂时没响应，稍后重试」，点重试 2 次仍未恢复（服务端/网络问题，见 §2；r8 时同页也出现过一次，重试后曾恢复） |
| T5 多歌手选杨宗纬 | 返回播放页重新点歌手 → 选择卡点第二行「杨宗纬」 | `r12-16-chooser2.png`、`r12-17-chooser2-detail.png` | 完整歌手页 + 歌曲列表正常（杨宗纬 663 首 · 44 张专辑） |
| T1 歌曲行扩散（收藏 ScrollView） | 收藏页点第一行「喜欢你」录屏 30fps 逐帧 | `r12_fav_row.mp4`、`analysis/r12_fav_row_band.txt` | 中心先暗（帧 011–020，239→198），边缘后暗（帧 021 起 239→203）= 52%→100% 扩散，与 r11 收藏同款 |
| T1 歌曲行扩散（下载 List） | 下载页筛选「国王与乞丐」点行录屏 30fps 逐帧 | `r12_dl_row.mp4`、`analysis/r12_dl_row_band.txt` | 中心先暗（帧 010–019，239→198），边缘后暗（帧 020–021 239→203）= List 行同款扩散，不再只闪一下 |
| T8 发现标题 | 安装后首次启动截图 | `r12-00-launch.png` | 侧栏按钮独占一行，发现 + DISCOVER 眉题另起一行，不挤压 |

说明：T2/T3/T4/T6/T7 的代码路径在 `717d7b1e` → `5c796aec` 之间**零改动**（`git diff --name-only 717d7b1e 5c796aec` 仅 `PlayerScreen.swift`、`PlayerArtistSheet.swift`、`SystemSurfaceUITests.swift`、G36 闸/考试）；它们的最终包真机证据见 `../final/`（r11）与 `evidence/v3-M8-11/README.md`，并在最终 head 的 UI targeted（6 类 45 条）里再次自动验证。

## 2 风险 / 未验（真机）

- **华晨宇歌手页歌曲列表**：r12 上两次点重试仍「服务器暂时没响应」；同一时刻孙燕姿、杨宗纬歌手页歌曲列表正常，说明是酷我歌手歌曲接口/网络对特定歌手的暂时失败（r8 上同页也出现过一次）。这是既有失败态（`ArtistDetailModel` 失败文案 + 重试按钮），不是 T10 引入（T10 只改弹层呈现）；未在本轮改动重试逻辑。如果复现频繁，应另开一轮排查该接口（记录歌手 id/响应）。
- **多歌手「未收录」行 → 搜索兜底**：最终包未在真机重走（演示歌手库里「方文山」未收录）；由最终 head UI `testMultiArtistChooserMissingFallsBackToSearch` 覆盖。
- **T1 其余歌曲列表**：r12 只录了收藏（ScrollView）与下载（List）两种容器；其余列表共用 `SongRow` + G36 闸 + 最终 head UI 用例。
- 其他未验项同主证据包（`evidence/v3-M8-11/README.md` §6）。

## 3 复现命令

- 装包：`python tools/dev/qn_sign.py pipeline "<ipa>" --out .tmp_signed_m811c --base http://192.168.2.246:8080`
- 版本 / 数据快照：`python evidence/v3-M8-10/device/v10/app_version_snapshot.py <out>`、`python evidence/v3-M8-10/device/v10/device_state_snapshot.py <out>`
- 录屏逐帧：`python evidence/v3-M8-11/scripts/extract_frames.py <mp4> <frames-dir> 30` + `python evidence/v3-M8-11/scripts/analyze_band.py <frames-dir> <y0> <y1>`
