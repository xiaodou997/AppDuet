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
    @Published var language = Language.preference {
        didSet {
            guard oldValue != language else { return }
            Language.preference = language
            message = ""
            failed = false
            reload()
        }
    }
    @Published private(set) var browsers: [BrowserProfile] = []
    private let browserLauncher = BrowserLauncher()
    @Published private(set) var profiles: [Profile] = []
    @Published var source = Manager().status()
    @Published private(set) var live = Set<Int>()
    @Published private(set) var busy = false
    @Published var message = ""
    @Published var failed = false
    @Published private(set) var hiddenSlots: [Slot] = []
    @Published private(set) var next: Slot?
    @Published private(set) var login = SMAppService.mainApp.status
    private var lastWake: Date?
    private var wakeObserver: AnyCancellable?
    private var exitObserver: AnyCancellable?
    private var observation: AnyCancellable?
    private var activation: AnyCancellable?
    private var watchers: [Int: Task<Void, Never>] = [:]

    init() {
        // Trim expired entries at startup without recording a launch history.
        _ = try? DiagnosticLog.local.read()
        reload()
        let notifications = NSWorkspace.shared.notificationCenter
        wakeObserver = notifications.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main).sink { [weak self] _ in
                self?.lastWake = Date()
                self?.refresh()
            }
        exitObserver = notifications.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            .receive(on: RunLoop.main).sink { [weak self] note in
                guard let self,
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                    let path = app.bundleURL?.standardizedFileURL.path,
                    let profile = self.profiles.first(where: { $0.state.copy != nil && $0.state.path == path }
                    )
                else { return }
                let slot = profile.slot
                // NSWorkspace doesn't identify a crash. A normal quit can also trigger this.
                DiagnosticLog.local.record(
                    DiagnosticEvent(
                        .observe, slot: slot.id, state: Manager(slot: slot).status(), wake: self.lastWake,
                        launch: app.launchDate))
            }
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
        do { browsers = try BrowserProfiles().list() } catch {
            browsers = []
            message = L("browser.index")
            failed = true
            recordFailure(.profile, error: error)
        }
        do {
            let slots = try Slot.available()
            source = Manager().checkedStatus(.app, wake: lastWake)
            profiles = slots.map {
                Profile($0, $0 == .second ? source : Manager(slot: $0).checkedStatus(.app, wake: lastWake))
            }
            Slot.remember(
                Set(profiles.filter { $0.state.copy != nil || $0.state.previous != nil }.map(\.slot)))
            let known = Slot.remembered.union(slots)
            hiddenSlots = known.subtracting(slots).sorted()
            next = try Slot.next(after: known)
        } catch {
            recordFailure(.scan, error: error)
            next = nil
            failed = true
            message = error.localizedDescription
        }
        refresh()
    }

    func mark() throws {
        let slots = try Slot.available()
        let now = Date()
        let original = Manager().status()
        func sample(_ id: Int, _ snapshot: Snapshot, _ pid: Int32?) throws {
            let launch = pid.flatMap { NSRunningApplication(processIdentifier: $0)?.launchDate }
            try DiagnosticLog.local.append(
                DiagnosticEvent(.mark, slot: id, state: snapshot, wake: lastWake, launch: launch, now: now))
        }
        try sample(1, original, original.sourcePID)
        for item in slots {
            let state = item == .second ? original : Manager(slot: item).status()
            try sample(item.id, state, state.copyPID)
        }
    }

    private func recordFailure(_ action: DiagnosticAction, slot: Slot? = nil, error: Error) {
        let state = action == .profile ? nil : Manager(slot: slot ?? .second).status()
        let id = slot?.id ?? (action == .launch ? 1 : nil)
        DiagnosticLog.local.record(
            DiagnosticEvent(action, slot: id, error: error, state: state, wake: lastWake))
    }

    func run(_ title: String, action: DiagnosticAction, slot: Slot?, work: @escaping () throws -> String) {
        guard !busy else { return }
        busy = true
        message = title
        failed = false
        Task {
            let result = await Task.detached(priority: .userInitiated) { Result { try work() } }.value
            switch result {
            case .success(let text): message = text
            case .failure(let error):
                if action == .launch, let slot { watchers.removeValue(forKey: slot.id)?.cancel() }
                recordFailure(action, slot: slot, error: error)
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
        run(L("status.launch"), action: .launch, slot: slot) {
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
                if !self.live.contains(slot.id) {
                    self.recordFailure(
                        .launch, slot: slot, error: DualError(L("errors.earlyExit"), .earlyExit))
                    guard !self.failed && !self.busy else { return }
                    self.failed = true
                    self.message = L("errors.lost", slot.name)
                }
            }
        }
    }

    func stop(_ slot: Slot) {
        watchers.removeValue(forKey: slot.id)?.cancel()
        run(L("status.quit"), action: .stop, slot: slot) {
            try Manager(slot: slot).stopCopy()
            return L("status.quitSent", slot.name)
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            failed = false
            message = ""
        } catch {
            recordFailure(.loginItem, error: error)
            failed = true
            message = error.localizedDescription
        }
        login = SMAppService.mainApp.status
        if login == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

extension Library {
    func saveBrowser(_ item: BrowserProfile?, _ label: String) {
        run(L("browser.saving"), action: .profile, slot: nil) {
            let store = BrowserProfiles()
            if let item {
                try store.update(item.id, label: label)
                return L("browser.saved")
            }
            _ = try store.create(label: label)
            return L("browser.created")
        }
    }

    func archive(_ item: BrowserProfile, _ value: Bool) {
        run(L("browser.saving"), action: .profile, slot: nil) {
            try BrowserProfiles().update(item.id, archived: value)
            return L(value ? "browser.didArchive" : "browser.didRestore")
        }
    }

    func reveal(_ item: BrowserProfile) {
        do {
            let url = try BrowserProfiles().dataDirectory(item.id)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            failed = true
            message = error.localizedDescription
            recordFailure(.profile, error: error)
        }
    }

    func openBrowser(_ item: BrowserProfile) {
        guard !busy else { return }
        failed = false
        message = L("status.launch")
        busy = true
        Task {
            defer { busy = false }
            do {
                try await browserLauncher.open(item.id)
                message = ""
            } catch {
                failed = true
                message = error.localizedDescription
                recordFailure(.profile, error: error)
            }
        }
    }
}
