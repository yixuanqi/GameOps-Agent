extends RefCounted
# Sample imported rotation tracks only. Existing AnimationPlayer owns the bow
# pose; this layer owns only the six leg joints, before any corrective IK.
# No synthetic walk fallback: missing directional assets block admission.
var rig:Skeleton3D
var clips:Dictionary={}
var phase:float=0.0
var weight:float=0.0
var blend_direction:=Vector2.ZERO
const NAMES:Array[String]=["upperleg.l","lowerleg.l","foot.l","upperleg.r","lowerleg.r","foot.r"]
const Profile=preload("res://character_system/rig_profile.gd")
const Library=preload("res://character_system/semantic_animation_library.gd")
var library
var joints:Dictionary={}
func clear_binding()->void:
	rig=null
	clips.clear()
	joints.clear()
	library=null
	reset()
func setup_external(skeleton:Skeleton3D,profile:Resource,external)->bool:
	clear_binding()
	if skeleton==null or profile==null or external==null:return false
	var resolved:Dictionary=profile.resolve(skeleton,Profile.LEGS)
	if resolved.size()!=Profile.LEGS.size():return false
	for direction:String in ["forward","backward","left","right"]:
		if not external.has_action("locomotion.aim."+direction):return false
	for direction:String in ["forward","backward","left","right"]:
		clips[direction]=true
	rig=skeleton
	joints=resolved
	library=external
	return true
# Compatibility bridge for existing imported assets and tests.
func setup(skeleton:Skeleton3D,player:AnimationPlayer,mapping:Dictionary)->bool:
	clear_binding()
	if player==null:return false
	var profile=Profile.kaykit()
	var external=Library.new()
	for direction:String in ["forward","backward","left","right"]:
		if not mapping.has(direction) or not player.has_animation(mapping[direction]):return false
		if not external.register("locomotion.aim."+direction,player.get_animation(mapping[direction]),profile.bone_names,Profile.LEGS):return false
	return setup_external(skeleton,profile,external)
func reset()->void:
	phase=0.0
	weight=0.0
	blend_direction=Vector2.ZERO
func apply(delta:float,local_velocity:Vector2)->void:
	if clips.size()!=4:return
	var speed:=local_velocity.length()
	var desired:=local_velocity.normalized() if speed>.05 else Vector2.ZERO
	blend_direction=blend_direction.move_toward(desired,delta*8.0)
	weight=move_toward(weight,1.0 if speed>.05 else 0.0,delta*8.0)
	if speed>.05:phase=fposmod(phase+delta*speed/.65,1.0)
	if weight<=0.0 or blend_direction.length_squared()<.0001:return
	var x:String="right" if blend_direction.x>=0 else "left"
	var z:String="forward" if blend_direction.y>=0 else "backward"
	var mix:=absf(blend_direction.x)/(absf(blend_direction.x)+absf(blend_direction.y))
	for name:String in Profile.LEGS:
		var bone:int=joints[name]
		var qa:Quaternion=library.sample("locomotion.aim."+z,name,phase)
		var qb:Quaternion=library.sample("locomotion.aim."+x,name,phase)
		var authored:=qa.slerp(qb,mix)
		rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(authored,weight))
	rig.force_update_all_bone_transforms()
