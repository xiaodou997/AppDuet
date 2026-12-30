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
        do { try cli(Array(args.dropFirst())) } catch {
            FileHandle.standardError.write(Data(("失败 · " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }

    static func cli(_ args: [String]) throws {
        let manager = Manager()
        func output<T: Encodable>(_ result: T) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(result), as: UTF8.self))
        }
        switch args {
        case ["status"]: try output(manager.status())
        case ["verify"]:
            try manager.verify()
            print("签名与沙盒检查通过")
        case ["probe"]: try output(manager.prepare(.probe, icon: icon))
        case ["create"]: try output(manager.prepare(.create, icon: icon))
        case ["rebuild"]: try output(manager.prepare(.rebuild, icon: icon))
        case ["rollback"]: try manager.rollback()
        case ["original"]: try manager.launch(second: false)
        case ["open"], ["open", "--background"]:
            try manager.launch(second: true, background: args.count == 2)
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.25)) }
            let result = manager.status()
            try output(result)
            guard result.copyPID != nil else { throw DualError("启动 15 秒后未找到副本进程，暂不支持此组合。") }
        case ["stop"]: try manager.stopCopy()
        case ["trash"]: try manager.trash()
        case ["trash-backup"]: try manager.trash(backup: true)
        case ["help"], []:
            print(
                "DualMac --cli status | verify | probe | create | original | open [--background] | stop | rebuild | rollback | trash-backup | trash"
            )
        default: throw DualError("未知参数，请使用 --cli help。")
        }
    }

    static var icon: URL? { Bundle.main.url(forResource: "Second", withExtension: "icns") }
}
