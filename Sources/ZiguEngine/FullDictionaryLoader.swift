import Foundation

/// 负责解析轻量级全量 98 五笔 TSV 词典（char \t pinyins \t wubiFull \t wubiShort \t roots \t freq）。
/// 支持与精选 JSON 词库（wubi98_starter.json）叠加：精选条目优先，全量词典补齐数千常用字。
public enum FullDictionaryLoader {
    /// 98 版五笔各键代表性首码元，用于在词典未附带逐码部件名时自动补齐可读标签。
    private static let defaultKeyRoot98: [String: String] = [
        "G": "一/王", "F": "土/二", "D": "大/三", "S": "木/丁", "A": "工/艹",
        "H": "目/丨", "J": "日/刂", "K": "口/川", "L": "田/车", "M": "山/贝",
        "T": "禾/竹", "R": "白/扌", "E": "月/毛", "W": "人/八", "Q": "金/夕",
        "Y": "言/丶", "U": "立/冫", "I": "水/氵", "O": "火/灬", "P": "之/宀",
        "N": "乙/心", "B": "子/耳", "V": "女/刀", "C": "又/马", "X": "纟/弓"
    ]

    public static func loadBundledTSV() -> [CharacterEntry] {
        guard let url = Bundle.module.url(forResource: "wubi98_full", withExtension: "tsv"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        return parseTSV(content)
    }

    public static func parseTSV(_ content: String) -> [CharacterEntry] {
        var entries: [CharacterEntry] = []
        entries.reserveCapacity(4096)

        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 3 else { continue }

            let char = cols[0].trimmingCharacters(in: .whitespaces)
            let pinyins = cols[1]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .filter { !$0.isEmpty }
            let wubiFull = cols[2].trimmingCharacters(in: .whitespaces).lowercased()
            let wubiShort: String? = cols.count >= 4 && !cols[3].isEmpty ? cols[3].lowercased() : nil
            let rootsRaw: [String] = cols.count >= 5 && !cols[4].isEmpty
                ? cols[4].split(separator: " ").map(String.init)
                : []

            guard !char.isEmpty, !pinyins.isEmpty, !wubiFull.isEmpty else { continue }

            let steps = buildSteps(wubiFull: wubiFull, rootsRaw: rootsRaw)
            let summary = buildSummary(wubiFull: wubiFull, wubiShort: wubiShort, steps: steps)

            entries.append(
                CharacterEntry(
                    char: char,
                    pinyin: pinyins,
                    wubiFull: wubiFull,
                    wubiShort: wubiShort,
                    steps: steps,
                    skipped: [],
                    ruleSummary: summary,
                    tag: nil
                )
            )
        }
        return entries
    }

    /// 合并精选词库与全量 TSV 词库：同字保留精选词库的高质量解释与跳过部件标注。
    public static func merge(curated: [CharacterEntry], full: [CharacterEntry]) -> [CharacterEntry] {
        var seen = Set<String>()
        var merged: [CharacterEntry] = []
        merged.reserveCapacity(curated.count + full.count)

        for entry in curated {
            if seen.insert(entry.char).inserted {
                merged.append(entry)
            }
        }
        for entry in full {
            if seen.insert(entry.char).inserted {
                merged.append(entry)
            }
        }
        return merged
    }

    private static func buildSteps(wubiFull: String, rootsRaw: [String]) -> [WubiKeyStep] {
        let chars = Array(wubiFull.uppercased())
        return chars.enumerated().map { idx, ch in
            let key = String(ch)
            let providedRoot = idx < rootsRaw.count ? rootsRaw[idx] : nil
            let isRecognition = (providedRoot == "识" || providedRoot == "识别码")
            let rootLabel = isRecognition
                ? "识别码"
                : (providedRoot ?? defaultKeyRoot98[key] ?? key)
            let note: String? = isRecognition
                ? "末笔识别码"
                : nil
            return WubiKeyStep(key: key, root: rootLabel, isRecognitionCode: isRecognition, note: note)
        }
    }

    private static func buildSummary(wubiFull: String, wubiShort: String?, steps: [WubiKeyStep]) -> String {
        let joined = steps.map { "\($0.key)(\($0.isRecognitionCode ? "识" : $0.root))" }.joined(separator: " + ")
        if let short = wubiShort, short != wubiFull {
            return "98 拆码：\(joined)，日常可打简码 \(short.uppercased())。"
        }
        return "98 拆码：\(joined)。"
    }
}
