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

@Test("透明原理解释模式：25 键原理完备、任意多字词均可练块并展示同区 5 键对照")
func transparentGuidanceExplainsSplitAndZoneContrastForAllWords() throws {
    #expect(WubiKeyGuide98.allKeys.count == 25)
    #expect(WubiKeyGuide98.zoneContrastStrip(highlighting: "S") == "一G · 土F · 大D · [木S] · 工A")
    #expect(WubiKeyGuide98.zoneContrastStrip(highlighting: "W") == "禾T · 白R · 月E · [人W] · 金Q")

    let engine = try ZiguEngine.loadBundledDefault()
    #expect(engine.transparentGuidanceMode == true)

    // 1. 非 10 根词汇「木头」同样生成练块计划，且直接给出拆字原理与横区 5 键对照
    for ch in "mutou" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "木头")
    #expect(engine.recommendedChunkPlan?.chunkText == "木头")
    #expect(engine.togglePracticeMode() == .updated)

    let presMu = engine.currentHintPresentation
    #expect(presMu?.aidLevel == .key)
    #expect(presMu?.revealedKey == "S")
    #expect(presMu?.headline.contains("二字词各取前2码") == true)
    #expect(presMu?.subline?.contains("木") == true)
    #expect(presMu?.zoneContrast == "一G · 土F · 大D · [木S] · 工A")

    // 退出回到浏览并测试三字词「输入法」也能无缝练块并整句提交
    engine.cancelComposition()
    for ch in "shurufa" { engine.handleLetter(ch) }
    #expect(engine.selectedCandidateItem?.text == "输入法")
    #expect(engine.recommendedChunkPlan?.chunkText == "输入法")
    #expect(engine.togglePracticeMode() == .updated)
    let presShu = engine.currentHintPresentation
    #expect(presShu?.aidLevel == .key)
    #expect(presShu?.headline.contains("三字词取 1+1+2") == true)
    #expect(presShu?.zoneContrast == "目H · 日J · 口K · [田L] · 山M")

    #expect(engine.handleLetter("l") == .updated)
    #expect(engine.handleLetter("t") == .updated)
    #expect(engine.handleLetter("i") == .updated)
    #expect(engine.handleLetter("f") == .committed(text: "输入法", practiced: true))
}
