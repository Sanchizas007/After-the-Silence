#!/usr/bin/env python3
"""Turn raw ElevenLabs downloads into the audio files the game ships.

macOS only (it decodes MP3 with `afconvert`); needs NumPy.

    python3 tools/audio_build.py ambience RAW_DIR   # sound/amb_*.wav and sound/wind.wav
    python3 tools/audio_build.py steps RAW_DIR      # sound/{snow,wood,concrete,planks}_N.wav
    python3 tools/audio_build.py intro RAW_DIR      # sound/intro_*.wav for the opening film
    python3 tools/audio_build.py chapter3 RAW_DIR   # sound/amb_{gate,hall,sickroom,ward,yard}.wav, gong, chain, calling
    python3 tools/audio_build.py chapter4 RAW_DIR   # sound/amb_{rails,village,platform,duty}.wav, ice_lock
    python3 tools/audio_build.py voice              # voice_index.gd from voice/ + catalog.json

RAW_DIR holds the downloaded MP3s named amb_<place>.mp3, trial_wind.mp3 and
<surface>_<n>.mp3 (see tools/voice/audio_manifest.json for where each came from).
For `intro`, RAW_DIR holds intro_blast.mp3, intro_alarm.mp3, intro_flash.mp3 and
intro_drone.mp3.
Voice files go straight into voice/<lang>/<key>.mp3; this tool never touches
them, it only measures their loudness so the game can level them at runtime.
"""
import json
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SOUND = ROOT / "sound"
RATE = 22050


def decode(path):
    """MP3 -> mono float samples at RATE."""
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "x.wav"
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", str(path), str(wav)],
                       check=True, capture_output=True)
        with wave.open(str(wav)) as w:
            return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768


def save(name, x):
    x = np.clip(x, -1, 1)
    with wave.open(str(SOUND / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "NONE"))
        out.writeframes((x * 32767).astype("<i2").tobytes())


def rms(x):
    return float(np.sqrt(np.mean(x ** 2)))


def soft_limit(x, knee=0.6, ceiling=0.95):
    """Linear below the knee, then a smooth approach to the ceiling."""
    a = np.abs(x)
    over = np.maximum(a - knee, 0)
    return np.sign(x) * np.where(a <= knee, a, knee + (ceiling - knee) * np.tanh(over / (ceiling - knee)))


def compress(x, thresh, ratio=4.0, attack=0.004, release=0.18):
    """Tame crackle and drip peaks so a bed can sit at a steady level."""
    up = np.exp(-1.0 / (RATE * attack))
    down = np.exp(-1.0 / (RATE * release))
    env = np.empty_like(x)
    level = 0.0
    for i, v in enumerate(np.abs(x)):
        k = up if v > level else down
        level = k * level + (1 - k) * v
        env[i] = level
    over_db = np.maximum(20 * np.log10(np.maximum(env, 1e-9) / thresh), 0)
    return x * 10 ** (-over_db * (1 - 1 / ratio) / 20)


def make_loop(x, fade):
    """Equal-power crossfade of the tail into the head, so the wrap is seamless."""
    n = len(x)
    length = int(fade * RATE)
    t = np.arange(length) / length
    y = x[: n - length].copy()
    y[:length] = x[:length] * np.sin(t * np.pi / 2) + x[n - length:] * np.cos(t * np.pi / 2)
    return y


def ambience(raw):
    target = 0.10
    for place in ["bunker", "court", "shop", "tracks", "district", "flat", "convoy", "motel",
                  "landing", "shelter", "cellar", "galley", "jetty", "bank", "wind"]:
        source = raw / ("trial_wind.mp3" if place == "wind" else "amb_%s.mp3" % place)
        x = decode(source)
        x = x - x.mean()
        crest = float(np.abs(x).max()) / rms(x)
        if crest > 5:
            x = compress(x, 1.8 * rms(x), 6.0, 0.002)
        y = make_loop(x, 1.5 if place == "wind" else 2.0)
        y = soft_limit(y * target / rms(y))
        name = "wind" if place == "wind" else "amb_" + place
        save(name, y)
        print("%-14s %5.1fs loop  crest %4.1f -> %4.1f  rms %.3f  peak %.2f" % (
            name, len(y) / RATE, crest, np.abs(y).max() / rms(y), rms(y), np.abs(y).max()))


# Per surface: the takes, how long to keep, and the loudness of the old synthesized steps.
STEPS = {
    "snow": (["trial_snow1", "trial_snow2", "step_snow3", "step_snow4"], 0.55, 0.103),
    "wood": (["trial_wood1", "trial_wood2", "step_wood3", "step_wood4"], 0.42, 0.098),
    "concrete": (["trial_concrete1", "trial_concrete2", "step_concrete3", "step_concrete4"], 0.45, 0.136),
    "planks": (["step_planks1", "step_planks2", "step_planks3", "step_planks4"], 0.45, 0.120),
}


def steps(raw):
    for surface, (takes, length, loudness) in STEPS.items():
        number = 0
        for take in takes:
            x = decode(raw / (take + ".mp3"))
            x = x - x.mean()
            # Cut one footfall: the loudest event, starting where it rises out of the quiet.
            width = int(0.015 * RATE)
            smooth = np.convolve(np.abs(x), np.ones(width) / width, mode="same")
            top = int(np.argmax(smooth))
            quiet = np.where(smooth[:top] < 0.15 * smooth[top])[0]
            first = int(quiet[-1]) if len(quiet) else 0
            start = max(0, first - int(0.008 * RATE))
            want = int(length * RATE)
            if len(x) - start < 0.8 * want:
                print("skip %s: its loudest step comes too late to keep a whole footfall" % take)
                continue
            number += 1
            clip = x[start: start + want]
            if len(clip) < want:
                clip = np.pad(clip, (0, want - len(clip)))
            fade_in = int(0.003 * RATE)
            fade_out = int(0.12 * RATE)
            clip[:fade_in] *= np.linspace(0, 1, fade_in)
            clip[want - fade_out:] *= np.cos(np.linspace(0, np.pi / 2, fade_out)) ** 2
            clip = soft_limit(clip * loudness / rms(clip), 0.7, 0.885)
            save("%s_%d" % (surface, number), clip)
            print("%s_%d  from %s  starts %.3fs  peak %.2f  rms %.3f" % (surface, number, take, start / RATE, np.abs(clip).max(), rms(clip)))


def intro(raw):
    """One-shot effects of the opening film, and the drone bed it plays under the narration."""
    for name in ["intro_blast", "intro_alarm", "intro_flash"]:
        x = decode(raw / (name + ".mp3"))
        x = x - x.mean()
        y = soft_limit(x * 0.8 / np.abs(x).max(), 0.6, 0.92)
        # A tail that stops dead would click in the middle of the film.
        fade = int(0.25 * RATE)
        y[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
        save(name, y)
        print("%-12s %5.1fs  peak %.2f  rms %.3f" % (name, len(y) / RATE, np.abs(y).max(), rms(y)))
    x = decode(raw / "intro_drone.mp3")
    x = x - x.mean()
    y = make_loop(x, 2.0)
    y = soft_limit(y * 0.10 / rms(y))
    save("intro_drone", y)
    print("intro_drone  %5.1fs loop  rms %.3f  peak %.2f" % (len(y) / RATE, rms(y), np.abs(y).max()))


def chapter3(raw):
    """Chapter III: the five room beds, and the one-shots of the gate, the chain and the call."""
    target = 0.10
    for place in ["gate", "hall", "sickroom", "ward", "yard"]:
        x = decode(raw / ("amb_%s.mp3" % place))
        x = x - x.mean()
        crest = float(np.abs(x).max()) / rms(x)
        if crest > 5:
            x = compress(x, 1.8 * rms(x), 6.0, 0.002)
        y = make_loop(x, 2.0)
        y = soft_limit(y * target / rms(y))
        save("amb_" + place, y)
        print("%-14s %5.1fs loop  crest %4.1f -> %4.1f  rms %.3f  peak %.2f" % (
            "amb_" + place, len(y) / RATE, crest, np.abs(y).max() / rms(y), rms(y), np.abs(y).max()))
    for name, peak in [("gong", 0.8), ("chain", 0.8), ("calling", 0.55)]:
        x = decode(raw / (name + ".mp3"))
        x = x - x.mean()
        y = soft_limit(x * peak / np.abs(x).max(), 0.6, 0.92)
        fade = int(0.3 * RATE)
        y[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
        save(name, y)
        print("%-14s %5.1fs  peak %.2f  rms %.3f" % (name, len(y) / RATE, np.abs(y).max(), rms(y)))


def speech_level(x):
    """RMS over the frames that actually carry speech, ignoring pauses."""
    frame = int(0.05 * RATE)
    count = len(x) // frame
    blocks = x[: count * frame].reshape(count, frame)
    energy = np.sqrt((blocks ** 2).mean(axis=1))
    voiced = energy > 0.1 * energy.max()
    return float(np.sqrt((blocks[voiced] ** 2).mean()))


def voice():
    catalog = json.loads((ROOT / "tools" / "voice" / "catalog.json").read_text(encoding="utf-8"))
    gains = {}
    for line in catalog:
        pair = []
        for lang in ("ru", "en"):
            x = decode(ROOT / "voice" / lang / (line["key"] + ".mp3"))
            gain = 20 * np.log10(0.09 / speech_level(x))
            gain = min(gain, 20 * np.log10(0.9 / np.abs(x).max()), 12.0)
            pair.append(round(float(max(gain, -12.0)), 1))
        gains[line["key"]] = pair
    packs = {}
    for line in catalog:
        packs.setdefault(line["pack"], []).append(line["key"])
    out = ["# Generated by tools/audio_build.py voice. Do not edit.",
           "# Cutscene voice-over: the key is the first 12 hex characters of the SHA-1 of the",
           "# Russian source line; each key has voice/ru/<key>.mp3 and voice/en/<key>.mp3.",
           "extends RefCounted", "",
           "# key -> [Russian gain dB, English gain dB], levelling every take to one speech loudness",
           "const GAIN := {"]
    out += ['\t"%s": [%s, %s],' % (k, g[0], g[1]) for k, g in gains.items()]
    out += ["}", "", "# Level pack -> keys whose recordings ship inside it", "const BY_PACK := {"]
    for pack, keys in packs.items():
        out.append('\t"%s": [%s],' % (pack, ", ".join('"%s"' % k for k in keys)))
    out.append("}")
    (ROOT / "voice_index.gd").write_text("\n".join(out) + "\n", encoding="utf-8")
    spread = [g for pair in gains.values() for g in pair]
    print("voice_index.gd: %d lines, gain %.1f..%.1f dB" % (len(gains), min(spread), max(spread)))


def chapter4(raw):
    """Chapter IV: the four room beds, and the one-shot of the iced padlock on the station door."""
    target = 0.10
    for place in ["rails", "village", "platform", "duty"]:
        x = decode(raw / ("amb_%s.mp3" % place))
        x = x - x.mean()
        crest = float(np.abs(x).max()) / rms(x)
        if crest > 5:
            x = compress(x, 1.8 * rms(x), 6.0, 0.002)
        y = make_loop(x, 2.0)
        y = soft_limit(y * target / rms(y))
        save("amb_" + place, y)
        print("%-14s %5.1fs loop  crest %4.1f -> %4.1f  rms %.3f  peak %.2f" % (
            "amb_" + place, len(y) / RATE, crest, np.abs(y).max() / rms(y), rms(y), np.abs(y).max()))
    x = decode(raw / "ice_lock.mp3")
    x = x - x.mean()
    y = soft_limit(x * 0.8 / np.abs(x).max(), 0.6, 0.92)
    fade = int(0.3 * RATE)
    y[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
    save("ice_lock", y)
    print("%-14s %5.1fs  peak %.2f  rms %.3f" % ("ice_lock", len(y) / RATE, np.abs(y).max(), rms(y)))


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "ambience":
        ambience(Path(sys.argv[2]))
    elif len(sys.argv) >= 3 and sys.argv[1] == "steps":
        steps(Path(sys.argv[2]))
    elif len(sys.argv) >= 3 and sys.argv[1] == "intro":
        intro(Path(sys.argv[2]))
    elif len(sys.argv) >= 3 and sys.argv[1] == "chapter3":
        chapter3(Path(sys.argv[2]))
    elif len(sys.argv) >= 3 and sys.argv[1] == "chapter4":
        chapter4(Path(sys.argv[2]))
    elif len(sys.argv) == 2 and sys.argv[1] == "voice":
        voice()
    else:
        sys.exit(__doc__)
