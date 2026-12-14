import SwiftUI
import ZiguEngine

// MARK: - 2 分钟五区方向热身（可选，不污染正式学习账本）

public final class ZoneWarmupModel: ObservableObject {
    public enum Step: Equatable {
        case anchorFJ
        case findZone(index: Int)
        case miniDemo(typedCount: Int)
        case done
    }

    public let zones: [WubiZone] = [.heng, .shu, .pie, .na, .zhe]
    @Published public var step: Step = .anchorFJ
    @Published public var feedback: String = "先用双手食指摸到键盘上的 F 和 J 凸点，按任意键开始"
    @Published public var isWrongFlash: Bool = false

    private let demoSequence: [(char: String, root: String, key: String, hint: String)] = [
        ("今", "人", "W", "「今」上面是人，撇区左上方 W"),
        ("天", "大", "D", "「天」下面是大，横区 F 左边 D"),
        ("全", "人", "W", "现在换新字「全」：上面也是人，试试按出它！")
    ]

    public init() {}

    public func reset() {
        step = .anchorFJ
        feedback = "先用双手食指摸到键盘上的 F 和 J 凸点，按任意键开始"
        isWrongFlash = false
    }

    public var currentCue: KeyboardCue {
        switch step {
        case .anchorFJ:
            return .neutral(showZoneAnchors: true)
        case .findZone(let idx):
            let z = zones[min(idx, zones.count - 1)]
            return .zone(z, showZoneAnchors: true)
        case .miniDemo(let count):
            guard count < demoSequence.count else { return .neutral(showZoneAnchors: true) }
            let item = demoSequence[count]
            let zone = WubiZone.zone(for: item.key)
            // 第三步「全」只亮分区不亮具体键，让用户立刻体验迁移感
            return count == 2
                ? .zone(zone, showZoneAnchors: true)
                : .key(item.key, zone: zone, showZoneAnchors: true)
        case .done:
            return .neutral(showZoneAnchors: true)
        }
    }

    public var currentPrompt: String {
        switch step {
        case .anchorFJ:
            return "第 1 步：找到中线基准键 F 和 J"
        case .findZone(let idx):
            let z = zones[min(idx, zones.count - 1)]
            return "第 2 步（\(idx + 1)/5）：看到「\(z.strokeSymbol) \(z.displayName)」，往「\(z.directionHint)」按任意一键"
        case .miniDemo(let count):
            guard count < demoSequence.count else { return "热身完成" }
            return "第 3 步（\(count + 1)/3）：\(demoSequence[count].hint)"
        case .done:
            return "2 分钟方向热身完成！"
        }
    }

    public func handleKey(_ ch: Character) {
        let upper = String(ch).uppercased()
        isWrongFlash = false

        switch step {
        case .anchorFJ:
            step = .findZone(index: 0)
            feedback = "很好！现在不背字根，只练五个方向——按中该区任意一键就过"

        case .findZone(let idx):
            let targetZone = zones[min(idx, zones.count - 1)]
            if let pressedZone = WubiZone.zoneIfValid(for: upper), pressedZone == targetZone {
                if idx + 1 < zones.count {
                    step = .findZone(index: idx + 1)
                    feedback = "方向对了（\(upper) 在\(targetZone.displayName)），继续下一个区！"
                } else {
                    step = .miniDemo(typedCount: 0)
                    feedback = "五个方向全部命中！最后体验一次「今 → 天 → 全」"
                }
            } else {
                isWrongFlash = true
                feedback = "按了 \(upper)，请往「\(targetZone.directionHint)」找\(targetZone.displayName)（\(targetZone.keys.joined(separator: " "))）"
            }

        case .miniDemo(let count):
            guard count < demoSequence.count else {
                step = .done
                return
            }
            let target = demoSequence[count]
            if upper == target.key {
                if count + 1 < demoSequence.count {
                    step = .miniDemo(typedCount: count + 1)
                    feedback = "漂亮！「\(target.char)」里的「\(target.root)」就是 \(target.key)"
                } else {
                    step = .done
                    feedback = "你刚刚自己推出了没学过的「全」首码 W！回到日常打字，随时按 Tab 练一块就行。"
                }
            } else {
                isWrongFlash = true
                feedback = "按了 \(upper)，再想想「\(target.root)」在哪（提示：\(target.key)）"
            }

        case .done:
            break
        }
    }
}

public struct ZoneWarmupView: View {
    @ObservedObject public var model: ZoneWarmupModel
    public var onClose: () -> Void

    public init(model: ZoneWarmupModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("2 分钟五区方向热身")
                        .font(.system(size: 17, weight: .bold))
                    Text("不背字根表，只记住手往哪个方向伸（热身不计入正式掌握度）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("跳过 / 关闭", action: onClose)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(model.currentPrompt)
                    .font(.system(size: 14, weight: .semibold))
                Text(model.feedback)
                    .font(.system(size: 12))
                    .foregroundStyle(model.isWrongFlash ? .red : .secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )

            MiniKeyboardCueView(cue: model.currentCue)

            HStack {
                Text("直接敲键盘字母作答")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                if model.step == .done {
                    Button("开始日常打字", action: onClose)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                } else {
                    Button("重头开始") { model.reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

// MARK: - Day 14 留出盲测（检验「看字找键」真实迁移能力）

public struct BlindQuizResult: Equatable, Sendable {
    public let question: BlindQuizQuestion
    public let pressedKey: String?
    public let exactHit: Bool
    public let zoneHit: Bool
}

public final class BlindQuizModel: ObservableObject {
    @Published public var questions: [BlindQuizQuestion] = []
    @Published public var currentIndex: Int = 0
    @Published public var results: [BlindQuizResult] = []
    @Published public var lastRevealText: String?

    public init() {}

    public func start(history: LearningHistory, catalog: TeachingCatalog) {
        questions = LearningPolicy.generateBlindQuiz(history: history, catalog: catalog, limit: 10)
        currentIndex = 0
        results = []
        lastRevealText = nil
    }

    public var isFinished: Bool {
        !questions.isEmpty && currentIndex >= questions.count
    }

    public var currentQuestion: BlindQuizQuestion? {
        guard questions.indices.contains(currentIndex) else { return nil }
        return questions[currentIndex]
    }

    public func submitKey(_ ch: Character) {
        guard let q = currentQuestion else { return }
        let pressed = String(ch).uppercased()
        let exact = (pressed == q.expectedKey)
        let zoneHit: Bool = {
            guard let pz = WubiZone.zoneIfValid(for: pressed),
                  let ez = WubiZone.zoneIfValid(for: q.expectedKey) else {
                return false
            }
            return pz == ez
        }()
        results.append(BlindQuizResult(question: q, pressedKey: pressed, exactHit: exact, zoneHit: zoneHit))
        lastRevealText = "\(q.char) 第\(q.stepOffset + 1)码「\(q.rootGlyph)」= \(q.expectedKey)（你按了 \(pressed)\(exact ? " ✓" : (zoneHit ? " · 同区偏键" : " · 跨区"))）"
        currentIndex += 1
    }

    public func skipCurrent() {
        guard let q = currentQuestion else { return }
        results.append(BlindQuizResult(question: q, pressedKey: nil, exactHit: false, zoneHit: false))
        lastRevealText = "跳过：\(q.char) 第\(q.stepOffset + 1)码「\(q.rootGlyph)」= \(q.expectedKey)"
        currentIndex += 1
    }
}

public struct BlindQuizView: View {
    @ObservedObject public var model: BlindQuizModel
    public var onClose: () -> Void

    public init(model: BlindQuizModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Day 14 留出盲测")
                        .font(.system(size: 17, weight: .bold))
                    Text("只看没练过的新字，无色标、无键盘提示，首键锁定结果")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("关闭", action: onClose)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            if model.questions.isEmpty {
                Text("当前暂无未曝光的新载字样本，请先日常练习后再测。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 24)
            } else if model.isFinished {
                summaryView
            } else if let q = model.currentQuestion {
                VStack(spacing: 10) {
                    Text("第 \(model.currentIndex + 1) / \(model.questions.count) 题")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)

                    Text(q.char)
                        .font(.system(size: 56, weight: .semibold))

                    Text("请直接敲出它的第 \(q.stepOffset + 1) 码")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.primary)

                    if let reveal = model.lastRevealText {
                        Text("上题揭晓：\(reveal)")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )

                HStack {
                    Text("直接敲字母键提交（不显示键盘提示）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("跳过本题") { model.skipCurrent() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var summaryView: some View {
        let total = max(1, model.results.count)
        let exactCount = model.results.filter(\.exactHit).count
        let zoneCount = model.results.filter(\.zoneHit).count
        let secondCodeItems = model.results.filter { $0.question.stepOffset == 1 }
        let secondHits = secondCodeItems.filter(\.exactHit).count
        let passed = (exactCount * 10 >= total * 8) && (zoneCount * 10 >= total * 9)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(passed ? "迁移能力达标" : "继续巩固同区定位与换字拆根")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(passed ? .green : .orange)
                Spacer()
                Text("样本 \(model.results.count) 题")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 16) {
                statPill(title: "新字精确命中", value: "\(exactCount)/\(model.results.count)", target: "目标 ≥ 8/10")
                statPill(title: "首次分区命中", value: "\(zoneCount)/\(model.results.count)", target: "目标 ≥ 9/10")
                if !secondCodeItems.isEmpty {
                    statPill(title: "第二码命中", value: "\(secondHits)/\(secondCodeItems.count)", target: "目标 ≥ 75%")
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(model.results.enumerated()), id: \.offset) { idx, r in
                        HStack {
                            Text("\(idx + 1). \(r.question.char)（第\(r.question.stepOffset + 1)码「\(r.question.rootGlyph)」= \(r.question.expectedKey)）")
                                .font(.system(size: 11.5))
                            Spacer()
                            Text(r.pressedKey ?? "跳过")
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(r.exactHit ? .green : (r.zoneHit ? .orange : .red))
                        }
                    }
                }
            }
            .frame(maxHeight: 160)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private func statPill(title: String, value: String, target: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .bold, design: .monospaced))
            Text(target).font(.system(size: 9.5)).foregroundStyle(.secondary)
        }
    }
}
