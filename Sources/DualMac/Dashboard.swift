import AppKit
import Combine
import DualCore
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

extension Color {
    static let duet = Color(red: 0.02, green: 0.47, blue: 0.47)
}

struct DashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var library = Library()
    var body: some Scene {
        Window("AppDuet", id: "dual") {
            Dashboard(library: library).id(library.language).environment(
                \.locale, Locale(identifier: library.language.resolve().rawValue)
            ).onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
        MenuBarExtra("AppDuet", systemImage: "square.on.square") {
            QuickAccess(library: library).id(library.language)
        }
    }
}

private struct QuickAccess: View {
    @ObservedObject var library: Library
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button {
            library.launch()
        } label: {
            Label(L("menu.original"), systemImage: library.live.contains(1) ? "circle.fill" : "circle")
        }.disabled(library.source.source == nil || library.busy)
        ForEach(library.profiles) { item in
            Button {
                library.launch(item.slot)
            } label: {
                Label(item.name, systemImage: library.live.contains(item.id) ? "circle.fill" : "circle")
            }.disabled(item.state.copy == nil || library.busy)
        }
        let browsers = library.browsers.filter { !$0.archived }
        if !browsers.isEmpty {
            Divider()
            ForEach(browsers) { item in
                Button {
                    library.openBrowser(item)
                } label: {
                    Label("Chrome · " + item.label, systemImage: "globe")
                }
                .disabled(library.busy)
            }
        }
        Divider()
        if !library.message.isEmpty && (library.busy || library.failed) {
            Text(String(library.message.prefix(42)))
        }
        Button(L("menu.manage")) {
            library.reload()
            openWindow(id: "dual")
            NSApp.activate(ignoringOtherApps: true)
        }.keyboardShortcut(",", modifiers: .command)
        Button(L("settings.quit")) { NSApp.terminate(nil) }.keyboardShortcut("q").disabled(library.busy)
    }
}

private enum Operation: String {
    case stop
    case rebuild
    case rollback
    case remove
    case discard
    var label: String { L("op." + rawValue) }
    var diagnosticAction: DiagnosticAction {
        switch self {
        case .stop: return .stop
        case .rebuild: return .rebuild
        case .rollback: return .rollback
        case .remove: return .remove
        case .discard: return .discard
        }
    }
    var destructive: Bool { self == .remove || self == .discard }
    var note: String {
        switch self {
        case .stop: return L("note.stop")
        case .rebuild: return L("note.rebuild")
        case .rollback: return L("note.rollback")
        case .remove, .discard: return L("note.remove")
        }
    }
}

private struct Change: Identifiable {
    let item: Profile
    let op: Operation
    var id: String { "\(item.id)-\(op.rawValue)" }
}

private enum Sheet: Identifiable {
    case add(Slot)
    case edit(Profile)
    case verify(Profile)
    case diagnostics
    case newBrowser
    var id: Int {
        switch self {
        case .newBrowser: return -2
        case .diagnostics: return -1
        case .add(let s): return s.id
        case .edit(let p), .verify(let p): return p.id
        }
    }
}

private struct Dashboard: View {
    @ObservedObject var library: Library
    private enum Page: String { case copies, browser, guide }
    @State private var page: Page = .copies
    private var currentHint: String {
        switch page {
        case .copies: return "home.tip"
        case .guide: return "inspect.privacy"
        case .browser: return "browser.tip"
        }
    }
    @State private var filter = ""
    @State private var sheet: Sheet?
    @State private var change: Change?

    private func perform(_ action: Change) {
        let item = action.item
        let manager = Manager(slot: item.slot)
        if action.op == .stop {
            library.stop(item.slot)
            return
        }
        library.run(
            L("op.working", action.op.label, item.slot.name), action: action.op.diagnosticAction,
            slot: item.slot
        ) {
            switch action.op {
            case .rebuild:
                _ = try manager.prepare(.rebuild, tint: item.tint)
                return L("status.rebuilt", item.slot.name)
            case .rollback:
                try manager.rollback()
                return L("status.restored", item.slot.name)
            case .discard, .remove:
                try manager.trash(backup: action.op == .discard)
                return L("status.removed")
            case .stop: return ""
            }
        }
    }

    private func actions(_ item: Profile) -> some View {
        let manager = Manager(slot: item.slot)
        let isRunning = library.live.contains(item.id)
        let hasBackup = item.state.previous != nil
        let valid = item.state.copy != nil
        return Menu {
            Button(L("menu.edit")) { sheet = .edit(item) }.disabled(!valid)
            Button(L("menu.check")) { sheet = .verify(item) }.disabled(!valid)
            Button(L("home.finder")) { NSWorkspace.shared.activateFileViewerSelecting([manager.copy]) }
                .disabled(
                    !valid)
            Button(L("menu.verify")) {
                library.run(L("status.checking"), action: .verify, slot: item.slot) {
                    try manager.verify()
                    return L("status.both", item.slot.name)
                }
            }.disabled(!valid)
            Divider()
            Button(L("menu.quit", item.slot.name)) { change = Change(item: item, op: .stop) }.disabled(
                !isRunning || !valid)
            Button(L("menu.rebuild")) { change = Change(item: item, op: .rebuild) }.disabled(
                !valid || isRunning || hasBackup)
            if hasBackup {
                Button(L("menu.rollback")) { change = Change(item: item, op: .rollback) }.disabled(
                    isRunning || !valid)
                Button(L("menu.discard"), role: .destructive) { change = Change(item: item, op: .discard) }
                    .disabled(
                        isRunning)
            }
            Divider()
            Button(L("menu.remove"), role: .destructive) { change = Change(item: item, op: .remove) }
                .disabled(
                    !valid || isRunning || hasBackup)
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel(L("menu.manageSlot", item.slot.name))
    }

    private var visible: [Profile] {
        let term = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return library.profiles }
        return library.profiles.filter {
            $0.name.localizedCaseInsensitiveContains(term)
                || $0.tint.label.localizedCaseInsensitiveContains(term)
        }
    }

    private func row(_ item: Profile?) -> some View {
        let running = library.live.contains(item?.id ?? 1)
        let build = item == nil ? library.source.source : item?.state.copy
        let label = item.map { $0.alias.isEmpty ? $0.slot.name : $0.alias } ?? L("app.wechat")
        let issue =
            item == nil
            ? library.source.issues.first(where: { library.source.source == nil && !$0.isEmpty })
            : item?.state.issues.first
        return HStack(spacing: 14) {
            if let item {
                BadgeView(slot: item.slot, tint: item.tint, side: 42).frame(width: 50, height: 50)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Manager().source.path)).resizable().frame(
                    width: 50, height: 50)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(label).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(
                        .middle
                    ).help(label)
                    if item == nil {
                        Text(L("common.original")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(
                                .quaternary, in: RoundedRectangle(cornerRadius: 5)
                            ).fixedSize()
                    }
                }
                Group {
                    if let issue {
                        Text(issue).foregroundStyle(.red).lineLimit(1).help(issue)
                    } else if let build, let item {
                        if build != library.source.source {
                            Label(L("home.mismatch"), systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        } else {
                            let ident = item.alias.isEmpty ? build.version : item.slot.name
                            Text(ident + " · " + L("home.disk", Usage.format(item.state.usage?.exclusive)))
                        }
                    } else {
                        Text(build?.label ?? L("home.missing"))
                    }
                }.font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 2)
            HStack(spacing: 6) {
                Circle().fill(running ? Color.green : Color.secondary.opacity(0.5)).frame(width: 7, height: 7)
                Text(L(running ? "home.running" : "home.idle")).font(.callout).foregroundStyle(.secondary)
            }.fixedSize().help(L("home.tip"))
            Button {
                library.launch(item?.slot)
            } label: {
                Text(L(running ? "home.show" : "home.launch")).frame(minWidth: 45)
            }.controlSize(.large).disabled(build == nil)
                .accessibilityLabel(L(running ? "home.showName" : "home.launchName", label))
            if let item {
                actions(item).frame(width: 22)
            } else {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([Manager().source])
                } label: {
                    Image(systemName: "folder").foregroundStyle(.secondary).frame(width: 22, height: 24)
                }.buttonStyle(.plain).help(L("home.finder")).accessibilityLabel(L("home.finder")).disabled(
                    build == nil)
            }
        }.padding(.horizontal, 18).frame(height: 80)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            row(nil)
            ForEach(visible) { profile in
                Divider().padding(.leading, 82)
                row(profile)
            }
            if visible.isEmpty && (!filter.isEmpty || library.profiles.isEmpty) {
                Divider()
                Text(
                    L(
                        !filter.isEmpty
                            ? "home.noMatches"
                            : (library.source.source == nil ? "home.install" : "home.first"))
                )
                .font(.callout).foregroundStyle(.secondary).padding(18).frame(maxWidth: .infinity)
            }
        }
    }

    private var copies: some View {
        VStack(spacing: 12) {
            if library.profiles.count > 3 {
                TextField(L("home.search"), text: $filter).textFieldStyle(.roundedBorder)
            }
            VStack(spacing: 0) {
                if visible.count > 4 { ScrollView { rows }.frame(height: 405) } else { rows }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.09)))
        }.onChange(of: library.profiles.count) { if $0 <= 3 { filter = "" } }
    }

    private var settings: some View {
        Menu {
            Button(L("log.title")) { sheet = .diagnostics }
            Button(L("settings.refresh")) { library.reload() }
            Toggle(
                L("settings.login"),
                isOn: Binding(
                    get: { library.login == .enabled || library.login == .requiresApproval },
                    set: library.setLogin))
            if library.login == .requiresApproval {
                Button(L("settings.approve")) { SMAppService.openSystemSettingsLoginItems() }
            }
            if !library.hiddenSlots.isEmpty {
                Menu(L("settings.reuse")) {
                    ForEach(library.hiddenSlots) { slot in Button(slot.name) { sheet = .add(slot) } }
                }
            }
            Divider()
            Button(L("settings.quit")) { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape").font(.title3).frame(width: 24, height: 24)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help(L("settings.title")).accessibilityLabel(L("settings.title"))
    }

    private var languageMenu: some View {
        Menu {
            Picker(L("lang.title"), selection: $library.language) {
                ForEach(Language.allCases, id: \.self) { lang in Text(lang.label).tag(lang) }
            }.pickerStyle(.inline)
        } label: {
            Image(systemName: "globe").font(.title3).frame(width: 24, height: 24)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help(L("lang.title")).accessibilityLabel(L("lang.title"))
    }

    private func tab(_ destination: Page) -> some View {
        let selected = destination == page
        return Button {
            page = destination
        } label: {
            VStack(spacing: 9) {
                Text(L("home." + destination.rawValue))
                    .font(.system(size: 14, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .overlay(alignment: .bottom) {
                        Capsule().fill(selected ? Color.duet : Color.clear)
                            .frame(height: 2.5).offset(y: 10)
                    }
            }.padding(.bottom, 10).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                Text("AppDuet").font(.system(size: 24, weight: .bold, design: .rounded)).padding(.leading, -6)
                Spacer()
                if page == .copies {
                    Button {
                        if let slot = library.next { sheet = .add(slot) }
                    } label: {
                        Label(L("home.add"), systemImage: "plus")
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(library.next == nil || library.source.source == nil)
                        .keyboardShortcut("n", modifiers: .command)
                    Divider().frame(height: 20)
                } else if page == .browser {
                    Button {
                        sheet = .newBrowser
                    } label: {
                        Label(L("browser.new"), systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(
                        "n", modifiers: .command)
                    Divider().frame(height: 20)
                }
                languageMenu
                settings
            }
            HStack(spacing: 22) {
                tab(.copies)
                tab(.browser)
                tab(.guide)
                Spacer()
                if page == .copies {
                    Text(
                        L(
                            "home.count", library.live.count,
                            library.profiles.count + (library.source.source == nil ? 0 : 1))
                    )
                    .foregroundStyle(.secondary).font(.callout.monospacedDigit()).padding(.bottom, 10)
                }
            }.overlay(alignment: .bottom) { Divider() }
            switch page {
            case .copies: copies
            case .browser: BrowserView(library: library)
            case .guide: CompatibilityView { route in page = route == .profile ? .browser : .copies }
            }
            HStack(spacing: 8) {
                if library.busy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: library.failed ? "exclamationmark.triangle" : "info.circle")
                }
                Text(
                    library.message.isEmpty
                        ? L(currentHint) : library.message
                )
                .font(.callout).lineLimit(3).fixedSize(horizontal: false, vertical: true).textSelection(
                    .enabled
                ).help(library.message)
                Spacer(minLength: 6)
                Button {
                    sheet = .diagnostics
                } label: {
                    Label(L("log.title"), systemImage: "waveform.path.ecg")
                }.buttonStyle(.link).fixedSize()
            }.foregroundStyle(library.failed ? Color.red : Color.secondary)
        }.disabled(library.busy)
            .tint(.duet)
            .padding(.horizontal, 24).padding(.bottom, 22).padding(.top, 16).frame(width: 598)
            .sheet(item: $sheet) { item in
                switch item {
                case .add(let slot): Editor(library: library, slot: slot, existing: nil)
                case .edit(let profile): Editor(library: library, slot: profile.slot, existing: profile)
                case .verify(let profile): VerificationSheet(profile: profile)
                case .diagnostics: DiagnosticsView(library: library)
                case .newBrowser: BrowserEditor(library: library)
                }
            }
            .alert(item: $change) { action in
                Alert(
                    title: Text(action.op.label + " · " + action.item.name), message: Text(action.op.note),
                    primaryButton:
                        action.op.destructive
                        ? .destructive(Text(L("op.trash"))) { perform(action) }
                        : .default(Text(L("common.continue"))) { perform(action) },
                    secondaryButton: .cancel(Text(L("common.cancel"))))
            }
    }
}
