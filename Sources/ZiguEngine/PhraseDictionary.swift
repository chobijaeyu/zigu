import Foundation

/// 词组词条：存储词组文本与语料词频权重。
public struct PhraseEntry: Equatable, Sendable {
    public let word: String
    public let weight: Int

    public init(word: String, weight: Int) {
        self.word = word
        self.weight = weight
    }
}

/// 纯 Swift 高频拼音词组词典 + Viterbi 动态规划整句组词器。
/// 加载内置 `pinyin_phrases.tsv`（45,000 高频 2~6 字词组），提供 O(1) 精确音节检索与简拼检索。
public final class PhraseDictionary: Sendable {
    private let exactBySyllables: [String: [PhraseEntry]]
    private let exactByJoinedPinyin: [String: [PhraseEntry]]
    private let joinedSyllableKey: [String: String]
    private let byInitials: [String: [PhraseEntry]]
    public let allPhrases: [PhraseEntry]
    public let phraseCount: Int

    public static let empty = PhraseDictionary(
        exactBySyllables: [:],
        exactByJoinedPinyin: [:],
        joinedSyllableKey: [:],
        byInitials: [:],
        allPhrases: [],
        phraseCount: 0
    )

    public init(
        exactBySyllables: [String: [PhraseEntry]],
        exactByJoinedPinyin: [String: [PhraseEntry]] = [:],
        joinedSyllableKey: [String: String] = [:],
        byInitials: [String: [PhraseEntry]],
        allPhrases: [PhraseEntry] = [],
        phraseCount: Int
    ) {
        self.exactBySyllables = exactBySyllables
        self.exactByJoinedPinyin = exactByJoinedPinyin
        self.joinedSyllableKey = joinedSyllableKey
        self.byInitials = byInitials
        self.allPhrases = allPhrases
        self.phraseCount = phraseCount
    }

    public static func loadBundled() -> PhraseDictionary {
        guard let url = Bundle.module.url(forResource: "pinyin_phrases", withExtension: "tsv"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return .empty
        }
        return parseTSV(content)
    }

    public static func parseTSV(_ content: String) -> PhraseDictionary {
        var exact: [String: [PhraseEntry]] = [:]
        exact.reserveCapacity(36_000)
        var exactJoined: [String: [PhraseEntry]] = [:]
        exactJoined.reserveCapacity(36_000)
        var joinedSyllables: [String: String] = [:]
        joinedSyllables.reserveCapacity(45_000)
        var initials: [String: [PhraseEntry]] = [:]
        initials.reserveCapacity(16_000)
        var all: [PhraseEntry] = []
        all.reserveCapacity(45_000)
        var count = 0

        for rawLine in content.split(whereSeparator: \.isNewline) {
            if rawLine.isEmpty || rawLine.hasPrefix("#") { continue }
            let cols = rawLine.split(separator: "\t", omittingEmptySubsequences: false)
            guard cols.count >= 3 else { continue }

            let pyKey = String(cols[0])
            let word = String(cols[1])
            let weight = Int(cols[2]) ?? 1
            let entry = PhraseEntry(word: word, weight: weight)

            exact[pyKey, default: []].append(entry)
            let joinedKey = pyKey.replacingOccurrences(of: " ", with: "")
            exactJoined[joinedKey, default: []].append(entry)
            let pairKey = "\(joinedKey)#\(word)"
            if joinedSyllables[pairKey] == nil {
                joinedSyllables[pairKey] = pyKey
            }
            all.append(entry)
            count += 1

            // 为前 20,000 高频词建声母简拼索引（如 `ni hao -> nh`, `shu ru fa -> srf`），每组最多留 6 个高频词
            if count <= 20_000 {
                let syls = pyKey.split(separator: " ")
                if syls.count >= 2 && syls.count <= 4 {
                    var abbr = ""
                    for s in syls {
                        if let first = s.first {
                            abbr.append(first)
                        }
                    }
                    if initials[abbr, default: []].count < 6 {
                        initials[abbr, default: []].append(entry)
                    }
                }
            }
        }

        return PhraseDictionary(
            exactBySyllables: exact,
            exactByJoinedPinyin: exactJoined,
            joinedSyllableKey: joinedSyllables,
            byInitials: initials,
            allPhrases: all,
            phraseCount: count
        )
    }

    /// 精确音节序列匹配（如 `["shu", "ru", "fa"] -> [输入法]`）。
    public func exactMatches(for syllables: [String], limit: Int = 20) -> [PhraseEntry] {
        guard syllables.count >= 2 else { return [] }
        let key = syllables.joined(separator: " ")
        guard let list = exactBySyllables[key] else { return [] }
        return Array(list.prefix(limit))
    }

    /// 无空格连写全拼精确匹配（解决 DP 切分歧义，如 `fangan -> 方案`、`dangan -> 档案`、`tuan -> 图案`）。
    public func exactJoinedMatches(for joinedPinyin: String, limit: Int = 20) -> [PhraseEntry] {
        guard !joinedPinyin.isEmpty else { return [] }
        guard let list = exactByJoinedPinyin[joinedPinyin.lowercased()] else { return [] }
        return Array(list.prefix(limit))
    }

    /// 返回连写全拼命中的词典真实音节边界（如 `("fangan", "方案") -> "fang'an"`），用于准确展示 preedit。
    public func joinedPreedit(for joinedPinyin: String, word: String) -> String? {
        guard let pyKey = joinedSyllableKey["\(joinedPinyin.lowercased())#\(word)"] else {
            return nil
        }
        return pyKey.replacingOccurrences(of: " ", with: "'")
    }

    /// 无空格连写全拼前缀匹配（支持如 `fangansheji` 先上屏 `方案` 并保留 `sheji`）。
    public func exactJoinedPrefixMatches(
        for query: String,
        maxPrefixLength: Int = 24,
        limit: Int = 3
    ) -> [(phrase: PhraseEntry, consumedLength: Int)] {
        let lower = query.lowercased()
        let count = lower.count
        guard count >= 5 else { return [] }

        let upper = min(count - 1, maxPrefixLength)
        guard upper >= 4 else { return [] }

        var matches: [(phrase: PhraseEntry, consumedLength: Int)] = []
        var seen = Set<String>()
        for len in stride(from: upper, through: 4, by: -1) {
            let splitIdx = lower.index(lower.startIndex, offsetBy: len)
            let prefix = String(lower[..<splitIdx])
            guard let list = exactByJoinedPinyin[prefix], !list.isEmpty else { continue }
            let suffix = String(lower[splitIdx...])
            let suffixTokens = PinyinSegmenter.segment(suffix)
            guard let firstRem = suffixTokens.first, firstRem.isCompleteSyllable else { continue }
            for phrase in list.prefix(limit) where seen.insert(phrase.word).inserted {
                matches.append((phrase, len))
            }
            if matches.count >= limit * 2 { break }
        }
        return matches
    }

    /// 声母简拼匹配（如 `"srf" -> [输入法]`、`"nh" -> [你好]`）。
    public func initialMatches(for abbr: String, limit: Int = 5) -> [PhraseEntry] {
        guard abbr.count >= 2 && abbr.count <= 4 else { return [] }
        guard let list = byInitials[abbr.lowercased()] else { return [] }
        return Array(list.prefix(limit))
    }

    /// Viterbi 动态规划整句组词（带真实 DP 词块边界 `ChunkSpan`，以汉字 `Character` 偏移计算）。
    public func composeDetailed(
        tokens: [PinyinSegmenter.SegmentToken],
        topSingleChar: (String) -> (char: String, freq: Int)?
    ) -> (text: String, score: Int, spans: [ChunkSpan])? {
        let n = tokens.count
        guard n >= 2 else { return nil }

        // 只在大部分音节完整（或末尾仅一个未完前缀）时触发整句拼接
        let completeCount = tokens.filter(\.isCompleteSyllable).count
        guard completeCount >= max(1, n - 1) else { return nil }

        let negInf = -1e15
        var dpScore = Array(repeating: negInf, count: n + 1)
        var back: [(prev: Int, piece: String, isDictionaryWord: Bool)?] = Array(repeating: nil, count: n + 1)
        dpScore[0] = 0.0

        for i in 0..<n where dpScore[i] > negInf / 2 {
            // 1. 尝试长度 2..6 的词组跨度
            let maxSpan = min(6, n - i)
            if maxSpan >= 2 {
                for span in 2...maxSpan {
                    let subTokens = tokens[i..<(i + span)]
                    if !subTokens.allSatisfy(\.isCompleteSyllable) { continue }
                    let key = subTokens.map(\.text).joined(separator: " ")
                    if let best = exactBySyllables[key]?.first {
                        let gain = log(Double(max(10, best.weight))) + Double(span) * 5.2
                        let cand = dpScore[i] + gain
                        if cand > dpScore[i + span] {
                            dpScore[i + span] = cand
                            back[i + span] = (i, best.word, true)
                        }
                    }
                }
            }

            // 2. 长度为 1 的单字兜底
            let singleSyl = tokens[i].text
            if let top = topSingleChar(singleSyl) {
                let gain = log(Double(max(1, top.freq))) * 0.55 - 1.5
                let cand = dpScore[i] + gain
                if cand > dpScore[i + 1] {
                    dpScore[i + 1] = cand
                    back[i + 1] = (i, top.char, false)
                }
            }
        }

        guard dpScore[n] > negInf / 2 else { return nil }

        var pieces: [(piece: String, isDictionaryWord: Bool)] = []
        var cursor = n
        while cursor > 0 {
            guard let step = back[cursor] else { return nil }
            pieces.append((step.piece, step.isDictionaryWord))
            cursor = step.prev
        }
        pieces.reverse()

        var text = ""
        var spans: [ChunkSpan] = []
        var charOffset = 0
        for (piece, isWord) in pieces {
            let count = piece.count
            text += piece
            if count > 0 {
                spans.append(ChunkSpan(range: charOffset..<(charOffset + count), isDictionaryWord: isWord))
                charOffset += count
            }
        }
        guard !text.isEmpty else { return nil }
        return (text, Int(dpScore[n] * 100), spans)
    }
}
