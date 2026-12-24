extends Node
## A level with its talks turned on (presentation/level_talk.gd ON is off): run talk_demo.tscn as the main scene of an editor
## build. Without arguments it is First Steps with the placeholder words of tests/fixtures/talk;
## `-- --level=<chapter@version> --talks=<folder>` plays another level from another folder of talk files.
## Every start is a new game that has heard no talk yet. Under tests/, so no export has it, and it starts only
## where live play may (live_game.gd refusal()): never on a player's saves.
const LiveGame = preload("res://tests/level_tools/live_game.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const TalkScript = preload("res://services/talk_script.gd")
const Journey = preload("res://services/relay_journey.gd")
const Preview = preload("res://relay_preview.gd")
const WORDS := "res://tests/fixtures/talk/"

func _ready() -> void:
	var reason := LiveGame.refusal()
	if not reason.is_empty():
		push_error("The talk demo will not start: " + reason)
		get_tree().quit(1)
		return
	var key := "first-steps@2"
	TalkScript.folder = WORDS
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--level="): key = argument.trim_prefix("--level=")
		elif argument.begins_with("--talks="): TalkScript.folder = argument.trim_prefix("--talks=").trim_suffix("/") + "/"
	LevelTalk.forced = true
	var screen: Node = Preview.new()
	screen.chapter_key = key
	# The spare copies beside them too, or the last run's level comes back out of its backup.
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with("talk-demo"): DirAccess.remove_absolute("user://" + file)
	screen.level_talk.run.seen.path = "user://talk-demo-seen.json"
	screen.journey = Journey.new("user://talk-demo.json", null, key)
	add_child(screen)
