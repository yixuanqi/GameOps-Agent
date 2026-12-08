extends Node3D
# V0.9: player orbit, hard sphere sweep, independent soft foliage.
const FADE=preload("res://shaders/camera_foliage_fade.gdshader")
const RADIUS:float=.28
var yaw:float=-.60
var pitch:float=.36
var view_yaw:float=-.60
var view_pitch:float=.36
var view_initialized:bool=false
var aim_blend:float=0
var distance:float=-1
var recovery:float=0
var camera:Camera3D
var actor:CharacterBody3D
var sphere:=SphereShape3D.new()
var foliage:Array[Dictionary]=[]
var blocked_samples:int=0
var hard_samples:int=0
var unsafe_samples:int=0
var fade_samples:int=0
var restored_samples:int=0
var orbit_radians:float=0
func _ready()->void:
	sphere.radius=RADIUS
func configure(view:Camera3D,player:CharacterBody3D)->void:
	camera=view;actor=player
func orbit(relative:Vector2,aim:bool=false)->void:
	var speed:float=.0032 if aim else .005
	yaw=wrapf(yaw-relative.x*speed,-PI,PI)
	pitch=clampf(pitch+relative.y*speed,-.32 if aim else .10,1.02)
	orbit_radians+=relative.length()*speed
func movement(input:Vector2)->Vector2:
	var radial:=Vector2(sin(view_yaw),cos(view_yaw))
	return (Vector2(radial.y,-radial.x)*input.x+radial*input.y).limit_length(1)
func register_prop(root:Node3D,role:String)->void:
	if not (role.begins_with("tree") or role=="bush"):return
	for node:Node in root.find_children("*","MeshInstance3D",true,false):
		var m:=node as MeshInstance3D
		if m.mesh==null:continue
		for k:int in range(m.mesh.get_surface_count()):
			var old:=m.get_surface_override_material(k) as StandardMaterial3D
			if old==null:continue
			if role.begins_with("tree") and old.albedo_color.g<=old.albedo_color.r:continue
			var vertices:PackedVector3Array=m.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
			if vertices.is_empty():continue
			var box:=AABB(vertices[0],Vector3.ZERO)
			for v:Vector3 in vertices:box=box.expand(v)
			var material:=ShaderMaterial.new();material.shader=FADE
			material.set_shader_parameter("base_color",old.albedo_color)
			material.set_shader_parameter("coverage",1.0)
			m.set_surface_override_material(k,material)
			foliage.append({"mesh":m,"bounds":box,"material":material,"coverage":1.0,"hold":0.0})
func query(p:Vector3,motion:Vector3=Vector3.ZERO)->PhysicsShapeQueryParameters3D:
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=sphere;q.transform=Transform3D(Basis.IDENTITY,p);q.motion=motion
	q.collision_mask=3;q.collide_with_areas=false
	if is_instance_valid(actor):q.exclude=[actor.get_rid()]
	return q
func safe_distance(focus:Vector3,wanted:Vector3)->float:
	var motion:=wanted-focus
	var r:=get_world_3d().direct_space_state.cast_motion(query(focus,motion))
	hard_samples+=1
	if r.size()>=2 and r[0]<.9999:
		blocked_samples+=1
		return maxf(.04,motion.length()*r[0]-.10)
	return motion.length()
func segment_box(a:Vector3,b:Vector3,box:AABB)->bool:
	var lo:float=0;var hi:float=1
	var d:=b-a
	for i:int in range(3):
		if absf(d[i])<.00001:
			if a[i]<box.position[i] or a[i]>box.end[i]:return false
		else:
			var x:float=(box.position[i]-a[i])/d[i]
			var y:float=(box.end[i]-a[i])/d[i]
			lo=maxf(lo,minf(x,y));hi=minf(hi,maxf(x,y))
			if lo>hi:return false
	return true
func update_foliage(delta:float,eye:Vector3,focus:Vector3)->void:
	for r:Dictionary in foliage:
		var mesh:MeshInstance3D=r["mesh"]
		if not is_instance_valid(mesh):continue
		var inv:=mesh.global_transform.affine_inverse()
		var a:Vector3=inv*eye;var b:Vector3=inv*focus
		var box:AABB=r["bounds"]
		var sc:=mesh.global_basis.get_scale().abs()
		var margin:float=.26/maxf(.001,minf(sc.x,minf(sc.y,sc.z)))
		var near_lens:=box.grow(margin).has_point(a)
		var blocked:=near_lens or segment_box(a,b,box.grow(margin*.32))
		var old:float=r["coverage"];var target:float=1
		if blocked:
			r["hold"]=.15;target=0 if near_lens else .13;fade_samples+=1
		else:
			r["hold"]=maxf(0,float(r["hold"])-delta)
			if float(r["hold"])>0:target=old
		var value:float=0 if near_lens else move_toward(old,target,delta/(.16 if target<old else .38))
		if old<.999 and value>=.999:restored_samples+=1
		if not is_equal_approx(old,value):
			r["coverage"]=value
			(r["material"] as ShaderMaterial).set_shader_parameter("coverage",value)
func update(delta:float,aim:bool,freeze_angles:bool=false)->void:
	if not is_instance_valid(camera) or not is_instance_valid(actor):return
	if not view_initialized:
		view_yaw=yaw;view_pitch=pitch;view_initialized=true
	if not freeze_angles:
		view_yaw=wrapf(view_yaw+clampf(angle_difference(view_yaw,yaw),-delta*7.0,delta*7.0),-PI,PI)
		view_pitch=move_toward(view_pitch,pitch,delta*5.0)
	aim_blend=move_toward(aim_blend,1.0 if aim else 0.0,delta*6.5)
	var radial:=Vector3(sin(view_yaw),0,cos(view_yaw))
	var side:=Vector3(radial.z,0,-radial.x)
	var focus:=actor.global_position+Vector3.UP*lerpf(.45,.60,aim_blend)+side*.62*aim_blend
	var p:=lerpf(maxf(.10,view_pitch),view_pitch,aim_blend)
	var offset:=radial*cos(p)+Vector3.UP*sin(p)
	var wet:bool=actor.get("state") in ["swim","shore_exit","wade"]
	var desired:float=lerpf(5.9 if wet else 7.4,3.15,aim_blend)
	var safe:=safe_distance(focus,focus+offset*desired)
	if distance<0:distance=safe
	if safe<desired-.025:recovery=.15
	else:recovery=maxf(0,recovery-delta)
	if safe<distance:distance=safe
	elif recovery<=0:distance=lerpf(distance,safe,1-exp(-delta*5))
	distance=minf(distance,safe)
	var candidate:=focus+offset*maxf(.04,distance)
	var space:=get_world_3d().direct_space_state
	# Check final sphere, not only a ray at the desired camera point.
	if not space.intersect_shape(query(candidate),1).is_empty():
		for i:int in range(20):
			distance=maxf(.04,distance-.12);candidate=focus+offset*distance
			if space.intersect_shape(query(candidate),1).is_empty():break
		if not space.intersect_shape(query(candidate),1).is_empty():unsafe_samples+=1
	camera.global_position=candidate
	if candidate.distance_to(focus)>.015:camera.look_at(focus,Vector3.UP)
	camera.fov=lerpf(47.0,40.0,aim_blend)
	update_foliage(delta,candidate,focus)
func report()->Dictionary:
	return {"hard_samples":hard_samples,"blocked_samples":blocked_samples,"unsafe_samples":unsafe_samples,"fade_samples":fade_samples,"restored_samples":restored_samples,"foliage_surfaces":foliage.size(),"orbit_radians":orbit_radians,"yaw":yaw,"pitch":pitch}
