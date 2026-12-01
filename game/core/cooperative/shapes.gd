extends RefCounted
## The rectangles, crossings and spots the cooperative catalogs author their levels from.

static func island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id":id,"rect_cm":rect,"height_cm":height}

static func bridge(id: String, rect: Array, from: String, to: String, owner: String="") -> Dictionary:
	return {"id":id,"rect_cm":rect,"from_surface":from,"to_surface":to,"height_cm":0,"owner_slot":owner}

static func pad(id: String, at: Array, surface: String, owner: String) -> Dictionary:
	return {"id":id,"position_cm":at,"surface_id":surface,"radius_cm":32,"owner_slot":owner}

static func goal(id: String, at: Array, surface: String, owner: String) -> Dictionary:
	return {"id":id,"position_cm":at,"surface_id":surface,"radius_cm":28,"owner_slot":owner}
