import AppKit
import DualCore
import SwiftUI
import UniformTypeIdentifiers

struct CompatibilityView: View {
    @State private var result: Assessment?
    @State private var invalid = false
    var openPage: (AppRoute) -> Void

    private func inspect() {
        let picker = NSOpenPanel()
        picker.title = L("inspect.select")
        picker.prompt = L("inspect.button")
        picker.directoryURL = URL(fileURLWithPath: "/Applications")
        picker.allowedContentTypes = [.applicationBundle]
        picker.allowsMultipleSelection = false
        guard picker.runModal() == .OK, let url = picker.url else { return }
        result = try? Assessment.inspect(url)
        invalid = result == nil
    }

    private var headline: String {
        if let result { return result.name + " · " + result.route.title }
        return L(invalid ? "inspect.invalid" : "inspect.title")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(headline).font(.headline).lineLimit(1).truncationMode(.middle).help(headline)
                    Text(L(result?.reasonKey ?? "inspect.note")).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if let result,
                    result.capabilities.contains(.createCopy) || result.capabilities.contains(.createProfile)
                {
                    Button(L(result.route == .copy ? "inspect.go" : "home.browser")) {
                        openPage(result.route)
                    }.controlSize(.regular)
                }
                Button(action: inspect) { Label(L("inspect.select"), systemImage: "folder") }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }.padding(.horizontal, 16).frame(minHeight: 86)
                .background(Color.duet.opacity(0.075), in: RoundedRectangle(cornerRadius: 14))
            VStack(spacing: 0) {
                ForEach([AppRoute.copy, .builtIn, .profile, .web], id: \.self) { route in
                    if route != .copy { Divider().padding(.leading, 60) }
                    HStack(spacing: 14) {
                        Image(systemName: symbol(route)).font(.system(size: 17, weight: .medium))
                            .foregroundStyle(route == .copy || route == .profile ? Color.duet : .secondary)
                            .frame(width: 32, height: 32)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(route.title).font(.headline)
                            Text(route.detail).font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Text(
                            L(
                                route == .copy || route == .profile
                                    ? "route.active" : (route == .web ? "route.future" : "route.advice"))
                        )
                        .font(.caption.weight(.medium)).foregroundStyle(
                            route == .copy || route == .profile ? Color.duet : .secondary
                        )
                        .fixedSize()
                    }.padding(.horizontal, 16).padding(.vertical, 12)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08)))
        }
    }

    private func symbol(_ route: AppRoute) -> String {
        switch route {
        case .copy: return "square.on.square"
        case .builtIn: return "person.2"
        case .profile: return "folder.badge.person.crop"
        case .web: return "globe"
        case .unknown: return "questionmark.circle"
        }
    }
}
