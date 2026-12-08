extends "res://scripts/combat_fighter.gd"
# Preserve the V0.4 movement/swim implementation; tune only combat.
const Creature=preload("res://scripts/creature_enemy.gd")
const RATE:float=1.20
var input_buffer:float=0.0
var attack_blends:int=0
var clip_durations:Dictionary={}
func tune_combat()->bool:
	var selected:Array[String]=["1H_Melee_Attack_Chop","1H_Melee_Attack_Stab"]
	for c:String in selected:
		var found:bool=false
		for row:Dictionary in audit.result["candidates"]:
			if row["clip"]==c and int(row["severe_frames"])==0:found=true
		if not found or not anim.has_animation(c):push_error("V06 combat clip not admitted "+c);return false
	attack_clips.assign(selected)
	audit.selected.assign(selected);audit.result["selected"]=selected
	attack_durations.clear()
	for c:String in selected:
		var dur:=anim.get_animation(c).length
		anim.get_animation(c).loop_mode=Animation.LOOP_NONE
		clip_durations[c]=dur;attack_durations.append(dur/RATE)
	return true
func play_clip(name:String,blend:float=.10)->void:
	var changed:=active_clip!=name
	super.play_clip(name,maxf(blend,.10) if state.begins_with("attack") else blend)
	if changed:
		anim.speed_scale=RATE if state.begins_with("attack") else 1.0
		if state.begins_with("attack"):attack_blends+=1
func face(target:Vector3)->void:
	if state!="land":return
	var d:=Vector2(target.x-position.x,target.z-position.z)
	if d.length()>.001:
		land_direction=d.normalized()
		visual.rotation.y=lerp_angle(visual.rotation.y,atan2(d.x,d.y),.33)
func advance(delta:float,axis:Vector2,attack:bool,jump:bool)->void:
	# A tap near the end of recovery is not lost; no interruption of swim or hurt.
	if attack and (state=="land" or state.begins_with("attack")):input_buffer=.16
	else:input_buffer=maxf(0,input_buffer-delta)
	var before:=swing_id
	super.advance(delta,axis,input_buffer>0 and state=="land",jump)
	if swing_id!=before:input_buffer=0
func normalized_attack_time()->float:
	if not state.begins_with("attack"):return -1
	if not clip_durations.has(active_clip):return -1
	return clampf(anim.current_animation_position/float(clip_durations[active_clip]),0,1)
func next_attack_range()->float:
	return .96 if attack_count%2==0 else 1.20
func weapon_gap(enemy:Creature)->float:
	var poses:Array[Transform3D]=[]
	skeleton.force_update_all_bone_transforms()
	for i in range(skeleton.get_bone_count()):poses.append(skeleton.get_bone_global_pose(i))
	var low:float=999.0
	for v:Dictionary in audit.sword:
		low=minf(low,enemy.target_gap(audit.point(v,poses)))
	return low
