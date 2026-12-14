import Foundation

/// 复习到期状态：支持按时间（跨日）与按完整拼音提交序号（短间隔）双重触发。
public struct ReviewSchedule: Codable, Equatable, Hashable, Sendable {
    public var dueAt: Date?
    public var dueAfterCommit: Int?
    public var lastCommit: Int?
    public var misses: Int

    public init(
        dueAt: Date? = nil,
        dueAfterCommit: Int? = nil,
        lastCommit: Int? = nil,
        misses: Int = 0
    ) {
        self.dueAt = dueAt
        self.dueAfterCommit = dueAfterCommit
        self.lastCommit = lastCommit
        self.misses = misses
    }

    public func isDue(now: Date, commitCount: Int) -> Bool {
        if let dueAt, now >= dueAt { return true }
        if let dueAfterCommit, commitCount >= dueAfterCommit { return true }
        return false
    }
}

/// 字根级掌握账本：记录用户能否在「不同未练过的汉字」中独立认出该字根并首键命中。
public struct RadicalMastery: Codable, Equatable, Hashable, Sendable {
    public var review: ReviewSchedule
    public var exposed: Set<Int>
    public var taughtOn: Int?
    public var taughtOffset: Int?
    public var independent: [Int: Date]
    public var shiftedIndependentCount: Int
    public var assisted: Int
    public var lastPracticedAt: Date?

    public init(
        review: ReviewSchedule = ReviewSchedule(),
        exposed: Set<Int> = [],
        taughtOn: Int? = nil,
        taughtOffset: Int? = nil,
        independent: [Int: Date] = [:],
        shiftedIndependentCount: Int = 0,
        assisted: Int = 0,
        lastPracticedAt: Date? = nil
    ) {
        self.review = review
        self.exposed = exposed
        self.taughtOn = taughtOn
        self.taughtOffset = taughtOffset
        self.independent = independent
        self.shiftedIndependentCount = shiftedIndependentCount
        self.assisted = assisted
        self.lastPracticedAt = lastPracticedAt
    }

    public var isTaught: Bool { taughtOn != nil }

    /// 根据真实证据推导字根所处阶段（初识 → 熟悉 → 回忆 → 掌握），连续 2 次失误自动退回 1 阶。
    public var stage: LearningStage {
        let base: LearningStage
        if !isTaught {
            base = .intro
        } else if independent.isEmpty {
            base = .familiar
        } else if hasMasteredEvidence {
            base = .mastered
        } else {
            base = .recall
        }

        if review.misses >= 2 {
            switch base {
            case .mastered: return .recall
            case .recall:   return .familiar
            case .familiar: return .intro
            case .intro:    return .intro
            }
        }
        return base
    }

    /// 掌握证据：至少 2 个不同新载字的首次独立命中，且时间间隔 >= 24 小时。
    public var hasMasteredEvidence: Bool {
        let dates = independent.values.sorted()
        guard dates.count >= 2, let first = dates.first, let last = dates.last else {
            return false
        }
        return last.timeIntervalSince(first) >= 86_400
    }
}

/// 词块级掌握账本：记录用户对该词组四键节奏的熟悉度。
public struct ChunkMastery: Codable, Equatable, Hashable, Sendable {
    public var review: ReviewSchedule
    public var started: Int
    public var completed: Int
    public var cleanDays: Set<Int>

    public init(
        review: ReviewSchedule = ReviewSchedule(),
        started: Int = 0,
        completed: Int = 0,
        cleanDays: Set<Int> = []
    ) {
        self.review = review
        self.started = started
        self.completed = completed
        self.cleanDays = cleanDays
    }

    public var stage: LearningStage {
        let base: LearningStage
        if completed == 0 {
            base = .intro
        } else if cleanDays.count >= 2 {
            base = .mastered
        } else if cleanDays.count >= 1 {
            base = .recall
        } else {
            base = .familiar
        }

        if review.misses >= 2 {
            switch base {
            case .mastered: return .recall
            case .recall:   return .familiar
            case .familiar: return .intro
            case .intro:    return .intro
            }
        }
        return base
    }
}

/// 本地持久化学习历史（绝不保存整句原文、拼音或应用窗口信息）。
public struct LearningHistory: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var completeCommitCount: Int
    public var practiceEntriesCount: Int
    public var consecutiveDismissals: Int
    public var silenceUntilCommit: Int
    public var eligibleMultiCharCommits: Int
    public var totalMultiCharCommits: Int
    public var totalOpportunities: Int
    public var independentHits: Int
    public var sameZoneMisses: Int
    public var crossZoneMisses: Int
    public var assistedAttempts: Int
    public var skippedAttempts: Int
    public var lastPracticedRootID: String?
    public var recentPracticedChunks: [String]
    public var globallyExposedChars: Set<String>
    public var radicals: [String: RadicalMastery]
    public var chunks: [String: ChunkMastery]

    public init(
        schemaVersion: Int = 1,
        completeCommitCount: Int = 0,
        practiceEntriesCount: Int = 0,
        consecutiveDismissals: Int = 0,
        silenceUntilCommit: Int = 0,
        eligibleMultiCharCommits: Int = 0,
        totalMultiCharCommits: Int = 0,
        totalOpportunities: Int = 0,
        independentHits: Int = 0,
        sameZoneMisses: Int = 0,
        crossZoneMisses: Int = 0,
        assistedAttempts: Int = 0,
        skippedAttempts: Int = 0,
        lastPracticedRootID: String? = nil,
        recentPracticedChunks: [String] = [],
        globallyExposedChars: Set<String> = [],
        radicals: [String: RadicalMastery] = [:],
        chunks: [String: ChunkMastery] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.completeCommitCount = completeCommitCount
        self.practiceEntriesCount = practiceEntriesCount
        self.consecutiveDismissals = consecutiveDismissals
        self.silenceUntilCommit = silenceUntilCommit
        self.eligibleMultiCharCommits = eligibleMultiCharCommits
        self.totalMultiCharCommits = totalMultiCharCommits
        self.totalOpportunities = totalOpportunities
        self.independentHits = independentHits
        self.sameZoneMisses = sameZoneMisses
        self.crossZoneMisses = crossZoneMisses
        self.assistedAttempts = assistedAttempts
        self.skippedAttempts = skippedAttempts
        self.lastPracticedRootID = lastPracticedRootID
        self.recentPracticedChunks = recentPracticedChunks
        self.globallyExposedChars = globallyExposedChars
        self.radicals = radicals
        self.chunks = chunks
    }

    public mutating func markCharExposed(_ char: String, catalog: TeachingCatalog) {
        globallyExposedChars.insert(char)
        if let cid = catalog.carrierID(for: char) {
            for slot in catalog.slots where slot.carrierID == cid {
                var record = radicals[slot.rootID] ?? RadicalMastery()
                record.exposed.insert(cid)
                radicals[slot.rootID] = record
            }
        }
    }

    public func taughtZones(catalog: TeachingCatalog) -> Set<WubiZone> {
        var zones = Set<WubiZone>()
        for (rootID, rec) in radicals where rec.isTaught {
            if let info = catalog.rootInfo(for: rootID) {
                zones.insert(info.wubiZone)
            }
        }
        return zones
    }
}

/// 焦点块打分公式：`S = 4T + 2R + 2C + 2N + Z + P - 3H - 2F`。
public struct FocusScore: Equatable, Hashable, Sendable {
    public var transfer: Bool = false       // T: 已学根出现在未练过的新字中
    public var rootDue: Bool = false        // R: 字根复习到期
    public var chunkDue: Bool = false       // C: 词块复习到期
    public var newRoot: Bool = false        // N: 引入新根
    public var missingZone: Bool = false    // Z: 补充尚未接触的分区
    public var movedPosition: Bool = false  // P: 已学根改变了字内码位
    public var recentChunk: Bool = false    // H: 最近 3 次提交练过相同词块
    public var recentRoot: Bool = false     // F: 刚练过该根且未到期

    public var points: Int {
        (transfer ? 4 : 0)
        + (rootDue ? 2 : 0)
        + (chunkDue ? 2 : 0)
        + (newRoot ? 2 : 0)
        + (missingZone ? 1 : 0)
        + (movedPosition ? 1 : 0)
        - (recentChunk ? 3 : 0)
        - (recentRoot ? 2 : 0)
    }

    public var hasCoreTrigger: Bool {
        transfer || rootDue || chunkDue || newRoot
    }

    public init(
        transfer: Bool = false,
        rootDue: Bool = false,
        chunkDue: Bool = false,
        newRoot: Bool = false,
        missingZone: Bool = false,
        movedPosition: Bool = false,
        recentChunk: Bool = false,
        recentRoot: Bool = false
    ) {
        self.transfer = transfer
        self.rootDue = rootDue
        self.chunkDue = chunkDue
        self.newRoot = newRoot
        self.missingZone = missingZone
        self.movedPosition = movedPosition
        self.recentChunk = recentChunk
        self.recentRoot = recentRoot
    }
}

/// 冷启动选块调度、防泄题展示、错键诊断与记账结算核心策略（纯函数，无副作用与真实时钟依赖）。
public enum LearningPolicy {
    /// 从候选词的指定块生成取码槽位列表，严格按 `SlotEvidence` 区分「冲突 / 仅编码 / 已审核」，绝不编造未审核字根。
    public static func slots(
        for span: ChunkSpan,
        in item: CandidateItem,
        catalog: TeachingCatalog
    ) -> [PracticeSlot]? {
        guard span.range.lowerBound >= 0,
              span.range.upperBound <= item.entries.count,
              span.range.count >= 2 else {
            return nil
        }
        let slice = Array(item.entries[span.range])
        guard let planSlots = WubiPhraseCodec.plan(entries: slice) else {
            return nil
        }

        return planSlots.map { pSlot in
            let entry = slice[pSlot.charOffset]
            let isDivergent = catalog.divergentChars.contains(entry.char) && entry.char != "今"
            let audited = (!isDivergent && pSlot.role == .radical)
                ? catalog.slotEntry(char: entry.char, stepOffset: pSlot.stepOffset, expectedKey: pSlot.key)
                : nil
            let evidence: SlotEvidence
            if isDivergent {
                evidence = .conflict
            } else if let audited {
                evidence = .verified(rootGlyph: audited.rootGlyph, positionPhrase: audited.positionPhrase)
            } else if entry.isVerified, pSlot.stepOffset < entry.steps.count, !entry.steps[pSlot.stepOffset].isRecognitionCode {
                evidence = .verified(rootGlyph: entry.steps[pSlot.stepOffset].root, positionPhrase: nil)
            } else {
                evidence = .codeOnly
            }
            return PracticeSlot(
                charOffset: span.range.lowerBound + pSlot.charOffset,
                stepOffset: pSlot.stepOffset,
                char: entry.char,
                key: pSlot.key,
                role: audited != nil ? .radical : pSlot.role,
                evidence: evidence,
                rootID: audited?.rootID,
                rootGlyph: evidence.verifiedRootGlyph,
                carrierID: audited?.carrierID,
                positionPhrase: audited?.positionPhrase,
                isSchedulable: audited?.schedulable ?? false
            )
        }
    }

    /// 校验候选条目是否具备完整的字符-词条对齐与可练词块（优先双字词块；若整词为 3~4 字词组也一并支持）。
    public static func eligibleTwoCharSpans(in item: CandidateItem) -> [ChunkSpan] {
        guard item.source == .pinyinSentence || item.source == .pinyinPhrase else { return [] }
        guard item.entries.map(\.char).joined() == item.text else { return [] }
        let spans = item.spans.isEmpty
            ? [ChunkSpan(range: 0..<item.entries.count, isDictionaryWord: item.entries.count >= 2)]
            : item.spans
        let twoChar = spans.filter { $0.isDictionaryWord && $0.range.count == 2 }
        if !twoChar.isEmpty { return twoChar }
        return spans.filter { $0.isDictionaryWord && $0.range.count >= 2 }
    }

    /// 在用户原句候选的合格双字词块中选出唯一最优的「焦点块 + 焦点格」。
    public static func chooseFocus(
        item: CandidateItem,
        buffer: String,
        generation: UInt64,
        history: LearningHistory,
        catalog: TeachingCatalog,
        now: Date,
        preferredSpan: ChunkSpan? = nil,
        requireScoreThreshold: Bool = true
    ) -> ChunkPracticePlan? {
        guard item.consumedInputLength == buffer.count else { return nil }
        let candidateSpans: [ChunkSpan]
        if let preferredSpan {
            candidateSpans = [preferredSpan]
        } else {
            candidateSpans = eligibleTwoCharSpans(in: item)
        }
        guard !candidateSpans.isEmpty else { return nil }

        let taughtZones = history.taughtZones(catalog: catalog)
        let shouldFavorMissingZone = (history.practiceEntriesCount > 0) && ((history.practiceEntriesCount + 1) % 4 == 0)

        struct CandidateChoice {
            let span: ChunkSpan
            let slots: [PracticeSlot]
            let focusIndex: Int
            let score: Int
            let isTransfer: Bool
            let isFirstTimeRoot: Bool
            let isNewChunk: Bool
            let missingZoneBoost: Bool
            let duePriority: TimeInterval
        }

        var best: CandidateChoice?

        for span in candidateSpans {
            guard let builtSlots = slots(for: span, in: item, catalog: catalog),
                  !builtSlots.isEmpty,
                  !builtSlots.contains(where: { $0.evidence == .conflict }) else {
                continue
            }
            let chunkText = Array(item.text)[span.range].map(String.init).joined()
            let chunkKey = chunkStorageKey(text: chunkText, slots: builtSlots)
            let chunkMastery = history.chunks[chunkKey]
            let isNewChunk = (chunkMastery?.completed ?? 0) == 0
            let chunkDue = chunkMastery?.review.isDue(now: now, commitCount: history.completeCommitCount) ?? false
            let recentChunk = history.recentPracticedChunks.suffix(3).contains(chunkKey)

            for (idx, slot) in builtSlots.enumerated() {
                guard slot.isSchedulable, let rootID = slot.rootID, let carrierID = slot.carrierID,
                      let rootInfo = catalog.rootInfo(for: rootID) else {
                    continue
                }
                let rMastery = history.radicals[rootID] ?? RadicalMastery()
                let isTaught = rMastery.isTaught
                let rootDue = isTaught && rMastery.review.isDue(now: now, commitCount: history.completeCommitCount)
                let priorKeys = builtSlots.prefix(idx).map(\.key)
                let charExposed = history.globallyExposedChars.contains(slot.char) || rMastery.exposed.contains(carrierID)

                // T: 已学根且到期 + 新词块 + 新载字 + 前面未出现同键
                let isTransfer = isTaught
                    && rootDue
                    && isNewChunk
                    && !charExposed
                    && rMastery.taughtOn != carrierID
                    && !priorKeys.contains(slot.key)

                let isMoved = isTransfer && (rMastery.taughtOffset != nil && rMastery.taughtOffset != slot.stepOffset)
                let isMissingZone = !taughtZones.contains(rootInfo.wubiZone)
                let isNewRoot = !isTaught && canIntroduceNewRoot(rootInfo: rootInfo, history: history, catalog: catalog)
                let isRecentRoot = (history.lastPracticedRootID == rootID) && !rootDue

                let scoreModel = FocusScore(
                    transfer: isTransfer,
                    rootDue: rootDue,
                    chunkDue: chunkDue,
                    newRoot: isNewRoot,
                    missingZone: isMissingZone,
                    movedPosition: isMoved,
                    recentChunk: recentChunk,
                    recentRoot: isRecentRoot
                )
                guard scoreModel.hasCoreTrigger else { continue }
                let points = scoreModel.points
                if requireScoreThreshold && points < 2 { continue }

                let dueAge: TimeInterval = {
                    if let d = rMastery.review.dueAt { return max(0, now.timeIntervalSince(d)) }
                    if let d = chunkMastery?.review.dueAt { return max(0, now.timeIntervalSince(d)) }
                    return 0
                }()

                let choice = CandidateChoice(
                    span: span,
                    slots: builtSlots,
                    focusIndex: idx,
                    score: points,
                    isTransfer: isTransfer,
                    isFirstTimeRoot: isNewRoot,
                    isNewChunk: isNewChunk,
                    missingZoneBoost: shouldFavorMissingZone && isNewRoot && isMissingZone,
                    duePriority: dueAge
                )

                if let current = best {
                    let isBetter: Bool
                    if choice.missingZoneBoost != current.missingZoneBoost {
                        isBetter = choice.missingZoneBoost
                    } else if choice.score != current.score {
                        isBetter = choice.score > current.score
                    } else if choice.duePriority != current.duePriority {
                        isBetter = choice.duePriority > current.duePriority
                    } else if choice.span.range.lowerBound != current.span.range.lowerBound {
                        isBetter = choice.span.range.lowerBound < current.span.range.lowerBound
                    } else {
                        isBetter = choice.focusIndex < current.focusIndex
                    }
                    if isBetter { best = choice }
                } else {
                    best = choice
                }
            }
        }

        // 若未命中 10 根调度分，只要允许任意词块（透明伴随模式或用户点选），取首个无编码冲突的有效词块
        if best == nil, !requireScoreThreshold {
            let fallbackChoice: (ChunkSpan, [PracticeSlot])? = candidateSpans.compactMap { span in
                guard let builtSlots = slots(for: span, in: item, catalog: catalog),
                      !builtSlots.isEmpty,
                      !builtSlots.contains(where: { $0.evidence == .conflict }) else {
                    return nil
                }
                return (span, builtSlots)
            }.first
            if let (fallbackSpan, builtSlots) = fallbackChoice {
                let focusIdx = builtSlots.firstIndex(where: \.isSchedulable) ?? 0
                let chunkText = Array(item.text)[fallbackSpan.range].map(String.init).joined()
                let chunkKey = chunkStorageKey(text: chunkText, slots: builtSlots)
                let isNewChunk = (history.chunks[chunkKey]?.completed ?? 0) == 0
                return ChunkPracticePlan(
                    item: item,
                    buffer: buffer,
                    generation: generation,
                    span: fallbackSpan,
                    slots: builtSlots,
                    focus: focusIdx,
                    score: 0,
                    isTransferOpportunity: false,
                    isFirstTimeTeachingRoot: false,
                    isNewChunk: isNewChunk
                )
            }
        }

        guard let winner = best else { return nil }
        return ChunkPracticePlan(
            item: item,
            buffer: buffer,
            generation: generation,
            span: winner.span,
            slots: winner.slots,
            focus: winner.focusIndex,
            score: winner.score,
            isTransferOpportunity: winner.isTransfer,
            isFirstTimeTeachingRoot: winner.isFirstTimeRoot,
            isNewChunk: winner.isNewChunk
        )
    }

    /// 决定某槽位刚进入时的初始帮助等级与所处阶段（核心规则：新词中的旧根直接进入回忆态！）。
    public static func initialStageAndAid(
        for slotIndex: Int,
        plan: ChunkPracticePlan,
        history: LearningHistory
    ) -> (stage: LearningStage, aid: AidLevel) {
        let isFocus = (slotIndex == plan.focus)
        let slot = plan.slots[slotIndex]
        let chunkKey = chunkStorageKey(text: plan.chunkText, slots: plan.slots)
        let chunkStage = history.chunks[chunkKey]?.stage ?? .intro

        if isFocus {
            if plan.isTransferOpportunity {
                // 新字验证旧根：即便根还在熟悉期，进入焦点格时也使用无提示回忆起点
                return (.recall, .none)
            }
            if let rootID = slot.rootID {
                let rStage = history.radicals[rootID]?.stage ?? .intro
                switch rStage {
                case .intro:    return (.intro, .zone)
                case .familiar: return (.familiar, .root)
                case .recall:   return (.recall, .none)
                case .mastered: return (.mastered, .none)
                }
            }
            return (.intro, .key)
        } else {
            // 非焦点格：初识直接给键（照打不阻塞），熟悉先藏键，回忆/掌握尝试整块自打
            switch chunkStage {
            case .intro:    return (.intro, .key)
            case .familiar: return (.familiar, .root)
            case .recall:   return (.recall, .none)
            case .mastered: return (.mastered, .none)
            }
        }
    }

    /// 根据停顿毫秒数计算当前槽位应当升级到的提示等级（单调不降）。
    public static func timedAidLevel(
        stage: LearningStage,
        elapsedMS: Int,
        currentAid: AidLevel
    ) -> AidLevel {
        let timed: AidLevel
        switch stage {
        case .intro:
            timed = (elapsedMS >= 450) ? .key : .zone
        case .familiar:
            if elapsedMS >= 1_900 {
                timed = .key
            } else if elapsedMS >= 900 {
                timed = .zone
            } else {
                timed = .root
            }
        case .recall:
            if elapsedMS >= 3_800 {
                timed = .key
            } else if elapsedMS >= 2_500 {
                timed = .zone
            } else if elapsedMS >= 1_500 {
                timed = .root
            } else {
                timed = .none
            }
        case .mastered:
            // 掌握态默认不自动揭示，仅在用户主动求助（↓）时逐层恢复
            timed = .none
        }
        return max(currentAid, timed)
    }

    /// 生成统一展示模型：透明模式直接讲清「为什么这么拆 + 为什么是这个键（同区5键对照）」；盲打模式严格按 AidLevel 逐层揭示。
    public static func presentation(
        session: ChunkSession,
        history: LearningHistory,
        catalog: TeachingCatalog,
        transparentMode: Bool = false
    ) -> HintPresentation {
        let idx = min(max(0, session.cursor), max(0, session.plan.slots.count - 1))
        let slot = session.plan.slots[idx]
        let (stage, _) = initialStageAndAid(for: idx, plan: session.plan, history: history)
        let aid: AidLevel = transparentMode ? .key : session.currentAid
        let zone = slot.zone

        let slotDisplays: [String] = session.plan.slots.enumerated().map { i, s in
            if i < idx || session.attempts[i].completed {
                return "✓"
            } else if transparentMode {
                return s.key
            } else if i == idx {
                return aid >= .key ? s.key : "□"
            } else {
                return "□"
            }
        }

        let showAnchors = !transparentMode && (stage == .intro || stage == .familiar || history.practiceEntriesCount < 5)

        let revealedRoot: String? = (aid >= .root) ? slot.evidence.verifiedRootGlyph : nil
        let revealedZone: WubiZone? = (aid >= .zone) ? zone : nil
        let revealedKey: String? = (aid >= .key) ? slot.key : nil

        let keyboardCue: KeyboardCue
        if transparentMode {
            if session.isKeyboardVisible, let zone {
                keyboardCue = .key(slot.key, zone: zone, showZoneAnchors: false)
            } else {
                keyboardCue = .hidden
            }
        } else {
            switch aid {
            case .none:
                keyboardCue = (stage == .familiar) ? .neutral(showZoneAnchors: showAnchors) : .hidden
            case .root:
                keyboardCue = .neutral(showZoneAnchors: showAnchors)
            case .zone:
                if let zone {
                    keyboardCue = .zone(zone, showZoneAnchors: showAnchors)
                } else {
                    keyboardCue = .neutral(showZoneAnchors: showAnchors)
                }
            case .key:
                if let zone {
                    keyboardCue = .key(slot.key, zone: zone, showZoneAnchors: showAnchors)
                } else {
                    keyboardCue = .neutral(showZoneAnchors: showAnchors)
                }
            }
        }

        let charTotalSteps = session.plan.item.entries.indices.contains(slot.charOffset)
            ? session.plan.item.entries[slot.charOffset].steps.count
            : 4
        let explained = WubiKeyGuide98.explainSlot(
            slot: slot,
            chunkCharCount: session.plan.span.range.count,
            charTotalSteps: charTotalSteps
        )

        let headline: String
        let subline: String?
        let zoneContrast: String?

        if aid == .none {
            let orderLabel = slot.stepOffset == 0 ? "第 1 码" : "第 2 码"
            headline = "「\(slot.char)」\(orderLabel)，试着想一下"
            subline = "按 ↓ 逐层提示 · 空格直接上屏"
            zoneContrast = nil
        } else if aid == .root {
            if let root = revealedRoot, let pos = slot.positionPhrase {
                headline = "\(slot.char)的\(pos)是「\(root)」"
            } else if let root = revealedRoot {
                headline = "「\(slot.char)」取「\(root)」"
            } else {
                headline = "「\(slot.char)」第 \(slot.stepOffset + 1) 码"
            }
            subline = nil
            zoneContrast = nil
        } else if aid == .zone {
            if let root = revealedRoot, let pos = slot.positionPhrase {
                headline = "\(slot.char)的\(pos)是「\(root)」"
            } else if let root = revealedRoot {
                headline = "「\(slot.char)」取「\(root)」"
            } else {
                headline = "「\(slot.char)」第 \(slot.stepOffset + 1) 码"
            }
            if let zone {
                subline = "\(zone.strokeSymbol) \(zone.displayName) · \(zone.directionHint)"
            } else {
                subline = nil
            }
            zoneContrast = nil
        } else {
            headline = explained.splitReason
            subline = explained.keyReason
            zoneContrast = explained.zoneContrast
        }

        return HintPresentation(
            stage: stage,
            aidLevel: aid,
            activeSlotIndex: idx,
            slotDisplays: slotDisplays,
            headline: headline,
            subline: subline,
            zoneContrast: zoneContrast,
            analogyNote: session.analogyBanner,
            wrongFeedback: session.lastWrongFeedback,
            keyboardCue: keyboardCue,
            revealedKey: revealedKey,
            revealedZone: revealedZone,
            revealedRoot: revealedRoot
        )
    }

    /// 错键诊断：区分「同区按偏」与「跨区分错」，严禁把 Z 或未知键静默归为横区。
    public static func diagnoseWrongKey(
        pressed: String,
        slot: PracticeSlot,
        catalog: TeachingCatalog
    ) -> WrongKeyFeedback {
        let upperPressed = pressed.uppercased()
        let upperExpected = slot.key.uppercased()
        let expectedZone = WubiZone.zoneIfValid(for: upperExpected)
        let pressedZone = WubiZone.zoneIfValid(for: upperPressed)

        if let expectedZone, let pressedZone, expectedZone == pressedZone {
            let expectedPos = WubiZone.position(for: upperExpected)
            let pressedPos = WubiZone.position(for: upperPressed)
            let distance = abs(expectedPos - pressedPos)
            let direction: String
            // 横/撇/折三区键位从右往左递增（G->A, T->Q, N->X）；竖/捺两区从左往右递增（H->M, Y->P）
            let goesLeft: Bool = (expectedZone == .heng || expectedZone == .pie || expectedZone == .zhe)
            if expectedPos > pressedPos {
                direction = goesLeft ? "往左" : "往右"
            } else {
                direction = goesLeft ? "往右" : "往左"
            }
            return WrongKeyFeedback(
                pressedKey: upperPressed,
                sameZone: true,
                message: "方向对了，\(direction)\(distance)格"
            )
        }

        if let rootID = slot.rootID, let info = catalog.rootInfo(for: rootID) {
            return WrongKeyFeedback(
                pressedKey: upperPressed,
                sameZone: false,
                message: info.zoneCue
            )
        }

        if let expectedZone {
            let subject = slot.evidence.verifiedRootGlyph ?? "第\(slot.stepOffset + 1)码"
            return WrongKeyFeedback(
                pressedKey: upperPressed,
                sameZone: false,
                message: "\(subject)在\(expectedZone.displayName)，看\(expectedZone.directionHint)"
            )
        }

        return WrongKeyFeedback(
            pressedKey: upperPressed,
            sameZone: false,
            message: "该键不在 25 键五笔区，请重按"
        )
    }

    /// 焦点格结算（进入即占分母，离开或答对时结算一次）。
    public static func settleFocusAttempt(
        session: inout ChunkSession,
        history: inout LearningHistory,
        catalog: TeachingCatalog,
        now: Date
    ) {
        guard !session.focusSettled else { return }
        let focusIdx = session.plan.focus
        guard session.plan.slots.indices.contains(focusIdx) else { return }
        let slot = session.plan.slots[focusIdx]
        let attempt = session.attempts[focusIdx]

        // 若尚未到达焦点格就提前退出，不计入验证机会
        guard session.cursor >= focusIdx || attempt.firstKey != nil || attempt.completed else { return }
        session.focusSettled = true

        guard let rootID = slot.rootID, let carrierID = slot.carrierID else { return }
        var record = history.radicals[rootID] ?? RadicalMastery()

        // 一旦展示过帮助或作答过，标记该字已曝光
        if attempt.aidBeforeFirst > .none || attempt.firstKey != nil || attempt.completed {
            record.exposed.insert(carrierID)
            history.globallyExposedChars.insert(slot.char)
        }

        // 透明引导模式由系统主动给出按键提示：首次跟打完成可建立教学起点，后续跟打绝不计入独立测试分母或 misses 导致降级！
        if session.isGuidedPractice {
            if !record.isTaught && attempt.completed {
                record.taughtOn = carrierID
                record.taughtOffset = slot.stepOffset
                record.review.misses = 0
                record.review.dueAt = now.addingTimeInterval(86_400)
                record.review.dueAfterCommit = history.completeCommitCount + 3
            }
            history.radicals[rootID] = record
            return
        }

        history.totalOpportunities += 1

        guard let firstKey = attempt.firstKey else {
            history.skippedAttempts += 1
            history.radicals[rootID] = record
            return
        }

        let firstCorrect = (firstKey.uppercased() == slot.key.uppercased())
        let isCleanIndependent = session.focusEligibleAtEntry
            && attempt.aidBeforeFirst == .none
            && !attempt.revisited
            && firstCorrect

        record.lastPracticedAt = now
        record.review.lastCommit = history.completeCommitCount
        history.lastPracticedRootID = rootID

        if isCleanIndependent {
            history.independentHits += 1
            record.review.misses = 0
            if record.independent[carrierID] == nil {
                record.independent[carrierID] = now
                if let taughtOffset = record.taughtOffset, taughtOffset != slot.stepOffset {
                    record.shiftedIndependentCount += 1
                }
            }
            // 首个跨字独立命中后只按时间排 24h，其后 3d、7d
            let days: Double = record.independent.count >= 3 ? 7 : (record.independent.count == 2 ? 3 : 1)
            record.review.dueAt = now.addingTimeInterval(days * 86_400)
            record.review.dueAfterCommit = nil
        } else {
            if attempt.aidBeforeFirst > .none {
                history.assistedAttempts += 1
                record.assisted += 1
            }
            if !firstCorrect {
                if let expZone = slot.zone, let preZone = WubiZone.zoneIfValid(for: firstKey), expZone == preZone {
                    history.sameZoneMisses += 1
                } else {
                    history.crossZoneMisses += 1
                }
            }

            if !record.isTaught && attempt.completed {
                // 首次讲解并跟打完成：建立教学起点，间隔 3 次完整提交或 24 小时后找新字迁移
                record.taughtOn = carrierID
                record.taughtOffset = slot.stepOffset
                record.review.misses = 0
                record.review.dueAt = now.addingTimeInterval(86_400)
                record.review.dueAfterCommit = history.completeCommitCount + 3
            } else {
                // 已学根首错或求助：隔 2 次完整提交或次日回看
                record.review.misses += 1
                record.review.dueAt = now.addingTimeInterval(86_400)
                record.review.dueAfterCommit = history.completeCommitCount + 2
            }
        }

        history.radicals[rootID] = record
    }

    /// 答对焦点格后生成极简迁移类比回指（仅在跨字成功时生成，绝不泄露下一格答案）。
    public static func makeTransferAnalogy(
        slot: PracticeSlot,
        history: LearningHistory,
        catalog: TeachingCatalog
    ) -> String? {
        guard let rootID = slot.rootID,
              let rootGlyph = slot.rootGlyph,
              let taughtID = history.radicals[rootID]?.taughtOn,
              let taughtChar = catalog.carrierChar(for: taughtID),
              taughtChar != slot.char else {
            return nil
        }
        let pos = slot.positionPhrase ?? "里"
        if let taughtOffset = history.radicals[rootID]?.taughtOffset,
           let taughtSlot = catalog.slots.first(where: { $0.carrierID == taughtID && $0.stepOffset == taughtOffset }) {
            return "「\(slot.char)」的\(pos)，也是「\(taughtChar)」\(taughtSlot.positionPhrase)的那个「\(rootGlyph)」(\(slot.key))"
        }
        return "「\(slot.char)」的\(pos)也是「\(rootGlyph)」(\(slot.key))"
    }

    /// 整块完成后的词块账本更新。
    public static func settleChunkCompletion(
        session: ChunkSession,
        history: inout LearningHistory,
        now: Date
    ) {
        let chunkKey = chunkStorageKey(text: session.plan.chunkText, slots: session.plan.slots)
        var cMastery = history.chunks[chunkKey] ?? ChunkMastery()
        cMastery.completed += 1
        cMastery.review.lastCommit = history.completeCommitCount

        let allClean = session.attempts.enumerated().allSatisfy { idx, att in
            let expected = session.plan.slots[idx].key.uppercased()
            return att.aidBeforeFirst == .none
                && !att.revisited
                && att.firstKey?.uppercased() == expected
        }

        if allClean {
            cMastery.review.misses = 0
            cMastery.cleanDays.insert(localDayNumber(for: now))
            let days: Double = cMastery.cleanDays.count >= 2 ? 7 : 3
            cMastery.review.dueAt = now.addingTimeInterval(days * 86_400)
            cMastery.review.dueAfterCommit = nil
        } else {
            cMastery.review.dueAt = now.addingTimeInterval(86_400)
            cMastery.review.dueAfterCommit = nil
        }

        history.chunks[chunkKey] = cMastery
        history.recentPracticedChunks.append(chunkKey)
        if history.recentPracticedChunks.count > 10 {
            history.recentPracticedChunks.removeFirst(history.recentPracticedChunks.count - 10)
        }
        history.consecutiveDismissals = 0
    }

    /// 生成 Day 14 留出盲测题：从已学根中抽取未展示过拆解的新载字，混合第 1 码与第 2 码。
    public static func generateBlindQuiz(
        history: LearningHistory,
        catalog: TeachingCatalog,
        limit: Int = 10
    ) -> [BlindQuizQuestion] {
        let taughtRootIDs = catalog.roots.map(\.rootID).filter { history.radicals[$0]?.isTaught == true }
        let targetRoots = taughtRootIDs.isEmpty ? Array(catalog.roots.prefix(5).map(\.rootID)) : taughtRootIDs

        var firstOffsetPool: [BlindQuizQuestion] = []
        var secondOffsetPool: [BlindQuizQuestion] = []
        var perRootCount: [String: Int] = [:]

        for rootID in targetRoots {
            let exposed = history.radicals[rootID]?.exposed ?? []
            let taughtID = history.radicals[rootID]?.taughtOn
            let unseen = catalog.schedulableSlots(for: rootID).filter { slot in
                slot.carrierID != taughtID
                && !exposed.contains(slot.carrierID)
                && !history.globallyExposedChars.contains(slot.char)
            }
            for slot in unseen {
                let q = BlindQuizQuestion(
                    carrierID: slot.carrierID,
                    char: slot.char,
                    stepOffset: slot.stepOffset,
                    expectedKey: slot.key,
                    rootID: slot.rootID,
                    rootGlyph: slot.rootGlyph,
                    positionPhrase: slot.positionPhrase
                )
                if slot.stepOffset == 1 {
                    secondOffsetPool.append(q)
                } else {
                    firstOffsetPool.append(q)
                }
            }
        }

        var selected: [BlindQuizQuestion] = []
        var seenChars = Set<String>()

        func appendFrom(_ pool: [BlindQuizQuestion], maxToAdd: Int) {
            var added = 0
            for q in pool {
                guard selected.count < limit, added < maxToAdd else { break }
                guard !seenChars.contains(q.char) else { continue }
                guard (perRootCount[q.rootID] ?? 0) < 2 else { continue }
                selected.append(q)
                seenChars.insert(q.char)
                perRootCount[q.rootID, default: 0] += 1
                added += 1
            }
        }

        // 优先保证至少 4 题考第 2 码，再补第 1 码
        appendFrom(secondOffsetPool, maxToAdd: min(4, limit / 2))
        appendFrom(firstOffsetPool, maxToAdd: limit)
        appendFrom(secondOffsetPool, maxToAdd: limit)
        return selected
    }

    public static func chunkStorageKey(text: String, slots: [PracticeSlot]) -> String {
        "\(text)#\(slots.map(\.key).joined().lowercased())"
    }

    private static func canIntroduceNewRoot(
        rootInfo: TeachingRootInfo,
        history: LearningHistory,
        catalog: TeachingCatalog
    ) -> Bool {
        // 先让主组 5 根（每区 1 根）优先开荒，同区对照根在对应主根学过之后再引入
        if rootInfo.group == "primary" { return true }
        let sameZonePrimary = catalog.roots.first { $0.group == "primary" && $0.wubiZone == rootInfo.wubiZone }
        guard let primary = sameZonePrimary else { return true }
        return history.radicals[primary.rootID]?.isTaught == true
    }

    private static func localDayNumber(for date: Date) -> Int {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return (comps.year ?? 0) * 10_000 + (comps.month ?? 0) * 100 + (comps.day ?? 0)
    }
}

private extension HintPresentation {
    init(
        stage: LearningStage,
        aidLevel: AidLevel,
        activeSlotIndex: Int,
        slotDisplays: [String],
        headline: String,
        subline: String?,
        analogyNote: String?,
        wrongFeedback: WrongKeyFeedback?,
        keyboardCue: KeyboardCue,
        revealedKey: String?,
        revealedZone: WubiZone?,
        revealedKeyOrNil: String?,
        revealedRoot: String?
    ) {
        self.init(
            stage: stage,
            aidLevel: aidLevel,
            activeSlotIndex: activeSlotIndex,
            slotDisplays: slotDisplays,
            headline: headline,
            subline: subline,
            analogyNote: analogyNote,
            wrongFeedback: wrongFeedback,
            keyboardCue: keyboardCue,
            revealedKey: revealedKeyOrNil,
            revealedZone: revealedZone,
            revealedRoot: revealedRoot
        )
    }
}
