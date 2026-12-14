import AppKit
import SwiftUI
import ZiguEngine
import ZiguUI

/// 无焦点悬浮候选窗控制器（NSPanel + SwiftUI CandidatePanelView）+ Shift 切换模式轻量光标提示 HUD。
final class CandidateWindowController {
    private let panel: NSPanel
    private let hostingView: NSHostingView<CandidatePanelView>
    private let toastPanel: NSPanel
    private var toastHideWorkItem: DispatchWorkItem?
    private let engine: ZiguEngine
    private var lastAnchorRect: NSRect = .zero
    private var layoutEpoch: UInt64 = 0

    init(engine: ZiguEngine, onSelectCandidate: @escaping (Int) -> Void) {
        self.engine = engine

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 64),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = false

        let rootView = CandidatePanelView(
            engine: engine,
            onSelectCandidate: onSelectCandidate
        )
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = [.intrinsicContentSize]
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView = hostingView

        let toastPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 108, height: 32),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        toastPanel.level = .popUpMenu
        toastPanel.isOpaque = false
        toastPanel.backgroundColor = .clear
        toastPanel.hasShadow = false
        toastPanel.hidesOnDeactivate = false
        toastPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        toastPanel.ignoresMouseEvents = true

        self.panel = panel
        self.hostingView = hostingView
        self.toastPanel = toastPanel
    }

    func update(anchorRect: NSRect) {
        hideModeToast()

        guard !engine.buffer.isEmpty else {
            hide()
            return
        }

        lastAnchorRect = anchorRect
        layoutEpoch &+= 1
        let expectedEpoch = layoutEpoch

        applyFrame(anchorRect: anchorRect)
        panel.orderFrontRegardless()

        DispatchQueue.main.async { [weak self] in
            guard let self, self.layoutEpoch == expectedEpoch, !self.engine.buffer.isEmpty else { return }
            self.applyFrame(anchorRect: self.lastAnchorRect)
        }
    }

    func hide() {
        layoutEpoch &+= 1
        panel.orderOut(nil)
    }

    /// Shift 切换模式时在光标旁闪现一颗简洁的玻璃态模式胶囊（0.85s 自动淡出）。
    func showModeToast(scheme: InputScheme, anchorRect: NSRect) {
        toastHideWorkItem?.cancel()

        let toastHost = NSHostingView(rootView: ModeSwitchToastView(scheme: scheme))
        toastHost.sizingOptions = [.intrinsicContentSize]
        toastHost.translatesAutoresizingMaskIntoConstraints = false
        toastPanel.contentView = toastHost
        toastHost.layoutSubtreeIfNeeded()

        let size = toastHost.fittingSize
        let width = max(84, ceil(size.width))
        let height = max(28, ceil(size.height))

        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorRect.origin) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var originX = anchorRect.minX
        var originY = anchorRect.minY - height - 6
        if originY < visibleFrame.minY + 10 {
            originY = anchorRect.maxY + 6
        }
        originX = max(visibleFrame.minX + 10, min(visibleFrame.maxX - width - 10, originX))

        toastPanel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        toastPanel.alphaValue = 1.0
        toastPanel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.18
                self.toastPanel.animator().alphaValue = 0.0
            }, completionHandler: {
                self.toastPanel.orderOut(nil)
                self.toastPanel.alphaValue = 1.0
            })
        }
        toastHideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: workItem)
    }

    func hideModeToast() {
        toastHideWorkItem?.cancel()
        toastHideWorkItem = nil
        toastPanel.orderOut(nil)
    }

    private func applyFrame(anchorRect: NSRect) {
        hostingView.invalidateIntrinsicContentSize()
        hostingView.layoutSubtreeIfNeeded()

        let intrinsic = hostingView.intrinsicContentSize
        let fitting = hostingView.fittingSize
        let measuredWidth = (intrinsic.width > 0 && intrinsic.width.isFinite) ? intrinsic.width : fitting.width
        let measuredHeight = (intrinsic.height > 0 && intrinsic.height.isFinite) ? intrinsic.height : fitting.height

        let width = max(240, ceil(measuredWidth))
        let height = max(56, ceil(measuredHeight))

        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorRect.origin) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let margin: CGFloat = 6
        let padding: CGFloat = 10

        var originX = anchorRect.minX
        var originY = anchorRect.minY - height - margin

        if originY < visibleFrame.minY + padding {
            let aboveY = anchorRect.maxY + margin
            if aboveY + height <= visibleFrame.maxY - padding {
                originY = aboveY
            } else {
                originY = max(visibleFrame.minY + padding, min(visibleFrame.maxY - height - padding, originY))
            }
        }

        if originX + width > visibleFrame.maxX - padding {
            originX = visibleFrame.maxX - width - padding
        }
        originX = max(visibleFrame.minX + padding, originX)

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    }
}

private struct ModeSwitchToastView: View {
    let scheme: InputScheme

    private var accentColor: Color {
        switch scheme {
        case .pinyin:  return Color.accentColor
        case .wubi:    return Color.orange
        case .english: return Color.secondary
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(scheme.shortLabel)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(accentColor)
                )

            Text(scheme.displayName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(accentColor.opacity(0.35), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 4)
    }
}
