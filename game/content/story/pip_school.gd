extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

const DATA := {
	"places": {
		"open": {"on": "open", "walk": {"orange": [-420, -160]}},
		"school_1": {"on": "open", "talk": "open", "hook": "ask_for_name", "needs_answer": true},
		"school_2": {"on": "open", "talk": "open"},
		"school_3": {"on": "open", "talk": "open", "leaves": 3},
		"school_4": {"on": "still", "stage": "first-walk", "turn": 1, "after": 2.0, "before": "walked", "points": "stick"},
		"school_5": {"on": "still", "stage": "first-walk", "turn": 1, "after": 1.5, "while": "at_goal", "points": "finish"},
		"school_6": {"on": "turn", "stage": "first-walk", "turn": 2},
		"school_7": {"on": "still", "stage": "hold-the-plank", "turn": 1, "after": 3.0, "before": "pad:near-plate"},
		"school_8": {"on": "bridge_opened:plank", "stage": "hold-the-plank", "turn": 2},
		"school_9": {"on": "floor:yard", "stage": "hold-the-plank", "turn": 2},
		"school_10": {"on": "turn", "stage": "hands-full", "turn": 1},
		"school_11": {"on": "still", "stage": "hands-full", "after": 3.0, "before": "item_taken:basket", "while": "action:take", "points": "action"},
		"school_12": {"on": "item_taken:basket", "stage": "hands-full"},
		"school_13": {"on": "action:throw", "stage": "hands-full", "points": "action"},
		"school_14": {"on": "item_landed:basket", "stage": "hands-full"},
		"school_15": {"on": "dropped:p0", "stage": "hands-full"},
		"school_16": {"on": "turn", "stage": "hands-full", "turn": 2},
		"school_17": {"on": "rests:bench", "stage": "the-school-bell"},
		"school_18": {"on": "scene:crunch", "talk": "scene:crunch"},
		"school_19": {"on": "scene:dong", "talk": "scene:dong", "of": "SchoolBell", "beside": [0.75, 0.1]},
		"school_20": {"on": "done", "talk": "done", "hook": "give_hint_items", "hook_at": 1, "hook_to": 2, "needs_answer": true},
		"school_21": {"on": "done", "talk": "done"},
		"school_22": {"on": "still", "stage": "hold-the-plank", "after": 3.0, "while": "pad:near-plate", "points": "finish"},
		"school_23": {"on": "still", "stage": "hold-the-plank", "after": 3.0, "while": "pad:far-plate", "points": "finish"},
		"school_24": {"on": "still", "stage": "the-school-bell", "after": 3.0, "while": "pad:path-plate", "points": "finish"},
	},
	"pictures": {
		"done": [{"kind": "film", "look": "pip_school_film_1", "at": [15]}],
		"school_20": [{"kind": "film", "look": "pip_school_film_3"}, {"kind": "film", "look": "pip_school_film_2", "at": [1]}],
	},
}
