import Foundation

/// 字骨核心输入与教学引擎（纯 Swift，无 UI 依赖，可直接复用至 IMKit）。
/// 支持 O(1) 哈希索引检索，合并精选拆字库（wubi98_starter.json）与全量 98 五笔 TSV 词典（wubi98_full.tsv）。
public final class ZiguEngine: ObservableObject {
    public let schemaName: String
    public let schemaVersion: String
    public let allEntries: [CharacterEntry]

    private let pinyinExactIndex: [String: [CharacterEntry]]
    private let wubiExactIndex: [String: [CharacterEntry]]

    @Published public private(set) var buffer: String = ""
    @Published public private(set) var candidates: [CharacterEntry] = []
    @Published public private(set) var selectedIndex: Int = 0
    @Published public private(set) var mode: InputMode = .pinyin
    @Published public private(set) var mastery: [String: MasteryRecord] = [:]
    @Published public private(set) var isCardExpanded: Bool = false
    @Published public var autoExpandTricky: Bool = true
    @Published public private(set) var breakdownMotionStart: Date = .distantPast

    public var highlightedEntry: CharacterEntry? {
        switch mode {
        case .pinyin:
            guard candidates.indices.contains(selectedIndex) else { return nil }
            return candidates[selectedIndex]
        case .wubiPractice(let target, _, _):
            return target
        }
    }

    public init(dataset: WubiSchemaDataset) {
        self.schemaName = dataset.schemaName
        self.schemaVersion = dataset.version
        self.allEntries = dataset.entries

        var pyIndex: [String: [CharacterEntry]] = [:]
        var wbIndex: [String: [CharacterEntry]] = [:]
        for entry in dataset.entries {
            for py in entry.pinyin {
                pyIndex[py, default: []].append(entry)
            }
            wbIndex[entry.wubiFull, default: []].append(entry)
            if let short = entry.wubiShort, short != entry.wubiFull {
                wbIndex[short, default: []].append(entry)
            }
        }
        self.pinyinExactIndex = pyIndex
        self.wubiExactIndex = wbIndex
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
        let combined = WubiSchemaDataset(
            schemaName: curated.schemaName,
            version: fullEntries.isEmpty ? curated.version : "0.4-full-tsv(\(merged.count))",
            entries: merged
        )
        return ZiguEngine(dataset: combined)
    }

    // MARK: - 拼音检索与五笔直查（O(1) 精确命中 + 前缀补充）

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

        // 1. O(1) 精确拼音命中
        if let exact = pinyinExactIndex[normalized] {
            appendUnique(exact)
        }
        // 2. O(1) 精确五笔全码/简码命中
        if let wb = wubiExactIndex[normalized] {
            appendUnique(wb)
        }
        // 3. 若候选仍不足，补充前缀匹配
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

    // MARK: - 键盘事件驱动状态机

    @discardableResult
    public func handleLetter(_ ch: Character) -> EngineAction {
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
        guard case .pinyin = mode, !candidates.isEmpty else { return .ignored }
        let previousChar = highlightedEntry?.char
        let count = candidates.count
        selectedIndex = (selectedIndex + delta % count + count) % count
        syncAutoExpandIfNeeded()
        if isCardExpanded, highlightedEntry?.char != previousChar {
            replayBreakdownAnimation()
        }
        return .updated
    }

    @discardableResult
    public func setCardExpanded(_ expanded: Bool) -> EngineAction {
        guard !candidates.isEmpty else { return .ignored }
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
            guard let entry = highlightedEntry else {
                guard !buffer.isEmpty else { return .ignored }
                let raw = buffer
                resetSession()
                return .committed(text: raw, practiced: false)
            }
            recordMastery(for: entry.char, practiced: false)
            resetSession()
            return .committed(text: entry.char, practiced: false)

        case .wubiPractice(let target, _, _):
            recordMastery(for: target.char, practiced: false)
            resetSession()
            return .committed(text: target.char, practiced: false)
        }
    }

    @discardableResult
    public func commitCandidate(at index: Int) -> EngineAction {
        guard case .pinyin = mode, candidates.indices.contains(index) else { return .ignored }
        selectedIndex = index
        return commitSelected()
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
        candidates = lookup(query: buffer)
        selectedIndex = 0
        if candidates.isEmpty {
            isCardExpanded = false
        } else {
            syncAutoExpandIfNeeded()
            if isCardExpanded && (!wasExpanded || highlightedEntry?.char != previousChar) {
                replayBreakdownAnimation()
            }
        }
    }

    private func syncAutoExpandIfNeeded() {
        guard autoExpandTricky, let entry = highlightedEntry else { return }
        if entry.isTricky {
            isCardExpanded = true
        }
    }

    private func resetSession() {
        buffer = ""
        candidates = []
        selectedIndex = 0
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
