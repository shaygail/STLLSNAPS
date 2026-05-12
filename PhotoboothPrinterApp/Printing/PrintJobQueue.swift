import Foundation

actor PrintJobQueue {
    private var isRunning = false
    private var queue: [() async throws -> Void] = []

    func enqueue(_ job: @escaping () async throws -> Void) async throws {
        queue.append(job)
        try await runNextIfNeeded()
    }

    private func runNextIfNeeded() async throws {
        guard !isRunning, !queue.isEmpty else { return }
        isRunning = true
        defer { isRunning = false }

        while !queue.isEmpty {
            let job = queue.removeFirst()
            try await job()
        }
    }
}
