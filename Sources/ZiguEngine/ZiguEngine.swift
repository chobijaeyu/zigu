import Foundation

/// 字骨核心输入与教学引擎（纯 Swift，无 UI 依赖，可直接复用至 IMKit 与沙盒）。
/// - 单字层：O(1) 哈希索引合并精选拆字库（wubi98_starter.json）与 20,895 字全量 98 五笔词典（wubi98_full.tsv）
/// - 词组/整句层：内置纯 Swift 拼音音节切分器 + 45,000 高频词组库（pinyin_phrases.tsv）+ Viterbi 动态规划整句组词
/// - 混输通道：原生支持拼音连打与 98 五笔编码直出共存（CandidateSource.wubiExact）
public final class ZiguEngine: ObservableObject {
    public let schemaName: String
    public let schemaVersion: String
    public let allEntries: [CharacterEntry]
    public let phraseDictionary: PhraseDictionary

    private let charIndex: [String: CharacterEntry]
    private let charRank: [String: Int]
    private let pinyinExactIndex: [String: [CharacterEntry]]
    private let wubiExactIndex: [String: [CharacterEntry]]
    private let wubiPhraseExactIndex: [String: [PhraseEntry]]

    @Published public private(set) var buffer: String = ""
    @Published public private(set) var candidateItems: [CandidateItem] = []
    @Published public private(set) var candidates: [CharacterEntry] = []
    @Published public private(set) var selectedIndex: Int = 0
    @Published public private(set) var focusedCharIndex: Int = 0
    @Published public private(set) var inputScheme: InputScheme = .pinyin
    @Published public private(set) var mode: InputMode = .pinyin
    @Published public private(set) var mastery: [String: MasteryRecord] = [:]
    @Published public private(set) var isCardExpanded: Bool = false
    @Published public var autoExpandTricky: Bool = true
    @Published public private(set) var breakdownMotionStart: Date = .distantPast

    public static let pageSize: Int = 7

    /// 输入串预览：拼音模式带音节分隔符（如 `shu'ru'fa`），98 五笔模式直接显示编码字母。
    public var formattedPreedit: String {
        switch inputScheme {
        case .pinyin:  return PinyinSegmenter.formattedPreedit(for: buffer)
        case .wubi:    return buffer
        case .english: return buffer
        }
    }

    public var selectedCandidateItem: CandidateItem? {
        guard candidateItems.indices.contains(selectedIndex) else { return nil }
        return candidateItems[selectedIndex]
    }

    public var currentPage: Int {
        guard !candidateItems.isEmpty else { return 0 }
        return selectedIndex / Self.pageSize
    }

    public var totalPages: Int {
        guard !candidateItems.isEmpty else { return 1 }
        return (candidateItems.count + Self.pageSize - 1) / Self.pageSize
    }

    public var currentPageCandidates: [(globalIndex: Int, pageOffset: Int, item: CandidateItem)] {
        guard !candidateItems.isEmpty else { return [] }
        let start = currentPage * Self.pageSize
        let end = min(start + Self.pageSize, candidateItems.count)
        guard start < end else { return [] }
        return (start..<end).enumerated().map { offset, idx in
            (globalIndex: idx, pageOffset: offset, item: candidateItems[idx])
        }
    }

    /// 当前高亮待拆解的单字：单字候选直接返回本身；词组/整句返回当前聚焦的字（默认自动挑出最值得学的字）。
    public var highlightedEntry: CharacterEntry? {
        switch mode {
        case .pinyin:
            guard let item = selectedCandidateItem, !item.entries.isEmpty else { return nil }
            let safeIndex = min(max(0, focusedCharIndex), item.entries.count - 1)
            return item.entries[safeIndex]
        case .wubiPractice(let target, _, _):
            return target
        }
    }

    public init(dataset: WubiSchemaDataset, phraseDictionary: PhraseDictionary = .empty) {
        self.schemaName = dataset.schemaName
        self.schemaVersion = dataset.version
        self.allEntries = dataset.entries
        self.phraseDictionary = phraseDictionary

        var chMap: [String: CharacterEntry] = [:]
        chMap.reserveCapacity(dataset.entries.count)
        var rankMap: [String: Int] = [:]
        rankMap.reserveCapacity(dataset.entries.count)
        var pyIndex: [String: [CharacterEntry]] = [:]
        var wbIndex: [String: [CharacterEntry]] = [:]
        for (idx, entry) in dataset.entries.enumerated() {
            if chMap[entry.char] == nil {
                chMap[entry.char] = entry
                rankMap[entry.char] = idx
            }
            for py in entry.pinyin {
                pyIndex[py, default: []].append(entry)
            }
            wbIndex[entry.wubiFull, default: []].append(entry)
            if let short = entry.wubiShort, short != entry.wubiFull {
                wbIndex[short, default: []].append(entry)
            }
        }

        var wbPhraseIndex: [String: [PhraseEntry]] = [:]
        wbPhraseIndex.reserveCapacity(32_000)
        for phrase in phraseDictionary.allPhrases {
            var phraseEntries: [CharacterEntry] = []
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
            var bucket = wbPhraseIndex[encoded.code] ?? []
            if bucket.count < 10 && !bucket.contains(where: { $0.word == phrase.word }) {
                bucket.append(phrase)
                wbPhraseIndex[encoded.code] = bucket
            }
        }

        self.charIndex = chMap
        self.charRank = rankMap
        self.pinyinExactIndex = pyIndex
        self.wubiExactIndex = wbIndex
        self.wubiPhraseExactIndex = wbPhraseIndex
    }

    public static func loadBundledDefault() throws -> ZiguEngine {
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
        let combined = WubiSchemaDataset(
            schemaName: curated.schemaName,
            version: fullEntries.isEmpty ? curated.version : "0.6-hybrid(\(merged.count)c/\(phrases.phraseCount)p)",
            entries: merged
        )
        return ZiguEngine(dataset: combined, phraseDictionary: phrases)
    }

    // MARK: - 单字检索（保留兼容接口）

    public func lookup(query: String, limit: Int = 24) -> [CharacterEntry] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }

        var results: [CharacterEntry] = []
        var seen = Set<String>()

        func appendUnique(_ items: [CharacterEntry]) {
            for item in items where results.count < limit {
                if seen.insert(item.char).inserted {
                    results.append(item)
                }
            }
        }

        if let exact = pinyinExactIndex[normalized] {
            appendUnique(exact)
        }
        if let wb = wubiExactIndex[normalized] {
            appendUnique(wb)
        }
        if results.count < limit {
            for entry in allEntries where results.count < limit {
                if entry.pinyin.contains(where: { $0.hasPrefix(normalized) }) {
                    if seen.insert(entry.char).inserted {
                        results.append(entry)
                    }
                }
            }
        }
        if results.count < limit {
            for entry in allEntries where results.count < limit {
                if entry.wubiFull.hasPrefix(normalized) || (entry.wubiShort?.hasPrefix(normalized) ?? false) {
                    if seen.insert(entry.char).inserted {
                        results.append(entry)
                    }
                }
            }
        }

        return results
    }

    // MARK: - 统一词组 / 整句 / 拼五混输检索

    public func lookupCandidates(query: String, limit: Int = 70) -> [CandidateItem] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }

        var results: [CandidateItem] = []
        var seenText = Set<String>()

        func appendUnique(_ item: CandidateItem) {
            guard results.count < limit, !item.entries.isEmpty else { return }
            if seenText.insert(item.text).inserted {
                results.append(item)
            }
        }

        switch inputScheme {
        case .english:
            return []

        case .wubi:
            let wubiHits = (normalized.count <= 4) ? (wubiExactIndex[normalized] ?? []) : []
            let wubiPhraseHits = (normalized.count == 4) ? (wubiPhraseExactIndex[normalized] ?? []) : []
            let commonSingleChars = wubiHits.filter { (charRank[$0.char] ?? Int.max) < 3_500 }
            let rareSingleChars = wubiHits.filter { (charRank[$0.char] ?? Int.max) >= 3_500 }

            for entry in commonSingleChars {
                appendUnique(
                    CandidateItem(
                        text: entry.char,
                        source: .wubiExact,
                        entries: [entry],
                        consumedInputLength: normalized.count,
                        score: 920_000
                    )
                )
            }
            for phrase in wubiPhraseHits {
                let entries = resolveEntries(for: phrase.word)
                appendUnique(
                    CandidateItem(
                        text: phrase.word,
                        source: .wubiExact,
                        entries: entries,
                        consumedInputLength: normalized.count,
                        score: 900_000 + min(phrase.weight, 10_000)
                    )
                )
            }
            for entry in rareSingleChars {
                appendUnique(
                    CandidateItem(
                        text: entry.char,
                        source: .wubiExact,
                        entries: [entry],
                        consumedInputLength: normalized.count,
                        score: 850_000
                    )
                )
            }
            if results.count < limit && normalized.count <= 4 {
                for entry in allEntries where results.count < limit {
                    if entry.wubiFull.hasPrefix(normalized) || (entry.wubiShort?.hasPrefix(normalized) ?? false) {
                        appendUnique(
                            CandidateItem(
                                text: entry.char,
                                source: .wubiExact,
                                entries: [entry],
                                consumedInputLength: normalized.count,
                                score: 50
                            )
                        )
                    }
                }
            }
            return results

        case .pinyin:
            let tokens = PinyinSegmenter.segment(normalized)
            let allCompletePinyin = !tokens.isEmpty && tokens.allSatisfy(\.isCompleteSyllable)

            if tokens.count >= 2 {
                let sylTexts = tokens.map(\.text)

                if allCompletePinyin {
                    for phrase in phraseDictionary.exactMatches(for: sylTexts, limit: 8) {
                        let entries = resolveEntries(for: phrase.word)
                        appendUnique(
                            CandidateItem(
                                text: phrase.word,
                                source: .pinyinPhrase,
                                entries: entries,
                                consumedInputLength: normalized.count,
                                score: phrase.weight
                            )
                        )
                    }
                }

                if let composed = phraseDictionary.composeSentence(
                    tokens: tokens,
                    topSingleChar: { [weak self] syl in
                        guard let self else { return nil }
                        if let first = self.pinyinExactIndex[syl]?.first {
                            return (first.char, 1000)
                        }
                        if let prefixFirst = self.firstCharWithPinyinPrefix(syl) {
                            return (prefixFirst.char, 100)
                        }
                        return nil
                    }
                ) {
                    let entries = resolveEntries(for: composed.text)
                    if entries.count >= 2 {
                        appendUnique(
                            CandidateItem(
                                text: composed.text,
                                source: .pinyinSentence,
                                entries: entries,
                                consumedInputLength: normalized.count,
                                score: composed.score
                            )
                        )
                    }
                }

                if tokens.allSatisfy({ $0.text.count == 1 }) && normalized.count >= 2 && normalized.count <= 4 {
                    for phrase in phraseDictionary.initialMatches(for: normalized, limit: 6) {
                        let entries = resolveEntries(for: phrase.word)
                        appendUnique(
                            CandidateItem(
                                text: phrase.word,
                                source: .pinyinPhrase,
                                entries: entries,
                                consumedInputLength: normalized.count,
                                score: phrase.weight
                            )
                        )
                    }
                }

                let maxPrefixSpan = min(4, tokens.count - 1)
                if maxPrefixSpan >= 2 {
                    for span in stride(from: maxPrefixSpan, through: 2, by: -1) {
                        let prefixTokens = Array(tokens.prefix(span))
                        guard prefixTokens.allSatisfy(\.isCompleteSyllable) else { continue }
                        let consumed = prefixTokens.last?.endOffset ?? normalized.count
                        for phrase in phraseDictionary.exactMatches(for: prefixTokens.map(\.text), limit: 3) {
                            let entries = resolveEntries(for: phrase.word)
                            appendUnique(
                                CandidateItem(
                                    text: phrase.word,
                                    source: .pinyinPhrase,
                                    entries: entries,
                                    consumedInputLength: consumed,
                                    score: phrase.weight
                                )
                            )
                        }
                    }
                }

                if let firstToken = tokens.first {
                    let firstMatches = pinyinExactIndex[firstToken.text] ?? []
                    for entry in firstMatches.prefix(12) {
                        appendUnique(
                            CandidateItem(
                                text: entry.char,
                                source: .pinyinSingle,
                                entries: [entry],
                                consumedInputLength: firstToken.endOffset,
                                score: 100
                            )
                        )
                    }
                }
            }

            if let exactChars = pinyinExactIndex[normalized] {
                for entry in exactChars {
                    appendUnique(
                        CandidateItem(
                            text: entry.char,
                            source: .pinyinSingle,
                            entries: [entry],
                            consumedInputLength: normalized.count,
                            score: 500
                        )
                    )
                }
            }

            if results.count < limit {
                for entry in allEntries where results.count < limit {
                    if entry.pinyin.contains(where: { $0.hasPrefix(normalized) }) {
                        appendUnique(
                            CandidateItem(
                                text: entry.char,
                                source: .pinyinSingle,
                                entries: [entry],
                                consumedInputLength: normalized.count,
                                score: 10
                            )
                        )
                    }
                }
            }

            return results
        }
    }

    // MARK: - 方案模式切换（Shift 轮换：拼音 -> 98五笔 -> 英文 -> 拼音）

    @discardableResult
    public func cycleInputScheme() -> (newScheme: InputScheme, committedRawBuffer: String?) {
        let raw = buffer.isEmpty ? nil : buffer
        if !buffer.isEmpty {
            resetSession()
        }
        inputScheme = inputScheme.next
        return (inputScheme, raw)
    }

    public func setInputScheme(_ scheme: InputScheme) {
        if !buffer.isEmpty {
            resetSession()
        }
        inputScheme = scheme
    }

    // MARK: - 键盘事件驱动状态机

    @discardableResult
    public func handleLetter(_ ch: Character) -> EngineAction {
        guard inputScheme != .english else { return .ignored }
        let lower = String(ch).lowercased()
        guard lower.count == 1, let scalar = lower.unicodeScalars.first,
              CharacterSet.lowercaseLetters.contains(scalar) else {
            return .ignored
        }

        switch mode {
        case .pinyin:
            buffer.append(lower)
            refreshCandidates()
            return .updated

        case .wubiPractice(let target, let typed, _):
            settleBreakdownAnimation()
            let nextIndex = typed.count
            guard nextIndex < target.wubiFull.count else { return .ignored }
            let expectedChar = String(target.wubiFull[target.wubiFull.index(target.wubiFull.startIndex, offsetBy: nextIndex)])

            if lower == expectedChar {
                let updatedTyped = typed + lower
                if updatedTyped == target.wubiFull {
                    recordMastery(for: target.char, practiced: true)
                    resetSession()
                    return .committed(text: target.char, practiced: true)
                } else {
                    mode = .wubiPractice(target: target, typed: updatedTyped, lastMismatch: nil)
                    return .updated
                }
            } else {
                mode = .wubiPractice(target: target, typed: typed, lastMismatch: lower.uppercased())
                return .updated
            }
        }
    }

    @discardableResult
    public func handleBackspace() -> EngineAction {
        switch mode {
        case .pinyin:
            guard !buffer.isEmpty else { return .ignored }
            buffer.removeLast()
            refreshCandidates()
            return .updated

        case .wubiPractice(let target, let typed, _):
            if typed.isEmpty {
                mode = .pinyin
            } else {
                mode = .wubiPractice(target: target, typed: String(typed.dropLast()), lastMismatch: nil)
            }
            return .updated
        }
    }

    @discardableResult
    public func moveSelection(delta: Int) -> EngineAction {
        guard case .pinyin = mode, !candidateItems.isEmpty else { return .ignored }
        let previousChar = highlightedEntry?.char
        let count = candidateItems.count
        selectedIndex = (selectedIndex + delta % count + count) % count
        syncFocusedCharForCurrentCandidate()
        syncAutoExpandIfNeeded()
        if isCardExpanded, highlightedEntry?.char != previousChar {
            replayBreakdownAnimation()
        }
        return .updated
    }

    @discardableResult
    public func nextPage() -> EngineAction {
        guard case .pinyin = mode, currentPage + 1 < totalPages else { return .ignored }
        let previousChar = highlightedEntry?.char
        selectedIndex = (currentPage + 1) * Self.pageSize
        syncFocusedCharForCurrentCandidate()
        syncAutoExpandIfNeeded()
        if isCardExpanded, highlightedEntry?.char != previousChar {
            replayBreakdownAnimation()
        }
        return .updated
    }

    @discardableResult
    public func previousPage() -> EngineAction {
        guard case .pinyin = mode, currentPage > 0 else { return .ignored }
        let previousChar = highlightedEntry?.char
        selectedIndex = (currentPage - 1) * Self.pageSize
        syncFocusedCharForCurrentCandidate()
        syncAutoExpandIfNeeded()
        if isCardExpanded, highlightedEntry?.char != previousChar {
            replayBreakdownAnimation()
        }
        return .updated
    }

    /// 在多字词组/整句候选内切换要拆解的单字（如在 `[输] 入 法` 中切到 `入` 或 `法`）。
    @discardableResult
    public func selectFocusedChar(at index: Int) -> EngineAction {
        guard case .pinyin = mode,
              let item = selectedCandidateItem,
              item.entries.indices.contains(index) else {
            return .ignored
        }
        guard focusedCharIndex != index else {
            replayBreakdownAnimation()
            return .updated
        }
        focusedCharIndex = index
        if isCardExpanded {
            replayBreakdownAnimation()
        }
        return .updated
    }

    @discardableResult
    public func moveFocusedChar(delta: Int) -> EngineAction {
        guard case .pinyin = mode,
              let item = selectedCandidateItem,
              item.entries.count > 1 else {
            return .ignored
        }
        let count = item.entries.count
        let next = (focusedCharIndex + delta % count + count) % count
        return selectFocusedChar(at: next)
    }

    @discardableResult
    public func setCardExpanded(_ expanded: Bool) -> EngineAction {
        guard !candidateItems.isEmpty else { return .ignored }
        let wasExpanded = isCardExpanded
        if !expanded, case .wubiPractice = mode {
            mode = .pinyin
        }
        isCardExpanded = expanded
        if expanded && !wasExpanded {
            replayBreakdownAnimation()
        }
        return .updated
    }

    public func replayBreakdownAnimation() {
        guard isCardExpanded, highlightedEntry != nil else { return }
        breakdownMotionStart = Date()
    }

    public func settleBreakdownAnimation() {
        breakdownMotionStart = .distantPast
    }

    @discardableResult
    public func toggleCardExpanded() -> EngineAction {
        setCardExpanded(!isCardExpanded)
    }

    /// Tab 键：在「拼音浏览」与「原地五笔跟打」之间丝滑切换，并自动展开下方拆字卡。
    @discardableResult
    public func togglePracticeMode() -> EngineAction {
        switch mode {
        case .pinyin:
            guard let entry = highlightedEntry else { return .ignored }
            let wasExpanded = isCardExpanded
            isCardExpanded = true
            mode = .wubiPractice(target: entry, typed: "", lastMismatch: nil)
            if !wasExpanded {
                replayBreakdownAnimation()
            }
            return .updated
        case .wubiPractice:
            mode = .pinyin
            return .updated
        }
    }

    @discardableResult
    public func commitSelected() -> EngineAction {
        switch mode {
        case .pinyin:
            guard let item = selectedCandidateItem else {
                guard !buffer.isEmpty else { return .ignored }
                let raw = buffer
                resetSession()
                return .committed(text: raw, practiced: false)
            }
            for entry in item.entries {
                recordMastery(for: entry.char, practiced: false)
            }

            // 支持整句逐段选词：若只消耗了部分拼音缓冲，保留剩余拼音继续组词！
            if item.consumedInputLength > 0 && item.consumedInputLength < buffer.count {
                buffer = String(buffer.dropFirst(item.consumedInputLength))
                refreshCandidates()
                return .partialCommitted(text: item.text)
            } else {
                resetSession()
                return .committed(text: item.text, practiced: false)
            }

        case .wubiPractice(let target, _, _):
            recordMastery(for: target.char, practiced: false)
            resetSession()
            return .committed(text: target.char, practiced: false)
        }
    }

    @discardableResult
    public func commitCandidate(at index: Int) -> EngineAction {
        guard case .pinyin = mode, candidateItems.indices.contains(index) else { return .ignored }
        selectedIndex = index
        return commitSelected()
    }

    @discardableResult
    public func commitCandidateOnCurrentPage(at pageOffset: Int) -> EngineAction {
        guard case .pinyin = mode, pageOffset >= 0, pageOffset < Self.pageSize else { return .ignored }
        let globalIndex = currentPage * Self.pageSize + pageOffset
        return commitCandidate(at: globalIndex)
    }

    @discardableResult
    public func handleEscape() -> EngineAction {
        switch mode {
        case .wubiPractice:
            mode = .pinyin
            return .updated
        case .pinyin:
            if isCardExpanded {
                isCardExpanded = false
                return .updated
            }
            guard !buffer.isEmpty else { return .ignored }
            resetSession()
            return .updated
        }
    }

    public func masteryRecord(for char: String) -> MasteryRecord {
        mastery[char] ?? MasteryRecord()
    }

    // MARK: - Internal helpers

    private func refreshCandidates() {
        let previousChar = highlightedEntry?.char
        let wasExpanded = isCardExpanded
        candidateItems = lookupCandidates(query: buffer)
        candidates = candidateItems.compactMap { $0.entries.first }
        selectedIndex = 0
        syncFocusedCharForCurrentCandidate()
        if candidateItems.isEmpty {
            isCardExpanded = false
        } else {
            syncAutoExpandIfNeeded()
            if isCardExpanded && (!wasExpanded || highlightedEntry?.char != previousChar) {
                replayBreakdownAnimation()
            }
        }
    }

    /// 在词组/整句中智能挑选最值得展示拆字的单字：优先易忘字 -> 其次未跟打过的 4 码字 -> 否则首字。
    private func syncFocusedCharForCurrentCandidate() {
        guard let item = selectedCandidateItem, item.entries.count > 1 else {
            focusedCharIndex = 0
            return
        }
        if let trickyIdx = item.entries.firstIndex(where: { $0.isTricky && !masteryRecord(for: $0.char).isFamiliar }) {
            focusedCharIndex = trickyIdx
            return
        }
        if let unpracticedFourKey = item.entries.firstIndex(where: {
            $0.wubiFull.count == 4 && masteryRecord(for: $0.char).practicedCount == 0
        }) {
            focusedCharIndex = unpracticedFourKey
            return
        }
        focusedCharIndex = 0
    }

    private func resolveEntries(for word: String) -> [CharacterEntry] {
        word.compactMap { ch in
            let s = String(ch)
            return charIndex[s]
        }
    }

    private func firstCharWithPinyinPrefix(_ prefix: String) -> CharacterEntry? {
        allEntries.first { $0.pinyin.contains(where: { $0.hasPrefix(prefix) }) }
    }

    private func syncAutoExpandIfNeeded() {
        guard autoExpandTricky, let item = selectedCandidateItem, !item.isMultiChar, let entry = highlightedEntry else { return }
        if entry.isTricky {
            isCardExpanded = true
        }
    }

    private func resetSession() {
        buffer = ""
        candidateItems = []
        candidates = []
        selectedIndex = 0
        focusedCharIndex = 0
        mode = .pinyin
        isCardExpanded = false
    }

    private func recordMastery(for char: String, practiced: Bool) {
        var record = mastery[char] ?? MasteryRecord()
        record.seenCount += 1
        if practiced {
            record.practicedCount += 1
        }
        mastery[char] = record
    }
}
