import Foundation

/// 字骨核心输入与教学引擎（纯 Swift，无 UI 依赖，可直接复用至 IMKit 与沙盒）。
/// - 单字层：O(1) 哈希索引合并精选拆字库（wubi98_starter.json）与 20,895 字全量 98 五笔词典（wubi98_full.tsv）
/// - 词组/整句层：内置纯 Swift 拼音音节切分器 + 45,000 高频词组库（pinyin_phrases.tsv）+ Viterbi 动态规划整句组词（带真实词块边界）
/// - 透明跟打教学层：一句练一块、诚实规则说明、按需展开键位与字根/词块轻量账本
public final class ZiguEngine: ObservableObject {
    public let lexicon: Lexicon
    public var schemaName: String { lexicon.schemaName }
    public var schemaVersion: String { lexicon.schemaVersion }
    public var allEntries: [CharacterEntry] { lexicon.allEntries }
    public var phraseDictionary: PhraseDictionary { lexicon.phraseDictionary }
    public var teachingCatalog: TeachingCatalog { lexicon.teachingCatalog }

    private let learningStore: LearningStore
    private let bookmarkStore: ExplorerBookmarkStore
    private let clock: () -> Date
    private var compositionGeneration: UInt64 = 0
    private var nextSessionID: UInt64 = 1

    @Published public private(set) var buffer: String = ""
    @Published public private(set) var candidateItems: [CandidateItem] = []
    @Published public private(set) var selectedIndex: Int = 0
    @Published public private(set) var focusedCharIndex: Int = 0
    @Published public private(set) var inputScheme: InputScheme = .pinyin
    @Published public private(set) var mode: InputMode = .pinyin
    @Published public private(set) var mastery: [String: MasteryRecord] = [:]
    @Published public private(set) var learningHistory: LearningHistory
    @Published public private(set) var isCardExpanded: Bool = false
    @Published public var guidedColdStartEnabled: Bool = true
    @Published public var showCompanionHint: Bool = true
    @Published public private(set) var bookmarkedChars: [String] = []
    @Published public private(set) var breakdownMotionStart: Date = .distantPast
    @Published public private(set) var recommendedChunkPlan: ChunkPracticePlan?
    @Published public private(set) var selectedPracticeSpan: ChunkSpan?

    public static let pageSize: Int = 7

    /// 输入串预览：拼音候选带音节分隔符（如 `shu'ru'fa`、`fang'an`），五笔候选或英文直接显示原始字母。
    public var formattedPreedit: String {
        switch inputScheme {
        case .pinyin:
            if let item = selectedCandidateItem {
                if item.source == .wubiExact {
                    return buffer
                }
                if item.source == .pinyinPhrase,
                   item.consumedInputLength > 0,
                   item.consumedInputLength <= buffer.count {
                    let prefix = String(buffer.prefix(item.consumedInputLength))
                    if let joinedPrefix = lexicon.phraseDictionary.joinedPreedit(for: prefix, word: item.text) {
                        if item.consumedInputLength == buffer.count {
                            return joinedPrefix
                        }
                        let suffix = String(buffer.dropFirst(item.consumedInputLength))
                        let formattedSuffix = PinyinSegmenter.formattedPreedit(for: suffix)
                        return formattedSuffix.isEmpty ? joinedPrefix : "\(joinedPrefix)'\(formattedSuffix)"
                    }
                }
            }
            return PinyinSegmenter.formattedPreedit(for: buffer)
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
        case .wubiPractice(_, let target, _, _):
            return target
        case .chunkPractice(let session):
            guard let slot = session.activeSlot,
                  session.plan.item.entries.indices.contains(slot.charOffset) else {
                return nil
            }
            return session.plan.item.entries[slot.charOffset]
        }
    }

    /// 练块模式下的透明展示模型。
    public var currentHintPresentation: HintPresentation? {
        guard case .chunkPractice(let session) = mode else { return nil }
        return LearningPolicy.presentation(
            session: session,
            catalog: teachingCatalog
        )
    }

    public init(
        lexicon: Lexicon,
        learningStore: LearningStore = .inMemory,
        bookmarkStore: ExplorerBookmarkStore = .inMemory,
        clock: @escaping () -> Date = Date.init
    ) {
        self.lexicon = lexicon
        self.learningStore = learningStore
        self.bookmarkStore = bookmarkStore
        self.clock = clock
        self.learningHistory = learningStore.snapshot()
        self.bookmarkedChars = bookmarkStore.load()
    }

    public convenience init(
        dataset: WubiSchemaDataset,
        phraseDictionary: PhraseDictionary = .empty,
        teachingCatalog: TeachingCatalog = .loadBundled(),
        learningStore: LearningStore = .inMemory,
        bookmarkStore: ExplorerBookmarkStore = .inMemory,
        clock: @escaping () -> Date = Date.init
    ) {
        let lexicon = Lexicon(dataset: dataset, phraseDictionary: phraseDictionary, teachingCatalog: teachingCatalog)
        self.init(lexicon: lexicon, learningStore: learningStore, bookmarkStore: bookmarkStore, clock: clock)
    }

    public static func loadBundledDefault(
        learningStore: LearningStore = .inMemory,
        bookmarkStore: ExplorerBookmarkStore = .defaultShared(),
        clock: @escaping () -> Date = Date.init
    ) throws -> ZiguEngine {
        let lexicon = try Lexicon.loadBundledDefault()
        return ZiguEngine(
            lexicon: lexicon,
            learningStore: learningStore,
            bookmarkStore: bookmarkStore,
            clock: clock
        )
    }

    // MARK: - 统一词组 / 整句 / 98 五笔检索

    public func lookupCandidates(query: String, limit: Int = 70) -> [CandidateItem] {
        CandidateSearch.lookupCandidates(query: query, scheme: inputScheme, lexicon: lexicon, limit: limit)
    }

    /// 词码诚实展示契约：仅当该四码能在引擎五笔词库中真实反查出此词时才返回词码公式。
    public func lookupableWubiPhraseFormula(for item: CandidateItem) -> String? {
        guard item.isMultiChar,
              let encoded = WubiPhraseCodec.encode(entries: item.entries),
              lexicon.hasLookupableWubiPhrase(code: encoded.code, word: item.text) else {
            return nil
        }
        return encoded.segments.joined(separator: "·")
    }

    /// 动态多词整句（如「你好世界」）无法整句四码直出时，返回其内部可真实直出的词块编码列表。
    public func chunkWubiFormulas(for item: CandidateItem) -> [(text: String, formula: String)] {
        guard item.isMultiChar, lookupableWubiPhraseFormula(for: item) == nil else { return [] }
        var result: [(text: String, formula: String)] = []
        for span in item.spans where span.isDictionaryWord && span.range.count >= 2 {
            guard span.range.lowerBound >= 0, span.range.upperBound <= item.entries.count else { continue }
            let slice = Array(item.entries[span.range])
            let text = slice.map(\.char).joined()
            if let encoded = WubiPhraseCodec.encode(entries: slice),
               lexicon.hasLookupableWubiPhrase(code: encoded.code, word: text) {
                result.append((text, encoded.segments.joined(separator: "·")))
            }
        }
        return result
    }

    // MARK: - 方案模式切换（Shift 两态切换：中 ↔ 英）

    public func setInputScheme(_ scheme: InputScheme) {
        guard inputScheme != scheme else { return }
        if !buffer.isEmpty {
            cancelComposition()
        }
        inputScheme = scheme
    }

    @discardableResult
    public func cycleInputScheme() -> (newScheme: InputScheme, committedRawBuffer: String?) {
        if case .chunkPractice(var session) = mode {
            mutateLearningHistory {
                LearningPolicy.settleFocusAttempt(
                    session: &session,
                    history: &$0,
                    catalog: teachingCatalog,
                    now: clock()
                )
            }
        }
        let raw = buffer.isEmpty ? nil : buffer
        if !buffer.isEmpty {
            resetSession()
        }
        inputScheme = inputScheme.next
        return (inputScheme, raw)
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

        case .wubiPractice(let item, let target, let typed, _):
            settleBreakdownAnimation()
            let nextIndex = typed.count
            guard nextIndex < target.wubiFull.count else { return .ignored }
            let expectedChar = String(target.wubiFull[target.wubiFull.index(target.wubiFull.startIndex, offsetBy: nextIndex)])

            if lower == expectedChar {
                let updatedTyped = typed + lower
                if updatedTyped == target.wubiFull {
                    return commitItem(item, practiced: true)
                } else {
                    mode = .wubiPractice(item: item, target: target, typed: updatedTyped, lastMismatch: nil)
                    return .updated
                }
            } else {
                mode = .wubiPractice(item: item, target: target, typed: typed, lastMismatch: lower.uppercased())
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

        case .wubiPractice(let item, let target, let typed, _):
            if typed.isEmpty {
                mode = .pinyin
            } else {
                mode = .wubiPractice(item: item, target: target, typed: String(typed.dropLast()), lastMismatch: nil)
            }
            return .updated

        case .chunkPractice(var session):
            if session.cursor == 0 {
                exitChunkPracticeToBrowse(&session)
                return .updated
            }
            session.cursor -= 1
            session.attempts[session.cursor].completed = false
            session.lastWrongFeedback = nil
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
        if isCardExpanded, highlightedEntry?.char != previousChar {
            replayBreakdownAnimation()
        }
        return .updated
    }

    /// 在多字词组/整句候选内切换要拆解的单字，同时把推荐词块对齐到包含该字的合格词块（如点「你好世界」中的「界」→ 练块切到「世界」）。
    @discardableResult
    public func selectFocusedChar(at index: Int) -> EngineAction {
        guard case .pinyin = mode,
              let item = selectedCandidateItem,
              item.entries.indices.contains(index) else {
            return .ignored
        }
        if item.isMultiChar {
            if let containingSpan = LearningPolicy.eligiblePracticeSpans(in: item).first(where: { $0.range.contains(index) }) {
                if selectedPracticeSpan != containingSpan {
                    selectedPracticeSpan = containingSpan
                    recommendedChunkPlan = LearningPolicy.chooseFocus(
                        item: item,
                        buffer: buffer,
                        generation: compositionGeneration,
                        history: learningHistory,
                        catalog: teachingCatalog,
                        preferredSpan: containingSpan
                    )
                }
            } else {
                selectedPracticeSpan = nil
                recommendedChunkPlan = nil
            }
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
            preferredSpan: span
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
                exitChunkPracticeToBrowse(&session)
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
            exitChunkPracticeToBrowse(&session)
            return .updated
        }
    }

    /// 练块模式下按 ↓ 或点「看键位」：切换迷你键盘显示。
    @discardableResult
    public func requestHintStep() -> EngineAction {
        guard case .chunkPractice(var session) = mode else { return .ignored }
        session.isKeyboardVisible.toggle()
        mode = .chunkPractice(session)
        return .updated
    }

    /// 切换跟打模式：
    /// - 完整多字拼音候选：若存在合格词块，进入 `.chunkPractice(ChunkSession)`（冻结整句与焦点块）；
    /// - 单字候选：进入单字 `.wubiPractice`；
    /// - 已在练习态：退出回到原候选浏览。
    @discardableResult
    public func togglePracticeMode() -> EngineAction {
        switch mode {
        case .pinyin:
            guard let item = selectedCandidateItem else { return .ignored }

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
                    preferredSpan: selectedPracticeSpan
                )
                guard let plan else {
                    isCardExpanded = true
                    if let entry = highlightedEntry {
                        recordExplicitLookupExposure(for: entry.char)
                    }
                    replayBreakdownAnimation()
                    return .updated
                }

                let session = ChunkSession(
                    sessionID: nextSessionID,
                    plan: plan,
                    isKeyboardVisible: false
                )
                nextSessionID &+= 1
                let chunkKey = LearningPolicy.chunkStorageKey(text: plan.chunkText, slots: plan.slots)
                mutateLearningHistory {
                    $0.practiceEntriesCount += 1
                    var cMastery = $0.chunks[chunkKey] ?? ChunkMastery()
                    cMastery.started += 1
                    $0.chunks[chunkKey] = cMastery
                }
                isCardExpanded = true
                mode = .chunkPractice(session)
                return .updated
            }

            guard !item.isMultiChar, let entry = highlightedEntry else {
                isCardExpanded = true
                return .updated
            }
            guard !teachingCatalog.divergentChars.contains(entry.char) else {
                isCardExpanded = true
                return .updated
            }
            let wasExpanded = isCardExpanded
            isCardExpanded = true
            mode = .wubiPractice(item: item, target: entry, typed: "", lastMismatch: nil)
            if !wasExpanded {
                replayBreakdownAnimation()
            }
            return .updated

        case .wubiPractice:
            mode = .pinyin
            return .updated

        case .chunkPractice(var session):
            exitChunkPracticeToBrowse(&session)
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

        case .wubiPractice(let item, _, _, _):
            return commitItem(item, practiced: false)

        case .chunkPractice(var session):
            mutateLearningHistory {
                LearningPolicy.settleFocusAttempt(
                    session: &session,
                    history: &$0,
                    catalog: teachingCatalog,
                    now: clock()
                )
            }
            return commitItem(session.plan.item, practiced: false)
        }
    }

    /// 供宿主 IMKit `commitComposition` 强制一次性提交全部未上屏内容（绝不留下残留 marked text）。
    public func forceCommitAll() -> String? {
        guard !buffer.isEmpty else { return nil }
        var committed = ""
        switch commitSelected() {
        case .committed(let text, _):
            committed = text
        case .partialCommitted(let text):
            committed = text + buffer
            resetSession()
        case .updated, .ignored:
            committed = buffer
            resetSession()
        }
        return committed.isEmpty ? nil : committed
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
            exitChunkPracticeToBrowse(&session)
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

    /// 供 IME 失焦/切应用/强制取消时一次性清空会话。
    public func cancelComposition() {
        if case .chunkPractice(var session) = mode {
            mutateLearningHistory {
                LearningPolicy.settleFocusAttempt(
                    session: &session,
                    history: &$0,
                    catalog: teachingCatalog,
                    now: clock()
                )
            }
        }
        resetSession()
    }

    /// 同步进程内共享仓储的最新学习进度（用于多宿主窗口切换时刷新本会话视图）。
    public func refreshLearningHistory() {
        learningHistory = learningStore.snapshot()
    }

    /// 显式查字时记录曝光。
    public func recordExplicitLookupExposure(for char: String) {
        mutateLearningHistory {
            $0.markCharExposed(char, catalog: teachingCatalog)
        }
    }

    public func saveLearningHistoryImmediately() {
        learningStore.saveImmediately()
        learningHistory = learningStore.snapshot()
    }

    public func masteryRecord(for char: String) -> MasteryRecord {
        mastery[char] ?? MasteryRecord()
    }

    // MARK: - 场景 A 真实事实提取 & 探索器跨进程收藏

    public func entry(for char: String) -> CharacterEntry? {
        lexicon.entry(for: char)
    }

    public func isBookmarked(_ char: String) -> Bool {
        bookmarkedChars.contains(char)
    }

    public func toggleBookmark(for char: String) {
        let targetState = !isBookmarked(char)
        bookmarkedChars = bookmarkStore.setBookmarked(char, bookmarked: targetState)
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
        let recordSinglePractice = practiced && !item.isMultiChar
        for entry in item.entries {
            recordMastery(for: entry.char, practiced: recordSinglePractice)
        }

        if item.consumedInputLength > 0 && item.consumedInputLength < buffer.count {
            mode = .pinyin
            buffer = String(buffer.dropFirst(item.consumedInputLength))
            refreshCandidates()
            return .partialCommitted(text: item.text)
        } else {
            if inputScheme == .pinyin {
                mutateLearningHistory {
                    $0.completeCommitCount += 1
                }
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

        if session.attempts[idx].firstKey == nil {
            session.attempts[idx].firstKey = upperKey
        }

        if upperKey == slot.key {
            session.attempts[idx].completed = true
            session.lastWrongFeedback = nil

            let liveHistory = learningStore.snapshot()
            if let analogy = LearningPolicy.makeTransferAnalogy(
                slot: slot,
                history: liveHistory,
                catalog: teachingCatalog
            ), session.cursor + 1 < session.plan.slots.count {
                session.analogyBanner = analogy
            }

            if idx == session.plan.focus {
                mutateLearningHistory(persist: false) {
                    LearningPolicy.settleFocusAttempt(
                        session: &session,
                        history: &$0,
                        catalog: teachingCatalog,
                        now: now
                    )
                }
            }

            if idx + 1 < session.plan.slots.count {
                session.cursor = idx + 1
                mode = .chunkPractice(session)
                return .updated
            } else {
                mutateLearningHistory {
                    LearningPolicy.settleFocusAttempt(
                        session: &session,
                        history: &$0,
                        catalog: teachingCatalog,
                        now: now
                    )
                    LearningPolicy.settleChunkCompletion(
                        session: session,
                        history: &$0,
                        now: now
                    )
                }
                return commitItem(session.plan.item, practiced: true)
            }
        } else {
            session.attempts[idx].wrongCount += 1
            session.lastWrongFeedback = LearningPolicy.diagnoseWrongKey(
                pressed: upperKey,
                slot: slot,
                catalog: teachingCatalog
            )
            mode = .chunkPractice(session)
            return .updated
        }
    }

    private func exitChunkPracticeToBrowse(_ session: inout ChunkSession) {
        mutateLearningHistory {
            LearningPolicy.settleFocusAttempt(
                session: &session,
                history: &$0,
                catalog: teachingCatalog,
                now: clock()
            )
        }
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
        selectedIndex = 0
        syncFocusedCharForCurrentCandidate()
        refreshChunkRecommendation()
        if candidateItems.isEmpty {
            isCardExpanded = false
        } else if isCardExpanded && (!wasExpanded || highlightedEntry?.char != previousChar) {
            replayBreakdownAnimation()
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
            preferredSpan: selectedPracticeSpan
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

    private func resetSession() {
        compositionGeneration &+= 1
        buffer = ""
        candidateItems = []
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

    private func mutateLearningHistory(persist: Bool = true, _ body: (inout LearningHistory) -> Void) {
        learningHistory = learningStore.mutate(persist: persist, body)
    }
}
