import AppKit
import DualCore

@main
struct Entry {
    @MainActor static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.first == "--cli" else {
            NSApplication.shared.setActivationPolicy(.regular)
            DashboardApp.main()
            return
        }
        let arguments = Array(args.dropFirst())
        do { try cli(arguments) } catch {
            let targeted = arguments.first == "--slot"
            let slot =
                targeted ? arguments.dropFirst().first.flatMap(Int.init).flatMap(Slot.init) : Slot.second
            let op = arguments.dropFirst(targeted ? 2 : 0).first ?? ""
            let actions: [String: DiagnosticAction] = [
                "create": .create, "rebuild": .rebuild, "rollback": .rollback, "original": .launch,
                "open": .launch,
                "verify": .verify, "probe": .probe, "stop": .stop, "trash": .remove, "trash-backup": .discard,
                "list": .scan,
            ]
            if op != "logs" && op != "manager-icon" {
                let action = actions[op] ?? .command
                let id = (action == .command || action == .scan) ? nil : (op == "original" ? 1 : slot?.id)
                let state = id == nil ? nil : Manager(slot: slot ?? .second).status()
                DiagnosticLog.local.record(
                    DiagnosticEvent(action, channel: .cli, slot: id, error: error, state: state))
            }
            FileHandle.standardError.write(Data((L("errors.prefix", error.localizedDescription) + "\n").utf8))
            exit(1)
        }
    }

    static func cli(_ arguments: [String]) throws {
        var args = arguments
        var slot = Slot.second
        if args.first == "--slot" {
            guard args.count >= 3, let n = Int(args[1]), let selected = Slot(n), String(n) == args[1] else {
                throw DualError(L("errors.invalidSlot"), .arguments)
            }
            slot = selected
            args.removeFirst(2)
        }
        let manager = Manager(slot: slot)
        func output<T: Encodable>(_ result: T) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(result), as: UTF8.self))
        }
        if args.count == 2, args.first == "inspect" {
            let assessment = try Assessment.inspect(URL(fileURLWithPath: args[1]))
            struct Result: Encodable {
                let route: AppRoute
                let advice: String
                let capabilities: [Capability]
            }
            try output(
                Result(
                    route: assessment.route, advice: L(assessment.reasonKey),
                    capabilities: assessment.capabilities))
            return
        }
        switch args {
        case ["adapters"]: try output(AppAdapter.catalog)
        case ["manager-icon"]:
            let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                ".build/icons")
            _ = try Badge.make(in: url)
        case ["logs"]:
            let events = try DiagnosticLog.local.read()
            if events.isEmpty { print(L("log.empty")) }
            for event in events.prefix(20) { print(event.summary) }
        case ["list"]:
            try output(try Slot.available().map { Manager(slot: $0).checkedStatus(.cli) })
        case ["status"]: try output(manager.checkedStatus(.cli))
        case ["verify"]:
            try manager.verify()
            print(L("status.verified"))
        case ["probe"]: try output(manager.prepare(.probe))
        case ["create"]: try output(manager.prepare(.create))
        case ["rebuild"]: try output(manager.prepare(.rebuild))
        case ["rollback"]: try manager.rollback()
        case ["original"]: try manager.launch(second: false)
        case ["open"], ["open", "--background"]:
            let checking = manager.processes().1 == nil
            try manager.launch(second: true, background: args.count == 2)
            if !checking {
                try output(manager.checkedStatus(.cli))
                break
            }
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.25)) }
            let result = manager.checkedStatus(.cli)
            try output(result)
            guard result.copyPID != nil else { throw DualError(L("errors.after15"), .earlyExit) }
        case ["stop"]: try manager.stopCopy()
        case ["trash"]: try manager.trash()
        case ["trash-backup"]: try manager.trash(backup: true)
        case ["help"], []:
            print(
                "DualMac --cli [--slot N] list | status | logs | adapters | inspect APP | verify | probe | create | original | open [--background] | stop | rebuild | rollback | trash-backup | trash"
            )
        default: throw DualError(L("errors.invalidArgument"), .arguments)
        }
    }
}
