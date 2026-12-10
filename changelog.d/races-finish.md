### Added
- Races: the finish. The first time a race opens after you cross the line
  or after it ends, a short celebration plays once (a still picture with
  Reduce Motion) and leads to the result: a podium for 1st to 3rd (tied
  racers share a step), the full order with each racer's steps and, for
  finishers, how long they took from the start, your own row marked. A
  provisional result says how many racers it is waiting for and updates when
  the phone syncs; "nobody joined" and a race nobody finished (the leader at
  the deadline wins) each say what happened. Racers who left show as left,
  hidden racers as "Hidden racer", and private labels show as everywhere.
- Rematch: one tap makes the same race again (same preset or custom target
  and length, same name), starting tomorrow at 8:00, and opens the share
  sheet with its link. Wockett can't invite people itself, so the screen
  says to send the link; the finished race then shows "Rematch started" with
  a way into the new one on this phone.
- A share card of your own result: the race's name, your place, your steps,
  the target, how many raced and the days it took, in the Year in review
  card's style. It carries no other racer's name, label, emoji or total, is
  made on the phone and nothing is uploaded. It is offered once your place
  can't change any more (the result is final, or you finished and everyone
  has synced since).
- The Races screen marks finished races with your place, gold, silver or
  bronze for 1st to 3rd.

### Internal
- `RaceResult` builds the result from the core's standings (it ranks
  nothing itself); `RaceRematch` reads a race's preset back from its target
  and length; `RaceFinishMemory` keeps, on this phone only, which races have
  celebrated and which rematch came from which race. The Debug seed gains a
  won race, a provisional one, one nobody finished and one nobody joined.
