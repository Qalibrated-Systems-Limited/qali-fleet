# QaliFleet mobile app

A standalone Android app (iOS later from the same code) for drivers,
operators and approvers. It is installed on its own phone from an APK or the
Play Store, and talks to the qali-suite server over `/api/mobile/v1`.

What works in this version (0.1.0):

- **Company phone:** register the phone with the office's one-time code, pick
  a driver, sign in with a PIN, end the shift.
- **Own phone:** sign in with the QaliSuite email and password; the phone is
  registered to the person on first sign-in.
- Sessions refresh themselves, survive restarts, open offline with the last
  known session, and end cleanly when the office revokes the phone or
  changes a PIN.
- Home screen with the feature tiles (start-of-day, driving, trips, fuel,
  approvals...) marked "Coming soon".

The plan and stack are in [STACK.md](STACK.md).

## Run it on your Mac

### Once

1. Install Flutter **3.50.3**:
   [docs.flutter.dev/get-started/install/macos](https://docs.flutter.dev/get-started/install/macos).
   With FVM, `fvm use` in this folder picks the version from `.fvmrc`.
2. Install [Android Studio](https://developer.android.com/studio). In its
   Device Manager, create a phone emulator (e.g. Pixel 7, API 35).
3. Run `flutter doctor` and fix what it reports for Android. Accept the
   licences with `flutter doctor --android-licenses`.
4. In this folder: `flutter pub get`.

### Each time

1. **Start the server.** In your qali-suite checkout, with the database
   container running:

   ```bash
   npm run dev
   ```

2. **Get a code for a test phone.** In qali-suite (local database only):

   ```bash
   npm run mobile:dev-phone -- --company "Your Company" --pin-for you@example.com --pin 4821
   ```

   Run it without arguments to list the companies. It prints a code such as
   `7K3QD-M9X2P`, valid once for 24 hours, and gives that person PIN 4821.

3. **Start the emulator** from Android Studio, then in this folder:

   ```bash
   flutter run --dart-define-from-file=config/dev.json
   ```

4. In the app choose **Company phone**, enter the code, pick the name, enter
   the PIN. Or choose **My own phone** and sign in with email and password.

Press `r` in the terminal to hot-reload after a code change, `R` to restart.

### On a real Android phone

1. On the phone: Settings → About phone → tap *Build number* seven times, then
   Developer options → turn on *USB debugging*. Plug it in and allow the Mac.
2. Put the phone on the same Wi-Fi as the Mac. Find the Mac's address with
   `ipconfig getifaddr en0`.
3. Copy `config/dev.json` to `config/local.json` (not committed) and set
   `"API_BASE_URL": "http://<that address>:3000"`.
4. `flutter run --dart-define-from-file=config/local.json`

Debug builds may use plain `http` (for the dev server). Release builds only
use `https`.

## Build an APK to install on its own

```bash
flutter build apk --release --dart-define-from-file=config/prod.json
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. Send it to a
phone and open it (the phone must allow installing from that source).
`config/prod.json` points at `https://qalifleet.qalibrated.com`, the QaliFleet
server (`../server/deploy/README.md`).

GitHub Actions builds the same APK on every push that touches `mobile/`
(workflow *Mobile app*, artifact `qalifleet-apk`).

**Signing.** Without a key, release builds are signed with the debug key:
fine for testing, not for the Play Store, and phones will not accept an update
signed with a different key later. Before the first real release, create the
upload key once and keep it safe (lose it and you cannot update the app):

```bash
keytool -genkey -v -keystore ~/qalifleet-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties` (never committed):

```properties
storeFile=/Users/you/qalifleet-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

## Checks

```bash
flutter analyze
flutter test
```

`test/live` runs the API client against a real server and is skipped unless
`QALI_LIVE_URL` is set; see the top of `test/live/live_api_test.dart`.

## Layout

```
lib/
  main.dart
  app/         config (build settings), theme, router, app
  core/
    api/       response envelope, ApiException, error messages
    auth/      sign-in API, models, secure storage, AuthController
    device/    phone model and app version sent at registration
    widgets/   shared widgets
  features/
    auth/      welcome, enrol, driver list, PIN, password
    home/      home screen
config/        dev.json, prod.json  (--dart-define-from-file)
```

`AuthController` (`lib/core/auth/auth_controller.dart`) owns the session:
the access token stays in memory, the refresh token in Keystore/Keychain, one
refresh at a time (a refresh token works once), and `authorised()` wraps
every call that needs a token. New features call the server through it.
