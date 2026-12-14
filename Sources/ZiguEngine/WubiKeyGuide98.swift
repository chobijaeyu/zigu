import Foundation

/// 98 版五笔 25 键完整分布原理档案：
/// 直接回答初学者最核心的两个问题——「为什么这样拆分」以及「同样在这个区，为什么是这个键而不是旁边的键」。
public struct WubiKeyRationale: Equatable, Hashable, Sendable {
    public let key: String
    public let zone: WubiZone
    public let position: Int
    public let anchorGlyph: String      // 键帽单字锚点（如 S->木, D->大, W->人）
    public let familyLabel: String      // 同键核心字根家族（如 "木 · 丁 · 西"）
    public let positionRule: String     // 为什么排在区内这一位（如 "横区第4位，不是一/二/三横，木字家族专属"）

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

/// 单步拆字与选键人话解释模型。
public struct SlotExplanation: Equatable, Hashable, Sendable {
    public let splitReason: String          // 为什么这么拆（例：二字词各取前2码，「今」第1码拆出「人」）
    public let keyReason: String            // 为什么是这个键（例：撇区第4位 W · 人/八家族专属）
    public let zoneContrast: String         // 同区5键横向对照（例：禾T · 白R · 月E · [人W] · 金Q）

    public init(splitReason: String, keyReason: String, zoneContrast: String) {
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
                  positionRule: "横区第1位：1笔横「一」与王字旁（最靠中线）"),
            .init(key: "F", zone: .heng, position: 2, anchorGlyph: "土", familyLabel: "二 · 土 · 十 · 寸",
                  positionRule: "横区第2位：2笔横「二」、土、十、寸（左食指基准键）"),
            .init(key: "D", zone: .heng, position: 3, anchorGlyph: "大", familyLabel: "三 · 大 · 石 · 古 · 厂",
                  positionRule: "横区第3位：3笔横「三」与横撇撑开的「大/石/古」"),
            .init(key: "S", zone: .heng, position: 4, anchorGlyph: "木", familyLabel: "木 · 丁 · 西",
                  positionRule: "横区第4位：非一/二/三横，专门放「木/丁/西」家族"),
            .init(key: "A", zone: .heng, position: 5, anchorGlyph: "工", familyLabel: "工 · 艹 · 戈 · 七",
                  positionRule: "横区第5位：横区最外侧，专门放「工/草字头艹/戈」"),

            // 2区 竖：H J K L M（右手中排，从中间 H 向右 1→4 再拐向 M）
            .init(key: "H", zone: .shu, position: 1, anchorGlyph: "目", familyLabel: "丨 · 目 · 上 · 止 · 卜",
                  positionRule: "竖区第1位：1笔竖「丨」与竖框「目/上/止」"),
            .init(key: "J", zone: .shu, position: 2, anchorGlyph: "日", familyLabel: "日 · 早 · 虫 · 刂",
                  positionRule: "竖区第2位：2笔竖「刂」与「日/早/虫」（右食指基准键）"),
            .init(key: "K", zone: .shu, position: 3, anchorGlyph: "口", familyLabel: "口 · 川",
                  positionRule: "竖区第3位：3笔竖「川」与高频「口」字家族"),
            .init(key: "L", zone: .shu, position: 4, anchorGlyph: "田", familyLabel: "田 · 四 · 甲 · 车 · 力",
                  positionRule: "竖区第4位：「四」与四面封口的「田/甲/车」家族"),
            .init(key: "M", zone: .shu, position: 5, anchorGlyph: "山", familyLabel: "山 · 贝 · 由 · 骨",
                  positionRule: "竖区第5位：中排满4键后拐到下排 M，专放「山/贝/骨」"),

            // 3区 撇：T R E W Q（左上排，从中间 T 向左 1→5）
            .init(key: "T", zone: .pie, position: 1, anchorGlyph: "禾", familyLabel: "丿 · 禾 · 竹 · 彳",
                  positionRule: "撇区第1位：1笔撇「丿」与「禾/竹/双人旁彳」"),
            .init(key: "R", zone: .pie, position: 2, anchorGlyph: "白", familyLabel: "白 · 手 · 扌 · 斤",
                  positionRule: "撇区第2位：「白/手/提手旁扌/斤」家族"),
            .init(key: "E", zone: .pie, position: 3, anchorGlyph: "月", familyLabel: "月 · 用 · 彡 · 乃",
                  positionRule: "撇区第3位：3撇「彡」对应第3位，「月/用」同住"),
            .init(key: "W", zone: .pie, position: 4, anchorGlyph: "人", familyLabel: "人 · 亻 · 八",
                  positionRule: "撇区第4位：撇捺撑开的「人/单人旁亻/八」专属位"),
            .init(key: "Q", zone: .pie, position: 5, anchorGlyph: "金", familyLabel: "金 · 钅 · 夕 · 儿 · 犭",
                  positionRule: "撇区第5位：撇区最外侧，专放「金/夕/儿/反犬旁」"),

            // 4区 捺：Y U I O P（右上排，从中间 Y 向右 1→5）
            .init(key: "Y", zone: .na, position: 1, anchorGlyph: "言", familyLabel: "丶 · 言 · 讠 · 文 · 广",
                  positionRule: "捺区第1位：1点「丶」与点起头「言/讠/文/广/亠」"),
            .init(key: "U", zone: .na, position: 2, anchorGlyph: "立", familyLabel: "冫 · 立 · 六 · 门 · 辛",
                  positionRule: "捺区第2位：2点水「冫」对应第2位，「立/六/门」同住"),
            .init(key: "I", zone: .na, position: 3, anchorGlyph: "氵", familyLabel: "氵 · 水 · 小 · 少",
                  positionRule: "捺区第3位：3点水「氵」对应第3位，「水/小」同住"),
            .init(key: "O", zone: .na, position: 4, anchorGlyph: "火", familyLabel: "灬 · 火 · 米 · 业",
                  positionRule: "捺区第4位：4点底「灬」对应第4位，「火/米」同住"),
            .init(key: "P", zone: .na, position: 5, anchorGlyph: "宀", familyLabel: "宀 · 冖 · 之 · 辶",
                  positionRule: "捺区第5位：捺区最外侧，专放包覆型「宝盖宀/走之辶」"),

            // 5区 折：N B V C X（下排，从中间 N 向左 1→5）
            .init(key: "N", zone: .zhe, position: 1, anchorGlyph: "乙", familyLabel: "乙 · 心 · 忄 · 己 · 尸",
                  positionRule: "折区第1位：1笔折「乙/已/己」与「心/竖心旁忄」"),
            .init(key: "B", zone: .zhe, position: 2, anchorGlyph: "子", familyLabel: "子 · 了 · 耳 · 阝 · 也",
                  positionRule: "折区第2位：「子/了」与双耳旁「阝/耳/也」家族"),
            .init(key: "V", zone: .zhe, position: 3, anchorGlyph: "女", familyLabel: "女 · 刀 · 九 · 臼",
                  positionRule: "折区第3位：撇点折「女」与折撇「刀/九」家族"),
            .init(key: "C", zone: .zhe, position: 4, anchorGlyph: "又", familyLabel: "又 · 马 · 巴 · 厶",
                  positionRule: "折区第4位：横撇折「又/马/巴/私字头厶」家族"),
            .init(key: "X", zone: .zhe, position: 5, anchorGlyph: "纟", familyLabel: "纟 · 幺 · 弓 · 匕 · 母",
                  positionRule: "折区第5位：折区最外侧，专放「绞丝旁纟/弓/匕」")
        ]
        return Dictionary(uniqueKeysWithValues: items.map { ($0.key, $0) })
    }()

    public static func rationale(for key: String) -> WubiKeyRationale? {
        allKeys[key.uppercased()]
    }

    public static func anchorGlyph(for key: String) -> String? {
        allKeys[key.uppercased()]?.anchorGlyph
    }

    /// 生成同区 5 键横向对照条，直接标出当前键在同区 5 键中的位置（例：`一G · 土F · 大D · [木S] · 工A`）。
    public static func zoneContrastStrip(highlighting key: String) -> String {
        let upper = key.uppercased()
        guard let zone = WubiZone.zoneIfValid(for: upper) else { return "" }
        return zone.keys.map { k in
            let glyph = allKeys[k]?.anchorGlyph ?? k
            return k == upper ? "[\(glyph)\(k)]" : "\(glyph)\(k)"
        }.joined(separator: " · ")
    }

    /// 为任意词块槽位生成「为什么这么拆 + 为什么是这个键（同区对照）」双层解释。
    public static func explainSlot(
        slot: PracticeSlot,
        chunkCharCount: Int,
        charTotalSteps: Int
    ) -> SlotExplanation {
        let upper = slot.key.uppercased()
        let rootText = slot.rootGlyph ?? (allKeys[upper]?.anchorGlyph ?? upper)

        let rulePrefix: String
        if chunkCharCount == 2 {
            rulePrefix = "二字词各取前2码"
        } else if chunkCharCount == 3 {
            rulePrefix = "三字词取 1+1+2"
        } else {
            rulePrefix = "多字词取前三末一"
        }

        let splitReason: String
        switch slot.role {
        case .keyName:
            splitReason = "\(rulePrefix)：「\(slot.char)」是键名字，直接取本键 \(upper)"
        case .recognition:
            splitReason = "\(rulePrefix)：「\(slot.char)」不足码，补末笔识别码 \(upper)"
        case .repeatKey:
            splitReason = "\(rulePrefix)：「\(slot.char)」单码字，重按本键 \(upper)"
        case .radical, .unknown:
            let posText = slot.positionPhrase.map { "的\($0)" } ?? ""
            let orderText = slot.stepOffset == 0 ? "第1码" : "第2码"
            if charTotalSteps > 2 && chunkCharCount == 2 && slot.stepOffset == 1 {
                splitReason = "\(rulePrefix)：「\(slot.char)」\(orderText)\(posText)拆出「\(rootText)」（后码省略）"
            } else {
                splitReason = "\(rulePrefix)：「\(slot.char)」\(orderText)\(posText)拆出「\(rootText)」"
            }
        }

        let keyReason: String
        if let info = allKeys[upper] {
            keyReason = "\(info.positionRule)"
        } else {
            keyReason = "按键 \(upper)"
        }

        return SlotExplanation(
            splitReason: splitReason,
            keyReason: keyReason,
            zoneContrast: zoneContrastStrip(highlighting: upper)
        )
    }
}
