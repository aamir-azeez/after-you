extends Control
## A talk's line that is read, not said (its speaker is "card", talk_cast.gd): a card over the whole screen. Each line is a page of it, all there at once, and the next page is under the one that is taken
## away. Capitals are printed, the rest is written in by hand. In the same 1600 by 720 box as the panel; the paper itself
## runs on under everything (`back`).
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const Page = preload("res://presentation/talk/post_card_page.gd")
const SECONDS := 0.42
## How a page is taken away: this far up, turning this much (radians).
const AWAY := Vector2(-260, -860)
const TURN := -0.16

var reduced := false
## The view fades the letters of whichever look is up; here they are always all out.
var words := Label.new()
var back := ColorRect.new()
var _pages: Array[Control] = []
var _more := GoOn.new()
var _age := SECONDS
var _amount := 0.0
var _open := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1600, 720)
	back.color = UiTokens.CREAM.darkened(0.16)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.position = Vector2(1400, 684)
	_more.on_paper = true
	add_child(_more)
	_place()

## The next page, `text`.
func say(text: String) -> void:
	words.text = text
	_open = true
	_more.visible = false
	for page: Control in _pages.slice(0, -1): page.queue_free()
	_pages = _pages.slice(-1)
	var page: Control = Page.new()
	page.text = text
	add_child(page)
	move_child(page, 0)
	_pages.append(page)
	_age = 0.0
	_place()

func ask(_replies: Array) -> void:
	pass

func wait_for_tap(on: bool) -> void:
	_more.reduced = reduced
	_more.visible = on

func close() -> void:
	_open = false
	_more.visible = false

## Gone now if it was closing (talk_view.gd cut()).
func end_shut() -> void:
	if _open: return
	_amount = 0.0
	_place()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(words): words.free()

func _process(delta: float) -> void:
	_amount = move_toward(_amount, 1.0 if _open else 0.0, delta / (0.12 if reduced else SECONDS))
	_age = minf(_age + delta, SECONDS)
	_place()

func _place() -> void:
	var shown := smoothstep(0.0, 1.0, _amount)
	visible = shown > 0.001
	back.visible = visible
	back.modulate.a = shown
	modulate.a = shown
	if _pages.size() < 2: return
	var gone := 1.0 if reduced else smoothstep(0.0, 1.0, _age / SECONDS)
	_pages[0].position = Page.AT + AWAY * gone
	_pages[0].rotation = TURN * gone
	_pages[0].visible = gone < 1.0
