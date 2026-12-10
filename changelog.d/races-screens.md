### Added
- Races: a step race between friends, joined only by its link. Community
  gains a Races card and a Races screen listing the races this phone is in
  (Running, Upcoming, Finished); there is no browsing or searching, so a race
  is only ever seen by people who were sent its link. Starting one takes a
  preset (Day dash, Weekend race, Week race, Long haul or Custom), a name, an
  emoji and a start time, then offers the share sheet. The race screen draws
  the course with each racer's emoji between the start line and the finish
  flag, the standings with when each racer last synced, and a headline saying
  your place and gap. Your steps are read from Health and uploaded when the
  screen opens, on pull to refresh and when the app comes to the front; a
  failure keeps the last standings and says so in one line.
- Private labels for racers ("Sam from work"), up to 20 characters, kept on
  this phone only and never uploaded or shared, because racers otherwise
  appear under generated names.
- Leave, cancel (creator, before the start), a delete request after the start
  (as for challenges), and Report for a race or a racer. Delete my data now
  removes race entries and the races you created that haven't started or
  only you are in.

### Internal
- `RaceLink` builds and reads `https://wockett.app/r/?id=…` by the same rule
  as `ChallengeLink`, with hostile-input tests. A Debug launch argument
  (`-WKTRaceDemo`, `-WKTRaceDemoJoin`, `-WKTRaceDemoOpen <name>`) seeds races
  in memory for screenshots without iCloud or Health.
