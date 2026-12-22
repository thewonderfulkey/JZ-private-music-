# v3-M8-7 证据包（11 条真机反馈）

> 日期：2026-12-23；分支 `v3/m5-library`；修复提交 `ebf8898a`（主体）+ `cd641e66`（独立审查修复）；版本 v2.5.4 build 6。
> 需求：`docs/requirements/2026-12-23-播放歌词与界面反馈修复.md`；计划：`docs/dev/v3-M8-7-plan.md`；真机清单：`docs/dev/v3-M8-7-device-checklist.md`。
> 真机：iPhone 15（iOS 27.2.1，USB `00008120-0014286E36C2601E`）；手机与电脑同 Wi-Fi；全能签 `http://192.168.2.246:8080`。

## 1 阶段状态

- [x] 静态闸（本地）29 道 + 29 考全绿；WSL swift test 1688/0 + 适配器 14/0
- [x] 独立代码审查（reviewer）高把握问题已逐条修复并复测（见 §2）
- [ ] CI 四绿 / IPA 产物（r118 多次 macOS runner 排队被取消，进行中）
- [ ] 真机安装与 11 条实测（见 §3）
- [ ] 独立裁判 + 最终包发群

## 2 取证明细（本地）

| 项 | 证据 |
|---|---|
| 基线 bug（旧 r116，Files 全选 887 首 → 打开后 3m45s 无回调） | `device/baseline/`（`import.log`：17:34:29Z presented → 17:38:14Z dismissed/cancelled；`picker_all_selected.png`；录屏 `baseline_import_all.mp4`） |
| 修复前快照（199/887 已认领、688 未认领） | `device/pre/data-snapshot.json` |
| 本地闸/逻辑测试 | 见本会话运行记录与 CI run 118 gates（success）/ logic 待跑 |

## 3 真机判据（待填）

见 `docs/dev/v3-M8-7-device-checklist.md`；结果与截图索引落本目录 `device/`。
