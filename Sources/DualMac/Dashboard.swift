import AppKit
import Combine
import DualCore
import SwiftUI

struct DashboardApp: App {
    var body: some Scene {
        Window("双开", id: "dual") {
            Dashboard().onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private enum Action: String, Identifiable {
    case create = "创建微信 2"
    case stop = "退出微信 2"
    case rebuild = "从原版重建"
    case rollback = "换回上一版"
    case remove = "移除微信 2"
    case discard = "移除上一版备份"
    var id: String { rawValue }
    var note: String {
        switch self {
        case .create: return "仅克隆应用包，不复制账号数据。副本保留沙盒，但改用本地签名，未保留原版的 Hardened Runtime。登录、通知和更新可能受影响。建议使用测试号。"
        case .stop: return "这将请求微信 2 正常退出。原版继续运行。"
        case .rebuild: return "使用当前原版重新制作微信 2，保留上一版应用包。不备份聊天数据。"
        case .rollback: return "交换当前副本和上一版。回退应用包无法撤销聊天数据格式的变化。"
        case .remove, .discard: return "仅把对应应用包移入废纸篓，保留账号数据与原版微信。"
        }
    }
}

private let engine = Manager()

private struct Dashboard: View {
    @State private var state = engine.status()
    @State private var originalPID: Int32?
    @State private var secondPID: Int32?
    @State private var action: Action?
    @State private var busy = false
    @State private var status = ""
    @State private var failed = false
    @State private var showCheck = false
    private let clock = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    private func refresh() {
        (originalPID, secondPID) = engine.processes()
    }

    private func run(_ title: String, work: @escaping () throws -> String) {
        guard !busy else { return }
        busy = true
        status = title
        failed = false
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try work() }
            }.value
            state = engine.status()
            refresh()
            switch result {
            case .success(let message): status = message
            case .failure(let error):
                status = error.localizedDescription
                failed = true
            }
            busy = false
        }
    }

    private func perform(_ action: Action) {
        run(action.rawValue + "…") {
            switch action {
            case .create, .rebuild:
                let result = try engine.prepare(action == .create ? .create : .rebuild, icon: Entry.icon)
                return "副本已就绪，应用文件独占 " + Usage.format(result.signed.exclusive)
            case .stop:
                try engine.stopCopy()
                return "已请求副本正常退出"
            case .rollback:
                try engine.rollback()
                return "已换回上一版应用包"
            case .remove, .discard:
                try engine.trash(backup: action == .discard)
                return "应用包已移入废纸篓，账号数据已保留"
            }
        }
    }

    private func launch(_ second: Bool) {
        let watch = second && secondPID == nil
        run(watch ? "正在检查副本能否持续运行，约 15 秒…" : "正在打开…") {
            try engine.launch(second: second)
            if watch {
                Thread.sleep(forTimeInterval: 15)
                guard engine.processes().1 != nil else { throw DualError("微信 2 启动后已退出，请检查版本兼容性。") }
            }
            return ""
        }
    }

    private func row(second: Bool) -> some View {
        let build = second ? state.copy : state.source
        let running = (second ? secondPID : originalPID) != nil
        let url = second ? engine.copy : engine.source
        let icon =
            second
            ? (NSImage(named: "Second") ?? NSWorkspace.shared.icon(forFile: url.path))
            : NSWorkspace.shared.icon(forFile: url.path)
        return HStack(spacing: 13) {
            Image(nsImage: icon).resizable().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(second ? "微信 2" : "微信").font(.system(size: 16, weight: .semibold))
                Text(build.map { (second ? "本地副本" : "原版") + " · " + $0.label } ?? (second ? "尚未创建" : "未找到原版"))
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Circle().fill(running ? Color.green : .secondary.opacity(0.5)).frame(width: 7, height: 7)
            Text(running ? "运行中" : "未运行").font(.callout).foregroundStyle(.secondary)
                .padding(.leading, -7).padding(.trailing, 6)
            if second {
                Button(build == nil ? "创建" : (running ? "显示" : "启动")) {
                    if build == nil { action = .create } else { launch(true) }
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled((build == nil && (state.source == nil || !state.issues.isEmpty)))
            } else {
                Button(running ? "显示" : "启动") { launch(false) }.controlSize(.large).disabled(build == nil)
            }
        }.padding(.horizontal, 18).padding(.vertical, 13)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                Text("微信双开").font(.system(size: 25, weight: .bold))
                Spacer()
                Button {
                    showCheck = true
                } label: {
                    Label("收信验证", systemImage: "checklist")
                }
                .disabled(state.copy == nil || busy)
                Menu {
                    Button("检查签名与沙盒") {
                        run("正在检查…") {
                            try engine.verify()
                            return "现有应用的签名与沙盒检查通过"
                        }
                    }
                    Button("在访达中显示副本") { NSWorkspace.shared.activateFileViewerSelecting([engine.copy]) }
                        .disabled(state.copy == nil)
                    Divider()
                    Button(Action.stop.rawValue) { action = .stop }.disabled(secondPID == nil)
                    Button(Action.rebuild.rawValue) { action = .rebuild }
                        .disabled(state.copy == nil || secondPID != nil || state.previous != nil)
                    Button(Action.rollback.rawValue) { action = .rollback }
                        .disabled(state.previous == nil || secondPID != nil || state.copy == nil)
                    Button(Action.discard.rawValue, role: .destructive) { action = .discard }.disabled(
                        state.previous == nil || secondPID != nil)
                    Divider()
                    Button(Action.remove.rawValue, role: .destructive) { action = .remove }
                        .disabled(state.copy == nil || secondPID != nil || state.previous != nil)
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("管理副本")
                .disabled(busy)
            }
            VStack(spacing: 0) {
                row(second: false)
                Divider().padding(.leading, 82)
                row(second: true)
                if let usage = state.usage {
                    Divider()
                    HStack {
                        Label("APFS", systemImage: "internaldrive")
                        Spacer()
                        Text("应用大小 " + Usage.format(usage.logical))
                        Divider().frame(height: 12).padding(.horizontal, 4)
                        Text("独占 " + Usage.format(usage.exclusive)).fontWeight(.medium)
                    }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 20).frame(height: 42)
                        .help("仅统计应用文件的独占数据，不含账号、缓存或文件系统元数据。")
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.09)))
            .disabled(busy)
            if let issue = state.issues.first {
                Text(issue).foregroundStyle(.red).textSelection(.enabled)
            } else if state.copy != nil && state.copy != state.source {
                Label("原版和副本版本不同，请重新验证兼容性。", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            HStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: failed ? "exclamationmark.triangle" : "info.circle")
                }
                Text(
                    status.isEmpty
                        ? (state.copy == nil ? "原版无法同时收信时，再创建独立副本。" : "运行状态仅表示进程存在。请在微信内确认登录和收信。") : status
                )
                .font(.callout).lineLimit(4).textSelection(.enabled)
                Spacer()
            }.foregroundStyle(failed ? Color.red : Color.secondary)
        }
        .padding(.horizontal, 24).padding(.bottom, 22).padding(.top, 26)
        .frame(width: 522)
        .onAppear { refresh() }
        .onReceive(clock) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in
            if !busy {
                state = engine.status()
                refresh()
            }
        }
        .alert(item: $action) { choice in
            Alert(
                title: Text(choice.rawValue), message: Text(choice.note),
                primaryButton: (choice == .remove || choice == .discard)
                    ? .destructive(Text("移入废纸篓")) { perform(choice) }
                    : .default(Text("继续")) { perform(choice) },
                secondaryButton: .cancel(Text("取消")))
        }
        .sheet(isPresented: $showCheck) { VerificationSheet(state: state) }
    }
}

private struct VerificationSheet: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage private var mask: Int
    private let checks = [
        "两个号保持登录，互相不会被顶下线", "在后台交替收信，无需来回切换账号",
        "点击通知后，打开对应的账号和对话", "单独退出副本，原版仍能收到消息", "重开或休眠唤醒后，两个号都能收信",
    ]
    init(state: Snapshot) {
        let key = [
            "checks", state.source?.number ?? "-", state.copy?.number ?? "-",
            ProcessInfo.processInfo.operatingSystemVersionString,
        ].joined(separator: ".")
        _mask = AppStorage(wrappedValue: 0, key)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("双账号收信验证").font(.title2.bold())
            Text("微信 2 是本地重签的测试副本。请用另一个测试号扫码，让联系人分别给两个号发消息，先观察后台提醒，再点击通知。").foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(checks.indices, id: \.self) { i in
                Toggle(
                    checks[i],
                    isOn: Binding(
                        get: { mask & (1 << i) != 0 },
                        set: { checked in
                            if checked { mask |= 1 << i } else { mask &= ~(1 << i) }
                        })
                ).toggleStyle(.checkbox)
            }
            Divider()
            HStack {
                Text("手动记录 · \(mask.nonzeroBitCount)/\(checks.count)").foregroundStyle(.secondary)
                Spacer()
                Button("重置") { mask = 0 }.disabled(mask == 0)
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.frame(width: 380).padding(26)
    }
}
