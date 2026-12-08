extends RefCounted
# Sample imported rotation tracks only. Existing AnimationPlayer owns the bow
# pose; this layer owns only the six leg joints, before any corrective IK.
# No synthetic walk fallback: missing directional assets block admission.
var rig:Skeleton3D
var clips:Dictionary={}
var tracks:Dictionary={}
var phase:float=0.0
var weight:float=0.0
var blend_direction:=Vector2.ZERO
const NAMES:Array[String]=["upperleg.l","lowerleg.l","foot.l","upperleg.r","lowerleg.r","foot.r"]
func setup(skeleton:Skeleton3D,player:AnimationPlayer,mapping:Dictionary)->bool:
	rig=skeleton
	for direction:String in ["forward","backward","left","right"]:
		if not mapping.has(direction) or not player.has_animation(mapping[direction]):
			push_warning("V094 missing authored direction: "+direction)
			return false
		var clip:Animation=player.get_animation(mapping[direction])
		if clip.length<=0:return false
		var indices:Dictionary={}
		for i:int in range(clip.get_track_count()):
			if clip.track_get_type(i)!=Animation.TYPE_ROTATION_3D:continue
			var path:NodePath=clip.track_get_path(i)
			if path.get_subname_count()!=1:continue
			var name:String=path.get_subname(0)
			if name in NAMES and clip.track_get_key_count(i)>0:
				indices[rig.find_bone(name)]=i
		if indices.size()!=NAMES.size() or indices.has(-1):return false
		clips[direction]=clip
		tracks[direction]=indices
	return true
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
	var a:Animation=clips[z]
	var b:Animation=clips[x]
	for name:String in NAMES:
		var bone:=rig.find_bone(name)
		var qa:Quaternion=a.rotation_track_interpolate(tracks[z][bone],phase*a.length)
		var qb:Quaternion=b.rotation_track_interpolate(tracks[x][bone],phase*b.length)
		var authored:=qa.slerp(qb,mix)
		rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(authored,weight))
	rig.force_update_all_bone_transforms()
