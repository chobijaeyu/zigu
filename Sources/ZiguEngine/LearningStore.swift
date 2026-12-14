import Foundation

/// 本地学习历史持久化与进程内共享仓储：
/// - 多个 `ZiguEngine`（如多宿主窗口 `ZiguInputController`）共享同一 `LearningStore` 时，
///   所有读写均经由串行锁在单一内存真值上原子变更，彻底消除跨窗口旧快照互相覆盖。
/// - 支持 v1 -> v2 安全迁移（升级前自动备份旧文件），遇到未知未来版本或损坏 JSON 时拒绝静默覆盖。
public final class LearningStore: @unchecked Sendable {
    private let fileURL: URL?
    private let stateLock = NSLock()
    private let ioQueue = DispatchQueue(label: "dev.zigu.learning-store", qos: .utility)
    private var cachedHistory: LearningHistory?
    private var persistenceBlocked = false
    private var pendingSave: DispatchWorkItem?

    public static var inMemory: LearningStore {
        LearningStore(fileURL: nil)
    }

    public static func defaultStore(profile: String) -> LearningStore {
        let fm = FileManager.default
        guard let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return .inMemory
        }
        let dir = appSupport.appendingPathComponent("Zigu", isDirectory: true)
        return LearningStore(fileURL: dir.appendingPathComponent("learning-\(profile).json"))
    }

    public init(fileURL: URL?) {
        self.fileURL = fileURL
    }

    /// 从磁盘重新加载学习历史（用于初始化、迁移验证与测试），并同步更新内存缓存。
    public func load() -> LearningHistory {
        stateLock.lock()
        defer { stateLock.unlock() }
        let loaded = readFromDiskLocked()
        cachedHistory = loaded
        return loaded
    }

    /// 获取当前进程内最新的学习历史快照（首次访问时从磁盘惰性加载）。
    public func snapshot() -> LearningHistory {
        stateLock.lock()
        defer { stateLock.unlock() }
        return ensureLoadedLocked()
    }

    /// 进程内串行原子变更学习历史并按需异步合并落盘，返回变更后的最新快照。
    @discardableResult
    public func mutate(
        persist: Bool = true,
        _ body: (inout LearningHistory) -> Void
    ) -> LearningHistory {
        stateLock.lock()
        var current = ensureLoadedLocked()
        body(&current)
        cachedHistory = current
        let shouldPersist = persist && !persistenceBlocked
        stateLock.unlock()

        if shouldPersist {
            scheduleSave(current)
        }
        return current
    }

    /// 异步合并落盘（避免逐键同步 I/O 阻塞输入热路径）。
    public func scheduleSave(_ history: LearningHistory) {
        guard let fileURL else { return }
        stateLock.lock()
        let blocked = persistenceBlocked
        if !blocked {
            cachedHistory = history
        }
        stateLock.unlock()
        guard !blocked else { return }

        ioQueue.async { [weak self] in
            guard let self else { return }
            self.pendingSave?.cancel()
            let work = DispatchWorkItem {
                Self.writeAtomically(history, to: fileURL)
            }
            self.pendingSave = work
            self.ioQueue.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    /// 同步立即落盘当前最新快照（用于测试或进程退出前）。
    public func saveImmediately() {
        let current = snapshot()
        saveImmediately(current)
    }

    /// 同步立即落盘指定快照（若处于只读保护态则拒绝覆盖磁盘文件）。
    public func saveImmediately(_ history: LearningHistory) {
        guard let fileURL else { return }
        stateLock.lock()
        let blocked = persistenceBlocked
        if !blocked {
            cachedHistory = history
        }
        stateLock.unlock()
        guard !blocked else { return }

        ioQueue.sync {
            pendingSave?.cancel()
            Self.writeAtomically(history, to: fileURL)
        }
    }

    public func clear() {
        stateLock.lock()
        cachedHistory = LearningHistory()
        persistenceBlocked = false
        stateLock.unlock()

        guard let fileURL else { return }
        ioQueue.sync {
            pendingSave?.cancel()
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    // MARK: - Internal helpers

    private func ensureLoadedLocked() -> LearningHistory {
        if let cachedHistory {
            return cachedHistory
        }
        let loaded = readFromDiskLocked()
        cachedHistory = loaded
        return loaded
    }

    private func readFromDiskLocked() -> LearningHistory {
        guard let fileURL else {
            persistenceBlocked = false
            return LearningHistory()
        }
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else {
            persistenceBlocked = false
            return LearningHistory()
        }
        guard let data = try? Data(contentsOf: fileURL),
              var history = try? JSONDecoder().decode(LearningHistory.self, from: data) else {
            // 磁盘文件损坏或不可读：切入内存只读退回模式，绝不静默覆盖用户原文件
            persistenceBlocked = true
            return LearningHistory()
        }
        if history.schemaVersion > LearningHistory.currentSchemaVersion {
            // 遇到未知未来版本：拒绝降级覆盖
            persistenceBlocked = true
            return LearningHistory()
        }
        if history.schemaVersion < LearningHistory.currentSchemaVersion {
            let backupURL = fileURL.appendingPathExtension("v\(history.schemaVersion).bak")
            if !fm.fileExists(atPath: backupURL.path) {
                try? fm.copyItem(at: fileURL, to: backupURL)
            }
            history.schemaVersion = LearningHistory.currentSchemaVersion
        }
        persistenceBlocked = false
        return history
    }

    private static func writeAtomically(_ history: LearningHistory, to fileURL: URL) {
        do {
            let fm = FileManager.default
            let dir = fileURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(history)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 写入失败时静默退回内存模式，绝不阻塞输入法
        }
    }
}
