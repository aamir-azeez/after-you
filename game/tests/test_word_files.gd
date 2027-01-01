extends "res://tests/story_run.gd"
## A player's build has the story only with every one of its words, unharmed (services/word_files.gd); without them it plays on
## as with the story off. It runs itself a second time as such a build that has none.
const WordFiles = preload("res://services/word_files.gd")
const LevelWords = preload("res://services/level_words.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const STORIES := ["res://content/story/one.gd", "res://content/story/two_more.gd"]
var folder := OS.get_user_data_dir().path_join("word_files_%d/" % OS.get_process_id())

func _initialize() -> void:
	if OS.get_environment(Index.STORY_ENV) == "shipped":
		_without()
	else:
		_files()
		OS.set_environment(Index.STORY_ENV, "shipped")
		var said: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_word_files.gd"], said, true)
		_check(code == 0 and "".join(said).contains("WORD FILES: ") and not "".join(said).contains("SCRIPT ERROR"), "A build without its words plays on: %s" % "".join(said))
	print("WORD FILES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _files() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_check(not WordFiles.whole(STORIES, folder), "Nothing there")
	var hashes := {}
	for level: String in ["one", "two_more"] + WordFiles.ALSO:
		_write(level + ".json", level)
		hashes[level + ".json"] = level.sha256_text()
	_check(not WordFiles.whole(STORIES, folder), "Words without their list")
	for damaged: String in ["", "{", "[]", "{\"files\": []}", "{}"]:
		_write(WordFiles.LIST, damaged)
		_check(not WordFiles.whole(STORIES, folder), "A damaged list: %s" % damaged)
	_write(WordFiles.LIST, JSON.stringify({"files": hashes}))
	_check(WordFiles.whole(STORIES, folder), "All there")
	_check(not WordFiles.whole(STORIES + ["res://content/story/three.gd"], folder), "A level the list doesn't have")
	for file: String in hashes:
		var level := file.get_basename()
		_write(file, level.left(-1))
		_check(not WordFiles.whole(STORIES, folder), "%s is cut short" % file)
		DirAccess.remove_absolute(folder + file)
		_check(not WordFiles.whole(STORIES, folder), "%s is gone" % file)
		_write(file, level)
	_check(WordFiles.whole(STORIES, folder), "All there again")
	for file: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder + file)
	DirAccess.remove_absolute(folder)

func _write(file: String, text: String) -> void:
	var out := FileAccess.open(folder + file, FileAccess.WRITE)
	out.store_string(text)
	out.close()

func _without() -> void:
	# A copy of the game with the words in it (a test build's) has nothing to show here.
	if FileAccess.file_exists(WordFiles.FOLDER + WordFiles.LIST): return
	_check(not Index.story_on(), "The story is off")
	for key: String in Registry.keys():
		var level: Dictionary = Index.data(key)
		_check(level.story.is_empty() and Registry.talk(key).is_empty() and Dressing.STORIES.get(key, {}).is_empty(), "%s has no story" % key)
		_check(not (level.with_story and level.released), "%s waits for the story" % key)
	_check(LevelWords.free_hint("x") == "x" and not FirstWardrobe.offered(), "Hints are free, and nobody asks how a pip talks")
