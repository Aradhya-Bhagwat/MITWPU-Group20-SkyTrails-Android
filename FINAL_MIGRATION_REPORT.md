# SkyTrails Flutter Migration — Final Report

## 1. Overall Migration Summary
SkyTrails has been migrated across four structured stages from the original Swift/UIKit/SwiftData iOS codebase (`MITWPU-Group20-SkyTrails-iOS`) into the Flutter project (`MITWPU-Group20-SkyTrails-Android`), preserving the original visual design, Supabase backend integration, offline-first persistence, and core user flows.

---

## 2. Screens & Features Migrated
| Module | Migrated Flutter Screens & Components | Original iOS Equivalent |
|---|---|---|
| **Auth & Onboarding** | `StartScreen`, `LoginView`, `SignupView`, `OtpInputField`, `TermsScreen`, `AccountSheet` | `StartViewController`, `LoginViewController`, `SignUpViewController`, `OTPInputView`, `TermsAndConditionsViewController` |
| **Home** | `HomeScreen`, `YourAreaCard`, `PredictionActionCard`, `UpcomingBirdCard`, `SpotToVisitCard`, `NewsCard`, `SectionHeader`, `ProfileLocationHeader`, `LocationPickerSheet`, `InAppBrowserScreen` | `HomeViewController`, `NewMigrationCollectionViewCell`, `SubcardViewCell`, `UpcomingBirdsCollectionViewCell`, `SpotsToVisitCollectionViewCell`, `NewsCollectionViewCell`, `ProfileLocationHeaderView`, `LocationPickerViewController`, `InAppBrowserViewController` |
| **Watchlist** | `WatchlistHomeScreen`, `CustomWatchlistsGridScreen`, `SmartWatchlistScreen`, `SpeciesSelectionScreen`, `EditWatchlistScreen`, `UnobservedDetailScreen`, `ObservedDetailScreen`, `MyWatchlistSummaryCard`, `WatchlistActionCard`, `CustomWatchlistCard` | `WatchlistHomeViewController`, `CustomWatchlistViewController`, `SharedWatchlistsViewController`, `SmartWatchlistViewController`, `SpeciesSelectionViewController`, `EditWatchlistDetailViewController`, `UnobservedDetailViewController`, `ObservedDetailViewController` |
| **Identification** | `IdentificationHomeScreen`, `IdentificationHistoryScreen`, `IdDateLocationScreen`, `IdSizeScreen`, `IdShapeScreen`, `IdFieldMarksScreen`, `IdGuiScreen`, `IdResultScreen` | `IdentificationViewController`, `IdentificationHistoryListViewController`, `DateandLocationViewController`, `IdentificationSizeViewController`, `IdentificationShapeViewController`, `IdentificationFieldMarksViewController`, `GUIViewController`, `ResultViewController` |
| **Navigation Shell** | `RootTabShell` (3 tabs, auth-gating on Tabs 1–2, Android `PopScope` back-to-home, logout reset, foreground session validation) | `RootTabBarController`, `SceneDelegate` |

---

## 3. Flutter Architecture
- `lib/core/`: App configuration (`SupabaseConfig`), Material 3 light/dark `AppTheme`, shared services (`LocationService`, `ImageService`, `DeviceSessionService`), and shared UI (`ProfileLocationHeader`, `LocationPickerSheet`, `InAppBrowserScreen`, `AccountSheet`).
- `lib/features/auth/`: `SkyTrailsUser`, `AuthService`, `UserSyncService`, `UserSession` (`ChangeNotifier`), `OtpInputField`, and Auth screens.
- `lib/features/home/`: `HomeModels`, `SkyTrailsApiService`, `NewsService`, `HomeRepository`, `HomeScreen`, and Home card widgets.
- `lib/features/watchlist/`: `WatchlistModels`, `WatchlistDatabase` (`sqflite`), `WatchlistRuleService`, `WatchlistSyncService`, `WatchlistRepository` (`ChangeNotifier`), and Watchlist screens/widgets.
- `lib/features/identification/`: `IdentificationModels`, `ColorFamilyMatcher`, `IdentificationImageService`, `IdentificationSyncService`, `IdentificationManager` (`ChangeNotifier`), and Identification wizard/history/result screens.
- `lib/features/navigation/`: `RootTabShell`.

---

## 4. Supabase Integration
- **Project**: Reuses the existing Supabase project (`SUPABASE_URL` and `SUPABASE_ANON_KEY` via `--dart-define` with iOS `Info.plist` public defaults; no service-role keys).
- **Auth**: Email OTP (`signInWithOtp`, `verifyOTP`), `check_user_email_exists` RPC, `users` upsert (`onConflict: user_id`), `user_device_sessions` (2-device limit).
- **Home**: Edge Functions (`fetch-weekly-trends`, `get-nearby-birds`), PostgREST (`regional_trends`, `grid_hotspots`, `hotspots_geo`, `birds`, `news_cache`), Storage (`bird/bird_manifest.json`).
- **Watchlist**: Bi-directional sync for `watchlists`, `watchlist_entries`, `watchlist_rules`, `watchlist_shares`, `observed_bird_photos`, and `photos` storage bucket uploads.
- **Identification**: Syncs `identification_sessions`, `identification_results`, `identification_candidates`, `identification_session_marks`, and fetches `identification-assets` / `identification-shapes` manifests.

---

## 5. Local Storage Implementation
- **SQLite (`sqflite`)**: Stores `birds`, `bird_shapes`, `watchlists`, `watchlist_entries`, `watchlist_rules`, `watchlist_shares`, and `observed_bird_photos` with `user_id` scoping, `deleted_at` soft-deletes, and `sync_status` dirty flags. Seeded from `assets/data/bird_database.json`.
- **Secure Storage & Preferences**: Auth tokens stored in `flutter_secure_storage`; user profile, news cache, location preferences, and identification history stored in `shared_preferences`.

---

## 6. ML Model Integration Status
- Direct inspection of the original iOS codebase confirmed **no `.mlmodel`, `.mlpackage`, `.tflite`, `CoreML`, or `Vision` image-classification model exists** in SkyTrails.
- The original iOS Bird Identification feature is a **guided attribute-matching wizard** powered by deterministic weighted scoring (`IdentificationManager.runFilter()`), `ColorFamilyMatcher` (HSB color-family & adjacency scoring), and a `pow(relativeScore, 1.5)` precision curve. This exact logic was migrated to Dart.

---

## 7. Dependencies (`pubspec.yaml`)
`material_ui`, `cupertino_icons`, `supabase_flutter`, `http`, `shared_preferences`, `flutter_secure_storage`, `geolocator`, `geocoding`, `webview_flutter`, `url_launcher`, `flutter_map`, `latlong2`, `uuid`, `sqflite`, `path`, `image_picker`.

---

## 8. Platform-Specific Configuration
- **Android** (`android/app/src/main/AndroidManifest.xml`): `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`.
- **iOS** (`ios/Runner/Info.plist`): `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`.

---

## 9. Testing & Build Results
- `flutter analyze`: **Passed** (`No issues found!`, 5.6s).
- `flutter test`: **Passed** (`10/10` unit & widget tests in `test/widget_test.dart`).
- `flutter build apk --release`: **Blocked by local environment** — Gradle failed at `android/build.gradle.kts` because NDK `28.2.13676358` is not installed in `C:\Users\aradh\AppData\Local\Android\sdk`.
- **Live Device / iOS Xcode Build**: Not executed in this environment (no Android device/emulator or macOS/Xcode environment attached).

---

## 10. Known Limitations & Remaining Tasks
- Install Android NDK `28.2.13676358` via Android Studio SDK Manager / `sdkmanager` to generate the release APK.
- Deferred secondary/future screens from the iOS app (not part of Stages 1–3 core scope): Home drill-down prediction map screens (`PredictMap`, `AllSpots`, `AllUpcomingBirds`, `Birdspred`), full `ProfileView` / `EditProfile` / `ProfileSettings` / `MigrationGameView`, background `WorkManager` periodic sync, and `flutter_local_notifications` upcoming-bird reminders.
