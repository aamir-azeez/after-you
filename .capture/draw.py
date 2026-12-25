"""On a runner: draws the shots of one job. .capture/jobs/<name>.json is {"args": [...], "groups": [{"name", "size", "spec"}]}.
Leaves out/ (what the game wrote), logs/<group>.log and .err, and exits.json (each group's exit code) in <runner temp>/drawn."""
import json, os, subprocess, sys, time

LIMIT = 45 * 60   # seconds for the whole job, under the workflow's own limit, so what was drawn is still handed over
temp = os.environ["RUNNER_TEMP"]
game, drawn = f"{temp}/after-you-game", f"{temp}/drawn"
os.makedirs(f"{drawn}/out")
os.makedirs(f"{drawn}/logs")
text = open(f".capture/jobs/{sys.argv[1]}.json", encoding="utf-8").read()
job = json.loads(text.replace("@OUT@", f"{drawn}/out").replace("@GAME@", game))
began, exits = time.time(), {}
for group in job["groups"]:
    name = group["name"]
    spec = f"{temp}/{name}.json"
    json.dump(group["spec"], open(spec, "w", encoding="utf-8"))
    log = f"{drawn}/logs/{name}.log"
    left = max(LIMIT - (time.time() - began), 1)
    command = ["timeout", "-k", "10", str(int(left)), "xvfb-run", "-a", "-s", f"-screen 0 {group['size']}x24 +extension GLX",
               os.environ["GODOT"], "--path", game, "--resolution", group["size"], *job["args"],
               "--script", "res://_capture/capture.gd", "--", f"--spec={spec}"]
    env = dict(os.environ, XDG_DATA_HOME=f"{temp}/state-{name}", LIBGL_ALWAYS_SOFTWARE="1", GALLIUM_DRIVER="llvmpipe")
    with open(log, "w") as out, open(log + ".err", "w") as err:
        exits[name] = subprocess.run(command, stdout=out, stderr=err, env=env).returncode
    print(f"group {name}: exit {exits[name]}, {time.time() - began:.0f} s so far", flush=True)
    json.dump(exits, open(f"{drawn}/exits.json", "w"))
sys.exit(1 if any(exits.values()) else 0)
