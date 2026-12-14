import AppKit
import SwiftUI
import ZiguEngine
import ZiguUI

/// 无焦点悬浮候选窗控制器（NSPanel + SwiftUI CandidatePanelView）。
/// 解决首次按键时 SwiftUI 异步排版导致 fittingSize 滞后一帧、浮窗贴底被截断的问题。
final class CandidateWindowController {
    private let panel: NSPanel
    private let hostingView: NSHostingView<CandidatePanelView>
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

        self.panel = panel
        self.hostingView = hostingView
    }

    func update(anchorRect: NSRect) {
        guard !engine.buffer.isEmpty else {
            hide()
            return
        }

        lastAnchorRect = anchorRect
        layoutEpoch &+= 1
        let expectedEpoch = layoutEpoch

        // 1. 立即同步强制刷新一轮排版并定位（消除大部分延迟）
        applyFrame(anchorRect: anchorRect)
        panel.orderFrontRegardless()

        // 2. 在下一帧 RunLoop 再次测量并校准（捕获 SwiftUI @Published 异步更新后的真实最终尺寸）
        DispatchQueue.main.async { [weak self] in
            guard let self, self.layoutEpoch == expectedEpoch, !self.engine.buffer.isEmpty else { return }
            self.applyFrame(anchorRect: self.lastAnchorRect)
        }
    }

    func hide() {
        layoutEpoch &+= 1
        panel.orderOut(nil)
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

        // 若下方空间不足以完整显示，立刻翻转到光标上方
        if originY < visibleFrame.minY + padding {
            let aboveY = anchorRect.maxY + margin
            if aboveY + height <= visibleFrame.maxY - padding {
                originY = aboveY
            } else {
                // 极端情况下（比如窗口极高或光标靠近屏幕上下边缘），强行钳制在屏幕可见区内
                originY = max(visibleFrame.minY + padding, min(visibleFrame.maxY - height - padding, originY))
            }
        }

        // 水平方向防溢出屏幕左右边缘
        if originX + width > visibleFrame.maxX - padding {
            originX = visibleFrame.maxX - width - padding
        }
        originX = max(visibleFrame.minX + padding, originX)

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
    }
}
