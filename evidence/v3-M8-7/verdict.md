# v3-M8-7 交付结论（11 条真机反馈）

> 日期：2026-12-23；分支 `v3/m5-library`；真机：iPhone 15（iOS 27.2.1，`00008120-0014286E36C2601E`）。
> 代码提交：`ebf8898a`（主体）→ `cd641e66`（审查修复）→ `be7fa76`（编译修复）→ `7077766`（选择器恢复/文案/G33）→ `a830952`（离页弃焦点）→ `b4a65954`（测试竞态）→ `27a17d5`（裁判 M1/M2 闭合；产品代码与 `a830952` 等价）→ `b4d15ab8`（测试竞态；run #126 用）→ `98b248af`/`58573c16`（r125 过程包与证据入库，已被 r127 取代）→ `013bac30`（CI 两条失败修复）。
> 最终包：主工作流 run #127（id `51337111541`，attempt 2，head `013bac30`）`JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`，6,651,335 B，sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2`，audit 16/16，v2.5.4 build 6。r125（`27a17d5`）已过期（不含 `013bac30`），仅作历史证据。

## 1 结论（最终包 r127 / head 013bac30）

- 11 条真机反馈：**全部在真机逐条通过**（r5 `be7fa76` / r7 `a830952`；真机证据索引：`evidence/v3-M8-7/device/README.md`）。
- 本地判据：gates 29 道 + 29 考全绿；WSL `swift test` 1688/0（基线 1688）；适配器 14/0。
- CI：**run #127**（id `51337111541`，head `013bac30`，attempt 2）**四 job 全绿**：gates ✅ / logic ✅（1688/0）/ simulator ✅（**150 UI / 0 失败 / 0 跳过**）/ ipa ✅。过程：run #126 在 arm64 模拟器 150 条里 2 条失败（148 通过）→ `013bac30` 修复（下载搜索回车收键盘/恢复页头；空下载页保留 List 头）→ #127 attempt 1 的 simulator 被 runner 容量**取消**（非测试失败）→ 只重跑 simulator（attempt 2）成功。
- **最终包**：`evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`，6,651,335 B，sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2`，主二进制 `2d6cc12d…` / 22,004,816 B，audit 16/16，v2.5.4 build 6；与 r125 大小/主二进制不同；三道出包闸通过。r125 已过期（不含 `013bac30`）。
- 独立裁判：第二轮 M1/M2 已闭合（`judge-m8-7.md`）；**第三轮 PASS**（`judge/judge-m8-7-r127.md`）。
- 交付口径：**判据全过 + 真机 11 条 + CI #127 四绿 + 最终包身份/审计 + 独立裁判 PASS 后发最终包到 IPA 发布群**。发群记录见 `final-note.md`。

## 2 允许改 / 未动 / 已验 / 未验

- **允许改**：`ios-v3/**`（Player 内核/UI、Discover、Search、Download/Import、JZUI 行壳/按钮样式、App 接线现有文件）、`ios-v3/UITests/**`、`tools/gates/**`（随本轮契约同步）、`docs/**`、`evidence/**`、`.github/workflows/ios-v3.yml`（macOS job 改 macos-15-intel；构建/测试步骤不变）与新增 `ios-v3-fast-ipa.yml`（dispatch/同文件触发，仅供真机走查，artifact 不发群）。
- **未动**：旧版 `ios/`（冻结只读，0 改动）；搜索/取流/身份/封面/队列口径；旧数据文件；新增模块/设置项；无 entitlements/App Group/CarPlay。
- **已验**：11 条逐条真机证据（见下表）；导入 688 全选 481/207/0；切歌音频 0.65s 静音无重叠；最终主包安装 smoke。
- **未验/风险**：① 系统 Files 选择器 887 全选不可用（iOS 限制；App 内 887 首走 App 内列表；橙色「选择文件」仍可重现大集合失败）；② I3/I5/I6-结构/搜索聚焦折叠/I7/I8/I9/I10/I11 证据取自 r5（`be7fa76`），r7 只复验 I1/I2 收藏行/I4/I6-680/文案；③ 额外修的「下载页离页弃搜索焦点」未在 r7 完整复测（不属 11 条）；④ 未逐项重跑 M8-6 全量回归矩阵；⑤ 测试数据保留（导入 481 首入库、Photos 留本次录屏；控制中心录屏控制已移除、全能签无线传输保持开启）。

## 3 11 条真机结果（摘要；证据见 `device/README.md`）

| # | 结果 | 关键证据 |
|---|---|---|
| 1 | ✅ App 内 688 全选：481 导入 / 207 重复 / 0 失败 / 0 溢出（无 200 截断）；r7 选择器小批可用；系统 Files 887 全选= iOS 限制 | `device/t1_import/`、`device/import.log`、`device/post-import/counts.json` |
| 2 | ✅ 收藏行 120/240ms 整行亮带；B 站期数行同壳 | `device/t2_feedback/` |
| 3 | ✅ 联想贴搜索框下沿向下展开（r5） | `device/t3_search/` |
| 4 | ✅ 解析/加载中无进度条下小菊花（r7） | `device/t4_resolve/` |
| 5 | ✅ 三榜行间无横线（r5） | `device/t5_charts/` |
| 6 | ✅ 大标题折叠/页头滚走/搜索聚焦折叠（r5）+ 680 首（r7） | `device/t6_downloads/`、`device/t6_search/` |
| 7 | ✅ 文字分段 tab + 排序胶囊 + 方向滑动（r5） | `device/t7_square/` |
| 8 | ✅ 拖进度条后进度/歌词一致续播（r5） | `device/t8_seek/` |
| 9 | ✅ 空白回封面；滚动高亮+时间；两步点击才 seek（r5） | `device/t9_lyrics/` |
| 10 | ✅ 录屏音频：旧歌先停 0.65s 再起新歌（r5） | `device/t10_switch/` |
| 11 | ✅ 无「往期」；期数 pill 打开期数 sheet（r5） | `device/t11_bili/` |

## 4 交付说明（给老板，重点 C5）

- **#1 的实现路径已调整**：老板原始操作是「导入 → 选择文件 → Files 全选 887」。真机实测 iOS 27.2.1 下 `asCopy:false` 选 1/3/887 首点「打开」都不回调 `didPick`；`asCopy:true` 选 887 首系统先整批复制，长时间转圈后系统关闭且无回调（baseline 日志只证明 presented→dismissed/cancelled；~7GB/系统收起是推断）。因此最终实现为：**App 内 887 首走「导入 → App 内已有音乐 → 全选 688 → 认领所选」一次处理**（481 首导入、207 首指纹重复、0 失败/0 溢出）；**「选择文件」保留给库外音频小批**（r7 选 1 首 `picked 1 → acquire.ok → imported=0 dup=1`）。本轮未隐藏 App 内目录，橙色「选择文件」仍可能让用户选 App 内大集合而重现系统限制（后续可评估弱化）。
- **最终包**：`evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa`（6,651,335 B，sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2`，v2.5.4 build 6；audit 16/16）。主工作流 run #127（head `013bac30`，attempt 2）；`evidence/v3-M8-7/ipa-r127/README.md`。历史过程包 r125（run #125）仅留档，不再交付；设备安装日志 `device/install/qn-pipeline-r125-final.log`、smoke `device/final-smoke/r125_*` 是 r125 真机安装记录。
- **未验**：离页弃焦点（额外修，不属 11 条）、M8-6 全量回归矩阵、系统 Files 887 全选（系统限制）；**`013bac30` 的两处修复（下载搜索回车收键盘/恢复页头、空下载页保留 List 头）只由 CI simulator 150 条用例验证（run #127），未再上真机复测**。I10/I11 等 r5 证据的代码在 r7/最终包中未改（r5/r7 差异见 `device/README.md` §0）。
- **需要老板知情/接受**：#1 的产品路径调整（App 内列表 vs 系统 Files 全选）；未验项如上。

## 5 最终发群与验证记录

- CI run #127 四绿 + 裁判第三轮 PASS 后，已用 `python tools/notify/lark.py --title ... --body ... --note --file evidence/v3-M8-7/ipa-r127/JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa --name JZ-Music-v2.5.4-013bac3-r127-ios-unsigned.ipa` 发送到 IPA 发布群 `oc_7415e1f3f566578d75b858996e5b39e8`：
  - 时间：2026-12-24 00:14（Asia/Shanghai）；
  - 文件消息 `om_x100b7d8b78645cacb107b5574191c46`，大小 6,651,335 B；说明卡 `om_x100b7d8b787534acb3fb340893985bb`；
  - `lark_fetch.py` 回读 inbox 文件 sha256 `738e182e26b3693868fe8a7fdbff393944ee8040e3d6c364f04b8c2cd61eb0f2` 与本地一致；md5 `350A538863A1D0D7BF051CB1FF1C6A3E`。
- 交付证据提交：`78eeca12`（docs/evidence only，`[skip ci]`）。
