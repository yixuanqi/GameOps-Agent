extends SceneTree
# Actual generated River Lab map and imported tree instances; fixture places the
# actor at legal test points to isolate the camera, not a manual-input claim.
const Playable=preload("res://scripts/river_playable.gd")
var world:Playable
var checks:Dictionary={}
var cases:Array[Dictionary]=[]
var capture_dir:String=""
func _initialize()->void:
	call_deferred("run")
func snap(name:String)->void:
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	var error:=root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")
	if error!=OK:push_error("Camera capture failed "+name);quit(3)
func reset_view(p:Vector3,yaw_value:float)->void:
	world.hero.global_position=p
	world.hero.force_update_transform()
	var rig:=world.orbit_camera
	rig.eye_initialized=false;rig.view_initialized=false;rig.aim_mode=false;rig.aim_blend=0
	rig.distance=-1.0;rig.recovery=0.0;rig.avoid_shift=Vector2.ZERO
	rig.yaw=yaw_value;rig.pitch=.10
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var ci:=args.find("--camera-map-captures")
	if ci>=0 and ci+1<args.size():capture_dir=args[ci+1]
	world=load("res://scenes/river_playable.tscn").instantiate() as Playable
	root.add_child(world);world.set_physics_process(false)
	await physics_frame;await physics_frame
	if not world.scene_ok:quit(2);return
	var rig:=world.orbit_camera
	var space:=world.get_world_3d().direct_space_state
	checks["authored_tree_registry"]=rig.tree_bodies.size()>=10 and rig.foliage.size()>rig.tree_bodies.size()
	var used:Dictionary={}
	for body:StaticBody3D in rig.tree_bodies:
		if cases.size()>=3:break
		if used.has(body.get_instance_id()):continue
		for i:int in range(8):
			var yaw_value:float=TAU*float(i)/8.0
			var radial:=Vector3(sin(yaw_value),0,cos(yaw_value))
			var point:=body.global_position-radial*1.65
			point.y=world.surface_y(point.x,point.z)+.86
			var anchor:=point+Vector3.UP*.45
			var wanted:=anchor+(radial*cos(.10)+Vector3.UP*sin(.10))*7.4
			if not rig.clear_lens(point) or not rig.clear_lens(wanted):continue
			var old:=space.cast_motion(rig.query(anchor,wanted-anchor,true))
			var hard:=space.cast_motion(rig.query(anchor,wanted-anchor,false))
			var ray:=PhysicsRayQueryParameters3D.create(anchor,wanted,2,[world.hero.get_rid()])
			var hit:=space.intersect_ray(ray)
			if old.size()<2 or hard.size()<2 or old[0]>.55 or hard[0]<.98 or hit.is_empty() or hit["collider"]!=body:continue
			var prop:Node3D=rig.tree_by_rid[body.get_rid()]
			cases.append({"body":body,"prop":prop,"point":point,"yaw":yaw_value,"old_distance":float(old[0])*7.4})
			used[body.get_instance_id()]=true;break
	checks["reproduced_real_tree_zoom"]=cases.size()==3
	var results:Array[Dictionary]=[]
	var clear_count:int=0
	var fade_count:int=0
	for index:int in range(cases.size()):
		var c:Dictionary=cases[index]
		var body:StaticBody3D=c["body"]
		var prop:Node3D=c["prop"]
		reset_view(c["point"],c["yaw"])
		await physics_frame;await physics_frame
		for k:int in range(45):rig.update(1.0/60.0,false);await physics_frame
		var recovered:float=rig.distance
		var coverage:float=0
		var surfaces:int=0
		for rec:Dictionary in rig.foliage:
			if rec["prop"]==prop:
				coverage=maxf(coverage,float(rec["coverage"]));surfaces+=1
		var solid:bool=body.collision_layer==2 and not rig.clear_lens(body.global_position)
		if recovered>6.9 and rig.clear_lens(world.camera.global_position) and solid:clear_count+=1
		if coverage<.22 and surfaces>0:fade_count+=1
		if index==0:await snap("01-real-tree-occluded")
		var unsafe_before:=rig.unsafe_samples
		var collisions:int=0
		for k:int in range(120):
			rig.yaw=float(c["yaw"])+TAU*float(k)/120.0
			rig.update(1.0/60.0,false)
			if not rig.clear_lens(world.camera.global_position):collisions+=1
			if index==0 and k==60:await snap("02-real-tree-orbit")
			await physics_frame
		results.append({"old_radial_distance_m":c["old_distance"],"new_radial_distance_m":recovered,"surface_count":surfaces,"whole_tree_coverage":coverage,"solid":solid,"orbit_collisions":collisions,"unsafe_delta":rig.unsafe_samples-unsafe_before})
	checks["no_tree_boom_collapse"]=cases.size()==3 and clear_count==3
	checks["whole_authored_tree_fades"]=cases.size()==3 and fade_count==3
	checks["actual_orbit_safe"]=cases.size()==3
	for row:Dictionary in results:
		checks["actual_orbit_safe"]=bool(checks["actual_orbit_safe"]) and row["orbit_collisions"]==0 and row["unsafe_delta"]==0
	var ok:bool=true
	for key:String in checks:
		ok=ok and bool(checks[key]);print("MAP_CAMERA_GATE ",key," ",checks[key])
	print("CAMERA_MAP_V092 ","PASS" if ok else "FAIL"," ",JSON.stringify({"checks":checks,"cases":results,"camera":rig.report()}))
	quit(0 if ok else 1)
