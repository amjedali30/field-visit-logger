# Field Visit Logger

A two-screen Flutter app for recording shop visits on Android and iOS. Saving works without a connection. The demo endpoint runs locally and sends no data outside the device.

## Quick Start

With Flutter installed and an Android or iOS device or simulator ready, run this from the project root and select the mobile target if prompted.

```sh
flutter run
```

## Demo Video

[Watch the app demonstration](https://drive.google.com/file/d/1SKq7zmzEW43ammKC00FDIgk1z4yc-jCn/view?usp=sharing)

## Setup and device selection

Use Flutter stable with Dart 3.10.8 or a compatible newer Dart 3 release. Install the Android SDK and a compatible JDK for Android, or Xcode and CocoaPods on macOS for iOS. Start an emulator or simulator, or connect a device. Physical iOS devices require signing.

From the project root, run the following commands. Replace DEVICE_ID with the identifier printed by Flutter.

```sh
flutter doctor
flutter pub get
flutter devices
flutter run -d DEVICE_ID
```

No accounts, tokens, network service or environment files are required.

## Reviewer walkthrough

1. Tap **Log visit**. Enter a shop name, choose an outcome, optionally add a note and tap **Save visit**. The form closes after the SQLite write succeeds. An ordinary shop should show **Synced** shortly afterward.
2. Turn **Demo • Online** off. Log another visit. Every simulated request fails while offline. The row shows **Failed • Will retry** and remains available. Add another shop if desired.
3. Switch back online. This requests an immediate pass over all outstanding visits, bypassing their retry deadlines. The toolbar sync button also retries all outstanding visits. Pull down to reload and check due work.
4. To watch automatic retry, stay online and enter **Retry** as the entire shop name (case insensitive) for a new visit. The first attempt fails. Leave the app open without touching refresh. After five seconds plus simulated latency it should show **Synced**.
5. To check persistence, save offline, close the app and relaunch it. The demo switch defaults to online on a fresh launch. The row survives and retries when due. Previously synced rows stay synced.

## Design

- **SQLite** is the source of truth. `lib/visits.dart` contains the model, store contract and SQLite implementation. The visits table doubles as the durable queue. Inserting one row commits both the visit and its pending state. The form retains the input on write failure.
- **Provider** exposes a ChangeNotifier in `lib/visit_provider.dart`. It reloads rows from SQLite, discards stale reads and handles startup, resume and local midnight. The list uses local calendar boundaries and newest-first ordering. Sync includes earlier days.
- **Material 3** screens live in `lib/main.dart` and `lib/log_visit.dart`. Icons and text identify states independently of color. Only the in-flight indicator is transient.
- **Sync** in `lib/sync.dart` serializes uploads. Overlapping requests flag another database scan, preserving requests to bypass deadlines. This covers saves during an active pass. Failed rows retain their attempt count and next deadline in epoch milliseconds. A timer wakes for the earliest retry. Delays grow from 5 to 10, 20, 40 and then 60 seconds, continuing at that cap.
- **Duplicate delivery** is safe in the stub. A randomly generated 128-bit ID stays with each visit. The stub inserts the ID into a separate SQLite receipts table with a unique primary key and ignores repeat inserts. If the app closes between acceptance and recording success, replaying the same ID creates one receipt overall. Two intentionally submitted visits to the same shop have distinct IDs.

## Checks

```sh
flutter analyze
flutter test
flutter test integration_test -d DEVICE_ID
```

Unit tests use an in-memory store and a controllable clock. A widget test covers validation and a blocked write that fails. The device test uses a separate SQLite file, exercises the offline form and reconnect flow, closes and reopens the database, recreates the app and waits for an automatic retry. This simulates recovery within one process. Use step 5 above to check a full process restart.

## Verification results

| Check | Result |
| --- | --- |
| Final `flutter analyze` | No issues found |
| Final `flutter test` | 8 passed, including 6 sync tests and 2 widget tests covering offscreen validation and failed writes |
| Earlier iPhone 17 Pro simulator run | App launched and 1 integration test passed, covering offline save, reconnect, database reopening, automatic retry and receipt deduplication |
| Earlier Android ARM64 debug build | APK built successfully after the multi-architecture build ran out of disk space |

The device checks preceded the final form layout and iOS signing configuration changes. The updated Xcode project passed `plutil -lint`. Android execution, physical devices, full process termination and a crash between receipt insertion and status update were not tested.

## Limitations and next steps

- The demo switch controls the local stub independently of device connectivity. The stub stores receipts only. A production API would need durable server-side idempotency, timeouts, and separate handling for permanent and transient failures.
- Retries rely on the running app. There is no OS background job. On resume or relaunch the queue checks persisted deadlines. Add platform scheduling if uploads must continue while suspended.
- Only today's visits are visible. Older rows remain on device. Larger deployments could add history, retention rules, pagination and database migrations.
- Storage uses the app's local SQLite database. Uninstalling the app or clearing its data can remove visits. The stub provides no remote backup.
- A SQLite exception during sync stops that pass and schedules another scan in five seconds. A persistent error on one row could delay later visits. A future version could isolate these failures and surface diagnostics.
