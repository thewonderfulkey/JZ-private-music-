# 文档地图

> 当前主端：`ios-v3/`（iOS 17+ · v2.5.22）。首页见 [根目录 README](../README.md)。
> Android / Windows 旧端与本仓库 v2.4 旧线只作历史存档，不参与本轮更新与发布。

## 开始读（当前 iOS v3）

| 文档 | 看什么 |
|---|---|
| [QUICKSTART.md](QUICKSTART.md) | 下载、自签安装、首次使用、已知限制 |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 5 分钟架构导览：分层、唯一引擎、六个结构约束、数据与质量闸 |
| [RELEASE.md](RELEASE.md) | 构建、CI 五条线、出包审计、发布口径 |
| [FAQ.md](FAQ.md) | 安装、音源、身份、导入、识曲、数据迁移等常见问题 |
| [../CHANGELOG.md](../CHANGELOG.md) | 逐版本记录（含真机未验项） |

## 架构与需求（唯一来源）

| 文档 | 内容 |
|---|---|
| [requirements/2026-12-12-iOS重写-需求文档.md](requirements/2026-12-12-iOS重写-需求文档.md) | 行为唯一来源：FR / NFR / 口径 / 验收门 |
| [design/2026-12-13-架构设计/iOS重写-架构设计.md](design/2026-12-13-架构设计/iOS重写-架构设计.md) | 结构唯一来源：逐模块方案、引擎契约、数据、ADR |
| [requirements/FR-TRACE.md](requirements/FR-TRACE.md) | 需求 → 判据 → 证据追溯 |
| [dev/](dev/) | 每片计划、任务台账、HANDOFF |
| [knowledge/README.md](knowledge/README.md) | 知识库本体：可复用的根因/修法/验证路径卡 |
| [../evidence/](../evidence/) | 每片证据包：CI 日志、真机截图、manifest、裁判 |

## 视觉资产

- `images/v3/banner-light.png` / `banner-dark.png`：README 首图
- `images/v3/architecture.svg` / `.png`：v3 架构全景
- `images/v3/playback-flow.svg` / `.png`：一次点歌的旅程
- `images/v3/gallery-1.png` / `gallery-2.png`：真机界面拼图
- `images/v3/` 下的图片均来自 `evidence/` 中的真实构建与真机证据

## 历史存档（读之前先知道）

以下文档描述的是 **v2.4 旧线 / Android / Windows**，保留用于回溯，不代表当前 iOS v3 的实现：

- `ios/`、`IOS-*.md`、`FULL-TEST-CHECKLIST.md` 等：旧 iOS 线记录（旧线代码已冻结，`ios/FROZEN.md`）
- `DESKTOP-WINDOWS.md`、`INSTALL.md`、`AUTOMATION.md`：旧 Windows 端文档
- `DOWNLOAD-QUALITY.md`、`RECOGNITION.md`：旧版音质/识曲设计（v3 已在 `ios-v3/` 重写，口径以需求与架构为准）
- `podcast-sources-*.md`、`podcast-sources-compare.csv`：播客音源调研（未接入产品）
- `HANDOFF.md`：旧版 2.1.91 接手说明

> 旧端代码在 `android/`、`desktop/`、`ios/`，只读/存档；本轮发布只包含 iOS IPA。
