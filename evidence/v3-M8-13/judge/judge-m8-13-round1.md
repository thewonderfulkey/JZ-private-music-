# v3-M8-13 独立裁判报告 · 第一轮（FAIL，2026-12-27T01:01:39+08:00）

- 审查对象：`evidence/v3-M8-13/`（manifest/README/HANDOFF/plan/CI/本地日志/真机截图/IPA/知识库）；只读，未读产品/测试源码，未联网，未运行 iOS/UI，未操作手机。
- 结论：**FAIL**，4 项 MUST_FIX（均为 docs/evidence 自洽/收尾问题；产品/CI/真机事实本身核对一致）。

## MUST_FIX（第一轮）

1. 三份主文档仍处于「独立裁判待填」状态：README L3/L79/L91/§7、HANDOFF L1/L4/L27/L45/L62/L67/L69、plan L69 的占位语；manifest `judge.verdict=null`、`judge_history=[]`、`pending_fields.judge` 与「pending_fields 只剩独立裁判」表述。
2. `HANDOFF §4` git 状态过期：写「docs/evidence 未提交、之后主代理提交会推进 HEAD」，实际 HEAD `f2d67996` 为 docs/evidence-only 提交、tracked 工作区干净。
3. T33 墙钟时间与配图不一致：文档把 `22:35:11.034→12.066→13.100` 配到「4:03→0:00→0:01」；实际 mtime：`21-t33-04.png`（4:03）=22:35:07.941、`05`（0:00）=08.959、`06`（0:01）=09.995；11.034/12.066/13.100 对应 `07/08/09`（0:02/0:03/0:04）。
4. `HANDOFF §8` 仍把旧 goal 记为 active；收尾时应按规则处理并写入实际状态。

## 核对通过项

- manifest：171 files 唯一、0 空 hash、171/171 bytes+sha256 一致；15/15 criteria ok、evidence 路径全部存在。
- 本地：Core 1792/0、适配器 37/0、33 闸+33 考 66/66、pbxproj 140 对象 3 target、KB 29 张。
- CI：verify-fast #39（de729c31）、#40（1862f1b6）、#41（34071c72）三 job success；UI #36（de729c31，8 类 45 条）43/45（2 失败为测试脚本）；最终 UI #37（34071c72，DownloadsUITests 11/0 TEST SUCCEEDED）；IPA #16/#17 success。
- IPA：r17 6,827,424 B / sha256 `a0a3eac9…` / 主二进制 22,664,240 B / `2a1209be…` / audit 16/16；r16 6,819,404 B / `debbf90f…` / audit 16/16；版本 2.5.10 (13)。
- 真机：r16 22:30:53、r17 22:53:52 均 `Installation succeed`；关键截图存在且与文字相符（T26/T27/T28/T29/T31/T32/T33）；T25 429 红线、T30 未删除、T33 ~1s 均如实登记，未冒充真机通过。

## 非阻塞建议

- 把 T25 的酷我 HTTP 429 只读探测原始响应补入 evidence（或注明仅有现场记录）。
