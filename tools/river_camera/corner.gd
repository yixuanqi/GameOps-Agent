extends SceneTree
var world
var stream: FileAccess
var prev := Vector3.INF
var location: Vector3
var probes: Array[MeshInstance3D] = []
var saved := false
var tree_peak := -1.0
var saving_tree := false
var previous_view := Vector3.ZERO
var obs_dir: String
var forest_camera: FileAccess

func _initialize(): call_deferred("begin")

func begin():
	var moon:=OS.get_environment("CORNER_MODE").begins_with("moon_")
	change_scene_to_file("res://scenes/moon_bridge.tscn" if moon else ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	world=current_scene
	obs_dir=OS.get_environment("CORNER_DIR")
	stream=FileAccess.open(obs_dir+"/trace.csv",FileAccess.WRITE)
	var best:=INF
	var mode:=OS.get_environment("CORNER_MODE")
	var landmark:Vector3=world.guards[0].position
	if mode.contains("woods_control"): landmark=Vector3(-9.90,2,-21.36)
	for body in world.orbit_camera.tree_bodies:
		var d: float=body.position.distance_to(landmark)
		if d<best:best=d;location=body.global_position
	if mode.begins_with("woods_") and "foreground_amount" in world.orbit_camera:
		forest_camera=FileAccess.open(obs_dir+"/detour.csv",FileAccess.WRITE)
	if mode in ["transition_old","transition_new"] or mode.begins_with("woods_"):
		var monitor=load(get_script().resource_path.get_base_dir()+"/continuity.gd").new()
		world.add_child(monitor)
		monitor.setup(world,obs_dir)
	if moon or mode.begins_with("crescent_"):
		var observer=load(get_script().resource_path.get_base_dir()+"/crescent_view.gd").new()
		world.add_child(observer)
		observer.setup(world,obs_dir)
	physics_frame.connect(sample)

func sample():
	var h=world.hero
	var cam: Camera3D=world.orbit_camera.camera
	var viewport_size=cam.get_viewport().get_visible_rect().size
	var a:=cam.project_position(Vector2.ZERO,cam.near)
	var b:=cam.project_position(viewport_size,cam.near)
	var centre:Vector3=(a+b)*.5
	var local:=cam.global_basis.inverse()*(b-a)
	var shape:=BoxShape3D.new()
	shape.size=Vector3(absf(local.x),absf(local.y),.018)
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=shape
	q.transform=Transform3D(cam.global_basis,centre)
	q.margin=.001
	q.collision_mask=3|256
	q.exclude=[h.get_rid()]
	var space:=cam.get_world_3d().direct_space_state
	var hits:=space.intersect_shape(q,1).size()
	var swept:=false
	if prev!=Vector3.INF and prev.distance_to(centre)>.0001:
		# Enclose the near-plane rectangle at every interpolated orientation.
		var envelope:=SphereShape3D.new()
		envelope.radius=shape.size.length()*.5
		q.shape=envelope
		q.transform=Transform3D(Basis.IDENTITY,prev)
		q.motion=centre-prev
		swept=space.cast_motion(q)[0]<.999 or not space.intersect_shape(q,1).is_empty()
	prev=centre
	var head:Vector3=h.audit.pos("head")
	var height:float=absf(cam.unproject_position(head+Vector3.UP*.25).y-cam.unproject_position(h.position+Vector3.DOWN*.85).y)/viewport_size.y
	var facing := -cam.global_basis.z
	var turn_degrees := rad_to_deg(previous_view.angle_to(facing)) if previous_view!=Vector3.ZERO else 0.0
	previous_view=facing
	if OS.get_environment("CORNER_MODE")=="trees" and Vector2(h.position.x-location.x,h.position.z-location.z).length()<4.0 and height>tree_peak+.015 and not saving_tree:
		tree_peak=height
		saving_tree=true
		call_deferred("save_tree_frame")
	stream.store_csv_line(PackedStringArray([Time.get_ticks_msec(),h.state,world.orbit_camera.view_yaw,h.position.x,h.position.z,cam.global_position.distance_to(h.position+Vector3.UP*.45),height,location.x,location.z,hits,int(swept),cam.global_position.x,cam.global_position.y,cam.global_position.z,turn_degrees,world.orbit_camera.yaw]))
	stream.flush()
	if OS.get_environment("CORNER_MODE").begins_with("moon_"):sample_bridge(space)
	if forest_camera:
		forest_camera.store_csv_line(PackedStringArray([Time.get_ticks_msec(),world.orbit_camera.foreground_side,world.orbit_camera.foreground_amount]))
		forest_camera.flush()
	if not saved and FileAccess.file_exists(obs_dir+"/inspect"):
		saved=true
		call_deferred("render_check")

func save_tree_frame():
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(obs_dir+"/tree-low-view.png")
	saving_tree=false

func render_check():
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(obs_dir+"/corner.png")
	if OS.get_environment("CORNER_MODE").begins_with("transition_"): return
	var h=world.hero
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color.MAGENTA
	# Short patches on the actual outgoing strip. They use ordinary depth
	# testing, so an intervening helmet or wall hides them just like the floor.
	var forward:=Vector2(.42,-.91).normalized()
	for ahead:float in [.55,.95,1.35]:
		for side:float in [-.30,0.,.30]:
			var p:=Vector2(h.position.x,h.position.z)+forward*ahead+Vector2(-forward.y,forward.x)*side
			var mi:=MeshInstance3D.new()
			var mesh:=SphereMesh.new()
			mesh.radius=.085
			mesh.height=.05
			mi.mesh=mesh
			mi.material_override=mat
			world.add_child(mi)
			mi.global_position=Vector3(p.x,world.surface_y(p.x,p.y)+.043,p.y)
			probes.append(mi)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(obs_dir+"/depth-tested.png")
	var visible:=0
	var cam:Camera3D=world.orbit_camera.camera
	for mi in probes:
		var view:=cam.get_viewport().get_visible_rect().size
		var pixel:=Vector2i(cam.unproject_position(mi.global_position)*Vector2(img.get_size())/view)
		if not cam.is_position_behind(mi.global_position) and Rect2i(Vector2i.ZERO,img.get_size()).has_point(pixel):
			var col:=img.get_pixelv(pixel)
			if col.r>.65 and col.b>.65 and col.g<.35: visible+=1
		mi.queue_free()
	var result:=FileAccess.open(obs_dir+"/visible.txt",FileAccess.WRITE)
	result.store_line(str(visible))

func sample_bridge(space:PhysicsDirectSpaceState3D)->void:
	var f:=FileAccess.open(obs_dir+"/bridge_state.tmp",FileAccess.WRITE)
	f.store_line(str(world.lowered)+" "+str(world.sealed)+" "+str(world.leaf.has_meta("locked")))
	f.close()
	DirAccess.rename_absolute(obs_dir+"/bridge_state.tmp",obs_dir+"/bridge_state")
	if world.lowered<.005 or world.lowered>.999 or (world.lowered>.25 and world.lowered<.8):
		var label: String="locked" if world.leaf.has_meta("locked") else ("raised" if world.lowered<.005 else "partial")
		var output:=obs_dir+"/"+label+".csv"
		if not FileAccess.file_exists(output):
			var cuts:=FileAccess.open(output,FileAccess.WRITE)
			for i in range(world.LEAF_FIRST,world.LEAF_END):
				for across:float in [-.7,0.,.7]:
					for u:float in [.045,.5,.955]:
						var v:Vector3=world.edge((i+u)/18.,across)
						var ray:=PhysicsRayQueryParameters3D.create(v+Vector3.UP*.35,v-Vector3.UP*.35,1,[world.hero.get_rid()])
						var hit:=space.intersect_ray(ray)
						var deck:bool=not hit.is_empty() and hit.collider.has_meta("mill_dry_deck")
						cuts.store_csv_line([i,u,across,deck])
			cuts.close()
