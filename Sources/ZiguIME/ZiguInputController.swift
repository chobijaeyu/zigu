import AppKit
import InputMethodKit
import ZiguEngine

/// 字骨 macOS 系统级输入法控制器（IMKInputController）。
/// 将系统键盘事件无缝桥接到 ZiguEngine，并用原生 inline marked text + 无焦点 NSPanel 呈现拆字体验。
@objc(ZiguInputController)
final class ZiguInputController: IMKInputController {
    private static let sharedEngine: ZiguEngine = {
        (try? ZiguEngine.loadBundledDefault())
            ?? ZiguEngine(dataset: WubiSchemaDataset(schemaName: "98版五笔", version: "empty", entries: []))
    }()

    private lazy var windowController: CandidateWindowController = {
        CandidateWindowController(engine: Self.sharedEngine) { [weak self] index in
            guard let self, let client = self.client() else { return }
            let action = Self.sharedEngine.commitCandidate(at: index)
            self.apply(action: action, client: client)
        }
    }()

    private var pendingSoloShift: Bool = false

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue | NSEvent.EventTypeMask.flagsChanged.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        pendingSoloShift = false
        windowController.hide()
        windowController.hideModeToast()
    }

    override func deactivateServer(_ sender: Any!) {
        pendingSoloShift = false
        Self.sharedEngine.handleEscape()
        Self.sharedEngine.handleEscape()
        windowController.hide()
        windowController.hideModeToast()
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        guard let client = sender as? IMKTextInput else { return }
        if !Self.sharedEngine.buffer.isEmpty {
            let action = Self.sharedEngine.commitSelected()
            apply(action: action, client: client)
        } else {
            windowController.hide()
        }
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else {
            return false
        }

        let engine = Self.sharedEngine

        // 监听单独按下并松开 Shift 键：依次轮换 拼音 -> 98五笔 -> 英文 -> 拼音
        if event.type == .flagsChanged {
            let isShiftKey = event.keyCode == 56 || event.keyCode == 60
            let activeMods = event.modifierFlags.intersection([.shift, .command, .control, .option])

            if isShiftKey {
                if activeMods == [.shift] {
                    pendingSoloShift = true
                } else if activeMods.isEmpty && pendingSoloShift {
                    pendingSoloShift = false
                    let result = engine.cycleInputScheme()
                    if let raw = result.committedRawBuffer, !raw.isEmpty {
                        client.insertText(raw, replacementRange: NSRange(location: NSNotFound, length: 0))
                    } else {
                        client.setMarkedText(
                            "",
                            selectionRange: NSRange(location: 0, length: 0),
                            replacementRange: NSRange(location: NSNotFound, length: 0)
                        )
                    }
                    windowController.hide()
                    windowController.showModeToast(scheme: result.newScheme, anchorRect: cursorRect(for: client))
                    return true
                } else {
                    pendingSoloShift = false
                }
            } else {
                pendingSoloShift = false
            }
            return false
        }

        guard event.type == .keyDown else {
            return false
        }

        // 任何普通按键按下都取消单按 Shift 判定（保证 Shift+字母大写、Shift+标点绝不误切模式）
        pendingSoloShift = false

        // 英文模式下完全放行所有按键给系统原生处理
        if engine.inputScheme == .english {
            return false
        }

        // 不拦截系统快捷键（Cmd / Ctrl / Option）
        let blockedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
        if !event.modifierFlags.intersection(blockedModifiers).isEmpty {
            return false
        }

        switch event.keyCode {
        case 48: // Tab: 切换原地五笔跟打模式（自动展开拆字卡）
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.togglePracticeMode()
            apply(action: action, client: client)
            return action != .ignored

        case 53: // Esc: 先退出跟打/收起拆字卡，再清空拼音
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.handleEscape()
            apply(action: action, client: client)
            return true

        case 51: // Backspace
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.handleBackspace()
            apply(action: action, client: client)
            return true

        case 123: // Left Arrow: 横排左移选字
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.moveSelection(delta: -1)
            apply(action: action, client: client)
            return true

        case 124: // Right Arrow: 横排右移选字
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.moveSelection(delta: 1)
            apply(action: action, client: client)
            return true

        case 125: // Down Arrow: 展开下方拆字卡
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.setCardExpanded(true)
            apply(action: action, client: client)
            return true

        case 126: // Up Arrow: 收起下方拆字卡
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.setCardExpanded(false)
            apply(action: action, client: client)
            return true

        case 44: // '/' or '?': 快捷展开/收起拆字卡
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.toggleCardExpanded()
            apply(action: action, client: client)
            return true

        case 43, 27, 116: // ',', '-', PageUp: 上一页候选
            guard !engine.buffer.isEmpty, case .pinyin = engine.mode else { return false }
            let action = engine.previousPage()
            apply(action: action, client: client)
            return true

        case 47, 24, 121: // '.', '=', PageDown: 下一页候选
            guard !engine.buffer.isEmpty, case .pinyin = engine.mode else { return false }
            let action = engine.nextPage()
            apply(action: action, client: client)
            return true

        case 29: // '0': 拆字卡展开时重播拆字动效
            guard !engine.buffer.isEmpty, engine.isCardExpanded else { return false }
            engine.replayBreakdownAnimation()
            return true

        case 33: // '[': 词组拆字卡展开时切换到前一个字
            guard !engine.buffer.isEmpty, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true else {
                return false
            }
            let action = engine.moveFocusedChar(delta: -1)
            apply(action: action, client: client)
            return true

        case 30: // ']': 词组拆字卡展开时切换到后一个字
            guard !engine.buffer.isEmpty, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true else {
                return false
            }
            let action = engine.moveFocusedChar(delta: 1)
            apply(action: action, client: client)
            return true

        case 49, 36: // Space / Return: 上屏当前高亮候选
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.commitSelected()
            apply(action: action, client: client)
            return true

        default:
            guard let chars = event.charactersIgnoringModifiers, chars.count == 1, let ch = chars.first else {
                return false
            }

            if ch.isASCII && ch.isLetter {
                let action = engine.handleLetter(ch)
                apply(action: action, client: client)
                return true
            }

            if let digit = Int(String(ch)), digit >= 1, digit <= ZiguEngine.pageSize, !engine.candidateItems.isEmpty {
                if case .pinyin = engine.mode {
                    let action = engine.commitCandidateOnCurrentPage(at: digit - 1)
                    apply(action: action, client: client)
                    return true
                }
            }

            return false
        }
    }

    // MARK: - Sync marked text & floating panel

    private func apply(action: EngineAction, client: IMKTextInput) {
        let engine = Self.sharedEngine

        switch action {
        case .committed(let text, _):
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            windowController.hide()

        case .partialCommitted(let text):
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            let preedit = engine.formattedPreedit
            let marked = NSAttributedString(
                string: preedit,
                attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue]
            )
            client.setMarkedText(
                marked,
                selectionRange: NSRange(location: preedit.count, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
            windowController.update(anchorRect: cursorRect(for: client))

        case .updated:
            if engine.buffer.isEmpty {
                client.setMarkedText(
                    "",
                    selectionRange: NSRange(location: 0, length: 0),
                    replacementRange: NSRange(location: NSNotFound, length: 0)
                )
                windowController.hide()
            } else {
                let preedit = engine.formattedPreedit
                let marked = NSAttributedString(
                    string: preedit,
                    attributes: [
                        .underlineStyle: NSUnderlineStyle.single.rawValue
                    ]
                )
                client.setMarkedText(
                    marked,
                    selectionRange: NSRange(location: preedit.count, length: 0),
                    replacementRange: NSRange(location: NSNotFound, length: 0)
                )
                windowController.update(anchorRect: cursorRect(for: client))
            }

        case .ignored:
            break
        }
    }

    private func cursorRect(for client: IMKTextInput) -> NSRect {
        var lineRect = NSRect.zero
        client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if lineRect == .zero {
            let mouse = NSEvent.mouseLocation
            return NSRect(x: mouse.x, y: mouse.y, width: 2, height: 18)
        }
        return lineRect
    }
}
