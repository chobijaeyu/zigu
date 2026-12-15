import Foundation

/// 本地学习历史持久化与进程内共享仓储：
/// - 多个 `ZiguEngine`（如多宿主窗口 `ZiguInputController`）共享同一 `LearningStore` 时，
///   所有读写均经由串行锁在单一内存真值上原子变更，并在同一临界区内确定修订号与写盘顺序，彻底消除并发丢失更新。
/// - 支持 v1 -> v2 安全迁移（必须确认备份文件实际创建成功后再允许升级覆盖），遇到未知未来版本或损坏 JSON 时拒绝静默覆盖。
public final class LearningStore: @unchecked Sendable {
    private let fileURL: URL?
    private let stateLock = NSLock()
    private let ioQueue = DispatchQueue(label: "dev.zigu.learning-store", qos: .utility)
    private var cachedHistory: LearningHistory?
    private var persistenceBlocked = false
    private var revision: UInt64 = 0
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

    /// 从磁盘重新加载学习历史（用于初始化、迁移验证与测试），作废尚未执行的挂起写任务并同步更新内存缓存。
    public func load() -> LearningHistory {
        stateLock.lock()
        pendingSave?.cancel()
        pendingSave = nil
        revision &+= 1
        let loaded = readFromDiskLocked()
        cachedHistory = loaded
        stateLock.unlock()
        return loaded
    }

    /// 获取当前进程内最新的学习历史快照（首次访问时从磁盘惰性加载）。
    public func snapshot() -> LearningHistory {
        stateLock.lock()
        defer { stateLock.unlock() }
        return ensureLoadedLocked()
    }

    /// 进程内串行原子变更学习历史，在同一临界区内分配修订号并按序入队异步落盘，彻底消除并发丢失更新。
    @discardableResult
    public func mutate(
        persist: Bool = true,
        _ body: (inout LearningHistory) -> Void
    ) -> LearningHistory {
        stateLock.lock()
        var current = ensureLoadedLocked()
        body(&current)
        cachedHistory = current
        if persist && !persistenceBlocked {
            revision &+= 1
            enqueueSaveLocked(history: current, revision: revision)
        }
        stateLock.unlock()
        return current
    }

    /// 异步合并落盘（避免逐键同步 I/O 阻塞输入热路径；首次写入前先校验磁盘版本与保护状态）。
    public func scheduleSave(_ history: LearningHistory) {
        guard fileURL != nil else { return }
        stateLock.lock()
        _ = ensureLoadedLocked()
        guard !persistenceBlocked else {
            stateLock.unlock()
            return
        }
        cachedHistory = history
        revision &+= 1
        enqueueSaveLocked(history: history, revision: revision)
        stateLock.unlock()
    }

    /// 同步立即落盘当前最新快照（用于测试或进程退出前）。
    public func saveImmediately() {
        guard let fileURL else { return }
        stateLock.lock()
        let current = ensureLoadedLocked()
        let blocked = persistenceBlocked
        pendingSave?.cancel()
        pendingSave = nil
        stateLock.unlock()
        guard !blocked else { return }

        ioQueue.sync {
            stateLock.lock()
            guard !persistenceBlocked else {
                stateLock.unlock()
                return
            }
            let toWrite = cachedHistory ?? current
            stateLock.unlock()
            Self.writeAtomically(toWrite, to: fileURL)
        }
    }

    /// 同步立即落盘指定快照（首次写入前先校验磁盘版本与保护状态，只读保护态拒绝覆盖磁盘文件）。
    public func saveImmediately(_ history: LearningHistory) {
        guard let fileURL else { return }
        stateLock.lock()
        _ = ensureLoadedLocked()
        guard !persistenceBlocked else {
            stateLock.unlock()
            return
        }
        cachedHistory = history
        revision &+= 1
        let targetRevision = revision
        pendingSave?.cancel()
        pendingSave = nil
        stateLock.unlock()

        ioQueue.sync {
            stateLock.lock()
            let stillAllowed = !persistenceBlocked && revision == targetRevision
            stateLock.unlock()
            guard stillAllowed else { return }
            Self.writeAtomically(history, to: fileURL)
        }
    }

    public func clear() {
        stateLock.lock()
        pendingSave?.cancel()
        pendingSave = nil
        revision &+= 1
        cachedHistory = LearningHistory()
        persistenceBlocked = false
        stateLock.unlock()

        guard let fileURL else { return }
        ioQueue.sync {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    // MARK: - Internal helpers

    private func enqueueSaveLocked(history: LearningHistory, revision targetRevision: UInt64) {
        guard let fileURL else { return }
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            let shouldWrite = !self.persistenceBlocked && self.revision == targetRevision
            let latest = self.cachedHistory ?? history
            self.stateLock.unlock()
            guard shouldWrite else { return }
            Self.writeAtomically(latest, to: fileURL)
        }
        pendingSave = work
        ioQueue.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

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
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: backupURL.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    // 备份路径被目录占用，无法确认原文件已备份：禁止覆盖升级
                    persistenceBlocked = true
                    return history
                }
                guard let backupData = try? Data(contentsOf: backupURL),
                      !backupData.isEmpty,
                      (try? JSONDecoder().decode(LearningHistory.self, from: backupData)) != nil else {
                    // 已有备份文件为空或损坏，无法确认原文件已安全备份：禁止覆盖升级
                    persistenceBlocked = true
                    return history
                }
            } else {
                do {
                    try fm.copyItem(at: fileURL, to: backupURL)
                } catch {
                    // 备份失败：禁止覆盖原 v1 文件
                    persistenceBlocked = true
                    return history
                }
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
