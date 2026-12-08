extends SceneTree
# Read-only probe. All game and camera input comes from the window driver.
var scene
var stream: FileAccess
var previous := Vector3.INF
var crowns: Array[MeshInstance3D] = []
var tick := 0

func _initialize() -> void:
	call_deferred("start")

func start() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	scene=current_scene
	for child in scene.get_children():
		if child is Node3D and Vector2(child.position.x,child.position.z).distance_to(scene.TREE)<.01:
			for mesh in child.find_children("*","MeshInstance3D",true,false):
				if mesh.mesh is SphereMesh and mesh.scale.x>1:
					crowns.append(mesh)
	stream=FileAccess.open(OS.get_environment("CAMERA_CSV"),FileAccess.WRITE)
	stream.store_line("tick,time,x,z,yaw,pitch,eye_x,eye_y,eye_z,dist,boom,step,hard_los,trunk_los,pear_los,opaque_pear,lens_overlap,transit_blocks,blocked,fade,clearance,grounded")
	physics_frame.connect(sample)

func sample() -> void:
	if not is_instance_valid(scene) or not is_instance_valid(scene.hero): return
	var rig=scene.orbit_camera
	var eye: Vector3=rig.camera.global_position
	var actor: Vector3=scene.hero.global_position
	var anchor := actor+Vector3.UP*.45
	var ray := PhysicsRayQueryParameters3D.create(anchor,eye,3,[scene.hero.get_rid()])
	var hit: Dictionary=scene.get_world_3d().direct_space_state.intersect_ray(ray)
	var tree_hit: bool=not hit.is_empty() and rig.tree_by_rid.has(hit.rid)
	var pear := false
	var opaque := false
	for mesh in crowns:
		var a := mesh.to_local(eye)*2
		var b := mesh.to_local(anchor)*2
		var segment := b-a
		var near := a+segment*clampf(-a.dot(segment)/maxf(.000001,segment.length_squared()),0,1)
		if near.length()<.95:
			pear=true
			var material := mesh.get_active_material(0)
			if not material is ShaderMaterial or float(material.get_shader_parameter("coverage"))>.20:
				opaque=true
	var step := 0. if previous==Vector3.INF else eye.distance_to(previous)
	var direction := Vector3(sin(rig.view_yaw)*cos(rig.view_pitch),sin(rig.view_pitch),cos(rig.view_yaw)*cos(rig.view_pitch))
	var clearance := 7.4
	for i in range(-8,9):
		var motion := direction.rotated(Vector3.UP,i*.09)*7.4
		var result: PackedFloat32Array = scene.get_world_3d().direct_space_state.cast_motion(rig.query(anchor,motion,true))
		clearance = minf(clearance,result[0]*7.4)
	var row := [tick,Time.get_ticks_msec(),actor.x,actor.z,rig.view_yaw,rig.view_pitch,eye.x,eye.y,eye.z,anchor.distance_to(eye),rig.distance,step,int(not hit.is_empty() and not tree_hit),int(tree_hit),int(pear),int(opaque),int(not rig.clear_lens(eye)),rig.hard_transit_blocks,rig.blocked_samples,rig.fade_samples,clearance,int(scene.hero.is_on_floor())]
	stream.store_csv_line(PackedStringArray(row))
	stream.flush()
	previous=eye
	tick+=1
