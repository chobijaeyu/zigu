import SwiftUI
import ZiguEngine

/// 三种拆字落键动效风格，用于沙盒内同屏对比手感。
public enum SplitMotionStyle: String, CaseIterable, Identifiable, Sendable {
    case arcDrop       // 版本 A：抛物线落键（书墨轻盈感）
    case magneticSnap  // 版本 B：磁吸拆装（机械爽感 + 跳过废屑）
    case beamTrace     // 版本 C：光弧投射（极客克制感）

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .arcDrop:      return "A · 抛物线落键"
        case .magneticSnap: return "B · 磁吸拆装"
        case .beamTrace:    return "C · 光弧投射"
        }
    }

    public var subtitle: String {
        switch self {
        case .arcDrop:      return "整字淡化为水印，部件按笔顺划出抛物线落入键帽并触发按下回弹"
        case .magneticSnap: return "整字先爆开成积木（跳过部件灰显飘散），停顿半拍后磁吸弹射装入键帽"
        case .beamTrace:    return "部件留在上方，依次射出彩色光弧与星点精准点亮对应键帽（低干扰）"
        }
    }

    public var baseDuration: TimeInterval {
        switch self {
        case .arcDrop:      return 1.55
        case .magneticSnap: return 1.25
        case .beamTrace:    return 1.30
        }
    }
}

/// 动效实验室状态模型（使用 ObservableObject 兼容纯 CommandLineTools 编译）。
public final class SplitAnimationLabModel: ObservableObject {
    public let sampleEntries: [CharacterEntry]
    @Published public var selectedChar: String
    @Published public var style: SplitMotionStyle = .arcDrop
    @Published public var slowMotion: Bool = false
    @Published public var playStartDate: Date = Date()
    @Published public var keyCenters: [String: CGPoint] = [:]

    public var currentEntry: CharacterEntry {
        sampleEntries.first(where: { $0.char == selectedChar }) ?? sampleEntries[0]
    }

    public var effectiveDuration: TimeInterval {
        style.baseDuration * (slowMotion ? 2.0 : 1.0)
    }

    public init(entries: [CharacterEntry]) {
        let preferredOrder = ["照", "沐", "赢", "字", "骨", "尴", "尬", "笔"]
        var picked: [CharacterEntry] = []
        for ch in preferredOrder {
            if let found = entries.first(where: { $0.char == ch }) {
                picked.append(found)
            }
        }
        if picked.isEmpty {
            picked = Array(entries.prefix(6))
        }
        self.sampleEntries = picked
        self.selectedChar = picked.first?.char ?? "照"
    }

    public func selectCharacter(_ char: String) {
        selectedChar = char
        replay()
    }

    public func selectStyle(_ newStyle: SplitMotionStyle) {
        style = newStyle
        replay()
    }

    public func toggleSlowMotion() {
        slowMotion.toggle()
        replay()
    }

    public func replay() {
        playStartDate = Date()
    }
}

private struct KeyCenterPreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGPoint] = [:]
    static func reduce(value: inout [String: CGPoint], nextValue: () -> [String: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 拆字动效实验室视图：同屏切换 3 种动效风格 + 选字 + 重播 / 0.5x 慢放。
public struct SplitAnimationLabView: View {
    @ObservedObject public var model: SplitAnimationLabModel
    public var onDismiss: () -> Void

    private let keyboardRows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    public init(model: SplitAnimationLabModel, onDismiss: @escaping () -> Void) {
        self.model = model
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar
            stylePickerBar
            characterPickerBar

            TimelineView(.animation) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(model.playStartDate))
                let progress = min(1.0, elapsed / max(0.2, model.effectiveDuration))
                stageCanvas(progress: progress)
            }

            footerBar
        }
        .padding(18)
        .frame(width: 680)
    }

    // MARK: - Controls

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("拆字动效实验室")
                    .font(.system(size: 17, weight: .bold))
                Text("对比 3 种「汉字拆分 → 落入键盘」视觉方案，选出最顺眼的手感")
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

    private var stylePickerBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(SplitMotionStyle.allCases) { item in
                    let active = model.style == item
                    Button {
                        model.selectStyle(item)
                    } label: {
                        Text(item.title)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? .white : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    model.toggleSlowMotion()
                } label: {
                    Text(model.slowMotion ? "0.5× 慢放中" : "1.0× 原速")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("重播") {
                    model.replay()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Text(model.style.subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var characterPickerBar: some View {
        HStack(spacing: 6) {
            Text("演示汉字：")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)

            ForEach(model.sampleEntries) { entry in
                let selected = entry.char == model.selectedChar
                Button {
                    model.selectCharacter(entry.char)
                } label: {
                    HStack(spacing: 4) {
                        Text(entry.char)
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .opacity(0.8)
                    }
                    .foregroundStyle(selected ? .white : .primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selected ? Color.accentColor : Color.primary.opacity(0.05))
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - Animation Stage

    private func stageCanvas(progress t: Double) -> some View {
        let entry = model.currentEntry
        let stageWidth: CGFloat = 644
        let sourceCenter = CGPoint(x: stageWidth / 2, y: 74)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.9)
                )

            // 1. 底层静态布局：上方整字舞台 + 下方 25 键键盘
            VStack(spacing: 18) {
                sourceCharacterArea(entry: entry, progress: t)
                    .frame(height: 126)

                stageKeyboard(entry: entry, progress: t)
                    .padding(.bottom, 14)
            }
            .frame(width: stageWidth)

            // 2. 覆盖动效层（根据 3 种风格渲染飞行部件 / 跳过废屑 / 光弧轨迹）
            switch model.style {
            case .arcDrop:
                arcDropOverlay(entry: entry, sourceCenter: sourceCenter, progress: t)
            case .magneticSnap:
                magneticSnapOverlay(entry: entry, sourceCenter: sourceCenter, progress: t)
            case .beamTrace:
                beamTraceOverlay(entry: entry, sourceCenter: sourceCenter, progress: t)
            }
        }
        .frame(width: stageWidth, height: 320)
        .coordinateSpace(name: "splitStage")
        .onPreferenceChange(KeyCenterPreferenceKey.self) { centers in
            if centers != model.keyCenters {
                model.keyCenters = centers
            }
        }
    }

    private func sourceCharacterArea(entry: CharacterEntry, progress t: Double) -> some View {
        let charOpacity: Double
        let charScale: CGFloat

        switch model.style {
        case .arcDrop:
            let fade = clamp01((t - 0.10) / 0.16)
            charOpacity = 1.0 - 0.84 * fade
            charScale = 1.0 + 0.05 * sin(fade * .pi)
        case .magneticSnap:
            let crack = clamp01((t - 0.06) / 0.12)
            charOpacity = 1.0 - 0.88 * crack
            charScale = 1.0 - 0.10 * crack
        case .beamTrace:
            charOpacity = 0.95
            charScale = 1.0
        }

        return VStack(spacing: 6) {
            Text(entry.char)
                .font(.system(size: 56, weight: .semibold))
                .opacity(charOpacity)
                .scaleEffect(charScale)
                .padding(.top, 10)

            if model.style == .beamTrace {
                // 版本 C：上方固定展示彩色部件条，从每个部件射出光弧
                HStack(spacing: 8) {
                    ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                        let stepStart = 0.12 + Double(idx) * 0.17
                        let active = t >= stepStart
                        HStack(spacing: 4) {
                            Text("\(idx + 1)")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .opacity(0.8)
                            Text(step.isRecognitionCode ? "识(\(step.zonePositionLabel))" : step.root)
                                .font(.system(size: 12, weight: .semibold))
                            Text(step.key)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                        .foregroundStyle(active ? .white : step.zone.tintColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(active ? step.zone.tintColor : step.zone.tintColor.opacity(0.14))
                        )
                        .scaleEffect(active ? 1.04 : 0.96)
                    }
                }
            } else {
                Text(entry.ruleSummary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 20)
            }
        }
    }

    private func stageKeyboard(entry: CharacterEntry, progress t: Double) -> some View {
        VStack(spacing: 6) {
            ForEach(Array(keyboardRows.enumerated()), id: \.offset) { rowIdx, row in
                HStack(spacing: 6) {
                    if rowIdx == 1 {
                        Spacer().frame(width: 20)
                    } else if rowIdx == 2 {
                        Spacer().frame(width: 48)
                    }
                    ForEach(row, id: \.self) { key in
                        stageKeyCap(key: key, entry: entry, progress: t)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 18)
    }

    private func stageKeyCap(key: String, entry: CharacterEntry, progress t: Double) -> some View {
        let isWubiKey = key != "Z"
        let zone = WubiZone.zone(for: key)
        let matchingSteps = entry.steps.enumerated().filter { $0.element.key == key }

        // 计算该键帽是否已被击中及击中后的回弹时间
        let landedSteps = matchingSteps.filter { idx, _ in
            t >= landingTime(forStep: idx)
        }
        let isLit = !landedSteps.isEmpty
        let latestLanding = landedSteps.map { landingTime(forStep: $0.offset) }.max()
        let timeSinceImpact = latestLanding.map { max(0, t - $0) } ?? 1.0
        let squish: CGFloat = isLit && timeSinceImpact < 0.14
            ? 1.0 - 0.13 * sin((timeSinceImpact / 0.14) * .pi)
            : 1.0
        let rippleProgress: Double = isLit && timeSinceImpact < 0.24 ? (timeSinceImpact / 0.24) : 0.0

        return ZStack {
            if rippleProgress > 0 && rippleProgress < 1.0 {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(zone.tintColor.opacity(1.0 - rippleProgress), lineWidth: 2)
                    .scaleEffect(1.0 + 0.35 * rippleProgress)
            }

            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isLit ? zone.tintColor : (isWubiKey ? zone.tintColor.opacity(0.08) : Color.primary.opacity(0.03)))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isLit ? zone.tintColor : (isWubiKey ? zone.tintColor.opacity(0.28) : Color.primary.opacity(0.08)),
                            lineWidth: isLit ? 1.4 : 0.8
                        )
                )

            VStack(spacing: 1) {
                HStack(spacing: 2) {
                    Text(key)
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    if let first = landedSteps.first {
                        Text("\(first.offset + 1)")
                            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                            .padding(.horizontal, 3)
                            .background(Capsule().fill(Color.white.opacity(0.25)))
                    }
                }
                .foregroundStyle(isLit ? .white : (isWubiKey ? zone.tintColor.opacity(0.9) : .secondary.opacity(0.4)))

                if let last = landedSteps.last {
                    Text(last.element.isRecognitionCode ? "识" : last.element.root)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: 54, height: 42)
        .scaleEffect(squish)
        .background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named("splitStage"))
                Color.clear.preference(
                    key: KeyCenterPreferenceKey.self,
                    value: [key: CGPoint(x: frame.midX, y: frame.midY)]
                )
            }
        )
    }

    // MARK: - Style A: 抛物线落键 (Arc Drop)

    @ViewBuilder
    private func arcDropOverlay(entry: CharacterEntry, sourceCenter: CGPoint, progress t: Double) -> some View {
        // 跳过部件轻轻向两侧淡出
        ForEach(Array(entry.skipped.enumerated()), id: \.offset) { idx, item in
            let u = clamp01((t - 0.14) / 0.35)
            if u > 0 && u < 1 {
                let offsetX = CGFloat(idx - entry.skipped.count / 2) * 34 + CGFloat(u * 18) * (idx % 2 == 0 ? -1 : 1)
                let offsetY = CGFloat(u * 26)
                Text("跳过 \(item.glyph)")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
                    .opacity((1.0 - u) * 0.9)
                    .position(x: sourceCenter.x + offsetX, y: sourceCenter.y + 10 + offsetY)
            }
        }

        // 各取码部件沿二次贝塞尔抛物线依次落键
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let startT = 0.16 + Double(idx) * 0.16
            let endT = landingTime(forStep: idx)
            let rawU = clamp01((t - startT) / max(0.05, endT - startT))
            let eased = easeInOutCubic(rawU)

            if t >= startT && rawU < 1.0, let target = model.keyCenters[step.key] {
                let origin = splitOrigin(for: idx, total: entry.steps.count, around: sourceCenter, spread: 18)
                let control = CGPoint(
                    x: (origin.x + target.x) * 0.5,
                    y: min(origin.y, target.y) - 62
                )
                let pos = quadBezier(p0: origin, p1: control, p2: target, t: eased)
                let angle = Angle(degrees: sin(eased * .pi) * (target.x >= origin.x ? 10 : -10))

                flyingRootChip(step: step, index: idx)
                    .scaleEffect(1.08 - 0.24 * eased)
                    .rotationEffect(angle)
                    .position(pos)
            }
        }
    }

    // MARK: - Style B: 磁吸拆装 (Magnetic Snap)

    @ViewBuilder
    private func magneticSnapOverlay(entry: CharacterEntry, sourceCenter: CGPoint, progress t: Double) -> some View {
        // 阶段 1 (0.06..0.24): 向外爆开；阶段 2 (0.24..0.38): 悬停看清；阶段 3 (0.38..end): 磁吸弹射
        let explodeU = easeOutBack(clamp01((t - 0.06) / 0.18))

        // 跳过部件变灰划掉并飘散
        ForEach(Array(entry.skipped.enumerated()), id: \.offset) { idx, item in
            let drift = clamp01((t - 0.18) / 0.34)
            if t >= 0.08 && drift < 1.0 {
                let baseX = sourceCenter.x + CGFloat(idx - (entry.skipped.count - 1) / 2) * 44 * CGFloat(explodeU)
                let baseY = sourceCenter.y + 34 * CGFloat(explodeU) + CGFloat(drift * 22)
                Text(item.glyph)
                    .font(.system(size: 12, weight: .medium))
                    .strikethrough(drift > 0.15, color: .secondary)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .opacity(1.0 - drift)
                    .position(x: baseX, y: baseY)
            }
        }

        // 有效取码部件：爆开 -> 悬停 -> 直线磁吸
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let snapStart = 0.38 + Double(idx) * 0.10
            let snapEnd = landingTime(forStep: idx)
            let snapU = easeInCubic(clamp01((t - snapStart) / max(0.05, snapEnd - snapStart)))

            if t >= 0.06 && snapU < 1.0, let target = model.keyCenters[step.key] {
                let exploded = splitOrigin(for: idx, total: entry.steps.count, around: sourceCenter, spread: 54)
                let currentExploded = CGPoint(
                    x: lerp(sourceCenter.x, exploded.x, CGFloat(explodeU)),
                    y: lerp(sourceCenter.y, exploded.y, CGFloat(explodeU))
                )
                let pos = CGPoint(
                    x: lerp(currentExploded.x, target.x, CGFloat(snapU)),
                    y: lerp(currentExploded.y, target.y, CGFloat(snapU))
                )

                flyingRootChip(step: step, index: idx)
                    .scaleEffect(t < snapStart ? (0.75 + 0.30 * CGFloat(explodeU)) : (1.05 - 0.25 * CGFloat(snapU)))
                    .position(pos)
            }
        }
    }

    // MARK: - Style C: 光弧投射 (Beam Trace)

    @ViewBuilder
    private func beamTraceOverlay(entry: CharacterEntry, sourceCenter: CGPoint, progress t: Double) -> some View {
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let startT = 0.12 + Double(idx) * 0.17
            let endT = landingTime(forStep: idx)
            let rawU = clamp01((t - startT) / max(0.05, endT - startT))
            let eased = easeOutCubic(rawU)

            if t >= startT, let target = model.keyCenters[step.key] {
                let badgeOrigin = CGPoint(
                    x: sourceCenter.x + CGFloat(idx - (entry.steps.count - 1) / 2) * 84,
                    y: sourceCenter.y + 38
                )
                let control = CGPoint(
                    x: (badgeOrigin.x + target.x) * 0.5,
                    y: (badgeOrigin.y + target.y) * 0.5 - 24
                )

                // 持久淡色光弧
                Path { path in
                    path.move(to: badgeOrigin)
                    path.addQuadCurve(to: target, control: control)
                }
                .trimmedPath(from: 0, to: CGFloat(eased))
                .stroke(
                    step.zone.tintColor.opacity(rawU < 1.0 ? 0.85 : 0.35),
                    style: StrokeStyle(lineWidth: rawU < 1.0 ? 2.4 : 1.4, lineCap: .round)
                )

                // 飞行前沿光点
                if rawU < 1.0 {
                    let sparkPos = quadBezier(p0: badgeOrigin, p1: control, p2: target, t: eased)
                    Circle()
                        .fill(step.zone.tintColor)
                        .frame(width: 9, height: 9)
                        .shadow(color: step.zone.tintColor.opacity(0.8), radius: 5)
                        .position(sparkPos)
                }
            }
        }
    }

    // MARK: - Shared Helpers

    private func flyingRootChip(step: WubiKeyStep, index: Int) -> some View {
        HStack(spacing: 3) {
            Text(step.isRecognitionCode ? "识" : step.root)
                .font(.system(size: 14, weight: .bold))
            Text(step.key)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(step.zone.tintColor)
                .shadow(color: step.zone.tintColor.opacity(0.4), radius: 6, y: 3)
        )
    }

    private func landingTime(forStep index: Int) -> Double {
        switch model.style {
        case .arcDrop:
            return 0.16 + Double(index) * 0.16 + 0.32
        case .magneticSnap:
            return 0.38 + Double(index) * 0.10 + 0.18
        case .beamTrace:
            return 0.12 + Double(index) * 0.17 + 0.24
        }
    }

    private func splitOrigin(for index: Int, total: Int, around center: CGPoint, spread: CGFloat) -> CGPoint {
        guard total > 1 else { return center }
        let angle = -Double.pi * 0.75 + Double(index) * (Double.pi * 1.5 / Double(max(1, total - 1)))
        return CGPoint(
            x: center.x + CGFloat(cos(angle)) * spread,
            y: center.y + CGFloat(sin(angle)) * (spread * 0.45)
        )
    }

    private func quadBezier(p0: CGPoint, p1: CGPoint, p2: CGPoint, t: Double) -> CGPoint {
        let mt = 1.0 - t
        let x = mt * mt * p0.x + 2 * mt * t * p1.x + t * t * p2.x
        let y = mt * mt * p0.y + 2 * mt * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    private func clamp01(_ x: Double) -> Double {
        min(1.0, max(0.0, x))
    }

    private func easeInCubic(_ t: Double) -> Double {
        t * t * t
    }

    private func easeOutCubic(_ t: Double) -> Double {
        1.0 - pow(1.0 - t, 3)
    }

    private func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easeOutBack(_ t: Double) -> Double {
        let c1 = 1.70158
        let c3 = c1 + 1.0
        return 1.0 + c3 * pow(t - 1.0, 3) + c1 * pow(t - 1.0, 2)
    }

    private var footerBar: some View {
        HStack {
            Text("快捷键：Space 重播当前动效 · 1/2/3 切换 A/B/C 风格 · Esc 关闭")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}
