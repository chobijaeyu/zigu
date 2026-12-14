import Foundation

/// 98 版五笔 25 键核对档案（已剔除 86 版混杂项：力→E、广→O、乃→B、臼→E）。
/// 仅供「五笔拆字探索器」与已审核槽位使用；绝不对未审核字根强行兜底或编造解释。
public struct WubiKeyRationale: Equatable, Hashable, Sendable {
    public let key: String
    public let zone: WubiZone
    public let position: Int
    public let anchorGlyph: String      // 键帽单字锚点（键名，仅作探索器键位参考）
    public let familyLabel: String      // 98 版同键核心码元家族
    public let positionRule: String     // 区内位置参考说明（区分规律与约定）

    public init(
        key: String,
        zone: WubiZone,
        position: Int,
        anchorGlyph: String,
        familyLabel: String,
        positionRule: String
    ) {
        self.key = key
        self.zone = zone
        self.position = position
        self.anchorGlyph = anchorGlyph
        self.familyLabel = familyLabel
        self.positionRule = positionRule
    }
}

/// 单步拆字与选键说明模型（严格遵循 `SlotEvidence`：未审核时只报编码，绝不编造部件名）。
public struct SlotExplanation: Equatable, Hashable, Sendable {
    public let splitReason: String
    public let keyReason: String?
    public let zoneContrast: String?

    public init(splitReason: String, keyReason: String?, zoneContrast: String?) {
        self.splitReason = splitReason
        self.keyReason = keyReason
        self.zoneContrast = zoneContrast
    }
}

public enum WubiKeyGuide98 {
    public static let allKeys: [String: WubiKeyRationale] = {
        let items: [WubiKeyRationale] = [
            // 1区 横：G F D S A（左手中排，从中间 G 向左 1→5）
            .init(key: "G", zone: .heng, position: 1, anchorGlyph: "一", familyLabel: "一 · 王 · 五",
                  positionRule: "横区第1位（11）：1笔横「一」与王字旁"),
            .init(key: "F", zone: .heng, position: 2, anchorGlyph: "土", familyLabel: "二 · 土 · 十 · 寸",
                  positionRule: "横区第2位（12）：2笔横「二」与土/十/寸（左食指基准键）"),
            .init(key: "D", zone: .heng, position: 3, anchorGlyph: "大", familyLabel: "三 · 大 · 石 · 古 · 厂",
                  positionRule: "横区第3位（13）：3笔横「三」与大/石/古/厂"),
            .init(key: "S", zone: .heng, position: 4, anchorGlyph: "木", familyLabel: "木 · 丁 · 西",
                  positionRule: "横区第4位（14）：木/丁/西家族（约定键位）"),
            .init(key: "A", zone: .heng, position: 5, anchorGlyph: "工", familyLabel: "工 · 艹 · 戈 · 七",
                  positionRule: "横区第5位（15）：工/草字头艹/戈"),

            // 2区 竖：H J K L M（右手中排，从中间 H 向右 1→4 再拐向 M）
            .init(key: "H", zone: .shu, position: 1, anchorGlyph: "目", familyLabel: "丨 · 目 · 上 · 止 · 卜",
                  positionRule: "竖区第1位（21）：1笔竖「丨」与目/上/止"),
            .init(key: "J", zone: .shu, position: 2, anchorGlyph: "日", familyLabel: "日 · 早 · 虫 · 刂",
                  positionRule: "竖区第2位（22）：2笔竖「刂」与日/早/虫（右食指基准键）"),
            .init(key: "K", zone: .shu, position: 3, anchorGlyph: "口", familyLabel: "口 · 川",
                  positionRule: "竖区第3位（23）：3笔竖「川」与口"),
            .init(key: "L", zone: .shu, position: 4, anchorGlyph: "田", familyLabel: "田 · 四 · 甲 · 车",
                  positionRule: "竖区第4位（24）：四/田/甲/车家族"),
            .init(key: "M", zone: .shu, position: 5, anchorGlyph: "山", familyLabel: "山 · 贝 · 由 · 骨",
                  positionRule: "竖区第5位（25）：中排满4键后拐向下排 M，放山/贝/骨"),

            // 3区 撇：T R E W Q（左上排，从中间 T 向左 1→5）
            .init(key: "T", zone: .pie, position: 1, anchorGlyph: "禾", familyLabel: "丿 · 禾 · 竹 · 彳",
                  positionRule: "撇区第1位（31）：1笔撇「丿」与禾/竹/双人旁彳"),
            .init(key: "R", zone: .pie, position: 2, anchorGlyph: "白", familyLabel: "白 · 手 · 扌 · 斤",
                  positionRule: "撇区第2位（32）：白/手/提手旁扌/斤"),
            .init(key: "E", zone: .pie, position: 3, anchorGlyph: "月", familyLabel: "月 · 用 · 彡 · 力 · 臼",
                  positionRule: "撇区第3位（33）：3撇「彡」与月/用/力/臼（98版）"),
            .init(key: "W", zone: .pie, position: 4, anchorGlyph: "人", familyLabel: "人 · 亻 · 八",
                  positionRule: "撇区第4位（34）：人/单人旁亻/八"),
            .init(key: "Q", zone: .pie, position: 5, anchorGlyph: "金", familyLabel: "金 · 钅 · 夕 · 儿 · 犭",
                  positionRule: "撇区第5位（35）：金/夕/儿/反犬旁"),

            // 4区 捺：Y U I O P（右上排，从中间 Y 向右 1→5）
            .init(key: "Y", zone: .na, position: 1, anchorGlyph: "言", familyLabel: "丶 · 言 · 讠 · 文 · 亠",
                  positionRule: "捺区第1位（41）：1点「丶」与言/讠/文/亠"),
            .init(key: "U", zone: .na, position: 2, anchorGlyph: "立", familyLabel: "冫 · 立 · 门 · 六 · 辛",
                  positionRule: "捺区第2位（42）：2点「冫」与立/门/六（门首笔点、次笔竖→42）"),
            .init(key: "I", zone: .na, position: 3, anchorGlyph: "氵", familyLabel: "氵 · 水 · 小 · 少",
                  positionRule: "捺区第3位（43）：3点水「氵」与水/小"),
            .init(key: "O", zone: .na, position: 4, anchorGlyph: "火", familyLabel: "灬 · 火 · 米 · 广 · 业",
                  positionRule: "捺区第4位（44）：4点底「灬」与火/米/广（98版）"),
            .init(key: "P", zone: .na, position: 5, anchorGlyph: "宀", familyLabel: "宀 · 冖 · 之 · 辶",
                  positionRule: "捺区第5位（45）：宝盖宀/秃宝盖冖/走之辶"),

            // 5区 折：N B V C X（下排，从中间 N 向左 1→5）
            .init(key: "N", zone: .zhe, position: 1, anchorGlyph: "乙", familyLabel: "乙 · ㇂ · 心 · 忄 · 己 · 尸",
                  positionRule: "折区第1位（51）：1笔折「乙/斜钩㇂」与心/竖心旁忄"),
            .init(key: "B", zone: .zhe, position: 2, anchorGlyph: "子", familyLabel: "子 · 了 · 耳 · 阝 · 也 · 乃",
                  positionRule: "折区第2位（52）：子/了/耳/双耳旁阝/也/乃（98版）"),
            .init(key: "V", zone: .zhe, position: 3, anchorGlyph: "女", familyLabel: "女 · 刀 · 九",
                  positionRule: "折区第3位（53）：女/刀/九"),
            .init(key: "C", zone: .zhe, position: 4, anchorGlyph: "又", familyLabel: "又 · 马 · 巴 · 厶",
                  positionRule: "折区第4位（54）：又/马/巴/私字头厶"),
            .init(key: "X", zone: .zhe, position: 5, anchorGlyph: "纟", familyLabel: "纟 · 幺 · 弓 · 匕 · 母",
                  positionRule: "折区第5位（55）：绞丝旁纟/弓/匕")
        ]
        return Dictionary(uniqueKeysWithValues: items.map { ($0.key, $0) })
    }()

    public static func rationale(for key: String) -> WubiKeyRationale? {
        allKeys[key.uppercased()]
    }

    public static func anchorGlyph(for key: String) -> String? {
        allKeys[key.uppercased()]?.anchorGlyph
    }

    /// 返回指定笔画区的 5 个键（按真实 QWERTY 键盘从左到右空间顺序排列）。
    public static func qwertySpatialKeys(for zone: WubiZone) -> [String] {
        switch zone {
        case .heng: return ["A", "S", "D", "F", "G"]
        case .shu:  return ["H", "J", "K", "L", "M"]
        case .pie:  return ["Q", "W", "E", "R", "T"]
        case .na:   return ["Y", "U", "I", "O", "P"]
        case .zhe:  return ["X", "C", "V", "B", "N"]
        }
    }

    /// 返回某键的同键核心字根列表（可排除当前步骤已展示的码元以减少重复）。
    public static func otherFamilyGlyphs(for key: String, excluding currentRoot: String? = nil, limit: Int = 4) -> String {
        guard let raw = rationale(for: key)?.familyLabel else {
            return WubiZone.zone(for: key).shortName
        }
        let excluded = currentRoot?.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = raw
            .components(separatedBy: "·")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != excluded }
        let finalParts = parts.isEmpty
            ? raw.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            : parts
        return finalParts.prefix(limit).joined(separator: " ")
    }

    /// 返回末笔识别码的结构与末笔说明（如「左右·末横」「杂合·末捺」），避免把识别码误显为普通字根家族。
    public static func recognitionSummary(for key: String) -> String {
        let upper = key.uppercased()
        guard let zone = WubiZone.zoneIfValid(for: upper) else {
            return "末笔识别码"
        }
        let pos = WubiZone.position(for: upper)
        let structure: String
        switch pos {
        case 1: structure = "左右"
        case 2: structure = "上下"
        case 3: structure = "杂合"
        default: return "末笔识别码"
        }
        return "\(structure)·末\(zone.shortName)"
    }

    /// 生成同区 5 键横向对照条（供独立探索器使用）。
    public static func zoneContrastStrip(highlighting key: String) -> String {
        let upper = key.uppercased()
        guard let zone = WubiZone.zoneIfValid(for: upper) else { return "" }
        return zone.keys.map { k in
            let glyph = allKeys[k]?.anchorGlyph ?? k
            return k == upper ? "[\(glyph)\(k)]" : "\(glyph)\(k)"
        }.joined(separator: " · ")
    }

    /// 严格按 `slot.evidence` 生成诚实说明：未审核部件绝不编造字根名。
    public static func explainSlot(
        slot: PracticeSlot,
        chunkCharCount: Int,
        charTotalSteps: Int
    ) -> SlotExplanation {
        let upper = slot.key.uppercased()
        let rulePrefix: String
        if chunkCharCount == 2 {
            rulePrefix = "二字词各取前2码"
        } else if chunkCharCount == 3 {
            rulePrefix = "三字词取 1+1+2"
        } else {
            rulePrefix = "多字词取前三末一"
        }

        let orderText = slot.stepOffset == 0 ? "第1码" : "第2码"

        switch slot.evidence {
        case .conflict:
            return SlotExplanation(
                splitReason: "「\(slot.char)」编码待核对，按 Space 直接上屏",
                keyReason: nil,
                zoneContrast: nil
            )

        case .codeOnly:
            switch slot.role {
            case .keyName:
                return SlotExplanation(
                    splitReason: "\(rulePrefix)：「\(slot.char)」键名字，取 \(upper)",
                    keyReason: nil,
                    zoneContrast: nil
                )
            case .recognition:
                return SlotExplanation(
                    splitReason: "\(rulePrefix)：「\(slot.char)」末笔识别码 \(upper)",
                    keyReason: nil,
                    zoneContrast: nil
                )
            case .repeatKey:
                return SlotExplanation(
                    splitReason: "\(rulePrefix)：「\(slot.char)」单码字，重按 \(upper)",
                    keyReason: nil,
                    zoneContrast: nil
                )
            case .radical, .unknown:
                return SlotExplanation(
                    splitReason: "\(rulePrefix)：「\(slot.char)」\(orderText)取 \(upper)",
                    keyReason: nil,
                    zoneContrast: nil
                )
            }

        case .verified(let rootGlyph, let positionPhrase):
            let posText = positionPhrase.map { "（\($0)）" } ?? ""
            return SlotExplanation(
                splitReason: "\(rulePrefix)：「\(slot.char)」\(orderText)\(posText) \(rootGlyph) → \(upper)",
                keyReason: nil,
                zoneContrast: nil
            )
        }
    }
}
