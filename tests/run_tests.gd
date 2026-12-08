extends SceneTree
var failed: int = 0
var count: int = 0
func _initialize() -> void:
	call_deferred("run")
func check(condition: bool, message: String) -> void:
	count += 1
	if not condition:
		failed += 1
	print("TEST ", "PASS" if condition else "FAIL", " ", message)
func frames(n: int) -> void:
	for i in range(n):
		await physics_frame
func run() -> void:
	var packed := load("res://scenes/cli_lab.tscn") as PackedScene
	check(packed != null, "scene loads")
	if packed == null:
		finish()
		return
	var lab := packed.instantiate()
	root.add_child(lab)
	var p := lab.get_node("Player") as CharacterBody3D
	check(p != null, "player instantiated")
	if p == null:
		finish()
		return
	check(load("res://scenes/floor_material.tres") is Material, "material loads")
	check(load("res://assets/survey_beacon.glb") is PackedScene and lab.has_node("SurveyBeacon"), "GLB imported and instantiated")
	check(InputMap.has_action("move_right") and InputMap.has_action("move_forward"), "input map")
	await frames(90)
	check(p.is_on_floor() and absf(p.global_position.y - 0.8) < 0.2, "ground collision")
	var start := p.global_position.x
	Input.action_press("move_right")
	await frames(20)
	check(p.global_position.x > start + 0.5, "input moves body")
	await frames(100)
	Input.action_release("move_right")
	check(p.global_position.x < 2.2 and p.global_position.x > 1.8, "wall blocks body")
	var stopped := p.global_position
	await frames(20)
	check(p.global_position.distance_to(stopped) < 0.1, "release stops movement")
	if "--force-red" in OS.get_cmdline_user_args():
		check(false, "intentional failure checks nonzero exit")
	lab.queue_free()
	finish()
func finish() -> void:
	print("TEST_SUMMARY total=", count, " failed=", failed)
	quit(0 if failed == 0 and count >= 9 else 1)
