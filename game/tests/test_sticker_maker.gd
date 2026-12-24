extends SceneTree
## The 2D sticker pip maker (presentation/sticker/):
## - one band order, and every art part names a real band, anchor and file;
## - layering: parts draw back to front by band, whatever order they are listed in, a part behind the head
##   shows only past the head and one in front covers it;
## - a body skin is clipped to the head and torso, under the eyes and under anything behind the head;
## - anchors put art at the same canvas point at every size;
## - the white outline wraps the union of the parts (hats, hoods and leaves too), is a smooth even-width
##   offset of it all round, composes the same every time, and stays inside the canvas;
## - a look composes once and is then cached; other slots do not change the key;
## - the body colour is the pip's real colour; items with no art are skipped quietly, and the list of
##   catalogue items with no art is kept (tests/fixtures/sticker_missing.json).
const Maker = preload("res://presentation/sticker/sticker_maker.gd")
const Bands = preload("res://presentation/sticker/sticker_bands.gd")
const Geometry = preload("res://presentation/sticker/sticker_geometry.gd")
const Art = preload("res://presentation/sticker/sticker_art.gd")
const Edge = preload("res://presentation/sticker/sticker_edge.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const MISSING_PATH := "res://tests/fixtures/sticker_missing.json"
const PROOF_HATS := ["straw_hat", "wool_cap", "apple_hood"]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	_band_order()
	_art_is_valid()
	_layering()
	_clipping()
	_anchors()
	_edge()
	_outline()
	_cache()
	_colours_and_rules()
	_missing_art()
	print("STICKER MAKER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# --- helpers

## A flat rectangle part, `x y w h` in anchor units.
func _rect(band: String, anchor: String, rect: Rect2, color: String, clip: String = "") -> Dictionary:
	var text := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%f %f %f %f"><rect x="%f" y="%f" width="%f" height="%f" fill="%s"/></svg>' % [rect.position.x, rect.position.y, rect.size.x, rect.size.y, rect.position.x, rect.position.y, rect.size.x, rect.size.y, color]
	return {"band": band, "text": text, "anchor": anchor, "clip": clip, "offset": Vector2.ZERO, "order": 0}

func _at(picture: Image, unit: Vector2, px_per_unit: float) -> Color:
	return picture.get_pixel(int(unit.x * px_per_unit), int(unit.y * px_per_unit))

func _is(color: Color, hex: String, tolerance: float = 0.02) -> bool:
	var want := Color(hex)
	return color.a > 0.98 and absf(color.r - want.r) < tolerance and absf(color.g - want.g) < tolerance and absf(color.b - want.b) < tolerance

func _numbered(parts: Array) -> Array:
	for i in parts.size(): parts[i].order = i
	return parts

# --- tests

func _band_order() -> void:
	var seen := {}
	for band in Bands.ORDER: seen[band] = true
	_check(seen.size() == Bands.ORDER.size(), "Every band is listed once")
	var chain := ["back", "body", "body_skin", "head_back", "head", "head_skin", "eyes", "head_front", "front"]
	for i in chain.size() - 1: _check(Bands.rank(chain[i]) >= 0 and Bands.rank(chain[i]) < Bands.rank(chain[i + 1]), "%s draws before %s" % [chain[i], chain[i + 1]])
	_check(Bands.rank("torso_front") > Bands.rank("body_skin") and Bands.rank("torso_front") < Bands.rank("head_back"), "Torso-front things sit over the torso and its skin, under the head")
	_check(not Bands.valid("sideways") and Bands.rank("sideways") == -1, "A name that is no band is refused")

func _art_is_valid() -> void:
	_check(not Art.ids().is_empty(), "There is proof art")
	for id in Art.ids():
		var data := Art.art(id)
		_check(not data.is_empty() and str(data.id) == id, "%s: its manifest loads under its own id" % id)
		_check(Catalog.slot(id) == str(data.get("slot", "")) and Art.SLOTS.has(Catalog.slot(id)), "%s: art slot matches the catalogue slot" % id)
		_check(not (data.get("parts", []) as Array).is_empty(), "%s: has parts" % id)
		for row: Dictionary in data.get("parts", []):
			_check(Bands.valid(str(row.band)), "%s: band %s exists" % [id, row.band])
			_check(not Geometry.anchor(str(row.anchor)).is_empty(), "%s: anchor %s exists" % [id, row.anchor])
			var text := Art.svg_text(str(row.svg))
			var probe := Image.new()
			_check(not text.is_empty() and probe.load_svg_from_string(text, 1.0) == OK, "%s: %s is an SVG that draws" % [id, row.svg])
	for file: String in Art.BASE_ART:
		var probe2 := Image.new()
		_check(probe2.load_svg_from_string(Art.svg_text(file), 1.0) == OK, "%s draws" % file)

func _layering() -> void:
	# Listed front to back on purpose: the bands, not the list, decide.
	var parts := _numbered([
		_rect("front", "head_top", Rect2(-10, 60, 20, 20), "#00ff00"),
		_rect("head_front", "head_top", Rect2(-30, 30, 60, 20), "#0000ff"),
		_rect("head_back", "head_top", Rect2(-30, -60, 60, 140), "#ff0000"),
	])
	var scale := 1.0
	var picture := Maker.layers(_numbered(parts + Maker.parts_for(Look.PEACH, {})), Geometry.CANVAS, scale)
	_check(_is(_at(picture, Vector2(400, 220), scale), "#ff0000"), "A part behind the head shows above it")
	_check(_is(_at(picture, Vector2(380, 290), scale), "#0000ff"), "A part in front of the head covers it (head_front)")
	_check(_is(_at(picture, Vector2(400, 320), scale), "#00ff00"), "A front part covers everything")
	_check(_is(_at(picture, Vector2(375, 320), scale), Look.PEACH.to_html(false)), "A part behind the head is hidden where the head is")
	_check(_at(picture, Vector2(100, 220), scale).a < 0.01, "Nothing is drawn where no part is")
	# Rank order of equal bands: declaration order.
	var tie := _numbered([_rect("head_front", "head_top", Rect2(-20, 100, 40, 20), "#111111"), _rect("head_front", "head_top", Rect2(-20, 100, 40, 20), "#eeeeee")])
	var tied := Maker.layers(tie, Geometry.CANVAS, scale)
	_check(_is(_at(tied, Vector2(400, 360), scale), "#eeeeee"), "In one band the later part draws over the earlier")

func _clipping() -> void:
	var skin := _rect("body_skin", "head_top", Rect2(-400, -100, 800, 800), "#00aa00", "body")
	var stuff := _rect("head_back", "head_top", Rect2(-20, 330, 40, 30), "#ff0000")
	var parts := Maker._expand(_numbered([skin, stuff] + Maker.parts_for(Look.PEACH, {})), Look.PEACH)
	var scale := 1.0
	var picture := Maker.layers(_numbered(parts), Geometry.CANVAS, scale)
	_check(_is(_at(picture, Vector2(400, 290), scale), "#00aa00"), "A skin covers the head")
	_check(_is(_at(picture, Vector2(400, 650), scale), "#00aa00"), "A skin covers the torso")
	_check(_at(picture, Vector2(100, 300), scale).a < 0.01 and _at(picture, Vector2(100, 650), scale).a < 0.01, "A skin never spills past the body's sides")
	_check(_at(picture, Vector2(400, 200), scale).a < 0.01 and _at(picture, Vector2(400, 730), scale).a < 0.01, "A skin never spills above the head or below the torso")
	var eye := _at(picture, Geometry.ANCHORS.eye_l.at + Vector2(0, 10), scale)
	_check(not _is(eye, "#00aa00") and eye.a > 0.9, "The eyes draw over a skin")
	# A rectangle the size of the canvas leaves exactly the head and torso: count its pixels against the shapes.
	var area := 0
	for y in range(0, picture.get_height(), 2):
		for x in range(0, picture.get_width(), 2):
			if _is(picture.get_pixel(x, y), "#00aa00", 0.05): area += 1
	_check(area > 25000 and area < 40000, "The skin fills about the body's area (%d samples)" % area)
	# The torso's skin is under things behind the head; the head's skin is over the head.

func _anchors() -> void:
	for name: String in Geometry.ANCHORS:
		var anchor: Dictionary = Geometry.ANCHORS[name]
		var at: Vector2 = anchor.at
		_check(at.x >= 0 and at.y >= 0 and at.x < Geometry.CANVAS.x and at.y < Geometry.CANVAS.y, "%s is on the canvas" % name)
		for scale in [0.5, 1.0]:
			var dot := _rect("front", name, Rect2(-3, -3, 6, 6), "#ff00ff")
			var picture := Maker.layers([dot], Geometry.CANVAS, scale)
			_check(_is(_at(picture, at, scale), "#ff00ff"), "%s: art lands on its anchor at %s px per unit" % [name, scale])
	_check(Geometry.ANCHORS.face.at.y == Geometry.ANCHORS.eye_l.at.y and Geometry.ANCHORS.eye_l.at.x < Geometry.ANCHORS.face.at.x and Geometry.ANCHORS.face.at.x < Geometry.ANCHORS.eye_r.at.x, "The face anchor sits between the eyes")
	_check(Geometry.ANCHORS.head_top.at.y < Geometry.ANCHORS.forehead.at.y and Geometry.ANCHORS.forehead.at.y < Geometry.ANCHORS.face.at.y and Geometry.ANCHORS.face.at.y < Geometry.ANCHORS.neck.at.y, "Anchors run head top, forehead, face, neck down the head")
	# Art of scale 1.358 is wider by that factor.
	var wide := Maker.layers([_rect("front", "forehead", Rect2(0, 0, 10, 10), "#ff00ff")], Geometry.CANVAS, 1.0)
	_check(_is(_at(wide, Geometry.ANCHORS.forehead.at + Vector2(13, 13), 1.0), "#ff00ff") and _at(wide, Geometry.ANCHORS.forehead.at + Vector2(16, 16), 1.0).a < 0.1, "A part is scaled by its anchor's scale")
	var lift_parts := Maker.parts_for(Look.PEACH, {"hat": "straw_hat", "leaf": "apple_leaf"})
	var leaf_offset := 0.0
	for part: Dictionary in lift_parts:
		if str(part.anchor) == "leaf": leaf_offset = part.offset.y
	_check(is_equal_approx(leaf_offset, -float(Art.art("straw_hat").leaf_lift)), "A leaf rises by its hat's lift when the hat lets it sit on top")
	_check(Maker._leaf_band("head_back", {"hat": "straw_hat"}) == "head_back" and Maker._leaf_band("head_back", {}) == "head_back", "A leaf stays behind the head under a hat that lets it sit on top, and bare")
	var bare_leaf := Maker.parts_for(Look.PEACH, {"leaf": "apple_leaf"})
	_check(bare_leaf.filter(func(p: Dictionary) -> bool: return str(p.anchor) == "leaf")[0].offset == Vector2.ZERO, "A leaf with no hat is not lifted")

func _top_row(picture: Image) -> int:
	for y in picture.get_height():
		for x in picture.get_width():
			if picture.get_pixel(x, y).a > 0.5: return y
	return -1

func _edge() -> void:
	for hat in PROOF_HATS:
		var worn := {"hat": hat, "leaf": "apple_leaf", "body": "patchwork"}
		var parts := Maker.parts_for(Look.PEACH, Maker.shown(worn, true))
		var scale := 1.0
		var bare := Maker.layers(parts, Geometry.CANVAS, scale)
		var top := _top_row(bare)
		var sticker := Maker.compose(parts, Geometry.CANVAS, int(Geometry.CANVAS.y))
		var column := -1
		for x in bare.get_width():
			if bare.get_pixel(x, top).a > 0.5:
				column = x
				break
		_check(top > 45 and column >= 0, "%s: the sticker fits the canvas with room for the edge (top %d)" % [hat, top])
		var white := sticker.get_pixel(column, top - 12)
		_check(white.a > 0.98 and white.r > 0.97 and white.g > 0.97 and white.b > 0.97, "%s: the white edge runs round the top of the %s" % [hat, hat])
		_check(sticker.get_pixel(column, maxi(top - 70, 0)).a < 0.05, "%s: and ends within its width" % hat)
		var left := -1
		var row := int(Geometry.ANCHORS.face.at.y)
		for x in bare.get_width():
			if bare.get_pixel(x, row).a > 0.5:
				left = x
				break
		_check(left > 20 and sticker.get_pixel(left - 12, row).a > 0.98, "%s: and down the side" % hat)
		var clear := true
		for x in sticker.get_width():
			if sticker.get_pixel(x, 0).a > 0 or sticker.get_pixel(x, sticker.get_height() - 1).a > 0: clear = false
		for y in sticker.get_height():
			if sticker.get_pixel(0, y).a > 0 or sticker.get_pixel(sticker.get_width() - 1, y).a > 0: clear = false
		_check(clear, "%s: the edge stays inside the canvas" % hat)

## The outline is a clean, even offset of the art: every point of it sits WIDTH from the art, to within a small
## tolerance (about a cell and a half: the pixel grid and the blur), all round, so no bite, tear or flap cuts in.
## It is made from the silhouette alone, so the same look always composes the same picture.
const OUTLINE_TOLERANCE := 4.0
func _outline() -> void:
	for hat in ["", "straw_hat", "wool_cap", "apple_hood"]:
		var worn := {} if hat.is_empty() else {"hat": hat, "leaf": "apple_leaf"}
		var parts := Maker.parts_for(Look.MINT, Maker.shown(worn, true))
		var silhouette := Maker.layers(parts, Geometry.CANVAS, 1.0 / Edge.CELL)
		var w := silhouette.get_width()
		var h := silhouette.get_height()
		var tag: String = hat if not hat.is_empty() else "bare"
		# The art's edge pixels (their centres, in canvas units).
		var edge_points := PackedVector2Array()
		for y in h:
			for x in w:
				if not _opaque(silhouette, x, y): continue
				if not (_opaque(silhouette, x - 1, y) and _opaque(silhouette, x + 1, y) and _opaque(silhouette, x, y - 1) and _opaque(silhouette, x, y + 1)):
					edge_points.append(Vector2((x + 0.5) * Edge.CELL, (y + 0.5) * Edge.CELL))
		var lo := 1.0e9
		var hi := -1.0e9
		var count := 0
		for loop: Array in Edge.loops(Edge.field_of(silhouette), w, h):
			for i in range(0, loop.size(), 4):
				var p: Vector2 = loop[i]
				var nearest := 1.0e9
				for e in edge_points: nearest = minf(nearest, p.distance_squared_to(e))
				lo = minf(lo, sqrt(nearest))
				hi = maxf(hi, sqrt(nearest))
				count += 1
		_check(count > 200, "%s: the outline has length (%d points)" % [tag, count])
		_check(lo > Edge.WIDTH - OUTLINE_TOLERANCE and hi < Edge.WIDTH + OUTLINE_TOLERANCE, "%s: the outline sits %d units from the art all round, no bites (%.1f to %.1f)" % [tag, int(Edge.WIDTH), lo, hi])
		var one := Maker.compose(parts, Geometry.CANVAS, 390)
		_check(one.get_data() == Maker.compose(parts, Geometry.CANVAS, 390).get_data(), "%s: the outline composes the same every time" % tag)

func _opaque(picture: Image, x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < picture.get_width() and y < picture.get_height() and picture.get_pixel(x, y).a > 0.5

func _cache() -> void:
	Maker.clear_cache()
	var base := Maker.composed
	var look := Maker.look(Look.PEACH, {"hat": "straw_hat"})
	var first := Maker.make(look, 200, true)
	_check(Maker.composed == base + 1 and Maker.cached(look, 200, true), "A new look composes once")
	var second := Maker.make(look, 200, true)
	_check(Maker.composed == base + 1 and second == first, "An unchanged look is served from the cache")
	var with_trail := Maker.look(Look.PEACH, {"hat": "straw_hat", "trail": "leaves", "carry": "pocket_pebble"})
	Maker.make(with_trail, 200, true)
	_check(Maker.composed == base + 1, "A slot a sticker does not show leaves the look's key alone")
	Maker.make(Maker.look(Look.PEACH, {"hat": "wool_cap"}), 200, true)
	Maker.make(Maker.look(Look.MINT, {"hat": "straw_hat"}), 200, true)
	Maker.make(look, 300, true)
	_check(Maker.composed == base + 4, "A changed item, colour or size composes again")
	for i in Maker.CACHE_MAX + 5: Maker.make(Maker.look(Color.from_hsv(i / 100.0, 0.5, 0.8), {}), 60, true)
	_check(Maker._cache.size() <= Maker.CACHE_MAX, "The cache keeps the newest %d" % Maker.CACHE_MAX)

func _colours_and_rules() -> void:
	for slot in ["p0", "p1"]:
		var color := Maker.slot_color(slot)
		var parts := Maker.parts_for(color, {})
		var picture := Maker.layers(parts, Geometry.CANVAS, 1.0)
		_check(_is(_at(picture, Vector2(400, 290), 1.0), color.to_html(false), 0.012), "The %s pip's head is its own colour" % slot)
		_check(not _is(_at(picture, Vector2(400, 620), 1.0), color.to_html(false), 0.004), "The torso is a deeper shade")
	_check(Maker.slot_color("p0") == Look.PEACH and Maker.slot_color("p1") == Look.MINT, "Own is the peach pip, a friend the mint pip, as the 3D pips")
	# An item with no art is skipped quietly; so is anything not worn in a shown slot.
	var kept := Maker.shown({"hat": "seashell", "body": "patchwork", "trail": "leaves", "carry": "pocket_pebble", "leaf": "no_such_item"}, true)
	_check(kept == {"body": "patchwork"}, "Items with no art, unknown ids and slots a portrait does not show are left out (%s)" % str(kept))
	_check(Maker.make(Maker.look(Look.PEACH, {"hat": "seashell"}), 100, true).get_size().y == 100, "A look of items with no art still draws")
	_check(Maker.shown({"hat": "straw_hat"}) == {"hat": "straw_hat"}, "An item this build has art for shows whether or not it is released here")

func _missing_art() -> void:
	var listed := Art.missing()
	print("STICKER MAKER: %d catalogue items have no 2D art yet: %s" % [listed.size(), ", ".join(listed)])
	var want: Array = JSON.parse_string(FileAccess.get_file_as_string(MISSING_PATH))
	var want_ids: Array[String] = []
	for id in want: want_ids.append(str(id))
	var new_gaps := listed.filter(func(id: String) -> bool: return not want_ids.has(id))
	var done := want_ids.filter(func(id: String) -> bool: return not listed.has(id))
	_check(new_gaps.is_empty(), "New items need sticker art, or a line in %s: %s" % [MISSING_PATH, ", ".join(new_gaps)])
	_check(done.is_empty(), "These now have art: take them out of %s: %s" % [MISSING_PATH, ", ".join(done)])
	for id in Art.ids(): _check(Catalog.ids().has(id), "%s: art is for a catalogue item" % id)
