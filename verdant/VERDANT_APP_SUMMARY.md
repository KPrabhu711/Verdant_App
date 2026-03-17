# Verdant Flutter App Summary

This document summarizes the **Flutter app only** in `verdant/` (not the external model training pipeline).

## 1) What the app does

Verdant is a rice-leaf diagnosis app with this core flow:

1. User captures/picks a leaf image.
2. App runs image quality checks.
3. App localizes/crops the leaf region.
4. App runs on-device TFLite classification.
5. If confidence is weak, app still chooses between top-2 candidates and continues.
6. App shows results immediately and fetches detailed guidance from Groq asynchronously.
7. App shows offline/asset-based buy options and external buy links.

The app is currently configured for **rice classes** from `assets/data/label_map.json`.

## 2) Runtime modes

## Mobile mode (real inference)
- Uses real TFLite model from `assets/models/classifier_mnv3.tflite`.
- Uses actual image processing + classification pipeline.

## Web mode (mock demo)
- Uses `web_mock/` flows to simulate predictions and details.
- Useful for UI testing on Chrome when native TFLite runtime is unavailable.

Mode selection is done by conditional import in `lib/main.dart`.

## 3) High-level architecture

## Real app route flow
- `/` Home
- `/capture` Camera/gallery selection and image picking
- `/processing` Runs quality + crop + classify pipeline
- `/quality-fail` Quality gate fail screen
- `/results` Diagnosis result + Groq details + buy options CTA
- `/buy-options` Filterable solution catalog and buy actions

There is no active abstain flow now; low-confidence predictions are auto-resolved from top-2.

## Service pipeline flow
- `QualityGateService.check()`
- `LeafLocalizationService.extractLeafCrop()`
- `ClassifierService.classify()`
- `PipelineService.run()` orchestrates all above
- `GroqService.getDiseaseInfo()` runs after results screen appears

---

## 4) File-by-file summary

## Entry and app shell

### `lib/main.dart`
- Initializes Flutter bindings.
- Loads `.env` (non-fatal if unavailable).
- Boots mobile app or web mock app via conditional imports.

### `lib/app_bootstrap_mobile.dart`
- Returns `VerdantApp` for mobile/native runtime.

### `lib/app_bootstrap_web.dart`
- Returns `VerdantWebDemoApp` for web demo runtime.

### `lib/app.dart`
- Main `MaterialApp` for mobile.
- Applies dark theme.
- Registers named routes and route argument guards.

## Config

### `lib/config/app_constants.dart`
- Central constants for model paths, thresholds, Groq settings, and limits.
- Includes quality thresholds, confidence/margin values, timeouts, and image size caps.

### `lib/config/app_theme.dart`
- Defines light and dark themes (app uses dark mode).
- Sets typography, card/button/chip styles, and palette.

## Models

### `lib/models/quality_result.dart`
- Quality result model + enum fail reasons.
- Includes user-facing message/tip mapping and serialization helpers.

### `lib/models/classification_result.dart`
- Classification DTOs (`ClassificationResult`, `TopPrediction`).
- Stores top label/confidence and top-3 list.

### `lib/models/disease_info.dart`
- Groq response model with treatment/safety/prevention structure.
- Includes robust parsing and fallback builder.

### `lib/models/catalog_item.dart`
- Buy catalog item model.
- Supports `purchaseLinks` (explicit links from JSON) and parsing helpers.

### `lib/models/issue_card.dart`
- Small generic model (`title`, `description`, `points`).
- Currently not central to runtime pipeline.

## Services

### `lib/services/image_quality_service.dart`
- Checks image quality in this order:
  - minimum size
  - blur (Laplacian variance)
  - exposure (mean brightness)
  - glare ratio
- Returns pass/fail with actionable user tips.

### `lib/services/leaf_localization_service.dart`
- HSV mask-based leaf extraction.
- Resize -> green mask -> erode/dilate -> largest connected component.
- Fallback center crop if mask confidence is weak.
- Pads crop and outputs 224x224 image.

### `lib/services/classifier_service.dart`
- Loads TFLite model and label map from assets.
- Validates model header and interpreter initialization.
- Runs inference in background isolate (`compute`).
- Preprocesses image to 224x224 and scales to `[0..1]`.
- Ensures output probabilities (applies softmax if needed).
- Builds top-3 predictions.
- If confidence/margin is weak, selects between top-1/top-2 (near-tie rule) and still returns a result.
- Contains rice-specific display name overrides.

### `lib/services/pipeline_service.dart`
- Orchestrates end-to-end processing:
  - resize oversized image (>10MB)
  - quality check
  - leaf crop extraction
  - classification
- Returns `PipelineResult` with `qualityFail` or `confident` status.

### `lib/services/groq_service.dart`
- Calls Groq chat completions HTTP endpoint.
- Reads API key from `.env`.
- Uses rice-focused prompt and strict JSON contract.
- Sanitizes fenced/extra text before JSON parse.
- Returns fallback guidance on network/time/parse failures.

### `lib/services/catalog_service.dart`
- Loads offline catalog from `assets/data/catalog.json`.
- Maps rice labels to recommended resource IDs.
- Handles label aliases and normalization.
- Supports sorting by organic/low-cost preference.

## Mobile screens

### `lib/screens/home_screen.dart`
- App entry screen with logo, paddy-focused copy, and two CTAs:
  - Take Photo
  - Upload from Gallery

### `lib/screens/capture_screen.dart`
- Requests camera permission when needed.
- Opens camera/gallery using `image_picker`.
- Navigates to processing screen with selected file.

### `lib/screens/quality_fail_screen.dart`
- Shows quality failure reason, guidance, and retake tips.
- Provides direct retry path back to capture.

### `lib/screens/processing_screen.dart`
- Shows staged processing status with spinner.
- Runs pipeline and routes to quality-fail or results.
- Shows model-load dialog with debug details in debug builds.

### `lib/screens/results_screen.dart`
- Displays predicted condition header, certainty badge, and crop preview.
- Triggers Groq details fetch non-blockingly.
- Shows skeleton while loading details.
- Renders rich guidance cards, severity chip, share action, and buy CTA.

### `lib/screens/buy_options_screen.dart`
- Shows recommended solutions for predicted label.
- Filter chips by type and preference toggle (persisted via SharedPreferences).
- Safety banner with improved dark text contrast.
- No nearest-shop button currently.

## Reusable widgets

### `lib/widgets/confidence_badge.dart`
- Qualitative confidence widget:
  - "Highly confident"
  - "Not very confident"

### `lib/widgets/disease_card_widget.dart`
- Swipeable, sectioned guidance UI (`PageView`) with styled gradient headers and icons.
- Sections include symptoms, confirm, immediate actions, treatment, prevention/escalation.

### `lib/widgets/resource_card_widget.dart`
- Catalog card UI with dosage, price, tags, notes.
- Buy actions:
  - uses `purchase_links` if present
  - falls back to Google search buy link
- Opens links externally via `url_launcher`.

### `lib/widgets/retake_tips_widget.dart`
- Shared visual tips grid used on quality-fail style screens.

## Web mock app

### `lib/web_mock/web_app.dart`
- Web-only app shell with route map for simulated flow.

### `lib/web_mock/web_models.dart`
- Arguments and enums for mock capture/processing/results states.

### `lib/web_mock/screens/web_home_screen.dart`
- Web demo entry with scenario selection and capture actions.

### `lib/web_mock/screens/web_capture_screen.dart`
- Browser image pick/camera simulation and fallback continue behavior.

### `lib/web_mock/screens/web_processing_screen.dart`
- Simulates processing timeline.
- Produces mock quality-fail or confident result.

### `lib/web_mock/screens/web_quality_fail_screen.dart`
- Mock quality fail UI + retry.

### `lib/web_mock/screens/web_results_screen.dart`
- Mock results page with same main widgets and buy options integration.

---

## 5) Assets and data

### `assets/models/classifier_mnv3.tflite`
- Runtime classifier model used by mobile inference.

### `assets/data/label_map.json`
- Current rice class map (class -> index), 10 classes.

### `assets/data/catalog.json`
- Offline resource catalog displayed in Buy Options.

### `assets/images/verdant_logo.png`
- App logo used on home screen.

### `.env`
- Holds `GROQ_API_KEY` for expert detail generation.

---

## 6) Platform/runtime configuration

### Android
- Permissions in `android/app/src/main/AndroidManifest.xml`:
  - CAMERA
  - READ_EXTERNAL_STORAGE
  - INTERNET
- Build config in `android/app/build.gradle.kts`:
  - `minSdk = 26`
  - ABI filter currently `arm64-v8a`

### iOS
- Camera and gallery usage descriptions in `ios/Runner/Info.plist`.

---

## 7) Dependency and compatibility notes

### `pubspec.yaml`
- Uses local path dependency for TFLite:
  - `tflite_flutter: path: third_party/tflite_flutter`

### `third_party/tflite_flutter`
- Vendored patch used for Dart/SDK compatibility in tensor byte access.

### `analysis_options.yaml`
- Excludes `third_party/**` from analyzer to avoid noise from vendored package internals.

---

## 8) Current behavior highlights

- App is **rice-focused** end-to-end (label mapping, prompt framing, recommendations).
- Quality gate is strict and user-friendly with actionable feedback.
- Abstain flow is removed from active runtime UX.
- Results guidance is card-based, swipeable, and dark-theme optimized.
- Buy options are functional with outbound links (Google fallback enabled).
