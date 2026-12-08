extends SceneTree
const Profile=preload("res://character_system/rig_profile.gd")
const Library=preload("res://character_system/semantic_animation_library.gd")
const Layer=preload("res://scripts/aim_animation_layer.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var source=Profile.kaykit()
	var library=Library.new()
	var clip:=Animation.new()
	clip.length=1.0
	for semantic:String in Profile.LEGS:
		var index:=clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(index,NodePath("Source:"+str(source.bone_names[semantic])))
		clip.rotation_track_insert_key(index,0.0,Quaternion.IDENTITY)
		clip.rotation_track_insert_key(index,0.5,Quaternion(Vector3.RIGHT,.5))
		clip.rotation_track_insert_key(index,1.0,Quaternion.IDENTITY)
	var ok:bool=true
	for direction:String in ["forward","backward","left","right"]:
		ok=library.register("locomotion.aim."+direction,clip,source.bone_names,Profile.LEGS) and ok
	for prefix:String in ["A_","B_"]:
		var rig:=Skeleton3D.new()
		root.add_child(rig)
		var target=Profile.new()
		for semantic:String in Profile.LEGS:
			var name:=prefix+semantic
			rig.add_bone(name)
			target.bone_names[semantic]=name
		rig.add_bone("Untouched")
		var layer=Layer.new()
		if not layer.setup_external(rig,target,library):
			push_error("semantic binding failed")
			quit(1);return
		layer.apply(.15,Vector2(0,1))
		ok=ok and absf(rig.get_bone_pose_rotation(0).dot(Quaternion.IDENTITY))<.999
		ok=ok and rig.get_bone_pose_rotation(6).is_equal_approx(Quaternion.IDENTITY)
		rig.free()
	var incomplete=Profile.new()
	var empty_rig:=Skeleton3D.new()
	ok=ok and incomplete.resolve(empty_rig,Profile.LEGS).is_empty()
	empty_rig.free()
	print("V094_SEMANTIC_BINDING ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)
