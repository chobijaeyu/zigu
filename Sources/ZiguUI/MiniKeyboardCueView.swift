import SwiftUI
import ZiguEngine

/// 五笔分区迷你键盘：
/// - 透明伴随模式：五区常驻极淡地理底色 + 每键单字家族锚点（如 一G 土F 大D 木S 工A），一眼看懂同区排布；
/// - 盲打回忆模式：严格遵循 `KeyboardCue`，按需隐藏或只亮分区不泄键。
public struct MiniKeyboardCueView: View {
    private let rows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    public let cue: KeyboardCue
    public let showZoneGeography: Bool

    public init(cue: KeyboardCue, showZoneGeography: Bool = true) {
        self.cue = cue
        self.showZoneGeography = showZoneGeography
    }

    public var body: some View {
        Group {
            switch cue {
            case .hidden:
                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary.opacity(0.55))
                    Text("回忆态已隐藏键盘提示，先凭直觉敲键，或按 ↓ 逐层求助")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary.opacity(0.72))
                }
                .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.025))
                )

            case .neutral(let showAnchors):
                keyboardGrid(highlightedZone: nil, targetKey: nil, showAnchors: showAnchors)

            case .zone(let zone, let showAnchors):
                keyboardGrid(highlightedZone: zone, targetKey: nil, showAnchors: showAnchors)

            case .key(let targetKey, let zone, let showAnchors):
                keyboardGrid(highlightedZone: zone, targetKey: targetKey.uppercased(), showAnchors: showAnchors)
            }
        }
    }

    private func keyboardGrid(
        highlightedZone: WubiZone?,
        targetKey: String?,
        showAnchors: Bool
    ) -> some View {
        VStack(spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 3.5) {
                    if rowIndex == 1 {
                        Spacer().frame(width: 8)
                    } else if rowIndex == 2 {
                        Spacer().frame(width: 18)
                    }
                    ForEach(row, id: \.self) { key in
                        cueKeyCap(
                            for: key,
                            highlightedZone: highlightedZone,
                            targetKey: targetKey,
                            showAnchors: showAnchors
                        )
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(minHeight: 92, maxHeight: 92)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    private func cueKeyCap(
        for key: String,
        highlightedZone: WubiZone?,
        targetKey: String?,
        showAnchors: Bool
    ) -> some View {
        let validZone = WubiZone.zoneIfValid(for: key)
        let isWubiKey = validZone != nil
        let isTarget = (targetKey != nil && key == targetKey)
        let isInHighlightedZone = (validZone != nil && validZone == highlightedZone)
        let anchorGlyph = showAnchors ? WubiKeyGuide98.anchorGlyph(for: key) : nil
        let isHomeKey = (key == "F" || key == "J")

        let fillColor: Color = {
            if !isWubiKey { return Color.primary.opacity(0.018) }
            if isTarget, let z = validZone { return z.tintColor }
            if isInHighlightedZone, let z = validZone { return z.tintColor.opacity(0.20) }
            if showZoneGeography, let z = validZone { return z.tintColor.opacity(0.075) }
            return Color.primary.opacity(0.05)
        }()

        let strokeColor: Color = {
            if isTarget, let z = validZone { return z.tintColor }
            if isInHighlightedZone, let z = validZone { return z.tintColor.opacity(0.55) }
            if showZoneGeography, let z = validZone { return z.tintColor.opacity(0.20) }
            return Color.primary.opacity(0.08)
        }()

        let keyTextColor: Color = {
            if !isWubiKey { return Color.secondary.opacity(0.28) }
            if isTarget { return .white }
            if isInHighlightedZone, let z = validZone { return z.tintColor }
            return Color.primary.opacity(0.75)
        }()

        let glyphTextColor: Color = {
            if isTarget { return Color.white.opacity(0.95) }
            if isInHighlightedZone, let z = validZone { return z.tintColor }
            if let z = validZone { return z.tintColor.opacity(0.78) }
            return Color.secondary.opacity(0.6)
        }()

        return ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(strokeColor, lineWidth: isTarget ? 1.5 : 0.75)
                )

            if let anchorGlyph {
                VStack(spacing: -1) {
                    Text(key)
                        .font(.system(size: 8.5, weight: isTarget ? .bold : .semibold, design: .monospaced))
                        .foregroundStyle(keyTextColor)
                    Text(anchorGlyph)
                        .font(.system(size: 8.5, weight: isTarget ? .bold : .medium))
                        .foregroundStyle(glyphTextColor)
                }
            } else {
                Text(key)
                    .font(.system(size: 10, weight: isTarget ? .bold : .medium, design: .monospaced))
                    .foregroundStyle(keyTextColor)
            }

            if isHomeKey {
                VStack {
                    Spacer(minLength: 0)
                    Capsule()
                        .fill(isTarget ? Color.white.opacity(0.85) : Color.secondary.opacity(0.42))
                        .frame(width: 7, height: 1.2)
                        .padding(.bottom, 1.5)
                }
            }
        }
        .frame(width: 26, height: 25)
    }
}
