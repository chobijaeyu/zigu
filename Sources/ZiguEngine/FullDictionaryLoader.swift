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

    /// 98 五笔 25 个键名字（四连同键，拆解步骤应展示字本身而非普通码元重复；X 键四连 XXXX 在全量词典中为「幺」）。
    private static let keyNameChars: Set<String> = [
        "王", "土", "大", "木", "工", "目", "日", "口", "田", "山",
        "禾", "白", "月", "人", "金", "言", "立", "水", "火", "之",
        "已", "子", "女", "又", "纟", "幺"
    ]

    /// 标准 ü 韵母在全量 TSV 中常写作 u（如 nu/lu），补齐键盘常用的 nv/lv/nve/lve 映射以与词组库对齐。
    private static let vPinyinAliases: [String: String] = [
        "女": "nv", "钕": "nv", "恧": "nv", "衄": "nv",
        "绿": "lv", "旅": "lv", "律": "lv", "虑": "lv", "滤": "lv",
        "率": "lv", "铝": "lv", "履": "lv", "屡": "lv", "缕": "lv",
        "氯": "lv", "驴": "lv", "吕": "lv", "侣": "lv", "闾": "lv",
        "榈": "lv", "捋": "lv", "葎": "lv",
        "虐": "nve", "疟": "nve",
        "略": "lve", "掠": "lve", "锊": "lve"
    ]

    /// 判断某拼音是否属于该字的主读音（语料首读音或 ü->v 键盘别名），用于防止多音字冷门次读音挤占高频字首位。
    public static func isPrimaryPinyin(_ py: String, for entry: CharacterEntry) -> Bool {
        entry.pinyin.first == py || vPinyinAliases[entry.char] == py
    }

    public static func loadBundledTSV() -> [CharacterEntry] {
        guard let url = Bundle.module.url(forResource: "wubi98_full", withExtension: "tsv"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }
        let verifiedOverrides = loadVerifiedCommonOverrides()
        return parseTSV(content, verifiedOverrides: verifiedOverrides)
    }

    private struct VerifiedCommonOverride {
        let wubiFull: String
        let roots: [String]
        let ruleSummary: String
    }

    private static func loadVerifiedCommonOverrides() -> [String: VerifiedCommonOverride] {
        guard let url = Bundle.module.url(forResource: "wubi98_verified_common", withExtension: "tsv"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var result: [String: VerifiedCommonOverride] = [:]
        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 4 else { continue }
            let char = cols[0].trimmingCharacters(in: .whitespaces)
            let wubiFull = cols[1].trimmingCharacters(in: .whitespaces).lowercased()
            let roots = cols[2].split(separator: " ").map(String.init)
            let summary = cols[3].trimmingCharacters(in: .whitespaces)
            guard !char.isEmpty, !wubiFull.isEmpty, roots.count == wubiFull.count else { continue }
            // 识别码只能出现在末位且最多一个；异常行直接拒收，回退为未核对字。
            let recognitionIndices = roots.enumerated().compactMap { idx, root in
                (root == "识" || root == "识别码") ? idx : nil
            }
            if recognitionIndices.count > 1 || recognitionIndices.contains(where: { $0 != roots.count - 1 }) {
                continue
            }
            result[char] = VerifiedCommonOverride(wubiFull: wubiFull, roots: roots, ruleSummary: summary)
        }
        return result
    }

    public static func parseTSV(_ content: String) -> [CharacterEntry] {
        parseTSV(content, verifiedOverrides: [:])
    }

    private static func parseTSV(_ content: String, verifiedOverrides: [String: VerifiedCommonOverride]) -> [CharacterEntry] {
        var entries: [CharacterEntry] = []
        entries.reserveCapacity(4096)

        for rawLine in content.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 3 else { continue }

            let char = cols[0].trimmingCharacters(in: .whitespaces)
            var pinyins = cols[1]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                .filter { !$0.isEmpty }
            if let alias = vPinyinAliases[char], !pinyins.contains(alias) {
                pinyins.append(alias)
            }
            let wubiFull = cols[2].trimmingCharacters(in: .whitespaces).lowercased()
            let wubiShort: String? = cols.count >= 4 && !cols[3].isEmpty ? cols[3].lowercased() : nil
            let rootsRaw: [String] = cols.count >= 5 && !cols[4].isEmpty
                ? cols[4].split(separator: " ").map(String.init)
                : []

            guard !char.isEmpty, !pinyins.isEmpty, !wubiFull.isEmpty else { continue }

            if keyNameChars.contains(char), wubiFull.count == 4, Set(wubiFull).count == 1 {
                let key = String(wubiFull.prefix(1)).uppercased()
                let steps = (0..<4).map { _ in WubiKeyStep(key: key, root: char, isRecognitionCode: false) }
                entries.append(
                    CharacterEntry(
                        char: char,
                        pinyin: pinyins,
                        wubiFull: wubiFull,
                        wubiShort: wubiShort,
                        steps: steps,
                        skipped: [],
                        ruleSummary: "键名字「\(char)」：四连按 \(key)。",
                        tag: nil,
                        isVerified: true
                    )
                )
            } else if let verified = verifiedOverrides[char], verified.wubiFull == wubiFull {
                let steps = buildSteps(wubiFull: wubiFull, rootsRaw: verified.roots, isVerified: true)
                entries.append(
                    CharacterEntry(
                        char: char,
                        pinyin: pinyins,
                        wubiFull: wubiFull,
                        wubiShort: wubiShort,
                        steps: steps,
                        skipped: [],
                        ruleSummary: verified.ruleSummary,
                        tag: nil,
                        isVerified: true
                    )
                )
            } else {
                let steps = buildSteps(wubiFull: wubiFull, rootsRaw: rootsRaw, isVerified: false)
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
                        tag: nil,
                        isVerified: false
                    )
                )
            }
        }
        return entries
    }

    /// 合并精选词库与全量 TSV 词库：
    /// - 严格保留全量 TSV 的真实语料频次顺序，避免精选教学字（如 提/读/内）抢占高频拼音首位；
    /// - 同字保留精选词库的高质量拆解解释与跳过部件标注，同时保留全量词库的主次读音顺序；
    /// - 若精选全码与全量词典存在分歧（如「赢」YNKY vs YEMY），强制将 `isVerified` 降级为 false。
    public static func merge(curated: [CharacterEntry], full: [CharacterEntry]) -> [CharacterEntry] {
        var curatedByChar: [String: CharacterEntry] = [:]
        curatedByChar.reserveCapacity(curated.count)
        for entry in curated where curatedByChar[entry.char] == nil {
            curatedByChar[entry.char] = entry
        }

        var seen = Set<String>()
        var merged: [CharacterEntry] = []
        merged.reserveCapacity(full.count + curated.count)

        for fullEntry in full {
            guard seen.insert(fullEntry.char).inserted else { continue }
            if let curatedEntry = curatedByChar[fullEntry.char] {
                var combinedPinyin = fullEntry.pinyin
                for py in curatedEntry.pinyin where !combinedPinyin.contains(py) {
                    combinedPinyin.append(py)
                }
                if let alias = vPinyinAliases[fullEntry.char], !combinedPinyin.contains(alias) {
                    combinedPinyin.append(alias)
                }
                let hasCodeConflict = curatedEntry.wubiFull != fullEntry.wubiFull
                let verified = hasCodeConflict ? false : curatedEntry.isVerified
                let effectiveSteps = hasCodeConflict
                    ? buildSteps(wubiFull: curatedEntry.wubiFull, rootsRaw: [], isVerified: false)
                    : curatedEntry.steps
                let effectiveSummary = hasCodeConflict
                    ? "编码存在词表分歧，暂不提供确定性拆字教学。"
                    : curatedEntry.ruleSummary
                merged.append(
                    CharacterEntry(
                        char: curatedEntry.char,
                        pinyin: combinedPinyin,
                        wubiFull: curatedEntry.wubiFull,
                        wubiShort: curatedEntry.wubiShort,
                        steps: effectiveSteps,
                        skipped: hasCodeConflict ? [] : curatedEntry.skipped,
                        ruleSummary: effectiveSummary,
                        tag: hasCodeConflict ? nil : curatedEntry.tag,
                        isVerified: verified
                    )
                )
            } else {
                merged.append(fullEntry)
            }
        }

        for curatedEntry in curated {
            guard seen.insert(curatedEntry.char).inserted else { continue }
            var combinedPinyin = curatedEntry.pinyin
            if let alias = vPinyinAliases[curatedEntry.char], !combinedPinyin.contains(alias) {
                combinedPinyin.append(alias)
            }
            if combinedPinyin != curatedEntry.pinyin {
                merged.append(
                    CharacterEntry(
                        char: curatedEntry.char,
                        pinyin: combinedPinyin,
                        wubiFull: curatedEntry.wubiFull,
                        wubiShort: curatedEntry.wubiShort,
                        steps: curatedEntry.steps,
                        skipped: curatedEntry.skipped,
                        ruleSummary: curatedEntry.ruleSummary,
                        tag: curatedEntry.tag,
                        isVerified: curatedEntry.isVerified
                    )
                )
            } else {
                merged.append(curatedEntry)
            }
        }
        return merged
    }

    private static func buildSteps(wubiFull: String, rootsRaw: [String], isVerified: Bool) -> [WubiKeyStep] {
        let chars = Array(wubiFull.uppercased())
        return chars.enumerated().map { idx, ch in
            let key = String(ch)
            let providedRoot = idx < rootsRaw.count ? rootsRaw[idx] : nil
            let rawIsRecognition = (providedRoot == "识" || providedRoot == "识别码")
            guard isVerified else {
                let label = rawIsRecognition ? (defaultKeyRoot98[key] ?? key) : (providedRoot ?? defaultKeyRoot98[key] ?? key)
                return WubiKeyStep(key: key, root: label, isRecognitionCode: false, note: nil)
            }
            let rootLabel = rawIsRecognition
                ? "识别码"
                : (providedRoot ?? defaultKeyRoot98[key] ?? key)
            let note: String? = rawIsRecognition ? "末笔识别码" : nil
            return WubiKeyStep(key: key, root: rootLabel, isRecognitionCode: rawIsRecognition, note: note)
        }
    }

    private static func buildSummary(wubiFull: String, wubiShort: String?, steps: [WubiKeyStep]) -> String {
        let code = wubiFull.uppercased()
        if let short = wubiShort, short != wubiFull {
            return "98 编码：\(code)，简码 \(short.uppercased())。"
        }
        return "98 编码：\(code)。"
    }
}
