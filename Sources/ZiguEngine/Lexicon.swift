import Foundation

/// 不可变共享词库快照（线程安全，供多个 IMKInputController 会话与沙盒共享，避免重复加载与跨应用会话污染）。
public final class Lexicon: Sendable {
    public let schemaName: String
    public let schemaVersion: String
    public let allEntries: [CharacterEntry]
    public let phraseDictionary: PhraseDictionary
    public let teachingCatalog: TeachingCatalog

    public let charIndex: [String: CharacterEntry]
    public let charRank: [String: Int]
    public let pinyinExactIndex: [String: [CharacterEntry]]
    public let wubiExactIndex: [String: [CharacterEntry]]
    public let wubiPhraseExactIndex: [String: [PhraseEntry]]

    public init(
        dataset: WubiSchemaDataset,
        phraseDictionary: PhraseDictionary = .empty,
        teachingCatalog: TeachingCatalog = .loadBundled()
    ) {
        self.schemaName = dataset.schemaName
        self.schemaVersion = dataset.version
        self.allEntries = dataset.entries
        self.phraseDictionary = phraseDictionary
        self.teachingCatalog = teachingCatalog

        var chMap: [String: CharacterEntry] = [:]
        chMap.reserveCapacity(dataset.entries.count)
        var rankMap: [String: Int] = [:]
        rankMap.reserveCapacity(dataset.entries.count)
        var pyPrimaryIndex: [String: [CharacterEntry]] = [:]
        var pySecondaryIndex: [String: [CharacterEntry]] = [:]
        var wbIndex: [String: [CharacterEntry]] = [:]

        for (idx, entry) in dataset.entries.enumerated() {
            if chMap[entry.char] == nil {
                chMap[entry.char] = entry
                rankMap[entry.char] = idx
            }
            for py in entry.pinyin {
                if FullDictionaryLoader.isPrimaryPinyin(py, for: entry) {
                    pyPrimaryIndex[py, default: []].append(entry)
                } else {
                    pySecondaryIndex[py, default: []].append(entry)
                }
            }
            wbIndex[entry.wubiFull, default: []].append(entry)
            if let short = entry.wubiShort, short != entry.wubiFull {
                wbIndex[short, default: []].append(entry)
            }
        }

        // 主读音按语料频次排在前面，多音字次读音紧随其后，杜绝冷门次读音抢占高频单字首位。
        var pyIndex: [String: [CharacterEntry]] = [:]
        pyIndex.reserveCapacity(max(pyPrimaryIndex.count, pySecondaryIndex.count))
        for (py, primaries) in pyPrimaryIndex {
            if let secondaries = pySecondaryIndex[py] {
                pyIndex[py] = primaries + secondaries
            } else {
                pyIndex[py] = primaries
            }
        }
        for (py, secondaries) in pySecondaryIndex where pyIndex[py] == nil {
            pyIndex[py] = secondaries
        }

        // 不设 bucket.count < 10 上限，避免高频同码词组（如 QTQT 下的 猎狗/猩猩）被静默截断。
        var wbPhraseIndex: [String: [PhraseEntry]] = [:]
        wbPhraseIndex.reserveCapacity(32_000)
        var seenWordsByCode: [String: Set<String>] = [:]
        seenWordsByCode.reserveCapacity(32_000)

        for phrase in phraseDictionary.allPhrases {
            var phraseEntries: [CharacterEntry] = []
            phraseEntries.reserveCapacity(phrase.word.count)
            var allFound = true
            for ch in phrase.word {
                if let e = chMap[String(ch)] {
                    phraseEntries.append(e)
                } else {
                    allFound = false
                    break
                }
            }
            guard allFound, let encoded = WubiPhraseCodec.encode(entries: phraseEntries) else { continue }
            if seenWordsByCode[encoded.code, default: []].insert(phrase.word).inserted {
                wbPhraseIndex[encoded.code, default: []].append(phrase)
            }
        }

        self.charIndex = chMap
        self.charRank = rankMap
        self.pinyinExactIndex = pyIndex
        self.wubiExactIndex = wbIndex
        self.wubiPhraseExactIndex = wbPhraseIndex
    }

    public static func loadBundledDefault() throws -> Lexicon {
        guard let url = Bundle.module.url(forResource: "wubi98_starter", withExtension: "json") else {
            throw NSError(
                domain: "ZiguEngine",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "找不到内置 98 五笔词库 wubi98_starter.json"]
            )
        }
        let data = try Data(contentsOf: url)
        let curated = try JSONDecoder().decode(WubiSchemaDataset.self, from: data)
        let fullEntries = FullDictionaryLoader.loadBundledTSV()
        let merged = FullDictionaryLoader.merge(curated: curated.entries, full: fullEntries)
        let phrases = PhraseDictionary.loadBundled()
        let catalog = TeachingCatalog.loadBundled()
        let combined = WubiSchemaDataset(
            schemaName: curated.schemaName,
            version: fullEntries.isEmpty ? curated.version : "1.2-truthful(\(merged.count)c/\(phrases.phraseCount)p)",
            entries: merged
        )
        return Lexicon(dataset: combined, phraseDictionary: phrases, teachingCatalog: catalog)
    }

    public func entry(for char: String) -> CharacterEntry? {
        charIndex[char]
    }

    public func resolveEntries(for word: String) -> [CharacterEntry] {
        word.compactMap { charIndex[String($0)] }
    }

    public func firstCharWithPinyinPrefix(_ prefix: String) -> CharacterEntry? {
        guard prefix.count <= 6 else { return nil }
        return allEntries.first { $0.pinyin.contains(where: { $0.hasPrefix(prefix) }) }
    }

    /// 校验某个 4 码词组编码是否真的能在引擎的五笔词库中被反查出来。
    public func hasLookupableWubiPhrase(code: String, word: String) -> Bool {
        guard let bucket = wubiPhraseExactIndex[code.lowercased()] else { return false }
        return bucket.contains { $0.word == word }
    }
}
