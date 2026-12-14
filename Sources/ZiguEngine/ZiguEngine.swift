import Foundation

/// 字骨核心输入与教学引擎（纯 Swift，无 UI 依赖，可直接复用至 IMKit 与沙盒）。
/// - 单字层：O(1) 哈希索引合并精选拆字库（wubi98_starter.json）与 20,895 字全量 98 五笔词典（wubi98_full.tsv）
/// - 词组/整句层：内置纯 Swift 拼音音节切分器 + 45,000 高频词组库（pinyin_phrases.tsv）+ Viterbi 动态规划整句组词（带真实词块边界）
/// - 冷启动教学层：一句只练一块、一块只独立想一个键、字根/词块双账本与防泄题统一展示出口
public final class ZiguEngine: ObservableObject {
    public let schemaName: String
    public let schemaVersion: String
    public let allEntries: [CharacterEntry]
    public let phraseDictionary: PhraseDictionary
    public let teachingCatalog: TeachingCatalog

    private let learningStore: LearningStore
    private let bookmarkStore: ExplorerBookmarkStore
    private let clock: () -> Date
    private var compositionGeneration: UInt64 = 0
    private var nextSessionID: UInt64 = 1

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
    @Published public private(set) var learningHistory: LearningHistory
    @Published public private(set) var isCardExpanded: Bool = false
    @Published public var autoExpandTricky: Bool = false
    @Published public var guidedColdStartEnabled: Bool = true
    @Published public var transparentGuidanceMode: Bool = true {
        didSet { refreshChunkRecommendation() }
    }
    @Published public var showCompanionHint: Bool = true
    @Published public private(set) var bookmarkedChars: [String] = []
    @Published public private(set) var breakdownMotionStart: Date = .distantPast
    @Published public private(set) var recommendedChunkPlan: ChunkPracticePlan?
    @Published public private(set) var selectedPracticeSpan: ChunkSpan?

    public static let pageSize: Int = 7

    /// 输入串预览：拼音候选带音节分隔符（如 `shu'ru'fa`），五笔候选或英文直接显示原始字母。
    public var formattedPreedit: String {
        switch inputScheme {
        case .pinyin:
            if selectedCandidateItem?.source == .wubiExact {
                return buffer
            }
            return PinyinSegmenter.formattedPreedit(for: buffer)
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

    /// 当前高亮待拆解的单字：单字候选直接返回本身；词组/整句返回当前聚焦的字；练块模式返回当前焦点槽位对应的字。
    public var highlightedEntry: CharacterEntry? {
        switch mode {
        case .pinyin:
            guard let item = selectedCandidateItem, !item.entries.isEmpty else { return nil }
            let safeIndex = min(max(0, focusedCharIndex), item.entries.count - 1)
            return item.entries[safeIndex]
        case .wubiPractice(let target, _, _):
            return target
        case .chunkPractice(let session):
            guard let slot = session.activeSlot,
                  session.plan.item.entries.indices.contains(slot.charOffset) else {
                return nil
            }
            return session.plan.item.entries[slot.charOffset]
        }
    }

    /// 练块模式下的统一展示模型（默认透明原理解释；关闭透明模式后自动切换为防泄题盲打）。
    public var currentHintPresentation: HintPresentation? {
        guard case .chunkPractice(let session) = mode else { return nil }
        return LearningPolicy.presentation(
            session: session,
            history: learningHistory,
            catalog: teachingCatalog,
            transparentMode: transparentGuidanceMode
        )
    }

    /// 当前是否处于新手静默窗口（连续主动取消两次后静默接下来 10 次完整提交）。
    public var isRecommendationSilenced: Bool {
        learningHistory.completeCommitCount < learningHistory.silenceUntilCommit
    }

    public init(
        dataset: WubiSchemaDataset,
        phraseDictionary: PhraseDictionary = .empty,
        teachingCatalog: TeachingCatalog = .loadBundled(),
        learningStore: LearningStore = .inMemory,
        bookmarkStore: ExplorerBookmarkStore = .inMemory,
        clock: @escaping () -> Date = Date.init
    ) {
        self.schemaName = dataset.schemaName
        self.schemaVersion = dataset.version
        self.allEntries = dataset.entries
        self.phraseDictionary = phraseDictionary
        self.teachingCatalog = teachingCatalog
        self.learningStore = learningStore
        self.bookmarkStore = bookmarkStore
        self.clock = clock
        self.learningHistory = learningStore.load()
        self.bookmarkedChars = bookmarkStore.load()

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

    public static func loadBundledDefault(
        learningStore: LearningStore = .inMemory,
        bookmarkStore: ExplorerBookmarkStore = .defaultShared(),
        clock: @escaping () -> Date = Date.init
    ) throws -> ZiguEngine {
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
        return ZiguEngine(
            dataset: combined,
            phraseDictionary: phrases,
            teachingCatalog: catalog,
            learningStore: learningStore,
            bookmarkStore: bookmarkStore,
            clock: clock
        )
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

    // MARK: - 统一词组 / 整句 / 98 五笔检索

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
                        score: 920_000,
                        spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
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
                        score: 900_000 + min(phrase.weight, 10_000),
                        spans: [ChunkSpan(range: 0..<entries.count, isDictionaryWord: true)]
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
                        score: 850_000,
                        spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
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
                                score: 50,
                                spans: [ChunkSpan(range: 0..<1, isDictionaryWord: false)]
                            )
                        )
                    }
                }
            }
            return results

        case .pinyin:
            // 1. 收集 98 五笔精确匹配（单字一/二/三/四码 + 4 码词组），用于中英两态下的「五笔拼音混输」
            var wubiExactItems: [CandidateItem] = []
            var seenWubi = Set<String>()
            if normalized.count <= 4 {
                let wubiHits = wubiExactIndex[normalized] ?? []
                let wubiPhraseHits = (normalized.count == 4) ? (wubiPhraseExactIndex[normalized] ?? []) : []
                let commonSingleChars = wubiHits.filter { (charRank[$0.char] ?? Int.max) < 3_500 }
                let rareSingleChars = wubiHits.filter { (charRank[$0.char] ?? Int.max) >= 3_500 }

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
                    let entries = resolveEntries(for: phrase.word)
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

            // 2. 收集拼音候选（词组、整句、简拼、单字、前缀补全）
            let tokens = PinyinSegmenter.segment(normalized)
            let allCompletePinyin = !tokens.isEmpty && tokens.allSatisfy(\.isCompleteSyllable)
            let hasExactPinyinChar = !(pinyinExactIndex[normalized]?.isEmpty ?? true)
            let exactPhraseMatches: [PhraseEntry] = (tokens.count >= 2 && allCompletePinyin)
                ? phraseDictionary.exactMatches(for: tokens.map(\.text), limit: 8)
                : []
            let hasExactPinyinPhrase = !exactPhraseMatches.isEmpty
            let isCompletePinyinSentence = (tokens.count >= 2 && allCompletePinyin && normalized.count >= 3)
            let isClearPinyin = hasExactPinyinChar || hasExactPinyinPhrase || isCompletePinyinSentence

            var pinyinItems: [CandidateItem] = []
            var seenPinyin = Set<String>()
            func appendPinyin(_ item: CandidateItem) {
                guard pinyinItems.count < limit, !item.entries.isEmpty else { return }
                if seenPinyin.insert(item.text).inserted {
                    pinyinItems.append(item)
                }
            }

            if tokens.count >= 2 {
                for phrase in exactPhraseMatches {
                    let entries = resolveEntries(for: phrase.word)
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

                if let composed = phraseDictionary.composeDetailed(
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

                if tokens.allSatisfy({ $0.text.count == 1 }) && normalized.count >= 2 && normalized.count <= 4 {
                    for phrase in phraseDictionary.initialMatches(for: normalized, limit: 6) {
                        let entries = resolveEntries(for: phrase.word)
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

                let maxPrefixSpan = min(4, tokens.count - 1)
                if maxPrefixSpan >= 2 {
                    for span in stride(from: maxPrefixSpan, through: 2, by: -1) {
                        let prefixTokens = Array(tokens.prefix(span))
                        guard prefixTokens.allSatisfy(\.isCompleteSyllable) else { continue }
                        let consumed = prefixTokens.last?.endOffset ?? normalized.count
                        for phrase in phraseDictionary.exactMatches(for: prefixTokens.map(\.text), limit: 3) {
                            let entries = resolveEntries(for: phrase.word)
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

                if let firstToken = tokens.first {
                    let firstMatches = pinyinExactIndex[firstToken.text] ?? []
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
            }

            if let exactChars = pinyinExactIndex[normalized] {
                for entry in exactChars {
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
            }

            if pinyinItems.count < limit {
                for entry in allEntries where pinyinItems.count < limit {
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

            // 3. 混输合并：纯五笔编码（非完整拼音）五笔直出排第 1；既像拼音又像五笔时拼音排第 1、五笔紧跟第 2/3 位（带「五」标）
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

    // MARK: - 方案模式切换（Shift 轮换：拼音 -> 98五笔 -> 英文 -> 拼音）

    @discardableResult
    public func cycleInputScheme() -> (newScheme: InputScheme, committedRawBuffer: String?) {
        if case .chunkPractice(var session) = mode {
            LearningPolicy.settleFocusAttempt(
                session: &session,
                history: &learningHistory,
                catalog: teachingCatalog,
                now: clock()
            )
            persistHistory()
        }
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

        case .chunkPractice(var session):
            return handleChunkPracticeLetter(lower.uppercased(), session: &session)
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

        case .chunkPractice(var session):
            if session.cursor == 0 {
                exitChunkPracticeToBrowse(&session, countDismissal: true)
                return .updated
            }
            session.cursor -= 1
            session.attempts[session.cursor].revisited = true
            session.attempts[session.cursor].completed = false
            session.slotEnteredAt = clock()
            session.slotRevision &+= 1
            session.lastWrongFeedback = nil
            let (_, initAid) = LearningPolicy.initialStageAndAid(
                for: session.cursor,
                plan: session.plan,
                history: learningHistory
            )
            session.currentAid = max(session.attempts[session.cursor].aidBeforeFirst, initAid)
            mode = .chunkPractice(session)
            return .updated
        }
    }

    @discardableResult
    public func moveSelection(delta: Int) -> EngineAction {
        guard case .pinyin = mode, !candidateItems.isEmpty else { return .ignored }
        let previousChar = highlightedEntry?.char
        let count = candidateItems.count
        selectedIndex = (selectedIndex + delta % count + count) % count
        selectedPracticeSpan = nil
        syncFocusedCharForCurrentCandidate()
        refreshChunkRecommendation()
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
        selectedPracticeSpan = nil
        syncFocusedCharForCurrentCandidate()
        refreshChunkRecommendation()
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
        selectedPracticeSpan = nil
        syncFocusedCharForCurrentCandidate()
        refreshChunkRecommendation()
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
            recordExplicitLookupExposure(for: item.entries[index].char)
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

    /// 练前点击某个词块改选焦点块（进入练习后冻结，不可再换块）。
    @discardableResult
    public func selectPracticeSpan(_ span: ChunkSpan) -> EngineAction {
        guard case .pinyin = mode,
              let item = selectedCandidateItem,
              span.range.lowerBound >= 0,
              span.range.upperBound <= item.entries.count,
              span.range.count >= 2 else {
            return .ignored
        }
        selectedPracticeSpan = span
        recommendedChunkPlan = LearningPolicy.chooseFocus(
            item: item,
            buffer: buffer,
            generation: compositionGeneration,
            history: learningHistory,
            catalog: teachingCatalog,
            now: clock(),
            preferredSpan: span,
            requireScoreThreshold: false
        )
        return .updated
    }

    @discardableResult
    public func setCardExpanded(_ expanded: Bool) -> EngineAction {
        guard !candidateItems.isEmpty else { return .ignored }
        let wasExpanded = isCardExpanded
        if !expanded {
            if case .wubiPractice = mode {
                mode = .pinyin
            } else if case .chunkPractice(var session) = mode {
                exitChunkPracticeToBrowse(&session, countDismissal: true)
            }
        }
        isCardExpanded = expanded
        if expanded && !wasExpanded {
            if case .pinyin = mode, let entry = highlightedEntry {
                recordExplicitLookupExposure(for: entry.char)
            }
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

    /// 统一 Tab 键行为：浏览态只展开/收起拆字卡（绝不自动劫持键盘进跟打）；若已手动进入跟打态则退出回到浏览。
    @discardableResult
    public func handleTabToggleCard() -> EngineAction {
        switch mode {
        case .pinyin:
            return toggleCardExpanded()
        case .wubiPractice:
            mode = .pinyin
            return .updated
        case .chunkPractice(var session):
            exitChunkPracticeToBrowse(&session, countDismissal: true)
            return .updated
        }
    }

    /// 练块模式下按 ↓ 或点「提示」：跟打模式切换迷你键盘显示；回忆模式仅对当前槽位升一级帮助（无 → 根 → 区 → 键）。
    @discardableResult
    public func requestHintStep() -> EngineAction {
        guard case .chunkPractice(var session) = mode else { return .ignored }
        if session.isGuidedPractice {
            session.isKeyboardVisible.toggle()
            mode = .chunkPractice(session)
            return .updated
        }
        let nextAid = session.currentAid.next
        guard nextAid != session.currentAid else { return .updated }
        session.currentAid = nextAid
        if session.attempts[session.cursor].firstKey == nil {
            session.attempts[session.cursor].aidBeforeFirst = max(session.attempts[session.cursor].aidBeforeFirst, nextAid)
        }
        if session.cursor == session.plan.focus, let slot = session.activeSlot {
            learningHistory.markCharExposed(slot.char, catalog: teachingCatalog)
        }
        mode = .chunkPractice(session)
        return .updated
    }

    /// 计时器回调：按当前槽位已停顿时间推进渐进提示（带 generation / sessionID / slot / revision 过期校验）。
    @discardableResult
    public func tickHintElapsed(
        generation: UInt64? = nil,
        sessionID: UInt64? = nil,
        slotIndex: Int? = nil,
        revision: UInt64? = nil
    ) -> EngineAction {
        guard case .chunkPractice(var session) = mode else { return .ignored }
        if let generation, generation != compositionGeneration { return .ignored }
        if let sessionID, sessionID != session.sessionID { return .ignored }
        if let slotIndex, slotIndex != session.cursor { return .ignored }
        if let revision, revision != session.slotRevision { return .ignored }

        let elapsedMS = max(0, Int(clock().timeIntervalSince(session.slotEnteredAt) * 1000))
        let (stage, _) = LearningPolicy.initialStageAndAid(
            for: session.cursor,
            plan: session.plan,
            history: learningHistory
        )
        let upgraded = LearningPolicy.timedAidLevel(
            stage: stage,
            elapsedMS: elapsedMS,
            currentAid: session.currentAid
        )
        guard upgraded != session.currentAid else { return .ignored }

        session.currentAid = upgraded
        if session.attempts[session.cursor].firstKey == nil {
            session.attempts[session.cursor].aidBeforeFirst = max(session.attempts[session.cursor].aidBeforeFirst, upgraded)
        }
        if session.cursor == session.plan.focus, upgraded > .none, let slot = session.activeSlot {
            learningHistory.markCharExposed(slot.char, catalog: teachingCatalog)
        }
        mode = .chunkPractice(session)
        return .updated
    }

    /// Tab 键：
    /// - 完整多字拼音候选：若存在合格双字块，进入 `.chunkPractice(ChunkSession)`（冻结整句与焦点块）；
    /// - 单字候选：沿用单字 `.wubiPractice`；
    /// - 已在练习态：退出回到原候选浏览。
    @discardableResult
    public func togglePracticeMode() -> EngineAction {
        switch mode {
        case .pinyin:
            guard let item = selectedCandidateItem else { return .ignored }

            // 完整多字拼音候选优先走整句练块闭环
            if guidedColdStartEnabled,
               inputScheme == .pinyin,
               item.isMultiChar,
               item.consumedInputLength == buffer.count {
                let plan = recommendedChunkPlan ?? LearningPolicy.chooseFocus(
                    item: item,
                    buffer: buffer,
                    generation: compositionGeneration,
                    history: learningHistory,
                    catalog: teachingCatalog,
                    now: clock(),
                    preferredSpan: selectedPracticeSpan,
                    requireScoreThreshold: false
                )
                guard let plan else {
                    // 多字无合格双字块时，仅展开查字，不开旧单字跟打以免丢整句
                    isCardExpanded = true
                    if let entry = highlightedEntry {
                        recordExplicitLookupExposure(for: entry.char)
                    }
                    replayBreakdownAnimation()
                    return .updated
                }

                let now = clock()
                let (_, computedAid) = LearningPolicy.initialStageAndAid(
                    for: 0,
                    plan: plan,
                    history: learningHistory
                )
                let initialAid: AidLevel = transparentGuidanceMode ? .key : computedAid
                let focusEligible = !transparentGuidanceMode
                    && plan.isTransferOpportunity
                    && !learningHistory.globallyExposedChars.contains(plan.focusSlot.char)
                let session = ChunkSession(
                    sessionID: nextSessionID,
                    plan: plan,
                    slotEnteredAt: now,
                    initialAid: initialAid,
                    focusEligibleAtEntry: focusEligible,
                    isGuidedPractice: transparentGuidanceMode,
                    isKeyboardVisible: false
                )
                nextSessionID &+= 1
                learningHistory.practiceEntriesCount += 1
                let chunkKey = LearningPolicy.chunkStorageKey(text: plan.chunkText, slots: plan.slots)
                var cMastery = learningHistory.chunks[chunkKey] ?? ChunkMastery()
                cMastery.started += 1
                learningHistory.chunks[chunkKey] = cMastery
                if plan.focus == 0 && initialAid > .none {
                    learningHistory.markCharExposed(plan.focusSlot.char, catalog: teachingCatalog)
                }
                isCardExpanded = true
                mode = .chunkPractice(session)
                persistHistory()
                return .updated
            }

            // 单字候选沿用原单字跟打路径
            guard !item.isMultiChar, let entry = highlightedEntry else {
                isCardExpanded = true
                return .updated
            }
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

        case .chunkPractice(var session):
            exitChunkPracticeToBrowse(&session, countDismissal: true)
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
            return commitItem(item, practiced: false)

        case .wubiPractice(let target, _, _):
            recordMastery(for: target.char, practiced: false)
            resetSession()
            return .committed(text: target.char, practiced: false)

        case .chunkPractice(var session):
            // 练到一半按空格/回车/宿主 commitComposition：先结算已发生证据，再完整提交原候选！
            LearningPolicy.settleFocusAttempt(
                session: &session,
                history: &learningHistory,
                catalog: teachingCatalog,
                now: clock()
            )
            persistHistory()
            return commitItem(session.plan.item, practiced: false)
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
        case .chunkPractice(var session):
            exitChunkPracticeToBrowse(&session, countDismissal: true)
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

    /// 供 IME 失焦/切应用/强制取消时一次性清空会话并失效所有过期计时回调。
    public func cancelComposition() {
        if case .chunkPractice(var session) = mode {
            LearningPolicy.settleFocusAttempt(
                session: &session,
                history: &learningHistory,
                catalog: teachingCatalog,
                now: clock()
            )
            persistHistory()
        }
        resetSession()
    }

    /// 显式查字/打开地图时记录曝光，防止后续把已看过的字误计为新字迁移。
    public func recordExplicitLookupExposure(for char: String) {
        learningHistory.markCharExposed(char, catalog: teachingCatalog)
        persistHistory()
    }

    /// 打开五笔分区地图时，如果当前正在练块，算一次主动求助。
    public func recordMapOpenedAsAid() {
        if case .chunkPractice(var session) = mode {
            session.currentAid = .key
            if session.attempts[session.cursor].firstKey == nil {
                session.attempts[session.cursor].aidBeforeFirst = .key
            }
            if let slot = session.activeSlot {
                learningHistory.markCharExposed(slot.char, catalog: teachingCatalog)
            }
            mode = .chunkPractice(session)
            persistHistory()
        }
    }

    /// 重置本地冷启动学习进度（沙盒设置页或测试用）。
    public func resetLearningHistory() {
        learningHistory = LearningHistory()
        learningStore.clear()
        refreshChunkRecommendation()
    }

    public func saveLearningHistoryImmediately() {
        learningStore.saveImmediately(learningHistory)
    }

    public func masteryRecord(for char: String) -> MasteryRecord {
        mastery[char] ?? MasteryRecord()
    }

    // MARK: - 场景 A 真实事实提取 & 探索器跨进程收藏

    public func entry(for char: String) -> CharacterEntry? {
        charIndex[char]
    }

    public func isBookmarked(_ char: String) -> Bool {
        bookmarkedChars.contains(char)
    }

    public func toggleBookmark(for char: String) {
        if let idx = bookmarkedChars.firstIndex(of: char) {
            bookmarkedChars.remove(at: idx)
        } else {
            bookmarkedChars.insert(char, at: 0)
        }
        bookmarkStore.save(bookmarkedChars)
    }

    public func reloadBookmarks() {
        bookmarkedChars = bookmarkStore.load()
    }

    /// 场景 A 正常打字顶栏：最多提取一条经过人工审核的真实拆字事实（如 `们 亻 W · 门 U`），未审核或冲突字绝不伪造。
    public func verifiedBrowseFact(for item: CandidateItem) -> (char: String, summary: String)? {
        let targetEntries: [CharacterEntry]
        if let plan = recommendedChunkPlan, plan.item.text == item.text {
            let slice = item.entries[max(0, plan.span.range.lowerBound)..<min(item.entries.count, plan.span.range.upperBound)]
            targetEntries = Array(slice)
        } else {
            targetEntries = item.entries
        }

        for entry in targetEntries {
            if teachingCatalog.divergentChars.contains(entry.char) { continue }

            if entry.isVerified {
                let shown = entry.steps.filter { !$0.isRecognitionCode }.prefix(2)
                if !shown.isEmpty {
                    let summary = shown.map { "\($0.root) \($0.key)" }.joined(separator: " · ")
                    return (entry.char, summary)
                }
            }

            let codeChars = Array(entry.wubiFull.uppercased())
            var verifiedParts: [String] = []
            for offset in 0..<min(2, codeChars.count) {
                let expectedKey = String(codeChars[offset])
                if let slot = teachingCatalog.slotEntry(char: entry.char, stepOffset: offset, expectedKey: expectedKey) {
                    verifiedParts.append("\(slot.rootGlyph) \(slot.key)")
                }
            }
            if !verifiedParts.isEmpty {
                return (entry.char, verifiedParts.joined(separator: " · "))
            }
        }
        return nil
    }

    // MARK: - 统一候选提交契约（整句上屏绝不丢字）

    private func commitItem(_ item: CandidateItem, practiced: Bool) -> EngineAction {
        for entry in item.entries {
            recordMastery(for: entry.char, practiced: false)
        }

        // 支持整句逐段选词：若只消耗了部分拼音缓冲，保留剩余拼音继续组词，不推进完整提交计数
        if item.consumedInputLength > 0 && item.consumedInputLength < buffer.count {
            buffer = String(buffer.dropFirst(item.consumedInputLength))
            refreshCandidates()
            return .partialCommitted(text: item.text)
        } else {
            if inputScheme == .pinyin {
                learningHistory.completeCommitCount += 1
                if item.isMultiChar {
                    learningHistory.totalMultiCharCommits += 1
                    if !LearningPolicy.eligibleTwoCharSpans(in: item).isEmpty {
                        learningHistory.eligibleMultiCharCommits += 1
                    }
                }
                persistHistory()
            }
            resetSession()
            return .committed(text: item.text, practiced: practiced)
        }
    }

    // MARK: - 整句练块单键处理

    private func handleChunkPracticeLetter(_ upperKey: String, session: inout ChunkSession) -> EngineAction {
        let idx = session.cursor
        guard session.plan.slots.indices.contains(idx) else { return .ignored }
        let slot = session.plan.slots[idx]
        let now = clock()

        // 首键只写一次，保留首次击键前的最高帮助等级与延迟
        if session.attempts[idx].firstKey == nil {
            session.attempts[idx].firstKey = upperKey
            session.attempts[idx].aidBeforeFirst = max(session.attempts[idx].aidBeforeFirst, session.currentAid)
            session.attempts[idx].latencyMS = max(0, Int(now.timeIntervalSince(session.slotEnteredAt) * 1000))
        }

        if upperKey == slot.key {
            session.attempts[idx].completed = true
            session.lastWrongFeedback = nil

            // 若刚完成焦点格：立刻结算焦点格证据，并按需生成一句迁移回指（不泄露下一格答案）
            if idx == session.plan.focus {
                let analogy = LearningPolicy.makeTransferAnalogy(
                    slot: slot,
                    history: learningHistory,
                    catalog: teachingCatalog
                )
                LearningPolicy.settleFocusAttempt(
                    session: &session,
                    history: &learningHistory,
                    catalog: teachingCatalog,
                    now: now
                )
                if session.cursor + 1 < session.plan.slots.count {
                    session.analogyBanner = analogy
                }
            }

            // 推进到下一槽位或完成整块并提交整句
            if idx + 1 < session.plan.slots.count {
                session.cursor = idx + 1
                session.slotEnteredAt = now
                session.slotRevision &+= 1
                let (_, computedNextAid) = LearningPolicy.initialStageAndAid(
                    for: session.cursor,
                    plan: session.plan,
                    history: learningHistory
                )
                let nextInitAid: AidLevel = transparentGuidanceMode ? .key : computedNextAid
                session.currentAid = nextInitAid
                if session.attempts[session.cursor].firstKey == nil {
                    session.attempts[session.cursor].aidBeforeFirst = max(session.attempts[session.cursor].aidBeforeFirst, nextInitAid)
                }
                if session.cursor == session.plan.focus {
                    session.focusEligibleAtEntry = session.plan.isTransferOpportunity
                        && !learningHistory.globallyExposedChars.contains(session.plan.focusSlot.char)
                    if nextInitAid > .none {
                        learningHistory.markCharExposed(session.plan.focusSlot.char, catalog: teachingCatalog)
                    }
                }
                mode = .chunkPractice(session)
                return .updated
            } else {
                // 整块最后一格正确：先结算焦点格（若尚未）与整块完成，再一次性提交整句原候选
                LearningPolicy.settleFocusAttempt(
                    session: &session,
                    history: &learningHistory,
                    catalog: teachingCatalog,
                    now: now
                )
                LearningPolicy.settleChunkCompletion(
                    session: session,
                    history: &learningHistory,
                    now: now
                )
                persistHistory()
                return commitItem(session.plan.item, practiced: true)
            }
        } else {
            // 错键不前进，区分同区按偏与跨区分错；连错两次直接揭晓准确键位
            session.attempts[idx].wrongCount += 1
            let feedback = LearningPolicy.diagnoseWrongKey(
                pressed: upperKey,
                slot: slot,
                catalog: teachingCatalog
            )
            session.lastWrongFeedback = feedback
            if session.attempts[idx].wrongCount >= 2 {
                session.currentAid = .key
            } else if !feedback.sameZone {
                session.currentAid = max(session.currentAid, .zone)
            }
            if idx == session.plan.focus {
                learningHistory.markCharExposed(slot.char, catalog: teachingCatalog)
            }
            mode = .chunkPractice(session)
            return .updated
        }
    }

    private func exitChunkPracticeToBrowse(_ session: inout ChunkSession, countDismissal: Bool) {
        LearningPolicy.settleFocusAttempt(
            session: &session,
            history: &learningHistory,
            catalog: teachingCatalog,
            now: clock()
        )
        if countDismissal {
            learningHistory.consecutiveDismissals += 1
            if learningHistory.consecutiveDismissals >= 2 {
                learningHistory.silenceUntilCommit = learningHistory.completeCommitCount + 10
                learningHistory.consecutiveDismissals = 0
            }
        }
        persistHistory()
        mode = .pinyin
        isCardExpanded = false
        refreshChunkRecommendation()
    }

    // MARK: - Internal helpers

    private func refreshCandidates() {
        let previousChar = highlightedEntry?.char
        let wasExpanded = isCardExpanded
        compositionGeneration &+= 1
        selectedPracticeSpan = nil
        candidateItems = lookupCandidates(query: buffer)
        candidates = candidateItems.compactMap { $0.entries.first }
        selectedIndex = 0
        syncFocusedCharForCurrentCandidate()
        refreshChunkRecommendation()
        if candidateItems.isEmpty {
            isCardExpanded = false
        } else {
            syncAutoExpandIfNeeded()
            if isCardExpanded && (!wasExpanded || highlightedEntry?.char != previousChar) {
                replayBreakdownAnimation()
            }
        }
    }

    private func refreshChunkRecommendation() {
        guard guidedColdStartEnabled,
              inputScheme == .pinyin,
              let item = selectedCandidateItem,
              item.isMultiChar,
              item.consumedInputLength == buffer.count else {
            recommendedChunkPlan = nil
            return
        }
        recommendedChunkPlan = LearningPolicy.chooseFocus(
            item: item,
            buffer: buffer,
            generation: compositionGeneration,
            history: learningHistory,
            catalog: teachingCatalog,
            now: clock(),
            preferredSpan: selectedPracticeSpan,
            requireScoreThreshold: !transparentGuidanceMode
        )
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
        compositionGeneration &+= 1
        buffer = ""
        candidateItems = []
        candidates = []
        selectedIndex = 0
        focusedCharIndex = 0
        selectedPracticeSpan = nil
        recommendedChunkPlan = nil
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

    private func persistHistory() {
        learningStore.scheduleSave(learningHistory)
    }
}
