# AA Lite for Android

Build from the Flutter project root with `flutter build apk --release --dart-define=AA_LITE=true`. Copy `build/app/outputs/flutter-apk/app-release.apk` to `aa-lite.apk` before building the full app. Both builds use the same output path.

The define selects the Android manifest and Dart interface together. Lite uses `org.ytc.antiattendance.lite` with its own local storage. Signing in to AA ID on Lite creates a separate session. The full edition remains installed.

Open AA Lite, sign in through AA ID, and check the automatically selected class. Choose a class or filter the people list when needed. Scan QR code uses the same recipients and scanner as the full app. The info icon opens About. Sign-out requires confirmation.

Run `flutter test --dart-define=AA_LITE=true test/server_workspace_test.dart --plain-name 'attendance scanner excludes'` to verify group filtering and the scanner handoff.
