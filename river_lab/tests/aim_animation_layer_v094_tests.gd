extends SceneTree
const Layer=preload("res://scripts/aim_animation_layer.gd")
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var model:Node3D=load("res://assets/Knight_River.glb").instantiate()
	root.add_child(model)
	var rig:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
	var player:AnimationPlayer=model.find_children("*","AnimationPlayer",true,false)[0]
	var layer=Layer.new()
	print("V094_SOURCE_CLIPS ",player.get_animation_list())
	var mapping:Dictionary={}
	for arg:String in OS.get_cmdline_user_args():
		var parts:=arg.split("=",true,1)
		if parts.size()==2 and parts[0] in ["forward","backward","left","right"]:
			mapping[parts[0]]=parts[1]
	if not layer.setup(rig,player,mapping):
		push_error("V094 BLOCKED: four admitted authored clips required")
		quit(2);return
	player.play("River_Bow_Aim");player.advance(0);player.seek(.45,true)
	var upper:Dictionary={}
	for i:int in range(rig.get_bone_count()):
		if not rig.get_bone_name(i) in layer.NAMES:
			upper[i]=rig.get_bone_pose_rotation(i)
	var ok:=true
	# Real imports: rebind failure must disable the prior mapping.
	var incomplete:=mapping.duplicate()
	incomplete.erase("left")
	var accepted:=layer.setup(rig,player,incomplete)
	ok=not accepted and layer.clips.is_empty()
	print("V094_INVALID_REBIND ", "PASS" if ok else "FAIL")
	if not layer.setup(rig,player,mapping):
		push_error("V094 could not restore valid mapping");quit(2);return
	for dir:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		layer.reset()
		var before:Quaternion=rig.get_bone_pose_rotation(rig.find_bone("upperleg.l"))
		var motion:float=0.0
		for frame:int in range(90):
			player.seek(.45,true)
			layer.apply(1.0/60.0,dir.normalized()*1.1)
			var q:=rig.get_bone_pose_rotation(rig.find_bone("upperleg.l"))
			motion=maxf(motion,1.0-absf(q.dot(before)))
			for i:int in upper:
				ok=ok and absf(rig.get_bone_pose_rotation(i).dot(upper[i]))>.9999
		ok=ok and motion>.002
		print("V094_DIRECTION ",dir," motion=",motion)
	print("V094_LAYER ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
