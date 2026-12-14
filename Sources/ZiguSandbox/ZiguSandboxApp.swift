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
                .frame(minWidth: 640, minHeight: 520)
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
    @Published var committedText: String = ""
    @Published var statusBanner: String = "直接敲拼音即可体验（试试输入 zi、gu、ying、gan、ga、mu、zhao）"
    private var keyMonitor: Any?

    let quickSamples: [(label: String, pinyin: String)] = [
        ("字 (识别码)", "zi"),
        ("骨 (98码元)", "gu"),
        ("赢 (超4码跳过)", "ying"),
        ("尴 (高频易忘)", "gan"),
        ("尬 (高频易忘)", "ga"),
        ("照 (标准4码)", "zhao"),
        ("沐 (识别码)", "mu"),
        ("笔 (98毛在E)", "bi")
    ]

    init() {
        self.engine = (try? ZiguEngine.loadBundledDefault())
            ?? ZiguEngine(dataset: WubiSchemaDataset(schemaName: "98版五笔", version: "empty", entries: []))
    }

    func clearAll() {
        committedText = ""
        engine.handleEscape()
    }

    func injectSample(_ pinyin: String) {
        engine.handleEscape()
        for ch in pinyin {
            engine.handleLetter(ch)
        }
    }

    func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // 保留 Cmd / Ctrl 快捷键（如 Cmd+Q / Cmd+W）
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
                statusBanner = "已上屏「\(text)」— 下次可以按 Tab 试着用五笔敲一遍"
            }
        case .updated, .ignored:
            break
        }
    }

    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 48: // Tab
            let action = engine.togglePracticeMode()
            if action != .ignored {
                if case .wubiPractice(let target, _, _) = engine.mode {
                    statusBanner = "已进入「\(target.char)」原地跟打：照着右侧拆字卡敲出 \(target.wubiFull.uppercased())"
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

        case 125: // Down Arrow
            return engine.moveSelection(delta: 1) != .ignored

        case 126: // Up Arrow
            return engine.moveSelection(delta: -1) != .ignored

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
            if let digit = Int(String(ch)), digit >= 1, digit <= 8, !engine.candidates.isEmpty {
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
        VStack(alignment: .leading, spacing: 16) {
            headerBar
            quickSampleBar
            editorSurface

            if !engine.buffer.isEmpty {
                CandidatePanelView(engine: engine) { index in
                    viewModel.handleAction(engine.commitCandidate(at: index))
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer(minLength: 0)
            footerStatus
        }
        .padding(20)
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(.spring(response: 0.22, dampingFraction: 0.86), value: engine.buffer.isEmpty)
        .onAppear { viewModel.installKeyMonitor() }
        .onDisappear { viewModel.removeKeyMonitor() }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("字骨 · Zigu")
                        .font(.system(size: 20, weight: .bold))
                    Text("v0.1 沙盒")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                Text("由音入形：打拼音看 98 五笔拆解思路，按 Tab 原地跟打")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("清空文本") {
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? "在这里直接敲击键盘输入拼音…" : viewModel.committedText)
                    .font(.system(size: 20))
                    .foregroundStyle(viewModel.committedText.isEmpty && engine.buffer.isEmpty ? Color.secondary.opacity(0.5) : Color.primary)

                if !engine.buffer.isEmpty {
                    Text(engine.buffer)
                        .font(.system(size: 20, weight: .medium, design: .monospaced))
                        .underline(true, color: .accentColor)
                        .foregroundStyle(Color.accentColor)
                }

                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 2, height: 22)
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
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
