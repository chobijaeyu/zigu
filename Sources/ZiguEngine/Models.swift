import Foundation

/// 五笔五区（横、竖、撇、捺、折），用于拆字卡色标与 25 键迷你键盘高亮。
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

    public static func zone(for key: String) -> WubiZone {
        let upper = key.uppercased()
        for zone in Self.allCases where zone.keys.contains(upper) {
            return zone
        }
        return .heng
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

/// 当前输入会话模式：日常拼音模式 vs 原地五笔跟打模式。
public enum InputMode: Equatable, Sendable {
    case pinyin
    case wubiPractice(target: CharacterEntry, typed: String, lastMismatch: String?)
}

/// 引擎处理按键后的明确结果，方便沙盒 App 与未来 IMKit 统一消费。
public enum EngineAction: Equatable, Sendable {
    case updated
    case committed(text: String, practiced: Bool)
    case ignored
}
