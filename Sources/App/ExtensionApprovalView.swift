#if DIRECT_DISTRIBUTION
import ServiceManagement
import SwiftUI

struct ExtensionApprovalView: View {
    @Environment(\.appLanguage) private var language
    @ObservedObject var activation: SystemTunnelActivation
    var saving = false

    var body: some View {
        if activation.phase != .idle {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(activation.phase == .needsApproval
                         ? language.text("Waiting for your approval")
                         : language.text("Activating the network extension…"))
                        .font(.headline)
                }
                if activation.phase == .needsApproval {
                    Text(instructions).fixedSize(horizontal: false, vertical: true)
                    if saving {
                        Text(language.text("Saving continues after approval. Stop waiting to keep editing this draft."))
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack {
                    Button(language.text("Stop Waiting")) { activation.stopWaiting() }
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    if activation.phase == .needsApproval {
                        Button(language.text("Open System Settings…"), action: openSettings)
                            .primaryAction()
                    }
                }
            }
            .padding(12)
            .background(.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        } else if saving {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(language.text("Saving… Check for a VPN permission prompt from macOS."))
            }
        }
    }

    private var instructions: String {
        if #available(macOS 15, *) {
            language.text("In General → Login Items & Extensions, open Peerwerk under Extensions and turn on its network extension.")
        } else {
            language.text("In Privacy & Security, allow the system software from Peerwerk.")
        }
    }

    private func openSettings() {
        if #available(macOS 15, *) {
            SMAppService.openSystemSettingsLoginItems()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.open(url)
        }
    }
}
#endif
