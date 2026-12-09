extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func top_at(parts: Array, x: float, z: float) -> float:
	var top := -INF
	var start := Vector3(x,3,z)
	var end := Vector3(x,-2,z)
	for part: MeshInstance3D in parts:
		var aabb := part.global_transform * part.get_aabb()
		if x<aabb.position.x or x>aabb.end.x or z<aabb.position.z or z>aabb.end.z: continue
		var faces := part.mesh.get_faces()
		for i in range(0,faces.size(),3):
			var hit = Geometry3D.segment_intersects_triangle(start,end,part.to_global(faces[i]),part.to_global(faces[i+1]),part.to_global(faces[i+2]))
			if hit!=null: top=maxf(top,hit.y)
	return top

func run() -> void:
	change_scene_to_file("res://scenes/flour_morning.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var deck:=current_scene.find_child("MillBridgeDeck",true,false) as StaticBody3D
	var terrain:=current_scene.get_node("FacetedTerrain") as MeshInstance3D
	var boards: Array=[]
	for node in current_scene.get_children():
		if node is MeshInstance3D and node.is_visible_in_tree() and node.mesh is BoxMesh:
			if node.mesh.size.is_equal_approx(Vector3(.35,.18,2.05)) and is_equal_approx(node.position.z,12.0):
				boards.append(node)
	var terrain_body:=terrain.get_child(0) as StaticBody3D
	var missing:=0
	var other:=0
	var exposed:=0
	for x:float in [-6.85,6.50,6.70,6.90]:
		for z:float in [11.25,12.0,12.75]:
			var plank:=top_at(boards,x,z)
			var bank:=top_at([terrain],x,z)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(x,2,z),Vector3(x,-1,z),deck.collision_layer,[terrain_body.get_rid()])
			var hit:=deck.get_world_3d().direct_space_state.intersect_ray(q)
			var hard: bool=hit.get("collider")==deck and absf(hit.position.y-.8)<.002
			print("BRIDGE_SECTION x=",x," z=",z," plank_y=",plank," terrain_y=",bank," deck=",hard)
			if not hard or not is_finite(bank): other+=1
			if not is_finite(plank):
				if x<6.65: other+=1
				else:
					missing+=1
					if bank<.798: exposed+=1
			elif absf(plank-.8)>.002: other+=1
	# Board width across the bridge intentionally overhangs the collider by 25 mm per side.
	var camera:=Camera3D.new()
	current_scene.add_child(camera)
	camera.global_position=Vector3(7.45,1.65,9.80)
	camera.look_at(Vector3(6.65,.80,12.0))
	camera.make_current()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(OS.get_environment("BRIDGE_SIDE_PNG"))!=OK: other+=1
	print("BRIDGE_SECTIONS missing=",missing," exposed=",exposed," other=",other)
	quit(0 if missing==0 and other==0 else 1)
