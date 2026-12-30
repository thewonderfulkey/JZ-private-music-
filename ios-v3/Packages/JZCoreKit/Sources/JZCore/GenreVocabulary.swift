import Foundation

/// 曲风标签类别（T82）：曲风/流派为主 + 语言/地区、年代、情绪/场景、乐器。
public enum GenreCategory: String, Codable, CaseIterable, Sendable, Equatable {
    case genre
    case language
    case era
    case mood
    case instrument

    /// 展示/编辑分组标题。
    public var title: String {
        switch self {
        case .genre: return "曲风/流派"
        case .language: return "语言/地区"
        case .era: return "年代"
        case .mood: return "情绪/场景"
        case .instrument: return "乐器"
        }
    }
}

/// 受控词表条目：规范名、类别、曲风大类（family，仅曲风/流派）与别名。
public struct GenreTerm: Equatable, Sendable {
    public let name: String
    public let category: GenreCategory
    public let family: String?
    public let aliases: [String]

    public init(name: String, category: GenreCategory, family: String? = nil, aliases: [String] = []) {
        self.name = name
        self.category = category
        self.family = family
        self.aliases = aliases
    }
}

/// 曲风受控词表（T81 / T82）：规范名、类别、曲风层级、别名映射、ID3 数字流派码、
/// 配额与年代推导的唯一实现。UI / 存储 / 外部来源适配器都只调这里；未命中一律丢弃，不猜。
public enum GenreVocabulary {
    /// 未知 / 无可靠来源时的展示名（不猜）。
    public static let unknown = "未分类"
    public static var maxTagsPerTrack: Int { GenrePolicies.maxTagsPerTrack }
    public static var targetMinimumTags: Int { GenrePolicies.targetMinimumTags }

    /// 各类上限的展示文案（唯一从 `GenrePolicies` 生成，UI 不再另写一份配额）。
    public static var quotaDescription: String {
        GenreCategory.allCases
            .map { "\($0.title)≤\(GenrePolicies.maxCount(for: $0))" }
            .joined(separator: "、")
    }

    /// 受控词表（规范名），顺序即展示/选择顺序。
    /// 曲风参考网易/QQ/酷我/酷狗常见大类分层，自建叶子词；其他类别按语言地区、年代、情绪场景、乐器。
    public static let terms: [GenreTerm] = [
        // 曲风/流派：流行
        GenreTerm(name: "流行", category: .genre, family: "流行", aliases: ["pop", "top 40", "流行乐", "流行音乐"]),
        GenreTerm(name: "华语流行", category: .genre, family: "流行", aliases: ["mandopop", "chinese pop", "c-pop", "国语流行", "华语流行乐", "华语流行音乐"]),
        GenreTerm(name: "粤语流行", category: .genre, family: "流行", aliases: ["cantopop", "canto-pop", "粤语歌", "广东歌", "粤语流行乐"]),
        GenreTerm(name: "欧美流行", category: .genre, family: "流行", aliases: ["western pop", "欧美流行音乐"]),
        GenreTerm(name: "日韩流行", category: .genre, family: "流行", aliases: ["j-pop", "k-pop", "jpop", "kpop", "日系流行", "韩流"]),
        GenreTerm(name: "独立流行", category: .genre, family: "流行", aliases: ["indie pop", "独立流行乐"]),
        GenreTerm(name: "流行摇滚", category: .genre, family: "流行", aliases: ["pop rock", "poprock"]),
        // 曲风/流派：摇滚
        GenreTerm(name: "摇滚", category: .genre, family: "摇滚", aliases: ["rock", "rock & roll", "rock and roll", "rock n roll", "摇滚乐"]),
        GenreTerm(name: "经典摇滚", category: .genre, family: "摇滚", aliases: ["classic rock"]),
        GenreTerm(name: "另类摇滚", category: .genre, family: "摇滚", aliases: ["alternative", "alternative rock", "alt rock", "另类音乐"]),
        GenreTerm(name: "独立摇滚", category: .genre, family: "摇滚", aliases: ["indie rock"]),
        GenreTerm(name: "硬摇滚", category: .genre, family: "摇滚", aliases: ["hard rock"]),
        GenreTerm(name: "朋克", category: .genre, family: "摇滚", aliases: ["punk", "punk rock", "pop punk", "朋克摇滚"]),
        GenreTerm(name: "后摇", category: .genre, family: "摇滚", aliases: ["post-rock", "post rock"]),
        GenreTerm(name: "迷幻摇滚", category: .genre, family: "摇滚", aliases: ["psychedelic", "psychedelic rock", "psychadelic"]),
        GenreTerm(name: "垃圾摇滚", category: .genre, family: "摇滚", aliases: ["grunge"]),
        GenreTerm(name: "后朋克", category: .genre, family: "摇滚", aliases: ["post-punk", "post punk"]),
        GenreTerm(name: "数学摇滚", category: .genre, family: "摇滚", aliases: ["math rock"]),
        GenreTerm(name: "器乐摇滚", category: .genre, family: "摇滚", aliases: ["instrumental rock"]),
        GenreTerm(name: "南方摇滚", category: .genre, family: "摇滚", aliases: ["southern rock"]),
        GenreTerm(name: "华丽摇滚", category: .genre, family: "摇滚", aliases: ["glam rock"]),
        GenreTerm(name: "新浪潮", category: .genre, family: "摇滚", aliases: ["new wave"]),
        // 曲风/流派：民谣
        GenreTerm(name: "民谣", category: .genre, family: "民谣", aliases: ["folk", "民谣音乐", "乡村民谣"]),
        GenreTerm(name: "民谣流行", category: .genre, family: "民谣", aliases: ["pop-folk", "pop folk", "folk-pop"]),
        GenreTerm(name: "独立民谣", category: .genre, family: "民谣", aliases: ["indie folk"]),
        GenreTerm(name: "校园民谣", category: .genre, family: "民谣", aliases: ["campus folk"]),
        GenreTerm(name: "城市民谣", category: .genre, family: "民谣", aliases: ["urban folk"]),
        GenreTerm(name: "唱作人", category: .genre, family: "民谣", aliases: ["singer-songwriter", "创作歌手"]),
        GenreTerm(name: "民谣摇滚", category: .genre, family: "民谣", aliases: ["folk rock"]),
        // 曲风/流派：电子
        GenreTerm(name: "电子", category: .genre, family: "电子", aliases: ["electronic", "electronica", "电子音乐", "电音", "电子乐"]),
        GenreTerm(name: "舞曲", category: .genre, family: "电子", aliases: ["dance", "dance music"]),
        GenreTerm(name: "浩室", category: .genre, family: "电子", aliases: ["house", "deep house"]),
        GenreTerm(name: "科技舞曲", category: .genre, family: "电子", aliases: ["techno"]),
        GenreTerm(name: "迷幻舞曲", category: .genre, family: "电子", aliases: ["trance"]),
        GenreTerm(name: "氛围电子", category: .genre, family: "电子", aliases: ["ambient", "ambient electronic", "氛围音乐"]),
        GenreTerm(name: "迪斯科", category: .genre, family: "电子", aliases: ["disco"]),
        GenreTerm(name: "鼓打贝斯", category: .genre, family: "电子", aliases: ["drum and bass", "drum & bass", "dnb"]),
        GenreTerm(name: "回响贝斯", category: .genre, family: "电子", aliases: ["dubstep"]),
        GenreTerm(name: "合成器流行", category: .genre, family: "电子", aliases: ["synthpop", "synth-pop"]),
        GenreTerm(name: "欧陆舞曲", category: .genre, family: "电子", aliases: ["eurodance", "euro-techno", "eurodance"]),
        GenreTerm(name: "锐舞", category: .genre, family: "电子", aliases: ["rave", "jungle"]),
        GenreTerm(name: "工业电子", category: .genre, family: "电子", aliases: ["industrial", "techno-industrial", "工业音乐"]),
        GenreTerm(name: "弛放电子", category: .genre, family: "电子", aliases: ["chillout", "chill out", "downtempo"]),
        GenreTerm(name: "实验电子", category: .genre, family: "电子", aliases: ["experimental electronic", "idm"]),
        // 曲风/流派：嘻哈
        GenreTerm(name: "嘻哈", category: .genre, family: "嘻哈", aliases: ["hip-hop", "hip hop", "hiphop", "rap", "说唱", "说唱乐"]),
        GenreTerm(name: "陷阱说唱", category: .genre, family: "嘻哈", aliases: ["trap", "trap music"]),
        GenreTerm(name: "老派说唱", category: .genre, family: "嘻哈", aliases: ["old school hip hop", "old school rap", "boom bap"]),
        GenreTerm(name: "爵士嘻哈", category: .genre, family: "嘻哈", aliases: ["jazz rap", "jazz hip hop"]),
        GenreTerm(name: "帮派说唱", category: .genre, family: "嘻哈", aliases: ["gangsta", "gangsta rap"]),
        GenreTerm(name: "另类说唱", category: .genre, family: "嘻哈", aliases: ["alternative hip hop", "conscious hip hop"]),
        GenreTerm(name: "流行说唱", category: .genre, family: "嘻哈", aliases: ["pop rap"]),
        // 曲风/流派：R&B/灵魂
        GenreTerm(name: "R&B", category: .genre, family: "R&B/灵魂", aliases: ["r&b", "rhythm and blues", "rnb", "节奏布鲁斯"]),
        GenreTerm(name: "灵魂乐", category: .genre, family: "R&B/灵魂", aliases: ["soul", "灵魂音乐"]),
        GenreTerm(name: "放克", category: .genre, family: "R&B/灵魂", aliases: ["funk", "疯克"]),
        GenreTerm(name: "新灵魂", category: .genre, family: "R&B/灵魂", aliases: ["neo soul", "neo-soul"]),
        // 曲风/流派：爵士
        GenreTerm(name: "爵士", category: .genre, family: "爵士", aliases: ["jazz", "爵士乐"]),
        GenreTerm(name: "酸性爵士", category: .genre, family: "爵士", aliases: ["acid jazz"]),
        GenreTerm(name: "融合爵士", category: .genre, family: "爵士", aliases: ["fusion", "jazz fusion", "jazz+funk"]),
        GenreTerm(name: "平滑爵士", category: .genre, family: "爵士", aliases: ["smooth jazz"]),
        GenreTerm(name: "摇摆乐", category: .genre, family: "爵士", aliases: ["swing", "big band"]),
        GenreTerm(name: "波普爵士", category: .genre, family: "爵士", aliases: ["bebop", "bop"]),
        GenreTerm(name: "冷爵士", category: .genre, family: "爵士", aliases: ["cool jazz"]),
        // 曲风/流派：古典
        GenreTerm(name: "古典", category: .genre, family: "古典", aliases: ["classical", "古典音乐", "古典乐"]),
        GenreTerm(name: "室内乐", category: .genre, family: "古典", aliases: ["chamber music"]),
        GenreTerm(name: "管弦乐", category: .genre, family: "古典", aliases: ["orchestral", "orchestra", "交响乐", "symphony"]),
        GenreTerm(name: "歌剧", category: .genre, family: "古典", aliases: ["opera"]),
        GenreTerm(name: "协奏曲", category: .genre, family: "古典", aliases: ["concerto"]),
        // 曲风/流派：国风
        GenreTerm(name: "国风", category: .genre, family: "国风", aliases: ["中国风", "chinese traditional", "guofeng", "国风音乐"]),
        GenreTerm(name: "古风", category: .genre, family: "国风", aliases: ["ancient style", "gufeng", "古风音乐"]),
        GenreTerm(name: "民乐", category: .genre, family: "国风", aliases: ["民族器乐", "traditional chinese music", "chinese folk music"]),
        GenreTerm(name: "戏曲", category: .genre, family: "国风", aliases: ["京剧", "chinese opera", "peking opera", "中国戏曲"]),
        GenreTerm(name: "国风流行", category: .genre, family: "国风", aliases: ["新国风", "guofeng pop"]),
        // 曲风/流派：金属
        GenreTerm(name: "金属", category: .genre, family: "金属", aliases: ["metal", "heavy metal", "重金属", "金属乐"]),
        GenreTerm(name: "死亡金属", category: .genre, family: "金属", aliases: ["death metal"]),
        GenreTerm(name: "黑金属", category: .genre, family: "金属", aliases: ["black metal"]),
        GenreTerm(name: "鞭击金属", category: .genre, family: "金属", aliases: ["thrash metal"]),
        GenreTerm(name: "金属核", category: .genre, family: "金属", aliases: ["metalcore"]),
        GenreTerm(name: "新金属", category: .genre, family: "金属", aliases: ["nu metal", "nu-metal"]),
        GenreTerm(name: "交响金属", category: .genre, family: "金属", aliases: ["symphonic metal"]),
        GenreTerm(name: "力量金属", category: .genre, family: "金属", aliases: ["power metal"]),
        // 曲风/流派：乡村
        GenreTerm(name: "乡村", category: .genre, family: "乡村", aliases: ["country", "乡村音乐", "乡村乐"]),
        GenreTerm(name: "乡村流行", category: .genre, family: "乡村", aliases: ["country pop"]),
        GenreTerm(name: "蓝草", category: .genre, family: "乡村", aliases: ["bluegrass", "蓝草音乐"]),
        GenreTerm(name: "乡村摇滚", category: .genre, family: "乡村", aliases: ["country rock"]),
        GenreTerm(name: "另类乡村", category: .genre, family: "乡村", aliases: ["alt-country", "alternative country"]),
        // 曲风/流派：蓝调
        GenreTerm(name: "蓝调", category: .genre, family: "蓝调", aliases: ["blues", "布鲁斯", "蓝调音乐"]),
        GenreTerm(name: "三角洲蓝调", category: .genre, family: "蓝调", aliases: ["delta blues"]),
        GenreTerm(name: "芝加哥蓝调", category: .genre, family: "蓝调", aliases: ["chicago blues"]),
        // 曲风/流派：雷鬼
        GenreTerm(name: "雷鬼", category: .genre, family: "雷鬼", aliases: ["reggae", "雷盖", "雷鬼音乐"]),
        GenreTerm(name: "斯卡", category: .genre, family: "雷鬼", aliases: ["ska"]),
        GenreTerm(name: "舞厅雷鬼", category: .genre, family: "雷鬼", aliases: ["dancehall"]),
        // 曲风/流派：世界音乐
        GenreTerm(name: "世界音乐", category: .genre, family: "世界音乐", aliases: ["world", "world music", "ethnic", "民族音乐"]),
        GenreTerm(name: "拉丁", category: .genre, family: "世界音乐", aliases: ["latin", "latin music", "latin pop"]),
        GenreTerm(name: "弗拉门戈", category: .genre, family: "世界音乐", aliases: ["flamenco"]),
        GenreTerm(name: "桑巴", category: .genre, family: "世界音乐", aliases: ["samba"]),
        GenreTerm(name: "波萨诺瓦", category: .genre, family: "世界音乐", aliases: ["bossa nova", "bossa"]),
        GenreTerm(name: "凯尔特", category: .genre, family: "世界音乐", aliases: ["celtic", "celtic music"]),
        GenreTerm(name: "非洲音乐", category: .genre, family: "世界音乐", aliases: ["afrobeat", "african music", "afro"]),
        // 曲风/流派：原声
        GenreTerm(name: "OST", category: .genre, family: "原声", aliases: ["ost", "soundtrack", "original soundtrack", "原声", "原声带", "原声音乐"]),
        GenreTerm(name: "影视原声", category: .genre, family: "原声", aliases: ["film score", "movie soundtrack", "电影原声", "影视配乐", "tv soundtrack"]),
        GenreTerm(name: "游戏配乐", category: .genre, family: "原声", aliases: ["game soundtrack", "video game music", "游戏原声"]),
        GenreTerm(name: "动漫原声", category: .genre, family: "原声", aliases: ["anime", "anime soundtrack", "动漫音乐", "acg"]),
        GenreTerm(name: "音乐剧", category: .genre, family: "原声", aliases: ["musical", "showtunes", "音乐剧原声"]),
        // 曲风/流派：轻音乐
        GenreTerm(name: "轻音乐", category: .genre, family: "轻音乐", aliases: ["easy listening", "light music", "休闲音乐"]),
        GenreTerm(name: "纯音乐", category: .genre, family: "轻音乐", aliases: ["instrumental", "器乐", "instrumental music"]),
        GenreTerm(name: "新世纪", category: .genre, family: "轻音乐", aliases: ["new age", "newage"]),
        GenreTerm(name: "Lo-Fi", category: .genre, family: "轻音乐", aliases: ["lo-fi", "lofi", "lo fi", "chillhop"]),
        // 曲风/流派：福音/儿童/实验
        GenreTerm(name: "福音", category: .genre, family: "福音", aliases: ["gospel", "福音音乐"]),
        GenreTerm(name: "基督教音乐", category: .genre, family: "福音", aliases: ["christian", "christian music", "赞美诗"]),
        GenreTerm(name: "儿歌", category: .genre, family: "儿童", aliases: ["children's music", "childrens music", "kids", "nursery rhymes", "童谣"]),
        GenreTerm(name: "实验", category: .genre, family: "其他", aliases: ["experimental", "avant-garde", "先锋音乐"]),
        // 语言/地区
        GenreTerm(name: "华语", category: .language, aliases: ["chinese", "mandarin", "国语", "中文", "华语音乐"]),
        GenreTerm(name: "粤语", category: .language, aliases: ["cantonese", "广东话", "粤语歌"]),
        GenreTerm(name: "闽南语", category: .language, aliases: ["hokkien", "taiwanese", "台语"]),
        GenreTerm(name: "英语", category: .language, aliases: ["english"]),
        GenreTerm(name: "日语", category: .language, aliases: ["japanese"]),
        GenreTerm(name: "韩语", category: .language, aliases: ["korean"]),
        GenreTerm(name: "法语", category: .language, aliases: ["french"]),
        GenreTerm(name: "德语", category: .language, aliases: ["german"]),
        GenreTerm(name: "西班牙语", category: .language, aliases: ["spanish"]),
        GenreTerm(name: "俄语", category: .language, aliases: ["russian"]),
        GenreTerm(name: "葡萄牙语", category: .language, aliases: ["portuguese"]),
        GenreTerm(name: "意大利语", category: .language, aliases: ["italian"]),
        // 年代
        GenreTerm(name: "1950年代", category: .era, aliases: ["1950s", "50s"]),
        GenreTerm(name: "1960年代", category: .era, aliases: ["1960s", "60s"]),
        GenreTerm(name: "1970年代", category: .era, aliases: ["1970s", "70s"]),
        GenreTerm(name: "1980年代", category: .era, aliases: ["1980s", "80s"]),
        GenreTerm(name: "1990年代", category: .era, aliases: ["1990s", "90s"]),
        GenreTerm(name: "2000年代", category: .era, aliases: ["2000s"]),
        GenreTerm(name: "2010年代", category: .era, aliases: ["2010s"]),
        GenreTerm(name: "2020年代", category: .era, aliases: ["2020s"]),
        // 情绪/场景
        GenreTerm(name: "治愈", category: .mood, aliases: ["healing", "healing music", "feel good"]),
        GenreTerm(name: "怀旧", category: .mood, aliases: ["nostalgic", "nostalgia", "memory", "memories"]),
        GenreTerm(name: "安静", category: .mood, aliases: ["calm", "quiet", "peaceful"]),
        GenreTerm(name: "浪漫", category: .mood, aliases: ["romantic", "romance", "love", "love song"]),
        GenreTerm(name: "伤感", category: .mood, aliases: ["sad", "sadness", "melancholy", "heartbreak", "breakup"]),
        GenreTerm(name: "快乐", category: .mood, aliases: ["happy", "joy", "joyful", "upbeat"]),
        GenreTerm(name: "放松", category: .mood, aliases: ["relax", "relaxing", "relaxation", "chill"]),
        GenreTerm(name: "兴奋", category: .mood, aliases: ["energetic", "excited", "hype", "adrenaline"]),
        GenreTerm(name: "深夜", category: .mood, aliases: ["night", "late night", "midnight", "night drive"]),
        GenreTerm(name: "清晨", category: .mood, aliases: ["morning", "sunrise", "wake up"]),
        GenreTerm(name: "雨天", category: .mood, aliases: ["rain", "rainy", "rainy day"]),
        GenreTerm(name: "运动", category: .mood, aliases: ["workout", "gym", "running", "sport", "sports"]),
        GenreTerm(name: "派对", category: .mood, aliases: ["party", "party music"]),
        GenreTerm(name: "学习", category: .mood, aliases: ["study", "studying", "homework", "reading"]),
        GenreTerm(name: "工作", category: .mood, aliases: ["work", "office", "coding", "focus"]),
        GenreTerm(name: "旅行", category: .mood, aliases: ["travel", "road trip", "journey"]),
        GenreTerm(name: "咖啡厅", category: .mood, aliases: ["cafe", "café", "coffee", "coffee shop"]),
        GenreTerm(name: "睡前", category: .mood, aliases: ["sleep", "sleepy", "bedtime", "lullaby"]),
        GenreTerm(name: "节日", category: .mood, aliases: ["christmas", "holiday", "festive", "festival"]),
        GenreTerm(name: "婚礼", category: .mood, aliases: ["wedding", "bridal"]),
        // 乐器
        GenreTerm(name: "钢琴", category: .instrument, aliases: ["piano", "grand piano"]),
        GenreTerm(name: "吉他", category: .instrument, aliases: ["guitar", "acoustic guitar", "electric guitar"]),
        GenreTerm(name: "小提琴", category: .instrument, aliases: ["violin", "fiddle"]),
        GenreTerm(name: "大提琴", category: .instrument, aliases: ["cello"]),
        GenreTerm(name: "古筝", category: .instrument, aliases: ["guzheng"]),
        GenreTerm(name: "二胡", category: .instrument, aliases: ["erhu"]),
        GenreTerm(name: "竹笛", category: .instrument, aliases: ["dizi", "bamboo flute"]),
        GenreTerm(name: "萨克斯", category: .instrument, aliases: ["saxophone", "sax"]),
        GenreTerm(name: "鼓", category: .instrument, aliases: ["drums", "drum", "percussion"]),
        GenreTerm(name: "电子合成器", category: .instrument, aliases: ["synthesizer", "synth"]),
        GenreTerm(name: "弦乐", category: .instrument, aliases: ["strings", "string orchestra"]),
    ]

    /// 全部受控规范名（按词表顺序）。
    public static var canonicalTags: [String] { terms.map(\.name) }

    private static let termsByName: [String: GenreTerm] = {
        Dictionary(uniqueKeysWithValues: terms.map { ($0.name, $0) })
    }()

    private static let aliases: [String: String] = {
        var map: [String: String] = [:]
        for term in terms {
            map[term.name.lowercased()] = term.name
            for alias in term.aliases { map[alias.lowercased()] = term.name }
        }
        return map
    }()

    /// ID3v1 数字流派（TCON / MP4 gnre）对应的英文流派名；0..79。不在受控词表里的名称仍会丢弃。
    private static let id3Genres: [String] = [
        "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop",
        "Jazz", "Metal", "New Age", "Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock",
        "Techno", "Industrial", "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack",
        "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance",
        "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
        "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop",
        "Instrumental Rock", "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic",
        "Pop-Folk", "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta",
        "Top 40", "Christian Rap", "Pop/Funk", "Jungle", "Native American", "Cabaret",
        "New Wave", "Psychadelic", "Rave", "Showtunes", "Trailer", "Lo-Fi", "Tribal",
        "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock",
    ]

    /// 把原始标签（用户输入 / 本地标签 / 外部标签）归一化为受控词：五类分别限流、去重、未知丢弃。
    public static func normalize(_ rawTags: [String]) -> [String] {
        var out: [String] = []
        var counts: [GenreCategory: Int] = [:]
        for raw in rawTags {
            for piece in pieces(from: raw) {
                guard let canonical = canonical(for: piece),
                      let term = termsByName[canonical] else { continue }
                guard !out.contains(canonical) else { continue }
                guard out.count < GenrePolicies.maxTagsPerTrack else { return out }
                let used = counts[term.category, default: 0]
                guard used < GenrePolicies.maxCount(for: term.category) else { continue }
                out.append(canonical)
                counts[term.category] = used + 1
            }
        }
        return out
    }

    /// 纯音乐是“没有歌词属于正常状态”的曲风声明（T94）：唯一判定只看受控词表里的「纯音乐」。
    public static let instrumentalTagName = "纯音乐"

    /// 标签里是否声明了纯音乐（既接受已归一化标签，也接受 instrumental 等别名）。
    public static func declaresInstrumental(_ tags: [String]) -> Bool {
        tags.contains(instrumentalTagName) || normalize(tags).contains(instrumentalTagName)
    }

    /// 展示用标签：没有可靠来源时显示「未分类」。
    public static func display(_ tags: [String]) -> [String] {
        tags.isEmpty ? [unknown] : Array(tags.prefix(GenrePolicies.maxTagsPerTrack))
    }

    /// 词表里是否有该规范名。
    public static func term(named name: String) -> GenreTerm? {
        termsByName[name]
    }

    public static func category(of tag: String) -> GenreCategory? {
        termsByName[tag]?.category
    }

    public static func family(of tag: String) -> String? {
        termsByName[tag]?.family
    }

    public static func terms(in category: GenreCategory) -> [GenreTerm] {
        terms.filter { $0.category == category }
    }

    /// 按五类顺序分组（只保留已有标签；组内保持原顺序）。
    public static func grouped(_ tags: [String]) -> [(category: GenreCategory, tags: [String])] {
        GenreCategory.allCases.compactMap { category in
            let items = tags.filter { termsByName[$0]?.category == category }
            return items.isEmpty ? nil : (category, items)
        }
    }

    /// 编辑弹层的选中规则（与 normalize 同源）：已在选中里则取消；否则按每类上限与总上限判断能否加入。
    public static func canAdd(_ tag: String, to selected: [String]) -> Bool {
        guard let term = termsByName[tag], !selected.contains(tag) else { return false }
        guard selected.count < GenrePolicies.maxTagsPerTrack else { return false }
        let used = selected.compactMap { termsByName[$0]?.category }
            .filter { $0 == term.category }.count
        return used < GenrePolicies.maxCount(for: term.category)
    }

    public static func toggling(_ tag: String, in selected: [String]) -> [String] {
        if selected.contains(tag) { return selected.filter { $0 != tag } }
        return canAdd(tag, to: selected) ? selected + [tag] : selected
    }

    /// 可验证年份 → 年代受控名（1950–2029 → 1950年代…2020年代；范围外不填）。
    public static func decadeName(for year: Int) -> String? {
        guard year >= 1950, year <= 2029 else { return nil }
        let decade = (year / 10) * 10
        let name = "\(decade)年代"
        return termsByName[name] != nil ? name : nil
    }

    /// 从日期文本（"2003/7/31 7:00:00"、"2003-07-31T…"、"2003"）取前 4 位年份；不可解析返回 nil。
    public static func year(in text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return nil }
        let prefix = String(trimmed.prefix(4))
        guard prefix.allSatisfy(\.isNumber), let year = Int(prefix) else { return nil }
        return (1900...2999).contains(year) ? year : nil
    }

    private static func canonical(for piece: String) -> String? {
        let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let code = numericCode(trimmed) {
            guard code >= 0, code < id3Genres.count else { return nil }
            return aliases[folded(id3Genres[code])]
        }
        return aliases[folded(trimmed)]
    }

    private static func folded(_ text: String) -> String {
        TextFold.toSimplified(text).lowercased()
    }

    private static func numericCode(_ text: String) -> Int? {
        var inner = text
        if inner.hasPrefix("("), let close = inner.firstIndex(of: ")") {
            inner = String(inner[inner.index(after: inner.startIndex)..<close])
        }
        guard !inner.isEmpty, inner.allSatisfy(\.isNumber) else { return nil }
        return Int(inner)
    }

    private static func pieces(from raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // ID3 的 "(17)Rock"：先出带码原串（映射数字码），再出后缀文本。
        if trimmed.hasPrefix("("), let close = trimmed.firstIndex(of: ")") {
            let rest = trimmed[trimmed.index(after: close)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return rest.isEmpty ? [trimmed] : [trimmed, rest]
        }
        let separators = CharacterSet(charactersIn: "/,、;|")
        let parts = trimmed.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? [trimmed] : parts
    }
}
