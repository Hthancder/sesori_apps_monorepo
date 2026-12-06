# Personal iOS build

## Capability

The user-owned Personal workflow builds a device app without Apple signing
credentials and packages it as an unsigned IPA. It is not a TestFlight release
or an installable signed distribution. User-managed signing and real-device
acceptance remain separate from successful cloud compilation.

## Required behavior

- Only `Hthancder/sesori_apps_monorepo` on `refs/heads/sesori-personal` can
  execute the workflow, including manual dispatch. The workflow has read-only
  repository access and does not use upstream signing or analytics secrets.
- The workflow enables `SESORI_PERSONAL_BUILD`. Ordinary builds retain their
  existing startup, native identity and capabilities.
- Personal startup restores the saved appearance and input mode before launch,
  but does not initialize Firebase, prepare or start Singular, start analytics
  listeners, start push registration, or trigger automatic rating/founder prompts.
  Authentication outcomes cannot reactivate unprepared Singular attribution.
- Apple Sign-In and notification settings are not offered in Personal. The
  existing GitHub, Google and email login flows remain available; their real
  authentication, bridge pairing and encryption contracts are unchanged.
- Native changes apply only in the disposable build checkout: display name
  `Sesori Personal`, bundle `io.github.hthancder.sesori`, no upstream team,
  push entitlement, associated domains or Apple Sign-In entitlement. Existing
  authentication callback URL schemes and unrelated capabilities are retained.
  The upstream Firebase registration plist is not bundled, and native automatic
  collection defaults off.
- The artifact contains `Payload/Runner.app`, checksum and source/build
  provenance. Packaging checks the built identity, disabled collection flag,
  absence of upstream Firebase registration and provisioning profile, and ZIP
  integrity before upload. Artifact availability alone does not prove login,
  device startup, network silence or UI quality.
- Personal Home offers a fixed-size needs-attention button. Its count does not
  insert cards into, resize, or move the session list. Ordinary builds do not
  construct or show the inbox.
- The separate inbox sheet discovers waiting sessions from bridge activity,
  including sessions outside Home's loaded page, and verifies actual pending
  questions and permissions. It labels the session, project and blocker type;
  it only opens the existing session screen, never answers or grants permission.
- Child requests retain their owning IDs while opening their displayed root.
  Responses on another device refresh the inbox through existing streams, not
  polling. Refreshing rows cannot open; disconnect or a computer change revokes
  navigation, and a previous computer's in-flight result cannot repopulate it.
- Read failure is not all-clear. A partially unavailable inbox shows the count
  of sessions that could not be checked and offers retry. Offline explains the
  need to reconnect rather than displaying a successful empty state.

## Coverage

| Level | Added coverage |
|---|---|
| L1 | Automated: Personal bootstrap skips the forbidden callbacks and preserves saved preferences; ordinary startup assertions still pass. Stage the actual checked-in native files in an isolated fixture and verify identity, entitlements and retained URL schemes. |
| L2 | Automated: disabled Firebase DI resolves no SDK objects and provides no-op adapters; unprepared attribution stays inactive for authentication outcomes; provider buttons remain usable without Apple. Run focused tests with and without the Personal compile-time flag. |
| L3 | Packaged/external, iOS ARM64, no plugin: macOS Actions analyzes and builds the exact revision, verifies the packaged app and uploads an unsigned IPA with checksum. Client end to end after user-managed signing: cold launch, GitHub/Google/email login, bridge pairing, no unsupported capability advertised, and foreground session use with a real supported harness. Check startup and post-login traffic separately before claiming telemetry silence. |
| L4 | Client end to end, iOS: relaunch with saved preferences, logout/login, offline recovery and account changes; confirm no unexpected prompts or unsupported push registration. |
| L5 | No additional coverage. |

Inbox coverage: seven focused pure-Dart cases protect discovery, request
ownership, freshness and failure states. Shared widget tests cover the fixed
opener, sheet labels, navigation eligibility, offline and partial failure. The
mobile real-router fixture covers Personal-only exposure, off-page discovery,
Home -> sheet -> displayed-root detail, and invalidation while the sheet is
open. Run ordinary Home/navigation regression tests separately from the Personal
compile-time fixture. These tests are not GPU, gesture-feel, live bridge, or
device acceptance evidence: on a signed iPhone build verify sheet entry/exit,
list scroll-position stability, question/permission handling, reconnect and
computer switching with real supported harnesses before claiming those paths.

## Maintenance sources

- `.github/workflows/sesori-personal-ios.yml`
- `tool/prepare_personal_ios.py` and `tool/test_prepare_personal_ios.py`
- `client/app/lib/core/sesori_personal_build.dart` and `client/app/lib/main.dart`
- `client/app/test/main_startup_notification_wiring_test.dart`
- `client/app/test/core/di/firebase_dependency_registration_test.dart`
- `client/app/test/core/platform/singular_attribution_client_test.dart`
- `client/app/test/features/login/login_provider_buttons_test.dart`
- `client/module_core/test/cubits/attention_inbox/attention_inbox_cubit_test.dart`
- `client/module_app_ui/test/features/attention_inbox/attention_inbox_test.dart`
- `client/app/test/core/routing/personal_attention_inbox_route_test.dart`
