extends SceneTree
const Rig=preload("res://scripts/third_person_camera_rig.gd")
class FixtureActor extends CharacterBody3D:
	var state:String="land"
var checks:Dictionary={}
func _initialize()->void:
	call_deferred("run")
func obstacle(parent:Node3D,p:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new();parent.add_child(body);body.position=p;body.collision_layer=2
	var collider:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;collider.shape=box;body.add_child(collider)
	return body
func leaf(parent:Node3D,p:Vector3)->Node3D:
	var prop:=Node3D.new();parent.add_child(prop);prop.position=p
	var mesh:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(1.0,1.4,1.0);mesh.mesh=box
	var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#80b253")
	mesh.set_surface_override_material(0,mat);prop.add_child(mesh);return prop
func run()->void:
	var world:=Node3D.new();root.add_child(world)
	var player:=FixtureActor.new();world.add_child(player);player.position=Vector3(0,1,0)
	var camera:=Camera3D.new();world.add_child(camera);camera.current=true
	var rig:=Rig.new();world.add_child(rig);rig.configure(camera,player);rig.yaw=0;rig.pitch=.10
	var wall:=obstacle(world,Vector3(.30,1.6,3),Vector3(.16,3,.4))
	await physics_frame;await physics_frame
	var focus:=player.global_position+Vector3.UP*.45
	var ray:=PhysicsRayQueryParameters3D.create(focus,focus+Vector3(0,.75,7.4),2)
	checks["center_ray_misses"]=world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	for i:int in range(10):rig.update(1.0/60.0,false);await physics_frame
	checks["sphere_blocks"]=rig.blocked_samples>0 and rig.distance<3.2 and rig.unsafe_samples==0
	var short:=rig.distance
	wall.queue_free();await process_frame;await physics_frame;await physics_frame
	rig.update(1.0/60.0,false)
	checks["delayed_recovery"]=absf(rig.distance-short)<.06
	var max_step:float=0
	for i:int in range(90):
		var before:=rig.distance;rig.update(1.0/60.0,false);max_step=maxf(max_step,rig.distance-before)
		await physics_frame
	checks["smooth_recovery"]=rig.distance>7.2 and max_step<.50
	var a:=obstacle(world,Vector3(3,1.7,0),Vector3(.5,3,.5))
	var b:=obstacle(world,Vector3(-3,1.7,0),Vector3(.5,3,.5))
	await physics_frame;await physics_frame
	for i:int in range(120):
		rig.yaw=TAU*float(i)/120;rig.update(1.0/60.0,false);await physics_frame
	checks["full_orbit_no_overlap"]=rig.unsafe_samples==0 and rig.blocked_samples>10
	a.queue_free();b.queue_free()
	var near:=leaf(world,Vector3(0,1.5,3))
	var far:=leaf(world,Vector3(8,1.5,3))
	rig.register_prop(near,"tree_oak");rig.register_prop(far,"tree_oak")
	checks["isolated_surfaces"]=rig.foliage.size()==2
	for i:int in range(24):rig.update_foliage(1.0/60.0,Vector3(0,1.5,6),Vector3(0,1.5,0))
	checks["occluder_only"]=float(rig.foliage[0]["coverage"])<.2 and float(rig.foliage[1]["coverage"])>.99
	rig.update_foliage(1.0/60.0,Vector3(0,1.5,3),Vector3.ZERO)
	checks["no_lens_cut"]=float(rig.foliage[0]["coverage"])==0
	for i:int in range(45):rig.update_foliage(1.0/60.0,Vector3(0,1.5,-6),Vector3(0,1.5,0))
	checks["restored"]=float(rig.foliage[0]["coverage"])>.99
	# Soft trunk in the sightline must keep the full boom; solid world collision remains.
	var trunk:=obstacle(world,Vector3(0,2.0,2.4),Vector3(.46,4,.46))
	var prop:=leaf(world,Vector3(0,2.0,2.4))
	rig.register_prop(prop,"tree_oak");rig.register_tree_body(trunk,prop)
	rig.eye_initialized=false;rig.distance=-1;rig.view_initialized=false;rig.yaw=0;rig.pitch=.10
	await physics_frame;await physics_frame
	for i:int in range(35):rig.update(1.0/60.0,false);await physics_frame
	checks["soft_trunk_no_zoom"]=rig.distance>7.2 and camera.position.distance_to(player.position)>6.9 and rig.tree_los_samples>0 and rig.unsafe_samples==0
	checks["trunk_still_solid"]=trunk.collision_layer==2 and not rig.clear_lens(trunk.position)
	checks["whole_tree_fades"]=float(rig.foliage[-1]["coverage"])<.2
	# A trunk exactly at the nominal lens position should cause a side detour, not a stuck lens.
	trunk.position=Vector3(0,2.15,7.4)
	await physics_frame;await physics_frame
	var detours_before:=rig.lens_detours
	for i:int in range(30):rig.update(1.0/60.0,false);await physics_frame
	checks["trunk_at_lens_detour"]=rig.lens_detours>detours_before and rig.clear_lens(camera.global_position) and camera.position.distance_to(player.position)>6.9
	# Medium shoulder framing, using a real Camera3D projection.
	rig.yaw=PI;rig.pitch=.35;player.state="bow_aim"
	for i:int in range(80):rig.update(1.0/60.0,true);await physics_frame
	checks["aim_medium_shot"]=rig.composition_samples>30 and rig.composition_bad==0 and rig.min_aim_distance>3.3
	var ok:bool=true
	for key:String in checks:
		ok=ok and bool(checks[key]);print("CAMERA_GATE ",key," ",checks[key])
	print("CAMERA_V09 ","PASS" if ok else "FAIL"," ",JSON.stringify(rig.report())," ",JSON.stringify(checks))
	quit(0 if ok else 1)
