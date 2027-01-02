# T131 旧版本核查：杀进程后「灵动岛」/系统识曲卡片

- 日期：2027-01-02 23:1x（Asia/Shanghai）
- 触发：老板 2027-01-02 22:5x / turn 5：「我记得旧版本是不是做过，可以查看一下旧版本是如何做的」（针对「杀掉 App 进程后灵动岛也要关掉」）。
- 范围：旧 iOS 线 `ios/`（冻结只读）、旧 Android `android/`、旧 Windows 桌面 `desktop/`、以及 v3 的 git 历史。

## 查了什么 / 实测结果

1. **旧 iOS 线 `ios/` 没有实时活动/灵动岛**
   - 命令：`Get-ChildItem ios -Recurse -Include *.swift -File | Select-String -Pattern 'ActivityKit|Live Activity|灵动岛|ActivityAttributes|Activity<' -List | Measure-Object` → **Count = 0**。
   - 旧线识曲实现是 App 内的：`ios/JZMusicHelper/Views/RecognizeView.swift`、`RecognizeStage.swift`、`Services/KugouRecognizer.swift`、`Services/NeteaseRecognizer.swift`、`RecognizeResolveRules.swift`、`RecognizeScore.swift`；没有 `RecognizeModel.swift`、没有任何 Live Activity 属性/适配器。
2. **v3 第一次引入 ActivityKit 是 M8-25（T107 识曲后台小卡）**
   - 命令：`git log --oneline --reverse -S 'ActivityKit' -- ios-v3` → 第一条 `db00cc33 feat(v3-M8-25): T105-T107 更多菜单/分享卡片与歌曲/识曲持续与后台小卡（编译验证）`。
   - 即 v3 在此之前的版本（含 r47 之前所有版本）也没有灵动岛/实时活动；T107 之前识曲只在 App 内（T107 才加「离开 App 不停 + 灵动岛」）。
3. **旧 Android `android/`**：识曲是 App 内独立页 `app/src/main/java/com/jz/musichelper/ui/RecognizeScreen.kt`（`onDispose { AppState.cancelRecognize() }` 离开页面即取消）；`PlayerService` 的常驻通知是**播放**前台服务，不是识曲；没有识曲系统卡片/悬浮窗。杀掉进程后自然没有可残留的识曲卡片。
4. **旧 Windows 桌面 `desktop/`**：识曲是 App 内窗口 `desktop/src/main/kotlin/com/jz/musichelper/ui/RecognizeScreen.kt` + `data/VoiceCapture.kt`；没有系统级识曲卡片。
5. **旧版本没有「强杀后关岛」的代码可抄**：旧线（iOS/Android/Windows）都没有实时活动这类「系统托管、App 进程外持续显示」的界面；v3 的灵动岛是 M8-25 新增、由 ActivityKit 托管。App 被多任务划掉/强杀时系统不回调 App、也没有本地 API 能立刻结束活动（只能正常终止时尽力 end + 下次启动清残留 + 系统上限兜底）。

## 结论

旧版本没有做过「杀进程后灵动岛消失」——它们当时没有灵动岛/实时活动；旧 Android 的常驻通知只属于播放，和识曲无关。iOS 实时活动在强杀瞬间无法本地收起是平台限制，不引入服务器推送/transient（见 `docs/requirements/2027-01-02-识曲灵动岛收口.md` §3.4、§4、§7）。
