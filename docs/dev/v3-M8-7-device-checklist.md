# v3-M8-7 真机走查清单（11 条反馈）

> 真机：iPhone 15（iOS 27.2.1，USB `00008120-0014286E36C2601E`），手机与电脑同 Wi-Fi，全能签无线传输开启；地址用 `python tools/dev/qn_sign.py check` 自动发现。
> 基线：当前已装 r116 / v2.5.3（build 5）；候选包 = CI 未签名 IPA → 全能签签名安装；保留用户数据。
> 原则：串行占屏；每条判据必须有截图/录屏/诊断日志/容器文件之一；未验如实写「未验」。

## 0 预设备份与安装

| 步骤 | 动作 | 证据 |
|---|---|---|
| B0 | `python tools/dev/qn_sign.py check`、`python -m pymobiledevice3 usbmux list` | `evidence/v3-M8-7/device/pre/` |
| B1 | 记录 `Documents/Data` 计数/hash（含 downloads/favorites/recent）、`Download/Music` 文件数=887、未认领数 | `pre/data-snapshot.json` |
| B2 | `qn_sign.py pipeline <ipa>` 签名安装（保留数据）；记录签名包 sha256/安装输出 | `install/` |
| B3 | 启动截发现首屏，确认版本 build 5→新 build | `shots/launch.png` |

## 1 逐条判据

| ID | 操作 | 期望 | 证据 |
|---|---|---|---|
| I1a | 下载页 → 导入 → 选择文件 → Files 进入 `JZ 音乐/Download/Music` → 选 1~3 首 → 打开 | 选择器收起、回调即时（asCopy:true，M8-6 已验证）；`诊断/import.log` 有 `picker.callback N`；导入/重复有结果（不静默） | 录屏 + 截图 + `import.log` |
| I1b | App 内已有音乐 → 全选（未认领 688 首）→ 认领所选 | 不截断（>200 全处理）；进度逐首推进；结束后报告显示导入/重复/失败；`import.done ... overflow=0`；下载页曲数上升 | 录屏/截图 + `import.log` |
| I1c（2026-12-23 真机发现） | Files 选择器 887 全选（asCopy:false / asCopy:true 两版） | **系统限制（非 App 可修）**：asCopy:false 选 1/3/887 首点打开均无 `didPick`；asCopy:true 887 首先复制 ~7GB 后系统不回调。结论：App 内 887 首走 I1b；选择器只用于库外小批。证据：`device/t1_import/`、`device/baseline/import.log` | 录屏 + 日志 |
| I2 | 收藏页点行、发现首页三榜行、搜索联想行、下载行；再点按钮/卡片 | 歌曲行都是整行亮带（52→100%，停一拍淡出，0.3s 动作）；按钮/卡片缩放压暗；没有无反馈行 | 60fps 录屏/截图组 |
| I3 | 搜索页从空输入 1 个中文字/2 个拉丁字 | 联想面板从搜索框下沿向下展开（不是从屏幕顶部滑下）；≤8 条；点建议提交；清空/提交收起 | 录屏 `search-suggest.mov` + 截图 |
| I4 | 播放页切到未缓存的新歌（加载中截屏） | 进度条下方无迷你 ProgressView；中央键显示菊花；「正在解析音源…」可保留 | 截图 + 慢动作录屏 |
| I5 | 发现首页滚到 酷我热歌榜/网易热歌榜/Bilibili 全站音乐榜 | 歌曲行之间无横线；行高/分页点/模块标题正常 | 3 张截图 |
| I6 | 下载 tab：截首屏、滚到中部/底部、再回顶；搜歌名、切歌手、编辑、导入入口、未解决、存储自检 | 导航大标题折叠；96 头图/路径/歌手胶囊随列表滚走；搜索在导航栏；全部功能可用 | 录屏 + 截图 |
| I7 | 发现 → 歌单广场 → 酷我/网易、热门/最新 来回切换 | 来源为居中文字分段 tab；排序为胶囊；内容按方向左右滑动；Reduce Motion 不滑；加载/失败/空/分页不回归 | 录屏 + 截图 |
| I8 | 播放中随机拖进度条 10 次（跨段快进/快退；暂停态也试）；期间截图进度条/歌词/时间 | 松开后进度条与歌词立即停在目标；1–2s 内不回跳；之后一致推进；连续拖只认最后一次 | 录屏 `seek-sync.mov` + 时间点截图 + 诊断 |
| I9 | 双击封面进歌词 → 点空白回封面；再进歌词，上下滑到非当前行（强调+时间），点它跳歌；轻点行不跳；点「回到当前」；进度条 seek 后歌词跟随 | 全部符合；误触不跳进度；当前行自动居中；Reduce Motion 保留 | 录屏 `lyrics-interact.mov` + 截图 |
| I10 | 播放中在列表点另一首（无缓存的一首）/ 下一首 / 上一首 | 点下瞬间旧歌停（无重叠）；新歌解析中无人声；新歌开始播放 | 录屏带音频（检查重叠段） |
| I11 | 发现 → Bilibili 全站音乐榜 | 顶部只有期数 pill，没有「往期」；点 pill 打开期数 sheet | 截图 |
| R 回归 | 搜索/播放/后台/锁屏、下载左滑编辑删除、收藏/取消、Tab/导航、全局按钮反馈、设置 | 既有功能不回归（按 M8-6 回归矩阵逐项抽查） | 截图/录屏 |

## 1.1 执行结果（2026-12-23 04:39–05:35；r5 `be7fa76` → r7 `a830952`）

> 证据索引：`evidence/v3-M8-7/device/README.md`（每个小节对应下面 ID）。

| ID | 结果 | 实测要点 / 证据 |
|---|---|---|
| I1a | ✅ 通过 | r7 恢复 asCopy:true 后选 1 首打开：`picker.callback`→acquire.ok→`import.done imported=0 dup=1 fail=0`（`t1_import/pk3_*`）；r5 asCopy:false 无回调（系统限制） |
| I1b | ✅ 通过 | 688 首全选 → 认领所选：进度 95/688 → 报告「导入 481 首，跳过重复 207 首」；`import.done imported=481 dup=207 fail=0 overflow=0`；Downloads 199→680 |
| I1c | ✅ 已定性 | 系统 Files 选择器 887 全选不可用（asCopy:false 无 didPick；asCopy:true 大复制后系统不回调）；产品口径改为 App 内全选 |
| I2 | ✅ 通过 | 收藏行 120/240ms 整行亮带（`t2_feedback/t2_fav_*.png`）；B 站期数行同壳同带（`t2_flash_*.png`）；代码 `JZRowShell` 唯一壳 + G33 R10 |
| I3 | ✅ 通过 | 输入 `qing`/`wa` 联想面板贴搜索框下沿向下展开（`t3_search/`，过渡帧 `t3_suggest_frame_top.png`） |
| I4 | ✅ 通过 | 未缓存「WA」解析中：中央菊花 + 文字；进度条下无迷你 ProgressView（`t4_resolve/t4_after_750ms.png`、`t4_after_2250ms.png`） |
| I5 | ✅ 通过 | 酷我/网易/Bili 三榜行间无横线（`t5_charts/t5_kuwo_netease_charts.png`、`t5_bili_chart.png`） |
| I6 | ✅ 通过 | 大标题折叠 + 96 头图/路径/歌手条随列表滚走（r5 `t6_downloads/t6_downloads_top/scrolled1/2.png`）+ 搜索聚焦折叠页头（r5 `t6_search/t6_search_focus_r5.png`、`t6_search_y_r5.png`）+ r7 的 680 首/文案（`t6_downloads/t6_downloads_680.png`） |
| I7 | ✅ 通过 | 文字分段 tab + 排序胶囊；切源按方向左右滑（`t7_square/t7_transition_*.png`、`t7_back_kuwo.mp4`） |
| I8 | ✅ 通过 | 拖到 2:28 后歌词/进度/高亮一致并续播到 2:32（`t8_seek/t8b_seek_*.png`、`t8_seek_sync2.mp4`） |
| I9 | ✅ 通过 | 空白回封面；滚动高亮+时间；第一次选中不跳、第二次跳 1:17（`t9_lyrics/t9d_*.png`、`t9_two_step_tap2.mp4`） |
| I10 | ✅ 通过（含音频，r5） | 录屏音频：旧歌 52.90s 停，52.95–53.55s 静音（0.0044–0.0048），53.60s 新歌起；无重叠（`t10_switch/audio_analysis.txt`、`t10_switch_audio_clip.mp4`；操作/切歌截屏 `t10_switch/row_switch_rec.png`、`next_switched_rec.png`，均为 r5） |
| I11 | ✅ 通过（r5） | 榜单页无「往期」；期数 pill 打开在期期数 sheet（`t11_bili/t11_bili_chart.png`、`t11_period_sheet.png`） |
| R 回归 | 部分已验（同条走查覆盖） | 搜索/播放/下载/收藏/Tab/设置等路径在走查中被访问；未逐项重跑 M8-6 回归矩阵（本轮共享组件改动为行壳/按钮风格，见 G33 R10 与 UI 用例） |

**未验/限制**：系统 Files 选择器 887 全选（iOS 系统限制；App 内 887 首走 App 内列表全选）；额外修的「离页弃搜索焦点」在 r7 未完整复测（不属 11 条）；r5/r7 分工以 `evidence/v3-M8-7/device/README.md` §0/§13 为准（I10/I11 为 r5 证据）；完整清单见 `evidence/v3-M8-7/device/README.md` §13。

## 2 清理

- 测试产生的临时文件只清理本轮的测试夹具；用户旧数据（887 首/收藏/最近）保留。
- 收尾快照对比 pre（计数/哈希）；差异写入 `device/post/README.md`。
