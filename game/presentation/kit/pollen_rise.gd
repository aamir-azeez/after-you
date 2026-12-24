extends Control
## "+N" with the Pollen mark rising over a pip's head: Pollen just earned in play. The one piece for it.
## It waits `delay` seconds (the end of the hurrah), rises and fades, then frees itself; under Reduce motion it shows in place.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const FONT_SIZE := 28
const SECONDS := 1.5
const FADE := 0.4
const RISE := 54.0
const HEIGHT := 1.6

var delay := 0.0
var reduced := false
## Callable() -> Vector2 or null: the point over the pip's head now (EndReactions.point_above).
var follow: Callable
## Called once as it shows (its sound).
var shown: Callable
var _age := 0.0
var _at: Variant = null

static func start(hud: Node, amount: int, over: Callable, wait: float, still: bool, on_shown: Callable = Callable()) -> Control:
	var rise: Control = LazyScripts.fetch("res://presentation/kit/pollen_rise.gd").new()
	rise.name = "PollenRise"
	rise.delay = wait
	rise.reduced = still
	rise.follow = over
	rise.shown = on_shown
	rise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rise.visible = false
	# After every camera writer, as the bubbles over a pip's head.
	rise.process_priority = EndReactions.FOLLOW_PRIORITY
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = "+" + PollenMoney.grouped(amount)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", ControlTheme.CREAM)
	label.add_theme_color_override("font_outline_color", ControlTheme.INK)
	label.add_theme_constant_override("outline_size", 8)
	row.add_child(label)
	row.add_child(PollenMark.beside(FONT_SIZE))
	rise.add_child(row)
	hud.add_child(rise)
	return rise

func _process(delta: float) -> void:
	_age += delta
	var on := _age - delay
	if on < 0.0: return
	if on >= SECONDS:
		queue_free()
		return
	var now: Variant = follow.call() if follow.is_valid() else null
	if now is Vector2: _at = now
	if not _at is Vector2: return
	if not visible:
		visible = true
		if shown.is_valid(): shown.call()
	var row := get_child(0) as Control
	position = (_at as Vector2) - Vector2(row.size.x * 0.5, row.size.y + (0.0 if reduced else RISE * ease(on / SECONDS, 0.4)))
	modulate.a = clampf((SECONDS - on) / FADE, 0.0, 1.0)
