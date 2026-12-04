#!/usr/bin/env python3
"""Renders the website's What's new page, docs/whats-new.html, from one file,
docs/_data/releases.json. Edit the JSON, never the page, then run this.

  python3 scripts/whats_new.py           # checks the JSON, writes docs/whats-new.html
  python3 scripts/whats_new.py --check   # exits 1 if the page and the JSON disagree,
                                         # or if a site link points at a missing anchor

Why a file: the same reason as the help page (scripts/help_page.py). A drafter
proposes an entry at each release, and a script can check it. Jekyll skips
folders that start with "_", so docs/_data/ is never served.

The JSON:
  releases[]  version ("1.21" or "1.8.1"), date ("YYYY-MM-DD", the day it
              reached the App Store), headline, items[] (2 to 6 plain bullets)
Newest first. Each version's anchor is "v" plus the version with dots as
hyphens (1.20 -> #v1-20): the help page's "New in" markers and other sites
link to it, so never change a version once published.
Markup in headline and items: __bold__ and [text](https://… | help.html#id).

--check also reads every page in docs/ (not staff/) for links to
help.html#id, whats-new.html#id and support.html#id and fails if the anchor
is missing, so a renamed help id cannot quietly break the support page.
Standard library only."""

import html
import json
import re
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs/_data/releases.json"
PAGE = ROOT / "docs/whats-new.html"
DOCS = ROOT / "docs"
SITE = "https://wockett.app"
APP_STORE = "https://apps.apple.com/app/id6794364736"
EMAIL = "support@wockett.app"
VERSION = re.compile(r"^\d+\.\d+(?:\.\d+)?$")
LINK = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")
MONTHS = ("January", "February", "March", "April", "May", "June", "July",
          "August", "September", "October", "November", "December")

problems = []


def problem(where, message):
    problems.append(f"{where}: {message}")


def anchor(version):
    return "v" + version.replace(".", "-")


def inline(text, where):
    out = html.escape(text, quote=False)
    out = re.sub(r"__(.+?)__", r"<strong>\1</strong>", out)

    def link(m):
        label, url = m.group(1), html.unescape(m.group(2))
        if not url.startswith(("https://", "help.html#")):
            problem(where, f"link {url!r}: only https: and help.html#id links")
        return f'<a href="{html.escape(url, quote=True)}">{label}</a>'

    out = LINK.sub(link, out)
    if re.search(r"__|\]\(", re.sub(r"<[^>]+>", "", out)):
        problem(where, f"unmatched markup in {text!r}")
    return out


def key(version):
    return tuple(int(p) for p in version.split("."))


def validate(data):
    releases = data.get("releases")
    if not isinstance(releases, list) or not releases:
        problem("releases.json", "needs a non-empty releases list")
        return []
    seen = set()
    for r in releases:
        v = r.get("version", "")
        where = v or "?"
        if not VERSION.match(v):
            problem(where, "version must look like 1.20 or 1.8.1")
            continue
        if v in seen:
            problem(where, "listed twice")
        seen.add(v)
        try:
            r["_date"] = date.fromisoformat(r.get("date", ""))
        except ValueError:
            problem(where, f"date {r.get('date')!r} is not YYYY-MM-DD")
        if not r.get("headline"):
            problem(where, "missing headline")
        items = r.get("items", [])
        if not 2 <= len(items) <= 6:
            problem(where, f"has {len(items)} items; 2 to 6, please")
    good = [r for r in releases if VERSION.match(r.get("version", ""))]
    for a, b in zip(good, good[1:]):
        if key(a["version"]) <= key(b["version"]):
            problem(b["version"], f"must come after {a['version']} (newest first)")
        if "_date" in a and "_date" in b and a["_date"] < b["_date"]:
            problem(b["version"], f"is dated after {a['version']}, which is listed above it")
    return releases


def nice_date(d):
    return f"{MONTHS[d.month - 1]} {d.day}, {d.year}"


HEAD = """\
<!DOCTYPE html>
<!-- Made by scripts/whats_new.py from docs/_data/releases.json. Edit the JSON and run the script; never edit this file. -->
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="apple-itunes-app" content="app-id=6794364736">
    <title>What’s new | Wockett</title>
    <meta name="description" content="{desc}">
    <link rel="icon" href="assets/favicon-64.png" type="image/png">
    <link rel="apple-touch-icon" href="apple-touch-icon.png">
    <meta name="theme-color" content="#22372F">
    <link rel="canonical" href="{site}/whats-new.html">
    <meta property="og:type" content="website">
    <meta property="og:site_name" content="Wockett">
    <meta property="og:url" content="{site}/whats-new.html">
    <meta property="og:title" content="What’s new | Wockett">
    <meta property="og:description" content="{desc}">
    <meta property="og:image" content="{site}/assets/share-card.png">
    <meta property="og:image:width" content="1200">
    <meta property="og:image:height" content="630">
    <meta property="og:image:alt" content="The Wockett app icon: a W drawn as a winding trail on a map.">
    <meta name="twitter:card" content="summary_large_image">
    <link rel="stylesheet" href="assets/site.css">
    <link rel="stylesheet" href="assets/home.css">
</head>
<body class="wockett-home">
<a class="skip-link" href="#main">Skip to content</a>
<header class="site-header">
    <div class="home-shell header-inner">
        <a class="wordmark" href="./"><img src="assets/icon-256.png" alt="" width="34" height="34">Wockett</a>
        <nav aria-label="Main navigation">
            <a href="help.html">Help</a>
            <a href="support.html">Support</a>
            <a href="{store}">Download</a>
        </nav>
    </div>
</header>
"""

FOOT = """\
<footer class="site-footer">
    <div class="home-shell footer-inner">
        <nav aria-label="Footer navigation">
            <a href="help.html">Help</a>
            <span aria-hidden="true">·</span>
            <a href="support.html">Support</a>
            <span aria-hidden="true">·</span>
            <a href="whats-new.html">What’s new</a>
            <span aria-hidden="true">·</span>
            <a href="press.html">Press</a>
            <span aria-hidden="true">·</span>
            <a href="privacy-policy.html">Privacy</a>
            <span aria-hidden="true">·</span>
            <a href="terms-of-service.html">Terms</a>
            <span aria-hidden="true">·</span>
            <a href="{store}">App Store</a>
        </nav>
        <p>© 2026 Scoops Dev LLC <span aria-hidden="true">·</span> <a href="https://scoopsdevstudios.com">More from Scoops Dev</a></p>
    </div>
</footer>
</body>
</html>
"""


def render(releases):
    desc = "Every version of Wockett on the App Store, newest first: what changed for your walks, your dog and your routes."
    out = [HEAD.format(desc=html.escape(desc, quote=True), site=SITE, store=APP_STORE)]
    out.append('<main id="main" tabindex="-1" class="home-shell page help whats-new">')
    out.append("<h1>What’s new</h1>")
    out.append('<p class="page-lede">Every version of Wockett on the App Store, newest first. '
               'Updates are free: turn on automatic updates in the App Store and you’ll always have the latest.</p>')
    out.append("")
    out.append('<nav class="toc" aria-label="Versions">')
    for r in releases:
        out.append(f'    <a href="#{anchor(r["version"])}">{html.escape(r["version"])}</a>')
    out.append("</nav>")
    for r in releases:
        v, where = r["version"], r["version"]
        out.append("")
        out.append(f'<section class="card release" id="{anchor(v)}" aria-labelledby="{anchor(v)}-title">')
        out.append(f'    <h2 id="{anchor(v)}-title"><a class="version" href="#{anchor(v)}">Version {html.escape(v)}</a></h2>')
        out.append(f'    <p class="release-date"><time datetime="{r["_date"].isoformat()}">{nice_date(r["_date"])}</time></p>')
        out.append(f'    <p class="headline">{inline(r["headline"], where)}</p>')
        out.append("    <ul>")
        for item in r["items"]:
            out.append(f"        <li>{inline(item, where)}</li>")
        out.append("    </ul>")
        out.append("</section>")
    out.append("")
    out.append(f'<p class="more">Something not working after an update? <a href="support.html">Get support</a>.</p>')
    out.append("</main>")
    out.append("")
    out.append(FOOT.format(store=APP_STORE))
    return "\n".join(out)


def ids_in(path):
    if not path.exists():
        return set()
    return set(re.findall(r'\bid="([^"]+)"', path.read_text(encoding="utf-8")))


def check_site_anchors(new_page):
    """Every link from a public page to an anchor on help, what's new or support."""
    targets = {"help.html": ids_in(DOCS / "help.html"),
               "whats-new.html": set(re.findall(r'\bid="([^"]+)"', new_page)),
               "support.html": ids_in(DOCS / "support.html")}
    pages = [p for p in DOCS.rglob("*.html") if "staff" not in p.parts]
    for p in sorted(pages):
        text = new_page if p == PAGE else p.read_text(encoding="utf-8")
        for target, frag in re.findall(r'href="(?:\.\./|/)?(help\.html|whats-new\.html|support\.html)#([^"]+)"', text):
            if frag not in targets[target]:
                problem(str(p.relative_to(ROOT)), f"links to {target}#{frag}, which does not exist")


def main():
    args = sys.argv[1:]
    if any(a != "--check" for a in args):
        sys.exit(__doc__.split("\n\n")[1])
    releases = validate(json.loads(SOURCE.read_text(encoding="utf-8")))
    page = render(releases) if not problems else ""
    if not problems:
        check_site_anchors(page)
    if problems:
        print("What's new has problems:", *problems, sep="\n  ", file=sys.stderr)
        sys.exit(1)
    if "--check" in args:
        if not PAGE.exists() or PAGE.read_text(encoding="utf-8") != page:
            print("docs/whats-new.html does not match docs/_data/releases.json. Edit the JSON, then run "
                  "`python3 scripts/whats_new.py` and commit both.", file=sys.stderr)
            sys.exit(1)
        print("docs/whats-new.html matches docs/_data/releases.json, and every help/what's new/support anchor link resolves.")
        return
    PAGE.write_text(page, encoding="utf-8")
    print(f"Wrote docs/whats-new.html from docs/_data/releases.json ({len(releases)} versions).")


if __name__ == "__main__":
    main()
