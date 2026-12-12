# FR 追溯表（NFR-ARCH-010 · 架构 §11.6）

> 规则：每个 FR 登记 `FR-ID → 判据实现位置（测试名/闸号/真机用例）→ 证据路径 → 状态`。
> 状态四级：**未开始 / 有判据 / 通过（自动） / 已验（真机）**。
> 涉及真机的 FR 不写「已验」就是未完成（只有真机跑过才叫已验）。

## M1 数据地基（2026-12-13）

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-DATA-001 旧数据全量迁移（九类枚举；需求原文「八类」= 除播放缓存外的八类必须无损） | `MigrationEngineTests.testDryRunCountsAllNineCategories`（九类计数）；真机用 v2.4.234 数据跑 dry-run：收藏 252 / 最近 50 / 搜索 20 / 识曲 36 / 歌单 1 / 下载记录 688（文件 688/688 在）/ 设置 12 键 / 旁车 1359 / 播放缓存 21 | [dryrun-real.json](../../evidence/v3-M1/device/dryrun-real.json)、[device/README.md](../../evidence/v3-M1/device/README.md) | **有判据**（复制比对留 M9 真机迁移实跑） |
| FR-DATA-002 幂等 / 完成标记 / 断点续跑 / 失败不丢原数据 | `testSecondRunIsIdempotentAndSkipsDoneWork`、`testResumeAfterInterruptionContinuesRemainingCategories`、`testWritesOnlyUnderDataDirectory` | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）** |
| FR-DATA-003 回滚安全（旧文件永不改写，只写新目录） | `testWritesOnlyUnderDataDirectory`（写入路径全在 `Data/` 下）+ `LegacySource` 协议无写方法（结构性：编译器挡住写旧文件） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）** |
| FR-SET-001 设置分组/键集合（M1 只落存储层，页面在 M5） | `SettingsStoreTests.testDefaultsBeforeAnySave`（16 个类型化 key 的默认值） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **有判据**（页面未做） |
| FR-SET-002 外观三档切换立即生效、重启保留 | `testSetPersistsAndReloads`（写入→重载仍是新值）、`testClampingOnSet`（非法值回默认） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）**（UI 生效在 M5） |
| FR-SET-013 设置唯一实例（禁止第二份 SettingsStore） | `testTwoConsumersSeeSameValueAndChanges`（同一实例两个消费者都收到变更）+ 闸 G05（禁止 `static let shared`，含考试） | [gates.txt](../../evidence/v3-M1/gates.txt) | **通过（自动）** |

## M1 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G05 | 新增 `static let shared` / 文件级可写全局 | `g05_singleton_whitelist_test.py`（6 种写法必红 / 合规必绿） | [gates.txt](../../evidence/v3-M1/gates.txt) |
| G10 | `Diagnostics` 读 API 出现在非诊断模块 | `g10_diagnostics_read_test.py`（读 API 必红 / 写诊断必绿） | [gates.txt](../../evidence/v3-M1/gates.txt) |

## 未接线说明（诚实登记）

- `MigrationEngine` 已实现且判据通过，但**尚未接进 App 启动**：真正跑复制属于 M9「迁移实跑」，本片只交引擎 + 只读演练证据，避免在无 UI 提示时改写用户数据。
- 设置页（FR-SET-001 的界面）在 M5；本片只交唯一实例与持久化，AppContainer 已注入并加载。
