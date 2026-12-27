# 功能裁判请求（v3-M8-15 / 最终包 r27 · round 2）

你是**功能裁判**（没有参与本轮实现）。判据只以**需求文档与老板原话/发布群录屏**为准，不采用产出方自写的实现判据。
先读 `docs/requirements/2026-12-27-第四轮反馈.md`（第 1–5 条问题与用户可观察验收 + 老板 11:07 原话 + 晚追加 T46/T47 段）
与 `tools/dev/judge-v3.md` 的「双裁判」「功能裁判」「M8-15 判决标准」。
然后按「用户原话现象 → 根因（实测证据）→ 修复（改前改后差异）→ 可观察验证（同一条用户路径）」逐环找反例：

可读：本轮 diff（`git diff f92fe297..d36fd8bd`；T46/T47 = `git diff 9d277a5e..d36fd8bd`）、源码、测试、
`evidence/v3-M8-15/device/README.md` 与截图/日志/诊断/容器状态、`root-cause/*.md`、`evidence/v3-M8-15/ci/`、
`evidence/v3-M8-15/manifest.json`。不要改任何文件；只输出判决。

重点质疑（按老板原话）：
1. **T40** 显示更多：林俊杰页点「显示更多」是否真的加载出后续页；10s 假等待是否删掉；根因（酷我 429 限流）
   有实测证据；修法是节流/排队而非重试 429；403/429 红线保持。**round1 MUST_FIX「快节奏连点 / 真实触发 2s
   节流排队 / 保存 discover.artistSongs.ok 诊断」**：round 2 补充了（分轮取证，不把不同轮次混写）：
   (a) r27-t40f（23:16:33–23:17:44）p2..p13 连续 12 页全部成功→**249/1225**（`device/r27-t40f-p*`、
   `r27-t40f-final.png`、`r27-t40f-step-log.json`；step-log `clearedCache: []`（该轮未删任何缓存），
   该轮之后 App 重启过、未保留该轮诊断）；另有 `device/r27-gate-00-bottom.png`（23:21:04）显示
   **304/1225**，仅页面状态截图，不归因于 23:21:22 开始的 `r27-gate-step-log.json` 轮次（未导出诊断）；
   (b) **新补采 r27-t40diag（2026-12-28 00:08:55–00:09:54 本地 / UTC 12-27 16:08–16:10，手机仍为 r27）**：
   `r27-t40diag-step-log.json` 记录清掉 **16** 个 `artist-1062-p2..p17` 旧缓存（`clearedCache` 16 项）后，
   p2..p11 共 10 页全部成功（每页 0.18–0.31s，`r27-t40diag-p02..p11.png`），终值 **211/1225**
   （`r27-t40diag-final.png`）；导出 `device/diagnostics-r27-t40diag.json`（16:10:10Z，31 条）含
   `discover.artistSongs.ok artist=1062 page=1..11` 共 11 条（16:08:56Z→16:09:48Z）、**无 fail**；
   (c) **r27 真机 2s 节流排队计时**：清掉 陈奕迅(47)/周杰伦(336) 的 p1 缓存后，点陈奕迅 → 1.445s 后点周杰伦
   （返回后）→ 陈奕迅 p1 落盘 0.369s、周杰伦 p1 落盘 0.840s（无排队 0.33–0.37s）、周杰伦落盘距陈奕迅 tap 2.285s；
   `device/diagnostics-r27-gatepair.json` 两条 ok：`15:48:44 artist=47 page=1` → `15:48:46 artist=336 page=1`
   （**2s 间隔**）、无 fail；`device/r27-gatepair3-step-log.json`。连点「显示更多」的自动滚动节奏仍约 2.6–3.4s/页
   （每页需再滚 1.7–1.8 屏），不声称 8 页/10 秒；2s 排队/取消另由 `RequestPacingTests`/`RetryAdaptersTests` 覆盖。
   请按 §0-D 判断是否满足「或至少真实触发 2 秒节流排队」；若判 FAIL 请写明还缺什么可观察证据。
2. **T41** 多歌手弹层是否完全不透明（截图对比 r22 0.97），全宽贴底/上圆角/遮罩关闭保持。
3. **T42** 搜索「镇魂街」长列表封面是否齐全（酷我字段 + 同结果回填；夹具/单测）；有没有回归其它源。
4. **T43** 点「导入本地音乐」是否立即弹选择器（应用内菜单、删等待；时间戳）；`Download_backup` 全选导入是否回调/有结果；
   r26c 受控同名 Inbox 残留 20 个 → `removed=20` / `callback 690` / `import.done imported=0 dup=688 fail=2` /
   Inbox 0 / Music 680 / backup 690；present 只调一次 + 5s 看门狗是否只是失败兜底、正常路径是否零等待。
5. **T44** 是否按新裁判模板双裁判审过、旧 T34/T36 判据是否 superseded（第三轮需求 + v3-M8-14-plan 顶部/条目）、
   AGENTS §0-D 与 judge 模板落盘。
6. **T46** 下一首偶发加载失败（不能要人工重试/刷新）：根因是否实测（旧 `AudioPlayer` 同曲换源 vs v3 缺闭环）；
   修复是否走唯一引擎（reducer/StreamEngine/PlaybackEngine，不特判）；403/429/offline/cancelled 不换源（红线）；
   r27 真机：飞行模式点未缓存《红模仿》→「网络不可用，等网恢复后重试」+重试按钮、**不自动跳歌**；关飞行模式后
   **不点任何按钮**自动 `playback.retry-on-network` 起播同一首（诊断 `diagnostics-r27-t46.json`）；装载失败/预取直载
   失败由 7 条单测覆盖（无真机人工触发手段）。有没有“加次数/延迟/定时器”式掩盖？
7. **T47**《星晴》信息对但播到伴奏：根因是否有实测字节（旧缓存 4,086,431 B/4:15.36/128k/Lavf，旧 sidecar 写目标
   259.4s；清缓存复现 qq.luoyue 4:19.40）；修复是否切断根因（补源按时长差排序 + 缓存写实际来源 + schema v2 失效旧
   sidecar）；r27 真机放回旧错版缓存 → 点《星晴》→ `stream.cache-reject reason=identity` → `stream.resolved
   stage=rescue backend=qq.luoyue sourceDuration=259` → 播放页 -4:19、SourceSheet `qq.luoyue`/321kbps/9.9MB →
   新缓存 10,378,741 B/4:19.40/320k LAME3.99r、sidecar `schemaVersion:2`+`sourceTrackKey=qq_001Zi7Ly4ZtVQk` →
   二次点播 `stream.cache` 命中；残余（元数据全对的伴奏、SourceSheet 文案、旧 sidecar 失效）是否如实登记。
8. **共享组件/相邻回归**：UI #47（head d36fd8bd，scope Player+SystemSurface+Downloads；DownloadsUITests 11/0，
   Player/SystemSurface 13 条因模拟器 AX 超时失败=环境异常）→ 重跑 UI #48（run 52132216470，scope PlayerUITests
   SystemSurfaceUITests，**13/0 TEST SUCCEEDED**）；UI #46/#44 历史证据；残余（residuals）是否有把已知产品问题放行的情况。

硬 FAIL：症状被掩盖（延迟报错/只改文案/只加等待/只加次数/扩大窗口）；根因无实测证据；判据来自实现或上一轮修法；
没真机复现用户原话路径；回归面未验；已知产品问题写 residual 仍 PASS。

输出格式：

```
FUNCTIONAL_VERDICT: PASS | FAIL
用户现象核对：
- （引老板原话/验收 → 真机/CI/测试证据）
反例与复现：
- （你尝试的反例/复现步骤与结果）
根因与修复核对：
- （根因实测证据 + diff 是否切断根因；引用文件:行号）
MUST_FIX:
- （要补什么证据/改什么；不写代码建议）
```
每条必须引用文件/行号/证据路径/时间，不写“看起来没问题”。
