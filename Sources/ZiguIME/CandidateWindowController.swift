import AppKit
import SwiftUI
import ZiguEngine
import ZiguUI

/// 无焦点悬浮候选窗控制器（NSPanel + SwiftUI CandidatePanelView）。
/// 不抢占当前输入应用焦点，自动贴合系统光标下方并在接近屏幕边缘时智能翻转。
final class CandidateWindowController {
    private let panel: NSPanel
    private let hostingView: NSHostingView<CandidatePanelView>
    private let engine: ZiguEngine
    private var onSelectCandidate: (Int) -> Void

    init(engine: ZiguEngine, onSelectCandidate: @escaping (Int) -> Void) {
        self.engine = engine
        self.onSelectCandidate = onSelectCandidate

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

        // 先让 SwiftUI 重新计算紧凑态或展开态的真实内容尺寸
        hostingView.invalidateIntrinsicContentSize()
        let fittingSize = hostingView.fittingSize
        let width = max(240, fittingSize.width)
        let height = max(54, fittingSize.height)

        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchorRect.origin) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let margin: CGFloat = 6
        var originX = anchorRect.minX
        var originY = anchorRect.minY - height - margin

        // 若下方空间不足，自动翻转到光标上方
        if originY < visibleFrame.minY + 8 {
            originY = anchorRect.maxY + margin
        }
        // 水平方向防溢出屏幕右边缘
        if originX + width > visibleFrame.maxX - 8 {
            originX = max(visibleFrame.minX + 8, visibleFrame.maxX - width - 8)
        }
        originX = max(visibleFrame.minX + 8, originX)

        panel.setFrame(NSRect(x: originX, y: originY, width: width, height: height), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }
}
