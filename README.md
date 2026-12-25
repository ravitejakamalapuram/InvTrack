# InvTrack 📊

> **Professional Investment Tracking for Alternative Assets**

InvTrack is a mobile-first investment tracking application designed for alternative investments like Fixed Deposits, P2P Lending, Gold, Chit Funds, and other illiquid assets. Unlike traditional portfolio trackers, InvTrack uses a **cash-flow based methodology** to provide professional-grade metrics (XIRR, MOIC, CAGR) for investments that don't have daily market prices.

[![Google Play](https://img.shields.io/badge/Google_Play-Get_it-3DDC84?logo=googleplay&logoColor=white)](https://play.google.com/store/apps/details?id=com.invtracker.inv_tracker)
[![Flutter](https://img.shields.io/badge/Built_with-Flutter-02569B?logo=flutter)](https://flutter.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Firestore-FFCA28?logo=firebase)](https://firebase.google.com)
[![License](https://img.shields.io/badge/License-All_rights_reserved-lightgrey.svg)](LICENSE)

**[Get InvTrack on Google Play](https://play.google.com/store/apps/details?id=com.invtracker.inv_tracker)** (Android). iOS is deferred until Android activation and retention targets are met.

<p>
  <img src="android/fastlane/metadata/android/en-US/images/phoneScreenshots/play_01_investments_list.png" width="18%" alt="Investments list" />
  <img src="android/fastlane/metadata/android/en-US/images/phoneScreenshots/play_02_investment_detail.png" width="18%" alt="Investment detail" />
  <img src="android/fastlane/metadata/android/en-US/images/phoneScreenshots/play_03_goals.png" width="18%" alt="Goals" />
  <img src="android/fastlane/metadata/android/en-US/images/phoneScreenshots/play_04_overview.png" width="18%" alt="Overview" />
  <img src="android/fastlane/metadata/android/en-US/images/phoneScreenshots/play_05_privacy_mode.png" width="18%" alt="Privacy mode" />
</p>

---

## ✨ Key Features

### 📈 Professional-Grade Metrics
- **XIRR (Extended Internal Rate of Return)** - Annualized returns with exact dates using Newton-Raphson method
- **MOIC (Multiple on Invested Capital)** - Total value / Total invested
- **CAGR (Compound Annual Growth Rate)** - Annualized growth rate
- **Absolute Returns** - Total profit/loss tracking

### 💰 Investment Management
- **Cash Flow Ledger** - Track INVEST, RETURN, INCOME, and FEE transactions
- **Lifecycle Management** - Open → Closed status for investments with end dates
- **Document Attachments** - Attach investment documents (files stay on your device; only metadata syncs to Firestore)
- **Bulk Import** - Import historical data via CSV files

### 🌍 Localization & Internationalization
- **Multi-Currency Support**: Record each investment in its own currency and see totals in your base currency, with automatic locale detection
- **Smart Date Formatting**: Adapts to your region (US, UK, India, Japan, etc.)
- **Locale-Aware Number Formatting**: Indian lakh/crore system, European formatting, etc.
- **Automatic Setup**: Detects your country on first login and configures currency, number format, and date format

See [LOCALIZATION.md](docs/LOCALIZATION.md) for detailed documentation.

### 🎯 Goal Tracking
- **Target Amount Goals** - Track progress towards financial targets
- **Monthly Income Goals** - Plan for passive income streams
- **Smart Projections** - Estimated goal completion dates based on your average monthly progress
- **Progress Milestones** - Celebrate 25%, 50%, 75%, 100% achievements

### 🔥 FIRE Number Calculator
- **Financial Independence Tracking** - Calculate your FIRE number using real (inflation-adjusted) returns
- **Accurate Calculations** - Uses Fisher equation for mathematically correct projections
- **Today's Money** - FIRE numbers shown in today's purchasing power for clarity
- **India-Focused Defaults** - Optimized for Indian investors (INR, 6% inflation, 12% returns)
- **Retirement Planning** - Track progress towards early retirement with realistic goals

### 🔔 Smart Notifications
- Investment milestones (1.5x, 2x, 3x, 5x, 10x of invested capital)
- Goal progress alerts (25%, 50%, 75%, 100%)
- Stale investment warnings
- Goal at-risk notifications
- Idle investment alerts
- And more...

### 🔒 Privacy & Security
- **Privacy Mode** - Hide sensitive amounts with one tap
- **Offline-First** - Works offline after first sign-in (Firestore offline persistence); changes sync when you're back online
- **Your Data, Your Control** - Data isolated to your account via Firestore security rules (shared project, per-user access only)
- **Secure PIN Storage** - App-lock PIN hash kept in Keystore-backed FlutterSecureStorage (the offline data cache is not encrypted by the app)
- **Analytics Privacy** - Analytics events are designed to send amount ranges, never exact values (analytics is tied to your user ID; see Tech Stack)
- **Security Practices** - Designed with reference to the OWASP Mobile Application Security Verification Standard (MASVS); not independently audited or certified

### 🌐 Multi-Device Sync
- **Real-time Sync** - Automatic sync across all your devices
- **Conflict Resolution** - Smart handling of offline changes
- **Firebase Firestore** - Cloud database with offline persistence

### 🎨 Beautiful UI/UX
- **Premium Design** - Inspired by modern fintech apps
- **Dark Mode** - Full dark theme support
- **Accessibility** - Screen reader support, designed with reference to WCAG; not independently audited
- **Smooth Animations** - Delightful micro-interactions

---

## 🚀 Development Setup

Seeing the source does not grant a licence to use it (see [License](#-license)). These steps are for people the owner has given permission to work on the code.

### Prerequisites
- Flutter and Dart at the versions CI uses: the Flutter version is pinned in [`release.yaml`](release.yaml) and the Dart constraint is in [`pubspec.yaml`](pubspec.yaml)
- Firebase account (free tier works)
- Android Studio (the app ships on Android; the `ios/` folder is kept for a later release)

### Installation

1. **Clone the repository**
   ```bash
   git clone https://github.com/ravitejakamalapuram/InvTrack.git
   cd InvTrack
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Set up Firebase**
   - Create a new Firebase project at [console.firebase.google.com](https://console.firebase.google.com)
   - Enable Google Sign-In in Authentication
   - Enable Firestore Database
   - Download `google-services.json` (Android) and `GoogleService-Info.plist` (iOS)
   - Place them in the appropriate directories:
     - Android: `android/app/google-services.json`
     - iOS: `ios/Runner/GoogleService-Info.plist`

4. **Configure Firestore Security Rules**

   Use [`firestore.rules`](firestore.rules) from this repository. Production deploys it with the `deploy-firestore-rules` workflow; for your own Firebase project, deploy the same file.

5. **Generate the localisation files and run the app**
   ```bash
   flutter gen-l10n

   # Run on connected device/emulator
   flutter run

   # Run in release mode
   flutter run --release
   ```

---

## 📱 Get the App

InvTrack is live on Google Play: [play.google.com/store/apps/details?id=com.invtracker.inv_tracker](https://play.google.com/store/apps/details?id=com.invtracker.inv_tracker).

---

## 🏗️ Architecture

InvTrack follows **Clean Architecture** principles with a feature-first folder structure:

```
lib/
├── core/                    # Shared utilities, theme, widgets
│   ├── analytics/          # Firebase Analytics & Crashlytics
│   ├── calculations/       # XIRR, CAGR, MOIC calculations
│   ├── error/              # Error handling & exceptions
│   ├── notifications/      # Smart notification system
│   ├── theme/              # App theme & design tokens
│   └── widgets/            # Reusable UI components
├── features/               # Feature modules
│   ├── auth/              # Google Sign-In authentication
│   ├── investment/        # Investment CRUD & analytics
│   ├── goals/             # Goal tracking & projections
│   ├── fire_number/       # FIRE calculator
│   ├── overview/          # Dashboard & analytics
│   ├── settings/          # App settings & data management
│   └── ...
└── main.dart              # App entry point
```

### Tech Stack
- **Framework**: Flutter (version pinned in `release.yaml`)
- **Release version**: comes from the git release tag (`release.yaml` derives it); `version:` in `pubspec.yaml` is not the source
- **State Management**: Riverpod
- **Database**: Firebase Firestore (offline-first)
- **Authentication**: Firebase Auth (Google Sign-In)
- **Documents**: stored on-device (metadata in Firestore)
- **Analytics**: Firebase Analytics and Performance Monitoring (tied to user ID; opt out in Settings → Privacy)
- **Crash Reporting**: Firebase Crashlytics (opt out in Settings → Privacy)
- **Ads / Consent**: Google Mobile Ads (no ads shown in this version; Ad privacy choices in Settings → Privacy)
- **Routing**: GoRouter
- **Charts**: fl_chart
- **Local Storage**: FlutterSecureStorage, SharedPreferences

### Key Design Patterns
- **Repository Pattern** - Abstract data layer
- **Provider Pattern** - Riverpod for state management
- **Offline-First** - Firestore persistence with timeout-based writes
- **Error Hierarchy** - `AppException` base with typed exceptions
- **Clean Architecture** - Domain/Data/Presentation layers

---

## 🧪 Testing

```bash
# What pull-request CI runs (golden tests excluded)
flutter test --exclude-tags=golden

# Run specific test suites
flutter test test/features/investment/
flutter test test/core/calculations/

# Run with coverage
flutter test --coverage

# Golden tests (these also run nightly)
flutter test --tags golden test/golden
# Never run --update-goldens locally: the PNGs must be rendered on Linux (CI), not macOS.
# Regenerate with: gh workflow run nightly.yml --ref <branch> -f update_goldens=true
# then `gh run download <run-id> -n updated-goldens` and copy the PNGs into test/golden.

# Integration tests (Android device or emulator)
flutter test integration_test/app_test.dart
```

**Test Stats:**
- ✅ Thousands of automated tests run on every pull request (`flutter test --exclude-tags=golden`)
- ✅ Static analysis runs in CI with warnings treated as errors (`flutter analyze --fatal-warnings`)
- ✅ Golden tests for theme and widgets run only in the nightly workflow ([`nightly.yml`](.github/workflows/nightly.yml)), not on pull requests
- ✅ Critical integration flows run nightly on an Android emulator

---

## 📚 Documentation

- **[Review action plan](docs/review-2026-10/ACTION_PLAN.md)** and **[findings](docs/review-2026-10/FINDINGS.md)** - The current plan of record (October 2026 review)
- **[Financial data model](docs/FINANCIAL_DATA_MODEL.md)** - Ledger, valuation and currency rules
- **[Currency conversion architecture](docs/CURRENCY_CONVERSION_ARCHITECTURE.md)** - How cash flows are converted to your base currency
- **[Localization](docs/LOCALIZATION.md)** and **[currency localization guide](docs/CURRENCY_LOCALIZATION_GUIDE.md)** - Number, date and currency formatting
- **[Notifications](docs/NOTIFICATIONS_KT.md)** - How the notification system works
- **[FIRE Number Guide](docs/fire-number-kt.md)** - FIRE calculator documentation
- **[Bulk Import Guide](docs/BULK_IMPORT_GUIDE.md)** - CSV import instructions
- **[Accessibility](docs/ACCESSIBILITY.md)** - Accessibility guidance
- **[Store listing runbook](docs/UPDATE_STORE_LISTING.md)** and **[CI/CD workflows](.github/workflows/README.md)** - Releasing and the Play listing
- **[Archive](docs/archive/)** - Older status reports, specs and plans. They are kept for history and may not describe the current code.

---

## 🤝 Contributing

Please open an [issue](https://github.com/ravitejakamalapuram/InvTrack/issues) before sending a pull request. All rights are reserved (see [License](#-license)), so code contributions are accepted only after the owner agrees to them.

Development workflow:

1. Create a feature branch (`git checkout -b feature/amazing-feature`)
2. Follow the coding standards in `CLAUDE.md` and `.augment/rules/invtrack_rules.md`
3. Write tests for new features
4. Run static analysis (`flutter analyze --fatal-warnings --no-fatal-infos`) and the tests (`flutter test --exclude-tags=golden`)
5. Commit with a conventional-commit message (`git commit -m 'feat: add amazing feature'`); release notes are generated from these
6. Push the branch and open a Pull Request

### 🤖 AI-Powered Code Review

Pull requests are reviewed with **CodeRabbit** (configured in [`.coderabbit.yaml`](.coderabbit.yaml)). Reviews are not automatic: ask for one by commenting `@coderabbitai review` on the pull request.

---

## 📄 License

Copyright (c) 2025-2026 Raviteja Kamalapuram. All rights reserved.

The source code is visible so it can be read and reviewed. No licence to use, copy, modify or distribute it is granted. See the [LICENSE](LICENSE) file.

---

## 🙏 Acknowledgments

- **Flutter Team** - Amazing framework
- **Firebase Team** - Excellent backend services
- **Riverpod** - Elegant state management
- **fl_chart** - Beautiful charts
- **Augment Code** - AI-powered development assistance

---

## 📞 Contact & Support

- **Developer**: Raviteja Kamalapuram
- **GitHub**: [@ravitejakamalapuram](https://github.com/ravitejakamalapuram)
- **Issues**: [GitHub Issues](https://github.com/ravitejakamalapuram/InvTrack/issues)
- **Support email**: [support@invtracker.app](mailto:support@invtracker.app)
- **Website**: https://ravitejakamalapuram.github.io/invtrack.html
- **Privacy policy**: https://ravitejakamalapuram.github.io/privacy/invtrack.html
- **Delete your account**: in the app, Settings > Data & Account > Delete Account; on the web (no app needed; sign in with Google, and withdraw the request there if you change your mind): https://ravitejakamalapuram.github.io/delete/invtrack.html; or email the support address from the email you sign in with

---

## 🗺️ Status and Plans

The app is live on Google Play (Android). The core product is built: investment and cash-flow tracking, XIRR/MOIC/CAGR, goals, the FIRE number, smart notifications and multi-device sync.

What is being worked on now, and in what order, is in the [review action plan](docs/review-2026-10/ACTION_PLAN.md). iOS is deferred until Android activation and retention targets are met.

---

**Made with ❤️ in India**
