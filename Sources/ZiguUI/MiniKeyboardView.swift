import SwiftUI
import ZiguEngine

/// 用于将 25 键迷你键盘中每个键帽的中心坐标回传给外层拆字卡，实现精准落键动效。
public struct MiniKeyboardKeyCentersPreferenceKey: PreferenceKey {
    public static var defaultValue: [String: CGPoint] = [:]
    public static func reduce(value: inout [String: CGPoint], nextValue: () -> [String: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 极简 25 键五笔区位高亮键盘，用于一眼建立键位与字根的空间记忆。
/// 支持可选的同步落键动效（回弹 + 色环扩散 + 重键合并标注如 1·4）。
public struct MiniKeyboardView: View {
    private let rows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    public let steps: [WubiKeyStep]
    public let completedCount: Int
    public let activeStepIndex: Int?
    public let motionProgress: Double
    public let landingTimeProvider: ((Int) -> Double)?
    public let coordinateSpaceName: String?

    public init(
        steps: [WubiKeyStep],
        completedCount: Int = 0,
        activeStepIndex: Int? = nil,
        motionProgress: Double = 1.0,
        landingTimeProvider: ((Int) -> Double)? = nil,
        coordinateSpaceName: String? = nil
    ) {
        self.steps = steps
        self.completedCount = completedCount
        self.activeStepIndex = activeStepIndex
        self.motionProgress = motionProgress
        self.landingTimeProvider = landingTimeProvider
        self.coordinateSpaceName = coordinateSpaceName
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

        let landedIndices: [Int] = {
            guard let landingTimeProvider, motionProgress < 1.0 else {
                return matchedIndices
            }
            return matchedIndices.filter { motionProgress >= landingTimeProvider($0) }
        }()

        let isHighlighted = !landedIndices.isEmpty
        let latestLanding = landingTimeProvider.flatMap { provider in
            landedIndices.map { provider($0) }.max()
        }
        let timeSinceImpact: Double = {
            guard let latestLanding, motionProgress < 1.0 else { return 1.0 }
            return max(0, motionProgress - latestLanding)
        }()

        let squish: CGFloat = (isHighlighted && motionProgress < 1.0 && timeSinceImpact < 0.13)
            ? 1.0 - 0.06 * sin((timeSinceImpact / 0.13) * .pi)
            : 1.0
        let rippleProgress: Double = (isHighlighted && motionProgress < 1.0 && timeSinceImpact < 0.22)
            ? (timeSinceImpact / 0.22)
            : 0.0
        let isFreshImpact = isHighlighted && motionProgress < 1.0 && timeSinceImpact < 0.18

        let orderBadge = landedIndices.map { "\($0 + 1)" }.joined(separator: "·")

        ZStack(alignment: .topTrailing) {
            if rippleProgress > 0 && rippleProgress < 1.0 {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(zone.tintColor.opacity((1.0 - rippleProgress) * 0.65), lineWidth: 1.2)
                    .scaleEffect(1.0 + 0.26 * rippleProgress)
            }

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(backgroundColor(
                    isWubiKey: isWubiKey,
                    isHighlighted: isHighlighted,
                    isFreshImpact: isFreshImpact,
                    isCurrentTarget: isCurrentTarget,
                    isAllCompleted: isAllCompleted,
                    zone: zone
                ))
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            borderColor(
                                isHighlighted: isHighlighted,
                                isFreshImpact: isFreshImpact,
                                isCurrentTarget: isCurrentTarget,
                                isAllCompleted: isAllCompleted,
                                zone: zone
                            ),
                            lineWidth: (isCurrentTarget || isFreshImpact) ? 1.5 : 0.75
                        )
                )

            Text(key)
                .font(.system(size: 10, weight: isHighlighted ? .bold : .medium, design: .monospaced))
                .foregroundStyle(
                    foregroundColor(
                        isWubiKey: isWubiKey,
                        isHighlighted: isHighlighted,
                        isFreshImpact: isFreshImpact,
                        isCurrentTarget: isCurrentTarget,
                        isAllCompleted: isAllCompleted,
                        zone: zone
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !orderBadge.isEmpty {
                Text(orderBadge)
                    .font(.system(size: 6.5, weight: .bold, design: .rounded))
                    .foregroundStyle((isCurrentTarget || isAllCompleted || isFreshImpact) ? Color.white : zone.tintColor)
                    .padding(.trailing, 1.5)
                    .padding(.top, 0.5)
            }
        }
        .frame(width: 24, height: 22)
        .scaleEffect(squish)
        .background(keyGeometryReporter(for: key))
    }

    @ViewBuilder
    private func keyGeometryReporter(for key: String) -> some View {
        if let spaceName = coordinateSpaceName {
            GeometryReader { geo in
                let frame = geo.frame(in: .named(spaceName))
                Color.clear.preference(
                    key: MiniKeyboardKeyCentersPreferenceKey.self,
                    value: [key: CGPoint(x: frame.midX, y: frame.midY)]
                )
            }
        } else {
            EmptyView()
        }
    }

    private func backgroundColor(
        isWubiKey: Bool,
        isHighlighted: Bool,
        isFreshImpact: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if !isWubiKey { return Color.primary.opacity(0.02) }
        if isCurrentTarget || isFreshImpact { return zone.tintColor }
        if isAllCompleted { return Color.green.opacity(0.85) }
        if isHighlighted { return zone.tintColor.opacity(0.18) }
        return Color.primary.opacity(0.05)
    }

    private func borderColor(
        isHighlighted: Bool,
        isFreshImpact: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if isCurrentTarget || isFreshImpact { return zone.tintColor }
        if isAllCompleted { return Color.green }
        if isHighlighted { return zone.tintColor.opacity(0.55) }
        return Color.primary.opacity(0.08)
    }

    private func foregroundColor(
        isWubiKey: Bool,
        isHighlighted: Bool,
        isFreshImpact: Bool,
        isCurrentTarget: Bool,
        isAllCompleted: Bool,
        zone: WubiZone
    ) -> Color {
        if !isWubiKey { return Color.secondary.opacity(0.35) }
        if isCurrentTarget || isAllCompleted || isFreshImpact { return .white }
        if isHighlighted { return zone.tintColor }
        return Color.secondary.opacity(0.75)
    }
}
