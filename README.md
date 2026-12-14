# Peerwerk

A native macOS app for managing your own WireGuard tunnels. Import a configuration, connect from the menu bar, and see when your peers last responded. Peerwerk uses SwiftUI, Apple’s Network Extension framework and WireGuardKit with wireguard-go. It runs on macOS 14 or later and includes English and German.

**[Download Peerwerk for macOS](https://github.com/crahles/peerwerk/releases/latest)** · The signed and notarized app runs on Apple silicon and Intel Macs with macOS 14 or later. Bring your own WireGuard configuration. Peerwerk provides no servers, accounts or subscription.

## Install Peerwerk

1. Download the file ending in `-macOS.zip` from the [latest release](https://github.com/crahles/peerwerk/releases/latest). To check the download, save the matching `.sha256` file in the same folder and run `shasum -a 256 -c <checksum-file>` there, replacing `<checksum-file>` with its filename.
2. Extract the ZIP, move **Peerwerk.app** to **Applications** and open it. No developer account or build tools are required.
3. Press **⌘O** to import a WireGuard configuration. Review the settings and click **Save**. Approve Peerwerk’s network extension and the macOS VPN configuration when prompted. If you dismiss the extension prompt, choose **Open System Settings** in the editor.
4. Choose **Connect** in Peerwerk or from its menu bar shield. Check for a recent handshake after sending traffic through the tunnel.

## Build from source

| What you want to do | What you need | Start here |
| --- | --- | --- |
| Create, import, edit and export profiles locally | Xcode 16 or newer | [Standalone editor](#try-the-editor) |
| Connect a real tunnel and use the menu bar | Xcode, Go 1.27.5, an Apple development team and compatible profiles | [VPN app](#run-the-vpn-app) |
| Run Swift tests without installing a VPN | Xcode and Swift Package Manager | [Build and test](#build-and-test) |

## Get the source

```sh
git clone https://github.com/crahles/peerwerk.git
cd peerwerk
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

Run the build commands below from the repository root. No Homebrew utilities, separate WireGuard installation or privileged helper are required at runtime.

## Privacy and security

- The VPN app saves configurations in the device-only Keychain. The development app extension shares the Keychain group. For direct distribution, the app reads the selected configuration and passes it to the system extension through NetworkExtension at each start. macOS stores the tunnel name, identifier and a reference. Removing a tunnel in Peerwerk removes its saved configuration. Source files and exports remain on disk until you delete them.
- Private keys and preshared keys appear in plaintext in exported files. Keep them out of source control, bug reports, screenshots and shared folders. If a key leaks, replace it and update the peer.
- No analytics, app accounts or remote diagnostics. Your peers and DNS servers can observe the traffic you route through them. Optional recovery sends WireGuard handshakes to known endpoints.
- **There is no kill switch.** Review allowed IPs, DNS and both address families. Traffic may use the normal network during an outage.

## Choose a language

Open **Settings → Language** (**Einstellungen → Sprache**) and choose **English** or **Deutsch**. Peerwerk updates immediately and remembers your choice. The standalone editor has its own language setting. Choose **System default** (**Systemstandard**) to follow the language macOS uses for that app, including any [per-app language preference](https://support.apple.com/guide/mac-help/change-the-system-language-mh26684/mac). Standard macOS menus and system dialogs follow macOS.

## Use the menu bar

Click the **shield** in the macOS menu bar and choose **Connect** or **Disconnect** beside a saved tunnel’s name. You can cancel a connection in progress. The shield fills with a lock when any Peerwerk tunnel is connected. Arrows indicate a transition when no tunnel is connected yet.

Closing the main window keeps the menu available. Choose **Open Peerwerk** to bring back the window or add your first tunnel. **Quit Peerwerk** removes the menu bar icon and can leave an active VPN running. Disconnect first if you want to stop the tunnel too. The standalone editor has no VPN menu.

## Choose startup, reconnection and Dock behavior

Open **Settings** from the menu bar shield, click the gear in the main window or press **⌘,**. The following options are independent and off by default.

- **Launch at Login** asks macOS to start the signed app in the background when you sign in. If macOS requests approval, use **Open Login Items** in Peerwerk Settings. You can also remove the pending login item there.
- **Connect on Launch** lets you choose a saved tunnel. Peerwerk tries to connect once the next time it starts. Enable **Launch at Login** too for automatic connections at sign-in. Peerwerk skips the attempt if a Peerwerk tunnel is active or changing state. Reopening the window after a manual disconnect leaves you disconnected. Renaming the chosen tunnel keeps the selection. Deleting it resets the picker to **Off**.
- **Reconnect on Drop** retries the same tunnel when macOS reports a temporary error after a connection was established. Peerwerk waits 3, 10, 30, 60 and 120 seconds between attempts. A minute of stable connection resets the limit. Use **Cancel** in the tunnel window or **Cancel reconnect** in the menu bar to stop a pending retry. Manual disconnects, switching tunnels and turning the option off also stop retries.
- **Recover Unreachable Peers** checks peers while macOS still reports a connected tunnel. It can send WireGuard handshakes even when you are idle. A warning appears in the menu bar and tunnel details if a peer fails to respond. Recovery leaves the other peers and tunnel routes in place.
- **Hide Dock Icon** keeps Peerwerk in the menu bar and removes it from the Dock and app switcher. To restore the icon, open **Settings** from the shield and switch it off. This choice persists across launches.

Both recovery options work while Peerwerk runs, including with the window closed. A failed initial VPN start or a clean stop won't trigger a tunnel restart. Traffic can leave the VPN during an outage.

### How peer recovery works

Peerwerk checks the provider every 15 seconds. A peer needs a configured or learned endpoint. When there is no handshake yet, or after about 150 seconds without a reply, Peerwerk requests a [WireGuard handshake](https://www.wireguard.com/protocol/). After 90 more seconds without authenticated traffic or a new handshake, Peerwerk retries that peer and refreshes its configured endpoint, including DNS resolution for hostnames. Further attempts wait 2, 4, 8 and then 10 minutes each. A reply clears the warning. No public ping service or extra server is used.

This checks communication with the peer. An application or destination behind a responding peer can still be offline. Quit Peerwerk or disable the option to stop scheduling new checks.

## Try the editor

```sh
Scripts/editor.sh
open "dist/Peerwerk Editor.app"
```

The editor is signed locally for use on the build Mac. This sandboxed local build needs no developer account. It keeps profiles in memory and has no VPN capability. Export before quitting to keep a profile.

- Press **⌘O** to review and import a UTF-8 WireGuard `.conf` file up to 256 KiB. Saving leaves the source file unchanged.
- Press **⌘N** to generate a fresh X25519 key pair. Give the public key to the remote administrator. Enter the assigned local addresses, peer public key, endpoint and allowed IPs.
- Add more peers as needed. An empty endpoint relies on the peer initiating the connection.
- Click **Edit** to modify a profile. Use **More → Export Configuration** to write a plaintext file containing the private and preshared keys. Store it privately. Use **More → Remove Tunnel** to delete a profile.

Supported interface settings include PrivateKey, Address, DNS servers and search domains, ListenPort and MTU. Peer settings include PublicKey, PresharedKey, Endpoint, AllowedIPs and PersistentKeepalive. Network entries accept IPv4 and IPv6. Bracket IPv6 endpoints, for example `[2001:db8::1]:51820`. Export normalizes formatting and discards comments. Unknown settings, including shell hooks, SaveConfig and custom routing tables, fail validation.

## Run the VPN app

Use full Xcode and the Go version in [`.tool-versions`](.tool-versions). The release toolchain was tested with Xcode 27.3 and Go 1.27.5. If you use mise, run `mise install` from the repository root first. The first preparation needs network access. Copy the example signing settings once and replace the placeholders in the ignored local file before opening Xcode.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
Scripts/prepare.sh
cp -n Config/Signing.example.xcconfig Config/Local.xcconfig
open -e Config/Local.xcconfig
# After saving your changes
open Peerwerk.xcodeproj
```

The preparation script downloads the pinned source into `.deps`, verifies it with the local compatibility and peer recovery patches applied, and builds the Go library for Apple silicon and Intel. With mise you can also use `mise exec -- Scripts/prepare.sh`. Rerun after changing the backend, dependencies or patches. A SwiftPM build alone produces the editor.

1. Set `DEVELOPMENT_TEAM` and a unique `PEERWERK_ID` in `Config/Local.xcconfig`. Both targets inherit these settings. Keep personal identifiers, credentials and signing files out of the committed project.
2. Automatic signing is enabled. With a team selected and the required account permissions, Xcode can create provisioning profiles for the base ID and its `.Tunnel` extension. Both targets require App Sandbox, Network Extensions → Packet Tunnel and Keychain Sharing with the same `$(AppIdentifierPrefix)$(PEERWERK_ID).profiles` group. Keep the existing entitlements.
3. Run **Peerwerk** on **My Mac** using an Apple Development identity. Review the privacy disclosure, import a test profile and approve macOS’s VPN configuration prompt on save. Click **Connect**. Generate traffic to a destination in AllowedIPs and check for a recent handshake. **Connected** reflects the OS tunnel state and does not prove a peer is reachable.
4. Click **Disconnect** before editing or removing a tunnel. Active connections can continue after quitting the app. You can also disconnect in System Settings → VPN.

Only profiles created by this app are managed. Profiles from another app or CLI need an explicit file import. On-demand rules, QR codes, archive import and separate per-peer live metrics are deferred.

After Xcode creates the profiles, run `Scripts/development.sh` to build and verify `dist/Peerwerk.app` on your registered Mac. The script packages an Apple Development build for local use.

## Direct distribution

The `PeerwerkDirect` scheme embeds a system extension for [Developer ID distribution](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment). The regular `Peerwerk` scheme keeps its packet tunnel app extension for development and Mac App Store builds. Both use the same host bundle ID. Install one variant at a time. The variants use different provider IDs and do not automatically migrate tunnels. Keep a secure backup before switching.

### Build a notarized ZIP

1. Configure signing as described above. Use an existing [Apple Developer Program membership](https://developer.apple.com/programs/) with Developer ID signing privileges. Xcode must be signed in and allowed to provision the host and its `.SystemTunnel` extension. Increment `CURRENT_PROJECT_VERSION` for each release so macOS can identify extension updates.
2. Run `Scripts/distribute.sh submit` on your Mac. This prepares the dependencies, creates a universal archive and sends a Developer ID build to Apple for [notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Xcode manages signing and authentication, including [cloud-managed certificates](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/) when available. No signing key or password belongs in this repository.
3. Keep the printed working directory and archive. Run the exact `Scripts/distribute.sh finish` command printed by the first step. If Xcode reports that Apple is still processing the archive, repeat **finish** later. Resubmitting creates a different archive.
4. The script checks Developer ID signatures, timestamps, hardened runtime, [packet tunnel entitlements](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.networking.networkextension), CPU architectures, the stapled ticket and Gatekeeper. It unpacks and checks the ZIP before writing the ZIP and SHA-256 checksum to `dist/`. The script never uploads to GitHub. Keep the archive, provisioning files and distribution logs private. Signing identifies the developer on the distributed app.

### Test before publishing

Extract the ZIP on a clean Mac and move **Peerwerk.app** to **Applications** before opening it. Saving or starting a tunnel requests activation of the system extension. Allow the extension and the VPN configuration when macOS prompts. Start connections from Peerwerk, including its menu bar or launch preference. The system extension runs outside the user’s Keychain context and needs the app to supply the configuration on each start. Starting directly from System Settings or via an on-demand rule cannot supply it.

If you dismiss the extension prompt, choose **Open System Settings** in the editor. On macOS 15 or later, go to **General → Login Items & Extensions** and enable Peerwerk’s network extension. On macOS 14, use **Privacy & Security**. Approval resumes the pending save. **Stop Waiting** or Escape returns you to the unsaved draft. After two minutes the editor also stops waiting automatically. If you approve the extension later, click **Save** again.

Exercise a disposable tunnel, verify the handshake and routing, test reconnection, and check extension replacement after an update. Review [the release checklist](APP_REVIEW.md) before publishing. Notarization checks the submitted software and does not verify VPN operation or resolve export obligations.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| The editor has no Connect button | Run `Scripts/development.sh` after provisioning and launch `dist/Peerwerk.app`. |
| Xcode cannot find WireGuardKit or `libwg-go` | Run `Scripts/prepare.sh` with full Xcode selected and confirm Go is on your path. |
| Signing or Keychain errors | Verify the team, app and extension identifiers, entitlements and provisioning profiles for both targets. |
| Connected with no handshake | Send traffic to an allowed address. Check the endpoint, keys, remote peer configuration and server reachability. |
| Import fails | Check the reported line. Remove unsupported fields only after reviewing their purpose. |

## Build and test

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
Scripts/editor.sh
Scripts/prepare.sh
(cd Backend && GOMODCACHE="$PWD/../.deps/mod" GOCACHE="$PWD/../.deps/gocache" go test ./...)
xcodebuild -project Peerwerk.xcodeproj -scheme Peerwerk -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build/Xcode \
  CODE_SIGNING_ALLOWED=NO build
```

The last command checks compilation and embedding only. An unsigned build cannot activate a VPN. The Go test connects two real WireGuard engines through in-memory packet interfaces and transports, simulates a failed endpoint and verifies a fresh handshake and bidirectional traffic after recovery. Signed integration checks are in [APP_REVIEW.md](APP_REVIEW.md).

## Dependency maintenance

Peerwerk uses the [official WireGuard Apple adapter](https://github.com/WireGuard/wireguard-apple) at the revision in [WireGuardKit.revision](Scripts/WireGuardKit.revision). Its last upstream release was in February 2023 when this integration was reviewed. We build the [Go engine](https://git.zx2c4.com/wireguard-go/) separately using [Backend/go.mod](Backend/go.mod). The old Go manifest inside the Apple checkout is excluded from the build.

Dependabot checks Go modules and GitHub Actions weekly. Security updates require review before merging. [Dependency checks](.github/workflows/dependencies.yml) run on pushes to main and pull requests using a standard GitHub-hosted macOS runner for this public repository. They run tests, scan the Go backend for both CPU architectures and compile both unsigned app variants. They need no signing credentials.

The Tuesday run and manual dispatch also compare the pinned Go toolchain, vulnerability scanner, WireGuardKit, wireguard-go and macOS Go dependencies with upstream. A mismatch fails that check so a maintainer can evaluate the change. Run the same checks locally with Xcode selected.

```sh
Scripts/prepare.sh
Scripts/check-dependencies.sh scan
Scripts/check-dependencies.sh versions
```

When updating WireGuardKit, review upstream changes against [network settings and SDK compatibility](Scripts/WireGuardKit.patch), [peer recovery](Scripts/PeerRecovery.patch) and [Swift capture semantics](Scripts/AdapterCompatibility.patch). Move the old `.deps/wireguard-apple` checkout aside before changing revisions. The preparation step rejects unexpected tracked changes and extra package sources. Run both builds and test a real tunnel before distributing a new release. For Go updates, change the project pin, reinstall the toolchain and rebuild the archive. Keep the minimum module language version separate from the release compiler pin.

## Add a language

Open `Sources/Shared/Localization/Localizable.xcstrings` in Xcode and add a language to the catalog and project. The picker lists bundled languages by their native names. Use the English source strings as keys, preserve format arguments and translate the manual editor-only entries too. The app, tunnel provider and packaged editor share the catalog. Keep configuration field names and user-entered values unchanged. Run `swift test` and check both packaged apps with the new language selected.

## Code map

- `Sources/App` contains the SwiftUI library, form, system VPN manager and file exporter. The editor build uses the same profile model and omits system saves.
- `Sources/Shared` contains configuration validation, Keychain access and redacted traffic summaries. Only tunnel IDs and random Keychain references go in provider configuration.
- `Tunnel` translates the validated profile into WireGuardKit types and implements the Network Extension. The extension sends aggregate byte counts, the most recent handshake and an optional peer warning flag to the app. Per-peer health data stays in the extension.
- `Backend` adapts the MIT-licensed [WireGuard Apple bridge](https://github.com/WireGuard/wireguard-apple/tree/2fec12a6e1f6e3460b6ee483aa00ad29cddadab1/Sources/WireGuardKitGo) to the wireguard-go revision pinned in go.mod. The bridge suppresses logging and reports startup failures. The patch updates the package manifest and C header and fails tunnel startup if network settings time out. See [notices](Resources/Notices.txt).

## Reporting issues

Include the macOS and Xcode versions, which target you ran, steps to reproduce and the behavior you expected. Use synthetic data. Never attach a real tunnel file, private keys, signed bundles or provisioning profiles.

## License and acknowledgments

This repository currently has no license for the original Peerwerk code. Third-party components retain their own [licenses](Resources/Notices.txt).

Peerwerk is an independent project. [WireGuard](https://www.wireguard.com/) is a registered trademark of Jason A. Donenfeld.
