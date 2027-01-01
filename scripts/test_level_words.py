"""scripts/level_words.py with made-up words and a throwaway key: a build never goes without its words, and nothing prints one."""
import base64, contextlib, io, json, os, re, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import level_words as tool

# In every made-up word, so any of them in a log is found.
SAID = "Quillfish"
checks = 0


def ok(value, label):
    global checks
    checks += 1
    if not value: sys.exit("FAIL: " + label)


def run(*args, key=None, github=False):
    os.environ.pop(tool.KEY, None); os.environ.pop("GITHUB_ACTIONS", None)
    if key: os.environ[tool.KEY] = key
    if github: os.environ["GITHUB_ACTIONS"] = "true"
    out = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out): code = tool.main([str(arg) for arg in args])
    ok(SAID not in out.getvalue() and not (key and key in out.getvalue()), "The output gives away a word or the key: " + args[0])
    return code, out.getvalue()


def refused(why, *args, **more):
    code, out = run(*args, **more)
    ok(code == 1 and why in out, f"Not refused with '{why}': {code} {out}")


def made_up(game):
    """words that fit this game, as long as its own rules say what fits"""
    files = {}
    for name, story in tool.needed(game).items():
        line = lambda **more: {"speaker": "elder", "mood": "normal", "text": [SAID], **more}
        scenes = [{"trigger": talk, "lines": [line()]} for talk in sorted(tool.talks_needed(story) | {"open"})]
        scenes[0]["lines"] += [line(mark=mark) for mark in sorted(tool.marks_needed(story))]
        files[name] = {"id": name[:-5].replace("_", "-"), "scenes": scenes, "sounds": {}}
    files["letters_hints.json"] = {"letters": {"first-steps": {"text": SAID, "sender": "{elder}", "sign_off": SAID}}, "hints": {"START_OVER_LINE": [SAID]}}
    return files


def write(folder, files):
    shutil.rmtree(folder, ignore_errors=True); folder.mkdir()
    for name, data in files.items(): (folder / name).write_text(data if isinstance(data, str) else json.dumps(data), encoding="utf-8")


def app(path, game, prefix="assets/", without=(), changed=None):
    """a built app of that kind, holding what stands in the game's folder"""
    folder = game / "content/talk"
    held = {file.name: b"{}" if file.name == changed else file.read_bytes() for file in sorted(folder.glob("*")) if file.name not in without} if folder.exists() else {}
    pack = b"GDPC" + b"".join(b"content/talk/" + name.encode() + b"\0\0" for name in held) + b"\0".join(held.values()) + b"res://content/talk/letters_hints.json"
    if path.suffix == ".pck": path.write_bytes(pack); return path
    with zipfile.ZipFile(path, "w") as archive:
        archive.writestr(prefix + "app_config.json", "{}")
        if path.suffix == ".ipa": archive.writestr("Payload/AfterYou.app/AfterYou.pck", pack)
        else:
            for name, data in held.items(): archive.writestr(prefix + "content/talk/" + name, data)
    return path


def switch(game, on):
    path = game / "content/chapters/index.gd"
    path.write_text(re.sub(r"(?m)^const STORY := \w+", "const STORY := " + ("true" if on else "false"), path.read_text(encoding="utf-8")), encoding="utf-8")


with tempfile.TemporaryDirectory() as temp:
    temp = Path(temp); game, words, locked = temp / "game", temp / "words", temp / "words.bin"
    for part in ("content/chapters", "content/story"): shutil.copytree(ROOT / "game" / part, game / part)
    for part in ("content/cast_names.json", "services/word_files.gd", "presentation/player_copy.gd", "project.godot"):
        (game / part).parent.mkdir(parents=True, exist_ok=True); shutil.copy(ROOT / "game" / part, game / part)
    talk, key, other = game / "content/talk", *(base64.b64encode(os.urandom(32)).decode() for _ in range(2))
    good = made_up(game)
    write(words, {**good, "nowhere_yet.json": {"id": "nowhere-yet", "scenes": []}})
    kinds = [temp / ("app" + kind) for kind in (".apk", ".aab", ".ipa", ".pck")]
    install = ["install", "--game", game, "--from"]

    # Off: no build needs words, none gets any, and one left over from before is taken out or refused.
    switch(game, False)
    ok(run("install", "--game", game)[0] == 0 and run(*install, words)[0] == 0 and not talk.exists(), "The story off: no words go in")
    ok(all(run("verify", app(kind, game), "--game", game)[0] == 0 for kind in kinds), "The story off: an app without words is right")
    talk.mkdir(); (talk / "first_steps.json").write_text(SAID)
    for kind in kinds: refused("should not have", "verify", app(kind, game), "--game", game)
    ok(run("install", "--game", game)[0] == 0 and not talk.exists(), "The story off: words left over are taken out")

    # On: they go in whole, from the folder and from the sealed file alike, and every kind of app is looked into.
    switch(game, True)
    ok(run(*install, words)[0] == 0 and sorted(file.name for file in talk.glob("*")) == sorted([*good, tool.LIST]), "The story on: the words are in, and only those the game reads")
    first = {file.name: file.read_bytes() for file in talk.glob("*")}
    ok(run("seal", words, locked, "--game", game, key=key)[0] == 0 and SAID.encode() not in locked.read_bytes() and b"first" not in locked.read_bytes(), "Sealed, nothing can be read")
    ok(run(*install, locked, key=key, github=True)[0] == 0 and {file.name: file.read_bytes() for file in talk.glob("*")} == first, "Opened, they are the same")
    for kind in kinds:
        ok(run("verify", app(kind, game, "base/assets/" if kind.suffix == ".aab" else "assets/"), "--game", game)[0] == 0, "An app with its words is right: " + kind.suffix)
        refused("lacks the level words", "verify", app(kind, game, without=["fog_marsh.json"]), "--game", game)
        refused("lacks the level words", "verify", app(kind, game, without=[tool.LIST]), "--game", game)
        refused("lacks the level words", "verify", app(kind, game, changed="fog_marsh.json"), "--game", game)
    (talk / "fog_marsh.json").write_text(json.dumps({**good["fog_marsh.json"], "sounds": {"a": "b"}}))
    refused("changed after", "verify", app(kinds[0], game), "--game", game)
    ok(run("remove", "--game", game)[0] == 0 and not talk.exists(), "Taken out again")
    for kind in kinds: refused("has not all its level words", "verify", app(kind, game), "--game", game)

    # On, and something is wrong with them: the build stops, with nothing left in the game.
    refused("not told where", "install", "--game", game)
    refused("not where this build", *install, temp / "gone")
    refused("not set", *install, locked)
    refused("not 32 random bytes", *install, locked, key="short")
    refused("another " + tool.KEY, *install, locked, key=other, github=True)
    for at in (0, 20, 60, len(locked.read_bytes()) - 1):
        hurt = bytearray(locked.read_bytes()); hurt[at] ^= 1; (temp / "hurt.bin").write_bytes(hurt)
        ok(run(*install, temp / "hurt.bin", key=key)[0] == 1 and not talk.exists(), "A sealed file changed at one place is refused")
    def bad(why, name, change):
        files = json.loads(json.dumps(good))
        made = change(files[name]) if name else None
        if made is not None: files[name] = made
        elif not name: files.pop("fog_marsh.json")
        write(words, files)
        for github in (False, True): refused(why, *install, words, github=github)
        ok(not talk.exists(), "Nothing is left of words that were refused")
    line = lambda data: data["scenes"][0]["lines"][0]
    bad("fog-marsh: no words", "", None)
    bad("damaged", "fog_marsh.json", lambda data: '{"id": "' + SAID)
    bad("damaged", "fog_marsh.json", lambda data: [SAID])
    bad("not this level's", "fog_marsh.json", lambda data: {**data, "id": SAID})
    bad("not this level's", "fog_marsh.json", lambda data: {**data, "scenes": []})
    bad("no mark", "fog_marsh.json", lambda data: data["scenes"][0]["lines"].pop() and None)
    bad("no talk", "fog_marsh.json", lambda data: data["scenes"].pop() and None)
    bad("no words", "fog_marsh.json", lambda data: line(data).update(text=[" "]))
    bad("no words", "fog_marsh.json", lambda data: line(data).update(text=[SAID, ""]))
    bad("doesn't know", "fog_marsh.json", lambda data: line(data).update({SAID: 1}))
    bad("stands for nobody", "fog_marsh.json", lambda data: line(data).update(text=["{" + SAID + "}"]))
    bad("not one for each", "fog_marsh.json", lambda data: (line(data).pop("text"), line(data).update(variants={SAID: SAID})) and None)
    bad("one mark", "fog_marsh.json", lambda data: data["scenes"][0]["lines"].append(data["scenes"][0]["lines"][-1]))
    bad("no letters or no hints", "letters_hints.json", lambda data: {**data, "hints": {}})
    bad("a line the game doesn't have", "letters_hints.json", lambda data: data["hints"].update({SAID.upper(): [SAID]}))
    # A game that no longer says things the way this reads them stops too.
    path = game / "content/chapters/index.gd"; path.write_text(path.read_text(encoding="utf-8").replace("const STORY := true", "const STORY := SOMETHING"), encoding="utf-8")
    refused("does not say plainly", *install, words)

# The public repo: no words in it, none that Git would take, and the key only where the App Store build opens them.
git = lambda *args: subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True).stdout.split("\n")
ok(git("ls-files", "game/content/talk") == [""], "Git holds level words")
ok(git("check-ignore", "game/content/talk/first_steps.json")[0] != "", "Git would take level words")
flows = {path.name: path.read_text(encoding="utf-8") for path in (ROOT / ".github").rglob("*.yml")}
ok([name for name, text in flows.items() if tool.KEY in text] == ["ios.yml"], "Only ios.yml may use the key")
jobs = re.split(r"(?m)^  (?=[a-z]+:$)", re.sub(r"(?m)^ *#.*\n", "", flows["ios.yml"]))
ok([job.split(":")[0] for job in jobs if tool.KEY in job or "/level_words.py" in job] == ["testflight"], "Only the signed build may open the words: the others upload their project for anyone")
signed = next(job for job in jobs if job.startswith("testflight:"))
steps = re.split(r"(?m)^      - ", signed)
ok(len([step for step in steps if "secrets." + tool.KEY in step]) == 1, "One step alone gets the key")
ok(re.findall(r"(?m)^          path: (.*)$", signed) == ["${{ runner.temp }}/ios-logs"], "The signed build uploads its logs and nothing else")
order = [next(at for at, step in enumerate(steps) if sign in step) for sign in ("level_words.py install", "actions/setup-godot-ios", "level_words.py verify", "--upload-app")]
ok(order == sorted(order), "The words go in before the export, and are looked for before the upload")
ok(not any(re.search(r"(?m)^\s*(pull_request_target|workflow_run)\s*:", text) for text in flows.values()), "No workflow may give secrets to someone else's code")
android = (ROOT / "scripts/build-android.ps1").read_text(encoding="utf-8")
order = [android.find(sign) for sign in ("level_words.py') install", "'--export-release'", "level_words.py') verify", "level_words.py') remove")]
ok(-1 not in order and order == sorted(order), "The Android build puts them in, looks for them and takes them out")
print(f"LEVEL WORDS: {checks} checks, 0 failures")
