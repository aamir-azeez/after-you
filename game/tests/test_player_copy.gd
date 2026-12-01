extends SceneTree
## Presentation changes must never revise the authored recording contract.
const Copy = preload("res://presentation/player_copy.gd")
const Emphasis = preload("res://presentation/emphasis.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Registry = preload("res://services/chapter_registry.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_check(Copy.from_canonical("Uncatalogued value") == "Uncatalogued value", "Technical and short values pass through unchanged")
	var catalogs: Array = []
	for key: String in Registry.keys():
		catalogs.append(Registry.definition(key))
	for catalog: Dictionary in catalogs:
		var before := Canonical.digest(catalog)
		_check_story(catalog)
		for stage: Dictionary in catalog.get("stages", []):
			_check_story(stage)
		_check(Canonical.digest(catalog) == before, "Reading presentation prose cannot mutate a canonical definition")
	var token_pattern := RegEx.new()
	token_pattern.compile("%(?:[-+0 #]*\\d*(?:\\.\\d+)?)?[sdf]")
	for key: String in Copy.FORMAT_TOKENS:
		var actual: Array[String] = []
		for token: RegExMatch in token_pattern.search_all(Copy.text(key)):
			actual.append(token.get_string())
		_check(actual == Copy.FORMAT_TOKENS[key], "Ordered format placeholders remain valid: " + key)
	_check(Emphasis.plain("They *knew* it [x]") == "They knew it [x]" and Emphasis.plain("2 * 3") == "2 * 3", "*word* reads plain, and a lone asterisk is not emphasis")
	var pieces := Emphasis.words("You *knew*, a *long way* home")
	var shape: Array = []
	for piece: Dictionary in pieces: shape.append([piece.text, piece.emphasis, piece.space])
	_check(shape == [["You", false, false], ["knew", true, true], [",", false, false], ["a", false, true], ["long", true, true], ["way", true, true], ["home", false, true]], "Emphasis splits into pieces, a comma glued to its word: " + str(shape))
	print("AFTER YOU PLAYER COPY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check_story(value: Dictionary) -> void:
	for field: String in ["hint_a", "hint_b", "completion_message"]:
		if not value.has(field): continue
		var original := str(value[field])
		_check(Copy.CANONICAL_KEYS.has(original), "Canonical prose has a presentation key: " + field)
		_check(Copy.from_canonical(original) == Copy.text(str(Copy.CANONICAL_KEYS[original])), "Display reads editable prose rather than changing the authored definition")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
