import SwiftUI
import ZiguEngine

/// 整句练块专用防泄题卡片：只消费 `ChunkSession` 与裁剪后的 `HintPresentation`，
/// 保持单次 Tab 练习外框稳定不跳动，并按「一句只练一块、一块只独立想一键」克制呈现。
public struct ChunkPracticeView: View {
    public let session: ChunkSession
    public let presentation: HintPresentation
    public var onRequestHint: () -> Void

    public init(
        session: ChunkSession,
        presentation: HintPresentation,
        onRequestHint: @escaping () -> Void = {}
    ) {
        self.session = session
        self.presentation = presentation
        self.onRequestHint = onRequestHint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sentenceChunkStrip
            slotProgressRow
            guidanceBlock
            MiniKeyboardCueView(cue: presentation.keyboardCue)
            footerControls
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 396, alignment: .leading)
    }

    /// 顶部整句切块条：仅高亮当前练块，其余词块以素色汉字间隔排布，绝不刷彩虹色。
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

    /// 词块 2+2 槽位行：例如 `今  [✓] [□]    天  [□] [□]`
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

            Text(presentation.stage.displayName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(Color.primary.opacity(0.06))
                )
        }
    }

    private func slotBox(at slotIdx: Int) -> some View {
        let display = presentation.slotDisplays.indices.contains(slotIdx)
            ? presentation.slotDisplays[slotIdx]
            : "□"
        let isActive = (slotIdx == presentation.activeSlotIndex)
        let isCompleted = (display == "✓")
        let isFocusSlot = (slotIdx == session.plan.focus)

        let accent: Color = {
            if isCompleted { return .green }
            if isActive, let zone = presentation.revealedZone { return zone.tintColor }
            if isActive { return .accentColor }
            return Color.primary.opacity(0.2)
        }()

        return Text(display)
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(isCompleted ? .green : (isActive ? accent : .secondary.opacity(0.7)))
            .frame(width: 24, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isActive ? accent.opacity(0.11) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(
                        isActive ? accent : (isFocusSlot ? Color.primary.opacity(0.18) : Color.primary.opacity(0.08)),
                        lineWidth: isActive ? 1.4 : 0.8
                    )
            )
    }

    /// 引导文案区（固定最小高度防止停顿升级提示时抖动）
    private var guidanceBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(presentation.headline)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }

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
            } else {
                Text(" ")
                    .font(.system(size: 11))
            }
        }
        .frame(minHeight: 36, alignment: .topLeading)
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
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
            .disabled(presentation.aidLevel == .key)

            Spacer(minLength: 4)

            Text("Space 整句上屏 · Esc 返回")
                .font(.system(size: 10))
                .foregroundStyle(.secondary.opacity(0.8))
        }
    }
}
