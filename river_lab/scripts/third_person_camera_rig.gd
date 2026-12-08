extends Node3D
# V0.9: player orbit, hard sphere sweep, independent soft foliage.
const FADE=preload("res://shaders/camera_foliage_fade.gdshader")
const RADIUS:float=.28
const AIM_DISTANCE:float=4.65
const AIM_FOV:float=49.0
const AIM_SHOULDER:float=.92
const AIM_HEIGHT:float=.28
var yaw:float=-.60
var pitch:float=.36
var view_yaw:float=-.60
var view_pitch:float=.36
var view_initialized:bool=false
var aim_blend:float=0
var aim_pitch:float=.16
var aim_mode:bool=false
var avoid_shift:=Vector2.ZERO
var tree_bodies:Array[StaticBody3D]=[]
var tree_rids:Array[RID]=[]
var tree_by_rid:Dictionary={}
var last_eye:=Vector3.ZERO
var eye_initialized:bool=false
var lens_detours:int=0
var soft_crossings:int=0
var tree_los_samples:int=0
var hard_transit_blocks:int=0
var min_aim_distance:float=999.0
var max_aim_height_fraction:float=0.0
var composition_samples:int=0
var composition_bad:int=0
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
	if aim:
		aim_pitch=clampf(aim_pitch+relative.y*speed,-.35,.60)
	else:pitch=clampf(pitch+relative.y*speed,.10,1.02)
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
			var whole_mesh := m.material_override != null and m.mesh.get_surface_count() == 1
			var old := (m.material_override if whole_mesh else m.get_surface_override_material(k)) as StandardMaterial3D
			if old==null:continue
			var vertices:PackedVector3Array=m.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
			if vertices.is_empty():continue
			var box:=AABB(vertices[0],Vector3.ZERO)
			for v:Vector3 in vertices:box=box.expand(v)
			var material:=ShaderMaterial.new();material.shader=FADE
			material.set_shader_parameter("base_color",old.albedo_color)
			material.set_shader_parameter("coverage",1.0)
			if whole_mesh: m.material_override = material
			else: m.set_surface_override_material(k,material)
			var sc:=m.global_basis.get_scale().abs()
			var margin:float=.34/maxf(.001,minf(sc.x,minf(sc.y,sc.z)))
			foliage.append({"mesh":m,"prop":root,"bounds":box,"inverse":m.global_transform.affine_inverse(),"margin":margin,"material":material,"coverage":1.0,"hold":0.0})
func register_tree_body(body:StaticBody3D,prop:Node3D)->void:
	tree_bodies.append(body);tree_rids.append(body.get_rid());tree_by_rid[body.get_rid()]=prop
func query(p:Vector3,motion:Vector3=Vector3.ZERO,include_trees:bool=true)->PhysicsShapeQueryParameters3D:
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=sphere;q.transform=Transform3D(Basis.IDENTITY,p);q.motion=motion
	q.collision_mask=3;q.collide_with_areas=false
	var excludes:Array[RID]=[]
	if is_instance_valid(actor):excludes.append(actor.get_rid())
	if not include_trees:excludes.append_array(tree_rids)
	q.exclude=excludes
	return q
func safe_distance(focus:Vector3,wanted:Vector3,include_trees:bool=false)->float:
	var motion:=wanted-focus
	var r:=get_world_3d().direct_space_state.cast_motion(query(focus,motion,include_trees))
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
func update_foliage(delta:float,eye:Vector3,focus:Vector3,previous_eye:Vector3=Vector3.INF)->void:
	# First determine whole-prop obstruction using multiple actor sightlines.
	# Cache per-instance local bounds/inverse: these props are static.
	var fades:Dictionary={}
	var eye_start:Vector3=eye if previous_eye==Vector3.INF else previous_eye
	var actor_center:Vector3=actor.global_position if is_instance_valid(actor) else focus
	for r:Dictionary in foliage:
		var mesh:MeshInstance3D=r["mesh"]
		if not is_instance_valid(mesh):continue
		var inv:Transform3D=r["inverse"]
		var a:Vector3=inv*eye
		var box:AABB=r["bounds"]
		var margin:float=r["margin"]
		var lens:=box.grow(margin).has_point(a)
		var swept:=eye_start.distance_squared_to(eye)>.00001 and segment_box(inv*eye_start,a,box.grow(margin*.80))
		var blocked:=segment_box(a,inv*focus,box.grow(margin*.35))
		for offset:Vector3 in [Vector3.UP*.65,Vector3.UP*.10,Vector3.DOWN*.28]:
			if segment_box(a,inv*(actor_center+offset),box.grow(margin*.35)):blocked=true;break
		if lens or swept or blocked:
			var key:int=(r["prop"] as Node3D).get_instance_id()
			var mode:int=2 if lens or swept else 1
			fades[key]=maxi(int(fades.get(key,0)),mode)
			if swept:soft_crossings+=1
	for r:Dictionary in foliage:
		var mesh:MeshInstance3D=r["mesh"]
		if not is_instance_valid(mesh):continue
		var mode:int=int(fades.get((r["prop"] as Node3D).get_instance_id(),0))
		var old:float=r["coverage"];var target:float=1
		if mode>0:
			r["hold"]=.20;target=0.0 if mode==2 else .10;fade_samples+=1
		else:
			r["hold"]=maxf(0,float(r["hold"])-delta)
			if float(r["hold"])>0:target=old
		var value:float=0 if mode==2 else move_toward(old,target,delta/(.16 if target<old else .42))
		if old<.999 and value>=.999:restored_samples+=1
		if not is_equal_approx(old,value):
			r["coverage"]=value
			(r["material"] as ShaderMaterial).set_shader_parameter("coverage",value)
func clear_lens(p:Vector3)->bool:
	return get_world_3d().direct_space_state.intersect_shape(query(p),1).is_empty()
func hard_clear(p:Vector3)->bool:
	return get_world_3d().direct_space_state.intersect_shape(query(p,Vector3.ZERO,false),1).is_empty()
func shifted_eye(base:Vector3,side:Vector3,shift:Vector2)->Vector3:
	return base+side*shift.x+Vector3.UP*shift.y
func solve_lens(delta:float,base:Vector3,side:Vector3,anchor:Vector3)->Vector3:
	# Trees may occlude the line of sight but should not shorten the camera boom.
	# A sphere still has to fit at the lens. Prefer a small lateral/up detour,
	# then retreat radially only if every detour is unsafe.
	var offsets:Array[Vector2]=[Vector2.ZERO,Vector2(.48,0),Vector2(-.48,0),Vector2(0,.55),Vector2(.96,0),Vector2(-.96,0),Vector2(0,1.05),Vector2(.70,.60),Vector2(-.70,.60),Vector2(1.35,.15),Vector2(-1.35,.15)]
	var target:=Vector2.ZERO;var found:bool=false
	for shift:Vector2 in offsets:
		var eye:=shifted_eye(base,side,shift)
		if not clear_lens(eye):continue
		# The side detour must not place the lens through a rock or wall.
		var motion:=eye-base
		if motion.length()>.001 and hard_clear(base):
			var cast:=get_world_3d().direct_space_state.cast_motion(query(base,motion,false))
			if cast.size()>=2 and cast[0]<.9999:continue
		target=shift;found=true;break
	if found:
		var next:=avoid_shift.lerp(target,1.0-exp(-delta*9.0))
		if not clear_lens(shifted_eye(base,side,next)):next=target
		avoid_shift=next
		if target.length()>.001:lens_detours+=1
		return shifted_eye(base,side,avoid_shift)
	# Rare pocket: use a safe point on the segment instead of leaving a lens inside geometry.
	avoid_shift=Vector2.ZERO
	for i:int in range(1,41):
		var eye:=base.lerp(anchor,float(i)/40.0)
		if clear_lens(eye):lens_detours+=1;return eye
	if eye_initialized and clear_lens(last_eye):return last_eye
	unsafe_samples+=1
	return base
func record_composition()->void:
	if aim_blend<.95 or actor.get("state")!="bow_aim" or not is_instance_valid(camera):return
	# Real projection of the 1.7m hero envelope (not a pixel-level mesh segmentation).
	var root:=actor.global_position
	var head:=root+Vector3.UP*.85
	var feet:=root+Vector3.DOWN*.85
	if camera.is_position_behind(head) or camera.is_position_behind(feet):return
	var view:=get_viewport().get_visible_rect().size
	if view.y<1.0 or view.x<1.0:return
	var h:=camera.unproject_position(head)
	var f:=camera.unproject_position(feet)
	var frac:float=absf(f.y-h.y)/view.y
	composition_samples+=1
	max_aim_height_fraction=maxf(max_aim_height_fraction,frac)
	if frac>.70:composition_bad+=1
func update(delta:float,aim:bool,freeze_angles:bool=false)->void:
	if not is_instance_valid(camera) or not is_instance_valid(actor):return
	if not view_initialized:
		view_yaw=yaw;view_pitch=pitch;view_initialized=true
	if aim and not aim_mode:aim_pitch=clampf(pitch,.08,.22)
	aim_mode=aim
	aim_blend=move_toward(aim_blend,1.0 if aim else 0.0,delta*5.5)
	if not freeze_angles:
		view_yaw=wrapf(view_yaw+clampf(angle_difference(view_yaw,yaw),-delta*7.0,delta*7.0),-PI,PI)
		view_pitch=move_toward(view_pitch,lerpf(pitch,aim_pitch,aim_blend),delta*4.0)
	var radial:=Vector3(sin(view_yaw),0,cos(view_yaw))
	var side:=Vector3(radial.z,0,-radial.x)
	var anchor:=actor.global_position+Vector3.UP*lerpf(.45,AIM_HEIGHT,aim_blend)
	var focus:=anchor+side*AIM_SHOULDER*aim_blend
	var offset:=radial*cos(view_pitch)+Vector3.UP*sin(view_pitch)
	var wet:bool=actor.get("state") in ["swim","shore_exit","wade"]
	var desired:float=lerpf(5.9 if wet else 7.4,AIM_DISTANCE,aim_blend)
	var cast_length:float=maxf(desired,distance)
	var wanted:=focus+offset*cast_length
	# Hard terrain/rocks keep a full-volume constraint; registered vegetation is
	# visibility-only on this radial query, but remains solid to player/arrows.
	var safe_len:=safe_distance(anchor,wanted)
	var safe_ratio:float=clampf(safe_len/maxf(.001,anchor.distance_to(wanted)),0,1)
	var safe:float=minf(desired,cast_length*safe_ratio)
	var candidate: Vector3
	var space:=get_world_3d().direct_space_state
	if not aim and aim_blend == 0.0:
		# Sample the neighbouring orbit as well as the current ray so the boom
		# starts folding before the edge of a pillar or trunk reaches the lens.
		var clearance := safe_distance(anchor, anchor + offset * desired, true)
		var target := clearance
		for i in range(1,9):
			var angle := float(i) * .09
			for sign_value: float in [-1.0,1.0]:
				var direction := offset.rotated(Vector3.UP,angle * sign_value)
				var nearby := safe_distance(anchor,anchor + direction * desired,true)
				target = minf(target,nearby + angle * 3.0)
		if distance < 0.0: distance = target
		var rate := 15.0 if target < distance else 5.0
		distance = minf(clearance,lerpf(distance,target,1.0-exp(-rate*delta)))
		candidate = anchor + offset * distance
		avoid_shift = Vector2.ZERO
		recovery = 0.0
	else:
		if distance<0:distance=safe
		if safe<desired-.025:recovery=.15
		else:recovery=maxf(0,recovery-delta)
		if safe<distance:
			# Hard obstruction snaps inward for safety; ordinary aim zoom is damped.
			distance=minf(lerpf(distance,safe,1.0-exp(-delta*10.0)),cast_length*safe_ratio)
		elif recovery<=0:distance=lerpf(distance,safe,1.0-exp(-delta*5.0))
		if safe_ratio<.999:distance=minf(distance,cast_length*safe_ratio)
		var base:=anchor+(focus-anchor)*safe_ratio+offset*maxf(.04,distance)
		candidate=solve_lens(delta,base,side,anchor)
		if eye_initialized and hard_clear(last_eye):
			var movement_delta:=candidate-last_eye
			if movement_delta.length()>.001:
				var cast:=space.cast_motion(query(last_eye,movement_delta,false))
				if cast.size()>=2 and cast[0]<.999:
					var limited:=last_eye+movement_delta*maxf(0.0,cast[0]-.015/maxf(.001,movement_delta.length()))
					if clear_lens(limited):candidate=limited;hard_transit_blocks+=1
	if not clear_lens(candidate):unsafe_samples+=1
	var line:=PhysicsRayQueryParameters3D.create(anchor,candidate,2,[actor.get_rid()])
	var hit:=space.intersect_ray(line)
	if not hit.is_empty() and tree_by_rid.has(hit["rid"]):tree_los_samples+=1
	camera.global_position=candidate
	# Keep player-owned view direction during obstacle detours; never turn the
	# reticle toward the actor as the lens slides sideways.
	camera.look_at(candidate-offset,Vector3.UP)
	camera.fov=lerpf(47.0,AIM_FOV,aim_blend)
	if aim_blend>.95:min_aim_distance=minf(min_aim_distance,candidate.distance_to(anchor))
	update_foliage(delta,candidate,anchor,last_eye if eye_initialized else candidate)
	last_eye=candidate;eye_initialized=true
	record_composition()
func report()->Dictionary:
	return {"lens_detours":lens_detours,"soft_crossings":soft_crossings,"tree_los_samples":tree_los_samples,"tree_colliders":tree_bodies.size(),"hard_transit_blocks":hard_transit_blocks,"min_aim_distance_m":min_aim_distance,"composition_samples":composition_samples,"max_aim_height_fraction":max_aim_height_fraction,"composition_bad":composition_bad,"hard_samples":hard_samples,"blocked_samples":blocked_samples,"unsafe_samples":unsafe_samples,"fade_samples":fade_samples,"restored_samples":restored_samples,"foliage_surfaces":foliage.size(),"orbit_radians":orbit_radians,"yaw":yaw,"pitch":pitch}
