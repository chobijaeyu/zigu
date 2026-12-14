import Foundation

/// 整句候选中的语义词块边界（相对候选汉字 `Character` 索引，左闭右开）。
public struct ChunkSpan: Codable, Equatable, Hashable, Sendable {
    public let range: Range<Int>
    public let isDictionaryWord: Bool

    public init(range: Range<Int>, isDictionaryWord: Bool) {
        self.range = range
        self.isDictionaryWord = isDictionaryWord
    }
}

/// 词组取码槽位的角色分类：只有经审核的 `.radical` 槽位才能参与字根记账。
public enum StepRole: String, Codable, Equatable, Hashable, Sendable {
    case radical
    case recognition
    case keyName
    case repeatKey
    case unknown
}

/// 词组编码器的单步取码计划（`WubiPhraseCodec.encode` 与整句练块共用唯一真相）。
public struct PhrasePlanSlot: Equatable, Hashable, Sendable {
    public let charOffset: Int
    public let stepOffset: Int
    public let key: String
    public let role: StepRole

    public init(charOffset: Int, stepOffset: Int, key: String, role: StepRole) {
        self.charOffset = charOffset
        self.stepOffset = stepOffset
        self.key = key.uppercased()
        self.role = role
    }
}

/// 槽位数据可信度：严格区分「编码冲突」「仅编码可信」「已审核真实部件」，绝不把未知键帽代表字伪装成真实拆字。
public enum SlotEvidence: Equatable, Hashable, Sendable {
    case conflict
    case codeOnly
    case verified(rootGlyph: String, positionPhrase: String?)

    public var verifiedRootGlyph: String? {
        if case .verified(let glyph, _) = self { return glyph }
        return nil
    }
}

/// 练块会话中的一个待击键槽位（如「今天」的 4 个槽位：`今@0 W`, `今@1 Y`, `天@0 G`, `天@1 D`）。
public struct PracticeSlot: Equatable, Hashable, Sendable {
    public let charOffset: Int
    public let stepOffset: Int
    public let char: String
    public let key: String
    public let role: StepRole
    public let evidence: SlotEvidence
    public let rootID: String?
    public let rootGlyph: String?
    public let carrierID: Int?
    public let positionPhrase: String?
    public let isSchedulable: Bool

    public var zone: WubiZone? {
        WubiZone.zoneIfValid(for: key)
    }

    public init(
        charOffset: Int,
        stepOffset: Int,
        char: String,
        key: String,
        role: StepRole,
        evidence: SlotEvidence? = nil,
        rootID: String? = nil,
        rootGlyph: String? = nil,
        carrierID: Int? = nil,
        positionPhrase: String? = nil,
        isSchedulable: Bool = false
    ) {
        self.charOffset = charOffset
        self.stepOffset = stepOffset
        self.char = char
        self.key = key.uppercased()
        self.role = role
        if let evidence {
            self.evidence = evidence
        } else if let rootGlyph {
            self.evidence = .verified(rootGlyph: rootGlyph, positionPhrase: positionPhrase)
        } else {
            self.evidence = .codeOnly
        }
        self.rootID = rootID
        self.rootGlyph = self.evidence.verifiedRootGlyph
        self.carrierID = carrierID
        self.positionPhrase = positionPhrase
        self.isSchedulable = isSchedulable
    }
}

/// 冻结的练块计划：进入跟打瞬间锁定原候选、原拼音、词块范围、4 格取码与焦点格。
public struct ChunkPracticePlan: Equatable, Hashable, Sendable {
    public let item: CandidateItem
    public let buffer: String
    public let generation: UInt64
    public let span: ChunkSpan
    public let slots: [PracticeSlot]
    public let focus: Int
    public let chunkText: String
    public let chunkCode: String

    public var focusSlot: PracticeSlot {
        slots[focus]
    }

    public init(
        item: CandidateItem,
        buffer: String,
        generation: UInt64,
        span: ChunkSpan,
        slots: [PracticeSlot],
        focus: Int
    ) {
        self.item = item
        self.buffer = buffer
        self.generation = generation
        self.span = span
        self.slots = slots
        self.focus = focus
        let chars = Array(item.text)
        let clampedLower = max(0, min(span.range.lowerBound, chars.count))
        let clampedUpper = max(clampedLower, min(span.range.upperBound, chars.count))
        self.chunkText = String(chars[clampedLower..<clampedUpper])
        self.chunkCode = slots.map(\.key).joined().lowercased()
    }
}

/// 单个槽位的跟打状态。
public struct SlotAttempt: Equatable, Hashable, Sendable {
    public var firstKey: String?
    public var wrongCount: Int
    public var completed: Bool

    public init(
        firstKey: String? = nil,
        wrongCount: Int = 0,
        completed: Bool = false
    ) {
        self.firstKey = firstKey
        self.wrongCount = wrongCount
        self.completed = completed
    }
}

/// 字根或词块的熟练度阶段。
public enum LearningStage: String, Codable, Equatable, Hashable, Sendable {
    case intro       // 初识
    case familiar    // 熟悉
    case recall      // 回忆
    case mastered    // 掌握

    public var displayName: String {
        switch self {
        case .intro:    return "初识"
        case .familiar: return "熟悉"
        case .recall:   return "回忆"
        case .mastered: return "掌握"
        }
    }
}

/// 迷你键盘的单一受控视觉出口：默认隐藏，仅在用户主动按 ↓ 看键位时高亮当前目标键。
public enum KeyboardCue: Equatable, Hashable, Sendable {
    case hidden
    case key(String, zone: WubiZone, showZoneAnchors: Bool)
}

/// 错键反馈：明确区分「同区按偏」与「跨区分错」。
public struct WrongKeyFeedback: Equatable, Hashable, Sendable {
    public let pressedKey: String
    public let sameZone: Bool
    public let message: String

    public init(pressedKey: String, sameZone: Bool, message: String) {
        self.pressedKey = pressedKey
        self.sameZone = sameZone
        self.message = message
    }
}

/// 透明跟打展示模型：直接展示当前词块四码、诚实规则说明、错键诊断与按需展开的键位提示。
public struct HintPresentation: Equatable, Hashable, Sendable {
    public let activeSlotIndex: Int
    public let slotDisplays: [String]
    public let headline: String
    public let subline: String?
    public let analogyNote: String?
    public let wrongFeedback: WrongKeyFeedback?
    public let keyboardCue: KeyboardCue
    public let revealedKey: String?
    public let revealedZone: WubiZone?

    public init(
        activeSlotIndex: Int,
        slotDisplays: [String],
        headline: String,
        subline: String?,
        analogyNote: String?,
        wrongFeedback: WrongKeyFeedback?,
        keyboardCue: KeyboardCue,
        revealedKey: String?,
        revealedZone: WubiZone?
    ) {
        self.activeSlotIndex = activeSlotIndex
        self.slotDisplays = slotDisplays
        self.headline = headline
        self.subline = subline
        self.analogyNote = analogyNote
        self.wrongFeedback = wrongFeedback
        self.keyboardCue = keyboardCue
        self.revealedKey = revealedKey
        self.revealedZone = revealedZone
    }
}

/// 整句练块运行态快照：冻结原候选、当前槽位游标与各格状态。
public struct ChunkSession: Equatable, Hashable, Sendable {
    public let sessionID: UInt64
    public let plan: ChunkPracticePlan
    public var isKeyboardVisible: Bool
    public var cursor: Int
    public var attempts: [SlotAttempt]
    public var focusSettled: Bool
    public var analogyBanner: String?
    public var lastWrongFeedback: WrongKeyFeedback?

    public var activeSlot: PracticeSlot? {
        guard plan.slots.indices.contains(cursor) else { return nil }
        return plan.slots[cursor]
    }

    public init(
        sessionID: UInt64,
        plan: ChunkPracticePlan,
        isKeyboardVisible: Bool = false
    ) {
        self.sessionID = sessionID
        self.plan = plan
        self.isKeyboardVisible = isKeyboardVisible
        self.cursor = 0
        self.attempts = Array(repeating: SlotAttempt(), count: plan.slots.count)
        self.focusSettled = false
        self.analogyBanner = nil
        self.lastWrongFeedback = nil
    }
}

// MARK: - 审核教学表（Resources/teaching98.json）

public struct TeachingRootInfo: Codable, Equatable, Hashable, Sendable {
    public let rootID: String
    public let glyph: String
    public let key: String
    public let zone: String
    public let group: String
    public let anchorHint: String
    public let zoneCue: String

    public var wubiZone: WubiZone {
        WubiZone(rawValue: zone) ?? WubiZone.zone(for: key)
    }

    public init(
        rootID: String,
        glyph: String,
        key: String,
        zone: String,
        group: String,
        anchorHint: String,
        zoneCue: String
    ) {
        self.rootID = rootID
        self.glyph = glyph
        self.key = key.uppercased()
        self.zone = zone
        self.group = group
        self.anchorHint = anchorHint
        self.zoneCue = zoneCue
    }
}

public struct TeachingSlotEntry: Codable, Equatable, Hashable, Sendable {
    public let carrierID: Int
    public let char: String
    public let stepOffset: Int
    public let key: String
    public let rootID: String
    public let rootGlyph: String
    public let positionPhrase: String
    public let schedulable: Bool

    public init(
        carrierID: Int,
        char: String,
        stepOffset: Int,
        key: String,
        rootID: String,
        rootGlyph: String,
        positionPhrase: String,
        schedulable: Bool
    ) {
        self.carrierID = carrierID
        self.char = char
        self.stepOffset = stepOffset
        self.key = key.uppercased()
        self.rootID = rootID
        self.rootGlyph = rootGlyph
        self.positionPhrase = positionPhrase
        self.schedulable = schedulable
    }
}

private struct TeachingCatalogPayload: Codable {
    let version: String
    let baseline: String
    let divergentFullCodeChars: [String]
    let roots: [TeachingRootInfo]
    let slots: [TeachingSlotEntry]
}

/// 经审核的 98 五笔核心教学词表（首版 10 根、107 载字、111 可调度槽位）。
public final class TeachingCatalog: Sendable {
    public let version: String
    public let baseline: String
    public let divergentChars: Set<String>
    public let roots: [TeachingRootInfo]
    public let slots: [TeachingSlotEntry]

    private let rootsByID: [String: TeachingRootInfo]
    private let slotsByCharAndOffset: [String: TeachingSlotEntry]
    private let carriersByID: [Int: String]
    private let carrierIDByChar: [String: Int]

    public static let empty = TeachingCatalog(
        version: "empty",
        baseline: "none",
        divergentChars: [],
        roots: [],
        slots: []
    )

    public init(
        version: String,
        baseline: String,
        divergentChars: Set<String>,
        roots: [TeachingRootInfo],
        slots: [TeachingSlotEntry]
    ) {
        self.version = version
        self.baseline = baseline
        self.divergentChars = divergentChars
        self.roots = roots
        self.slots = slots
        self.rootsByID = Dictionary(uniqueKeysWithValues: roots.map { ($0.rootID, $0) })
        var slotMap: [String: TeachingSlotEntry] = [:]
        var idToChar: [Int: String] = [:]
        var charToID: [String: Int] = [:]
        for slot in slots {
            slotMap["\(slot.char)#\(slot.stepOffset)"] = slot
            idToChar[slot.carrierID] = slot.char
            charToID[slot.char] = slot.carrierID
        }
        self.slotsByCharAndOffset = slotMap
        self.carriersByID = idToChar
        self.carrierIDByChar = charToID
    }

    public static func loadBundled() -> TeachingCatalog {
        guard let url = Bundle.module.url(forResource: "teaching98", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(TeachingCatalogPayload.self, from: data) else {
            return .empty
        }
        return TeachingCatalog(
            version: payload.version,
            baseline: payload.baseline,
            divergentChars: Set(payload.divergentFullCodeChars),
            roots: payload.roots,
            slots: payload.slots
        )
    }

    public func rootInfo(for rootID: String) -> TeachingRootInfo? {
        rootsByID[rootID]
    }

    public func slotEntry(char: String, stepOffset: Int, expectedKey: String) -> TeachingSlotEntry? {
        guard let entry = slotsByCharAndOffset["\(char)#\(stepOffset)"] else { return nil }
        guard entry.key.uppercased() == expectedKey.uppercased() else { return nil }
        return entry
    }

    public func carrierChar(for carrierID: Int) -> String? {
        carriersByID[carrierID]
    }

    public func carrierID(for char: String) -> Int? {
        carrierIDByChar[char]
    }

    public func schedulableSlots(for rootID: String) -> [TeachingSlotEntry] {
        slots.filter { $0.schedulable && $0.rootID == rootID }
    }
}
