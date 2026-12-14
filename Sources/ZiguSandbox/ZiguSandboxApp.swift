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
                .frame(minWidth: 700, minHeight: 490)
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
    @Published var committedText: String = ""
    @Published var statusBanner: String = "←/→ 选字 · ↓/↑ 展开收起拆字卡 · Tab 原地跟打 · Space 上屏"
    @Published var showWubiMap: Bool = false
    @Published var showAnimationLab: Bool = false
    private var keyMonitor: Any?

    let quickSamples: [(label: String, pinyin: String)] = [
        ("好 (紧凑态)", "hao"),
        ("字 (识别码)", "zi"),
        ("骨 (98码元)", "gu"),
        ("赢 (自动展开)", "ying"),
        ("尴 (自动展开)", "gan"),
        ("照 (标准4码)", "zhao"),
        ("沐 (捺1识别)", "mu"),
        ("笔 (98毛在E)", "bi")
    ]

    init() {
        let loaded = (try? ZiguEngine.loadBundledDefault())
            ?? ZiguEngine(dataset: WubiSchemaDataset(schemaName: "98版五笔", version: "empty", entries: []))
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

    func clearAll() {
        committedText = ""
        engine.handleEscape()
    }

    func injectSample(_ pinyin: String) {
        engine.handleEscape()
        engine.handleEscape()
        for ch in pinyin {
            engine.handleLetter(ch)
        }
    }

    func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            if self.showWubiMap {
                if event.keyCode == 53 {
                    self.showWubiMap = false
                    return nil
                }
                return event
            }

            if self.showAnimationLab {
                switch event.keyCode {
                case 53: // Esc
                    self.showAnimationLab = false
                    return nil
                case 49: // Space replays animation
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
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    func handleAction(_ action: EngineAction) {
        switch action {
        case .committed(let text, let practiced):
            committedText.append(text)
            if practiced {
                statusBanner = "漂亮！刚用 98 五笔亲手敲出了「\(text)」"
            } else {
                statusBanner = "已上屏「\(text)」— 按 ↓ 可看拆字卡，按 Tab 可原地五笔跟打"
            }
        case .partialCommitted(let text):
            committedText.append(text)
            statusBanner = "已分段上屏「\(text)」，继续选择剩余拼音"
        case .updated, .ignored:
            break
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 48: // Tab: toggle inline practice (auto-expands breakdown card)
            let action = engine.togglePracticeMode()
            if action != .ignored {
                if case .wubiPractice(let target, _, _) = engine.mode {
                    statusBanner = "已进入「\(target.char)」原地跟打：照着下方拆字卡敲出 \(target.wubiFull.uppercased())"
                } else {
                    statusBanner = "已回到拼音伴随模式"
                }
                return true
            }
            return false

        case 53: // Esc
            return engine.handleEscape() != .ignored

        case 51: // Backspace
            if engine.handleBackspace() != .ignored {
                return true
            }
            if !committedText.isEmpty {
                committedText.removeLast()
                return true
            }
            return false

        case 123: // Left Arrow: previous horizontal candidate
            return engine.moveSelection(delta: -1) != .ignored

        case 124: // Right Arrow: next horizontal candidate
            return engine.moveSelection(delta: 1) != .ignored

        case 125: // Down Arrow: expand breakdown card
            return engine.setCardExpanded(true) != .ignored

        case 126: // Up Arrow: collapse breakdown card
            return engine.setCardExpanded(false) != .ignored

        case 44: // '/' or '?' toggles breakdown card
            if !engine.candidateItems.isEmpty {
                return engine.toggleCardExpanded() != .ignored
            }
            return false

        case 24: // '=' replays inline breakdown animation
            if !engine.buffer.isEmpty, engine.isCardExpanded {
                engine.replayBreakdownAnimation()
                return true
            }
            return false

        case 33: // '[' previous char in phrase
            if engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true {
                return engine.moveFocusedChar(delta: -1) != .ignored
            }
            return false

        case 30: // ']' next char in phrase
            if engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true {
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
            if let digit = Int(String(ch)), digit >= 1, digit <= 7, !engine.candidates.isEmpty {
                if case .pinyin = engine.mode {
                    handleAction(engine.commitCandidate(at: digit - 1))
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
                        viewModel.showWubiMap = true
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
        .onAppear { viewModel.installKeyMonitor() }
        .onDisappear { viewModel.removeKeyMonitor() }
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("字骨 · Zigu")
                        .font(.system(size: 19, weight: .bold))
                    Text("v0.3 动效实验")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                Text("默认紧凑不挡视线，按 ↓ 或 Tab 展开拆字卡，点右侧体验 3 种拆字落键动效")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Toggle("易忘字自动展开", isOn: $engine.autoExpandTricky)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))

            Button("拆字动效实验室") {
                viewModel.openAnimationLab(for: engine.highlightedEntry?.char)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("2 分钟地图") {
                viewModel.showWubiMap = true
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
                Text("试打：")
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
            Text(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? "直接敲拼音试试（普通字保持紧凑，按 ↓ 看拆字卡，易忘字自动展开）…" : viewModel.committedText)
                .font(.system(size: 19))
                .foregroundStyle(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? Color.secondary.opacity(0.5) : Color.primary)

            if !engine.buffer.isEmpty {
                Text(engine.buffer)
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
        HStack {
            Text(viewModel.statusBanner)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            let practicedTotal = engine.mastery.values.reduce(0) { $0 + $1.practicedCount }
            Text("本次已跟打掌握：\(practicedTotal) 次")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(practicedTotal > 0 ? .green : .secondary)
        }
    }
}
