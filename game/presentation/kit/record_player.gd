extends Node3D
## The little record player that stands beside the pip in the Wardrobe while a
## record plays: the real model game/assets/models/record_player.glb (parts
## record_player_case, record_player_disc and record_player_arm), placed with
## Models.moving. The disc spins on its own axis and the arm swings from its base
## onto the record when `set_playing(true)`, and back off when it stops. The pip
## preview (kit/spirit_preview.gd) parents it under the pip's facing node, so it
## turns with the pip when dragged, and calls advance() with its own steps.
const Models = preload("res://presentation/kit/models.gd")

const MODEL := "res://assets/models/record_player.glb"
const CASE := "record_player_case"
const DISC := "record_player_disc"
const ARM := "record_player_arm"
## The model's slots, painted in the Wardrobe's plum, cream and gold.
const COLORS := {
	"case": Color("6b3b5f"), "lid": Color("86506f"), "deck": Color("4b2744"), "arm": Color("e6bf6a"),
	"vinyl": Color("1b1722"), "label": Color("f4c38d"),
}
## The arm's turn about the model's y axis (radians): off the record, and down on it.
const ARM_REST := deg_to_rad(52.0)
const ARM_DOWN := 0.0
## The disc's turn, in radians a second (a record at about 33 turns a minute).
const SPIN := 3.5
## The arm's swing, in radians a second.
const SWING := 2.6

var _disc: MeshInstance3D
var _arm: MeshInstance3D
var _playing := false

func _init() -> void:
	name = "RecordPlayer"
	Models.moving(MODEL, CASE, COLORS, self)
	_disc = Models.moving(MODEL, DISC, COLORS, self)
	_arm = Models.moving(MODEL, ARM, COLORS, self)
	_arm.rotation.y = ARM_REST

func playing() -> bool:
	return _playing

## The arm swings onto the record (`on`) or lifts away. `instant` puts it there at once.
func set_playing(on: bool, instant := false) -> void:
	_playing = on
	if instant: _arm.rotation.y = ARM_DOWN if on else ARM_REST

## Steps the disc and the arm by `delta` seconds. Under Reduce motion the arm is
## where it belongs and the disc stays still. True while anything still moves, so
## the caller keeps drawing.
func advance(delta: float, reduced: bool) -> bool:
	var target := ARM_DOWN if _playing else ARM_REST
	if reduced:
		_arm.rotation.y = target
		return false
	_arm.rotation.y = move_toward(_arm.rotation.y, target, SWING * maxf(delta, 0.0))
	if _playing: _disc.rotation.y = wrapf(_disc.rotation.y - SPIN * maxf(delta, 0.0), -PI, PI)
	return _playing or not is_equal_approx(_arm.rotation.y, target)

## Whether the arm is on the record (it has finished swinging).
func arm_down() -> bool:
	return is_equal_approx(_arm.rotation.y, ARM_DOWN)
