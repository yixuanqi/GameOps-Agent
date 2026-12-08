extends SceneTree
## Run against the exported PCK or the imported river_lab project.
const SCENE = "res://scenes/flour_morning.tscn"
const EPS = 0.002
var faults: Array[String] = []
var triangles: Array = []
var mill: Node3D
var wall: MeshInstance3D
var base: MeshInstance3D
var axle: MeshInstance3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	change_scene_to_file(SCENE)
	await scene_changed
	await physics_frame
	await physics_frame
	mill = current_scene.find_child("OldWatermill",true,false)
	if mill == null:
		push_error("Missing mill"); quit(2); return
	for child in mill.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			if child.mesh.size.is_equal_approx(Vector3(3.2,2.25,3.1)): wall = child
			if child.mesh.size.is_equal_approx(Vector3(3.35,.39,3.22)): base = child
	if wall == null or base == null:
		push_error("Identify the revised wall and foundation before accepting it"); quit(2); return
	for part in current_scene.wheel.get_children():
		if part is MeshInstance3D and part.mesh is BoxMesh and is_equal_approx(part.mesh.size.y,.32) and is_equal_approx(part.mesh.size.z,.32):
			axle = part
	if axle == null:
		push_error("Missing wooden axle"); quit(2); return
	if "--duplicate-wall" in OS.get_cmdline_user_args():
		var extra := wall.duplicate() as MeshInstance3D
		extra.name = "NegativeControlDuplicate"
		mill.add_child(extra)
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("#ac574f")
		extra.material_override = paint
	var region := AABB(mill.to_global(Vector3(-1.73,.12,-.5)),Vector3(.21,.60,1.0))
	for child in current_scene.find_children("*","MeshInstance3D",true,false):
		var m := child as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null: continue
		if not (m.global_transform*m.get_aabb()).intersects(region): continue
		var faces := m.mesh.get_faces()
		for i in range(0,faces.size(),3):
			triangles.append([m,m.to_global(faces[i]),m.to_global(faces[i+1]),m.to_global(faces[i+2])])
	for z: float in [-.44,-.22,.03,.24,.46]:
		for y: float in [.16,.27,.325,.345,.41,.60]:
			probe(y,z)
	if "--picture" in OS.get_cmdline_user_args():
		var cam := Camera3D.new()
		current_scene.add_child(cam)
		cam.global_position = mill.to_global(Vector3(-3.6,1.35,-1.85))
		cam.look_at(mill.to_global(Vector3(-1.62,.50,0)))
		cam.make_current()
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var error := root.get_texture().get_image().save_png(OS.get_environment("MILL_SEAM_PNG"))
		if error != OK: faults.append("capture failed")
	print("MILL_SEAM samples=30 failures=",faults.size()," origin=",mill.global_position)
	for message in faults: print(message)
	quit(0 if faults.is_empty() else 1)

func probe(y:float,z:float) -> void:
	var start := mill.to_global(Vector3(-1.735,y,z))
	var end := mill.to_global(Vector3(-1.525,y,z))
	# Each mesh contributes distinct depths. Two triangles sharing an edge on
	# one face represent one surface; coincident skins on two nodes remain two.
	var layers: Dictionary = {}
	for tri in triangles:
		var hit = Geometry3D.segment_intersects_triangle(start,end,tri[1],tri[2],tri[3])
		if hit != null:
			var depths: Array = layers.get(tri[0],[])
			var x := mill.to_local(hit).x
			if not depths.any(func(v): return absf(v-x)<.0001): depths.append(x)
			layers[tri[0]] = depths
	var under_cap := y < .335
	var expected := 2 if under_cap else 1
	var local_axle := axle.to_local(start)
	var in_bearing := absf(local_axle.y)<.16 and absf(local_axle.z)<.16
	if in_bearing: expected += 1
	var ok := layers.size()==expected and at_depth(layers,wall,-1.60)
	if in_bearing:
		ok = ok and at_depth(layers,axle,-1.56) and absf(axle.to_global(Vector3.LEFT*axle.mesh.size.x*.5).x-5.87)<=EPS
	if under_cap: ok = ok and at_depth(layers,base,-1.675)
	# The visual plinth-to-wall lap permits a 75 mm ledge only in its
	# declared height band. The same hard wall supports movement/camera rays.
	var q := PhysicsRayQueryParameters3D.create(start,end,2)
	var solid := mill.get_world_3d().direct_space_state.intersect_ray(q)
	ok = ok and not solid.is_empty() and absf(mill.to_local(solid.position).x+1.60)<=EPS
	if not ok:
		var owners: Array[String] = []
		for m in layers: owners.append("%s %s" % [m.get_path(),layers[m]])
		faults.append("world=%s layers=%s hard=%s" % [start,owners,solid.get("position","missing")])

func at_depth(layers:Dictionary,node:Node,expected:float) -> bool:
	var depths: Array = layers.get(node,[])
	return depths.size()==1 and absf(float(depths[0])-expected)<=EPS
