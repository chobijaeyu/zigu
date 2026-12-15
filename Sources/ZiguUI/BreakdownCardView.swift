import SwiftUI
import ZiguEngine

private struct GlyphCenterPreferenceKey: PreferenceKey {
    static var defaultValue: CGPoint = .zero
    static func reduce(value: inout CGPoint, nextValue: () -> CGPoint) {
        let next = nextValue()
        if next != .zero {
            value = next
        }
    }
}

private struct StepCardCentersPreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGPoint] = [:]
    static func reduce(value: inout [Int: CGPoint], nextValue: () -> [Int: CGPoint]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// 保存拆字卡内大字框与各步骤卡片中心坐标的轻量几何缓存（按步骤序号绑定，兼容林/明等重复键）。
public final class BreakdownGeometryCache: ObservableObject {
    public static let shared = BreakdownGeometryCache()
    @Published public var stepCenters: [Int: CGPoint] = [:]
    @Published public var glyphCenter: CGPoint = .zero
    @Published public var isTimelineActive: Bool = false
    public init() {}
}

/// 单列随行拆字卡（390 pt）：
/// - 聚焦「76×76 定格拆字舞台 → 步骤卡片（码元 + 字母 + 去重同键字根家族）」；
/// - 已核对字拆开并定格保留真实偏旁/笔画，光点按步骤序号飞向下方对应卡片并点亮；
/// - 未核对生僻字安静展示原字与编码，绝不把英文字母从汉字里炸出来。
public struct BreakdownCardView: View {
    private static let strokeLibrary: [String: CharacterStrokeData] = StrokeDataStore.loadBundledDemo()
    private static let stageSpace = "ziguBreakdownCardStage"
    private static let motionDuration: TimeInterval = 0.82
    private static let glyphBoxSize: CGFloat = 76
    private static let cardWidth: CGFloat = 390

    public let entry: CharacterEntry
    public let mode: InputMode
    public let mastery: MasteryRecord
    public let motionStart: Date
    public var onReplayMotion: (() -> Void)?
    public var onOpenMap: (() -> Void)?
    public var onStartPractice: (() -> Void)?
    public var practiceButtonTitle: String

    @ObservedObject private var geometry: BreakdownGeometryCache

    public init(
        entry: CharacterEntry,
        mode: InputMode,
        mastery: MasteryRecord,
        motionStart: Date = .distantPast,
        onReplayMotion: (() -> Void)? = nil,
        onOpenMap: (() -> Void)? = nil,
        onStartPractice: (() -> Void)? = nil,
        practiceButtonTitle: String = "跟打此字",
        geometry: BreakdownGeometryCache = .shared
    ) {
        self.entry = entry
        self.mode = mode
        self.mastery = mastery
        self.motionStart = motionStart
        self.onReplayMotion = onReplayMotion
        self.onOpenMap = onOpenMap
        self.onStartPractice = onStartPractice
        self.practiceButtonTitle = practiceButtonTitle
        self.geometry = geometry
    }

    private var practiceTypedCount: Int {
        if case .wubiPractice(_, _, let typed, _) = mode {
            return typed.count
        }
        return 0
    }

    private var activeStepIndex: Int? {
        if case .wubiPractice(_, _, let typed, _) = mode {
            return typed.count < entry.steps.count ? typed.count : nil
        }
        return nil
    }

    private var strokeData: CharacterStrokeData? {
        guard entry.isVerified else { return nil }
        return Self.strokeLibrary[entry.char]
    }

    private var canAnimateDecomposition: Bool {
        strokeData != nil || entry.isVerified
    }

    private func syncTimelineState() {
        guard canAnimateDecomposition else {
            if geometry.isTimelineActive { geometry.isTimelineActive = false }
            return
        }
        let elapsed = Date().timeIntervalSince(motionStart)
        let shouldRun = (elapsed >= 0 && elapsed < Self.motionDuration)
        if geometry.isTimelineActive != shouldRun {
            geometry.isTimelineActive = shouldRun
        }
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !geometry.isTimelineActive)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(motionStart)
            let progress: Double = (!canAnimateDecomposition || elapsed < 0 || elapsed >= Self.motionDuration)
                ? 1.0
                : min(1.0, elapsed / Self.motionDuration)
            cardContent(progress: progress)
                .onChange(of: progress >= 1.0) { _, settled in
                    if settled && geometry.isTimelineActive {
                        geometry.isTimelineActive = false
                    }
                }
        }
        .onAppear { syncTimelineState() }
        .onChange(of: motionStart) { _, _ in syncTimelineState() }
        .coordinateSpace(name: Self.stageSpace)
        .onPreferenceChange(StepCardCentersPreferenceKey.self) { centers in
            if centers != geometry.stepCenters {
                geometry.stepCenters = centers
            }
        }
        .onPreferenceChange(GlyphCenterPreferenceKey.self) { center in
            if center != .zero && center != geometry.glyphCenter {
                geometry.glyphCenter = center
            }
        }
    }

    private var isPracticing: Bool {
        if case .wubiPractice = mode { return true }
        return false
    }

    private func cardContent(progress t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 10) {
                topHeaderRow(progress: t)
                stepCardsRow(progress: t)

                if !entry.skipped.isEmpty {
                    skippedRow
                }

                if case .wubiPractice(_, _, let typed, let mismatch) = mode {
                    practiceBar(typed: typed, mismatch: mismatch)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: Self.cardWidth, idealWidth: Self.cardWidth, maxWidth: .infinity, alignment: .leading)

            if canAnimateDecomposition && t < 1.0 {
                flyingStepSparksOverlay(progress: t)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Top Header (76×76 Stage + Char/Code Meta + Right-Aligned Practice Button + Summary)

    private func topHeaderRow(progress t: Double) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                if canAnimateDecomposition {
                    onReplayMotion?()
                }
            } label: {
                glyphStageBox(progress: t)
            }
            .buttonStyle(.plain)
            .help(canAnimateDecomposition ? "点击重播拆字动效（或按 0 键）" : "当前字暂未收录部件拆分")

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 7) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(entry.char)
                            .font(.system(size: 20, weight: .bold))

                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(Color.accentColor)

                        if let short = entry.wubiShort, short != entry.wubiFull {
                            Text("简 \(short.uppercased())")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }
                    }

                    Spacer(minLength: 6)

                    if !isPracticing, let onStartPractice {
                        Button {
                            onStartPractice()
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: "keyboard")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(practiceButtonTitle)
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(Color.accentColor.opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                HStack(spacing: 7) {
                    Text(entry.pinyin.joined(separator: " / "))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    if mastery.practicedCount > 0 {
                        Label("已跟打 \(mastery.practicedCount) 次", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.green)
                    } else if strokeData != nil {
                        Text("真笔画拆解")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.green)
                    } else {
                        Text("\(entry.steps.count) 码")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary.opacity(0.85))
                    }

                    if let tag = entry.tag {
                        Text(tag)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                    }

                    if let onOpenMap {
                        Button("五区地图") {
                            onOpenMap()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 10, weight: .medium))
                    }
                }

                Text(entry.ruleSummary)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(1.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Step Cards Row (Pure Display: Radical -> Key + De-duplicated Family / Recognition Reason)

    private func stepCardsRow(progress t: Double) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                stepCard(index: index, step: step, progress: t)
            }
        }
    }

    @ViewBuilder
    private func stepCard(index: Int, step: WubiKeyStep, progress t: Double) -> some View {
        let isDone = index < practiceTypedCount
        let isNext = activeStepIndex == index
        let fireStart = flightStartTime(forStep: index)
        let fireEnd = landingTime(forStep: index)
        let revealT = (!canAnimateDecomposition || t >= 1.0)
            ? 1.0
            : easeOutQuart(clamp01((t - (fireStart - 0.12)) / 0.16))
        let isImpacting = canAnimateDecomposition && t < 1.0 && t >= fireEnd - 0.05 && t <= fireEnd + 0.14

        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if entry.isVerified {
                    Text(step.isRecognitionCode ? "识" : step.root)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(step.key)
                    .font(.system(size: entry.isVerified ? 13.5 : 14.5, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(isDone ? .white : step.zone.tintColor)

            Text(stepSubtitle(for: step))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(
                    isDone
                        ? Color.white.opacity(0.92)
                        : (step.isRecognitionCode || !entry.isVerified
                            ? Color.secondary
                            : step.zone.tintColor.opacity(0.86))
                )
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.88)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isDone
                        ? Color.green.opacity(0.86)
                        : step.zone.tintColor.opacity((isNext || isImpacting) ? 0.18 : 0.08)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isDone
                        ? Color.green
                        : step.zone.tintColor.opacity((isNext || isImpacting) ? 0.85 : 0.28),
                    style: step.isRecognitionCode
                        ? StrokeStyle(lineWidth: (isNext || isImpacting) ? 1.4 : 0.85, dash: [3.5, 2.5])
                        : StrokeStyle(lineWidth: (isNext || isImpacting) ? 1.5 : 0.85)
                )
        )
        .scaleEffect(isImpacting ? 1.03 : 1.0)
        .offset(y: lerp(3.0, 0, CGFloat(revealT)))
        .opacity(lerp(0.35, 1.0, CGFloat(revealT)))
        .background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named(Self.stageSpace))
                Color.clear.preference(
                    key: StepCardCentersPreferenceKey.self,
                    value: [index: CGPoint(x: frame.midX, y: frame.midY)]
                )
            }
        )
    }

    private func stepSubtitle(for step: WubiKeyStep) -> String {
        guard entry.isVerified else {
            return WubiKeyGuide98.otherFamilyGlyphs(for: step.key, limit: 4)
        }
        if step.isRecognitionCode {
            return WubiKeyGuide98.recognitionSummary(for: step.key)
        }
        return WubiKeyGuide98.otherFamilyGlyphs(for: step.key, excluding: step.root, limit: 4)
    }

    // MARK: - Skipped Row

    private var skippedRow: some View {
        HStack(spacing: 5) {
            Text("跳过")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(entry.skipped) { item in
                Text(item.glyph)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary.opacity(0.88))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
            }
            Text("超 4 码取前三末一")
                .font(.system(size: 10))
                .foregroundStyle(.secondary.opacity(0.8))
        }
    }

    // MARK: - 76×76 Glyph Decomposition Stage (Split & Hold for Verified; Static Char for Unverified)

    @ViewBuilder
    private func glyphStageBox(progress t: Double) -> some View {
        let boxSize = Self.glyphBoxSize

        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.8)
                )

            if let strokeData {
                vectorGlyphStage(strokeData: strokeData, progress: t, size: boxSize - 12)
                    .frame(width: boxSize, height: boxSize)
            } else if entry.isVerified {
                radicalExplosionStage(progress: t, size: boxSize)
                    .frame(width: boxSize, height: boxSize)
            } else {
                Text(entry.char)
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.9))
                    .frame(width: boxSize, height: boxSize)
            }

            if canAnimateDecomposition {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary.opacity(0.6))
                    .padding(4)
            }
        }
        .frame(width: boxSize, height: boxSize)
        .background(
            GeometryReader { geo in
                let frame = geo.frame(in: .named(Self.stageSpace))
                Color.clear.preference(
                    key: GlyphCenterPreferenceKey.self,
                    value: CGPoint(x: frame.midX, y: frame.midY)
                )
            }
        )
    }

    @ViewBuilder
    private func radicalExplosionStage(progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        let splitOut = isSettled ? 1.0 : easeOutQuart(clamp01((t - 0.02) / 0.26))
        let activeSplit = CGFloat(splitOut)
        let charOpacity: Double = isSettled ? 0.09 : (1.0 - 0.91 * Double(activeSplit))

        ZStack {
            Text(entry.char)
                .font(.system(size: 40, weight: .medium))
                .opacity(charOpacity)
                .scaleEffect(lerp(1.0, 0.92, activeSplit))

            if activeSplit > 0.01 {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                    let targetOffset = radicalSlotOffset(index: idx, total: entry.steps.count)
                    let flightStart = flightStartTime(forStep: idx)
                    let isEmphasized = !isSettled && t >= flightStart && t < landingTime(forStep: idx)
                    let partOpacity: Double = isSettled ? 0.97 : Double(min(1.0, activeSplit * 1.15))

                    let glyphText = step.isRecognitionCode ? "识" : step.root
                    Text(glyphText)
                        .font(.system(size: step.isRecognitionCode ? 14 : 19, weight: .semibold))
                        .foregroundStyle(step.zone.tintColor)
                        .offset(
                            x: targetOffset.width * activeSplit,
                            y: targetOffset.height * activeSplit
                        )
                        .scaleEffect(lerp(0.76, isEmphasized ? 1.14 : 1.0, activeSplit))
                        .opacity(partOpacity)
                }
            }
        }
    }

    private func radicalSlotOffset(index: Int, total: Int) -> CGSize {
        switch total {
        case 1:
            return .zero
        case 2:
            return index == 0 ? CGSize(width: -16, height: 0) : CGSize(width: 16, height: 0)
        case 3:
            let slots: [CGSize] = [
                CGSize(width: -16, height: -12),
                CGSize(width: 16, height: -12),
                CGSize(width: 0, height: 14)
            ]
            return slots[min(index, slots.count - 1)]
        default:
            let slots: [CGSize] = [
                CGSize(width: -15.5, height: -14),
                CGSize(width: 15.5, height: -14),
                CGSize(width: -15.5, height: 14),
                CGSize(width: 15.5, height: 14)
            ]
            return slots[min(index, slots.count - 1)]
        }
    }

    @ViewBuilder
    private func vectorGlyphStage(strokeData: CharacterStrokeData, progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        let colorPhase = isSettled ? 1.0 : easeOutQuart(clamp01(t / 0.18))
        let splitOut = isSettled ? 1.0 : easeOutQuart(clamp01((t - 0.02) / 0.26))
        let spreadFactor = CGFloat(splitOut)

        ZStack {
            HanziStrokeClusterView(
                strokePaths: strokeData.strokes,
                color: Color.primary.opacity(0.06),
                size: size
            )

            ForEach(Array(strokeData.skippedStrokeGroups.enumerated()), id: \.offset) { _, cluster in
                let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                let offset = splitOffset(for: cluster, magnitude: 7.0 * spreadFactor)
                HanziStrokeClusterView(
                    strokePaths: paths,
                    color: Color.primary.opacity(isSettled ? 0.22 : lerp(0.85, 0.22, CGFloat(colorPhase))),
                    size: size
                )
                .offset(x: offset.width, y: offset.height + spreadFactor * 3.0)
            }

            ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                if idx < strokeData.stepStrokeGroups.count {
                    let cluster = strokeData.stepStrokeGroups[idx]
                    let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                    if !paths.isEmpty {
                        let offset = splitOffset(for: cluster, magnitude: 9.5 * spreadFactor)
                        let strokeColor: Color = colorPhase < 0.08 ? Color.primary : step.zone.tintColor

                        HanziStrokeClusterView(
                            strokePaths: paths,
                            color: strokeColor,
                            size: size
                        )
                        .offset(offset)
                    }
                }
            }
        }
    }

    // MARK: - Flying Sparks Overlay (Indexed by Step Offset -> Downward to Step Cards)

    @ViewBuilder
    private func flyingStepSparksOverlay(progress t: Double) -> some View {
        if geometry.glyphCenter != .zero {
            ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                let startT = flightStartTime(forStep: idx)
                let endT = landingTime(forStep: idx)

                if t >= startT && t < endT, let target = geometry.stepCenters[idx] {
                    let rawU = clamp01((t - startT) / max(0.05, endT - startT))
                    let eased = easeInOutCubic(rawU)
                    let origin = originPoint(forStep: idx)
                    let control = CGPoint(
                        x: (origin.x + target.x) * 0.5,
                        y: (origin.y + target.y) * 0.5 - 12
                    )
                    let pos = quadBezier(p0: origin, p1: control, p2: target, t: eased)
                    let trailU = easeInOutCubic(max(0.0, rawU - 0.14))
                    let trailPos = quadBezier(p0: origin, p1: control, p2: target, t: trailU)
                    let fadeEnvelope = sin(rawU * .pi)

                    Circle()
                        .fill(step.zone.tintColor.opacity(0.32 * fadeEnvelope))
                        .frame(width: 5, height: 5)
                        .blur(radius: 1.5)
                        .position(trailPos)

                    ZStack {
                        Circle()
                            .fill(step.zone.tintColor.opacity(0.26))
                            .frame(width: 13, height: 13)
                            .blur(radius: 2.5)
                        Circle()
                            .fill(step.zone.tintColor)
                            .frame(width: 6, height: 6)
                            .overlay(
                                Circle().fill(Color.white.opacity(0.75)).frame(width: 2.5, height: 2.5)
                            )
                    }
                    .opacity(min(1.0, fadeEnvelope * 1.4))
                    .position(pos)
                }
            }
        }
    }

    private func originPoint(forStep idx: Int) -> CGPoint {
        if let strokeData, idx < strokeData.stepStrokeGroups.count {
            let cluster = strokeData.stepStrokeGroups[idx]
            let box = Self.glyphBoxSize - 12
            return CGPoint(
                x: geometry.glyphCenter.x + (CGFloat(cluster.centroidX - 512.0) / 1024.0) * box,
                y: geometry.glyphCenter.y + (CGFloat(cluster.centroidY - 512.0) / 1024.0) * box
            )
        }
        let slot = radicalSlotOffset(index: idx, total: entry.steps.count)
        return CGPoint(
            x: geometry.glyphCenter.x + slot.width,
            y: geometry.glyphCenter.y + slot.height
        )
    }

    // MARK: - Practice Bar

    private func practiceBar(typed: String, mismatch: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text("跟打")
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

            Text("敲完自动上屏 · 点大字或按 0 重播 · Esc 退出跟打")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
    }

    // MARK: - Timing & Geometry Helpers

    private func flightStartTime(forStep index: Int) -> Double {
        0.24 + Double(index) * 0.10
    }

    private func landingTime(forStep index: Int) -> Double {
        flightStartTime(forStep: index) + 0.18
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

    private func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easeOutQuart(_ t: Double) -> Double {
        1.0 - pow(1.0 - t, 4)
    }
}
