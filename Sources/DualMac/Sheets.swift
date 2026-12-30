import DualCore
import SwiftUI

struct VerificationSheet: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage private var mask: Int
    private let checks = [
        L("check.both"), L("check.receive"),
        L("check.reply"), L("check.quit"), L("check.wake"),
    ]
    private let name: String
    init(profile: Profile) {
        let state = profile.state
        self.name = profile.slot.name
        var key = [
            "checks", state.source?.number ?? "-", state.copy?.number ?? "-",
            ProcessInfo.processInfo.operatingSystemVersionString,
        ].joined(separator: ".")
        if profile.id != 2 { key += ".slot.\(profile.id)" }
        _mask = AppStorage(wrappedValue: 0, key)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("check.title", name)).font(.title2.bold())
            Text(L("check.note", name)).foregroundStyle(.secondary)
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
                Text(L("check.counter", mask.nonzeroBitCount, checks.count)).foregroundStyle(.secondary)
                Spacer()
                Button(L("check.reset")) { mask = 0 }.disabled(mask == 0)
                Button(L("common.finish")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.frame(width: 420).padding(26)
    }
}

struct Editor: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var library: Library
    let slot: Slot
    let create: Bool
    let recovered: Bool
    @State var alias: String
    @State var tint: Tint
    init(library: Library, slot: Slot, existing: Profile?) {
        self.library = library
        self.slot = slot
        self.create = existing == nil
        self.recovered = library.hiddenSlots.contains(slot)
        let info = existing ?? Profile(slot, Manager(slot: slot).status())
        _alias = State(initialValue: info.alias)
        _tint = State(initialValue: info.tint)
    }

    private func commit() {
        let selected = tint
        let label = alias
        let target = slot
        if create {
            library.run(L("editor.creating", target.name), action: .create, slot: target) {
                let report = try Manager(slot: target).prepare(.create, tint: selected)
                Profile.save(target, alias: label, tint: selected)
                return L("editor.created", target.name) + Usage.format(report.signed.exclusive)
            }
        } else {
            Profile.save(target, alias: label, tint: selected)
            library.reload()
            library.failed = false
            library.message = L("editor.saved", target.name)
        }
        dismiss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                BadgeView(slot: slot, tint: tint, side: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(create ? "editor.new" : "editor.edit", slot.name)).font(.title2.bold())
                    Text(L("editor.subtitle")).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(L("editor.field")).font(.callout).foregroundStyle(.secondary)
                TextField(L("editor.alias"), text: $alias).textFieldStyle(.roundedBorder)
                    .controlSize(.large).onChange(of: alias) { alias = String($0.prefix(24)) }
            }
            HStack(spacing: 12) {
                Text(L("editor.color")).foregroundStyle(.secondary)
                ForEach(Tint.allCases, id: \.self) { item in
                    Button {
                        tint = item
                    } label: {
                        Circle().fill(
                            LinearGradient(
                                colors: [Color(nsColor: item.light), Color(nsColor: item.deep)],
                                startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .frame(width: 27, height: 27)
                        .overlay {
                            if tint == item {
                                Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
                            }
                        }
                    }.buttonStyle(.plain).accessibilityLabel(item.label).help(item.label)
                }
            }
            if recovered {
                Label(L("editor.reuse"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(
                create
                    ? L("editor.warning")
                    : L("editor.hint")
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(create ? L("editor.confirm") : L("editor.save")) { commit() }.keyboardShortcut(
                    .defaultAction)
            }
        }.padding(26).frame(width: 460)
    }
}

struct BadgeView: View {
    let slot: Slot
    let tint: Tint
    var side: CGFloat = 48
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.24)
                .fill(
                    LinearGradient(
                        colors: [Color(nsColor: tint.light), Color(nsColor: tint.deep)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "bubble.left.fill").font(.system(size: side * 0.62)).foregroundStyle(.white)
            Text(String(slot.id)).font(.system(size: side * 0.4, weight: .heavy)).minimumScaleFactor(0.3)
                .lineLimit(1).foregroundStyle(Color(nsColor: tint.deep)).offset(y: -side * 0.047)
                .frame(maxWidth: side * 0.55)
        }.frame(width: side, height: side)
    }
}
