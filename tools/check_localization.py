#!/usr/bin/env python3
"""Fail the build on missing English text, damaged placeholders or duplicate keys."""
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
catalog = ROOT / "locale/en.po"
cyrl = re.compile(r"[\u0400-\u04ff]")
markers = re.compile(r"%(?:%|[0-9]*[ds])")
errors = []
entries = {}
# Keep each PO field on a single physical line. The header has no msgid.
for block in catalog.read_text(encoding="utf-8").split("\n\n"):
    lines = [line for line in block.splitlines() if line and not line.startswith("#")]
    if not lines or lines[0] == 'msgid ""':
        continue
    if len(lines) != 2 or not lines[0].startswith("msgid ") or not lines[1].startswith("msgstr "):
        errors.append(f"Invalid PO entry: {block}")
        continue
    source = json.loads(lines[0][6:])
    target = json.loads(lines[1][7:])
    if source in entries:
        errors.append(f"Duplicate key: {source}")
    entries[source] = target
    if not target.strip() or cyrl.search(target) or markers.findall(source) != markers.findall(target):
        errors.append(f"Invalid translation: {source} -> {target}")

def require(key, location):
    if cyrl.search(key) and key not in entries:
        errors.append(f"{location} needs an English translation: {key}")

# The dialogue view removes these names before assigning text to the label.
game = (ROOT / "bunker.gd").read_text(encoding="utf-8")
speakers = json.loads(re.search(r"for name_tag in (\[.*?\]):", game).group(1))
for path in sorted(ROOT.rglob("*.gd")):
    rel = path.relative_to(ROOT)
    if rel.parts[0] in ("tests", "tools", "build") or rel.parts[0].startswith("."):
        continue
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        for quoted in re.findall(r'"(?:[^"\\]|\\.)*"', line):
            if not cyrl.search(quoted):
                continue
            key = json.loads(quoted)
            if key == "Русский" and "_language.text" in line:
                continue  # Native name of the alternate language.
            if key == "Крупу давно забрали. " and "meal.trim_prefix" in line:
                continue  # Complete sentences checked below, including old saves.
            for name in speakers:
                if key.startswith(name + ": "):
                    key = key[len(name) + 2:]
                    break
            require(key, f"{rel}:{number}")

day = (ROOT / "day_three.gd").read_text(encoding="utf-8")
for meal in re.findall(r'"Ирина: ([^"]+)"', day.split("var meal :=")[1].split("notes[id]")[0]):
    require("Крупу давно забрали. " + meal, "Dinner journal entry")

shell = (ROOT / "web/index.html").read_text(encoding="utf-8")
for line in shell.splitlines():
    if "<noscript>" in line:  # Both languages are displayed without JavaScript.
        continue
    for key in re.findall(r'>([^<>]+)<|"([^"]+)"', line):
        require((key[0] or key[1]).strip(), "Web shell")
if errors:
    sys.exit("\n".join(errors))
print(f"English coverage OK ({len(entries)} messages)")
