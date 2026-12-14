import Foundation

/// 本地学习历史持久化存储：按宿主（沙盒 / IME）隔离，异步串行合并落盘，失败自动退回内存态。
public final class LearningStore: @unchecked Sendable {
    private let fileURL: URL?
    private let queue = DispatchQueue(label: "dev.zigu.learning-store", qos: .utility)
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

    public func load() -> LearningHistory {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let history = try? JSONDecoder().decode(LearningHistory.self, from: data) else {
            return LearningHistory()
        }
        return history
    }

    /// 异步合并落盘（避免逐键同步 I/O 阻塞输入热路径）。
    public func scheduleSave(_ history: LearningHistory) {
        guard let fileURL else { return }
        queue.async { [weak self] in
            guard let self else { return }
            self.pendingSave?.cancel()
            let work = DispatchWorkItem {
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
            self.pendingSave = work
            self.queue.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    /// 同步立即落盘（用于测试或进程退出前）。
    public func saveImmediately(_ history: LearningHistory) {
        guard let fileURL else { return }
        queue.sync {
            pendingSave?.cancel()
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
                // 静默忽略
            }
        }
    }

    public func clear() {
        guard let fileURL else { return }
        queue.sync {
            pendingSave?.cancel()
            try? FileManager.default.removeItem(at: fileURL)
        }
    }
}
