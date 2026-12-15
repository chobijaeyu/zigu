import Foundation

/// 无状态候选词检索引擎：负责五笔精确检索、拼音词组/整句/简拼/单字检索及混输排序融合。
public enum CandidateSearch {
    /// 统一词组 / 整句 / 98 五笔混输检索。
    public static func lookupCandidates(
        query: String,
        scheme: InputScheme,
        lexicon: Lexicon,
        limit: Int = 70
    ) -> [CandidateItem] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }

        switch scheme {
        case .english:
            return []

        case .pinyin:
            var results: [CandidateItem] = []
            var seenTextIndex: [String: Int] = [:]

            func appendUnique(_ item: CandidateItem) {
                guard !item.entries.isEmpty else { return }
                if let existingIdx = seenTextIndex[item.text] {
                    if item.consumedInputLength > results[existingIdx].consumedInputLength {
                        results[existingIdx] = item
                    }
                    return
                }
                guard results.count < limit else { return }
                seenTextIndex[item.text] = results.count
                results.append(item)
            }

            // 1. 收集 98 五笔精确匹配（单字一/二/三/四码 + 4 码词组）
            var wubiExactItems: [CandidateItem] = []
            var seenWubi = Set<String>()
            if normalized.count <= 4 {
                let wubiHits = lexicon.wubiExactIndex[normalized] ?? []
                let wubiPhraseHits = (normalized.count == 4) ? (lexicon.wubiPhraseExactIndex[normalized] ?? []) : []
                let commonSingleChars = wubiHits.filter { (lexicon.charRank[$0.char] ?? Int.max) < 3_500 }
                let rareSingleChars = wubiHits.filter { (lexicon.charRank[$0.char] ?? Int.max) >= 3_500 }

                for entry in commonSingleChars where seenWubi.insert(entry.char).inserted {
                    wubiExactItems.append(
                        CandidateItem(
                            text: entry.char,
                            source: .wubiExact,
                            entries: [entry],
                            consumedInputLength: normalized.count,
                            score: 920_000,
                            spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                        )
                    )
                }
                for phrase in wubiPhraseHits where seenWubi.insert(phrase.word).inserted {
                    let entries = lexicon.resolveEntries(for: phrase.word)
                    guard !entries.isEmpty else { continue }
                    wubiExactItems.append(
                        CandidateItem(
                            text: phrase.word,
                            source: .wubiExact,
                            entries: entries,
                            consumedInputLength: normalized.count,
                            score: 900_000 + min(phrase.weight, 10_000),
                            spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                        )
                    )
                }
                for entry in rareSingleChars where seenWubi.insert(entry.char).inserted {
                    wubiExactItems.append(
                        CandidateItem(
                            text: entry.char,
                            source: .wubiExact,
                            entries: [entry],
                            consumedInputLength: normalized.count,
                            score: 850_000,
                            spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                        )
                    )
                }
            }

            // 2. 收集拼音候选（精确全拼词组、DP 整句、声母简拼、前缀词组、单字、前缀补全）
            let tokens = PinyinSegmenter.segment(normalized)
            let allCompletePinyin = !tokens.isEmpty && tokens.allSatisfy(\.isCompleteSyllable)
            let exactPinyinChars = lexicon.pinyinExactIndex[normalized] ?? []
            let hasExactPinyinChar = !exactPinyinChars.isEmpty
            let isSingleCompleteSyllable = tokens.count == 1 && allCompletePinyin && hasExactPinyinChar

            // 合并按 DP 音节精确匹配与按连写全拼精确匹配（解决 fangan -> 方案 / dangan -> 档案 / tuan -> 图案 等切分歧义）
            var exactPhraseMatches: [PhraseEntry] = []
            var seenExactPhrase = Set<String>()
            if tokens.count >= 2 && allCompletePinyin {
                for phrase in lexicon.phraseDictionary.exactMatches(for: tokens.map(\.text), limit: 20) {
                    if seenExactPhrase.insert(phrase.word).inserted {
                        exactPhraseMatches.append(phrase)
                    }
                }
            }
            for phrase in lexicon.phraseDictionary.exactJoinedMatches(for: normalized, limit: 20) {
                if seenExactPhrase.insert(phrase.word).inserted {
                    exactPhraseMatches.append(phrase)
                }
            }
            if exactPhraseMatches.count > 1 {
                exactPhraseMatches.sort { $0.weight > $1.weight }
            }

            let composed: (text: String, score: Int, spans: [ChunkSpan])? = (tokens.count >= 2)
                ? lexicon.phraseDictionary.composeDetailed(
                    tokens: tokens,
                    topSingleChar: { syl in
                        if let first = lexicon.pinyinExactIndex[syl]?.first {
                            return (first.char, 1000)
                        }
                        if let prefixFirst = lexicon.firstCharWithPinyinPrefix(syl) {
                            return (prefixFirst.char, 100)
                        }
                        return nil
                    }
                )
                : nil

            let hasExactPinyinPhrase = !exactPhraseMatches.isEmpty
            let hasDictionarySentence = composed?.spans.contains(where: \.isDictionaryWord) == true
            // 仅当存在精确单字、精确词组，或整句中包含至少一个真实词典词块时，才视为明确拼音输入；
            // 纯单字兜底拼凑（如 aece -> 啊啊测、wage -> 哇个、ceen -> 测恩）不得压过精确五笔词组。
            let isClearPinyin = hasExactPinyinChar || hasExactPinyinPhrase || hasDictionarySentence

            var pinyinItems: [CandidateItem] = []
            var seenPinyinIndex: [String: Int] = [:]
            func appendPinyin(_ item: CandidateItem) {
                guard !item.entries.isEmpty else { return }
                if let existingIdx = seenPinyinIndex[item.text] {
                    // 同文本冲突时优先保留消耗输入更长的候选（防止 ng -> 嗯[1] 吞掉 嗯[2] 残留 g）
                    if item.consumedInputLength > pinyinItems[existingIdx].consumedInputLength {
                        pinyinItems[existingIdx] = item
                    }
                    return
                }
                guard pinyinItems.count < limit else { return }
                seenPinyinIndex[item.text] = pinyinItems.count
                pinyinItems.append(item)
            }

            // 当输入本身是完整单音节（如 tian/tuan/chuan/jiang/jie）且有高频单字时，
            // 让首选高频单字排在无隔音连拼多字词（提案/图案/除按/激昂/饥饿）之前。
            if isSingleCompleteSyllable, let topSingle = exactPinyinChars.first {
                appendPinyin(
                    CandidateItem(
                        text: topSingle.char,
                        source: .pinyinSingle,
                        entries: [topSingle],
                        consumedInputLength: normalized.count,
                        score: 600,
                        spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                    )
                )
            }

            for phrase in exactPhraseMatches {
                let entries = lexicon.resolveEntries(for: phrase.word)
                appendPinyin(
                    CandidateItem(
                        text: phrase.word,
                        source: .pinyinPhrase,
                        entries: entries,
                        consumedInputLength: normalized.count,
                        score: phrase.weight,
                        spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                    )
                )
            }

            if let composed {
                let entries = lexicon.resolveEntries(for: composed.text)
                if entries.count >= 2 {
                    appendPinyin(
                        CandidateItem(
                            text: composed.text,
                            source: .pinyinSentence,
                            entries: entries,
                            consumedInputLength: normalized.count,
                            score: composed.score,
                            spans: composed.spans
                        )
                    )
                }
            }

            // 声母简拼独立于 DP 切分段数（如 `sh` 被 DP 切为 1 段，仍应命中 `时候/上海/生活`）
            if !hasExactPinyinChar && normalized.count >= 2 && normalized.count <= 4 {
                for phrase in lexicon.phraseDictionary.initialMatches(for: normalized, limit: 6) {
                    let entries = lexicon.resolveEntries(for: phrase.word)
                    appendPinyin(
                        CandidateItem(
                            text: phrase.word,
                            source: .pinyinPhrase,
                            entries: entries,
                            consumedInputLength: normalized.count,
                            score: phrase.weight,
                            spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                        )
                    )
                }
            }

            if tokens.count >= 2 {
                let maxPrefixSpan = min(4, tokens.count - 1)
                if maxPrefixSpan >= 2 {
                    for span in stride(from: maxPrefixSpan, through: 2, by: -1) {
                        let prefixTokens = Array(tokens.prefix(span))
                        guard prefixTokens.allSatisfy(\.isCompleteSyllable) else { continue }
                        let consumed = prefixTokens.last?.endOffset ?? normalized.count
                        for phrase in lexicon.phraseDictionary.exactMatches(for: prefixTokens.map(\.text), limit: 3) {
                            let entries = lexicon.resolveEntries(for: phrase.word)
                            appendPinyin(
                                CandidateItem(
                                    text: phrase.word,
                                    source: .pinyinPhrase,
                                    entries: entries,
                                    consumedInputLength: consumed,
                                    score: phrase.weight,
                                    spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                                )
                            )
                        }
                    }
                }

                // 无隔音连写前缀词组（如 `fangansheji` -> 先上屏 `方案`[6]，保留 `sheji`）
                for hit in lexicon.phraseDictionary.exactJoinedPrefixMatches(for: normalized, limit: 3) {
                    let entries = lexicon.resolveEntries(for: hit.phrase.word)
                    appendPinyin(
                        CandidateItem(
                            text: hit.phrase.word,
                            source: .pinyinPhrase,
                            entries: entries,
                            consumedInputLength: hit.consumedLength,
                            score: hit.phrase.weight,
                            spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                        )
                    )
                }
            }

            // 整串精确单字优先于首音节部分单字（避免 ng 的 n->嗯[1] 抢在 ng->嗯[2] 之前）
            for entry in exactPinyinChars {
                appendPinyin(
                    CandidateItem(
                        text: entry.char,
                        source: .pinyinSingle,
                        entries: [entry],
                        consumedInputLength: normalized.count,
                        score: 500,
                        spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                    )
                )
            }

            // 若整串既是精确单字又命中声母简拼（如 `ng -> 嗯` 同时简拼 `能够/那个`），在精确单字之后补充受控简拼名额
            if hasExactPinyinChar && normalized.count >= 2 && normalized.count <= 4 {
                for phrase in lexicon.phraseDictionary.initialMatches(for: normalized, limit: 3) {
                    let entries = lexicon.resolveEntries(for: phrase.word)
                    appendPinyin(
                        CandidateItem(
                            text: phrase.word,
                            source: .pinyinPhrase,
                            entries: entries,
                            consumedInputLength: normalized.count,
                            score: phrase.weight,
                            spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
                        )
                    )
                }
            }

            if tokens.count >= 2, let firstToken = tokens.first {
                let firstMatches = lexicon.pinyinExactIndex[firstToken.text] ?? []
                for entry in firstMatches.prefix(12) {
                    appendPinyin(
                        CandidateItem(
                            text: entry.char,
                            source: .pinyinSingle,
                            entries: [entry],
                            consumedInputLength: firstToken.endOffset,
                            score: 100,
                            spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                        )
                    )
                }
            }

            if pinyinItems.count < limit && normalized.count <= 6 {
                for entry in lexicon.allEntries {
                    if pinyinItems.count >= limit { break }
                    if entry.pinyin.contains(where: { $0.hasPrefix(normalized) }) {
                        appendPinyin(
                            CandidateItem(
                                text: entry.char,
                                source: .pinyinSingle,
                                entries: [entry],
                                consumedInputLength: normalized.count,
                                score: 10,
                                spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                            )
                        )
                    }
                }
            }

            // 3. 混输合并：纯五笔编码五笔直出排第 1；既像拼音又像五笔时拼音排第 1、五笔紧跟第 2/3 位
            if !isClearPinyin {
                for item in wubiExactItems { appendUnique(item) }
                for item in pinyinItems { appendUnique(item) }
            } else {
                if let topPinyin = pinyinItems.first {
                    appendUnique(topPinyin)
                }
                for item in wubiExactItems.prefix(2) {
                    appendUnique(item)
                }
                for item in pinyinItems.dropFirst() {
                    appendUnique(item)
                }
                for item in wubiExactItems.dropFirst(2) {
                    appendUnique(item)
                }
            }

            return results
        }
    }
}
