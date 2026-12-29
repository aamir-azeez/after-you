"""Puts the levels' words into a build, and stops a build that would go without them. The words are private, so Git never has
them (.gitignore): every build that players get runs this, on the owner's machine and on GitHub (.github/workflows/ios.yml).

  level_words.py install --from <folder or sealed file> [--game game]   checks them, puts them into game/content/talk
  level_words.py verify <apk, aab, ipa or pck> [--game game]            the built app holds exactly those
  level_words.py remove [--game game]                                   takes them out again
  level_words.py seal <folder> <file> [--game game]                     one locked file that can stand in a public place

Which words a build needs comes from the game: a file for every level with a story, those of services/word_files.gd ALSO, and
in each the marks and talks its content/story/<level>.gd goes by, so words older than the levels are refused. While the story is
off (content/chapters/index.gd STORY) a build needs none and gets none, and one that holds some is refused.
A sealed file is opened with the key in the environment (LEVEL_WORDS_KEY: 32 random bytes in base64), never on the command
line. Nothing here prints a word: the logs of the public repo are public too. No packages are needed, only openssl."""
import argparse, base64, datetime, hashlib, hmac, json, mmap, os, re, shutil, subprocess, sys, zipfile, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEY = "LEVEL_WORDS_KEY"
HEAD = b"level words 1\n"
LIST = "files.json"

TEMPERS = ["cheery", "curious", "calm", "grumbly"]
PIPS = {"orange", "blue", "pip", "friend"}
LINE = {"speaker", "mood", "place", "text", "variants", "pairs", "text_without_name", "listeners", "cue", "to", "beat", "lasts", "mark", "moods"}
# The faces of game/presentation/feelings.gd a line may name.
MOODS = {"normal", "joy", "sad", "surprised", "thinking", "mad", "startled", "queasy"}
FILLED = {"name", "orange_name", "blue_name", "other_name", "played_name", "whistle", "whistles"}


class Refused(Exception):
    """why a build stops; its text is safe for a public log"""


# --- The format (game/services/talk_script.gd, level_words.gd) ---

def problems(level, names, show=False):
    """what in a level's words the game can't read, one line each. `names` are the names a text may fill in ({elder}).
    With `show` a line quotes the words it is about: for a private screen only."""
    found = []
    quote = lambda said: f": {said}" if show else ""
    def words(where, said, button=False):
        for text in said if isinstance(said, list) else [said]:
            if not isinstance(text, str) or not text.strip(): found.append(f"{where}: no words"); continue
            for token in re.findall(r"\{(\w+)\}", text):
                if token not in names and token not in FILLED: found.append(f"{where}: a name stands for nobody" + quote(f"{{{token}}} in {text}"))
                elif button and token.endswith("name"): found.append(f"{where}: a name on a button" + quote(text))
        if isinstance(said, list) and not said: found.append(f"{where}: no words")
    def each(where, by, then):
        if not isinstance(by, dict) or list(by) != TEMPERS: found.append(f"{where}: not one for each personality" + quote(list(by))); return
        for temper, said in by.items(): then(f"{where} {temper}", said)
    def walk(where, lines):
        for number, line in enumerate(lines):
            at = f"{where} line {number}"
            if "picture" in line: continue
            if "options" in line:
                if not line["options"]: found.append(f"{at}: a question without answers")
                for option in line["options"]:
                    if option.get("variants"): each(at, option["variants"], lambda place, said: words(place, said, True))
                    else: words(at, option.get("text"), True)
                    walk(at, option.get("leads_to", []))
                continue
            if set(line) - LINE: found.append(f"{at}: fields the game doesn't know" + quote(sorted(set(line) - LINE)))
            has = [key for key in ("text", "variants", "pairs") if line.get(key)]
            own = line.get("moods", {})
            if own and (has == ["text"] or set(own) - set(TEMPERS) or set(own.values()) - MOODS): found.append(f"{at}: moods is a face for a personality, on a line with words for each" + quote(own))
            if len(has) != 1: found.append(f"{at}: a line has one of text, variants and pairs, not {len(has)}")
            elif has == ["text"]: words(at, line["text"])
            elif has == ["variants"]: each(at, line["variants"], words)
            else:
                if line.get("speaker") not in PIPS: found.append(f"{at}: only one pip answers the other" + quote(line.get("speaker")))
                each(at, line["pairs"], lambda place, by: each(place, by, words))
            if line.get("text_without_name"): words(at, line["text_without_name"])
    for scene in level.get("scenes", []): walk(f"{level['id']} {scene['trigger']}" if show else f"{level['id']}, a talk", scene.get("lines", []))
    given = marks(level)
    found += [f"{level['id']}: two lines have one mark" + quote(mark) for mark in sorted(set(given)) if given.count(mark) > 1]
    letter = level.get("letter") or {}
    for key in ("text", "sender", "sign_off", "to", "hello", "ps"):
        if letter and (key in letter or key in ("text", "sender", "sign_off")): words(f"{level['id']} letter {key}", letter.get(key))
    return found


def marks(level):
    """the names a story file (game/content/story/layer.gd) knows single lines and pictures of the level by"""
    def of(lines): return [mark for line in lines for mark in ([line["mark"]] if line.get("mark") else []) + of([led for o in line.get("options", []) for led in o.get("leads_to", [])])]
    return of([line for scene in level.get("scenes", []) for line in scene.get("lines", [])])


def marks_needed(story):
    """the marks the text of a story file goes by"""
    return set(re.findall(r'"(?:mark|at|from)": "(\w+)"', story))


def talks_needed(story):
    """the talks a story file has a picture, a tint or a walk for"""
    story = "\n".join(line for line in story.split("\n") if not line.lstrip().startswith("#"))
    found = set()
    for start in re.finditer(r'(?m)^\t"(?:pictures|airs|walks)":\s*\{', story):
        depth, at = 1, start.end()
        for part in re.finditer(r'"((?:[^"\\]|\\.)*)"(\s*:)?|[{}\[\]]', story[at:]):
            if part[0] in ("{", "["): depth += 1
            elif part[0] in ("}", "]"):
                depth -= 1
                if not depth: break
            elif depth == 1 and part[2]: found.add(part[1])
    return found


# --- What this game needs ---

def read(path):
    return path.read_text(encoding="utf-8")


def story_on(game):
    found = re.findall(r"(?m)^const STORY\b(.*)$", read(game / "content/chapters/index.gd"))
    said = re.fullmatch(r"\s*(?::\s*bool\s*=|:=)\s*(true|false)\s*(?:#.*)?", found[0]) if len(found) == 1 else None
    if not said: raise Refused("content/chapters/index.gd does not say plainly whether STORY is on.")
    return said[1] == "true"


def needed(game):
    """{file name: the text of its level's story file, "" for one that has none}"""
    chapters = "\n".join(line for file in sorted((game / "content/chapters").glob("*.gd")) for line in read(file).split("\n") if not line.lstrip().startswith("#"))
    paths = set(re.findall(r'"story"\s*:\s*"res://content/story/(\w+)\.gd"', chapters))
    # A level this missed would lose the whole story in the built game (services/word_files.gd).
    if paths != set(re.findall(r"content/story/(\w+)", chapters)): raise Refused("The chapters name a story in a way this does not know.")
    also = re.search(r"(?m)^const ALSO := \[(.*)\]", read(game / "services/word_files.gd"))
    if not paths or not also: raise Refused("The game does not say which levels have words.")
    return {**{name + ".json": read(game / f"content/story/{name}.gd") for name in sorted(paths)}, **{name + ".json": "" for name in re.findall(r'"(\w+)"', also[1])}}


def names(game):
    """what a text may fill in, by the rules of services/cast_names.gd"""
    forms = {id_ + form for id_, entry in json.loads(read(game / "content/cast_names.json")).items() if not entry.get("pip") for form in ("", "_short", "_tag")}
    return forms | {form[:1].upper() + form[1:] for form in forms}


def check(files, game):
    """stops unless `files` {name: bytes} are all the words this game needs"""
    wrong, known, copy = [], names(game), read(game / "presentation/player_copy.gd")
    for name, story in needed(game).items():
        level = name[:-5].replace("_", "-")
        if name not in files: wrong.append(f"{level}: no words"); continue
        try:
            data = json.loads(files[name].decode("utf-8"))
            if name == "letters_hints.json":
                letters, hints = data["letters"], data["hints"]
                if not letters or not hints: wrong.append(f"{level}: no letters or no hints")
                for letter in letters.values(): wrong += problems({"id": level, "letter": letter or {"text": ""}}, known)
                for hint, said in hints.items():
                    if not re.search(rf"(?m)^const {re.escape(re.sub('_SOLO$', '', hint))}\b", copy): wrong.append(f"{level}: a hint for a line the game doesn't have")
                    if not said or not all(isinstance(step, str) and step.strip() for step in (said if isinstance(said, list) else [said])): wrong.append(f"{level}: a hint with no words")
                continue
            if data["id"] != level or not data["scenes"] or not all(scene["trigger"] for scene in data["scenes"]): wrong.append(f"{level}: the file is not this level's"); continue
            wrong += problems(data, known)
            gone = marks_needed(story) - set(marks(data))
            if gone: wrong.append(f"{level}: older than the level, no mark {', '.join(sorted(gone))}, which content/story/{name[:-5]}.gd goes by")
            gone = talks_needed(story) - {scene["trigger"] for scene in data["scenes"]}
            if gone: wrong.append(f"{level}: older than the level, no talk {', '.join(sorted(gone))}, which content/story/{name[:-5]}.gd goes by")
        except (ValueError, KeyError, TypeError, AttributeError): wrong.append(f"{level}: the file is damaged")
    if wrong: raise Refused("The level words can't go into this build:\n  " + "\n  ".join(wrong))


# --- The sealed file: HEAD, the check of all after it, then what openssl made of the packed files ---

def keys():
    given = os.environ.get(KEY, "").strip()
    if not given: raise Refused(f"{KEY} is not set, so the sealed words can't be opened. It is a secret of the repository.")
    try: raw = base64.b64decode(given, validate=True)
    except ValueError: raw = b""
    if len(raw) < 32: raise Refused(f"{KEY} is not 32 random bytes in base64.")
    return [hmac.new(raw, use, hashlib.sha256).hexdigest() for use in (b"level words: lock", b"level words: check")]


def openssl(way, data, lock):
    beside = Path(shutil.which("git") or ".").resolve().parents[1]
    tool = shutil.which("openssl") or next((str(path) for path in (beside / "usr/bin/openssl.exe", beside / "mingw64/bin/openssl.exe") if path.exists()), None)
    if not tool: raise Refused("openssl was not found.")
    done = subprocess.run([tool, "enc", way, "-aes-256-cbc", "-md", "sha256", "-pbkdf2", "-iter", "100000", "-salt", "-pass", "env:LEVEL_WORDS_LOCK"],
        input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env={**{k: v for k, v in os.environ.items() if k != KEY}, "LEVEL_WORDS_LOCK": lock})
    if done.returncode or not done.stdout: raise Refused("openssl could not work on the sealed words.")
    return done.stdout


def sealed(files):
    lock, mark = keys()
    body = openssl("-e", zlib.compress(json.dumps({"on": datetime.date.today().isoformat(), "files": {name: data.decode("utf-8") for name, data in sorted(files.items())}}).encode("utf-8"), 9), lock)
    return HEAD + hmac.new(mark.encode(), HEAD + body, hashlib.sha256).digest() + body


def unsealed(data):
    if not data.startswith(HEAD): raise Refused("That is not a file of sealed level words.")
    lock, mark = keys()
    tag, body = data[len(HEAD):len(HEAD) + 32], data[len(HEAD) + 32:]
    if not hmac.compare_digest(tag, hmac.new(mark.encode(), HEAD + body, hashlib.sha256).digest()): raise Refused(f"The sealed words are damaged, or were sealed with another {KEY}.")
    held = json.loads(zlib.decompress(openssl("-d", body, lock)))
    # The marks tell words older than the level; for a reworded line only the day does.
    print("The words were sealed on " + held["on"] + ".")
    return {name: text.encode("utf-8") for name, text in held["files"].items()}


# --- Commands ---

def given(source):
    source = Path(source)
    if source.is_dir(): return {path.name: path.read_bytes() for path in source.glob("*.json")}
    if source.is_file(): return unsealed(source.read_bytes())
    raise Refused("The level words are not where this build was told to find them.")


def remove(game):
    if (game / "content/talk").exists(): shutil.rmtree(game / "content/talk")


def install(source, game):
    on = story_on(game)
    files = given(source) if on and source else {}
    remove(game)
    if not on: return "The story is off: this build has no level words."
    if not source: raise Refused("The story is on, and this build was not told where the level words are.")
    check(files, game)
    # Any other file stays out: a level that is not in the game yet is nobody's business.
    files = {name: files[name] for name in needed(game)}
    folder = game / "content/talk"
    folder.mkdir()
    for name, data in files.items(): (folder / name).write_bytes(data)
    # Last: without it the game takes the words for damaged.
    (folder / LIST).write_text(json.dumps({"files": {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}}, indent=1) + "\n", encoding="utf-8", newline="\n")
    return f"The level words are in: {len(files)} files."


def packed(app):
    """whether the pck `app` (bytes or a map of them) has a file of that path, and holds these bytes as they are"""
    return lambda name, data=None: app.find(b"content/talk/" + name.encode()) >= 0 and (data is None or app.find(data) >= 0)


def verify(app, game):
    app, on, folder = Path(app), story_on(game), game / "content/talk"
    want = {name: (folder / name).read_bytes() if (folder / name).is_file() else None for name in [*needed(game), LIST]} if on else {}
    if None in want.values(): raise Refused("The story is on, and the game this app was built from has not all its level words.")
    if on:
        check(want, game)
        if json.loads(want[LIST])["files"] != {name: hashlib.sha256(data).hexdigest() for name, data in want.items() if name != LIST}: raise Refused("The level words changed after they were put in.")
    if app.suffix in (".apk", ".aab"):
        with zipfile.ZipFile(app) as archive:
            inside = [name for name in archive.namelist() if re.search(r"(^|/)assets/content/talk/.", name)]
            has = lambda name, data: [archive.read(path) for path in inside if path.endswith("/" + name)] == [data]
            wrong = [name for name, data in want.items() if not has(name, data)]
            extra = len(inside) - len(want)
    elif app.suffix in (".ipa", ".pck"):
        if app.suffix == ".ipa":
            with zipfile.ZipFile(app) as archive:
                packs = [name for name in archive.namelist() if re.fullmatch(r"Payload/[^/]+\.app/[^/]+\.pck", name)]
                if len(packs) != 1: raise Refused(f"The app has {len(packs)} game packs, not one.")
                holds = packed(archive.read(packs[0]))
        else:
            with app.open("rb") as file: holds = packed(mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ))
        wrong = [name for name, data in want.items() if not holds(name, data)]
        # services/level_words.gd names its own file, so that one alone says nothing.
        extra = 0 if on else sum(holds(name) for name in [*needed(game), LIST] if name != "letters_hints.json")
    else: raise Refused("Only an apk, aab, ipa or pck can be looked into.")
    if wrong: raise Refused(f"The built app lacks the level words: {len(wrong)} of {len(want)} files are not in it as they should be.")
    if extra: raise Refused("The built app holds level words it should not have.")
    return f"The built app has all its level words: {len(want) - 1} files." if on else "The story is off, and the built app holds no level words."


def main(args):
    parser = argparse.ArgumentParser(description="The levels' words in a build")
    parser.add_argument("--game", default=str(ROOT / "game"))
    ways = parser.add_subparsers(dest="way", required=True)
    for way, given_ in {"install": [], "verify": ["app"], "remove": [], "seal": ["folder", "file"]}.items():
        sub = ways.add_parser(way)
        sub.add_argument("--game", default=argparse.SUPPRESS)
        if way == "install": sub.add_argument("--from", dest="source", default="")
        for name in given_: sub.add_argument(name)
    a = parser.parse_args(args)
    game = Path(a.game).resolve()
    try:
        if not (game / "project.godot").exists(): raise Refused("There is no game at --game.")
        if a.way == "install": print(install(a.source, game))
        elif a.way == "verify": print(verify(a.app, game))
        elif a.way == "remove": remove(game)
        else:
            files = given(a.folder)
            check(files, game)
            files = {name: files[name] for name in needed(game)}
            Path(a.file).write_bytes(sealed(files))
            print(f"Sealed: {len(files)} files.")
        return 0
    except Refused as why: said = str(why)
    # A traceback could quote the words.
    except Exception as error: said = f"The level words could not be handled ({type(error).__name__})."
    if a.way == "install": remove(game)
    print(("::error::" + said.replace("\n", "%0A")) if os.environ.get("GITHUB_ACTIONS") else said, file=sys.stderr)
    return 1


if __name__ == "__main__": sys.exit(main(sys.argv[1:]))
