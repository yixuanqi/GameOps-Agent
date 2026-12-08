extends RefCounted
# Independent source Animation resources, indexed by action and semantic bone.
# This binding assumes matching rest axes. A differently oriented source rig
# must first be retargeted offline to the target rest convention.
var actions:Dictionary={}
var source_tracks:Dictionary={}
func register(action:String,clip:Animation,source_names:Dictionary,required:Array[String])->bool:
	if clip==null or clip.length<=0.0 or required.is_empty():return false
	var by_name:Dictionary={}
	for i:int in range(clip.get_track_count()):
		if clip.track_get_type(i)!=Animation.TYPE_ROTATION_3D:continue
		var path:=clip.track_get_path(i)
		if path.get_subname_count()!=1 or clip.track_get_key_count(i)==0:continue
		var name:=str(path.get_subname(0))
		if by_name.has(name):return false
		by_name[name]=i
	var indices:Dictionary={}
	var used:Dictionary={}
	for semantic:String in required:
		var name:=str(source_names.get(semantic,""))
		if not by_name.has(name) or used.has(name):return false
		indices[semantic]=by_name[name]
		used[name]=true
	actions[action]=clip
	source_tracks[action]=indices
	return true
func has_action(action:String)->bool:
	return actions.has(action)
func sample(action:String,semantic:String,phase:float)->Quaternion:
	var clip:Animation=actions[action]
	var index:int=source_tracks[action][semantic]
	return clip.rotation_track_interpolate(index,fposmod(phase,1.0)*clip.length)
