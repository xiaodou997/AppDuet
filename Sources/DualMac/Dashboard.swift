import AppKit
import Combine
import DualCore
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct DashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var library = Library()
    var body: some Scene {
        Window("双开", id: "dual") {
            Dashboard(library: library).onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
        MenuBarExtra("双开", systemImage: "square.on.square") {
            QuickAccess(library: library)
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
            Label("微信 · 原版", systemImage: library.live.contains(1) ? "circle.fill" : "circle")
        }.disabled(library.source.source == nil || library.busy)
        ForEach(library.profiles) { item in
            Button {
                library.launch(item.slot)
            } label: {
                Label(item.name, systemImage: library.live.contains(item.id) ? "circle.fill" : "circle")
            }.disabled(item.state.copy == nil || library.busy)
        }
        Divider()
        if !library.message.isEmpty && (library.busy || library.failed) {
            Text(String(library.message.prefix(42)))
        }
        Button("管理分身…") {
            library.reload()
            openWindow(id: "dual")
            NSApp.activate(ignoringOtherApps: true)
        }.keyboardShortcut(",", modifiers: .command)
        Button("退出双开") { NSApp.terminate(nil) }.keyboardShortcut("q").disabled(library.busy)
    }
}

private enum Operation: String {
    case stop = "退出"
    case rebuild = "重建"
    case rollback = "回退"
    case remove = "移除"
    case discard = "移除备份"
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
        case .stop: return "只请求该副本正常退出，其他微信继续运行。"
        case .rebuild: return "从原版重新制作该副本并保留上一版应用包。不会备份聊天数据。"
        case .rollback: return "交换当前副本和上一版。回退应用包无法撤销客户端对数据格式的更改。"
        case .remove, .discard: return "仅将指定应用包移入废纸篓。账号数据和原版微信都会保留。"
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
    var id: Int {
        switch self {
        case .diagnostics: return -1
        case .add(let s): return s.id
        case .edit(let p), .verify(let p): return p.id
        }
    }
}

private struct Dashboard: View {
    @ObservedObject var library: Library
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
            "正在\(action.op.rawValue) · \(item.slot.name)…", action: action.op.diagnosticAction,
            slot: item.slot
        ) {
            switch action.op {
            case .rebuild:
                _ = try manager.prepare(.rebuild, tint: item.tint)
                return "\(item.slot.name)已重建，上一版已保留。"
            case .rollback:
                try manager.rollback()
                return "\(item.slot.name)已换回上一版。"
            case .discard, .remove:
                try manager.trash(backup: action.op == .discard)
                return "已移入废纸篓，账号数据已保留。"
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
            Button("备注与颜色…") { sheet = .edit(item) }.disabled(!valid)
            Button("收信验证…") { sheet = .verify(item) }.disabled(!valid)
            Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([manager.copy]) }.disabled(
                !valid)
            Button("检查签名与沙盒") {
                library.run("正在检查…", action: .verify, slot: item.slot) {
                    try manager.verify()
                    return "\(item.slot.name)与原版签名、沙盒检查通过。"
                }
            }.disabled(!valid)
            Divider()
            Button("退出\(item.slot.name)") { change = Change(item: item, op: .stop) }.disabled(
                !isRunning || !valid)
            Button("从原版重建…") { change = Change(item: item, op: .rebuild) }.disabled(
                !valid || isRunning || hasBackup)
            if hasBackup {
                Button("换回上一版…") { change = Change(item: item, op: .rollback) }.disabled(isRunning || !valid)
                Button("移除上一版备份…", role: .destructive) { change = Change(item: item, op: .discard) }.disabled(
                    isRunning)
            }
            Divider()
            Button("移除分身…", role: .destructive) { change = Change(item: item, op: .remove) }.disabled(
                !valid || isRunning || hasBackup)
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("管理" + item.slot.name)
    }

    private func row(_ item: Profile?) -> some View {
        let id = item?.id ?? 1
        let running = library.live.contains(id)
        let build = item == nil ? library.source.source : item?.state.copy
        return HStack(spacing: 14) {
            if let item {
                BadgeView(slot: item.slot, tint: item.tint, side: 44).frame(width: 52, height: 52)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Manager().source.path)).resizable().frame(
                    width: 52, height: 52)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item?.name ?? "微信").font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    .truncationMode(.middle).help(item?.name ?? "微信原版")
                if let build {
                    Text(
                        item == nil
                            ? "原版 · " + build.label
                            : build.version + " · 独占 " + Usage.format(item?.state.usage?.exclusive)
                    )
                    .font(.callout).foregroundStyle(.secondary)
                } else {
                    Text("未找到可用的应用包").font(.callout).foregroundStyle(.red)
                }
                if let issue = item?.state.issues.first {
                    Text(issue).font(.caption).lineLimit(1).foregroundStyle(.red).help(issue)
                } else if item != nil && build != library.source.source {
                    Text("版本不同，请重新验证").font(.caption).foregroundStyle(.orange)
                }
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(running ? Color.green : Color.secondary.opacity(0.4)).frame(width: 7, height: 7)
                Text(running ? "运行中" : "未运行").font(.callout).foregroundStyle(.secondary)
            }
            Button(running ? "显示" : "启动") { library.launch(item?.slot) }
                .controlSize(.large).disabled(build == nil)
            if let item { actions(item).frame(width: 22) } else { Color.clear.frame(width: 22, height: 22) }
        }.padding(.horizontal, 18).frame(height: 84)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            row(nil)
            ForEach(library.profiles) { profile in
                Divider().padding(.leading, 84)
                row(profile)
            }
        }
    }

    private var settings: some View {
        Menu {
            Button("诊断日志…") { sheet = .diagnostics }
            Button("刷新列表") { library.reload() }
            Toggle(
                "登录时打开双开",
                isOn: Binding(
                    get: { library.login == .enabled || library.login == .requiresApproval },
                    set: library.setLogin))
            if library.login == .requiresApproval {
                Button("前往系统设置批准…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if !library.hiddenSlots.isEmpty {
                Menu("重新使用旧编号") {
                    ForEach(library.hiddenSlots) { slot in Button(slot.name) { sheet = .add(slot) } }
                }
            }
            Divider()
            Button("退出双开") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape").font(.title3)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("设置")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Text("微信分身").font(.system(size: 24, weight: .bold))
                Spacer()
                Button {
                    if let slot = library.next { sheet = .add(slot) }
                } label: {
                    Label("添加分身", systemImage: "plus")
                }.buttonStyle(.borderedProminent).controlSize(.large).disabled(
                    library.next == nil || library.source.source == nil)
                settings
            }
            VStack(spacing: 0) {
                if library.profiles.count > 4 { ScrollView { rows }.frame(height: 420) } else { rows }
                Divider()
                HStack {
                    Label("APFS", systemImage: "internaldrive")
                    Spacer()
                    Text("\(library.profiles.count + 1) 个应用").monospacedDigit()
                    Divider().frame(height: 12).padding(.horizontal, 4)
                    Text("\(library.live.count) 个运行中").monospacedDigit()
                }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 20).frame(height: 42)
                    .help("独占仅统计应用包内的文件，不含聊天数据或缓存。")
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.09)))
            HStack(spacing: 8) {
                if library.busy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: library.failed ? "exclamationmark.triangle" : "info.circle")
                }
                Text(library.message.isEmpty ? "关闭窗口后可从菜单栏切换微信。登录和收信状态请在微信内确认。" : library.message)
                    .font(.callout).lineLimit(4).textSelection(.enabled)
                Spacer()
                if library.failed { Button("查看日志") { sheet = .diagnostics }.buttonStyle(.link) }
            }.foregroundStyle(library.failed ? Color.red : .secondary)
        }.disabled(library.busy)
            .padding(.horizontal, 24).padding(.bottom, 22).padding(.top, 22).frame(width: 540)
            .sheet(item: $sheet) { item in
                switch item {
                case .add(let slot): Editor(library: library, slot: slot, existing: nil)
                case .edit(let profile): Editor(library: library, slot: profile.slot, existing: profile)
                case .verify(let profile): VerificationSheet(profile: profile)
                case .diagnostics: DiagnosticsView(library: library)
                }
            }
            .alert(item: $change) { action in
                Alert(
                    title: Text(action.op.rawValue + " · " + action.item.name), message: Text(action.op.note),
                    primaryButton:
                        action.op.destructive
                        ? .destructive(Text("移入废纸篓")) { perform(action) }
                        : .default(Text("继续")) { perform(action) },
                    secondaryButton: .cancel(Text("取消")))
            }
    }
}
