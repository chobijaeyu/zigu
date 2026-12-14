import AppKit
import SwiftUI
import ZiguEngine
import ZiguUI

@main
struct ZiguSandboxApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let viewModel = SandboxViewModel()

    var body: some Scene {
        WindowGroup("字骨 · Zigu Sandbox") {
            SandboxContentView(viewModel: viewModel, engine: viewModel.engine)
                .frame(minWidth: 740, minHeight: 540)
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class SandboxViewModel: ObservableObject {
    let engine: ZiguEngine
    let animationLabModel: SplitAnimationLabModel
    let warmupModel = ZoneWarmupModel()
    let blindQuizModel = BlindQuizModel()
    let explorerModel = WubiExplorerModel()

    @Published var committedText: String = ""
    @Published var statusBanner: String = "←/→ 选词 · Tab 轻练一块（↓ 按需看键位）· Space 随时整句上屏 · 探索器看为什么"
    @Published var showWubiMap: Bool = false
    @Published var showAnimationLab: Bool = false
    @Published var showZoneWarmup: Bool = false
    @Published var showBlindQuiz: Bool = false
    @Published var showExplorer: Bool = false

    private var keyMonitor: Any?
    private var hintTimer: Timer?

    let quickSamples: [(label: String, pinyin: String)] = [
        ("我们", "women"),
        ("问题", "wenti"),
        ("他们", "tamen"),
        ("今天天气真好", "jintiantianqizhenhao"),
        ("找一下", "zhaoyixia"),
        ("输入法", "shurufa")
    ]

    init() {
        let store = LearningStore.defaultStore(profile: "sandbox")
        let loaded = (try? ZiguEngine.loadBundledDefault(learningStore: store))
            ?? ZiguEngine(
                dataset: WubiSchemaDataset(schemaName: "98版五笔", version: "empty", entries: []),
                learningStore: store
            )
        self.engine = loaded
        self.animationLabModel = SplitAnimationLabModel(entries: loaded.allEntries)
    }

    func openAnimationLab(for char: String? = nil) {
        if let char, animationLabModel.sampleEntries.contains(where: { $0.char == char }) {
            animationLabModel.selectCharacter(char)
        } else {
            animationLabModel.replay()
        }
        showAnimationLab = true
    }

    func openZoneWarmup() {
        warmupModel.reset()
        showZoneWarmup = true
    }

    func openBlindQuiz() {
        blindQuizModel.start(history: engine.learningHistory, catalog: engine.teachingCatalog)
        showBlindQuiz = true
    }

    func openWubiMap() {
        engine.recordMapOpenedAsAid()
        showWubiMap = true
    }

    func openExplorer() {
        engine.reloadBookmarks()
        showExplorer = true
    }

    func clearAll() {
        committedText = ""
        engine.cancelComposition()
        stopHintTimer()
    }

    func injectSample(_ pinyin: String) {
        engine.cancelComposition()
        for ch in pinyin {
            engine.handleLetter(ch)
        }
        syncHintTimer()
    }

    func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            if self.showZoneWarmup {
                if event.keyCode == 53 {
                    self.showZoneWarmup = false
                    return nil
                }
                if let chars = event.charactersIgnoringModifiers, chars.count == 1, let ch = chars.first, ch.isASCII && ch.isLetter {
                    self.warmupModel.handleKey(ch)
                    return nil
                }
                return event
            }

            if self.showBlindQuiz {
                if event.keyCode == 53 {
                    self.showBlindQuiz = false
                    return nil
                }
                if !self.blindQuizModel.isFinished,
                   let chars = event.charactersIgnoringModifiers, chars.count == 1, let ch = chars.first, ch.isASCII && ch.isLetter {
                    self.blindQuizModel.submitKey(ch)
                    return nil
                }
                return event
            }

            if self.showExplorer {
                if event.keyCode == 53 {
                    self.showExplorer = false
                    return nil
                }
                return event
            }

            if self.showWubiMap {
                if event.keyCode == 53 {
                    self.showWubiMap = false
                    return nil
                }
                return event
            }

            if self.showAnimationLab {
                switch event.keyCode {
                case 53:
                    self.showAnimationLab = false
                    return nil
                case 49:
                    self.animationLabModel.replay()
                    return nil
                default:
                    if let chars = event.charactersIgnoringModifiers {
                        if chars == "1" { self.animationLabModel.selectStyle(.arcDrop); return nil }
                        if chars == "2" { self.animationLabModel.selectStyle(.magneticSnap); return nil }
                        if chars == "3" { self.animationLabModel.selectStyle(.beamTrace); return nil }
                    }
                    return event
                }
            }

            if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) {
                return event
            }
            return self.handleKeyEvent(event) ? nil : event
        }
    }

    func removeKeyMonitor() {
        stopHintTimer()
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    func handleAction(_ action: EngineAction) {
        switch action {
        case .committed(let text, let practiced):
            committedText.append(text)
            stopHintTimer()
            if practiced {
                statusBanner = "已整句上屏「\(text)」— 练块证据已记入字根/词块双账本"
            } else {
                statusBanner = "已上屏「\(text)」— 按 Tab 可原地练一块，按 ↓ 可查字"
            }
        case .partialCommitted(let text):
            committedText.append(text)
            statusBanner = "已分段上屏「\(text)」，继续选择剩余拼音"
        case .updated:
            syncHintTimer()
        case .ignored:
            break
        }
    }

    private func syncHintTimer() {
        guard case .chunkPractice = engine.mode else {
            stopHintTimer()
            return
        }
        guard hintTimer == nil else { return }
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard case .chunkPractice(let session) = self.engine.mode else {
                self.stopHintTimer()
                return
            }
            _ = self.engine.tickHintElapsed(
                sessionID: session.sessionID,
                slotIndex: session.cursor,
                revision: session.slotRevision
            )
        }
        RunLoop.main.add(timer, forMode: .common)
        hintTimer = timer
    }

    private func stopHintTimer() {
        hintTimer?.invalidate()
        hintTimer = nil
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let isChunkPractice: Bool = {
            if case .chunkPractice = engine.mode { return true }
            return false
        }()

        switch event.keyCode {
        case 48: // Tab: 整句练块 / 单字跟打
            let action = engine.togglePracticeMode()
            if action != .ignored {
                syncHintTimer()
                if case .chunkPractice(let session) = engine.mode {
                    statusBanner = "正在练块「\(session.plan.chunkText)」：完成或按空格均完整上屏原句，按 ↓ 逐层提示"
                } else if case .wubiPractice(let target, _, _) = engine.mode {
                    statusBanner = "正在跟打单字「\(target.char)」"
                } else {
                    statusBanner = "已回到拼音浏览模式"
                }
                return true
            }
            return false

        case 53: // Esc
            let action = engine.handleEscape()
            syncHintTimer()
            return action != .ignored

        case 51: // Backspace
            if engine.handleBackspace() != .ignored {
                syncHintTimer()
                return true
            }
            if !committedText.isEmpty {
                committedText.removeLast()
                return true
            }
            return false

        case 123: // Left Arrow
            guard !isChunkPractice else { return true }
            return engine.moveSelection(delta: -1) != .ignored

        case 124: // Right Arrow
            guard !isChunkPractice else { return true }
            return engine.moveSelection(delta: 1) != .ignored

        case 125: // Down Arrow: 练块时为当前格升一级提示；浏览态展开查字卡
            let action = isChunkPractice ? engine.requestHintStep() : engine.setCardExpanded(true)
            return action != .ignored

        case 126: // Up Arrow: 退出练块 / 收起查字卡
            let action = engine.setCardExpanded(false)
            syncHintTimer()
            return action != .ignored

        case 44: // '/' or '?'
            guard !isChunkPractice, !engine.candidateItems.isEmpty else { return isChunkPractice }
            return engine.toggleCardExpanded() != .ignored

        case 24: // '=' replays inline breakdown animation (non-chunkPractice only)
            if !isChunkPractice, !engine.buffer.isEmpty, engine.isCardExpanded {
                engine.replayBreakdownAnimation()
                return true
            }
            return false

        case 33: // '[' previous char in phrase
            if !isChunkPractice, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true {
                return engine.moveFocusedChar(delta: -1) != .ignored
            }
            return false

        case 30: // ']' next char in phrase
            if !isChunkPractice, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true {
                return engine.moveFocusedChar(delta: 1) != .ignored
            }
            return false

        case 49, 36: // Space / Return
            if !engine.buffer.isEmpty {
                handleAction(engine.commitSelected())
                return true
            }
            if event.keyCode == 49 {
                committedText.append(" ")
                return true
            }
            return false

        default:
            guard let chars = event.charactersIgnoringModifiers, chars.count == 1, let ch = chars.first else {
                return false
            }
            if ch.isASCII && ch.isLetter {
                handleAction(engine.handleLetter(ch))
                return true
            }
            if let digit = Int(String(ch)), digit >= 1, digit <= 7, !engine.candidateItems.isEmpty {
                if case .pinyin = engine.mode {
                    handleAction(engine.commitCandidateOnCurrentPage(at: digit - 1))
                    return true
                }
            }
            return false
        }
    }
}

struct SandboxContentView: View {
    @ObservedObject var viewModel: SandboxViewModel
    @ObservedObject var engine: ZiguEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar
            quickSampleBar
            editorSurface

            if !engine.buffer.isEmpty {
                CandidatePanelView(
                    engine: engine,
                    onSelectCandidate: { index in
                        viewModel.handleAction(engine.commitCandidate(at: index))
                    },
                    onOpenMap: {
                        viewModel.openWubiMap()
                    }
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer(minLength: 0)
            footerStatus
        }
        .padding(20)
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: engine.buffer.isEmpty)
        .sheet(isPresented: $viewModel.showWubiMap) {
            WubiMapSheetView {
                viewModel.showWubiMap = false
            }
        }
        .sheet(isPresented: $viewModel.showAnimationLab) {
            SplitAnimationLabView(model: viewModel.animationLabModel) {
                viewModel.showAnimationLab = false
            }
        }
        .sheet(isPresented: $viewModel.showZoneWarmup) {
            ZoneWarmupView(model: viewModel.warmupModel) {
                viewModel.showZoneWarmup = false
            }
        }
        .sheet(isPresented: $viewModel.showBlindQuiz) {
            BlindQuizView(model: viewModel.blindQuizModel) {
                viewModel.showBlindQuiz = false
            }
        }
        .sheet(isPresented: $viewModel.showExplorer) {
            WubiExplorerView(engine: engine, model: viewModel.explorerModel) {
                viewModel.showExplorer = false
            }
        }
        .onAppear { viewModel.installKeyMonitor() }
        .onDisappear { viewModel.removeKeyMonitor() }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("字骨 · Zigu")
                        .font(.system(size: 19, weight: .bold))
                    Text("v1.2 真实拆字 + 探索器")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                Text("输入法只留经审核的可信提示，想懂「为什么这么拆」请打开拆字探索器")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Toggle("伴随提示", isOn: $engine.showCompanionHint)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            Toggle("透明跟打", isOn: $engine.transparentGuidanceMode)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            Button("拆字探索器") {
                viewModel.openExplorer()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("2 分钟热身") {
                viewModel.openZoneWarmup()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("五区地图") {
                viewModel.openWubiMap()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button("清空") {
                viewModel.clearAll()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var quickSampleBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("试打整句：")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                ForEach(viewModel.quickSamples, id: \.pinyin) { sample in
                    Button(sample.label) {
                        viewModel.injectSample(sample.pinyin)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private var editorSurface: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? "直接敲一句拼音（如 jintiantianqizhenhao），按 Tab 练一块、按 Space 整句上屏…" : viewModel.committedText)
                .font(.system(size: 19))
                .foregroundStyle(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? Color.secondary.opacity(0.5) : Color.primary)

            if !engine.buffer.isEmpty {
                Text(engine.formattedPreedit)
                    .font(.system(size: 19, weight: .medium, design: .monospaced))
                    .underline(true, color: .accentColor)
                    .foregroundStyle(Color.accentColor)
            }

            Rectangle()
                .fill(Color.accentColor)
                .frame(width: 2, height: 21)
                .opacity(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
    }

    private var footerStatus: some View {
        let taughtCount = engine.learningHistory.radicals.values.filter(\.isTaught).count
        let hits = engine.learningHistory.independentHits
        let opps = engine.learningHistory.totalOpportunities

        return HStack {
            Text(viewModel.statusBanner)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text("已学核心根：\(taughtCount)/10 · 独立迁移命中：\(hits)/\(opps)")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(hits > 0 ? .green : .secondary)
        }
    }
}
