import SwiftUI
import ZiguEngine

/// macOS 原生风格横排候选条 + 下方按需展开的随行拆字卡。
/// 支持单字、多字词组/整句连打以及「拼音 + 98五笔」混合候选展示。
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

    private var isPracticeMode: Bool {
        if case .wubiPractice = engine.mode { return true }
        return false
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            compactHorizontalBar

            if engine.isCardExpanded, let highlighted = engine.highlightedEntry {
                Divider().opacity(0.45)

                if let item = engine.selectedCandidateItem, item.isMultiChar, !isPracticeMode {
                    phraseCharPickerBar(item: item)
                    Divider().opacity(0.25)
                }

                BreakdownCardView(
                    entry: highlighted,
                    mode: engine.mode,
                    mastery: engine.masteryRecord(for: highlighted.char),
                    motionStart: engine.breakdownMotionStart,
                    onReplayMotion: { engine.replayBreakdownAnimation() },
                    onOpenMap: onOpenMap
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.14), radius: 16, x: 0, y: 7)
        .animation(.spring(response: 0.2, dampingFraction: 0.88), value: engine.isCardExpanded)
    }

    /// 词组/整句展开时的逐字切换条：例如 `[输] 入 法`，点击或按 `[` / `]` 切换拆解对象。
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

            if let formula = item.wubiPhraseFormula {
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
            }

            Text("[ / ] 切字")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary.opacity(0.8))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// 默认紧凑态：仿 macOS 原生横排候选条 + 模式徽章 + 当前高亮字的轻量化单行拆字胶囊。
    private var compactHorizontalBar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(engine.inputScheme.shortLabel)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(engine.inputScheme == .wubi ? Color.orange : Color.accentColor)
                    )

                Text(engine.formattedPreedit)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.primary)

                if isPracticeMode {
                    Text("五笔跟打")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.accentColor))
                } else if let highlighted = engine.highlightedEntry {
                    inlineRootCapsule(
                        for: highlighted,
                        showCharPrefix: engine.selectedCandidateItem?.isMultiChar == true
                    )
                }

                Spacer(minLength: 8)

                if !engine.candidateItems.isEmpty {
                    Button {
                        engine.toggleCardExpanded()
                    } label: {
                        HStack(spacing: 3) {
                            Text(engine.isCardExpanded ? "收起" : "拆字卡")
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

                                if engine.inputScheme != .wubi, let badge = item.source.badgeText {
                                    Text(badge)
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(isSelected ? Color.accentColor : .white)
                                        .padding(.horizontal, 3.5)
                                        .padding(.vertical, 0.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .fill(isSelected ? Color.white.opacity(0.92) : Color.orange.opacity(0.85))
                                        )
                                } else if let single = item.singleEntry {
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
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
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

    /// 紧凑态下不挡视线的单行彩色拆字胶囊：例如 [输 · L车 · W人 · G一 · J刂]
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
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(Color.primary.opacity(0.05))
        )
    }
}
