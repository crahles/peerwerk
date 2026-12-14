import SwiftUI
import UniformTypeIdentifiers
import NetworkExtension

@main
struct PeerwerkApp: App {
    #if !EDITOR_ONLY
    @NSApplicationDelegateAdaptor(PeerwerkDelegate.self) private var appDelegate
    #endif
    @AppStorage(AppLanguage.key) private var selection = ""
    @StateObject private var store = TunnelStore()
    @State private var draft: Profile?
    @State private var showingPrivacy = false

    var body: some Scene {
        let language = AppLanguage(selection)
        Window("Peerwerk", id: "main") {
            Library(store: store, draft: $draft, showingPrivacy: $showingPrivacy)
                .frame(minWidth: 790, minHeight: 535)
                .sheet(item: $draft) { profile in
                    Editor(store: store, profile: profile)
                }
                .sheet(isPresented: $showingPrivacy) { PrivacyPolicyView() }
                .alert(language.text("Peerwerk"), isPresented: Binding(get: { store.problem != nil }, set: {
                    if !$0 { store.problem = nil }
                })) { Button(language.text("OK")) {} } message: { Text(store.problem ?? "") }
        }
        .environment(\.locale, language.locale)
        .environment(\.appLanguage, language)
        .defaultSize(width: 960, height: 695)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(language.text("New Tunnel…")) { draft = .new() }.keyboardShortcut("n")
                Button(language.text("Import Configuration…")) { draft = store.openFile() }.keyboardShortcut("o")
            }
            CommandGroup(after: .appInfo) {
                Button(language.text("Privacy Policy")) { showingPrivacy = true }
            }
        }

        Settings {
            #if EDITOR_ONLY
            Form { LanguagePicker(selection: $selection) }
                .formStyle(.grouped).frame(width: 380).fixedSize(horizontal: false, vertical: true)
            #else
            PeerwerkSettings(selection: $selection, preferences: appDelegate.preferences, store: store)
            #endif
        }
        .environment(\.locale, language.locale)
        .environment(\.appLanguage, language)

        #if !EDITOR_ONLY
        MenuBarExtra {
            TunnelMenu(store: store)
        } label: {
            let indicator = TunnelIndicator(statuses: store.profiles.map { store.status($0.id) })
            if store.unreachableTunnels.isEmpty {
                Label(language.text("Peerwerk · \(language.text(indicator.title))"), systemImage: indicator.symbol)
            } else {
                Label(language.text("Peerwerk · Peer unreachable"), systemImage: "exclamationmark.shield.fill")
            }
        }
        .environment(\.locale, language.locale)
        .environment(\.appLanguage, language)
        .menuBarExtraStyle(.menu)
        #endif
    }
}

extension TunnelStore {
    func openFile() -> Profile? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "conf") ?? .plainText]
        panel.prompt = AppLanguage.current.text("Import")
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let metadata = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard metadata.isRegularFile == true, let size = metadata.fileSize, size <= Profile.maxBytes else {
                throw ProfileError("Select a regular configuration file up to 256 KB.")
            }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            guard let data = try file.read(upToCount: Profile.maxBytes + 1),
                  data.count == size, let text = String(data: data, encoding: .utf8) else {
                throw ProfileError("Choose a UTF-8 WireGuard configuration file.")
            }
            return try Profile.parse(text, name: url.deletingPathExtension().lastPathComponent)
        } catch { problem = error.localizedDescription; return nil }
    }

    func export(_ profile: Profile) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = profile.name + ".conf"
        panel.message = AppLanguage.current.text("This file contains private keys in plain text. Choose a secure location.")
        panel.prompt = AppLanguage.current.text("Export")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try profile.writeConfiguration(to: url)
        } catch { problem = error.localizedDescription }
    }
}

struct Library: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var store: TunnelStore
    @Binding var draft: Profile?
    @Binding var showingPrivacy: Bool
    @State private var columns: NavigationSplitViewVisibility = .detailOnly
    @State private var removal: Profile?
    @State private var exporting: Profile?

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $store.selection) {
                Section(language.text("Tunnels")) {
                    ForEach(store.profiles) { profile in
                        HStack(spacing: 10) {
                            TunnelBadge(profile: profile, selected: store.selection == profile.id)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.name).lineLimit(1).fontWeight(.medium)
                                #if EDITOR_ONLY
                                Text(language.text("In memory")).font(.caption).foregroundStyle(.secondary)
                                #else
                                let status = store.status(profile.id)
                                HStack(spacing: 5) {
                                    Circle().fill(store.unreachableTunnels.contains(profile.id) ? Color.orange : status.tint)
                                        .frame(width: 7, height: 7)
                                    Text(language.text(store.statusLabel(profile.id)))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                #endif
                            }
                        }.padding(.vertical, 4).tag(profile.id)
                    }
                }
            }
            .overlay {
                if store.profiles.isEmpty {
                    Text(language.text("No tunnels yet")).font(.callout).foregroundStyle(.secondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Menu {
                        Button(language.text("Import Configuration…"), systemImage: "square.and.arrow.down") { draft = store.openFile() }
                        Button(language.text("New Tunnel…"), systemImage: "plus") { draft = .new() }
                    } label: { Label(language.text("Add Tunnel"), systemImage: "plus") }
                    .menuStyle(.borderlessButton).fixedSize()
                    Spacer()
                    Button(language.text("Privacy Policy"), systemImage: "hand.raised") { showingPrivacy = true }
                        .labelStyle(.iconOnly).buttonStyle(.plain).help(language.text("Privacy Policy"))
                }.padding(16)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            Group {
                if let profile = store.selected {
                    Details(store: store, profile: profile)
                        .toolbar {
                            Button(language.text("Edit")) { draft = profile }
                                .disabled(store.busy || !store.status(profile.id).isIdle)
                            Menu(language.text("More"), systemImage: "ellipsis.circle") {
                                Button(language.text("Export Configuration…"), systemImage: "square.and.arrow.up") { exporting = profile }
                                Divider()
                                Button(language.text("Remove Tunnel…"), systemImage: "trash", role: .destructive) { removal = profile }
                                    .disabled(store.busy || !store.status(profile.id).isIdle)
                            }
                        }
                } else {
                    Welcome(isEmpty: store.profiles.isEmpty, draft: $draft, showingPrivacy: $showingPrivacy)
                        .environmentObject(store)
                }
            }
            #if DIRECT_DISTRIBUTION
            .safeAreaInset(edge: .top, spacing: 0) {
                if draft == nil {
                    ExtensionApprovalView(activation: store.activation).padding(.horizontal)
                }
            }
            #endif
            .navigationTitle(store.selected?.name ?? "Peerwerk")
            #if !EDITOR_ONLY
            .toolbar {
                SettingsLink { Label(language.text("Settings"), systemImage: "gearshape") }
                    .help(language.text("Peerwerk Settings"))
            }
            #endif
        }
        .onChange(of: store.profiles.isEmpty, initial: true) { _, empty in
            columns = empty ? .detailOnly : .all
        }
        .alert(language.text("Remove \(removal?.name ?? language.text("tunnel"))?"), isPresented: present($removal)) {
            Button(language.text("Remove"), role: .destructive) {
                if let id = removal?.id { Task { await store.remove(id) } }
            }
            Button(language.text("Cancel"), role: .cancel) {}
        } message: { Text(language.text("This removes the tunnel and its keys from Peerwerk. Existing files are unchanged.")) }
        .alert(language.text("Export private keys?"), isPresented: present($exporting)) {
            Button(language.text("Export…")) { if let profile = exporting { store.export(profile) } }
            Button(language.text("Cancel"), role: .cancel) {}
        } message: { Text(language.text("Anyone with the exported file can use this tunnel’s credentials.")) }
    }

    private func present(_ item: Binding<Profile?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}

struct PrivacyPolicyView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    static let summary: String.LocalizationValue = "Peerwerk collects no data. Your chosen VPN peers and DNS servers can see the traffic you route through them."
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(language.text("Privacy Policy"), systemImage: "hand.raised.fill").font(.title.bold())
            Text(language.text(Self.summary))
            Text(language.text("The developer does not collect, use, sell, or share your information with third parties. Peerwerk has no analytics, accounts, advertising, or remote logging."))
            #if EDITOR_ONLY
            Text(language.text("This editor keeps profiles in memory and cannot start a VPN."))
            #else
            Text(language.text("Peerwerk stores configurations in this Mac’s Keychain. macOS stores the tunnel name and a reference. Peerwerk saves automatic connection preferences locally. Optional peer checks send handshakes to your peers. Connection counters and handshake times appear locally. Remove a tunnel to delete its saved configuration."))
            Text(language.text("Connecting sends traffic according to the allowed IPs and DNS settings you choose. A tunnel can stay active after you quit. Disconnect in Peerwerk or System Settings."))
            #endif
            Text(language.text("Imported files stay where you saved them. Exported files contain unencrypted keys. You control and delete these files separately."))
            HStack { Spacer(); Button(language.text("Done")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }.fixedSize(horizontal: false, vertical: true).padding(26).frame(width: 465)
    }
}
