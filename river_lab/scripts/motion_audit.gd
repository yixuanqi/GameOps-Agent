extends RefCounted
# Actual imported sword vertices, CPU skinning, conservative skeleton proxies.
# This is a diagnostic guard, not an exact triangle intersection solver.
const CANDIDATES:Array[String]=["1H_Melee_Attack_Chop","1H_Melee_Attack_Slice_Diagonal","1H_Melee_Attack_Slice_Horizontal","1H_Melee_Attack_Stab"]
var sk:Skeleton3D
var anim:AnimationPlayer
var sword:Array[Dictionary]=[]
var gear:Array[MeshInstance3D]=[]
var attachment_log:Array[Dictionary]=[]
var indices:Dictionary={}
var result:Dictionary={}
var selected:Array[String]=[]
var live_severe:int=0
var live_frames:int=0
var live_min:float=999.0
var live_rows:Array[Dictionary]=[]
func setup(model:Node3D,skeleton:Skeleton3D,animation:AnimationPlayer)->bool:
	sk=skeleton;anim=animation
	for name:String in ["hips","chest","head","root","hand.r","hand.l","lowerarm.r","lowerarm.l","upperleg.r","upperleg.l","lowerleg.r","lowerleg.l","foot.r","foot.l"]:
		var index:=sk.find_bone(name)
		if index<0:
			push_error("Motion audit missing bone "+name);return false
		indices[name]=index
	for n:Node in model.find_children("*","MeshInstance3D",true,false):
		var mesh:=n as MeshInstance3D
		var path:=str(mesh.get_path()).to_lower()
		if not "riverequipment" in path:continue
		gear.append(mesh)
		if not "riverequipmentsword" in path:continue
		if mesh.mesh==null:continue
		var attachment:BoneAttachment3D=null
		var cursor:Node=mesh.get_parent()
		while cursor!=null and cursor!=model:
			if cursor is BoneAttachment3D:
				attachment=cursor as BoneAttachment3D;break
			cursor=cursor.get_parent()
		var attach_index:int=-1
		var attach_relative:=Transform3D.IDENTITY
		if attachment!=null:
			attach_index=attachment.bone_idx
			if attach_index<0:attach_index=sk.find_bone(attachment.bone_name)
			attach_relative=attachment.global_transform.affine_inverse()*mesh.global_transform
		attachment_log.append({"mesh":str(mesh.get_path()),"skin":mesh.skin!=null,"attachment_index":attach_index,"attachment_bone":sk.get_bone_name(attach_index) if attach_index>=0 else "none","mesh_aabb":str(mesh.get_aabb()),"mesh_transform":str(mesh.global_transform)})
		for surface in range(mesh.mesh.get_surface_count()):
			var a:Array=mesh.mesh.surface_get_arrays(surface)
			var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var used:Dictionary={}
			if a[Mesh.ARRAY_INDEX]!=null:
				for i:int in a[Mesh.ARRAY_INDEX]:used[i]=true
			else:
				for i in range(verts.size()):used[i]=true
			var ids:Array=used.keys();ids.sort()
			var step:int=maxi(1,ceili(float(ids.size())/180.0))
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES]!=null else PackedInt32Array()
			var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS]!=null else PackedFloat32Array()
			var influence:int=bones.size()/maxi(verts.size(),1)
			for k in range(0,ids.size(),step):
				var i:int=ids[k]
				var binds:Array[Dictionary]=[]
				if mesh.skin!=null and influence>0:
					for b in range(influence):
						var j:int=i*influence+b
						if weights[j]<=0.0001:continue
						var bind:int=bones[j]
						if bind<0 or bind>=mesh.skin.get_bind_count():continue
						var bone:int=sk.find_bone(str(mesh.skin.get_bind_name(bind)))
						if bone<0:bone=mesh.skin.get_bind_bone(bind)
						if bone<0 or bone>=sk.get_bone_count():continue
						binds.append({"bone":bone,"weight":weights[j],"point":mesh.skin.get_bind_pose(bind)*verts[i]})
				sword.append({"mesh":mesh,"vertex":verts[i],"binds":binds,"attachment":attach_index,"relative":attach_relative})
	print("MOTION_GEOMETRY ",JSON.stringify(attachment_log))
	if sword.size()<12 or gear.size()!=1:
		push_error("Actual equipment audit geometry unavailable sword="+str(sword.size())+" gear="+str(gear.size()));return false
	result["geometry_samples"]=sword.size();result["equipment_meshes"]=gear.size();result["attachments"]=attachment_log
	return true
func pos(name:String)->Vector3:
	return sk.global_transform*sk.get_bone_global_pose(int(indices[name])).origin
func point(p:Dictionary,poses:Array[Transform3D])->Vector3:
	var weights:Array=p["binds"]
	if weights.is_empty():
		var ai:int=p["attachment"]
		if ai>=0:
			var rel:Transform3D=p["relative"]
			return sk.global_transform*poses[ai]*rel*Vector3(p["vertex"])
		var mesh:MeshInstance3D=p["mesh"]
		return mesh.global_transform*Vector3(p["vertex"])
	var local:=Vector3.ZERO
	var w:float=0.0
	for b:Dictionary in weights:
		var weight:float=b["weight"]
		local+=(poses[int(b["bone"])]*Vector3(b["point"]))*weight
		w+=weight
	return sk.global_transform*(local/maxf(w,0.0001))
func distance_segment(p:Vector3,a:Vector3,b:Vector3)->float:
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p,a,b))
func measure()->Dictionary:
	sk.force_update_all_bone_transforms()
	var poses:Array[Transform3D]=[]
	for i in range(sk.get_bone_count()):poses.append(sk.get_bone_global_pose(i))
	var hip:=pos("hips");var chest:=pos("chest");var head:=pos("head")
	var up:Vector3=(head-chest).normalized()
	var head_center:=head+up*0.12
	var low:float=999.0
	var part:String=""
	var bounds:=AABB()
	var first:bool=true
	for p:Dictionary in sword:
		var v:=point(p,poses)
		if first:bounds=AABB(v,Vector3.ZERO);first=false
		else:bounds=bounds.expand(v)
		var torso:=distance_segment(v,hip,chest)-0.135
		var skull:=v.distance_to(head_center)-0.175
		var leg_l:=distance_segment(v,pos("upperleg.l"),pos("foot.l"))-0.070
		var leg_r:=distance_segment(v,pos("upperleg.r"),pos("foot.r"))-0.070
		var d:=minf(minf(torso,skull),minf(leg_l,leg_r))
		if d<low:
			low=d
			part="torso" if d==torso else ("head" if d==skull else "leg")
	var hand_clear:float=999.0
	for name:String in ["hand.l","hand.r","lowerarm.l","lowerarm.r"]:
		hand_clear=minf(hand_clear,distance_segment(pos(name),hip,chest)-0.135)
	return {"sword_clearance_m":low,"part":part,"hand_torso_clearance_m":hand_clear,"sword_extent_m":bounds.size.length(),"sword_center":bounds.get_center()}
func scan()->bool:
	var candidates:Array[Dictionary]=[]
	for clip:String in CANDIDATES:
		if not anim.has_animation(clip):continue
		anim.stop();sk.reset_bone_poses()
		anim.play(clip,0.0);anim.advance(0.0)
		var duration:float=anim.get_animation(clip).length
		var count:int=ceili(duration*60.0)+1
		var bad:int=0;var minimum:float=999.0;var worst_t:float=0.0;var body_risk:int=0
		var first_center:=Vector3.ZERO;var movement:float=0.0
		var min_extent:float=999.0;var max_extent:float=0.0
		var samples:Array[Dictionary]=[]
		for i in range(count):
			var t:float=minf(duration-0.0001,float(i)/60.0)
			anim.seek(t,true)
			anim.advance(0.0)
			var m:=measure()
			var clear:float=m["sword_clearance_m"]
			var center:Vector3=m["sword_center"]
			if i==0:first_center=center
			movement=maxf(movement,center.distance_to(first_center))
			min_extent=minf(min_extent,float(m["sword_extent_m"]));max_extent=maxf(max_extent,float(m["sword_extent_m"]))
			if clear< -0.035:bad+=1
			if float(m["hand_torso_clearance_m"])< -0.025:body_risk+=1
			if clear<minimum:minimum=clear;worst_t=t
			samples.append({"t":t,"sword_clearance_m":clear,"part":m["part"],"hand_torso_clearance_m":m["hand_torso_clearance_m"]})
		var row:Dictionary={"clip":clip,"duration_s":duration,"samples":count,"severe_frames":bad,"min_clearance_m":minimum,"worst_time_s":worst_t,"hand_proxy_alert_frames":body_risk,"sword_motion_m":movement,"min_extent_m":min_extent,"max_extent_m":max_extent,"timeline":samples}
		candidates.append(row)
		print("MOTION_CANDIDATE ",clip," samples=",count," severe=",bad," min_clearance=",minimum," hand_alerts=",body_risk," motion=",movement," extent=",min_extent,"..",max_extent)
	candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		if int(a["severe_frames"])!=int(b["severe_frames"]):return int(a["severe_frames"])<int(b["severe_frames"])
		return float(a["min_clearance_m"])>float(b["min_clearance_m"]))
	if candidates.size()<2:return false
	for i in range(2):
		var row:Dictionary=candidates[i]
		selected.append(str(row["clip"]))
		if float(row["sword_motion_m"])<0.08 or float(row["min_extent_m"])<0.12 or float(row["max_extent_m"])>2.0:
			push_error("Invalid motion audit geometry "+str(row["clip"]));return false
	result["candidates"]=candidates;result["selected"]=selected
	result["proxy_admitted"]=int(candidates[0]["severe_frames"])==0 and int(candidates[1]["severe_frames"])==0
	result["limitations"]="Sampled sword vertices vs conservative skeleton volumes; hand alerts diagnostic; no exact mesh intersection or shield contact certification."
	print("MOTION_SELECTION ",selected," admitted=",result["proxy_admitted"])
	anim.stop();sk.reset_bone_poses()
	return true
func set_equipped(enabled:bool)->void:
	for mesh:MeshInstance3D in gear:mesh.visible=enabled
func equipped()->bool:
	for mesh:MeshInstance3D in gear:
		if mesh.visible:return true
	return false
func live(clip:String,t:float)->void:
	var m:=measure()
	var c:float=m["sword_clearance_m"]
	live_frames+=1
	live_min=minf(live_min,c)
	if c< -0.035:live_severe+=1
	live_rows.append({"clip":clip,"state_time":t,"clearance":c,"part":m["part"]})
func report()->Dictionary:
	result["live_frames"]=live_frames;result["live_severe_frames"]=live_severe;result["live_min_clearance_m"]=live_min;result["live_timeline"]=live_rows
	return result
