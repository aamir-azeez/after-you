extends RefCounted
## The 2D sticker pip maker: a flat portrait of a pip (dialog panels), composed
## from the same look the 3D pip uses (a body colour and an outfit of cosmetic ids).
##
## Layers are data. Every part (the base pip's head, torso and eyes, and each
## worn item's art, sticker_art.gd) names a depth band (sticker_bands.gd) and an
## anchor (sticker_geometry.gd); compose() draws them back to front. A body skin
## is clipped to the head and torso shapes. The torn white edge is made last from
## the union of everything drawn (sticker_edge.gd), seeded per player.
##
## make() composes once per look and size and keeps the picture (cache()), so a
## dialog that shows the same pip twice, or on every line, never redraws it; the
## cache key covers only what a sticker shows (colour, the body, leaf and hat
## items, the seed and the size).
const Bands = preload("res://presentation/sticker/sticker_bands.gd")
const Geometry = preload("res://presentation/sticker/sticker_geometry.gd")
const Art = preload("res://presentation/sticker/sticker_art.gd")
const Edge = preload("res://presentation/sticker/sticker_edge.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Outfit = preload("res://services/outfit.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")

## The torso is the body colour a little deeper, as on the 3D pip.
const TORSO_SHADE := 0.10
const CACHE_MAX := 24

## How many stickers have been composed since the start (the tests watch it for cache hits).
static var composed := 0
static var _cache := {}
static var _order: Array[String] = []

## A look: {"color": Color, "outfit": {slot: id}, "seed": int}. `seed_text` names the player
## (their id or name), so their edge tears the same way every time.
static func look(color: Color, outfit: Dictionary, seed_text: String) -> Dictionary:
	return {"color": color, "outfit": outfit, "seed": seed_text.hash() & 0x7fffffff}

## The body colour of a room slot ("p0" own orange, "p1" friend mint), as the 3D pips use.
static func slot_color(slot: String) -> Color:
	return Look.MINT if str(Look.SLOT_COLOR_NAMES.get(slot, "peach")) == "mint" else Look.PEACH

## The sticker of `look` as a picture (shared with every caller of the same look: read it, never edit it) `height_px` tall, from the cache when the look is unchanged.
## With `unreleased` (the test build's maker page, tests) items not offered yet are drawn too.
static func make(the_look: Dictionary, height_px: int, unreleased: bool = false) -> Image:
	var worn := shown(the_look.get("outfit", {}), unreleased)
	var key := cache_key(the_look, worn, height_px)
	if _cache.has(key):
		_order.erase(key)
		_order.append(key)
		return _cache[key]
	composed += 1
	var picture := compose(parts_for(the_look.color, worn), Vector2(Geometry.CANVAS), height_px, int(the_look.get("seed", 0)))
	_cache[key] = picture
	_order.append(key)
	while _order.size() > CACHE_MAX: _cache.erase(_order.pop_front())
	return picture

static func clear_cache() -> void:
	_cache.clear()
	_order.clear()

## Whether `look` at this size is already composed.
static func cached(the_look: Dictionary, height_px: int, unreleased: bool = false) -> bool:
	return _cache.has(cache_key(the_look, shown(the_look.get("outfit", {}), unreleased), height_px))

## The slots of an outfit a sticker shows, cleaned like any outfit, with the leaf dropped under a hat that covers it.
static func shown(outfit: Variant, unreleased: bool = false) -> Dictionary:
	var clean := Outfit.from(outfit, unreleased)
	var worn := {}
	for slot in Art.SLOTS:
		if clean.has(slot) and Art.has(str(clean[slot])): worn[slot] = clean[slot]
	if worn.has("leaf") and worn.has("hat") and Catalog.leaf_mode(str(worn.hat)) == "covers": worn.erase("leaf")
	return worn

static func cache_key(the_look: Dictionary, worn: Dictionary, height_px: int) -> String:
	var slots := []
	for slot in Art.SLOTS: slots.append("%s=%s" % [slot, worn.get(slot, "")])
	return "%s|%s|%d|%d" % [(the_look.color as Color).to_html(true), ";".join(slots), int(the_look.get("seed", 0)), height_px]

## The parts of a pip: its own, then each worn item's, as {band, text, anchor, clip, order} (text is the SVG).
static func parts_for(color: Color, worn: Dictionary) -> Array:
	var parts: Array = []
	parts.append(_part("body", _shape(Geometry.TORSO, "torso_top"), "torso_top", ""))
	parts.append(_part("head", _shape(Geometry.HEAD, "head_top"), "head_top", ""))
	parts.append(_part("eyes", Art.svg_text(Art.BASE_ART[0]), "eye_l", ""))
	parts.append(_part("eyes", Art.svg_text(Art.BASE_ART[1]), "eye_r", ""))
	# A hat that lets the leaf sit on top raises it by the hat's own lift (the hat is drawn after the leaf, so read it first).
	var lift := 0.0
	if worn.has("hat") and Catalog.leaf_mode(str(worn.hat)) == "sits_on_top": lift = float(Art.art(str(worn.hat)).get("leaf_lift", 0.0))
	for slot in Art.SLOTS:
		if not worn.has(slot): continue
		var data := Art.art(str(worn[slot]))
		for row: Dictionary in data.get("parts", []):
			var offset := Vector2(0, -lift) if slot == "leaf" else Vector2.ZERO
			var band := _leaf_band(str(row.band), worn) if slot == "leaf" else str(row.band)
			parts.append(_part(band, Art.svg_text(str(row.svg)), str(row.anchor), str(row.get("clip", "")), offset))
	return _expand(parts, color)

## A leaf pokes up through a hat that lets it (leaf_mode "pokes_through"): it draws in front of the hat then,
## not behind it. Every other leaf stays in its own band, behind the head and the hat.
static func _leaf_band(band: String, worn: Dictionary) -> String:
	if worn.has("hat") and Catalog.leaf_mode(str(worn.hat)) == "pokes_through": return "front"
	return band

static func _part(band: String, text: String, anchor: String, clip: String, offset: Vector2 = Vector2.ZERO) -> Dictionary:
	return {"band": band, "text": text, "anchor": anchor, "clip": clip, "offset": offset}

## The head or torso as a part: a shape path drawn in $BODY or $TORSO.
static func _shape(spec: Dictionary, anchor: String) -> String:
	var fill := "$TORSO" if anchor == "torso_top" else "$BODY"
	return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%d 0 %d %d"><path d="%s" fill="%s"/></svg>' % [-int(float(spec.w) / 2.0), int(spec.w), int(spec.h), Geometry.path(spec), fill]

## A "body" clip becomes two parts: the skin on the torso (band body_skin) and on the head (band head_skin).
static func _expand(parts: Array, color: Color) -> Array:
	var tint := {"$BODY": color.to_html(false), "$TORSO": color.darkened(TORSO_SHADE).to_html(false)}
	var made: Array = []
	for part: Dictionary in parts:
		var text: String = part.text
		for token: String in tint: text = text.replace(token, "#" + tint[token])
		part.text = text
		if part.clip == "body":
			var torso := part.duplicate()
			torso.band = "body_skin"
			torso.clip = "torso"
			var head := part.duplicate()
			head.band = "head_skin"
			head.clip = "head"
			made.append(torso)
			made.append(head)
		else:
			made.append(part)
	for i in made.size(): made[i].order = i
	return made

## The silhouette scale: one pixel per Edge.CELL units.
static func _silhouette_scale() -> float:
	return 1.0 / Edge.CELL

## Draws `parts` back to front on a transparent canvas of `canvas` units at `px_per_unit`, no edge.
static func layers(parts: Array, canvas: Vector2, px_per_unit: float) -> Image:
	var sorted := parts.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := Bands.rank(a.band)
		var rb := Bands.rank(b.band)
		return ra < rb or (ra == rb and int(a.order) < int(b.order)))
	var picture := Image.create(ceili(canvas.x * px_per_unit), ceili(canvas.y * px_per_unit), false, Image.FORMAT_RGBA8)
	for part: Dictionary in sorted:
		var anchor := Geometry.anchor(str(part.anchor))
		if anchor.is_empty(): continue
		var at: Vector2 = anchor.at + part.get("offset", Vector2.ZERO)
		var unit: float = anchor.scale
		var text := _clipped(str(part.text), str(part.clip), at, unit)
		var view := _view_box(text)
		if view.size == Vector2.ZERO: continue
		var drawn := Image.new()
		if drawn.load_svg_from_string(text, px_per_unit * unit) != OK: continue
		var corner := Vector2i(roundi((at.x + view.position.x * unit) * px_per_unit), roundi((at.y + view.position.y * unit) * px_per_unit))
		picture.blend_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()), corner)
	return picture

## The part's SVG wrapped in a clip to the head or the torso (canvas shapes drawn back in the part's own units).
static func _clipped(text: String, clip: String, at: Vector2, unit: float) -> String:
	if clip.is_empty(): return text
	var shape := Geometry.head_path() if clip == "head" else Geometry.torso_path()
	var open := text.find(">", text.find("<svg")) + 1
	var close := text.rfind("</svg>")
	var back := 'transform="scale(%f) translate(%f %f)"' % [1.0 / unit, -at.x, -at.y]
	return text.substr(0, open) + '<defs><clipPath id="stk-clip"><path %s d="%s"/></clipPath></defs><g clip-path="url(#stk-clip)">' % [back, shape] + text.substr(open, close - open) + "</g></svg>"

static func _view_box(text: String) -> Rect2:
	var at := text.find('viewBox="')
	if at < 0: return Rect2()
	var end := text.find('"', at + 9)
	var n := text.substr(at + 9, end - at - 9).split_floats(" ")
	return Rect2(n[0], n[1], n[2], n[3]) if n.size() == 4 else Rect2()

## The finished sticker: the parts, then the torn white edge behind them.
static func compose(parts: Array, canvas: Vector2, height_px: int, seed_value: int) -> Image:
	var px := float(height_px) / canvas.y
	var silhouette := layers(parts, canvas, _silhouette_scale())
	var torn := Image.new()
	torn.load_svg_from_string(Edge.svg(silhouette, canvas, seed_value), px)
	var parts_image := layers(parts, canvas, px)
	var sticker := Image.create(parts_image.get_width(), parts_image.get_height(), false, Image.FORMAT_RGBA8)
	sticker.blend_rect(torn, Rect2i(Vector2i.ZERO, torn.get_size()), Vector2i.ZERO)
	sticker.blend_rect(parts_image, Rect2i(Vector2i.ZERO, parts_image.get_size()), Vector2i.ZERO)
	return sticker
