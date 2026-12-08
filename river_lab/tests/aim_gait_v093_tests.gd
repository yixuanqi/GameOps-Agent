extends SceneTree
# Actual imported Knight rig, real CharacterBody3D movement on actual terrain.
# Old frozen legs and new gait are evaluated by the same independent foot probes.
const Playable=preload("res://scripts/river_playable.gd")
const DT:float=1.0/60.0
var world:Playable
var capture_dir:String=""
var checks:Dictionary={}
var experimental:bool=false
var results:Array[Dictionary]=[]
func _initialize()->void:
	call_deferred("run")
func flat(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func feet()->Array[Vector3]:
	return [world.hero.audit.pos("foot.l"),world.hero.audit.pos("foot.r")]
func tick(axis:Vector2)->void:
	world.update_camera(DT)
	world.hero.set_view_aim(world.cursor_target(),world.camera_aim_forward())
	world.hero.advance(DT,world.orbit_camera.movement(axis),false,false)
	world.archery.update(DT)
	if is_instance_valid(world.crosshair):
		world.crosshair.visible=world.hero.state=="bow_aim"
		world.crosshair.position=(root.get_visible_rect().size-world.crosshair.size)*.5
	await physics_frame
func snap(name:String)->void:
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	var error:=root.get_texture().get_image().save_png(capture_dir+"/"+name+".png")
	if error!=OK:push_error("gait capture failed "+name);quit(3)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var ci:=args.find("--gait-captures")
	if ci>=0 and ci+1<args.size():capture_dir=args[ci+1]
	experimental="--aim-v094" in args
	world=load("res://scenes/river_playable.tscn").instantiate() as Playable
	root.add_child(world);world.set_physics_process(false)
	await physics_frame;await physics_frame
	if not world.scene_ok:quit(2);return
	for i:int in range(18):
		world.hero.advance(DT,Vector2.ZERO,false,false);await physics_frame
	world.orbit_camera.yaw=0.0
	for i:int in range(24):world.update_camera(DT);await physics_frame
	if not world.hero.begin_bow(world.cursor_target()):
		push_error("Cannot begin aim gait on fixture ground");quit(2);return
	for i:int in range(30):await tick(Vector2.ZERO)
	var gait=world.hero.aim_gait
	var directions:Array[Vector2]=[Vector2(0,-1),Vector2(0,1),Vector2(-1,0),Vector2(1,0)]
	var names:Array[String]=["forward","backward","left","right"]
	var total_distance:float=0
	var total_min_slip:float=0
	var all_dirs:bool=true
	for index:int in range(4):
		var dir:Vector2=directions[index]
		var old_feet:=feet()
		var old_root:Vector3=world.hero.global_position
		var distance:float=0
		var slip:float=0
		var relative_min:Array[float]=[999.0,999.0]
		var relative_max:Array[float]=[-999.0,-999.0]
		var world_direction:Vector2=world.orbit_camera.movement(dir).normalized()
		var lift:float=0
		for i:int in range(44):
			await tick(dir)
			var current:=feet();var root_pos:Vector3=world.hero.global_position
			var root_step:=flat(root_pos-old_root).length()
			var left_step:=flat(current[0]-old_feet[0]).length()
			var right_step:=flat(current[1]-old_feet[1]).length()
			if i>=5:
				distance+=root_step
				slip+=minf(left_step,right_step)
				for side:int in range(2):
					var offset:=flat(current[side]-root_pos).dot(world_direction)
					relative_min[side]=minf(relative_min[side],offset)
					relative_max[side]=maxf(relative_max[side],offset)
					var ground:float=world.surface_y(current[side].x,current[side].z)+gait.ankle_clearances[side]
					lift=maxf(lift,current[side].y-ground)
			old_feet=current;old_root=root_pos
			if i==12 or i==31:await snap(names[index]+"-"+str(i))
		var excursion:float=minf(relative_max[0]-relative_min[0],relative_max[1]-relative_min[1])
		var ratio:float=slip/maxf(distance,.001)
		var ok:bool=distance>.45 and ratio<.75 and excursion>.075 and lift>.055
		results.append({"direction":names[index],"distance_m":distance,"min_foot_slip_ratio":ratio,"both_feet_relative_excursion_m":excursion,"max_lift_m":lift,"pass":ok})
		all_dirs=all_dirs and ok;total_distance+=distance;total_min_slip+=slip
		var stop:=world.hero.global_position
		for i:int in range(48):await tick(Vector2.ZERO)
		results[-1]["stop_drift_m"]=flat(world.hero.global_position-stop).length()
		results[-1]["settled"]=world.hero.aim_layer_v094.weight<=.001 if experimental else not gait.active
		all_dirs=all_dirs and results[-1]["stop_drift_m"]<.025 and bool(results[-1]["settled"])
	var report:Dictionary=gait.report()
	checks["four_directions"]=all_dirs
	if experimental:
		checks["imported_layer_used"]=world.hero.use_aim_v094 and world.hero.aim_v094_animated_ticks>=140
		checks["imported_contact_used"]=report["authored_contact_ticks"]>=140 and report["authored_support_switches"]>=5
		checks["stop_settle"]=results.all(func(row):return row["settled"] and row["stop_drift_m"]<.025)
	else:
		checks["real_steps"]=report["steps_left"]>=4 and report["steps_right"]>=4 and report["moving_frames"]>=140
		checks["support_foot_lock"]=report["stance_samples"]>=120 and report["stance_mean_slip_per_tick_m"]<.014 and total_min_slip/maxf(total_distance,.001)<.65
		checks["stop_settle"]=report["settled_count"]>=4 and not gait.active
	checks["bow_upper_body_preserved"]=world.hero.state=="bow_aim" and world.hero.bow_pose_bad==0 and world.hero.view_arrow_backwards==0 and world.archery.visible_weapon_conflicts==0
	var ok:bool=true
	for key:String in checks:
		ok=ok and bool(checks[key]);print("AIM_GAIT_GATE ",key," ",checks[key])
	print("AIM_GAIT_V093 ","PASS" if ok else "FAIL"," ",JSON.stringify({"v094_preview":experimental,"v094_ticks":world.hero.aim_v094_animated_ticks,"legacy":world.hero.legacy_aim_slide,"checks":checks,"directions":results,"gait":report,"overall_min_foot_slip_ratio":total_min_slip/maxf(total_distance,.001),"bow_pose_bad_frames":world.hero.bow_pose_bad}))
	quit(0 if ok else 1)
