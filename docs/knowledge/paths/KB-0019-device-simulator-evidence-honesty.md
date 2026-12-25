# KB-0019 · 真机与模拟器分工 + 证据诚实口径（demo 不冒充真机、定向不写全量）

- **类型**：method
- **领域**：验证 / 真机 / 模拟器 / 证据
- **关键词**：真机, 模拟器, demo, JZ_DEMO, Release, 证据, 诚实缺口, 定向验证, 全量通过, 装前装后, 数据快照, 全能签, qn_sign, 签名, USB, 锁屏, 后台, 网络, 权限, 未验
- **状态**：active
- **首次发现**：2026-12-24/25（M8-7～M8-10 + M8-11 固化）
- **来源**：`evidence/v3-M8-10/README.md` §6、`device/`、`judge/judge-request.md` §2.3；`evidence/v3-M8-10/device/v10/app_version_snapshot.py`、`device_state_snapshot.py`；`evidence/v3-M8-11/device/final/`；`AGENTS.md` 全局（手机同 Wi-Fi / 全能签自动发现 / 不用热点）
- **关联**：`tools/dev/qn_sign.py`；`tools/dev/phone_tool.py`、`phone_driver.py`、`phone_lease.py`；KB-0006

## 现象（过往踩坑）

- 用 demo 开关/模拟器夹具证明真机行为（Release 不认 `JZ_DEMO`，真机无 demo 数据）；
- 把“定向验证了 7 项”写成“真机全量通过”；
- 装新包后用户数据被改动/丢失（或没留装前装后快照）；真机跑完无法证明装的是哪个 commit；
- 全能签地址写死/误用手机热点（消耗蜂窝流量）；手机锁租约导致多人抢设备。

## 取证（怎么确认为真：M8-10/M8-11 做法）

- **装前/装后快照**：`app_version_snapshot.py`（version/build/Path/SignerIdentity）+ `device_state_snapshot.py`（Music/Cover/Lyrics/backup 文件数/字节、records、backup entries、total）→ 装前/装后一致（M8-11：Music 680 / Cover 680 / Lyrics 662 / records 680 / backup 690，total 2712 / 54,518,880,827 B）；
- **安装**：`python tools/dev/qn_sign.py pipeline <ipa> --out <dir> --base http://<手机IP>:8080`（先 `python tools/dev/qn_sign.py check` 自动发现；`Installation succeed`）；安装后 `app_version_snapshot.py` 确认 Path 改变/版本正确；
- **真机验证范围**：M8-10 最终包 T1–T14 中 T4 未重走（如实登记）；M8-11 最终包 T1–T8 定向 + 未验清单（README §6）；
- **设备**：iPhone15,4 / iOS 27.2.1 / UDID `00008120-0014286E36C2601E`，USB 在线；
- **模拟器**：UI 测试（确定性边界/离线/demo 夹具）；真机：真实网络/权限/锁屏/后台/麦克风/系统集成/最终视觉；两者互不冒充。

## 根因（为什么）

- 模拟器与真机的数据/权限/网络/系统面不同；demo 开关只在 DEBUG 生效；
- 真机状态是用户真实数据（下载 680 首/收藏/歌单/backup），测试过程必须只读/不破坏；
- 设备是共享资源（多 Agent/多会话），需要租约与串行。

## 有效解法（现在怎么做）

1. 真机操作走 `phone_lease`（独占）；一次一个驱动；`phone_driver` 多步脚本 + `phone_tool` 单步；安装前后快照；测试完核对数据一致；
2. 真机证据格式：版本/构建/签名身份、安装日志、数据快照、截图/录屏逐帧（KB-0006）、范围声明（定向 vs 全量）；
3. 真机没连/没装最终包 → 写“离线，真机项未验”，不得拿旧包证据冒充最终包；旧候选证据标历史；
4. 未验/风险写进 README §6、manifest（unverified）与裁判请求；不写“全量通过”；
5. 网络/签名服务：按 AGENTS 全局——手机与电脑同 Wi-Fi，全能签用 `qn_sign.py` 自动发现/显式 base，**不要求/不自动用手机热点**；USB 只做控制/截图/装包。

## 防再犯（闸 / 结构约束）

- 真机证据目录 + README 范围声明 + manifest `device.final_package_verified`/`verification_scope`/`unverified`（见 `evidence/v3-M8-10/manifest.json`）
- 交付/裁判必须核对：最终包确实装到真机（版本/签名/数据快照）、真机范围写清、demo 未冒充；
- 设备脚本只读快照（app_version_snapshot/device_state_snapshot）与 phone_lease 独占。

## 检索提示（下次遇到什么先看这张）

- “要不要用真机/真机怎么装/签名/全能签找不到/数据会不会丢/证据怎么写/算不算全量通过/手机离线/租约/demo 能不能上真机”。
- 真机前先做装前快照 + 租约；真机后做装后快照 + 数据对比；汇报范围如实写（定向/未验）。
