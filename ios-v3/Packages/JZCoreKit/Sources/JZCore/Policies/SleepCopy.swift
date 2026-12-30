import Foundation

/// M7-S3 助眠的非错误文案唯一出处（错误/空态在 `FailureCopy`；G15 只扫 Features 字面量）。
///
/// 口径：旧版交互与文案保留（A.2 16 条）；错误不再夹系统英文/HTTP 码、不再 4s 自动消失；
/// 「点名字」打开音量/下载 sheet（不是直接下载），footer 文案已按实际行为改写。
public enum SleepCopy {
    // MARK: - 入口 / 外壳

    public static let pageTitle = "助眠"
    public static let openSidebarLabel = "打开侧边栏"
    public static let sidebarBrand = "JZ 音乐助手"
    public static let sidebarTagline = "把夜里的声音调好"
    public static let sidebarEntryTitle = "助眠模式"
    public static let sidebarEntrySubtitle = "84 种环境音 · 定时淡出"

    // MARK: - 搭配组合

    public static let presetsTitle = "搭配组合"
    public static let presetsHint = "点一下整组调出来"
    public static let presetSaveCard = "存下当前混音"
    public static let savePresetTitle = "保存为搭配组合"
    public static let savePresetPlaceholder = "给它起个名字"
    public static let savePresetMessage = "会存下当前这几层和各自的音量，下次一键调出来。"
    public static let savePresetConfirm = "保存"
    public static let cancel = "取消"
    public static let defaultPresetName = "我的组合"

    /// 自定义组合卡副行：`mix` 中的声音名用 " + " 连接；全空回退 "N 层"。
    public static func presetCaption(_ names: [String], count: Int) -> String {
        names.isEmpty ? "\(count) 层" : names.joined(separator: " + ")
    }

    public static func deletePresetLabel(_ name: String) -> String {
        "删除组合「\(name)」"
    }

    // MARK: - 网格 / 页脚

    public static let footerHint = "点左边图标开一层，拖动卡里的滑杆单独调音量；点名字可调音量/下载。"

    public static func footerUsage(downloaded: Int, localBytes: Int64, cacheBytes: Int64) -> String {
        "已下载 \(downloaded) 个 · 本地 \(ByteText.text(localBytes)) · 缓存 \(ByteText.text(cacheBytes))"
    }

    public static func soundAccessibilityLabel(_ name: String, category: String) -> String {
        "\(name)，\(category)"
    }

    public static func soundAccessibilityValue(isOn: Bool, level: Float) -> String {
        "\(isOn ? "开" : "关")，音量 \(Int((level * 100).rounded()))%"
    }

    /// 加载态统一短文案（卡片 a11y / 混音条播放键 a11y；不用于混音条标题，标题见 `mixBarPreparing`）。
    public static let loadingLabel = "加载中"

    /// 准备中（spinner）时卡片的无障碍值：明确读作“加载中”，不把未出声说成开/关+音量。
    public static func soundLoadingAccessibilityValue(isOn: Bool) -> String {
        "\(isOn ? "开" : "关")，\(loadingLabel)"
    }

    public static func toggleLayerLabel(_ name: String, isOn: Bool) -> String {
        "\(isOn ? "关掉" : "打开") \(name)"
    }

    // MARK: - 混音条

    public static func mixBarPlaying(_ count: Int) -> String { "正在播放（\(count)）" }
    /// `.preparing` 且尚无任何层出声时的混音条标题（12-21：不得把加载中说成“正在播放”）。
    public static func mixBarPreparing(_ count: Int) -> String { "正在加载（\(count)）" }
    public static func mixBarPaused(_ count: Int) -> String { "已暂停（\(count)）" }
    public static func mixBarRetained(_ count: Int) -> String { "已停止 · \(count) 层保留" }
    public static func mixBarSummary(_ names: [String]) -> String { names.joined(separator: " + ") }
    public static let mixBarResetLabel = "重置：取消全部勾选并恢复默认音量"
    public static let mixBarPlayLabel = "播放"
    public static let mixBarPauseLabel = "暂停"

    // MARK: - 定时

    public static let timerButton = "定时"
    public static let timerDialogTitle = "定时关闭"
    public static let timerCustom = "自定义…"
    public static let timerCustomTitle = "自定义定时"
    public static let timerCustomPlaceholder = "分钟（1–720）"
    public static let timerCustomConfirm = "开始"
    public static let timerCustomInvalid = "请输入 1–720 分钟"
    public static let timerCustomMessage = "到点后先淡出 30 秒再停。"
    public static let timerClose = "关闭定时"
    public static let timerMessage = "到点后先淡出 30 秒再停，明晚点一下就能原样回来。"
    public static let timerFading = "淡出中"
    public static let timerCountdownLabel = "剩余时间"

    public static func timerMinutes(_ minutes: Int) -> String { "\(minutes) 分钟" }

    public static func timerCountdown(_ remainingSeconds: Int) -> String {
        let clamped = max(0, remainingSeconds)
        return "\(clamped / 60):\(String(format: "%02d", clamped % 60))"
    }

    // MARK: - 下载与存储

    public static let libraryMenuLabel = "下载与存储"
    public static let libraryMenuTitle = "下载与存储"
    public static let clearCacheTitle = "清理播放缓存"
    public static let removeAllDownloadsTitle = "删除全部已下载"

    public static func downloadCategoryTitle(_ categoryName: String) -> String {
        "下载「\(categoryName)」全部"
    }

    public static let volumeDone = "完成"
    public static let volumeDownloaded = "已下载到本地，飞行模式也能听"
    public static let volumeNotDownloaded = "还没下载，播放时会先缓存"
    public static let volumeDownload = "下载"
    public static let volumeDelete = "删除"
    public static let volumeDownloading = "下载中…"
    public static let volumeTurnOff = "关掉这一层"
    public static let volumeTurnOn = "打开这一层"

    public static func volumeLevel(_ percent: Int) -> String { "音量 \(percent)%" }

    // MARK: - 助眠钢琴（T80）

    public static let pianoName = "助眠钢琴"
    public static let pianoEnglish = "Sleep Piano"
    public static let pianoNext = "下一首"
    public static let pianoNextBatch = "换一批"
    public static let pianoModeSequential = "顺序"
    public static let pianoModeShuffle = "随机"
    public static let pianoSheetTitle = "助眠钢琴"
    public static let pianoEmpty = "歌单还没准备好，稍后再点一次"
    public static let pianoLoading = "正在准备钢琴曲"
    public static let pianoCurrentPrefix = "正在播放"

    public static func pianoCurrent(_ title: String, _ artist: String) -> String {
        artist.isEmpty ? "\(pianoCurrentPrefix)：\(title)" : "\(pianoCurrentPrefix)：\(title) — \(artist)"
    }

    public static func pianoTrackMeta(_ title: String, _ artist: String) -> String {
        artist.isEmpty ? title : "\(title) — \(artist)"
    }

    public static func pianoModeLabel(_ mode: String) -> String {
        mode == "shuffle" ? pianoModeShuffle : pianoModeSequential
    }

    public static func pianoPosition(_ index: Int, _ total: Int) -> String {
        total > 0 ? "\(index)/\(total)" : ""
    }

    public static let pianoNextAccessibility = "播放下一首钢琴曲"
    public static let pianoNextBatchAccessibility = "换一批钢琴曲"
    public static let pianoSheetHint = "公开精选助眠钢琴歌单，只缓存当前与下一首"

    public static func pianoModeButton(_ label: String) -> String {
        "播放模式：\(label)"
    }

    public static let downloadedBadgeLabel = "已下载"

    // MARK: - 提示 / 锁屏

    public static let noticeDismiss = "知道了"
    public static let nowPlayingTitle = "助眠模式"
    public static let nowPlayingEmpty = "未选择声音"
    public static let nowPlayingLoop = "整夜循环"
    public static let nowPlayingTimed = "定时中"
}
