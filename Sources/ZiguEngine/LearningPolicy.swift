import Foundation

/// 复习到期状态：保留兼容历史 JSON 解码。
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

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dueAt = try c.decodeIfPresent(Date.self, forKey: .dueAt)
        self.dueAfterCommit = try c.decodeIfPresent(Int.self, forKey: .dueAfterCommit)
        self.lastCommit = try c.decodeIfPresent(Int.self, forKey: .lastCommit)
        self.misses = try c.decodeIfPresent(Int.self, forKey: .misses) ?? 0
    }
}

/// 字根级掌握账本：记录用户接触和练过的核心字根（兼容旧版 JSON）。
public struct RadicalMastery: Codable, Equatable, Hashable, Sendable {
    public var review: ReviewSchedule
    public var exposed: Set<Int>
    public var taughtOn: Int?
    public var taughtOffset: Int?
    public var lastPracticedAt: Date?

    public init(
        review: ReviewSchedule = ReviewSchedule(),
        exposed: Set<Int> = [],
        taughtOn: Int? = nil,
        taughtOffset: Int? = nil,
        lastPracticedAt: Date? = nil
    ) {
        self.review = review
        self.exposed = exposed
        self.taughtOn = taughtOn
        self.taughtOffset = taughtOffset
        self.lastPracticedAt = lastPracticedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.review = try c.decodeIfPresent(ReviewSchedule.self, forKey: .review) ?? ReviewSchedule()
        self.exposed = try c.decodeIfPresent(Set<Int>.self, forKey: .exposed) ?? []
        self.taughtOn = try c.decodeIfPresent(Int.self, forKey: .taughtOn)
        self.taughtOffset = try c.decodeIfPresent(Int.self, forKey: .taughtOffset)
        self.lastPracticedAt = try c.decodeIfPresent(Date.self, forKey: .lastPracticedAt)
    }

    public var isTaught: Bool { taughtOn != nil }

    public var stage: LearningStage {
        isTaught ? .familiar : .intro
    }
}

/// 词块级掌握账本：记录用户跟打完成的词组四键节奏（兼容旧版 JSON）。
public struct ChunkMastery: Codable, Equatable, Hashable, Sendable {
    public var review: ReviewSchedule
    public var started: Int
    public var completed: Int

    public init(
        review: ReviewSchedule = ReviewSchedule(),
        started: Int = 0,
        completed: Int = 0
    ) {
        self.review = review
        self.started = started
        self.completed = completed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.review = try c.decodeIfPresent(ReviewSchedule.self, forKey: .review) ?? ReviewSchedule()
        self.started = try c.decodeIfPresent(Int.self, forKey: .started) ?? 0
        self.completed = try c.decodeIfPresent(Int.self, forKey: .completed) ?? 0
    }

    public var stage: LearningStage {
        completed > 0 ? .familiar : .intro
    }
}

/// 本地持久化学习历史（绝不保存整句原文、拼音或应用窗口信息；向后兼容旧版 v1 JSON）。
public struct LearningHistory: Codable, Equatable, Sendable {
    public static let currentSchemaVersion: Int = 2

    public var schemaVersion: Int
    public var completeCommitCount: Int
    public var practiceEntriesCount: Int
    public var recentPracticedChunks: [String]
    public var globallyExposedChars: Set<String>
    public var radicals: [String: RadicalMastery]
    public var chunks: [String: ChunkMastery]

    public init(
        schemaVersion: Int = LearningHistory.currentSchemaVersion,
        completeCommitCount: Int = 0,
        practiceEntriesCount: Int = 0,
        recentPracticedChunks: [String] = [],
        globallyExposedChars: Set<String> = [],
        radicals: [String: RadicalMastery] = [:],
        chunks: [String: ChunkMastery] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.completeCommitCount = completeCommitCount
        self.practiceEntriesCount = practiceEntriesCount
        self.recentPracticedChunks = recentPracticedChunks
        self.globallyExposedChars = globallyExposedChars
        self.radicals = radicals
        self.chunks = chunks
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        self.completeCommitCount = try c.decodeIfPresent(Int.self, forKey: .completeCommitCount) ?? 0
        self.practiceEntriesCount = try c.decodeIfPresent(Int.self, forKey: .practiceEntriesCount) ?? 0
        self.recentPracticedChunks = try c.decodeIfPresent([String].self, forKey: .recentPracticedChunks) ?? []
        self.globallyExposedChars = try c.decodeIfPresent(Set<String>.self, forKey: .globallyExposedChars) ?? []
        self.radicals = try c.decodeIfPresent([String: RadicalMastery].self, forKey: .radicals) ?? [:]
        self.chunks = try c.decodeIfPresent([String: ChunkMastery].self, forKey: .chunks) ?? [:]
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
}

/// 透明跟打选块、诚实规则说明、错键诊断与记账结算核心策略（纯函数，无副作用）。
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

    /// 返回候选中所有可练词块（含 2 字与 3~4 字词块，用于点击单字同步切换所属词块）。
    public static func eligiblePracticeSpans(in item: CandidateItem) -> [ChunkSpan] {
        guard item.source == .pinyinSentence || item.source == .pinyinPhrase else { return [] }
        guard item.entries.map(\.char).joined() == item.text else { return [] }
        let spans = item.spans.isEmpty
            ? [ChunkSpan(range: 0..<item.entries.count, isDictionaryWord: item.entries.count >= 2)]
            : item.spans
        return spans.filter { $0.isDictionaryWord && $0.range.count >= 2 }
    }

    /// 校验候选条目是否具备完整的字符-词条对齐与可练词块（默认推荐优先双字词块；若整词为 3~4 字词组也一并支持）。
    public static func eligibleTwoCharSpans(in item: CandidateItem) -> [ChunkSpan] {
        let all = eligiblePracticeSpans(in: item)
        let twoChar = all.filter { $0.range.count == 2 }
        return twoChar.isEmpty ? all : twoChar
    }

    /// 在用户原句候选的合格词块中选出用于透明跟打的词块（优先用户指定块，其次含已审核核心根的无冲突块，最后首个无冲突块）。
    public static func chooseFocus(
        item: CandidateItem,
        buffer: String,
        generation: UInt64,
        history: LearningHistory,
        catalog: TeachingCatalog,
        preferredSpan: ChunkSpan? = nil
    ) -> ChunkPracticePlan? {
        guard item.consumedInputLength == buffer.count else { return nil }
        let candidateSpans = preferredSpan.map { [$0] } ?? eligibleTwoCharSpans(in: item)
        guard !candidateSpans.isEmpty else { return nil }

        var validChoices: [(span: ChunkSpan, slots: [PracticeSlot])] = []
        for span in candidateSpans {
            guard let builtSlots = slots(for: span, in: item, catalog: catalog),
                  !builtSlots.isEmpty,
                  !builtSlots.contains(where: { $0.evidence == .conflict }) else {
                continue
            }
            validChoices.append((span, builtSlots))
        }
        guard !validChoices.isEmpty else { return nil }

        // 优先挑选包含未学核心根或可调度核心根的词块；否则取首个无冲突词块
        let chosen: (span: ChunkSpan, slots: [PracticeSlot]) = {
            if let untaught = validChoices.first(where: { pair in
                pair.slots.contains { slot in
                    slot.isSchedulable && slot.rootID.map { history.radicals[$0]?.isTaught != true } == true
                }
            }) {
                return untaught
            }
            if let schedulable = validChoices.first(where: { pair in
                pair.slots.contains(where: \.isSchedulable)
            }) {
                return schedulable
            }
            return validChoices[0]
        }()

        let focusIdx = chosen.slots.firstIndex(where: { slot in
            slot.isSchedulable && slot.rootID.map { history.radicals[$0]?.isTaught != true } == true
        }) ?? chosen.slots.firstIndex(where: \.isSchedulable) ?? 0

        return ChunkPracticePlan(
            item: item,
            buffer: buffer,
            generation: generation,
            span: chosen.span,
            slots: chosen.slots,
            focus: focusIdx
        )
    }

    /// 生成透明跟打展示模型：直接给出全码槽位与诚实拆字规则，迷你键盘默认收起、按 ↓ 按需切换。
    public static func presentation(
        session: ChunkSession,
        catalog: TeachingCatalog
    ) -> HintPresentation {
        let idx = min(max(0, session.cursor), max(0, session.plan.slots.count - 1))
        let slot = session.plan.slots[idx]
        let zone = slot.zone

        let slotDisplays: [String] = session.plan.slots.enumerated().map { i, s in
            if i < idx || session.attempts[i].completed {
                return "✓"
            }
            return s.key
        }

        let keyboardCue: KeyboardCue
        if session.isKeyboardVisible, let zone {
            keyboardCue = .key(slot.key, zone: zone, showZoneAnchors: false)
        } else {
            keyboardCue = .hidden
        }

        let charTotalSteps = session.plan.item.entries.indices.contains(slot.charOffset)
            ? session.plan.item.entries[slot.charOffset].steps.count
            : 4
        let explained = WubiKeyGuide98.explainSlot(
            slot: slot,
            chunkCharCount: session.plan.span.range.count,
            charTotalSteps: charTotalSteps
        )

        return HintPresentation(
            activeSlotIndex: idx,
            slotDisplays: slotDisplays,
            headline: explained.splitReason,
            subline: explained.keyReason,
            analogyNote: session.analogyBanner,
            wrongFeedback: session.lastWrongFeedback,
            keyboardCue: keyboardCue,
            revealedKey: slot.key,
            revealedZone: zone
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

    /// 透明跟打焦点格结算：仅对可调度核心根记录首次练过起点，绝不把非核心字根（如 wb98.pie）混入核心根进度，也绝不累计 misses 或降级。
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

        guard session.cursor >= focusIdx || attempt.firstKey != nil || attempt.completed else { return }
        session.focusSettled = true

        guard slot.isSchedulable,
              let rootID = slot.rootID,
              let carrierID = slot.carrierID,
              catalog.rootInfo(for: rootID) != nil else { return }
        var record = history.radicals[rootID] ?? RadicalMastery()
        record.exposed.insert(carrierID)
        history.globallyExposedChars.insert(slot.char)

        if attempt.completed {
            if !record.isTaught {
                record.taughtOn = carrierID
                record.taughtOffset = slot.stepOffset
            }
            record.review.misses = 0
            record.lastPracticedAt = now
        }
        history.radicals[rootID] = record
    }

    /// 答对焦点格后生成极简类比回指（仅在遇到与首次所学不同的载字时生成）。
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
        cMastery.review.misses = 0
        cMastery.review.dueAt = now.addingTimeInterval(86_400)
        history.chunks[chunkKey] = cMastery

        history.recentPracticedChunks.append(chunkKey)
        if history.recentPracticedChunks.count > 10 {
            history.recentPracticedChunks.removeFirst(history.recentPracticedChunks.count - 10)
        }
    }

    public static func chunkStorageKey(text: String, slots: [PracticeSlot]) -> String {
        "\(text)#\(slots.map(\.key).joined().lowercased())"
    }
}
