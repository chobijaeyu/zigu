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

@Test("超过 4 码的易忘字携带跳过部件说明，并支持自动展开拆字卡")
func skippedComponentsAndAutoExpandForTrickyCharacters() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    engine.autoExpandTricky = true

    for ch in "hao" { engine.handleLetter(ch) }
    #expect(engine.highlightedEntry?.char == "好")
    #expect(engine.isCardExpanded == false)

    engine.handleEscape()
    for ch in "ying" { engine.handleLetter(ch) }
    let ying = engine.highlightedEntry
    #expect(ying?.char == "赢")
    #expect(ying?.wubiFull == "ynky")
    #expect(ying?.skipped.map(\.glyph) == ["月", "贝", "几"])
    #expect(engine.isCardExpanded == true)
}

@Test("原地五笔跟打全生命周期：自动展开、纠错提示、敲完上屏并记录掌握度")
func inlineWubiPracticeLifecycleCommitsAndTracksMastery() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    for ch in "zhao" {
        engine.handleLetter(ch)
    }
    #expect(engine.highlightedEntry?.char == "照")
    #expect(engine.isCardExpanded == false)

    #expect(engine.togglePracticeMode() == .updated)
    #expect(engine.isCardExpanded == true)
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
    #expect(engine.isCardExpanded == false)
    #expect(engine.masteryRecord(for: "照") == MasteryRecord(seenCount: 1, practicedCount: 1))
}

@Test("五笔五区映射完整覆盖 25 键并正确计算区内位号")
func wubiZoneMappingAndPositionLabels() {
    let allKeys = WubiZone.allCases.flatMap(\.keys)
    #expect(Set(allKeys).count == 25)

    #expect(WubiKeyStep(key: "G", root: "一").zonePositionLabel == "横1")
    #expect(WubiKeyStep(key: "J", root: "日").zonePositionLabel == "竖2")
    #expect(WubiKeyStep(key: "I", root: "氵").zonePositionLabel == "捺3")
    #expect(WubiKeyStep(key: "O", root: "灬").zonePositionLabel == "捺4")
    #expect(WubiKeyStep(key: "V", root: "刀").zonePositionLabel == "折3")
}

@Test("Make Me a Hanzi 矢量笔画演示库加载正确且笔画索引不越界")
func bundledStrokeDemoDataIsValid() {
    let store = StrokeDataStore.loadBundledDemo()
    #expect(store.count == 5)

    for char in ["字", "照", "沐", "赢", "骨"] {
        guard let data = store[char] else {
            Issue.record("Missing stroke data for \(char)")
            continue
        }
        #expect(!data.strokes.isEmpty)
        for group in data.stepStrokeGroups + data.skippedStrokeGroups {
            for idx in group.indices {
                #expect(idx >= 0 && idx < data.strokes.count)
            }
        }
    }

    #expect(store["赢"]?.skippedStrokeGroups.count == 3)
}

@Test("全量 TSV 词典合并加载且保留精选拆字说明优先")
func fullTSVDictionaryLoadsAndPreservesCuratedEntries() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.allEntries.count >= 20_000)

    let zhong = engine.lookup(query: "zhong").first
    #expect(zhong?.char == "中")
    #expect(zhong?.wubiFull == "khk")

    let guo = engine.lookup(query: "guo").first(where: { $0.char == "国" })
    #expect(guo?.char == "国")
    #expect(guo?.wubiFull == "lgyi")

    let ying = engine.lookup(query: "ying").first
    #expect(ying?.char == "赢")
    #expect(ying?.skipped.map(\.glyph) == ["月", "贝", "几"])

    let jiu = engine.lookup(query: "jiu").first(where: { $0.char == "旧" })
    #expect(jiu?.wubiFull == "hjg")
    #expect(jiu?.wubiShort == "hj")

    let jiu2 = engine.lookup(query: "jiu").first(where: { $0.char == "就" })
    #expect(jiu2?.wubiFull == "yidy")
    #expect(jiu2?.wubiShort == "yi")
}

@Test("拆字卡展开、切字、跟打重播与按键收口均统一触发内联拆字动效")
func breakdownMotionTriggersOnExpandSwitchAndReplay() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.breakdownMotionStart == .distantPast)

    for ch in "zhao" { engine.handleLetter(ch) }
    #expect(engine.isCardExpanded == false)
    #expect(engine.breakdownMotionStart == .distantPast)

    // 从折叠态直接 Tab 进跟打同样触发动效
    engine.togglePracticeMode()
    #expect(engine.isCardExpanded == true)
    let afterTabExpand = engine.breakdownMotionStart
    #expect(afterTabExpand > .distantPast)

    // 跟打过程中敲五笔字母立刻收口让位给实时按键高亮
    engine.handleLetter("j")
    #expect(engine.breakdownMotionStart == .distantPast)

    // 跟打中途按 = 或点大字仍可重播，且不丢失已敲进度
    engine.replayBreakdownAnimation()
    #expect(engine.breakdownMotionStart > .distantPast)
    if case .wubiPractice(_, let typed, _) = engine.mode {
        #expect(typed == "j")
    } else {
        Issue.record("Expected to remain in wubiPractice with typed progress preserved")
    }
}

@Test("纯 Swift 拼音切分器与高频词组整句连打、逐段上屏")
func phraseAndSentenceCompositionAndPartialCommit() throws {
    let seg1 = PinyinSegmenter.segment("shurufa").map(\.text)
    #expect(seg1 == ["shu", "ru", "fa"])

    let seg2 = PinyinSegmenter.segment("jintiantianqi").map(\.text)
    #expect(seg2 == ["jin", "tian", "tian", "qi"])

    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.phraseDictionary.phraseCount >= 40_000)

    for ch in "shurufa" { engine.handleLetter(ch) }
    #expect(engine.candidateItems.first?.text == "输入法")
    #expect(engine.candidateItems.first?.entries.count == 3)
    #expect(engine.formattedPreedit == "shu'ru'fa")

    // 词组拆字聚焦切换
    engine.setCardExpanded(true)
    engine.selectFocusedChar(at: 2)
    #expect(engine.highlightedEntry?.char == "法")

    // 整句连打 + 逐段选词保留剩余拼音
    engine.handleEscape()
    engine.handleEscape()
    for ch in "jintiantianqi" { engine.handleLetter(ch) }
    #expect(engine.candidateItems.first?.text == "今天天气")

    if let prefixIdx = engine.candidateItems.firstIndex(where: { $0.text == "今天" }) {
        let action = engine.commitCandidate(at: prefixIdx)
        #expect(action == .partialCommitted(text: "今天"))
        #expect(engine.buffer == "tianqi")
        #expect(engine.candidateItems.first?.text == "天气")
    } else {
        Issue.record("Expected prefix phrase candidate 「今天」 for jintiantianqi")
    }
}

@Test("Shift 三态方案切换：拼音 -> 98五笔 -> 英文 -> 拼音，各模式独立互不干扰")
func shiftThreeStateSchemeCyclingAndIsolation() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.inputScheme == .pinyin)

    // 1. 纯拼音模式：打 ziji 出「自己」，不混入五笔候选
    let pyZiji = engine.lookupCandidates(query: "ziji")
    #expect(pyZiji.first?.text == "自己")
    #expect(pyZiji.allSatisfy { $0.source != .wubiExact })

    // 输入中途按 Shift 切换：保留并上屏当前原始字母，切入 98 五笔模式
    for ch in "abc" { engine.handleLetter(ch) }
    let toWubi = engine.cycleInputScheme()
    #expect(toWubi.newScheme == .wubi)
    #expect(toWubi.committedRawBuffer == "abc")
    #expect(engine.buffer == "")

    // 2. 纯 98 五笔模式：一级简码直出（g -> 一, r -> 的）+ 四码单字（jvko -> 照）+ 四码词组（thnn -> 自己）
    #expect(engine.lookupCandidates(query: "g").first?.text == "一")
    #expect(engine.lookupCandidates(query: "r").first?.text == "的")
    #expect(engine.lookupCandidates(query: "jvko").first?.text == "照")
    #expect(engine.lookupCandidates(query: "hjg").first?.text == "旧")

    let thnn = engine.lookupCandidates(query: "thnn")
    #expect(thnn.first?.text == "自己")
    #expect(thnn.first?.wubiPhraseFormula == "TH·NN")
    if let jiaoIdx = thnn.firstIndex(where: { $0.text == "臫" }) {
        #expect(jiaoIdx > 0)
    }

    let ltif = engine.lookupCandidates(query: "ltif")
    #expect(ltif.contains(where: { $0.text == "输入法" && $0.wubiPhraseFormula == "L·T·IF" }))

    let watc = engine.lookupCandidates(query: "watc")
    #expect(watc.contains(where: { $0.text == "人工智能" && $0.wubiPhraseFormula == "W·A·T·C" }))

    // 3. 再按 Shift 切入英文模式：拦截器直接放行
    let toEnglish = engine.cycleInputScheme()
    #expect(toEnglish.newScheme == .english)
    #expect(engine.handleLetter("a") == .ignored)
    #expect(engine.buffer == "")

    // 4. 再按 Shift 回到拼音模式
    let backToPinyin = engine.cycleInputScheme()
    #expect(backToPinyin.newScheme == .pinyin)
}

@Test("同音字候选分页与当前页数字选字：ji 可翻页找到「己」，ziji 直接出「自己」")
func candidatePaginationFindsHomophonesAndCommitsCurrentPage() throws {
    let engine = try ZiguEngine.loadBundledDefault()

    for ch in "ziji" { engine.handleLetter(ch) }
    #expect(engine.candidateItems.first?.text == "自己")

    engine.handleEscape()
    for ch in "ji" { engine.handleLetter(ch) }
    #expect(engine.totalPages >= 3)
    #expect(engine.currentPage == 0)
    #expect(engine.currentPageCandidates.count == ZiguEngine.pageSize)

    guard let jiIdx = engine.candidateItems.firstIndex(where: { $0.text == "己" }) else {
        Issue.record("Expected 「己」 in candidates for ji")
        return
    }
    let targetPage = jiIdx / ZiguEngine.pageSize
    let pageOffset = jiIdx % ZiguEngine.pageSize

    for _ in 0..<targetPage {
        #expect(engine.nextPage() == .updated)
    }
    #expect(engine.currentPage == targetPage)
    #expect(engine.currentPageCandidates[pageOffset].item.text == "己")

    if targetPage > 0 {
        #expect(engine.previousPage() == .updated)
        #expect(engine.currentPage == targetPage - 1)
        #expect(engine.nextPage() == .updated)
    }

    let action = engine.commitCandidateOnCurrentPage(at: pageOffset)
    #expect(action == .committed(text: "己", practiced: false))
}

@Test("98 五笔一级简码严格唯一（恰好 25 键一一对应，不把键名字或二级简码误标为一级）")
func levelOneShortCodesAreStrictlyUnique25() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    let l1Entries = engine.allEntries.filter { $0.wubiShort?.count == 1 }
    #expect(l1Entries.count == 25)

    let l1ByKey = Dictionary(uniqueKeysWithValues: l1Entries.map { ($0.wubiShort!, $0.char) })
    #expect(l1ByKey.count == 25)
    #expect(l1ByKey["g"] == "一")
    #expect(l1ByKey["f"] == "地")
    #expect(l1ByKey["w"] == "人")
    #expect(l1ByKey["b"] == "了")
    #expect(l1ByKey["i"] == "不")
    #expect(l1ByKey["u"] == "产")
    #expect(l1ByKey["n"] == "民")
    #expect(l1ByKey["q"] == "我")
    #expect(l1ByKey["r"] == "的")

    let byChar = Dictionary(uniqueKeysWithValues: engine.allEntries.map { ($0.char, $0) })
    #expect(byChar["天"]?.wubiShort == "gd")
    #expect(byChar["来"]?.wubiShort == "gu")
    #expect(byChar["个"]?.wubiShort == "wh")
    #expect(byChar["子"]?.wubiShort == "bb")
    #expect(byChar["王"]?.wubiShort == "ggg")
    #expect(byChar["金"]?.wubiShort == "qqq")
}
