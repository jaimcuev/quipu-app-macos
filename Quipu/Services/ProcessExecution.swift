import Foundation

enum ProcessTimeoutError: LocalizedError {
    case timedOut(TimeInterval)

    var errorDescription: String? {
        switch self {
        case .timedOut(let seconds):
            String(localized: "El proceso externo no respondió en \(Int(seconds))s y fue cancelado.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}

/// Bridges Swift's cooperative `Task` cancellation to a synchronous, process-shelling function
/// that runs off the structured-concurrency thread pool (see `runCancellable`). The function
/// hands over its `Process` via `register` once started; if the awaiting `Task` is cancelled in
/// the meantime, `cancel()` terminates it — otherwise a user hitting "Cancelar" would do nothing
/// until the CLI happened to finish or hit its timeout.
final class ProcessCancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var process: Process?

    func register(_ process: Process) {
        lock.lock()
        self.process = process
        let alreadyCancelled = cancelled
        lock.unlock()
        if alreadyCancelled { process.terminate() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let process = self.process
        lock.unlock()
        process?.terminate()
    }

    var wasCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

/// Runs `body` — a blocking function that shells out to a CLI and registers its `Process` with
/// the given token — on a background queue, terminating that process if the awaiting `Task` is
/// cancelled. Every CLI-backed service (whisper-cli, codex, claude, bob, pyannote) goes through
/// this instead of a bare `Task.detached`, since a detached task doesn't inherit its caller's
/// cancellation and would otherwise ignore the user cancelling from the UI.
func runCancellable<T: Sendable>(_ body: @Sendable @escaping (ProcessCancellationToken) throws -> T) async throws -> T {
    let token = ProcessCancellationToken()
    return try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try body(token))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    } onCancel: {
        token.cancel()
    }
}

extension Process {
    /// Blocks the calling thread until the process exits or `timeout` elapses, whichever comes
    /// first. Every CLI Quipu shells out to (whisper-cli, codex, claude, bob) previously used a
    /// bare `waitUntilExit()`, so a hung or misbehaving CLI (unexpected interactive auth prompt,
    /// network stall, zombie process) would freeze the whole processing pipeline forever with no
    /// way to recover short of force-quitting the app. Call sites already run on a background
    /// thread (`Task.detached`), so blocking here is safe.
    func waitUntilExit(timeout: TimeInterval) throws {
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async { [self] in
            waitUntilExit()
            semaphore.signal()
        }
        guard semaphore.wait(timeout: .now() + timeout) == .success else {
            terminate()
            throw ProcessTimeoutError.timedOut(timeout)
        }
    }
}
