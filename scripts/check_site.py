#!/usr/bin/env python3
"""Offline checks for the moonsft documentation site.

Verifies file layout, shared navigation, anchors, asset references, favicon and
language/theme controls, API coverage against the generated .mbti interfaces,
scrollbars, selection guards and single-sided-border rules.
"""
import pathlib
import re
import sys
from html.parser import HTMLParser

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html", "showcase.html"]
ASSETS = [
    "assets/logo.svg",
    "assets/css/site.css",
    "assets/js/site.js",
    "assets/js/demo.js",
]
SKIP_EXT = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".ico"}
errors = []


def fail(msg):
    errors.append(msg)


class Page(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.ids = set()
        self.hrefs = []
        self.srcs = []
        self.tags = []
        self.attrs = []
        self.has_header = False
        self.has_footer = False
        self.nav_links = []
        self._in_nav = 0
        self._nav_stack = []

    def handle_starttag(self, tag, attrs):
        d = dict(attrs)
        self.tags.append(tag)
        self.attrs.append((tag, d))
        if "id" in d:
            self.ids.add(d["id"])
        if "href" in d:
            self.hrefs.append(d["href"])
        if "src" in d:
            self.srcs.append(d["src"])
        if tag == "header":
            self.has_header = True
        if tag == "footer":
            self.has_footer = True
        if tag == "nav":
            self._in_nav += 1
        if tag == "a" and self._in_nav:
            self.nav_links.append((d.get("href", ""), d.get("data-nav", ""), d.get("aria-current")))

    def handle_endtag(self, tag):
        if tag == "nav" and self._in_nav:
            self._in_nav -= 1


def load_page(name):
    path = DOCS / name
    if not path.exists():
        fail(f"{name}: missing")
        return None, ""
    text = path.read_text(encoding="utf-8")
    parser = Page()
    parser.feed(text)
    return parser, text


def read_css():
    path = DOCS / "assets/css/site.css"
    if not path.exists():
        fail("assets/css/site.css: missing")
        return ""
    return path.read_text(encoding="utf-8")


def strip_comments(css):
    return re.sub(r"/\*.*?\*/", "", css, flags=re.S)


def block_end(css, start):
    depth = 0
    for idx in range(start, len(css)):
        ch = css[idx]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return idx
    return -1


def check_css():
    css = strip_comments(read_css())
    if not css:
        return
    # standard scrollbar properties only inside their guarded fallback block
    allowed_spans = []
    for m in re.finditer(r"@supports\s+not\s+selector\(::-webkit-scrollbar\)\s*\{", css):
        end = block_end(css, m.start())
        if end < 0:
            fail("css: unbalanced @supports not selector block")
            continue
        allowed_spans.append((m.start(), end))
    for prop in ("scrollbar-width", "scrollbar-color"):
        for m in re.finditer(prop + r"\s*:", css):
            if not any(a <= m.start() <= b for a, b in allowed_spans):
                fail(f"css: {prop} used outside @supports not selector(::-webkit-scrollbar)")
    if not re.search(r"@supports\s+selector\(::-webkit-scrollbar\)", css):
        fail("css: missing @supports selector(::-webkit-scrollbar)")
    if "::-webkit-scrollbar-thumb" not in css or "::-webkit-scrollbar-thumb:hover" not in css:
        fail("css: webkit scrollbar thumb rules missing")
    if not re.search(r"user-select:\s*none", css):
        fail("css: missing user-select none guard")
    if not re.search(r"pre, code, input, textarea[^{]*\{[^}]*user-select:\s*text", css, re.S):
        fail("css: missing selectable pre/code/input/textarea rule")
    if "font-variant-ligatures: no-contextual" not in css:
        fail("css: missing ligature disable")
    if "@media (prefers-reduced-motion: reduce)" not in css:
        fail("css: missing prefers-reduced-motion rule")
    if "-webkit-user-drag: none" not in css and "user-drag: none" not in css:
        fail("css: missing drag guard")
    # single-sided border paired with rounded corners in the same rule
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", css):
        sel, body = m.group(1).strip(), m.group(2)
        if re.search(r"border-(left|top)\s*:", body) and "border-radius" in body:
            fail(f"css: single-sided border paired with border-radius in rule: {sel[:60]}")
    if "--bg:" not in css or 'html[data-theme="dark"]' not in css:
        fail("css: light/dark theme tokens missing")
    if "minmax(0, 1fr)" not in css:
        fail("css: responsive minmax(0, 1fr) grid columns missing")


def check_pages():
    pages = {}
    for name in PAGES:
        parser, text = load_page(name)
        pages[name] = (parser, text)
        if parser is None:
            continue
        rel = pathlib.Path("docs") / name
        if not text.startswith("<!DOCTYPE html>"):
            fail(f"{name}: missing DOCTYPE")
        if '<html lang="en">' not in text:
            fail(f"{name}: default html lang must be en")
        if 'charset="utf-8"' not in text or 'name="viewport"' not in text:
            fail(f"{name}: charset or viewport missing")
        if '<link rel="icon" href="data:image/svg+xml,' not in text:
            fail(f"{name}: favicon data URI missing")
        icon_match = re.search(r'<link rel="icon" href="data:image/svg\+xml,([^"]*)"', text)
        if icon_match:
            decoded = icon_match.group(1)
            if "xmlns='" not in decoded or "<svg" not in decoded and "%3Csvg" not in decoded:
                fail(f"{name}: favicon data URI must carry xmlns and svg")
        if "assets/css/site.css" not in " ".join(parser.srcs + parser.hrefs):
            fail(f"{name}: shared stylesheet link missing")
        if not parser.has_header or not parser.has_footer:
            fail(f"{name}: header or footer missing")
        nav_hrefs = {href for href, _, _ in parser.nav_links}
        for required in ("index.html", "guide.html", "api.html", "showcase.html"):
            if required not in nav_hrefs:
                fail(f"{name}: header nav missing {required}")
        if not any("github.com/moonbitstack/moonsft" in href for href in parser.hrefs):
            fail(f"{name}: no GitHub repository link")
        current = [key for _, key, cur in parser.nav_links if cur == "page"]
        if len(current) != 1:
            fail(f"{name}: expected one aria-current nav entry, got {current}")
        for href in parser.hrefs:
            if href.startswith("#") and len(href) > 1 and href[1:] not in parser.ids:
                fail(f"{name}: anchor {href} has no target")
            if href.startswith(("http://", "https://", "mailto:", "data:", "#")):
                continue
            target = (DOCS / href.split("#", 1)[0]).resolve()
            if href.split("#", 1)[0].startswith("engine/"):
                if target != (DOCS / "engine" / "moonsft.js").resolve():
                    fail(f"{name}: unexpected engine reference {href}")
                continue
            if not target.exists():
                fail(f"{name}: broken relative link {href}")
        for src in parser.srcs:
            if src.startswith(("http://", "https://", "data:")):
                continue
            target = (DOCS / src.split("#", 1)[0]).resolve()
            if src.startswith("engine/"):
                if not src.endswith("moonsft.js"):
                    fail(f"{name}: unexpected engine script {src}")
                continue
            if not target.exists():
                fail(f"{name}: broken script source {src}")
        # shared theme + language controls
        for attr in ('data-theme-trigger', 'data-theme-drawer', 'data-tz-input', 'data-theme-opt="system"',
                     'data-theme-opt="light"', 'data-theme-opt="dark"', 'data-theme-opt="scheduled"',
                     'data-lang="en"', 'data-lang="zh"'):
            if attr not in text:
                fail(f"{name}: missing control attribute {attr}")
        # no external scripts
        for tag, d in parser.attrs:
            if tag == "script" and "src" in d and d["src"].startswith(("http://", "https://")):
                fail(f"{name}: external script {d['src']} not expected")
        for bad in ("CHANGE-ME", "lorem ipsum", "TODO"):
            if bad.lower() in text.lower():
                fail(f"{name}: placeholder {bad!r} remains")
    # demo hooks
    _, showcase = pages["showcase.html"]
    for hook in ('data-live-slabs', 'data-core-plane="live"', 'data-manifest', 'data-dtype-grid',
                 'data-header', 'data-payload', 'data-run="build"', 'data-run="roundtrip"',
                 'data-run="index"', 'data-shard-result', 'data-query'):
        if hook not in showcase:
            fail(f"showcase.html: missing live demo hook {hook}")
    for script in ("assets/js/site.js", "assets/js/demo.js"):
        if script not in showcase:
            fail(f"showcase.html: missing script {script}")
    _, index_text = pages["index.html"]
    for hook in ('data-prism', 'data-core-plane="sample"', 'data-tensor="lm_head.weight"', 'data-run="build"'):
        if hook not in index_text:
            fail(f"index.html: missing interactive hook {hook}")
    for script in ("assets/js/site.js", "assets/js/demo.js"):
        if script not in index_text:
            fail(f"index.html: missing script {script}")
    # guide page should carry compiled samples and output cards
    _, guide = pages["guide.html"]
    if guide.count('data-lang="mbt"') < 5 or "output-card" not in guide:
        fail("guide.html: expected multiple code blocks and output cards")
    if "data-spy" not in guide:
        fail("guide.html: missing table-of-contents spy")


def check_api_coverage():
    _, api = load_page("api.html")
    if api is None:
        return
    for mbti in (ROOT / "src" / "pkg.generated.mbti", ROOT / "src" / "laws" / "pkg.generated.mbti"):
        if not mbti.exists():
            fail(f"missing interface file {mbti.relative_to(ROOT)}")
            continue
        text = mbti.read_text(encoding="utf-8")
        for m in re.finditer(r"^pub\s+fn\s+(\w+)::(\w+)", text, re.M):
            anchor = f'id="method-{m.group(1)}-{m.group(2)}"'
            if anchor not in api:
                fail(f"api.html: missing method anchor {anchor}")
        for m in re.finditer(r"^pub\s+fn\s+(\w+)\s*\(", text, re.M):
            if f'id="fn-{m.group(1)}"' not in api:
                fail(f"api.html: missing value anchor fn-{m.group(1)}")
        for m in re.finditer(r"^pub(?:\([a-z]+\))?\s+(?:struct|enum|suberror|trait)\s+(\w+)", text, re.M):
            if f'id="type-{m.group(1)}"' not in api:
                fail(f"api.html: missing type anchor type-{m.group(1)}")


def check_assets():
    for asset in ASSETS:
        path = DOCS / asset
        if not path.exists() or path.stat().st_size == 0:
            fail(f"missing or empty asset docs/{asset}")
    logo = DOCS / "assets/logo.svg"
    if logo.exists():
        text = logo.read_text(encoding="utf-8")
        if "<svg" not in text or "xmlns=" not in text or "viewBox=" not in text:
            fail("assets/logo.svg: invalid svg root")
        if len(re.findall(r"<path\b", text)) < 2:
            fail("assets/logo.svg: expected layered smooth curve paths")
        if "<rect" in text:
            fail("assets/logo.svg: avoid boxed logo container")
    if "docs/engine/" not in (ROOT / ".gitignore").read_text(encoding="utf-8"):
        fail(".gitignore: docs/engine/ must be ignored")
    moonignore = ROOT / ".moonignore"
    if not moonignore.exists() or "src/examples/" not in moonignore.read_text(encoding="utf-8"):
        fail(".moonignore: src/examples/ must be ignored")
    readme = ROOT / "README.md"
    if not readme.exists():
        fail("README.md: missing")
    else:
        rtext = readme.read_text(encoding="utf-8")
        for needle in ("docs/assets/logo.svg", "https://moonbitstack.github.io/moonsft/",
                       "https://moonbitstack.github.io/moonsft/guide.html",
                       "https://moonbitstack.github.io/moonsft/api.html",
                       "https://mooncakes.io/docs/moonbitstack/moonsft"):
            if needle not in rtext:
                fail(f"README.md: missing entry {needle}")
    skill = DOCS / "skills" / "moonsft" / "SKILL.md"
    if not skill.exists():
        fail("docs/skills/moonsft/SKILL.md: missing")
    else:
        stext = skill.read_text(encoding="utf-8")
        if not stext.startswith("---\nname: moonsft\n") or "description:" not in stext:
            fail("SKILL.md: frontmatter must declare name and description")
    demo = DOCS / "assets/js/demo.js"
    if demo.exists() and "engine/moonsft.js" not in demo.read_text(encoding="utf-8"):
        fail("assets/js/demo.js: must import engine/moonsft.js")


def main():
    check_css()
    check_pages()
    check_api_coverage()
    check_assets()
    if errors:
        print(f"site checks failed ({len(errors)}):")
        for e in errors:
            print(" - " + e)
        return 1
    print(f"site checks passed: {len(PAGES)} pages, {len(ASSETS)} assets, CSS guards, anchors and API coverage")
    return 0


if __name__ == "__main__":
    sys.exit(main())
