# Peerwerk release checklist

The [App Store Compliance Playbook](https://github.com/mjmirza/app-store-compliance) includes a [VPN guide](https://github.com/mjmirza/app-store-compliance/blob/main/references/guidelines/by-app-type/vpn-and-networking.md) and a [submission checklist](https://github.com/mjmirza/app-store-compliance/blob/main/docs/PRE-SUBMISSION-CHECKLIST.md). Its guard treats the Xcode sources as iOS. Use it for shared checks and review macOS-specific behavior separately. Do not submit the editor-only build.

## Implemented

- App Sandbox, user-selected file access, a self-contained packet tunnel and NETunnelProviderManager, a subclass of NEVPNManager. No root escalation, startup agents, shell commands from profiles, runtime downloads or third-party installers.
- A pre-use disclosure, an in-app privacy policy, no analytics or ads, masked credentials, public-key-only copy actions and a warning before plaintext export.
- Configurations in a shared, device-only data protection Keychain group. Save creates a fresh reference, rolls back on VPN save failure and retires the previous reference after success. Removal deletes the system preference before its secret. Source and export files are user-managed.
- Optional launch at login uses SMAppService.mainApp only on explicit request. Connecting a tunnel at app launch requires a separate opt-in. The Dock preference has no effect on registration.
- Reconnect on Drop is opt-in. The app observes VPN status and disconnect errors while running, limits retries and keeps retry state in memory.
- Recover Unreachable Peers is a separate opt-in. The provider sends WireGuard handshakes to peers with known endpoints and can resolve configured hostnames again. The health check returns a single warning flag. No third-party reachability service or diagnostic log is used.
- Separate privacy manifests. The app checks metadata of user-selected files (3B52.1) and stores language, Dock visibility, recovery preferences and the optional startup tunnel UUID in its own user defaults (CA92.1). The extension reads its own language preference when localizing errors (CA92.1) and uses elapsed time for runtime timers (35F9.1). No tracking or developer data collection is declared.

## Before distribution

- [ ] Verify organization enrollment, territory restrictions and required VPN licences. Put applicable licence information in review notes. Check [Apple guidelines 2.4.5, 5.1 and 5.4](https://developer.apple.com/app-store/review/guidelines/).
- [ ] Resolve [encryption export compliance](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance) for the actual distribution. WireGuard cryptography is bundled. ITSAppUsesNonExemptEncryption is intentionally unset pending a determination. Never assert exemption simply to silence a scan.
- [ ] Publish a privacy policy with the developer’s actual identity and contact information. Link it from the in-app policy and App Store Connect. Keep the promise never to collect, use, sell or disclose user data for third-party purposes. Explain the user's independent choice of endpoints, DNS operators, files and retention.
- [ ] Audit the signed archive and Go runtime against [Apple’s required-reason API list](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype). Check file metadata symbols linked by the Go runtime and determine their actual use before finalizing declarations. Reconcile privacy labels with observed traffic, developer practices and all included dependencies.
- [ ] Review upstream changes and licensing. Test on current and oldest supported macOS, both architectures, keyboard-only navigation, VoiceOver, increased contrast and dark mode. The guard’s mobile haptics suggestion is not a macOS requirement.
- [ ] Supply real screenshots, an accurate age rating, support URL and review instructions. Provide a disposable working test tunnel privately to App Review with a reachable test destination, revoke it afterward and keep all credentials out of source control. No app login is required.

## Direct distribution checks

- [ ] Use the Developer ID scheme and verify the downloaded ZIP on a clean Mac. Check the stapled ticket, Gatekeeper, signing team, correct embedded system extension and absence of developer-only entitlements.
- [ ] Dismiss the first extension prompt. Check the in-editor Settings shortcut in English and German. Stop waiting with Escape, confirm the draft remains editable and verify that late approval does not save it. Repeat with the two-minute timeout, then retry Save and approve the VPN prompt.
- [ ] Test activation, approval, denial and replacement from Applications. Verify that only Peerwerk-initiated starts can pass the profile through NetworkExtension, that missing or stale options fail closed and that no credentials appear in preferences or diagnostics. Test after logout, restart and switching users.
- [ ] Confirm the signing identity is appropriate for public distribution. Only the verified ZIP and checksum are intended for release.

## Signed acceptance checks

- [ ] With Connect on Launch off, enable Launch at Login, sign out and back in, and verify background launch without a new VPN connection. Confirm disabling the item in System Settings updates Peerwerk. Remove the login item and check that hiding and restoring the Dock icon works independently.
- [ ] Select a disposable tunnel in Connect on Launch. Check normal and login launches, manual disconnect without reconnection on window reopen, and preservation of another active Peerwerk tunnel. Rename the chosen tunnel and verify it still connects on launch. Delete it and verify the preference resets to Off.
- [ ] Enable Reconnect on Drop with a disposable tunnel. Verify a transient VPN error retries the same tunnel with the window closed. Check cancellation from the menu, tunnel window and Settings. Confirm clean stops in System Settings, manual disconnects, invalid configurations and failed initial connections stay disconnected. Verify retries stop after five failures and after quitting Peerwerk.
- [ ] Enable Recover Unreachable Peers with two disposable peers. Interrupt one peer while macOS stays connected. Verify the warning, endpoint refresh, continued traffic to the healthy peer and warning clearance on recovery. Check sleep, network changes, disabled monitoring and manual disconnect.
- [ ] Switch between English, Deutsch and System default in Settings. Verify language persistence across relaunch, long names, the menu bar, editor, validation, privacy disclosure and export warnings. Check that changing languages leaves active tunnels and drafts intact and that the same configuration round-trips across languages.
- [ ] Close the main window and connect, cancel and disconnect a disposable tunnel from the menu bar. Verify the shield follows changes from System Settings, that actions target the named profile regardless of sidebar selection and that Open Peerwerk restores the window.
- [ ] Import a disposable dual-stack configuration. Deny VPN installation once and confirm no profile or secret remains. Approve on retry. Check Keychain lookup from both signed targets, relaunch, editing, export, replacement and removal.
- [ ] Verify OS status, actual WireGuard handshake and bidirectional transfer. Validate included and excluded routes and DNS with split and full tunnel configurations. Include IPv6-only networks, invalid endpoints, offline startup, sleep/wake, path changes, reconnects and system-initiated disconnection.
- [ ] Verify invalid input cannot execute commands or change routes, and that failures do not expose credentials in alerts, diagnostics or IPC. Test removal through System Settings and recovery after interrupted saves. External profile deletion or a crash between preference and Keychain writes can leave an orphaned Keychain item.
- [ ] Rerun the playbook guard on a clean source checkout and complete the manual readiness record with real results. A clear code scan alone is insufficient for release.
