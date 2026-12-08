extends Node3D
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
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
