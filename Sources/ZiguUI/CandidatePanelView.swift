import SwiftUI
import ZiguEngine

/// macOS 原生风格横排候选条 + 下方按需展开的随行拆字卡。
/// 本视图不依赖沙盒壳子，后续可直接装入 InputMethodKit 的非激活 NSPanel。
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

    /// 默认紧凑态：仿 macOS 原生横排候选条 + 当前高亮字的轻量化单行拆字胶囊。
    private var compactHorizontalBar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(engine.buffer)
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
                    inlineRootCapsule(for: highlighted)
                }

                Spacer(minLength: 8)

                if !engine.candidates.isEmpty {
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

            if engine.candidates.isEmpty {
                Text("暂无匹配词条，按 Space 直接上屏原字母")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 4) {
                    ForEach(Array(engine.candidates.prefix(7).enumerated()), id: \.element.id) { index, entry in
                        let isSelected = index == engine.selectedIndex
                        Button {
                            onSelectCandidate(index)
                        } label: {
                            HStack(spacing: 4) {
                                Text("\(index + 1)")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary)

                                Text(entry.char)
                                    .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .white : .primary)

                                Text(entry.wubiFull.uppercased())
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary.opacity(0.8))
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
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
    }

    /// 紧凑态下不挡视线的单行彩色拆字胶囊：例如 [J日 · V刀 · K口 · O灬]
    private func inlineRootCapsule(for entry: CharacterEntry) -> some View {
        HStack(spacing: 4) {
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
