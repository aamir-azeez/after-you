extends Label3D
## One role badge (badges.gd make). Spirits that stand close would draw their
## badges on top of each other, so each badge counts the earlier badges in the
## same view that its text would cover on screen and rises one line per such
## badge at once, easing back down as the spirits part. The one place that
## keeps badges readable in every chapter, replay and duel view.
const GROUP := &"role_badges"
## One line, in the label's own units (font pixels), and the screen space a
## font pixel takes: pixel_size / 2 of the view height (see badges.gd).
const LINE := 56.0
const GAP_PX := 4.0
const EASE := 14.0

func _ready() -> void:
	add_to_group(GROUP)

func _process(delta: float) -> void:
	var target := _lift()
	# Rising is immediate, so a frame drawn the moment two pips meet (a turn
	# ending at the goal freezes the world) never shows two tags on top of each
	# other; only settling back down eases.
	offset.y = target if target >= offset.y or is_equal_approx(offset.y, target) or delta <= 0.0 else lerpf(offset.y, target, 1.0 - exp(-EASE * delta))

## How far up this badge sits, in font pixels: LINE for each earlier badge whose
## text overlaps this one on screen.
func _lift() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not is_visible_in_tree() or text.is_empty() or font == null: return 0.0
	var height := get_viewport().get_visible_rect().size.y
	var screen_per_unit := pixel_size / 2.0 * height
	var mine := camera.unproject_position(global_position)
	var rank := 0
	for other: Node in get_tree().get_nodes_in_group(GROUP):
		var badge := other as Label3D
		if badge == null or badge == self or badge.get_instance_id() > get_instance_id(): continue
		if badge.get_viewport() != get_viewport() or not badge.is_visible_in_tree() or badge.text.is_empty() or badge.font == null: continue
		var theirs := camera.unproject_position(badge.global_position)
		var reach := (_width(self) + _width(badge)) / 2.0 * screen_per_unit + GAP_PX
		if absf(mine.x - theirs.x) < reach and absf(mine.y - theirs.y) < LINE * screen_per_unit: rank += 1
	return rank * LINE

static func _width(badge: Label3D) -> float:
	return badge.font.get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge.font_size).x
