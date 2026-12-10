### Internal
- Races keep moving while Wockett is closed: on the hourly Health step wake
  and the hourly background refresh, the phone uploads the racer's steps
  and the moment they crossed the target, reads the other racers, and
  remembers the standings it saw. Local notifications (never remote push)
  say when a race starts, when someone passes you (at most once every 3
  hours per race, several passers in one), when the first racer finishes,
  when you finish, 3 hours before the deadline (1 hour for a one-day race)
  and when the result is final. They arrive when the phone next wakes, so
  the words never claim they are live. A "Race updates" switch in Settings
  turns them all off and each race can be muted; sync carries on either
  way. Each wake does at most 3 races inside its own time limit, after the
  work that was already there, so steps, the widget and the other nudges
  are never held up. The screens that show races arrive separately.
  When Health can't be read (the phone is locked, which is when most
  wakes come), the phone skips its own upload but still reads the field:
  "someone finished" and "result final" still arrive, while a pass waits
  for the next wake that can read your steps (your last upload is usually
  behind your real total, so it would claim passes that never happened). A
  hidden racer is never named in a ping, not even by a private label, and
  a racer who has left never "passes" you. A wake that runs out of time
  stops before uploading or pinging, so nothing arrives late from it.
