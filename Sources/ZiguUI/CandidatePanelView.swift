import SwiftUI
import ZiguEngine

/// macOS 原生风格横排候选条（v1.2 减法重构）：
/// - 场景 A（正常打字）：保持清爽拼音节奏，最多在顶栏展示一条「已审核可信」的拆字事实（如 `们 亻 W · 门 U`）与轻量 `Tab 练` / `☆ 收藏` 入口，可一键关闭；
/// - 场景 B（主动 Tab）：展开极简词块跟打卡，按 `↓` 才展开键位，Space 随时整句上屏。
public struct CandidatePanelView: View {
    @ObservedObject public var engine: ZiguEngine
    public var onSelectCandidate: (Int) -> Void
    public var onOpenMap: (() -> Void)?

    public init(
        engine: ZiguEngine,
        onSelectCandidate: @escaping (Int) -> Void = { _ in },
        onOpenMap: (() -> Void)? = nil
    ) {
        self.engine = engine
        self.onSelectCandidate = onSelectCandidate
        self.onOpenMap = onOpenMap
    }

    private var isSinglePracticeMode: Bool {
        if case .wubiPractice = engine.mode { return true }
        return false
    }

    private var activeChunkSession: ChunkSession? {
        if case .chunkPractice(let session) = engine.mode { return session }
        return nil
    }

    private var shouldShowBrowseChunkBar: Bool {
        guard engine.guidedColdStartEnabled,
              engine.inputScheme == .pinyin,
              case .pinyin = engine.mode,
              let item = engine.selectedCandidateItem,
              item.isMultiChar else {
            return false
        }
        return true
    }

    private var shouldSuppressBrowseAnswers: Bool {
        shouldShowBrowseChunkBar && !engine.transparentGuidanceMode
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            compactHorizontalBar

            if let session = activeChunkSession, let presentation = engine.currentHintPresentation {
                Divider().opacity(0.45)
                ChunkPracticeView(
                    session: session,
                    presentation: presentation,
                    showZoneGeography: false,
                    onRequestHint: { engine.requestHintStep() }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else if engine.isCardExpanded, let highlighted = engine.highlightedEntry {
                Divider().opacity(0.45)

                if let item = engine.selectedCandidateItem, item.isMultiChar, !isSinglePracticeMode {
                    phraseCharPickerBar(item: item)
                    Divider().opacity(0.25)
                }

                let recommendedPlan = (engine.selectedCandidateItem?.isMultiChar == true) ? engine.recommendedChunkPlan : nil
                let isChunkPracticeAvailable = (recommendedPlan != nil)
                let practiceTitle = recommendedPlan.map { "跟打「\($0.chunkText)」" } ?? "跟打此字"
                BreakdownCardView(
                    entry: highlighted,
                    mode: engine.mode,
                    mastery: engine.masteryRecord(for: highlighted.char),
                    motionStart: engine.breakdownMotionStart,
                    onReplayMotion: { engine.replayBreakdownAnimation() },
                    onOpenMap: onOpenMap,
                    onStartPractice: (engine.selectedCandidateItem?.isMultiChar != true || isChunkPracticeAvailable)
                        ? { _ = engine.togglePracticeMode() }
                        : nil,
                    practiceButtonTitle: practiceTitle
                )
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.14), radius: 16, x: 0, y: 7)
    }

    private func phraseCharPickerBar(item: CandidateItem) -> some View {
        HStack(spacing: 6) {
            Text("拆字聚焦")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                ForEach(Array(item.entries.enumerated()), id: \.offset) { idx, entry in
                    let isFocused = idx == engine.focusedCharIndex
                    Button {
                        engine.selectFocusedChar(at: idx)
                    } label: {
                        HStack(spacing: 2.5) {
                            Text(entry.char)
                                .font(.system(size: 12.5, weight: isFocused ? .bold : .medium))
                            Text(entry.wubiFull.uppercased())
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .opacity(isFocused ? 0.92 : 0.72)
                        }
                        .foregroundStyle(isFocused ? .white : .primary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(isFocused ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 8)

            if let formula = engine.lookupableWubiPhraseFormula(for: item) {
                HStack(spacing: 3) {
                    Text("词码")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(formula)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.orange)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(Color.orange.opacity(0.10))
                )
            } else {
                let chunkFormulas = engine.chunkWubiFormulas(for: item)
                if !chunkFormulas.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(chunkFormulas.prefix(2).enumerated()), id: \.offset) { _, chunk in
                            HStack(spacing: 2) {
                                Text(chunk.text)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Text(chunk.formula)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Color.orange)
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(Color.orange.opacity(0.08))
                    )
                }
            }

            Text("[ / ] 切字")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary.opacity(0.8))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var compactHorizontalBar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(engine.inputScheme.shortLabel)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(Color.accentColor)
                    )

                Text(engine.formattedPreedit)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)

                if let session = activeChunkSession {
                    Text("练块 · \(session.plan.chunkText)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor))
                } else if isSinglePracticeMode {
                    Text("五笔跟打")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor))
                } else if engine.showCompanionHint, shouldShowBrowseChunkBar, let item = engine.selectedCandidateItem {
                    browseCompanionBar(item: item)
                } else if engine.showCompanionHint, let highlighted = engine.highlightedEntry {
                    inlineRootCapsule(
                        for: highlighted,
                        showCharPrefix: engine.selectedCandidateItem?.isMultiChar == true
                    )
                }

                Spacer(minLength: 8)

                if activeChunkSession == nil, let highlighted = engine.highlightedEntry {
                    let bookmarked = engine.isBookmarked(highlighted.char)
                    Button {
                        engine.toggleBookmark(for: highlighted.char)
                    } label: {
                        Image(systemName: bookmarked ? "bookmark.fill" : "bookmark")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(bookmarked ? Color.orange : .secondary)
                            .frame(width: 20, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help("收藏「\(highlighted.char)」稍后在探索器查看原理")
                }

                if activeChunkSession == nil && !engine.candidateItems.isEmpty {
                    Button {
                        engine.toggleCardExpanded()
                    } label: {
                        HStack(spacing: 3) {
                            Text(engine.isCardExpanded ? "收起" : "查字")
                                .font(.system(size: 10, weight: .medium))
                            Image(systemName: engine.isCardExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if activeChunkSession == nil {
                if engine.candidateItems.isEmpty {
                    Text("暂无匹配词条，按 Space 直接上屏原字母")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 4) {
                        ForEach(engine.currentPageCandidates, id: \.item.id) { entry in
                            let isSelected = entry.globalIndex == engine.selectedIndex
                            let item = entry.item
                            Button {
                                onSelectCandidate(entry.globalIndex)
                            } label: {
                                HStack(spacing: 3.5) {
                                    Text("\(entry.pageOffset + 1)")
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary)

                                    Text(item.text)
                                        .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? .white : .primary)

                                    if let badge = item.source.badgeText {
                                        Text(badge)
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(isSelected ? Color.accentColor : .white)
                                            .padding(.horizontal, 3.5)
                                            .padding(.vertical, 0.5)
                                            .background(
                                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                    .fill(isSelected ? Color.white.opacity(0.92) : Color.orange.opacity(0.85))
                                            )
                                    } else if !shouldSuppressBrowseAnswers, let single = item.singleEntry {
                                        Text(single.wubiFull.uppercased())
                                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary.opacity(0.8))
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(isSelected ? Color.accentColor : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if engine.totalPages > 1 {
                            Spacer(minLength: 4)
                            pageControlBar
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
    }

    /// 场景 A 极简伴随条：最多展示 1 条经审核的真实拆字事实，绝不堆砌未审核编码或诱导 Tab 劫持输入。
    @ViewBuilder
    private func browseCompanionBar(item: CandidateItem) -> some View {
        if engine.transparentGuidanceMode, let fact = engine.verifiedBrowseFact(for: item) {
            HStack(spacing: 4) {
                Text(fact.char)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.primary)
                Text(fact.summary)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6.5)
            .padding(.vertical, 1.5)
            .background(
                Capsule().fill(Color.primary.opacity(0.05))
            )
        }
    }

    private var pageControlBar: some View {
        HStack(spacing: 2) {
            Button {
                engine.previousPage()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(engine.currentPage > 0 ? Color.secondary : Color.secondary.opacity(0.3))
                    .frame(width: 16, height: 18)
            }
            .buttonStyle(.plain)
            .disabled(engine.currentPage == 0)

            Text("\(engine.currentPage + 1)/\(engine.totalPages)")
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary.opacity(0.85))
                .monospacedDigit()

            Button {
                engine.nextPage()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(engine.currentPage + 1 < engine.totalPages ? Color.secondary : Color.secondary.opacity(0.3))
                    .frame(width: 16, height: 18)
            }
            .buttonStyle(.plain)
            .disabled(engine.currentPage + 1 >= engine.totalPages)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
    }

    /// 单字伴随胶囊：未审核条目只展示编码（绝不展示未核对的代表字）。
    private func inlineRootCapsule(for entry: CharacterEntry, showCharPrefix: Bool) -> some View {
        HStack(spacing: 4) {
            if showCharPrefix {
                Text(entry.char)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.primary)
                Text("·")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary.opacity(0.5))
            }

            if entry.isVerified {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                    if idx > 0 {
                        Text("·")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary.opacity(0.5))
                    }
                    HStack(spacing: 1.5) {
                        Text(step.key)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        Text(step.isRecognitionCode ? "识" : step.root)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(step.zone.tintColor)
                }
            } else {
                Text(entry.wubiFull.uppercased())
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                if let short = entry.wubiShort, short != entry.wubiFull {
                    Text("简 \(short.uppercased())")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(Color.primary.opacity(0.05))
        )
    }
}
