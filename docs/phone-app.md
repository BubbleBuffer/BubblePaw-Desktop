# Phone app

BubblePaw on Android is a remote client. It pairs with a host (a Desktop or a Core on another machine), opens it, and every page works against that host. The phone has no Core of its own, so nothing is started, shared or kept in a tray.

Entry point: `lib/main_phone.dart`. It builds the same `BubblePawApp` as Desktop with `HostController(localHost: false)`, a data directory from `path_provider`, the camera scanner set (`linkScanner`), and bb-ui's touch density (`Density.forPlatform`), which sets larger type and control sizes; layout still follows each pane's size class. There is no tray, window, login entry or app update check.

## What it leaves out

- This computer: no local host, so no "This computer" entry in the host menu, no data directory or workspace setting, and no Core download.
- Sharing: no "Share this host", pairing offers, paired devices, Cloudflare or cloudflared. The sharing calls on the phone answer "nothing" (`PhoneRemoteAccess`) or fail with "this device has no host of its own to share".
- Feedback: the Feedback section is not offered. Shaking the phone still opens the feedback sheet (see below); reports stay on the phone.
- Startup, tray and window settings.

## Send feedback by shaking

There is no feedback button or page. Shaking the phone opens the same sheet as Ctrl+Shift+F on Desktop (`_sendFeedback` in `app.dart`); the report is saved on the phone under its data folder and nothing is sent. `lib/src/feedback/shake_sensor.dart` runs `sensors_plus`' accelerometer stream (a sample every 20 ms) through `ShakeDetector` of bb-ui's `bb_app`: three jolts of 2.7 g or more (gravity included) within a second, then 2 s during which samples are ignored. Only `main_phone.dart` imports the sensor file and passes the stream as `BubblePawApp.shakes`; Desktop passes none, so it never loads `sensors_plus` (no Windows or Linux support). Android needs no permission or manifest change at this sampling rate. A shake while the sheet is open does nothing.

## Navigation

Push-based. The chat list is home, a tapped chat opens full screen, and there is no partial sidebar. `Workbench(phone: true)` starts `RemoteWorkbench` with `startOnList`, so the rail (a full-size sliding list at compact width) is open until a chat is picked. With no host open, `PhoneHome` shows the host button, Settings, the mascot (it waves before the first host is added, thinks while one opens and is confused when none is open; see [architecture.md](architecture.md), "The mascot") and why there are no chats. The list has the search box ("Search all projects") when the host lists `session.list.title_search`; found chats are grouped by project and open like any row (see [remote-access.md](remote-access.md), "Chat search"). There is no Ctrl+K hint.

## Files and Context

The phone has the same workspace as the desktop: the kit's `AgentWorkspace`
shows it as a full-screen sheet over the chat at compact width and starts
closed. The chat header's workspace button and context meter open it as on the
desktop. The chat list's foot has a Files row with the folder icon beside
Settings; it opens a Files pane at the host's home folder, without a chat open.
Edit rows and local file links open their file in the same sheet.

Android Back first leaves an open file (in a narrow Files pane) for its folder
list, then closes the workspace, then does what it did before. Unsaved text
stays in `Drafts` and nothing asks. The keyboard shrinks the sheet so Save and
the caret's line stay in view. The pane uses the kit's touch density; its own
action buttons are 48 px high.

On start the phone opens the saved host it connected to last (`HostController._openLastHost`). The host button opens a bottom sheet (`HostSheet`, `workspace_menu.dart`) that lists the hosts and "Add a host".

## Settings

General (theme and turn layout), Models, Tools, MCP servers and Skills (each against the open host through the host API), Remote access and About. Remote access shows this device (name, ID, fingerprint, Manage key) and the hosts you can open; the Share tab is not there (`RemotePage(phone: true)`). The list rows of Models, Tools, MCP servers and Skills are read from the host when the list opens ("Default <model>", "Main chat uses <toolset>", "N servers, M running", "K of N on"); while that loads or if it fails the row has no summary line. General has the theme and the Turn layout (Collapsed or Open, a preference of this device, not sent to the host); it has no startup, tray or data directory. "Main chat uses" on the Tools page is a full-width select on the phone. The Models page of the phone has the same provider keys as the desktop (Key set or No key, Add key, Edit key, Remove key) against the host the phone opened; the dialog is the same ([remote-access.md](remote-access.md#provider-keys-on-a-saved-host)). Goldens `phone-models-keys` and `phone-models-key-add`.

## Links, files and folders

`main_phone.dart` passes `phoneServices(systemFiles)` (`lib/src/platform/phone_services.dart`) as the app's `PlatformServices`. Links in messages and MCP sign-in open in the phone's browser. Both platforms open only what `safeLink` (`lib/src/platform/safe_link.dart`) allows: `http` and `https` with a host, and `mailto` with one plain address, without its subject, body or attachments. Any other link in a message does nothing. An exported device key goes, already protected by its passphrase, as contents to Android's save dialog; the app never gets a path and writes no file of its own. Android cannot open a folder, so the "Saved to feedback/…" notice has no "Open folder".

The file dialogs come from bb-ui's `bb_files`. Links use `url_launcher_android` with its platform interface, not `url_launcher`, which would add its Windows and Linux plugins to the desktop builds. Only `phone_services.dart` imports it.

## Adding a host

Settings > Remote access > Add. "Scan" opens the camera (`platform/qr_scan_page.dart`, `mobile_scanner`) and connects with the link it reads; the pairing link can also be pasted. Then the number is compared with the host's, and the host's owner confirms. The scanner is injected through `linkScanner` (`remote/link_scanner.dart`): tests set a fake, and with none set the dialog shows the paste field alone.

## Native crate

`native/` has a `local-host` feature, on by default. `--no-default-features` is the phone build: pairing, saved hosts, the device key and `BubblePawHost::connect_saved` work, while `BubblePawHost::open` and the sharing calls return errors. The Dart-visible API is the same for both, so the generated bindings are shared. The device-key calls (`device_key_info`, `export_device_key`, `import_device_key`, `regenerate_device_key`) are plain functions in `api/hosts.rs`, so the phone reaches them without a host. `share/local.rs` is the real sharing, `share/none.rs` the phone stubs.

The remote-only test (`native/src/remote_only_tests.rs`) starts a relay and a host in process, pairs a phone-built crate with it, lists the saved host and opens it with `session.list`. CI runs it with `cargo test --no-default-features`.

## Build and CI

The Android project is generated in CI (`flutter create --platforms=android`, then `tool/android_setup.py` for the name, INTERNET and CAMERA permissions, minSdk 26 and the chosen ABI; libraries of the other ABIs are excluded from packaging). `cargo ndk` builds `libbubblepaw_desktop_native.so` into `jniLibs/arm64-v8a`, and `flutter build apk --debug -t lib/main_phone.dart` makes a debug-signed APK, uploaded as the `bubblepaw-phone-debug-apk` artifact. It is not published anywhere. The default relay is `wss://paw-relay.breadcat.cc`.

### Release APK

The `phone-apk` workflow (manual dispatch only) builds the same Android project as the arm64 release APK (`flutter build apk --release -t lib/main_phone.dart`, versionCode = epoch minutes, `--split-debug-info=build/symbols`) and uploads it as the `bubblepaw-phone-release-apk` artifact for three days, with the debug symbols as `bubblepaw-phone-release-symbols`. The APK is only debug-signed there: CI holds no release key and no secret. To publish, download the artifact and feed it to the owner's private APK repository publisher (`apk-publish bubblepaw`), which checks the package id (`cc.breadcat.bubblepaw_desktop`), aligns the APK, signs it with the app's release key and publishes it for Droid-ify. The key is a permanent identity: an installed app only updates from builds signed with it.

### The phone against a real host (CI)

After the start-up smoke test, the `android-smoke` job runs `tool/android_e2e.sh` on the same x86_64 emulator. The job downloads the released Core host and relay (version pinned in `ci.yml`, SHA-256 checked, GitHub-hosted runner only) and the script starts both on the runner: the keyless `demo` provider, `--confirm write,exec` so the host asks before those two tools, and a relay at `ws://127.0.0.1:8787` that `adb reverse` makes reachable from the emulator. It asks the host for a pairing offer and runs `integration_test/phone_e2e_test.dart` with it. The test runs the real `main_phone.dart` and the real native library on a fresh install and drives the UI by keys, labels and text. It pastes the link into Add a host, reports the number, and the script checks that the host shows the same number and answers `y`. Markers are read from logcat (`flutter test` delivers prints late), and the script takes a screenshot at each `E2E-STEP`.

What the test asserts: pairing through the relay (number on the phone equals the host's), the added host opened from the host menu, the chat list, a new chat, the sent message (proved by the host acting on it, since the bubble can be scrolled out of view), the demo's final reply text, an activity row each for `write`, `read` and `exec` (the turn layout is set to Open first; the demo's earlier `list` row can sit scrolled out of the list at phone height, so it is not asserted), exactly two approval prompts answered with Approve, and the finished chat under its project in the list. The `phone-e2e` artifact has the screenshots, `test.log`, and the relay, host, pairing and logcat logs.

What it cannot show: a real phone (camera QR scan, background and foreground changes, flaky mobile networks), the public relay or a Cloudflare tunnel, TLS (the relay is plain `ws://`), a live model (the demo provider is scripted), a Windows host, and fragment-by-fragment streaming (it sees the finished reply, not each delta). The prompt text and the Deny and For session paths are not asserted either.

To run it again, push the branch. By hand: an emulator with the debug APK's Android project set up as above, `adb`, the two release binaries as `E2E_BUBBLEPAW` and `E2E_RELAY`, then `bash tool/android_e2e.sh`.

## Tests

The shake rule is tested in bb-ui; `test/feedback_ui_test.dart` checks that a shake event opens the sheet. `test/phone_test.dart` covers the phone states (no host, saved hosts, a host that cannot be opened, the host menu, Settings, adding a host by link and by scan, Files from the list, editing and saving, Back, edit rows, rotation and the keyboard) with fake host links. `test/phone_golden_test.dart` has the 375x812 goldens, light and dark, rendered at touch density like the phone build; `test/phone_test.dart` runs at touch density too.

## States not built

The phone mockups show only states Core and the host API already provide; none was dropped for lack of data except those listed in the pull request that introduced this page.
