#!/usr/bin/env python3
"""Sync the static site URL, platform versions, download links and Umami tracker."""

from __future__ import annotations

import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
CONFIG = SITE / "config.json"
MACOS_VERSION = ROOT / "apps/macos/version.txt"
ANDROID_VERSION = ROOT / "apps/android/version.txt"
INDEX = SITE / "index.html"
SITEMAP = SITE / "sitemap.xml"
ROBOTS = SITE / "robots.txt"

CANONICAL_RE = re.compile(r'<link rel="canonical" href="(https?://[^"]+)">')
UMAMI_RE = re.compile(r"\n?[ \t]*<!-- umami:start -->.*?<!-- umami:end -->", re.S)
SOFTWARE_VERSION_RE = re.compile(r'("softwareVersion":\s*")[^"]*(")')
VERSION_LABEL_RE = re.compile(
    r'(<a\b[^>]*data-version-label="(macos|android)"[^>]*>)[^<]*(</a>)'
)
DOWNLOAD_URL_RE = re.compile(r'("downloadUrl":\s*")[^"]*(")')
DOWNLOAD_TAG_RE = re.compile(r'<a\b[^>]*data-download="(macos|android)"[^>]*>')


def load_config() -> dict:
    config = json.loads(CONFIG.read_text())
    url = str(config.get("url", "")).strip().rstrip("/")
    if not re.match(r"^https?://[^/\s]+$", url):
        raise SystemExit(f"Invalid site url in {CONFIG.relative_to(ROOT)}: {url!r}")
    return config | {"url": url}


def load_version(path: Path) -> str:
    version = path.read_text().strip()
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?", version):
        raise SystemExit(f"Invalid version in {path.relative_to(ROOT)}: {version!r}")
    return version


def release_download_url(
    platform: str, macos_version: str, android_version: str
) -> str:
    if platform == "macos":
        return f"https://github.com/mojoaar/nenpi/releases/download/macos-v{macos_version}/Nenpi-{macos_version}.zip"
    return (
        "https://github.com/mojoaar/nenpi/releases/download/"
        f"android-v{android_version}/Nenpi-android-{android_version}-debug.apk"
    )


def sync_origin(path: Path, old: str, new: str) -> bool:
    text = path.read_text()
    if old != new:
        if old not in text and new not in text:
            raise SystemExit(f"No site URL found in {path.relative_to(ROOT)}")
        text = text.replace(old, new)
    if text != path.read_text():
        path.write_text(text)
        return True
    return False


def render_umami(umami: dict) -> str:
    website_id = str(umami.get("websiteId", "")).strip()
    if not website_id:
        return ""
    if not re.fullmatch(r"[A-Za-z0-9._-]+", website_id):
        raise SystemExit(f"Invalid Umami websiteId: {website_id!r}")
    src = str(umami.get("scriptSrc", "https://cloud.umami.is/script.js")).strip()
    if not re.match(r"^(https?://|/)", src):
        raise SystemExit(f"Invalid Umami scriptSrc: {src!r}")
    attrs = [
        f'defer src="{html.escape(src, quote=True)}"',
        f'data-website-id="{website_id}"',
    ]
    domains = str(umami.get("domains", "")).strip()
    if domains:
        attrs.append(f'data-domains="{html.escape(domains, quote=True)}"')
    if umami.get("doNotTrack", True):
        attrs.append('data-do-not-track="true"')
    return (
        "  <!-- umami:start -->\n"
        f"  <script {' '.join(attrs)}></script>\n"
        "  <!-- umami:end -->\n"
    )


def sync_page(
    path: Path, config: dict, macos_version: str, android_version: str
) -> bool:
    original = path.read_text()
    match = CANONICAL_RE.search(original)
    if not match:
        raise SystemExit(f"Missing canonical link in {path.relative_to(ROOT)}")
    if not SOFTWARE_VERSION_RE.search(original) or not VERSION_LABEL_RE.search(
        original
    ):
        raise SystemExit(f"Missing site version markers in {path.relative_to(ROOT)}")
    if not DOWNLOAD_URL_RE.search(original) or not DOWNLOAD_TAG_RE.search(original):
        raise SystemExit(f"Missing download markers in {path.relative_to(ROOT)}")
    lang = "en" if path == INDEX else path.parent.name
    canonical = f"{config['url']}/" if lang == "en" else f"{config['url']}/{lang}/"
    text = CANONICAL_RE.sub(
        lambda _: f'<link rel="canonical" href="{canonical}">', original, count=1
    )
    text = SOFTWARE_VERSION_RE.sub(rf"\g<1>{macos_version}\g<2>", text)

    def update_version_label(match: re.Match[str]) -> str:
        tag_open, platform, tag_close = match.group(1), match.group(2), match.group(3)
        if platform == "macos":
            label = f"macOS v{macos_version}"
            title = f"Download macOS {macos_version}"
        else:
            label = f"Android v{android_version}"
            title = f"Download Android {android_version}"
        tag_open = re.sub(r'title="[^"]*"', f'title="{title}"', tag_open)
        return f"{tag_open}{label}{tag_close}"

    text = VERSION_LABEL_RE.sub(update_version_label, text)
    text = DOWNLOAD_URL_RE.sub(
        lambda m: (
            m.group(1)
            + release_download_url("macos", macos_version, android_version)
            + m.group(2)
        ),
        text,
    )

    def update_download_tag(match: re.Match[str]) -> str:
        tag = match.group(0)
        url = release_download_url(match.group(1), macos_version, android_version)
        return re.sub(r'href="[^"]*"', f'href="{url}"', tag)

    text = DOWNLOAD_TAG_RE.sub(update_download_tag, text)
    text = UMAMI_RE.sub("", text)
    tracker = render_umami(config.get("umami", {}))
    if tracker:
        if "</head>" not in text:
            raise SystemExit(f"Missing </head> in {path.relative_to(ROOT)}")
        text = text.replace("</head>", tracker + "</head>", 1)
    if text != original:
        path.write_text(text)
        return True
    return False


def main() -> None:
    config = load_config()
    macos_version = load_version(MACOS_VERSION)
    android_version = load_version(ANDROID_VERSION)
    root_text = INDEX.read_text()
    old_url = CANONICAL_RE.search(root_text)
    if not old_url:
        raise SystemExit("Missing canonical link in site/index.html")
    old = old_url.group(1).rstrip("/")
    changed = []
    pages = [INDEX] + sorted(
        path
        for path in SITE.glob("*/index.html")
        if path.parent.name in {"da", "de", "es", "fr", "it", "sv", "nb"}
    )
    for path in pages:
        if sync_page(path, config, macos_version, android_version):
            changed.append(path)
    for path in (SITEMAP, ROBOTS):
        if sync_origin(path, old, config["url"]):
            changed.append(path)
    for path in changed:
        print(f"Updated {path.relative_to(ROOT)}")
    if not changed:
        print("Site already matches config.json")


if __name__ == "__main__":
    sys.exit(main())
