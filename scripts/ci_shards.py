"""Plans the Godot CI shards.

game/tests/ci_shards.txt names every suite; game/tests/ci_suite_times.txt holds each
suite's measured seconds from CI. The suites are spread over SHARDS here, on every run,
by those times, so no file says which shard a suite is on and branches that add suites
do not collide. godot-suites.yml runs `plan <shard>` to get a shard's suites, longest
first, and runs them several at a time. `refresh` reads the SUITE TIME lines of recent
green CI runs into the times file.

Run: python3 scripts/ci_shards.py plan 2
     python3 scripts/ci_shards.py loads
     python3 scripts/ci_shards.py refresh [RUN_ID ...]   (default: the last five green landing runs)
"""
from __future__ import annotations

import json
import re
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHARDS_FILE = ROOT / "game/tests/ci_shards.txt"
TIMES_FILE = ROOT / "game/tests/ci_suite_times.txt"
VERIFY_FILE = ROOT / ".github/workflows/verify.yml"
# verify.yml starts one job for each of these; plan() refuses to run if the two disagree.
SHARDS = ["1", "2", "3", "4", "5", "6", "7", "8"]
# These run as two more items: scripts/test_new_chapter.py and native/tests/test_wrappers.gd.
EXTRAS = ["@new_chapter_scaffold", "@native_wrappers"]
SUITE_TIME = re.compile(r"^\S+Z SUITE TIME (@?[a-z0-9_]+) (\d+) s$")
REPO = "aamir-azeez/after-you"
ANSI = re.compile(r"\x1b\[[0-9;]*m")


def read_lines(path: Path) -> list[str]:
    return path.read_text(encoding="utf-8").replace("\r\n", "\n").split("\n")


def shard_lines() -> list[tuple[str, str]]:
    """(suite, a digit or "skip") for every suite line, in file order. Any digit means CI runs it."""
    rows = []
    for line in read_lines(SHARDS_FILE):
        if line and not line.startswith("#"):
            parts = line.split(" ")
            rows.append((parts[0], parts[1]))
    return rows


def read_times() -> dict[str, float]:
    times = {}
    if TIMES_FILE.exists():
        for line in read_lines(TIMES_FILE):
            if line and not line.startswith("#"):
                name, seconds = line.split(" ")
                times[name] = float(seconds)
    return times


def weights(times: dict[str, float], names: list[str]) -> dict[str, float]:
    """Measured seconds, or the median for a suite CI has not timed yet. Startup counts as a second."""
    known = [times[name] for name in names if name in times]
    default = statistics.median(known) if known else 5.0
    return {name: max(times.get(name, default), 1.0) for name in names}


def assign() -> dict[str, list[str]]:
    """Every suite CI runs, on exactly one shard: the longest first, each to the lightest shard so far."""
    names = [name for name, value in shard_lines() if value != "skip"] + EXTRAS
    if "ci_shards" not in names:
        raise SystemExit("game/tests/ci_shards.txt must run ci_shards, which checks that file")
    if len(names) != len(set(names)):
        raise SystemExit("game/tests/ci_shards.txt lists a suite twice")
    weight = weights(read_times(), names)
    load = {shard: 0.0 for shard in SHARDS}
    chosen: dict[str, list[str]] = {shard: [] for shard in SHARDS}
    for name in sorted(names, key=lambda name: (-weight[name], name)):
        shard = min(SHARDS, key=lambda shard: (load[shard], shard))
        chosen[shard].append(name)
        load[shard] += weight[name]
    return chosen


def plan(shard: str) -> list[str]:
    started = re.findall(r'"shard:(\d+)"', VERIFY_FILE.read_text(encoding="utf-8"))
    if started != SHARDS:
        raise SystemExit(f"verify.yml starts shards {started}, but scripts/ci_shards.py plans {SHARDS}")
    return assign()[shard]


def gh(*args: str) -> str:
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True, encoding="utf-8", errors="replace").stdout


def run_times(run_id: str) -> dict[str, int]:
    jobs = json.loads(gh("api", f"repos/{REPO}/actions/runs/{run_id}/jobs?per_page=100"))["jobs"]
    found = {}
    for job in jobs:
        if "Godot native logic" not in job["name"]:
            continue
        log = ANSI.sub("", gh("api", "--allow-escape-sequences", f"repos/{REPO}/actions/jobs/{job['id']}/logs"))
        for line in log.splitlines():
            match = SUITE_TIME.match(line.strip())
            if match:
                found[match.group(1)] = int(match.group(2))
    return found


def refresh(run_ids: list[str]) -> None:
    if not run_ids:
        runs = json.loads(gh("api", f"repos/{REPO}/actions/workflows/verify.yml/runs?event=workflow_dispatch&status=success&per_page=5"))
        run_ids = [str(run["id"]) for run in runs["workflow_runs"]]
    samples: dict[str, list[int]] = {}
    for run_id in run_ids:
        for name, seconds in run_times(run_id).items():
            samples.setdefault(name, []).append(seconds)
    if not samples:
        raise SystemExit(f"No SUITE TIME lines in runs {', '.join(run_ids)}")
    times = read_times()
    times.update({name: round(statistics.mean(values), 1) for name, values in samples.items()})
    known = {name for name, _ in shard_lines()} | set(EXTRAS)
    times = {name: value for name, value in times.items() if name in known}
    header = ["# Seconds each Godot suite took in CI (SUITE TIME lines), which scripts/ci_shards.py",
              f"# uses to spread them over the shards, long suites first. Refreshed from runs {', '.join(run_ids)}.",
              "# Refresh: python3 scripts/ci_shards.py refresh [RUN_ID ...]"]
    body = [f"{name} {value:g}" for name, value in sorted(times.items())]
    TIMES_FILE.write_text("\n".join(header + body) + "\n", encoding="utf-8", newline="\n")
    report()


def report() -> None:
    times = read_times()
    for shard, names in assign().items():
        print(f"Shard {shard}: {len(names)} items, {round(sum(weights(times, names).values()))} suite seconds")


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[0] == "plan" and argv[1] in SHARDS:
        print("\n".join(plan(argv[1])))
    elif argv and argv[0] == "refresh":
        refresh(argv[1:])
    elif argv == ["loads"]:
        report()
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
