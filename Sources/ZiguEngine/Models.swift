import Foundation

/// 五笔五区（横、竖、撇、捺、折），用于拆字卡色标、区位提示与 25 键迷你键盘高亮。
public enum WubiZone: String, Codable, CaseIterable, Sendable {
    case heng  // 1区 横: G F D S A
    case shu   // 2区 竖: H J K L M
    case pie   // 3区 撇: T R E W Q
    case na    // 4区 捺: Y U I O P
    case zhe   // 5区 折: N B V C X

    public var displayName: String {
        switch self {
        case .heng: return "横区"
        case .shu:  return "竖区"
        case .pie:  return "撇区"
        case .na:   return "捺区"
        case .zhe:  return "折区"
        }
    }

    public var shortName: String {
        switch self {
        case .heng: return "横"
        case .shu:  return "竖"
        case .pie:  return "撇"
        case .na:   return "捺"
        case .zhe:  return "折"
        }
    }

    public var zoneNumber: Int {
        switch self {
        case .heng: return 1
        case .shu:  return 2
        case .pie:  return 3
        case .na:   return 4
        case .zhe:  return 5
        }
    }

    public var strokeSymbol: String {
        switch self {
        case .heng: return "一"
        case .shu:  return "丨"
        case .pie:  return "丿"
        case .na:   return "丶"
        case .zhe:  return "乙"
        }
    }

    public var keys: [String] {
        switch self {
        case .heng: return ["G", "F", "D", "S", "A"]
        case .shu:  return ["H", "J", "K", "L", "M"]
        case .pie:  return ["T", "R", "E", "W", "Q"]
        case .na:   return ["Y", "U", "I", "O", "P"]
        case .zhe:  return ["N", "B", "V", "C", "X"]
        }
    }

    public var intuitionHint: String {
        switch self {
        case .heng: return "一(G) · 二土(F) · 三大(D) · 木(S) · 工艹(A)"
        case .shu:  return "目丨(H) · 日刂(J) · 口川(K) · 田车(L) · 山贝骨(M)"
        case .pie:  return "禾竹(T) · 白扌(R) · 月毛(E) · 人八(W) · 金夕儿(Q)"
        case .na:   return "一点丶(Y) · 两点冫(U) · 三点氵(I) · 四点灬(O) · 宝盖辶(P)"
        case .zhe:  return "乙心(N) · 子耳(B) · 女刀(V) · 又马(C) · 纟弓匕(X)"
        }
    }

    public static func zone(for key: String) -> WubiZone {
        let upper = key.uppercased()
        for zone in Self.allCases where zone.keys.contains(upper) {
            return zone
        }
        return .heng
    }

    /// 返回该键在所属笔画区中的位号（1...5，从键盘中线向外递增）。
    public static func position(for key: String) -> Int {
        let upper = key.uppercased()
        let zone = Self.zone(for: upper)
        if let idx = zone.keys.firstIndex(of: upper) {
            return idx + 1
        }
        return 1
    }
}

/// 单个编码步骤：对应一个键位与它的码元/识别码说明。
public struct WubiKeyStep: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { "\(key)-\(root)-\(isRecognitionCode)" }
    public let key: String
    public let root: String
    public let isRecognitionCode: Bool
    public let note: String?

    public var zone: WubiZone {
        WubiZone.zone(for: key)
    }

    public var positionInZone: Int {
        WubiZone.position(for: key)
    }

    /// 例如「竖2」「捺3」「横1」，让零基础一眼看懂该键在区内的位号规律。
    public var zonePositionLabel: String {
        "\(zone.shortName)\(positionInZone)"
    }

    public init(key: String, root: String, isRecognitionCode: Bool = false, note: String? = nil) {
        self.key = key.uppercased()
        self.root = root
        self.isRecognitionCode = isRecognitionCode
        self.note = note
    }
}

/// 超过 4 码时被跳过的中间部件，用于在拆字卡中灰显并解释“取前三末一”。
public struct SkippedComponent: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { glyph }
    public let glyph: String
    public let reason: String

    public init(glyph: String, reason: String) {
        self.glyph = glyph
        self.reason = reason
    }
}

/// 单字条目：拼音、98 版五笔全码/简码、逐码拆解与“为什么这么拆”的一句话思路。
public struct CharacterEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: String { char }
    public let char: String
    public let pinyin: [String]
    public let wubiFull: String
    public let wubiShort: String?
    public let steps: [WubiKeyStep]
    public let skipped: [SkippedComponent]
    public let ruleSummary: String
    public let tag: String?

    public var isTricky: Bool {
        tag == "高频易忘" || tag == "提笔忘字"
    }

    public init(
        char: String,
        pinyin: [String],
        wubiFull: String,
        wubiShort: String? = nil,
        steps: [WubiKeyStep],
        skipped: [SkippedComponent] = [],
        ruleSummary: String,
        tag: String? = nil
    ) {
        self.char = char
        self.pinyin = pinyin
        self.wubiFull = wubiFull.lowercased()
        self.wubiShort = wubiShort?.lowercased()
        self.steps = steps
        self.skipped = skipped
        self.ruleSummary = ruleSummary
        self.tag = tag
    }
}

/// 词典元数据与条目集合，方便未来无缝切换 98 / 86 / 新世纪版本。
public struct WubiSchemaDataset: Codable, Sendable {
    public let schemaName: String
    public let version: String
    public let entries: [CharacterEntry]

    public init(schemaName: String, version: String, entries: [CharacterEntry]) {
        self.schemaName = schemaName
        self.version = version
        self.entries = entries
    }
}

/// 单字的本地学习进度（见过几次、原地跟打过几次）。
public struct MasteryRecord: Codable, Equatable, Sendable {
    public var seenCount: Int
    public var practicedCount: Int

    public init(seenCount: Int = 0, practicedCount: Int = 0) {
        self.seenCount = seenCount
        self.practicedCount = practicedCount
    }

    public var isFamiliar: Bool {
        practicedCount >= 2
    }
}

/// 输入法顶层方案模式：通过单按 Shift 依次轮换（拼音 -> 98五笔 -> 英文 -> 拼音）。
public enum InputScheme: String, Codable, CaseIterable, Sendable {
    case pinyin
    case wubi
    case english

    public var shortLabel: String {
        switch self {
        case .pinyin:  return "拼"
        case .wubi:    return "五"
        case .english: return "英"
        }
    }

    public var displayName: String {
        switch self {
        case .pinyin:  return "拼音"
        case .wubi:    return "98五笔"
        case .english: return "English"
        }
    }

    public var next: InputScheme {
        switch self {
        case .pinyin:  return .wubi
        case .wubi:    return .english
        case .english: return .pinyin
        }
    }
}

/// 当前输入会话模式：日常候选浏览 vs 原地五笔跟打模式。
public enum InputMode: Equatable, Sendable {
    case pinyin
    case wubiPractice(target: CharacterEntry, typed: String, lastMismatch: String?)
}

/// 候选词来源：原生支持「拼音整句 / 拼音词组 / 拼音单字 / 98五笔直出」混合输入。
public enum CandidateSource: String, Codable, Equatable, Hashable, Sendable {
    case pinyinSentence
    case pinyinPhrase
    case pinyinSingle
    case wubiExact

    public var badgeText: String? {
        switch self {
        case .wubiExact: return "五"
        default: return nil
        }
    }
}

/// 98 五笔四码词组编码器：
/// - 两字词：第 1 字前 2 码 + 第 2 字前 2 码（如 自己 -> TH + NN = thnn）
/// - 三字词：第 1 字第 1 码 + 第 2 字第 1 码 + 第 3 字前 2 码（如 输入法 -> L + T + IF = ltif）
/// - 四字及以上词：第 1、2、3 字第 1 码 + 末字第 1 码（如 人工智能 -> W + A + T + C = watc）
public enum WubiPhraseCodec {
    public static func encode(entries: [CharacterEntry]) -> (code: String, segments: [String])? {
        guard entries.count >= 2 else { return nil }

        func take(_ code: String, count: Int) -> String? {
            guard !code.isEmpty else { return nil }
            if code.count >= count {
                return String(code.prefix(count)).lowercased()
            }
            if count == 2, code.count == 1 {
                return (code + code).lowercased()
            }
            return nil
        }

        let segs: [String]
        if entries.count == 2 {
            guard let a = take(entries[0].wubiFull, count: 2),
                  let b = take(entries[1].wubiFull, count: 2) else { return nil }
            segs = [a, b]
        } else if entries.count == 3 {
            guard let a = take(entries[0].wubiFull, count: 1),
                  let b = take(entries[1].wubiFull, count: 1),
                  let c = take(entries[2].wubiFull, count: 2) else { return nil }
            segs = [a, b, c]
        } else {
            guard let a = take(entries[0].wubiFull, count: 1),
                  let b = take(entries[1].wubiFull, count: 1),
                  let c = take(entries[2].wubiFull, count: 1),
                  let d = take(entries[entries.count - 1].wubiFull, count: 1) else { return nil }
            segs = [a, b, c, d]
        }

        return (segs.joined(), segs.map { $0.uppercased() })
    }
}

/// 统一候选条目：既支持单字也支持词组/整句，并携带逐字 98 五笔条目与消耗的输入长度。
public struct CandidateItem: Equatable, Hashable, Identifiable, Sendable {
    public var id: String { "\(source.rawValue)-\(text)-\(consumedInputLength)" }
    public let text: String
    public let source: CandidateSource
    public let entries: [CharacterEntry]
    public let consumedInputLength: Int
    public let score: Int

    public var isMultiChar: Bool { entries.count > 1 }
    public var singleEntry: CharacterEntry? { entries.count == 1 ? entries[0] : nil }

    /// 98 五笔 4 码词组编码（如 `自己 -> thnn`、`输入法 -> ltif`）。
    public var wubiPhraseCode: String? {
        WubiPhraseCodec.encode(entries: entries)?.code
    }

    /// 98 五笔词组拆分公式（如 `TH·NN`、`L·T·IF`、`W·A·T·C`）。
    public var wubiPhraseFormula: String? {
        WubiPhraseCodec.encode(entries: entries)?.segments.joined(separator: "·")
    }

    public init(
        text: String,
        source: CandidateSource,
        entries: [CharacterEntry],
        consumedInputLength: Int,
        score: Int = 0
    ) {
        self.text = text
        self.source = source
        self.entries = entries
        self.consumedInputLength = consumedInputLength
        self.score = score
    }
}

/// 引擎处理按键后的明确结果，方便沙盒 App 与 IMKit 统一消费。
public enum EngineAction: Equatable, Sendable {
    case updated
    case committed(text: String, practiced: Bool)
    case partialCommitted(text: String)
    case ignored
}
