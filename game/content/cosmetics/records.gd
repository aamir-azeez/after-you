extends RefCounted
## The records, in one table (content/cosmetics/index.gd reads ROWS beside its
## descriptor files): music bought with Fruits in the Wardrobe's Records chip,
## heard before buying, and chosen to play on Home and in menus
## (services/records.gd). Same fields as a descriptor, plus "music" (the file
## the Soundscape plays, res://assets/audio/music/records/<id>.ogg) and
## "sleeve" (the card's picture, res://assets/ui/records/<id>.png). A record is
## never worn on a pip, so it needs no art script. A new record is one row here,
## its sleeve, its music file (then run the script) and its entry in backend catalog.json, with no per-item code.
## Codes take the 500s block, in this order (tests/fixtures/cosmetic_codes.json).
const PlayerCopy = preload("res://presentation/player_copy.gd")

const ROWS := [
	{"id": "rain_on_the_roof", "code": 500, "slot": "record", "tier": "fruit_hat", "name": PlayerCopy.COSMETIC_RECORD_RAIN_ON_THE_ROOF, "art": "",
		"sleeve": "res://assets/ui/records/rain_on_the_roof.png"},
	{"id": "lantern_walk", "code": 501, "slot": "record", "tier": "fruit_plain", "name": PlayerCopy.COSMETIC_RECORD_LANTERN_WALK, "art": "",
		"sleeve": "res://assets/ui/records/lantern_walk.png"},
	{"id": "low_tide", "code": 502, "slot": "record", "tier": "fruit_body", "name": PlayerCopy.COSMETIC_RECORD_LOW_TIDE, "art": "",
		"sleeve": "res://assets/ui/records/low_tide.png"},
	{"id": "night_porch", "code": 503, "slot": "record", "tier": "fruit_big", "name": PlayerCopy.COSMETIC_RECORD_NIGHT_PORCH, "art": "",
		"sleeve": "res://assets/ui/records/night_porch.png"},
	{"id": "morning_kettle", "code": 504, "slot": "record", "tier": "fruit_hat", "name": PlayerCopy.COSMETIC_RECORD_MORNING_KETTLE, "art": "",
		"sleeve": "res://assets/ui/records/morning_kettle.png"},
	{"id": "picnic_hill", "code": 505, "slot": "record", "tier": "fruit_hat", "name": PlayerCopy.COSMETIC_RECORD_PICNIC_HILL, "art": "",
		"sleeve": "res://assets/ui/records/picnic_hill.png"},
	{"id": "snow_day", "code": 506, "slot": "record", "tier": "fruit_body", "name": PlayerCopy.COSMETIC_RECORD_SNOW_DAY, "art": "",
		"sleeve": "res://assets/ui/records/snow_day.png"},
	{"id": "firefly_garden", "code": 507, "slot": "record", "tier": "fruit_plain", "name": PlayerCopy.COSMETIC_RECORD_FIREFLY_GARDEN, "art": "",
		"sleeve": "res://assets/ui/records/firefly_garden.png"},
	{"id": "sleepy_train", "code": 508, "slot": "record", "tier": "fruit_big", "name": PlayerCopy.COSMETIC_RECORD_SLEEPY_TRAIN, "art": "",
		"sleeve": "res://assets/ui/records/sleepy_train.png"},
	{"id": "autumn_leaves", "code": 509, "slot": "record", "tier": "fruit_hat", "name": PlayerCopy.COSMETIC_RECORD_AUTUMN_LEAVES, "art": "",
		"sleeve": "res://assets/ui/records/autumn_leaves.png"},
	{"id": "little_boat", "code": 510, "slot": "record", "tier": "fruit_body", "name": PlayerCopy.COSMETIC_RECORD_LITTLE_BOAT, "art": "",
		"sleeve": "res://assets/ui/records/little_boat.png"},
	{"id": "stargazing", "code": 511, "slot": "record", "tier": "fruit_big", "name": PlayerCopy.COSMETIC_RECORD_STARGAZING, "art": "",
		"sleeve": "res://assets/ui/records/stargazing.png"},
]
