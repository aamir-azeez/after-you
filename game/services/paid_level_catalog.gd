extends RefCounted
## Presentation keys include the separate Lighthouse catalog.
const ENTRIES := [
	{"key":"sleeping-lighthouse","title":"Sleeping Lighthouse","stages":6,"together":true},
	{"key":"rolling-home","title":"Rolling Home","stages":2,"together":true},
	{"key":"a-house-for-two","title":"A House for Two","stages":2,"together":true},
	{"key":"conservatory","title":"Conservatory","stages":2,"together":true},
	{"key":"long-way-home","title":"Long Way Home","stages":2,"together":true},
]

static func keys() -> Array[String]:
	var result: Array[String] = []
	for item: Dictionary in ENTRIES: result.append(item.key)
	return result

static func entry(key: String) -> Dictionary:
	for item: Dictionary in ENTRIES:
		if item.key == key:
			var result := item.duplicate(true)
			result["texture"] = "res://assets/paid_levels/" + key + ".png"
			return result
	return {}
