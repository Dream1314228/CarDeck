import Foundation

/// 一次控车的结构化结果。对话框看 message，自动化看 json。
@available(iOS 17.0, *)
struct CarDeckOutcome {
    var ok: Bool
    /// "" | offline | state | pin | auth | timeout | server
    var reason: String
    var cmd: String
    var title: String
    var status: String
    var code: String
    var seconds: Double
    var woke: Bool
    var message: String

    var json: String {
        let d: [String: Any] = [
            "ok": ok,
            "cmd": cmd,
            "status": status,
            "code": code,
            "seconds": (seconds * 10).rounded() / 10,
            "woke": woke,
            "reason": reason,
            "note": message
        ]
        guard let j = try? JSONSerialization.data(withJSONObject: d, options: [.sortedKeys]),
              let s = String(data: j, encoding: .utf8) else {
            return ok ? #"{"ok":true}"# : #"{"ok":false}"#
        }
        return s
    }
}

/// 唯一执行管线：叫醒 → （开关类）读实时车况定方向 → 下发 → 读回执 → 结构化结果。
@available(iOS 17.0, *)
enum CarDeckExec {

    static func perform(_ action: CarDeckAction, air: [String: Any]? = nil) async -> CarDeckOutcome {
        let t0 = Date()
        var target = action

        // ① 开关类：先叫醒车机，再拉一次实时车况定方向。绝不吃旧快照。
        if action.isToggle {
            _ = await CarDeckCommandRunner.wakeUp()
            guard let f = await CarDeckDataRefresh.fetch() else {
                return failure(action, cmd: action.code, reason: "state",
                               message: "读不到实时车况，没敢猜方向。请用「锁车」「解锁」这类明确动作")
            }
            guard f.snap.online else {
                return failure(action, cmd: action.code, reason: "offline",
                               message: "车机离线，读到的状态可能是旧的，这条没发")
            }
            target = action.resolved(locked: f.snap.locked,
                                     trunkOpen: f.snap.trunkOpen,
                                     acOn: f.snap.acOn,
                                     sunroofOpen: f.snap.sunroofOpen)
        }

        // ③ 下发并等回执（CCControl 内部含叫醒、加密、轮询）
        var runError: Error?
        var text = ""
        do {
            text = try await CarDeckCommandRunner.run(target.code, air: air ?? target.defaultAir)
        } catch let e {
            runError = e
            text = (e as? LocalizedError)?.errorDescription ?? e.localizedDescription
        }

        // ④ 回执原文（CCControl 写进 App Group）
        let receipt = CarDeckWidgetStore.lastReceipt()
        let status = receipt?["handleStatus"].map { "\($0)" } ?? ""
        let code = receipt?["handleCode"].map { "\($0)" } ?? ""
        let woke = (receipt?["woke"] as? Bool) ?? true

        let ok = runError == nil
            && (code.isEmpty || code == "0")
            && (status.isEmpty || status == "Completed" || status.hasPrefix("Run"))
        let reason = ok ? "" : classify(text)
        let seconds = Date().timeIntervalSince(t0)

        CarDeckWidgetStore.saveControlNote(
            "\(target.code) · \(ok ? "成功" : "失败")\(reason.isEmpty ? "" : "（\(reason)）") · \(String(format: "%.1fs", seconds)) · \(text)"
        )

        return CarDeckOutcome(ok: ok,
                              reason: reason,
                              cmd: target.code,
                              title: target.title,
                              status: status,
                              code: code,
                              seconds: seconds,
                              woke: woke,
                              message: text)
    }

    /// 对话框统一一句：做了什么、下发的是哪条、回执怎么说的。
    static func dialog(_ o: CarDeckOutcome) -> String {
        if o.ok {
            return "\(o.title)（\(o.cmd)）· \(o.message)"
        }
        return "\(o.title)（\(o.cmd)）失败：\(o.message)"
    }

    static func failure(_ action: CarDeckAction, cmd: String, reason: String, message: String) -> CarDeckOutcome {
        CarDeckWidgetStore.saveControlNote("\(cmd) · 失败（\(reason)）· \(message)")
        return CarDeckOutcome(ok: false, reason: reason, cmd: cmd, title: action.title,
                              status: "", code: "", seconds: 0, woke: false, message: message)
    }

    static func classify(_ text: String) -> String {
        if text.contains("离线") || text.contains("叫不醒") { return "offline" }
        if text.contains("控车码") { return "pin" }
        if text.contains("token") || text.contains("登录") { return "auth" }
        if text.contains("超时") { return "timeout" }
        return "server"
    }
}
