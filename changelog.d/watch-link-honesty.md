### Fixed
- Apple Watch: finishing from the watch no longer saves the activity and then
  shows the start screen with "iPhone not reachable" and no summary. The
  summary showed only if Finish's own reply arrived; the iPhone now sends the
  last saved activity with its state too, so the watch shows the summary
  either way, once, with one tap on the wrist. An activity finished on the
  iPhone, indoor ones included, now shows its summary on a watch that was
  showing it.
- Apple Watch: "iPhone not reachable" now appears only when the watch's
  connection says the iPhone is out of reach. A command that got an error or
  no answer in time says "No answer from your iPhone. Try again." instead,
  and keeps what the watch was showing.
- Apple Watch: opening the watch app no longer shows an old activity still
  counting. Each state from the iPhone carries when it was sent; one more
  than two minutes old is not shown as running until the iPhone answers.
- Apple Watch: when the iPhone cannot save on Finish, the watch says
  "Couldn't save. Finish on your iPhone." instead of only "Paused". Nothing
  is discarded.

### Internal
- The watch's connection decisions moved into `WatchRemoteLink`
  (WatchWalkLink.swift, compiled into both apps), so the unit tests cover
  them: double delivery of a finish, stale states at the limit, decoding
  between 1.20 and this build, and the notices. `WatchSessionModel` keeps
  only the WatchConnectivity plumbing. Every wire change is an optional
  field, so a 1.20 watch and this iPhone app (and the reverse) still read
  each other.
