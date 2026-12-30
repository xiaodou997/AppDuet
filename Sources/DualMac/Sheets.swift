import DualCore
import SwiftUI

struct VerificationSheet: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage private var mask: Int
    private let checks = [
        "两个号保持登录，互相不会被顶下线", "在后台交替收信，无需来回切换账号",
        "点击通知后，打开对应的账号和对话", "单独退出副本，原版仍能收到消息", "重开或休眠唤醒后，两个号都能收信",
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
            Text("\(name) · 收信验证").font(.title2.bold())
            Text("\(name) 是本地重签的测试副本。请用另一个测试号扫码，让联系人分别给两个号发消息，先观察后台提醒，再点击通知。").foregroundStyle(.secondary)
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
            library.run("正在创建\(target.name)…", action: .create, slot: target) {
                let report = try Manager(slot: target).prepare(.create, tint: selected)
                Profile.save(target, alias: label, tint: selected)
                return "\(target.name) 已创建，文件独占 " + Usage.format(report.signed.exclusive)
            }
        } else {
            Profile.save(target, alias: label, tint: selected)
            library.reload()
            library.failed = false
            library.message = "已保存\(target.name)的显示设置。"
        }
        dismiss()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                BadgeView(slot: slot, tint: tint, side: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text((create ? "创建" : "编辑") + slot.name).font(.title2.bold())
                    Text("分身编号固定，账号在微信中登录").foregroundStyle(.secondary)
                }
            }
            TextField("备注，例如工作或个人", text: $alias).textFieldStyle(.roundedBorder)
                .controlSize(.large).onChange(of: alias) { alias = String($0.prefix(24)) }
            HStack(spacing: 12) {
                Text("图标颜色").foregroundStyle(.secondary)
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
                Label("此编号曾经使用过，重新创建可能恢复之前的登录状态。", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(
                create
                    ? "仅克隆应用包，保留沙盒。副本使用本地签名，未保留原版 Hardened Runtime，登录、通知和更新可能受影响。备注仅在双开中显示。"
                    : "备注会同步到菜单栏。管理窗口立即显示新颜色，Dock 图标在下次重建后更新。运行中的微信不受影响。"
            )
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(create ? "创建分身" : "保存") { commit() }.keyboardShortcut(.defaultAction)
            }
        }.padding(26).frame(width: 430)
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
