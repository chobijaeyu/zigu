import Foundation

/// 字骨核心输入与教学引擎（纯 Swift，无 UI 依赖，可直接复用至 IMKit）。
public final class ZiguEngine: ObservableObject {
    public let schemaName: String
    public let schemaVersion: String
    public let allEntries: [CharacterEntry]

    @Published public private(set) var buffer: String = ""
    @Published public private(set) var candidates: [CharacterEntry] = []
    @Published public private(set) var selectedIndex: Int = 0
    @Published public private(set) var mode: InputMode = .pinyin
    @Published public private(set) var mastery: [String: MasteryRecord] = [:]
    @Published public private(set) var isCardExpanded: Bool = false
    @Published public var autoExpandTricky: Bool = true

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
        let dataset = try JSONDecoder().decode(WubiSchemaDataset.self, from: data)
        return ZiguEngine(dataset: dataset)
    }

    // MARK: - 拼音检索与五笔直查

    public func lookup(query: String) -> [CharacterEntry] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return [] }

        var exactPinyin: [CharacterEntry] = []
        var prefixPinyin: [CharacterEntry] = []
        var wubiMatch: [CharacterEntry] = []

        for entry in allEntries {
            if entry.pinyin.contains(normalized) {
                exactPinyin.append(entry)
            } else if entry.pinyin.contains(where: { $0.hasPrefix(normalized) }) {
                prefixPinyin.append(entry)
            } else if entry.wubiFull.hasPrefix(normalized) || (entry.wubiShort?.hasPrefix(normalized) ?? false) {
                wubiMatch.append(entry)
            }
        }

        return exactPinyin + prefixPinyin + wubiMatch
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
        let count = candidates.count
        selectedIndex = (selectedIndex + delta % count + count) % count
        syncAutoExpandIfNeeded()
        return .updated
    }

    @discardableResult
    public func setCardExpanded(_ expanded: Bool) -> EngineAction {
        guard !candidates.isEmpty else { return .ignored }
        if !expanded, case .wubiPractice = mode {
            mode = .pinyin
        }
        isCardExpanded = expanded
        return .updated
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
            isCardExpanded = true
            mode = .wubiPractice(target: entry, typed: "", lastMismatch: nil)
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
            // 练习模式下按空格/回车可直接跳过上屏，绝不卡死正常输入。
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
        candidates = lookup(query: buffer)
        selectedIndex = 0
        if candidates.isEmpty {
            isCardExpanded = false
        } else {
            syncAutoExpandIfNeeded()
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
