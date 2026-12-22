extends CanvasLayer
## Keep screenshots identifiable without consuming a gameplay control's space.

const UiTokens = preload("res://presentation/ui_tokens.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const StartupTrace = preload("res://services/startup_trace.gd")
var badge: Label

## The first autoload: the engine has started when it is made (services/startup_trace.gd).
func _init() -> void:
	StartupTrace.mark("engine")

func _ready() -> void:
	layer=100
	process_mode=Node.PROCESS_MODE_ALWAYS
	badge=Label.new()
	badge.name="AppVersion"
	badge.text="v"+str(ProjectSettings.get_setting("application/config/version",""))
	badge.add_theme_font_override("font",preload("res://assets/fonts/nunito.ttf"))
	badge.add_theme_font_size_override("font_size",14)
	badge.add_theme_color_override("font_color",Color("9dbeb4"))
	badge.add_theme_color_override("font_shadow_color",UiTokens.PAGE)
	badge.add_theme_constant_override("shadow_offset_y",1)
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(badge)
	SafeArea.watch(self,_position_badge)
	_position_badge.call_deferred()

func _position_badge() -> void:
	if not is_instance_valid(badge): return
	var safe := SafeArea.rect(get_viewport())
	badge.size=badge.get_combined_minimum_size()
	badge.position=Vector2(safe.end.x-badge.size.x-24,safe.position.y+4)
