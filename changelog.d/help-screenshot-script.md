### Internal
- The help page's screenshots retake themselves: `scripts/help_screenshots.sh`
  runs new opt-in UI tests (`HelpScreenshotTests`, skipped unless
  `WKT_HELP_SHOTS=1`) that drive to each screen from the seeded demo data on
  a simulator of its own, then shrinks, places and size-checks every image
  and rebuilds the page. A filter retakes one screenshot or one section.
  Until now every retake was done by hand, so the images went stale after
  each release. The few screens the demo data cannot reach are listed under
  "Still manual" in `docs/help/SCREENSHOTS.md`.
