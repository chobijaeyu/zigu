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
        case .arcDrop:      return "完整矢量字形染色裂开，真实笔画部件依次划出抛物线落入键帽并回弹"
        case .magneticSnap: return "真实笔画先向四周掰开停顿（跳过笔画变灰飘散），再磁吸弹射装入键帽"
        case .beamTrace:    return "真实笔画保持优雅的拆分悬停态，从每个部件质心射出光弧精准点亮键帽"
        }
    }

    public var baseDuration: TimeInterval {
        switch self {
        case .arcDrop:      return 1.85
        case .magneticSnap: return 1.55
        case .beamTrace:    return 1.55
        }
    }
}

/// 动效实验室状态模型（使用 ObservableObject 兼容纯 CommandLineTools 编译）。
public final class SplitAnimationLabModel: ObservableObject {
    public let sampleEntries: [CharacterEntry]
    public let strokeLibrary: [String: CharacterStrokeData]

    @Published public var selectedChar: String
    @Published public var style: SplitMotionStyle = .magneticSnap
    @Published public var slowMotion: Bool = false
    @Published public var playStartDate: Date = Date()
    @Published public var keyCenters: [String: CGPoint] = [:]

    public var currentEntry: CharacterEntry {
        sampleEntries.first(where: { $0.char == selectedChar }) ?? sampleEntries[0]
    }

    public var currentStrokeData: CharacterStrokeData? {
        strokeLibrary[currentEntry.char]
    }

    public var effectiveDuration: TimeInterval {
        style.baseDuration * (slowMotion ? 2.0 : 1.0)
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

/// 拆字动效实验室视图：支持 Make Me a Hanzi 真实矢量笔画物理拆分 + 3 种落键动效对比。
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
                    Text("真·矢量笔画拆分")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor))
                }
                Text("源自 Make Me a Hanzi 真实矢量笔画：整字物理掰开 → 真实笔画部件飞入键盘")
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

            // 1. 底层静态布局：上方舞台占位 + 一句话思路 + 下方 25 键键盘
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    if strokeData == nil {
                        // 无矢量笔画数据时的文字回退
                        fallbackSourceCharacter(entry: entry, progress: t)
                            .frame(height: glyphBoxSize)
                    } else {
                        // 有真实矢量笔画数据时，在原位留极淡的整字水印辅助参照
                        ZStack {
                            HanziStrokeClusterView(
                                strokePaths: strokeData!.strokes,
                                color: Color.primary.opacity(0.07),
                                size: glyphBoxSize
                            )
                        }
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

            // 2. 真实矢量笔画拆分与飞行层（或回退字块层）
            if let strokeData {
                realStrokeAnimationOverlay(
                    entry: entry,
                    strokeData: strokeData,
                    sourceCenter: sourceCenter,
                    progress: t
                )
            } else {
                fallbackChipOverlay(entry: entry, sourceCenter: sourceCenter, progress: t)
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

    // MARK: - 真·矢量笔画拆分与飞行层

    @ViewBuilder
    private func realStrokeAnimationOverlay(
        entry: CharacterEntry,
        strokeData: CharacterStrokeData,
        sourceCenter: CGPoint,
        progress t: Double
    ) -> some View {
        let colorPhase = clamp01((t - 0.06) / 0.12)
        let splitPhase = easeOutBack(clamp01((t - 0.14) / 0.20))

        // 1. 被跳过的真实笔画组（如「赢」的月、贝、几）：原位变灰 -> 向下裂开飘散
        ForEach(Array(strokeData.skippedStrokeGroups.enumerated()), id: \.offset) { idx, cluster in
            let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
            let driftU = clamp01((t - 0.24) / 0.34)
            let dropOffset = splitOffset(for: cluster, magnitude: 16 * CGFloat(splitPhase))

            if driftU < 1.0 {
                HanziStrokeClusterView(
                    strokePaths: paths,
                    color: Color.primary.opacity(lerp(0.88, 0.28, CGFloat(colorPhase))),
                    size: glyphBoxSize
                )
                .offset(
                    x: dropOffset.width + CGFloat(idx - 1) * 10 * CGFloat(driftU),
                    y: dropOffset.height + CGFloat(driftU) * 32
                )
                .opacity(1.0 - driftU)
                .position(sourceCenter)
            }
        }

        // 2. 每个五笔步骤对应的真实矢量笔画组（或识别码徽章）
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let cluster = idx < strokeData.stepStrokeGroups.count ? strokeData.stepStrokeGroups[idx] : nil
            let paths = cluster?.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil } ?? []

            if !paths.isEmpty, let cluster {
                realStrokeClusterMotion(
                    step: step,
                    index: idx,
                    paths: paths,
                    cluster: cluster,
                    sourceCenter: sourceCenter,
                    colorPhase: colorPhase,
                    splitPhase: splitPhase,
                    progress: t
                )
            } else if step.isRecognitionCode {
                recognitionBadgeMotion(
                    step: step,
                    index: idx,
                    sourceCenter: sourceCenter,
                    progress: t
                )
            }
        }
    }

    @ViewBuilder
    private func realStrokeClusterMotion(
        step: WubiKeyStep,
        index idx: Int,
        paths: [String],
        cluster: StrokeCluster,
        sourceCenter: CGPoint,
        colorPhase: Double,
        splitPhase: Double,
        progress t: Double
    ) -> some View {
        let splitSpread: CGFloat = (model.style == .beamTrace) ? 24 : 26
        let offset = splitOffset(for: cluster, magnitude: splitSpread * CGFloat(splitPhase))
        let centroidInStage = CGPoint(
            x: sourceCenter.x + (CGFloat(cluster.centroidX - 512.0) / 1024.0) * glyphBoxSize + offset.width,
            y: sourceCenter.y + (CGFloat(cluster.centroidY - 512.0) / 1024.0) * glyphBoxSize + offset.height
        )
        let strokeColor: Color = colorPhase < 0.05 ? Color.primary : step.zone.tintColor

        switch model.style {
        case .arcDrop:
            let flightStart = 0.34 + Double(idx) * 0.13
            let flightEnd = landingTime(forStep: idx)
            let flightU = clamp01((t - flightStart) / max(0.05, flightEnd - flightStart))
            let eased = easeInOutCubic(flightU)

            if flightU < 1.0 {
                if t < flightStart || model.keyCenters[step.key] == nil {
                    // 拆分悬停态：真实笔画在原字上裂开并亮起五区颜色
                    HanziStrokeClusterView(strokePaths: paths, color: strokeColor, size: glyphBoxSize)
                        .offset(offset)
                        .position(sourceCenter)
                } else if let target = model.keyCenters[step.key] {
                    // 真实笔画沿着抛物线直接飞进目标键帽！
                    // 让笔画组质心精确对齐到飞行点
                    let deltaToCenter = CGPoint(
                        x: (CGFloat(512.0 - cluster.centroidX) / 1024.0) * glyphBoxSize,
                        y: (CGFloat(512.0 - cluster.centroidY) / 1024.0) * glyphBoxSize
                    )
                    let control = CGPoint(
                        x: (centroidInStage.x + target.x) * 0.5,
                        y: min(centroidInStage.y, target.y) - 56
                    )
                    let pos = quadBezier(p0: centroidInStage, p1: control, p2: target, t: eased)
                    let scale = lerp(1.0, 0.36, CGFloat(eased))
                    let angle = Angle(degrees: sin(eased * .pi) * (target.x >= centroidInStage.x ? 10 : -10))

                    HanziStrokeClusterView(strokePaths: paths, color: step.zone.tintColor, size: glyphBoxSize)
                        .offset(x: deltaToCenter.x, y: deltaToCenter.y)
                        .scaleEffect(scale)
                        .rotationEffect(angle)
                        .shadow(color: step.zone.tintColor.opacity(0.35), radius: 5, y: 2)
                        .position(pos)
                }
            }

        case .magneticSnap:
            let snapStart = 0.42 + Double(idx) * 0.09
            let snapEnd = landingTime(forStep: idx)
            let snapU = easeInCubic(clamp01((t - snapStart) / max(0.05, snapEnd - snapStart)))

            if snapU < 1.0 {
                if t < snapStart || model.keyCenters[step.key] == nil {
                    HanziStrokeClusterView(strokePaths: paths, color: strokeColor, size: glyphBoxSize)
                        .offset(offset)
                        .position(sourceCenter)
                } else if let target = model.keyCenters[step.key] {
                    let deltaToCenter = CGPoint(
                        x: (CGFloat(512.0 - cluster.centroidX) / 1024.0) * glyphBoxSize,
                        y: (CGFloat(512.0 - cluster.centroidY) / 1024.0) * glyphBoxSize
                    )
                    let pos = CGPoint(
                        x: lerp(centroidInStage.x, target.x, CGFloat(snapU)),
                        y: lerp(centroidInStage.y, target.y, CGFloat(snapU))
                    )
                    let scale = lerp(1.0, 0.34, CGFloat(snapU))

                    HanziStrokeClusterView(strokePaths: paths, color: step.zone.tintColor, size: glyphBoxSize)
                        .offset(x: deltaToCenter.x, y: deltaToCenter.y)
                        .scaleEffect(scale)
                        .shadow(color: step.zone.tintColor.opacity(0.4), radius: 5, y: 2)
                        .position(pos)
                }
            }

        case .beamTrace:
            let beamStart = 0.28 + Double(idx) * 0.14
            let beamEnd = landingTime(forStep: idx)
            let rawU = clamp01((t - beamStart) / max(0.05, beamEnd - beamStart))
            let eased = easeOutCubic(rawU)

            // 真实笔画保持在优雅裂开的悬停位置
            HanziStrokeClusterView(strokePaths: paths, color: strokeColor, size: glyphBoxSize)
                .offset(offset)
                .position(sourceCenter)

            // 从该部件的真实质心向目标键帽发射光弧
            if t >= beamStart, let target = model.keyCenters[step.key] {
                let control = CGPoint(
                    x: (centroidInStage.x + target.x) * 0.5,
                    y: (centroidInStage.y + target.y) * 0.5 - 24
                )
                Path { path in
                    path.move(to: centroidInStage)
                    path.addQuadCurve(to: target, control: control)
                }
                .trimmedPath(from: 0, to: CGFloat(eased))
                .stroke(
                    step.zone.tintColor.opacity(rawU < 1.0 ? 0.90 : 0.36),
                    style: StrokeStyle(lineWidth: rawU < 1.0 ? 2.4 : 1.4, lineCap: .round)
                )

                if rawU < 1.0 {
                    let sparkPos = quadBezier(p0: centroidInStage, p1: control, p2: target, t: eased)
                    Circle()
                        .fill(step.zone.tintColor)
                        .frame(width: 9, height: 9)
                        .shadow(color: step.zone.tintColor.opacity(0.85), radius: 5)
                        .position(sparkPos)
                }
            }
        }
    }

    /// 识别码（如 沐 的 Y、字 的 F）无独立笔画，在真实笔画之后弹出虚线「识」徽章飞入键帽。
    @ViewBuilder
    private func recognitionBadgeMotion(
        step: WubiKeyStep,
        index idx: Int,
        sourceCenter: CGPoint,
        progress t: Double
    ) -> some View {
        let startT: Double = {
            switch model.style {
            case .arcDrop:      return 0.34 + Double(idx) * 0.13
            case .magneticSnap: return 0.42 + Double(idx) * 0.09
            case .beamTrace:    return 0.28 + Double(idx) * 0.14
            }
        }()
        let endT = landingTime(forStep: idx)
        let rawU = clamp01((t - startT) / max(0.05, endT - startT))
        let origin = CGPoint(x: sourceCenter.x + 56, y: sourceCenter.y + 18)

        if t >= startT, let target = model.keyCenters[step.key] {
            if model.style == .beamTrace {
                let eased = easeOutCubic(rawU)
                let control = CGPoint(x: (origin.x + target.x) * 0.5, y: (origin.y + target.y) * 0.5 - 20)
                Path { path in
                    path.move(to: origin)
                    path.addQuadCurve(to: target, control: control)
                }
                .trimmedPath(from: 0, to: CGFloat(eased))
                .stroke(
                    step.zone.tintColor.opacity(rawU < 1.0 ? 0.9 : 0.36),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 3])
                )
                recognitionChip(step: step).position(origin)
            } else if rawU < 1.0 {
                let eased = (model.style == .arcDrop) ? easeInOutCubic(rawU) : easeInCubic(rawU)
                let control = CGPoint(x: (origin.x + target.x) * 0.5, y: min(origin.y, target.y) - 44)
                let pos = (model.style == .arcDrop)
                    ? quadBezier(p0: origin, p1: control, p2: target, t: eased)
                    : CGPoint(x: lerp(origin.x, target.x, CGFloat(eased)), y: lerp(origin.y, target.y, CGFloat(eased)))
                recognitionChip(step: step)
                    .scaleEffect(1.0 - 0.2 * CGFloat(eased))
                    .position(pos)
            }
        }
    }

    private func recognitionChip(step: WubiKeyStep) -> some View {
        HStack(spacing: 3) {
            Text("识")
                .font(.system(size: 11, weight: .bold))
            Text(step.zonePositionLabel)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(step.zone.tintColor)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(step.zone.tintColor.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(step.zone.tintColor, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
        )
    }

    // MARK: - 无矢量数据时的回退字块动效（如 尴、尬、笔）

    private func fallbackSourceCharacter(entry: CharacterEntry, progress t: Double) -> some View {
        let fade = clamp01((t - 0.10) / 0.16)
        return Text(entry.char)
            .font(.system(size: 56, weight: .semibold))
            .opacity(model.style == .beamTrace ? 0.95 : (1.0 - 0.85 * fade))
    }

    @ViewBuilder
    private func fallbackChipOverlay(entry: CharacterEntry, sourceCenter: CGPoint, progress t: Double) -> some View {
        ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
            let startT = 0.24 + Double(idx) * 0.13
            let endT = landingTime(forStep: idx)
            let rawU = clamp01((t - startT) / max(0.05, endT - startT))
            let eased = easeInOutCubic(rawU)

            if t >= startT && rawU < 1.0, let target = model.keyCenters[step.key] {
                let origin = CGPoint(x: sourceCenter.x + CGFloat(idx - 1) * 18, y: sourceCenter.y)
                let control = CGPoint(x: (origin.x + target.x) * 0.5, y: min(origin.y, target.y) - 50)
                let pos = quadBezier(p0: origin, p1: control, p2: target, t: eased)
                HStack(spacing: 3) {
                    Text(step.isRecognitionCode ? "识" : step.root)
                        .font(.system(size: 13, weight: .bold))
                    Text(step.key)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(step.zone.tintColor))
                .position(pos)
            }
        }
    }

    // MARK: - Stage Keyboard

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
        let latestLanding = landedSteps.map { landingTime(forStep: $0.offset) }.max()
        let timeSinceImpact = latestLanding.map { max(0, t - $0) } ?? 1.0
        let squish: CGFloat = isLit && timeSinceImpact < 0.14
            ? 1.0 - 0.14 * sin((timeSinceImpact / 0.14) * .pi)
            : 1.0
        let rippleProgress: Double = isLit && timeSinceImpact < 0.24 ? (timeSinceImpact / 0.24) : 0.0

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

    // MARK: - Math Helpers

    /// 根据部件在 1024×1024 汉字框中的真实质心方向，计算向外物理掰开的偏移向量。
    private func splitOffset(for cluster: StrokeCluster, magnitude: CGFloat) -> CGSize {
        let dx = CGFloat(cluster.centroidX - 512.0)
        let dy = CGFloat(cluster.centroidY - 512.0)
        let len = max(1.0, hypot(dx, dy))
        return CGSize(width: (dx / len) * magnitude, height: (dy / len) * magnitude)
    }

    private func landingTime(forStep index: Int) -> Double {
        switch model.style {
        case .arcDrop:      return 0.34 + Double(index) * 0.13 + 0.24
        case .magneticSnap: return 0.42 + Double(index) * 0.09 + 0.16
        case .beamTrace:    return 0.28 + Double(index) * 0.14 + 0.22
        }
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
            Text("绿点字已接入真实矢量笔画拆分（照/赢/沐/字/骨）· Space 重播 · 1/2/3 切风格 · Esc 关闭")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}
