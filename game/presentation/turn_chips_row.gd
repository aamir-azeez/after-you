extends HBoxContainer
## One line of a Replays preview: a lead control, then as many turn chips as fit
## the line's width, then the All turns button when some did not fit. It never
## asks for more width than it is given, so the preview card stays on screen.

var _lead: Control
var _chips: Array[Control] = []
var _more: Button

func setup(lead: Control, chips: Array[Control], more: Button) -> void:
	name = "TurnChips"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	_lead = lead
	_chips = chips
	_more = more
	add_child(lead)
	# Chips start hidden: the line's minimum is the lead and the button, so the
	# card's width comes from the screen, never from the chips.
	for chip: Control in chips:
		chip.visible = false
		add_child(chip)
	add_child(more)
	resized.connect(fit)
	fit.call_deferred()

## Shows the chips that fit beside the lead, keeping room for the button unless
## every chip fits without it.
func fit() -> void:
	if _chips.is_empty(): return
	var gap := float(get_theme_constant("separation"))
	var used := _lead.get_combined_minimum_size().x
	var button := gap + _more.get_combined_minimum_size().x
	var shown := 0
	for index in range(_chips.size()):
		var need := used + gap + _chips[index].get_combined_minimum_size().x
		var reserve := 0.0 if index == _chips.size() - 1 else button
		if need + reserve > size.x: break
		used = need
		shown += 1
	for index in range(_chips.size()): _chips[index].visible = index < shown
	_more.visible = shown < _chips.size()

## How many chips show now (tests).
func shown_count() -> int:
	return _chips.filter(func(chip: Control) -> bool: return chip.visible).size()
