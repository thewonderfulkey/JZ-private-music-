# v3-M8 错误文案审计（20 条代表文案）

> 口径来源：`docs/dev/v3-M8-plan.md` K12 / FR-MULTI-007（NFR-MULTI-007）；文案唯一源 `ios-v3/Packages/JZCoreKit/Sources/JZCore/FailureCopy.swift`。
>
> 判定标准：
> 1. **无内部术语**：不出现 `http` / `url` / `json` / `timeout` / `domain` / `nsurl` / `avfoundation` / `fingerprint` / `wasm` / `token` / `rawValue` / `-1009` / `code=` / 小写平台码当平台名（`qq`/`netease`/`kuwo`/`kugou`/`local`）/「指纹」「组件」「会话」「转换」「引擎」「音频」「服务器返回」。
> 2. **失败类有下一步**：至少含一个可执行指引词（重试 / 稍后 / 检查网络 / 去设置 / 再试 / 确认 / 先下载 / 换一首 / 重新下载 / 打开 等）。
> 3. **对应测试**：`ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/ErrorCopyAuditTests.swift` 的 `auditEntries` 与本表同序、同类别名、同文案（20 条一一对应）。

## 一、20 条代表文案（原文 / 问题 / 改为 / 下一步）

| # | 类别 | 原文（M8 前） | 问题 | 改为（M8 后） | 下一步 |
|---|---|---|---|---|---|
| 1 | 离线 | 网络不可用，等网恢复后重试 | 无（已达标，保留） | 网络不可用，等网恢复后重试 | 等网恢复后重试 |
| 2 | 超时 | 请求超时，稍后重试 | 无（已达标，保留） | 请求超时，稍后重试 | 稍后重试 |
| 3 | 无源 | 这首暂无音源 | 只报事实，没有下一步 | 这首暂无音源，换一首再试 | 换一首再试 |
| 4 | 身份拒 | 音源身份不对，已拦下 | 只报事实，没有下一步 | 音源身份不对，已拦下，换一首再试 | 换一首再试 |
| 5 | 下载失败（中断） | 下载中断了，点重试继续 | 无（已达标，保留） | 下载中断了，点重试继续 | 点重试继续 |
| 6 | 文件丢失 | 文件不见了 | 只报事实，没有下一步（未解决清单行标签「文件丢失」保持原样） | 文件不见了，点重试重新下载 | 点重试重新下载 |
| 7 | 存储不足 | 存储空间不足 | 只报事实，没有下一步 | 存储空间不足，清理后再试 | 清理后再试 |
| 8 | 权限 | 权限未开启 | 没指出去哪开、没有下一步 | 权限未开启，去设置里打开再试 | 去设置里打开再试 |
| 9 | 搜索全平台 | 四个平台都没有结果，检查网络后重试 | 无（已达标，保留） | 四个平台都没有结果，检查网络后重试 | 检查网络后重试 |
| 10 | 识曲无权限 | 需要麦克风权限 / 到「设置 → JZ 音乐 → 麦克风」里打开再试。（另有「去设置」按钮） | 无（已达标，保留；整句=标题+说明+按钮） | 需要麦克风权限 / 到「设置 → JZ 音乐 → 麦克风」里打开再试。 | 去设置 → 打开麦克风再试 |
| 11 | 太小声 | 几乎没听到声音 / 确认声源还在放、手机是外放（没戴耳机）、音量别太小。 | 无（已达标，保留） | 几乎没听到声音 / 确认声源还在放、手机是外放（没戴耳机）、音量别太小。 | 确认声源还在放、手机外放、音量别太小 |
| 12 | 没听出来 | 这次没听出来 / 确认声源还在放、手机是外放（没戴耳机）、音量别太小。 | 无（已达标，保留） | 这次没听出来 / 确认声源还在放、手机是外放（没戴耳机）、音量别太小。 | 确认声源还在放、手机外放、音量别太小 |
| 13 | 通道失败 | 酷狗通道：指纹组件缺失。检查网络后再试一次。（原因链见 §二） | 暴露「指纹 / 组件 / 采集会话 / 音频转换 / 引擎」等内部术语，用户看不懂 | 酷狗通道：识别功能缺失。检查网络后再试一次。 | 检查网络后再试一次 |
| 14 | 助眠离线 | 现在没有网络，先下载才能听 | 无（已达标，保留） | 现在没有网络，先下载才能听 | 先下载才能听 |
| 15 | 源失效 | 这个环境音暂时取不到，稍后再试 | 无（已达标，保留） | 这个环境音暂时取不到，稍后再试 | 稍后再试 |
| 16 | 下载失败（助眠） | 「大雨」没下载成功，检查网络后再试 | 无（已达标，保留；点名环境音） | 「大雨」没下载成功，检查网络后再试 | 检查网络后再试 |
| 17 | 导出失败 | （无诊断导出文案；仅收藏导出：导出失败，稍后再试） | 新增诊断导出需要独立失败提示，不能与收藏导出混用，不能暴露内部错误码 | 导出诊断没成功，确认存储空间后再试 | 确认存储空间后再试（重新导出） |
| 18 | 未知错误 | 出了点问题，重试一次 | 无（已达标，保留；未知 token 不回显）/ B 站种子未命中另走「没搜到这首歌的原曲，稍后再试」 | 出了点问题，重试一次 | 重试一次 |
| 19 | 平台不可用 | `<平台 rawValue>` 暂不可用（如 `qq 暂不可用`） | 把小写平台码当平台名；平台显示名另写一套 | QQ音乐 暂时用不了，稍后重试（改用 `ShareText.displayName` 单一来源） | 稍后重试 |
| 20 | HTTP 状态 | 服务器返回 503 | 暴露 HTTP 状态码与「服务器返回」；普通用户不知道下一步 | 服务器暂时没响应，稍后重试 | 稍后重试 |

> 第 13 条「酷狗通道」为示例；网易通道同规则。整句由 `FailureCopy.recognizeChannelFailedDetail(FailureCopy.recognizeChannelFailure(通道名, 失败))` 生成，固定追加「检查网络后再试一次。」。

## 二、识曲通道原因去术语（10 条映射 + 同类 4 条）

| 内部原因（`FailureCopy.recognizeFailureReason`） | 原文（M8 前） | 改为（M8 后） |
|---|---|---|
| `recognize-fingerprint-missing` | 指纹组件缺失 | 识别功能缺失 |
| `recognize-fingerprint-empty` | 指纹为空 | 识别功能异常 |
| `recognize-fingerprint-failed` | 指纹生成失败 | 识别功能异常 |
| `recognize-fingerprint-timeout` | 指纹超时 | 识别功能反应太慢 |
| `recognize-no-input` | 没有麦克风输入 | 没有采到声音 |
| `recognize-converter` | 音频转换失败 | 声音处理没成功 |
| `recognize-engine` | 麦克风启动失败 | 麦克风没启动成功 |
| `recognize-capture-session` | 采集会话失败 | 麦克风被占用 |
| `audio-session-recognize-category` | 采集会话配置失败 | 麦克风被占用 |
| `audio-session-active` | 采集会话启动失败 | 麦克风没启动成功 |
| `recognize-kugou-short` | 录音太短 | 录音太短（保留） |
| `recognize-kugou-url` | 请求地址无效 | 请求没发出去 |
| `recognize-kugou` | 酷狗请求失败 | 识别请求没成功 |
| `recognize-netease` | 网易请求失败 | 识别请求没成功 |

- 「下一步」由 `recognizeChannelFailedDetail` 统一追加「检查网络后再试一次。」；`recognizeFailureReason` 只给可读原因。
- 说明：按「不得含 组件」的约定，3 条 `fingerprint-*` 用「识别功能…」而非「识别组件…」（与任务提示里的「识别组件缺失/异常/反应太慢」为同义微调，符号与语义不变）。

## 三、同步的既有断言（旧串 grep 确认，仅改必要）

| 文件 | 旧断言 | 新断言 |
|---|---|---|
| `Tests/JZCoreTests/RecognizeRulesTests.swift` | `指纹组件缺失` / `指纹生成失败` / `指纹超时` / `网易通道：指纹组件缺失` | `识别功能缺失` / `识别功能异常` / `识别功能反应太慢` / `网易通道：识别功能缺失` |
| `Tests/JZDomainTests/RecognizeEngineTests.swift` | `酷狗通道：请求超时，稍后重试；网易通道：指纹组件缺失` | `酷狗通道：请求超时，稍后重试；网易通道：识别功能缺失` |
| `Tests/JZCoreTests/SleepCopyTests.swift` | `testSleepFailureDoesNotFallBackToGenericHTTPMessage` 断言 `generic.contains("503")` | 断言 `generic` 含「稍后重试」、不含 `503`，且不等于助眠文案 |

> 其它旧串（`暂不可用`、`服务器返回`、`没有麦克风输入`、`音频转换失败` 等）全仓 grep：仅在 `FailureCopy.swift` 定义，无其它测试/工具依赖。

## 四、同类同步补齐（不在 20 条抽样内，按 FR-MULTI-007 一并去术语/补下一步）

`ErrorCopyAuditTests.testEveryNonAuditedFailureBranchAlsoGivesNextStep` 钉住 `.message(for:)` 的其余失败分支：

| 分支 | 原文（M8 前） | 改为（M8 后） | 下一步 |
|---|---|---|---|
| `.decodeFailed` | 数据解析失败 | 收到的数据不完整，稍后重试 | 稍后重试 |
| `.placeholderRejected` | 只拿到提示音，不是这首歌 | 只拿到提示音，不是这首歌，换一首再试 | 换一首再试 |
| `.encryptedRejected` | 音源是加密格式，不能播 | 这首歌的音源播不了，换一首再试 | 换一首再试 |
| `.fakeHTTP200` | 音源地址返回的是网页，不是音频 | 这个来源给的不是歌，换一首再试 | 换一首再试 |
| `.verifyFailed` | 音源校验没过 | 这个音源没通过检查，换一首再试 | 换一首再试 |

保持不变（有意）：`.cancelled` = 「已取消」（用户主动取消，不是失败，不加下一步）；`.cellularBlocked` = 「仅 Wi-Fi 下载已开启，连上 Wi-Fi 再下」（M5 真机证据引用文案，保持原样）。

## 五、未纳入本次审计的其它文案（登记，不在 20 条内）

- 空态/提示类：`discoverEmpty`、`discoverStaleNotice`、`discoverImageFailed`、`sleepDownloadPartial`、`exportFavoritesEmpty` 等，不属于「失败后需要下一步」的 20 条抽样；本轮未改。
- 若评审要求「全部 `FailureCopy` 常量逐条入审计」，建议 M9 另开一次全量清单（本次按 lead 冻结的 20 条代表文案执行）。

## 六、验证

- 测试：`ErrorCopyAuditTests`（20 条黑名单 + 下一步 + 专项：平台名/HTTP 状态/导出/未知错误/识曲原因/其余失败分支）。
- 实测（2026-12-19，WSL Swift 6.0.3）：`bash tools/dev/verify.sh --logic-only` → `Executed 1490 tests, with 0 failures`，基线 1375；`swift test --filter JZCoreTests` → `Executed 638 tests, with 0 failures`；日志 `build/verify-logic.log`。
- 审计表与本表同序的测试列表：`ErrorCopyAuditTests.auditEntries`（20 条）与 `expectedCategories`；文案取自 `FailureCopy`，改文案时两边同改。
