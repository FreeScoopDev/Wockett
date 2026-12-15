### Internal
- `docs/ci.md` and `CLAUDE.md` said both Xcode Cloud workflows had been pinned
  to Xcode 27.2 since 2026-11-25. They had not: on 2026-12-15 both were still
  on Xcode 26.6, and the daily `CI Tests` workflow was disabled. The docs now
  say what is set and what has to change before April 2027, when uploads need
  the iOS 27 SDK.
