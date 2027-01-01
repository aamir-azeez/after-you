extends RefCounted
## A pip's saved picture, kept on the device by outfit hash: the server's
## friend rows carry the worn look and its 8 character hash (`outfit`: {h, ids}),
## and the picture is drawn once per hash through kit/pip_snapshots.gd and saved
## as user://avatars/<h>-v<ART_VERSION>.png (services/atomic_file.gd). It is redrawn
## only when the hash or the art version changes. Every avatar of another player (a friend row, an end strip)
## asks here; a row without an outfit keeps its player_avatar.gd mark.
##
## - request() answers at once from memory or the saved file, or draws the pip and
##   calls back when it is saved.
## - Files of an older art version are dropped, the rest pruned to the newest KEEP,
##   and the kept textures let go, at shutdown (kit/session_release.gd).
## - Without a GPU (headless runs) the picture is a blank and is not saved.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const SpiritPreview = preload("res://presentation/kit/spirit_preview.gd")
const Outfit = preload("res://services/outfit.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const SCRIPT_PATH := "res://presentation/kit/outfit_picture.gd"

const DIR := "user://avatars"
## The worn art's version. The hash names only item ids, so raise this whenever an
## item's look changes and every phone draws its saved pictures again.
const ART_VERSION := 2
const KEEP := 200
const MEMORY := 64
## The picture's size in pixels.
const SIZE := Vector2i(144, 200)

## Textures by hash, oldest first.
static var _memory: Dictionary = {}
## Where saved files go (tests point it at a temporary folder).
static var dir := DIR

## Whether `value` is a friend row's outfit field: {h: 8 hex characters, ids: {slot: id}}.
static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2: return false
	return valid_hash(value.get("h")) and value.get("ids") is Dictionary

static func valid_hash(value: Variant) -> bool:
	if not value is String or value.length() != 8: return false
	for index: int in range(8):
		if not value[index] in "0123456789abcdef": return false
	return true

static func path(hash: String) -> String:
	return "%s/%s%s" % [dir, hash, _suffix()]

static func _suffix() -> String:
	return "-v%d.png" % ART_VERSION

## The picture now, or null while it is drawn; `done(hash, texture)` is called
## once it is. A field that is not valid answers null and never calls back.
static func request(outfit: Variant, done: Callable) -> Texture2D:
	if not valid(outfit): return null
	var hash: String = outfit.h
	var kept: Texture2D = _memory.get(hash)
	if kept != null:
		_memory.erase(hash)
		_memory[hash] = kept
		return kept
	var saved := _load(hash)
	if saved != null:
		_keep(hash, saved)
		return saved
	# A pip drawn already this session comes back at once and never calls back.
	var drawn := Snapshots.request(SpiritPreview.PEACH, Outfit.from(outfit.ids), SIZE, SpiritPreview.REST_YAW, _drawn.bind(hash, done))
	if drawn != null: _drawn("", drawn, hash, Callable())
	return drawn

## The picture of a look this phone already holds ({slot: id}, from a duel's or a room's reads, which carry
## no hash): kept and saved under a hash of the look, the same way. Null while it is drawn, then `done`.
static func request_look(look: Variant, done: Callable) -> Texture2D:
	var ids := Outfit.from(look)
	return request({"h": Outfit.digest(ids).sha256_text().substr(0, 8), "ids": ids}, done)

## The `done` that puts the picture on `avatar` (anything with a `texture`). It holds the avatar weakly, so a
## page closed before the pip is drawn costs nothing and logs nothing.
static func show_on(avatar: Object) -> Callable:
	return _show.bind(weakref(avatar))

static func _show(_hash: String, texture: Texture2D, avatar: WeakRef) -> void:
	var shown: Object = avatar.get_ref()
	if shown != null: shown.set("texture", texture)

## How many textures are kept in memory (tests).
static func kept_count() -> int:
	return _memory.size()

## Lets go of the kept textures and prunes the saved files (SessionRelease calls it at shutdown; tests too).
static func release_cached() -> void:
	_memory.clear()
	prune()

## Deletes pictures of an older art version, then the oldest saved ones past KEEP.
static func prune() -> void:
	var names: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".png"): continue
		if file.ends_with(_suffix()): names.append(file)
		else: DirAccess.remove_absolute("%s/%s" % [dir, file])
	if names.size() <= KEEP: return
	var files: Array = []
	for file: String in names: files.append({"file": file, "time": FileAccess.get_modified_time("%s/%s" % [dir, file])})
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time > b.time)
	for index: int in range(KEEP, files.size()): DirAccess.remove_absolute("%s/%s" % [dir, files[index].file])

## Saves a picture whole (atomic_file.gd); false when it could not be written.
static func save(hash: String, image: Image) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	return AtomicFile.write_bytes(path(hash), image.save_png_to_buffer())

static func _load(hash: String) -> Texture2D:
	if not FileAccess.file_exists(path(hash)): return null
	var image := Image.load_from_file(path(hash))
	if image == null or image.is_empty(): return null
	return ImageTexture.create_from_image(image)

static func _drawn(_key: String, texture: Texture2D, hash: String, done: Callable) -> void:
	_keep(hash, texture)
	# A blank from a run with no GPU is never saved.
	if DisplayServer.get_name() != "headless" and texture != null: save(hash, texture.get_image())
	if done.is_valid(): done.call(hash, texture)

static func _keep(hash: String, texture: Texture2D) -> void:
	_memory[hash] = texture
	while _memory.size() > MEMORY: _memory.erase(_memory.keys()[0])
	SessionRelease.on_exit(Callable(LazyScripts.fetch(SCRIPT_PATH), "release_cached"))
