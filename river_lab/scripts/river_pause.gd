extends CanvasLayer

var shade := ColorRect.new()
var resume_button: Button
var blocked_buttons: Dictionary = {}
var blocked_keys: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.06, 0.09, 0.08, 0.62)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	panel.add_child(margin)
	for edge in ["left","top","right","bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	var choices := VBoxContainer.new()
	margin.add_child(choices)
	choices.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	choices.add_child(title)
	resume_button = add_choice(choices, "Continue", resume)
	add_choice(choices, "Restart this playthrough", restart)
	add_choice(choices, "Quit game", get_tree().quit)
	var tip := Label.new()
	tip.text = "F7 in game: save problem frame"
	choices.add_child(tip)
	shade.hide()

func add_choice(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(220, 40)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var code: Key = event.physical_keycode
		if code == KEY_R or blocked_keys.has(code):
			if not event.pressed: blocked_keys.erase(code)
			get_viewport().set_input_as_handled()
			return
		if code == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if event.pressed and not event.echo:
				if shade.visible: resume()
				else: open()
			return
		if shade.visible and event.echo:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and blocked_buttons.has(event.button_index):
		if not event.pressed: blocked_buttons.erase(event.button_index)
		get_viewport().set_input_as_handled()

func open() -> void:
	var world = get_parent()
	world.held.clear()
	world.left_down = false
	world.left_drag = false
	world.right_held = false
	world.aim_pressed = false
	world.aim_released = false
	world.pending_attack = 0
	world.pending_jump = 0
	world.hero.cancel_bow()
	for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		if Input.is_mouse_button_pressed(button): blocked_buttons[button] = true
	for key in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
		if Input.is_physical_key_pressed(key): blocked_keys[key] = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	shade.show()
	resume_button.grab_focus()
	record("OPEN")

func record(action: String) -> void:
	var w = get_parent()
	if "--mill-trace" in OS.get_cmdline_user_args() or OS.get_environment("RIVER_WINDOW_EVIDENCE") == "1":
		w.mill_event("PAUSE_" + action + " " + JSON.stringify([w.hero.position.x,w.hero.position.y,w.hero.position.z,w.local_time,w.wheel.rotation.x,w.neighbor.position,w.neighbor_clips.current_animation_position,w.flour_sack.position,w.delivery_complete,w.mill_running,w.channel_repaired,w.get("fruit"),w.get("meal"),w.music_enabled,w.mix_db]))

func resume() -> void:
	record("CONTINUE")
	shade.hide()
	get_tree().paused = false

func restart() -> void:
	record("RESTART")
	get_tree().paused = false
	get_tree().set_meta("river_demo_mode", false)
	get_tree().reload_current_scene()
