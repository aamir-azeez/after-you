extends RefCounted
## The letters' pen hand, backed by the plain font so a name with letters the
## pen's subset lacks still shows.
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const PEN = preload("res://assets/fonts/pen-date.ttf")
const NUNITO = preload("res://assets/fonts/nunito.ttf")
static var _font: FontVariation

## The pen itself for words it can write (letters keep their exact look and
## size), the backed font only for a name with letters the subset lacks.
static func for_text(text: String) -> Font:
	for index in range(text.length()):
		if not PEN.has_char(text.unicode_at(index)): return pen()
	return PEN

static func pen() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = PEN
		_font.fallbacks = [NUNITO]
		SessionRelease.on_exit(_release)
	return _font

static func _release() -> void:
	_font = null
