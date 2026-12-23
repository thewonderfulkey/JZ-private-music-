# v3-M8-7 证据包（11 条真机反馈）

> 日期：2026-12-23；分支 `v3/m5-library`；修复提交 `ebf8898a`（主体）+ `cd641e66`（审查修复）+ `be7fa76`（编译修复/真机复核取反）+ `7077766`（选择器恢复 asCopy:true + 文案/G33）+ `a830952`（下载页离页弃焦点）；版本 v2.5.4 build 6。
> 需求：`docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`；计划：`docs/dev/v3-M8-7-plan.md`；真机清单：`docs/dev/v3-M8-7-device-checklist.md`。
> 真机：iPhone 15（iOS 27.2.1，USB `00008120-0014286E36C2601E`）；手机与电脑同 Wi-Fi；全能签 `http://192.168.2.246:8080`。

## 1 状态

- [x] 静态闸（本地）29 道 + 29 考全绿
- [x] 本地 WSL `swift test` **1688 / 0 failures** + 适配器 14/0
- [x] 独立代码审查（reviewer）高把握项已逐条修复并复测
- [x] 真机 11 条逐条实测通过（2026-12-23 04:39–05:35；证据 `device/README.md`）
- [ ] 主工作流 CI 四绿 / 最终 IPA：run #125 的 gates/logic/ipa 成功；simulator 在 `macos-15-intel` 上 240min 超时（UI 测试只跑了 44 条：3 个慢 runner 计时失败 + retry 用例卡在 AX 等待；详见 `simulator/README.md`）。已把 simulator 改回 `macos-15`（arm64），**run #126 进行中**；四绿与最终 IPA 以 #126 为准。
- [ ] 独立裁判最终 PASS（第二轮为条件 PASS：M1/M2 已闭合，等 #126 四绿）
- [ ] 最终包发群（等 #126 四绿 + 裁判最终 PASS）

## 2 真机结论（详见 `device/README.md`）

| # | 结果 | 关键证据 |
|---|---|---|
| 1 | ✅ App 内 688 全选一次处理（481 导入 / 207 重复 / 0 失败 / 0 溢出，无 200 截断）；选择器库外小批可用；系统 Files 887 全选为 iOS 限制 | `device/t1_import/`、`device/import.log`、`device/post-import/counts.json` |
| 2 | ✅ 收藏行与 B 站期数行同一整行亮带 | `device/t2_feedback/` |
| 3 | ✅ 联想从搜索框下沿向下展开 | `device/t3_search/` |
| 4 | ✅ 解析中无进度条下小菊花，中央键菊花保留 | `device/t4_resolve/` |
| 5 | ✅ 酷我/网易/Bili 三榜行间无横线 | `device/t5_charts/` |
| 6 | ✅ 大标题折叠 + 页头随列表滚走 + 搜索抽屉 | `device/t6_downloads/`、`device/t6_search/` |
| 7 | ✅ 文字分段 tab + 排序胶囊 + 方向感知左右滑 | `device/t7_square/` |
| 8 | ✅ 拖进度条后进度/歌词/时间一致并续播 | `device/t8_seek/` |
| 9 | ✅ 空白回封面；滚动高亮+时间；两步点击才 seek | `device/t9_lyrics/` |
| 10 | ✅ 录屏音频证明旧歌先停 0.65s 再起新歌（无重叠） | `device/t10_switch/` |
| 11 | ✅ 去「往期」，期数 pill 打开期数 sheet | `device/t11_bili/` |

## 3 包与安装

- 真机包（r7）：`device/install/` 有 `JZ-Music-v2.5.4-a830952-r7-ios-unsigned.ipa` 的签名安装日志；audit 见 `ipa-fast/ipa-audit-a830952.json`。
- 更早的 r5 包（`be7fa76`）用于 I2-Bili、I3、I5、I6 的结构/搜索聚焦折叠、I7、I8、I9、I10、I11 的证据；r7 用于 I1（App 内全选、选择器小批）、I2 收藏行、I4、I6 的 680 首/文案（两包产品代码差异见 `device/README.md` §0）。
- **主工作流 IPA（run #125，head `27a17d5`；ipa job 已成功，simulator 状态见 CI）**：`evidence/v3-M8-7/ipa/out/JZ-Music-v2.5.4-27a17d5-r125-ios-unsigned.ipa`（6,649,752 B，sha256 `EA593C6F316010F69405AD2F3724048D72B2B53606C4F7DD6070AC1E2EBDC9BA`，audit 通过，v2.5.4 build 6）；06:47 签名安装到 iPhone 15（保留数据），smoke：`device/final-smoke/r125_*.png`（680 首/207 待认领）。CI 四 job 结果/日志见 `ci/` 与 `simulator/`（以 run #125 最终状态为准）。
