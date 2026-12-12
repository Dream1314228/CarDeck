import Foundation

enum CarDeckCommandRunner {
    /// 叫醒车机：pre-wakeup + 轮询在线，最多 9 秒。
    static func wakeUp() async -> Bool {
        await withCheckedContinuation { c in
            CCControl.wakeUp { online in c.resume(returning: online) }
        }
    }

    static func run(_ command: String, air: [String: Any]? = nil) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            CCControl.run(command, type: command, air: air) { message, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: message?.isEmpty == false ? message! : "已下发")
                }
            }
        }
    }
}
