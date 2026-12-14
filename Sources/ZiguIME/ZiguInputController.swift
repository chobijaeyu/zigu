import AppKit
import InputMethodKit
import ZiguEngine

/// 字骨 macOS 系统级输入法控制器（IMKInputController）。
/// 多个宿主应用各自拥有独立的 ZiguEngine 会话，共享不可变 Lexicon 词库与用户学习/收藏持久化，彻底杜绝跨应用会话污染。
@objc(ZiguInputController)
final class ZiguInputController: IMKInputController {
    private static let sharedLexicon: Lexicon = {
        (try? Lexicon.loadBundledDefault())
            ?? Lexicon(dataset: WubiSchemaDataset(schemaName: "98版五笔", version: "empty", entries: []))
    }()
    private static let sharedLearningStore = LearningStore.defaultStore(profile: "ime")
    private static let sharedBookmarkStore = ExplorerBookmarkStore.defaultShared()
    private static var sharedInputScheme: InputScheme = .pinyin

    private lazy var engine: ZiguEngine = {
        let eng = ZiguEngine(
            lexicon: Self.sharedLexicon,
            learningStore: Self.sharedLearningStore,
            bookmarkStore: Self.sharedBookmarkStore
        )
        eng.setInputScheme(Self.sharedInputScheme)
        return eng
    }()

    private lazy var windowController: CandidateWindowController = {
        CandidateWindowController(engine: engine) { [weak self] index in
            guard let self, let client = self.client() else { return }
            let action = self.engine.commitCandidate(at: index)
            self.apply(action: action, client: client)
        }
    }()

    private var pendingSoloShiftKeyCode: UInt16?
    private var hintTimer: Timer?

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue | NSEvent.EventTypeMask.flagsChanged.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        pendingSoloShiftKeyCode = nil
        stopHintTimer()
        engine.setInputScheme(Self.sharedInputScheme)
        engine.reloadBookmarks()
        windowController.hide()
        windowController.hideModeToast()
    }

    override func deactivateServer(_ sender: Any!) {
        pendingSoloShiftKeyCode = nil
        stopHintTimer()
        engine.cancelComposition()
        windowController.hide()
        windowController.hideModeToast()
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        stopHintTimer()
        guard let client = sender as? IMKTextInput else { return }
        if let committed = engine.forceCommitAll() {
            client.insertText(committed, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        windowController.hide()
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, let client = sender as? IMKTextInput else {
            return false
        }

        engine.setInputScheme(Self.sharedInputScheme)

        // 监听单独按下并松开同一侧 Shift 键：在「中（混输）↔ 英」之间两态切换
        if event.type == .flagsChanged {
            let isShiftKey = event.keyCode == 56 || event.keyCode == 60
            let activeMods = event.modifierFlags.intersection([.shift, .command, .control, .option])

            if isShiftKey {
                if activeMods == [.shift] {
                    pendingSoloShiftKeyCode = event.keyCode
                } else if activeMods.isEmpty, pendingSoloShiftKeyCode == event.keyCode {
                    pendingSoloShiftKeyCode = nil
                    stopHintTimer()
                    let result = engine.cycleInputScheme()
                    Self.sharedInputScheme = result.newScheme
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
                    pendingSoloShiftKeyCode = nil
                }
            } else {
                pendingSoloShiftKeyCode = nil
            }
            return false
        }

        guard event.type == .keyDown else {
            return false
        }

        pendingSoloShiftKeyCode = nil

        if engine.inputScheme == .english {
            return false
        }

        let blockedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
        if !event.modifierFlags.intersection(blockedModifiers).isEmpty {
            return false
        }

        let hasShift = event.modifierFlags.contains(.shift)

        let isChunkPractice: Bool = {
            if case .chunkPractice = engine.mode { return true }
            return false
        }()

        switch event.keyCode {
        case 48: // Tab: 放行 Shift+Tab；普通 Tab 展开/收起拆字卡
            guard !hasShift, !engine.buffer.isEmpty else { return false }
            let action = engine.handleTabToggleCard()
            apply(action: action, client: client)
            return action != .ignored

        case 53: // Esc: 先退出练块/收起拆字卡，再清空拼音
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.handleEscape()
            apply(action: action, client: client)
            return true

        case 51: // Backspace
            guard !engine.buffer.isEmpty else { return false }
            let action = engine.handleBackspace()
            apply(action: action, client: client)
            return true

        case 123: // Left Arrow: 放行 Shift+Left；练块时屏蔽，浏览态左移选字
            guard !hasShift else { return false }
            guard !engine.buffer.isEmpty, !isChunkPractice else { return isChunkPractice }
            let action = engine.moveSelection(delta: -1)
            apply(action: action, client: client)
            return true

        case 124: // Right Arrow: 放行 Shift+Right；练块时屏蔽，浏览态右移选字
            guard !hasShift else { return false }
            guard !engine.buffer.isEmpty, !isChunkPractice else { return isChunkPractice }
            let action = engine.moveSelection(delta: 1)
            apply(action: action, client: client)
            return true

        case 125: // Down Arrow: 放行 Shift+Down；练块中为当前格升一级提示，浏览态展开拆字卡
            guard !hasShift, !engine.buffer.isEmpty else { return false }
            let action = isChunkPractice ? engine.requestHintStep() : engine.setCardExpanded(true)
            apply(action: action, client: client)
            return true

        case 126: // Up Arrow: 放行 Shift+Up；退出练块或收起下方拆字卡
            guard !hasShift, !engine.buffer.isEmpty else { return false }
            let action = engine.setCardExpanded(false)
            apply(action: action, client: client)
            return true

        case 44: // '/' or '?': 练块中屏蔽，浏览态切换拆字卡
            guard !engine.buffer.isEmpty, !isChunkPractice else { return isChunkPractice }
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

        case 29: // '0': 仅非练块态拆字卡展开时重播动效
            guard !engine.buffer.isEmpty, engine.isCardExpanded, !isChunkPractice else { return false }
            engine.replayBreakdownAnimation()
            return true

        case 33: // '[': 非练块态切前一个字
            guard !engine.buffer.isEmpty, !isChunkPractice, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true else {
                return false
            }
            let action = engine.moveFocusedChar(delta: -1)
            apply(action: action, client: client)
            return true

        case 30: // ']': 非练块态切后一个字
            guard !engine.buffer.isEmpty, !isChunkPractice, engine.isCardExpanded, engine.selectedCandidateItem?.isMultiChar == true else {
                return false
            }
            let action = engine.moveFocusedChar(delta: 1)
            apply(action: action, client: client)
            return true

        case 49, 36: // Space / Return: 上屏当前高亮候选（练块中途按空格同样完整上屏整句）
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
                    return action != .ignored
                }
            }

            return false
        }
    }

    // MARK: - Sync marked text, floating panel & hint timer

    private func apply(action: EngineAction, client: IMKTextInput) {
        switch action {
        case .committed(let text, _):
            stopHintTimer()
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            windowController.hide()

        case .partialCommitted(let text):
            stopHintTimer()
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
                stopHintTimer()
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
                syncHintTimer()
            }

        case .ignored:
            break
        }
    }

    private func syncHintTimer() {
        guard case .chunkPractice = engine.mode else {
            stopHintTimer()
            return
        }
        if hintTimer == nil {
            let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
                guard let self else { return }
                guard case .chunkPractice(let current) = self.engine.mode else {
                    self.stopHintTimer()
                    return
                }
                let result = self.engine.tickHintElapsed(
                    sessionID: current.sessionID,
                    slotIndex: current.cursor,
                    revision: current.slotRevision
                )
                if result == .updated, let client = self.client() {
                    self.windowController.update(anchorRect: self.cursorRect(for: client))
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            hintTimer = timer
        }
    }

    private func stopHintTimer() {
        hintTimer?.invalidate()
        hintTimer = nil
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
