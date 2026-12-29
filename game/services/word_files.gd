extends RefCounted
## Whether a build has the words of the story, all of them and unharmed. They are private, so no file of the repo holds them:
## scripts/level_words.py checks them and puts them into a build, with LIST beside them, and stops a build that would go
## without. A game that lost them all the same plays without its story (content/chapters/index.gd story_on()), never with
## empty talks. Pure: reads files, nothing else.
const FOLDER := "res://content/talk/"
## {"files": {file name: its SHA-256}}
const LIST := "files.json"
## The files the game reads besides one for each level with a story (services/level_words.gd, services/first_wardrobe.gd).
const ALSO := ["letters_hints", "wardrobe"]

## Whether `folder` has every file for the levels of `stories` (paths of content/story/), each as it was put in.
static func whole(stories: Array, folder := FOLDER) -> bool:
	if not FileAccess.file_exists(folder + LIST): return false
	var list: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + LIST))
	var files: Variant = list.get("files") if list is Dictionary else null
	if not files is Dictionary: return false
	return (stories.map(func(path: String) -> String: return path.get_file().get_basename()) + ALSO).all(func(level: String) -> bool:
		var file := level + ".json"
		return files.has(file) and FileAccess.file_exists(folder + file) and FileAccess.get_sha256(folder + file) == str(files[file]))
