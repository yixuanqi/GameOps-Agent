extends "res://scripts/river_actor.gd"
# Same verified locomotion/rig; combat owns HP, windup/hit/recovery and death.
const Melee=preload("res://scripts/melee_rules.gd")
var fighter_id:String="hero"
var max_hp:int=100
var hp:int=100
var damage:int=34
var hit_count:int=0
var hits_received:int=0
var swing_id:int=0
var swing_hit:Dictionary={}
var attack_cooldown:float=0.0
var recovery_length:float=0.0
var reaction_clip:String="Hit_A"
var death_clip:String="Death_A"
var death_finished:bool=false
var nameplate:Label3D
var attack_events:Array[Dictionary]=[]
func configure(id:String,health:int,amount:int,tint:Color)->bool:
	fighter_id=id;max_hp=health;hp=health;damage=amount
	for name:String in ["Hit_A","Hit_B","Death_A","Death_B"]:
		if not anim.has_animation(name):push_error("Missing combat clip "+name);return false
		anim.get_animation(name).loop_mode=Animation.LOOP_NONE
	if fighter_id!="hero":
		collision_layer=4;collision_mask=7
		for n:Node in model.find_children("*","MeshInstance3D",true,false):
			var mi:=n as MeshInstance3D
			var path:=str(mi.get_path()).to_lower()
			if not ("knight_helmet" in path or "knight_body" in path or "knight_arm" in path or "knight_leg" in path or "knight_cape" in path):continue
			for surface:int in range(mi.mesh.get_surface_count()):
				var original:=mi.get_active_material(surface) as StandardMaterial3D
				if original==null:continue
				var derived:=original.duplicate() as StandardMaterial3D
				derived.albedo_color=original.albedo_color*tint
				mi.set_surface_override_material(surface,derived)
		nameplate=Label3D.new();nameplate.position=Vector3(0,1.20,0);nameplate.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		nameplate.font_size=44;nameplate.pixel_size=0.006;nameplate.outline_size=8;nameplate.modulate=Color("#fff1cf");nameplate.no_depth_test=false
		add_child(nameplate);refresh_nameplate()
	else:collision_mask=7
	return true
func refresh_nameplate()->void:
	if not is_instance_valid(nameplate):return
	nameplate.visible=hp>0
	nameplate.text=("RIVER GUARD" if fighter_id=="guard_a" else "FAR GUARD")+"  "+str(hp)+"/"+str(max_hp)
func alive()->bool:return hp>0
func face(target:Vector3)->void:
	if state!="land":return
	var d:=Vector2(target.x-position.x,target.z-position.z)
	if d.length()>0.001:
		land_direction=d.normalized()
		visual.rotation.y=atan2(d.x,d.y)
func begin_attack()->void:
	if attack_cooldown>0.0 or hp<=0:return
	super.begin_attack()
	swing_id+=1;swing_hit.clear()
	attack_cooldown=1.88 if fighter_id!="hero" else 0.12
	attack_events.append({"swing":swing_id,"clip":active_clip,"start_s":sim_time})
func take_damage(amount:int,source:String)->Dictionary:
	if hp<=0:return {}
	var before:=hp
	hp=maxi(0,hp-amount);hits_received+=1
	velocity=Vector3.ZERO
	active_clip=""
	if hp==0:
		transition("dead");play_clip(death_clip,0.07)
		recovery_length=anim.get_animation(death_clip).length
		collision_layer=0;collision_mask=1
		death_finished=false
	else:
		transition("hurt");state_time=0.0;reaction_clip="Hit_A" if hits_received%2==1 else "Hit_B"
		play_clip(reaction_clip,0.06)
		recovery_length=anim.get_animation(reaction_clip).length
	refresh_nameplate()
	return {"before":before,"after":hp,"damage":before-hp,"from":source,"reaction":active_clip}
func advance(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	attack_cooldown=maxf(0,attack_cooldown-delta)
	if state=="hurt" or state=="dead":
		sim_time+=delta;state_time+=delta
		velocity.x=0;velocity.z=0
		velocity.y=0 if is_on_floor() else velocity.y-11.0*delta
		move_and_slide()
		if not death_finished:anim.advance(delta)
		skeleton.force_update_all_bone_transforms()
		if state=="hurt" and state_time>=recovery_length:
			transition("land");play_clip("Idle",0.10)
		elif state=="dead" and state_time>=recovery_length:
			death_finished=true
		return
	super.advance(delta,axis,attack,jump)
func normalized_attack_time()->float:
	if not state.begins_with("attack"):return -1
	var length:float=attack_durations[0 if state=="attack_a" else 1]
	return clampf(state_time/maxf(length,0.001),0.0,1.0)
func forward_vector()->Vector3:
	return visual.global_transform.basis.z.normalized()
func sword_target_gap(target:Vector3)->float:
	# Diagnostic actual weapon vertices vs target torso capsule; damage uses the documented gameplay cone.
	var poses:Array[Transform3D]=[]
	skeleton.force_update_all_bone_transforms()
	for i in range(skeleton.get_bone_count()):poses.append(skeleton.get_bone_global_pose(i))
	var low:float=999.0
	for v:Dictionary in audit.sword:
		var p:=audit.point(v,poses)
		var q:=Geometry3D.get_closest_point_to_segment(p,target+Vector3.DOWN*.45,target+Vector3.UP*.42)
		low=minf(low,p.distance_to(q)-0.28)
	return low
