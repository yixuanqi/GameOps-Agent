extends CharacterBody3D
# Shared controller: both replay and real manual input use the same methods.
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
const CLIPS:Array[String]=["Idle","Running_A","Walking_A","Unarmed_Melee_Attack_Punch_A","Unarmed_Melee_Attack_Punch_B","Jump_Full_Long","Jump_Land","River_Swim_Authored"]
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
	for name:String in CLIPS:
		if not anim.has_animation(name):
			push_error("Missing real clip "+name)
			return false
	for name:String in ["Idle","Running_A","Walking_A","River_Swim_Authored"]:
		anim.get_animation(name).loop_mode=Animation.LOOP_LINEAR
	for name:String in ["Unarmed_Melee_Attack_Punch_A","Unarmed_Melee_Attack_Punch_B","Jump_Full_Long","Jump_Land"]:
		anim.get_animation(name).loop_mode=Animation.LOOP_NONE
	attack_durations=[anim.get_animation(CLIPS[3]).length,anim.get_animation(CLIPS[4]).length]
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
	play_clip("Unarmed_Melee_Attack_Punch_A" if a else "Unarmed_Melee_Attack_Punch_B",0.07)
func begin_jump(axis:Vector2)->void:
	if axis.length()>0.1:land_direction=axis.normalized()
	jump_base=position.y
	jump_peak=0.0
	velocity.y=4.65
	velocity.x=land_direction.x*5.15;velocity.z=land_direction.y*5.15
	transition("jump")
	play_clip("Jump_Full_Long",0.06)
func begin_swim()->void:
	entered_water=true;water_contact=true
	swim_start=position
	transition("swim")
	anim.stop()
	skeleton.reset_bone_poses()
	active_clip=""
	play_clip("River_Swim_Authored",0.0)
	# Actual animation rotates the eight arm/leg bones. Body pitch is separate.
	swim_reference.clear()
	for i in range(skeleton.get_bone_count()):swim_reference.append(skeleton.get_bone_pose_rotation(i))
	velocity.y=0.0
func advance(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	if not ready_ok:return
	state_time+=delta
	var dir:=axis.limit_length(1.0)
	var wet:bool=bool(world.call("water_overlaps",self))
	var floor_y:float=float(world.call("surface_y",position.x,position.z))
	if state!="swim" and wet and position.y<=WATER_Y+0.35 and floor_y< -0.55 and velocity.y<=0.0:
		begin_swim()
	if state=="swim":
		if dir.length()>0.05:
			land_direction=dir.normalized()
			visual.rotation.y=lerp_angle(visual.rotation.y,atan2(dir.x,dir.y),minf(1.0,delta*8.0))
		velocity.x=dir.x*2.35;velocity.z=dir.y*2.35
		# Buoyancy target is at the surface; on the ramp allow the capsule to rise
		# naturally rather than teleporting out of the water.
		var target:=maxf(WATER_Y-0.08,floor_y+HALF+0.025)
		velocity.y=clampf((target-position.y)*8.0,-2.5,3.2)
		move_and_slide()
		visual.rotation.x=lerpf(visual.rotation.x,1.31,minf(1.0,delta*7.0))
		swim_distance=maxf(swim_distance,Vector2(position.x-swim_start.x,position.z-swim_start.z).length())
		for i in range(skeleton.get_bone_count()):
			swim_bone_motion=maxf(swim_bone_motion,1.0-absf(skeleton.get_bone_pose_rotation(i).dot(swim_reference[i])))
		if not bool(world.call("water_overlaps",self)) and float(world.call("surface_y",position.x,position.z))> -0.25:
			exited_water=true;transition("land");play_clip("Walking_A",0.15)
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
	if attack and is_on_floor():begin_attack();return
	if jump and is_on_floor():begin_jump(dir);return
	if dir.length()>0.05:
		land_direction=dir.normalized()
		visual.rotation.y=lerp_angle(visual.rotation.y,atan2(dir.x,dir.y),minf(1.0,delta*11.0))
	velocity.x=dir.x*3.8;velocity.z=dir.y*3.8
	velocity.y=0.0 if is_on_floor() else velocity.y-11.0*delta
	move_and_slide()
	play_clip("Running_A" if dir.length()>0.12 else "Idle")
