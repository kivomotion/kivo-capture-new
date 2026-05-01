# KivoMotion

KivoMotion is a cross-platform sports performance tracking application built with Flutter. It targets **athletes, coaches, and team managers**, giving them real-time GPS-based motion analytics, training load monitoring, and session insights — all synced to the cloud via AWS Amplify.

Key capabilities include:
- 📍 **GPS session tracking** — raw GPS CSV data is uploaded to S3 and parsed on-device into velocity, acceleration, odometer, and derived summary stats
- 📊 **Training metrics dashboard** — customisable home-page widgets for Quick Stats, Training Intensity, Personal Best, and Recovery Status
- 🏃 **Multi-user support** — Athlete, Coach, and Team roles with per-user data isolation
- 📱 **Mobile + Web** — adaptive UI with a grid-based web layout and a card-based mobile layout
- ☁️ **Cloud sync** — widget configuration and GPS data are persisted in AWS S3 and mirrored locally via `SharedPreferences`

---

## Tech Stack

| Layer | Technology |
|---|---|
| UI framework | Flutter (Dart) |
| Auth | AWS Amplify / Cognito |
| Storage | AWS Amplify / S3 |
| Backend API | AWS API Gateway + Lambda (Python) |
| Charts | Syncfusion Flutter Charts & Gauges |
| BLE | flutter_reactive_ble |
| State | Flutter `setState` / `SharedPreferences` cache |

---

## Prerequisites

| Tool | Version | Notes |
|---|---|---|
| Flutter SDK | ≥ 3.7.2 | [Install guide](https://docs.flutter.dev/get-started/install) |
| Dart SDK | bundled with Flutter | |
| Xcode | ≥ 15 | macOS / iOS builds |
| Android Studio | ≥ Hedgehog | Android builds |
| Node.js | ≥ 18 | Required by Amplify CLI |
| Amplify CLI | ≥ 12 | `npm install -g @aws-amplify/cli` |
| AWS CLI | ≥ 2 | [Install guide](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) |
| CocoaPods | ≥ 1.14 | iOS / macOS pods (`sudo gem install cocoapods`) |

---

## 1 — Clone the repository

```bash
git clone https://your-bitbucket-or-github-url/kivomotion-core.git
cd kivomotion-core
```

> **SSH alternative:**
> ```bash
> git clone git@bitbucket.org:<workspace>/kivomotion-core.git
> ```

---

## 2 — Install Flutter dependencies

```bash
flutter pub get
```

---

## 3 — Configure AWS Amplify

The `amplifyconfiguration.dart` file at `lib/amplifyconfiguration.dart` is **not committed** to the repository (it contains environment-specific keys). You need to pull it from Amplify or create it manually.

### Option A — Pull from the existing Amplify environment (recommended)

Make sure you have AWS credentials configured (`aws configure` or via SSO), then:

```bash
amplify pull --appId <YOUR_AMPLIFY_APP_ID> --envName <dev|prod>
```

This will regenerate `lib/amplifyconfiguration.dart` automatically.

### Option B — Copy from a team member

Ask a team member to share their `lib/amplifyconfiguration.dart`. The file looks like:

```dart
const amplifyconfig = '''{
  "UserAgent": "aws-amplify-cli/2.0",
  "Version": "1.0",
  "auth": { ... },
  "storage": { ... }
}''';
```

Place it at `lib/amplifyconfiguration.dart`.

---

## 4 — iOS setup

```bash
cd ios
pod install
cd ..
```

---

## 5 — macOS setup (desktop / macOS target)

```bash
cd macos
pod install
cd ..
```

---

## 6 — Android setup

No extra steps are required. The Gradle wrapper will download the correct Gradle version on first build.

> If you see a `local.properties` error, create `android/local.properties` with:
> ```properties
> sdk.dir=/Users/<your-username>/Library/Android/sdk
> ```

---

## 7 — Run the app

### Mobile (iOS simulator or device)

```bash
flutter run -d ios
```

### Android emulator or device

```bash
flutter run -d android
```

### Web

```bash
flutter run -d chrome
```

### macOS desktop

```bash
flutter run -d macos
```

---

## 8 — Build for production

| Target | Command |
|---|---|
| Android APK | `flutter build apk --release` |
| Android App Bundle | `flutter build appbundle --release` |
| iOS | `flutter build ios --release` |
| Web | `flutter build web --release` |
| macOS | `flutter build macos --release` |

Web output is written to `build/web/`. See `deploy.sh` for the deployment workflow.

---

## Project structure

```
lib/
├── main.dart                  # App entry point & Amplify init
├── amplifyconfiguration.dart  # AWS config (not in source control)
├── global_data.dart           # Shared constants & widget catalogue
├── ble_manager.dart           # Bluetooth LE session manager
├── admin/                     # Admin-only pages
├── auth/                      # Login / registration pages
├── mainpages/                 # Core app pages (Home, Insights, …)
├── services/                  # API & data-processing helpers
├── utils/                     # Utility functions
└── widgets/                   # Reusable UI components
amplify/                       # Amplify CLI back-end definitions
assets/images/                 # App icons & SVGs
android/ ios/ macos/ web/      # Platform-specific shell projects
```

---

## Environment variables / secrets

| Item | Where used | How to obtain |
|---|---|---|
| `lib/amplifyconfiguration.dart` | Amplify Auth + Storage | `amplify pull` or team member |
| `android/local.properties` | Android SDK path | Local machine only |
| AWS credentials | `amplify pull`, S3 uploads | `aws configure` |

> **Never commit** `amplifyconfiguration.dart` or `local.properties` to source control.

---

## Troubleshooting

| Problem | Solution |
|---|---|
| `amplifyconfiguration.dart` not found | Run `amplify pull` (see Step 3) |
| Pod install fails on Apple Silicon | Run `arch -x86_64 pod install` or ensure Rosetta is installed |
| `flutter pub get` fails | Make sure Flutter SDK is on `PATH`: `flutter doctor` |
| BLE permissions denied on iOS | Check `NSBluetoothAlwaysUsageDescription` in `ios/Runner/Info.plist` |
| Android build fails with SDK path error | Create `android/local.properties` with correct `sdk.dir` |
| Web CORS errors with API Gateway | Confirm Amplify env is set to the correct region |

---

## Contributing

1. Create a feature branch: `git checkout -b feature/your-feature`
2. Commit with a descriptive message
3. Open a pull request against `main` (or `dev`)
4. At least one reviewer approval is required before merging

---

## License

See [LICENSE](LICENSE) for details.
