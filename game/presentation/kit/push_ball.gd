extends RefCounted
## World kit: the push ball every level draws (Rolling Home, A House for Two),
## a stitched felt ball modelled in Blender (tools/blender/models/ball_cloth.py).
## One node whose origin is the ball's centre, so a world turns it as it rolls
## and the coral, teal and mustard patches visibly turn with it. The felt keeps
## its own colours; the lock ring (kit/route_barriers.gd) shows who pushes.
const Models = preload("res://presentation/kit/models.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const MODEL := "res://assets/models/ball_cloth.glb"
const PART := "ball_cloth"
## The model's own radius (m): the ball's real size, a prop's radius_cm of 20.
const MODEL_RADIUS := 0.20
const COLORS := {"felt": Color("f0dcae"), "coral": Color("e0735a"), "teal": Color("5f9f98"), "mustard": Color("e8b44c"), "thread": Color("6a4a3a")}

## The ball of `radius` m named `id`, at `pos` under `parent`.
static func build(id: String, radius: float, pos: Vector3, parent: Node3D) -> Node3D:
	var ball := Node3D.new()
	ball.name = id
	ball.position = pos
	parent.add_child(ball)
	var model := Models.moving(MODEL, PART, COLORS, ball, false)
	model.scale = Vector3.ONE * (radius / MODEL_RADIUS)
	ContactShadows.rolls(ball, radius)
	return ball
