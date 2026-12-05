### Fixed
- The app's privacy manifest no longer declares a Device ID. Versions 1.14
  and 1.15 wrote a per-install ID on each challenge entry; since 1.16 every
  entry carries the same placeholder instead, so the app sends no device
  identifier, and the manifest should not say it does. The App Store privacy
  answers need the same change if they still list Device ID.
