#!/usr/bin/env python3
"""Generate docs/changelog/changelog-data.js from CHANGELOG.md and lib/ui/app_changelog.dart.

Zero external dependencies. Keeps the web changelog page 100% compatible with both
GitHub Pages (/lunera/changelog/) and offline local file:// previews.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHANGELOG_MD = ROOT / "CHANGELOG.md"
APP_CHANGELOG_DART = ROOT / "lib" / "ui" / "app_changelog.dart"
OUTPUT_JS = ROOT / "docs" / "changelog" / "changelog-data.js"

RELEASE_RE = re.compile(r"^##\s+\[([^\]]+)\]\s*-\s*(\d{4}-\d{2}-\d{2})\s*$")
CATEGORY_RE = re.compile(r"^###\s+(.+?)\s*$")


def clean_text(raw: str) -> str:
    """Normalize em dashes and excess whitespace for clean web typography."""
    text = raw.strip()
    text = text.replace("\u2014", " - ").replace("\u2013", "-")
    text = re.sub(r"\s{2,}", " ", text)
    return text


def classify_category(heading: str) -> str:
    low = heading.lower()
    if "add" in low or "new" in low:
        return "added"
    if "fix" in low or "bug" in low or "security" in low:
        return "fixed"
    if "remov" in low or "deprecat" in low:
        return "removed"
    return "changed"


def release_tier(version: str) -> str:
    parts = [int(p) for p in re.findall(r"\d+", version)[:3]]
    while len(parts) < 3:
        parts.append(0)
    major, minor, patch = parts
    if minor == 0 and patch == 0:
        return "major"
    if patch == 0:
        return "minor"
    return "patch"


def parse_changelog_md(path: Path) -> list[dict]:
    lines = path.read_text(encoding="utf-8").splitlines()
    releases: list[dict] = []
    current: dict | None = None
    current_cat: str | None = None
    last_group: dict | None = None

    for raw_line in lines:
        line = raw_line.rstrip()
        if not line or line.strip() == "---":
            continue

        m_rel = RELEASE_RE.match(line)
        if m_rel:
            version, date_str = m_rel.group(1).strip(), m_rel.group(2).strip()
            major = int(re.match(r"(\d+)", version).group(1))
            current = {
                "version": version,
                "date": date_str,
                "era": f"v{major}.x",
                "tier": release_tier(version),
                "categories": [],
                "en": [],
                "id": [],
            }
            releases.append(current)
            current_cat = None
            last_group = None
            continue

        if current is None:
            continue

        m_cat = CATEGORY_RE.match(line)
        if m_cat:
            current_cat = classify_category(m_cat.group(1))
            if current_cat not in current["categories"]:
                current["categories"].append(current_cat)
            last_group = None
            continue

        if current_cat is None:
            continue

        # Nested sub-bullet (2+ leading spaces)
        if re.match(r"^\s{2,}[-*]\s+", line):
            bullet_text = clean_text(re.sub(r"^\s{2,}[-*]\s+", "", line))
            if bullet_text:
                if last_group is not None:
                    last_group["details"].append(bullet_text)
                else:
                    last_group = {
                        "type": current_cat,
                        "title": "",
                        "summary": bullet_text,
                        "details": [],
                    }
                    current["en"].append(last_group)
            continue

        # Top-level bullet
        if re.match(r"^[-*]\s+", line):
            body = clean_text(re.sub(r"^[-*]\s+", "", line))
            if not body:
                continue

            # Split optional **Bold Heading**: description
            m_bold = re.match(r"^\*\*(.+?)\*\*:?\s*(.*)$", body)
            if m_bold:
                title = clean_text(m_bold.group(1).rstrip(":"))
                summary = clean_text(m_bold.group(2))
            else:
                title = ""
                summary = body

            last_group = {
                "type": current_cat,
                "title": title,
                "summary": summary,
                "details": [],
            }
            current["en"].append(last_group)
            continue

        # Continuation line for previous bullet
        if last_group is not None and line.startswith("  "):
            extra = clean_text(line)
            if last_group["details"]:
                last_group["details"][-1] = f"{last_group['details'][-1]} {extra}"
            elif last_group["summary"]:
                last_group["summary"] = f"{last_group['summary']} {extra}"
            else:
                last_group["summary"] = extra

    return releases


def _unescape_dart(s: str) -> str:
    return clean_text(
        s.replace("\\'", "'").replace('\\"', '"').replace("\\n", " ")
    )


def parse_app_changelog_dart(path: Path) -> dict[str, list[dict]]:
    """Extract Indonesian localized items per version from lib/ui/app_changelog.dart."""
    text = path.read_text(encoding="utf-8")
    by_version: dict[str, list[dict]] = {}

    blocks = re.split(r"ReleaseEntry\s*\(", text)[1:]
    for blk in blocks:
        m_ver = re.search(r"version:\s*'([^']+)'", blk)
        if not m_ver:
            continue
        ver = m_ver.group(1).strip()
        items: list[dict] = []

        for item_blk in re.split(r"ChangeItem\s*\(", blk)[1:]:
            m_type = re.search(r"type:\s*ChangeType\.(\w+)", item_blk)
            m_id = re.search(
                r"textId:\s*((?:'(?:\\.|[^'\\])*'\s*)+|(?:\"(?:\\.|[^\"\\])*\"\s*)+)",
                item_blk,
                re.DOTALL,
            )
            if not m_id:
                continue
            raw_literals = re.findall(
                r"'((?:\\.|[^'\\])*)'|\"((?:\\.|[^\"\\])*)\"", m_id.group(1)
            )
            joined = "".join(a or b for a, b in raw_literals)
            text_id = _unescape_dart(joined)
            if not text_id:
                continue
            items.append(
                {
                    "type": m_type.group(1) if m_type else "changed",
                    "text": text_id,
                }
            )
        if items:
            by_version[ver] = items

    return by_version


def main() -> None:
    releases = parse_changelog_md(CHANGELOG_MD)
    id_map = parse_app_changelog_dart(APP_CHANGELOG_DART)

    era_counts = {"v3.x": 0, "v2.x": 0, "v1.x": 0}
    for rel in releases:
        era_counts[rel["era"]] = era_counts.get(rel["era"], 0) + 1
        if rel["version"] in id_map:
            rel["id"] = id_map[rel["version"]]

    payload = {
        "latestVersion": releases[0]["version"] if releases else "0.0.0",
        "latestDate": releases[0]["date"] if releases else "",
        "firstVersion": releases[-1]["version"] if releases else "1.0.0",
        "firstDate": releases[-1]["date"] if releases else "",
        "totalReleases": len(releases),
        "eraCounts": era_counts,
        "releases": releases,
    }

    OUTPUT_JS.parent.mkdir(parents=True, exist_ok=True)
    header = (
        "// Auto-generated by tool/build_web_changelog.py from CHANGELOG.md & lib/ui/app_changelog.dart\n"
        "// Do not edit manually; re-run `python tool/build_web_changelog.py` after updating CHANGELOG.md.\n"
    )
    js_body = f"{header}window.LUNERA_CHANGELOG = {json.dumps(payload, ensure_ascii=False, separators=(',', ':'))};\n"
    OUTPUT_JS.write_text(js_body, encoding="utf-8")

    bilingual_count = sum(1 for r in releases if r["id"])
    print(
        f"Generated {OUTPUT_JS.relative_to(ROOT)}: "
        f"{len(releases)} releases ({payload['firstVersion']} -> {payload['latestVersion']}), "
        f"{bilingual_count} with ID summaries, {len(js_body):,} bytes."
    )


if __name__ == "__main__":
    main()
