import XCTest
@testable import JZCore

/// T127：同录音换名/改名识别——日文汉字名 ↔ 英文罗马音。
/// 读音键只走系统词典 `JapaneseReading` → 唯一 `IdentityEngine`；
/// Linux（swift-corelibs-foundation 无 CoreFoundation 日文词典）回退为空、保持现有 `.toLatin` 行为。
final class IdentityJapaneseReadingTests: XCTestCase {
    /// 系统词典是否可用 + 平台回退：macOS/iOS 必须读出日文汉字名的拉丁转写；Linux 返回空、不崩。
    func testSystemDictionaryOrFallbackAvailability() {
        let words = JapaneseReading.latinWords("米津玄師")
        print("T127 JapaneseReading.latinWords(米津玄師) = \(words)")
        XCTAssertTrue(JapaneseReading.latinWords("").isEmpty)
        XCTAssertTrue(JapaneseReading.latinWords("Kenshi Yonezu").isEmpty,
                      "非日文脚本不产生读音键，保持既有拉丁键")
        #if os(iOS) || os(macOS)
        XCTAssertTrue(JapaneseReading.isAvailable)
        XCTAssertFalse(words.isEmpty, "系统日文词典应能读出日文汉字名")
        // 通用机制：系统词典读音键必须经唯一 IdentityEngine 生效（自洽断言，不依赖某个具体读法）。
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], [words.joined(separator: " ")]),
                      "实测系统词典读音=\(words)")
        // 文献常见罗马音（词典按常规读音给出即可匹配）：
        XCTAssertTrue(IdentityEngine.singerMatches(["宇多田ヒカル"], ["Hikaru Utada"]),
                      "系统词典读音应能匹配常见罗马音（宇多田ヒカル ↔ Hikaru Utada）")
        XCTAssertTrue(IdentityEngine.singerMatches(["宇多田ヒカル"], ["Utada Hikaru"]))
        // macOS 实测：系统词典对「米津玄師」读作 yonetsu / gen / shi（连写 yonetsugenshi），
        // 与官方 Kenshi Yonezu 有读音/切词差异（tsu↔zu、gen↔ken、玄+師 被切开）——
        // 由跨文字紧近似（IdentityEngine.readingNameMatches）匹配，打印实测值供 CI 日志核对。
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], ["Kenshi Yonezu"]),
                      "系统词典读音经跨文字紧近似应认出官方罗马音；实测读音=\(words)")
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], ["Yonezu Kenshi"]))
        #else
        XCTAssertFalse(JapaneseReading.isAvailable)
        XCTAssertTrue(words.isEmpty, "Linux 无 CoreFoundation 日文词典：返回空，不臆测")
        XCTAssertTrue(JapaneseReading.latinWords("たかはしほのか").isEmpty)
        #endif
    }

    /// 现有 `.toLatin` 行为不变：假名↔罗马音、中文拼音、括号别名都继续通过（Linux 也跑）。
    func testExistingToLatinBehaviorUnchangedForKanaAndPinyin() {
        XCTAssertTrue(IdentityEngine.singerMatches(["たかはしほのか"], ["Honoka Takahashi"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["Honoka Takahashi"], ["たかはしほのか"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["周杰伦"], ["Zhou Jielun"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["瑞葵(mizuki)"], ["mizuki"]))
    }

    /// 歌手匹配：日文汉字名 ↔ 罗马音（含换序）由系统词典读音键在同一套 `IdentityEngine` 认出。
    func testKanjiArtistNameMatchesRomajiAliases() {
        let words = JapaneseReading.latinWords("米津玄師")
        print("T127 system reading keys for 米津玄師 = \(words)")
        #if os(iOS) || os(macOS)
        XCTAssertFalse(words.isEmpty)
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], [words.joined(separator: " ")]),
                      "系统词典读音必须经由唯一 IdentityEngine 生效；实测读音=\(words)")
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], ["Kenshi Yonezu"]),
                      "日文汉字名 ↔ 罗马音名人应判同歌手；实测读音=\(words)")
        XCTAssertTrue(IdentityEngine.singerMatches(["米津玄師"], ["Yonezu Kenshi"]),
                      "换序罗马音也应判同歌手；实测读音=\(words)")
        XCTAssertTrue(IdentityEngine.singerMatches(["Kenshi Yonezu"], ["米津玄師"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["宇多田ヒカル"], ["Hikaru Utada"]),
                      "系统词典读音键对通用日文汉字名生效，不是单例")
        XCTAssertTrue(IdentityEngine.singerMatches(["宇多田ヒカル"], ["Utada Hikaru"]))
        #else
        XCTAssertTrue(words.isEmpty)
        XCTAssertFalse(IdentityEngine.singerMatches(["米津玄師"], ["Kenshi Yonezu"]),
                       "Linux 回退现有 .toLatin：日文汉字仍是中文拼音，本轮不臆测别名")
        #endif
    }

    /// T127（实测修正）跨文字紧近似：日文读音整名连写 ↔ 拉丁写法换序连写。
    /// 用 macOS CI 实测的读音样本（`yonetsu`+`gen`+`shi` = 米津玄師）在 Linux 也能单测规则本身。
    func testReadingNameApproximationMatchesMeasuredDictionaryReadingsTightly() {
        // 实测样本：yonetsu/gen/shi → yonetsugenshi ↔ Kenshi Yonezu / Yonezu Kenshi。
        XCTAssertTrue(IdentityEngine.readingNameMatches("yonetsugenshi", "Kenshi Yonezu"))
        XCTAssertTrue(IdentityEngine.readingNameMatches("yonetsugenshi", "Yonezu Kenshi"))
        // 常规读音：宇多田ヒカル、椎名林檎、藤井風。
        XCTAssertTrue(IdentityEngine.readingNameMatches("utadahikaru", "Hikaru Utada"))
        XCTAssertTrue(IdentityEngine.readingNameMatches("shiinaringo", "Sheena Ringo"))
        XCTAssertTrue(IdentityEngine.readingNameMatches("fujiikaze", "Fujii Kaze"))
        // 假名转写（いまは .toLatin 已覆盖，这里验证同一入口不误伤）。
        XCTAssertTrue(IdentityEngine.readingNameMatches("takahashihonoka", "Honoka Takahashi"))
        XCTAssertTrue(IdentityEngine.readingNameMatches("honokatakahashi", "Honoka Takahashi"))

        // 反例：另一个歌手的拉丁名、只对上一半、太长差异、非拉丁写法都不许通过。
        XCTAssertFalse(IdentityEngine.readingNameMatches("yonetsugenshi", "Takeshi Yonezu"))
        XCTAssertFalse(IdentityEngine.readingNameMatches("yonetsugenshi", "Yonezu Gen"),
                       "长度比 < 0.8 不许（不拿半个名字凑）")
        XCTAssertFalse(IdentityEngine.readingNameMatches("yonetsugenshi", "Kenshi Yone"),
                       "长度比 < 0.8 不许")
        XCTAssertFalse(IdentityEngine.readingNameMatches("yonetsugenshi", "Yonezu Yonezawa"),
                       "编辑距离超过长度/4 不许")
        XCTAssertFalse(IdentityEngine.readingNameMatches("shiinaringo", "Sheena Rings"),
                       "首尾字母不同不许")
        XCTAssertFalse(IdentityEngine.readingNameMatches("yonetsugenshi", "たかはしほのか"),
                       "跨文字近似只接受纯拉丁写法一侧")
        XCTAssertFalse(IdentityEngine.readingNameMatches("aimyon", "Aim"),
                       "长度 < 6 不做近似")
    }

    /// T127 罗马音近似规则（所有平台可测）：拉丁多词名仅允许「同词数 + 至少一词全等 + 其余长度≥4 且编辑距离≤1」。
    func testRomajiVariantMatchesOnlyTightMultiTokenNames() {
        XCTAssertTrue(IdentityEngine.singerMatches(["Genshi Yonezu"], ["Kenshi Yonezu"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["Yonezu Genshi"], ["Kenshi Yonezu"]))
        XCTAssertFalse(IdentityEngine.singerMatches(["Takeshi Yonezu"], ["Kenshi Yonezu"]),
                       "一个词差 2 个以上字母不能匹配")
        XCTAssertFalse(IdentityEngine.singerMatches(["Genshi"], ["Kenshi"]),
                       "单 token 名不参与近似匹配")
        XCTAssertFalse(IdentityEngine.singerMatches(["SawanoHiroyuki", "Genshi"],
                                                    ["SawanoHiroyuki", "Kenshi", "X"]),
                       "词数不同不匹配")
        XCTAssertFalse(IdentityEngine.singerMatches(["Genshi Yonezu"], ["Genshi Utada"]),
                       "没有全等词不匹配（只靠近似不能放宽）")
    }

    /// 反例不回归：不同歌手、studio/live 仍两首；T124 两类正反例保持。
    func testKanjiAliasDoesNotMergeDifferentArtistOrVersion() {
        #if os(iOS) || os(macOS)
        XCTAssertFalse(IdentityEngine.singerMatches(["米津玄師"], ["宇多田ヒカル"]))
        XCTAssertFalse(IdentityEngine.singerMatches(["米津玄師"], ["Hikaru Utada"]))
        let studio = RecordingRef(title: "Lemon", artists: ["米津玄師"], album: "BOOTLEG", duration: 245)
        let live = RecordingRef(title: "Lemon", artists: ["Kenshi Yonezu"],
                                album: "Kenshi Yonezu Billboard Live 2023", duration: 246)
        XCTAssertEqual(live.versionClass, .live)
        XCTAssertFalse(IdentityEngine.sameRecording(studio, live),
                       "歌手别名匹配也不能把 studio 与 live 合并")
        XCTAssertFalse(IdentityEngine.sameRecording(live, studio))
        let sameStudio = RecordingRef(title: "Lemon", artists: ["Kenshi Yonezu"], album: "BOOTLEG", duration: 246)
        XCTAssertTrue(IdentityEngine.sameRecordingExactTitle(studio, sameStudio),
                      "同歌名/同版本/同歌手别名/时长近的同一录音必须认成同一首")
        #endif
        XCTAssertFalse(IdentityEngine.singerMatches(["周杰伦"], ["林俊杰"]))
        XCTAssertFalse(IdentityEngine.sameRecordingExactTitle(
            RecordingRef(title: "愛", artists: ["米津玄師"], album: "A", duration: 200),
            RecordingRef(title: "藍", artists: ["米津玄師"], album: "A", duration: 200)),
            "同读音不同汉字歌名不靠读音合并（本轮只加歌手身份读音键）")
        XCTAssertFalse(IdentityEngine.singerMatches(["SawanoHiroyuki[nZk]", "瑞葵(mizuki)"],
                                                    ["SawanoHiroyuki[nZk]", "たかはしほのか"]))
        let lilaSStudio = RecordingRef(title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                       album: "LilaS", duration: 245)
        let lilaSLive = RecordingRef(title: "LilaS", artists: ["SawanoHiroyuki[nZk]"],
                                     album: "SawanoHiroyuki Billboard Live 2023", duration: 246)
        XCTAssertFalse(IdentityEngine.sameRecording(lilaSStudio, lilaSLive))
        XCTAssertTrue(IdentityEngine.sameRecording(
            lilaSStudio,
            RecordingRef(title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                         album: "LilaS", duration: 246.3)))
    }
}
