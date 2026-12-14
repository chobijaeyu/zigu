import SwiftUI
import ZiguEngine

/// 整句跟打卡片（v1.2 减法重构）：
/// - 聚焦「我 T R   们 W U」+ 一句克制可信的规则说明，去掉常驻长文案、同区对照条与默认弹出的迷你键盘；
/// - 仅在用户主动按 `↓ 看键位`（或盲打模式升阶）时展开迷你键盘；Space 随时跳过并完整提交原句。
public struct ChunkPracticeView: View {
    public let session: ChunkSession
    public let presentation: HintPresentation
    public let showZoneGeography: Bool
    public var onRequestHint: () -> Void

    public init(
        session: ChunkSession,
        presentation: HintPresentation,
        showZoneGeography: Bool = false,
        onRequestHint: @escaping () -> Void = {}
    ) {
        self.session = session
        self.presentation = presentation
        self.showZoneGeography = showZoneGeography
        self.onRequestHint = onRequestHint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            sentenceChunkStrip
            slotProgressRow
            guidanceBlock
            if presentation.keyboardCue != .hidden {
                MiniKeyboardCueView(cue: presentation.keyboardCue, showZoneGeography: showZoneGeography)
            }
            footerControls
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 390, alignment: .leading)
    }

    private var sentenceChunkStrip: some View {
        let item = session.plan.item
        let chars = Array(item.text)
        let spans = item.spans.isEmpty
            ? [ChunkSpan(range: 0..<chars.count, isDictionaryWord: true)]
            : item.spans

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(spans.enumerated()), id: \.offset) { _, span in
                    let lower = max(0, min(span.range.lowerBound, chars.count))
                    let upper = max(lower, min(span.range.upperBound, chars.count))
                    let text = String(chars[lower..<upper])
                    let isFocused = (span == session.plan.span)

                    Text(text)
                        .font(.system(size: 13.5, weight: isFocused ? .bold : .regular))
                        .foregroundStyle(isFocused ? Color.accentColor : Color.primary.opacity(0.68))
                        .padding(.horizontal, isFocused ? 7 : 2)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(isFocused ? Color.accentColor.opacity(0.12) : Color.clear)
                        )
                }
            }
        }
    }

    private var slotProgressRow: some View {
        let chunkChars = Array(session.plan.chunkText)

        return HStack(spacing: 14) {
            ForEach(Array(chunkChars.enumerated()), id: \.offset) { charIdx, ch in
                let targetCharOffset = session.plan.span.range.lowerBound + charIdx
                let matchingSlotIndices = session.plan.slots.enumerated().compactMap { idx, slot in
                    slot.charOffset == targetCharOffset ? idx : nil
                }

                HStack(spacing: 6) {
                    Text(String(ch))
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)

                    HStack(spacing: 4) {
                        ForEach(matchingSlotIndices, id: \.self) { slotIdx in
                            slotBox(at: slotIdx)
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            if let zone = presentation.revealedZone {
                Text("\(zone.strokeSymbol) \(zone.displayName)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(zone.tintColor)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(zone.tintColor.opacity(0.12))
                    )
            }
        }
    }

    private func slotBox(at slotIdx: Int) -> some View {
        let display = presentation.slotDisplays.indices.contains(slotIdx)
            ? presentation.slotDisplays[slotIdx]
            : "□"
        let isActive = (slotIdx == presentation.activeSlotIndex)
        let isCompleted = (display == "✓")

        let accent: Color = {
            if isCompleted { return .green }
            if isActive, let zone = presentation.revealedZone { return zone.tintColor }
            if isActive { return .accentColor }
            return Color.primary.opacity(0.2)
        }()

        return Text(display)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(isCompleted ? .green : (isActive ? accent : .secondary.opacity(0.75)))
            .frame(width: 24, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isActive ? accent.opacity(0.12) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(
                        isActive ? accent : Color.primary.opacity(0.10),
                        lineWidth: isActive ? 1.4 : 0.8
                    )
            )
    }

    private var guidanceBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(presentation.headline)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            if let wrong = presentation.wrongFeedback {
                HStack(spacing: 4) {
                    Image(systemName: wrong.sameZone ? "arrow.left.and.right" : "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text("按了 \(wrong.pressedKey) · \(wrong.message)")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(wrong.sameZone ? Color.orange : Color.red)
            } else if let analogy = presentation.analogyNote {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10))
                    Text(analogy)
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(Color.green)
            } else if let subline = presentation.subline {
                Text(subline)
                    .font(.system(size: 11))
                    .foregroundStyle(presentation.revealedZone?.tintColor ?? .secondary)
            }
        }
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
            if session.isGuidedPractice {
                Button {
                    onRequestHint()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "keyboard")
                            .font(.system(size: 9.5))
                        Text(session.isKeyboardVisible ? "↓ 收起键位" : "↓ 看键位")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill(Color.primary.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
            } else if presentation.aidLevel != .key {
                Button {
                    onRequestHint()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "lightbulb")
                            .font(.system(size: 9.5))
                        Text("↓ 提示")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill(Color.primary.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Text("Space 整句上屏 · Esc 返回")
                .font(.system(size: 10))
                .foregroundStyle(.secondary.opacity(0.8))
        }
    }
}
