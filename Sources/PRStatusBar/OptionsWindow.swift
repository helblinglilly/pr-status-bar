import AppKit
import PRStatusCore
import SwiftUI

/// A regular titled window for the app's options. A menu bar app has no Dock icon or
/// app menu, so this is built by hand rather than as a SwiftUI `Settings` scene.
@MainActor
enum OptionsWindow {
    private static var window: NSWindow?

    static func show(service: PRService) {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: OptionsView(service: service)))
            window.title = "PR Status Bar Options"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        // An LSUIElement app isn't active by default, so the window would open behind others.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    static func close() { window?.close() }
}

private struct OptionsView: View {
    @ObservedObject var service: PRService

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 4) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 112, height: 112)
                    if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                        Text("Version \(version)")
                            .font(.caption.weight(.light))
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Choose which pull requests show up in the menu bar, and how they're listed.")
                    Text("PRs are filtered by owner: the org or user before the slash in a repo's name, like microsoft in microsoft/vscode.")
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            }

            HStack {
                Text("Show PRs from:")
                Picker("", selection: $service.filter.mode) {
                    Text("Every repo").tag(OwnerFilter.Mode.all)
                    Text("Only the ticked owners").tag(OwnerFilter.Mode.only)
                    Text("Everyone but the ticked owners").tag(OwnerFilter.Mode.hide)
                }
                .labelsHidden()
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 8) {
                let owners = service.knownOwners
                if owners.isEmpty {
                    Text("No owners seen yet. Add one below.").foregroundStyle(.secondary)
                }
                ForEach(owners, id: \.self) { owner in
                    Toggle(owner, isOn: Binding(
                        get: { service.filter.lists(owner) },
                        set: { _ in service.filter.toggle(owner) }
                    ))
                    .toggleStyle(.checkbox)
                }
                HStack {
                    TextField("Add an org or user", text: $service.ownerDraft)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                        .onSubmit { service.addDraftOwner() }
                    Button("Add") { service.addDraftOwner() }
                        .disabled(service.ownerDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text(hint)
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .disabled(service.filter.mode == .all)

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle("Hide the Merged tab", isOn: $service.hideMerged)
                    .toggleStyle(.checkbox)
                Text("Shows only your open PRs, without the Open and Merged tabs.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.leading, 20)
            }

            Divider()

            HStack {
                Button("Quit") { NSApplication.shared.terminate(nil) }
                Spacer()
                Button("Close") { OptionsWindow.close() }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 560)
    }

    private var hint: String {
        switch service.filter.mode {
        case .all: "Pick a filter above to choose owners. Owners from your current PRs are listed to tick."
        case .only: "Only PRs in repos owned by the ticked orgs and users are shown."
        case .hide: "PRs in repos owned by the ticked orgs and users are hidden."
        }
    }
}
