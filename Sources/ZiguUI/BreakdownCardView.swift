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

/// 保存拆字卡内大字框与 25 键中心坐标的轻量几何缓存（使用 ObservableObject 兼容纯 CommandLineTools 编译）。
public final class BreakdownGeometryCache: ObservableObject {
    public static let shared = BreakdownGeometryCache()
    @Published public var keyCenters: [String: CGPoint] = [:]
    @Published public var glyphCenter: CGPoint = .zero
    public init() {}
}

/// 随行拆字卡（横排候选条下方展开）：
/// 融合「轻量化内联拆字动效」：展开或切字时自动播放一遍（1.25s），
/// 真笔画字（字/照/沐/赢/骨）原位物理掰开、所有字均沿优雅抛物线飞入 25 键迷你键盘并触发回弹色环；
/// 点大字框或按 `=` 可随时重播，进入 Tab 跟打时自动让位于实时键盘高亮。
public struct BreakdownCardView: View {
    private static let strokeLibrary: [String: CharacterStrokeData] = StrokeDataStore.loadBundledDemo()
    private static let stageSpace = "ziguBreakdownCardStage"
    private static let motionDuration: TimeInterval = 1.45
    private static let glyphBoxSize: CGFloat = 58

    public let entry: CharacterEntry
    public let mode: InputMode
    public let mastery: MasteryRecord
    public let motionStart: Date
    public var onReplayMotion: (() -> Void)?
    public var onOpenMap: (() -> Void)?

    @ObservedObject private var geometry: BreakdownGeometryCache

    public init(
        entry: CharacterEntry,
        mode: InputMode,
        mastery: MasteryRecord,
        motionStart: Date = .distantPast,
        onReplayMotion: (() -> Void)? = nil,
        onOpenMap: (() -> Void)? = nil,
        geometry: BreakdownGeometryCache = .shared
    ) {
        self.entry = entry
        self.mode = mode
        self.mastery = mastery
        self.motionStart = motionStart
        self.onReplayMotion = onReplayMotion
        self.onOpenMap = onOpenMap
        self.geometry = geometry
    }

    private var isPracticeMode: Bool {
        if case .wubiPractice = mode { return true }
        return false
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

    private var strokeData: CharacterStrokeData? {
        Self.strokeLibrary[entry.char]
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(motionStart)
            let progress: Double = (elapsed < 0 || elapsed >= Self.motionDuration)
                ? 1.0
                : min(1.0, elapsed / Self.motionDuration)
            cardContent(progress: progress)
        }
        .coordinateSpace(name: Self.stageSpace)
        .onPreferenceChange(MiniKeyboardKeyCentersPreferenceKey.self) { centers in
            if centers != geometry.keyCenters {
                geometry.keyCenters = centers
            }
        }
        .onPreferenceChange(GlyphCenterPreferenceKey.self) { center in
            if center != .zero && center != geometry.glyphCenter {
                geometry.glyphCenter = center
            }
        }
    }

    private func cardContent(progress t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 14) {
                leftBreakdownColumn(progress: t)
                Divider().opacity(0.35)
                rightKeyboardColumn(progress: t)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            if t < 1.0 {
                flyingKeycapsOverlay(progress: t)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: - Left Column

    private func leftBreakdownColumn(progress t: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // 顶部：可点击重播的 46×46 字形动效框 + 全码/简码 + 标签 + 掌握度
            HStack(alignment: .center, spacing: 9) {
                Button {
                    onReplayMotion?()
                } label: {
                    glyphStageBox(progress: t)
                }
                .buttonStyle(.plain)
                .help("点击重播拆字动效（或按 = 键）")

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(entry.wubiFull.uppercased())
                            .font(.system(size: 14.5, weight: .bold, design: .monospaced))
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
                        } else if strokeData != nil {
                            Text("真笔画拆解")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.green)
                        }
                    }
                }
            }

            // 逐码拆解条（带「区位密码」如 竖2 / 捺3，并与飞行键帽同步微弹点亮）
            HStack(spacing: 5) {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                    let isDone = index < practiceTypedCount
                    let isNext = activeStepIndex == index
                    let fireStart = flightStartTime(forStep: index)
                    let fireEnd = landingTime(forStep: index)
                    let isLaunching = t < 1.0 && t >= fireStart && t <= fireEnd + 0.08
                    let isRevealed = t >= fireStart || t >= 1.0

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
                            .fill(
                                isDone
                                    ? Color.green.opacity(0.85)
                                    : step.zone.tintColor.opacity((isNext || isLaunching) ? 0.22 : 0.09)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isDone ? Color.green : step.zone.tintColor.opacity((isNext || isLaunching) ? 0.95 : 0.32),
                                style: step.isRecognitionCode
                                    ? StrokeStyle(lineWidth: (isNext || isLaunching) ? 1.5 : 1, dash: [3, 2])
                                    : StrokeStyle(lineWidth: (isNext || isLaunching) ? 1.5 : 0.8)
                            )
                    )
                    .scaleEffect(isLaunching ? 1.05 : 1.0)
                    .opacity(isRevealed ? 1.0 : 0.45)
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

    /// 58×58 字形拆解舞台：
    /// - 有真实矢量笔画的字（字/照/沐/赢/骨）直接演示真笔画物理掰开；
    /// - 其余两万余字在第一拍直接将整字裂解为五区着色的真实偏旁部件（如 输 -> 车/人/一/刂），随后飞入迷你键盘。
    @ViewBuilder
    private func glyphStageBox(progress t: Double) -> some View {
        let boxSize = Self.glyphBoxSize

        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.8)
                )

            if let strokeData {
                vectorGlyphStage(strokeData: strokeData, progress: t, size: boxSize - 10)
                    .frame(width: boxSize, height: boxSize)
            } else {
                radicalExplosionStage(progress: t, size: boxSize)
                    .frame(width: boxSize, height: boxSize)
            }

            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 7.5, weight: .bold))
                .foregroundStyle(.secondary.opacity(0.65))
                .padding(3.5)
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

    /// 通用偏旁裂解舞台（覆盖全部 20,895 字）：整字淡成水印，真实彩色偏旁部件从字心物理裂开并悬停展示，再依次起飞落键。
    @ViewBuilder
    private func radicalExplosionStage(progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        let splitOut = isSettled ? 0.0 : easeOutBack(clamp01((t - 0.04) / 0.24))
        let reformIn = isSettled ? 1.0 : clamp01((t - 0.85) / 0.15)
        let activeSplit = CGFloat(splitOut * (1.0 - reformIn))
        let charOpacity: Double = isSettled ? 1.0 : (1.0 - 0.86 * Double(activeSplit))

        ZStack {
            Text(entry.char)
                .font(.system(size: 32, weight: .semibold))
                .opacity(charOpacity)
                .scaleEffect(isSettled ? 1.0 : lerp(1.0, 0.86, activeSplit))

            if !isSettled && activeSplit > 0.01 {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                    let targetOffset = radicalSlotOffset(index: idx, total: entry.steps.count)
                    let flightStart = flightStartTime(forStep: idx)
                    let hasLaunched = t >= flightStart && t < 0.85
                    let partOpacity: Double = hasLaunched ? 0.22 : Double(min(1.0, activeSplit * 1.25))

                    Text(step.isRecognitionCode ? "识" : step.root)
                        .font(.system(size: step.isRecognitionCode ? 12 : 16, weight: .bold))
                        .foregroundStyle(step.zone.tintColor)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(step.zone.tintColor.opacity(0.14))
                        )
                        .offset(
                            x: targetOffset.width * activeSplit,
                            y: targetOffset.height * activeSplit
                        )
                        .scaleEffect(lerp(0.55, 1.0, activeSplit))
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
            return index == 0 ? CGSize(width: -13, height: 0) : CGSize(width: 13, height: 0)
        case 3:
            let slots: [CGSize] = [
                CGSize(width: -13, height: -10),
                CGSize(width: 13, height: -10),
                CGSize(width: 0, height: 12)
            ]
            return slots[min(index, slots.count - 1)]
        default:
            let slots: [CGSize] = [
                CGSize(width: -13, height: -12),
                CGSize(width: 13, height: -12),
                CGSize(width: -13, height: 12),
                CGSize(width: 13, height: 12)
            ]
            return slots[min(index, slots.count - 1)]
        }
    }

    @ViewBuilder
    private func vectorGlyphStage(strokeData: CharacterStrokeData, progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        // 拍 1 (0.00..0.34) 染色并大幅物理掰开，拍 3 末段 (0.85..1.00) 轻柔收回成彩色清晰整字
        let colorPhase = isSettled ? 1.0 : clamp01(t / 0.14)
        let splitOut = isSettled ? 0.0 : easeOutBack(clamp01((t - 0.04) / 0.24))
        let reformIn = isSettled ? 1.0 : clamp01((t - 0.85) / 0.15)
        let spreadFactor = CGFloat(splitOut * (1.0 - reformIn))

        ZStack {
            // 极淡原字水印底稿
            HanziStrokeClusterView(
                strokePaths: strokeData.strokes,
                color: Color.primary.opacity(0.08),
                size: size
            )

            // 跳过笔画组：动效中变灰轻落，静态态保留低饱和浅灰完整字形
            ForEach(Array(strokeData.skippedStrokeGroups.enumerated()), id: \.offset) { _, cluster in
                let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                let offset = splitOffset(for: cluster, magnitude: 9.0 * spreadFactor)
                HanziStrokeClusterView(
                    strokePaths: paths,
                    color: Color.primary.opacity(isSettled ? 0.26 : lerp(0.85, 0.22, CGFloat(colorPhase))),
                    size: size
                )
                .offset(x: offset.width, y: offset.height + spreadFactor * 4.5)
            }

            // 有效五笔部件笔画组：按五区染色并明显物理掰开，起飞瞬间短暂淡化，随后轻柔复原
            ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                if idx < strokeData.stepStrokeGroups.count {
                    let cluster = strokeData.stepStrokeGroups[idx]
                    let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                    if !paths.isEmpty {
                        let offset = splitOffset(for: cluster, magnitude: 11.5 * spreadFactor)
                        let flightStart = flightStartTime(forStep: idx)
                        let inFlightDip: Double = (!isSettled && t >= flightStart && t < 0.85) ? 0.35 : 1.0
                        let strokeColor: Color = colorPhase < 0.08 ? Color.primary : step.zone.tintColor

                        HanziStrokeClusterView(
                            strokePaths: paths,
                            color: strokeColor,
                            size: size
                        )
                        .offset(offset)
                        .opacity(inFlightDip)
                    }
                }
            }
        }
    }

    // MARK: - Right Column

    private func rightKeyboardColumn(progress t: Double) -> some View {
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
                completedCount: t < 1.0 ? 0 : practiceTypedCount,
                activeStepIndex: t < 1.0 ? nil : activeStepIndex,
                motionProgress: t,
                landingTimeProvider: { idx in landingTime(forStep: idx) },
                coordinateSpaceName: Self.stageSpace
            )

            if case .wubiPractice(_, let typed, let mismatch) = mode {
                practiceBar(typed: typed, mismatch: mismatch)
            } else {
                Text("Tab 原地跟打 · 点大字或按 = 重播 · ↓/↑ 收起")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 278, alignment: .leading)
    }

    // MARK: - Flying Keycap Overlay（24×22 与迷你键盘 1:1 严丝合缝）

    @ViewBuilder
    private func flyingKeycapsOverlay(progress t: Double) -> some View {
        if geometry.glyphCenter != .zero {
            ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                let startT = flightStartTime(forStep: idx)
                let endT = landingTime(forStep: idx)

                if t >= startT && t < endT, let target = geometry.keyCenters[step.key] {
                    let rawU = clamp01((t - startT) / max(0.05, endT - startT))
                    let eased = easeInOutCubic(rawU)
                    let origin = originPoint(forStep: idx)
                    let control = CGPoint(
                        x: (origin.x + target.x) * 0.5,
                        y: min(origin.y, target.y) - 34
                    )
                    let pos = quadBezier(p0: origin, p1: control, p2: target, t: eased)
                    let popScale: CGFloat = rawU < 0.2
                        ? lerp(0.76, 1.12, CGFloat(rawU / 0.2))
                        : lerp(1.12, 1.0, CGFloat((rawU - 0.2) / 0.8))

                    miniFlyingKeycap(step: step, index: idx)
                        .scaleEffect(popScale)
                        .position(pos)
                }
            }
        }
    }

    private func originPoint(forStep idx: Int) -> CGPoint {
        if let strokeData, idx < strokeData.stepStrokeGroups.count {
            let cluster = strokeData.stepStrokeGroups[idx]
            let box = Self.glyphBoxSize - 10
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

    private func miniFlyingKeycap(step: WubiKeyStep, index: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(step.zone.tintColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            Color.white.opacity(step.isRecognitionCode ? 0.9 : 0.4),
                            style: step.isRecognitionCode
                                ? StrokeStyle(lineWidth: 1.1, dash: [2.5, 1.5])
                                : StrokeStyle(lineWidth: 0.9)
                        )
                )
                .shadow(color: step.zone.tintColor.opacity(0.45), radius: 5, y: 2)

            Text(step.key)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text("\(index + 1)")
                .font(.system(size: 6.5, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
                .padding(.trailing, 1.5)
                .padding(.top, 0.5)
        }
        .frame(width: 24, height: 22)
    }

    // MARK: - Practice Bar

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

            Text("敲完自动上屏 · 点大字或按 = 重播 · Esc 退出跟打")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
        )
    }

    // MARK: - Timing & Geometry Helpers

    private func flightStartTime(forStep index: Int) -> Double {
        0.30 + Double(index) * 0.11
    }

    private func landingTime(forStep index: Int) -> Double {
        flightStartTime(forStep: index) + 0.20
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

    private func easeOutBack(_ t: Double) -> Double {
        let c1 = 1.70158
        let c3 = c1 + 1.0
        return 1.0 + c3 * pow(t - 1.0, 3) + c1 * pow(t - 1.0, 2)
    }
}
