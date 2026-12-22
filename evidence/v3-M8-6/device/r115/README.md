# r115 最终包真机安装确认（2026-12-22 15:55）

> 设备：iPhone 15（`iPhone15,4`，iOS 27.2.1，UDID `00008120-0014286E36C2601E`）；电脑与手机同一 Wi-Fi；全能签 `http://192.168.2.127:8080`（`qn_sign.py` 自动发现）。
> 候选包：`evidence/v3-M8-6/ipa/JZ-Music-v2.5.3-50493f6-r115-ios-unsigned.ipa`（6,594,331 B；sha256 `4824ae19f2900621d06a37f492aa715e5a804aa9d10c813eb8dac21afe17542b`；md5 `09A939FFDA11511BE855107D45F95E48`；audit 16/16；主程序 `JZMusicHelper` sha256 `D78A8ADD…` 同 r106；payload 13/16 同 r106）。
> 安装：`python tools/dev/qn_sign.py pipeline <unsigned.ipa> --out .tmp_signed_m86_r115` → `Signed/JZ 音乐_2.5.3_20261222155527.ipa`（6,778,630 B）；15:55:43 `Installation succeed.` + `launched com.jz.musichelper`；装后 App 版本 **2.5.3 (5)**（`apps query`）。
> 备注：约 15:50 手机曾短暂断开（USB 与局域网均不可见），15:53 左右老板重新接上并开启全能签无线传输；r115 尚未出 149 结果时先完成本次安装确认。

## 结果

| 项 | 结果 | 证据 |
|---|---|---|
| 安装/版本/启动 | **通过**：全能签签名安装成功；版本 2.5.3 (5)；启动后停在发现首屏（无 mini player，我的歌单 1 个 733 首） | `install.log`、`01-launch.png` |
| 数据保留 | **通过**：旧 5 JSON 哈希前后全同（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20；favorite_fingerprints/resolved_songs 同）；`Download/Music` 887 文件/35,035,237,569 B 未动；Data 仅 `LaunchState.json`（启动即写）变化 | `pre-snapshot.json`、`post-install-snapshot.json` |
| 产品等价性 | r114→r115 只改 `DiscoverUITests.openBilibiliPage`（UI 测试辅助）；产品 `Sources` 零改动；r115 IPA 主程序 sha256 同 r114/r113/r106（`D78A8ADD…`） | `git diff 5f783a05..50493f64 -- ios-v3`（仅 `UITests/DiscoverUITests.swift`）；IPA 内主程序 sha256 |

> 说明：r115 只改 UI 测试，未新增产品功能；真机行为证据沿用 r113 真机复验（`../r113/README.md`）、r114 安装确认与补验（`../r114/README.md`）和 r106 全项（`../README.md` §8）。
