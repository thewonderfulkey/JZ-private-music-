# T95 代表行对比（实时录制（四平台各 1 次顺序请求），查询「晴天」）

数据：四平台真实搜索响应（QQ/网易/酷我/酷狗 各 20 行，共 80 行）：evidence\v3-M8-23\final\t95-live
规则：旧=组内保留排序最高（同分 QQ 优先）；新=组内保留信息最完整（可用封面 4/专辑 2/时长 1/歌手 1，同分保持排序在前）。
封面闸与产品同一规则（CoverMatch.acceptableRemoteURL）：http/https + host，拒收 singerimg/softhead 等歌手头像地址。

候选 80 行 → 去重后 71 组；新旧代表不同 0 组：


