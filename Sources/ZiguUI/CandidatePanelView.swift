import SwiftUI
import ZiguEngine

/// 悬浮候选面板：左侧极简候选词列表 + 右侧随行拆字卡。
/// 本视图不依赖沙盒壳子，后续可直接装入 InputMethodKit 的非激活 NSPanel。
public struct CandidatePanelView: View {
    @ObservedObject public var engine: ZiguEngine
    public var onSelectCandidate: (Int) -> Void

    public init(engine: ZiguEngine, onSelectCandidate: @escaping (Int) -> Void = { _ in }) {
        self.engine = engine
        self.onSelectCandidate = onSelectCandidate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            Divider().opacity(0.45)

            if engine.candidates.isEmpty {
                emptyState
            } else {
                HStack(alignment: .top, spacing: 0) {
                    candidateList
                    Divider().opacity(0.45)
                    if let highlighted = engine.highlightedEntry {
                        BreakdownCardView(
                            entry: highlighted,
                            mode: engine.mode,
                            mastery: engine.masteryRecord(for: highlighted.char)
                        )
                    }
                }
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(0.14), radius: 18, x: 0, y: 8)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Text(engine.buffer.isEmpty ? "输入拼音试试…" : engine.buffer)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(engine.buffer.isEmpty ? .secondary : .primary)

            modeBadge

            Spacer()

            Text("↑↓ 选字 · Tab 跟打 · Space 上屏")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var modeBadge: some View {
        let isPractice: Bool = {
            if case .wubiPractice = engine.mode { return true }
            return false
        }()

        return Text(isPractice ? "五笔跟打" : engine.schemaName)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isPractice ? Color.white : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(isPractice ? Color.accentColor : Color.primary.opacity(0.07))
            )
    }

    private var candidateList: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(engine.candidates.prefix(8).enumerated()), id: \.element.id) { index, entry in
                let isSelected = index == engine.selectedIndex
                Button {
                    onSelectCandidate(index)
                } label: {
                    HStack(spacing: 7) {
                        Text("\(index + 1)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary)
                            .frame(width: 12)

                        Text(entry.char)
                            .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .white : .primary)

                        Spacer(minLength: 6)

                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(isSelected ? Color.white.opacity(0.9) : .secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Color.accentColor : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: 148, alignment: .leading)
    }

    private var emptyState: some View {
        Text("词库中暂无匹配项，按 Space 直接上屏原字母")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .padding(14)
    }
}
