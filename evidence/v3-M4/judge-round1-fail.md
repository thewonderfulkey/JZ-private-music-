# M4 第 1 轮裁判：FAIL（证据时间戳与模拟器截图缺失）

> 保留原始判决，不删。第 1 轮证据包含 `evidence/v3-M4` 早期版本；修复后见 `judge.md`。

```
VERDICT: FAIL
REASONS:
- [本机判据] local-verify.txt ok=true，含「判据全过」；log_mtime ≥ git.commit_time。
- [闸+考试] gates.txt ok=true，13 道闸 + 13 场考试全绿；pbxproj 检查通过。
- [A-1 依赖方向演练] 内容满足，但 log_mtime=2026-12-13T04:58:04+00:00 < git.commit_time=2026-12-13T12:48:07Z（artifact 解包时区前移 8 小时），判 FAIL。
- [核心断言] executed=339 ≥ 323，failures=0。
- [播放页 UI 用例] 内容满足（8 tests, 0 failures, TEST SUCCEEDED），但 log_mtime=2026-12-13T05:03:46+00:00 < commit_time，判 FAIL。
- [CI 四 job] ci.ok=true，四 job 全 success。
- [模拟器截图] screenshots[] 共 22 张，但 simulator 侧仅 1 张 01-launch.png（发现启动页），不是「播放页封面态 + 歌词态」，判 FAIL。
- [版本单一源] ipa job success。
- [真机冒烟] lyrics-result.json ok=true，wordLevel/plain/seekBackToCurrent 均 true，时间 ≥ commit_time。
MUST_FIX:
- 重导 CI simulator 证据并记录真实产出时间（artifact 解包 —8h 需修正）。
- 补 ≥2 张模拟器播放页截图（封面态 + 歌词态），时间 ≥ commit_time。
- 01-launch.png 的旧时间戳同样要修正。
```
