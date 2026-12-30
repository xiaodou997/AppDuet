# AppDuet

**English** · [简体中文](README.zh-CN.md) · [Contributing](CONTRIBUTING.md) · [Roadmap / 路线图](docs/roadmap.md)

AppDuet is a native macOS menu bar utility for using two accounts on the same desktop. Give each copy a label and color, launch or focus it from the menu bar, and check how another app handles multiple accounts.

![AppDuet showing the original WeChat app and a separate copy](docs/dashboard-en.png)

**Version 0.3.0 can create experimental copies of WeChat 4.2.x only.** One tester confirmed simultaneous sign-in and message delivery on two accounts with WeChat 4.2.1 (270627) and macOS 27.2.1. Three or more signed-in accounts, notification routing and recovery after an update or wake remain unverified.

## Build and run

Use macOS 13 or later, Swift 5.9 or later and the Xcode command line tools. AppDuet has no third-party package dependencies. The normal test suite and build require no chat client. Quit the manager before rebuilding it. Leave your other apps running.

```bash
swift test
./scripts/build.sh
open ./AppDuet.app
```

The script builds a locally signed app for your Mac. It does not install anything in the system Applications folder. The globe menu switches between System default, English and Simplified Chinese. The manager keeps its legacy identifiers and storage paths across language changes and upgrades.

## Choosing an approach

Open **Compatibility → Choose app**. AppDuet reads basic metadata from the selected bundle. It does not launch or change the selection. Recommendations do not certify that a client can keep two accounts online.

| Approach | Availability |
| --- | --- |
| Separate app copy | Experimental support for WeChat 4.2.x at `/Applications/WeChat.app`. Creation requires additional signature, sandbox, storage and version checks. |
| Built-in accounts | Guidance for recognized clients with native account controls. |
| Separate profiles | Guidance for recognized browsers. AppDuet does not access existing browser profiles. |
| Separate web sessions | Planned. |
| Unknown app | Reported as unverified. No generic cloning action. |

![Compatibility guidance](docs/compatibility-en.png)

## Using a copy

1. Back up important data and start with a test account. From **My copies**, choose **Add copy** (⌘N). Assign a label and color. Sign in directly inside WeChat.
2. **Open** launches a client. **Show** focuses it. Running status indicates a process, not a signed-in account. Use the row menu for message checks and maintenance. When four or more copies exist, search by number, label or color.
3. Closing the window leaves the menu bar available. Quitting AppDuet leaves clients running. Opening the manager at login is optional and off by default.
4. Quit only the affected copy before rebuilding or removing it. Rebuilding retains one previous app bundle. Rollback swaps the builds and cannot undo a data migration. Removing a copy keeps its account data. Reusing a previous number may restore an earlier sign-in.

### Compatibility and trust

The original bundle is left intact. Copies use their own bundle identifiers and communication groups. The copy keeps App Sandbox but uses a local ad hoc signature without the original developer identity or Hardened Runtime. Sign-in, notifications and updates may be affected. Full data isolation is not guaranteed. The copy omits the original URL handlers, share extension and file provider. Stop if asked to access the original client’s private data or weaken macOS protections.

Copies live in `~/Applications/双开/微信 N.app` on the same APFS volume as the original. AppDuet reserves the full logical size plus 512 MiB for the build. Exclusive size counts private app file data only. It excludes account data, caches, backups and filesystem metadata.

## Local diagnostics

**Diagnostics → Record snapshot** saves app versions, process status and timing information. **Copy summary** copies at most 20 visible entries. Review summaries before sharing. Normal quits can appear as observations. AppDuet cannot verify message delivery or diagnose a crash from process state alone.

Up to 200 events are kept locally in `~/Library/Logs/DualMac/diagnostics.json`. Entries older than 30 days are pruned on launch, read or write. AppDuet does not upload logs or collect messages, QR codes, login credentials, labels or user paths in diagnostic entries.

## Command line

```bash
app="./AppDuet.app/Contents/MacOS/DualMac"
"$app" --cli help
"$app" --cli inspect ./AppDuet.app
"$app" --cli list
"$app" --cli --slot 2 status
"$app" --cli logs
```

The default slot is 2. Commands that create, rebuild, quit or move app bundles to the Trash execute without an additional prompt. See the [Chinese reference](README.zh-CN.md) for the command table.

## License

[MIT](LICENSE) applies to AppDuet source code. This independent project does not distribute third-party clients. Third-party names and icons shown in screenshots belong to their respective owners. AppDuet is not affiliated with those vendors.
