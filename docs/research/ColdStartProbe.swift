// Offline design fixture. Compile with Sources/ZiguEngine/*.swift as described
// in wubi98-cold-start.md. This file is outside all package targets.
import Foundation

// swiftc does not synthesize SwiftPM's resource accessor. All reads below use
// the source directory explicitly, never the bundled loading methods.
extension Bundle { static var module: Bundle { .main } }

// One frozen opportunity. Resolve the scoring root through groups, not by key.
// Values are uppercase. The host sets aidBeforeFirst on actual disclosure,
// including disclosure before Tab. firstKey is write-once.
private struct Opportunity {
    let root: String
    let carrier: Character
    let offset: Int
    let expected: String
    var priorCarriers: Set<Character>
    var newChunk = true
    var due = true
    var priorKeys = ""
    var aidBeforeFirst = false
    var firstKey: String?
    var revisited = false

    var eligible: Bool {
        guard !priorCarriers.isEmpty, !priorCarriers.contains(carrier),
              newChunk, due, !priorKeys.contains(expected),
              let group = ColdStartProbe.groups.first(where: { $0.0 == root }),
              group.1 == expected, (0...1).contains(offset) else { return false }
        return (offset == 0 ? group.2 : group.3).contains(carrier)
    }

    var independentHit: Bool {
        eligible && !aidBeforeFirst && !revisited && firstKey == expected
    }
}

private func checkEvidence() {
    let full = Opportunity(root: "人", carrier: "全", offset: 0, expected: "W",
                           priorCarriers: ["今"], firstKey: "W")
    let shifted = Opportunity(root: "人", carrier: "认", offset: 1, expected: "W",
                              priorCarriers: ["今", "全"], priorKeys: "Y", firstKey: "W")
    precondition(full.independentHit && shifted.independentHit)
    for other: Character in Array(repeating: "今", count: 10) + ["公", "休", "人"] {
        let invalid = Opportunity(root: "人", carrier: other, offset: 0, expected: "W",
                                  priorCarriers: ["今"], firstKey: "W")
        precondition(!invalid.eligible)
    }
    var aided = shifted
    aided.aidBeforeFirst = true
    var wrong = shifted
    wrong.firstKey = "E"
    var erased = shifted
    erased.revisited = true
    var primed = shifted
    primed.priorKeys = "W"
    var familiar = shifted
    familiar.newChunk = false
    var skipped = shifted
    skipped.firstKey = nil
    precondition(!primed.eligible && !familiar.eligible)
    precondition([aided, wrong, erased, skipped].allSatisfy { $0.eligible && !$0.independentHit })
    print("transfer evidence checks passed")
}

private struct FocusScore {
    var transfer = false
    var rootDue = false
    var chunkDue = false
    var newRoot = false
    var missingZone = false
    var moved = false
    var recentChunk = false
    var recentRoot = false

    var points: Int {
        (transfer ? 4 : 0) + (rootDue ? 2 : 0) + (chunkDue ? 2 : 0)
        + (newRoot ? 2 : 0) + (missingZone ? 1 : 0) + (moved ? 1 : 0)
        - (recentChunk ? 3 : 0) - (recentRoot ? 2 : 0)
    }
}

@main
private enum ColdStartProbe {
    // Each group lists the carriers of this exact shape in slot 1 / slot 2.
    // Only for two-character chunks. Even a matching key alone is insufficient.
    static let groups = [
        ("人", "W", "今全会合个从令命拿众", "认冷"),
        ("大", "D", "太达", "天因知尖头关送"),
        ("日", "J", "明昨时", "旧间"),
        ("氵", "I", "河法流海江汉没洗沙", ""),
        ("女", "V", "好妈她如始", "安"),
        ("木", "S", "林本术权村校样李想", "困休体"),
        ("口", "K", "中只吃唱听叫吗跟另号呢哪路", "名和如问部识"),
        ("月", "E", "朋服胜肚胖", "明有"),
        ("讠", "Y", "说请话让该许认记语识计论议设读", ""),
        ("忄", "N", "快性惊怕怪忙慢情恨懂惜忆惯忧恼悦怀", "")
    ]

    static func main() throws {
        checkEvidence()
        let base = URL(fileURLWithPath: "Sources/ZiguEngine/Resources")
        func data(_ name: String) throws -> Data {
            try Data(contentsOf: base.appendingPathComponent(name))
        }
        let curated = try JSONDecoder().decode(WubiSchemaDataset.self, from: data("wubi98_starter.json"))
        let full = FullDictionaryLoader.parseTSV(String(decoding: try data("wubi98_full.tsv"), as: UTF8.self))
        let entries = FullDictionaryLoader.merge(curated: curated.entries, full: full)
        let byChar = Dictionary(uniqueKeysWithValues: entries.map { ($0.char, $0) })
        let phrases = PhraseDictionary.parseTSV(String(decoding: try data("pinyin_phrases.tsv"), as: UTF8.self))
        let engine = ZiguEngine(dataset: .init(schemaName: curated.schemaName, version: "probe", entries: entries),
                                phraseDictionary: phrases)
        let words = Set(phrases.allPhrases.map(\.word))
        print("merged", entries.count, "phrase rows", phrases.phraseCount, "unique words", words.count)
        for (query, text, formula) in [
            ("jintian", "今天", "WY·GD"), ("jinnian", "今年", "WY·RH"),
            ("quanbu", "全部", "WG·UK"), ("daren", "大人", "DD·WW"),
            ("renshi", "认识", "YW·YK"), ("taiyang", "太阳", "DY·BJ"),
            ("zhidao", "知道", "TD·UT"),
            ("jintianquanbuwancheng", "今天全部完成", "W·G·W·D")
        ] {
            let first = engine.lookupCandidates(query: query).first
            precondition(first?.text == text && first?.wubiPhraseFormula == formula, query)
            print(query, text, formula)
        }

        // Count lexical opportunities before scheduling, never user exposures.
        let pairs = words.filter { $0.count == 2 }
        var carriers = Set<Character>()
        for (root, key, first, second) in groups {
            for (offset, chars) in [first, second].enumerated() {
                for char in chars {
                    let entry = byChar[String(char)]!
                    let step = entry.steps[offset]
                    precondition(step.key == key && step.root == root && !step.isRecognitionCode)
                    precondition(String(Array(entry.wubiFull.uppercased())[offset]) == key)
                    carriers.insert(char)
                }
            }
            print(root, pairs.filter { $0.contains(where: (first + second).contains) }.count)
            if root == "女" {
                print("first five", carriers.count, pairs.filter { $0.contains(where: carriers.contains) }.count)
            }
        }
        print("carriers", carriers.count, "pairs with anchor", pairs.filter { $0.contains(where: carriers.contains) }.count, "of", pairs.count)

        // Counterfactual on the current codec, only replacing divergent full codes.
        // This does not validate the entire dictionary or change any source data.
        let alternative = [
            "我":"trny", "来":"gusi", "为":"yeyi", "年":"tgj", "不":"dhi", "少":"ite",
            "机":"swn", "今":"wynb", "脑":"eyrb", "键":"qvgp", "网":"mrri", "盘":"tulf",
            "码":"dcgg", "赢":"yemy", "库":"olk", "鋪":"qsy"
        ]
        let changes = phrases.allPhrases.filter { phrase in
            let original = phrase.word.map { byChar[String($0)]! }
            let revised = original.map { entry -> CharacterEntry in
                guard let code = alternative[entry.char] else { return entry }
                return .init(char: entry.char, pinyin: [], wubiFull: code, steps: [], ruleSummary: "")
            }
            return WubiPhraseCodec.encode(entries: original)?.code != WubiPhraseCodec.encode(entries: revised)?.code
        }
        print("changed codes", changes.count, "rows", Set(changes.map(\.word)).count, "unique")
        let excluded = Set(changes.map(\.word))
        precondition(excluded.contains("今年") && !excluded.contains("今天"))
        print("pairs with anchor after code check", pairs.filter {
            !excluded.contains($0) && $0.contains(where: carriers.contains)
        }.count)
        let review = FocusScore(rootDue: true, chunkDue: true)
        let transfer = FocusScore(transfer: true, rootDue: true)
        let shifted = FocusScore(transfer: true, rootDue: true, moved: true)
        let introduction = FocusScore(newRoot: true, missingZone: true)
        let scores = [shifted.points, transfer.points, review.points, introduction.points]
        precondition(scores == [7, 6, 4, 3])
        print("shifted / transfer / review / introduction", scores)
        for ch in "jintiantianqi" { engine.handleLetter(ch) }
        let selection = engine.selectedCandidateItem?.text ?? ""
        engine.togglePracticeMode()
        print("baseline Tab + Space", selection, "->", engine.commitSelected())
    }
}
