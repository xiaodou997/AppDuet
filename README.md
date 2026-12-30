# AppDuet

**English** · [简体中文](README.zh-CN.md) · [Roadmap](docs/roadmap.md#english) · [Contributing](CONTRIBUTING.md) · [MIT](LICENSE)

**Keep work and personal accounts open on one Mac.** AppDuet is a native SwiftUI menu bar app. It can launch a separate WeChat copy, open Chrome with its own browsing data, or point you to built-in account controls. You sign in directly in each client.

**0.4.1** · macOS 13+ · English and Simplified Chinese · No third-party package dependencies

![AppDuet showing the original WeChat app and a separate copy](docs/dashboard-en.png)

## Install on a Mac

Look for the latest **AppDuet-…-universal.dmg** on [GitHub Releases](https://github.com/xiaodou997/AppDuet/releases). Each public DMG is signed and notarized. If there is no published installer yet, use the source build below. The universal installer runs on Apple silicon and Intel Macs with macOS 13 or later.

1. Quit the previous AppDuet manager. Leave your clients running.
2. Open the DMG, drag **AppDuet** into **Applications**, then eject the image.
3. Open AppDuet from Applications. Xcode and Python are only needed by developers.

![AppDuet installer](docs/installer.png)

To verify downloads, place the DMG, source ZIP and `SHA256SUMS` from the same release together, then run `shasum -a 256 -c SHA256SUMS` in that folder. If macOS reports a damaged or untrusted app, stop and check the release and signatures. Do not disable Gatekeeper.

## What works today

| Client | Support | What has been checked |
| --- | --- | --- |
| WeChat 4.2.x | Experimental APFS copy | A tester confirmed simultaneous sign-in and message delivery on two accounts with 4.2.1 (270627) and macOS 27.2.1. Other builds, three or more accounts, notification routing and recovery after an update or wake remain unverified. |
| Google Chrome Stable | Experimental separate profiles | Two empty profiles ran together with distinct processes and directories. Reopening either reused its process. No website accounts were used. |
| Telegram for macOS | Guidance | AppDuet points to native account and window controls. |
| Firefox | Guidance | Use Firefox’s own profiles. |
| Other apps | Unverified | No generic cloning or automatic signing. |

Open **Compatibility → Choose app** to check a local bundle. This reads app metadata without opening the selected app. A recognized bundle ID is only a recommendation. Each supported operation has additional checks.

[View the compatibility screen](docs/compatibility-en.png) · [Test notes in Chinese](docs/verification.md)

## Build and run

Download and extract the source ZIP or clone this repository. Open Terminal in the folder containing `Package.swift`. You need macOS 13 or later, Swift 5.9 or later and the Xcode command line tools. The build and default tests work without WeChat or Chrome.

```bash
swift test
./scripts/build.sh
open ./AppDuet.app
```

The script produces a locally signed app in the project folder. It does not install a system service. The globe menu switches languages. Closing the window keeps the menu bar available. Quitting AppDuet leaves your clients running. Opening AppDuet at login is optional and off by default.

**Upgrading from 0.3 or 0.4.0** — quit only the manager, rebuild and reopen it. Existing WeChat copies keep their paths and identities. No account migration or copy rebuild is required for this update.

## Open a separate browser profile

1. Install the official stable client at `/Applications/Google Chrome.app`.
2. Choose **Browser profiles → New profile** (⌘N). Pick a unique label such as Work. Creating a profile does not launch Chrome.
3. Choose **Open** and sign in to your sites. Create another profile for a different account. Each profile has its own menu bar shortcut.
4. Use the row menu to rename, locate or archive a profile. **Archive keeps the data and any open windows.** Restore the shortcut under Archived. Close windows in Chrome itself.

![Browser profiles in AppDuet](docs/browser-en.png)

AppDuet uses the original signed browser and a dedicated [Chrome user data directory](https://chromium.googlesource.com/chromium/src/%2B/HEAD/docs/user_data_dir.md). It imports no existing profiles and never falls back to your default folder when a managed directory is missing. An enforced macOS UserDataDir preference blocks creation or launch. This separates local browsing data, while website sign-in, browser sync and organizational policies still apply. It is not a separate macOS security boundary.

## Open a second WeChat

**Before signing in**, back up important data and start with a test account. Use native multi-account controls first if they meet your needs.

1. Install the original at `/Applications/WeChat.app`. In **My copies**, choose **Add copy** (⌘N), then pick a label and color.
2. Choose **Open** and scan with the second account inside WeChat. **Show** focuses an existing instance. Running status indicates only a process. Use the row menu for message checks, verification and maintenance.
3. Quit only the affected copy before rebuilding it. One previous bundle is retained. Rollback restores app files and cannot reverse changes to client data. Removing a copy preserves account data. Reusing its number may restore a prior sign-in.

AppDuet leaves the original in place and writes copies under `~/Applications/双开/微信 N.app` on the same APFS volume. It checks for the logical app size plus 512 MiB of available space. Exclusive size excludes caches, messages and filesystem overhead.

The copy keeps App Sandbox and has a separate bundle identifier and communication group. It uses a local ad hoc signature without Tencent’s signing identity or the original Hardened Runtime. Original URL handlers, the share extension and the file provider are omitted. Sign-in, notifications and updates may be affected. Do not weaken macOS protections or grant access to the original account’s private data to make a copy run.

## Diagnostics and privacy

Use **Diagnostics → Record snapshot** to record WeChat versions and process state. **Copy summary** copies up to 20 visible entries. Normal quits can appear as observations. The manager cannot confirm message delivery from a running process.

Logs are local, capped at 200 events and pruned after 30 days on startup or access. Review summaries before sharing. Never send a browser data folder, cookie, QR code or full client log. See [Privacy and data removal](PRIVACY.md) and [Security reporting](SECURITY.md).

## CLI and development

```bash
app="./AppDuet.app/Contents/MacOS/DualMac"
"$app" --cli adapters
"$app" --cli inspect ./AppDuet.app
"$app" --cli list
"$app" --cli --slot 2 status
```

The CLI retains the legacy executable name. Inspection is read-only. WeChat action commands can change files without another prompt. See the [bilingual command reference](docs/cli.md), [adapter guide](docs/adapters.md), [changelog](CHANGELOG.md) and [contribution guide](CONTRIBUTING.md). For packaging and publishing, see the [release guide](docs/releasing.md).

## License

AppDuet source code is released under the [MIT License](LICENSE), copyright 2026 AppDuet contributors. A copy of the license is included in the built manager at `Contents/Resources/LICENSE`. Third-party clients are not distributed. Third-party names and icons in screenshots belong to their respective owners. AppDuet is independent of the client vendors.
