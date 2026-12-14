import Testing
@testable import ZiguEngine

@Test("内置 98 版五笔词库加载并包含项目名「字骨」")
func bundledDatasetLoadsAndMatchesProjectName() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.schemaName == "98版五笔")
    #expect(engine.allEntries.count >= 30)

    let zi = engine.lookup(query: "zi").first
    #expect(zi?.char == "字")
    #expect(zi?.wubiFull == "pbf")
    #expect(zi?.steps.last?.isRecognitionCode == true)

    let gu = engine.lookup(query: "gu").first
    #expect(gu?.char == "骨")
    #expect(gu?.wubiFull == "mef")
}

@Test("超过 4 码的易忘字携带跳过部件说明")
func skippedComponentsPresentForOverFourRootCharacters() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    let ying = engine.lookup(query: "ying").first
    #expect(ying?.char == "赢")
    #expect(ying?.wubiFull == "ynky")
    #expect(ying?.skipped.map(\.glyph) == ["月", "贝", "几"])
}

@Test("原地五笔跟打全生命周期：纠错提示、敲完自动上屏并记录掌握度")
func inlineWubiPracticeLifecycleCommitsAndTracksMastery() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    for ch in "zhao" {
        engine.handleLetter(ch)
    }
    #expect(engine.highlightedEntry?.char == "照")

    #expect(engine.togglePracticeMode() == .updated)
    guard case .wubiPractice(let target, let typed, _) = engine.mode else {
        Issue.record("Expected wubiPractice mode")
        return
    }
    #expect(target.char == "照")
    #expect(typed == "")

    // 敲错键不推进进度，并记录错误按键提示
    #expect(engine.handleLetter("a") == .updated)
    if case .wubiPractice(_, let afterWrong, let mismatch) = engine.mode {
        #expect(afterWrong == "")
        #expect(mismatch == "A")
    } else {
        Issue.record("Should stay in wubiPractice after wrong key")
    }

    // 依次敲出 jvko 后自动上屏并累计掌握度
    #expect(engine.handleLetter("j") == .updated)
    #expect(engine.handleLetter("v") == .updated)
    #expect(engine.handleLetter("k") == .updated)
    #expect(engine.handleLetter("o") == .committed(text: "照", practiced: true))

    #expect(engine.mode == .pinyin)
    #expect(engine.buffer == "")
    #expect(engine.masteryRecord(for: "照") == MasteryRecord(seenCount: 1, practicedCount: 1))
}

@Test("五笔五区映射完整覆盖 25 键")
func wubiZoneMappingCoversAll25Keys() {
    let allKeys = WubiZone.allCases.flatMap(\.keys)
    #expect(Set(allKeys).count == 25)
    #expect(WubiZone.zone(for: "g") == .heng)
    #expect(WubiZone.zone(for: "j") == .shu)
    #expect(WubiZone.zone(for: "e") == .pie)
    #expect(WubiZone.zone(for: "y") == .na)
    #expect(WubiZone.zone(for: "v") == .zhe)
}
