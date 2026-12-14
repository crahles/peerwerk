import SwiftUI

struct Editor: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var store: TunnelStore
    @State var profile: Profile
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var saving = false
    @State private var replaceKey = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TunnelBadge(profile: profile)
                Text(store.profiles.contains { $0.id == profile.id } ? language.text("Edit Tunnel") : language.text("Add Tunnel"))
                    .font(.system(.title2, design: .rounded, weight: .bold))
                Spacer()
            }.padding()
            Divider()
            Form {
                Section {
                    TextField(language.text("Name"), text: $profile.name, prompt: Text(language.text("Office")))
                    HStack {
                        SecureField(language.text("Private key"), text: $profile.privateKey)
                        Button(language.text("Generate")) { replaceKey = true }
                    }
                    if let key = profile.publicKey { KeyRow(key: key) }
                    TextField(language.text("Addresses"), text: $profile.address, prompt: Text(language.text("10.0.0.2/32, fd00::2/128")))
                    TextField(language.text("DNS"), text: $profile.dns, prompt: Text(language.text("Servers and search domains (optional)")))
                    TextField(language.text("Listen port"), text: $profile.listenPort, prompt: Text(language.text("Automatic")))
                    TextField(language.text("MTU"), text: $profile.mtu, prompt: Text(language.text("Automatic")))
                } header: {
                    Label(language.text("Interface"), systemImage: "laptopcomputer").foregroundStyle(.primary, .blue)
                }
                ForEach($profile.peers) { $peer in
                    Section {
                        TextField(language.text("Public key"), text: $peer.publicKey, prompt: Text(language.text("Peer’s base64 key")))
                        SecureField(language.text("Preshared key"), text: $peer.presharedKey, prompt: Text(language.text("Optional")))
                        TextField(language.text("Endpoint"), text: $peer.endpoint, prompt: Text(language.text("192.0.2.1:51820")))
                        TextField(language.text("Allowed IPs"), text: $peer.allowedIPs, prompt: Text(language.text("10.0.0.0/8, fd00::/8")))
                        TextField(language.text("Keepalive"), text: $peer.keepalive, prompt: Text(language.text("Seconds (optional)")))
                    } header: {
                        HStack {
                            Label(language.text("Peer \((profile.peers.firstIndex { $0.id == peer.id } ?? 0) + 1)"),
                                  systemImage: "point.3.connected.trianglepath.dotted")
                                .foregroundStyle(.primary, .purple)
                            Spacer()
                            if profile.peers.count > 1 {
                                Button(language.text("Remove Peer"), role: .destructive) {
                                    profile.peers.removeAll { $0.id == peer.id }
                                }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
                Button(language.text("Add Peer"), systemImage: "plus.circle.fill") { profile.peers.append(Peer()) }
                    .buttonStyle(.borderless).tint(.indigo)
            }.formStyle(.grouped).disabled(saving)
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                #if !EDITOR_ONLY
                Text(language.text(PrivacyPolicyView.summary) + " " + language.text("Saving adds a macOS VPN configuration and stores keys in Keychain."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                #endif
                #if DIRECT_DISTRIBUTION
                if saving {
                    ExtensionApprovalView(activation: store.activation, saving: true)
                } else {
                    editorButtons
                }
                #else
                editorButtons
                #endif
            }.padding()
        }
        .frame(width: 605, height: 615)
        .interactiveDismissDisabled(saving)
        .alert(language.text("Replace the private key?"), isPresented: $replaceKey) {
            Button(language.text("Generate"), role: .destructive) { profile.privateKey = Profile.new().privateKey }
            Button(language.text("Cancel"), role: .cancel) {}
        } message: { Text(language.text("You’ll need to update the public key on the other end of the tunnel.")) }
    }

    private var editorButtons: some View {
        HStack {
            Spacer()
            Button(language.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
            Button(language.text("Save")) {
                guard !saving else { return }
                error = nil
                profile.name = profile.name.trimmed
                saving = true
                Task {
                    defer { saving = false }
                    do {
                        try await store.save(profile)
                        dismiss()
                    } catch is CancellationError {
                        // Only the pending operation ended. Keep the draft in this sheet.
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }.primaryAction().keyboardShortcut(.defaultAction)
        }.disabled(saving)
    }
}

struct KeyRow: View {
    @Environment(\.appLanguage) private var language
    let key: String
    @State private var copied = false
    var body: some View {
        LabeledContent(language.text("Public key")) {
            Text(key).font(.system(.callout, design: .monospaced))
                .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(key)
            Button(copied ? language.text("Copied") : language.text("Copy Public Key"), systemImage: copied ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(key, forType: .string)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).help(language.text("Copy public key"))
            .task(id: copied) {
                if copied { try? await Task.sleep(for: .seconds(2)); copied = false }
            }
        }
    }
}
