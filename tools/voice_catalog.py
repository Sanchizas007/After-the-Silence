#!/usr/bin/env python3
"""Build the list of cutscene lines that get a voice-over.

Voice-over exists only in cutscenes: the full-screen illustrated dialogue
scenes (`_say(..., true)`), the captions of the five night stills and the
narration of the opening film (intro.gd).
Everything else stays text only.

The game finds a recording by the SHA-1 of the Russian source line exactly as
it is stored in the script (the same string Godot keeps in `_lines`), so the
file name never depends on the English translation and survives text edits
only if the Russian line is unchanged.

    python3 -I tools/voice_catalog.py            # write tools/voice/catalog.json
    python3 -I tools/voice_catalog.py --print    # also print RU / EN side by side
    python3 -I tools/voice_catalog.py --check    # change nothing; fail if a cutscene line has no recording
"""
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "tools" / "voice" / "catalog.json"

# The script that shows a line splits off these names itself (bunker.gd,
# _refresh_dialogue). Other prefixes stay inside the translated string.
SPLIT_NAMES = ["Ирина", "Максим", "Нина", "Дежурная", "Семён", "Вера", "Лев", "Матвей", "Остап", "Раиса", "Назар", "Галина", "Оксана", "Богдан", "Тамара", "Повар"]
FEMALE = {"Ирина", "Нина", "Дежурная", "Вера", "Женщина из окна", "Тамара", "Раиса", "Галина", "Оксана", "Повар"}
MALE = {"Максим", "Семён", "Лев", "Мужчина", "Матвей", "Остап", "Назар", "Богдан"}
# Narration and unnamed voices use the male voice of the pair.
NARRATOR = "narrator"

# Where each portrait scene is played: (file, enclosing function) -> pack key.
# The line index also matters in expedition.gd, which holds two places.
PACK_BY_FUNCTION = {
    ("day_three.gd", "interact"): "district",
    ("day_three.gd", "_encounter"): "district",
    ("day_four.gd", "interact"): "convoy",
    ("day_four.gd", "_motel"): "motel",
    ("crossing.gd", "arrive"): "cellar",
    ("crossing.gd", "_shelter"): "shelter",
    ("crossing.gd", "_cellar"): "cellar",
    ("crossing.gd", "_galley"): "galley",
    ("crossing.gd", "_jetty"): "jetty",
    ("expedition.gd", "_nina"): "shop",
    ("sanatorium.gd", "arrive"): "gate",
    ("sanatorium.gd", "_hall"): "hall",
    ("sanatorium.gd", "_yard"): "yard",
    ("station.gd", "_walk"): "rails",
    ("station.gd", "_camp"): "rails",
    ("station.gd", "_camp_after"): "rails",
    ("station.gd", "_collapse"): "village",
    ("station.gd", "_ledger"): "duty",
    ("station.gd", "_last_night"): "duty",
    ("station.gd", "_dawn"): "duty",
}
NIGHT_PACKS = ["", "night", "tracks", "flat", "motel", "shelter", "hall"]

# Numbers and times the speech model would read the wrong way.
SPOKEN = {
    "ru": [("3072", "три ноль семь два"), ("18:40", "восемнадцать сорок")],
    "en": [("3072", "three-oh-seven-two"), ("18:40", "eighteen forty")],
}


def split_args(src, start):
    depth, i, args, cur, quote = 1, start, [], [], None
    while i < len(src) and depth > 0:
        c = src[i]
        if quote:
            cur.append(c)
            if c == "\\":
                cur.append(src[i + 1])
                i += 1
            elif c == quote:
                quote = None
        elif c in "\"'":
            quote = c
            cur.append(c)
        elif c in "([{":
            depth += 1
            cur.append(c)
        elif c in ")]}":
            depth -= 1
            if depth == 0:
                args.append("".join(cur))
                break
            cur.append(c)
        elif c == "," and depth == 1:
            args.append("".join(cur))
            cur = []
        else:
            cur.append(c)
        i += 1
    return args, i


def literals(text):
    # `&"name"` is a StringName key, not text.
    return [bytes(m, "utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")
            if "\\" in m else m
            for m in re.findall(r'(?<![&\w])"((?:[^"\\]|\\.)*)"', text)]


def array_items(array_src):
    inner = array_src.strip()
    assert inner.startswith("["), inner[:40]
    args, _ = split_args(inner, 1)
    return [a.strip() for a in args if a.strip()]


def functions(lines):
    found = []
    for number, text in enumerate(lines, 1):
        m = re.match(r"(?:static )?func (\w+)", text)
        if m:
            found.append((number, m.group(1)))
    return found


def enclosing(funcs, line):
    name = ""
    for number, func in funcs:
        if number <= line:
            name = func
    return name


def po_catalog():
    text = (ROOT / "locale" / "en.po").read_text(encoding="utf-8")
    entries, msgid, msgstr, mode = {}, None, None, None

    def unquote(s):
        return json.loads(s)

    for raw in text.split("\n"):
        raw = raw.strip()
        if raw.startswith("msgid "):
            if msgid is not None:
                entries[msgid] = msgstr
            msgid, msgstr, mode = unquote(raw[6:]), "", "id"
        elif raw.startswith("msgstr "):
            msgstr, mode = unquote(raw[7:]), "str"
        elif raw.startswith('"'):
            if mode == "id":
                msgid += unquote(raw)
            elif mode == "str":
                msgstr += unquote(raw)
    if msgid is not None:
        entries[msgid] = msgstr
    return entries


def speaker_of(full, who):
    m = re.match(r"^([А-ЯЁ][а-яё]+(?: [а-яё]+){0,2}): ", full)
    if m and m.group(1) in FEMALE | MALE:
        return m.group(1), full[m.end():]
    if who in FEMALE | MALE and not m:
        return who, full
    return NARRATOR, full


def voice_of(speaker):
    return "female" if speaker in FEMALE else "male"


def spoken(text, lang):
    for old, new in SPOKEN[lang]:
        # Start of a sentence or a quotation: keep the capital letter.
        text = re.sub(r"(^|[«“])" + re.escape(old), lambda m: m.group(1) + new[0].upper() + new[1:], text)
        text = text.replace(old, new)
    return text


def collect():
    items = []
    for name in ["expedition.gd", "day_three.gd", "day_four.gd", "crossing.gd", "sanatorium.gd", "station.gd"]:
        src = (ROOT / name).read_text(encoding="utf-8")
        lines = src.split("\n")
        funcs = functions(lines)
        for m in re.finditer(r"_say\(", src):
            args, _ = split_args(src, m.end())
            if len(args) < 4 or args[3].strip() != "true":
                continue
            line = src.count("\n", 0, m.start()) + 1
            func = enclosing(funcs, line)
            who = literals(args[0])[0] if literals(args[0]) else ""
            pack = PACK_BY_FUNCTION.get((name, func))
            if name == "expedition.gd" and func == "interact":
                # The dispatcher booth is on the tram tracks, the "give" case is in the shop.
                pack = "tracks" if "Диспетчерская" in args[0] else "shop"
            texts = []
            if args[1].strip() == "lines":
                body = "\n".join(lines[funcs_start(funcs, func) - 1:])
                texts = [t for t in re.findall(r'lines\.append\("((?:[^"\\]|\\.)*)"\)', body.split("\nfunc ")[0] + "\n")]
            else:
                for item in array_items(args[1]):
                    if item.startswith('"'):
                        texts.append(literals(item)[0])
                    else:
                        window = "\n".join(lines[max(0, line - 14):line])
                        found = re.search(r"var %s\s*:?=\s*(.+)" % re.escape(item), window)
                        assert found, f"{name}:{line} cannot resolve {item}"
                        texts.extend(literals(found.group(1)))
            for text in texts:
                items.append({"scene": f"{name}:{func}:{line}", "pack": pack, "who": who, "full": text})
    sleep = (ROOT / "journey_ui.gd").read_text(encoding="utf-8")
    captions = re.findall(r'caption (?::=|=) "((?:[^"\\]|\\.)*)"', sleep)
    for number, text in enumerate(captions, 1):
        items.append({"scene": f"journey_ui.gd:night:{number}", "pack": NIGHT_PACKS[number], "who": "", "full": text})
    # The opening film: one narrated line per picture, in intro.gd's FRAMES.
    film = (ROOT / "intro.gd").read_text(encoding="utf-8")
    for number, (frame, text) in enumerate(re.findall(r'\["(intro_\w+)", "((?:[^"\\]|\\.)*)", \[', film), 1):
        items.append({"scene": f"intro.gd:{frame}", "pack": "intro", "who": "", "full": text})
    return items


def funcs_start(funcs, name):
    for number, func in funcs:
        if func == name:
            return number
    raise KeyError(name)


def main():
    po = po_catalog()
    out, seen, missing = [], set(), []
    for item in collect():
        full = item["full"]
        key = hashlib.sha1(full.encode("utf-8")).hexdigest()[:12]
        if key in seen:
            continue
        seen.add(key)
        speaker, ru = speaker_of(full, item["who"])
        # What the player sees: the prefix is split off for the seven known names.
        shown = ru if speaker in SPLIT_NAMES else full
        en = po.get(shown)
        if en is None:
            missing.append(shown)
            en = ""
        en_body = re.sub(r"^[A-Z][A-Za-z ]+: ", "", en) if speaker not in SPLIT_NAMES and speaker != NARRATOR and en.startswith(("Man:", "Woman")) else en
        out.append({
            "key": key, "pack": item["pack"], "scene": item["scene"], "speaker": speaker,
            "voice": voice_of(speaker), "source": full, "ru": spoken(ru, "ru"),
            "en": spoken(en_body, "en"), "en_shown": en,
        })
    if "--check" in sys.argv:
        # A line that was edited or added since the recordings were made.
        silent = [x["source"] for x in out
                  if not all((ROOT / "voice" / lang / (x["key"] + ".mp3")).exists() for lang in ("ru", "en"))]
        for line in silent:
            print("NO RECORDING:", line)
        if missing or silent:
            sys.exit(1)
        print("every cutscene line has a Russian and an English recording (%d lines)" % len(out))
        return
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    chars = {"ru": sum(len(x["ru"]) for x in out), "en": sum(len(x["en"]) for x in out)}
    print(f"{len(out)} lines, {chars['ru']} RU chars, {chars['en']} EN chars -> {OUT.relative_to(ROOT)}")
    for voice in ("male", "female"):
        group = [x for x in out if x["voice"] == voice]
        print(f"  {voice}: {len(group)} lines, {sum(len(x['ru']) for x in group)} RU chars")
    if missing:
        print("MISSING in en.po:", *missing, sep="\n  ")
        sys.exit(1)
    if "--print" in sys.argv:
        for x in out:
            print(f"\n[{x['pack']}] {x['speaker']} ({x['voice']})\n RU: {x['ru']}\n EN: {x['en']}")


if __name__ == "__main__":
    main()
