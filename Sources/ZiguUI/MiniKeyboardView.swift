import SwiftUI
import ZiguEngine

/// 极简 25 键五笔区位高亮键盘，用于一眼建立键位与字根的空间记忆。
public struct MiniKeyboardView: View {
    private let rows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    public let steps: [WubiKeyStep]
    public let completedCount: Int
    public let activeStepIndex: Int?

    public init(steps: [WubiKeyStep], completedCount: Int = 0, activeStepIndex: Int? = nil) {
        self.steps = steps
        self.completedCount = completedCount
        self.activeStepIndex = activeStepIndex
    }

    public var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 3.5) {
                    if rowIndex == 1 {
                        Spacer().frame(width: 8)
                    } else if rowIndex == 2 {
                        Spacer().frame(width: 18)
                    }
                    ForEach(row, id: \.self) { key in
                        keyCap(for: key)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    @ViewBuilder
    private func keyCap(for key: String) -> some View {
        let matchedIndices = steps.enumerated().compactMap { idx, step in
            step.key == key ? idx : nil
        }
        let isWubiKey = key != "Z"
        let zone = WubiZone.zone(for: key)
        let isCurrentTarget = activeStepIndex.map { matchedIndices.contains($0) } ?? false
        let isAllCompleted = !matchedIndices.isEmpty && matchedIndices.allSatisfy { $0 < completedCount }
        let isHighlighted = !matchedIndices.isEmpty

        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(backgroundColor(
                    isWubiKey: isWubiKey,
                    isHighlighted: isHighlighted,
                    isCurrentTarget: isCurrentTarget,
                    isAllCompleted: isAllCompleted,
                    zone: zone
                ))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            borderColor(
                                isHighlighted: isHighlighted,
                                isCurrentTarget: isCurrentTarget,
                                isAllCompleted: isAllCompleted,
                                zone: zone
                            ),
                            lineWidth: isCurrentTarget ? 1.5 : 0.75
                        )
                )

            Text(key)
                .font(.system(size: 10, weight: isHighlighted ? .bold : .medium, design: .monospaced))
                .foregroundStyle(
                    foregroundColor(
                        isWubiKey: isWubiKey,
                        isHighlighted: isHighlighted,
                        isCurrentTarget: isCurrentTarget,
                        isAllCompleted: isAllCompleted,
                        zone: zone
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let firstOrder = matchedIndices.first {
                Text("\(firstOrder + 1)")
                    .font(.system(size: 7, weight: .bold, design: .rounded))
                    .foregroundStyle(isCurrentTarget || isAllCompleted ? Color.white : zone.tintColor)
                    .padding(.trailing, 2)
                    .padding(.top, 1)
            }
        }
        .frame(width: 24, height: 22)
    }

    private func backgroundColor(
        isWubiKey: Bool,
        isHighlighted: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if !isWubiKey { return Color.primary.opacity(0.02) }
        if isCurrentTarget { return zone.tintColor }
        if isAllCompleted { return Color.green.opacity(0.85) }
        if isHighlighted { return zone.tintColor.opacity(0.18) }
        return Color.primary.opacity(0.05)
    }

    private func borderColor(
        isHighlighted: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if isCurrentTarget { return zone.tintColor }
        if isAllCompleted { return Color.green }
        if isHighlighted { return zone.tintColor.opacity(0.55) }
        return Color.primary.opacity(0.08)
    }

    private func foregroundColor(
        isWubiKey: Bool,
        isHighlighted: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if !isWubiKey { return Color.secondary.opacity(0.35) }
        if isCurrentTarget || isAllCompleted { return .white }
        if isHighlighted { return zone.tintColor }
        return Color.secondary.opacity(0.75)
    }
}
