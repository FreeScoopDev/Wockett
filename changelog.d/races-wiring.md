### Added
- A race's track screen has "Mute updates for this race" / "Unmute" in its
  menu, and says when the race is muted. The "Race updates" switch in
  Settings still covers every race; this is for one noisy race.

### Changed
- Tapping a race ping opens that race, also when the tap launches the app,
  so a ping always leads somewhere.
- Creating or joining a race schedules its start and "ending soon" pings at
  once instead of at the next background sync; leaving or cancelling removes
  them, and "Delete my community data" forgets every race's pings, stored
  standings and mutes too.
- Race pings name a racer by the private label you gave them (never for a
  hidden racer), so "Mum has passed you" instead of a generated name.

### Internal
- One sync path for races: the screens' refresh (`RaceSync.refresh`) now
  calls `RaceSyncCoordinator.syncRace`, so a foreground refresh uploads,
  stores the standings and decides pings by the same rules as a background
  wake, and the next wake doesn't ping again for what the screen already
  showed. A refresh of the race open on the track screen is quiet: it stores
  the standings but raises no ping for a change the person is looking at. A
  cancelled coordinator sync no longer holds its race, so a hung Health read
  can't block later refreshes; a screen meeting a background sync of the
  same race waits for it and then syncs again.
