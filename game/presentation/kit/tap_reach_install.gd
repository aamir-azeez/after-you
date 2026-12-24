extends Node
## Autoload: every Button that enters the tree gets the shared tap reach, so no
## screen asks for it. A button with its own script keeps it, so that script
## extends kit/tap_button.gd (test_screen_sizes.gd checks).
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const TapButton = preload("res://presentation/kit/tap_button.gd")

func _enter_tree() -> void:
	get_tree().node_added.connect(_added)
	get_tree().root.size_changed.connect(TapReach.refresh)

func _added(node: Node) -> void:
	if node is BaseButton or node is Slider or node is LineEdit:
		node.add_to_group(TapReach.GROUP)
		if node is Button and node.get_script() == null: node.set_script(TapButton)
