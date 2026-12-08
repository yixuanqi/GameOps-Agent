extends "res://scripts/creature_enemy.gd"
# Actual imported authored mesh/rig/animations; no primitive creature geometry.
var imported:Node3D
var rig:Skeleton3D
var clips:AnimationPlayer
var skin_vertices:Array[Dictionary]=[]
var world_vertices:PackedVector3Array=PackedVector3Array()
var strike_vertices:PackedVector3Array=PackedVector3Array()
var posed_bounds:AABB
var sample_clock:float=-1.0
var pose_clip:String=""
var last_pose_clock:float=0.0
var source_info:Dictionary={}
var bone_last:Quaternion=Quaternion.IDENTITY
var prev_rotations:Array[Quaternion]=[]
var prev_translations:Array[Vector3]=[]
var audit_bone:int=0
var actual_motion:float=0.0
var pose_trace:Array[Dictionary]=[]
var source_ok:bool=false
var cute_bones:Dictionary={}
var cute_factors:Dictionary={}
var cute_scale:=Vector3.ONE
var cute_palette_surfaces:int=0
const DeathSmoke=preload("res://scripts/creature_death_smoke.gd")
var death_smoke:DeathSmoke
var death_visual_hidden:bool=false
func skin_points()->Array[Transform3D]:
	rig.force_update_all_bone_transforms()
	var p:Array[Transform3D]=[]
	for i in range(rig.get_bone_count()):p.append(rig.get_bone_global_pose(i))
	return p
func point_at(v:Dictionary,p:Array[Transform3D])->Vector3:
	var local:=Vector3.ZERO;var weight:float=0
	for b:Dictionary in v["binds"]:
		var w:float=b["weight"]
		local+=(p[int(b["bone"])]*Vector3(b["point"]))*w;weight+=w
	return rig.global_transform*(local/maxf(weight,.0001))
func prepare_vertices()->bool:
	for n:Node in imported.find_children("*","MeshInstance3D",true,false):
		var m:=n as MeshInstance3D
		if m.mesh==null or m.skin==null:continue
		for surface:int in range(m.mesh.get_surface_count()):
			var a:Array=m.mesh.surface_get_arrays(surface)
			var vs:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var ids:PackedInt32Array=a[Mesh.ARRAY_BONES]
			var ws:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
			var influences:int=ids.size()/maxi(vs.size(),1)
			var stride:int=maxi(1,ceili(float(vs.size())/200.0))
			for i:int in range(0,vs.size(),stride):
				var bindings:Array[Dictionary]=[]
				var strike:float=0.0
				for j:int in range(influences):
					var ix:=i*influences+j;var w:float=ws[ix];var bi:int=ids[ix]
					if w<.0001:continue
					var bone:=rig.find_bone(str(m.skin.get_bind_name(bi)))
					if bone<0:bone=m.skin.get_bind_bone(bi)
					if bone<0 or bone>=rig.get_bone_count():continue
					var bn:=rig.get_bone_name(bone).to_lower()
					if "hand" in bn or "lowerarm" in bn or "head" in bn or "front" in bn or "neck" in bn:strike+=w
					bindings.append({"bone":bone,"weight":w,"point":m.skin.get_bind_pose(bi)*vs[i]})
				if not bindings.is_empty():skin_vertices.append({"binds":bindings,"strike":strike>=.35})
	return skin_vertices.size()>50
func update_geometry()->void:
	if is_equal_approx(sample_clock,clock):return
	sample_clock=clock
	var ps:=skin_points()
	world_vertices.clear();strike_vertices.clear()
	var first:bool=true
	for v:Dictionary in skin_vertices:
		var p:=point_at(v,ps);world_vertices.append(p)
		if bool(v["strike"]):strike_vertices.append(p)
		if first:posed_bounds=AABB(p,Vector3.ZERO);first=false
		else:posed_bounds=posed_bounds.expand(p)
func apply_cute_bones()->void:
	for idx:int in cute_bones:
		rig.set_bone_pose_scale(idx,Vector3(cute_bones[idx])*float(cute_factors[idx]))
	rig.force_update_all_bone_transforms()
func configure_cute_visual(kind:String)->void:
	# Fox Neck3 parents Head and both ears. Keep the authored skin and native clips.
	cute_scale=Vector3(1.07,1.03,.88) if kind=="fox" else Vector3(.96,1.10,.96)
	imported.scale*=cute_scale
	if kind=="fox":
		for bone:String in ["Neck3","Head"]:
			var idx:=rig.find_bone(bone)
			if idx>=0:
				cute_bones[idx]=rig.get_bone_pose_scale(idx)
				cute_factors[idx]=1.20 if bone=="Neck3" else 1.07
	apply_cute_bones()
	for node:Node in imported.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		if mesh.mesh==null:continue
		for k:int in range(mesh.mesh.get_surface_count()):
			var src:=mesh.mesh.surface_get_material(k) as StandardMaterial3D
			if src==null:continue
			var m:=src.duplicate() as StandardMaterial3D
			m.roughness=.87;m.metallic=0;m.metallic_specular=.23
			if kind=="fox":
				match src.resource_name.to_lower():
					"main":m.albedo_color=Color("#e5a36c")
					"main_light":m.albedo_color=Color("#fff0d8")
					"grey":m.albedo_color=Color("#9c8171")
					"black":m.albedo_color=Color("#674d4b")
					"eyes":m.albedo_color=Color("#362a31")
			elif m.albedo_color.g>m.albedo_color.r*1.12:
				m.albedo_color=m.albedo_color.lerp(Color("#a9d88c"),.35)
			mesh.set_surface_override_material(k,m);cute_palette_surfaces+=1
func setup(kind:String,id:String,start:Vector3)->void:
	species=kind;fighter_id=id;position=start;hp=64;max_hp=64;damage=10
	collision_radius=.42 if kind=="slime" else .40
	rest_center=.58 if kind=="slime" else .49
	attack_duration=.92 if kind=="slime" else .94
	collision_layer=4;collision_mask=7;floor_snap_length=.28;floor_max_angle=deg_to_rad(55.0)
	var c:=CollisionShape3D.new();var sh:=CapsuleShape3D.new();sh.radius=collision_radius;sh.height=rest_center*2;c.shape=sh;add_child(c)
	visual=Node3D.new();visual.name="AuthoredCreatureVisual";add_child(visual)
	var file:=FileAccess.open("res://assets/creature_catalog.json",FileAccess.READ)
	if file==null:push_error("Missing mature creature catalog");return
	var catalog:Dictionary=JSON.parse_string(file.get_as_text())
	source_info=catalog[kind]
	var packed:=load(str(source_info["model"])) as PackedScene
	if packed==null:return
	imported=packed.instantiate() as Node3D;visual.add_child(imported)
	imported.rotation_degrees.y=float(source_info["yaw_degrees"])
	var rigs:=imported.find_children("*","Skeleton3D",true,false);var players:=imported.find_children("*","AnimationPlayer",true,false)
	if rigs.is_empty() or players.is_empty():push_error("Missing imported creature rig");return
	rig=rigs[0] as Skeleton3D;clips=players[0] as AnimationPlayer
	clips.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip:String in ["Enemy_Idle","Enemy_Move","Enemy_Attack","Enemy_Death"]:
		if not clips.has_animation(clip):push_error("Missing source clip "+clip+" "+str(clips.get_animation_list()));return
		clips.get_animation(clip).loop_mode=Animation.LOOP_LINEAR if clip in ["Enemy_Idle","Enemy_Move"] else Animation.LOOP_NONE
	if not prepare_vertices():push_error("No actual creature skin samples");return
	clips.play("Enemy_Idle");clips.advance(0)
	update_geometry()
	if posed_bounds.size.y<.0001 or posed_bounds.size.y>10000:push_error("Invalid source pose bounds");return
	imported.scale*=float(source_info["target_height"])/posed_bounds.size.y
	configure_cute_visual(kind)
	sample_clock=-1;update_geometry()
	var center:=posed_bounds.get_center()
	imported.position+=Vector3(position.x-center.x,position.y-rest_center-posed_bounds.position.y,position.z-center.z)
	sample_clock=-1;update_geometry()
	if strike_vertices.size()<10:push_error("Missing actual strike limb samples");return
	audit_bone=rig.find_bone("Head")
	if audit_bone<0:audit_bone=mini(3,rig.get_bone_count()-1)
	label=Label3D.new();label.position=Vector3(0,1.03,0);label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=38;label.pixel_size=.0055;label.outline_size=7;label.modulate=Color("#fff3ce");add_child(label)
	var ring:=TorusMesh.new();ring.inner_radius=.58;ring.outer_radius=.61;ring.rings=32;ring.ring_segments=6
	tell=MeshInstance3D.new();tell.mesh=ring;var m:=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.albedo_color=Color("#f7bf65");tell.material_override=m
	add_child(tell);tell.position=Vector3(0,-rest_center+.025,0);tell.visible=false
	death_smoke=DeathSmoke.new();death_smoke.name="DeathSmoke";add_child(death_smoke)
	death_smoke.position=Vector3(0,-rest_center+.24,0)
	refresh_label();pose_clip="Enemy_Idle";source_ok=true
	print("MATURE_RIG ",species," source=",source_info["model"]," bones=",rig.get_bone_count()," samples=",skin_vertices.size()," strike=",strike_vertices.size()," bounds=",posed_bounds)
func refresh_label()->void:
	label.visible=hp>0;label.text=("WATER SLIME" if species=="slime" else ("LITTLE FOX" if species=="fox" else "RIVER FROG"))+"  "+str(hp)+"/"+str(max_hp)
func begin_attack()->void:
	super.begin_attack()
	active_clip="Slime_Bounce" if species=="slime" else ("Fox_Pounce" if species=="fox" else "Frog_Pounce")
	if not attacks.is_empty():attacks[-1]["clip"]=active_clip
func take_damage(amount:int,source:String,from_pos:Vector3)->Dictionary:
	var r:=super.take_damage(amount,source,from_pos)
	if not r.is_empty():
		active_clip="Enemy_Death" if hp==0 else ("Enemy_Hit_Left" if species=="fox" else "Physical_Recoil")
		r["reaction"]=active_clip
		if hp==0:
			collision_layer=0;collision_mask=0;velocity=Vector3.ZERO
			for child:Node in get_children():
				if child is CollisionShape3D:child.set_deferred("disabled",true)
			death_smoke.start()
			r["death_effect"]="cloud_dissolve"
	return r
func advance(delta:float,axis:Vector2,attack:bool)->void:
	if state!="dead":
		super.advance(delta,axis,attack)
		return
	# Retain a non-colliding logical record for the battle ledger; no visible corpse.
	clock+=delta;state_time+=delta;velocity=Vector3.ZERO
	update_pose()
	if not death_finished:
		visual.scale=Vector3.ONE*lerpf(1.0,.60,smoothstep(.03,.22,state_time))
		if state_time>=.22:
			visual.hide();death_visual_hidden=true
		death_smoke.advance_cloud(state_time)
		if death_smoke.finished:death_finished=true
func death_cleanup_ok()->bool:
	if not death_finished or not death_visual_hidden or visual.visible or collision_layer!=0 or collision_mask!=0:return false
	for child:Node in get_children():
		if child is CollisionShape3D and not (child as CollisionShape3D).disabled:return false
	var fx:=death_smoke.report()
	return fx["starts"]==1 and fx["visible_frames"]>=12 and fx["max_puffs"]>=6 and fx["finished"] and fx["remaining_puffs"]==0
func update_pose()->void:
	if not source_ok:return
	var delta:=maxf(0.0,clock-last_pose_clock);last_pose_clock=clock
	var desired:String="Enemy_Idle";var speed:float=1
	if state=="attack_creature":
		desired="Enemy_Attack";speed=clips.get_animation(desired).length/attack_duration
	elif state=="dead":
		desired="Enemy_Death";speed=clips.get_animation(desired).length/.72
	elif state=="hurt" and species=="fox" and clips.has_animation("Enemy_Hit_Left"):
		desired="Enemy_Hit_Left";speed=clips.get_animation(desired).length/.30
	elif state=="land" and move_blend>.08:desired="Enemy_Move"
	if desired!=pose_clip:
		clips.play(desired,.07 if desired=="Enemy_Attack" else .10)
		pose_clip=desired
	clips.speed_scale=speed
	if not death_finished:clips.advance(delta)
	apply_cute_bones()
	var t:=normalized_attack_time()
	tell.visible=state=="attack_creature" and t<.27
	if tell.visible:tell.scale=Vector3.ONE*(.88+.18*sin(t/.27*PI))
	# Physical recoil is intentional, not a fabricated imported hit clip.
	visual.rotation.z=.11*sin(clampf(state_time/.30,0,1)*PI) if state=="hurt" else 0.0
	var rots:Array[Quaternion]=[];var locs:Array[Vector3]=[]
	for i in range(rig.get_bone_count()):
		var q:=rig.get_bone_pose_rotation(i).normalized()
		var loc:=rig.get_bone_pose_position(i)
		if prev_rotations.size()==rig.get_bone_count():
			actual_motion+=maxf(0.0,1.0-absf(q.dot(prev_rotations[i])))
			actual_motion+=loc.distance_to(prev_translations[i])*rig.global_transform.basis.get_scale().x
		rots.append(q);locs.append(loc)
	prev_rotations=rots;prev_translations=locs;pose_samples+=1
	pose_motion=actual_motion
	sample_clock=-1
	if pose_trace.size()<1800 and (state=="attack_creature" or state=="dead"):
		pose_trace.append({"time":clock,"state":state,"clip":pose_clip,"animation_time":clips.current_animation_position})
func target_gap(p:Vector3)->float:
	update_geometry()
	var box:=posed_bounds
	# Posed imported skin bounds, conservative AABB distance. No hidden primitive target.
	var q:=Vector3(clampf(p.x,box.position.x,box.end.x),clampf(p.y,box.position.y,box.end.y),clampf(p.z,box.position.z,box.end.z))
	return p.distance_to(q)
func strike_gap(target:Vector3)->float:
	update_geometry()
	var low:float=999.0
	for p:Vector3 in strike_vertices:
		var q:=Geometry3D.get_closest_point_to_segment(p,target+Vector3.DOWN*.45,target+Vector3.UP*.42)
		low=minf(low,p.distance_to(q)-.32);contact_samples+=1
	return low
func report()->Dictionary:
	var r:=super.report()
	r["asset_source"]=source_info;r["source_ok"]=source_ok;r["source_bones"]=rig.get_bone_count() if rig!=null else 0
	r["skin_samples"]=skin_vertices.size();r["strike_samples"]=strike_vertices.size()
	r["source_clips"]=Array(clips.get_animation_list()) if clips!=null else []
	r["cute_body_scale"]=[cute_scale.x,cute_scale.y,cute_scale.z];r["cute_rig_bones"]=cute_bones.size();r["cute_palette_surfaces"]=cute_palette_surfaces
	r["death_smoke"]=death_smoke.report();r["death_visual_hidden"]=death_visual_hidden;r["death_cleanup_ok"]=death_cleanup_ok()
	r["pose_trace"]=pose_trace
	return r
