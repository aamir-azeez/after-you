extends SceneTree
## Every catalog item worn in a slot the player overview shows (presentation/profile_page.gd OUTFIT_ROWS) has a card, at the
## overview's narrow card width, whose name is never cut (no ellipsis, no clipping, every word fits its line) and whose
## picture holds the whole pip preview.
const WardrobePage = preload("res://presentation/wardrobe_page.gd")
const ProfilePage = preload("res://presentation/profile_page.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const WIDTHS := [175.0, 190.0]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	Catalog.set_offered(Catalog.ids())
	var slots: Array[String] = []
	for row: Array in ProfilePage.OUTFIT_ROWS:
		for slot: String in row: slots.append(slot)
	for width: float in WIDTHS:
		for id: String in Catalog.ids():
			var slot := Catalog.slot(id)
			if not slot in slots: continue
			var entry := {"id": id, "name": Catalog.display_name(id), "tier": Catalog.tier(id), "slot": slot, "owned": true, "worn": true, "sold": false, "price": 0}
			var card: Control = WardrobePage.card_for(entry, false, false, true, false, false, Callable(), PlayerCopy.PROFILE_SLOT_WORDS[slot], 1.4, width)
			card.custom_minimum_size.x = 0
			card.size = Vector2(width, 260.0)
			root.add_child(card)
			await process_frame
			await process_frame
			var title: Label = null
			for label: Node in card.find_children("*", "Label", true, false):
				if (label as Label).text == Catalog.display_name(id): title = label
			if not title:
				_check(false, "%s: no name label" % id)
			else:
				var font := title.get_theme_font("font")
				var size := title.get_theme_font_size("font_size")
				var widest := 0.0
				for word: String in title.text.split(" "): widest = maxf(widest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
				_check(not title.clip_text and title.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "%s at %d: the name may be trimmed" % [id, int(width)])
				_check(widest <= title.size.x + 0.5, "%s at %d: a word of the name is wider than its line (%f > %f)" % [id, int(width), widest, title.size.x])
				_check(title.get_line_count() <= 2, "%s at %d: the name wraps past two lines" % [id, int(width)])
				_check(title.get_global_rect().end.x <= card.get_global_rect().end.x + 0.5, "%s at %d: the name leaves the card" % [id, int(width)])
			for label: Node in card.find_children("*", "Label", true, false):
				_check(card.get_global_rect().grow(0.5).encloses((label as Label).get_global_rect()), "%s at %d: the words '%s' leave the card" % [id, int(width), (label as Label).text])
			# The picture (a pip preview, a face or a sleeve) sits wholly inside the card.
			for child: Node in card.find_children("*", "Control", true, false):
				if child is Label or not (child is TextureRect or child.get_class() == "Control" or child.has_method("wear")): continue
				if child.size.x > 0.0: _check(card.get_global_rect().grow(0.5).encloses(child.get_global_rect()), "%s at %d: %s leaves the card" % [id, int(width), child.name])
			card.queue_free()
	Catalog.set_offered([])
	print("OVERVIEW COSMETICS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
