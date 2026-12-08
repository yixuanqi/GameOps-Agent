extends RefCounted
# Rig-aware sampling of actual imported, posed geometry. Core-volume checks are
# conservative diagnostics, not exact triangle-vs-triangle self-intersection.
const Water=preload("res://scripts/river_water_profile.gd")
const SWIM_CLIP:String="River_Swim_Authored"
const OLD_CLIP:String="River_Swim_Legacy"
const HEAD_CORE:float=0.90
var sk:Skeleton3D
var anim:AnimationPlayer
var groups:Dictionary={"head":[],"arms":[],"torso":[]}
var head_idx:int=-1
var inventory:Array[Dictionary]=[]
var scan_result:Dictionary={}
var live_samples:int=0
var live_bad:int=0
var live_min:float=999.0
var live_timeline:Array[Dictionary]=[]
func setup(model:Node3D,skeleton:Skeleton3D,animation:AnimationPlayer)->bool:
	sk=skeleton;anim=animation;head_idx=sk.find_bone("head")
	if head_idx<0:return false
	for n:Node in model.find_children("*","MeshInstance3D",true,false):
		var mesh:=n as MeshInstance3D
		var path:=str(mesh.get_path()).to_lower()
		var group:String=""
		if "knight_helmet" in path or "knight_head" in path:group="head"
		elif "knight_armleft" in path or "knight_armright" in path:group="arms"
		elif "knight_body" in path:group="torso"
		if group=="" or mesh.mesh==null:continue
		var attach:BoneAttachment3D=null
		var cursor:Node=mesh.get_parent()
		while cursor!=null and cursor!=model:
			if cursor is BoneAttachment3D:attach=cursor as BoneAttachment3D;break
			cursor=cursor.get_parent()
		var ai:int=-1
		var rel:=Transform3D.IDENTITY
		if attach!=null:
			ai=attach.bone_idx
			if ai<0:ai=sk.find_bone(attach.bone_name)
			rel=attach.global_transform.affine_inverse()*mesh.global_transform
		var count:int=0;var distal_count:int=0
		for surface in range(mesh.mesh.get_surface_count()):
			var a:Array=mesh.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var used:Dictionary={}
			if a[Mesh.ARRAY_INDEX]!=null:
				for i:int in a[Mesh.ARRAY_INDEX]:used[i]=true
			else:
				for i in range(vertices.size()):used[i]=true
			var ids:Array=used.keys();ids.sort()
			var stride:int=maxi(1,ceili(float(ids.size())/240.0))
			var bones:PackedInt32Array=a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES]!=null else PackedInt32Array()
			var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS]!=null else PackedFloat32Array()
			var influence:int=bones.size()/maxi(vertices.size(),1)
			for k in range(0,ids.size(),stride):
				var i:int=ids[k]
				var binds:Array[Dictionary]=[]
				var distal_weight:float=0.0
				if mesh.skin!=null and influence>0:
					for b in range(influence):
						var j:int=i*influence+b
						if weights[j]<=0.0001:continue
						var bi:int=bones[j]
						if bi<0 or bi>=mesh.skin.get_bind_count():continue
						var bone:int=sk.find_bone(str(mesh.skin.get_bind_name(bi)))
						if bone<0:bone=mesh.skin.get_bind_bone(bi)
						if bone<0 or bone>=sk.get_bone_count():continue
						binds.append({"bone":bone,"weight":weights[j],"point":mesh.skin.get_bind_pose(bi)*vertices[i]})
						var bn:=sk.get_bone_name(bone).to_lower()
						if bn.begins_with("hand.") or bn.begins_with("wrist.") or bn.begins_with("lowerarm."):distal_weight+=weights[j]
				if mesh.skin!=null and binds.is_empty():
					push_error("Pose audit unresolved skin sample "+path);return false
				if mesh.skin==null and ai<0:
					push_error("Pose audit missing rigid bone attachment "+path);return false
				var distal:bool=group=="arms" and distal_weight>=0.50
				groups[group].append({"mesh":mesh,"vertex":vertices[i],"binds":binds,"attachment":ai,"relative":rel,"distal":distal})
				count+=1
				if distal:distal_count+=1
		inventory.append({"path":path,"group":group,"vertices":count,"distal_vertices":distal_count,"skinned":mesh.skin!=null,"attachment":ai})
	print("BODY_GEOMETRY ",JSON.stringify(inventory))
	return groups["head"].size()>=40 and groups["arms"].size()>=40 and groups["torso"].size()>=40
func poses()->Array[Transform3D]:
	sk.force_update_all_bone_transforms()
	var p:Array[Transform3D]=[]
	for i in range(sk.get_bone_count()):p.append(sk.get_bone_global_pose(i))
	return p
func point(v:Dictionary,p:Array[Transform3D])->Vector3:
	var weights:Array=v["binds"]
	if weights.is_empty():
		var ai:int=v["attachment"]
		var rel:Transform3D=v["relative"]
		return sk.global_transform*p[ai]*rel*Vector3(v["vertex"])
	var local:=Vector3.ZERO;var w:float=0.0
	for b:Dictionary in weights:
		var weight:float=b["weight"]
		local+=(p[int(b["bone"])]*Vector3(b["point"]))*weight;w+=weight
	return sk.global_transform*(local/maxf(w,0.0001))
func measure()->Dictionary:
	var p:=poses()
	var inv:Transform3D=(sk.global_transform*p[head_idx]).affine_inverse()
	var box:=AABB();var first:bool=true
	for v:Dictionary in groups["head"]:
		var pt:=inv*point(v,p)
		if first:box=AABB(pt,Vector3.ZERO);first=false
		else:box=box.expand(pt)
	var center:=box.get_center()
	var radius:=box.size*0.5*HEAD_CORE
	if radius.x<0.001 or radius.y<0.001 or radius.z<0.001:return {"valid":false,"penetration_m":999.0}
	var min_ratio:float=999.0;var inside:int=0
	var proximal_ratio:float=999.0;var proximal_inside:int=0;var distal_samples:int=0
	var min_scale:float=minf(radius.x,minf(radius.y,radius.z))*sk.global_transform.basis.get_scale().x
	for v:Dictionary in groups["arms"]:
		var q:Vector3=(inv*point(v,p)-center)/radius
		var ratio:=q.length()
		if bool(v["distal"]):
			distal_samples+=1;min_ratio=minf(min_ratio,ratio)
			if ratio<1.0:inside+=1
		else:
			proximal_ratio=minf(proximal_ratio,ratio)
			if ratio<1.0:proximal_inside+=1
	return {"valid":distal_samples>=40,"core_clearance_m":(min_ratio-1.0)*min_scale,"inside_vertices":inside,"distal_samples":distal_samples,"proximal_clearance_m":(proximal_ratio-1.0)*min_scale,"proximal_inside_vertices":proximal_inside,"head_bounds_local":str(box),"head_core_fraction":HEAD_CORE}
func scan(clip:String)->Dictionary:
	anim.stop();sk.reset_bone_poses();anim.play(clip,0.0);anim.advance(0.0)
	var duration:float=anim.get_animation(clip).length
	var count:int=ceili(duration*120.0)+1
	var bad:int=0;var min_clear:float=999.0;var worst_t:float=0.0
	var proximal_bad:int=0;var proximal_min:float=999.0
	var rows:Array[Dictionary]=[]
	for i in range(count):
		var t:=minf(duration-0.00001,float(i)/120.0)
		anim.seek(t,true);anim.advance(0.0)
		var r:=measure()
		if not bool(r.get("valid",false)):return {"valid":false}
		var clear:float=r["core_clearance_m"]
		if clear<min_clear:min_clear=clear;worst_t=t
		if int(r["inside_vertices"])>0:bad+=1
		if int(r["proximal_inside_vertices"])>0:proximal_bad+=1
		proximal_min=minf(proximal_min,float(r["proximal_clearance_m"]))
		rows.append({"t":t,"clearance_m":clear,"inside_vertices":r["inside_vertices"],"proximal_inside_vertices":r["proximal_inside_vertices"],"proximal_clearance_m":r["proximal_clearance_m"]})
	print("SWIM_POSE_SCAN ",clip," frames=",count," bad=",bad," min=",min_clear," worst_t=",worst_t," proximal_bad=",proximal_bad," proximal_min=",proximal_min)
	return {"valid":true,"clip":clip,"frames":count,"penetration_frames":bad,"min_core_clearance_m":min_clear,"worst_time_s":worst_t,"proximal_alert_frames":proximal_bad,"proximal_min_clearance_m":proximal_min,"timeline":rows}
func scan_all()->bool:
	if not anim.has_animation(OLD_CLIP) or not anim.has_animation(SWIM_CLIP):return false
	var legacy:=scan(OLD_CLIP);var candidate:=scan(SWIM_CLIP)
	scan_result={"legacy":legacy,"candidate":candidate,"inventory":inventory,"method":"actual distal forearm/hand skin vertices (>=50% distal bone weight) vs 90% head+helmet local ellipsoid; upperarm/shoulder reported separately due adjacent armor, not exact triangle intersections"}
	anim.stop();sk.reset_bone_poses()
	return bool(legacy.get("valid",false)) and bool(candidate.get("valid",false)) and int(candidate.get("penetration_frames",1))==0
func shore_probe(direction:Vector2, local_bank:Node3D=null)->Dictionary:
	var p:=poses()
	var shift:=Vector3(direction.x,0,direction.y)*0.32
	var result:Dictionary={}
	for name:String in ["head","torso"]:
		var minimum:float=999.0;var ahead:float=999.0;var min_gap:float=999.0;var dry:int=0
		var n:int=0;var vertices:Array=groups[name]
		var stride:int=maxi(1,ceili(float(vertices.size())/110.0))
		for i in range(0,vertices.size(),stride):
			var pt:=point(vertices[i],p)
			var d:=Water.depth(pt.x,pt.z);var ground:=Water.surface(pt.x,pt.z)
			var predicted := Water.depth(pt.x+shift.x,pt.z+shift.z)
			if local_bank!=null:
				d=local_bank.shoal_depth(pt)
				ground=local_bank.surface_y(pt.x,pt.z)
				predicted=local_bank.shoal_depth(pt+shift)
			minimum=minf(minimum,d)
			ahead=minf(ahead,predicted)
			min_gap=minf(min_gap,pt.y-ground)
			if d<=Water.DRY_DEPTH:dry+=1
			n+=1
		result[name]={"samples":n,"minimum_depth":minimum,"predicted_depth":ahead,"min_ground_gap":min_gap,"dry_fraction":float(dry)/maxi(n,1)}
	return result
func live(t:float)->void:
	var r:=measure()
	var clear:float=r.get("core_clearance_m",-999.0)
	live_samples+=1;live_min=minf(live_min,clear)
	if int(r.get("inside_vertices",1))>0:live_bad+=1
	live_timeline.append({"time":t,"clearance_m":clear,"inside_vertices":r.get("inside_vertices",1)})
func report()->Dictionary:
	scan_result["live_samples"]=live_samples;scan_result["live_penetration_frames"]=live_bad;scan_result["live_min_clearance_m"]=live_min;scan_result["live_timeline"]=live_timeline
	return scan_result
