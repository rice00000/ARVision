# Baked speech

The guide's voice is baked ahead of time (same pipeline as XRVision). The game only plays files: no runtime TTS on Quest or PC.

- **What gets baked:** every `say(...)` literal, content `intro` / `greeting` / `farewell` / `title` / `turn_to` / `arrive`, and lists in `content/voice/speech.tts`. Format strings split at `%s`: `"Find the %s!"` plays "find the" + "cup".
- **Bake:** `python tools/bake_speech.py` (macOS: `python3`). Install once: `python -m pip install -r tools/requirements.txt`. Windows uses SAPI, macOS `say`; voices are set in `speech.tts`.
- **Editor:** the `speech_baker` plugin rebakes on save; wait for **Speech: ready** before running or exporting.
- **Check:** `--check` fails when stale; `python tools/test.py` runs it, and `tests/speech_test.gd` checks every line resolves.
- Commit `content/voice/generated/` (OGGs + `index.json`). An unbaked line logs `[Speech] Unbaked text` and stays silent.
- New spoken text outside a `say(...)` literal or the lists above → add it to `lines` in `speech.tts`.

## Other languages

- **Where:** `content/voice/hi.json` holds the Hindi, line by line, and its voice. A new language is one more file like it.
- **Choose it:** staff page, *Look and language*. It is kept with the child and logged with each game (`vision.language`). A line with no translation is said in English.
- **After changing an English line:** `python tools/speech_review.py --missing` lists what needs translating. Lines only staff hear go in `english_only` in `speech.tts`.
- **Have it checked:** `python tools/speech_review.py` makes `build/speech_review_hi.html`, one file to send to a native speaker (needs `ffmpeg`). They listen, correct, and send back a small file: `python tools/speech_review.py --apply <file>` puts their words in and bakes them.
- The Hindi is a draft until a native speaker has checked it.
