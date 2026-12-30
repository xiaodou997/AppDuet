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
            notice = L("log.failed")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(L("log.title")).font(.title2.bold())
                Spacer()
                Toggle(L("log.only"), isOn: $errorsOnly).toggleStyle(.checkbox)
                Button {
                    update()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }.help(L("log.refresh"))
            }
            Text(L("log.policy"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Group {
                if visible.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass").font(.system(size: 28)).foregroundStyle(
                            .secondary)
                        Text(
                            problem
                                ? L("log.unavailable") : (errorsOnly ? L("log.emptyErrors") : L("log.empty"))
                        ).foregroundStyle(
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
                                        Text(item.action.label).fontWeight(.medium)
                                        if let n = item.slot {
                                            Text(n == 1 ? L("common.original") : L("log.slot", n)).font(
                                                .callout
                                            ).foregroundStyle(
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
                Text(notice.isEmpty ? L("log.hint") : notice)
                    .font(.caption).foregroundStyle(problem ? Color.red : .secondary)
                Spacer()
                Button(L("log.reveal")) { NSWorkspace.shared.open(DiagnosticLog.local.directory) }
                    .buttonStyle(.link).font(.callout).disabled(problem)
            }
            HStack {
                Button(L("log.clear"), role: .destructive) { confirmClear = true }.disabled(records.isEmpty)
                Spacer()
                Button(L("log.mark")) {
                    errorsOnly = false
                    update(L("log.marked")) { try library.mark() }
                }
                Button(L("log.copyButton")) {
                    let summary = visible.map(\.summary).joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    problem = !NSPasteboard.general.setString(summary, forType: .string)
                    notice = problem ? L("log.copyFailed") : L("log.copied", visible.count)
                }.disabled(visible.isEmpty || problem)
                Button(L("common.finish")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 480).padding(24)
        .onAppear { update() }
        .alert(L("log.clearTitle"), isPresented: $confirmClear) {
            Button(L("common.cancel"), role: .cancel) {}
            Button(L("log.erase"), role: .destructive) {
                update(L("log.cleared")) { try DiagnosticLog.local.clear() }
            }
        } message: {
            Text(L("log.clearInfo"))
        }
    }
}
