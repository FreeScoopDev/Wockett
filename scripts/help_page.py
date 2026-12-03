#!/usr/bin/env python3
"""Renders the website's help page, docs/help.html, from one file,
Help/HelpGuide.json. Edit the JSON, never the page, then run this.

  python3 scripts/help_page.py           # checks the JSON, writes docs/help.html
  python3 scripts/help_page.py --check   # exits 1 if the page and the JSON disagree

Why a file and not hand-written HTML: the hand-written page once sat three
versions behind the app, and a structured file can be drafted and checked by
a script. Help/ sits at the repo root, outside every Xcode target's synced
folder, so the app does not bundle it today; adding it to the app target by
membership (like AppGroup.swift) would let in-app help read the same file.

The JSON:
  supportEmail                        where every "Still stuck?" link goes
  page        title, lede, description
  sections[]  id, toc (the chip text), title, optional lead, and one of:
    articles[]  id, title, optional since ("1.20": shows "New in 1.20", a link
                to whats-new.html#v1-20; it must be a version listed under What's
                new here and in docs/_data/releases.json), sub, shots[] (file in
                docs/help/, alt, width, height), steps[], paragraphs[], note
    tips[]      id, icon, title, text
    faqs[]      id, question, answer; plus "more", the line under them
    releases[]  id, version, items[]
Ids are the page's anchors: other pages and old links point at them, so never
rename one. Markup in any text, a Markdown subset the app's Text views also
read: **UI label**, __bold__, [text](https://… | mailto:… | #id).

The page also gets, for every article and FAQ, a "Still stuck?" email link
with the title as the subject; a search field (inline script, no network,
no storage, hidden without JavaScript); and FAQPage structured data.
Standard library only."""

import html
import json
import re
import struct
import sys
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Help/HelpGuide.json"
PAGE = ROOT / "docs/help.html"
SHOTS = ROOT / "docs/help"
RELEASES = ROOT / "docs/_data/releases.json"  # the What's new page's data (scripts/whats_new.py)
SITE = "https://wockett.app"
APP_STORE = "https://apps.apple.com/app/id6794364736"
ID = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
VERSION = re.compile(r"^\d+\.\d+(?:\.\d+)?$")
KINDS = ("articles", "tips", "faqs", "releases")

problems = []


def problem(where, message):
    problems.append(f"{where}: {message}")


# ---------- markup ----------

LINK = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")


def inline(text, where, ids=None):
    """The JSON's markup as HTML: escape first, then the three marks."""
    out = html.escape(text, quote=False)
    out = re.sub(r"\*\*(.+?)\*\*", r'<span class="ui">\1</span>', out)
    out = re.sub(r"__(.+?)__", r"<strong>\1</strong>", out)

    def link(m):
        label, url = m.group(1), html.unescape(m.group(2))
        if url.startswith("#"):
            if ids is not None and url[1:] not in ids:
                problem(where, f"link to #{url[1:]}, which is not an id on the page")
        elif not url.startswith(("https://", "mailto:")):
            problem(where, f"link {url!r}: only https:, mailto: and #id links")
        return f'<a href="{html.escape(url, quote=True)}">{label}</a>'

    out = LINK.sub(link, out)
    stray = re.sub(r"<[^>]+>", "", out)
    if re.search(r"\*\*|__|\]\(", stray):
        problem(where, f"unmatched markup in {text!r}")
    return out


def plain(text):
    """The text a reader sees, for structured data and mail subjects."""
    text = LINK.sub(r"\1", text)
    return re.sub(r"\*\*(.+?)\*\*|__(.+?)__", lambda m: m.group(1) or m.group(2), text)


def attr(text):
    return html.escape(text, quote=True)


# ---------- checks ----------

def jpeg_size(path):
    """(width, height) from a JPEG's frame header."""
    data = path.read_bytes()
    i = 2
    while i + 9 < len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        length = struct.unpack(">H", data[i + 2:i + 4])[0]
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            height, width = struct.unpack(">HH", data[i + 5:i + 9])
            return width, height
        i += 2 + length
    return None


def site_versions():
    """Versions on the What's new page, which the "New in" markers link to."""
    return {r.get("version") for r in json.loads(RELEASES.read_text(encoding="utf-8")).get("releases", [])}


def since_anchor(version):
    return "whats-new.html#v" + version.replace(".", "-")


def validate(guide):
    for key in ("supportEmail", "page", "sections"):
        if key not in guide:
            problem("HelpGuide.json", f"missing {key!r}")
    for key in ("title", "lede", "description"):
        if not guide.get("page", {}).get(key):
            problem("page", f"missing {key!r}")
    ids, versions = [], set()
    for sec in guide.get("sections", []):
        ids.append(sec.get("id", ""))
        kinds = [k for k in KINDS if k in sec]
        if len(kinds) != 1:
            problem(sec.get("id", "?"), f"needs exactly one of {', '.join(KINDS)}")
            continue
        for item in sec[kinds[0]]:
            ids.append(item.get("id", ""))
            if kinds[0] == "releases":
                versions.add(item.get("version"))
    for i in ids:
        if not ID.match(i):
            problem("ids", f"{i!r} is not a lower-case-hyphenated id")
    dupes = sorted({i for i in ids if ids.count(i) > 1})
    if dupes:
        problem("ids", f"used twice: {', '.join(dupes)}")
    for sec in guide.get("sections", []):
        for art in sec.get("articles", []):
            where = art.get("id", "?")
            if not art.get("title"):
                problem(where, "missing title")
            if not any(art.get(k) for k in ("steps", "paragraphs")):
                problem(where, "needs steps or paragraphs")
            since = art.get("since")
            if since is not None and (not VERSION.match(since) or since not in versions):
                problem(where, f"since {since!r} is not a version listed under What's new")
            elif since is not None and since not in site_versions():
                problem(where, f"since {since!r} is not in docs/_data/releases.json, so its link would go nowhere")
            for shot in art.get("shots", []):
                f = SHOTS / shot.get("file", "")
                if not shot.get("alt"):
                    problem(where, f"{shot.get('file')}: missing alt text")
                if not f.is_file():
                    problem(where, f"docs/help/{shot.get('file')} does not exist")
                    continue
                size = jpeg_size(f)
                if size != (shot.get("width"), shot.get("height")):
                    problem(where, f"{f.name} is {size}, the JSON says {(shot.get('width'), shot.get('height'))}")
    return set(ids)


# ---------- page ----------

def still_stuck(email, title):
    subject = quote(f"Wockett help: {plain(title)}", safe="")
    return (f'<p class="still-stuck">Still stuck? '
            f'<a href="mailto:{email}?subject={subject}">Email support</a></p>')


def article(art, email, ids, out):
    where = art["id"]
    since = (f' <a class="since" href="{since_anchor(art["since"])}">New in {attr(art["since"])}</a>'
             if art.get("since") else "")
    out.append(f'        <div class="card" id="{art["id"]}">')
    out.append(f'            <h3>{inline(art["title"], where, ids)}{since}</h3>')
    if art.get("sub"):
        out.append(f'            <p class="sub">{inline(art["sub"], where, ids)}</p>')
    if art.get("shots"):
        out.append('            <div class="shots">')
        for s in art["shots"]:
            out.append(f'                <img class="shot" src="help/{attr(s["file"])}" alt="{attr(s["alt"])}" '
                       f'width="{s["width"]}" height="{s["height"]}" loading="lazy">')
        out.append("            </div>")
    if art.get("steps"):
        out.append('            <ol class="steps">')
        for step in art["steps"]:
            out.append(f"                <li>{inline(step, where, ids)}</li>")
        out.append("            </ol>")
    for para in art.get("paragraphs", []):
        out.append(f"            <p>{inline(para, where, ids)}</p>")
    if art.get("note"):
        out.append(f'            <div class="note">{inline(art["note"], where, ids)}</div>')
    out.append(f"            {still_stuck(email, art['title'])}")
    out.append("        </div>")


def section(sec, email, ids, out):
    out.append("")
    out.append(f'    <section id="{sec["id"]}">')
    out.append(f'        <h2>{inline(sec["title"], sec["id"], ids)}</h2>')
    if sec.get("lead"):
        out.append(f'        <p class="lead">{inline(sec["lead"], sec["id"], ids)}</p>')
    if "articles" in sec:
        for art in sec["articles"]:
            out.append("")
            article(art, email, ids, out)
    elif "tips" in sec:
        out.append('        <div class="tips">')
        for t in sec["tips"]:
            out.append(f'            <div class="tip card" id="{t["id"]}"><div class="icon">{t["icon"]}</div>'
                       f'<h3>{inline(t["title"], t["id"], ids)}</h3><p>{inline(t["text"], t["id"], ids)}</p></div>')
        out.append("        </div>")
    elif "faqs" in sec:
        for f in sec["faqs"]:
            out.append(f'        <details id="{f["id"]}">')
            out.append(f'            <summary>{inline(f["question"], f["id"], ids)}</summary>')
            out.append(f'            <p>{inline(f["answer"], f["id"], ids)}</p>')
            out.append(f"            {still_stuck(email, f['question'])}")
            out.append("        </details>")
        if sec.get("more"):
            out.append(f'        <p class="more">{inline(sec["more"], sec["id"], ids)}</p>')
    elif "releases" in sec:
        for r in sec["releases"]:
            out.append(f'        <div class="card release" id="{r["id"]}">')
            out.append(f'            <h3>Version {attr(r["version"])}</h3>')
            out.append("            <ul>")
            for item in r["items"]:
                out.append(f"                <li>{inline(item, r['id'], ids)}</li>")
            out.append("            </ul>")
            out.append("        </div>")
        out.append('        <p class="more">Every version since the first: <a href="whats-new.html">What’s new</a></p>')
    out.append("    </section>")


def faq_json_ld(guide):
    faqs = [f for s in guide["sections"] for f in s.get("faqs", [])]
    data = {
        "@context": "https://schema.org",
        "@type": "FAQPage",
        "mainEntity": [
            {"@type": "Question", "name": plain(f["question"]),
             "acceptedAnswer": {"@type": "Answer", "text": plain(f["answer"])}}
            for f in faqs
        ],
    }
    text = json.dumps(data, ensure_ascii=False, indent=2).replace("</", "<\\/")
    return "\n".join("    " + line for line in text.splitlines())


# The search and the deep link to a question. Reads the field and the
# address's #part only; sends nothing, stores nothing.
SCRIPT = """\
<script>
(function () {
    var search = document.getElementById("help-search");
    var field = document.getElementById("help-search-field");
    var status = document.getElementById("help-search-status");
    var empty = document.getElementById("help-search-empty");
    var items = Array.prototype.slice.call(document.querySelectorAll("[data-search]"));
    var sections = Array.prototype.slice.call(document.querySelectorAll("main section"));
    var openedBySearch = [];

    function fold(text) {
        return text.toLowerCase().normalize("NFD").replace(/[\\u0300-\\u036f]/g, "")
            .replace(/[\\u2018\\u2019]/g, "'").replace(/[\\u201c\\u201d]/g, '"');
    }
    items.forEach(function (item) {
        var copy = item.cloneNode(true);
        Array.prototype.forEach.call(copy.querySelectorAll(".still-stuck, .since"), function (n) { n.remove(); });
        item.searchText = fold(copy.textContent).replace(/\\s+/g, " ");
    });

    function filter() {
        var words = fold(field.value).split(/\\s+/).filter(Boolean);
        openedBySearch.forEach(function (d) { d.open = false; });
        openedBySearch = [];
        var shown = 0;
        items.forEach(function (item) {
            var match = words.every(function (w) { return item.searchText.indexOf(w) !== -1; });
            item.hidden = words.length > 0 && !match;
            if (words.length && match) {
                shown += 1;
                if (item.tagName === "DETAILS" && !item.open) { item.open = true; openedBySearch.push(item); }
            }
        });
        sections.forEach(function (sec) {
            sec.hidden = words.length > 0 && !sec.querySelector("[data-search]:not([hidden])");
        });
        status.textContent = words.length ? (shown === 1 ? "1 result" : shown + " results") : "";
        empty.hidden = !(words.length && shown === 0);
    }

    function clear() { field.value = ""; filter(); }

    function openLinked() {
        var id = decodeURIComponent(location.hash.slice(1));
        var target = id && document.getElementById(id);
        if (!target) return;
        if (target.closest("[hidden]")) clear();
        if (target.tagName === "DETAILS") target.open = true;
    }

    search.hidden = false;
    field.addEventListener("input", filter);
    field.addEventListener("keydown", function (e) { if (e.key === "Escape") clear(); });
    openLinked();
    window.addEventListener("hashchange", openLinked);
})();
</script>"""


def render(guide, ids):
    page, email = guide["page"], guide["supportEmail"]
    title = "Help | Wockett"
    desc = attr(page["description"])
    out = [
        "<!DOCTYPE html>",
        "<!-- Made by scripts/help_page.py from Help/HelpGuide.json. Edit the JSON and run the script; never edit this file. -->",
        '<html lang="en">',
        "<head>",
        '    <meta charset="UTF-8">',
        '    <meta name="viewport" content="width=device-width, initial-scale=1.0">',
        '    <meta name="apple-itunes-app" content="app-id=6794364736">',
        f'    <meta name="description" content="{desc}">',
        f"    <title>{title}</title>",
        '    <link rel="icon" href="assets/favicon-64.png" type="image/png">',
        '    <link rel="apple-touch-icon" href="apple-touch-icon.png">',
        '    <meta name="theme-color" content="#22372F">',
        f'    <link rel="canonical" href="{SITE}/help.html">',
        '    <meta property="og:type" content="website">',
        '    <meta property="og:site_name" content="Wockett">',
        f'    <meta property="og:url" content="{SITE}/help.html">',
        f'    <meta property="og:title" content="{title}">',
        f'    <meta property="og:description" content="{desc}">',
        f'    <meta property="og:image" content="{SITE}/assets/share-card.png">',
        '    <meta property="og:image:width" content="1200">',
        '    <meta property="og:image:height" content="630">',
        '    <meta property="og:image:alt" content="The Wockett app icon: a W drawn as a winding trail on a map.">',
        '    <meta name="twitter:card" content="summary_large_image">',
        '    <link rel="stylesheet" href="assets/site.css">',
        '    <link rel="stylesheet" href="assets/home.css">',
        '    <script type="application/ld+json">',
        faq_json_ld(guide),
        "    </script>",
        "</head>",
        '<body class="wockett-home">',
        '<a class="skip-link" href="#main">Skip to content</a>',
        '<header class="site-header">',
        '    <div class="home-shell header-inner">',
        '        <a class="wordmark" href="./"><img src="assets/icon-256.png" alt="" width="34" height="34">Wockett</a>',
        '        <nav aria-label="Main navigation">',
        '            <a href="help.html">Help</a>',
        '            <a href="support.html">Support</a>',
        f'            <a href="{APP_STORE}">Download</a>',
        "        </nav>",
        "    </div>",
        "</header>",
        "",
        '<main id="main" tabindex="-1" class="home-shell page help">',
        f'<h1>{inline(page["title"], "page", ids)}</h1>',
        f'<p class="page-lede">{inline(page["lede"], "page", ids)}</p>',
        "",
        '<div class="help-search" id="help-search" role="search" hidden>',
        '    <label for="help-search-field">Search help</label>',
        '    <input type="search" id="help-search-field" autocomplete="off" spellcheck="false" placeholder="Steps, pets, routes…">',
        '    <p class="search-status" id="help-search-status" aria-live="polite"></p>',
        f'    <p class="search-empty" id="help-search-empty" hidden>No matches. <a href="mailto:{email}">Email support</a></p>',
        "</div>",
        "",
        '<nav class="toc" aria-label="Help topics">',
    ]
    for sec in guide["sections"]:
        out.append(f'    <a href="#{sec["id"]}">{html.escape(sec["toc"], quote=False)}</a>')
    out.append("</nav>")
    for sec in guide["sections"]:
        section(sec, email, ids, out)
    out += [
        "",
        "</main>",
        "",
        '<footer class="site-footer">',
        '    <div class="home-shell footer-inner">',
        '        <nav aria-label="Footer navigation">',
        '            <a href="help.html">Help</a>',
        '            <span aria-hidden="true">·</span>',
        '            <a href="support.html">Support</a>',
        '            <span aria-hidden="true">·</span>',
        '            <a href="whats-new.html">What’s new</a>',
        '            <span aria-hidden="true">·</span>',
        '            <a href="press.html">Press</a>',
        '            <span aria-hidden="true">·</span>',
        '            <a href="privacy-policy.html">Privacy</a>',
        '            <span aria-hidden="true">·</span>',
        '            <a href="terms-of-service.html">Terms</a>',
        '            <span aria-hidden="true">·</span>',
        f'            <a href="{APP_STORE}">App Store</a>',
        "        </nav>",
        '        <p>© 2026 Scoops Dev LLC <span aria-hidden="true">·</span> <a href="https://scoopsdevstudios.com">More from Scoops Dev</a></p>',
        "    </div>",
        "</footer>",
        SCRIPT,
        "</body>",
        "</html>",
        "",
    ]
    text = "\n".join(out)
    # Searchable items: every article, tip and FAQ.
    text = re.sub(r'<div class="card" id=', '<div class="card" data-search id=', text)
    text = re.sub(r'<div class="tip card" id=', '<div class="tip card" data-search id=', text)
    text = re.sub(r"<details id=", "<details data-search id=", text)
    return text


def main():
    args = sys.argv[1:]
    if any(a != "--check" for a in args):
        sys.exit(__doc__.split("\n\n")[1])
    guide = json.loads(SOURCE.read_text(encoding="utf-8"))
    ids = validate(guide)
    page = render(guide, ids)
    if problems:
        print("Help/HelpGuide.json has problems:", *problems, sep="\n  ", file=sys.stderr)
        sys.exit(1)
    if "--check" in args:
        if not PAGE.exists() or PAGE.read_text(encoding="utf-8") != page:
            print("docs/help.html does not match Help/HelpGuide.json. Edit the JSON, then run "
                  "`python3 scripts/help_page.py` and commit both.", file=sys.stderr)
            sys.exit(1)
        print("docs/help.html matches Help/HelpGuide.json.")
        return
    PAGE.write_text(page, encoding="utf-8")
    print(f"Wrote docs/help.html from Help/HelpGuide.json ({len(ids)} ids).")


if __name__ == "__main__":
    main()
