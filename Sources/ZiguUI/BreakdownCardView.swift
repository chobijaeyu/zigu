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
    private static let motionDuration: TimeInterval = 1.15
    private static let glyphBoxSize: CGFloat = 58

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
        practiceButtonTitle: String = "跟打",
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
                .help("点击重播拆字动效（或按 0 键）")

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

            // 逐码拆解条（带「区位密码」如 竖2 / 捺3，依次优雅浮现并与落键光点同步点亮）
            HStack(spacing: 5) {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { index, step in
                    let isDone = index < practiceTypedCount
                    let isNext = activeStepIndex == index
                    let fireStart = flightStartTime(forStep: index)
                    let fireEnd = landingTime(forStep: index)
                    let revealT = t >= 1.0 ? 1.0 : easeOutQuart(clamp01((t - (fireStart - 0.14)) / 0.16))
                    let isLaunching = t < 1.0 && t >= fireStart && t <= fireEnd + 0.06

                    VStack(spacing: 2) {
                        HStack(spacing: 3) {
                            Text(step.key)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            if entry.isVerified {
                                Text(step.isRecognitionCode ? "识" : step.root)
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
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
                                    : step.zone.tintColor.opacity((isNext || isLaunching) ? 0.18 : 0.08)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(
                                isDone ? Color.green : step.zone.tintColor.opacity((isNext || isLaunching) ? 0.78 : 0.28),
                                style: step.isRecognitionCode
                                    ? StrokeStyle(lineWidth: (isNext || isLaunching) ? 1.25 : 0.8, dash: [3, 2])
                                    : StrokeStyle(lineWidth: (isNext || isLaunching) ? 1.25 : 0.8)
                            )
                    )
                    .offset(y: lerp(3.5, 0, CGFloat(revealT)))
                    .opacity(lerp(0.32, 1.0, CGFloat(revealT)))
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

    /// 通用无边框印刷级偏旁舒展舞台（覆盖全部 20,895 字）：
    /// 原字轻柔淡化为极浅水印，五区彩色偏旁以平滑曲线从容展开（无弹跳碰撞、无杂乱色块底框），再优雅收拢复原。
    @ViewBuilder
    private func radicalExplosionStage(progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        let splitOut = isSettled ? 0.0 : easeOutQuart(clamp01((t - 0.02) / 0.22))
        let reformIn = isSettled ? 1.0 : easeInOutCubic(clamp01((t - 0.80) / 0.20))
        let activeSplit = CGFloat(splitOut * (1.0 - reformIn))
        let charOpacity: Double = isSettled ? 1.0 : (1.0 - 0.90 * Double(activeSplit))

        ZStack {
            Text(entry.char)
                .font(.system(size: 31, weight: .medium))
                .opacity(charOpacity)
                .scaleEffect(isSettled ? 1.0 : lerp(1.0, 0.92, activeSplit))

            if !isSettled && activeSplit > 0.01 {
                ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                    let targetOffset = radicalSlotOffset(index: idx, total: entry.steps.count)
                    let flightStart = flightStartTime(forStep: idx)
                    let isEmphasized = t >= flightStart && t < landingTime(forStep: idx)
                    let hasLaunched = t >= landingTime(forStep: idx) && t < 0.80
                    let partOpacity: Double = hasLaunched ? 0.38 : Double(min(1.0, activeSplit * 1.15))

                    let glyphText = entry.isVerified ? (step.isRecognitionCode ? "识" : step.root) : step.key
                    Text(glyphText)
                        .font(.system(size: (entry.isVerified && !step.isRecognitionCode) ? 15 : 11.5, weight: .semibold, design: entry.isVerified ? .default : .monospaced))
                        .foregroundStyle(step.zone.tintColor)
                        .offset(
                            x: targetOffset.width * activeSplit,
                            y: targetOffset.height * activeSplit
                        )
                        .scaleEffect(lerp(0.72, isEmphasized ? 1.08 : 1.0, activeSplit))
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
            return index == 0 ? CGSize(width: -12, height: 0) : CGSize(width: 12, height: 0)
        case 3:
            let slots: [CGSize] = [
                CGSize(width: -12, height: -9),
                CGSize(width: 12, height: -9),
                CGSize(width: 0, height: 11)
            ]
            return slots[min(index, slots.count - 1)]
        default:
            let slots: [CGSize] = [
                CGSize(width: -11.5, height: -10.5),
                CGSize(width: 11.5, height: -10.5),
                CGSize(width: -11.5, height: 10.5),
                CGSize(width: 11.5, height: 10.5)
            ]
            return slots[min(index, slots.count - 1)]
        }
    }

    @ViewBuilder
    private func vectorGlyphStage(strokeData: CharacterStrokeData, progress t: Double, size: CGFloat) -> some View {
        let isSettled = t >= 1.0
        let colorPhase = isSettled ? 1.0 : easeOutQuart(clamp01(t / 0.16))
        let splitOut = isSettled ? 0.0 : easeOutQuart(clamp01((t - 0.02) / 0.22))
        let reformIn = isSettled ? 1.0 : easeInOutCubic(clamp01((t - 0.80) / 0.20))
        let spreadFactor = CGFloat(splitOut * (1.0 - reformIn))

        ZStack {
            HanziStrokeClusterView(
                strokePaths: strokeData.strokes,
                color: Color.primary.opacity(0.06),
                size: size
            )

            ForEach(Array(strokeData.skippedStrokeGroups.enumerated()), id: \.offset) { _, cluster in
                let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                let offset = splitOffset(for: cluster, magnitude: 5.5 * spreadFactor)
                HanziStrokeClusterView(
                    strokePaths: paths,
                    color: Color.primary.opacity(isSettled ? 0.24 : lerp(0.85, 0.20, CGFloat(colorPhase))),
                    size: size
                )
                .offset(x: offset.width, y: offset.height + spreadFactor * 2.5)
            }

            ForEach(Array(entry.steps.enumerated()), id: \.offset) { idx, step in
                if idx < strokeData.stepStrokeGroups.count {
                    let cluster = strokeData.stepStrokeGroups[idx]
                    let paths = cluster.indices.compactMap { $0 < strokeData.strokes.count ? strokeData.strokes[$0] : nil }
                    if !paths.isEmpty {
                        let offset = splitOffset(for: cluster, magnitude: 7.5 * spreadFactor)
                        let flightStart = flightStartTime(forStep: idx)
                        let inFlightDip: Double = (!isSettled && t >= flightStart && t < 0.80) ? 0.45 : 1.0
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
                HStack(spacing: 8) {
                    Text("Tab/Esc 收起 · 点大字或按 0 重播")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if let onStartPractice {
                        Button {
                            onStartPractice()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "keyboard")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(practiceButtonTitle)
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule().fill(Color.accentColor.opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(width: 278, alignment: .leading)
    }

    // MARK: - Luminous Arc Overlay（克制微光星点沿轻弧落键，不遮挡中段文字）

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
                        y: min(origin.y, target.y) - 20
                    )
                    let pos = quadBezier(p0: origin, p1: control, p2: target, t: eased)
                    let trailU = easeInOutCubic(max(0.0, rawU - 0.12))
                    let trailPos = quadBezier(p0: origin, p1: control, p2: target, t: trailU)
                    let fadeEnvelope = sin(rawU * .pi)

                    Circle()
                        .fill(step.zone.tintColor.opacity(0.32 * fadeEnvelope))
                        .frame(width: 5, height: 5)
                        .blur(radius: 1.5)
                        .position(trailPos)

                    ZStack {
                        Circle()
                            .fill(step.zone.tintColor.opacity(0.28))
                            .frame(width: 14, height: 14)
                            .blur(radius: 3)
                        Circle()
                            .fill(step.zone.tintColor)
                            .frame(width: 6.5, height: 6.5)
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

            Text("敲完自动上屏 · 点大字或按 0 重播 · Esc 退出跟打")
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
        0.24 + Double(index) * 0.11
    }

    private func landingTime(forStep index: Int) -> Double {
        flightStartTime(forStep: index) + 0.19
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
