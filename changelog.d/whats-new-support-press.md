### Added
- The website has three new pages. **What's new** (`whats-new.html`) lists
  every version that reached the App Store, newest first, with an anchor per
  version; it is made by `scripts/whats_new.py` from
  `docs/_data/releases.json`, the same way the help page is made, so a
  release drafter can propose an entry and `--check` (in the Staff dashboard
  tests job) catches a page that drifted or a help/support link to an anchor
  that no longer exists. The help page's "New in" markers now link to the
  matching version there. **Support** (`support.html`) asks what the problem
  is about and shows the two or three help answers that usually solve it,
  then an email to support pre-filled with the topic and the details we
  always have to ask for (app version, device, iOS version); without
  JavaScript it is a plain list of every topic. The header's Support link
  goes there instead of straight to email, so people try the answers first.
  **Press kit** (`press.html`) gives writers a fact sheet, descriptions, the
  icon and screenshots to download, and a contact, so a review needs no
  back-and-forth. The footer links What's new and Press on every page.
