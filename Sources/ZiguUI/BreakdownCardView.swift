import SwiftUI
import ZiguEngine

/// 随行拆字卡：以一眼可读的视觉层级展示“怎么拆 + 为什么这么拆 + 键位在哪”。
public struct BreakdownCardView: View {
    public let entry: CharacterEntry
    public let mode: InputMode
    public let mastery: MasteryRecord

    public init(entry: CharacterEntry, mode: InputMode, mastery: MasteryRecord) {
        self.entry = entry
        self.mode = mode
        self.mastery = mastery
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
        VStack(alignment: .leading, spacing: 10) {
            headerSection
            stepsSection
            if !entry.skipped.isEmpty {
                skippedSection
            }
            ruleSummarySection
            MiniKeyboardView(
                steps: entry.steps,
                completedCount: practiceTypedCount,
                activeStepIndex: activeStepIndex
            )
            if case .wubiPractice(_, let typed, let mismatch) = mode {
                practiceBar(typed: typed, mismatch: mismatch)
            }
        }
        .padding(12)
        .frame(width: 300, alignment: .leading)
    }

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(entry.char)
                .font(.system(size: 32, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.wubiFull.uppercased())
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .tracking(1.2)

                    if let short = entry.wubiShort, short != entry.wubiFull {
                        Text("简 \(short.uppercased())")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(Color.primary.opacity(0.06))
                            )
                    }
                }

                HStack(spacing: 6) {
                    Text(entry.pinyin.joined(separator: " / "))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    if let tag = entry.tag {
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(Color.accentColor.opacity(0.12))
                            )
                    }

                    Spacer()

                    if mastery.practicedCount > 0 {
                        Label("\(mastery.practicedCount)", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.green)
                    }
                }
            }
        }
    }

    private var stepsSection: some View {
        HStack(spacing: 6) {
            ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                let isDone = index < practiceTypedCount
                let isNext = activeStepIndex == index
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        Text(step.key)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                        Text(step.isRecognitionCode ? "识" : step.root)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(isDone ? .white : step.zone.tintColor)

                    Text(step.note ?? step.zone.displayName)
                        .font(.system(size: 9))
                        .foregroundStyle(isDone ? Color.white.opacity(0.88) : .secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isDone ? Color.green.opacity(0.85) : step.zone.tintColor.opacity(isNext ? 0.22 : 0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isDone ? Color.green : step.zone.tintColor.opacity(isNext ? 0.95 : 0.35),
                            style: step.isRecognitionCode
                                ? StrokeStyle(lineWidth: isNext ? 1.5 : 1, dash: [3, 2])
                                : StrokeStyle(lineWidth: isNext ? 1.5 : 0.8)
                        )
                )
            }
        }
    }

    private var skippedSection: some View {
        HStack(spacing: 6) {
            Text("跳过")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(entry.skipped) { item in
                Text(item.glyph)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.85))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
            }
            Text("超4码取前三末一")
                .font(.system(size: 10))
                .foregroundStyle(.secondary.opacity(0.8))
        }
    }

    private var ruleSummarySection: some View {
        Text(entry.ruleSummary)
            .font(.system(size: 11.5))
            .foregroundStyle(.primary.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
            .lineSpacing(2)
    }

    private func practiceBar(typed: String, mismatch: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("原地跟打")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                HStack(spacing: 4) {
                    ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                        let filled = idx < typed.count
                        let isCurrent = idx == typed.count
                        Text(filled ? step.key : (isCurrent ? step.key : "·"))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(
                                filled ? .white : (isCurrent ? step.zone.tintColor : .secondary.opacity(0.5))
                            )
                            .frame(width: 22, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(filled ? Color.green : (isCurrent ? step.zone.tintColor.opacity(0.16) : Color.primary.opacity(0.05)))
                            )
                    }
                }

                Spacer()

                if let mismatch {
                    Text("按成了 \(mismatch)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.red)
                }
            }

            Text("按提示敲完自动上屏 · Space 直接跳过 · Esc 返回")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.07))
        )
    }
}
