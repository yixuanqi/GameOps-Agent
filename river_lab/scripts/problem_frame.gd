extends CanvasLayer

const ROOT := "user://problem-frames"
var busy := false
var notice := Label.new()
var notice_number := 0

func _ready() -> void:
	layer = 90
	add_child(notice)
	notice.position = Vector2(16, 116)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.add_theme_constant_override("outline_size", 4)
	notice.hide()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode == KEY_F7 and event.pressed and not event.echo:
		if not busy and not get_tree().paused:
			busy = true
			notice.hide()
			RenderingServer.frame_pre_draw.connect(before_draw, CONNECT_ONE_SHOT)

func xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func before_draw() -> void:
	if get_tree().paused:
		busy = false
		return
	var scene = get_parent()
	var camera := get_viewport().get_camera_3d()
	var transform_3d := camera.get_camera_transform()
	var forward := -transform_3d.basis.z
	var hero: Node3D = scene.hero
	var position_3d := hero.global_position
	var rig = scene.orbit_camera
	var id := Crypto.new().generate_random_bytes(12).hex_encode()
	var sha := str(ProjectSettings.get_setting("application/config/river_revision", "unversioned"))
	var state := {
		"id": id, "build_sha": sha, "scene": scene.scene_file_path,
		"process_frame": Engine.get_process_frames(), "physics_tick": Engine.get_physics_frames(),
		"camera": {"position": xyz(transform_3d.origin), "basis_x": xyz(transform_3d.basis.x),
			"basis_y": xyz(transform_3d.basis.y), "basis_z": xyz(transform_3d.basis.z),
			"yaw_rad": atan2(-forward.x, -forward.z), "pitch_rad": asin(clampf(forward.y, -1, 1)),
			"input_yaw_rad": rig.yaw, "input_pitch_rad": rig.aim_pitch if rig.aim_mode else rig.pitch,
			"aim_mode": rig.aim_mode, "distance_to_actor_origin_m": transform_3d.origin.distance_to(position_3d),
			"fov_deg": camera.fov},
		"actor": {"position": xyz(position_3d), "forward": xyz(scene.hero.forward_vector()), "state": scene.hero.state},
		"mill_running": scene.mill_running, "channel_repaired": scene.channel_repaired
	}
	if not scene.guards.is_empty():
		var slime = scene.guards[0]
		state["slime"] = {"hp": slime.hp, "offset_from_actor": xyz(slime.global_position - position_3d)}
	RenderingServer.frame_post_draw.connect(after_draw.bind(id, state), CONNECT_ONE_SHOT)

func after_draw(id: String, state: Dictionary) -> void:
	var image := get_viewport().get_texture().get_image()
	var ok := image != null and not image.is_empty()
	if ok:
		state["image_size"] = [image.get_width(), image.get_height()]
		ok = save_pair(id, state, image)
	busy = false
	notice_number += 1
	var current := notice_number
	notice.text = "Saved in user://problem-frames/" + id if ok else "Could not save problem frame"
	notice.show()
	await get_tree().create_timer(3.5).timeout
	if current == notice_number:
		notice.hide()

func save_pair(id: String, state: Dictionary, image: Image) -> bool:
	var pending := ROOT.path_join("." + id)
	if DirAccess.make_dir_recursive_absolute(pending) != OK:
		return false
	var png := pending.path_join(id + ".png")
	var json := pending.path_join(id + ".json")
	if image.save_png(png) == OK:
		var file := FileAccess.open(json, FileAccess.WRITE)
		if file:
			var contents := JSON.stringify(state, "\t", true, true)
			file.store_string(contents)
			file.flush()
			var written := file.get_error() == OK and file.get_length() == contents.to_utf8_buffer().size()
			file.close()
			if written and DirAccess.rename_absolute(pending, ROOT.path_join(id)) == OK:
				return true
	for path in [png, json]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(pending)
	return false
