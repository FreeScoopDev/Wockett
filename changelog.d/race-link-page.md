### Added
- A web page for race links (`wockett.app/r/?id=…`), built like the challenge
  page. Every race invite is a link, often to someone without the app, so the
  page has to explain the race and offer the App Store: it shows the race's
  emoji, title, step target, when it starts (or that it is under way or over),
  how many racers are in and whether joining is still open. It never shows a
  racer's name or step total. A record outside the app's bounds, a suspended
  author or a failed fetch leaves a generic "Wockett race" page, which is
  also what everyone sees until the Race record types are deployed to
  Production. The association file gains `/r/` so the link opens the app
  where it is installed (the app side comes with the race screens).
