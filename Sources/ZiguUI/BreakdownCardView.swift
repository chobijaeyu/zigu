import SwiftUI
import ZiguEngine

/// 随行拆字卡（横排候选条下方展开）：
/// 左侧展示「逐码拆解 + 区位密码 + 跳过部件 + 一句话思路」，右侧展示「25 键迷你高亮键盘 + 原地跟打条」。
public struct BreakdownCardView: View {
    public let entry: CharacterEntry
    public let mode: InputMode
    public let mastery: MasteryRecord
    public var onOpenMap: (() -> Void)?

    public init(
        entry: CharacterEntry,
        mode: InputMode,
        mastery: MasteryRecord,
        onOpenMap: (() -> Void)? = nil
    ) {
        self.entry = entry
        self.mode = mode
        self.mastery = mastery
        self.onOpenMap = onOpenMap
    }

    private var practiceTypedCount: Int {
        if case .wubiPractice(_, let typed, _) = mode {
            return typed.count
        }
        return 0
    }

    private var activeStepIndex: Int? {
        if case .wubiPractice(_, let typed, _) = mode {
            return typed.count < entry.steps.count ? typed.count : nil
        }
        return nil
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 14) {
            leftBreakdownColumn
            Divider().opacity(0.35)
            rightKeyboardColumn
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var leftBreakdownColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 顶部：单字 + 全码/简码 + 标签 + 掌握度
            HStack(alignment: .center, spacing: 8) {
                Text(entry.char)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .tracking(1.1)

                        if let short = entry.wubiShort, short != entry.wubiFull {
                            Text("简 \(short.uppercased())")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }

                        if let tag = entry.tag {
                            Text(tag)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        }
                    }

                    HStack(spacing: 6) {
                        Text(entry.pinyin.joined(separator: " / "))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)

                        if mastery.practicedCount > 0 {
                            Label("已跟打 \(mastery.practicedCount) 次", systemImage: "checkmark.seal.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            // 逐码拆解条（带「区位密码」如 竖2 / 捺3）
            HStack(spacing: 5) {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                    let isDone = index < practiceTypedCount
                    let isNext = activeStepIndex == index

                    VStack(spacing: 2) {
                        HStack(spacing: 3) {
                            Text(step.key)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            Text(step.isRecognitionCode ? "识" : step.root)
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .foregroundStyle(isDone ? .white : step.zone.tintColor)

                        Text(step.zonePositionLabel)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(isDone ? Color.white.opacity(0.92) : step.zone.tintColor.opacity(0.85))

                        if let note = step.note {
                            Text(note)
                                .font(.system(size: 8.5))
                                .foregroundStyle(isDone ? Color.white.opacity(0.82) : .secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isDone ? Color.green.opacity(0.85) : step.zone.tintColor.opacity(isNext ? 0.22 : 0.09))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isDone ? Color.green : step.zone.tintColor.opacity(isNext ? 0.95 : 0.32),
                                style: step.isRecognitionCode
                                    ? StrokeStyle(lineWidth: isNext ? 1.5 : 1, dash: [3, 2])
                                    : StrokeStyle(lineWidth: isNext ? 1.5 : 0.8)
                            )
                    )
                }
            }

            if !entry.skipped.isEmpty {
                HStack(spacing: 5) {
                    Text("跳过")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(entry.skipped) { item in
                        Text(item.glyph)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.85))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(0.05))
                            )
                    }
                    Text("超4码取前三末一")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary.opacity(0.8))
                }
            }

            Text(entry.ruleSummary)
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)
        }
        .frame(width: 276, alignment: .leading)
    }

    private var rightKeyboardColumn: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("键位分布（首笔定区）")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if let onOpenMap {
                    Button("2分钟地图") {
                        onOpenMap()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 10, weight: .medium))
                }
            }

            MiniKeyboardView(
                steps: entry.steps,
                completedCount: practiceTypedCount,
                activeStepIndex: activeStepIndex
            )

            if case .wubiPractice(_, let typed, let mismatch) = mode {
                practiceBar(typed: typed, mismatch: mismatch)
            } else {
                Text("按 Tab 原地跟打 · ↓/↑ 收起拆字卡")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 278, alignment: .leading)
    }

    private func practiceBar(typed: String, mismatch: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text("跟打")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                HStack(spacing: 4) {
                    ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                        let filled = idx < typed.count
                        let isCurrent = idx == typed.count
                        Text(filled ? step.key : (isCurrent ? step.key : "·"))
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(
                                filled ? .white : (isCurrent ? step.zone.tintColor : .secondary.opacity(0.5))
                            )
                            .frame(width: 20, height: 20)
                            .background(
                                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                    .fill(filled ? Color.green : (isCurrent ? step.zone.tintColor.opacity(0.16) : Color.primary.opacity(0.05)))
                            )
                    }
                }

                Spacer()

                if let mismatch {
                    Text("按成了 \(mismatch)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.red)
                }
            }

            Text("敲完自动上屏 · Space 跳过 · Esc 退出跟打")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
    }
}
