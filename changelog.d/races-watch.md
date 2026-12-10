### Internal
- Races reach the Apple Watch. After each race sync the phone works out the
  one race that matters most (the running race with the nearest deadline,
  else the next one to start) and adds a small summary of it to the watch
  glance: title, emoji, my steps, the target, my place (and whether it is
  shared), how many racers, and when the phone worked it out. It travels
  with the steps and pets through the same send policy and 15-minute
  complication budget, so it costs no new transfer. A new "Race"
  complication draws Wockett's own ring, steps over the target with my
  place in the middle ("2nd", "=2nd" on a tie), and the rectangular one adds
  the title and the time left; with no race it is a quiet flag that opens
  the app. The numbers are the phone's last sync, not live watch steps, so
  anything older than 3 hours is drawn dimmed with its age, and the Watch
  app's read-only Race row says "As of" the time. The summary is optional
  in the payload: watches and phones from before races read each other's
  payloads as before, and a race a watch cannot read never costs it the
  steps and pets.
