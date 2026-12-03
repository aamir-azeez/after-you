extends RefCounted
## The one mooring post: a turned timber post with two turns of rope tied snugly low on it
## (plain post top above) and a tail sagging down toward whatever it ties to (Blender kit,
## models/mooring_post.py; slots wood, wood_dark, rope). Every tie-off to a post
## places it through here: the log raft's end posts (pieces/raft.gd) and the
## Falls ending's far-bank post (content/endings/the_falls.gd names the same
## model and part). The game's own rope takes over at `tie`.
const Models = preload("res://presentation/kit/models.gd")
const MODEL := "res://assets/models/mooring_post.glb"
const PART := "mooring_post"
## Where the rope's tail ends, in the model (the post's foot at the origin,
## the tail leaving along -x) at scale 1.
const TIE := Vector3(-0.2, 0.31, 0.0)
## The model's rope radius at scale 1 (m), the same round rope as the hoist's.
const ROPE_RADIUS := 0.011

## `at` is the post's foot, `toward` the way the rope runs off (only its x and z count).
static func build(parent: Node3D, at: Vector3, toward: Vector3, wood: Color, wood_dark: Color, rope: Color, post_scale := 1.0) -> Node3D:
	var post := Models.still(MODEL, PART, {"wood": wood, "wood_dark": wood_dark, "rope": rope}, parent)
	post.name = "MooringPost"
	post.position = at
	post.scale = Vector3.ONE * post_scale
	post.rotation.y = atan2(toward.z, -toward.x)
	return post

## The rope's end for a post built with the same arguments.
static func tie_point(at: Vector3, toward: Vector3, post_scale := 1.0) -> Vector3:
	return at + Basis(Vector3.UP, atan2(toward.z, -toward.x)) * (TIE * post_scale)
