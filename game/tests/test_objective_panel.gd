extends SceneTree

const Controls = preload("res://presentation/chapter_controls.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for dimensions: Vector2i in [Vector2i(960, 540), Vector2i(1600, 720)]:
		for left_handed: bool in [false, true]:
			var viewport := SubViewport.new()
			viewport.size = dimensions
			root.add_child(viewport)
			var controls := Controls.new()
			controls.settings = {"left_handed": left_handed}
			viewport.add_child(controls)
			controls.show_play()
			var snapshot := {"tick": 120, "objective_display": {"label": "First path", "current": 2.5, "required": 4.0, "unit": "seconds", "detail": "Keep the path lit"}}
			var original := snapshot.duplicate(true)
			controls.update_state("A long Long Way Home chapter title", 16.0, snapshot, true)
			await _settle()
			var panel: PanelContainer = controls.objective_panel
			var bounds := panel.get_global_rect()
			_check(panel.visible and panel.value_label.text == "2.5 / 4.0 s", "Hold duration is visible in its own numeric line")
			_check(panel.detail_label.text == "Keep the path lit" and panel.bar.value == 2.5 and panel.bar.max_value == 4.0, "The numeric state controls the bar while guidance stays separate")
			_check(Rect2(Vector2.ZERO, Vector2(dimensions)).encloses(bounds), "Objective panel stays inside the landscape viewport")
			_check(bounds.position.x > dimensions.x * 0.5 and bounds.position.y >= 124, "Objective appears on the right below Pause and presence")
			_check(is_equal_approx((panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color.a, 1.0), "The card is opaque, so nothing in the world shows through it")
			for other: Control in [controls.timer_label, controls.turn_progress, controls.pause_button, controls.stick, controls.action_button, controls.finish_button]:
				_check(not bounds.intersects(other.get_global_rect()), "The right objective does not overlap timer or controls")
			_check(snapshot == original, "HUD formatting does not change the simulation snapshot")
			controls.update_state("Replay", 9.0, {"progress_message": "The lens is waiting for you on Rest Rock"}, false)
			await _settle()
			_check(panel.visible and not panel.bar.visible and not panel.value_label.visible and not panel.detail_label.visible, "Untimed guidance clears old numbers and progress")
			_check("Rest Rock" in panel.label.text, "Untimed objective keeps its route guidance")
			_check(panel.get_global_rect().size.y < bounds.size.y, "A shorter objective releases the previous panel height")
			controls.update_state("First Steps", 20.0, {}, true)
			_check(not panel.visible, "No objective leaves the playfield clear")
			controls.card("Paused", "Your progress is kept.")
			_check(not panel.is_visible_in_tree(), "A modal hides the objective with the rest of the HUD")
			viewport.queue_free()
			await _settle()
	print("OBJECTIVE PANEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
