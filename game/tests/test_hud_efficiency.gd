extends SceneTree
## CPU-only HUD comparison. Native setup, assertions and layout are not timed.
const RelayPreview = preload("res://relay_preview.gd")
const Controls = preload("res://presentation/chapter_controls.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelWords = preload("res://services/level_words.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SeedTimerBar = preload("res://presentation/seed_timer_bar.gd")
const CONSERVATORY := "conservatory@2"
const TRIALS := 7
const UPDATES := 300
var checks := 0
var failures := 0
var reports: Array = []
var coverage: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960,540)
	root.add_child(viewport)
	var controls := Controls.new()
	viewport.add_child(controls)
	controls.show_play()
	for key: String in [Registry.RELAY,CONSERVATORY]:
		for role: String in ["a","b"]:
			var case := _chapter_case(key,role)
			if not case.is_empty(): await _observe(case,controls,role=="a")
	_check(reports.size()==4,"Both chapter roles of both chapters ran")
	_check(coverage.has("journey_hint"),"Observed native HUD branch: journey_hint")
	var proof: Array = []
	for report: Dictionary in reports:
		proof.append({"id":report.id,"native_snapshots":report.native_snapshots,"input_sha256":report.input_sha256,
			"visible_output_sha256":report.visible_output_sha256,"replay_output_sha256":report.replay_output_sha256})
	print("HUD_EFFICIENCY_DIGEST "+Canonical.digest(proof))
	print("HUD_EFFICIENCY_BENCHMARK "+JSON.stringify({"trials":TRIALS,"updates_per_trial":UPDATES,"cases":reports}))
	viewport.queue_free()
	await process_frame
	await process_frame
	print("HUD EFFICIENCY: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _chapter_case(key: String, role: String) -> Dictionary:
	var definition := Registry.definition(key)
	var stage: Dictionary = definition.stages[0]
	var prefix := "journey/%s-v%d-%s" % [definition.id,int(definition.version),stage.id]
	# The first turn, and the closing one (b, played over the pass between).
	var record := _fixture(prefix+("-a.json" if role=="a" else "-c.json"))
	var prior := _fixture(prefix+"-b.json") if role=="b" else {}
	var chain: Array = [_fixture(prefix+"-a.json")] if role=="b" else []
	var checkpoint := Registry.initial_checkpoint(key)
	var engine: Script = Registry.simulation_script(key)
	var sim: RefCounted = engine.new()
	if not _check(sim.reset(definition,stage.id,checkpoint,prior,role,int(record.get("simulation_version",-1)),chain),"Native chapter reset: "+key+" "+role): return {}
	var states := _recorded_states(sim,engine.expand_recording_inputs(record))
	if not _check(sim.error.is_empty() and sim.state_hash()==record.get("final_state_hash") and sim.can_commit(),"Native chapter input proof: "+key+" "+role): return {}
	var preview := RelayPreview.new()
	preview.chapter_key=key
	preview.chapter=Registry.descriptor(key)
	preview.definition=definition
	preview.checkpoint=checkpoint
	preview.role=role
	preview.mode="play"
	preview.settings={"haptics":false}
	return {"id":key+"/"+role,"screen":preview,"states":states,"key":key,"role":role}

func _recorded_states(sim: RefCounted, inputs: Array) -> Array:
	var states: Array = [sim.snapshot()]
	var stride := maxi(1,ceili(float(inputs.size())/float(UPDATES-1)))
	for index in range(inputs.size()):
		var state: Dictionary = sim.step(inputs[index])
		if (index+1)%stride==0 or index==inputs.size()-1: states.append(state)
	return states

func _observe(case: Dictionary, controls: CanvasLayer, benchmark: bool) -> void:
	var screen: Node3D = case.screen
	var states: Array = case.states
	screen.controls=controls
	var input_hash := Canonical.digest(states)
	_check(states.size()>1 and int(states[0].tick)<int(states[-1].tick),case.id+" uses changing native snapshots")
	var outputs: Array = []
	for state: Dictionary in states:
		screen._update_hud(state)
		_check_visible(case,state,controls)
		outputs.append(_visible(controls))
	_check(Canonical.digest(states)==input_hash,case.id+" leaves every nested native snapshot unchanged")
	# Exercise replay visibility through the same owner without starting replay.
	screen.mode="replay"
	screen._update_hud(states[-1])
	var replay_output := _visible(controls)
	_check("Replay" in controls.chapter_label.text and not controls.action_button.visible and not controls.finish_button.visible and (not controls.stick.visible or controls.stick.watching),case.id+" replay displays no live input controls, only the watch in the stick's spot")
	screen.mode="play"
	screen._update_hud(states[-1])
	await process_frame
	await process_frame
	await process_frame
	_check(controls.chapter_label.is_visible_in_tree(),case.id+" uses actual visible ChapterControls")
	if controls.objective_panel.visible:
		_check(controls.get_viewport().get_visible_rect().encloses(controls.objective_panel.get_global_rect()),case.id+" objective fits the compact viewport after layout")
	var samples: Array[int] = []
	if benchmark:
		# Warm and flush layout before timing. No digest, simulation or file I/O
		# occurs inside the measured production _update_hud loop.
		for index in range(UPDATES): screen._update_hud(states[index%states.size()])
		await process_frame
		for trial in range(TRIALS):
			var started := Time.get_ticks_usec()
			for index in range(UPDATES): screen._update_hud(states[index%states.size()])
			samples.append(Time.get_ticks_usec()-started)
			await process_frame
	_check(Canonical.digest(states)==input_hash,case.id+" retains original inputs after repeated HUD calls")
	var sorted := samples.duplicate()
	sorted.sort()
	reports.append({"id":case.id,"native_snapshots":states.size(),"input_sha256":input_hash,
		"visible_output_sha256":Canonical.digest(outputs),"replay_output_sha256":Canonical.digest(replay_output),
		"samples_us":samples,"median_us":sorted[3] if benchmark else 0})
	screen.free()

func _check_visible(case: Dictionary, state: Dictionary, controls: CanvasLayer) -> void:
	var duration := int(state.get("duration_ticks",600))
	var expected_progress := clampf(snappedf(float(state.tick)/30.0,controls.turn_progress.step),controls.turn_progress.min_value,controls.turn_progress.max_value)
	_check(controls.timer_label.text==SeedTimerBar.format_remaining(float(duration-int(state.tick))/30.0) and is_equal_approx(controls.turn_progress.value,expected_progress),case.id+" timer and progress follow every native tick with the existing bar precision")
	# Open turns: Finish also ends a turn that may pass or end early.
	var can_finish := bool(state.get("can_commit",false)) or bool(state.get("can_pass",false)) or bool(state.get("can_end_early",false))
	_check(controls.finish_button.disabled==not can_finish and controls.action_button.disabled==not bool(state.get("context_action",{}).get("enabled",false)),case.id+" action gates follow native state")
	if case.key==CONSERVATORY:
		# Open turns never say a turn is ready: the stage's role hint stays.
		coverage["journey_hint"]=true
		var expected := LevelWords.free_hint(PlayerCopy.CONSERVATORY_ABOVE_HINT_A if case.role=="a" else PlayerCopy.CONSERVATORY_ABOVE_HINT_B)
		_check(controls.hint_label.text==expected,"Native Journey stage uses its published role hint")

func _visible(controls: CanvasLayer) -> Dictionary:
	var panel: PanelContainer = controls.objective_panel
	return {"title":controls.chapter_label.text,"timer":controls.timer_label.text,"hint":controls.hint_label.text,
		"progress":[controls.turn_progress.value,controls.turn_progress.max_value],"action":[controls.action_button.text,controls.action_button.disabled,controls.action_button.visible],
		"finish":[controls.finish_button.disabled,controls.finish_button.visible],"stick":controls.stick.visible,
		"objective":[panel.visible,panel.label.text,panel.value_label.text,panel.value_label.visible,panel.detail_label.text,panel.detail_label.visible,panel.bar.visible,panel.bar.value,panel.bar.max_value]}

func _fixture(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/"+name))
	_check(value is Dictionary,"Read bundled native fixture: "+name)
	return value if value is Dictionary else {}

func _check(value: bool, label: String) -> bool:
	checks+=1
	if not value:
		failures+=1
		push_error(label)
	return value
