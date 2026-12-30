import DualCore
import Foundation

extension DiagnosticLog {
    // Errors in the reporter must never turn success into failure or hide the original error.
    @discardableResult
    func record(_ event: DiagnosticEvent) -> Bool {
        do {
            try append(event)
            return true
        } catch {
            FileHandle.standardError.write(Data((L("errors.writeLog") + "\n").utf8))
            return false
        }
    }
}

extension Manager {
    func checkedStatus(_ channel: DiagnosticEvent.Channel, wake: Date? = nil) -> Snapshot {
        var failures: [(Int, Error)] = []
        let result = status { failures.append(($0, $1)) }
        for (id, error) in failures {
            DiagnosticLog.local.record(
                DiagnosticEvent(.scan, channel: channel, slot: id, error: error, state: result, wake: wake))
        }
        if let original = result.source, let copy = result.copy, original != copy {
            DiagnosticLog.local.record(
                DiagnosticEvent(.mismatch, channel: channel, slot: slot.id, state: result, wake: wake))
        }
        return result
    }
}
