import SwiftUI

struct Welcome: View {
    @Environment(\.appLanguage) private var language
    let isEmpty: Bool
    @Binding var draft: Profile?
    @Binding var showingPrivacy: Bool
    @EnvironmentObject private var store: TunnelStore

    var body: some View {
        GeometryReader { frame in
            ScrollView {
                VStack(spacing: 0) {
                    Landscape()
                        .frame(height: min(250, max(135, frame.size.height * 0.39)))
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(.primary.opacity(0.08))
                        }
                    Text(isEmpty ? language.text("Add your first tunnel") : language.text("Select a tunnel"))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .padding(.top, 25)
                    Text(isEmpty ? language.text("Import a WireGuard .conf file or start with a new key pair.") :
                            language.text("Choose a tunnel in the sidebar or add a new one."))
                        .font(.title3).foregroundStyle(.secondary).padding(.top, 6)
                    HStack(spacing: 12) {
                        Button { draft = store.openFile() } label: {
                            Label(language.text("Import Configuration…"), systemImage: "square.and.arrow.down")
                                .padding(.horizontal, 4)
                        }.primaryAction()
                        Button(language.text("New Tunnel…"), systemImage: "plus") { draft = .new() }
                            .secondaryAction()
                    }
                    .controlSize(.large).padding(.top, 22)
                    #if EDITOR_ONLY
                    Label(language.text("Editor only · Export your tunnels before quitting to keep them."), systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary).padding(.top, 18)
                    #endif
                    Text(language.text(PrivacyPolicyView.summary)).font(.callout).foregroundStyle(.secondary)
                        .frame(maxWidth: 405).padding(.top, 26)
                    Button(language.text("Privacy Policy")) { showingPrivacy = true }
                        .buttonStyle(.link).font(.callout).padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 790)
                .padding(.horizontal, 32).padding(.vertical, 22)
                .frame(maxWidth: .infinity, minHeight: frame.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension View {
    @ViewBuilder func primaryAction() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { buttonStyle(.glassProminent) }
        else { buttonStyle(.borderedProminent) }
        #else
        buttonStyle(.borderedProminent)
        #endif
    }

    @ViewBuilder func secondaryAction() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { buttonStyle(.glass) }
        else { buttonStyle(.bordered) }
        #else
        buttonStyle(.bordered)
        #endif
    }
}

struct TunnelBadge: View {
    let profile: Profile
    var selected = false

    var body: some View {
        let colors: [Color] = [.blue, .indigo, .teal, .purple, .pink, .orange]
        let tint = colors[Int(profile.id.uuid.0) % colors.count]
        Image(systemName: "point.3.connected.trianglepath.dotted")
            .font(.headline).symbolRenderingMode(.monochrome).foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(selected ? 0.55 : 0.12)) }
            .accessibilityHidden(true)
    }
}
