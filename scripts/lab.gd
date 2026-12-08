extends Node3D
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--release-smoke" in args or "--release-window" in args:
		await release_smoke(args)
		return
	if "--capture" not in args:
		return
	if DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	var i := args.find("--capture")
	if i + 1 >= args.size():
		get_tree().quit(2)
		return
	var player := $Player as CharacterBody3D
	var start := player.global_position
	await RenderingServer.frame_post_draw
	print("CAPTURE_READY")
	await get_tree().create_timer(12.0).timeout
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(args[i + 1])
	var moved := absf(player.global_position.z - start.z) > 0.5
	var events := int(player.get("input_events_seen"))
	print("CAPTURE_RESULT position=", player.global_position, " input_events=", events, " moved=", moved, " save_error=", error)
	get_tree().quit(0 if error == OK and moved and events > 0 else 1)

func release_smoke(args: PackedStringArray) -> void:
	var graphical := "--release-window" in args
	if graphical and DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	var player := $Player as CharacterBody3D
	for i in range(90):
		await get_tree().physics_frame
	var grounded := player.is_on_floor()
	var start := player.global_position.x
	Input.action_press("move_right")
	for i in range(100):
		await get_tree().physics_frame
	Input.action_release("move_right")
	var blocked := player.global_position.x > start + 0.5 and player.global_position.x < 2.2
	var asset_ok := has_node("SurveyBeacon") and ResourceLoader.exists("res://assets/survey_beacon.glb")
	var release_ok := not OS.is_debug_build() and OS.has_feature("windows") and OS.has_feature("template")
	var image_ok := true
	if graphical:
		var index := args.find("--release-window")
		await RenderingServer.frame_post_draw
		image_ok = index + 1 < args.size() and get_viewport().get_texture().get_image().save_png(args[index + 1]) == OK
	print("RELEASE_SMOKE grounded=", grounded, " blocked=", blocked, " asset=", asset_ok, " release=", release_ok, " graphical=", graphical, " image_ok=", image_ok)
	get_tree().quit(0 if grounded and blocked and asset_ok and release_ok and image_ok else 1)
