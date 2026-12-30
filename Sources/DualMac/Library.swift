import AppKit
import Combine
import DualCore
import ServiceManagement

struct Profile: Identifiable {
    let slot: Slot
    let state: Snapshot
    var alias: String
    var tint: Tint
    var id: Int { slot.id }
    var name: String { alias.isEmpty ? slot.name : slot.name + " · " + alias }
    init(_ slot: Slot, _ state: Snapshot) {
        self.slot = slot
        self.state = state
        let prefs = UserDefaults.standard
        self.alias = prefs.string(forKey: "alias.\(slot.id)") ?? ""
        self.tint =
            (prefs.string(forKey: "tint.\(slot.id)") ?? state.iconTint).flatMap(Tint.init(rawValue:))
            ?? slot.defaultTint
    }
    static func save(_ slot: Slot, alias: String, tint: Tint) {
        let clean = alias.components(separatedBy: .controlCharacters).joined().trimmingCharacters(
            in: .whitespacesAndNewlines)
        UserDefaults.standard.set(String(clean.prefix(24)), forKey: "alias.\(slot.id)")
        UserDefaults.standard.set(tint.rawValue, forKey: "tint.\(slot.id)")
    }
}

@MainActor
final class Library: ObservableObject {
    @Published private(set) var profiles: [Profile] = []
    @Published var source = Manager().status()
    @Published private(set) var live = Set<Int>()
    @Published private(set) var busy = false
    @Published var message = ""
    @Published var failed = false
    @Published private(set) var hiddenSlots: [Slot] = []
    @Published private(set) var next: Slot?
    @Published private(set) var login = SMAppService.mainApp.status
    private var observation: AnyCancellable?
    private var activation: AnyCancellable?
    private var watchers: [Int: Task<Void, Never>] = [:]

    init() {
        reload()
        observation = NSWorkspace.shared.notificationCenter.publisher(
            for: NSWorkspace.didLaunchApplicationNotification
        )
        .merge(
            with: NSWorkspace.shared.notificationCenter.publisher(
                for: NSWorkspace.didTerminateApplicationNotification)
        )
        .receive(on: RunLoop.main).sink { [weak self] _ in self?.refresh() }
        activation = NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in if let self, !self.busy { self.reload() } }
    }

    func refresh() {
        var running = Set<Int>()
        if Manager().processes().0 != nil { running.insert(1) }
        for item in profiles where Manager(slot: item.slot).processes().1 != nil { running.insert(item.id) }
        if running != live { live = running }
    }

    func reload() {
        login = SMAppService.mainApp.status
        do {
            let slots = try Slot.available()
            source = Manager().status()
            profiles = slots.map { Profile($0, $0 == .second ? source : Manager(slot: $0).status()) }
            Slot.remember(
                Set(profiles.filter { $0.state.copy != nil || $0.state.previous != nil }.map(\.slot)))
            let known = Slot.remembered.union(slots)
            hiddenSlots = known.subtracting(slots).sorted()
            next = try Slot.next(after: known)
        } catch {
            next = nil
            failed = true
            message = error.localizedDescription
        }
        refresh()
    }

    func run(_ title: String, work: @escaping () throws -> String) {
        guard !busy else { return }
        busy = true
        message = title
        failed = false
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try work() } }.value
            switch result {
            case .success(let text): message = text
            case .failure(let error):
                message = error.localizedDescription
                failed = true
            }
            busy = false
            reload()
        }
    }

    func launch(_ slot: Slot? = nil) {
        guard !busy else { return }
        let manager = Manager(slot: slot ?? .second)
        let watch = slot.map { !live.contains($0.id) } ?? false
        run("正在打开…") {
            try manager.launch(second: slot != nil)
            return ""
        }
        // Watch startup independently so opening one client never locks the other buttons for 15s.
        if let slot, watch {
            watchers[slot.id]?.cancel()
            watchers[slot.id] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.watchers[slot.id] = nil
                self.refresh()
                if !self.live.contains(slot.id), !self.failed && !self.busy {
                    self.failed = true
                    self.message = "\(slot.name) 在启动后 15 秒内退出，请检查版本兼容性。"
                }
            }
        }
    }

    func stop(_ slot: Slot) {
        watchers.removeValue(forKey: slot.id)?.cancel()
        run("正在退出…") {
            try Manager(slot: slot).stopCopy()
            return "已请求\(slot.name)正常退出。"
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            failed = false
            message = ""
        } catch {
            failed = true
            message = error.localizedDescription
        }
        login = SMAppService.mainApp.status
        if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
