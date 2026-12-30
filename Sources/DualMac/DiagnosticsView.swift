import AppKit
import DualCore
import SwiftUI

struct DiagnosticsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var library: Library
    @State private var records: [DiagnosticEvent] = []
    @State private var confirmClear = false
    @State private var errorsOnly = false
    @State private var notice = ""
    @State private var problem = false

    private var visible: [DiagnosticEvent] {
        Array(records.lazy.filter { !errorsOnly || $0.fault != nil }.prefix(20))
    }

    private func update(_ text: String = "", _ work: () throws -> Void = {}) {
        do {
            try work()
            records = try DiagnosticLog.local.read()
            notice = text
            problem = false
        } catch {
            problem = true
            notice = "日志读写失败，请检查磁盘空间和日志文件权限。"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("诊断日志").font(.title2.bold())
                Spacer()
                Toggle("只看错误", isOn: $errorsOnly).toggleStyle(.checkbox)
                Button {
                    update()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }.help("刷新记录")
            }
            Text("本机最多保留 30 天、200 条记录。点击「记录现场」可保存当前版本与进程状态。正常退出也可能出现在观察记录中。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Group {
                if visible.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass").font(.system(size: 28)).foregroundStyle(
                            .secondary)
                        Text(problem ? "暂时无法读取" : (errorsOnly ? "没有错误记录" : "暂无诊断记录")).foregroundStyle(
                            .secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(visible) { item in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Image(
                                            systemName: item.fault == nil
                                                ? "info.circle" : "exclamationmark.triangle"
                                        )
                                        .foregroundStyle(item.fault == nil ? Color.secondary : .orange)
                                        Text(item.action.rawValue).fontWeight(.medium)
                                        if let n = item.slot {
                                            Text(n == 1 ? "原版" : "微信 \(n)").font(.callout).foregroundStyle(
                                                .secondary)
                                        }
                                        Spacer()
                                        Text(item.time.formatted(date: .abbreviated, time: .standard)).font(
                                            .caption
                                        ).foregroundStyle(.secondary)
                                    }
                                    Text(item.details).textSelection(.enabled).font(.callout).foregroundStyle(
                                        .secondary
                                    )
                                    .fixedSize(horizontal: false, vertical: true)
                                }.padding(12)
                                Divider()
                            }
                        }
                    }
                }
            }.frame(height: 230)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.1)))
            HStack {
                Text(notice.isEmpty ? "仅复制当前列表，最多 20 条。不会自动发送。" : notice)
                    .font(.caption).foregroundStyle(problem ? Color.red : .secondary)
                Spacer()
                Button("查看文件夹") { NSWorkspace.shared.open(DiagnosticLog.local.directory) }
                    .buttonStyle(.link).font(.callout).disabled(problem)
            }
            HStack {
                Button("清空…", role: .destructive) { confirmClear = true }.disabled(records.isEmpty)
                Spacer()
                Button("记录现场") {
                    errorsOnly = false
                    update("已记录当前状态。") { try library.mark() }
                }
                Button("复制摘要") {
                    let summary = visible.map(\.summary).joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    problem = !NSPasteboard.general.setString(summary, forType: .string)
                    notice = problem ? "复制失败。" : "已复制 \(visible.count) 条记录。"
                }.disabled(visible.isEmpty || problem)
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 480).padding(24)
        .onAppear { update() }
        .alert("清空全部诊断记录？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { update("记录已清空。") { try DiagnosticLog.local.clear() } }
        } message: {
            Text("仅清空双开的本地日志，不会影响微信和分身设置。")
        }
    }
}
