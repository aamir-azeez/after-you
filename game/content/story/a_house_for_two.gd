extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

const DATA := {
	"before": "fog-marsh",
	"props": {"*": [
		{"kind": "ink_steps", "points": [[-630, 8], [-570, -14], [-500, -24]], "surface": "foyer", "y": 0.8},
		{"kind": "ink_steps", "points": [[-462, -60], [-438, -150], [-424, -246]], "surface": "foyer", "y": 0.8},
		{"kind": "story_bit", "model": "story_bits", "part": "small_table", "name": "HouseTable", "nook": true, "size": 0.8, "at": [-386, -224], "surface": "foyer", "anchor": "house_table"},
		{"kind": "story_bit", "model": "story_bits", "part": "chair", "name": "StoryChair", "at": [-302, -150], "surface": "foyer", "rot": -14, "nook": true, "anchor": "house_chair"},
		{"kind": "story_bit", "model": "story_bits", "part": "hill_picture_over", "as_put": true, "name": "HillPicture", "at": [-595, -246], "surface": "foyer", "y": 111, "wall": true, "size": 1.4, "anchor": "house_hill"},
		# A model of the house by the far goal.
		{"kind": "story_bit", "model": "story_bits", "part": "small_table", "name": "ModelTable", "nook": true, "at": [1262, -224], "surface": "sunroom", "anchor": "house_model"},
		{"kind": "ink_steps", "points": [[1250, -40], [1330, -90], [1396, -96]], "surface": "sunroom", "y": 0.8},
	]},
	"riders": {
		"saucer": {"on": "HouseTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "saucer"}, "at": [-0.29, 0.4, 0]},
		"cup": {"on": "HouseTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cup", "name": "StoryCup"}, "at": [-0.29, 0.44, 0]},
		"model_house": {"on": "ModelTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "model_house"}, "at": [0, 0.42, -0.1]},
		"model_pans": {"on": "ModelTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "model_pans", "name": "TinyPans"}, "at": [0, 0.42, -0.1]},
		"model_faces": {"on": "ModelTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "model_faces"}, "at": [0, 0.42, -0.1]},
		"model_stairs": {"on": "ModelTable", "spec": {"kind": "story_bit", "model": "story_bits", "part": "model_stairs", "size": 1.8}, "at": [-0.17, 0.42, 0.16]},
		"model_ball": {"on": "ModelTable", "spec": {"kind": "story_bit", "model": "ball_cloth", "part": "ball_cloth", "name": "ModelBall", "size": 0.24, "colors": {"felt": "f0dcae", "coral": "e0735a", "teal": "5f9f98", "mustard": "e8b44c", "thread": "6a4a3a"}}, "at": [-0.307, 0.621, 0.16]},
		"cup_ring": {"on": "StoryCup", "spec": {"kind": "ink_circle", "radius": 3.2, "tilt": 90, "variant": 1}, "at": [0, 0.07, 0.1]},
		"chair_ring": {"on": "StoryChair", "spec": {"kind": "ink_circle", "radius": 12, "variant": 4}, "at": [0, 0.34, 0.03]},
	},
	"places": {
		"house_1": {"on": "turn", "stage": "open-the-house"},
	},
	"pictures": {
		"open": [
			{"kind": "film", "look": "house_film_0", "at": "m1"},
			{"kind": "film", "look": "house_film_1", "mark": "m2"},
			{"kind": "film", "look": "house_film_3", "at": "m3"},
			{"kind": "film", "look": "house_film_10", "at": "m4"},
			{"kind": "film", "look": "house_film_4", "at": "m5"},
			{"kind": "film", "look": "house_film_5", "at": "m6"},
			{"kind": "film", "look": "house_film_6", "at": "m7"},
		],
		"done": [
			{"kind": "film", "look": "house_film_2", "mark": "m8"},
			{"kind": "film", "look": "house_film_7", "at": "m9"},
			{"kind": "film", "look": "house_film_8", "at": "m10"},
			{"kind": "film", "look": "house_film_9", "at": "m11"},
			# Thumb size, out of the model's pans.
			{"kind": "window", "look": "call_1", "tiny": true, "out_of": "TinyPans", "at": "m13"},
			{"kind": "window", "look": "call_1", "tiny": true, "out_of": "TinyPans", "at": "m14"},
		],
	},
	"calls": {
		"stage_done:open-the-house": {"whistle": "hangs", "looks": [{"look": "window_5", "from": "m12"}]},
		"stage_done:the-room-below": {"whistle": "hangs", "looks": [{"look": "window_6"}]},
	},
}
