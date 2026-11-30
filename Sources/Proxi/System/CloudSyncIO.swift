import Foundation

final class CloudSyncSession: @unchecked Sendable {
    private let lock = NSLock()
    private var active = true

    func invalidate() {
        lock.lock()
        active = false
        lock.unlock()
    }

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if !active { throw CancellationError() }
    }
}

/// 文件操作只在同一串行队列执行，已开始的旧写入先于新会话完成；调用方的任务取消后，还没开始的操作不再执行。
final class CloudSyncIO: @unchecked Sendable {
    struct Snapshot: @unchecked Sendable {
        let synced: SyncedConfig?
        let stamp: String?
    }

    private let queue = DispatchQueue(label: "com.whrss9527.proxi.cloud-sync", qos: .utility)
    private let readFile: (URL) throws -> SyncedConfig?
    private let writeFile: (SyncedConfig, URL) throws -> Void
    private let migrateFolder: () -> Bool

    init(
        read: @escaping (URL) throws -> SyncedConfig? = {
            try CloudFile.resolveConflicts(at: $0) ?? CloudFile.read(at: $0)
        },
        write: @escaping (SyncedConfig, URL) throws -> Void = CloudFile.write,
        migrate: @escaping () -> Bool = { CloudFile.migrateLegacyFolder() }
    ) {
        readFile = read
        writeFile = write
        migrateFolder = migrate
    }

    func read(at url: URL, session: CloudSyncSession) async throws -> Snapshot {
        try await perform(session: session) {
            let synced = try self.readFile(url)
            return Snapshot(synced: synced, stamp: CloudFile.stamp(of: url))
        }
    }

    func write(_ synced: SyncedConfig, to url: URL, session: CloudSyncSession) async throws -> String? {
        try await perform(session: session) {
            try self.writeFile(synced, url)
            return CloudFile.stamp(of: url)
        }
    }

    func migrate(session: CloudSyncSession) async throws -> Bool {
        try await perform(session: session) { self.migrateFolder() }
    }

    private func perform<Value: Sendable>(
        session: CloudSyncSession,
        operation: @escaping () throws -> Value
    ) async throws -> Value {
        let pending = Pending(operation: operation)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard pending.attach(continuation) else { return }
                queue.async {
                    guard let (continuation, operation) = pending.start() else { return }
                    continuation.resume(with: Result {
                        try session.check()
                        // 已进入文件协调的操作可能完成，失效只阻止排队操作和结果提交。
                        return try operation()
                    })
                }
            }
        } onCancel: {
            pending.cancel()
        }
    }

    /// 一个排队中的文件操作。取消、开始执行谁先到算谁：还没开始就取消时立即结束等待者并释放操作捕获的配置，
    /// 已经开始的照常做完。continuation 只会被取走一次。
    private final class Pending<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var operation: (() throws -> Value)?
        private var continuation: CheckedContinuation<Value, Error>?
        private var cancelled = false

        init(operation: @escaping () throws -> Value) {
            self.operation = operation
        }

        /// 返回 false 表示已经取消，continuation 已经结束，不必再排队。
        func attach(_ continuation: CheckedContinuation<Value, Error>) -> Bool {
            lock.lock()
            guard !cancelled else {
                lock.unlock()
                continuation.resume(throwing: CancellationError())
                return false
            }
            self.continuation = continuation
            lock.unlock()
            return true
        }

        func start() -> (CheckedContinuation<Value, Error>, () throws -> Value)? {
            lock.lock()
            defer { lock.unlock() }
            guard let continuation, let operation else { return nil }
            self.continuation = nil
            self.operation = nil
            return (continuation, operation)
        }

        func cancel() {
            lock.lock()
            cancelled = true
            let waiting = operation == nil ? nil : continuation
            if waiting != nil {
                continuation = nil
            }
            operation = nil
            lock.unlock()
            waiting?.resume(throwing: CancellationError())
        }
    }
}
