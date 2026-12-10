### Added
- Races: reasons to race again. Eight Races badges join Streaks & Badges, in
  their own group, with the same pins, progress rings and celebration as
  the others: Off the Line (finish a race), First Win, Hat Trick (3 wins),
  Champion (10 wins), Podium Regular (top 3 five times, in races
  of 4 or more racers), Photo Finish (win
  by under 500 steps or 10 minutes), Comeback Kid (win after trailing the
  leader by a fifth of the target) and Full House (finish a race of 8).
- Your record against each racer, "You 3, BraveOtter42 1", counted over the
  final races you were both in by who placed higher (a tie counts for
  neither). It shows under the racer on a race's standings and on its
  result, with your private label when you set one; a hidden racer is only
  ever "Hidden racer".
- The Races screen gains "Your racing" (races won, races finished and your
  win streak once it reaches 2, with your best kept) and Rivals: everyone
  you have raced, most races together first, with your record. The You
  card on the Community hub already has its four numbers in a row, so races
  won are shown on the Races screen only.

### Changed
- Delete my community data also clears your race history and race
  standings on this iPhone (cancelling any race pings still scheduled), and
  says so before it starts.

### Internal
- Rewards are counted from a race history kept on this phone only
  (`RaceHistoryStore`, written once per race when its result goes final,
  from both the screens' refresh and the background sync), because the
  public race records can be deleted later. Nothing new is uploaded: no
  record type, no field, no public record of wins. A provisional result
  never counts. Badge Hunter keeps counting only the badges it counted
  before, so its rule is unchanged. The Debug seed (`-WKTRaceDemo`) adds
  seven past races so the rewards show on a Simulator.

### Fixed
- Opening a race from a link no longer leaves the Races screen redrawing
  without end and ignoring taps. The Races screen pushed the race while its
  own push was still animating; the navigation stack rebuilt the Races
  screen on every update during that animation, each rebuild changed it
  again, and the push never finished. The hub now pushes it through an
  Equatable wrapper, so a rebuild with the same link changes nothing. The
  race history is also covered by a test that the screens' refreshes and a
  background sync, all through the one coordinator, write a final race once,
  not at every refresh.
