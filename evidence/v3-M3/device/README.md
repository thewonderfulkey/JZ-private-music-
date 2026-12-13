# M3 真机冒烟记录（iPhone 15 · iOS 27.2.1 · USB）

## 设备与包

| 项 | 值 |
|---|---|
| 设备 | `iPhone15,4`（iPhone 15），UDID `00008120-0014286E36C2601E`，iOS 27.2.1 |
| 被验包 | `v2.5.0` / commit **`4f721c31`** / **CI run #19 四 job 全绿** |
| 安装方式 | CI 未签名壳包 → 全能签（`tools/dev/qn_sign.py pipeline`）→ `pymobiledevice3 apps install` |
| 操作通道 | `tools/dev/phone_driver.py`（pymobiledevice3 `IndigoHIDService` 真触摸注入；`button lock/home`） |
| 可复现场景 | `tools/dev/scenarios/mtc/M3_PLAY.json`、`M3_LOCK.json`、`M3_RESTORE.json` |
| 只读取证 | `tools/dev/device_m3_evidence.py`（HouseArrest，只 listdir/stat/pull） |

> 全部截图时间 **18:01–18:04**，晚于 `4f721c31` 的 commit 时间（17:49）。

## 判据与证据对照（全部来自最终包 `4f721c31`）

| 判据（架构 §12 M3） | 怎么测 | 证据 | 结论 |
|---|---|---|---|
| 点歌 → 出声 | 搜索历史胶囊「晴天」→ 结果 80 条/去重 10 → 点第 4 行「晴天」(QQ 原唱) | [final-01-results.png](mtc-final/final-01-results.png)、[final-02-playing.png](mtc-final/final-02-playing.png)（迷你条「晴天·周杰伦」+ 暂停键） | **通过** |
| 点行 = 整列队列 | 点行后快照 `queue_size=54` | [pull/snapshot-summary.json](pull/snapshot-summary.json) | **通过**（FR-PLAY-003） |
| 锁屏显示封面/歌名/歌手/进度 | 播放中 `button lock` → 20 秒后唤屏 | [final-07-lock-woken.png](mtc-final/final-07-lock-woken.png)：锁屏页封面 + 晴天 + 周杰伦 + `1:39 / -2:51` + 暂停键 | **通过**（FR-SYS-001 / FR-PLAY-009） |
| 锁屏后继续播 | 锁屏 20 秒后再等 15 秒、再唤屏 | `final-07` `1:39` → [final-08-lock-woken2.png](mtc-final/final-08-lock-woken2.png) `1:59`（+20 秒） | **通过**（FR-SYS-002 / FR-PLAY-008） |
| 控制中心状态 | 冷启动恢复后打开控制中心 | [final-05-control-center.png](mtc-final/final-05-control-center.png)：封面 + 晴天 + 周杰伦 + `0:26 / -4:04` + 暂停键 | **通过** |
| 断点快照写入 | 点歌播到 15 秒 → `button home` 进后台 | [pull/snapshot-summary.json](pull/snapshot-summary.json)：`index=3`、`position=15.0`、`duration=269.79`、`queue_size=54`、`mode=repeatAll`、`current.title=晴天`，设备文件 sha256 `6c9d1f00…` | **通过**（FR-PLAY-012） |
| 断点恢复 | `dvt kill` 杀进程 → `launch` 冷启动 | [final-05-control-center.png](mtc-final/final-05-control-center.png) `0:26`：= 快照 15 秒 + 启动/开面板约 11 秒，**位置对得上** | **通过**（FR-PLAY-012） |
| 恢复后继续播 | 控制中心再等 20 秒 | [final-06-control-center-20s.png](mtc-final/final-06-control-center-20s.png) `0:47`（+21 秒） | **通过** |
| 播放模式持久化 | 快照 `mode=repeatAll`，恢复后保持 | 同上快照 | **通过**（FR-PLAY-002） |
| 点歌失败不伪装成功 | 点「晴天 (KTV版伴奏)」/「(纯音乐)」 | 迷你条停在暂停态、无播放 | **行为正确但缺提示**（见下第 2 条） |

## 本轮真机走查发现并修掉的问题

1. **搜索历史胶囊文字不可见**（`f528c0fa` 修复并复验）
   - 现象：「最近搜索」下是纯白胶囊、没有文字。
   - 根因：`SearchHistoryChips` 的 `Text(keyword)` 没写 `foregroundStyle`，在白底 `Palette.surface` 上按默认前景渲染成白色。
   - 修法：补 `.foregroundStyle(Palette.primaryText)`。
2. **断点快照被误清（真 bug，`4f721c31` 修复并复验）**
   - 现象：17:33 杀进程后重开，迷你条消失、再也没恢复；拉设备文件发现 `PlaybackSnapshot.json` **不存在了**。
   - 根因：`persistSnapshot()` 在「队列为空」时调用 `snapshots.clear()`。冷启动还没恢复队列就切后台（锁屏/Home）→ 唯一快照被抹掉，之后永远没有断点。
   - 修法：空队列时 `persistSnapshot` 直接返回（保留旧快照）；新增 `PlaybackEffect.clearSnapshot`，只有用户 `command(.stop)` 才清。测试改名 `testStopClearsQueueAndOnlyStopClearsSnapshot` 断言 stop 发 clearSnapshot 且不发 persistSnapshot。
   - 复验：本次锁屏/Home 后快照仍在（`position=15.0`），冷启动恢复成功（控制中心 0:26）。
3. **点歌失败没有用户可见反馈**（M3 未修，登记给 M4）
   - 现象：点无源版本（KTV 伴奏/纯音乐）后迷你条停在暂停态，界面没有任何「暂无音源 / 等网」提示。
   - 判断：引擎层失败分类是对的（`AppFailure` + reducer 按 intent 分流），缺的是 UI 出口；M4 播放页统一做失败态。M3 不临时加文案（否则两套口径）。

## 没覆盖到 / 留给后续

| 项 | 为什么没做 | 留给 |
|---|---|---|
| 飞行模式不跳歌、离线短路 ≤1s（真机） | 会在老板手机上切飞行模式断网，未擅自做 | M9 真机矩阵 |
| >8s 弱网 trace | `dvt condition` 可注入，本轮未排期 | M9 |
| 来电打断恢复 | 需真实来电 | M9 |
| 蓝牙/车机路由 | 需蓝牙设备 | M9 |
| iPad | 无设备 | M8 |

> 这些行在 `docs/requirements/FR-TRACE.md` 里仍是「有判据 / 未开始」，**没有写成已验**。
