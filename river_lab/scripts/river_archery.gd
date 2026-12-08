extends Node3D
# Real imported CC0 props and game-projectile collision. No instant hitscan damage.
const BOW_PATH="res://assets/quaternius/bow.glb"
const ARROW_PATH="res://assets/quaternius/arrow.glb"
var hero:CharacterBody3D
var world:Node3D
var bow:Node3D
var nocked:Node3D
var arrow_scene:PackedScene
var arrow_scale:float=1.0
var arrow_center:=Vector3.ZERO
var string_parts:Array[MeshInstance3D]=[]
var string_mat:StandardMaterial3D
var projectiles:Array[Dictionary]=[]
var fired:int=0
var landed:int=0
var hits:int=0
var flight_samples:int=0
var max_travel:float=0
var blocked_shots:int=0
var hit_events:Array[Dictionary]=[]
var string_samples:int=0
var visible_aim_frames:int=0
var visible_weapon_conflicts:int=0
var shot_log:Array[Dictionary]=[]
# Pinned GLB dimensions: 1.06m bow, +90 yaw, white surface endpoints.
const REST_LOCAL:=Vector3(.032,.052,-.005)
const TIP_TOP:=Vector3(0,.4968,-.198)
const TIP_BOTTOM:=Vector3(0,-.4968,-.198)
const ARROW_LENGTH:float=.83
var attached_center:=Vector3.ZERO
var attached_direction:=Vector3.FORWARD
var attached_length:float=.83
var nock_samples:int=0
var max_nock_error:float=0.0
var max_rest_error:float=0.0
var max_grip_error:float=0.0
var max_release_angle:float=0.0
func bounds(root:Node3D)->AABB:
	var result:=AABB();var found:bool=false
	for n:Node in root.find_children("*","MeshInstance3D",true,false):
		var m:=n as MeshInstance3D
		if m.mesh==null:continue
		var b:AABB=m.global_transform*m.get_aabb()
		result=result.merge(b) if found else b;found=true
	return result
func make_arrow()->Node3D:
	var root:=Node3D.new();add_child(root)
	var node:=arrow_scene.instantiate() as Node3D;root.add_child(node)
	node.scale=Vector3.ONE*arrow_scale
	node.position=-arrow_center*arrow_scale
	node.rotation.x=PI*.5
	# Root +Z is the direction of travel, original mesh +Y points to tip.
	node.position=Basis(Vector3.RIGHT,PI*.5)*node.position
	return root
func setup(scene:Node3D,actor:CharacterBody3D)->bool:
	world=scene;hero=actor
	var packed:=load(BOW_PATH) as PackedScene;arrow_scene=load(ARROW_PATH) as PackedScene
	if packed==null or arrow_scene==null:return false
	bow=Node3D.new();bow.name="DrawnWoodenBow";add_child(bow)
	var original:=packed.instantiate() as Node3D;bow.add_child(original)
	var b:=bounds(original)
	if b.size.y<.001:return false
	original.scale=Vector3.ONE*(1.06/b.size.y)
	original.rotation.y=PI*.5
	# Source white string is a separate surface. Keep wood mesh unchanged.
	var hidden:=StandardMaterial3D.new();hidden.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;hidden.albedo_color=Color(1,1,1,0)
	var found_string:bool=false
	for n:Node in original.find_children("*","MeshInstance3D",true,false):
		var m:=n as MeshInstance3D
		for i:int in range(m.mesh.get_surface_count()):
			var material:=m.mesh.surface_get_material(i)
			if material!=null and "white" in material.resource_name.to_lower():
				m.set_surface_override_material(i,hidden);found_string=true
	# Source has precisely three surfaces, final one is documented White.
	if not found_string:
		for n:Node in original.find_children("*","MeshInstance3D",true,false):
			var m:=n as MeshInstance3D
			if m.mesh.get_surface_count()==3:m.set_surface_override_material(2,hidden);found_string=true
	if not found_string:return false
	string_mat=StandardMaterial3D.new();string_mat.albedo_color=Color("#f5e1b5");string_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in range(2):
		var part:=MeshInstance3D.new();var mesh:=CylinderMesh.new();mesh.top_radius=.007;mesh.bottom_radius=.007;mesh.height=1;mesh.radial_segments=6
		part.mesh=mesh;part.material_override=string_mat;add_child(part);part.visible=false;string_parts.append(part)
	var sample:=arrow_scene.instantiate() as Node3D;add_child(sample)
	var box:=bounds(sample)
	if box.size.y<.001:sample.queue_free();return false
	arrow_scale=.83/box.size.y;arrow_center=box.get_center()
	sample.queue_free()
	nocked=make_arrow();nocked.name="NockedArrow"
	bow.visible=false;nocked.visible=false
	return true
func set_segment(part:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var d:=b-a
	if d.length()<.001:part.visible=false;return
	part.visible=true;part.position=(a+b)*.5
	part.basis=Basis(Quaternion(Vector3.UP,d.normalized())).scaled(Vector3(1,d.length(),1))
func face_dir(node:Node3D,dir:Vector3)->void:
	if dir.length()<.001:return
	var up:=Vector3.UP if absf(dir.normalized().dot(Vector3.UP))<.98 else Vector3.FORWARD
	node.look_at(node.global_position+dir,up,true)
func update_equipment(firing:bool=false)->void:
	var state:String=hero.get("state")
	var active:bool=state in ["bow_aim","bow_release"]
	bow.visible=active
	var drawn:bool=state=="bow_aim" or (state=="bow_release" and (bool(hero.get("bow_release_pending")) or firing))
	nocked.visible=drawn
	if not active:
		for part:MeshInstance3D in string_parts:part.visible=false
		return
	visible_aim_frames+=1
	var a=hero.get("audit")
	if a.equipped():visible_weapon_conflicts+=1
	var left:Vector3=a.pos("hand.l")
	var right:Vector3=a.pos("hand.r")
	var heading:Vector3=hero.call("forward_vector")
	var rest:Vector3=left+Vector3.UP*.052
	var dir:Vector3=(rest-right).normalized()
	if dir.length()<.01:dir=heading
	bow.global_position=rest
	face_dir(bow,dir)
	bow.global_position=rest-bow.global_basis*REST_LOCAL
	var top:=bow.to_global(TIP_TOP)
	var bottom:=bow.to_global(TIP_BOTTOM)
	var draw:=right
	if not drawn:
		var t:=clampf((float(hero.get("state_time"))-.07)/.12,0,1)
		draw=right.lerp((top+bottom)*.5,t)
	set_segment(string_parts[0],top,draw);set_segment(string_parts[1],draw,bottom);string_samples+=1
	if drawn:
		attached_length=maxf(ARROW_LENGTH,right.distance_to(rest)+.13)
		attached_center=right+dir*(attached_length*.5)
		attached_direction=dir
		nocked.scale=Vector3.ONE
		nocked.global_position=attached_center;face_dir(nocked,dir)
		nocked.scale.z=attached_length/ARROW_LENGTH
		var tail:=nocked.to_global(Vector3(0,0,-ARROW_LENGTH*.5))
		var tip:=nocked.to_global(Vector3(0,0,ARROW_LENGTH*.5))
		nock_samples+=1
		max_nock_error=maxf(max_nock_error,tail.distance_to(draw))
		max_rest_error=maxf(max_rest_error,Geometry3D.get_closest_point_to_segment(bow.to_global(REST_LOCAL),tail,tip).distance_to(bow.to_global(REST_LOCAL)))
		max_grip_error=maxf(max_grip_error,bow.global_position.distance_to(left))
func fire(shot:Dictionary)->void:
	if shot.is_empty():return
	var target:Vector3=shot["target"]
	var heading:Vector3=hero.call("forward_vector")
	var origin:Vector3=attached_center
	var charge:float=clampf(float(shot["charge"]),0,1)
	var delta:=target-origin
	if delta.length()<.25:delta=heading*8
	var velocity:=delta.normalized()*lerpf(14.0,25.0,charge)
	# Modest upward correction for the game arrow arc; it still collides along every segment.
	velocity.y+=minf(2.1,delta.length()*.15)
	var node:=make_arrow();node.name="FlyingArrow";node.global_position=origin;face_dir(node,velocity)
	node.scale.z=attached_length/ARROW_LENGTH
	var release_angle:=rad_to_deg(attached_direction.angle_to(velocity.normalized()))
	max_release_angle=maxf(max_release_angle,release_angle)
	nocked.visible=false
	fired+=1
	projectiles.append({"node":node,"velocity":velocity,"origin":origin,"age":0.0,"id":fired,"charge":charge})
	shot_log.append({"id":fired,"charge":charge,"origin":str(origin),"target":str(target),"release_angle_deg":release_angle})
	print("ARROW_LAUNCHED ",fired," charge=",charge)
func update(delta:float)->void:
	var s:Dictionary=hero.call("pop_shot")
	update_equipment(not s.is_empty())
	if not s.is_empty():fire(s)
	for i in range(projectiles.size()-1,-1,-1):
		var r:Dictionary=projectiles[i];var n:Node3D=r["node"];var v:Vector3=r["velocity"]
		var from:Vector3=n.global_position
		v.y-=8.5*delta
		var to:=from+v*delta
		var ray:=PhysicsRayQueryParameters3D.create(from,to,7,[hero.get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		flight_samples+=1
		max_travel=maxf(max_travel,from.distance_to(Vector3(r["origin"])))
		if not hit.is_empty():
			var collider:Object=hit["collider"]
			var pos:Vector3=hit["position"]
			n.global_position=pos
			var accepted:bool=bool(world.call("arrow_contact",collider,24 if float(r["charge"])<.65 else 34,pos,int(r["id"])))
			if accepted:
				hits+=1;hit_events.append({"id":r["id"],"distance_m":pos.distance_to(Vector3(r["origin"])),"position":str(pos)})
			else:blocked_shots+=1
			print("ARROW_CONTACT ",r["id"]," enemy=",accepted)
			landed+=1;n.queue_free();projectiles.remove_at(i);continue
		n.global_position=to;face_dir(n,v)
		r["velocity"]=v;r["age"]=float(r["age"])+delta
		if float(r["age"])>3.2 or to.y< -3.0 or absf(to.x)>35 or absf(to.z)>35:
			landed+=1;n.queue_free();projectiles.remove_at(i)
func report()->Dictionary:
	return {"nock_samples":nock_samples,"max_nock_error_m":max_nock_error,"max_rest_error_m":max_rest_error,"max_grip_error_m":max_grip_error,"max_release_angle_deg":max_release_angle,"fired":fired,"landed":landed,"hits":hits,"blocked_shots":blocked_shots,"flight_samples":flight_samples,"max_travel_m":max_travel,"hit_events":hit_events,"shot_log":shot_log,"string_samples":string_samples,"aim_visible_frames":visible_aim_frames,"visible_weapon_conflicts":visible_weapon_conflicts,"source_bow":BOW_PATH,"source_arrow":ARROW_PATH}
