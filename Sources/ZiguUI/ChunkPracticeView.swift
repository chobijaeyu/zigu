import SwiftUI
import ZiguEngine

/// 整句练块专用卡片：
/// - 透明模式：每一步直接讲清「为什么这么拆」「为什么是这个键」以及「同区 5 键横向对照（如 一G · 土F · 大D · [木S] · 工A）」；
/// - 盲打模式：按阶段逐层揭示，保留错键分区诊断与跨字迁移回指。
public struct ChunkPracticeView: View {
    public let session: ChunkSession
    public let presentation: HintPresentation
    public let showZoneGeography: Bool
    public var onRequestHint: () -> Void

    public init(
        session: ChunkSession,
        presentation: HintPresentation,
        showZoneGeography: Bool = true,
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
            if let contrast = presentation.zoneContrast, !contrast.isEmpty {
                zoneContrastBar(contrast)
            }
            MiniKeyboardCueView(cue: presentation.keyboardCue, showZoneGeography: showZoneGeography)
            footerControls
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(width: 410, alignment: .leading)
    }

    /// 顶部整句切块条：高亮当前练块，其余词块以素色汉字间隔排布。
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

    /// 词块槽位行：例如 `今  [✓] [Y]    天  [G] [D]`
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
            } else {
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
            .foregroundStyle(isCompleted ? .green : (isActive ? accent : .secondary.opacity(0.75)))
            .frame(width: 24, height: 24)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(isActive ? accent.opacity(0.12) : Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .strokeBorder(
                        isActive ? accent : (isFocusSlot ? Color.primary.opacity(0.18) : Color.primary.opacity(0.08)),
                        lineWidth: isActive ? 1.4 : 0.8
                    )
            )
    }

    /// 引导文案区：第一行讲「为什么这么拆」，第二行讲「为什么是这个键（或错键诊断）」
    private var guidanceBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(presentation.headline)
                .font(.system(size: 12, weight: .semibold))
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
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(presentation.revealedZone?.tintColor ?? .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(" ")
                    .font(.system(size: 11))
            }
        }
        .frame(minHeight: 36, alignment: .topLeading)
    }

    /// 同区 5 键横向对照条：一眼看懂为什么是 S 而不是 G/F/D/A
    private func zoneContrastBar(_ contrast: String) -> some View {
        let items = contrast.components(separatedBy: " · ")
        let zoneColor = presentation.revealedZone?.tintColor ?? Color.accentColor

        return HStack(spacing: 4) {
            Text("同区对照")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)

            ForEach(Array(items.enumerated()), id: \.offset) { idx, token in
                if idx > 0 {
                    Text("·")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary.opacity(0.45))
                }
                let isHighlighted = token.hasPrefix("[") && token.hasSuffix("]")
                let clean = isHighlighted ? String(token.dropFirst().dropLast()) : token

                Text(clean)
                    .font(.system(size: 10.5, weight: isHighlighted ? .bold : .medium, design: .monospaced))
                    .foregroundStyle(isHighlighted ? .white : .secondary)
                    .padding(.horizontal, isHighlighted ? 5.5 : 2.5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isHighlighted ? zoneColor : Color.clear)
                    )
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(zoneColor.opacity(0.07))
        )
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
            if presentation.aidLevel != .key {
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
