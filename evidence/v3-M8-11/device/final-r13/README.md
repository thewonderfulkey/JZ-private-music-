# v3-M8-11 最终包真机证据（2.5.8 (11) r13 / `2963792b`，测试-only 提交重出包）

> 最终 head `2963792b`（= `5c796aec` 应用代码 + `ios-v3/UITests/DownloadsUITests.swift` 测试稳定性修复；app 代码零差异）。
> 包：`evidence/v3-M8-11/ipa/out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`
> （6,819,235 B，SHA-256 `fb7cce37acaa713a3c830515c373bc39d3797a15bc475e040560acae1c1e1083`；主二进制 `39acc759daf62cbcbffc2c141e11f8b369c71760760528e4929cb71c2a7cae36`，22,746,536 B）。
> **主二进制与 r12（`5c796aec` / r12 IPA）逐字节相同**（`39acc759…`）：`2963792b` 只改 `ios-v3/UITests/DownloadsUITests.swift`，不参与 App 二进制；r13 只是从最终 head 重出包。
> 来源：`ios-v3-ipa` #13 / run `51822430889` / artifact `17863506544`（head `2963792b`）。
> 前一包 r12（`5c796aec`）：`JZ-Music-v2.5.8-5c796ae-r12-ios-unsigned.ipa`（6,819,269 B，sha256 `3420eb86…`，同一主二进制）—— r12 真机证据仍在 `../final-r12/`，因二进制相同同样适用于 r13。

## 0 设备 / 安装 / 数据（r13 最终包）

- 设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线。
- 安装：全能签 pipeline（`--base http://192.168.2.246:8080`，`qn_sign.py check` 发现），`Installation succeed`，`install.log`；签名身份 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`。
- 版本：装前 `2.5.8 (11)` r12（bundle path `C4893B48…`，`app-version-before.json`），装后 `2.5.8 (11)` r13（bundle path `E970411A…`，`app-version-after.json`）；`ios-v3/App/Version.xcconfig` = `2.5.8 (11)`（LF）。
- 数据（只读快照，装前 / 装后 / 测试后一致）：2712 files / 54,518,880,827 B；Music 680、Cover 680、Lyrics 662、Download_backup 690；records 680、backup_entries 690（`before-install-state.json` / `after-install-state.json` / `after-tests-state.json`）。

## 1 r13 复验（T10 路径 + 启动/标题）

| 项 | 步骤 | 证据 | 结果 |
|---|---|---|---|
| 启动 / T8 标题 | 安装后启动到发现页 | `r13-00-launch.png` | 侧栏按钮独占一行；发现 + DISCOVER 另起一行；不挤压 |
| 收藏→播放页 | 收藏页点第一行「喜欢你」（G.E.M.邓紫棋） | `r13-01-favorites.png`、`r13-02-player.png` | 进入播放页（喜欢你 / G.E.M.邓紫棋 / 已收藏 / 下载 / 歌词 / 音源） |
| T5 单歌手（更多 → 查看歌手） | 播放页右上「…」→ 查看歌手 | `r13-03-more-menu.png`、`r13-04-more-artist-detail.png` | 直接弹完整歌手页（G.E.M.邓紫棋 961 首 · 75 张专辑 / 播放全部 / 随机 / 定位 / 搜索 / 歌曲列表 + 心形 / 关闭）；T10 修复路径在最终包 r13 通过 |

说明：r12 已在真机上走完 T5 两条单歌手入口（歌手按钮 + 更多→查看歌手）、多歌手 chooser→杨宗纬完整页、T1 收藏（ScrollView）与下载（List）逐帧中心先暗/边缘后暗、T8 启动（见 `../final-r12/README.md`）；r13 与 r12 应用二进制逐字节相同（`39acc759…`），这些证据同样适用。T2/T3/T4/T6/T7 代码路径与 r11/r12 相同（r11 真机证据在 `../final/`），并由最终 head UI targeted 45 条覆盖。

## 2 风险 / 未验

同主证据包 `evidence/v3-M8-11/README.md` §6：华晨宇歌手页歌曲列表在 r12 上服务端暂时无响应（既有失败态+重试，非 T10）；r13 未重复走该页；最终包真机为定向复验，不是穷举。

## 3 复现命令

- 装包：`python tools/dev/qn_sign.py pipeline "<ipa>" --out .tmp_signed_m811d --base http://192.168.2.246:8080`
- 版本 / 数据快照：`python evidence/v3-M8-10/device/v10/app_version_snapshot.py <out>`、`python evidence/v3-M8-10/device/v10/device_state_snapshot.py <out>`
