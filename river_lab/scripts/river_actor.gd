extends CharacterBody3D
# Shared controller: both replay and real manual input use the same methods.
const Water=preload("res://scripts/river_water_profile.gd")
const Audit=preload("res://scripts/motion_audit.gd")
const SwimAudit=preload("res://scripts/swim_pose_audit.gd")
const HALF:float=0.85
const WATER_Y:float=0.0
var world:Node3D
var visual:Node3D
var model:Node3D
var skeleton:Skeleton3D
var anim:AnimationPlayer
var shape_node:CollisionShape3D
var state:String="land"
var state_time:float=0.0
var active_clip:String=""
var attack_count:int=0
var attack_start:Vector3
var attack_drift:float=0.0
var jump_peak:float=0.0
var jump_base:float=0.0
var entered_water:bool=false
var water_contact:bool=false
var swim_start:Vector3
var swim_distance:float=0.0
var exited_water:bool=false
var swim_bone_motion:float=0.0
var swim_reference:Array[Quaternion]=[]
var land_direction:Vector2=Vector2.RIGHT
var input_events_seen:int=0
var ready_ok:bool=false
var attack_durations:Array[float]=[]
var audit:=Audit.new()
var attack_clips:Array[String]=[]
var shallow_frames:int=0
var dry_swim_frames:int=0
var max_dry_swim_frames:int=0
var swim_entries:int=0
var swim_exits:int=0
var wade_seen:bool=false
var depth_m:float=0.0
var support_gap:float=0.0
var forward_depth:float=0.0
var shore_trace:Array[Dictionary]=[]
var sim_time:float=0.0
var max_wade_pitch:float=0.0
var motion_ready:bool=false
var swim_audit:=SwimAudit.new()
var shore_exit_latched:bool=false
var shore_exit_count:int=0
var shore_exit_start_pitch:float=0.0
var shore_hazard_frames:int=0
var shore_dry_geometry_frames:int=0
var shore_pose:Dictionary={}
var legacy_shore:bool=false
var legacy_swim:bool=false
var last_depth_m:float=0.0
var exit_reason:String=""
var max_exit_dry_fraction:float=0.0
const CLIPS:Array[String]=["Idle","Running_A","Walking_A","1H_Melee_Attack_Chop","1H_Melee_Attack_Slice_Horizontal","Jump_Full_Long","Jump_Land","River_Swim_Authored"]
func mesh_bounds(n:Node3D)->AABB:
	var found:bool=false
	var result:=AABB()
	for item:Node in n.find_children("*","MeshInstance3D",true,false):
		var mi:=item as MeshInstance3D
		if mi.mesh==null:continue
		var a:AABB=mi.global_transform*mi.get_aabb()
		result=result.merge(a) if found else a
		found=true
	return result
func setup(scene:Node3D,packed:PackedScene,start:Vector3)->bool:
	world=scene
	position=start
	floor_snap_length=0.45
	floor_max_angle=deg_to_rad(55.0)
	collision_layer=1
	collision_mask=3
	shape_node=CollisionShape3D.new()
	var shape:=CapsuleShape3D.new()
	shape.radius=0.32;shape.height=1.7;shape_node.shape=shape;add_child(shape_node)
	visual=Node3D.new();visual.name="Visual";add_child(visual)
	model=packed.instantiate() as Node3D
	visual.add_child(model)
	var bounds:=mesh_bounds(model)
	if bounds.size.y<=0.01:return false
	model.scale=Vector3.ONE*(1.70/bounds.size.y)
	bounds=mesh_bounds(model)
	model.position+=Vector3(global_position.x-bounds.get_center().x,global_position.y-HALF-bounds.position.y,global_position.z-bounds.get_center().z)
	var skeletons:=model.find_children("*","Skeleton3D",true,false)
	var players:=model.find_children("*","AnimationPlayer",true,false)
	if skeletons.is_empty() or players.is_empty():return false
	skeleton=skeletons[0] as Skeleton3D;anim=players[0] as AnimationPlayer
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	legacy_shore="--legacy-shore" in OS.get_cmdline_user_args()
	legacy_swim="--legacy-swim" in OS.get_cmdline_user_args()
	for name:String in CLIPS:
		if not anim.has_animation(name):
			push_error("Missing real clip "+name)
			return false
	for name:String in ["Idle","Running_A","Walking_A","River_Swim_Authored","River_Swim_Legacy"]:
		anim.get_animation(name).loop_mode=Animation.LOOP_LINEAR
	for name:String in ["1H_Melee_Attack_Chop","1H_Melee_Attack_Slice_Horizontal","Jump_Full_Long","Jump_Land"]:
		anim.get_animation(name).loop_mode=Animation.LOOP_NONE
	if not audit.setup(model,skeleton,anim) or not audit.scan():return false
	if not swim_audit.setup(model,skeleton,anim) or not swim_audit.scan_all():
		push_error("Swim pose admission failed "+JSON.stringify(swim_audit.scan_result));return false
	attack_clips.assign(audit.selected)
	attack_durations=[anim.get_animation(attack_clips[0]).length,anim.get_animation(attack_clips[1]).length]
	for name:String in attack_clips:anim.get_animation(name).loop_mode=Animation.LOOP_NONE
	motion_ready=true
	active_clip=""
	play_clip("Idle")
	ready_ok=true
	print("RIVER_RIG bones=",skeleton.get_bone_count()," attacks=",attack_durations," swim_length=",anim.get_animation("River_Swim_Authored").length," swim_tracks=",anim.get_animation("River_Swim_Authored").get_track_count())
	return true
func _input(event:InputEvent)->void:
	if event is InputEventKey and event.pressed and not event.echo:input_events_seen+=1
func play_clip(name:String,blend:float=0.10)->void:
	if active_clip==name:return
	active_clip=name
	anim.play(name,blend)
func transition(next:String)->void:
	if next==state:return
	print("RIVER_STATE ",state," -> ",next," at ",position)
	state=next;state_time=0.0
func begin_attack()->void:
	attack_count+=1
	attack_start=position
	var a:bool=attack_count%2==1
	transition("attack_a" if a else "attack_b")
	play_clip(attack_clips[0 if a else 1],0.07)
func begin_jump(axis:Vector2)->void:
	if axis.length()>0.1:land_direction=axis.normalized()
	jump_base=position.y
	jump_peak=0.0
	velocity.y=4.65
	velocity.x=land_direction.x*5.15;velocity.z=land_direction.y*5.15
	transition("jump")
	play_clip("Jump_Full_Long",0.06)
func begin_swim()->void:
	entered_water=true;water_contact=true;swim_entries+=1;shallow_frames=0
	audit.set_equipped(false)
	swim_start=position
	transition("swim")
	anim.stop()
	skeleton.reset_bone_poses()
	active_clip=""
	play_clip("River_Swim_Legacy" if legacy_swim else "River_Swim_Authored",0.0)
	anim.advance(0.0)
	shore_exit_latched=false
	# Actual animation rotates the eight arm/leg bones. Body pitch is separate.
	swim_reference.clear()
	for i in range(skeleton.get_bone_count()):swim_reference.append(skeleton.get_bone_pose_rotation(i))
	velocity.y=0.0
func read_water()->void:
	depth_m=Water.depth(position.x,position.z)
	var forward:=position+Vector3(land_direction.x,0,land_direction.y)*0.40
	forward_depth=Water.depth(forward.x,forward.z)
	# Physical support from actual terrain collider (not Area3D), separate from depth model.
	var ray:=PhysicsRayQueryParameters3D.create(position+Vector3.UP*0.3,position-Vector3.UP*4.8,1,[get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	support_gap=position.y-HALF-Water.surface(position.x,position.z)
	if not hit.is_empty():support_gap=position.y-HALF-Vector3(hit["position"]).y
func immersion(name:String)->Dictionary:
	var p:Vector3=audit.pos(name)
	var d:float=Water.depth(p.x,p.z)
	return {"depth":d,"below_surface":d>0.01 and p.y<Water.WATER_Y,"water_delta":p.y-Water.WATER_Y}
func record_frame()->void:
	read_water()
	if state=="swim" and depth_m<=Water.DRY_DEPTH:dry_swim_frames+=1
	else:dry_swim_frames=0
	max_dry_swim_frames=maxi(max_dry_swim_frames,dry_swim_frames)
	if state=="wade":
		wade_seen=true
		max_wade_pitch=maxf(max_wade_pitch,absf(visual.rotation.x))
	if shore_trace.size()<3600 and (state=="swim" or state=="shore_exit" or state=="wade" or entered_water):
		shore_trace.append({"t":sim_time,"state":state,"clip":active_clip,"x":position.x,"y":position.y,"z":position.z,"depth":depth_m,"forward_depth":forward_depth,"support_gap":support_gap,"area":bool(world.call("water_overlaps",self)),"grounded":is_on_floor(),"pitch":visual.rotation.x,"gear_visible":audit.equipped(),"feet":[immersion("foot.l"),immersion("foot.r")],"hips":immersion("hips"),"chest":immersion("chest"),"head":immersion("head"),"geometry":shore_pose.duplicate(true),"exit_reason":exit_reason,"exit_latched":shore_exit_latched})
func shore_approach(dir:Vector2)->bool:
	# Geometry outside the root: use actual posed helmet/torso, and anticipate
	# 32cm of motion toward shallower water. No trigger from moving parallel.
	shore_pose=swim_audit.shore_probe(dir)
	var head:Dictionary=shore_pose["head"];var torso:Dictionary=shore_pose["torso"]
	var toward:bool=dir.length()>0.05 and Water.depth(position.x+dir.x*0.55,position.z+dir.y*0.55)<depth_m-0.025
	var contact:bool=float(head["min_ground_gap"])<0.11 and float(head["minimum_depth"])<0.85
	var actual:bool=float(head["minimum_depth"])<0.32 or float(torso["minimum_depth"])<0.20
	var predicted:bool=toward and (float(head["predicted_depth"])<0.48 or float(torso["predicted_depth"])<0.30)
	return actual or predicted or contact
func begin_shore_exit(reason:String)->void:
	swim_exits+=1;shore_exit_count+=1;shore_exit_latched=true
	exit_reason=reason
	shore_exit_start_pitch=visual.rotation.x
	transition("shore_exit")
	# Stop the stroke immediately; no swim clip allowed on the bank.
	# Blend the pose to upright in 0.16s at reduced horizontal speed.
	active_clip=""
	play_clip("Walking_A",0.12)
	audit.set_equipped(false)
	velocity.y=0.0
func leave_swim(next:String)->void:
	swim_exits+=1
	transition(next)
	visual.rotation.x=0.0
	anim.stop()
	skeleton.reset_bone_poses()
	active_clip=""
	play_clip("Walking_A",0.0)
	audit.set_equipped(false)
	velocity.y=0.0
	if next=="land":
		exited_water=true;audit.set_equipped(true)
func advance(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	if not ready_ok:return
	sim_time+=delta;state_time+=delta
	_advance_state(delta,axis,attack,jump)
	anim.advance(delta)
	skeleton.force_update_all_bone_transforms()
	read_water()
	if state=="swim":
		var dir:=axis.limit_length(1.0)
		var hazard:=shore_approach(dir)
		if hazard and not legacy_shore:
			begin_shore_exit("posed_geometry_after_move")
			anim.advance(0.0)
		elif hazard:shore_hazard_frames+=1
		if state=="swim":
			if float(shore_pose["head"]["dry_fraction"])>0.0 or float(shore_pose["torso"]["dry_fraction"])>0.0:
				shore_dry_geometry_frames+=1
			swim_audit.live(sim_time)
			for i in range(skeleton.get_bone_count()):
				swim_bone_motion=maxf(swim_bone_motion,1.0-absf(skeleton.get_bone_pose_rotation(i).dot(swim_reference[i])))
	elif state=="shore_exit":
		shore_pose=swim_audit.shore_probe(axis.limit_length(1.0))
		max_exit_dry_fraction=maxf(max_exit_dry_fraction,maxf(float(shore_pose["head"]["dry_fraction"]),float(shore_pose["torso"]["dry_fraction"])))
	else:
		if entered_water:shore_pose=swim_audit.shore_probe(axis.limit_length(1.0))
	if state.begins_with("attack"):audit.live(active_clip,state_time)
	record_frame()
# Extension seams preserve the approved V0.4 default motion and shoreline behavior.
func land_move_speed()->float:
	return 3.8
func update_land_pose(dir:Vector2)->void:
	play_clip(("Walking_A" if state=="wade" else "Running_A") if dir.length()>0.12 else "Idle",0.06)
func swim_move_speed(_dir:Vector2)->float:
	return 2.35
func swim_target_height(floor_y:float, _dir:Vector2)->float:
	return maxf(WATER_Y-0.015,floor_y+HALF+0.025)
func update_swim_pose(delta:float,_dir:Vector2)->void:
	visual.rotation.x=lerpf(visual.rotation.x,1.36,minf(1.0,delta*8.5))
func _advance_state(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	var dir:=axis.limit_length(1.0)
	read_water()
	var wet:bool=bool(world.call("water_overlaps",self))
	if state=="swim":
		if not legacy_shore and shore_approach(dir):begin_shore_exit("posed_geometry_before_move")
	if state=="swim":
		if depth_m<=Water.EXIT_DEPTH or (depth_m<0.94 and forward_depth<=0.40 and support_gap<=0.22):shallow_frames+=1
		else:shallow_frames=0
		var next:=Water.state_for("swim",depth_m,forward_depth,support_gap,position.y,velocity.y,wet,shallow_frames)
		if next!="swim":
			if legacy_shore:leave_swim(next)
			else:begin_shore_exit("root_depth_guard")
	elif state!="shore_exit" and not state.begins_with("attack"):
		var next:=Water.state_for(state,depth_m,forward_depth,support_gap,position.y,velocity.y,wet,0)
		if next=="swim":
			var deeper:bool=dir.length()>0.05 and Water.depth(position.x+dir.x*0.55,position.z+dir.y*0.55)>depth_m+0.14
			if not shore_exit_latched or deeper:begin_swim()
		elif state!="jump":
			if next=="wade" and depth_m>Water.DRY_DEPTH and (is_on_floor() or position.y<=Water.WATER_Y+HALF+0.06):
				transition("wade");audit.set_equipped(false)
			elif next=="land" and state=="wade" and support_gap<=0.22:
				transition("land");audit.set_equipped(true);shore_exit_latched=false
				if entered_water:exited_water=true
	if state=="swim":
		if dir.length()>0.05:
			land_direction=dir.normalized()
			visual.rotation.y=lerp_angle(visual.rotation.y,atan2(dir.x,dir.y),minf(1.0,delta*8.0))
		var swim_speed:=swim_move_speed(dir)
		velocity.x=dir.x*swim_speed;velocity.z=dir.y*swim_speed
		var floor_y:float=Water.surface(position.x,position.z)
		var target:=swim_target_height(floor_y,dir)
		velocity.y=clampf((target-position.y)*8.0,-2.5,3.2)
		move_and_slide()
		update_swim_pose(delta,dir)
		swim_distance=maxf(swim_distance,Vector2(position.x-swim_start.x,position.z-swim_start.z).length())
		
		# Re-evaluate AFTER movement as well: no stale stroke on a dry bank.
		read_water()
		if depth_m<=0.30:
			if legacy_shore:leave_swim("land" if depth_m<=Water.DRY_DEPTH and support_gap<=0.20 else "wade")
			else:begin_shore_exit("post_move_depth_guard")
		return
	if state=="shore_exit":
		var t:=clampf(state_time/0.16,0.0,1.0)
		visual.rotation.x=lerpf(shore_exit_start_pitch,0.0,smoothstep(0.0,1.0,t))
		velocity.x=dir.x*1.15;velocity.z=dir.y*1.15
		var target:=maxf(WATER_Y-0.015,Water.surface(position.x,position.z)+HALF+0.025)
		velocity.y=clampf((target-position.y)*8.0,-2.5,3.2)
		move_and_slide()
		if t>=1.0:
			visual.rotation.x=0.0;transition("wade")
		return
	visual.rotation.x=lerpf(visual.rotation.x,0.0,minf(1.0,delta*10.0))
	if state.begins_with("attack"):
		velocity.x=0;velocity.z=0
		velocity.y=0.0 if is_on_floor() else velocity.y-11.0*delta
		move_and_slide()
		attack_drift=maxf(attack_drift,Vector2(position.x-attack_start.x,position.z-attack_start.z).length())
		var duration:float=attack_durations[0 if state=="attack_a" else 1]
		if state_time>=duration+0.02:transition("land");play_clip("Idle")
		return
	if state=="jump":
		velocity.y-=11.0*delta
		velocity.x=land_direction.x*5.15;velocity.z=land_direction.y*5.15
		move_and_slide()
		jump_peak=maxf(jump_peak,position.y-jump_base)
		if is_on_floor() and state_time>0.15:transition("land");play_clip("Jump_Land",0.05)
		return
	if attack and is_on_floor() and state=="land":begin_attack();return
	if jump and is_on_floor() and state=="land":begin_jump(dir);return
	if dir.length()>0.05:
		land_direction=dir.normalized()
		visual.rotation.y=lerp_angle(visual.rotation.y,atan2(dir.x,dir.y),minf(1.0,delta*11.0))
	var speed:float=2.65 if state=="wade" else land_move_speed()
	velocity.x=dir.x*speed;velocity.z=dir.y*speed
	velocity.y=0.0 if is_on_floor() else velocity.y-11.0*delta
	move_and_slide()
	update_land_pose(dir)
