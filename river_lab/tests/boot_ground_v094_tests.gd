extends SceneTree
const Playable=preload("res://scripts/river_playable.gd")
const DT:float=1.0/60.0
var world:Playable
var checks:Dictionary={}
var cases:Array[Dictionary]=[]
var capture_dir:String=""
func _initialize()->void:call_deferred("run")
func tick(axis:Vector2,aiming:bool)->void:
	world.update_camera(DT)
	if aiming:world.hero.set_view_aim(world.cursor_target(),world.camera_aim_forward())
	world.hero.advance(DT,axis,false,false)
	world.archery.update(DT)
	await physics_frame
func probe(row:Dictionary,swing:int)->void:
	var gait=world.hero.aim_gait
	var poses=gait.contact.bone_poses()
	var l:float=gait.contact.minimum_gap(0,poses)
	var r:float=gait.contact.minimum_gap(1,poses)
	var support:float=maxf(l,r) if swing<0 else (r if swing==0 else l)
	row["samples"]+=1
	row["min_gap_m"]=minf(row["min_gap_m"],minf(l,r))
	row["max_support_gap_m"]=maxf(row["max_support_gap_m"],support)
	if minf(l,r)<-.018:row["penetration_frames"]+=1
	if support>.035:row["floating_frames"]+=1
func snap(name:String)->void:
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")!=OK:
		push_error("sole capture failed "+name);quit(3)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var ci:=args.find("--sole-captures")
	if ci>=0 and ci+1<args.size():capture_dir=args[ci+1]
	world=load("res://scenes/river_playable.tscn").instantiate() as Playable
	root.add_child(world);world.set_physics_process(false)
	await physics_frame;await physics_frame
	if not world.scene_ok:quit(2);return
	var gait=world.hero.aim_gait
	var sites:Array[Vector2]=[]
	# Find actual walkable dry slopes with different headings, excluding props.
	var best:float=0
	for z:int in range(-15,16,2):
		for x:int in range(-20,-9,2):
			var p:=Vector2(x,z)
			var h:float=world.surface_y(p.x,p.y)
			var n:Vector3=gait.contact.surface_normal(p.x,p.y)
			var slope:float=rad_to_deg(n.angle_to(Vector3.UP))
			if h<.3 or slope<12.0 or slope>32.0:continue
			var point:=Vector3(p.x,h+.86,p.y)
			var shape:=SphereShape3D.new();shape.radius=.40
			var q:=PhysicsShapeQueryParameters3D.new()
			q.shape=shape;q.transform=Transform3D(Basis.IDENTITY,point);q.collision_mask=2;q.exclude=[world.hero.get_rid()]
			if not world.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():continue
			if sites.is_empty():sites.append(p);best=slope
			elif sites.size()<3 and sites[0].distance_to(p)>3.0 and sites[-1].distance_to(p)>3.0:sites.append(p)
			if sites.size()>=3:break
		if sites.size()>=3:break
	checks["real_slope_sites"]=sites.size()>=3
	var all_ok:bool=true
	for index:int in range(sites.size()):
		var p:=sites[index]
		world.hero.cancel_bow()
		world.hero.state="land";world.hero.state_time=0
		world.hero.velocity=Vector3.ZERO
		world.hero.position=Vector3(p.x,world.surface_y(p.x,p.y)+.92,p.y)
		world.hero.visual.rotation.y=float(index)*1.4
		world.hero.visual.rotation.x=0
		world.hero.aim_gait.reset()
		for i:int in range(24):await tick(Vector2.ZERO,false)
		var row:Dictionary={"site":str(p),"slope_deg":rad_to_deg(gait.contact.surface_normal(p.x,p.y).angle_to(Vector3.UP)),"samples":0,"min_gap_m":999.0,"max_support_gap_m":-999.0,"penetration_frames":0,"floating_frames":0}
		for i:int in range(12):
			await tick(Vector2.ZERO,false);probe(row,-1)
		if not world.hero.begin_bow(world.cursor_target()):
			push_error("cannot aim at dry slope "+str(p));quit(2);return
		for i:int in range(24):
			await tick(Vector2.ZERO,true)
			if i>=12:probe(row,-1)
		var start:=world.hero.global_position
		for dir:Vector2 in [Vector2(1,0),Vector2(-1,0),Vector2(0,1),Vector2(0,-1)]:
			for i:int in range(26):
				await tick(dir,true)
				probe(row,gait.swing if gait.active else -1)
				if i==15:await snap("sole-"+str(index)+"-"+str(dir.x)+"-"+str(dir.y))
			for i:int in range(30):
				await tick(Vector2.ZERO,true);probe(row,gait.swing if gait.active else -1)
		row["root_return_error_m"]=Vector2(world.hero.global_position.x-start.x,world.hero.global_position.z-start.z).length()
		var ok:bool=row["samples"]>180 and row["penetration_frames"]==0 and row["floating_frames"]==0
		row["pass"]=ok;all_ok=all_ok and ok;cases.append(row)
	checks["actual_mesh_contact"]=sites.size()>=3 and all_ok
	checks["actual_boot_geometry"]=gait.contact.counts[0]>=30 and gait.contact.counts[1]>=30
	checks["aim_preserved"]=world.hero.bow_pose_bad==0 and world.hero.view_arrow_backwards==0 and world.archery.visible_weapon_conflicts==0
	var ok:bool=true
	for key:String in checks:
		ok=ok and bool(checks[key]);print("BOOT_GROUND_GATE ",key," ",checks[key])
	print("BOOT_GROUND_V094 ","PASS" if ok else "FAIL"," ",JSON.stringify({"legacy":gait.legacy_sole,"checks":checks,"cases":cases,"gait":gait.report()}))
	quit(0 if ok else 1)
