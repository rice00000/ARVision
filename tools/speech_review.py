"""A page to send to someone who speaks the language, and their answers back (docs/baked-speech.md).

python tools/speech_review.py                     build/speech_review_hi.html: every line, read aloud
python tools/speech_review.py --apply review.json their corrections into content/voice/hi.json, then bake
python tools/speech_review.py --missing           lines with no translation, and translations never said"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import base64
import json
import subprocess
import sys

from bake_speech import CONFIG, INDEX, ROOT, TRANSLATIONS, bake, bake_lock, collect, key_of, lines_of, write_json

PAGE = ROOT / "tools/speech_review.html"


def clips_for(text, clips):
    """The English files that say [text], as the game picks them: the longest baked phrases in turn."""
    left, found = key_of(text), []
    while left:
        key = next((key for key in sorted(clips, key=len, reverse=True) if left == key or left.startswith(key + " ")), None)
        if key is None:
            return []
        found.append(clips[key])
        left = left[len(key):].strip()
    return found


def sound(paths):
    """The clips one after another as one small MP3, which every phone plays."""
    files = [str(ROOT / path[6:]) for path in paths]
    inputs = [word for file in files for word in ("-i", file)]
    joined = "".join(f"[{i}:a]" for i in range(len(files))) + f"concat=n={len(files)}:v=0:a=1"
    mp3 = subprocess.run(["ffmpeg", "-loglevel", "error", *inputs, "-filter_complex", joined, "-ac", "1", "-b:a", "40k",
                          "-f", "mp3", "-"], check=True, capture_output=True).stdout
    return base64.b64encode(mp3).decode()


def build(code):
    index = json.loads(INDEX.read_text(encoding="utf-8"))
    translation = json.loads(TRANSLATIONS[code].read_text(encoding="utf-8"))
    lines = index["translations"][code]["lines"]
    groups = [{"title": group["title"], "about": group["about"], "lines": [{"english": english, "said": said}
              for english, said in group["lines"].items()]} for group in translation["groups"]]
    every = [line for group in groups for line in group["lines"]]
    with ThreadPoolExecutor(12) as pool:
        for line, english, said in zip(every, pool.map(lambda line: sound(clips_for(line["english"], index["clips"])), every),
                                       pool.map(lambda line: sound([lines[key_of(line["english"])][1]]), every)):
            line["english_sound"], line["said_sound"] = english, said
    data = {"code": code, "name": translation["name"], "groups": groups}
    out = ROOT / f"build/speech_review_{code}.html"
    out.write_text(PAGE.read_text(encoding="utf-8").replace("/*DATA*/null", json.dumps(data, ensure_ascii=False).replace("<", "\\u003c")),
                   encoding="utf-8")
    print(f"{out} ({out.stat().st_size / 1e6:.1f} MB, {len(every)} lines)")


def apply(path):
    review = json.loads(path.read_text(encoding="utf-8"))
    file = TRANSLATIONS[review["code"]]
    translation = json.loads(file.read_text(encoding="utf-8"))
    print(f"From {review['reviewer'] or 'someone'}: {review['good']} good")
    for answer in review["answers"]:
        group = next((group for group in translation["groups"] if answer["english"] in group["lines"]), None)
        if group is None:
            print(f"\n{answer['english']}\n   the game no longer says this")
            continue
        now = group["lines"][answer["english"]]
        print(f"\n{answer['english']}\n   {now}")
        if answer["said"] != answer["was"]:
            if now == answer["was"]:
                group["lines"][answer["english"]] = answer["said"]
                print(f"-> {answer['said']}")
            else:
                print(f"   NOT CHANGED: edited here since the page was made. Theirs: {answer['said']}")
        if answer["sound"]:
            print("   sounds wrong")
        if answer["note"]:
            print(f"   note: {answer['note']}")
    write_json(file, translation)
    with bake_lock():
        bake(False, lambda **_: None)


def missing(code):
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    phrases = collect(config)
    translated = lines_of(json.loads(TRANSLATIONS[code].read_text(encoding="utf-8")))
    said = {part for english in translated for part in _parts(english, phrases)}
    english_only = {key_of(text) for text in config["english_only"] + config["names"]}
    without = [text for key, text in phrases.items() if key not in said and key not in english_only and not key.isdigit()]
    never = [english for english in translated if not _parts(english, phrases)]
    print(f"No {code}, said in English: {len(without)}", *without, sep="\n   ")
    print(f"Translated but never said: {len(never)}", *never, sep="\n   ")
    return 1 if without or never else 0


def _parts(text, phrases):
    return clips_for(text, {key: key for key in phrases})


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--language", default="hi", choices=TRANSLATIONS)
    parser.add_argument("--apply", type=Path, metavar="REVIEW")
    parser.add_argument("--missing", action="store_true")
    args = parser.parse_args()
    if args.apply:
        return apply(args.apply)
    if args.missing:
        return missing(args.language)
    return build(args.language)


if __name__ == "__main__":
    sys.exit(main())
