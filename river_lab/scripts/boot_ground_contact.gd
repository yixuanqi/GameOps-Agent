extends RefCounted
# Actual CPU-skinned indexed leg/boot vertices. The lowest neutral vertices
# define the contact patch. No assumption about the character capsule height.
var sk:Skeleton3D
var actor:CharacterBody3D
var terrain:Node3D
var groups:Array[Array]=[[],[]]
var sole_offsets:Array[Array]=[[],[]]
var neutral_basis:Array[Quaternion]=[]
var foot_indices:Array[int]=[]
var counts:Array[int]=[0,0]
const BAND:float=.022
const MARGIN:float=.006
func setup(body:CharacterBody3D,rig:Skeleton3D,visual:Node3D)->bool:
	actor=body;sk=rig;terrain=actor.get("world")
	sk.force_update_all_bone_transforms()
	var poses:=bone_poses()
	for side:int in range(2):
		var suffix:String="l" if side==0 else "r"
		var foot:=sk.find_bone("foot."+suffix)
		if foot<0 or sk.find_bone("toes."+suffix)<0:return false
		foot_indices.append(foot)
		var token:String="knight_legleft" if side==0 else "knight_legright"
		for node:Node in visual.find_children("*","MeshInstance3D",true,false):
			var mesh:=node as MeshInstance3D
			if not token in str(mesh.name).to_lower() or mesh.skin==null or mesh.mesh==null:continue
			for k:int in range(mesh.mesh.get_surface_count()):
				var arr:Array=mesh.mesh.surface_get_arrays(k)
				var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
				var indices:PackedInt32Array=arr[Mesh.ARRAY_BONES]
				var weights:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
				var influence:int=indices.size()/maxi(verts.size(),1)
				var used:Dictionary={}
				if arr[Mesh.ARRAY_INDEX]!=null:
					for i:int in arr[Mesh.ARRAY_INDEX]:used[i]=true
				else:
					for i:int in range(verts.size()):used[i]=true
				for i:int in used:
					var bindings:Array[Dictionary]=[]
					for j:int in range(influence):
						var off:int=i*influence+j
						var weight:float=weights[off]
						if weight<.0001:continue
						var bind:int=indices[off]
						if bind<0 or bind>=mesh.skin.get_bind_count():continue
						var bone:=sk.find_bone(str(mesh.skin.get_bind_name(bind)))
						if bone<0:bone=mesh.skin.get_bind_bone(bind)
						if bone<0 or bone>=poses.size():continue
						bindings.append({"bone":bone,"point":mesh.skin.get_bind_pose(bind)*verts[i],"weight":weight})
					if not bindings.is_empty():groups[side].append({"binds":bindings})
		counts[side]=groups[side].size()
		if counts[side]<30:return false
		var transform:Transform3D=sk.global_transform*poses[foot]
		var inv:=transform.affine_inverse()
		var low:float=999.0
		var points:Array[Vector3]=[]
		for item:Dictionary in groups[side]:
			var pt:=world_point(item,poses)
			points.append(pt);low=minf(low,pt.y)
		for pt:Vector3 in points:
			if pt.y-low<=BAND:sole_offsets[side].append(inv*pt)
		if sole_offsets[side].size()<4:return false
		neutral_basis.append(poses[foot].basis.orthonormalized().get_rotation_quaternion())
	print("SOLE_GEOMETRY ",JSON.stringify({"leg_vertices":counts,"sole_vertices":[sole_offsets[0].size(),sole_offsets[1].size()]}))
	return true
func bone_poses()->Array[Transform3D]:
	var p:Array[Transform3D]=[]
	for i:int in range(sk.get_bone_count()):p.append(sk.get_bone_global_pose(i))
	return p
func world_point(item:Dictionary,p:Array[Transform3D])->Vector3:
	var local:=Vector3.ZERO;var sum:float=0.0
	for b:Dictionary in item["binds"]:
		var w:float=b["weight"]
		local+=(p[int(b["bone"])]*Vector3(b["point"]))*w;sum+=w
	return sk.to_global(local/maxf(sum,.0001))
func height(x:float,z:float)->float:
	return float(terrain.call("surface_y",x,z))
func surface_normal(x:float,z:float)->Vector3:
	var e:float=.08
	var dx:float=(height(x+e,z)-height(x-e,z))/(2*e)
	var dz:float=(height(x,z+e)-height(x,z-e))/(2*e)
	var n:=Vector3(-dx,1,-dz).normalized()
	var angle:=Vector3.UP.angle_to(n)
	if angle>deg_to_rad(38.0):
		n=Vector3.UP.slerp(n,deg_to_rad(38.0)/angle).normalized()
	return n
func world_basis(index:int,p:Vector3)->Basis:
	var tilt:=Basis(Quaternion(Vector3.UP,surface_normal(p.x,p.z)))
	return tilt*sk.global_basis*Basis(neutral_basis[index])
func grounded_target(index:int,p:Vector3)->Vector3:
	var b:=world_basis(index,p)
	var y:float=-999.0
	for local:Vector3 in sole_offsets[index]:
		var off:=b*local
		y=maxf(y,height(p.x+off.x,p.z+off.z)-off.y)
	return Vector3(p.x,y+MARGIN,p.z)
func target_pose_rotation(index:int,p:Vector3)->Quaternion:
	return (sk.global_basis.inverse()*world_basis(index,p)).orthonormalized().get_rotation_quaternion()
func minimum_gap(index:int,poses:Array[Transform3D])->float:
	var low:float=999.0
	for item:Dictionary in groups[index]:
		var p:=world_point(item,poses)
		low=minf(low,p.y-height(p.x,p.z))
	return low
func world_clearance(index:int,p:Vector3)->float:
	return grounded_target(index,p).y-height(p.x,p.z)
func report()->Dictionary:
	return {"actual_leg_vertices":counts,"sole_patch_vertices":[sole_offsets[0].size(),sole_offsets[1].size()]}
