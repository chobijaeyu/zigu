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
        case .arcDrop:      return "真笔画先掰开 → 统一收束为键帽 → 沿抛物线依次嵌入键盘并回弹"
        case .magneticSnap: return "真笔画先爆开（跳过笔画变灰飘散）→ 统一成键帽 → 磁吸弹射嵌入键盘"
        case .beamTrace:    return "真笔画保持掰开悬停态，从每个部件质心射出光弧精准点亮目标键帽"
        }
    }

    public var baseDuration: TimeInterval {
        switch self {
        case .arcDrop:      return 1.95
        case .magneticSnap: return 1.65
        case .beamTrace:    return 1.65
        }
    }
}

/// 动效倍速档位：默认 0.75×，兼顾看清拆分细节与轻快节奏。
public enum PlaybackSpeed: Double, CaseIterable, Identifiable, Sendable {
    case half = 0.5
    case threeQuarter = 0.75
    case normal = 1.0

    public var id: Double { rawValue }

    public var label: String {
        switch self {
        case .half:         return "0.5×"
        case .threeQuarter: return "0.75×"
        case .normal:       return "1.0×"
        }
    }
}

/// 动效实验室状态模型（使用 ObservableObject 兼容纯 CommandLineTools 编译）。
public final class SplitAnimationLabModel: ObservableObject {
    public let sampleEntries: [CharacterEntry]
    public let strokeLibrary: [String: CharacterStrokeData]

    @Published public var selectedChar: String
    @Published public var style: SplitMotionStyle = .magneticSnap
    @Published public var speed: PlaybackSpeed = .threeQuarter
    @Published public var playStartDate: Date = Date()
    @Published public var keyCenters: [String: CGPoint] = [:]

    public var currentEntry: CharacterEntry {
        sampleEntries.first(where: { $0.char == selectedChar }) ?? sampleEntries[0]
    }

    public var currentStrokeData: CharacterStrokeData? {
        strokeLibrary[currentEntry.char]
    }

    public var effectiveDuration: TimeInterval {
        style.baseDuration / speed.rawValue
    }

    public init(entries: [CharacterEntry]) {
        self.strokeLibrary = StrokeDataStore.loadBundledDemo()
        let preferredOrder = ["照", "赢", "沐", "字", "骨", "尴", "尬", "笔"]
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

    public func hasRealStrokes(_ char: String) -> Bool {
        strokeLibrary[char] != nil
    }

    public func selectCharacter(_ char: String) {
        selectedChar = char
        replay()
    }

    public func selectStyle(_ newStyle: SplitMotionStyle) {
        style = newStyle
        replay()
    }

    public func selectSpeed(_ newSpeed: PlaybackSpeed) {
        speed = newSpeed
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

/// 拆字动效实验室视图：
/// 统一视觉语言「① 真实笔画物理掰开 → ② 统一收束为飞行键帽 → ③ 精准嵌入键盘并支持重键二次回弹」。
public struct SplitAnimationLabView: View {
    @ObservedObject public var model: SplitAnimationLabModel
    public var onDismiss: () -> Void

    private let keyboardRows: [[String]] = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    private let glyphBoxSize: CGFloat = 94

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
                HStack(spacing: 8) {
                    Text("拆字动效实验室")
                        .font(.system(size: 17, weight: .bold))
                    Text("真拆分 · 统一成键")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor))
                }
                Text("三拍统一动效：① 真笔画物理掰开 → ② 统一收束为键帽 → ③ 精准嵌入键盘（重键二次高亮）")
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
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // 三档倍速选择（默认 0.75×）
                HStack(spacing: 2) {
                    ForEach(PlaybackSpeed.allCases) { spd in
                        let active = model.speed == spd
                        Button {
                            model.selectSpeed(spd)
                        } label: {
                            Text(spd.label)
                                .font(.system(size: 10.5, weight: active ? .bold : .medium, design: .monospaced))
                                .foregroundStyle(active ? .white : .secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(active ? Color.accentColor : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )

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
                let hasVector = model.hasRealStrokes(entry.char)
                Button {
                    model.selectCharacter(entry.char)
                } label: {
                    HStack(spacing: 4) {
                        if hasVector {
                            Circle()
                                .fill(selected ? Color.white : Color.green)
                                .frame(width: 5, height: 5)
                        }
                        Text(entry.char)
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .opacity(0.8)
                    }
                    .foregroundStyle(selected ? .white : .primary)
                    .padding(.horizontal, 8.5)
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
        let strokeData = model.currentStrokeData
        let stageWidth: CGFloat = 644
        let sourceCenter = CGPoint(x: stageWidth / 2, y: 74)

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.035))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.9)
                )

            // 1. 底层静态布局：上方水印参照 + 一句话思路 + 下方 25 键键盘
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    if let strokeData {
                        HanziStrokeClusterView(
                            strokePaths: strokeData.strokes,
                            color: Color.primary.opacity(0.08),
                            size: glyphBoxSize
                        )
                        .frame(height: glyphBoxSize)
                    } else {
                        fallbackSourceCharacter(entry: entry, progress: t)
                            .frame(height: glyphBoxSize)
                    }

                    Text(entry.ruleSummary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 20)
                }
                .padding(.top, 12)
                .frame(height: 138)

                stageKeyboard(entry: entry, progress: t)
                    .padding(.bottom, 14)
            }
            .frame(width: stageWidth)

            // 2. 统一的「真笔画拆分 → 收束成键帽 → 嵌入键盘」覆盖层
            if let strokeData {
                unifiedStrokeAndKeycapOverlay(
                    entry: entry,
                    strokeData: strokeData,
                    sourceCenter: sourceCenter,
                    progress: t
                )
            } else {
                fallbackKeycapOverlay(entry: entry, sourceCenter: sourceCenter, progress: t)
            }
        }
        .frame(width: stageWidth, height: 332)
        .coordinateSpace(name: "splitStage")
        .onPreferenceChange(KeyCenterPreferenceKey.self) { centers in
            if centers != model.keyCenters {
                model.keyCenters = centers
            }
        }
    }

    // MARK: - 统一动效层：真笔画掰开 → 统一变成飞行键帽 → 嵌入目标槽位

    @ViewBuilder
    private func unifiedStrokeAndKeycapOverlay(
        entry: CharacterEntry,
        strokeData: CharacterStrokeData,
        sourceCenter: CGPoint,
        progress t: Double
    ) -> some View {
        let colorPhase = clamp01((t - 0.05) / 0.12)
        let splitPhase = easeOutBack(clamp01((t - 0.13) / 0.19))

        // 1. 被跳过的真实笔画组（如「赢」的月、贝、几）：原位变灰 -> 向下裂开淡出
        ForEach(Array(strokeData.skippedStrokeGroups.enumerated()), id: \.offset) { idx, cluster in
            let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
            let driftU = clamp01((t - 0.24) / 0.30)
            let dropOffset = splitOffset(for: cluster, magnitude: 16 * CGFloat(splitPhase))

            if driftU < 1.0 {
                HanziStrokeClusterView(
                    strokePaths: paths,
                    color: Color.primary.opacity(lerp(0.88, 0.26, CGFloat(colorPhase))),
                    size: glyphBoxSize
                )
                .offset(
                    x: dropOffset.width + CGFloat(idx - 1) * 10 * CGFloat(driftU),
                    y: dropOffset.height + CGFloat(driftU) * 30
                )
                .opacity(1.0 - driftU)
                .position(sourceCenter)
            }
        }

        // 2. 每个五笔步骤：所有步骤采用完全统一的「成键 → 飞入 → 落键」语言
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let cluster = idx < strokeData.stepStrokeGroups.count ? strokeData.stepStrokeGroups[idx] : nil
            let paths = cluster?.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil } ?? []

            let splitSpread: CGFloat = (model.style == .beamTrace) ? 24 : 26
            let offset: CGSize = cluster.map { splitOffset(for: $0, magnitude: splitSpread * CGFloat(splitPhase)) } ?? .zero
            let originInStage: CGPoint = {
                if let cluster, !paths.isEmpty {
                    return CGPoint(
                        x: sourceCenter.x + (CGFloat(cluster.centroidX - 512.0) / 1024.0) * glyphBoxSize + offset.width,
                        y: sourceCenter.y + (CGFloat(cluster.centroidY - 512.0) / 1024.0) * glyphBoxSize + offset.height
                    )
                } else {
                    // 识别码从字形右下角顺势浮出
                    return CGPoint(x: sourceCenter.x + 56, y: sourceCenter.y + 20)
                }
            }()

            let flightStart = flightStartTime(forStep: idx)
            let flightEnd = landingTime(forStep: idx)
            let strokeColor: Color = colorPhase < 0.05 ? Color.primary : step.zone.tintColor

            if model.style == .beamTrace {
                // 版本 C：真笔画保持掰开悬停态，统一从部件质心射出光弧点亮键帽
                if !paths.isEmpty {
                    HanziStrokeClusterView(strokePaths: paths, color: strokeColor, size: glyphBoxSize)
                        .offset(offset)
                        .position(sourceCenter)
                } else if t >= flightStart {
                    flyingKeycapTile(step: step, index: idx)
                        .scaleEffect(0.82)
                        .position(originInStage)
                }

                if t >= flightStart, let target = model.keyCenters[step.key] {
                    let rawU = clamp01((t - flightStart) / max(0.05, flightEnd - flightStart))
                    let eased = easeOutCubic(rawU)
                    let control = CGPoint(
                        x: (originInStage.x + target.x) * 0.5,
                        y: (originInStage.y + target.y) * 0.5 - 24
                    )

                    Path { path in
                        path.move(to: originInStage)
                        path.addQuadCurve(to: target, control: control)
                    }
                    .trimmedPath(from: 0, to: CGFloat(eased))
                    .stroke(
                        step.zone.tintColor.opacity(rawU < 1.0 ? 0.90 : 0.36),
                        style: step.isRecognitionCode
                            ? StrokeStyle(lineWidth: 2.0, lineCap: .round, dash: [5, 3])
                            : StrokeStyle(lineWidth: rawU < 1.0 ? 2.4 : 1.4, lineCap: .round)
                    )

                    if rawU < 1.0 {
                        let sparkPos = quadBezier(p0: originInStage, p1: control, p2: target, t: eased)
                        Circle()
                            .fill(step.zone.tintColor)
                            .frame(width: 9, height: 9)
                            .shadow(color: step.zone.tintColor.opacity(0.85), radius: 5)
                            .position(sparkPos)
                    }
                }
            } else {
                // 版本 A / B：统一的三拍过渡
                // 拍 1 (t < morphStart): 展示原位掰开的真实笔画
                // 拍 2 (morphStart..flightStart): 真笔画淡出同时在质心处收束成统一的「飞行键帽」
                // 拍 3 (flightStart..flightEnd): 统一的「飞行键帽」沿抛物线或磁吸直线精准嵌进目标键位！
                let morphDuration = 0.08
                let morphStart = max(0.22, flightStart - morphDuration)
                let morphU = clamp01((t - morphStart) / morphDuration)

                if !paths.isEmpty && morphU < 1.0 {
                    HanziStrokeClusterView(strokePaths: paths, color: strokeColor, size: glyphBoxSize)
                        .offset(offset)
                        .opacity(1.0 - morphU)
                        .position(sourceCenter)
                }

                if t >= morphStart && t < flightEnd, let target = model.keyCenters[step.key] {
                    let flightU = clamp01((t - flightStart) / max(0.05, flightEnd - flightStart))
                    let pos: CGPoint = {
                        if t < flightStart {
                            return originInStage
                        }
                        if model.style == .arcDrop {
                            let eased = easeInOutCubic(flightU)
                            let control = CGPoint(
                                x: (originInStage.x + target.x) * 0.5,
                                y: min(originInStage.y, target.y) - 54
                            )
                            return quadBezier(p0: originInStage, p1: control, p2: target, t: eased)
                        } else {
                            let eased = easeInCubic(flightU)
                            return CGPoint(
                                x: lerp(originInStage.x, target.x, CGFloat(eased)),
                                y: lerp(originInStage.y, target.y, CGFloat(eased))
                            )
                        }
                    }()

                    let popScale: CGFloat = t < flightStart
                        ? lerp(0.72, 1.04, CGFloat(easeOutBack(morphU)))
                        : lerp(1.04, 1.0, CGFloat(flightU))
                    let tilt: Angle = (model.style == .arcDrop && t >= flightStart)
                        ? Angle(degrees: sin(flightU * .pi) * (target.x >= originInStage.x ? 8 : -8))
                        : .zero

                    flyingKeycapTile(step: step, index: idx)
                        .scaleEffect(popScale)
                        .rotationEffect(tilt)
                        .opacity(t < flightStart ? morphU : 1.0)
                        .position(pos)
                }
            }
        }
    }

    /// 统一的「飞行键帽」：与键盘上的落地键帽保持 1:1 同尺寸、同结构，落地瞬间严丝合缝！
    private func flyingKeycapTile(step: WubiKeyStep, index: Int) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(step.zone.tintColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(step.isRecognitionCode ? 0.85 : 0.35),
                            style: step.isRecognitionCode
                                ? StrokeStyle(lineWidth: 1.3, dash: [3, 2])
                                : StrokeStyle(lineWidth: 1.0)
                        )
                )
                .shadow(color: step.zone.tintColor.opacity(0.45), radius: 7, y: 3)

            VStack(spacing: 1) {
                HStack(spacing: 2) {
                    Text(step.key)
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    Text("\(index + 1)")
                        .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 3)
                        .background(Capsule().fill(Color.white.opacity(0.25)))
                }
                .foregroundStyle(.white)

                Text(step.isRecognitionCode ? "识" : step.root)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 54, height: 42)
    }

    // MARK: - 无矢量笔画数据时的统一飞行键帽回退（如 尴、尬、笔）

    private func fallbackSourceCharacter(entry: CharacterEntry, progress t: Double) -> some View {
        let fade = clamp01((t - 0.12) / 0.16)
        return Text(entry.char)
            .font(.system(size: 56, weight: .semibold))
            .opacity(model.style == .beamTrace ? 0.95 : (1.0 - 0.86 * fade))
    }

    @ViewBuilder
    private func fallbackKeycapOverlay(entry: CharacterEntry, sourceCenter: CGPoint, progress t: Double) -> some View {
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let startT = flightStartTime(forStep: idx)
            let endT = landingTime(forStep: idx)
            let rawU = clamp01((t - startT) / max(0.05, endT - startT))

            if t >= startT && rawU < 1.0, let target = model.keyCenters[step.key] {
                let origin = CGPoint(x: sourceCenter.x + CGFloat(idx - 1) * 26, y: sourceCenter.y)
                let eased = (model.style == .arcDrop) ? easeInOutCubic(rawU) : easeInCubic(rawU)
                let control = CGPoint(x: (origin.x + target.x) * 0.5, y: min(origin.y, target.y) - 52)
                let pos = (model.style == .arcDrop)
                    ? quadBezier(p0: origin, p1: control, p2: target, t: eased)
                    : CGPoint(x: lerp(origin.x, target.x, CGFloat(eased)), y: lerp(origin.y, target.y, CGFloat(eased)))

                flyingKeycapTile(step: step, index: idx)
                    .position(pos)
            }
        }
    }

    // MARK: - Stage Keyboard（支持重复键如「赢 YNKY」的第 1/4 码二次按下回弹与合并标注）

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
        let landedSteps = matchingSteps.filter { idx, _ in t >= landingTime(forStep: idx) }

        let isLit = !landedSteps.isEmpty
        // 关键：取最近一次落地时间，确保重复键（例如「赢」的第 1 码和第 4 码都在 Y）每次落键都重新回弹和扩散色环！
        let latestLanding = landedSteps.map { landingTime(forStep: $0.offset) }.max()
        let timeSinceImpact = latestLanding.map { max(0, t - $0) } ?? 1.0
        let squish: CGFloat = isLit && timeSinceImpact < 0.14
            ? 1.0 - 0.14 * sin((timeSinceImpact / 0.14) * .pi)
            : 1.0
        let rippleProgress: Double = isLit && timeSinceImpact < 0.24 ? (timeSinceImpact / 0.24) : 0.0

        let orderBadge = landedSteps.map { "\($0.offset + 1)" }.joined(separator: "·")
        let rootSummary = landedSteps.map { $0.element.isRecognitionCode ? "识" : $0.element.root }.joined(separator: "/")

        return ZStack {
            if rippleProgress > 0 && rippleProgress < 1.0 {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(zone.tintColor.opacity(1.0 - rippleProgress), lineWidth: 2)
                    .scaleEffect(1.0 + 0.36 * rippleProgress)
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
                    if !orderBadge.isEmpty {
                        Text(orderBadge)
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .padding(.horizontal, 3)
                            .background(Capsule().fill(Color.white.opacity(0.25)))
                    }
                }
                .foregroundStyle(isLit ? .white : (isWubiKey ? zone.tintColor.opacity(0.9) : .secondary.opacity(0.4)))

                if !rootSummary.isEmpty {
                    Text(rootSummary)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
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

    // MARK: - Timing & Math Helpers

    private func flightStartTime(forStep index: Int) -> Double {
        switch model.style {
        case .arcDrop:      return 0.34 + Double(index) * 0.12
        case .magneticSnap: return 0.42 + Double(index) * 0.09
        case .beamTrace:    return 0.28 + Double(index) * 0.13
        }
    }

    private func landingTime(forStep index: Int) -> Double {
        switch model.style {
        case .arcDrop:      return flightStartTime(forStep: index) + 0.22
        case .magneticSnap: return flightStartTime(forStep: index) + 0.16
        case .beamTrace:    return flightStartTime(forStep: index) + 0.20
        }
    }

    private func splitOffset(for cluster: StrokeCluster, magnitude: CGFloat) -> CGSize {
        let dx = CGFloat(cluster.centroidX - 512.0)
        let dy = CGFloat(cluster.centroidY - 512.0)
        let len = max(1.0, hypot(dx, dy))
        return CGSize(width: (dx / len) * magnitude, height: (dy / len) * magnitude)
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

    private func easeInCubic(_ t: Double) -> Double { t * t * t }
    private func easeOutCubic(_ t: Double) -> Double { 1.0 - pow(1.0 - t, 3) }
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
            Text("默认 0.75× 速度 · 绿点字为真笔画拆分 · Space 重播 · 1/2/3 切风格 · Esc 关闭")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}
