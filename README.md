# Vector Keys

FunCity native macOS keyboard-practice prototype • 2026.12.17a

Vector Keys is designed around accessible keyboard practice and functional computer skills, with an original retro vector-space presentation. It is a prototype for review by players and occupational therapists, not a clinical assessment or treatment product.

## First playable build

- **Key Discovery** — identify a prompted letter, number or Space to activate a station.
- **Vector Navigator** — use the physical arrow keys to reach six beacons on a 5 × 5 grid.
- **Code Breaker** — enter visible two-to-four-key sequences, with gentle retries and increasing sequence length.
- Four experiences: Arcade (points), Adaptive, Therapy (descriptive results) and Senior (larger default prompts).
- Select starter, home-row, left/right, all-letter or number key groups; toggle keyboard hints and large prompts; choose mission count. Navigation always uses six beacons.
- Pause with Escape or the visible button; resume when ready. No countdown, sound effects or flashing animations.
- Session summary includes first-attempt key accuracy, incorrect presses, per-key results, mean completed-prompt time excluding pauses, and navigation actions. Arcade has points only, no persistent leaderboard.
- Input is limited to the focused application window during active practice; no global keyboard monitoring, no network use, and no stored player records. System Command/Control/Option shortcuts pass through. Key repeats are ignored. Letter prompts use the active macOS character mapping; the displayed keyboard is US QWERTY only.

## Build and run on Mac

Requires macOS 13+ and Xcode (CI uses macOS 15).

Open VectorKeys.xcodeproj, select the VectorKeys scheme and My Mac, then Command-R.

Command-line build:

    xcodebuild -project VectorKeys.xcodeproj -scheme VectorKeys -configuration Debug -derivedDataPath DerivedData -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
    open DerivedData/Build/Products/Debug/VectorKeys.app

Portable engine tests:

    bash scripts/test-engine.sh

## Release and verification

The macOS CI builds and tests the app and uploads an unsigned test artifact. After CI succeeds, configure the six Apple signing/notarization repository secrets already used by other FunCity games (names documented in dev-release.yml) and manually run the signed development release workflow. It publishes only after successful signing, notarization and ticket validation. Do not copy secrets into source control. FunCity launcher catalog integration must be performed separately.

Portable Swift engine tests and Swift syntax parsing passed locally before upload. macOS SDK type checking, Xcode project build, app icon generation, UI accessibility, keyboard hardware testing and signing/notarization require verification. First macOS CI and manual smoke test are release gates.

## Next phases

Individual key skill profiles, personalized practice, key-hold/release activities, alternate layouts, modifiers and shortcuts, text editing, standardized fixed measurement protocols, named players and protected persistence, shared FunCity reporting, and clinical/user validation. Shared patient data is deliberately not introduced in this first pass.
