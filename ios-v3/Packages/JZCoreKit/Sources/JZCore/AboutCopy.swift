import Foundation

/// 「关于」页的全部用户文案（K11；FR-MULTI-002/006、FR-SET-011、FR-DATA-007）。
///
/// 顺序：版本/构建号（由 `AboutScreen` 用 `AppVersion.display` 渲染，本文件不重复版本号）
/// → 数据在哪 → 续签与更新 → 数据保留规则 → 诊断与反馈 → 版权。
///
/// 口径：
/// - 留存三句保留关键词「覆盖安装」「换新机」「数据只在本机」（FR-MULTI-002）；
/// - 到期文案含「以实际签名工具为准」；不写「不上传」（识曲会上传音频片段，M7 已登记）；
/// - 不含 G15 禁用词（失败/错误/无法/超时/重试/暂无/网络/请稍后/不可用/不能播放）；
/// - 导出诊断不是备份：数据在哪/反馈/导出提示不出现“备份”。
public enum AboutCopy {
    // MARK: - 数据在哪

    public static let sectionData = "数据在哪"
    public static let dataLocation = "收藏、最近播放、搜索与识曲记录、设置：都在本机 App 里，不需要账号，每台设备各自独立、不同步。下载和导入的音乐默认在「文件 › JZ 音乐 › Download › Music」；导出的诊断文件在「文件 › JZ 音乐 › 诊断」。"

    // MARK: - 续签与更新

    public static let sectionRenewal = "续签与更新"
    public static let renewalExpiry = "这个版本是自签安装：免费 Apple ID 约 7 天到期，付费账号约 1 年；以实际签名工具为准。"
    public static let renewalUpdate = "到期前或收到新包时：用同一个 Apple ID 和同一个签名工具重新签名，直接覆盖安装（不要先删 App），收藏和下载会保留。新包由发包的人在群里或口头通知，App 不会自动检查更新。"

    // MARK: - 数据保留规则

    public static let sectionRetention = "数据保留规则"
    public static let retentionInstall = "覆盖安装（同一个签名身份、不先卸载）：数据保留。"
    public static let retentionUninstall = "卸载 App、换签名身份或换新机：本地数据会丢。"
    public static let retentionLocal = "不做备份同步，数据只在本机。"

    // MARK: - 诊断与反馈

    public static let sectionFeedback = "诊断与反馈"
    public static let sectionDiagnostics = "诊断"
    public static let diagnosticsHint = "在「播放 → 播放诊断」里查看和复制最近记录。"
    public static let feedback = "需要反馈时：点下面「导出诊断文件」，把导出的文件发给发包的人；里面有版本、设备、最近日志和设置摘要，不含音频。"
    public static let exportButtonTitle = "导出诊断文件"
    public static let exportHint = "单份 <5MB · 生成到「文件 › JZ 音乐 › 诊断」"

    // MARK: - 版权

    public static let copyright = "音乐与歌词来自第三方公开接口（QQ 音乐 / 网易云 / 酷我 / 酷狗），仅供个人使用；版权归各平台所有。"
}
