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

