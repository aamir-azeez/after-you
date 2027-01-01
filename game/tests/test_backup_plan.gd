extends SceneTree
## Android backup plan: priority order, newest first within a group, small per-run files
## before journals, kept room history and duel runs before shared replays, and nothing device-bound, photo-related, temporary or oversized.

const Plan = preload("res://services/backup_plan.gd")
const DUEL := "duel_runs/PPPPPPPPPPPPPPPPPPPPPP/0123456789abcdef0123456789abcdef"

## The phone plugin's list for when the plan is missing or unreadable (settings and progress).
const PHONE_POLICY := "../native/plugin/src/main/java/com/aamirazeez/afteryou/nativebridge/BackupPolicy.kt"
## What the plan keeps that the plugin's list leaves to the plan.
const PLAN_ONLY := ["friend_nicknames.json", "display_names.json", "hard-runs-v1.json", "turn_looks.json", "end-reactions.json", "run-reactions.json", "run-reaction-drafts.json", "leaderboard-runs.json"]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _file(root: String, path: String, size: int = 8) -> void:
	DirAccess.make_dir_recursive_absolute(root.path_join(path).get_base_dir())
	var bytes := PackedByteArray()
	bytes.resize(size)
	var file := FileAccess.open(root.path_join(path), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func _run() -> void:
	# The laptop's isolated runs copy game/ alone; a checkout (CI) has the plugin beside it.
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://").path_join("../native").simplify_path()):
		var line := RegEx.create_from_string("val FIXED = listOf\\(([^)]*)\\)").search(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join(PHONE_POLICY).simplify_path()))
		var phone: Array = Array(line.get_string(1).split(",")).map(func(item: String) -> String: return item.strip_edges().trim_prefix("\"").trim_suffix("\"")) if line != null else []
		_check(phone == Plan.FIXED.filter(func(name: String) -> bool: return name not in PLAN_ONLY), "BackupPolicy.kt's fallback is the plan's fixed files, in order, less PLAN_ONLY: %s" % [phone])
	var root := "user://backup-plan-test-%d" % Time.get_ticks_usec()
	var room := "history/aaaaaaaaaaaaaaaa/HHHHHHHHHHHHHHHHHHHHHH/RRRRRRRRRRRRRRRRRRRRRR"
	for path: String in ["relay-journey-v2.json.attempt-0a1b.json", "shared-replays/old.json", room + "/index.json", room + "/0-0123456789abcdef.bin",
		"journey.json", "home-keepsakes-v1.json", "relay-journey-v2.json", "first-steps-journey-v1.json", "relay-journey-v2.json.backup", "relay-journey-v2.json.tmp",
		"relay-online/0123.json", "photo-library/p.jpg", "photo-transfer/t.json", "safety/s.json", "turn-photos/x.json", "shared-replays/old.json.backup",
		"hard-mode-v1.json", "relay-journey-v2-hard-runs.json", "relay-journey-v2-hard-runs.json.backup",
		"turn_looks.json", "end-reactions.json", "run-reactions.json", "run-reaction-drafts.json", "leaderboard-runs.json", "platform-games-v1.json", "wardrobe.json",
		DUEL + ".json", DUEL + ".json.tmp", DUEL + ".json.backup", DUEL + ".json.unreadable-0a1b"]:
		_file(root, path)
	_file(root, "shared-replays/huge.json", Plan.MAX_SHARED_FILE + 1)
	var paths: Array = Plan.entries(root).map(func(item: Dictionary) -> String: return item.path)
	_check(paths == ["journey.json", "home-keepsakes-v1.json", "hard-mode-v1.json", "turn_looks.json", "end-reactions.json", "run-reactions.json", "run-reaction-drafts.json", "leaderboard-runs.json",
		"first-steps-journey-v1.json", "relay-journey-v2.json", room + "/index.json", room + "/0-0123456789abcdef.bin", DUEL + ".json",
		"shared-replays/old.json", "relay-journey-v2.json.attempt-0a1b.json", "relay-journey-v2-hard-runs.json"], "Settings, hard marks and the small per-run files, journals, kept room history, duel runs, shared replays, attempt archives, then hard runs: %s" % [paths])
	_check(not paths.any(func(path: String) -> bool: return path.begins_with("relay-online/") or path.begins_with("photo") or path.begins_with("safety/") or path.begins_with("turn-photos/") or path.ends_with(".tmp") or path.ends_with(".backup") or path.contains(".unreadable-") or path in ["platform-games-v1.json", "wardrobe.json"]), "Device-bound, photo, safety, temporary, platform bookkeeping and server cache files are never listed")
	_check(not paths.has("shared-replays/huge.json"), "A replay file over 20 MiB is skipped whole, never cut")
	_check(Plan.write(root), "The plan is written for the backup agent")
	var lines := FileAccess.get_file_as_string(root.path_join(Plan.PLAN)).split("\n", false)
	_check(lines[0] == Plan.HEADER and lines.size() == paths.size() + 1 and lines[1] == "8\tjourney.json", "One size-and-path line a file under the plan's header")
	_remove(root)
	print("Backup plan: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _remove(path: String) -> void:
	for name: String in DirAccess.get_directories_at(path): _remove(path.path_join(name))
	for name: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)
