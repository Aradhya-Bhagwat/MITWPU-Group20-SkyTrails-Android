# SkyTrails Flutter Migration Tracker

## Stage 1: Home, Login & Signup Screens (Completed)

### 1. Screens Migrated
- **Start / Auth Container** (`lib/features/auth/screens/start_screen.dart`) — ported from `StartViewController` (`Onboard.storyboard`)
- **Login (Email OTP)** (`lib/features/auth/screens/login_view.dart`) — ported from `LoginViewController` (`Onboard.storyboard`)
- **Signup (Email OTP)** (`lib/features/auth/screens/signup_view.dart`) — ported from `SignUpViewController` (`Onboard.storyboard`)
- **Terms & Conditions** (`lib/features/auth/screens/terms_screen.dart`) — ported from `TermsAndConditionsViewController`
- **Home Dashboard** (`lib/features/home/screens/home_screen.dart`) — ported from `HomeViewController` (`Home.storyboard`)
- **Root Tab Navigation Shell** (`lib/features/navigation/root_tab_shell.dart`) — ported from `RootTabBarController` (`Main.storyboard`) with guest-accessible Home and auth-gated Watchlist / Identification tabs
- **Shared Supporting Views**:
  - `ProfileLocationHeader` (`lib/core/widgets/profile_location_header.dart`) — ported from `ProfileLocationHeaderView`
  - `LocationPickerSheet` (`lib/core/widgets/location_picker_sheet.dart`) — ported from `LocationPickerViewController`
  - `InAppBrowserScreen` (`lib/core/widgets/in_app_browser_screen.dart`) — ported from `InAppBrowserViewController`

### 2. Swift Files & Components Inspected
- `Onboard/Controller/StartViewController.swift`, `LoginViewController.swift`, `SignUpViewController.swift`, `TermsAndConditionsViewController.swift`
- `Onboard/View/Onboard.storyboard`, `OTPInputView.swift`, `terms_and_conditions.html`
- `Onboard/Model/SupabaseConfig.swift`, `SupabaseAuthService.swift`, `UserSession.swift`, `User.swift`, `DeviceSessionService.swift`, `UserSyncService.swift`, `KeychainManager.swift`
- `Home/Controller/HomeViewController.swift` and cells (`NewMigrationCollectionViewCell.swift`, `SubcardViewCell.swift`, `UpcomingBirdsCollectionViewCell.swift`, `SpotsToVisitCollectionViewCell.swift`, `NewsCollectionViewCell.swift`, `PredictionButtonCollectionViewCell.swift`, `SectionHeaderCollectionReusableView.swift`)
- `Home/Model/HomeManager.swift`, `HomeDomainModels.swift`, `NewsService.swift`, `home_data.json`, `MLdata.json`
- `Features/Predictions/Services/SkyTrailsAPIService.swift`, `PredictionModels.swift`
- `Shared/Views/ProfileLocationHeaderView.swift`, `LocationPickerViewController.swift`, `InAppBrowserViewController.swift`
- `RootTabBarController.swift`, `Info.plist`

### 3. Flutter Files Created or Modified
- `pubspec.yaml` (added dependencies & asset declarations)
- `android/app/src/main/AndroidManifest.xml` (added `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`)
- `lib/main.dart`
- `lib/core/config/supabase_config.dart`
- `lib/core/theme/app_theme.dart`
- `lib/core/services/location_service.dart`
- `lib/core/services/image_service.dart`
- `lib/core/services/device_session_service.dart`
- `lib/core/widgets/profile_location_header.dart`
- `lib/core/widgets/location_picker_sheet.dart`
- `lib/core/widgets/in_app_browser_screen.dart`
- `lib/features/auth/models/user_model.dart`
- `lib/features/auth/services/auth_service.dart`
- `lib/features/auth/services/user_sync_service.dart`
- `lib/features/auth/services/user_session.dart`
- `lib/features/auth/widgets/otp_input_field.dart`
- `lib/features/auth/screens/start_screen.dart`
- `lib/features/auth/screens/login_view.dart`
- `lib/features/auth/screens/signup_view.dart`
- `lib/features/auth/screens/terms_screen.dart`
- `lib/features/home/models/home_models.dart`
- `lib/features/home/services/skytrails_api_service.dart`
- `lib/features/home/services/news_service.dart`
- `lib/features/home/services/home_repository.dart`
- `lib/features/home/widgets/your_area_card.dart`
- `lib/features/home/widgets/prediction_action_card.dart`
- `lib/features/home/widgets/upcoming_bird_card.dart`
- `lib/features/home/widgets/spot_to_visit_card.dart`
- `lib/features/home/widgets/news_card.dart`
- `lib/features/home/widgets/section_header.dart`
- `lib/features/home/screens/home_screen.dart`
- `lib/features/navigation/root_tab_shell.dart`
- `test/widget_test.dart`

### 4. Authentication & Supabase Integration Details
- Uses existing Supabase project (`SUPABASE_URL` & `SUPABASE_ANON_KEY` configurable via `--dart-define`, defaulting to the iOS `Info.plist` public values; no service-role keys).
- **Login / Signup**: Email OTP (`signInWithOtp` / `verifyOTP` with 6-digit `OtpInputField`, 60s resend cooldown, `check_user_email_exists` RPC with `users` table fallback).
- **User Sync & Device Limit**: Upserts `public.users` (`onConflict: user_id`) and registers/validates `user_device_sessions` (max 2 active devices).
- **Session Persistence & Logout**: Persists session tokens in `flutter_secure_storage` and user profile in `shared_preferences`; includes Logout action in the authenticated account sheet.
- **Home Data**: Calls Edge Functions (`fetch-weekly-trends`, `get-nearby-birds`), PostgREST tables (`regional_trends`, `grid_hotspots`, `birds`, `news_cache`), and Storage (`bird/bird_manifest.json`), with offline fallback to `assets/data/home_data.json` and `assets/data/ml_data.json`.

### 5. Assets Reused
- `assets/images/brand_logo.png` (`Brand_Logo.imageset`)
- `assets/images/default_profile.png` (`defaultProfile.imageset`)
- `assets/images/feather.png` (`feather.imageset`)
- `assets/images/terrain_*.png` (`Terrain_*.imageset`)
- `assets/html/terms_and_conditions.html`
- `assets/data/home_data.json`, `assets/data/ml_data.json`

### 6. Tests Performed & Results
- `flutter analyze`: Verified (see final report for exact issue count).
- `flutter test`: Automated unit & widget tests in `test/widget_test.dart` covering email validation, 0.5° grid calculation, `StartScreen` segment switching, Login/Signup validation dialogs, and `OtpInputField` digit entry.

### 7. Issues / Missing Configurations
- Windows desktop plugin builds require Windows Developer Mode symlink support (`start ms-settings:developers`).
- Live Android emulator/device runtime testing was not executed because no Android device/emulator was attached in the current environment.
- OAuth redirect (`skytrails://auth/callback`) deep-linking for Google/Apple Sign-In is not yet wired on Android/iOS manifests (the iOS `LoginViewController` / `SignUpViewController` UI uses Email OTP).

### 8. Remaining Work (Future Stages)
- Home drill-down & Prediction screens (`AllSpots`, `AllUpcomingBirds`, `PredictMap`, `PredictInput`, `PredictOutput`, `BirdSelection`, `BirdDateInput`, `Birdspred`, `BirdInformation`).
- Watchlist module (Dashboard, Custom/Shared/Smart Watchlists, Rules, Sightings, Local SQLite/Drift sync).
- Identification module (Multi-step Wizard, 14-layer Canvas, Scoring, History).
- Profile module (`ProfileView`, `EditProfile`, `ProfileSettings`, `MigrationGameView`).


---

## Stage 2: Watchlist Module (Completed)

### 1. Watchlist Functionality Analysed & Migrated
- **Watchlist Dashboard** (`lib/features/watchlist/screens/watchlist_home_screen.dart`) — ported from `WatchlistHomeViewController`:
  - `Summary` section (`MyWatchlistSummaryCard` with dual slideshow timers, "To observe" / "Observed" counters, empty-state message, plus `Log Observation` and `Species to observe` action cards; switches to 3 empty-state action cards when user has no watchlists or entries).
  - `Curated Watchlists` horizontal carousel with `+` create button, `>` chevron to grid view, empty-state bird illustration (`watchlist_empty_bird.png`), and long-press Edit/Delete sheet.
  - `Shared Watchlists` section with `+` create button, `>` chevron, and long-press Edit/Delete sheet.
- **Curated & Shared Grids** (`lib/features/watchlist/screens/custom_watchlists_grid_screen.dart`) — ported from `CustomWatchlistViewController` & `SharedWatchlistsViewController` (search, sort by Name A-Z/Z-A/Most Observed, responsive 2–3 column grid).
- **Smart Watchlist Entries** (`lib/features/watchlist/screens/smart_watchlist_screen.dart`) — ported from `SmartWatchlistViewController` (`All` / `Observed` / `To observe` segmented filter, search, 7-mode sort menu, swipe-to-delete, upcoming reminder toggle, and 10-bird recommendations when My Watchlist is empty).
- **Species Selection** (`lib/features/watchlist/screens/species_selection_screen.dart`) — ported from `SpeciesSelectionViewController` + `SpeciesSelectionCoordinator` (multi-select searchable species list with sequential `UnobservedDetailScreen` loop).
- **Create / Edit Watchlist** (`lib/features/watchlist/screens/edit_watchlist_screen.dart`) — ported from `EditWatchlistDetailViewController` (title validation, toggleable Date Range / Location Radius / Bird Shape rules, Clear All & Delete actions).
- **Plan & Log Sighting Details** (`lib/features/watchlist/screens/unobserved_detail_screen.dart`, `observed_detail_screen.dart`) — ported from `UnobservedDetailViewController` & `ObservedDetailViewController` (date pickers, location picker, notes, `image_picker` photo upload, and `"<Month> watchlist"` auto-create prompt when no curated watchlist matches).

### 2. Original iOS Files Inspected
- `Watchlist/Controller/WatchlistHomeViewController.swift`, `SmartWatchlistViewController.swift`, `CustomWatchlistViewController.swift`, `SharedWatchlistsViewController.swift`, `EditWatchlistDetailViewController.swift`, `SpeciesSelectionViewController.swift`, `UnobservedDetailViewController.swift`, `ObservedDetailViewController.swift`
- `Watchlist/Controller/Cells/MyWatchlistCollectionViewCell.swift`, `BirdSmartCell.swift`, `CustomWatchlistCollectionViewCell.swift`, `WatchlistActionCell.swift`
- `Watchlist/Model/WatchlistModel.swift`, `WatchlistDomainModels.swift`, `Services/RuleMatchingService.swift`, `Services/WatchlistSortingService.swift`, `Sync/Model/SyncModels.swift`

### 3. Flutter Files Created or Modified (Stage 2)
- `pubspec.yaml` (added `sqflite`, `path`, `image_picker`)
- `lib/features/watchlist/models/watchlist_models.dart`
- `lib/features/watchlist/services/watchlist_database.dart`
- `lib/features/watchlist/services/watchlist_rule_service.dart`
- `lib/features/watchlist/services/watchlist_sync_service.dart`
- `lib/features/watchlist/services/watchlist_repository.dart`
- `lib/features/watchlist/widgets/watchlist_image_helper.dart`
- `lib/features/watchlist/widgets/my_watchlist_summary_card.dart`
- `lib/features/watchlist/widgets/watchlist_action_card.dart`
- `lib/features/watchlist/widgets/custom_watchlist_card.dart`
- `lib/features/watchlist/screens/watchlist_home_screen.dart`
- `lib/features/watchlist/screens/custom_watchlists_grid_screen.dart`
- `lib/features/watchlist/screens/smart_watchlist_screen.dart`
- `lib/features/watchlist/screens/species_selection_screen.dart`
- `lib/features/watchlist/screens/edit_watchlist_screen.dart`
- `lib/features/watchlist/screens/unobserved_detail_screen.dart`
- `lib/features/watchlist/screens/observed_detail_screen.dart`
- `lib/features/navigation/root_tab_shell.dart` (wired Tab 1 to `WatchlistHomeScreen`)
- `test/widget_test.dart` (added Watchlist rule/sorting & widget tests)

### 4. Data Storage & Supabase Integration
- **Local SQLite (`sqflite`)**: Mirrors iOS SwiftData tables (`birds`, `bird_shapes`, `watchlists`, `watchlist_entries`, `watchlist_rules`, `watchlist_shares`, `observed_bird_photos`) with `user_id` scoping, `deleted_at` soft-deletes, and `sync_status` dirty tracking. Seeds `birds` & `bird_shapes` from `assets/data/bird_database.json`.
- **Supabase Sync (`WatchlistSyncService`)**: Pulls owned & shared watchlists, entries, rules, and photos on Watchlist load/login, pushes creates/updates/deletes, and uploads observed bird photos to the `photos` storage bucket (`<userId>/<filename>`).

### 5. Assets Reused
- `assets/images/watchlist_empty_bird.png` (`watchlist_empty_bird .imageset`)
- `assets/data/bird_database.json`

### 6. Tests Performed & Results (Stage 2)
- `flutter analyze` and `flutter test` executed after final edits (6/6 tests passing, 0 analyzer issues).

### 7. Known Issues & Pending Tasks
- Live Android emulator/device runtime testing was not executed because no Android device/emulator was attached.
- Background `WorkManager` periodic sync and local reminder notification scheduling (`flutter_local_notifications`) are deferred for future polish/stages.
- **Remaining**: Identification module and Profile module.


---

## Stage 3: Bird Identification Module (Completed)

### 1. Original iOS Implementation & ML Verification
- **Important Verification**: Direct inspection of `SkyTrails/SkyTrails/Identification/` confirmed that **the original iOS application does NOT contain any `.mlmodel`, `.mlpackage`, `.tflite`, `CoreML`, or `Vision` camera/gallery image-classification model**.
- Instead, the iOS Identification module is a **multi-step guided feature-matching wizard** (`IdentificationViewController` -> `DateandLocationViewController` -> `IdentificationSizeViewController` -> `IdentificationShapeViewController` -> `IdentificationFieldMarksViewController` -> `GUIViewController` -> `ResultViewController`, plus `IdentificationHistoryListViewController`) backed by deterministic weighted scoring (`IdentificationManager.runFilter()`), `ColorFamilyMatcher` (HSB color-family & adjacency scoring), `pow(relativeScore, 1.5)` precision ranking, and `bird_database.json` + Supabase `identification-assets` / `identification-shapes` manifests.

### 2. Original iOS Files Inspected
- `Identification/Controller/IdentificationViewController.swift`, `DateandLocationViewController.swift`, `IdentificationSizeViewController.swift`, `IdentificationShapeViewController.swift`, `IdentificationFieldMarksViewController.swift`, `GUIViewController.swift`, `ResultViewController.swift`, `IdentificationHistoryListViewController.swift`
- `Identification/Model/IdentificationManager.swift`, `IdentificationModels.swift`, `IdentificationFlowTypes.swift`, `ColorFamilyMatcher.swift`, `IdentificationSyncService.swift`, `bird_database.json`

### 3. Flutter Files Created or Modified (Stage 3)
- `lib/features/watchlist/services/watchlist_database.dart` (updated `bird_database.json` `reference_data.shapes` parsing)
- `lib/features/identification/models/identification_models.dart`
- `lib/features/identification/services/color_family_matcher.dart`
- `lib/features/identification/services/identification_image_service.dart`
- `lib/features/identification/services/identification_sync_service.dart`
- `lib/features/identification/services/identification_manager.dart`
- `lib/features/identification/screens/identification_home_screen.dart`
- `lib/features/identification/screens/identification_history_screen.dart`
- `lib/features/identification/screens/id_date_location_screen.dart`
- `lib/features/identification/screens/id_size_screen.dart`
- `lib/features/identification/screens/id_shape_screen.dart`
- `lib/features/identification/screens/id_field_marks_screen.dart`
- `lib/features/identification/screens/id_gui_screen.dart`
- `lib/features/identification/screens/id_result_screen.dart`
- `lib/features/navigation/root_tab_shell.dart` (wired Tab 2 to `IdentificationHomeScreen`)
- `test/widget_test.dart` (added `ColorFamilyMatcher`, `IdentificationManager.runFilter()`, and `IdSizeScreen` tests)

### 4. Watchlist Integration, Dependencies & Assets
- **Watchlist Integration**: `IdResultScreen` includes the `"Add to Watchlist"` action menu item, opening Stage 2's `UnobservedDetailScreen(bird: bird, shouldUseRuleMatching: true)`.
- **Dependencies**: No new third-party dependencies were required.
- **Assets Reused**: `assets/images/id_icn_*.png`, `assets/images/id_size_*.png`, `assets/data/bird_database.json`, plus Supabase Storage manifests (`identification-assets`, `identification-shapes`).

### 5. Tests Performed & Results (Stage 3)
- `flutter analyze` and `flutter test` executed after final edits.


---

## Stage 4: Final Integration, Testing & Verification

### 1. Cross-Module Integration & Refactoring
- **Shared Account & Logout Modal**: Extracted `lib/core/widgets/account_sheet.dart` (`AccountSheet.show`) to eliminate duplicate profile/logout modal code across `HomeScreen`, `WatchlistHomeScreen`, and `IdentificationHomeScreen`.
- **Root Tab Lifecycle & Android Back Handling** (`lib/features/navigation/root_tab_shell.dart`):
  - Added `PopScope` so pressing Android Back on Watchlist (Tab 1) or Identification (Tab 2) returns to Home (Tab 0) before exiting.
  - Added `UserSession` auth listener to reset `_selectedIndex = 0` and clear Identification flow state on logout, and trigger `WatchlistRepository.syncWithServer()` + `IdentificationManager.syncWithServer()` on sign-in.
  - Added `WidgetsBindingObserver` foreground resume check calling `DeviceSessionService.validateCurrentSession(userId)`.
- **Identification Cloud Pull Sync**: Added `IdentificationSyncService.pullSessions(userId)` and `IdentificationManager.syncWithServer()` to pull remote identification history into the local cache.
- **iOS Compatibility Permissions**: Added `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, and `NSCameraUsageDescription` to `ios/Runner/Info.plist`.

### 2. Final Verification Results
- `flutter analyze`: **No issues found!** (5.6s)
- `flutter test`: **10/10 tests passed!** (`test/widget_test.dart`)
- `flutter build apk --release`: **Blocked by missing local Android NDK** (`Android sdkmanager did not install NDK 28.2.13676358 into C:\Users\aradh\AppData\Local\Android\sdk`).
- **Emulator / Physical Device**: Not executed (no Android emulator/device or macOS/Xcode environment attached).
