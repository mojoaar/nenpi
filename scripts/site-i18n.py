#!/usr/bin/env python3
"""Generate static localized pages for the Nenpi website."""

from __future__ import annotations

import argparse
import html
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
INDEX = SITE / "index.html"
LOCALES = SITE / "locales"
CONFIG = SITE / "config.json"
SITEMAP = SITE / "sitemap.xml"

LANGS = ["en", "da", "de", "es", "fr", "it", "sv", "nb"]
LANG_NAMES = {
    "en": "English",
    "da": "Dansk",
    "de": "Deutsch",
    "es": "Español",
    "fr": "Français",
    "it": "Italiano",
    "sv": "Svenska",
    "nb": "Norsk",
}
OG_LOCALES = {
    "en": "en_US",
    "da": "da_DK",
    "de": "de_DE",
    "es": "es_ES",
    "fr": "fr_FR",
    "it": "it_IT",
    "sv": "sv_SE",
    "nb": "nb_NO",
}
LANG_LABEL = {
    "en": "Language",
    "da": "Sprog",
    "de": "Sprache",
    "es": "Idioma",
    "fr": "Langue",
    "it": "Lingua",
    "sv": "Språk",
    "nb": "Språk",
}

TAG_RE = re.compile(r"<[^>]*>", re.S)
ATTR_RE = re.compile(r'(\b(?:alt|title|aria-label|content)=")([^"]*)(")')
SWITCHER_RE = re.compile(
    r"<!-- i18n:switcher:start -->.*?<!-- i18n:switcher:end -->", re.S
)
ALTERNATES_RE = re.compile(
    r"<!-- i18n:alternates:start -->.*?<!-- i18n:alternates:end -->", re.S
)


def normalize(value: str) -> str:
    return re.sub(r"\s+", " ", value).strip()


def load_locales() -> dict[str, dict[str, str]]:
    catalogs: dict[str, dict[str, str]] = {}
    for lang in LANGS:
        path = LOCALES / f"{lang}.json"
        if not path.is_file():
            raise SystemExit(f"Missing site locale: {path.relative_to(ROOT)}")
        data = json.loads(path.read_text())
        if not isinstance(data, dict) or not all(
            isinstance(v, str) for v in data.values()
        ):
            raise SystemExit(f"Invalid site locale catalog: {path.relative_to(ROOT)}")
        catalogs[lang] = data
    keyset = set(catalogs["en"])
    for lang in LANGS[1:]:
        if set(catalogs[lang]) != keyset:
            missing = sorted(keyset - set(catalogs[lang]))[:5]
            extra = sorted(set(catalogs[lang]) - keyset)[:5]
            raise SystemExit(
                f"Locale key mismatch for {lang}: missing={missing} extra={extra}"
            )
    return catalogs


def text_spans(source: str) -> list[tuple[int, int, str]]:
    spans: list[tuple[int, int, str]] = []
    pos = 0
    skip_tag: str | None = None
    for match in TAG_RE.finditer(source):
        chunk = source[pos : match.start()]
        if skip_tag is None and chunk.strip():
            spans.append((pos, match.start(), chunk))
        tag = match.group(0)
        lowered = tag.lower()
        if skip_tag is None and re.match(r"<(script|style)\b", lowered):
            skip_tag = "script" if "script" in lowered[:8] else "style"
        elif skip_tag is not None and re.match(rf"</{skip_tag}\b", lowered):
            skip_tag = None
        pos = match.end()
    if skip_tag is None and source[pos:].strip():
        spans.append((pos, len(source), source[pos:]))
    return spans


def replace_text(source: str, catalog: dict[str, str]) -> str:
    spans = text_spans(source)
    for start, end, raw in reversed(spans):
        key = normalize(raw)
        if key not in catalog or catalog[key] == key:
            continue
        leading = re.match(r"\s*", raw).group(0)
        trailing = re.search(r"\s*$", raw).group(0)
        source = source[:start] + leading + catalog[key] + trailing + source[end:]
    return ATTR_RE.sub(
        lambda m: (
            m.group(1) + catalog.get(normalize(m.group(2)), m.group(2)) + m.group(3)
        ),
        source,
    )


def language_switcher(current: str) -> str:
    links = []
    for lang in LANGS:
        href = "/" if lang == "en" else f"/{lang}/"
        active = ' aria-current="page"' if lang == current else ""
        links.append(
            f'<a href="{href}" lang="{lang}"{active}>{html.escape(LANG_NAMES[lang])}</a>'
        )
    globe = (
        '<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true">'
        '<circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-width="1.5"/>'
        '<ellipse cx="8" cy="8" rx="2.9" ry="6.25" fill="none" stroke="currentColor" stroke-width="1.25"/>'
        '<path d="M1.75 8h12.5" fill="none" stroke="currentColor" stroke-width="1.25"/>'
        "</svg>"
    )
    return (
        f'<details class="lang-menu">'
        f'<summary aria-label="{html.escape(LANG_LABEL[current])}">{globe}{current.upper()}</summary>'
        f'<div class="lang-menu-list">{"".join(links)}</div></details>'
    )


def alternates_block() -> str:
    lines = []
    for lang in LANGS:
        href = "/" if lang == "en" else f"/{lang}/"
        lines.append(f'  <link rel="alternate" hreflang="{lang}" href="{href}">')
    lines.append('  <link rel="alternate" hreflang="x-default" href="/">')
    return "\n".join(lines)


def localize_assets(source: str) -> str:
    source = re.sub(r'href="styles\.css(\?[^"]*)?"', r'href="/styles.css\1"', source)
    source = source.replace('src="app.js"', 'src="/app.js"')
    source = re.sub(r'(href|src)="assets/', r'\1="/assets/', source)
    return source


def render_page(source: str, lang: str, catalog: dict[str, str], config: dict) -> str:
    text = source
    alternate_url = f"{config['url']}/" if lang == "en" else f"{config['url']}/{lang}/"
    text = SWITCHER_RE.sub(
        lambda _: (
            "<!-- i18n:switcher:start -->"
            + language_switcher(lang)
            + "<!-- i18n:switcher:end -->"
        ),
        text,
    )
    text = ALTERNATES_RE.sub(
        lambda _: (
            "<!-- i18n:alternates:start -->\n"
            + alternates_block()
            + "\n  <!-- i18n:alternates:end -->"
        ),
        text,
    )
    text = replace_text(text, catalog)
    text = re.sub(r'<html lang="[^"]*">', f'<html lang="{lang}">', text, count=1)
    text = re.sub(
        r'<link rel="canonical" href="[^"]*">',
        f'<link rel="canonical" href="{alternate_url}">',
        text,
        count=1,
    )
    text = re.sub(
        r'<meta property="og:url" content="[^"]*">',
        f'<meta property="og:url" content="{alternate_url}">',
        text,
        count=1,
    )
    text = re.sub(
        r'<meta property="og:locale" content="[^"]*">',
        f'<meta property="og:locale" content="{OG_LOCALES[lang]}">',
        text,
        count=1,
    )
    text = re.sub(
        r'"inLanguage":\s*"[^"]*"',
        f'"inLanguage": "{lang}"',
        text,
        count=1,
    )
    if lang != "en":
        text = localize_assets(text)
    return text


def render_sitemap(config: dict) -> str:
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ]
    for lang in LANGS:
        url = f"{config['url']}/" if lang == "en" else f"{config['url']}/{lang}/"
        lines.extend(
            [
                "  <url>",
                f"    <loc>{url}</loc>",
                "    <lastmod>2026-12-26</lastmod>",
                "    <changefreq>monthly</changefreq>",
                "    <priority>1.0</priority>",
                "  </url>",
            ]
        )
    lines.extend(
        [
            "  <url>",
            f"    <loc>{config['url']}/privacy/</loc>",
            "    <lastmod>2026-12-27</lastmod>",
            "    <changefreq>yearly</changefreq>",
            "    <priority>0.3</priority>",
            "  </url>",
        ]
    )
    lines.append("</urlset>")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check", action="store_true", help="check generated output without editing"
    )
    args = parser.parse_args()
    config = json.loads(CONFIG.read_text())
    config["url"] = str(config.get("url", "")).strip().rstrip("/")
    catalogs = load_locales()
    source = INDEX.read_text()
    outputs: dict[Path, str] = {}
    for lang in LANGS:
        path = INDEX if lang == "en" else SITE / lang / "index.html"
        outputs[path] = render_page(source, lang, catalogs[lang], config)
    outputs[SITEMAP] = render_sitemap(config)
    mismatched = []
    for path, content in outputs.items():
        if not path.is_file() or path.read_text() != content:
            mismatched.append(path)
            if not args.check:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content)
    if args.check and mismatched:
        for path in mismatched:
            print(f"Out of date: {path.relative_to(ROOT)}")
        return 1
    if not mismatched:
        print("Site i18n output is up to date")
    else:
        for path in mismatched:
            print(f"Updated {path.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
