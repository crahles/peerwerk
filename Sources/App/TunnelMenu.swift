import NetworkExtension
import SwiftUI

enum TunnelAction {
    case connect, disconnect, cancel

    var title: String.LocalizationValue {
        switch self {
        case .connect: "Connect"
        case .disconnect: "Disconnect"
        case .cancel: "Cancel"
        }
    }
}

extension NEVPNStatus {
    var action: TunnelAction? {
        switch self {
        case .invalid, .disconnected: .connect
        case .connecting: .cancel
        case .connected, .reasserting: .disconnect
        case .disconnecting: nil
        @unknown default: nil
        }
    }

    func menuTitle(for name: String, language: AppLanguage = .current) -> String {
        switch self {
        case .connecting: language.text("Cancel connection to \(name)")
        case .reasserting: language.text("Disconnect \(name) (reconnecting)")
        case .disconnecting: language.text("Disconnecting \(name)…")
        case .connected: language.text("Disconnect \(name)")
        case .disconnected, .invalid: language.text("Connect \(name)")
        @unknown default: name
        }
    }
}

enum TunnelIndicator {
    case inactive, changing, connected

    init(statuses: [NEVPNStatus]) {
        if statuses.contains(.connected) { self = .connected }
        else if statuses.contains(where: { !$0.isIdle }) { self = .changing }
        else { self = .inactive }
    }

    var symbol: String {
        switch self {
        case .inactive: "shield"
        case .changing: "arrow.triangle.2.circlepath"
        case .connected: "lock.shield.fill"
        }
    }

    var title: String.LocalizationValue {
        switch self {
        case .inactive: "Disconnected"
        case .changing: "Connection changing"
        case .connected: "Connected"
        }
    }
}

struct TunnelMenu: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var store: TunnelStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        #if DIRECT_DISTRIBUTION
        ExtensionMenuAction(activation: store.activation, showWindow: showWindow)
        #endif
        if store.problem != nil {
            Button(language.text("View Tunnel Error…"), systemImage: "exclamationmark.triangle", action: showWindow)
            Divider()
        }
        if store.profiles.isEmpty {
            Text(store.busy ? language.text("Loading tunnels…") : language.text("No tunnels yet"))
        } else {
            ForEach(store.profiles) { profile in
                let status = store.status(profile.id)
                let action = status.action
                if store.unreachableTunnels.contains(profile.id) {
                    Label(language.text("Peer unreachable · \(profile.name)"), systemImage: "exclamationmark.triangle")
                }
                let title = store.pendingReconnect == profile.id
                    ? language.text("Cancel reconnect to \(profile.name)") : status.menuTitle(for: profile.name, language: language)
                Button(title, systemImage: TunnelIndicator(statuses: [status]).symbol) {
                    guard let action else { return }
                    Task {
                        await store.perform(action, on: profile.id)
                        if store.problem != nil { showWindow() }
                    }
                }
                .disabled(store.busy || action == nil)
            }
        }
        Divider()
        Button(language.text("Open Peerwerk"), systemImage: "macwindow", action: showWindow)
        Button(language.text("Settings…"), systemImage: "gearshape") {
            NSApplication.shared.activate()
            openSettings()
        }
        .keyboardShortcut(",")
        Divider()
        Button(language.text("Quit Peerwerk")) { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func showWindow() {
        openWindow(id: "main")
        NSApplication.shared.activate()
    }
}

#if DIRECT_DISTRIBUTION
private struct ExtensionMenuAction: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var activation: SystemTunnelActivation
    let showWindow: () -> Void

    var body: some View {
        if activation.phase != .idle {
            Button(language.text("View Network Extension Request…"), systemImage: "lock.shield", action: showWindow)
            Divider()
        }
    }
}
#endif
