import Foundation

/// 纯 Swift 标准汉语拼音音节切分器：
/// 支持连续拼音切分（如 `shurufa -> ["shu", "ru", "fa"]`、`jintian -> ["jin", "tian"]`）、
/// 输入中未完音节容错（`shuruf -> ["shu", "ru", "f"]`）与声母简拼切分（`srf -> ["s", "r", "f"]`）。
public enum PinyinSegmenter {
    /// 完整标准汉语拼音合法音节表（含 `lv / lve / nv / nve`）。
    public static let validSyllables: Set<String> = [
        "a", "ai", "an", "ang", "ao",
        "ba", "bai", "ban", "bang", "bao", "bei", "ben", "beng", "bi", "bian", "biao", "bie", "bin", "bing", "bo", "bu",
        "ca", "cai", "can", "cang", "cao", "ce", "cen", "ceng", "cha", "chai", "chan", "chang", "chao", "che", "chen", "cheng", "chi", "chong", "chou", "chu", "chua", "chuai", "chuan", "chuang", "chui", "chun", "chuo", "ci", "cong", "cou", "cu", "cuan", "cui", "cun", "cuo",
        "da", "dai", "dan", "dang", "dao", "de", "dei", "den", "deng", "di", "dia", "dian", "diao", "die", "ding", "diu", "dong", "dou", "du", "duan", "dui", "dun", "duo",
        "e", "ei", "en", "eng", "er",
        "fa", "fan", "fang", "fei", "fen", "feng", "fiao", "fo", "fou", "fu",
        "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen", "geng", "gong", "gou", "gu", "gua", "guai", "guan", "guang", "gui", "gun", "guo",
        "ha", "hai", "han", "hang", "hao", "he", "hei", "hen", "heng", "hong", "hou", "hu", "hua", "huai", "huan", "huang", "hui", "hun", "huo",
        "ji", "jia", "jian", "jiang", "jiao", "jie", "jin", "jing", "jiong", "jiu", "ju", "juan", "jue", "jun",
        "ka", "kai", "kan", "kang", "kao", "ke", "kei", "ken", "keng", "kong", "kou", "ku", "kua", "kuai", "kuan", "kuang", "kui", "kun", "kuo",
        "la", "lai", "lan", "lang", "lao", "le", "lei", "leng", "li", "lia", "lian", "liang", "liao", "lie", "lin", "ling", "liu", "lo", "long", "lou", "lu", "luan", "lue", "lun", "luo", "lv", "lve",
        "ma", "mai", "man", "mang", "mao", "me", "mei", "men", "meng", "mi", "mian", "miao", "mie", "min", "ming", "miu", "mo", "mou", "mu",
        "na", "nai", "nan", "nang", "nao", "ne", "nei", "nen", "neng", "ni", "nian", "niang", "niao", "nie", "nin", "ning", "niu", "nong", "nou", "nu", "nuan", "nue", "nun", "nuo", "nv", "nve",
        "o", "ou",
        "pa", "pai", "pan", "pang", "pao", "pei", "pen", "peng", "pi", "pian", "piao", "pie", "pin", "ping", "po", "pou", "pu",
        "qi", "qia", "qian", "qiang", "qiao", "qie", "qin", "qing", "qiong", "qiu", "qu", "quan", "que", "qun",
        "ran", "rang", "rao", "re", "ren", "reng", "ri", "rong", "rou", "ru", "rua", "ruan", "rui", "run", "ruo",
        "sa", "sai", "san", "sang", "sao", "se", "sen", "seng", "sha", "shai", "shan", "shang", "shao", "she", "shei", "shen", "sheng", "shi", "shou", "shu", "shua", "shuai", "shuan", "shuang", "shui", "shun", "shuo", "si", "song", "sou", "su", "suan", "sui", "sun", "suo",
        "ta", "tai", "tan", "tang", "tao", "te", "tei", "teng", "ti", "tian", "tiao", "tie", "ting", "tong", "tou", "tu", "tuan", "tui", "tun", "tuo",
        "wa", "wai", "wan", "wang", "wei", "wen", "weng", "wo", "wu",
        "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing", "xiong", "xiu", "xu", "xuan", "xue", "xun",
        "ya", "yan", "yang", "yao", "ye", "yi", "yin", "ying", "yo", "yong", "you", "yu", "yuan", "yue", "yun",
        "za", "zai", "zan", "zang", "zao", "ze", "zei", "zen", "zeng", "zha", "zhai", "zhan", "zhang", "zhao", "zhe", "zhei", "zhen", "zheng", "zhi", "zhong", "zhou", "zhu", "zhua", "zhuai", "zhuan", "zhuang", "zhui", "zhun", "zhuo", "zi", "zong", "zou", "zu", "zuan", "zui", "zun", "zuo"
    ]

    public static let validPrefixes: Set<String> = {
        var prefixes = Set<String>()
        for syl in validSyllables {
            var current = ""
            for ch in syl {
                current.append(ch)
                prefixes.insert(current)
            }
        }
        return prefixes
    }()

    public static let initials: Set<String> = [
        "b", "p", "m", "f", "d", "t", "n", "l",
        "g", "k", "h", "j", "q", "x",
        "zh", "ch", "sh", "r", "z", "c", "s", "y", "w"
    ]

    public struct SegmentToken: Equatable, Sendable {
        public let text: String
        public let startOffset: Int
        public let endOffset: Int
        public let isCompleteSyllable: Bool
    }

    /// 判断整个输入串是否是一个完整合法的单音节拼音。
    public static func isValidSyllable(_ text: String) -> Bool {
        validSyllables.contains(text.lowercased())
    }

    /// 动态规划最优拼音切分：优先切出完整音节，其次接受末尾未输完前缀或声母简拼。
    public static func segment(_ input: String) -> [SegmentToken] {
        let lower = input.lowercased()
        let chars = Array(lower)
        let n = chars.count
        guard n > 0 else { return [] }

        // dpScore[i] = 切分 chars[0..<i] 的最高得分
        let negInf = Int.min / 4
        var dpScore = Array(repeating: negInf, count: n + 1)
        var dpPrev = Array(repeating: -1, count: n + 1)
        var dpComplete = Array(repeating: false, count: n + 1)
        dpScore[0] = 0

        for i in 0..<n where dpScore[i] > negInf {
            let maxLen = min(6, n - i)
            for len in 1...maxLen {
                let slice = String(chars[i..<(i + len)])
                let end = i + len

                var stepScore = negInf
                var complete = false

                if validSyllables.contains(slice) {
                    // 按覆盖字符数加分并施加每次切分惩罚(-100)，天然偏好更少、更长的完整音节（如 jin'tian 而非 ji'n'ti'a'n）
                    stepScore = len * 200 - 100
                    complete = true
                } else if end == n && validPrefixes.contains(slice) {
                    // 输入尚未敲完的末尾合法前缀（如 `shuruf` 末尾的 `f`）
                    stepScore = len * 120 - 100
                    complete = false
                } else if initials.contains(slice) {
                    // 声母简拼（如 `nh` -> `n` + `h`，`srf` -> `s` + `r` + `f`）
                    stepScore = len * 40 - 100
                    complete = false
                } else if len == 1 {
                    // 兜底单字母（保证任何输入都能完成切分，如纯五笔码 `jvko`）
                    stepScore = -250
                    complete = false
                }

                if stepScore > negInf {
                    let candidate = dpScore[i] + stepScore
                    if candidate > dpScore[end] {
                        dpScore[end] = candidate
                        dpPrev[end] = i
                        dpComplete[end] = complete
                    }
                }
            }
        }

        var tokens: [SegmentToken] = []
        var cursor = n
        while cursor > 0 && dpPrev[cursor] >= 0 {
            let prev = dpPrev[cursor]
            let text = String(chars[prev..<cursor])
            tokens.append(
                SegmentToken(
                    text: text,
                    startOffset: prev,
                    endOffset: cursor,
                    isCompleteSyllable: dpComplete[cursor]
                )
            )
            cursor = prev
        }
        return tokens.reversed()
    }

    /// 生成带音节分隔符的预览字符串（如 `shurufa -> shu'ru'fa`）。
    public static func formattedPreedit(for input: String) -> String {
        let tokens = segment(input)
        guard tokens.count > 1 else { return input }
        // 若所有切分都是无意义单字母兜底（例如纯五笔编码 `jvko`），保持原样不加撇号
        if tokens.allSatisfy({ !$0.isCompleteSyllable && $0.text.count == 1 }) &&
            !tokens.allSatisfy({ initials.contains($0.text) }) {
            return input
        }
        return tokens.map(\.text).joined(separator: "'")
    }
}
