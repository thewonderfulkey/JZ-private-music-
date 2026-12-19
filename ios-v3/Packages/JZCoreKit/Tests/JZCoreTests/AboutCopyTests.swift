import XCTest
@testable import JZCore

final class AboutCopyTests: XCTestCase {
    private let g15BannedWords = ["失败", "错误", "无法", "超时", "重试", "暂无", "网络", "请稍后", "不可用", "不能播放"]

    /// 关于页全部 16 条文案（与 `AboutCopy` 符号一一对应）。
    private var allCopy: [(String, String)] {
        [
            ("sectionData", AboutCopy.sectionData),
            ("dataLocation", AboutCopy.dataLocation),
            ("sectionRenewal", AboutCopy.sectionRenewal),
            ("renewalExpiry", AboutCopy.renewalExpiry),
            ("renewalUpdate", AboutCopy.renewalUpdate),
            ("sectionRetention", AboutCopy.sectionRetention),
            ("retentionInstall", AboutCopy.retentionInstall),
            ("retentionUninstall", AboutCopy.retentionUninstall),
            ("retentionLocal", AboutCopy.retentionLocal),
            ("sectionFeedback", AboutCopy.sectionFeedback),
            ("sectionDiagnostics", AboutCopy.sectionDiagnostics),
            ("diagnosticsHint", AboutCopy.diagnosticsHint),
            ("feedback", AboutCopy.feedback),
            ("exportButtonTitle", AboutCopy.exportButtonTitle),
            ("exportHint", AboutCopy.exportHint),
            ("copyright", AboutCopy.copyright),
        ]
    }

    // MARK: - 数据保留三句（FR-MULTI-002 / K11）

    func testRetentionThreeSentencesKeepRequiredKeywords() {
        XCTAssertEqual(AboutCopy.sectionRetention, "数据保留规则")
        XCTAssertEqual(AboutCopy.retentionInstall, "覆盖安装（同一个签名身份、不先卸载）：数据保留。")
        XCTAssertEqual(AboutCopy.retentionUninstall, "卸载 App、换签名身份或换新机：本地数据会丢。")
        XCTAssertEqual(AboutCopy.retentionLocal, "不做备份同步，数据只在本机。")

        XCTAssertTrue(AboutCopy.retentionInstall.contains("覆盖安装"))
        XCTAssertTrue(AboutCopy.retentionInstall.contains("数据保留"))
        XCTAssertTrue(AboutCopy.retentionUninstall.contains("换新机"))
        XCTAssertTrue(AboutCopy.retentionUninstall.contains("本地数据会丢"))
        XCTAssertTrue(AboutCopy.retentionLocal.contains("数据只在本机"))
    }

    // MARK: - 数据在哪（FR-MULTI-006 第 2 项）

    func testDataLocationDescribesLocalOnlyStorage() {
        XCTAssertEqual(AboutCopy.sectionData, "数据在哪")
        let text = AboutCopy.dataLocation
        XCTAssertTrue(text.contains("本机"), "必须说明数据只在本机：\(text)")
        XCTAssertTrue(text.contains("不需要账号"), "必须说明不需要账号：\(text)")
        XCTAssertTrue(text.contains("各自独立") && text.contains("不同步"),
                      "必须说明每台设备各自独立、不同步：\(text)")
        XCTAssertTrue(text.contains("文件 › JZ 音乐 › Download › Music"),
                      "必须说明下载/导入音乐的位置：\(text)")
        XCTAssertTrue(text.contains("文件 › JZ 音乐 › 诊断"),
                      "必须说明导出诊断的位置：\(text)")
        XCTAssertFalse(text.contains("备份"), "数据在哪不写“备份”（导出诊断不是备份）：\(text)")
        XCTAssertFalse(text.contains("诊断备份"), "不得把诊断导出说成备份：\(text)")
    }

    // MARK: - 续签与更新（FR-MULTI-006 第 3 项）

    func testRenewalCoversExpiryAndUpdate() {
        XCTAssertEqual(AboutCopy.sectionRenewal, "续签与更新")
        let expiry = AboutCopy.renewalExpiry
        XCTAssertTrue(expiry.contains("免费 Apple ID"), "到期文案要点名免费 Apple ID：\(expiry)")
        XCTAssertTrue(expiry.contains("7 天"), "免费 Apple ID 约 7 天：\(expiry)")
        XCTAssertTrue(expiry.contains("付费账号"), "到期文案要点名付费账号：\(expiry)")
        XCTAssertTrue(expiry.contains("1 年"), "付费账号约 1 年：\(expiry)")
        XCTAssertTrue(expiry.contains("到期"), "到期文案要说明到期：\(expiry)")
        XCTAssertTrue(expiry.contains("以实际签名工具为准"), "到期文案必须加「以实际签名工具为准」：\(expiry)")

        let update = AboutCopy.renewalUpdate
        XCTAssertTrue(update.contains("同一个 Apple ID"), "更新要固定同一个 Apple ID：\(update)")
        XCTAssertTrue(update.contains("同一个签名工具"), "更新要固定同一个签名工具：\(update)")
        XCTAssertTrue(update.contains("覆盖安装"), "更新方式必须写覆盖安装：\(update)")
        XCTAssertTrue(update.contains("不要先删 App"), "要提醒不要先删 App：\(update)")
        XCTAssertTrue(update.contains("不会自动检查更新"), "要说明 App 不会自动检查更新：\(update)")
        XCTAssertTrue(update.contains("新包"), "要说明新包怎么来：\(update)")
    }

    // MARK: - 怎么反馈 / 导出诊断（FR-MULTI-006 第 4 项 / FR-MULTI-004）

    func testFeedbackDiagnosticsAndExportCopy() {
        XCTAssertEqual(AboutCopy.sectionFeedback, "诊断与反馈")
        XCTAssertEqual(AboutCopy.sectionDiagnostics, "诊断")
        XCTAssertEqual(AboutCopy.exportButtonTitle, "导出诊断文件")
        XCTAssertTrue(AboutCopy.diagnosticsHint.contains("播放诊断"),
                      "诊断提示要指向播放诊断：\(AboutCopy.diagnosticsHint)")
        XCTAssertTrue(AboutCopy.diagnosticsHint.contains("查看") && AboutCopy.diagnosticsHint.contains("复制"),
                      "诊断提示要说明可查看/复制：\(AboutCopy.diagnosticsHint)")

        let feedback = AboutCopy.feedback
        XCTAssertTrue(feedback.contains("导出诊断文件"), "怎么反馈要引导导出诊断：\(feedback)")
        XCTAssertTrue(feedback.contains("发包的人"), "怎么反馈要说发给发包的人：\(feedback)")
        XCTAssertTrue(feedback.contains("不含音频"), "要说明文件不含音频：\(feedback)")
        XCTAssertTrue(feedback.contains("版本") && feedback.contains("设备") && feedback.contains("日志"),
                      "要说明诊断文件里有什么：\(feedback)")

        let hint = AboutCopy.exportHint
        XCTAssertTrue(hint.contains("5MB"), "导出提示要写单份大小上限：\(hint)")
        XCTAssertTrue(hint.contains("文件 › JZ 音乐 › 诊断"), "导出提示要写生成位置：\(hint)")
        XCTAssertFalse(feedback.contains("备份"), "反馈文案不写“备份”：\(feedback)")
        XCTAssertFalse(hint.contains("备份"), "导出提示不写“备份”：\(hint)")
        XCTAssertFalse(AboutCopy.exportButtonTitle.contains("备份"), "按钮不叫备份")
    }

    // MARK: - 关于页四项（FR-MULTI-006）

    func testFourAboutItemsHaveKeyCopy() {
        // 第 1 项：版本/构建号。AboutCopy 不硬编码版本号，由 AboutScreen 用 AppVersion.display 渲染（单一来源）。
        for (name, text) in allCopy {
            XCTAssertFalse(text.contains("2.5.0"), "\(name) 不应硬编码包版本，版本由 AppVersion.display 渲染")
            XCTAssertFalse(text.contains("构建号"), "\(name) 不应重复写构建号标题")
        }

        // 第 2 项：数据在哪。
        XCTAssertFalse(AboutCopy.sectionData.isEmpty)
        XCTAssertTrue(AboutCopy.dataLocation.contains("本机"))

        // 第 3 项：续签到期与更新方式。
        XCTAssertFalse(AboutCopy.sectionRenewal.isEmpty)
        XCTAssertTrue(AboutCopy.renewalExpiry.contains("以实际签名工具为准"))
        XCTAssertTrue(AboutCopy.renewalUpdate.contains("覆盖安装"))

        // 第 4 项：怎么反馈（导出诊断）。
        XCTAssertFalse(AboutCopy.sectionFeedback.isEmpty)
        XCTAssertTrue(AboutCopy.feedback.contains("导出诊断文件"))
        XCTAssertEqual(AboutCopy.exportButtonTitle, "导出诊断文件")
    }

    // MARK: - 版权 / 禁用词 / 口径

    func testCopyrightKeepsThirdPartyWording() {
        XCTAssertTrue(AboutCopy.copyright.contains("第三方公开接口"))
        XCTAssertTrue(AboutCopy.copyright.contains("版权归各平台所有"))
        XCTAssertTrue(AboutCopy.copyright.contains("仅供个人使用"))
        XCTAssertTrue(AboutCopy.copyright.contains("QQ 音乐"))
    }

    func testAboutCopyAvoidsG15BannedWordsAndUploadClaim() {
        for (name, text) in allCopy {
            XCTAssertFalse(text.isEmpty, "\(name) 不能为空")
            for word in g15BannedWords {
                XCTAssertFalse(text.contains(word), "\(name) 含 G15 禁用词「\(word)」：\(text)")
            }
            XCTAssertFalse(text.contains("不上传"), "\(name) 不能写「不上传」（识曲会上传音频片段）：\(text)")
            XCTAssertFalse(text.contains("上传"), "\(name) 不应出现「上传」口径：\(text)")
            XCTAssertFalse(text.contains("诊断备份"), "\(name) 不得把诊断导出叫备份：\(text)")
        }
    }

    func testSectionTitlesAreNonEmptyAndDistinct() {
        let titles = [AboutCopy.sectionData, AboutCopy.sectionRenewal, AboutCopy.sectionRetention,
                      AboutCopy.sectionFeedback, AboutCopy.sectionDiagnostics]
        XCTAssertEqual(Set(titles).count, titles.count, "分组标题不应重复")
        for title in titles {
            XCTAssertFalse(title.isEmpty)
        }
        XCTAssertEqual(AboutCopy.sectionData, "数据在哪")
        XCTAssertEqual(AboutCopy.sectionRenewal, "续签与更新")
        XCTAssertEqual(AboutCopy.sectionRetention, "数据保留规则")
        XCTAssertEqual(AboutCopy.sectionFeedback, "诊断与反馈")
        XCTAssertEqual(AboutCopy.sectionDiagnostics, "诊断")
    }
}
