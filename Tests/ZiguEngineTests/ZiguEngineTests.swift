import Foundation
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
    guard case .wubiPractice(_, let target, let typed, _) = engine.mode else {
        Issue.record("Expected wubiPractice mode")
        return
    }
    #expect(target.char == "照")
    #expect(typed == "")

    // 敲错键不推进进度，并记录错误按键提示
    #expect(engine.handleLetter("a") == .updated)
    if case .wubiPractice(_, _, let afterWrong, let mismatch) = engine.mode {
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
    if case .wubiPractice(_, _, let typed, _) = engine.mode {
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

@Test("Shift 中英两态切换 + 中文态五笔拼音混输：纯五笔直出第 1、重码时拼音第 1 五笔紧跟第 2")
func shiftTwoStateToggleAndMixedWubiPinyinInput() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.inputScheme == .pinyin)
    #expect(engine.inputScheme.shortLabel == "中")

    // 1. 中文混输态：直接打拼音出拼音，直接打五笔出五笔（无需切模式）
    let pyZiji = engine.lookupCandidates(query: "ziji")
    #expect(pyZiji.first?.text == "自己")
    #expect(pyZiji.first?.source == .pinyinPhrase)

    // 纯五笔一级简码直出第 1（g -> 一, r -> 的, q -> 我）
    #expect(engine.lookupCandidates(query: "g").first?.text == "一")
    #expect(engine.lookupCandidates(query: "g").first?.source == .wubiExact)
    #expect(engine.lookupCandidates(query: "r").first?.text == "的")
    #expect(engine.lookupCandidates(query: "q").first?.text == "我")

    // 纯五笔 3~4 码单字与四码词组直出第 1
    #expect(engine.lookupCandidates(query: "jvko").first?.text == "照")
    #expect(engine.lookupCandidates(query: "hjg").first?.text == "旧")
    #expect(engine.lookupCandidates(query: "trwu").first?.text == "我们")
    #expect(engine.lookupCandidates(query: "wygd").first?.text == "今天")

    let thnn = engine.lookupCandidates(query: "thnn")
    #expect(thnn.first?.text == "自己")
    #expect(thnn.first?.wubiPhraseFormula == "TH·NN")

    let ltif = engine.lookupCandidates(query: "ltif")
    #expect(ltif.contains(where: { $0.text == "输入法" && $0.wubiPhraseFormula == "L·T·IF" }))

    let watc = engine.lookupCandidates(query: "watc")
    #expect(watc.contains(where: { $0.text == "人工智能" && $0.wubiPhraseFormula == "W·A·T·C" }))

    // 既像拼音又像五笔（wu = 拼音 wu / 五笔二级简码「们」）：拼音第 1，五笔「们」紧跟前 3 位
    let wu = engine.lookupCandidates(query: "wu")
    #expect(wu.first?.source == .pinyinSingle)
    #expect(wu.prefix(3).contains(where: { $0.text == "们" && $0.source == .wubiExact }))

    // 2. 单按 Shift 切入英文模式：保留原字母并放行按键
    for ch in "abc" { engine.handleLetter(ch) }
    let toEnglish = engine.cycleInputScheme()
    #expect(toEnglish.newScheme == .english)
    #expect(toEnglish.committedRawBuffer == "abc")
    #expect(engine.handleLetter("a") == .ignored)
    #expect(engine.buffer == "")

    // 3. 再按 Shift 直接回到中文混输模式（两态往返）
    let backToChinese = engine.cycleInputScheme()
    #expect(backToChinese.newScheme == .pinyin)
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

@Test("98 五笔二级简码运行时严格唯一，精选词库不再制造重码冲突")
func levelTwoShortCodesAreStrictlyUnique() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    let l2Entries = engine.allEntries.filter { $0.wubiShort?.count == 2 }
    var grouped: [String: [String]] = [:]
    for entry in l2Entries {
        grouped[entry.wubiShort!, default: []].append(entry.char)
    }
    let collisions = grouped.filter { $0.value.count > 1 }
    #expect(collisions.isEmpty)
    #expect(grouped.count >= 600)

    let byChar = Dictionary(uniqueKeysWithValues: engine.allEntries.map { ($0.char, $0) })
    #expect(byChar["想"]?.wubiShort == "shn")
    #expect(byChar["忘"]?.wubiShort == "ynn")
    #expect(byChar["笔"]?.wubiShort == nil)
}

@Test("审核教学表 10 个核心字根与 111 可调度槽位全部与运行时引擎一致")
func teachingCatalogIsVerifiedAgainstLiveEngine() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    let catalog = engine.teachingCatalog
    #expect(catalog.roots.count == 10)
    let schedulable = catalog.slots.filter(\.schedulable)
    #expect(schedulable.count == 111)

    let byChar = Dictionary(uniqueKeysWithValues: engine.allEntries.map { ($0.char, $0) })
    for slot in schedulable {
        guard let entry = byChar[slot.char] else {
            Issue.record("Missing char \(slot.char) in engine")
            continue
        }
        let codeChars = Array(entry.wubiFull.uppercased())
        #expect(slot.stepOffset < codeChars.count)
        #expect(String(codeChars[slot.stepOffset]) == slot.key)
        #expect(entry.steps[slot.stepOffset].root == slot.rootGlyph)
        #expect(!entry.steps[slot.stepOffset].isRecognitionCode)
    }
}

@Test("整句练块提交契约：练完或按空格跳过均按原序提交整句，绝不丢字")
func wholeSentenceChunkPracticeCommitsFullSentenceInOrder() throws {
    let engine = try ZiguEngine.loadBundledDefault()

    // 1. 练到一半按空格跳过：今天天气 -> Tab -> Space 必须提交「今天天气」而不是「气」
    for ch in "jintiantianqi" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "今天天气")
    #expect(engine.selectedCandidateItem?.spans.count == 2)

    #expect(engine.togglePracticeMode() == .updated)
    guard case .chunkPractice(let s1) = engine.mode else {
        Issue.record("Expected chunkPractice for 今天天气")
        return
    }
    #expect(s1.plan.chunkText == "今天")
    #expect(engine.commitSelected() == .committed(text: "今天天气", practiced: false))
    #expect(engine.buffer == "")
    #expect(engine.mode == .pinyin)

    // 2. 整句连打「今天全部完成」：DP 保留 3 个双字块，练完焦点块四码后整句一次上屏
    for ch in "jintianquanbuwancheng" { engine.handleLetter(ch) }
    guard let sentence = engine.selectedCandidateItem else {
        Issue.record("Expected sentence candidate")
        return
    }
    #expect(sentence.text == "今天全部完成")
    #expect(sentence.spans.map(\.range) == [0..<2, 2..<4, 4..<6])

    // 手动选「全部」作为练块，打完 WGUK 后必须整句提交「今天全部完成」
    #expect(engine.selectPracticeSpan(ChunkSpan(range: 2..<4, isDictionaryWord: true)) == .updated)
    #expect(engine.togglePracticeMode() == .updated)
    guard case .chunkPractice(let s2) = engine.mode else {
        Issue.record("Expected chunkPractice for 全部")
        return
    }
    #expect(s2.plan.chunkText == "全部")
    #expect(engine.handleLetter("w") == .updated)
    #expect(engine.handleLetter("g") == .updated)
    #expect(engine.handleLetter("u") == .updated)
    #expect(engine.handleLetter("k") == .committed(text: "今天全部完成", practiced: true))
    #expect(engine.mode == .pinyin)
    #expect(engine.buffer == "")
}

@Test("冷启动核心迁移链路 今 → 全 → 认：双账本分离、防泄题与跨天掌握")
func coldStartTransferChainJinToQuanToRen() throws {
    var now = Date(timeIntervalSince1970: 1_760_000_000)
    let engine = try ZiguEngine.loadBundledDefault(clock: { now })
    engine.transparentGuidanceMode = false

    // Day 1: 练「今天」首次认识「人(W)」
    for ch in "jintian" { engine.handleLetter(ch) }
    #expect(engine.togglePracticeMode() == .updated)
    guard case .chunkPractice(let day1Session) = engine.mode else {
        Issue.record("Expected chunkPractice")
        return
    }
    #expect(day1Session.plan.focus == 0)
    #expect(day1Session.plan.focusSlot.rootID == "wb98.ren")
    #expect(engine.handleLetter("w") == .updated)
    #expect(engine.handleLetter("y") == .updated)
    #expect(engine.handleLetter("g") == .updated)
    #expect(engine.handleLetter("d") == .committed(text: "今天", practiced: true))

    #expect(engine.learningHistory.radicals["wb98.ren"]?.isTaught == true)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.independent.isEmpty == true)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.stage == .familiar)

    // Day 2 (+24h): 遇到新词「全部」-> 焦点格「全@0」必须以回忆态无提示起手（绝不泄题）
    now = now.addingTimeInterval(86_400 + 60)
    for ch in "quanbu" { engine.handleLetter(ch) }
    #expect(engine.recommendedChunkPlan?.isTransferOpportunity == true)
    #expect(engine.recommendedChunkPlan?.focus == 0)
    #expect(engine.togglePracticeMode() == .updated)

    let presQuan = engine.currentHintPresentation
    #expect(presQuan?.stage == .recall)
    #expect(presQuan?.aidLevel == AidLevel.none)
    #expect(presQuan?.revealedKey == nil)
    #expect(presQuan?.revealedZone == nil)
    #expect(presQuan?.revealedRoot == nil)
    #expect(presQuan?.keyboardCue == .hidden)

    // 独立首键命中 W -> 记录第 1 次跨字独立成功 + 生成迁移回指
    #expect(engine.handleLetter("w") == .updated)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.independent.count == 1)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.stage == .recall)
    #expect(engine.currentHintPresentation?.analogyNote?.contains("今") == true)
    #expect(engine.handleLetter("g") == .updated)
    #expect(engine.handleLetter("u") == .updated)
    #expect(engine.handleLetter("k") == .committed(text: "全部", practiced: true))

    // Day 3 (+24h): 遇到新词「认识」-> 「认@1(W)」换位迁移，得分 7，答对后晋升 mastered
    now = now.addingTimeInterval(86_400 + 60)
    for ch in "renshi" { engine.handleLetter(ch) }
    #expect(engine.recommendedChunkPlan?.isTransferOpportunity == true)
    #expect(engine.recommendedChunkPlan?.focus == 1)
    #expect(engine.recommendedChunkPlan?.score == 7)
    #expect(engine.togglePracticeMode() == .updated)

    // 第 0 格「认@0 = Y」非焦点格直接给提示，打对 Y 后进入第 1 格「认@1 = W」无提示回忆
    #expect(engine.handleLetter("y") == .updated)
    let presRenSlot1 = engine.currentHintPresentation
    #expect(presRenSlot1?.aidLevel == AidLevel.none)
    #expect(presRenSlot1?.revealedKey == nil)
    #expect(engine.handleLetter("w") == .updated)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.independent.count == 2)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.shiftedIndependentCount == 1)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.stage == .mastered)
    #expect(engine.handleLetter("y") == .updated)
    #expect(engine.handleLetter("k") == .committed(text: "认识", practiced: true))
}

@Test("错键分区诊断、假时钟阶梯提示与本地持久化往返")
func wrongKeyDiagnosisTimedAidAndStorePersistence() throws {
    var now = Date(timeIntervalSince1970: 1_760_100_000)
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("zigu-test-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: tempURL) }

    let store = LearningStore(fileURL: tempURL)
    let engine = try ZiguEngine.loadBundledDefault(learningStore: store, clock: { now })
    engine.transparentGuidanceMode = false

    // 1. Z 不得静默归入横区
    #expect(WubiZone.zoneIfValid(for: "Z") == nil)

    // 2. 同区按偏 vs 跨区分错诊断
    let slotW = PracticeSlot(
        charOffset: 0, stepOffset: 0, char: "今", key: "W",
        role: .radical, rootID: "wb98.ren", rootGlyph: "人",
        carrierID: 1, positionPhrase: "上面", isSchedulable: true
    )
    let sameZone = LearningPolicy.diagnoseWrongKey(pressed: "E", slot: slotW, catalog: engine.teachingCatalog)
    #expect(sameZone.sameZone == true)
    #expect(sameZone.message.contains("往左"))

    let crossZone = LearningPolicy.diagnoseWrongKey(pressed: "D", slot: slotW, catalog: engine.teachingCatalog)
    #expect(crossZone.sameZone == false)
    #expect(crossZone.message.contains("撇"))

    // 3. 假时钟测试回忆态阶梯提示（1500 / 2500 / 3800 ms）+ 过期回调过滤
    for ch in "jintian" { engine.handleLetter(ch) }
    engine.togglePracticeMode()
    engine.handleLetter("w")
    engine.handleLetter("y")
    engine.handleLetter("g")
    engine.handleLetter("d")

    now = now.addingTimeInterval(86_400 + 60)
    for ch in "quanbu" { engine.handleLetter(ch) }
    engine.togglePracticeMode()
    guard case .chunkPractice(let session) = engine.mode else {
        Issue.record("Expected chunkPractice")
        return
    }
    #expect(engine.currentHintPresentation?.aidLevel == AidLevel.none)

    // 1499ms 仍无提示
    now = now.addingTimeInterval(1.499)
    #expect(engine.tickHintElapsed(sessionID: session.sessionID, slotIndex: 0, revision: session.slotRevision) == .ignored)
    #expect(engine.currentHintPresentation?.aidLevel == AidLevel.none)

    // 过期 revision 被拒绝
    now = now.addingTimeInterval(0.010)
    #expect(engine.tickHintElapsed(sessionID: session.sessionID, slotIndex: 0, revision: 999) == .ignored)

    // 1509ms 升级到 .root
    #expect(engine.tickHintElapsed(sessionID: session.sessionID, slotIndex: 0, revision: session.slotRevision) == .updated)
    #expect(engine.currentHintPresentation?.aidLevel == .root)
    #expect(engine.currentHintPresentation?.revealedRoot == "人")
    #expect(engine.currentHintPresentation?.revealedKey == nil)

    // 2509ms 升级到 .zone
    now = now.addingTimeInterval(1.0)
    #expect(engine.tickHintElapsed(sessionID: session.sessionID, slotIndex: 0, revision: session.slotRevision) == .updated)
    #expect(engine.currentHintPresentation?.aidLevel == .zone)
    #expect(engine.currentHintPresentation?.revealedZone == .pie)

    // 3809ms 升级到 .key
    now = now.addingTimeInterval(1.3)
    #expect(engine.tickHintElapsed(sessionID: session.sessionID, slotIndex: 0, revision: session.slotRevision) == .updated)
    #expect(engine.currentHintPresentation?.aidLevel == .key)
    #expect(engine.currentHintPresentation?.revealedKey == "W")

    // 4. 持久化往返验证
    engine.saveLearningHistoryImmediately()
    let reloaded = store.load()
    #expect(reloaded.radicals["wb98.ren"]?.isTaught == true)
    #expect(reloaded.completeCommitCount == 1)
}

@Test("v1.2 诚实数据契约：我=TRNY、我们=TRWU(门U非立)、未审核字绝不伪造部件、冲突字不调度")
func v12TruthfulEvidenceAnd98GoldenFacts() throws {
    #expect(WubiKeyGuide98.allKeys.count == 25)

    // 98 五笔易混键位归属核对（避免 86 版混入）
    #expect(WubiKeyGuide98.rationale(for: "E")?.familyLabel.contains("力") == true)
    #expect(WubiKeyGuide98.rationale(for: "O")?.familyLabel.contains("广") == true)
    #expect(WubiKeyGuide98.rationale(for: "B")?.familyLabel.contains("乃") == true)
    #expect(WubiKeyGuide98.rationale(for: "E")?.familyLabel.contains("臼") == true)

    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.transparentGuidanceMode == true)

    // 1. 「我」98 全码必须是 TRNY、一级简码 Q；不再在 divergentChars 黑名单中
    let wo = engine.entry(for: "我")
    #expect(wo?.wubiFull == "trny")
    #expect(wo?.wubiShort == "q")
    #expect(!engine.teachingCatalog.divergentChars.contains("我"))

    // 2. 「我们」：词码 TRWU，第 4 槽「们@1」必须是 .verified(rootGlyph: "门")，绝不是键名「立」
    for ch in "women" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "我们")
    #expect(engine.recommendedChunkPlan?.chunkCode == "trwu")
    let womenSlots = engine.recommendedChunkPlan?.slots ?? []
    #expect(womenSlots.count == 4)
    #expect(womenSlots[0].evidence.verifiedRootGlyph == "丿")
    #expect(womenSlots[1].evidence.verifiedRootGlyph == "扌")
    #expect(womenSlots[2].evidence.verifiedRootGlyph == "亻")
    #expect(womenSlots[3].evidence.verifiedRootGlyph == "门")
    #expect(womenSlots[3].rootGlyph != "立")

    // 3. 问@0=门、他@1=也、立@0=立
    #expect(engine.teachingCatalog.slotEntry(char: "问", stepOffset: 0, expectedKey: "U")?.rootGlyph == "门")
    #expect(engine.teachingCatalog.slotEntry(char: "他", stepOffset: 1, expectedKey: "B")?.rootGlyph == "也")
    #expect(engine.teachingCatalog.slotEntry(char: "立", stepOffset: 0, expectedKey: "U")?.rootGlyph == "立")

    // 4. 练块减法交互：默认隐藏迷你键盘且不输出 5 键对照条；按 ↓ 展开键盘，再按 ↓ 收起
    #expect(engine.togglePracticeMode() == .updated)
    let presWo = engine.currentHintPresentation
    #expect(presWo?.aidLevel == .key)
    #expect(presWo?.revealedKey == "T")
    #expect(presWo?.zoneContrast == nil)
    #expect(presWo?.keyboardCue == .hidden)

    #expect(engine.requestHintStep() == .updated)
    if case .key(let key, _, _) = engine.currentHintPresentation?.keyboardCue {
        #expect(key == "T")
    } else {
        Issue.record("Expected keyboardCue .key(\"T\") after pressing ↓")
    }
    #expect(engine.requestHintStep() == .updated)
    #expect(engine.currentHintPresentation?.keyboardCue == .hidden)

    // 5. 未审核生僻词（如「柠檬」）：所有槽位必须是 .codeOnly，绝不伪造部件名，且场景 A 不强行拼假事实
    engine.cancelComposition()
    for ch in "ningmeng" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "柠檬")
    if let plan = engine.recommendedChunkPlan {
        let slot0 = plan.slots[0]
        #expect(slot0.evidence == .codeOnly)
        #expect(slot0.rootGlyph == nil)
        #expect(engine.togglePracticeMode() == .updated)
        let pres = engine.currentHintPresentation
        #expect(pres?.headline.contains("第1码取") == true)
        #expect(pres?.subline == nil)
    }

    // 6. 冲突字（如「今年」含 divergent「年」）绝不被调度练块
    engine.cancelComposition()
    for ch in "jinnian" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "今年")
    #expect(engine.recommendedChunkPlan == nil)
}

@Test("v1.2 跟打模式绝不把正确跟打误记为 misses 导致掌握度降级，且探索器与书签往返正常")
func v12GuidedPracticeNeverDemotesAndExplorerBookmarksRoundTrip() throws {
    let tempURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("zigu-bookmarks-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: tempURL) }

    let bookmarkStore = ExplorerBookmarkStore(fileURL: tempURL)
    let engine = try ZiguEngine.loadBundledDefault(bookmarkStore: bookmarkStore)
    #expect(engine.transparentGuidanceMode == true)

    // 连续 4 次准确跟打「今天」，字根「人」的 review.misses 必须恒为 0，绝不降级
    for _ in 0..<4 {
        for ch in "jintian" { engine.handleLetter(ch) }
        #expect(engine.togglePracticeMode() == .updated)
        #expect(engine.handleLetter("w") == .updated)
        #expect(engine.handleLetter("y") == .updated)
        #expect(engine.handleLetter("g") == .updated)
        #expect(engine.handleLetter("d") == .committed(text: "今天", practiced: true))
    }
    #expect(engine.learningHistory.radicals["wb98.ren"]?.isTaught == true)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.review.misses == 0)
    #expect(engine.learningHistory.radicals["wb98.ren"]?.stage == .familiar)

    // 探索器首批 7 组对照课 & 跨进程书签持久化往返
    #expect(ExplorerCatalog.lessons.count == 7)
    #expect(ExplorerCatalog.lesson(matching: "我")?.id == "wo-vs-zhao")
    #expect(ExplorerCatalog.lesson(matching: "闻")?.id == "men-wen-jian")

    #expect(engine.isBookmarked("我") == false)
    engine.toggleBookmark(for: "我")
    engine.toggleBookmark(for: "们")
    #expect(engine.bookmarkedChars == ["们", "我"])

    let reloadedEngine = try ZiguEngine.loadBundledDefault(bookmarkStore: bookmarkStore)
    #expect(reloadedEngine.bookmarkedChars == ["们", "我"])
    reloadedEngine.toggleBookmark(for: "们")
    #expect(reloadedEngine.bookmarkedChars == ["我"])
}

@Test("统一面板状态契约：默认永远收起（我的/后天/赢行为一致），Tab 只展开收起拆字卡不劫持键盘进跟打")
func unifiedPanelAlwaysCollapsedAndTabNeverHijacksIntoPractice() throws {
    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.autoExpandTricky == false)

    // 1. 「我的」「后天」「赢」默认全部保持收起，绝不因途经易忘字随机弹出拆字卡
    for sample in ["wode", "houtian", "ying"] {
        engine.cancelComposition()
        for ch in sample { engine.handleLetter(ch) }
        #expect(engine.isCardExpanded == false)
        #expect(engine.mode == .pinyin)
    }

    // 2. Tab 统一只展开/收起拆字卡，绝不进入 .chunkPractice 或 .wubiPractice
    engine.cancelComposition()
    for ch in "wode" { engine.handleLetter(ch) }
    #expect(engine.handleTabToggleCard() == .updated)
    #expect(engine.isCardExpanded == true)
    #expect(engine.mode == .pinyin)

    // 3. 只有显式点击「跟打」按钮（togglePracticeMode）才进入五笔输入态；再按 Tab 可退出
    #expect(engine.togglePracticeMode() == .updated)
    if case .chunkPractice = engine.mode {
        // ok
    } else {
        Issue.record("Expected chunkPractice after explicit manual practice button")
    }
    #expect(engine.handleTabToggleCard() == .updated)
    #expect(engine.mode == .pinyin)
    #expect(engine.isCardExpanded == false)
}

@Test("单列拆字卡支撑契约：去重同键家族、识别码结构说明与 3500 常用字核对表")
func singleColumnBreakdownHelpersAndTaRootFix() throws {
    #expect(WubiKeyGuide98.otherFamilyGlyphs(for: "D", excluding: "大") == "三 石 古 厂")
    #expect(WubiKeyGuide98.otherFamilyGlyphs(for: "J", excluding: "日") == "早 虫 刂")

    #expect(WubiKeyGuide98.recognitionSummary(for: "G") == "左右·末横")
    #expect(WubiKeyGuide98.recognitionSummary(for: "I") == "杂合·末捺")
    #expect(WubiKeyGuide98.recognitionSummary(for: "Y") == "左右·末捺")
    #expect(WubiKeyGuide98.recognitionSummary(for: "U") == "上下·末捺")

    let engine = try ZiguEngine.loadBundledDefault()
    let ta = engine.entry(for: "她")
    #expect(ta?.isVerified == true)
    #expect(ta?.wubiFull == "vbn")
    #expect(ta?.steps.count == 3)
    #expect(ta?.steps[1].root == "也")

    let tian = engine.entry(for: "天")
    #expect(tian?.isVerified == true)
    #expect(tian?.wubiFull == "gdi")
    #expect(tian?.steps.map(\.root) == ["一", "大", "识别码"])
    #expect(tian?.steps[2].isRecognitionCode == true)

    let wo = engine.entry(for: "我")
    #expect(wo?.isVerified == true)
    #expect(wo?.steps.map(\.root) == ["丿", "扌", "㇂", "丶"])

    let men = engine.entry(for: "们")
    #expect(men?.isVerified == true)
    #expect(men?.steps.map(\.root) == ["亻", "门", "识别码"])

    let verifiedCount = engine.allEntries.filter(\.isVerified).count
    #expect(verifiedCount >= 3_300)
}

@Test("P0 回归：单字跟打保留剩余拼音缓冲、识别码与键名字门控、多音字与 nv/lv 补齐、今=WYN")
func p0PracticePreservesRemainingBufferAndVerifiedDataGate() throws {
    let engine = try ZiguEngine.loadBundledDefault()

    // 1. 单字跟打完成与跳过均不得吞掉剩余拼音（nihao -> 选「你」-> 跟打 -> 保留 hao）
    for ch in "nihao" { engine.handleLetter(ch) }
    guard let niIdx = engine.candidateItems.firstIndex(where: { $0.text == "你" && $0.consumedInputLength == 2 }) else {
        Issue.record("Expected partial single-char candidate 「你」 for nihao")
        return
    }
    engine.moveSelection(delta: niIdx)
    #expect(engine.selectedCandidateItem?.text == "你")
    #expect(engine.togglePracticeMode() == .updated)
    // 跳过提交
    #expect(engine.commitSelected() == .partialCommitted(text: "你"))
    #expect(engine.buffer == "hao")
    #expect(engine.mode == .pinyin)

    // 再次验证打完四码后同样保留剩余拼音
    engine.cancelComposition()
    for ch in "nihao" { engine.handleLetter(ch) }
    guard let niIdx2 = engine.candidateItems.firstIndex(where: { $0.text == "你" && $0.consumedInputLength == 2 }) else {
        Issue.record("Expected partial single-char candidate 「你」 for nihao")
        return
    }
    engine.moveSelection(delta: niIdx2)
    #expect(engine.togglePracticeMode() == .updated)
    let niCode = engine.entry(for: "你")!.wubiFull
    for (idx, ch) in niCode.enumerated() {
        let action = engine.handleLetter(ch)
        if idx == niCode.count - 1 {
            #expect(action == .partialCommitted(text: "你"))
        } else {
            #expect(action == .updated)
        }
    }
    #expect(engine.buffer == "hao")
    #expect(engine.mode == .pinyin)

    // 2. 全局不变量：任何字的非末位步骤不得标为识别码，且未核对字不得有任何识别码标记
    for entry in engine.allEntries {
        if !entry.isVerified {
            let hasRec = entry.steps.contains { $0.isRecognitionCode }
            #expect(!hasRec)
        } else {
            let recIndices = entry.steps.enumerated().compactMap { $0.element.isRecognitionCode ? $0.offset : nil }
            #expect(recIndices.count <= 1)
            if let only = recIndices.first {
                #expect(only == entry.steps.count - 1)
            }
        }
    }
    // 异常识别码行被拒收降级为未核对
    for badChar in ["神", "被", "即", "既", "视", "久", "礼", "独"] {
        #expect(engine.entry(for: badChar)?.isVerified == false)
    }

    // 3. 键名字「之」四连 PPPP 展示「之」而非「宀·宀·宀·宀」
    let zhi = engine.entry(for: "之")
    #expect(zhi?.isVerified == true)
    #expect(zhi?.wubiFull == "pppp")
    #expect(zhi?.steps.map(\.root) == ["之", "之", "之", "之"])
    #expect(zhi?.ruleSummary.contains("键名字") == true)

    // 4. 多音字合并保留全量读音（「会」保留 kuai）
    #expect(engine.entry(for: "会")?.pinyin.contains("kuai") == true)
    #expect(engine.lookupCandidates(query: "kuai").contains(where: { $0.text == "会" }))

    // 5. nv / lv 补齐 ü 读音
    #expect(engine.lookupCandidates(query: "nv").contains(where: { $0.text == "女" }))
    #expect(engine.lookupCandidates(query: "lv").contains(where: { $0.text == "绿" }))

    // 6. ExplorerCatalog 中「今」编码已修正为 WYN
    let jinSample = ExplorerCatalog.lessons
        .flatMap(\.samples)
        .first(where: { $0.char == "今" })
    #expect(jinSample?.code == "WYN")
}

@Test("P1 回归：词库检索不截断、连写全拼与简拼、混输排序、动态整句词码契约、聚焦选块与会话隔离")
func p1LexiconSearchRankingFocusSyncAndSessionIsolation() throws {
    let lexicon = try Lexicon.loadBundledDefault()
    let engine = ZiguEngine(lexicon: lexicon)

    // 1. 移除 wubiPhraseExactIndex 的 bucket < 10 截断：qtqt 下可找到「猎狗」「猩猩」
    let qtqt = engine.lookupCandidates(query: "qtqt")
    #expect(qtqt.contains { $0.text == "猎狗" })
    #expect(qtqt.contains { $0.text == "猩猩" })

    // 2. 连写全拼 exactByJoinedPinyin：fangan -> 方案、dangan -> 档案、tuan -> 图案、changan -> 长安
    #expect(engine.lookupCandidates(query: "fangan").contains { $0.text == "方案" })
    #expect(engine.lookupCandidates(query: "dangan").contains { $0.text == "档案" })
    #expect(engine.lookupCandidates(query: "tuan").contains { $0.text == "图案" })
    #expect(engine.lookupCandidates(query: "changan").contains { $0.text == "长安" })

    // 3. 声母简拼脱离 DP 分段数限制：sh 命中 时候 / 上海 / 生活
    let shCandidates = engine.lookupCandidates(query: "sh").map(\.text)
    #expect(shCandidates.contains("时候") || shCandidates.contains("上海") || shCandidates.contains("生活"))

    // 4. 混输排序：纯单字兜底拼凑不得压过精确五笔四码词组（aece -> 功能、wage -> 代表、ceen -> 能力）
    #expect(engine.lookupCandidates(query: "aece").first?.text == "功能")
    #expect(engine.lookupCandidates(query: "wage").first?.text == "代表")
    #expect(engine.lookupCandidates(query: "ceen").first?.text == "能力")

    // 5. 词码诚实展示契约：词库内真实四码词「自己」返回 TH·NN；动态整句「你好世界」返回 nil 并提供词块编码
    for ch in "ziji" { engine.handleLetter(ch) }
    if let ziji = engine.selectedCandidateItem {
        #expect(engine.lookupableWubiPhraseFormula(for: ziji) == "TH·NN")
    } else {
        Issue.record("Expected candidate for ziji")
    }

    engine.cancelComposition()
    for ch in "nihaoshijie" { engine.handleLetter(ch) }
    guard let sentence = engine.selectedCandidateItem, sentence.text == "你好世界" else {
        Issue.record("Expected 「你好世界」 for nihaoshijie")
        return
    }
    #expect(engine.lookupableWubiPhraseFormula(for: sentence) == nil)
    let chunkFormulas = engine.chunkWubiFormulas(for: sentence)
    #expect(chunkFormulas.map(\.text) == ["你好", "世界"])

    // 6. 多字聚焦与练块对齐：点击「你好世界」中的「界」(index 3) 后，推荐练块同步切到「世界」
    engine.setCardExpanded(true)
    #expect(engine.selectFocusedChar(at: 3) == .updated)
    #expect(engine.highlightedEntry?.char == "界")
    #expect(engine.recommendedChunkPlan?.chunkText == "世界")

    // 7. 共享 Lexicon 的多个 ZiguEngine 会话完全隔离，且 forceCommitAll 绝不遗留缓冲
    let sessionA = ZiguEngine(lexicon: lexicon)
    let sessionB = ZiguEngine(lexicon: lexicon)
    for ch in "nihao" { sessionA.handleLetter(ch) }
    #expect(sessionA.buffer == "nihao")
    #expect(sessionB.buffer == "")

    // 选部分单字「你」后调用 forceCommitAll，一次性提交全部并清空缓冲
    if let niIdx = sessionA.candidateItems.firstIndex(where: { $0.text == "你" && $0.consumedInputLength == 2 }) {
        sessionA.moveSelection(delta: niIdx)
        let committed = sessionA.forceCommitAll()
        #expect(committed == "你hao")
        #expect(sessionA.buffer == "")
        #expect(sessionA.mode == .pinyin)
    }
}
