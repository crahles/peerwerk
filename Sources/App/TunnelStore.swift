import SwiftUI
import NetworkExtension
import Combine
#if DIRECT_DISTRIBUTION
import SystemExtensions
#endif

@MainActor
final class TunnelStore: ObservableObject {
    @Published private(set) var profiles: [Profile] = []
    @Published var selection: UUID? { didSet { if oldValue != selection { traffic = nil } } }
    @Published var problem: String?
    @Published private(set) var busy = false
    @Published private(set) var traffic: Traffic?
    @Published private(set) var launchTunnelID: UUID?
    @Published private(set) var reconnectOnDrop: Bool
    @Published private(set) var recoverPeers: Bool
    @Published private(set) var unreachableTunnels = Set<UUID>()
    private static let recoverKey = "recoverPeers"
    private var peerChecks: [UUID: Task<Void, Never>] = [:]
    @Published private var reconnect = ReconnectPolicy()
    var pendingReconnect: UUID? { reconnect.pending }
    private static let reconnectKey = "reconnectOnDrop"
    private var disconnectTasks: [UUID: Task<Void, Never>] = [:]
    private static let launchKey = "launchTunnelID"
    private let defaults: UserDefaults
    private var pendingLaunchID: UUID?
    private var managers: [UUID: NETunnelProviderManager] = [:]
    private var subscriptions = Set<AnyCancellable>()
    #if DIRECT_DISTRIBUTION
    let activation = SystemTunnelActivation { OSSystemExtensionManager.shared.submitRequest($0) }
    private var providerID: String { (Bundle.main.bundleIdentifier ?? "") + ".SystemTunnel" }
    #else
    private var providerID: String { (Bundle.main.bundleIdentifier ?? "") + ".Tunnel" }
    #endif
    var selected: Profile? { profiles.first { $0.id == selection } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reconnectOnDrop = defaults.bool(forKey: Self.reconnectKey)
        recoverPeers = defaults.bool(forKey: Self.recoverKey)
        launchTunnelID = defaults.string(forKey: Self.launchKey).flatMap(UUID.init(uuidString:))
        pendingLaunchID = launchTunnelID
        #if !EDITOR_ONLY
        // The menu outlives the main window, so observe macOS at the store level.
        NotificationCenter.default.publisher(for: .NEVPNStatusDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateStatus($0) }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .NEVPNConfigurationChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in Task { await self?.refresh() } }
            .store(in: &subscriptions)
        Task { await refresh() }
        #endif
    }

    func status(_ id: UUID) -> NEVPNStatus {
        // A scheduled retry offers Cancel and blocks edits, like a connection in progress.
        if pendingReconnect == id { return .connecting }
        return managers[id]?.connection.status ?? .disconnected
    }

    func statusLabel(_ id: UUID) -> String.LocalizationValue {
        if unreachableTunnels.contains(id) { return "Peer unreachable" }
        if pendingReconnect == id { return "Reconnect pending" }
        return status(id).label
    }

    func setReconnectOnDrop(_ enabled: Bool) {
        guard reconnectOnDrop != enabled else { return }
        reconnectOnDrop = enabled
        defaults.set(enabled, forKey: Self.reconnectKey)
        if enabled {
            observeConnections()
        } else {
            if let pendingReconnect { endSession(pendingReconnect) }
            reconnect = ReconnectPolicy()
        }
    }

    func setRecoverPeers(_ enabled: Bool) {
        recoverPeers = enabled
        defaults.set(enabled, forKey: Self.recoverKey)
        updatePeerChecks()
    }

    // Run independently of the selected profile and the main window's traffic view.
    private func updatePeerChecks() {
        let active = Set(profiles.map(\.id).filter { recoverPeers && status($0) == .connected })
        for id in peerChecks.keys where !active.contains(id) {
            peerChecks.removeValue(forKey: id)?.cancel()
            unreachableTunnels.remove(id)
        }
        for id in active where peerChecks[id] == nil {
            peerChecks[id] = Task { [weak self] in
                while !Task.isCancelled, let session = self?.managers[id]?.connection as? NETunnelProviderSession,
                      session.status == .connected {
                    try? session.sendProviderMessage(PeerHealth.request) { [weak self] data in
                        Task { @MainActor in
                            guard let self, self.recoverPeers, let flag = data?.first,
                                  self.managers[id]?.connection === session, session.status == .connected else { return }
                            let unreachable = flag == 1
                            guard self.unreachableTunnels.contains(id) != unreachable else { return }
                            if unreachable { self.unreachableTunnels.insert(id) }
                            else { self.unreachableTunnels.remove(id) }
                        }
                    }
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
                self?.peerChecks[id] = nil
                self?.unreachableTunnels.remove(id)
            }
        }
    }

    func setLaunchTunnel(_ id: UUID?) {
        guard id != launchTunnelID else { return }
        pendingLaunchID = nil
        launchTunnelID = id
        if let id {
            defaults.set(id.uuidString, forKey: Self.launchKey)
        } else {
            defaults.removeObject(forKey: Self.launchKey)
        }
    }

    // Consume the startup request even if loading failed. A later refresh must
    // never reconnect after a manual disconnect or an unrelated settings change.
    func takeLaunchTarget(statuses: [UUID: NEVPNStatus]?) -> UUID? {
        defer { pendingLaunchID = nil }
        guard let statuses, let id = launchTunnelID else { return nil }
        guard statuses[id] != nil else {
            setLaunchTunnel(nil)
            return nil
        }
        guard pendingLaunchID == id, profiles.contains(where: { $0.id == id }),
              statuses.values.allSatisfy(\.isIdle) else { return nil }
        return id
    }

    private func refresh() async {
        #if !EDITOR_ONLY
        guard !busy else { return }
        busy = true
        var target: UUID?
        do {
            let saved = try await NETunnelProviderManager.loadAllFromPreferences()
            var loaded: [Profile] = []
            var connections: [UUID: NETunnelProviderManager] = [:]
            for manager in saved {
                guard let proto = manager.protocolConfiguration as? NETunnelProviderProtocol,
                      proto.providerBundleIdentifier == providerID,
                      let rawID = proto.providerConfiguration?["id"] as? String,
                      let id = UUID(uuidString: rawID) else { continue }
                // A temporarily unreadable Keychain item is not a deleted tunnel.
                connections[id] = manager
                do {
                    guard let ref = proto.providerConfiguration?["reference"] as? String else {
                        throw ProfileError("The Keychain reference is missing.")
                    }
                    let profile = try Profile.parse(Vault.load(ref), name: manager.localizedDescription ?? "Tunnel", id: id)
                    loaded.append(profile)
                } catch { problem = AppLanguage.current.text("A saved tunnel could not be opened. \(error.localizedDescription)") }
            }
            managers = connections
            profiles = loaded.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            observeConnections()
            if selected == nil { selection = profiles.first?.id }
            target = takeLaunchTarget(statuses: managers.mapValues { $0.connection.status })
        } catch {
            target = takeLaunchTarget(statuses: nil)
            problem = error.localizedDescription
        }
        busy = false
        if let id = target {
            selection = id
            await perform(.connect, on: id, atLaunch: true)
        }
        #endif
    }

    func save(_ profile: Profile) async throws {
        guard !busy, status(profile.id).isIdle else {
            throw ProfileError("Wait for the tunnel to disconnect before saving.")
        }
        guard !profiles.contains(where: {
            $0.id != profile.id && $0.name.localizedCaseInsensitiveCompare(profile.name) == .orderedSame
        }) else { throw ProfileError("A tunnel with that name already exists.") }
        busy = true
        defer { busy = false }
        let config = try profile.configuration()
        endSession(profile.id)
        #if !EDITOR_ONLY
        #if DIRECT_DISTRIBUTION
        try await activation.activate(providerID)
        guard status(profile.id).isIdle else {
            throw ProfileError("Wait for the tunnel to disconnect before saving.")
        }
        #endif
        let manager = managers[profile.id] ?? NETunnelProviderManager()
        let oldProtocol = manager.protocolConfiguration as? NETunnelProviderProtocol
        let oldName = manager.localizedDescription
        let oldEnabled = manager.isEnabled
        let reference = try Vault.store(config)
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = providerID
        proto.serverAddress = "Peerwerk"
        proto.providerConfiguration = ["id": profile.id.uuidString, "reference": reference]
        manager.protocolConfiguration = proto
        manager.localizedDescription = profile.name
        manager.isEnabled = true
        do {
            try await manager.saveToPreferences()
        } catch {
            manager.protocolConfiguration = oldProtocol
            manager.localizedDescription = oldName
            manager.isEnabled = oldEnabled
            try Vault.delete(reference)
            throw error
        }
        managers[profile.id] = manager
        if let oldRef = oldProtocol?.providerConfiguration?["reference"] as? String {
            do { try Vault.delete(oldRef) } catch { problem = error.localizedDescription }
        }
        do { try await manager.loadFromPreferences() } catch { problem = error.localizedDescription }
        #endif
        profiles.removeAll { $0.id == profile.id }
        profiles.append(profile)
        profiles.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        selection = profile.id
    }

    func remove(_ id: UUID) async {
        guard !busy, status(id).isIdle else { return }
        endSession(id)
        busy = true
        defer { busy = false }
        if let manager = managers[id] {
            let proto = manager.protocolConfiguration as? NETunnelProviderProtocol
            do { try await manager.removeFromPreferences() } catch { problem = error.localizedDescription; return }
            if let ref = proto?.providerConfiguration?["reference"] as? String {
                do { try Vault.delete(ref) } catch { problem = error.localizedDescription }
            }
            managers[id] = nil
        }
        profiles.removeAll { $0.id == id }
        if launchTunnelID == id { setLaunchTunnel(nil) }
        if selection == id { selection = profiles.first?.id }
    }

    func perform(_ action: TunnelAction, on id: UUID, atLaunch: Bool = false) async {
        // A menu can stay open while macOS changes state. Never reverse the user's intent.
        if action == .cancel, pendingReconnect == id {
            endSession(id)
            return
        }
        guard !busy, let manager = managers[id], action == manager.connection.status.action else { return }
        endSession(id)
        busy = true
        defer { busy = false }
        switch action {
        case .disconnect, .cancel:
            manager.connection.stopVPNTunnel()
        case .connect:
            if let pendingReconnect { endSession(pendingReconnect) }
            func canStart() -> Bool {
                manager.connection.status.isIdle && (!atLaunch ||
                    (launchTunnelID == id && managers.values.allSatisfy { $0.connection.status.isIdle }))
            }
            do {
                #if DIRECT_DISTRIBUTION
                try await activation.activate(providerID)
                #endif
                try await manager.loadFromPreferences()
                guard canStart() else { return }
                if !manager.isEnabled {
                    manager.isEnabled = true
                    try await manager.saveToPreferences()
                    try await manager.loadFromPreferences()
                }
                guard canStart() else { return }
                try start(manager)
            } catch is CancellationError {
                return
            } catch { problem = error.localizedDescription }
        }
    }

    private func start(_ manager: NETunnelProviderManager) throws {
        #if DIRECT_DISTRIBUTION
        // The system extension runs outside the user's Keychain context. Pass
        // the profile to NetworkExtension only for this start, never in preferences.
        guard let session = manager.connection as? NETunnelProviderSession,
              let proto = manager.protocolConfiguration as? NETunnelProviderProtocol,
              proto.providerBundleIdentifier == providerID,
              let ref = proto.providerConfiguration?["reference"] as? String else {
            throw ProfileError("The Keychain reference is missing.")
        }
        try session.startTunnel(options: try TunnelStart.options(reference: ref, configuration: Vault.load(ref)))
        #else
        try manager.connection.startVPNTunnel()
        #endif
    }

    private func updateStatus(_ notification: Notification) {
        guard let connection = notification.object as? NEVPNConnection,
              let id = managers.first(where: { $0.value.connection === connection })?.key else { return }
        objectWillChange.send()
        observeConnections()
        if connection.status == .disconnected {
            checkDisconnect(id, connection: connection)
        }
        pollTraffic()
    }

    private func endSession(_ id: UUID) {
        disconnectTasks.removeValue(forKey: id)?.cancel()
        reconnect.stop(id)
    }

    private func observeConnections() {
        updatePeerChecks()
        let statuses = managers.mapValues { $0.connection.status }
        for id in disconnectTasks.keys where statuses[id] != .disconnected {
            disconnectTasks.removeValue(forKey: id)?.cancel()
        }
        guard reconnectOnDrop else { return }
        let eligible = Set(profiles.map(\.id).filter { managers[$0]?.isEnabled == true })
        let previous = pendingReconnect
        reconnect.observe(statuses, eligible: eligible)
        if let previous, pendingReconnect != previous {
            disconnectTasks.removeValue(forKey: previous)?.cancel()
        }
    }

    private func checkDisconnect(_ id: UUID, connection: NEVPNConnection) {
        guard disconnectTasks[id] == nil else { return }
        disconnectTasks[id] = Task { [weak self] in
            let error: Error? = await withCheckedContinuation { continuation in
                connection.fetchLastDisconnectError { continuation.resume(returning: $0) }
            }
            guard !Task.isCancelled, let self else { return }
            self.disconnectTasks[id] = nil
            self.scheduleReconnect(id, after: error)
        }
    }

    private func canReconnect(_ id: UUID) -> Bool {
        reconnectOnDrop && managers[id]?.isEnabled == true &&
            managers[id]?.connection.status == .disconnected &&
            profiles.contains { $0.id == id } &&
            managers.values.allSatisfy { $0.connection.status.isIdle }
    }

    private func scheduleReconnect(_ id: UUID, after error: Error?) {
        guard canReconnect(id), let delay = reconnect.schedule(id, after: error) else {
            endSession(id)
            if let error { problem = error.localizedDescription }
            return
        }
        disconnectTasks[id] = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                while self?.busy == true { try await Task.sleep(for: .milliseconds(250)) }
            } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.disconnectTasks[id] = nil
            guard self.reconnect.takePending(id), self.canReconnect(id), let manager = self.managers[id] else {
                self.endSession(id)
                return
            }
            do {
                #if DIRECT_DISTRIBUTION
                try await self.activation.activate(self.providerID)
                guard self.canReconnect(id), !Task.isCancelled else { return }
                #endif
                try self.start(manager)
            } catch is CancellationError {
                self.endSession(id)
            } catch {
                self.scheduleReconnect(id, after: error)
            }
        }
    }

    func pollTraffic() {
        guard let id = selection, let session = managers[id]?.connection as? NETunnelProviderSession,
              session.status == .connected else { traffic = nil; return }
        do {
            try session.sendProviderMessage(Traffic.request) { data in
                Task { @MainActor in
                    guard self.selection == id, self.status(id) == .connected else { return }
                    self.traffic = data.flatMap { try? JSONDecoder().decode(Traffic.self, from: $0) }
                }
            }
        } catch { traffic = nil }
    }
}

extension NEVPNStatus {
    var isIdle: Bool { self == .invalid || self == .disconnected }

    var label: String.LocalizationValue {
        switch self {
        case .connected: "Connected"
        case .connecting: "Connecting…"
        case .disconnecting: "Disconnecting…"
        case .reasserting: "Reconnecting…"
        case .disconnected: "Disconnected"
        default: "Unavailable"
        }
    }
    var tint: Color {
        switch self {
        case .connected: .green
        case .connecting, .disconnecting, .reasserting: .orange
        default: .secondary
        }
    }
}
