import SwiftUI
import NetworkExtension

struct Details: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var store: TunnelStore
    let profile: Profile
    private var status: NEVPNStatus { store.status(profile.id) }
    private var warning: Bool { store.unreachableTunnels.contains(profile.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 0) {
                    #if EDITOR_ONLY
                    Landscape().frame(height: 126)
                    Label(language.text("Editor only · Export this tunnel before quitting to keep it."), systemImage: "info.circle")
                        .foregroundStyle(.secondary).padding(14).frame(maxWidth: .infinity)
                    #else
                    Landscape(status: status).frame(height: 136)
                    connection
                    #endif
                }.panel()
                section("Interface", symbol: "laptopcomputer", color: .blue) {
                    if let key = profile.publicKey { KeyRow(key: key) }
                    row("Addresses", profile.address)
                    row("DNS", profile.dns.isEmpty ? language.text("System default") : profile.dns)
                    row("Listen port", profile.listenPort.isEmpty ? language.text("Automatic") : profile.listenPort)
                    row("MTU", profile.mtu.isEmpty ? language.text("Automatic") : profile.mtu)
                }
                ForEach(Array(profile.peers.enumerated()), id: \.element.id) { index, peer in
                    section("Peer \(index + 1)", symbol: "point.3.connected.trianglepath.dotted", color: .purple) {
                        KeyRow(key: peer.publicKey)
                        row("Endpoint", peer.endpoint.isEmpty ? language.text("Learn from peer") : peer.endpoint)
                        row("Allowed IPs", peer.allowedIPs)
                        if !peer.presharedKey.isEmpty { row("Preshared key", language.text("Configured")) }
                        if !peer.keepalive.isEmpty && peer.keepalive != "0" { row("Keepalive", peer.keepalive + " s") }
                    }
                }
                #if !EDITOR_ONLY
                Text(language.text("Traffic follows the allowed IPs above. The tunnel can stay connected after you quit Peerwerk."))
                    .font(.callout).foregroundStyle(.secondary)
                #endif
            }
            .frame(maxWidth: 820)
            .padding(.horizontal, 24).padding(.vertical, 20)
            .frame(maxWidth: .infinity)
        }
        .task(id: profile.id) {
            #if !EDITOR_ONLY
            while !Task.isCancelled {
                store.pollTraffic()
                try? await Task.sleep(for: .seconds(3))
            }
            #endif
        }
    }

    private var connection: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: warning ? "exclamationmark.triangle.fill" : (status == .connected ? "lock.shield.fill" : "shield"))
                    .font(.title2).foregroundStyle(warning ? Color.orange : status.tint)
                    .frame(width: 40, height: 40)
                    .background((warning ? Color.orange : status.tint).opacity(0.12), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text(store.statusLabel(profile.id)))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    if warning {
                        Text(language.text("Retrying the WireGuard handshake…")).foregroundStyle(.secondary)
                    } else if status == .connected {
                        if let date = store.traffic?.handshake {
                            HStack(spacing: 4) {
                                Text(language.text("Latest handshake"))
                                Text(date, style: .relative)
                            }.foregroundStyle(.secondary)
                        } else {
                            Text(language.text("Waiting for a handshake")).foregroundStyle(.secondary)
                        }
                    } else {
                        Text(profile.peers.count == 1 ? language.text("1 peer") : language.text("\(profile.peers.count) peers"))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                let action = status.action
                Button {
                    if let action { Task { await store.perform(action, on: profile.id) } }
                } label: {
                    Label(language.text(action?.title ?? status.label), systemImage: "power").padding(.horizontal, 5)
                }
                .primaryAction().controlSize(.large)
                .disabled(store.busy || action == nil)
            }
            if status == .connected, let traffic = store.traffic {
                Divider()
                HStack(spacing: 28) {
                    Label(language.text("\(bytes(traffic.received)) received"), systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(.primary, .teal)
                    Label(language.text("\(bytes(traffic.sent)) sent"), systemImage: "arrow.up.circle.fill")
                        .foregroundStyle(.primary, .indigo)
                    Spacer()
                }.monospacedDigit()
            }
        }.padding(16)
    }

    private func section<Content: View>(_ title: String.LocalizationValue, symbol: String, color: Color,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(language.text(title), systemImage: symbol)
                .font(.system(.headline, design: .rounded, weight: .semibold))
                .foregroundStyle(.primary, color)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                content()
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Divider().opacity(0.55) }
            }
            .labeledContentStyle(DetailFieldStyle())
            .padding(.horizontal, 16)
            .panel()
        }
    }

    private func row(_ title: String.LocalizationValue, _ value: String) -> some View {
        LabeledContent(language.text(title)) { Text(value).multilineTextAlignment(.trailing).textSelection(.enabled) }
    }

    private func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .file)
    }
}

private struct DetailFieldStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.label.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 10)
            configuration.content
                .foregroundStyle(.primary.opacity(0.82))
        }
        .frame(maxWidth: .infinity)
    }
}

private extension View {
    func panel() -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return background(Color(nsColor: .controlBackgroundColor))
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.09)) }
    }
}
