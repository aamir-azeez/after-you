extends Label3D
## One role badge (badges.gd make). Spirits that stand close would draw their
## badges on top of each other, so the badge that is higher on screen rises just
## clear of the one below it. It starts rising as the two near each other and
## stays the upper one while they pass, so nothing jumps or flickers. The one
## place that keeps badges readable in every chapter, replay and duel view.
const Spirit = preload("res://presentation/spirit_visual.gd")
const GROUP := &"role_badges"
## One line, in the label's own units (font pixels), and the screen space a
## font pixel takes: pixel_size / 2 of the view height (see badges.gd).
const LINE := 56.0
const GAP_PX := 4.0
const EASE := 14.0
## How fast (a second) it goes away under a friend standing on the pip.
const AWAY := 8.0

## How far (m) it stays over what a pip holds up in a hurrah.
const OVER_HELD := 0.06

## How far (m) it has risen over that now; it rises with the thing and eases back down.
var _held := 0.0
## The badges this one is standing over while the two are near (instance ids).
var _over := {}
## Its anchor's height as made, over the spirit's feet.
var _anchor := 0.0
## How far it is put away (0 to 1), and how solid its letters and outline are when it is not.
var _away := 0.0
var _seen := Vector2.ONE

func _ready() -> void:
	add_to_group(GROUP)
	_anchor = position.y

func _process(delta: float) -> void:
	# Over something held bigger than usual (spirit_visual.gd hold_overhead), the tag stands clear of it.
	var spirit := get_parent() as Spirit
	var big := spirit != null and spirit.carrying_seed
	var top := spirit.held_up_top() if spirit != null else 0.0
	_held = maxf(_held * exp(-EASE * delta), top + OVER_HELD - _anchor if top > 0.0 else 0.0)
	# A pip in the air has it over its head, not where it took off; one with its friend on its head shows none.
	position.y = _anchor + _held + (spirit.hop_lift if spirit != null and spirit.hop_true else 0.0) + (maxf(0.0, spirit.carried_radius - Spirit.CARRY_RADIUS_MOST) * 2.5 if big else 0.0)
	_put_away(spirit != null and spirit.topped, delta)
	var target := _lift()
	# Rising is immediate, so a frame drawn the moment two pips meet (a turn
	# ending at the goal freezes the world) never shows two tags on top of each
	# other; only settling back down eases.
	offset.y = target if target >= offset.y or is_equal_approx(offset.y, target) or delta <= 0.0 else lerpf(offset.y, target, 1.0 - exp(-EASE * delta))
	offset.x = _aside()

## How far sideways it moves, in font pixels, so the screen's edge never cuts it: a spirit in view has its whole tag in view,
## and one out of view has its tag wholly out with it.
func _aside() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not _shown(self) or camera.is_position_behind(global_position): return 0.0
	var view := get_viewport().get_visible_rect().size
	var per := pixel_size / 2.0 * view.y
	var at := camera.unproject_position(global_position).x
	var half := _width(self) * 0.5 * per + GAP_PX
	var stands := clampf(at, half, view.x - half) if at >= 0.0 and at <= view.x else clampf(at, -INF, -half) if at < 0.0 else maxf(at, view.x + half)
	return (stands - at) / per

func _put_away(away: bool, delta: float) -> void:
	if not away and _away == 0.0: return
	if _away == 0.0: _seen = Vector2(modulate.a, outline_modulate.a)
	_away = move_toward(_away, 1.0 if away else 0.0, AWAY * delta)
	modulate.a = _seen.x * (1.0 - _away)
	outline_modulate.a = _seen.y * (1.0 - _away)

## How far up this badge sits, in font pixels: enough that its line clears the
## line of every badge it stands over, eased in over one line of sideways room.
func _lift() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not _shown(self):
		_over.clear()
		return 0.0
	var screen_per_unit := pixel_size / 2.0 * get_viewport().get_visible_rect().size.y
	var line := LINE * screen_per_unit
	var mine := camera.unproject_position(global_position) + Vector2(offset.x * screen_per_unit, 0)
	var lift := 0.0
	for other: Node in get_tree().get_nodes_in_group(GROUP):
		var badge := other as Label3D
		if badge == null or badge == self or badge.get_viewport() != get_viewport() or not _shown(badge): continue
		var theirs := camera.unproject_position(badge.global_position) + Vector2(badge.offset.x * screen_per_unit, 0)
		var reach := (_width(self) + _width(badge)) / 2.0 * screen_per_unit + GAP_PX
		var near := clampf((reach + line - absf(mine.x - theirs.x)) / line, 0.0, 1.0)
		if near <= 0.0:
			_over.erase(badge.get_instance_id())
			badge._over.erase(get_instance_id())
		elif _stands_over(badge, mine.y - theirs.y, line):
			var their_y := theirs.y - badge.offset.y * screen_per_unit
			lift = maxf(lift, (mine.y - their_y + line) * near / screen_per_unit)
	return lift

## Which of two near badges is the upper one. The higher on screen to begin with
## (level: the later one), and it stays so until the other is a whole line higher.
## below: how far this one's anchor is under the other's, in screen pixels.
func _stands_over(other: Label3D, below: float, line: float) -> bool:
	var me := get_instance_id()
	var them := other.get_instance_id()
	var over: bool
	if _over.has(them): over = below <= line
	elif other._over.has(me): over = below < -line
	else: over = below < -1.0 or (below <= 1.0 and me > them)
	if over:
		_over[them] = true
		other._over.erase(me)
	else:
		_over.erase(them)
		other._over[me] = true
	return over

## Where its line is on screen, in the viewport's pixels.
func screen_rect(camera: Camera3D) -> Rect2:
	var per := pixel_size / 2.0 * get_viewport().get_visible_rect().size.y
	var foot := camera.unproject_position(global_position) + Vector2(offset.x, -offset.y) * per
	var size := Vector2(_width(self), LINE) * per
	return Rect2(foot - Vector2(size.x * 0.5, size.y), size)

static func _shown(badge: Label3D) -> bool:
	return badge.is_visible_in_tree() and badge._away < 1.0 and not badge.text.is_empty() and badge.font != null

static func _width(badge: Label3D) -> float:
	return badge.font.get_string_size(badge.text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge.font_size).x
