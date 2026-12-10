### Added
- Races: the finish. The first time a race opens after you cross the line,
  or once an ended race's result can no longer change your place, a short
  celebration plays once (a still picture with Reduce Motion; VoiceOver's
  escape gesture closes it) and leads to the result. It waits for that
  because a provisional "You won!" could turn into 2nd when a late phone
  syncs, and it never plays twice. The result has a podium for 1st to 3rd
  (tied racers share a step) and the full order, your own row marked.
  Finishers were placed by how long they took, so their step on the podium
  shows that time and their row reads "Finished in 2 d 7 h 53 min · 23,100
  steps now"; everyone else was placed by steps and shows steps. Showing
  running totals beside places decided by time made 2nd look ahead of 1st. A
  provisional result says how many racers it is waiting for and updates when
  the phone syncs; "nobody joined" and a race nobody finished (the leader at
  the deadline wins) each say what happened. Racers who left show as left,
  hidden racers as "Hidden racer", and private labels show as everywhere.
- Rematch: one tap makes the same race again (same preset or custom target
  and length, same name), starting tomorrow at 8:00, and opens the share
  sheet with its link. Wockett can't invite people itself, so the screen
  says to send the link; the finished race then shows "Rematch started" with
  a way into the new one on this phone. If that rematch is cancelled or
  deleted, the next time the result opens or refreshes the line goes and
  Rematch is offered again (not when the phone is just offline).
- A share card of your own result: the race's name, your place, your steps,
  the target, how many raced and the days it took, in the Year in review
  card's style. It carries no other racer's name, label, emoji or total, is
  made on the phone and nothing is uploaded. It is offered once your place
  can't change any more (the result is final, or you finished and everyone
  has synced since).
- A race you left (on this or another phone) offers no celebration, share
  card or rematch.
- "Delete my community data" also clears what this iPhone keeps about races:
  private labels, celebrations shown and rematches started.
- The photo library permission text now covers any card you save, not only
  a walk's.
- The Races screen marks finished races with your place, gold, silver or
  bronze for 1st to 3rd.

### Internal
- `RaceResult` builds the result from the core's standings (it ranks
  nothing itself); `RaceRematch` reads a race's preset back from its target
  and length; `RaceFinishMemory` keeps, on this phone only, which races have
  celebrated and which rematch came from which race. The Debug seed gains a
  won race, a provisional one, one nobody finished and one nobody joined.
- Gold, silver and bronze are one design-system colour (`Color.podium`),
  used by challenges' leaderboards and races alike; race times share one
  day/hour/minute split (`RaceWording.split`).

### Fixed
- Opening a race from a link no longer leaves the Races screen redrawing
  without end and ignoring taps. The Races screen pushed the race while its
  own push was still animating; the navigation stack rebuilt the Races
  screen on every update during that animation, each rebuild changed it
  again, and the push never finished. The hub now pushes it through an
  Equatable wrapper, so a rebuild with the same link changes nothing.
- A podium step shows a finisher's whole time, minutes included, so two
  finishers in the same hour past the first day no longer read the same.
