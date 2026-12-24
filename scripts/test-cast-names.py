"""No text outside the game folder types a character's name: the server's notifications, the phone plugins and the README.
The names are game/content/cast_names.json's; game/tests/test_cast_names.gd looks at the game itself."""
import json, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WHERE = ["backend/src", "native", "README.md", "ASSETS-LICENSE.md"]
TEXT = {".ts", ".kt", ".java", ".swift", ".mm", ".m", ".h", ".xml", ".plist", ".strings", ".json", ".md"}
COMMENT = re.compile(r"^\s*(//|/?\*).*|(?<!:)//.*")


def typed(names):
    forms = set()
    for entry in names.values():
        for name in (entry["name"], entry.get("short", entry["name"]), entry["name"].removeprefix("the ")):
            forms.add(name[:1].upper() + name[1:])
        forms.update((entry["name"], entry.get("short", entry["name"])))
    return re.compile(r"(?<![A-Za-z_{])(" + "|".join(map(re.escape, sorted(forms, key=len, reverse=True))) + r")(?![A-Za-z_])")


def found(text, pattern, code=True):
    lines = [COMMENT.sub("", line) if code else line for line in text.split("\n")]
    return [f"{number}: {line.strip()[:160]}" for number, line in enumerate(lines, 1) if pattern.search(line)]


pattern = typed({"elder": {"name": "Elder Cane", "short": "Elder"}, "otter": {"name": "the otter"}})
assert found('// Elder Cane\nsend("Elder is waiting") // Elder\n * the otter\n"see {elder}, an otter"\n"The otter"', pattern) == ['2: send("Elder is waiting")', '5: "The otter"']
pattern = typed(json.loads((ROOT / "game/content/cast_names.json").read_text(encoding="utf-8")))
files = [ROOT / name for name in subprocess.run(["git", "-C", str(ROOT), "ls-files", "--", *WHERE], capture_output=True, text=True, check=True).stdout.splitlines()]
files = [path for path in files if path.suffix in TEXT and path.is_file()]
assert len(files) > 20, "No files to look at"
problems = [f"{path.relative_to(ROOT).as_posix()}:{line}" for path in files for line in found(path.read_text(encoding="utf-8", errors="replace"), pattern, path.suffix != ".md")]
if problems:
    sys.exit("A character's name is typed in:\n" + "\n".join(problems) + "\nLet the game word it: game/services/cast_names.gd")
print(f"Cast names: {len(files)} files outside the game, no name typed")
