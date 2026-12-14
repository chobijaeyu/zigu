import SwiftUI
import ZiguEngine

/// 零基础「五笔 2 分钟地图」速查卡：不背口诀，用 5 区首笔规律 + 3 条取码规则建立空间地图。
public struct WubiMapSheetView: View {
    public var onDismiss: () -> Void

    public init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("五笔 2 分钟地图（98 版）")
                        .font(.system(size: 17, weight: .bold))
                    Text("不用死背 200 字口诀：记住「首笔定区、次笔/笔画定位」和 3 条取码规则即可上手")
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

            // 1. 五区首笔分布表
            VStack(alignment: .leading, spacing: 6) {
                Text("一、键盘 5 个笔画区（从键盘中线往两边数 1 → 5 号）")
                    .font(.system(size: 12.5, weight: .semibold))

                ForEach(WubiZone.allCases, id: \.self) { zone in
                    HStack(spacing: 10) {
                        HStack(spacing: 4) {
                            Text("\(zone.zoneNumber)区")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            Text("\(zone.displayName) \(zone.strokeSymbol)")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(width: 82)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(zone.tintColor)
                        )

                        HStack(spacing: 4) {
                            ForEach(Array(zone.keys.enumerated()), id: \.offset) { idx, key in
                                Text("\(key)\(idx + 1)")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(zone.tintColor)
                                    .frame(width: 28, height: 22)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(zone.tintColor.opacity(0.12))
                                    )
                            }
                        }

                        Text(zone.intuitionHint)
                            .font(.system(size: 11))
                            .foregroundStyle(.primary.opacity(0.85))
                            .lineLimit(1)

                        Spacer(minLength: 0)
                    }
                }
            }

            Divider()

            // 2. 三条取码规则
            VStack(alignment: .leading, spacing: 6) {
                Text("二、只有 3 条取码规则")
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
        .padding(18)
        .frame(width: 650)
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
