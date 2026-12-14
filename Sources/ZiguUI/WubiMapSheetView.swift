import SwiftUI
import ZiguEngine

/// 零基础「五笔 2 分钟地图」速查卡：
/// 直接按真实 QWERTY 键盘排布画出五笔 5 个笔画区，配以每键代表码元与 3 条取码规则。
public struct WubiMapSheetView: View {
    public var onDismiss: () -> Void

    private struct KeyInfo: Identifiable {
        let id: String
        let key: String
        let sampleRoots: String
        let isWildcard: Bool

        init(_ key: String, _ sampleRoots: String, isWildcard: Bool = false) {
            self.id = key
            self.key = key
            self.sampleRoots = sampleRoots
            self.isWildcard = isWildcard
        }
    }

    private let keyboardRows: [[KeyInfo]] = [
        [
            KeyInfo("Q", "金夕儿"),
            KeyInfo("W", "人八几"),
            KeyInfo("E", "月毛用"),
            KeyInfo("R", "白扌斤"),
            KeyInfo("T", "禾竹攵"),
            KeyInfo("Y", "言丶文"),
            KeyInfo("U", "立冫羊"),
            KeyInfo("I", "水氵小"),
            KeyInfo("O", "火灬米"),
            KeyInfo("P", "之宀辶")
        ],
        [
            KeyInfo("A", "工艹戈"),
            KeyInfo("S", "木丁西"),
            KeyInfo("D", "大三石"),
            KeyInfo("F", "土二寸"),
            KeyInfo("G", "王一五"),
            KeyInfo("H", "目丨止"),
            KeyInfo("J", "日刂虫"),
            KeyInfo("K", "口中川"),
            KeyInfo("L", "田车力")
        ],
        [
            KeyInfo("Z", "万能键", isWildcard: true),
            KeyInfo("X", "纟弓匕"),
            KeyInfo("C", "又马巴"),
            KeyInfo("V", "女刀九"),
            KeyInfo("B", "子耳了"),
            KeyInfo("N", "乙心尸"),
            KeyInfo("M", "山贝骨")
        ]
    ]

    public init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            zoneLegend
            keyboardMap
            Divider()
            rulesSection
        }
        .padding(18)
        .frame(width: 680)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("五笔 2 分钟地图（98 版）")
                    .font(.system(size: 17, weight: .bold))
                Text("不用死背口诀：记住键盘上 5 个笔画区的地盘（数字 1→5 从键盘中线向两边递增）和 3 条取码规则")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("完成") {
                onDismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
    }

    private var zoneLegend: some View {
        HStack(spacing: 8) {
            ForEach(WubiZone.allCases, id: \.self) { zone in
                HStack(spacing: 4) {
                    Circle()
                        .fill(zone.tintColor)
                        .frame(width: 7, height: 7)
                    Text("\(zone.zoneNumber)区 \(zone.displayName) \(zone.strokeSymbol)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(zone.tintColor)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(zone.tintColor.opacity(0.11))
                )
            }
            Spacer()
        }
    }

    private var keyboardMap: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(keyboardRows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(spacing: 5) {
                    if rowIndex == 1 {
                        Spacer().frame(width: 18)
                    } else if rowIndex == 2 {
                        Spacer().frame(width: 44)
                    }

                    ForEach(row) { info in
                        keyTile(info)
                    }

                    Spacer(minLength: 0)
                }
            }

            Text("小规律：捺区 1→4 键恰好对应「一点丶(Y)、两点冫(U)、三点氵(I)、四点灬(O)」；横区 1→3 键对应「一(G)、二(F)、三(D)」。")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    @ViewBuilder
    private func keyTile(_ info: KeyInfo) -> some View {
        let zone = WubiZone.zone(for: info.key)
        let pos = WubiZone.position(for: info.key)

        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(info.key)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(info.isWildcard ? Color.secondary : zone.tintColor)

                Spacer(minLength: 0)

                if !info.isWildcard {
                    Text("\(zone.shortName)\(pos)")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(zone.tintColor.opacity(0.85))
                }
            }

            Text(info.sampleRoots)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(info.isWildcard ? Color.secondary.opacity(0.7) : Color.primary.opacity(0.88))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .frame(width: 57, height: 44, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(info.isWildcard ? Color.primary.opacity(0.04) : zone.tintColor.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    info.isWildcard ? Color.primary.opacity(0.12) : zone.tintColor.opacity(0.38),
                    style: info.isWildcard ? StrokeStyle(lineWidth: 0.8, dash: [3, 2]) : StrokeStyle(lineWidth: 0.9)
                )
        )
    }

    private var rulesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("三条取码规则")
                .font(.system(size: 12.5, weight: .semibold))

            HStack(alignment: .top, spacing: 10) {
                ruleBox(
                    title: "1. 正好 4 块",
                    detail: "按写字笔顺全敲完，例如「照」= 日(J) 刀(V) 口(K) 灬(O)。"
                )
                ruleBox(
                    title: "2. 超过 4 块",
                    detail: "只取前 3 块 + 最后 1 块，中间跳过。例如「赢」跳过月、贝、几 → YNKY。"
                )
                ruleBox(
                    title: "3. 不足 4 块",
                    detail: "补 1 个识别码：末笔定区 + 左右(1) / 上下(2) / 杂合(3)。例如「沐」末笔捺+左右 = 捺1(Y)。"
                )
            }
        }
    }

    private func ruleBox(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }
}
