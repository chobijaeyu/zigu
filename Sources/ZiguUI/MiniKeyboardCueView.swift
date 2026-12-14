import SwiftUI
import ZiguEngine

/// 冷启动专用的受控迷你键盘：严格遵循 `KeyboardCue`，绝不泄露未来键或顺序徽标。
/// 亮区时同区 5 键视觉完全等权；五区首键（G/H/T/Y/N）旁按需显示极淡的首笔方向锚点，F/J 保留触点短横。
public struct MiniKeyboardCueView: View {
    private let rows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    private let zoneAnchorSymbols: [String: String] = [
        "G": "一", "H": "丨", "T": "丿", "Y": "丶", "N": "乙"
    ]

    public let cue: KeyboardCue

    public init(cue: KeyboardCue) {
        self.cue = cue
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
                .frame(maxWidth: .infinity, minHeight: 82, maxHeight: 82)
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
        .frame(minHeight: 82, maxHeight: 82)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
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
        let anchorSymbol = showAnchors ? zoneAnchorSymbols[key] : nil
        let isHomeKey = (key == "F" || key == "J")

        let fillColor: Color = {
            if !isWubiKey { return Color.primary.opacity(0.018) }
            if isTarget, let z = validZone { return z.tintColor }
            if isInHighlightedZone, let z = validZone { return z.tintColor.opacity(0.16) }
            return Color.primary.opacity(0.05)
        }()

        let strokeColor: Color = {
            if isTarget, let z = validZone { return z.tintColor }
            if isInHighlightedZone, let z = validZone { return z.tintColor.opacity(0.45) }
            return Color.primary.opacity(0.08)
        }()

        let textColor: Color = {
            if !isWubiKey { return Color.secondary.opacity(0.3) }
            if isTarget { return .white }
            if isInHighlightedZone, let z = validZone { return z.tintColor }
            return Color.secondary.opacity(0.78)
        }()

        return ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(strokeColor, lineWidth: isTarget ? 1.5 : 0.75)
                )

            Text(key)
                .font(.system(size: 10, weight: isTarget ? .bold : .medium, design: .monospaced))
                .foregroundStyle(textColor)

            if let anchorSymbol {
                VStack {
                    HStack {
                        Spacer(minLength: 0)
                        Text(anchorSymbol)
                            .font(.system(size: 6.5, weight: .semibold))
                            .foregroundStyle(isTarget ? Color.white.opacity(0.9) : (validZone?.tintColor.opacity(0.75) ?? Color.secondary))
                            .padding(.trailing, 1.5)
                            .padding(.top, 0.5)
                    }
                    Spacer(minLength: 0)
                }
            }

            if isHomeKey {
                VStack {
                    Spacer(minLength: 0)
                    Capsule()
                        .fill(isTarget ? Color.white.opacity(0.85) : Color.secondary.opacity(0.45))
                        .frame(width: 7, height: 1.3)
                        .padding(.bottom, 2)
                }
            }
        }
        .frame(width: 24, height: 22)
    }
}
