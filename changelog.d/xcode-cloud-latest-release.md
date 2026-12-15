### Internal
- Xcode Cloud's `Release Flow` now uses `Latest Release` for Xcode and macOS
  (set 2026-12-15), so release archives are built with the iOS 27 SDK that
  uploads need from April 2027. `docs/ci.md`, `CLAUDE.md` and the `tests.yml`
  header comment say so, and say to move the GitHub Actions Xcode selection
  when Apple releases a newer Xcode.
