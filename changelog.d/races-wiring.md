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
  showed. While a race's track screen is up (and the app in front), every
  sync of that race is quiet, whoever started it (the list, coming to the
  front, a Health wake): it stores the standings and marks finishes but
  raises no ping for a change the person is looking at. A per-call flag
  could not do that, because the track's refresh joins one the list already
  started. A cancelled coordinator sync no longer holds its race, so a hung
  Health read can't block later refreshes, and it no longer uploads, stores
  or pings when it comes back late (a newer save could have been overwritten
  by an older one, or a stale pass pinged); a screen meeting a background
  sync of the same race waits for it (or its cancellation) and then syncs
  again.
