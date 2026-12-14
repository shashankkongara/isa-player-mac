#!/usr/bin/env python3
"""Replaces the upstream project's name in user-visible text with "ISA Player".

Touches only text a user can read: values in .strings files (all languages, keys stay as they are),
and title / toolTip / placeholder / text content in .xib files. Identifiers, keys, module names,
class names and copyright lines are left alone.
usage: python3 isa-build/tools/rebrand.py [--check]
"""
import re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
NAME = "ISA Player"

def fix(text: str) -> str:
    # Links to the upstream website / issue tracker: keep the words, drop the link.
    text = re.sub(r'<a href=\\?"https?://[^"\\]*(?:iina\.io|github\.com/iina)[^"\\]*\\?">(.*?)</a>', r'\1', text)
    text = re.sub(r'\s*(?:Please visit our website|Visit) https?://(?:www\.)?iina\.io[^.。]*[.。]?', '', text)
    text = re.sub(r'https?://(?:www\.|nightly\.)?iina\.io/?', '', text)
    text = re.sub(r'\.iinaplgz', '.plgz', text)
    text = re.sub(r'IINA', NAME, text)
    return text

# Credits that name who did the work (the translators of the upstream project) stay as they are.
KEEP_KEYS = {"HLj-vT-kNp.title"}

STR_LINE = re.compile(r'^(\s*"(?:[^"\\]|\\.)*"\s*=\s*")((?:[^"\\]|\\.)*)(";.*)$')
COMMENT = re.compile(r'^(\s*/\*.*)$')

def do_strings(p: pathlib.Path) -> int:
    old = p.read_text(encoding="utf-8")
    out = []
    for line in old.split("\n"):
        m = STR_LINE.match(line)
        if m and m.group(1).strip().split('"')[1] not in KEEP_KEYS:
            line = m.group(1) + fix(m.group(2)) + m.group(3)
        elif m:
            pass
        elif line.lstrip().startswith("/*") and not any(k.split(".")[0] in line for k in KEEP_KEYS):
            # xib-generated comments quote the title; keep the ObjectID part intact
            line = re.sub(r'(title|placeholderString|toolTip|label) = "(.*?)"; (ObjectID)',
                          lambda mm: f'{mm.group(1)} = "{fix(mm.group(2))}"; {mm.group(3)}', line)
        out.append(line)
    new = "\n".join(out)
    if new != old:
        if "--check" not in sys.argv: p.write_text(new, encoding="utf-8")
        return 1
    return 0

ATTR = re.compile(r'\b(title|toolTip|placeholderString|stringValue|label|paletteLabel)="([^"]*)"')
TEXT = re.compile(r'(<(?:string|mutableString)[^>]*>)([^<]*)(</(?:string|mutableString)>)')

def do_xib(p: pathlib.Path) -> int:
    old = p.read_text(encoding="utf-8")
    new = ATTR.sub(lambda m: m.group(0) if "localization is powered by Crowdin" in m.group(2)
                   else f'{m.group(1)}="{fix(m.group(2))}"', old)
    new = TEXT.sub(lambda m: m.group(1) + fix(m.group(2)) + m.group(3), new)
    if new != old:
        if "--check" not in sys.argv: p.write_text(new, encoding="utf-8")
        return 1
    return 0

n = 0
for p in sorted((ROOT / "iina").rglob("*.strings")) + sorted((ROOT / "OpenInIINA").rglob("*.strings")):
    n += do_strings(p)
for p in sorted((ROOT / "iina").rglob("*.xib")):
    n += do_xib(p)
print(f"{n} files {'would change' if '--check' in sys.argv else 'changed'}")
