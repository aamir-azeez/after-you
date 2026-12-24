extends SceneTree
## Records (services/records.gd, kit/record_player.gd, kit/record_notes.gd,
## kit/record_pill.gd, the pip preview's record player): the file-to-record
## lookups and switches' defaults, the pill naming the record sounding, the little
## player's disc and arm, and the preview standing it beside the pip. What the
## Wardrobe lists and plays is in test_wardrobe_flow; where the music plays is in
## test_soundscape.
const Records = preload("res://services/records.gd")
const RecordDownloads = preload("res://services/record_downloads.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const LocalSave = preload("res://services/local_save.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Pill = preload("res://presentation/kit/record_pill.gd")
const Player = preload("res://presentation/kit/record_player.gd")
const Notes = preload("res://presentation/kit/record_notes.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const Look = preload("res://presentation/spirit_look.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	RecordDownloads.dir_override = ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()
	_lookups()
	_pill()
	_player()
	_notes()
	await _preview()
	print("RECORDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _lookups() -> void:
	var path := Catalog.music("low_tide")
	_check(Records.id_of_music(path) == "low_tide" and Records.name_of_music(path) == "Low Tide" and Records.is_record("low_tide"), "A record's file leads back to the record")
	_check(Records.id_of_music("res://assets/audio/music/home.ogg").is_empty() and Records.name_of_music("").is_empty() and not Records.is_record("daisy"), "Home's track and other items are no record")
	_check(Records.switch_on({}, true) and Records.switch_on({}, false), "Both switches are on unless the save says otherwise")
	_check(not Records.switch_on({"record_home": false}, true) and Records.switch_on({"record_home": false}, false) and not Records.switch_on({"record_menus": false}, false), "Each switch is its own")
	var settings: Dictionary = LocalSave.defaults().settings
	_check(settings.record_home == true and settings.record_menus == true, "The settings save starts both on")
	_check(LocalSave.default_settings_envelope_valid({"record_home": true}) and not LocalSave.default_settings_envelope_valid({"record_home": false}), "Chapter journals take the new settings as known defaults")
	_check(RecordDownloads.is_path(path) and RecordDownloads.ready("low_tide"), "A record's music is the downloaded file")

func _clip() -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.mix_rate = 1
	var bytes := PackedByteArray()
	bytes.resize(3600)
	clip.data = bytes
	return clip

func _pill() -> void:
	var sound := Soundscape.new()
	var clip := _clip()
	sound.music_loader = func(_path: String) -> AudioStream: return clip
	root.add_child(sound)
	var pill: Control = Pill.new(sound)
	root.add_child(pill)
	_check(not pill.visible, "The pill hides while no record sounds")
	sound.play_preview(Catalog.music("night_porch"))
	_check(pill.visible and "Night Porch" in _texts(pill), "The pill names the record sounding")
	sound.stop_preview()
	_check(not pill.visible, "It hides when the record stops")
	var lone: Control = Pill.new(null)
	root.add_child(lone)
	_check(not lone.visible, "With no soundscape it stays hidden")
	var named: Control = Pill.new(sound, false, "night_porch")
	root.add_child(named)
	_check(named.visible and "Night Porch" in _texts(named) and not named._sounding(), "A pill given a record names it at rest, whatever the Soundscape plays")
	for node: Node in [sound, pill, lone, named]: node.queue_free()

static func _texts(node: Node) -> Array:
	var out: Array = []
	if node is Label: out.append(node.text)
	for child: Node in node.get_children(): out.append_array(_texts(child))
	return out

func _player() -> void:
	var player := Player.new()
	root.add_child(player)
	var arm: Node3D = player.get_child(2)
	var disc: Node3D = player.get_child(1)
	_check(player.get_child_count() == 3 and not player.playing() and not player.advance(0.1, false), "A resting player stands still with its arm off the record")
	var rest := arm.rotation.y
	player.set_playing(true)
	var spun := disc.rotation.y
	for i in 10: player.advance(0.1, false)
	_check(player.playing() and player.arm_down() and arm.rotation.y < rest and not is_equal_approx(disc.rotation.y, spun), "Playing swings the arm onto the record and spins the disc")
	_check(player.advance(0.1, false), "It keeps asking to be drawn while the record plays")
	player.set_playing(false)
	for i in 10: player.advance(0.1, false)
	_check(is_equal_approx(arm.rotation.y, rest) and not player.advance(0.1, false), "Stopping lifts the arm away and it stops asking")
	var calm := Player.new()
	root.add_child(calm)
	calm.set_playing(true)
	var still: float = calm.get_child(1).rotation.y
	_check(not calm.advance(0.5, true) and calm.arm_down() and is_equal_approx(calm.get_child(1).rotation.y, still), "Reduce motion puts the arm down at once and never spins the disc")
	player.queue_free()
	calm.queue_free()

func _notes() -> void:
	var notes: Control = Notes.new()
	root.add_child(notes)
	notes.size = Vector2(100, 140)
	notes.active = true
	for i in 60: notes._process(0.1)
	_check(not notes.notes().is_empty() and notes.notes().size() <= Notes.MAX_NOTES, "Notes float up while the record plays, a few at a time")
	notes.active = false
	for i in 60: notes._process(0.1)
	_check(notes.notes().is_empty(), "They all drift away once it stops")
	notes.reduced = true
	notes.active = true
	notes._process(0.1)
	_check(notes.notes().is_empty(), "Reduce motion shows none")
	notes.queue_free()

func _preview() -> void:
	var pip: Control = PipAvatar.new(false, Look.PEACH, Vector2(300, 270))
	root.add_child(pip)
	pip.size = Vector2(300, 270)
	await process_frame
	_check(not pip.record_player_shown(), "No record player until a record plays")
	pip.show_record_player(true, true)
	_check(pip.record_player_shown() and pip.record_player_playing(), "A playing record stands the player beside the pip")
	var holder: Node3D = pip._spirit.facing
	_check(pip._record_player.get_parent() == holder, "It stands in the pip's own frame, so it turns with the pip")
	var before: float = pip._record_player.get_child(1).rotation.y
	for i in 12: pip._process(0.1)
	_check(pip._record_player.arm_down() and not is_equal_approx(pip._record_player.get_child(1).rotation.y, before), "The disc spins and the arm is down while it plays")
	pip.show_record_player(true, false)
	_check(pip.record_player_shown() and not pip.record_player_playing(), "Stopping keeps it there with the arm lifting")
	pip.show_record_player(false)
	_check(not pip.record_player_shown(), "Without a record it goes")
	pip.queue_free()
	await process_frame
