extends RefCounted
## What the stamp book draws with, shared by its page and by the stamp landing on a finish card: a stamp on screen, the
## open book's cover and paper, and the little book on Home's button.
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const INK_SHADER = preload("res://presentation/stamp_book/ink.gdshader")
const NAVY := Color("2f3e66")
const PAPER := Color("f4eedc")

## A level's stamp, `side` across its drawing's square, inked (ink.gdshader). The control is the size of the whole print,
## margin included; `sharp` is how many screen pixels one of its own units takes.
static func stamp(level: String, picture: bool, side: float, sharp: float) -> TextureRect:
	var print_side := side * StampArt.PRINT / 100.0
	var view := TextureRect.new()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.texture = StampArt.print_texture(level, picture, print_side * clampf(sharp, 1.0, 3.0))
	view.size = Vector2.ONE * print_side
	view.pivot_offset = view.size * 0.5
	var ink := ShaderMaterial.new()
	ink.shader = INK_SHADER
	ink.set_shader_parameter("seed", float(level.hash() % 97))
	view.material = ink
	return view

## The book's navy cover over `rect` of `canvas`, with its shadow.
static func cover(canvas: CanvasItem, rect: Rect2, k: float) -> void:
	var style := ControlTheme.rounded(NAVY, int(14.0 * k))
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = int(12.0 * k)
	style.shadow_offset = Vector2(0, 6.0 * k)
	canvas.draw_style_box(style, rect)

## A page of paper; `outer` rounds its outer corners on the left (-1), the right (1) or both (0).
static func paper(canvas: CanvasItem, rect: Rect2, k: float, outer: int = 0) -> void:
	var style := ControlTheme.rounded(PAPER, int(9.0 * k))
	if outer < 0:
		style.corner_radius_top_right = int(2.0 * k)
		style.corner_radius_bottom_right = int(2.0 * k)
	elif outer > 0:
		style.corner_radius_top_left = int(2.0 * k)
		style.corner_radius_bottom_left = int(2.0 * k)
	canvas.draw_style_box(style, rect)

## The little navy book with its gold dot.
static func icon(sharp: float = 3.0) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="22" height="30" viewBox="0 0 22 30"><rect x="0.8" y="0.8" width="20.4" height="28.4" rx="3.2" fill="#2f3e66" stroke="#8b99c4" stroke-width="1.6"/><rect x="2" y="2" width="3.6" height="26" fill="#59658a"/><circle cx="13" cy="10.5" r="4.8" fill="#e8ba4a"/></svg>', sharp)
	return ImageTexture.create_from_image(image)
