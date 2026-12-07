extends RefCounted
## Records: music a player buys with Fruits (content/cosmetics/records.gd, the
## slot "record"), hears before buying in the Wardrobe (services/soundscape.gd
## play_preview) and chooses to play on Home and in menus. One record is chosen
## at a time, kept in the look like every other slot through the same equip
## (services/wardrobe.gd), so the server holds it and a fresh phone finds it.
## Two switches, kept on this device in the settings save (saves.data.settings),
## say where it plays: Home (the Home island) and Menus (every other screen
## while Home's music is current). Both are on until the player turns one off.
## Levels keep their own music.
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Outfit = preload("res://services/outfit.gd")
const Wardrobe = preload("res://services/wardrobe.gd")

const SLOT := "record"
const HOME_KEY := "record_home"
const MENUS_KEY := "record_menus"

## The record chosen now (an id of the record slot the server offers), or "".
static func equipped() -> String:
	return str(Outfit.from(Wardrobe.shared().active_look()).get(SLOT, ""))

## The chosen record's music file, or "" while none is chosen: the Soundscape's
## record_source.
static func equipped_music() -> String:
	return Catalog.music(equipped())

static func is_record(id: String) -> bool:
	return Catalog.slot(id) == SLOT

## The record a music file belongs to, or "".
static func id_of_music(path: String) -> String:
	if path.is_empty(): return ""
	for id: String in Catalog.ids():
		if Catalog.slot(id) == SLOT and Catalog.music(id) == path: return id
	return ""

## The record's name, or "" for a file that is no record's.
static func name_of_music(path: String) -> String:
	var id := id_of_music(path)
	return Catalog.display_name(id) if not id.is_empty() else ""

## Whether the switch for Home (`home` true) or for menus is on in `settings`.
static func switch_on(settings: Dictionary, home: bool) -> bool:
	return bool(settings.get(HOME_KEY if home else MENUS_KEY, true))
