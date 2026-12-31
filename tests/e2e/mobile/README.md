# Mobile E2E status

Live mobile E2E could NOT be executed in this QA run because the environment has:
- no connected Android device (`adb devices` empty)
- no Android AVD created and no emulator system image installed (`emulator -list-avds` empty; `sdkmanager --list_installed` has no `system-images`)
- no `TEST_MAILBOX` in `.env.qa` and production SMTP is not configured, so live email OTP cannot be received/verified.

The Flutter code was validated with:
- `flutter analyze` → no issues
- `flutter test` → 120 tests passed (including fake-backend sync integration tests)
- `flutter build apk --debug` → built successfully in earlier build check (latest code changes in this QA branch are backend/dashboard only)

To run the missing live mobile UAT when prerequisites exist:
1. Add `TEST_MAILBOX` access + configure SMTP env vars in Dokploy.
2. Create/start an Android emulator (`avdmanager create avd ...`).
3. Build/install the app against `https://settlebackend.kodevio.com/api/v1`.
4. Run manual/integration flows U1–U17 and capture `adb exec-out screencap -p`.
