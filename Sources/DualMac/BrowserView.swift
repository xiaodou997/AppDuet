import AppKit
import DualCore
import SwiftUI

struct BrowserView: View {
    @ObservedObject var library: Library
    @State private var archived = false
    @State private var editing: BrowserProfile?
    @State private var confirm: BrowserProfile?

    private var entries: [BrowserProfile] { library.browsers.filter { $0.archived == archived } }

    private func row(_ item: BrowserProfile) -> some View {
        HStack(spacing: 13) {
            Image(systemName: archived ? "archivebox" : "folder.badge.person.crop")
                .font(.system(size: 20)).foregroundStyle(Color.duet)
                .frame(width: 42, height: 42).background(
                    Color.duet.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.label).font(.headline).lineLimit(1).truncationMode(.middle).help(item.label)
                Text("Google Chrome").font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if archived {
                Button(L("browser.restore")) { library.archive(item, false) }.controlSize(.large)
            } else {
                Button(L("home.launch")) { library.openBrowser(item) }.controlSize(.large)
            }
            Menu {
                Button(L("browser.rename")) { editing = item }
                Button(L("home.finder")) { library.reveal(item) }
                if !archived {
                    Divider()
                    Button(L("browser.archive")) { confirm = item }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(item.label)
        }.padding(.horizontal, 18).frame(height: 72)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(entries) { item in
                if item.id != entries.first?.id { Divider().padding(.leading, 74) }
                row(item)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Google Chrome").font(.headline)
                Text(L("route.active")).font(.caption.weight(.medium)).foregroundStyle(Color.duet)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.duet.opacity(0.09), in: Capsule())
                Spacer()
                if !library.browsers.isEmpty {
                    Picker("", selection: $archived) {
                        Text(L("browser.current")).tag(false)
                        Text(L("browser.archived")).tag(true)
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                }
            }
            Group {
                if entries.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: archived ? "archivebox" : "person.2.crop.square.stack")
                            .font(.system(size: 30)).foregroundStyle(Color.duet)
                        Text(L(archived ? "browser.noArchive" : "browser.empty")).font(.headline)
                        if !archived {
                            Text(L("browser.intro")).foregroundStyle(.secondary).font(.callout)
                                .multilineTextAlignment(.center).frame(maxWidth: 406)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }.frame(maxWidth: .infinity).padding(.vertical, 24)
                } else if entries.count > 4 {
                    ScrollView { rows }.frame(height: 340)
                } else {
                    rows
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.09)))
        }
        .onChange(of: library.browsers.count) { _ in archived = false }
        .sheet(item: $editing) { item in BrowserEditor(library: library, existing: item) }
        .alert(item: $confirm) { item in
            Alert(
                title: Text(L("browser.archiveTitle", item.label)), message: Text(L("browser.archiveInfo")),
                primaryButton: .default(Text(L("browser.confirmArchive"))) { library.archive(item, true) },
                secondaryButton: .cancel(Text(L("common.cancel"))))
        }
    }
}

struct BrowserEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library: Library
    let existing: BrowserProfile?
    @State private var label: String
    init(library: Library, existing: BrowserProfile? = nil) {
        self.library = library
        self.existing = existing
        _label = State(initialValue: existing?.label ?? "")
    }
    private var clean: String { label.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool {
        library.browsers.contains { $0.id != existing?.id && $0.label.lowercased() == clean.lowercased() }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(
                L(existing == nil ? "browser.createTitle" : "browser.renameTitle"),
                systemImage: "folder.badge.person.crop"
            ).font(.title2.bold())
            VStack(alignment: .leading, spacing: 6) {
                Text(L("browser.label")).font(.callout.weight(.medium))
                TextField(L("browser.placeholder"), text: $label).textFieldStyle(.roundedBorder).controlSize(
                    .large
                )
                .onChange(of: label) { label = String($0.prefix(32)) }
                if duplicate { Text(L("browser.duplicate")).foregroundStyle(.red).font(.callout) }
            }
            Text(L(existing == nil ? "browser.createInfo" : "browser.renameInfo")).font(.callout)
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L(existing == nil ? "browser.confirm" : "editor.save")) {
                    library.saveBrowser(existing, clean)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(clean.isEmpty || duplicate)
            }
        }.padding(24).frame(width: 426)
    }
}
