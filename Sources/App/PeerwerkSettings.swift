import ServiceManagement
import SwiftUI

@MainActor
final class PeerwerkDelegate: NSObject, NSApplicationDelegate {
    let preferences = AppPreferences()

    func applicationWillFinishLaunching(_ notification: Notification) {
        preferences.restoreDockPolicy()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Only a login launch should start quietly. Normal launches still show the library.
        if Self.isLoginLaunch(NSAppleEventManager.shared().currentAppleEvent) {
            NSApp.hide(nil)
        }
    }

    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            || event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem)?.booleanValue == true
    }
}

protocol LoginItem {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItem {}

@MainActor
final class AppPreferences: ObservableObject {
    @Published private(set) var loginStatus: SMAppService.Status
    @Published private(set) var dockHidden: Bool
    @Published var problem: String?

    private static let dockKey = "hideDockIcon"
    private let loginItem: LoginItem
    private let defaults: UserDefaults
    private let applyPolicy: @MainActor (NSApplication.ActivationPolicy) -> Bool

    init(loginItem: LoginItem = SMAppService.mainApp, defaults: UserDefaults = .standard,
         applyPolicy: @escaping @MainActor (NSApplication.ActivationPolicy) -> Bool = { NSApp.setActivationPolicy($0) }) {
        self.loginItem = loginItem
        self.defaults = defaults
        self.applyPolicy = applyPolicy
        loginStatus = loginItem.status
        dockHidden = defaults.bool(forKey: Self.dockKey)
    }

    func refreshLoginStatus() {
        loginStatus = loginItem.status
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        defer { refreshLoginStatus() }
        do {
            switch (enabled, loginItem.status) {
            case (true, .notRegistered), (true, .notFound):
                try loginItem.register()
            case (false, .enabled), (false, .requiresApproval):
                try loginItem.unregister()
            default:
                break
            }
        } catch {
            problem = AppLanguage.current.text("Couldn’t change Launch at Login. \(error.localizedDescription)")
        }
    }

    func restoreDockPolicy() {
        if dockHidden && !applyPolicy(.accessory) {
            dockHidden = false
            defaults.removeObject(forKey: Self.dockKey)
            problem = AppLanguage.current.text("Peerwerk couldn’t hide its Dock icon.")
        }
    }

    func setDockHidden(_ hidden: Bool) {
        guard hidden != dockHidden else { return }
        guard applyPolicy(hidden ? .accessory : .regular) else {
            problem = AppLanguage.current.text("macOS couldn’t change Peerwerk’s Dock visibility.")
            return
        }
        dockHidden = hidden
        defaults.set(hidden, forKey: Self.dockKey)
    }
}

extension EnvironmentValues {
    @Entry var appLanguage: AppLanguage = .system
}

struct LanguagePicker: View {
    @Environment(\.appLanguage) private var language
    @Binding var selection: String

    var body: some View {
        Picker(selection: Binding(get: { language.code }, set: { selection = $0 })) {
            Text(language.text("System default")).tag("")
            ForEach(AppLanguage.choices(), id: \.self) { code in
                Text(verbatim: AppLanguage.nativeName(code)).tag(code)
            }
        } label: {
            Label(language.text("Language"), systemImage: "globe")
        }
        .pickerStyle(.menu)
    }
}

struct PeerwerkSettings: View {
    @Binding var selection: String
    @Environment(\.appLanguage) private var language
    @ObservedObject var preferences: AppPreferences
    @ObservedObject var store: TunnelStore

    var body: some View {
        Form {
            Section { LanguagePicker(selection: $selection) }
            Section {
                if preferences.loginStatus == .requiresApproval {
                    LabeledContent(language.text("Launch at Login"), value: language.text("Approval required"))
                    Button(language.text("Open Login Items…")) { SMAppService.openSystemSettingsLoginItems() }
                    Button(language.text("Remove Login Item")) { preferences.setLaunchAtLogin(false) }
                } else {
                    Toggle(isOn: Binding(get: { preferences.loginStatus == .enabled },
                                         set: preferences.setLaunchAtLogin)) {
                        Label(language.text("Launch at Login"), systemImage: "power")
                    }
                }
            } footer: {
                if preferences.loginStatus == .requiresApproval {
                    Text(language.text("macOS needs your approval. Allow Peerwerk in System Settings to launch at login."))
                } else {
                    Text(language.text("Start Peerwerk in the background when you sign in."))
                }
            }
            Section {
                Picker(selection: Binding(get: { store.launchTunnelID }, set: store.setLaunchTunnel)) {
                    Text(language.text("Off")).tag(UUID?.none)
                    if let id = store.launchTunnelID, !store.profiles.contains(where: { $0.id == id }) {
                        Text(store.busy ? language.text("Loading…") : language.text("Unavailable tunnel")).tag(Optional(id))
                    }
                    ForEach(store.profiles) { profile in
                        Text(profile.name).tag(Optional(profile.id))
                    }
                } label: {
                    Label(language.text("Connect on Launch"), systemImage: "network")
                }
                .pickerStyle(.menu)
                .disabled(store.profiles.isEmpty && store.launchTunnelID == nil)
            } footer: {
                if store.profiles.isEmpty && store.launchTunnelID == nil {
                    Text(store.busy ? language.text("Loading tunnels…") : language.text("Add a tunnel in Peerwerk to connect automatically."))
                } else {
                    Text(language.text("Connect once when Peerwerk starts, including at login. An active Peerwerk tunnel stays connected."))
                }
            }
            Section {
                Toggle(isOn: Binding(get: { store.reconnectOnDrop }, set: store.setReconnectOnDrop)) {
                    Label(language.text("Reconnect on Drop"), systemImage: "arrow.triangle.2.circlepath")
                }
            } footer: {
                Text(language.text("While Peerwerk is running, retry a dropped tunnel up to five times. Disconnecting manually stops retries."))
            }
            Section {
                Toggle(isOn: Binding(get: { store.recoverPeers }, set: store.setRecoverPeers)) {
                    Label(language.text("Recover Unreachable Peers"), systemImage: "antenna.radiowaves.left.and.right")
                }
            } footer: {
                Text(language.text("While Peerwerk runs, send WireGuard handshakes to idle peers. If a peer stops responding, refresh its endpoint and retry."))
            }
            Section {
                Toggle(isOn: Binding(get: { preferences.dockHidden }, set: preferences.setDockHidden)) {
                    Label(language.text("Hide Dock Icon"), systemImage: "dock.rectangle")
                }
            } footer: {
                Text(language.text("Use the shield in the menu bar to open Peerwerk, manage tunnels or return to Settings."))
            }
        }
        .navigationTitle(language.text("Peerwerk Settings"))
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { preferences.refreshLoginStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            preferences.refreshLoginStatus()
        }
        .alert(language.text("Peerwerk Settings"), isPresented: Binding(get: { preferences.problem != nil }, set: {
            if !$0 { preferences.problem = nil }
        })) {
            Button(language.text("OK")) {}
        } message: { Text(preferences.problem ?? "") }
    }
}
